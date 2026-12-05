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
var _paint_mat: StandardMaterial3D
var _trim_mat: StandardMaterial3D
var _under_light: OmniLight3D
var _under_mi: MeshInstance3D            ## flat glow lying on the floor around the car
var _under_mat: ShaderMaterial
var _under_color := Color.WHITE
var _under_fade := 1.0
var _under_enabled := true
var _flames: Array[MeshInstance3D] = []      ## outer / inner flame meshes (both exhausts)
var _flame_mats: Array[ShaderMaterial] = []
var _flame_len: Array[float] = []             ## length factor of each flame mesh
var _boost_trails: Array[LightTrail] = []
var _burst: GPUParticles3D
var _was_boosting := false
var _flame_col := Color(1.0, 0.5, 0.15)
var _under_base := 2.2
var _model_root: Node3D          ## the body (without the wheels): leans and dives
var _model_base := Transform3D.IDENTITY
var _lean_roll := 0.0
var _lean_pitch := 0.0
var _disc_mat: StandardMaterial3D
var _disc_heat := 0.0            ## 0..1: brake discs glowing from hard braking / drifting
var _glass_mat: StandardMaterial3D
static var _glow_tex: GradientTexture2D
var _boost_particles: Array[GPUParticles3D] = []
var _exhaust_light: OmniLight3D
var _trails: Array[LightTrail] = []   ## red tail-light streaks
var _sonic_trails: Array[LightTrail] = []   ## white streaks while supersonic
var _land_sparks: GPUParticles3D
var _spin_angle := 0.0
var _boost_glow := 0.0
var _shadow_mat: StandardMaterial3D
var _rim_mat: StandardMaterial3D
var _rim_surfaces: Array = []   ## [MeshInstance3D, surface] using the model's rim material
var _flame_ramps: Array[Gradient] = []
var _glow_color = null           ## underglow override (null = paint)
var _shadow_mi: MeshInstance3D
var _shadow_fade := 1.0
var _tag: Label3D
var _treads: Array[LightTrail] = []
var _drift_sparks: Array[GPUParticles3D] = []
var _shock_sparks: GPUParticles3D       ## electric orb hit: crackling sparks round the body
var _shock_light: OmniLight3D
var _fx_lights: Array[Node3D] = []   ## key light, underglow, headlight beams (Graphics: car lights)


## Applies the current Graphics settings (called via the "gfx" group).
func apply_graphics() -> void:
	var lights: bool = Graphics.get_value("car_lights")
	for n in _fx_lights:
		n.visible = lights
	_under_enabled = lights
	var parts: bool = Graphics.get_value("particles")
	for p in _boost_particles + _drift_sparks:
		p.visible = parts
	if _land_sparks != null:
		_land_sparks.visible = parts
	if _shock_sparks != null:
		_shock_sparks.visible = parts


func _ready() -> void:
	add_to_group("gfx")
	car.jumped.connect(_on_jumped)
	car.landed.connect(_on_landed)
	_build_body()
	_build_contact_shadow()
	_build_underglow()
	_build_lights()
	_build_boost_fx()
	_build_trails()
	_land_sparks = _make_sparks()
	_build_shock_fx()
	var audio := CarAudio.new()
	audio.car = car
	add_child(audio)
	if not car.is_human:
		_build_name_tag()
	apply_graphics()


# ---------------------------------------------------------- contact shadow --

## Soft dark patch under the car (all quality levels): grounds the car on
## the glass deck, where real shadows are faint or off. Fades out in the air.
## The flat underglow: a quad on the floor (its position follows the contact
## shadow's height) with the underglow shader.
func _build_underglow() -> void:
	_under_mat = ShaderMaterial.new()
	_under_mat.shader = load("res://shaders/underglow.gdshader")
	_under_mat.set_shader_parameter("half_size", Vector2(0.97, 2.0))
	var q := PlaneMesh.new()
	q.size = Vector2(5.6, 8.4)
	q.material = _under_mat
	_under_mi = MeshInstance3D.new()
	_under_mi.mesh = q
	_under_mi.position = Vector3(0, _ground_y + 0.07, 0.1)
	_under_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_under_mi)
	_set_under_color(car.body_color)


func _set_under_color(c: Color) -> void:
	_under_color = c
	if _under_mat != null:
		_under_mat.set_shader_parameter("glow_color", c.lightened(0.1))


