class_name CarVisuals
extends Node3D
## Everything you see on a car: lofted body, canopy, wings, spinning and
## steering wheels, lights, boost exhaust particles, light trails, and
## jump / double-jump / landing effects. Reads car state only — never
## touches physics.

var car: Car

var _wheel_steer: Array[Node3D] = []
var _wheel_spin: Array[Node3D] = []
var _wheel_rest_y: Array[float] = []
var _nozzle_mat: StandardMaterial3D  ## exhaust glow on the procedural car
var _flame: MeshInstance3D
var _boost_particles: Array[GPUParticles3D] = []
var _exhaust_light: OmniLight3D
var _trails: Array[LightTrail] = []
var _land_sparks: GPUParticles3D
var _spin_angle := 0.0
var _boost_glow := 0.0
var _tag: Label3D


func _ready() -> void:
	car.jumped.connect(_on_jumped)
	car.landed.connect(_on_landed)
	_build_body()
	_build_lights()
	_build_boost_fx()
	_build_trails()
	_land_sparks = _make_sparks()
	if not car.is_human:
		_build_name_tag()


# -------------------------------------------------------------------- body --

func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


func _metal(color: Color, rough := 0.3) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = 0.85
	m.roughness = rough
	return m


func _mesh(mesh: Mesh, pos: Vector3, rot_deg := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scl
	add_child(mi)
	return mi


func _box(size: Vector3, pos: Vector3, mat: Material, rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	return _mesh(bm, pos, rot_deg)


## Interior parts hidden on LOW graphics to save draw calls.
const INTERIOR_REGEX := "(?i)(seat|pedal|steering|shifter|gear|interior|door_panel|cockpit|leather|cluster|screen|radio|rpm|speed|needle|gauge)"

static var _scene_cache := {}

var entry: Dictionary = {}
var _wheel_radius_vis := 0.35
var _ground_y := -0.84


## Builds the car body from this racer's roster entry: either a third-party
## glTF model (scaled so its wheels sit on the physics wheels, recoloured,
## wheels rigged) or Race Air's own procedural car.
func _build_body() -> void:
	entry = CarRoster.get_entry(car.model_index)
	_wheel_steer.resize(4)
	_wheel_spin.resize(4)
	_wheel_rest_y.resize(4)
	# Height of the ground under the car with the suspension at rest.
	var ray_len := car.suspension_rest + car.wheel_radius
	var g: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	var rest_dist := ray_len - (car.mass * g / 4.0) / car.spring_strength
	_ground_y = Car.WHEEL_MOUNTS[0].y - rest_dist
	if entry["path"] == "":
		_wheel_radius_vis = car.wheel_radius
		_build_original_body()
		_build_original_wheels()
		return
	if not _scene_cache.has(entry["path"]):
		_scene_cache[entry["path"]] = load(entry["path"])
	var model: Node = (_scene_cache[entry["path"]] as PackedScene).instantiate()
	var model_root := Node3D.new()
	model_root.name = "Model"
	# All roster models face +Z; cars drive toward -Z, so turn them around.
	model_root.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	add_child(model_root)
	model_root.add_child(model)

	# Pass 1: find the wheel meshes and measure wheelbase / radius / centre.
	var wheel_meshes := _find_wheel_meshes(model, entry["wheel_regex"])
	var fit := _measure_wheels(wheel_meshes)
	if fit.is_empty():
		push_warning("CarVisuals: no wheels found for %s" % entry["id"])
		return
	var physics_wheelbase := absf(Car.WHEEL_MOUNTS[0].z - Car.WHEEL_MOUNTS[2].z)
	var k: float = physics_wheelbase / fit["wheelbase"]
	_wheel_radius_vis = fit["radius"] * k
	# Scale so the wheelbase matches the physics, centre the wheels under the
	# body and put the tyres on the ground.
	var mid: Vector3 = fit["mid"]
	var target_mid := Vector3(0.0, _ground_y + _wheel_radius_vis, 0.0)
	model_root.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * k), target_mid - mid * k)
	_recolor(model)
	_rig_wheels(wheel_meshes)


