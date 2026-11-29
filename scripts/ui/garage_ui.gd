class_name GarageUI
extends CanvasLayer
## Neon garage overlay for the showroom: top bar with tabs (SHOWROOM /
## CAR SETUP / RACE), the selected car's name, translucent tiles for stats
## and paint, carousel dots, a big RACE button and a slide-out side menu
## (Profile, Settings, Controls, Credits, Quit). It only shows state and
## emits signals; Showroom and main.gd own the logic.

signal race_requested
signal nudge(direction: int)
signal paint_picked(color: Color)
signal graphics_changed(high: bool)
signal effects_changed(enabled: bool)
signal customize_controls

const TABS := ["SHOWROOM", "CAR SETUP", "RACE"]
const TAB_COLORS := [Neon.CYAN, Neon.PINK, Neon.AMBER]
const SWATCHES := [
	Color(0.1, 0.6, 1.0), Color(0.1, 0.9, 1.0), Color(0.45, 1.0, 0.35), Color(1.0, 0.62, 0.1),
	Color(1.0, 0.3, 0.75), Color(0.6, 0.4, 1.0), Color(1.0, 0.18, 0.2), Color(0.95, 0.95, 1.0),
	Color(0.12, 0.12, 0.14), Color(1.0, 0.9, 0.2)]
const STAT_KEYS := [["speed", "TOP SPEED", Neon.CYAN], ["accel", "ACCEL", Neon.LIME],
	["handling", "HANDLING", Neon.PINK], ["boost", "BOOST", Neon.AMBER], ["air", "AIR CONTROL", Neon.VIOLET]]
const MENU_W := 400.0
const PANEL_TEXT_W := 400.0   ## wrap width for text in the right panel
const MENU_TEXT_W := 330.0    ## wrap width for text in the side menu

var car_index := 0
var effects_on := true

var _root: Control
var _tab_buttons: Array[Button] = []
var _tab_pages: Array[Control] = []
var _tab_panel: PanelContainer
var _current_tab := 0
var _car_name: Label
var _car_tag: Label
var _car_num: Label
var _stat_tiles := {}
var _credit_label: Label
var _swatch_buttons: Array[Button] = []
var _dots: Array[Panel] = []
var _racers_btns: Array[Button] = []
var _laps_value: Label
var _profile_chip: Label
var _menu_panel: PanelContainer
var _menu_dim: ColorRect
var _menu_open := false
var _menu_pages := {}
var _race_btn: Button
var _gfx_btn: Button
var _fx_btn: Button
var _touch_btn: Button
var _name_edit: LineEdit
var _profile_stats: Label


func _ready() -> void:
	layer = 4
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE  # empty space = swipe area
	add_child(_root)
	_build_top_bar()
	_build_car_title()
	_build_tab_panel()
	_build_footer()
	_build_side_menu()
	_select_tab(0)
	# Buttons don't take keyboard focus: arrows/d-pad spin the carousel and
	# Enter / pad A starts the race instead.
	for b in _root.find_children("*", "Button", true, false):
		(b as Button).focus_mode = Control.FOCUS_NONE
	visible = false


# ------------------------------------------------------------------ top bar --

func _build_top_bar() -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 14)
	Neon.place(bar, Control.PRESET_TOP_WIDE, 24, 20, -24, 84)
	_root.add_child(bar)
	var menu_btn := Neon.button("☰", Neon.CYAN, 30, Vector2(64, 60))
	menu_btn.pressed.connect(toggle_menu)
	bar.add_child(menu_btn)
	var logo := Neon.label("RACE AIR", 38, Neon.CYAN)
	logo.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(logo)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(spacer)
	for i in TABS.size():
		var b := Neon.button(TABS[i], TAB_COLORS[i], 20, Vector2(170, 56))
		b.toggle_mode = true
		b.pressed.connect(_select_tab.bind(i))
		bar.add_child(b)
		_tab_buttons.append(b)
	var spacer2 := Control.new()
	spacer2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(spacer2)
	var chip := Neon.panel(Neon.VIOLET, 0.1, 30, 6)
	_profile_chip = Neon.label("", 18, Neon.TEXT, false)
	chip.add_child(_profile_chip)
	bar.add_child(chip)


func _select_tab(i: int) -> void:
	_current_tab = i
	for k in _tab_buttons.size():
		_tab_buttons[k].button_pressed = (k == i)
	for k in _tab_pages.size():
		_tab_pages[k].visible = (k == i)
	_tab_panel.add_theme_stylebox_override("panel", Neon.glass(TAB_COLORS[i], 0.14, 18, 14))
	# Fade the new page in.
	var page := _tab_pages[i]
	page.modulate.a = 0.0
	create_tween().tween_property(page, "modulate:a", 1.0, 0.22)


