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
signal landed(air_time: float)  ## emitted on touchdown after real airtime
signal shocked(seconds: float)   ## an electric orb hit this car
signal magnetized(seconds: float) ## a magnetic tile pulled this car to the ceiling
signal boost_collected          ## a boost pad refilled the meter
signal warped                   ## went through a wormhole
signal respawned                ## teleported back onto the track

# --- Suspension -------------------------------------------------------------
@export var suspension_rest := 0.5
@export var wheel_radius := 0.4
@export var spring_strength := 15000.0
@export var spring_damping := 2600.0
@export var downforce := 6.0            ## m/s^2 pushed into the ground when grounded
@export var inverted_downforce := 8.0   ## extra m/s^2 while the road is tilted past vertical (ceiling runs)
@export var beach_time := 0.35          ## s resting on the chassis (no wheel contact) before a pop
@export var beach_pop := 4.5            ## m/s upward pop that frees a beached car
@export var stick_time := 0.3           ## s that surface gravity persists after losing contact
@export var align_rate := 22.0          ## rad/s per rad: how hard the chassis aligns to the road normal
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
# --- Flips (second jump with a direction) ------------------------------------
@export var flip_time := 0.6            ## s for one full rotation
@export var flip_push := 6.5            ## m/s added in the flip direction
@export var flip_lift := 2.0            ## m/s upward (falling speed is cancelled)
# --- Demolition -------------------------------------------------------------
@export var supersonic_speed := 55.0    ## m/s (~198 km/h): above this a hit demolishes

const WHEEL_MOUNTS := [
	Vector3(-0.95, -0.2, -1.35), Vector3(0.95, -0.2, -1.35),
	Vector3(-0.95, -0.2, 1.35), Vector3(0.95, -0.2, 1.35)]
const BOOST_MAX := 100.0

var display_name := "Car"
var body_color := Color.WHITE
var model_index := 0   ## CarRoster entry used for this car's body (visual only)
var is_human := false
var controller = null  ## PlayerController / AIController (anything with update(car, dt))

# Intent (written by controllers every physics frame)
var in_throttle := 0.0  ## -1..1 (negative = brake / reverse)
var in_steer := 0.0     ## -1..1 (+ = right)
var in_pitch := 0.0     ## -1..1 (+ = nose up)
var in_roll := 0.0      ## -1..1 (+ = roll right)
var in_boost := false
var in_drift := false
var in_flip := Vector2.ZERO  ## second-jump flip direction (x = right, y = forward); zero = double jump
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
var _beach_timer := 0.0
var jumps_done := 0          ## stats, used by tests
var visual_velocity := Vector3.INF  ## replays: velocity for visuals while the body is frozen
var double_jumps_done := 0
var flips_done := 0
var demolished := false      ## exploded, waiting to respawn (race manager)
var shock_time := 0.0        ## s left of being electrocuted (no control, heavy slow-down)
var shocks_taken := 0        ## stats, used by tests
var magnet_time := 0.0       ## s left held by a magnetic trap: pulled up to the ceiling, controls reversed
var magnet_release := 0.0    ## s after release spent turning right-way-up while falling
var controls_reversed := false
var magnet_heading := Vector3.ZERO   ## set by the trap: road direction (horizontal) the lift is guided along
var _magnet_dir := Vector3.FORWARD   ## horizontal heading when grabbed (keeps the lift straight)
var magnets_taken := 0
var _flip_timer := 0.0
var _flip_rate := Vector3.ZERO   ## local angular velocity held during a flip

# Race bookkeeping (owned by the race manager)
var track_index := 0
var progress := 0.0
var safe_index := 0
var finished := false
var finish_time := -1.0
var place := 1
var respawns := 0

