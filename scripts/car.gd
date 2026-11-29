class_name Car
extends RigidBody3D
## Arcade rocket car.
##
## Physics model (all in _integrate_forces, 120 Hz physics ticks):
## - Four raycast "wheels" act as spring/damper suspension.
## - Grounded (>= 2 wheels touching): drive force along the ground-projected
##   forward axis, lateral grip removes sideways velocity, yaw rate is steered
##   directly toward a speed-dependent target.
## - Airborne (no wheels touching): pitch / yaw / air-roll steer the local
##   angular velocity toward target rates; boost still pushes along the nose.
## - Jump from the ground, then one extra air jump (double jump) per airtime.
## Controllers (player or AI) only write the in_* intent fields below.

signal jumped(is_double: bool)
signal landed

# --- Suspension -------------------------------------------------------------
@export var suspension_rest := 0.5
@export var wheel_radius := 0.4
@export var spring_strength := 15000.0
@export var spring_damping := 2600.0
@export var downforce := 6.0            ## m/s^2 pushed into the ground when grounded
# --- Driving ----------------------------------------------------------------
@export var max_speed := 42.0           ## m/s without boost (~151 km/h)
@export var accel := 24.0
@export var brake_accel := 34.0
@export var reverse_max := 14.0
@export var coast_decel := 3.0
@export var grip_rate := 14.0           ## 1/s, how fast sideways slip is removed
@export var drift_grip_rate := 2.2
@export var turn_rate := 2.3            ## rad/s peak yaw rate
@export var drift_turn_mult := 1.45
# --- Boost ------------------------------------------------------------------
@export var boost_accel := 24.0
@export var boost_max_speed := 62.0
@export var boost_drain := 30.0         ## meter per second while boosting
@export var boost_recharge := 4.0       ## meter per second while grounded, not boosting
# --- Jumps & air control ----------------------------------------------------
@export var jump_speed := 7.5
@export var double_jump_speed := 7.0
@export var air_pitch_rate := 4.6
@export var air_yaw_rate := 3.2
@export var air_roll_rate := 6.0
@export var air_response := 10.0
@export var air_idle_damp := 1.2

const WHEEL_MOUNTS := [
	Vector3(-0.95, -0.2, -1.35), Vector3(0.95, -0.2, -1.35),
	Vector3(-0.95, -0.2, 1.35), Vector3(0.95, -0.2, 1.35)]
const BOOST_MAX := 100.0

var display_name := "Car"
var body_color := Color.WHITE
var is_human := false
var controller = null  ## PlayerController / AIController (anything with update(car, dt))

# Intent (written by controllers every physics frame)
var in_throttle := 0.0  ## -1..1 (negative = brake / reverse)
var in_steer := 0.0     ## -1..1 (+ = right)
var in_pitch := 0.0     ## -1..1 (+ = nose up)
var in_roll := 0.0      ## -1..1 (+ = roll right)
var in_boost := false
var in_drift := false
var jump_queued := false
var reset_requested := false

# State
var locked := true
var boost := 33.0
var boosting := false
var grounded := false
var wheels_on := 0
var air_jump_available := false
var jump_cooldown := 0.0
var air_time := 0.0
var turtle_timer := 0.0
var jumps_done := 0          ## stats, used by tests
var double_jumps_done := 0

# Race bookkeeping (owned by the race manager)
var track_index := 0
var progress := 0.0
var safe_index := 0
var finished := false
var finish_time := -1.0
var place := 1
var respawns := 0

var _wheel_dist := [0.9, 0.9, 0.9, 0.9]
var _wheel_nodes: Array[Node3D] = []
var _flame: MeshInstance3D
var _flame_mat: StandardMaterial3D
var _pending_reset = null
var _was_grounded := false


func _ready() -> void:
	mass = 1000.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, -0.25, 0)
	contact_monitor = true
	max_contacts_reported = 4
	can_sleep = false
	collision_layer = 2
	collision_mask = 1 | 2
	var pm := PhysicsMaterial.new()
	pm.friction = 0.15
	pm.bounce = 0.05
	physics_material_override = pm
	_build_body()