# ---------------------------------------------------------------- car title --

func _build_car_title() -> void:
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 2)
	Neon.place(v, Control.PRESET_TOP_LEFT, 40, 120, 640, 320)
	_root.add_child(v)
	_car_num = Neon.label("01 / 04", 20, Neon.DIM, false)
	v.add_child(_car_num)
	_car_name = Neon.label("", 76, Neon.CYAN)
	v.add_child(_car_name)
	_car_tag = Neon.label("", 26, Neon.TEXT, false)
	v.add_child(_car_tag)
	var hint := Neon.label("◀  swipe to spin the carousel  ▶", 17, Neon.DIM, false)
	v.add_child(hint)


# ---------------------------------------------------------------- tab panel --

func _build_tab_panel() -> void:
	_tab_panel = Neon.panel(Neon.CYAN, 0.14, 18, 14)
	Neon.place(_tab_panel, Control.PRESET_RIGHT_WIDE, -470, 110, -28, -140)
	_root.add_child(_tab_panel)
	# A container (not a bare Control) so pages fill the panel's width and
	# word-wrapped text wraps at that width; only the visible page takes space.
	var stack := VBoxContainer.new()
	_tab_panel.add_child(stack)
	_tab_pages = [_build_showroom_page(), _build_setup_page(), _build_race_page()]
	for p in _tab_pages:
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stack.add_child(p)


func _section(text: String, color: Color) -> Label:
	var l := Neon.label(text, 20, color)
	return l


func _build_showroom_page() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.add_child(_section("PERFORMANCE", Neon.CYAN))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(grid)
	for s in STAT_KEYS:
		var tile := Neon.stat_tile(s[1], 70, s[2])
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(tile)
		_stat_tiles[s[0]] = tile
	_credit_label = Neon.label("", 13, Neon.DIM, false)
	_credit_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_credit_label.custom_minimum_size.x = PANEL_TEXT_W
	v.add_child(_credit_label)
	return v


func _build_setup_page() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.add_child(_section("PAINT", Neon.PINK))
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	v.add_child(grid)
	for c in SWATCHES:
		var b := Button.new()
		b.custom_minimum_size = Vector2(70, 70)
		var normal := Neon.glass(c, 0.6, 12, 6)
		normal.bg_color = Color(c, 0.85)
		var hover := normal.duplicate()
		hover.shadow_size = 16
		b.add_theme_stylebox_override("normal", normal)
		b.add_theme_stylebox_override("hover", hover)
		b.add_theme_stylebox_override("pressed", hover)
		b.add_theme_stylebox_override("focus", hover)
		b.pressed.connect(func():
			Sound.ui("confirm")
			paint_picked.emit(c))
		grid.add_child(b)
		_swatch_buttons.append(b)
	var note := Neon.label("Paint is saved per car. Rivals keep their own colours.", 15, Neon.DIM, false)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = PANEL_TEXT_W
	v.add_child(note)
	v.add_child(_section("LIVERY", Neon.PINK))
	var trim := Neon.label("Neon trim, underglow and light trails follow your paint.", 15, Neon.TEXT, false)
	trim.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	trim.custom_minimum_size.x = PANEL_TEXT_W
	v.add_child(trim)
	return v


func _build_race_page() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	v.add_child(_section("RACERS", Neon.AMBER))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	for n in [3, 4]:
		var b := Neon.button("%d RACERS" % n, Neon.AMBER, 20, Vector2(190, 64))
		b.toggle_mode = true
		b.pressed.connect(func():
			Profile.racers = n
			Profile.save_profile()
			refresh())
		row.add_child(b)
		_racers_btns.append(b)
	v.add_child(_section("LAPS", Neon.AMBER))
	var lrow := HBoxContainer.new()
	lrow.add_theme_constant_override("separation", 10)
	v.add_child(lrow)
	var minus := Neon.button("−", Neon.AMBER, 30, Vector2(64, 64))
	minus.pressed.connect(func(): _change_laps(-1))
	var plus := Neon.button("+", Neon.AMBER, 30, Vector2(64, 64))
	plus.pressed.connect(func(): _change_laps(1))
	var lp := Neon.panel(Neon.AMBER, 0.1, 10, 4)
	lp.custom_minimum_size = Vector2(110, 64)
	_laps_value = Neon.label("3", 32, Color.WHITE)
	_laps_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lp.add_child(_laps_value)
	lrow.add_child(minus)
	lrow.add_child(lp)
	lrow.add_child(plus)
	v.add_child(_section("TRACK", Neon.AMBER))
	var t := Neon.label("Skyline Circuit · 1.1 km\nLoop · banked turns · jump gap · corkscrew", 17, Neon.TEXT, false)
	v.add_child(t)
	return v


