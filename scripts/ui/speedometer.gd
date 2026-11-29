class_name Speedometer
extends Control
## Horizontal digital speedometer for the bottom centre of the screen:
## a segmented speed bar (cyan -> pink -> red), large seven-segment digits
## with KM/H, and beside it the boost gauge number (amber seven-segment
## digits) with its own segmented bar. Unlit segments show as faint ghosts,
## like a real LCD. Display only; Hud feeds it values.

const MAX_KMH := 240.0
const SPEED_SEGMENTS := 40
const BOOST_SEGMENTS := 10
# Seven-segment layout: a top, b top-right, c bottom-right, d bottom,
# e bottom-left, f top-left, g middle.
const DIGITS := ["abcdef", "bc", "abged", "abgcd", "fgbc", "afgcd", "afgedc", "abc", "abcdefg", "abcdfg"]
const SPEED_COLORS := [Color(0.1, 0.9, 1.0), Color(1.0, 0.3, 0.8), Color(1.0, 0.25, 0.2)]
const BOOST_COLOR := Color(1.0, 0.65, 0.12)
const GHOST := 0.07

var speed_kmh := 0.0
var boost := 0.0
var boosting := false
var jump_text := ""
var _shown_speed := 0.0
var _flash := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(660, 128)


func set_values(kmh: float, boost_amount: float, is_boosting: bool, jump_status: String) -> void:
	speed_kmh = kmh
	boost = boost_amount
	boosting = is_boosting
	jump_text = jump_status


func _process(delta: float) -> void:
	# Bar eases toward the real speed; digits show it directly.
	_shown_speed = lerpf(_shown_speed, speed_kmh, 1.0 - exp(-12.0 * delta))
	_flash = fmod(_flash + delta * 6.0, TAU)
	queue_redraw()


func _speed_color(t: float) -> Color:
	if t < 0.6:
		return SPEED_COLORS[0].lerp(SPEED_COLORS[1], t / 0.6)
	return SPEED_COLORS[1].lerp(SPEED_COLORS[2], (t - 0.6) / 0.4)


func _draw() -> void:
	var w := size.x
	var font := ThemeDB.fallback_font
	# Backing glass strip.
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.02, 0.025, 0.07, 0.55)
	bg.border_color = Color(Neon.CYAN, 0.6)
	bg.set_border_width_all(2)
	bg.set_corner_radius_all(14)
	bg.shadow_color = Color(Neon.CYAN, 0.25)
	bg.shadow_size = 10
	draw_style_box(bg, Rect2(Vector2.ZERO, size))

	# --- Speed bar ----------------------------------------------------------
	var bar_x := 18.0
	var bar_w := w * 0.66
	var seg_w := bar_w / SPEED_SEGMENTS
	var lit_n := clampf(_shown_speed / MAX_KMH, 0.0, 1.0) * SPEED_SEGMENTS
	for i in SPEED_SEGMENTS:
		var t := float(i) / (SPEED_SEGMENTS - 1)
		var col := _speed_color(t)
		var on := float(i) < lit_n
		# Segments grow taller toward the top end, like a tachometer.
		var h := lerpf(10.0, 22.0, t)
		var r := Rect2(bar_x + i * seg_w + 1.0, 14.0 + 22.0 - h, seg_w - 3.0, h)
		if on:
			draw_rect(r.grow(2.0), Color(col, 0.25))
			draw_rect(r, col)
		else:
			draw_rect(r, Color(col, GHOST))

	# --- Speed digits ----------------------------------------------------------
	var digit_h := 62.0
	var digit_w := 34.0
	var kmh := clampi(int(round(speed_kmh)), 0, 999)
	var dcol := _speed_color(clampf(speed_kmh / MAX_KMH, 0.0, 1.0)).lerp(Color.WHITE, 0.35)
	var text := "%3d" % kmh
	var dx := bar_x + 8.0
	for ch in text:
		_draw_digit(Vector2(dx, 46.0), digit_w, digit_h, ch, dcol)
		dx += digit_w + 12.0
	draw_string(font, Vector2(dx + 4.0, 46.0 + digit_h - 4.0), "KM/H", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(dcol, 0.9))

	# --- Boost gauge -------------------------------------------------------------
	var bx := bar_x + bar_w + 26.0
	var bw := w - bx - 18.0
	var bseg := bw / BOOST_SEGMENTS
	var boost_n := clampf(boost / Car.BOOST_MAX, 0.0, 1.0) * BOOST_SEGMENTS
	var pulse := 0.75 + 0.25 * sin(_flash) if boosting else 1.0
	for i in BOOST_SEGMENTS:
		var r := Rect2(bx + i * bseg + 1.0, 22.0, bseg - 3.0, 14.0)
		if float(i) < boost_n:
			draw_rect(r.grow(2.0), Color(BOOST_COLOR, 0.25 * pulse))
			draw_rect(r, Color(BOOST_COLOR, pulse))
		else:
			draw_rect(r, Color(BOOST_COLOR, GHOST))
	draw_string(font, Vector2(bx, 64.0), "BOOST", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(BOOST_COLOR, 0.85))
	var btext := "%3d" % clampi(int(boost), 0, 100)
	var bdx := bx
	var bcol := Color(BOOST_COLOR.lightened(0.15), pulse)
	for ch in btext:
		_draw_digit(Vector2(bdx, 72.0), 20.0, 38.0, ch, bcol)
		bdx += 28.0
	if jump_text != "":
		draw_string(font, Vector2(bdx + 6.0, 106.0), jump_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(Neon.CYAN, 0.8))


## Draws one seven-segment digit (italic slant) with ghosted unlit segments.
## A space draws an all-ghost digit (leading blank).
func _draw_digit(pos: Vector2, dw: float, dh: float, ch: String, col: Color) -> void:
	var lit: String = "" if ch == " " else DIGITS[int(ch)]
	var t := maxf(3.0, dw * 0.18)           # segment thickness
	var half := dh * 0.5
	var slant := 0.12
	var segs := {
		"a": [Vector2(0, 0), Vector2(dw, 0)],
		"b": [Vector2(dw, 0), Vector2(dw, half)],
		"c": [Vector2(dw, half), Vector2(dw, dh)],
		"d": [Vector2(0, dh), Vector2(dw, dh)],
		"e": [Vector2(0, half), Vector2(0, dh)],
		"f": [Vector2(0, 0), Vector2(0, half)],
		"g": [Vector2(0, half), Vector2(dw, half)],
	}
	for key in segs:
		var p0: Vector2 = segs[key][0]
		var p1: Vector2 = segs[key][1]
		var on: bool = lit.contains(key)
		var dir := (p1 - p0).normalized()
		var nrm := Vector2(-dir.y, dir.x) * t * 0.5
		var inset := dir * t * 0.55
		var a := p0 + inset
		var b := p1 - inset
		var poly := PackedVector2Array([a - dir * t * 0.5, a + nrm, b + nrm, b + dir * t * 0.5, b - nrm, a - nrm])
		for k in poly.size():
			var q := poly[k]
			poly[k] = pos + Vector2(q.x + (dh - q.y) * slant, q.y)
		if on:
			draw_colored_polygon(poly, col)
		else:
			draw_colored_polygon(poly, Color(col, GHOST))