func _build_contact_shadow() -> void:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(0, 0, 0, 0.92), Color(0, 0, 0, 0.62), Color(0, 0, 0, 0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	_shadow_mat = StandardMaterial3D.new()
	_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shadow_mat.albedo_texture = tex
	_shadow_mat.albedo_color = Color(0.0, 0.0, 0.02, 1.0)
	_shadow_mat.render_priority = 1          # after the glass deck
	_shadow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var q := PlaneMesh.new()
	q.size = Vector2(2.9, 5.6)               # a little wider / longer than the body
	q.material = _shadow_mat
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.position = Vector3(0, _ground_y + 0.04, 0.1)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_shadow_mi = mi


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
	if not _scene_cache.has(entry["path"]):
		_scene_cache[entry["path"]] = load(entry["path"])
	var model: Node = (_scene_cache[entry["path"]] as PackedScene).instantiate()
	var model_root := Node3D.new()
	model_root.name = "Model"
	# All roster models face +Z; cars drive toward -Z, so turn them around.
	model_root.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	add_child(model_root)
	model_root.add_child(model)

	if entry.has("split"):
		_split_merged_wheels(model, entry["split"])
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
	_model_root = model_root
	_model_base = model_root.transform
	_recolor(model)
	_rig_wheels(wheel_meshes)
	_check_wheels_straight()


## Repaints the car live (showroom paint swatches).
func set_paint_color(col: Color) -> void:
	car.body_color = col
	if _paint_mat != null:
		_paint_mat.albedo_color = col.lightened(0.12)
	if _trim_mat != null:
		_trim_mat.albedo_color = col.lightened(0.2)
		_trim_mat.emission = col
	if _glow_color == null:
		_set_under_color(col)
	for t in _treads:
		t.color = col


## Rim finish, underglow colour (null = paint, black = off) and boost-flame
## colour (CarStyle.colors_for()).
func apply_style(style: Dictionary) -> void:
	if _rim_mat != null:
		var rim = style["rim"]
		for rs in _rim_surfaces:
			if is_instance_valid(rs[0]):
				(rs[0] as MeshInstance3D).set_surface_override_material(rs[1], null if rim == null else _rim_mat)
		var rc: Color = rim if rim != null else Color(0.5, 0.5, 0.5)
		_rim_mat.albedo_color = rc
		# Bright finishes read as polished metal, dark ones as satin.
		_rim_mat.metallic = 0.95 if rc.get_luminance() > 0.3 else 0.8
		_rim_mat.roughness = 0.12 if rc.get_luminance() > 0.3 else 0.3
	_glow_color = style["glow"]
	var off: bool = _glow_color != null and (_glow_color as Color).get_luminance() < 0.01
	_under_base = 0.0 if off else 1.0
	_set_under_color(car.body_color if _glow_color == null else _glow_color)
	var fc: Color = style["flame"]
	_flame_col = fc
	for m in _flame_mats:
		m.set_shader_parameter("flame_color", fc)
		m.set_shader_parameter("core_color", fc.lerp(Color(1.0, 0.97, 0.88), 0.82))
	for t in _boost_trails:
		t.color = fc
	for g in _flame_ramps:
		g.set_color(0, Color(fc.lightened(0.35), 0.7))
		g.set_color(g.get_point_count() - 1, Color(fc.darkened(0.3), 0.0))
		if g.get_point_count() > 2:
			g.set_color(1, Color(fc, 0.5))
	if _exhaust_light != null:
		_exhaust_light.light_color = fc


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
		radius += b.size.y * 0.5 * 0.25    # average of the four tyre radii (half the height)
		mid += b.get_center() * 0.25
	return {"wheelbase": absf(rear_z - front_z), "radius": radius, "mid": mid}


## 0 front-left, 1 front-right, 2 rear-left, 3 rear-right (matches Car.WHEEL_MOUNTS).
static func _corner_index(p: Vector3, center: Vector3) -> int:
	return (0 if p.z < center.z else 2) + (0 if p.x < center.x else 1)


func _recolor(model: Node) -> void:
	var col := car.body_color
	var paint := StandardMaterial3D.new()
	_paint_mat = paint
	# Lighter paint: mostly dielectric clear-coat so the colour reads even
	# when the dark sky is what the body reflects.
	paint.albedo_color = col.lightened(0.12)
	paint.metallic = 0.28
	paint.roughness = 0.26
	paint.clearcoat_enabled = true
	paint.clearcoat = 1.0
	paint.clearcoat_roughness = 0.05
	paint.rim_enabled = true
	paint.rim = 0.5
	paint.rim_tint = 0.4
	var trim := StandardMaterial3D.new()
	_trim_mat = trim
	trim.albedo_color = col.lightened(0.2)
	trim.metallic = 0.3
	trim.roughness = 0.2
	trim.emission_enabled = true
	trim.emission = col
	trim.emission_energy_multiplier = 1.2
	var rims := StandardMaterial3D.new()
	_rim_mat = rims
	rims.albedo_color = Color(0.09, 0.09, 0.1)
	rims.metallic = 0.9
	rims.roughness = 0.25
	# Windows: dark tinted glass that mirrors the neon city (it reflects the
	# probe / SSR on High). Brake discs: a plain steel look that can glow.
	_glass_mat = StandardMaterial3D.new()
	_glass_mat.albedo_color = Color(0.025, 0.04, 0.075, 0.55)
	_glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glass_mat.metallic = 0.85
	_glass_mat.metallic_specular = 0.9
	_glass_mat.roughness = 0.03
	_glass_mat.rim_enabled = true
	_glass_mat.rim = 0.35
	_glass_mat.rim_tint = 0.6
	_disc_mat = StandardMaterial3D.new()
	_disc_mat.albedo_color = Color(0.45, 0.45, 0.48)
	_disc_mat.metallic = 1.0
	_disc_mat.roughness = 0.3
	_disc_mat.emission = Color(1.0, 0.28, 0.04)
	var glass_names: Array = entry.get("glass", [])
	var disc_names: Array = entry.get("discs", [])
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
			elif mname in glass_names:
				m.set_surface_override_material(si, _glass_mat)
			elif mname in disc_names:
				m.set_surface_override_material(si, _disc_mat)
			elif mname in entry["rims"]:
				_rim_surfaces.append([m, si])   # recoloured by apply_style()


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
		# Some models are posed with the front wheels steered; undo that so
		# the wheel spins true and our steering starts from straight ahead.
		# Only front wheels can be modelled steered.
		var unsteer := Basis(Vector3.UP, _modelled_steer_correction(groups[idx]) if idx < 2 else 0.0)
		var steer := Node3D.new()
		steer.position = center
		add_child(steer)
		var spin := Node3D.new()
		steer.add_child(spin)
		for mi in groups[idx]:
			var rel := _rel_xform(mi)
			mi.get_parent().remove_child(mi)
			spin.add_child(mi)
			mi.transform = Transform3D(unsteer, Vector3.ZERO) * Transform3D(Basis(), -center) * rel
		_wheel_steer[idx] = steer
		_wheel_spin[idx] = spin
		_wheel_rest_y[idx] = center.y


## Warns if a rigged wheel is not facing straight ahead: seen from above, each
## tyre must be narrower across the car (X) than along it (Z).
func _check_wheels_straight() -> void:
	for wi in 4:
		var box := AABB()
		var first := true
		for m in _wheel_spin[wi].get_children():
			var mi := m as MeshInstance3D
			if mi == null or _local_aabb(mi).size.y < _wheel_radius_vis:
				continue   # only the tyre / rim, not bolts or calipers
			var xf := _rel_xform(mi)
			var verts: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for i in range(0, verts.size(), maxi(1, verts.size() / 2000)):
				var p := xf * verts[i]
				box = AABB(p, Vector3.ZERO) if first else box.expand(p)
				first = false
		if not first and box.size.x > box.size.z * 0.7:
			push_warning("CarVisuals: %s wheel %d is not straight (%.2f x %.2f)" % [entry["id"], wi, box.size.x, box.size.z])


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


func _build_lights() -> void:
	var under := OmniLight3D.new()
	under.light_color = car.body_color
	_under_light = under
	under.light_volumetric_fog_energy = 0.0   # no light column in the fog
	_fx_lights.append(under)
	# Soft key light riding above the car so bodies aren't lost on the dark,
	# glassy track (every car on High, just yours on Low).
	if Graphics.high_quality or car.is_human:
		var key := OmniLight3D.new()
		key.light_color = Color(0.92, 0.95, 1.0)
		key.light_energy = 1.8
		key.omni_range = 7.5
		key.omni_attenuation = 1.4
		key.position = Vector3(0.6, _ground_y + 3.4, 0.8)
		key.shadow_enabled = false
		add_child(key)
		_fx_lights.append(key)
	under.light_energy = 0.0   # the flat underglow (see _build_underglow) replaces this bulb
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

## Exhaust positions (x offsets) and the nozzle's z at the rear bumper.
const EXHAUST_X := [-0.45, 0.45]
const NOZZLE_Z := 2.2


func _build_boost_fx() -> void:
	# Flames: an outer coloured one and a thinner white-hot inner one at each
	# exhaust, shaped and animated by boost_flame.gdshader.
	var tube := CylinderMesh.new()
	tube.top_radius = 1.0
	tube.bottom_radius = 1.0
	tube.height = 1.0
	tube.radial_segments = 14
	tube.rings = 14
	tube.cap_top = false
	tube.cap_bottom = false
	var shader: Shader = load("res://shaders/boost_flame.gdshader")
	for x in EXHAUST_X:
		for inner in [false, true]:
			var mat := ShaderMaterial.new()
			mat.shader = shader
			mat.set_shader_parameter("width", 0.11 if inner else 0.2)
			mat.set_shader_parameter("core_bias", 0.9 if inner else 0.0)
			mat.set_shader_parameter("speed", 8.0 if inner else 6.0)
			mat.set_shader_parameter("diamonds", 1.2 if inner else 0.4)
			mat.set_shader_parameter("brightness", 0.55 if inner else 0.7)
			var mi := _mesh(tube, Vector3(x, _ground_y + 0.38, NOZZLE_Z), Vector3(90, 0, 0))
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visible = false
			_flames.append(mi)
			_flame_mats.append(mat)
			_flame_len.append(0.62 if inner else 1.0)

	# Hot core particles streaming back, plus embers that arc down.
	for side in EXHAUST_X:
		var p := GPUParticles3D.new()
		p.amount = Graphics.particles(50)
		p.lifetime = 0.36
		p.local_coords = false
		p.emitting = false
		p.position = Vector3(side, _ground_y + 0.38, NOZZLE_Z)
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3(0, 0, 1)
		pm.spread = 6.0
		pm.initial_velocity_min = 10.0
		pm.initial_velocity_max = 17.0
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
		_flame_ramps.append(grad)
		p.process_material = pm
		p.draw_pass_1 = _glow_quad(0.15)
		add_child(p)
		_boost_particles.append(p)
	var embers := GPUParticles3D.new()
	embers.amount = Graphics.particles(40)
	embers.lifetime = 0.8
	embers.local_coords = false
	embers.emitting = false
	embers.position = Vector3(0, _ground_y + 0.4, NOZZLE_Z + 0.2)
	embers.visibility_aabb = AABB(Vector3(-6, -4, -2), Vector3(12, 8, 18))
	var em := ParticleProcessMaterial.new()
	em.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	em.emission_box_extents = Vector3(0.55, 0.12, 0.1)
	em.direction = Vector3(0, 0.25, 1)
	em.spread = 20.0
	em.initial_velocity_min = 7.0
	em.initial_velocity_max = 16.0
	em.gravity = Vector3(0, -7.0, 0)
	em.damping_min = 1.0
	em.damping_max = 3.0
	em.scale_min = 0.4
	em.scale_max = 1.0
	var eg := Gradient.new()
	eg.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	eg.colors = PackedColorArray([Color(1.0, 0.95, 0.7, 1.0), Color(1.0, 0.5, 0.12, 0.8), Color(0.8, 0.1, 0.05, 0.0)])
	var egt := GradientTexture1D.new()
	egt.gradient = eg
	em.color_ramp = egt
	_flame_ramps.append(eg)
	embers.process_material = em
	embers.draw_pass_1 = _glow_quad(0.06)
	add_child(embers)
	_boost_particles.append(embers)
	# Ignition burst: sparks thrown back when the boost lights.
	_burst = GPUParticles3D.new()
	_burst.amount = Graphics.particles(36)
	_burst.lifetime = 0.55
	_burst.one_shot = true
	_burst.explosiveness = 1.0
	_burst.local_coords = false
	_burst.emitting = false
	_burst.position = Vector3(0, _ground_y + 0.4, NOZZLE_Z)
	_burst.visibility_aabb = AABB(Vector3(-8, -6, -4), Vector3(16, 12, 24))
	var bm := ParticleProcessMaterial.new()
	bm.direction = Vector3(0, 0.1, 1)
	bm.spread = 38.0
	bm.initial_velocity_min = 10.0
	bm.initial_velocity_max = 26.0
	bm.gravity = Vector3(0, -9.0, 0)
	bm.damping_min = 2.0
	bm.damping_max = 5.0
	bm.scale_min = 0.5
	bm.scale_max = 1.3
	bm.color_ramp = egt
	_burst.process_material = bm
	_burst.draw_pass_1 = _glow_quad(0.08)
	add_child(_burst)
	_boost_particles.append(_burst)

	# Glowing ribbons off both exhausts while boosting.
	for x in EXHAUST_X:
		var t := LightTrail.new()
		t.anchor = self
		t.local_offset = Vector3(x, _ground_y + 0.38, NOZZLE_Z + 0.1)
		t.color = _flame_col
		t.width = 0.1
		t.lifetime = 0.55
		add_child(t)
		_boost_trails.append(t)

	_exhaust_light = OmniLight3D.new()
	_exhaust_light.light_color = _flame_col
	_exhaust_light.omni_range = 8.0
	_exhaust_light.light_energy = 0.0
	_exhaust_light.position = Vector3(0, _ground_y + 0.6, 3.0)
	add_child(_exhaust_light)


## Body lean and nose dive (the body moves, the wheels stay put) and the
## brake discs heating up under hard braking and drifting.
func _update_body_motion(delta: float, fwd_speed: float, speed: float) -> void:
	var braking := car.in_throttle < -0.1 and fwd_speed > 4.0
	var hot := braking or (car.in_drift and speed > 12.0 and car.wheels_on >= 2)
	_disc_heat = clampf(_disc_heat + delta * (2.2 if hot else -0.45), 0.0, 1.0)
	if _disc_mat != null:
		_disc_mat.emission_enabled = _disc_heat > 0.02
		_disc_mat.emission_energy_multiplier = _disc_heat * 1.3
	if _model_root == null or (car.freeze and car.visual_velocity == Vector3.INF):
		return
	var grounded := car.wheels_on >= 2
	var roll_t := 0.0
	var pitch_t := 0.0
	if grounded:
		var sf := clampf(speed / 40.0, 0.0, 1.0)
		# Lean out of the turn (more in a drift); dive under braking, squat
		# a little when accelerating.
		roll_t = car.in_steer * sf * 0.04 * (1.4 if car.in_drift else 1.0)
		if braking:
			pitch_t = -0.035 * clampf(fwd_speed / 20.0, 0.0, 1.0)
		else:
			pitch_t = clampf(car.in_throttle, 0.0, 1.0) * 0.016 * (1.0 - sf * 0.5)
	var k := 1.0 - exp(-8.0 * delta)
	_lean_roll = lerpf(_lean_roll, roll_t, k)
	_lean_pitch = lerpf(_lean_pitch, pitch_t, k)
	var b := Basis(Vector3.RIGHT, _lean_pitch) * Basis(Vector3.BACK, _lean_roll)
	var pivot := Vector3(0.0, _ground_y + 0.35, 0.0)
	_model_root.transform = Transform3D(b, pivot - b * pivot) * _model_base


## One-off effects when the boost lights: a flash, an expanding shock ring
## and the spark burst.
func _boost_ignite() -> void:
	if not Graphics.get_value("particles"):
		return
	_burst.restart()
	_burst.emitting = true
	var origin := global_transform * Vector3(0, _ground_y + 0.4, NOZZLE_Z + 0.15)
	var facing := global_transform.basis.orthonormalized()
	for kind in ["flash", "ring"]:
		var q := QuadMesh.new()
		q.size = Vector2(1, 1)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.albedo_color = Color(_flame_col.lightened(0.5), 1.0)
		var tex := GradientTexture2D.new()
		var g := Gradient.new()
		if kind == "flash":
			g.offsets = PackedFloat32Array([0.0, 1.0])
			g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
			m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		else:
			g.offsets = PackedFloat32Array([0.0, 0.62, 0.8, 0.9, 1.0])
			g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)])
		tex.gradient = g
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 128
		tex.height = 128
		m.albedo_texture = tex
		q.material = m
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.top_level = true
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		# Ring: faces the rear (quad normal = car +Z); flash: billboard.
		mi.global_transform = Transform3D(facing, origin)
		var end_scale := 5.0 if kind == "ring" else 2.4
		var life := 0.38 if kind == "ring" else 0.2
		mi.scale = Vector3.ONE * (0.6 if kind == "ring" else 0.4)
		var tw := mi.create_tween().set_parallel(true)
		tw.tween_property(mi, "scale", Vector3.ONE * end_scale, life).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tw.tween_property(m, "albedo_color:a", 0.0, life)
		tw.chain().tween_callback(mi.queue_free)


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
	# Glowing tyre marks laid on the glass while drifting (rear wheels).
	for side in [-1.0, 1.0]:
		var tread := LightTrail.new()
		tread.anchor = self
		tread.flat = true
		tread.lifetime = 1.4
		tread.width = 0.14
		tread.local_offset = Vector3(side * 0.8, _ground_y + 0.04, 1.35)
		tread.color = car.body_color
		add_child(tread)
		_treads.append(tread)
		var sp := _make_sparks()
		sp.one_shot = false
		sp.explosiveness = 0.0
		sp.amount = Graphics.particles(24)
		sp.lifetime = 0.35
		sp.position = Vector3(side * 0.85, _ground_y + 0.1, 1.5)
		_drift_sparks.append(sp)
	_build_lamp_fx()
	# Tail-light trails: red streaks from the rear lamps of every car while
	# it moves (the car models' own tail lights; nothing is added to the body).
	for side in [-0.72, 0.72]:
		var t := LightTrail.new()
		t.anchor = self
		t.local_offset = Vector3(side, _ground_y + 0.92, 2.05)
		t.color = Color(1.0, 0.08, 0.1)
		t.width = 0.06
		t.lifetime = 0.45
		add_child(t)
		_trails.append(t)
	# Supersonic: white-cyan streaks off the sides (the car can demolish).
	for side in [-1.0, 1.0]:
		var t := LightTrail.new()
		t.anchor = self
		t.local_offset = Vector3(side * 1.0, _ground_y + 0.55, 1.6)
		t.color = Color(0.75, 0.95, 1.0)
		t.width = 0.12
		t.lifetime = 0.3
		add_child(t)
		_sonic_trails.append(t)


