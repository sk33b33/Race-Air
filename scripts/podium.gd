class_name Podium
extends Node3D
## Victory podium shown after a race: a floating neon platform beside the
## start straight with three stepped blocks, the top three cars on it,
## confetti, and an orbiting camera. Visual only; the race manager freezes
## and places the cars.

const STEPS := [[0.0, 2.2, Neon.AMBER], [-4.6, 1.5, Neon.CYAN], [4.6, 0.9, Neon.PINK]]  ## x, height, colour

var camera: ChaseCamera
var _t := 0.0
var _active := false
var _confetti: GPUParticles3D
var _hidden: Array = []
var _trophy: Node3D


func build(track: Track) -> void:
	# Beside the start straight, to the right of the road, floating.
	var i := track.wrapi_idx(6)
	var base := track.point(i) + track.right(i) * (Track.WIDTH * 0.5 + 22.0) + Vector3.UP * 3.0
	global_position = base
	# Face the podium toward the road (its +Z looks at the track).
	look_at(base - track.right(i), Vector3.UP)
	rotate_object_local(Vector3.UP, PI)
	var deck := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 10.0
	cm.bottom_radius = 9.2
	cm.height = 0.6
	cm.radial_segments = 48
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.03, 0.035, 0.07)
	dm.metallic = 0.8
	dm.roughness = 0.15
	cm.material = dm
	deck.mesh = cm
	deck.position.y = -0.3
	add_child(deck)
	var rim := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 9.95
	tm.outer_radius = 10.15
	tm.rings = 64
	tm.ring_segments = 6
	tm.material = _glow(Neon.VIOLET, 2.5)
	rim.mesh = tm
	add_child(rim)
	for k in STEPS.size():
		var st: Array = STEPS[k]
		var block := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(4.2, st[1], 4.4)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.04, 0.05, 0.1)
		mat.metallic = 0.7
		mat.roughness = 0.2
		mat.rim_enabled = true
		mat.rim = 0.6
		bm.material = mat
		block.mesh = bm
		block.position = Vector3(st[0], st[1] * 0.5, 0)
		add_child(block)
		# Glowing top edge and the place number on the front.
		var edge := MeshInstance3D.new()
		var em := BoxMesh.new()
		em.size = Vector3(4.3, 0.08, 4.5)
		em.material = _glow(st[2], 1.4)
		edge.mesh = em
		edge.position = Vector3(st[0], st[1], 0)
		add_child(edge)
		var num := Label3D.new()
		num.text = str(k + 1)
		num.font_size = 160
		num.pixel_size = 0.006
		num.modulate = st[2]
		num.outline_size = 0
		num.position = Vector3(st[0], st[1] * 0.5, 2.25)
		add_child(num)
	_trophy = _make_trophy()
	_trophy.position = Vector3(0, STEPS[0][1] + 3.6, 0)
	_trophy.visible = false
	add_child(_trophy)
	_confetti = _make_confetti()
	add_child(_confetti)
	visible = false


func _glow(c: Color, e: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = e
	return m


## A golden cup: base, stem, bowl and two handles (original shapes).
func _make_trophy() -> Node3D:
	var root := Node3D.new()
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(1.0, 0.78, 0.3)
	gold.metallic = 1.0
	gold.roughness = 0.18
	gold.emission_enabled = true
	gold.emission = Color(1.0, 0.7, 0.2)
	gold.emission_energy_multiplier = 0.6
	var parts := [
		[CylinderMesh.new(), Vector3(0, 0.0, 0), [0.55, 0.65, 0.3]],     # base
		[CylinderMesh.new(), Vector3(0, 0.45, 0), [0.1, 0.16, 0.6]],     # stem
		[CylinderMesh.new(), Vector3(0, 1.15, 0), [0.75, 0.25, 0.9]],    # bowl
	]
	for pdef in parts:
		var cm: CylinderMesh = pdef[0]
		cm.top_radius = pdef[2][0]
		cm.bottom_radius = pdef[2][1]
		cm.height = pdef[2][2]
		cm.radial_segments = 32
		cm.material = gold
		var mi := MeshInstance3D.new()
		mi.mesh = cm
		mi.position = pdef[1]
		root.add_child(mi)
	for side in [-1.0, 1.0]:
		var tm := TorusMesh.new()
		tm.inner_radius = 0.22
		tm.outer_radius = 0.32
		tm.material = gold
		var h := MeshInstance3D.new()
		h.mesh = tm
		h.position = Vector3(0.78 * side, 1.2, 0)
		h.rotation_degrees = Vector3(90, 0, 0)
		root.add_child(h)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.8, 0.4)
	light.light_energy = 3.0
	light.omni_range = 8.0
	light.position = Vector3(0, 1.5, 1.5)
	root.add_child(light)
	return root


