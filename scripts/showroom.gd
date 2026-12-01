class_name Showroom
extends Node3D
## Floating neon turntable above the track infield with every roster car on
## it. Swipe (drag) to spin the carousel; it keeps spinning with momentum,
## loses energy to friction, and once slow a spring locks the nearest car
## into the centre slot. Arrow keys / d-pad step one car at a time.
##
## Carousel model: `angle` (rad) is the turntable rotation. Car i sits at
## i * step around the circle; it is in front (facing the camera) when
## angle == -i * step. Positive angle moves the front car to screen-right.

signal selected_changed(index: int)
signal locked(index: int)            ## the carousel settled on a car

const CENTER := Vector3(95, 20, -80)
const VIEW_DIR := Vector3(1.0, 0.0, 0.3)   ## from turntable centre toward the camera
const RADIUS := 6.5
const CAR_YAW := 35.0                       ## degrees: show cars three-quarter on

@export var drag_sensitivity := 0.0045      ## rad per pixel (at 900 px viewport height)
@export var friction := 1.6                 ## 1/s: exponential spin decay while coasting
@export var max_spin := 14.0                ## rad/s
@export var snap_speed := 2.2               ## below this the spring takes over
@export var lock_decel := 2.0               ## rad/s^2: braking profile used to glide into the slot
@export var lock_response := 7.0            ## rad/s^2: how quickly speed follows that profile
@export var nudge_speed := 3.5              ## rad/s cap for ◀ ▶ / arrow-key steps
@export var nudge_decel := 5.0              ## rad/s^2: firmer braking profile for steps
@export var camera_sway_up := 0.04          ## m: idle camera drift, vertical
@export var camera_sway_side := 0.07        ## m: idle camera drift, sideways

var camera: ChaseCamera
var active := false
var angle := 0.0
var spin := 0.0
var selected := 0
var cars: Array[Car] = []

var _pivot: Node3D
var _step := TAU / 4.0
var _dragging := false
var _last_motion_ms := 0
var _goto_slot := -9999          ## keyboard target (slot units), or -9999 for free spin
var _lock_slot := -9999          ## slot chosen when the coasting spin got slow enough to lock
var _pads: Array[MeshInstance3D] = []
var _pad_mats: Array[ShaderMaterial] = []
var _time := 0.0
var _sway_off := false   ## Camera FX off: hold the camera perfectly still


func _ready() -> void:
	position = CENTER
	_pivot = Node3D.new()
	add_child(_pivot)
	_step = TAU / CarRoster.ENTRIES.size()
	_build_stage()
	_build_cars()
	_update_pivot()


# --------------------------------------------------------------------- stage --

func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


func _build_stage() -> void:
	var deck_mat := StandardMaterial3D.new()
	deck_mat.albedo_color = Color(0.03, 0.035, 0.06)
	deck_mat.metallic = 0.85
	deck_mat.roughness = 0.12
	# Rotating deck (child of the pivot so it turns with the cars).
	var deck := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = RADIUS + 3.4
	dm.bottom_radius = RADIUS + 3.2
	dm.height = 0.5
	dm.radial_segments = 64
	dm.material = deck_mat
	deck.mesh = dm
	deck.position = Vector3(0, -0.85, 0)
	_pivot.add_child(deck)
	for k in 12:  # glowing spokes so the spin reads clearly
		var spoke := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.08, 0.02, RADIUS + 3.0)
		bm.material = _emissive(Neon.CYAN if k % 2 == 0 else Neon.PINK, 2.0)
		spoke.mesh = bm
		var a := TAU * k / 12.0 + _step * 0.5
		spoke.transform = Transform3D(Basis(Vector3.UP, a), Vector3(sin(a), 0, cos(a)) * (RADIUS + 3.0) * 0.5 + Vector3(0, -0.59, 0))
		_pivot.add_child(spoke)
	# Static rim rings and underside.
	for ring in [[RADIUS + 3.45, Neon.CYAN, 2.0, -0.6], [RADIUS + 3.0, Neon.PINK, 1.8, -1.05]]:
		var t := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = ring[0] - 0.05
		tm.outer_radius = ring[0] + 0.05
		tm.rings = 96
		tm.ring_segments = 8
		tm.material = _emissive(ring[1], ring[2])
		t.mesh = tm
		t.position = Vector3(0, ring[3], 0)
		add_child(t)
	var base := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = RADIUS + 3.0
	cm.bottom_radius = 2.0
	cm.height = 5.0
	cm.radial_segments = 48
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.03, 0.03, 0.06)
	base_mat.metallic = 0.7
	base_mat.roughness = 0.3
	cm.material = base_mat
	base.mesh = cm
	base.position = Vector3(0, -3.6, 0)
	add_child(base)
	var beam := MeshInstance3D.new()   # light beam under the floating stage
	var bmesh := CylinderMesh.new()
	bmesh.top_radius = 1.6
	bmesh.bottom_radius = 5.0
	bmesh.height = 50.0
	var beam_mat := StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam_mat.albedo_color = Color(Neon.VIOLET, 0.08)
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	bmesh.material = beam_mat
	beam.mesh = bmesh
	beam.position = Vector3(0, -31.0, 0)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)
	# Spotlight on the front slot (fixed in the world, not rotating).
	var front := VIEW_DIR.normalized() * RADIUS
	var spot := SpotLight3D.new()
	spot.position = front + Vector3(0, 10, 0)
	spot.rotation_degrees = Vector3(-90, 0, 0)
	spot.spot_angle = 22.0
	spot.spot_range = 16.0
	spot.light_energy = 3.5
	spot.light_color = Color(0.85, 0.9, 1.0)
	spot.shadow_enabled = true
	spot.light_specular = 0.0    # lights the car without a mirror hotspot on the glossy turntable
	add_child(spot)
	var fill := OmniLight3D.new()
	fill.position = front + VIEW_DIR.normalized() * 6.0 + Vector3(0, 3, 0)
	fill.omni_range = 14.0
	fill.light_energy = 2.0
	fill.light_color = Color(0.7, 0.8, 1.0)
	fill.light_specular = 0.2
	add_child(fill)