## Soft additive glint that always faces the camera (headlight lenses).
func _lens_glow(pos: Vector3, size: float) -> MeshInstance3D:
	if _glow_tex == null:
		_glow_tex = GradientTexture2D.new()
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
		_glow_tex.gradient = g
		_glow_tex.fill = GradientTexture2D.FILL_RADIAL
		_glow_tex.fill_from = Vector2(0.5, 0.5)
		_glow_tex.fill_to = Vector2(1.0, 0.5)
		_glow_tex.width = 64
		_glow_tex.height = 64
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = _glow_tex
	m.albedo_color = Color(1.0, 0.95, 0.82, 0.9)
	q.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## Headlight beams in the night air (all cars on High, yours on Low).
func _build_lamp_fx() -> void:
	var lamp: Vector3 = entry.get("lamp", Vector3(0.6, 0.62, -2.1))
	# Bright lens glints on the headlights (on whenever car lights are on).
	for side in [-1.0, 1.0]:
		_fx_lights.append(_lens_glow(Vector3(side * (lamp.x - 0.03), _ground_y + lamp.y, lamp.z - 0.05), 0.2))
	if Graphics.high_quality or car.is_human:
		var cone := CylinderMesh.new()
		cone.top_radius = 2.6
		cone.bottom_radius = 0.1
		cone.height = 22.0
		cone.radial_segments = 16
		cone.cap_top = false
		cone.cap_bottom = false
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/headlight_beam.gdshader")
		for side in [-1.0, 1.0]:
			var beam := MeshInstance3D.new()
			beam.mesh = cone
			beam.material_override = mat
			beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# Cylinder axis is +Y: tip it forward (-Z) and slightly down, so
			# the beam starts at the lens and comes down toward the road.
			# Flattened (a headlight beam is wider than it is tall) so it
			# doesn't climb above the bonnet.
			var tilt := -PI * 0.5 - 0.05
			var basis := Basis(Vector3.RIGHT, tilt) * Basis.from_scale(Vector3(1.0, 1.0, 0.4))
			var axis := Vector3(0.0, -sin(0.05) * 11.0, -cos(0.05) * 11.0)   # from the tip to the cone's centre
			beam.transform = Transform3D(basis, Vector3(side * lamp.x, _ground_y + lamp.y, lamp.z) + axis)
			add_child(beam)
			_fx_lights.append(beam)
			if "--lampdbg" in OS.get_cmdline_user_args():
				var dot := MeshInstance3D.new()
				var sm := SphereMesh.new()
				sm.radius = 0.04
				sm.height = 0.08
				var dm := StandardMaterial3D.new()
				dm.albedo_color = Color(1, 0, 0)
				dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				dm.no_depth_test = true
				sm.material = dm
				dot.mesh = sm
				dot.position = Vector3(side * lamp.x, _ground_y + lamp.y, lamp.z)
				add_child(dot)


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