func _find_wheel_meshes(model: Node, pattern: String) -> Array[MeshInstance3D]:
	var re := RegEx.create_from_string(pattern)
	var out: Array[MeshInstance3D] = []
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var n: Node = mi
		while n != null and n != model:
			if re.search(String(n.name)) != null:
				out.append(mi)
				break
			n = n.get_parent()
	return out


## Wheel centres per corner (front/rear by Z, left/right by X), the
## wheelbase, tyre radius and the mid point between the four wheels.
func _measure_wheels(meshes: Array[MeshInstance3D]) -> Dictionary:
	if meshes.size() < 4:
		return {}
	var all_box := AABB()
	for i in meshes.size():
		var a := _local_aabb(meshes[i])
		all_box = a if i == 0 else all_box.merge(a)
	var c := all_box.get_center()
	var corner_box := [null, null, null, null]
	for mi in meshes:
		var a := _local_aabb(mi)
		var idx := _corner_index(a.get_center(), c)
		corner_box[idx] = a if corner_box[idx] == null else corner_box[idx].merge(a)
	for b in corner_box:
		if b == null:
			return {}
	var front_z: float = (corner_box[0].get_center().z + corner_box[1].get_center().z) * 0.5
	var rear_z: float = (corner_box[2].get_center().z + corner_box[3].get_center().z) * 0.5
	var radius := 0.0
	var mid := Vector3.ZERO
	for b in corner_box:
		radius += b.size.y * 0.25          # average of the four tyre radii
		mid += b.get_center() * 0.25
	return {"wheelbase": absf(rear_z - front_z), "radius": radius, "mid": mid}


## 0 front-left, 1 front-right, 2 rear-left, 3 rear-right (matches Car.WHEEL_MOUNTS).
static func _corner_index(p: Vector3, center: Vector3) -> int:
	return (0 if p.z < center.z else 2) + (0 if p.x < center.x else 1)


func _recolor(model: Node) -> void:
	var col := car.body_color
	var paint := StandardMaterial3D.new()
	paint.albedo_color = col
	paint.metallic = 0.55
	paint.roughness = 0.18
	paint.clearcoat_enabled = true
	paint.clearcoat = 1.0
	paint.clearcoat_roughness = 0.05
	paint.rim_enabled = true
	paint.rim = 0.25
	paint.rim_tint = 0.6
	var trim := StandardMaterial3D.new()
	trim.albedo_color = col.lightened(0.2)
	trim.metallic = 0.3
	trim.roughness = 0.2
	trim.emission_enabled = true
	trim.emission = col
	trim.emission_energy_multiplier = 1.2
	var rims := StandardMaterial3D.new()
	rims.albedo_color = Color(0.09, 0.09, 0.1)
	rims.metallic = 0.9
	rims.roughness = 0.25
	var interior_re := RegEx.create_from_string(INTERIOR_REGEX)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var interior := interior_re.search(String(m.name) + " " + String(m.get_parent().name)) != null
		if interior and not Graphics.high_quality:
			m.visible = false
		# Only large exterior panels cast shadows (keeps shadow draw calls low).
		var size := _local_aabb(m).size
		if interior or maxf(size.x, maxf(size.y, size.z)) < 0.8:
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for si in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(si)
			if mat == null:
				continue
			var mname := String(mat.resource_name)
			if mname in entry["paint"]:
				m.set_surface_override_material(si, paint)
			elif mname in entry["trim"]:
				m.set_surface_override_material(si, trim)
			elif mname in entry["rims"]:
				m.set_surface_override_material(si, rims)


## Re-parent each corner's wheel meshes under a pivot at that wheel's centre
## so it can steer (pivot Y) and spin (child X) with the physics wheels.
func _rig_wheels(meshes: Array[MeshInstance3D]) -> void:
	var all_box := AABB()
	for i in meshes.size():
		var a := _local_aabb(meshes[i])
		all_box = a if i == 0 else all_box.merge(a)
	var c := all_box.get_center()
	var groups := [[], [], [], []]
	var biggest := [null, null, null, null]
	for mi in meshes:
		var a := _local_aabb(mi)
		var idx := _corner_index(a.get_center(), c)
		groups[idx].append(mi)
		if biggest[idx] == null or a.size.y > biggest[idx].size.y:
			biggest[idx] = a
	for idx in 4:
		if groups[idx].is_empty():
			continue
		var center: Vector3 = biggest[idx].get_center()  # the tyre's centre is the axle
		var steer := Node3D.new()
		steer.position = center
		add_child(steer)
		var spin := Node3D.new()
		steer.add_child(spin)
		for mi in groups[idx]:
			var rel := _rel_xform(mi)
			mi.get_parent().remove_child(mi)
			spin.add_child(mi)
			mi.transform = Transform3D(Basis(), -center) * rel
		_wheel_steer[idx] = steer
		_wheel_spin[idx] = spin
		_wheel_rest_y[idx] = center.y


