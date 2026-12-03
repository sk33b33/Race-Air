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
## Neutral translucent grey used by tabs, menu rows and section cards.
const GREY := Color(0.8, 0.83, 0.9)


## Translucent grey glass (no colour tint, no glow). `strength` brightens
## it for hover / selected states.
static func grey_style(strength := 0.0, radius := 12, margin := 14, dense := false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	# Dense = panels that hold text over the 3D scene: darker and more opaque.
	sb.bg_color = Color(0.13, 0.14, 0.17, 0.84) if dense else Color(0.24, 0.25, 0.3, 0.5 + strength * 0.3)
	if dense:
		sb.bg_color = sb.bg_color.lerp(Color(0.45, 0.47, 0.53, 0.9), strength * 0.5)
	sb.border_color = Color(1, 1, 1, 0.18 + strength * 0.5)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	sb.set_content_margin_all(margin)
	return sb


## Grey tab button with a small icon on the left. Toggle it for tabs.
static func tab_button(text: String, icon_kind: String, size := 18, min_size := Vector2(176, 56)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", size)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, Color(0.9, 0.93, 1.0) if c == "font_color" else Color.WHITE)
	var normal := grey_style(0.0, 12, 8)
	var hover := grey_style(0.25, 12, 8)
	var on := grey_style(0.55, 12, 8)
	on.border_width_bottom = 3
	for sb in [normal, hover, on]:
		sb.content_margin_left = 40
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", on)
	b.add_theme_stylebox_override("hover_pressed", on)
	b.add_theme_stylebox_override("focus", hover)
	var ic := NeonIcon.make(icon_kind, 24.0)
	ic.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	ic.offset_left = 12
	ic.offset_right = 36
	ic.offset_top = -12
	ic.offset_bottom = 12
	b.add_child(ic)
	b.pressed.connect(func(): Sound.ui("click"))
	return b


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


# ------------------------------------------------------------ settings kit --

static var _knob_tex: Texture2D


## Round glowing slider knob, generated once.
static func _knob() -> Texture2D:
	if _knob_tex != null:
		return _knob_tex
	var size := 28
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := Vector2(size, size) * 0.5
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			var core := clampf(9.0 - d, 0.0, 1.0)
			var glow := clampf(1.0 - (d - 8.0) / 6.0, 0.0, 1.0) * 0.45
			var a := maxf(core, glow)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_knob_tex = ImageTexture.create_from_image(img)
	return _knob_tex


## Section card: tinted glass with an accent bar, icon glyph and title.
static func card(title: String, icon: String, _color: Color) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", grey_style(0.0, 12, 14, true))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	if icon in NeonIcon.KINDS:
		head.add_child(NeonIcon.make(icon, 22.0))
	else:
		head.add_child(label(icon, 20, TEXT, false))
	head.add_child(label(title, 17, TEXT, false))
	v.add_child(head)
	var line := ColorRect.new()
	line.color = Color(1, 1, 1, 0.14)
	line.custom_minimum_size = Vector2(0, 1)
	v.add_child(line)
	# Return the inner box; the card itself is its parent.
	v.set_meta("card", p)
	return v


static func card_root(inner: VBoxContainer) -> Control:
	return inner.get_meta("card")


## Labelled ON/OFF switch (pill). on_change(bool).
static func switch_row(text: String, color: Color, value: bool, on_change: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	var l := label(text, 16, TEXT, false)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var b := Button.new()
	b.toggle_mode = true
	b.button_pressed = value
	b.custom_minimum_size = Vector2(78, 34)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 14)
	var paint := func(on: bool):
		b.text = "ON" if on else "OFF"
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(17)
		sb.set_border_width_all(2)
		sb.border_color = color if on else Color(DIM, 0.6)
		sb.bg_color = Color(color, 0.8) if on else Color(0.05, 0.06, 0.1, 0.8)
		sb.shadow_color = Color(color, 0.5 if on else 0.0)
		sb.shadow_size = 8 if on else 0
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			b.add_theme_stylebox_override(st, sb)
		b.add_theme_color_override("font_color", INK if on else DIM)
		b.add_theme_color_override("font_pressed_color", INK)
		b.add_theme_color_override("font_hover_color", INK if on else TEXT)
		b.add_theme_color_override("font_hover_pressed_color", INK)
	paint.call(value)
	b.toggled.connect(func(on: bool):
		paint.call(on)
		Sound.ui("click")
		on_change.call(on))
	row.add_child(b)
	row.set_meta("button", b)
	row.set_meta("paint", paint)
	return row


## Updates a switch_row without firing its callback.
static func set_switch(row: HBoxContainer, on: bool) -> void:
	var b: Button = row.get_meta("button")
	b.set_pressed_no_signal(on)
	(row.get_meta("paint") as Callable).call(on)


## Segmented choice: one button per option. on_pick(index).
static func segmented(options: Array, selected: int, color: Color, on_pick: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var buttons: Array[Button] = []
	for i in options.size():
		var b := Button.new()
		b.text = str(options[i])
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 36)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 14)
		var off := StyleBoxFlat.new()
		off.bg_color = Color(0.05, 0.06, 0.1, 0.8)
		off.border_color = Color(color, 0.4)
		off.set_border_width_all(1)
		off.set_corner_radius_all(8)
		var on := off.duplicate()
		on.bg_color = Color(color, 0.85)
		on.border_color = color
		on.shadow_color = Color(color, 0.5)
		on.shadow_size = 8
		b.add_theme_stylebox_override("normal", off)
		b.add_theme_stylebox_override("hover", off)
		b.add_theme_stylebox_override("pressed", on)
		b.add_theme_stylebox_override("hover_pressed", on)
		b.add_theme_color_override("font_color", TEXT)
		b.add_theme_color_override("font_pressed_color", INK)
		b.add_theme_color_override("font_hover_pressed_color", INK)
		row.add_child(b)
		buttons.append(b)
	var select := func(idx: int):
		for k in buttons.size():
			buttons[k].set_pressed_no_signal(k == idx)
	select.call(selected)
	for i in buttons.size():
		buttons[i].pressed.connect(func():
			select.call(i)
			Sound.ui("click")
			on_pick.call(i))
	row.set_meta("select", select)
	return row


static func set_segmented(row: HBoxContainer, idx: int) -> void:
	(row.get_meta("select") as Callable).call(idx)


## Labelled neon slider with a live value readout. fmt formats the value.
static func slider_row(text: String, color: Color, lo: float, hi: float, step: float, value: float,
		fmt: Callable, on_change: Callable) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	var head := HBoxContainer.new()
	var l := label(text, 16, TEXT, false)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(l)
	var val := label(fmt.call(value), 16, color, false)
	head.add_child(val)
	v.add_child(head)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.focus_mode = Control.FOCUS_NONE
	s.scrollable = false   # the mouse wheel scrolls the page, not the slider
	s.custom_minimum_size = Vector2(0, 28)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.1)
	track.set_corner_radius_all(4)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(4)
	fill.shadow_color = Color(color, 0.5)
	fill.shadow_size = 6
	fill.content_margin_top = 3
	fill.content_margin_bottom = 3
	s.add_theme_stylebox_override("slider", track)
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill)
	s.add_theme_icon_override("grabber", _knob())
	s.add_theme_icon_override("grabber_highlight", _knob())
	s.value_changed.connect(func(x: float):
		val.text = fmt.call(x)
		on_change.call(x))
	v.add_child(s)
	v.set_meta("slider", s)
	v.set_meta("readout", val)
	v.set_meta("fmt", fmt)
	return v


## Updates a slider_row (knob and readout) without firing its callback.
static func set_slider(row: VBoxContainer, value: float) -> void:
	(row.get_meta("slider") as HSlider).set_value_no_signal(value)
	(row.get_meta("readout") as Label).text = (row.get_meta("fmt") as Callable).call(value)