func _change_laps(d: int) -> void:
	Profile.laps = clampi(Profile.laps + d, 1, 9)
	Profile.save_profile()
	refresh()


# ------------------------------------------------------------------- footer --

func _build_footer() -> void:
	var nav := HBoxContainer.new()
	nav.alignment = BoxContainer.ALIGNMENT_CENTER
	nav.add_theme_constant_override("separation", 18)
	Neon.place(nav, Control.PRESET_CENTER_BOTTOM, -260, -120, 260, -50)
	_root.add_child(nav)
	var left := Neon.button("◀", Neon.CYAN, 28, Vector2(70, 64))
	left.pressed.connect(func(): nudge.emit(-1))
	nav.add_child(left)
	for i in CarRoster.ENTRIES.size():
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(18, 18)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nav.add_child(dot)
		_dots.append(dot)
	var right := Neon.button("▶", Neon.CYAN, 28, Vector2(70, 64))
	right.pressed.connect(func(): nudge.emit(1))
	nav.add_child(right)

	_race_btn = Neon.button("RACE  ▶", Neon.AMBER, 34, Vector2(300, 84))
	Neon.place(_race_btn, Control.PRESET_BOTTOM_RIGHT, -330, -124, -30, -40)
	_race_btn.pressed.connect(func(): race_requested.emit())
	_root.add_child(_race_btn)


# --------------------------------------------------------------- side menu --

func _build_side_menu() -> void:
	_menu_dim = ColorRect.new()
	_menu_dim.color = Color(0, 0, 0.02, 0.55)
	_menu_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_dim.visible = false
	_menu_dim.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			toggle_menu())
	_root.add_child(_menu_dim)

	_menu_panel = Neon.panel(Neon.CYAN, 0.2, 0, 18)
	_menu_panel.add_theme_stylebox_override("panel", _menu_style())
	Neon.place(_menu_panel, Control.PRESET_LEFT_WIDE, -MENU_W - 40, 0, -40, 0)
	_root.add_child(_menu_panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_menu_panel.add_child(scroll)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	v.add_child(head)
	var avatar := Neon.panel(Neon.PINK, 0.5, 40, 10)
	avatar.custom_minimum_size = Vector2(72, 72)
	var initials := Neon.label("P", 34, Color.WHITE)
	initials.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	initials.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	avatar.add_child(initials)
	head.add_child(avatar)
	var hv := VBoxContainer.new()
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hv)
	_name_edit = LineEdit.new()
	_name_edit.max_length = 14
	_name_edit.add_theme_font_size_override("font_size", 24)
	_name_edit.add_theme_stylebox_override("normal", Neon.glass(Neon.CYAN, 0.05, 8, 0, 1))
	_name_edit.add_theme_stylebox_override("focus", Neon.glass(Neon.CYAN, 0.15, 8, 8, 2))
	_name_edit.text_changed.connect(func(t: String):
		Profile.player_name = t.strip_edges().to_upper() if t.strip_edges() != "" else "PILOT"
		initials.text = Profile.player_name.substr(0, 1)
		Profile.save_profile()
		_refresh_chip())
	hv.add_child(_name_edit)
	hv.add_child(Neon.label("PILOT PROFILE", 14, Neon.DIM, false))
	_menu_pages["initials"] = initials

	var close := Neon.button("✕", Neon.PINK, 22, Vector2(52, 52))
	close.pressed.connect(toggle_menu)
	head.add_child(close)

	var items := [["PROFILE", Neon.PINK], ["SETTINGS", Neon.CYAN], ["CONTROLS", Neon.LIME], ["CREDITS", Neon.VIOLET]]
	for it in items:
		var b := Neon.button(it[0], it[1], 22, Vector2(0, 58))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		v.add_child(b)
		var page := _build_menu_page(it[0], it[1])
		page.visible = false
		v.add_child(page)
		_menu_pages[it[0]] = page
		b.pressed.connect(func():
			for k in ["PROFILE", "SETTINGS", "CONTROLS", "CREDITS"]:
				_menu_pages[k].visible = (k == it[0]) and not _menu_pages[k].visible)
	var quit := Neon.button("QUIT GAME", Color(1, 0.25, 0.3), 22, Vector2(0, 58))
	quit.alignment = HORIZONTAL_ALIGNMENT_LEFT
	quit.pressed.connect(func(): get_tree().quit())
	v.add_child(quit)