## Blue-white sparks that spray all round the body while the car is
## electrocuted, and a flickering light. Only reads Car.shock_time.
func _build_shock_fx() -> void:
	_shock_sparks = _make_sparks()
	_shock_sparks.one_shot = false
	_shock_sparks.explosiveness = 0.0
	_shock_sparks.amount = Graphics.particles(80)
	_shock_sparks.lifetime = 0.35
	_shock_sparks.position = Vector3(0, 0.55, 0)
	var pm := _shock_sparks.process_material as ParticleProcessMaterial
	pm.emission_box_extents = Vector3(1.0, 0.45, 2.0)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 4.0
	pm.initial_velocity_max = 11.0
	pm.gravity = Vector3(0, -6, 0)
	var grad := Gradient.new()
	grad.set_color(0, Color(0.9, 1.0, 1.0, 1))
	grad.set_color(1, Color(0.2, 0.6, 1.0, 0))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	pm.color_ramp = gt
	_shock_light = OmniLight3D.new()
	_shock_light.light_color = Color(0.4, 0.8, 1.0)
	_shock_light.omni_range = 7.0
	_shock_light.position = Vector3(0, 1.0, 0)
	_shock_light.visible = false
	add_child(_shock_light)


func _update_shock() -> void:
	var on := car.shock_time > 0.0
	if _shock_sparks.emitting != on:
		_shock_sparks.emitting = on
	_shock_light.visible = on
	if on:
		_shock_light.light_energy = 2.0 + 4.0 * absf(sin(Time.get_ticks_msec() * 0.09)) * (0.5 + randf())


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
	# Contact shadow only while the wheels touch something.
	if _shadow_mat != null:
		var touching := 1.0 if car.wheels_on > 0 or car.freeze else 0.0
		_shadow_fade = move_toward(_shadow_fade, touching, delta * 6.0)
		_shadow_mat.albedo_color.a = _shadow_fade
		# Sit just above where the tyres actually touch (the suspension
		# compresses at speed, which would sink a fixed patch into the deck).
		var sum := 0.0
		var n := 0
		for i in 4:
			if car.wheel_dist[i] < car.suspension_rest + car.wheel_radius - 0.01:
				sum += car.wheel_dist[i]
				n += 1
		if n > 0:
			_shadow_mi.position.y = Car.WHEEL_MOUNTS[0].y - sum / n + 0.04
	var v := car.vis_velocity()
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

	_update_shock()
	_update_body_motion(delta, fwd_speed, v.length())
	var boosting := car.boosting
	if boosting and not _was_boosting:
		_boost_ignite()
	_was_boosting = boosting
	_boost_glow = move_toward(_boost_glow, 1.0 if boosting else 0.0, delta * 7.0)
	var show_flame := _boost_glow > 0.03
	# Flame length grows with speed and flickers; it also lights up fast at
	# ignition and shrinks away when the boost ends.
	var spd_k := clampf(v.length() / 62.0, 0.0, 1.0)
	var len_now := lerpf(1.5, 2.7, spd_k) * _boost_glow
	for k in _flames.size():
		var f := _flames[k]
		f.visible = show_flame
		if show_flame:
			var l: float = maxf(0.05, len_now * _flame_len[k] * randf_range(0.88, 1.12))
			f.scale = Vector3(1.0, l, 1.0)
			f.position.z = NOZZLE_Z + l * 0.5
			_flame_mats[k].set_shader_parameter("intensity", clampf(_boost_glow * 1.15, 0.0, 1.0))
	for p in _boost_particles:
		p.emitting = boosting if p != _burst else p.emitting
	for t in _boost_trails:
		t.active = boosting
	_exhaust_light.light_energy = _boost_glow * (1.2 + 0.6 * spd_k)
	# The whole car warms up: underglow brightens and the paint picks up a
	# faint flame-coloured sheen while boosting.
	if _under_mat != null:
		# The glow only lies on the floor while the wheels touch it, and
		# brightens with the boost.
		_under_fade = move_toward(_under_fade, 1.0 if (car.wheels_on > 0 or car.freeze) else 0.0, delta * 5.0)
		var vis := _under_base > 0.0 and _under_fade > 0.01 and _under_enabled
		_under_mi.visible = vis
		if vis:
			_under_mat.set_shader_parameter("energy", _under_base * _under_fade * (1.0 + 0.7 * _boost_glow))
			_under_mi.position.y = _shadow_mi.position.y + 0.025
	if _paint_mat != null:
		_paint_mat.emission_enabled = _boost_glow > 0.02
		_paint_mat.emission = _flame_col
		_paint_mat.emission_energy_multiplier = 0.1 * _boost_glow

	if _tag != null:
		var cam := get_viewport().get_camera_3d()
		_tag.visible = cam == null or cam.global_position.distance_to(global_position) > 14.0

	var speed := v.length()
	for t in _trails:
		t.active = fwd_speed > 6.0
	var sonic := speed >= car.supersonic_speed
	for t in _sonic_trails:
		t.active = sonic
	# Drift: glowing tyre marks and sparks while sliding on the ground.
	var drifting := car.in_drift and car.grounded and speed > 12.0
	for t in _treads:
		t.active = drifting
	for sp in _drift_sparks:
		sp.emitting = drifting and speed > 22.0


