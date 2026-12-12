class_name ChaseCamera
extends Camera3D
## Third-person chase camera. Rolls with the car on the road (loops,
## corkscrew, banking), stays level in the air so air rolls read clearly,
## widens FOV with speed and boost. With no target it orbits the track.

var target: Car = null
var orbit_center := Vector3(85, 0, -50)
var reduced_effects := false
var view_yaw := 0.0       ## rotates the chase view around the car (screenshots/showcase)
var view_distance := 0.0  ## extra distance added to the chase distance
var fixed := false        ## true: leave the camera where it was placed (showcase shots)
var look_back := false    ## view from in front of the car, looking behind it

var _dir := Vector3.FORWARD
var _up := Vector3.UP
var _smooth_pos := Vector3.ZERO
var _orbit := 0.0
var _trauma := 0.0
var _boost_pull := 0.0     ## 0..1, eased: the camera drops back while boosting
var _shake_t := 0.0

## How much of the speed effect (pull-back distance, boost drop-back, FOV widening)
## each camera style keeps: dynamic, balanced, steady.
const STYLE_SPEED_EFFECT := [1.0, 0.5, 0.0]


## Adds camera shake (0..1). Shake strength is trauma squared, so small
## bumps stay subtle and big landings punch. Disabled by reduced_effects.
func shake(amount: float) -> void:
	if not reduced_effects:
		_trauma = clampf(_trauma + amount, 0.0, 1.0)


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	fov = Profile.cam_fov
	far = 3000.0


func snap() -> void:
	if target == null:
		return
	_dir = -target.global_transform.basis.z
	_up = Vector3.UP
	_smooth_pos = target.global_position
	_process(0.0)


## Frame-rate independent smoothing factor.
static func _k(rate: float, delta: float) -> float:
	return 1.0 - exp(-rate * delta) if delta > 0.0 else 1.0


func _process(delta: float) -> void:
	if fixed:
		return
	if target == null or not is_instance_valid(target):
		_orbit += delta * 0.08
		global_position = orbit_center + Vector3(cos(_orbit) * 260.0, 110.0, sin(_orbit) * 260.0)
		look_at(orbit_center, Vector3.UP)
		return
	var t := target.get_global_transform_interpolated()
	var pos := t.origin
	var vel := target.vis_velocity()
	# On the road the camera rolls with the car (loops, corkscrew, banking).
	# In the air it eases back to world-up and follows the travel direction,
	# so air rolls and flips are seen as the car rotating, not the world.
	var want_up := Vector3.UP
	var want_dir := -t.basis.z
	if target.wheels_on >= 2:
		want_up = t.basis.y.normalized()
	else:
		var flat_vel := Vector3(vel.x, 0.0, vel.z)
		if flat_vel.length() > 6.0:
			want_dir = flat_vel
		else:
			want_dir = Vector3(want_dir.x, 0.0, want_dir.z)
	_up = _up.lerp(want_up, _k(5.0, delta)).normalized()
	if want_dir.length() > 0.1:
		_dir = _dir.lerp(want_dir.normalized(), _k(6.0, delta))
	_dir = _dir - _up * _dir.dot(_up)
	if _dir.length() < 0.05:
		_dir = -t.basis.z - _up * (-t.basis.z).dot(_up)
	_dir = _dir.normalized()
	# Smooth only the motion along "up" (suspension bounce), not along the road.
	var d := pos - _smooth_pos
	_smooth_pos = pos - _up * d.dot(_up) * (1.0 - _k(9.0, delta))

	var speed := vel.length()
	var pull_target := 1.0 if (target.boosting and not reduced_effects) else 0.0
	_boost_pull = lerpf(_boost_pull, pull_target, _k(3.5, delta))
	var fx: float = STYLE_SPEED_EFFECT[clampi(Profile.cam_style, 0, 2)]
	var dist := Profile.cam_distance + (speed * 0.045 + _boost_pull * 1.3) * fx + view_distance
	var view_dir := _dir.rotated(_up, view_yaw + (PI if look_back else 0.0))
	global_position = _smooth_pos - view_dir * dist + _up * Profile.cam_height
	var look_ahead := 6.0 if view_yaw == 0.0 else 0.0
	if look_back:
		look_ahead = -6.0
	look_at(_smooth_pos + _dir * look_ahead + _up * 0.9, _up)
	# Boosting no longer shakes the camera (only jumps, landings and hits do).
	_trauma = maxf(0.0, _trauma - delta * 1.6)
	var amp := _trauma * _trauma
	if amp > 0.0:
		_shake_t += delta * 30.0
		var n := Vector3(sin(_shake_t * 1.3), sin(_shake_t * 1.7 + 1.0), sin(_shake_t * 2.1 + 2.0))
		global_position += global_transform.basis * (Vector3(n.x, n.y, 0.0) * 0.35 * amp)
		rotate_object_local(Vector3.FORWARD, n.z * 0.03 * amp)

	var target_fov := Profile.cam_fov
	if not reduced_effects:
		target_fov += (clampf(speed / 60.0, 0.0, 1.0) * 14.0 + (5.0 if target.boosting else 0.0)) * fx
	fov = lerpf(fov, target_fov, 1.0 - exp(-4.0 * delta) if delta > 0.0 else 1.0)