func _build_body() -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.9, 0.6, 3.9)
	shape.shape = box
	shape.position = Vector3(0, 0.1, 0)
	add_child(shape)

	var paint := StandardMaterial3D.new()
	paint.albedo_color = body_color
	paint.metallic = 0.6
	paint.roughness = 0.3
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.04, 0.05, 0.08)
	dark.metallic = 0.8
	dark.roughness = 0.2
	var glow := StandardMaterial3D.new()
	glow.albedo_color = body_color
	glow.emission_enabled = true
	glow.emission = body_color
	glow.emission_energy_multiplier = 3.0

	_add_box(Vector3(1.9, 0.45, 3.9), Vector3(0, 0.08, 0), paint)          # chassis
	_add_box(Vector3(1.4, 0.42, 1.7), Vector3(0, 0.5, 0.35), dark)          # canopy
	_add_box(Vector3(1.7, 0.22, 0.9), Vector3(0, 0.06, -1.85), paint, -8.0) # nose wedge
	_add_box(Vector3(2.1, 0.08, 0.5), Vector3(0, 0.72, 1.75), dark)        # rear wing
	_add_box(Vector3(0.1, 0.4, 0.4), Vector3(-0.9, 0.5, 1.75), dark)
	_add_box(Vector3(0.1, 0.4, 0.4), Vector3(0.9, 0.5, 1.75), dark)
	_add_box(Vector3(0.25, 0.47, 3.92), Vector3(0, 0.08, 0), glow)         # centre stripe
	_add_box(Vector3(1.95, 0.06, 0.08), Vector3(0, 0.12, 1.96), glow)      # tail light bar

	var tire := StandardMaterial3D.new()
	tire.albedo_color = Color(0.03, 0.03, 0.04)
	tire.roughness = 0.9
	for i in 4:
		var w := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = wheel_radius
		cyl.bottom_radius = wheel_radius
		cyl.height = 0.34
		cyl.radial_segments = 16
		cyl.material = tire
		w.mesh = cyl
		w.rotation_degrees = Vector3(0, 0, 90)
		w.position = WHEEL_MOUNTS[i] + Vector3(0, -suspension_rest, 0)
		add_child(w)
		_wheel_nodes.append(w)

	_flame = MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.22
	cone.height = 1.1
	_flame_mat = StandardMaterial3D.new()
	_flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flame_mat.albedo_color = Color(1.0, 0.55, 0.15)
	_flame_mat.emission_enabled = true
	_flame_mat.emission = Color(1.0, 0.45, 0.1)
	_flame_mat.emission_energy_multiplier = 6.0
	cone.material = _flame_mat
	_flame.mesh = cone
	_flame.rotation_degrees = Vector3(90, 0, 0)  # tip points backwards (+Z)
	_flame.position = Vector3(0, 0.15, 2.5)
	_flame.visible = false
	add_child(_flame)

	if not is_human:
		var label := Label3D.new()
		label.text = display_name
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.position = Vector3(0, 1.9, 0)
		label.font_size = 64
		label.pixel_size = 0.01
		label.modulate = body_color
		label.outline_size = 12
		label.no_depth_test = false
		add_child(label)


func _add_box(size: Vector3, pos: Vector3, mat: Material, pitch_deg := 0.0) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	mi.rotation_degrees.x = pitch_deg
	add_child(mi)


func _physics_process(delta: float) -> void:
	if controller != null:
		controller.update(self, delta)


## Teleports the car (applied safely inside the next physics step).
func respawn(xform: Transform3D, velocity: Vector3) -> void:
	_pending_reset = [xform, velocity]
	respawns += 1
	turtle_timer = 0.0


func add_boost(amount: float) -> void:
	boost = minf(BOOST_MAX, boost + amount)


