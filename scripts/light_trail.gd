class_name LightTrail
extends MeshInstance3D
## Fading ribbon of light that follows a point on a car: upright light
## trails from the rear, or (flat = true) glowing tyre marks on the road.
## Rebuilt each frame from a short history of world positions.

const SAMPLE_DT := 1.0 / 60.0

var anchor: Node3D
var local_offset := Vector3.ZERO
var color := Color.WHITE
var width := 0.07
var active := false
var lifetime := 0.35          ## seconds of history shown
var flat := false             ## true: lie flat on the surface (tyre marks), else stand up

var _points: Array[Vector3] = []
var _ups: Array[Vector3] = []
var _times: Array[float] = []
var _clock := 0.0
var _accum := 0.0
var _imesh := ImmediateMesh.new()
var _fade := 0.0


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh = _imesh
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	material_override = m
	global_transform = Transform3D.IDENTITY


func _process(delta: float) -> void:
	global_transform = Transform3D.IDENTITY
	_fade = move_toward(_fade, 1.0 if active else 0.0, delta * 3.0)
	var xf := anchor.get_global_transform_interpolated()
	var head := xf * local_offset
	_clock += delta
	_accum += delta
	if _accum >= SAMPLE_DT or _points.is_empty():
		_accum = 0.0
		_points.push_front(head)
		_ups.push_front((xf.basis.x if flat else xf.basis.y).normalized())
		_times.push_front(_clock)
	else:
		_points[0] = head
		_ups[0] = (xf.basis.x if flat else xf.basis.y).normalized()
		_times[0] = _clock
	# Drop history older than lifetime (frame-rate independent length).
	while _times.size() > 2 and _clock - _times[_times.size() - 1] > lifetime:
		_points.pop_back()
		_ups.pop_back()
		_times.pop_back()
	_imesh.clear_surfaces()
	if _fade <= 0.01 or _points.size() < 2:
		return
	_imesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var n := _points.size()
	for i in n:
		var t := clampf((_clock - _times[i]) / lifetime, 0.0, 1.0)
		var a := (1.0 - t) * (1.0 - t) * _fade * 0.7
		var c := Color(color.r, color.g, color.b, a)
		var off := _ups[i] * width * (1.0 - t * 0.7)
		_imesh.surface_set_color(c)
		_imesh.surface_add_vertex(_points[i] + off)
		_imesh.surface_set_color(c)
		_imesh.surface_add_vertex(_points[i] - off)
	_imesh.surface_end()