func _menu_style() -> StyleBoxFlat:
	var sb := Neon.glass(Neon.CYAN, 0.25, 0, 22)
	sb.border_width_left = 0
	sb.border_width_top = 0
	sb.border_width_bottom = 0
	sb.set_content_margin_all(22)
	return sb


func _build_menu_page(id: String, color: Color) -> Control:
	var p := Neon.panel(color, 0.08, 10, 4)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	match id:
		"PROFILE":
			_profile_stats = Neon.label("", 18, Neon.TEXT, false)
			v.add_child(_profile_stats)
		"SETTINGS":
			_gfx_btn = Neon.button("", Neon.CYAN, 18, Vector2(0, 50))
			_gfx_btn.pressed.connect(func():
				Graphics.high_quality = not Graphics.high_quality
				Profile.save_profile()
				graphics_changed.emit(Graphics.high_quality)
				refresh())
			v.add_child(_gfx_btn)
			_fx_btn = Neon.button("", Neon.CYAN, 18, Vector2(0, 50))
			_fx_btn.pressed.connect(func():
				effects_on = not effects_on
				effects_changed.emit(effects_on)
				refresh())
			v.add_child(_fx_btn)
			_touch_btn = Neon.button("", Neon.LIME, 18, Vector2(0, 50))
			_touch_btn.pressed.connect(func():
				var modes := ["auto", "on", "off"]
				Profile.touch_mode = modes[(modes.find(Profile.touch_mode) + 1) % modes.size()]
				Profile.save_profile()
				refresh())
			v.add_child(_touch_btn)
			var cust := Neon.button("CUSTOMIZE TOUCH CONTROLS", Neon.LIME, 18, Vector2(0, 50))
			cust.focus_mode = Control.FOCUS_NONE
			cust.pressed.connect(func():
				toggle_menu()
				customize_controls.emit())
			v.add_child(cust)
			for row in [["MUSIC", "music_volume"], ["SOUND FX", "sfx_volume"]]:
				var h := HBoxContainer.new()
				h.add_theme_constant_override("separation", 10)
				var l := Neon.label(row[0], 16, Neon.TEXT, false)
				l.custom_minimum_size.x = 110
				h.add_child(l)
				var sl := HSlider.new()
				sl.min_value = 0.0
				sl.max_value = 1.0
				sl.step = 0.05
				sl.value = Profile.music_volume if row[1] == "music_volume" else Profile.sfx_volume
				sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				sl.custom_minimum_size = Vector2(170, 32)
				sl.value_changed.connect(func(val: float):
					if row[1] == "music_volume":
						Profile.music_volume = val
					else:
						Profile.sfx_volume = val
					Profile.save_profile()
					if Sound.instance != null:
						Sound.instance.apply_volumes()
					Sound.ui("tick"))
				h.add_child(sl)
				v.add_child(h)
			var n := Neon.label("Low graphics turns off reflections, ambient occlusion, volumetric fog, shadows and car interiors. Changes apply to the next race for cars.", 14, Neon.DIM, false)
			n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			n.custom_minimum_size.x = MENU_TEXT_W
			v.add_child(n)
		"CONTROLS":
			var c := Neon.label(
				"KEYBOARD\nW/S drive · A/D steer · SPACE jump\nSPACE in air = double jump\nSHIFT boost · Q/E air roll · W/S pitch in air\nALT+steer air roll · C look back\nCTRL drift · R reset · ESC pause\n\nGAMEPAD\nRT/LT drive · L-stick steer & pitch\nA jump · B boost · LB/RB air roll\nX drift · Y reset · START pause\n\nTOUCH\nStick: steer, up = drive, down = brake\nA boost · B jump · X+stick air roll · Y look back\nCustomize in Settings\n\nGARAGE\nSwipe or drag to spin · ◀ ▶ / arrows to step", 15, Neon.TEXT, false)
			c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			c.custom_minimum_size.x = MENU_TEXT_W
			v.add_child(c)
		"CREDITS":
			var c := Neon.label("Race Air: code, shaders, track, city and UI are original.\n\n" + "\n\n".join(_credit_lines()) + "\n\nFull details and licence terms in CREDITS.md. Not affiliated with any car manufacturer. Non-commercial build.", 14, Neon.TEXT, false)
			c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			c.custom_minimum_size.x = MENU_TEXT_W
			v.add_child(c)
	return p


