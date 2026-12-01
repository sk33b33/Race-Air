class_name Trapdoor
extends Node3D
## Trapdoor over the main road: two doors hinged at the walls that swing
## down on a cycle (closed → warning → open → closing), dropping cars onto
## the lower road beneath. The doors are AnimatableBody3Ds on the track
## collision layer, so cars drive over them while closed.

@export var closed_time := 3.0
@export var warn_time := 1.0
@export var swing_time := 0.5
@export var open_time := 4.0
@export var open_angle := 85.0      ## degrees the doors swing down

static var force_open := false      ## tests: hold the doors open

var _t := 0.0
var _doors: Array = []              ## [AnimatableBody3D, hinge Transform3D, side]
var _mat: ShaderMaterial
var _angle := 0.0
var _solid := true
var _probe: BoxShape3D
var _probe_xf: Transform3D


func setup(track: Track) -> void:
	var a := track.trapdoor.x
	var b := track.trapdoor.y + 1
	var m := (a + b) / 2
	var pa := track.point(a)
	var pb := track.point(b)
	var length := pa.distance_to(pb)
	var centre := (pa + pb) * 0.5
	var f := (pb - pa).normalized()
	var u := track.up_at(m)
	u = (u - f * u.dot(f)).normalized()
	var r := f.cross(u).normalized()
	var basis := Basis(r, u, -f)        # x = right, y = up, z = backwards
	var half := Track.WIDTH * 0.5
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/trapdoor.gdshader")
	for side in [-1.0, 1.0]:
		var body := AnimatableBody3D.new()
		body.sync_to_physics = true
		body.collision_layer = Track.LAYER_TRACK
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(half, 0.3, length)
		cs.shape = box
		cs.position = Vector3(-side * half * 0.5, -0.15, 0)   # inward from the hinge, top flush with the road
		body.add_child(cs)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(half, 0.3, length)
		mi.mesh = bm
		mi.position = cs.position
		# UV x runs hinge → inner edge on both doors.
		mi.scale = Vector3(-side, 1, 1)
		mi.material_override = _mat
		body.add_child(mi)
		add_child(body)
		var hinge := Transform3D(basis, centre + r * side * half)
		if _probe == null:
			# Slab covering both closed doors plus a little margin.
			_probe = BoxShape3D.new()
			_probe.size = Vector3(Track.WIDTH + 1.0, 2.2, length + 2.0)
			_probe_xf = Transform3D(basis, centre - u * 0.6)
		body.global_transform = hinge
		_doors.append([body, hinge, side])


## 0..1 open amount and 0..1 warning for the current point in the cycle.
func _state(t: float) -> Vector2:
	var c := fmod(t, closed_time + warn_time + swing_time * 2.0 + open_time)
	if c < closed_time:
		return Vector2(0, 0)
	c -= closed_time
	if c < warn_time:
		return Vector2(0, 1)
	c -= warn_time
	if c < swing_time:
		return Vector2(smoothstep(0.0, 1.0, c / swing_time), 1)
	c -= swing_time
	if c < open_time:
		return Vector2(1, 0.4)
	c -= open_time
	return Vector2(1.0 - smoothstep(0.0, 1.0, c / swing_time), 0.2)


func _car_in_doorway() -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _probe
	q.transform = _probe_xf
	q.collision_mask = 2          # cars
	return not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func is_open() -> bool:
	return _angle > 20.0


func _physics_process(delta: float) -> void:
	_t += delta
	var st := Vector2(1, 0) if force_open else _state(_t)
	_angle = st.x * open_angle
	_mat.set_shader_parameter("warn", st.y)
	# Once the doors start to move they stop being solid, so cars simply drop
	# through instead of being flung sideways by the swinging panels.
	# When closing, they only become solid again once no car is inside the
	# door slab (a door appearing inside a falling car would launch it).
	var solid := st.x < 0.01 and (_solid or not _car_in_doorway())
	_solid = solid
	for d in _doors:
		(d[0] as AnimatableBody3D).collision_layer = Track.LAYER_TRACK if solid else 0
		var hinge: Transform3D = d[1]
		var side: float = d[2]
		# Rotate about the road direction so the inner edge swings down.
		var rot := Basis(Vector3(0, 0, 1), deg_to_rad(_angle) * side)
		(d[0] as AnimatableBody3D).global_transform = Transform3D(hinge.basis * rot, hinge.origin)
