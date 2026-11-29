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


const MODEL_PATH := "res://assets/models/golf_gti.glb"
const MODEL_UNITS_TO_M := 100.0     ## the glTF nests two 0.01 scales (cm -> m)
const MODEL_WHEELBASE := 2.614      ## metres, measured from the model
const MODEL_WHEEL_RADIUS := 0.336   ## metres, measured from the model
const MODEL_LENGTH := 4.255         ## metres, measured from the model
## Interior parts hidden on LOW graphics to save draw calls.
const INTERIOR_PARTS := ["SEAT", "PEDAL", "STEERING", "SHIFTER", "GEAR", "INTERIOR", "DOOR_PANEL"]
const CORNERS := ["FL", "FR", "BL", "BR"]

static var _model_scene: PackedScene

var _model_scale := 1.0
var _ground_y := -0.84


## Places the shared car model (2013 VW Golf Design Vision GTI by Ddiaz
## Design, CC BY-NC-SA 4.0 — see CREDITS.md) and recolours its paint.
func _build_body() -> void:
	if _model_scene == null:
		_model_scene = load(MODEL_PATH)
	var physics_wheelbase := absf(Car.WHEEL_MOUNTS[0].z - Car.WHEEL_MOUNTS[2].z)
	_model_scale = physics_wheelbase / MODEL_WHEELBASE
	# Height of the model's ground plane in car space with the suspension at rest.
	var ray_len := car.suspension_rest + car.wheel_radius
	var g: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	var rest_dist := ray_len - (car.mass * g / 4.0) / car.spring_strength
	var phys_wheel_center: float = Car.WHEEL_MOUNTS[0].y - (rest_dist - car.wheel_radius)
	_ground_y = phys_wheel_center - car.wheel_radius  # tyres touch the same ground as the rays

	var model_root := Node3D.new()
	model_root.name = "Model"
	# The model faces +Z; cars drive toward -Z, so turn it around.
	model_root.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * MODEL_UNITS_TO_M * _model_scale), Vector3(0, _ground_y, 0))
	add_child(model_root)
	var model := _model_scene.instantiate()
	model_root.add_child(model)
	_recolor(model)
	_rig_wheels(model)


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
	# The model's red pinstripe trim becomes glowing neon trim in the car colour.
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
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var interior := false
		for part in INTERIOR_PARTS:
			if String(m.get_parent().name).begins_with(part):
				interior = true
		if interior and not Graphics.high_quality:
			m.visible = false
		# Only large exterior panels cast shadows; this roughly halves the
		# shadow-pass draw calls for a 274-part model.
		var size := _local_aabb(m).size
		if interior or maxf(size.x, maxf(size.y, size.z)) < 0.8:
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for si in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(si)
			if mat == null:
				continue
			match mat.resource_name:
				"body_livery_metal_damage":  # main body panels (white on the original)
					m.set_surface_override_material(si, paint)
				"paint_colour":              # red pinstripes / trim on the original
					m.set_surface_override_material(si, trim)
				"wheel_paint_damage_chrome":
					m.set_surface_override_material(si, rims)


## The model's wheel, brake-disc and hub meshes are authored around the
## model origin. Re-parent each corner under a pivot at its wheel centre so
## it can steer (pivot Y) and spin (child X) like the physics wheels.
func _rig_wheels(model: Node) -> void:
	_wheel_steer.resize(4)
	_wheel_spin.resize(4)
	_wheel_rest_y.resize(4)
	for corner in CORNERS:
		var parts: Array[Node3D] = []
		for prefix in ["WHEEL_", "DISC_", "HUB_"]:
			var n := model.find_child(prefix + corner + "Shape", true, false) as Node3D
			if n != null:
				parts.append(n)
		if parts.is_empty():
			continue
		var center := _local_aabb(parts[0]).get_center()
		# Map to the physics wheel with the same side and axle.
		var idx := (0 if center.z < 0.0 else 2) + (0 if center.x < 0.0 else 1)
		var steer := Node3D.new()
		steer.position = center
		add_child(steer)
		var spin := Node3D.new()
		steer.add_child(spin)
		for part in parts:
			var rel := _rel_xform(part)
			part.get_parent().remove_child(part)
			spin.add_child(part)
			part.transform = Transform3D(Basis(), -center) * rel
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
	_spin_angle = fmod(_spin_angle - fwd_speed / (MODEL_WHEEL_RADIUS * _model_scale) * delta, TAU)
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