var wheel_dist := [0.9, 0.9, 0.9, 0.9]  ## per-wheel ray hit distance (read by visuals)
var visuals: CarVisuals
var _pending_reset = null
var warping := false         ## a wormhole jump is queued (the race manager skips progress updates)
var _was_grounded := false
var _gravity := 9.8
var gravity_mul := 1.0     ## set by the race manager (low gravity in space zones)
var _last_ground_n := Vector3.UP
var _prev_ground_n := Vector3.UP
var _since_ground := 10.0
var _smooth_n := Vector3.UP   ## low-passed road normal (raw ray normals jitter on twisted road)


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
	# Gravity is applied in _integrate_forces: toward the road surface while
	# driving (so loops and the corkscrew hold you), world-down when airborne.
	_gravity = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	gravity_scale = 0.0
	_build_body()


func _build_body() -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.9, 0.6, 3.9)
	shape.shape = box
	shape.position = Vector3(0, 0.1, 0)
	add_child(shape)
	visuals = CarVisuals.new()
	visuals.car = self
	add_child(visuals)


func _physics_process(delta: float) -> void:
	if controller != null:
		controller.update(self, delta)
	if shock_time > 0.0:
		# Electrocuted: the driver has no say (the slow-down is in
		# _integrate_forces).
		shock_time = maxf(0.0, shock_time - delta)
		in_throttle = 0.0
		in_steer = 0.0
		in_pitch = 0.0
		in_roll = 0.0
		in_boost = false
		in_flip = Vector2.ZERO
		jump_queued = false
	controls_reversed = false
	if magnet_time > 0.0:
		magnet_time = maxf(0.0, magnet_time - delta)
		if magnet_time <= 0.0:
			end_magnet()
		elif not (controller is AIController):
			# Mirrored controls for the player (the AI steers from its own
			# upside-down point of view, so it needs no help).
			controls_reversed = true
			in_steer = -in_steer
			in_roll = -in_roll
	elif magnet_release > 0.0:
		magnet_release = maxf(0.0, magnet_release - delta)


## Electrocutes the car (an electric orb): control is cut for `seconds`.
func shock(seconds: float) -> void:
	shock_time = maxf(shock_time, seconds)
	shocks_taken += 1
	boosting = false
	shocked.emit(seconds)


## A magnetic tile grabs the car: it is pulled up to the ceiling track and
## drives upside down with reversed controls for up to `seconds`.
func magnetize(seconds: float) -> void:
	if magnet_time > 0.0:
		return
	magnet_time = seconds
	magnets_taken += 1
	var hv := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	_magnet_dir = hv.normalized() if hv.length() > 1.0 else Vector3(-global_transform.basis.z.x, 0.0, -global_transform.basis.z.z).normalized()
	magnetized.emit(seconds)


## Lets go of the ceiling (timer ran out or the ceiling ended): the car
## falls and turns right-way-up.
func end_magnet() -> void:
	if magnet_time > 0.0 or controls_reversed:
		magnet_release = 1.6
	magnet_time = 0.0
	magnet_heading = Vector3.ZERO
	controls_reversed = false
	_since_ground = stick_time + 1.0


## Wormhole jump: like respawn() but not counted as one (no respawn stats or
## sound); the car keeps its speed.
func warp(xform: Transform3D, velocity: Vector3) -> void:
	_pending_reset = [xform, velocity]
	warping = true
	warped.emit()
	turtle_timer = 0.0


## Teleports the car (applied safely inside the next physics step).
func respawn(xform: Transform3D, velocity: Vector3) -> void:
	_pending_reset = [xform, velocity]
	respawns += 1
	respawned.emit()
	turtle_timer = 0.0


## Suspension ray length at rest under the car's own weight (used to pose
## display cars in the showroom).
func rest_wheel_dist() -> float:
	var g: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	return suspension_rest + wheel_radius - (mass * g / 4.0) / spring_strength


## Parks the car as a static display model (showroom): no physics, no input.
func make_display() -> void:
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = true
	collision_layer = 0
	collision_mask = 0
	locked = true
	var d := rest_wheel_dist()
	wheel_dist = [d, d, d, d]


## Velocity as visuals / cameras should see it (replays pose frozen cars).
func vis_velocity() -> Vector3:
	return linear_velocity if visual_velocity == Vector3.INF else visual_velocity


func add_boost(amount: float) -> void:
	boost = minf(BOOST_MAX, boost + amount)
	boost_collected.emit()


