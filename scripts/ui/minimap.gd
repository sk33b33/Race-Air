class_name Minimap
extends Control
## Corner minimap: the circuit seen from above (start straight pointing up)
## with a dot per car in its colour; the player's dot is larger with a white
## ring. Only displays state handed to it by the HUD.

const PAD := 14.0

var _outline := PackedVector2Array()
var _min := Vector2.ZERO
var _scale := 1.0
var _offset := Vector2.ZERO
var _cars: Array = []
var _player: Car
var _ghost := Vector3.INF
var _start := Vector2.ZERO
var _start_dir := Vector2.UP
var _branches: Array[PackedVector2Array] = []   ## the two roads of every fork, drawn over the centre line


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_fit)


## Takes the track's centre line (sampled every few points).
func set_track(track: Track) -> void:
	var pts := PackedVector2Array()
	for i in range(0, track.count, 3):
		var p := track.point(i)
		pts.append(Vector2(p.x, p.z))
	_outline = pts
	_branches.clear()
	for r in track.fork_ranges:
		for side in [-1.0, 1.0]:
			var br := PackedVector2Array()
			for i in range(r.x, r.y + 1, 2):
				var q: Vector3 = track.point(i) + track.right(i) * track.fork_offset(i) * side
				br.append(Vector2(q.x, q.z))
			_branches.append(br)
	var p0 := track.point(0)
	_start = Vector2(p0.x, p0.z)
	var f := track.fwd(0)
	_start_dir = Vector2(f.x, f.z).normalized()
	_fit()


func _fit() -> void:
	if _outline.is_empty():
		return
	var lo := _outline[0]
	var hi := _outline[0]
	for p in _outline:
		lo = lo.min(p)
		hi = hi.max(p)
	var area := size - Vector2(PAD, PAD) * 2.0
	_scale = minf(area.x / maxf(hi.x - lo.x, 1.0), area.y / maxf(hi.y - lo.y, 1.0))
	_min = lo
	_offset = Vector2(PAD, PAD) + (area - (hi - lo) * _scale) * 0.5
	queue_redraw()


func _to_map(x: float, z: float) -> Vector2:
	return _offset + (Vector2(x, z) - _min) * _scale


func update_cars(cars: Array, player: Car, ghost_pos := Vector3.INF) -> void:
	_cars = cars
	_player = player
	_ghost = ghost_pos
	queue_redraw()


func _draw() -> void:
	if _outline.is_empty():
		return
	# Backing plate.
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.02, 0.03, 0.08, 0.72))
	draw_rect(r, Color(Neon.CYAN, 0.35), false, 1.5)
	# Track: wide dark glow, then the bright line.
	var line := PackedVector2Array()
	for p in _outline:
		line.append(_to_map(p.x, p.y))
	line.append(line[0])
	draw_polyline(line, Color(Neon.CYAN, 0.18), 9.0, true)
	draw_polyline(line, Color(Neon.CYAN, 0.85), 2.5, true)
	# Forks: the two branches, spread wider than the real 12 m so they read.
	for br in _branches:
		var bl := PackedVector2Array()
		for p in br:
			bl.append(_to_map(p.x, p.y))
		draw_polyline(bl, Color(Neon.CYAN, 0.85), 2.5, true)
	# Start line: short bar across the track.
	var s := _to_map(_start.x, _start.y)
	var across := Vector2(-_start_dir.y, _start_dir.x) * 7.0
	draw_line(s - across, s + across, Color.WHITE, 3.0)
	# Ghost, then AIs, then the player on top.
	if _ghost != Vector3.INF:
		draw_circle(_to_map(_ghost.x, _ghost.z), 5.0, Color(0.5, 0.9, 1.0, 0.45))
	for c in _cars:
		if c == _player or not is_instance_valid(c):
			continue
		var p: Vector3 = c.global_position
		draw_circle(_to_map(p.x, p.z), 5.0, c.body_color.lightened(0.2))
	if _player != null and is_instance_valid(_player):
		var pp := _player.global_position
		var m := _to_map(pp.x, pp.z)
		draw_circle(m, 8.0, Color.WHITE)
		draw_circle(m, 6.0, _player.body_color.lightened(0.15))
