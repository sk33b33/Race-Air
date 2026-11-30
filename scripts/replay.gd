class_name Replay
extends RefCounted
## Race replay: records every car 30 times a second (position, rotation,
## boost / drift / wheels-on flags and steering) and plays it back by
## posing the frozen cars. The race manager drives record() and apply().

const RATE := 30.0
const STRIDE := 10        ## t, px, py, pz, qx, qy, qz, qw, flags, steer

var cars: Array = []                 ## the Car nodes, in recording order
var tracks: Array = []               ## per car: PackedFloat32Array of samples
var length := 0.0
var _next := 0.0
var _cursor: Array = []


func begin(race_cars: Array) -> void:
	cars = race_cars.duplicate()
	tracks = []
	_cursor = []
	for c in cars:
		tracks.append(PackedFloat32Array())
		_cursor.append(0)
	length = 0.0
	_next = 0.0


func has_data() -> bool:
	return length > 1.0 and not tracks.is_empty()


func record(t: float) -> void:
	if t < _next:
		return
	_next = t + 1.0 / RATE
	length = t
	for k in cars.size():
		var c: Car = cars[k]
		if not is_instance_valid(c):
			continue
		var xf := c.global_transform
		var q := xf.basis.orthonormalized().get_rotation_quaternion()
		var flags := (1 if c.boosting else 0) | (2 if c.in_drift else 0) | (c.wheels_on << 2)
		tracks[k].append_array(PackedFloat32Array([t, xf.origin.x, xf.origin.y, xf.origin.z,
				q.x, q.y, q.z, q.w, float(flags), c.in_steer]))


## Freezes the cars so they can be posed (call once before playback).
func prepare() -> void:
	for c in cars:
		if is_instance_valid(c):
			c.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
			c.freeze = true
			c.collision_layer = 0
			c.collision_mask = 0
			c.controller = null
			c.locked = true
	for k in _cursor.size():
		_cursor[k] = 0


## Poses every car at time t.
func apply(t: float) -> void:
	for k in cars.size():
		var c: Car = cars[k]
		if not is_instance_valid(c):
			continue
		var s: PackedFloat32Array = tracks[k]
		var n := s.size() / STRIDE
		if n < 2:
			continue
		var i: int = _cursor[k]
		if t < s[i * STRIDE]:
			i = 0
		while i < n - 2 and s[(i + 1) * STRIDE] <= t:
			i += 1
		_cursor[k] = i
		var a := i * STRIDE
		var b := a + STRIDE
		var f := clampf((t - s[a]) / maxf(s[b] - s[a], 1e-4), 0.0, 1.0)
		var pa := Vector3(s[a + 1], s[a + 2], s[a + 3])
		var pb := Vector3(s[b + 1], s[b + 2], s[b + 3])
		var qa := Quaternion(s[a + 4], s[a + 5], s[a + 6], s[a + 7])
		var qb := Quaternion(s[b + 4], s[b + 5], s[b + 6], s[b + 7])
		c.global_transform = Transform3D(Basis(qa.slerp(qb, f)), pa.lerp(pb, f))
		var flags := int(s[a + 8])
		c.boosting = (flags & 1) != 0
		c.in_drift = (flags & 2) != 0
		c.wheels_on = flags >> 2
		c.grounded = c.wheels_on >= 2
		c.in_steer = lerpf(s[a + 9], s[b + 9], f)
		c.visual_velocity = (pb - pa) / maxf(s[b] - s[a], 1e-4)
