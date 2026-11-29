class_name ChaseCamera
extends Camera3D
## Third-person chase camera. Follows the car's flattened heading (or its
## travel direction while airborne, so air rolls don't spin the view),
## widens FOV with speed and boost. With no target it orbits the track.

var target: Car = null
var orbit_center := Vector3(85, 0, -50)
var reduced_effects := false
var view_yaw := 0.0       ## rotates the chase view around the car (screenshots/showcase)
var view_distance := 0.0  ## extra distance added to the chase distance

var _dir := Vector3.FORWARD
var _smooth_y := 0.0
var _orbit := 0.0
var _trauma := 0.0
var _shake_t := 0.0


## Adds camera shake (0..1). Shake strength is trauma squared, so small
## bumps stay subtle and big landings punch. Disabled by reduced_effects.
func shake(amount: float) -> void:
	if not reduced_effects:
		_trauma = clampf(_trauma + amount, 0.0, 1.0)


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	fov = 74.0
	far = 3000.0


func snap() -> void:
	if target == null:
		return
	var f := -target.global_transform.basis.z
	f.y = 0.0
	if f.length() > 0.1:
		_dir = f.normalized()
	_smooth_y = target.global_position.y
	_process(0.0)


func _process(delta: float) -> void:
	if target == null or not is_instance_valid(target):
		_orbit += delta * 0.08
		global_position = orbit_center + Vector3(cos(_orbit) * 260.0, 110.0, sin(_orbit) * 260.0)
		look_at(orbit_center, Vector3.UP)
		return
	var t := target.get_global_transform_interpolated()
	var pos := t.origin
	var vel := target.linear_velocity
	var heading := -t.basis.z
	heading.y = 0.0
	var flat_vel := Vector3(vel.x, 0.0, vel.z)
	if target.wheels_on == 0 and flat_vel.length() > 6.0:
		heading = flat_vel
	if heading.length() > 0.15:
		var k := 1.0 - exp(-6.0 * delta) if delta > 0.0 else 1.0
		_dir = _dir.lerp(heading.normalized(), k).normalized()
	_smooth_y = lerpf(_smooth_y, pos.y, 1.0 - exp(-9.0 * delta) if delta > 0.0 else 1.0)

	var speed := vel.length()
	var dist := 7.8 + speed * 0.045 + view_distance
	var view_dir := _dir.rotated(Vector3.UP, view_yaw)
	var eye := Vector3(pos.x, _smooth_y, pos.z) - view_dir * dist + Vector3.UP * 2.7
	global_position = eye
	var look_ahead := 6.0 if view_yaw == 0.0 else 0.0
	look_at(Vector3(pos.x, _smooth_y, pos.z) + _dir * look_ahead + Vector3.UP * 0.9, Vector3.UP)
	# Boost adds a faint constant rumble on top of event shake.
	var rumble := 0.04 if target.boosting and not reduced_effects else 0.0
	_trauma = maxf(0.0, _trauma - delta * 1.6)
	var amp := _trauma * _trauma + rumble
	if amp > 0.0:
		_shake_t += delta * 30.0
		var n := Vector3(sin(_shake_t * 1.3), sin(_shake_t * 1.7 + 1.0), sin(_shake_t * 2.1 + 2.0))
		global_position += global_transform.basis * (Vector3(n.x, n.y, 0.0) * 0.35 * amp)
		rotate_object_local(Vector3.FORWARD, n.z * 0.03 * amp)

	var target_fov := 74.0
	if not reduced_effects:
		target_fov += clampf(speed / 60.0, 0.0, 1.0) * 14.0 + (5.0 if target.boosting else 0.0)
	fov = lerpf(fov, target_fov, 1.0 - exp(-4.0 * delta) if delta > 0.0 else 1.0)
