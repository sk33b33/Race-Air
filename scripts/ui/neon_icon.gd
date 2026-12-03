class_name NeonIcon
extends Control
## Small line icons drawn with vector primitives (no textures or font glyphs,
## so they look the same everywhere). Each icon is drawn on a 24 x 24 grid
## and scaled to the control's size. Used by the menus and tabs.

const KINDS := ["profile", "graphics", "camera", "audio", "controls", "credits", "quit", "showroom", "setup",
	"engine", "race", "bolt", "sparkle", "moon", "keyboard", "wheel", "stick", "touch", "help", "list",
	"trophy", "chart", "brakes", "flame", "wing", "slider"]

var kind := "profile"
var color := Color(0.86, 0.89, 0.95)


static func make(k: String, size := 26.0, col := Color(0.86, 0.89, 0.95)) -> NeonIcon:
	var i := NeonIcon.new()
	i.kind = k
	i.color = col
	i.custom_minimum_size = Vector2(size, size)
	i.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	i.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return i


func _draw() -> void:
	var sc := minf(size.x, size.y) / 24.0
	var off := (size - Vector2.ONE * 24.0 * sc) * 0.5
	draw_set_transform(off, 0.0, Vector2(sc, sc))
	_icon()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _line(pts: Array, closed := false, w := 1.8) -> void:
	var p := PackedVector2Array(pts)
	if closed:
		p.append(p[0])
	draw_polyline(p, color, w, true)


func _fill(pts: Array, a := 0.28) -> void:
	draw_colored_polygon(PackedVector2Array(pts), Color(color, a))


func _ring(c: Vector2, r: float, w := 1.8) -> void:
	draw_arc(c, r, 0.0, TAU, 32, color, w, true)


func _dot(c: Vector2, r: float) -> void:
	draw_circle(c, r, color)


