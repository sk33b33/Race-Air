class_name ChaseCamera
extends Camera3D
## Third-person chase camera. Follows the car's flattened heading (or its
## travel direction while airborne, so air rolls don't spin the view),
## widens FOV with speed and boost. With no target it orbits the track.

var target: Car = null
var orbit_center := Vector3(85, 0, -50)
var reduced_effects := false

var _dir := Vector3.FORWARD
var _smooth_y := 0.0
var _orbit := 0.0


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
	var dist := 7.8 + speed * 0.045
	var eye := Vector3(pos.x, _smooth_y, pos.z) - _dir * dist + Vector3.UP * 2.7
	global_position = eye
	look_at(Vector3(pos.x, _smooth_y, pos.z) + _dir * 6.0 + Vector3.UP * 0.9, Vector3.UP)

	var target_fov := 74.0
	if not reduced_effects:
		target_fov += clampf(speed / 60.0, 0.0, 1.0) * 14.0 + (5.0 if target.boosting else 0.0)
	fov = lerpf(fov, target_fov, 1.0 - exp(-4.0 * delta) if delta > 0.0 else 1.0)