## Transform of a descendant node relative to this CarVisuals node.
func _rel_xform(n: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var p := n
	while p != null and p != self:
		if p is Node3D:
			t = (p as Node3D).transform * t
		p = p.get_parent()
	return t


func _local_aabb(n: Node) -> AABB:
	var result := AABB()
	var first := true
	var meshes := n.find_children("*", "MeshInstance3D", true, false)
	if n is MeshInstance3D:
		meshes.append(n)
	for mi in meshes:
		var a: AABB = _rel_xform(mi) * (mi as MeshInstance3D).get_aabb()
		result = a if first else result.merge(a)
		first = false
	return result


# ------------------------------------------------- original procedural car --

## Smooth wedge-shaped hull built by lofting rounded cross-sections along Z.
static func build_hull_mesh() -> ArrayMesh:
	# z, half width, top y, bottom y  (front of the car is -Z)
	var sections := [
		[-2.08, 0.50, 0.02, -0.10], [-1.85, 0.80, 0.10, -0.16], [-1.35, 0.93, 0.22, -0.19],
		[-0.6, 0.97, 0.32, -0.20], [0.4, 0.99, 0.38, -0.20], [1.3, 0.99, 0.40, -0.20],
		[1.8, 0.95, 0.38, -0.19], [2.0, 0.86, 0.30, -0.14]]
	var ring := 24
	var exponent := 2.0 / 4.0  # superellipse: rounded box
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var verts := []
	for s in sections:
		var cy: float = (s[2] + s[3]) * 0.5
		var hh: float = (s[2] - s[3]) * 0.5
		var row := []
		for k in ring:
			var a := TAU * k / ring
			var c := cos(a)
			var sn := sin(a)
			var x: float = s[1] * signf(c) * pow(absf(c), exponent)
			var y: float = cy + hh * signf(sn) * pow(absf(sn), exponent)
			row.append(Vector3(x, y, s[0]))
		verts.append(row)
	for i in sections.size() - 1:
		for k in ring:
			var k2 := (k + 1) % ring
			var a: Vector3 = verts[i][k]
			var b: Vector3 = verts[i][k2]
			var c2: Vector3 = verts[i + 1][k2]
			var d: Vector3 = verts[i + 1][k]
			for v in [a, c2, b, a, d, c2]:
				st.add_vertex(v)
	# End caps.
	for cap in [0, sections.size() - 1]:
		var center := Vector3(0, (sections[cap][2] + sections[cap][3]) * 0.5, sections[cap][0])
		for k in ring:
			var p1: Vector3 = verts[cap][k]
			var p2: Vector3 = verts[cap][(k + 1) % ring]
			if cap == 0:
				for v in [center, p1, p2]:
					st.add_vertex(v)
			else:
				for v in [center, p2, p1]:
					st.add_vertex(v)
	st.index()
	st.generate_normals()
	return st.commit()


func _build_original_body() -> void:
	var col := car.body_color
	var paint := ShaderMaterial.new()
	paint.shader = load("res://shaders/car_paint.gdshader")
	paint.set_shader_parameter("paint_color", col)
	paint.set_shader_parameter("shift_color", Color(col.b, col.r * 0.6, col.g).lerp(Color(0.4, 0.1, 0.9), 0.5))
	paint.set_shader_parameter("accent_color", Color(1, 1, 1).lerp(col, 0.25))
	var hull := _mesh(build_hull_mesh(), Vector3(0, 0.08, 0))
	hull.material_override = paint

	var dark := _metal(Color(0.03, 0.035, 0.05), 0.35)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.02, 0.03, 0.06)
	glass.metallic = 1.0
	glass.roughness = 0.04
	glass.rim_enabled = true
	glass.rim = 0.6
	glass.emission_enabled = true
	glass.emission = col * 0.25
	var canopy_mesh := SphereMesh.new()
	canopy_mesh.radius = 0.5
	canopy_mesh.height = 1.0
	canopy_mesh.radial_segments = 24
	canopy_mesh.rings = 12
	canopy_mesh.material = glass
	_mesh(canopy_mesh, Vector3(0, 0.46, 0.15), Vector3(-4, 0, 0), Vector3(1.25, 0.62, 2.0))

	# Side pods with glowing intakes.
	var intake := _emissive(col, 4.0)
	for side in [-1.0, 1.0]:
		_box(Vector3(0.32, 0.3, 1.5), Vector3(0.98 * side, 0.12, 0.85), dark)
		_box(Vector3(0.05, 0.16, 0.9), Vector3(1.15 * side, 0.14, 0.85), intake)
		# Front splitter fins.
		_box(Vector3(0.5, 0.04, 0.45), Vector3(0.62 * side, -0.1, -1.92), dark, Vector3(0, 12 * side, 0))

	# Rear wing on two struts, with an accent edge.
	_box(Vector3(2.15, 0.07, 0.55), Vector3(0, 0.86, 1.78), dark, Vector3(-6, 0, 0))
	_box(Vector3(2.15, 0.03, 0.06), Vector3(0, 0.9, 1.5), _emissive(col, 2.5))
	for side in [-1.0, 1.0]:
		_box(Vector3(0.06, 0.45, 0.32), Vector3(0.62 * side, 0.6, 1.75), dark)
		_box(Vector3(0.05, 0.35, 0.6), Vector3(1.08 * side, 0.82, 1.78), dark)  # end plates

	# Headlights and tail light bar.
	var head := _emissive(Color(0.85, 0.95, 1.0), 4.0)
	for side in [-1.0, 1.0]:
		_box(Vector3(0.42, 0.07, 0.06), Vector3(0.52 * side, 0.1, -2.0), head, Vector3(0, -14 * side, 0))
	_box(Vector3(1.6, 0.07, 0.05), Vector3(0, 0.22, 2.03), _emissive(Color(1.0, 0.12, 0.2), 3.0))

	# Twin exhaust nozzles; their inner glow brightens with boost.
	_nozzle_mat = _emissive(Color(1.0, 0.5, 0.15), 1.0)
	for side in [-0.38, 0.38]:
		var outer := CylinderMesh.new()
		outer.top_radius = 0.17
		outer.bottom_radius = 0.2
		outer.height = 0.3
		outer.material = dark
		_mesh(outer, Vector3(side, 0.02, 2.02), Vector3(90, 0, 0))
		var inner := CylinderMesh.new()
		inner.top_radius = 0.12
		inner.bottom_radius = 0.12
		inner.height = 0.02
		inner.material = _nozzle_mat
		_mesh(inner, Vector3(side, 0.02, 2.17), Vector3(90, 0, 0))