func show_trophy(on: bool) -> void:
	_trophy.visible = on


func _make_confetti() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = Graphics.particles(260)
	p.lifetime = 4.0
	p.emitting = false
	p.visibility_aabb = AABB(Vector3(-14, -4, -14), Vector3(28, 24, 28))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(7, 0.5, 4)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 35.0
	pm.initial_velocity_min = 5.0
	pm.initial_velocity_max = 9.0
	pm.gravity = Vector3(0, -4.0, 0)
	pm.damping_min = 1.0
	pm.damping_max = 2.0
	pm.angular_velocity_min = -360.0
	pm.angular_velocity_max = 360.0
	pm.angle_min = 0.0
	pm.angle_max = 360.0
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
	g.colors = PackedColorArray([Neon.CYAN, Neon.PINK, Neon.AMBER, Neon.LIME, Neon.VIOLET])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_initial_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.22, 0.12)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.emission_enabled = true
	m.emission_energy_multiplier = 1.5
	q.material = m
	p.draw_pass_1 = q
	p.position = Vector3(0, 3.0, 0)
	return p


## Puts the top three cars on the blocks (others hidden) and starts the show.
func show_podium(cars_by_place: Array, cam: ChaseCamera) -> void:
	camera = cam
	visible = true
	_active = true
	_t = 0.0
	_hidden.clear()
	for k in cars_by_place.size():
		var c: Car = cars_by_place[k]
		c.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		c.freeze = true
		c.collision_layer = 0
		c.collision_mask = 0
		c.controller = null
		c.locked = true
		c.boosting = false
		c.in_drift = false
		c.wheels_on = 4
		c.visual_velocity = Vector3.ZERO
		if k < 3:
			var st: Array = STEPS[k]
			var top := global_transform * Vector3(st[0], st[1] + 0.86, 0.0)
			# Angled a little toward the front, like a showroom.
			var face := global_transform.basis * Vector3(0.35 * signf(-st[0]) if k > 0 else 0.0, 0, 1).normalized()
			c.global_transform = Transform3D(Basis.looking_at(face, Vector3.UP), top)   # nose toward the camera
			c.reset_physics_interpolation()
		else:
			c.visible = false
			_hidden.append(c)
	_confetti.restart()
	_confetti.emitting = true
	camera.fixed = true


func hide_podium() -> void:
	_active = false
	visible = false
	_confetti.emitting = false
	_trophy.visible = false
	for c in _hidden:
		if is_instance_valid(c):
			c.visible = true
	_hidden.clear()


func is_active() -> bool:
	return _active


func _process(delta: float) -> void:
	if not _active or camera == null:
		return
	_t += delta
	# Slow orbit in front of the podium, gently rising.
	var ang := sin(_t * 0.18) * 0.6
	var local := Vector3(sin(ang) * 18.0, 5.0 + sin(_t * 0.3) * 0.8, cos(ang) * 18.0)
	camera.global_position = global_transform * local
	# Aim right of centre so the podium sits in the left of the frame,
	# clear of the results panel on the right.
	camera.look_at(global_transform * Vector3(0, 2.0, 0) + camera.global_transform.basis.x * 4.5, Vector3.UP)
	camera.fov = 52.0
	if _trophy.visible:
		_trophy.rotate_y(delta * 0.8)
	if _t > 6.0 and fmod(_t, 8.0) < delta:
		_confetti.restart()