func speed_kmh() -> float:
	return linear_velocity.length() * 3.6


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var dt := state.step
	if _pending_reset != null:
		state.transform = _pending_reset[0]
		state.linear_velocity = _pending_reset[1]
		state.angular_velocity = Vector3.ZERO
		_pending_reset = null
		return

	var xf := state.transform
	var b := xf.basis.orthonormalized()
	var up := b.y
	var fwd := -b.z
	var com := xf.origin + state.center_of_mass
	var v := state.linear_velocity
	var av := state.angular_velocity
	var space := state.get_space_state()

	# --- Suspension rays ----------------------------------------------------
	var ray_len := suspension_rest + wheel_radius
	wheels_on = 0
	var ground_n := Vector3.ZERO
	for i in 4:
		var mount: Vector3 = xf * WHEEL_MOUNTS[i]
		var q := PhysicsRayQueryParameters3D.create(mount, mount - up * ray_len, 1, [get_rid()])
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			_wheel_dist[i] = ray_len
			continue
		var dist := mount.distance_to(hit.position)
		_wheel_dist[i] = dist
		wheels_on += 1
		ground_n += hit.normal
		var pv := v + av.cross(mount - com)
		var f := (ray_len - dist) * spring_strength - pv.dot(up) * spring_damping
		if f > 0.0:
			state.apply_force(up * f, mount - xf.origin)

	grounded = wheels_on >= 2 and jump_cooldown <= 0.15
	var gfrac := wheels_on / 4.0
	jump_cooldown = maxf(0.0, jump_cooldown - dt)

	if grounded:
		ground_n = ground_n.normalized()
		var fwd_g := (fwd - ground_n * fwd.dot(ground_n)).normalized()
		var right_g := fwd_g.cross(ground_n)
		var fwd_speed := v.dot(fwd_g)
		air_time = 0.0
		if not _was_grounded:
			landed.emit()

		# Lateral grip (central force: no roll torque, steering owns yaw).
		var grip := drift_grip_rate if (in_drift and not locked) else grip_rate
		v -= right_g * v.dot(right_g) * minf(1.0, grip * dt) * gfrac

		# Longitudinal drive / brake / coast.
		var a := 0.0
		var throttle := 0.0 if locked else in_throttle
		if locked:
			a = -fwd_speed * 8.0
		elif throttle > 0.05:
			if fwd_speed < -0.5:
				a = brake_accel * throttle
			else:
				a = accel * throttle * clampf((max_speed - fwd_speed) / 6.0, 0.0, 1.0)
		elif throttle < -0.05:
			if fwd_speed > 0.5:
				a = brake_accel * throttle
			else:
				a = accel * 0.7 * throttle * clampf((reverse_max + fwd_speed) / 4.0, 0.0, 1.0)
		else:
			a = -signf(fwd_speed) * minf(coast_decel, absf(fwd_speed) / dt)
		if fwd_speed > max_speed and not (in_boost and boost > 0.0):
			a = minf(a, -(fwd_speed - max_speed) * 0.8)
		v += fwd_g * a * dt * gfrac
		v -= ground_n * downforce * dt

		# Steering: drive yaw rate toward a speed-dependent target.
		var steer := 0.0 if locked else in_steer
		var spd := absf(fwd_speed)
		var rate := turn_rate * clampf(spd / 6.0, 0.0, 1.0) * lerpf(1.0, 0.55, clampf((spd - 20.0) / 40.0, 0.0, 1.0))
		if in_drift and not locked:
			rate *= drift_turn_mult
		var dir_sign := 1.0 if fwd_speed >= -0.5 else -1.0
		var target_yaw := -steer * rate * dir_sign
		var cur_yaw := av.dot(ground_n)
		av += ground_n * (target_yaw - cur_yaw) * minf(1.0, 12.0 * dt)
		# Settle pitch/roll wobble a little while planted.
		var tilt := av - ground_n * av.dot(ground_n)
		av -= tilt * minf(1.0, 3.0 * dt) * gfrac
	elif wheels_on == 0:
		air_time += dt
		# Air control: pitch (X), yaw (Y), air roll (Z) in local space.
		var lav := b.transposed() * av
		var tgt := Vector3(in_pitch * air_pitch_rate, -in_steer * air_yaw_rate, -in_roll * air_roll_rate)
		var inputs := [in_pitch, in_steer, in_roll]
		var k := minf(1.0, air_response * dt)
		var idle := exp(-air_idle_damp * dt)
		for axis in 3:
			if locked or absf(inputs[axis]) < 0.05:
				lav[axis] *= idle
			else:
				lav[axis] = lerpf(lav[axis], tgt[axis], k)
		av = b * lav
	_was_grounded = grounded

	# --- Boost ----------------------------------------------------------------
	boosting = in_boost and boost > 0.0 and not locked
	if boosting:
		boost = maxf(0.0, boost - boost_drain * dt)
		if v.dot(fwd) < boost_max_speed:
			v += fwd * boost_accel * dt
	elif grounded and not locked:
		boost = minf(BOOST_MAX, boost + boost_recharge * dt)

	# --- Jump / double jump ---------------------------------------------------
	if grounded and jump_cooldown <= 0.0:
		air_jump_available = true
	if jump_queued:
		jump_queued = false
		if not locked:
			if grounded and jump_cooldown <= 0.0:
				v += up * jump_speed
				jump_cooldown = 0.3
				air_jump_available = true
				jumps_done += 1
				jumped.emit(false)
			elif not grounded and air_jump_available:
				var dir := up + Vector3.UP
				dir = Vector3.UP if dir.length() < 0.3 else dir.normalized()
				var along := v.dot(dir)
				if along < 0.0:
					v -= dir * along
				v += dir * double_jump_speed
				air_jump_available = false
				double_jumps_done += 1
				jumped.emit(true)

	# --- Turtle recovery (stuck on roof/side) ---------------------------------
	if up.dot(Vector3.UP) < 0.3 and wheels_on < 2 and state.get_contact_count() > 0 and v.length() < 8.0:
		turtle_timer += dt
	else:
		turtle_timer = 0.0
	if turtle_timer > 1.2:
		turtle_timer = 0.0
		var flat := Vector3(fwd.x, 0.0, fwd.z)
		if flat.length() < 0.1:
			flat = Vector3(up.x, 0.0, up.z)
		if flat.length() < 0.1:
			flat = Vector3.FORWARD
		state.transform = Transform3D(Basis.looking_at(flat.normalized(), Vector3.UP), xf.origin + Vector3.UP * 1.5)
		v = Vector3.ZERO
		av = Vector3.ZERO

	state.linear_velocity = v
	state.angular_velocity = av


func _process(delta: float) -> void:
	for i in 4:
		var w := _wheel_nodes[i]
		var target_y: float = WHEEL_MOUNTS[i].y - (_wheel_dist[i] - wheel_radius)
		w.position.y = lerpf(w.position.y, target_y, minf(1.0, 25.0 * delta))
	_flame.visible = boosting
	if boosting:
		var s := randf_range(0.8, 1.25)
		_flame.scale = Vector3(1.0, s, 1.0)