func _build_original_wheels() -> void:
	var tire := StandardMaterial3D.new()
	tire.albedo_color = Color(0.02, 0.02, 0.025)
	tire.roughness = 0.85
	var hub := _metal(Color(0.5, 0.55, 0.6), 0.2)
	var rim_glow := _emissive(car.body_color, 4.0)
	for i in 4:
		var steer := Node3D.new()
		steer.position = Car.WHEEL_MOUNTS[i] + Vector3(0, -car.suspension_rest, 0)
		add_child(steer)
		var spin := Node3D.new()
		steer.add_child(spin)
		var cyl := CylinderMesh.new()
		cyl.top_radius = car.wheel_radius
		cyl.bottom_radius = car.wheel_radius
		cyl.height = 0.34
		cyl.radial_segments = 20
		cyl.material = tire
		var hub_mesh := CylinderMesh.new()
		hub_mesh.top_radius = 0.24
		hub_mesh.bottom_radius = 0.24
		hub_mesh.height = 0.36
		hub_mesh.radial_segments = 6  # hexagonal hub reads as spinning
		hub_mesh.material = hub
		var ring := TorusMesh.new()
		ring.inner_radius = 0.27
		ring.outer_radius = 0.31
		ring.rings = 24
		ring.ring_segments = 6
		ring.material = rim_glow
		for m in [cyl, hub_mesh]:
			var mi := MeshInstance3D.new()
			mi.mesh = m
			mi.rotation_degrees = Vector3(0, 0, 90)
			spin.add_child(mi)
		var side := signf(Car.WHEEL_MOUNTS[i].x)
		var rmi := MeshInstance3D.new()
		rmi.mesh = ring
		rmi.rotation_degrees = Vector3(0, 0, 90)
		rmi.position = Vector3(0.17 * side, 0, 0)
		spin.add_child(rmi)
		_wheel_steer[i] = steer
		_wheel_spin[i] = spin
		_wheel_rest_y[i] = _ground_y + car.wheel_radius
		steer.position.y = _wheel_rest_y[i]