func _build_cars() -> void:
	for i in CarRoster.ENTRIES.size():
		var a := i * _step
		var outward := Vector3(sin(a), 0.0, cos(a))
		# Glowing pad under each slot.
		var pad := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 2.9
		pm.bottom_radius = 2.9
		pm.height = 0.04
		pm.radial_segments = 48
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/showroom_pad.gdshader")
		mat.set_shader_parameter("idle_color", Neon.CYAN)
		mat.set_shader_parameter("front_color", Neon.PINK)
		mat.set_shader_parameter("radius", 2.9)
		pm.material = mat
		pad.mesh = pm
		pad.position = outward * RADIUS + Vector3(0, -0.58, 0)
		_pivot.add_child(pad)
		_pads.append(pad)
		_pad_mats.append(mat)
		# Display car.
		var car := Car.new()
		car.model_index = i
		car.is_human = true              # no name tag; gets headlights
		car.body_color = Profile.paint_for(i)
		car.name = "Display_%s" % CarRoster.get_entry(i)["id"]
		car.transform = Transform3D(Basis.looking_at(outward.rotated(Vector3.UP, deg_to_rad(CAR_YAW))), outward * RADIUS + Vector3(0, 0.26, 0))
		_pivot.add_child(car)
		car.make_display()
		car.visuals.apply_style(CarStyle.colors_for(i))
		cars.append(car)


# -------------------------------------------------------------------- control --

## Puts the showroom camera in charge and shows `index` in front.
func activate(cam: ChaseCamera, index: int) -> void:
	camera = cam
	active = true
	camera.target = null
	camera.fixed = true
	camera.fov = 50.0
	select_immediately(index)


func deactivate() -> void:
	active = false
	_dragging = false
	if camera != null:
		camera.fixed = false


func select_immediately(index: int) -> void:
	angle = -index * _step
	spin = 0.0
	_goto_slot = -9999
	_lock_slot = -9999
	selected = posmod(index, CarRoster.ENTRIES.size())
	_update_pivot()


## Brings the next (+1) or previous (-1) car to the centre with the snap
## spring. Next car comes in from the right, i.e. the carousel turns left.
func nudge(direction: int) -> void:
	var cur := roundi(angle / _step) if _goto_slot == -9999 else _goto_slot
	_goto_slot = cur - direction
	_lock_slot = -9999
	_dragging = false


func apply_style(index: int) -> void:
	if index >= 0 and index < cars.size():
		cars[index].visuals.apply_style(CarStyle.colors_for(index))


func set_paint(index: int, col: Color) -> void:
	if index >= 0 and index < cars.size():
		cars[index].visuals.set_paint_color(col)


