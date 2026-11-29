class_name Neon
extends RefCounted
## Shared look for Race Air's neon UI: translucent tinted glass panels with a
## glowing border, glowing text and buttons. Everything is built from
## StyleBoxFlat (shadow = glow), so no textures are needed.

const CYAN := Color(0.1, 0.9, 1.0)
const PINK := Color(1.0, 0.3, 0.8)
const AMBER := Color(1.0, 0.65, 0.12)
const LIME := Color(0.5, 1.0, 0.35)
const VIOLET := Color(0.6, 0.4, 1.0)
const INK := Color(0.02, 0.025, 0.07)
const TEXT := Color(0.88, 0.93, 1.0)
const DIM := Color(0.6, 0.65, 0.8)


## Translucent glass panel tinted with `color`, glowing border.
static func glass(color: Color, alpha := 0.16, radius := 14, glow := 10, border := 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = INK.lerp(color, 0.22)
	sb.bg_color.a = 0.55 + alpha
	sb.border_color = Color(color, 0.9)
	sb.set_border_width_all(border)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(color, 0.45)
	sb.shadow_size = glow
	sb.anti_aliasing = true
	sb.set_content_margin_all(16)
	return sb


## Glowing label (glow = text shadow with no offset).
static func label(text: String, size: int, color := TEXT, glow := true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if glow:
		l.add_theme_color_override("font_shadow_color", Color(color, 0.55))
		l.add_theme_constant_override("shadow_offset_x", 0)
		l.add_theme_constant_override("shadow_offset_y", 0)
		l.add_theme_constant_override("shadow_outline_size", maxi(4, size / 6))
	return l


## Neon button: glass when idle, brighter on hover/focus, filled when pressed.
static func button(text: String, color: Color, size := 24, min_size := Vector2(200, 54)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", INK)
	b.add_theme_color_override("font_focus_color", Color.WHITE)
	var normal := glass(color, 0.05, 10, 6)
	var hover := glass(color, 0.25, 10, 16)
	var pressed := glass(color, 0.3, 10, 18)
	pressed.bg_color = Color(color, 0.95)
	var focus := glass(color, 0.2, 10, 16, 3)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	b.add_theme_stylebox_override("focus", focus)
	b.pressed.connect(func(): Sound.ui("click"))
	return b


## Panel container with the glass style.
static func panel(color: Color, alpha := 0.16, radius := 14, glow := 10) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", glass(color, alpha, radius, glow))
	return p


## A stat tile: coloured glass, title, big value and a glowing bar (0..100).
static func stat_tile(title: String, value: float, color: Color) -> PanelContainer:
	var p := panel(color, 0.12, 12, 8)
	p.custom_minimum_size = Vector2(150, 0)
	var sb: StyleBoxFlat = p.get_theme_stylebox("panel").duplicate()
	sb.set_content_margin_all(12)
	p.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	p.add_child(v)
	v.add_child(label(title, 14, Color(color.lightened(0.3), 0.95), false))
	var num := label(str(int(value)), 28, Color.WHITE)
	num.name = "Value"
	v.add_child(num)
	var bar := ProgressBar.new()
	bar.name = "Bar"
	bar.max_value = 100
	bar.value = value
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 8)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(4)
	fill.shadow_color = Color(color, 0.6)
	fill.shadow_size = 6
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(1, 1, 1, 0.08)
	bg.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", bg)
	v.add_child(bar)
	return p


## Fills a Control rect with anchors and offsets in one call.
static func place(c: Control, preset: int, l: float, t: float, r: float, b: float) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = l
	c.offset_top = t
	c.offset_right = r
	c.offset_bottom = b