func _icon() -> void:
	match kind:
		"profile":
			_ring(Vector2(12, 8), 4.2)
			draw_arc(Vector2(12, 22), 9.0, PI * 1.12, PI * 1.88, 16, color, 1.8, true)
		"graphics":
			_line([Vector2(3, 5), Vector2(21, 5), Vector2(21, 16), Vector2(3, 16)], true)
			_line([Vector2(12, 16), Vector2(12, 20)])
			_line([Vector2(7, 20), Vector2(17, 20)])
			_fill([Vector2(10, 8), Vector2(10, 13), Vector2(15, 10.5)], 0.6)
		"camera":
			_line([Vector2(3, 8), Vector2(8, 8), Vector2(9.5, 5), Vector2(14.5, 5), Vector2(16, 8), Vector2(21, 8), Vector2(21, 19), Vector2(3, 19)], true)
			_ring(Vector2(12, 13.2), 3.6)
		"audio":
			_fill([Vector2(3, 9), Vector2(7, 9), Vector2(12, 5), Vector2(12, 19), Vector2(7, 15), Vector2(3, 15)], 0.35)
			_line([Vector2(3, 9), Vector2(7, 9), Vector2(12, 5), Vector2(12, 19), Vector2(7, 15), Vector2(3, 15)], true)
			draw_arc(Vector2(12, 12), 4.5, -PI * 0.28, PI * 0.28, 8, color, 1.8, true)
			draw_arc(Vector2(12, 12), 8.0, -PI * 0.28, PI * 0.28, 10, color, 1.8, true)
		"controls":
			_line([Vector2(6, 7), Vector2(18, 7), Vector2(22, 17), Vector2(18.5, 18), Vector2(15.5, 15), Vector2(8.5, 15), Vector2(5.5, 18), Vector2(2, 17)], true)
			_line([Vector2(8.5, 9), Vector2(8.5, 13)])
			_line([Vector2(6.5, 11), Vector2(10.5, 11)])
			_dot(Vector2(15, 10), 1.2)
			_dot(Vector2(18, 12), 1.2)
		"credits":
			var pts := []
			for k in 10:
				var r := 9.5 if k % 2 == 0 else 4.2
				var a := -PI * 0.5 + k * PI / 5.0
				pts.append(Vector2(12, 12.5) + Vector2(cos(a), sin(a)) * r)
			_fill(pts)
			_line(pts, true)
		"quit":
			draw_arc(Vector2(12, 13), 7.5, -PI * 0.3, PI * 1.3 + PI * 0.0, 24, color, 1.8, true)
			_line([Vector2(12, 3), Vector2(12, 12)], false, 2.0)
		"showroom":
			_line([Vector2(2, 16), Vector2(2, 12), Vector2(6, 11), Vector2(9, 7), Vector2(16, 7), Vector2(19, 11), Vector2(22, 12), Vector2(22, 16)], true)
			_ring(Vector2(7, 16.5), 2.4)
			_ring(Vector2(17, 16.5), 2.4)
			_line([Vector2(9.5, 11), Vector2(15.5, 11)])
		"setup":
			# Paint droplet with a highlight.
			var pts2 := [Vector2(12, 3), Vector2(18, 12), Vector2(17.5, 16.5), Vector2(14.5, 20), Vector2(9.5, 20), Vector2(6.5, 16.5), Vector2(6, 12)]
			_fill(pts2)
			_line(pts2, true)
			draw_arc(Vector2(12, 14.5), 3.6, PI * 0.55, PI * 0.95, 6, color, 1.6, true)
		"engine":
			_line([Vector2(6, 8), Vector2(15, 8), Vector2(18, 11), Vector2(18, 18), Vector2(6, 18)], true)
			_line([Vector2(9, 8), Vector2(9, 5)])
			_line([Vector2(7.5, 5), Vector2(10.5, 5)])
			_line([Vector2(13, 8), Vector2(13, 5)])
			_line([Vector2(11.5, 5), Vector2(14.5, 5)])
			_line([Vector2(6, 12), Vector2(3, 12), Vector2(3, 16), Vector2(6, 16)])
			_line([Vector2(18, 13), Vector2(21, 13), Vector2(21, 17), Vector2(18, 17)])
			_ring(Vector2(12, 13.5), 2.6)
		"race":
			_line([Vector2(5, 3), Vector2(5, 21)], false, 2.0)
			for r in 3:
				for c in 4:
					if (r + c) % 2 == 0:
						_fill([Vector2(5 + c * 4, 4 + r * 3.4), Vector2(9 + c * 4, 4 + r * 3.4), Vector2(9 + c * 4, 7.4 + r * 3.4), Vector2(5 + c * 4, 7.4 + r * 3.4)], 0.85)
			_line([Vector2(5, 4), Vector2(21, 4), Vector2(21, 14.2), Vector2(5, 14.2)], true, 1.4)
		"bolt":
			_fill([Vector2(13.5, 2), Vector2(5, 13.5), Vector2(11, 13.5), Vector2(10, 22), Vector2(19, 9.5), Vector2(13, 9.5)], 0.5)
			_line([Vector2(13.5, 2), Vector2(5, 13.5), Vector2(11, 13.5), Vector2(10, 22), Vector2(19, 9.5), Vector2(13, 9.5)], true, 1.5)
		"sparkle":
			_fill([Vector2(12, 2), Vector2(14, 10), Vector2(22, 12), Vector2(14, 14), Vector2(12, 22), Vector2(10, 14), Vector2(2, 12), Vector2(10, 10)], 0.4)
			_line([Vector2(12, 2), Vector2(14, 10), Vector2(22, 12), Vector2(14, 14), Vector2(12, 22), Vector2(10, 14), Vector2(2, 12), Vector2(10, 10)], true, 1.5)
		"moon":
			var pts3 := []
			for k in 17:
				var a := -PI * 0.5 + k * PI / 16.0 * 1.0
				pts3.append(Vector2(13, 12) + Vector2(cos(a), sin(a)) * 8.5)
			for k in 17:
				var a := PI * 0.5 - k * PI / 16.0
				pts3.append(Vector2(9.5, 12) + Vector2(cos(a), sin(a)) * 7.0)
			_fill(pts3, 0.4)
			_line(pts3, true, 1.6)
		"keyboard":
			_line([Vector2(2, 6), Vector2(22, 6), Vector2(22, 18), Vector2(2, 18)], true)
			for c in 5:
				_dot(Vector2(5.5 + c * 3.2, 10), 0.9)
			for c in 4:
				_dot(Vector2(7 + c * 3.4, 13), 0.9)
			_line([Vector2(8, 16), Vector2(16, 16)], false, 1.6)
		"wheel":
			_ring(Vector2(12, 12), 9.0)
			_ring(Vector2(12, 12), 2.2)
			_line([Vector2(3.2, 11), Vector2(9.8, 11.4)])
			_line([Vector2(20.8, 11), Vector2(14.2, 11.4)])
			_line([Vector2(12, 14.2), Vector2(12, 21)])
		"stick":
			_ring(Vector2(12, 8.5), 4.2)
			_line([Vector2(12, 12.7), Vector2(12, 17)])
			_line([Vector2(4, 20), Vector2(20, 20), Vector2(18.5, 17), Vector2(5.5, 17)], true)
		"touch":
			_ring(Vector2(12, 12), 3.0)
			draw_arc(Vector2(12, 12), 6.5, 0.0, TAU, 28, Color(color, 0.7), 1.5, true)
			draw_arc(Vector2(12, 12), 10.0, 0.0, TAU, 32, Color(color, 0.4), 1.3, true)
			_dot(Vector2(12, 12), 1.2)
		"help":
			_ring(Vector2(12, 12), 9.5)
			draw_arc(Vector2(12, 9.5), 3.2, PI * 1.05, PI * 2.45, 14, color, 1.9, true)
			_line([Vector2(12, 12.5), Vector2(12, 14.5)], false, 1.9)
			_dot(Vector2(12, 17.5), 1.2)
		"list":
			for r in 3:
				_dot(Vector2(4.5, 6 + r * 6), 1.3)
				_line([Vector2(8, 6 + r * 6), Vector2(20, 6 + r * 6)])
		"trophy":
			_line([Vector2(7, 4), Vector2(17, 4), Vector2(16, 11), Vector2(12, 14), Vector2(8, 11)], true)
			_line([Vector2(7, 6), Vector2(3.5, 6), Vector2(4.5, 10), Vector2(8, 10.5)])
			_line([Vector2(17, 6), Vector2(20.5, 6), Vector2(19.5, 10), Vector2(16, 10.5)])
			_line([Vector2(12, 14), Vector2(12, 18)])
			_line([Vector2(8, 20), Vector2(16, 20)], false, 2.0)
		"chart":
			_fill([Vector2(4, 13), Vector2(8, 13), Vector2(8, 20), Vector2(4, 20)], 0.5)
			_fill([Vector2(10, 5), Vector2(14, 5), Vector2(14, 20), Vector2(10, 20)], 0.5)
			_fill([Vector2(16, 9), Vector2(20, 9), Vector2(20, 20), Vector2(16, 20)], 0.5)
			_line([Vector2(2.5, 20.5), Vector2(21.5, 20.5)], false, 1.6)
		"brakes":
			_ring(Vector2(12, 12), 9.0)
			_ring(Vector2(12, 12), 2.0)
			for k in 5:
				var a := k * TAU / 5.0 - PI * 0.5
				_dot(Vector2(12, 12) + Vector2(cos(a), sin(a)) * 5.5, 1.1)
		"flame":
			var f := [Vector2(12, 2), Vector2(17, 9), Vector2(18.5, 14), Vector2(16, 19.5), Vector2(12, 22), Vector2(8, 19.5), Vector2(5.5, 14), Vector2(8, 10), Vector2(10, 12), Vector2(10.5, 7)]
			_fill(f, 0.35)
			_line(f, true, 1.6)
		"wing":
			var w := [Vector2(2, 15), Vector2(7, 9), Vector2(20, 9), Vector2(22, 12), Vector2(16, 12), Vector2(11, 15)]
			_fill(w, 0.35)
			_line(w, true)
			_line([Vector2(14, 12), Vector2(14, 19)])
			_line([Vector2(10, 19.5), Vector2(18, 19.5)])
		"slider":
			_line([Vector2(3, 7), Vector2(21, 7)])
			_line([Vector2(3, 17), Vector2(21, 17)])
			_ring(Vector2(8, 7), 2.6)
			_ring(Vector2(16, 17), 2.6)
		_:
			_ring(Vector2(12, 12), 8.0)