func speed_kmh() -> float:
	return linear_velocity.length() * 3.6


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var dt := state.step
	if _pending_reset != null:
		state.transform = _pending_reset[0]
		state.linear_velocity = _pending_reset[1]
		state.angular_velocity = Vector3.ZERO
		_pending_reset = null
		warping = false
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
			wheel_dist[i] = ray_len
			continue
		var dist := mount.distance_to(hit.position)
		wheel_dist[i] = dist
		wheels_on += 1
		ground_n += hit.normal
		var pv := v + av.cross(mount - com)
		var f := (ray_len - dist) * spring_strength - pv.dot(up) * spring_damping
		if f > 0.0:
			state.apply_force(up * f, mount - xf.origin)

	grounded = wheels_on >= 2 and jump_cooldown <= 0.15
	var gfrac := wheels_on / 4.0
	jump_cooldown = maxf(0.0, jump_cooldown - dt)

	# --- Gravity: surface-relative while in contact ---------------------------
	if wheels_on > 0:
		ground_n = ground_n.normalized()
		if _since_ground > 0.2:
			_smooth_n = ground_n  # fresh contact: no history to filter
		_smooth_n = _smooth_n.lerp(ground_n, 1.0 - exp(-30.0 * dt)).normalized()
		ground_n = _smooth_n
		_last_ground_n = ground_n
		_since_ground = 0.0
	else:
		_since_ground += dt
	# Brief contact loss on tilted road (loop, corkscrew, banking) keeps the
	# car "magnetised" for stick_time. Off upright road (e.g. the jump ramp)
	# normal air physics start immediately, so air control responds at once.
	var stuck_on := _since_ground < stick_time and jump_cooldown <= 0.0 and _last_ground_n.y < 0.8
	var g_dir := Vector3.DOWN
	var g_mul := gravity_mul
	if magnet_time > 0.0 and _last_ground_n.y > -0.3:
		# Magnetised and not yet on the ceiling: fall up to it (also lifts
		# the car off the road it was driving on).
		g_dir = Vector3.UP
		g_mul *= 3.0
		v.y = minf(v.y, 28.0)   # never rocket past the ceiling
		if wheels_on == 0:
			# Rising: no sideways drift while the car swings round.
			var hv := Vector3(v.x, 0.0, v.z)
			var dir := magnet_heading if magnet_heading != Vector3.ZERO else _magnet_dir
			# Steer the horizontal velocity along the road (speed kept).
			var guided := dir * hv.length()
			var k := 1.0 - exp(-14.0 * dt)
			v.x = lerpf(v.x, guided.x, k)
			v.z = lerpf(v.z, guided.z, k)
	elif wheels_on > 0 or stuck_on:
		g_dir = -_last_ground_n
	v += g_dir * _gravity * g_mul * dt
	if shock_time > 0.0:
		# Heavy drag along the surface (not the fall), so the car coasts to
		# a crawl instead of floating.
		var along := v.dot(g_dir) * g_dir
		v = along + (v - along) * exp(-0.9 * dt)

	if grounded:
		# Surface following: when the road normal turns (loop, corkscrew,
		# banking) rotate velocity with it, so speed is kept and the springs
		# only ever carry the car's weight.
		var turn_axis := _prev_ground_n.cross(ground_n)
		var turn_ang := _prev_ground_n.angle_to(ground_n)
		if _was_grounded and turn_ang > 0.0005 and turn_ang < 0.6 and turn_axis.length() > 1e-6:
			turn_axis = turn_axis.normalized()
			v = v.rotated(turn_axis, turn_ang)
		else:
			turn_axis = Vector3.ZERO
			turn_ang = 0.0
		_prev_ground_n = ground_n
		var fwd_g := (fwd - ground_n * fwd.dot(ground_n)).normalized()
		var right_g := fwd_g.cross(ground_n)
		var fwd_speed := v.dot(fwd_g)
		if not _was_grounded and air_time > 0.25:
			landed.emit(air_time)
		air_time = 0.0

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
		var inverted := clampf(-ground_n.y + 0.2, 0.0, 1.2)   # 0 upright .. 1.2 upside down
		v -= ground_n * (downforce + inverted_downforce * inverted) * dt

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
		# Chassis pitch/roll: follow the road's own rotation plus a spring
		# toward the road normal (replaces simple damping so loops work).
		var tilt := av - ground_n * av.dot(ground_n)
		var tilt_target := turn_axis * (turn_ang / dt) + up.cross(ground_n) * align_rate
		tilt_target -= ground_n * tilt_target.dot(ground_n)
		av += (tilt_target - tilt) * minf(1.0, 30.0 * dt) * gfrac
	elif (wheels_on == 1 and _last_ground_n.y < 0.8) or stuck_on:
		# Briefly lost contact (bump, twisting road): keep pulling toward the
		# road and turn the chassis back onto it instead of free air control.
		_prev_ground_n = _last_ground_n
		var tilt := av - _last_ground_n * av.dot(_last_ground_n)
		var tilt_target := up.cross(_last_ground_n) * align_rate
		av += (tilt_target - tilt) * minf(1.0, 30.0 * dt)
		if wheels_on == 0:
			air_time += dt
	elif wheels_on == 0 and _flip_timer > 0.0:
		# Flip in progress: hold the flip rotation, no air control.
		_prev_ground_n = _last_ground_n
		air_time += dt
		_flip_timer -= dt
		av = b * _flip_rate
	elif wheels_on == 0:
		_prev_ground_n = _last_ground_n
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
	if grounded:
		_flip_timer = 0.0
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
			elif not grounded and air_jump_available and in_flip.length() > 0.01:
				# Flip: one full turn toward the stick direction (forward =
				# front flip, back = back flip, sideways = side flip) with a
				# push that way. Falling speed is cancelled, like a dodge.
				var d := in_flip.normalized()
				var push := fwd * d.y + b.x * d.x
				push.y = 0.0
				push = push.normalized() if push.length() > 0.1 else Vector3.ZERO
				v.y = maxf(v.y, 0.0) + flip_lift
				v += push * flip_push
				_flip_rate = Vector3(-d.y, 0.0, -d.x) * (TAU / flip_time)
				_flip_timer = flip_time
				air_jump_available = false
				_since_ground = stick_time
				flips_done += 1
				jumped.emit(true)
			elif not grounded and air_jump_available:
				var dir := up + Vector3.UP
				dir = Vector3.UP if dir.length() < 0.3 else dir.normalized()
				var along := v.dot(dir)
				if along < 0.0:
					v -= dir * along
				v += dir * double_jump_speed
				air_jump_available = false
				_since_ground = stick_time  # a double jump always breaks free of the road
				double_jumps_done += 1
				jumped.emit(true)

	# --- Beached recovery: after a hard landing the chassis can end up resting
	# on the road with the wheel rays starting below its surface (no wheel
	# contact, so no drive). A small pop lets the suspension work again.
	if wheels_on == 0 and up.dot(Vector3.UP) > -0.3 and state.get_contact_count() > 0 and v.length() < 3.0 and not locked:
		_beach_timer += dt
		if _beach_timer > beach_time:
			_beach_timer = 0.0
			v += up * beach_pop
	else:
		_beach_timer = 0.0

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

	# Magnet: swing upside down on the way up, and back right-way-up after
	# letting go (only while airborne).
	if wheels_on == 0 and (magnet_time > 0.0 or magnet_release > 0.0):
		var want_up := Vector3.DOWN if magnet_time > 0.0 else Vector3.UP
		var cur_up := state.transform.basis.y
		var axis := cur_up.cross(want_up)
		if axis.length() < 0.05:
			axis = state.transform.basis.z if cur_up.dot(want_up) < 0.0 else Vector3.ZERO
		if axis != Vector3.ZERO:
			var rate := minf(cur_up.angle_to(want_up) * 5.0, 7.0)
			av = av.lerp(axis.normalized() * rate, 1.0 - exp(-10.0 * dt))

	state.linear_velocity = v
	state.angular_velocity = av