func _unhandled_input(event: InputEvent) -> void:
	if not active or BindingEditor.is_open or TrackSelect.is_open:
		return
	# Mouse events also arrive for touches (Godot emulates mouse from touch).
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		_goto_slot = -9999
		_lock_slot = -9999
		if event.pressed:
			spin = 0.0
			_last_motion_ms = Time.get_ticks_msec()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _dragging:
		var scale := 900.0 / maxf(1.0, get_viewport().get_visible_rect().size.y)
		var d: float = event.relative.x * drag_sensitivity * scale
		angle += d
		var now := Time.get_ticks_msec()
		var dt := maxf(0.004, (now - _last_motion_ms) / 1000.0)
		_last_motion_ms = now
		spin = lerpf(spin, clampf(d / dt, -max_spin, max_spin), 0.5)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_left") or event.is_action_pressed("steer_left"):
		nudge(-1)
	elif event.is_action_pressed("ui_right") or event.is_action_pressed("steer_right"):
		nudge(1)


## Advances the carousel; also used directly by the headless carousel test.
func step_physics(dt: float) -> void:
	if _dragging:
		# Holding still bleeds off the fling speed so a pause-then-release
		# doesn't launch the carousel.
		if Time.get_ticks_msec() - _last_motion_ms > 60:
			spin *= exp(-14.0 * dt)
	elif _goto_slot != -9999:
		if _approach(_goto_slot * _step, nudge_speed, dt, nudge_decel, 14.0):
			_goto_slot = -9999
			locked.emit(posmod(-roundi(angle / _step), cars.size()))
	elif _lock_slot == -9999 and spin == 0.0 and _on_slot():
		pass   # at rest on a car: nothing to do (and no repeated lock signal)
	else:
		if _lock_slot == -9999:
			spin *= exp(-friction * dt)      # energy loss while coasting
			if absf(spin) < snap_speed:
				# Slow enough: lock onto the slot nearest to where friction
				# alone would bring the carousel to rest (angle + spin/friction).
				_lock_slot = roundi((angle + spin / friction) / _step)
		if _lock_slot != -9999:
			if _approach(_lock_slot * _step, snap_speed, dt, lock_decel, lock_response):
				_lock_slot = -9999
				locked.emit(posmod(-roundi(angle / _step), cars.size()))
		else:
			angle += spin * dt
	var sel := posmod(-roundi(angle / _step), cars.size())
	if sel != selected:
		selected = sel
		selected_changed.emit(selected)


## True while the carousel is spinning freely and only losing energy.
func is_coasting() -> bool:
	return not _dragging and _goto_slot == -9999 and _lock_slot == -9999 and absf(spin) > 0.01


## Glides toward `target` at the speed it could still brake from
## (sqrt(2 * decel * distance), capped), so it never overshoots or
## speeds up past `cap`. Returns true once locked exactly on target.
func _approach(target: float, cap: float, dt: float, decel: float, response: float) -> bool:
	var d := target - angle
	var want := signf(d) * minf(sqrt(2.0 * decel * absf(d)), cap)
	spin = move_toward(spin, want, response * dt)
	angle += spin * dt
	if absf(target - angle) < 0.002 and absf(spin) < 0.15:
		angle = target   # the "click" into the slot
		spin = 0.0
		return true
	return false


## True when the turntable sits exactly on a car slot.
func _on_slot() -> bool:
	return absf(angle - roundf(angle / _step) * _step) < 1e-6


func is_settled() -> bool:
	return not _dragging and _goto_slot == -9999 and _lock_slot == -9999 and absf(spin) < 0.01 \
			and absf(angle - roundf(angle / _step) * _step) < 0.001


## Carousel motion runs on the fixed physics tick, so it behaves the same at
## any frame rate (and matches the headless carousel test).
func _physics_process(delta: float) -> void:
	step_physics(delta)
	_update_pivot()


func _process(delta: float) -> void:
	_time += delta
	if active and camera != null:
		_sway_off = not Profile.camera_fx
		var d := VIEW_DIR.normalized()
		# A very slow, small drift keeps the shot alive without reading as shake.
		var sway := (Vector3(0, sin(_time * 0.25), 0) * camera_sway_up + d.cross(Vector3.UP) * sin(_time * 0.17) * camera_sway_side) if not _sway_off else Vector3.ZERO
		camera.global_position = global_position + d * (RADIUS + 8.8) + Vector3(0, 2.4, 0) + sway
		camera.look_at(global_position + d * RADIUS + Vector3(0, 0.55, 0), Vector3.UP)


func _update_pivot() -> void:
	var base_yaw := atan2(VIEW_DIR.x, VIEW_DIR.z)
	_pivot.rotation.y = base_yaw + angle
	# Light up the pad closest to the front slot.
	for i in _pads.size():
		var rel := wrapf(i * _step + angle, -PI, PI)
		var front := clampf(1.0 - absf(rel) / (_step * 0.6), 0.0, 1.0)
		_pad_mats[i].set_shader_parameter("front", front)