func _build_lights() -> void:
	var under := OmniLight3D.new()
	under.light_color = car.body_color
	under.light_energy = 2.2
	under.omni_range = 4.5
	under.position = Vector3(0, _ground_y + 0.3, 0)
	under.shadow_enabled = false
	add_child(under)
	if car.is_human and Graphics.high_quality:
		var spot := SpotLight3D.new()
		spot.light_color = Color(0.85, 0.95, 1.0)
		spot.light_energy = 6.0
		spot.spot_range = 45.0
		spot.spot_angle = 28.0
		spot.position = Vector3(0, _ground_y + 0.7, -2.3)
		spot.rotation_degrees = Vector3(-6, 0, 0)
		add_child(spot)


func _build_name_tag() -> void:
	var label := Label3D.new()
	label.text = car.display_name
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0, _ground_y + 2.2, 0)
	label.font_size = 40
	label.fixed_size = true          # constant size on screen at any distance
	label.pixel_size = 0.0009
	label.modulate = car.body_color
	label.outline_size = 10
	add_child(label)
	_tag = label


# ---------------------------------------------------------------- boost fx --

func _build_boost_fx() -> void:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.2
	cone.height = 1.0
	var core := StandardMaterial3D.new()
	core.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core.albedo_color = Color(1.0, 0.6, 0.3, 0.55)
	core.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	core.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	cone.material = core
	_flame = _mesh(cone, Vector3(0, _ground_y + 0.35, 2.7), Vector3(90, 0, 0))
	_flame.visible = false

	for side in [-0.45, 0.45]:
		var p := GPUParticles3D.new()
		p.amount = Graphics.particles(60)
		p.lifetime = 0.32
		p.local_coords = false
		p.emitting = false
		p.position = Vector3(side, _ground_y + 0.35, 2.25)
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3(0, 0, 1)
		pm.spread = 7.0
		pm.initial_velocity_min = 9.0
		pm.initial_velocity_max = 15.0
		pm.gravity = Vector3.ZERO
		pm.damping_min = 4.0
		pm.damping_max = 8.0
		pm.scale_min = 0.5
		pm.scale_max = 0.9
		var sc := Curve.new()
		sc.add_point(Vector2(0, 1.0))
		sc.add_point(Vector2(1, 0.15))
		var sct := CurveTexture.new()
		sct.curve = sc
		pm.scale_curve = sct
		var grad := Gradient.new()
		grad.set_color(0, Color(1.0, 0.8, 0.5, 0.7))
		grad.set_color(1, Color(0.9, 0.15, 0.6, 0.0))
		grad.add_point(0.35, Color(1.0, 0.45, 0.1, 0.5))
		var gt := GradientTexture1D.new()
		gt.gradient = grad
		pm.color_ramp = gt
		p.process_material = pm
		p.draw_pass_1 = _glow_quad(0.3)
		add_child(p)
		_boost_particles.append(p)

	_exhaust_light = OmniLight3D.new()
	_exhaust_light.light_color = Color(1.0, 0.55, 0.2)
	_exhaust_light.omni_range = 7.0
	_exhaust_light.light_energy = 0.0
	_exhaust_light.position = Vector3(0, _ground_y + 0.6, 2.9)
	add_child(_exhaust_light)