## Splits meshes whose material is in `mats` (one mesh covering all four
## wheels) into four meshes, one per corner, each keeping only its own
## triangles and vertices. Corners are decided in car space.
func _split_merged_wheels(model: Node, mats: Array) -> void:
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh.get_surface_count() != 1:
			continue
		var mat := m.mesh.surface_get_material(0)
		if mat == null or not (String(mat.resource_name) in mats):
			continue
		var arrays := m.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(verts.size()))
		var to_car := _rel_xform(m)
		var center := to_car * m.mesh.get_aabb().get_center()
		var buckets := [PackedInt32Array(), PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
		for t in range(0, index.size(), 3):
			var cen := to_car * ((verts[index[t]] + verts[index[t + 1]] + verts[index[t + 2]]) / 3.0)
			var q := _corner_index(cen, center)
			buckets[q].append(index[t])
			buckets[q].append(index[t + 1])
			buckets[q].append(index[t + 2])
		for q in 4:
			if buckets[q].is_empty():
				continue
			var part := MeshInstance3D.new()
			part.mesh = _sub_mesh(arrays, buckets[q], mat)
			part.transform = m.transform
			part.name = String(m.name) + "_SPLIT_%d" % q
			m.get_parent().add_child(part)
		m.get_parent().remove_child(m)
		m.queue_free()


## New single-surface mesh holding only the vertices `tri_index` uses.
static func _sub_mesh(arrays: Array, tri_index: PackedInt32Array, mat: Material) -> ArrayMesh:
	var remap := {}
	var order := PackedInt32Array()
	var new_index := PackedInt32Array()
	for vi in tri_index:
		if not remap.has(vi):
			remap[vi] = order.size()
			order.append(vi)
		new_index.append(remap[vi])
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var src_v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var v := PackedVector3Array()
	for vi in order:
		v.append(src_v[vi])
	out[Mesh.ARRAY_VERTEX] = v
	if arrays[Mesh.ARRAY_NORMAL] != null:
		var src_n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var n := PackedVector3Array()
		for vi in order:
			n.append(src_n[vi])
		out[Mesh.ARRAY_NORMAL] = n
	if arrays[Mesh.ARRAY_TANGENT] != null:
		var src_t: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
		var tg := PackedFloat32Array()
		for vi in order:
			for c in 4:
				tg.append(src_t[vi * 4 + c])
		out[Mesh.ARRAY_TANGENT] = tg
	for ch in [Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		if arrays[ch] != null:
			var src_uv: PackedVector2Array = arrays[ch]
			var uv := PackedVector2Array()
			for vi in order:
				uv.append(src_uv[vi])
			out[ch] = uv
	if arrays[Mesh.ARRAY_COLOR] != null:
		var src_c: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var col := PackedColorArray()
		for vi in order:
			col.append(src_c[vi])
		out[Mesh.ARRAY_COLOR] = col
	out[Mesh.ARRAY_INDEX] = new_index
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	am.surface_set_material(0, mat)
	return am


## Yaw (radians) that turns a modelled-steered wheel back to straight ahead.
## Uses the corner's tallest mesh (the tyre, a clean ring): seen from above
## its vertices spread most along the rolling direction, so a 2D
## principal-axis fit about their own mean gives the wheel's heading.
## (Small parts such as wheel bolts sit off the axle and would mislead it.)
## Real steer poses are well under 45 degrees; anything bigger is a
## misread, so the wheel is left as modelled.
func _modelled_steer_correction(group: Array) -> float:
	var best: MeshInstance3D = null
	var best_h := 0.0
	for mi in group:
		var m := mi as MeshInstance3D
		if m.mesh.surface_get_array_len(0) < 50:
			continue
		var h := _local_aabb(m).size.y
		if h > best_h:
			best_h = h
			best = m
	if best == null:
		return 0.0
	var xf := _rel_xform(best)
	var verts: PackedVector3Array = best.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var step := maxi(1, verts.size() / 4000)  # a subsample is plenty
	var mean := Vector3.ZERO
	var count := 0
	for i in range(0, verts.size(), step):
		mean += xf * verts[i]
		count += 1
	mean /= float(count)
	var sxx := 0.0
	var szz := 0.0
	var sxz := 0.0
	for i in range(0, verts.size(), step):
		var p := xf * verts[i] - mean
		sxx += p.x * p.x
		szz += p.z * p.z
		sxz += p.x * p.z
	var phi := 0.5 * atan2(2.0 * sxz, sxx - szz)       # major-axis angle from +X
	var a := atan2(-cos(phi), sin(phi))                 # yaw that maps it onto Z
	a = wrapf(a, -PI * 0.5, PI * 0.5)
	if absf(a) > deg_to_rad(45.0):
		return 0.0
	return a if absf(a) > deg_to_rad(2.0) else 0.0
