class_name TrackMap
extends Control
## Overhead drawing of a circuit for menus: the centre line coloured by
## height (low = card colour, high = white), with a start marker and a
## moving "car" dot when highlighted.

var points := PackedVector3Array()
var start := Vector3.ZERO
var start_dir := Vector3.FORWARD
var color := Neon.CYAN
var highlight := false
var _t := 0.0


func _process(delta: float) -> void:
	if highlight and is_visible_in_tree():
		_t += delta
		queue_redraw()


func _draw() -> void:
	if points.size() < 2:
		return
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var ylo := INF
	var yhi := -INF
	for p in points:
		lo = lo.min(Vector2(p.x, p.z))
		hi = hi.max(Vector2(p.x, p.z))
		ylo = minf(ylo, p.y)
		yhi = maxf(yhi, p.y)
	var pad := 18.0
	var area := size - Vector2(pad, pad) * 2.0
	var sc := minf(area.x / maxf(hi.x - lo.x, 1.0), area.y / maxf(hi.y - lo.y, 1.0))
	var off := Vector2(pad, pad) + (area - (hi - lo) * sc) * 0.5
	var to_map := func(p: Vector3) -> Vector2:
		return off + (Vector2(p.x, p.z) - lo) * sc
	# Glow pass, then the line coloured by height.
	var line := PackedVector2Array()
	for p in points:
		line.append(to_map.call(p))
	line.append(line[0])
	draw_polyline(line, Color(color, 0.18 if highlight else 0.1), 12.0, true)
	for k in points.size():
		var a: Vector3 = points[k]
		var b: Vector3 = points[(k + 1) % points.size()]
		var h := clampf((a.y - ylo) / maxf(yhi - ylo, 1.0), 0.0, 1.0)
		draw_line(to_map.call(a), to_map.call(b), color.lerp(Color.WHITE, h * 0.85), 3.0, true)
	var s: Vector2 = to_map.call(start)
	var d := Vector2(start_dir.x, start_dir.z).normalized()
	var across := Vector2(-d.y, d.x) * 9.0
	draw_line(s - across, s + across, Color.WHITE, 4.0)
	if highlight:
		var i := int(_t * 60.0) % points.size()
		var c: Vector2 = to_map.call(points[i])
		draw_circle(c, 7.0, Color(color, 0.4))
		draw_circle(c, 4.0, Color.WHITE)