## Soft round additive billboard used by all particle effects.
static func _glow_quad(size: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 64
	tex.height = 64
	m.albedo_texture = tex
	q.material = m
	return q


func _build_trails() -> void:
	for side in [-1.08, 1.08]:
		var t := LightTrail.new()
		t.anchor = self
		t.local_offset = Vector3(side * 0.85, _ground_y + 1.0, 2.15)
		t.color = car.body_color
		add_child(t)
		_trails.append(t)


# ------------------------------------------------------------- one-shot fx --

func _make_sparks() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = Graphics.particles(40)
	p.lifetime = 0.6
	p.one_shot = true
	p.explosiveness = 0.95
	p.emitting = false
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(1.0, 0.05, 1.8)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 70.0
	pm.initial_velocity_min = 3.0
	pm.initial_velocity_max = 9.0
	pm.gravity = Vector3(0, -18, 0)
	pm.scale_min = 0.15
	pm.scale_max = 0.35
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.9, 0.6, 1))
	grad.set_color(1, Color(1.0, 0.4, 0.1, 0))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	pm.color_ramp = gt
	p.process_material = pm
	p.draw_pass_1 = _glow_quad(0.35)
	p.position = Vector3(0, _ground_y + 0.1, 0)
	add_child(p)
	return p


func _on_landed(air_time: float) -> void:
	if air_time > 0.45:
		_land_sparks.restart()
		_land_sparks.emitting = true


func _on_jumped(is_double: bool) -> void:
	# Expanding shock ring left behind in the world.
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.2
	tm.outer_radius = 1.45
	tm.rings = 32
	tm.ring_segments = 6
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var col := Color(1, 1, 1) if is_double else car.body_color
	m.albedo_color = col
	tm.material = m
	ring.mesh = tm
	ring.top_level = true
	add_child(ring)
	ring.global_transform = Transform3D(car.global_transform.basis.orthonormalized(), car.global_position - car.global_transform.basis.y * 0.6)
	var tw := ring.create_tween().set_parallel(true)
	tw.tween_property(ring, "scale", Vector3.ONE * (3.0 if is_double else 2.2), 0.45).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.45)
	tw.chain().tween_callback(ring.queue_free)


# ------------------------------------------------------------------ update --

func _process(delta: float) -> void:
	var v := car.linear_velocity
	var b := car.global_transform.basis.orthonormalized()
	var fwd_speed := v.dot(-b.z)
	_spin_angle = fmod(_spin_angle - fwd_speed / _wheel_radius_vis * delta, TAU)
	var steer_angle := -car.in_steer * deg_to_rad(24.0) * (1.0 if car.grounded else 0.4)
	for i in 4:
		var w := _wheel_steer[i]
		if w == null:
			continue
		# Suspension travel relative to rest, applied to the model's wheel.
		# rest_dist - dist: positive when compressed, negative when drooping in the air.
		var travel: float = Car.WHEEL_MOUNTS[i].y - _ground_y - car.wheel_dist[i]
		var target_y: float = _wheel_rest_y[i] + travel
		w.position.y = lerpf(w.position.y, target_y, minf(1.0, 25.0 * delta))
		if i < 2:
			w.rotation.y = lerp_angle(w.rotation.y, steer_angle, minf(1.0, 12.0 * delta))
		_wheel_spin[i].rotation.x = _spin_angle

	var boosting := car.boosting
	_boost_glow = move_toward(_boost_glow, 1.0 if boosting else 0.0, delta * 6.0)
	_flame.visible = _boost_glow > 0.05
	if _flame.visible:
		_flame.scale = Vector3(1.0, randf_range(0.8, 1.3) * _boost_glow, 1.0)
	for p in _boost_particles:
		p.emitting = boosting
	_exhaust_light.light_energy = _boost_glow * 1.5

	if _tag != null:
		var cam := get_viewport().get_camera_3d()
		_tag.visible = cam == null or cam.global_position.distance_to(global_position) > 14.0

	var speed := v.length()
	var trail_on := speed > 32.0 or boosting or car.wheels_on == 0
	for t in _trails:
		t.active = trail_on