func _credit_lines() -> Array:
	var out := []
	for e in CarRoster.ENTRIES:
		if e["credit"] != "":
			out.append(e["name"] + ": " + e["credit"])
	return out


func toggle_menu() -> void:
	_menu_open = not _menu_open
	Sound.ui("whoosh")
	_menu_dim.visible = true
	var tw := create_tween().set_parallel(true)
	var to_x := 0.0 if _menu_open else -MENU_W - 40.0
	tw.tween_property(_menu_panel, "offset_left", to_x, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_menu_panel, "offset_right", to_x + MENU_W, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_menu_dim, "color:a", 0.55 if _menu_open else 0.0, 0.25)
	if not _menu_open:
		tw.chain().tween_callback(func(): _menu_dim.visible = false)
	refresh()


func is_menu_open() -> bool:
	return _menu_open


# ------------------------------------------------------------------ refresh --

func show_car(index: int) -> void:
	car_index = index
	var e := CarRoster.get_entry(index)
	var col := Profile.paint_for(index)
	_car_name.text = String(e["name"]).to_upper()
	_car_name.add_theme_color_override("font_color", col.lightened(0.15))
	_car_name.add_theme_color_override("font_shadow_color", Color(col, 0.6))
	_car_tag.text = e["tagline"]
	_car_num.text = "%02d / %02d" % [index + 1, CarRoster.ENTRIES.size()]
	for s in STAT_KEYS:
		var r := CarRoster.rating(e["stats"][s[0]])
		var tile: Control = _stat_tiles[s[0]]
		(tile.find_child("Value", true, false) as Label).text = str(int(r))
		var bar := tile.find_child("Bar", true, false) as ProgressBar
		create_tween().tween_property(bar, "value", r, 0.35).set_trans(Tween.TRANS_CUBIC)
	_credit_label.text = "Model: " + String(e["credit"])
	for i in _dots.size():
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(9)
		var on := i == index
		sb.bg_color = Neon.CYAN if on else Color(1, 1, 1, 0.18)
		sb.shadow_color = Color(Neon.CYAN, 0.7 if on else 0.0)
		sb.shadow_size = 8 if on else 0
		_dots[i].add_theme_stylebox_override("panel", sb)
	refresh()


func refresh() -> void:
	for i in _racers_btns.size():
		_racers_btns[i].button_pressed = (i + 3 == Profile.racers)
	_laps_value.text = str(Profile.laps)
	_gfx_btn.text = "GRAPHICS:  " + ("HIGH" if Graphics.high_quality else "LOW")
	_fx_btn.text = "CAMERA FX:  " + ("ON" if effects_on else "OFF")
	_touch_btn.text = "TOUCH CONTROLS:  " + String(Profile.touch_mode).to_upper()
	var best := Hud.format_time(Profile.best_time) if Profile.best_time > 0.0 else "—"
	_profile_stats.text = "RACES   %d\nWINS     %d\nPODIUMS  %d\nBEST RACE  %s" % [Profile.races, Profile.wins, Profile.podiums, best]
	if _name_edit.text != Profile.player_name and not _name_edit.has_focus():
		_name_edit.text = Profile.player_name
		(_menu_pages["initials"] as Label).text = Profile.player_name.substr(0, 1)
	var col := Profile.paint_for(car_index)
	for i in _swatch_buttons.size():
		var b := _swatch_buttons[i]
		var picked: bool = SWATCHES[i].is_equal_approx(col)
		var sb: StyleBoxFlat = b.get_theme_stylebox("normal").duplicate()
		sb.border_color = Color.WHITE if picked else Color(SWATCHES[i], 0.9)
		sb.set_border_width_all(4 if picked else 2)
		b.add_theme_stylebox_override("normal", sb)
	_refresh_chip()


func _refresh_chip() -> void:
	_profile_chip.text = "  %s   ·   %d WINS  " % [Profile.player_name, Profile.wins]


func show_garage(index: int) -> void:
	visible = true
	show_car(index)
	_root.modulate.a = 0.0
	create_tween().tween_property(_root, "modulate:a", 1.0, 0.3)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("pause"):
		toggle_menu()
		get_viewport().set_input_as_handled()
	elif not _menu_open and (event.is_action_pressed("ui_accept") or event.is_action_pressed("jump")):
		race_requested.emit()
		get_viewport().set_input_as_handled()
