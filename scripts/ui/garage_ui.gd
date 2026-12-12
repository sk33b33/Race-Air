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
signal style_picked(kind: String, index: int)
signal graphics_changed
signal track_previewed(index: int)
signal effects_changed(enabled: bool)
signal customize_controls
signal customize_keys
signal tutorial_requested

const TABS := ["SHOWROOM", "CAR SETUP", "UPGRADES", "RACE"]
const TAB_COLORS := [Neon.CYAN, Neon.PINK, Neon.LIME, Neon.AMBER]   ## accent per tab (only the RACE button still uses one)
const TAB_ICONS := ["showroom", "setup", "engine", "race"]
const SWATCHES := [
	Color(0.1, 0.6, 1.0), Color(0.1, 0.9, 1.0), Color(0.45, 1.0, 0.35), Color(1.0, 0.62, 0.1),
	Color(1.0, 0.3, 0.75), Color(0.6, 0.4, 1.0), Color(1.0, 0.18, 0.2), Color(0.95, 0.95, 1.0),
	Color(0.12, 0.12, 0.14), Color(1.0, 0.9, 0.2)]
## Paints earned with achievements: [colour, achievement id].
const UNLOCK_PAINTS := [[Color(0.93, 0.9, 0.86), "no_boost_win"], [Color(1.0, 0.42, 0.25), "big_air"], [Color(0.85, 0.66, 0.22), "hard_win"]]
const STAT_KEYS := [["speed", "TOP SPEED", Neon.CYAN], ["accel", "ACCEL", Neon.LIME],
	["handling", "HANDLING", Neon.PINK], ["boost", "BOOST", Neon.AMBER], ["air", "AIR CONTROL", Neon.VIOLET],
	["brakes", "BRAKING", Color(1, 0.35, 0.35)]]
const MENU_W := 460.0
const PANEL_TEXT_W := 400.0   ## wrap width for text in the right panel
const MENU_TEXT_W := 360.0    ## wrap width for text in the side menu

var car_index := 0
var effects_on := true   ## mirrors Profile.camera_fx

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
var _upg_rows := {}       ## part id -> {pips, effect, button}
var _upg_credits: Label
var _swatch_buttons: Array[Button] = []
var _dots: Array[Panel] = []
var _race_rows := {}
var _style_rows := {}     ## kind -> {label: Label, buttons: Array[Button]}
var _mode_hint: Label
var _track_tag: Label
var _laps_value: Label
var _profile_chip: Label
var _menu_panel: PanelContainer
var _menu_scroll: ScrollContainer
var _drag_active := false          ## a finger / mouse is dragging the menu
var _drag_moved := false
var _drag_start := Vector2.ZERO
var _drag_on_slider := false
var _drag_button: BaseButton
var _menu_dim: ColorRect
var _menu_open := false
var _menu_pages := {}
var _race_btn: Button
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
	effects_on = Profile.camera_fx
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
		var b := Neon.tab_button(TABS[i], TAB_ICONS[i])
		b.toggle_mode = true
		b.pressed.connect(_select_tab.bind(i))
		bar.add_child(b)
		_tab_buttons.append(b)
	var spacer2 := Control.new()
	spacer2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(spacer2)
	var chip := PanelContainer.new()
	chip.add_theme_stylebox_override("panel", Neon.grey_style(0.0, 30, 6, true))
	_profile_chip = Neon.label("", 18, Neon.TEXT, false)
	chip.add_child(_profile_chip)
	bar.add_child(chip)


func _select_tab(i: int) -> void:
	_current_tab = i
	for k in _tab_buttons.size():
		_tab_buttons[k].button_pressed = (k == i)
	for k in _tab_pages.size():
		_tab_pages[k].visible = (k == i)
	_tab_panel.add_theme_stylebox_override("panel", Neon.grey_style(0.1, 18, 14, true))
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
	_tab_panel = PanelContainer.new()
	_tab_panel.add_theme_stylebox_override("panel", Neon.grey_style(0.1, 18, 14, true))
	Neon.place(_tab_panel, Control.PRESET_RIGHT_WIDE, -470, 110, -28, -140)
	_root.add_child(_tab_panel)
	# A container (not a bare Control) so pages fill the panel's width and
	# word-wrapped text wraps at that width; only the visible page takes space.
	var stack := VBoxContainer.new()
	_tab_panel.add_child(stack)
	_tab_pages = [_build_showroom_page(), _build_setup_page(), _build_upgrades_page(), _build_race_page()]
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
	for idx in SWATCHES.size() + UNLOCK_PAINTS.size():
		var c: Color = SWATCHES[idx] if idx < SWATCHES.size() else UNLOCK_PAINTS[idx - SWATCHES.size()][0]
		var need: String = "" if idx < SWATCHES.size() else UNLOCK_PAINTS[idx - SWATCHES.size()][1]
		var b := Button.new()
		b.custom_minimum_size = Vector2(62, 62)
		var normal := Neon.glass(c, 0.6, 12, 6)
		normal.bg_color = Color(c, 0.85)
		var hover := normal.duplicate()
		hover.shadow_size = 16
		b.add_theme_stylebox_override("normal", normal)
		b.add_theme_stylebox_override("hover", hover)
		b.add_theme_stylebox_override("pressed", hover)
		b.add_theme_stylebox_override("focus", hover)
		b.pressed.connect(func():
			if need != "" and not Achievements.is_done(need):
				Sound.ui("tick")
				return
			Sound.ui("confirm")
			paint_picked.emit(c))
		b.set_meta("need", need)
		b.set_meta("color", c)
		grid.add_child(b)
		_swatch_buttons.append(b)
	var note := Neon.label("Paint is saved per car. Rivals keep their own colours.", 15, Neon.DIM, false)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = PANEL_TEXT_W
	v.add_child(note)
	for kind in [["rim", "RIMS"], ["glow", "UNDERGLOW"], ["flame", "BOOST FLAME"]]:
		v.add_child(_style_row(kind[0], kind[1]))
	var note2 := Neon.label("Dimmed \"?\" options unlock with achievements (☰ → Profile).", 14, Neon.DIM, false)
	note2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note2.custom_minimum_size.x = PANEL_TEXT_W
	v.add_child(note2)
	return v


## UPGRADES tab: one row per part for the car on show.
func _build_upgrades_page() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	_upg_credits = Neon.label("", 26, Neon.LIME)
	v.add_child(_upg_credits)
	var note := Neon.label("Earn credits from races, trials and achievements.", 13, Neon.DIM, false)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = PANEL_TEXT_W
	v.add_child(note)
	for p in Upgrades.PARTS:
		var pid: String = p["id"]
		var col: Color = p["color"]
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", Neon.grey_style(0.3, 12, 12, true))
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 4)
		card.add_child(box)
		var head := HBoxContainer.new()
		box.add_child(head)
		head.add_child(NeonIcon.make(String(p["icon"]), 22.0))
		var name_l := Neon.label("  " + String(p["name"]), 20, Neon.TEXT, false)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(name_l)
		var pips := Neon.label("", 20, Neon.TEXT, false)
		head.add_child(pips)
		var low := HBoxContainer.new()
		box.add_child(low)
		var effect := Neon.label(String(p["blurb"]), 13, Neon.DIM, false)
		effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		effect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		effect.custom_minimum_size.x = 150
		low.add_child(effect)
		var btn := Neon.button("", col, 14, Vector2(170, 34))
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(func():
			if Upgrades.buy(car_index, pid):
				Sound.ui("confirm")
				Haptics.pulse(40, 0.4)
				show_car(car_index)
			else:
				Sound.ui("tick"))
		low.add_child(btn)
		v.add_child(card)
		_upg_rows[pid] = {"pips": pips, "effect": effect, "button": btn}
	return v


func _refresh_upgrades() -> void:
	if _upg_credits == null:
		return
	_upg_credits.text = "%d CREDITS" % Profile.credits
	for p in Upgrades.PARTS:
		var pid: String = p["id"]
		var r: Dictionary = _upg_rows[pid]
		var l := Upgrades.level(car_index, pid)
		(r["pips"] as Label).text = "■".repeat(l) + "□".repeat(Upgrades.MAX_LEVEL - l)
		var cost := Upgrades.next_cost(car_index, pid)
		var b: Button = r["button"]
		b.text = "MAXED" if cost < 0 else "%d CR" % cost
		b.disabled = cost < 0 or Profile.credits < cost
	_refresh_chip()


## A titled row of small round swatches for one CarStyle option list.
func _style_row(kind: String, title: String) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	var head := _section(title, Neon.PINK)
	box.add_child(head)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 8)
	box.add_child(row)
	var buttons: Array[Button] = []
	var opts := CarStyle.options(kind)
	for i in opts.size():
		var opt: Dictionary = opts[i]
		var b := Button.new()
		b.custom_minimum_size = Vector2(40, 40)
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = opt["name"]
		b.add_theme_font_size_override("font_size", 14)
		row.add_child(b)
		buttons.append(b)
		b.pressed.connect(func():
			if not CarStyle.is_unlocked(opt):
				Sound.ui("tick")
				return
			Sound.ui("confirm")
			style_picked.emit(kind, i))
	_style_rows[kind] = {"label": head, "buttons": buttons, "title": title}
	return box


## Paints the style swatches: chosen one ringed, locked ones dimmed with a lock.
func _refresh_style_rows() -> void:
	for kind in _style_rows:
		var r: Dictionary = _style_rows[kind]
		var opts := CarStyle.options(kind)
		var chosen := CarStyle.index_for(car_index, kind)
		(r["label"] as Label).text = "%s  ·  %s" % [r["title"], opts[chosen]["name"]]
		for i in opts.size():
			var b: Button = r["buttons"][i]
			var c = opts[i]["color"]
			var col: Color = (Color(0.5, 0.52, 0.56) if kind == "rim" else Profile.paint_for(car_index)) if c == null else c
			var sb := StyleBoxFlat.new()
			sb.set_corner_radius_all(20)
			sb.bg_color = col if not (kind == "glow" and c != null and (c as Color).get_luminance() < 0.01) else Color(0.1, 0.1, 0.12)
			var picked := i == chosen
			sb.set_border_width_all(3 if picked else 1)
			sb.border_color = Color.WHITE if picked else Color(1, 1, 1, 0.25)
			sb.shadow_color = Color(col, 0.6 if picked else 0.0)
			sb.shadow_size = 8 if picked else 0
			for st in ["normal", "hover", "pressed"]:
				b.add_theme_stylebox_override(st, sb)
			var locked := not CarStyle.is_unlocked(opts[i])
			b.text = "?" if locked else ("✕" if kind == "glow" and c != null and (c as Color).get_luminance() < 0.01 else ("P" if c == null and kind != "rim" else ("S" if c == null else "")))
			b.modulate.a = 0.45 if locked else 1.0


func _build_race_page() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.add_child(_section("MODE", Neon.AMBER))
	_race_rows["mode"] = Neon.segmented(["RACE", "TIME TRIAL", "CHAMPIONSHIP"], 0, Neon.AMBER, func(i: int):
		Profile.mode = ["race", "trial", "champ"][i]
		Profile.save_profile()
		refresh())
	v.add_child(_race_rows["mode"])
	_mode_hint = Neon.label("", 14, Neon.DIM, false)
	_mode_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mode_hint.custom_minimum_size.x = PANEL_TEXT_W
	v.add_child(_mode_hint)
	v.add_child(_section("TRACK", Neon.AMBER))
	_race_rows["track"] = Neon.segmented(Track.LAYOUT_NAMES, 0, Neon.AMBER, func(i: int):
		Profile.track = i
		Profile.save_profile()
		track_previewed.emit(i)
		refresh())
	v.add_child(_race_rows["track"])
	_track_tag = Neon.label("", 14, Neon.TEXT, false)
	v.add_child(_track_tag)
	_race_rows["opponents"] = VBoxContainer.new()
	_race_rows["opponents"].add_theme_constant_override("separation", 10)
	v.add_child(_race_rows["opponents"])
	var opp: VBoxContainer = _race_rows["opponents"]
	opp.add_child(_section("AI DIFFICULTY", Neon.AMBER))
	_race_rows["difficulty"] = Neon.segmented(["EASY", "NORMAL", "HARD"], 1, Neon.AMBER, func(i: int):
		Profile.difficulty = i
		Profile.save_profile()
		refresh())
	opp.add_child(_race_rows["difficulty"])
	opp.add_child(_section("RACERS", Neon.AMBER))
	_race_rows["racers"] = Neon.segmented(["3 RACERS", "4 RACERS"], 1, Neon.AMBER, func(i: int):
		Profile.racers = i + 3
		Profile.save_profile()
		refresh())
	opp.add_child(_race_rows["racers"])
	v.add_child(_section("LAPS", Neon.AMBER))
	var lrow := HBoxContainer.new()
	lrow.add_theme_constant_override("separation", 10)
	v.add_child(lrow)
	var minus := Neon.button("−", Neon.AMBER, 28, Vector2(58, 52))
	minus.pressed.connect(func(): _change_laps(-1))
	var plus := Neon.button("+", Neon.AMBER, 28, Vector2(58, 52))
	plus.pressed.connect(func(): _change_laps(1))
	var lp := Neon.panel(Neon.AMBER, 0.1, 10, 4)
	lp.custom_minimum_size = Vector2(100, 52)
	_laps_value = Neon.label("3", 28, Color.WHITE)
	_laps_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lp.add_child(_laps_value)
	lrow.add_child(minus)
	lrow.add_child(lp)
	lrow.add_child(plus)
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
# Slide-out menu: glowing header with the pilot card, then a list of
# icon-tagged sections that expand like an accordion. Settings are grouped
# into titled cards with neon switches, segmented choices and sliders.

const MENU_ITEMS := [
	["PROFILE", "profile", "Pilot name and race record", Neon.PINK],
	["GRAPHICS", "graphics", "Quality, performance, effects, sky", Neon.CYAN],
	["CAMERA", "camera", "Chase distance, height, field of view", Neon.AMBER],
	["AUDIO", "audio", "Music and sound effects", Neon.VIOLET],
	["CONTROLS", "controls", "Keys, gamepad, touch layout", Neon.LIME],
	["CREDITS", "credits", "Car models and licences", Neon.DIM],
]

var _gfx_rows := {}      ## setting key -> switch / slider / segmented row
var _preset_row: HBoxContainer
var _cam_rows := {}
var _menu_buttons := {}


func _build_side_menu() -> void:
	_menu_dim = ColorRect.new()
	_menu_dim.color = Color(0, 0, 0.02, 0.55)
	_menu_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_dim.visible = false
	_menu_dim.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			toggle_menu())
	_root.add_child(_menu_dim)

	_menu_panel = PanelContainer.new()
	_menu_panel.add_theme_stylebox_override("panel", _menu_style())
	Neon.place(_menu_panel, Control.PRESET_LEFT_WIDE, -MENU_W - 40, 0, -40, 0)
	_root.add_child(_menu_panel)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 0)
	_menu_panel.add_child(outer)
	outer.add_child(_build_menu_header())

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 18 if side != "right" else 24)
	scroll.add_child(pad)
	outer.add_child(scroll)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_child(v)

	for it in MENU_ITEMS:
		var b := _menu_item(it[0], it[1], it[2], it[3])
		v.add_child(b)
		_menu_buttons[it[0]] = b
		var page := _build_menu_page(it[0], it[3])
		page.visible = false
		v.add_child(page)
		_menu_pages[it[0]] = page
		b.pressed.connect(func(): _open_menu_page(it[0]))
	var quit := _menu_item("QUIT GAME", "quit", "Close Race Air", Neon.GREY)
	quit.pressed.connect(func(): get_tree().quit())
	v.add_child(quit)
	var ver := Neon.label("RACE AIR  ·  settings save automatically", 12, Color(Neon.DIM, 0.7), false)
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(ver)
	_menu_scroll = scroll
	# Panels and boxes must not swallow touches, or the scroll container
	# never sees a drag that starts on a card.
	for c in pad.find_children("*", "Control", true, false):
		if c is not BaseButton and c is not Range and c is not LineEdit and (c as Control).mouse_filter == Control.MOUSE_FILTER_STOP:
			(c as Control).mouse_filter = Control.MOUSE_FILTER_PASS


func _open_menu_page(id: String) -> void:
	for it in MENU_ITEMS:
		var k: String = it[0]
		var open: bool = (k == id) and not _menu_pages[k].visible
		_menu_pages[k].visible = open
		(_menu_buttons[k].find_child("Chevron", true, false) as Label).text = "▾" if open else "▸"


## Header: gradient glow banner, avatar ring with initials, name field.
func _build_menu_header() -> Control:
	var banner := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.03, 0.12, 0.9)
	sb.border_width_bottom = 2
	sb.border_color = Color(Neon.PINK, 0.9)
	sb.shadow_color = Color(Neon.PINK, 0.35)
	sb.shadow_size = 14
	sb.set_content_margin_all(18)
	sb.content_margin_top = 22
	banner.add_theme_stylebox_override("panel", sb)
	# Diagonal neon gradient behind the header content.
	var grad := Gradient.new()
	grad.set_color(0, Color(Neon.PINK, 0.35))
	grad.set_color(1, Color(Neon.CYAN, 0.05))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(1, 1)
	var bg := TextureRect.new()
	bg.texture = gt
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.add_child(bg)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	banner.add_child(col)
	var top := HBoxContainer.new()
	col.add_child(top)
	var title := Neon.label("PILOT MENU", 15, Neon.CYAN)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var close := Neon.button("✕", Neon.PINK, 20, Vector2(46, 46))
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(toggle_menu)
	top.add_child(close)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	col.add_child(head)
	var avatar := Neon.panel(Neon.PINK, 0.55, 44, 16)
	var asb: StyleBoxFlat = avatar.get_theme_stylebox("panel").duplicate()
	asb.set_border_width_all(3)
	asb.border_color = Color.WHITE.lerp(Neon.PINK, 0.4)
	avatar.add_theme_stylebox_override("panel", asb)
	avatar.custom_minimum_size = Vector2(80, 80)
	var initials := Neon.label("P", 38, Color.WHITE)
	initials.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	initials.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	avatar.add_child(initials)
	head.add_child(avatar)
	var hv := VBoxContainer.new()
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(hv)
	_name_edit = LineEdit.new()
	_name_edit.max_length = 14
	_name_edit.add_theme_font_size_override("font_size", 26)
	_name_edit.add_theme_color_override("font_color", Color.WHITE)
	_name_edit.add_theme_stylebox_override("normal", Neon.glass(Neon.CYAN, 0.0, 8, 0, 1))
	_name_edit.add_theme_stylebox_override("focus", Neon.glass(Neon.CYAN, 0.15, 8, 8, 2))
	_name_edit.text_changed.connect(func(t: String):
		Profile.player_name = t.strip_edges().to_upper() if t.strip_edges() != "" else "PILOT"
		initials.text = Profile.player_name.substr(0, 1)
		Profile.save_profile()
		_refresh_chip())
	hv.add_child(_name_edit)
	_profile_stats = Neon.label("", 14, Neon.DIM, false)
	hv.add_child(_profile_stats)
	_menu_pages["initials"] = initials
	return banner


## Menu entry: accent bar, icon badge, title + subtitle, chevron.
func _menu_item(title: String, icon: String, sub: String, _color: Color) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 70)
	b.focus_mode = Control.FOCUS_NONE
	var normal := Neon.grey_style(0.0, 10, 8)
	var hover := Neon.grey_style(0.3, 10, 8)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("hover_pressed", hover)
	b.pressed.connect(func(): Sound.ui("click"))
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 16
	h.offset_right = -14
	h.add_theme_constant_override("separation", 14)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var badge := PanelContainer.new()
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color(1, 1, 1, 0.08)
	bsb.border_color = Color(1, 1, 1, 0.3)
	bsb.set_border_width_all(1)
	bsb.set_corner_radius_all(21)
	bsb.set_content_margin_all(8)
	badge.add_theme_stylebox_override("panel", bsb)
	badge.custom_minimum_size = Vector2(42, 42)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(NeonIcon.make(icon, 24.0))
	h.add_child(badge)
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	tv.add_theme_constant_override("separation", 0)
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_child(Neon.label(title, 20, Neon.TEXT, false))
	tv.add_child(Neon.label(sub, 13, Neon.DIM, false))
	h.add_child(tv)
	var chev := Neon.label("▸", 22, Neon.DIM, false)
	chev.name = "Chevron"
	chev.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(chev)
	for c in h.get_children():
		if c is Control:
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


func _menu_style() -> StyleBoxFlat:
	var sb := Neon.glass(Neon.CYAN, 0.3, 0, 26)
	sb.bg_color = Color(0.02, 0.03, 0.07, 0.93)
	sb.border_width_left = 0
	sb.border_width_top = 0
	sb.border_width_bottom = 0
	sb.border_width_right = 3
	sb.set_content_margin_all(0)
	return sb


## A wrapping hint line for inside a card.
func _hint(text: String) -> Label:
	var n := Neon.label(text, 13, Neon.DIM, false)
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.custom_minimum_size.x = MENU_TEXT_W
	return n


## Sets a graphics value, saves and applies it live.
func _gfx(key: String, value) -> void:
	Graphics.set_value(key, value)
	_after_gfx()


func _after_gfx() -> void:
	Profile.save_profile()
	graphics_changed.emit()
	_sync_gfx_rows()


func _gfx_switch(card: VBoxContainer, text: String, key: String, color: Color) -> void:
	var row := Neon.switch_row(text, color, Graphics.get_value(key), func(on: bool): _gfx(key, on))
	card.add_child(row)
	_gfx_rows[key] = row


func _build_menu_page(id: String, color: Color) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	match id:
		"PROFILE":
			var c := Neon.card("RACE RECORD", "chart", Neon.PINK)
			var grid := GridContainer.new()
			grid.columns = 2
			grid.add_theme_constant_override("h_separation", 8)
			grid.add_theme_constant_override("v_separation", 8)
			for k in [["RACES", Neon.CYAN], ["WINS", Neon.AMBER], ["PODIUMS", Neon.LIME], ["BEST", Neon.PINK]]:
				var t := Neon.panel(k[1], 0.1, 10, 4)
				t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				var tv := VBoxContainer.new()
				tv.add_theme_constant_override("separation", 0)
				t.add_child(tv)
				tv.add_child(Neon.label(k[0], 12, Neon.DIM, false))
				var num := Neon.label("0", 24, Color.WHITE)
				tv.add_child(num)
				_menu_pages["stat_" + k[0]] = num
				grid.add_child(t)
			c.add_child(grid)
			c.add_child(_hint("Tap your name above to change it."))
			v.add_child(Neon.card_root(c))
			var ac := Neon.card("ACHIEVEMENTS", "trophy", Neon.AMBER)
			var al := Neon.label("", 15, Neon.TEXT, false)
			al.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			al.custom_minimum_size.x = MENU_TEXT_W
			ac.add_child(al)
			_menu_pages["achievements"] = al
			_menu_pages["ach_card"] = ac
			v.add_child(Neon.card_root(ac))
		"GRAPHICS":
			var q := Neon.card("QUALITY PRESET", "graphics", Neon.CYAN)
			_preset_row = Neon.segmented(["LOW", "MED", "HIGH", "CUSTOM"], 0, Neon.CYAN, func(i: int):
				if i < 3:
					Graphics.set_preset(["low", "medium", "high"][i])
					_after_gfx()
				else:
					_sync_gfx_rows())
			q.add_child(_preset_row)
			q.add_child(_hint("LOW is best for phones. Any change below switches to CUSTOM."))
			v.add_child(Neon.card_root(q))

			var p := Neon.card("PERFORMANCE", "bolt", Neon.LIME)
			var sc := Neon.slider_row("Render resolution", Neon.LIME, 0.5, 1.0, 0.05,
					Graphics.get_value("render_scale"), func(x): return "%d%%" % roundi(x * 100.0),
					func(x): _gfx("render_scale", x))
			p.add_child(sc)
			_gfx_rows["render_scale"] = sc
			p.add_child(Neon.label("Frame rate limit", 16, Neon.TEXT, false))
			var fps := Neon.segmented(["30", "60", "MAX"], 1, Neon.LIME, func(i: int):
				_gfx("fps_limit", [30, 60, 0][i]))
			p.add_child(fps)
			_gfx_rows["fps_limit"] = fps
			p.add_child(Neon.label("Anti-aliasing (MSAA)", 16, Neon.TEXT, false))
			var aa := Neon.segmented(["OFF", "2×", "4×"], 0, Neon.LIME, func(i: int):
				_gfx("msaa", [0, 2, 4][i]))
			p.add_child(aa)
			_gfx_rows["msaa"] = aa
			var fps_sw := Neon.switch_row("Show FPS counter", Neon.LIME, Graphics.show_fps, func(on: bool):
				Graphics.show_fps = on
				Profile.save_profile()
				graphics_changed.emit())
			p.add_child(fps_sw)
			_gfx_rows["show_fps"] = fps_sw
			p.add_child(_hint("Lower resolution and a 30/60 cap are the biggest wins if the game lags."))
			v.add_child(Neon.card_root(p))

			var e := Neon.card("EFFECTS", "sparkle", Neon.PINK)
			_gfx_switch(e, "Bloom glow", "bloom", Neon.PINK)
			_gfx_switch(e, "Boost motion blur", "motion_blur", Neon.PINK)
			var blur := Neon.slider_row("Distance blur", Neon.PINK, 0.0, 1.0, 0.05,
					Graphics.get_value("blur"), func(x): return "OFF" if x < 0.01 else "%d%%" % roundi(x * 100.0),
					func(x): _gfx("blur", x))
			e.add_child(blur)
			_gfx_rows["blur"] = blur
			_gfx_switch(e, "Reflections", "reflections", Neon.PINK)
			_gfx_switch(e, "Ambient occlusion", "ambient_occlusion", Neon.PINK)
			_gfx_switch(e, "Volumetric fog", "fog", Neon.PINK)
			e.add_child(Neon.label("Shadows", 16, Neon.TEXT, false))
			var sh := Neon.segmented(["OFF", "LOW", "HIGH"], 0, Neon.PINK, func(i: int): _gfx("shadows", i))
			e.add_child(sh)
			_gfx_rows["shadows"] = sh
			_gfx_switch(e, "Glass refraction", "refraction", Neon.PINK)
			_gfx_switch(e, "Particles (boost, sparks)", "particles", Neon.PINK)
			_gfx_switch(e, "Car lights & headlight beams", "car_lights", Neon.PINK)
			_gfx_switch(e, "Track lamp lights", "lamp_lights", Neon.PINK)
			_gfx_switch(e, "High detail (car interiors)", "detail", Neon.PINK)
			e.add_child(_hint("High detail applies from the next race."))
			v.add_child(Neon.card_root(e))

			var b := Neon.card("BACKGROUND", "moon", Neon.VIOLET)
			_gfx_switch(b, "Sky motion (aurora, shooting stars)", "sky_motion", Neon.VIOLET)
			_gfx_switch(b, "Searchlights", "searchlights", Neon.VIOLET)
			_gfx_switch(b, "Floating light motes", "motes", Neon.VIOLET)
			v.add_child(Neon.card_root(b))
		"CAMERA":
			var c := Neon.card("CHASE CAMERA", "camera", Neon.AMBER)
			var style := Neon.segmented(["DYNAMIC", "BALANCED", "STEADY"], Profile.cam_style, Neon.AMBER, func(i: int):
				Profile.cam_style = i
				Profile.save_profile())
			c.add_child(Neon.label("View style", 16, Neon.TEXT, false))
			c.add_child(style)
			c.add_child(_hint("DYNAMIC: the camera drops back and widens with speed, so the car looks smaller when fast. STEADY: the car keeps the same size at any speed. BALANCED: in between."))
			_cam_rows["style"] = style
			var d := Neon.slider_row("Distance behind car", Neon.AMBER, 4.0, 16.0, 0.1, Profile.cam_distance,
					func(x): return "%.1f m" % x, func(x):
						Profile.cam_distance = x
						Profile.save_profile())
			c.add_child(d)
			_cam_rows["distance"] = d
			var hgt := Neon.slider_row("Height above car", Neon.AMBER, 1.0, 6.0, 0.1, Profile.cam_height,
					func(x): return "%.1f m" % x, func(x):
						Profile.cam_height = x
						Profile.save_profile())
			c.add_child(hgt)
			_cam_rows["height"] = hgt
			var f := Neon.slider_row("Field of view", Neon.AMBER, 55.0, 100.0, 1.0, Profile.cam_fov,
					func(x): return "%d°" % roundi(x), func(x):
						Profile.cam_fov = x
						Profile.save_profile())
			c.add_child(f)
			_cam_rows["fov"] = f
			var fx := Neon.switch_row("Camera FX (shake, speed FOV)", Neon.AMBER, Profile.camera_fx, func(on: bool):
				Profile.camera_fx = on
				effects_on = on
				Profile.save_profile()
				effects_changed.emit(on))
			c.add_child(fx)
			_cam_rows["fx"] = fx
			var reset := Neon.button("RESET CAMERA", Neon.AMBER, 16, Vector2(0, 44))
			reset.focus_mode = Control.FOCUS_NONE
			reset.pressed.connect(func():
				Profile.cam_distance = 7.8
				Profile.cam_height = 2.7
				Profile.cam_fov = 74.0
				Profile.cam_style = 0
				Profile.save_profile()
				_sync_cam_rows())
			c.add_child(reset)
			v.add_child(Neon.card_root(c))
		"AUDIO":
			var c := Neon.card("VOLUME", "audio", Neon.VIOLET)
			for row in [["Music", "music_volume"], ["Sound effects", "sfx_volume"]]:
				var start: float = Profile.music_volume if row[1] == "music_volume" else Profile.sfx_volume
				c.add_child(Neon.slider_row(row[0], Neon.VIOLET, 0.0, 1.0, 0.05, start,
						func(x): return "%d%%" % roundi(x * 100.0), func(val: float):
							if row[1] == "music_volume":
								Profile.music_volume = val
							else:
								Profile.sfx_volume = val
							Profile.save_profile()
							if Sound.instance != null:
								Sound.instance.apply_volumes()
							Sound.ui("tick")))
			v.add_child(Neon.card_root(c))
		"CONTROLS":
			var kb := Neon.card("KEYBOARD & GAMEPAD", "keyboard", Neon.CYAN)
			kb.add_child(_hint("Rebind every action: two keys (or mouse buttons) and one gamepad input each."))
			var keys := Neon.button("CUSTOMIZE KEYS & GAMEPAD", Neon.CYAN, 16, Vector2(0, 46))
			keys.focus_mode = Control.FOCUS_NONE
			keys.pressed.connect(func(): customize_keys.emit())
			kb.add_child(keys)
			v.add_child(Neon.card_root(kb))
			var dv := Neon.card("DRIVING", "wheel", Neon.PINK)
			var aa := Neon.switch_row("Auto accelerate", Neon.PINK, Profile.auto_accelerate, func(on: bool):
				Profile.auto_accelerate = on
				Profile.save_profile())
			dv.add_child(aa)
			_menu_pages["auto_acc"] = aa
			dv.add_child(_hint("Your car drives forward by itself. Brake / stick down still brakes and reverses."))
			v.add_child(Neon.card_root(dv))
			var st := Neon.card("STICK", "stick", Neon.AMBER)
			var md := Neon.slider_row("Movement dead spot", Neon.AMBER, 0.0, 0.6, 0.01, Profile.move_deadzone,
					func(x): return "%d%%" % roundi(x * 100.0), func(x):
						Profile.move_deadzone = x
						InputSetup.apply_deadzones()
						Profile.save_profile())
			st.add_child(md)
			_menu_pages["move_dz"] = md
			var fd := Neon.slider_row("Flip dead spot", Neon.AMBER, 0.1, 0.95, 0.01, Profile.flip_deadzone,
					func(x): return "%d%%" % roundi(x * 100.0), func(x):
						Profile.flip_deadzone = x
						Profile.save_profile())
			st.add_child(fd)
			_menu_pages["flip_dz"] = fd
			var ss2 := Neon.slider_row("Steering sensitivity", Neon.AMBER, 0.5, 2.0, 0.05, Profile.steer_sensitivity,
					func(x): return "%d%%" % roundi(x * 100.0), func(x):
						Profile.steer_sensitivity = x
						Profile.save_profile())
			st.add_child(ss2)
			_menu_pages["steer_sens"] = ss2
			st.add_child(_hint("Movement: how far the stick must move before the car steers or drives. Sensitivity: how strongly the car steers for a given push (100% = normal; lower is gentler, higher turns sharper). Flip: how far you must push it on the second jump to flip instead of double jumping (forward = front flip, back = back flip, sideways = side flip)."))
			v.add_child(Neon.card_root(st))
			var t := Neon.card("TOUCH CONTROLS", "touch", Neon.LIME)
			t.add_child(Neon.label("On-screen controls", 16, Neon.TEXT, false))
			var modes := ["auto", "on", "off"]
			var tm := Neon.segmented(["AUTO", "ON", "OFF"], maxi(0, modes.find(Profile.touch_mode)), Neon.LIME, func(i: int):
				Profile.touch_mode = modes[i]
				Profile.save_profile())
			t.add_child(tm)
			_menu_pages["touch_mode"] = tm
			t.add_child(Neon.label("Left joystick", 16, Neon.TEXT, false))
			var ss := Neon.segmented(["JOYSTICK", "ARROWS"], 1 if Profile.steer_style == "arrows" else 0, Neon.LIME, func(i: int):
				Profile.steer_style = "arrows" if i == 1 else "stick"
				Profile.save_profile())
			t.add_child(ss)
			_menu_pages["steer_style"] = ss
			t.add_child(_hint("Arrows: replaces the joystick with left and right arrow buttons, plus a smaller down arrow below them to brake and reverse (use Auto accelerate to drive). Flips then go sideways only."))
			var vib := Neon.slider_row("Vibration / rumble", Neon.LIME, 0.0, 1.0, 0.05, Profile.vibration,
					func(x): return "OFF" if x < 0.01 else "%d%%" % roundi(x * 100.0), func(x):
						Profile.vibration = x
						Profile.save_profile()
						Haptics.pulse(60, 0.6))
			t.add_child(vib)
			_menu_pages["vibration"] = vib
			var cust := Neon.button("CUSTOMIZE TOUCH LAYOUT", Neon.LIME, 16, Vector2(0, 46))
			cust.focus_mode = Control.FOCUS_NONE
			cust.pressed.connect(func():
				toggle_menu()
				customize_controls.emit())
			t.add_child(cust)
			t.add_child(_hint("TOUCH: stick steers, up = drive, down = brake · A boost · B jump (again with the stick pushed = flip) · X air roll left · Y look back. Add RL / RR (air roll left / right) or AR (hold + stick = free air roll) with CUSTOMIZE LAYOUT."))
			v.add_child(Neon.card_root(t))
			var tut := Neon.card("TUTORIAL", "help", Neon.PINK)
			tut.add_child(_hint("A quick guided drive: steer, boost, jump, double jump and air roll."))
			var tb := Neon.button("PLAY TUTORIAL", Neon.PINK, 16, Vector2(0, 46))
			tb.focus_mode = Control.FOCUS_NONE
			tb.pressed.connect(func():
				toggle_menu()
				tutorial_requested.emit())
			tut.add_child(tb)
			v.add_child(Neon.card_root(tut))
			var g := Neon.card("BUTTON GUIDE", "list", Neon.VIOLET)
			var guide := _hint("")
			g.add_child(guide)
			_menu_pages["guide"] = guide
			g.add_child(_hint("GARAGE: swipe or drag to spin · ◀ ▶ / arrows to step"))
			v.add_child(Neon.card_root(g))
		"CREDITS":
			var c := Neon.card("CREDITS", "credits", Neon.VIOLET)
			c.add_child(_hint("Race Air: code, shaders, track, city, audio and UI are original.\n\n" + "\n\n".join(_credit_lines()) + "\n\nFull details and licence terms in CREDITS.md. Not affiliated with any car manufacturer. Non-commercial build."))
			v.add_child(Neon.card_root(c))
	return v


## Brings every graphics control in line with the current settings.
func _sync_gfx_rows() -> void:
	if _preset_row == null:
		return
	Neon.set_segmented(_preset_row, ["low", "medium", "high", "custom"].find(Graphics.preset))
	for key in _gfx_rows:
		var row: Control = _gfx_rows[key]
		var val = Graphics.show_fps if key == "show_fps" else Graphics.get_value(key)
		match key:
			"render_scale", "blur":
				Neon.set_slider(row, val)
			"fps_limit":
				Neon.set_segmented(row, {30: 0, 60: 1, 0: 2}.get(int(val), 2))
			"msaa":
				Neon.set_segmented(row, 2 if int(val) >= 4 else (1 if int(val) >= 2 else 0))
			"shadows":
				Neon.set_segmented(row, int(val))
			_:
				Neon.set_switch(row, bool(val))


func _sync_cam_rows() -> void:
	for k in ["distance", "height", "fov"]:
		var val: float = {"distance": Profile.cam_distance, "height": Profile.cam_height, "fov": Profile.cam_fov}[k]
		Neon.set_slider(_cam_rows[k], val)
	Neon.set_switch(_cam_rows["fx"], Profile.camera_fx)
	Neon.set_segmented(_cam_rows["style"], Profile.cam_style)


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
		var r := CarRoster.rating(Upgrades.stat(index, s[0]))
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
	_refresh_upgrades()
	Neon.set_segmented(_race_rows["mode"], ["race", "trial", "champ"].find(Profile.mode))
	Neon.set_segmented(_race_rows["track"], Profile.track)
	Neon.set_segmented(_race_rows["difficulty"], Profile.difficulty)
	Neon.set_segmented(_race_rows["racers"], Profile.racers - 3)
	_track_tag.text = Track.LAYOUT_TAGS[Profile.track]
	_race_rows["opponents"].visible = Profile.mode != "trial"
	var best_lap: float = Profile.best_lap_for(Profile.track)
	match Profile.mode:
		"trial":
			_mode_hint.text = "Solo against the clock and your ghost. Best lap: %s" % (Hud.format_time(best_lap) if best_lap > 0.0 else "—")
		"champ":
			_mode_hint.text = "%d races, both tracks. Points per place: 10 · 6 · 3 · 1." % Championship.RACES
		_:
			_mode_hint.text = "Race the AI on the selected track."
	_laps_value.text = str(Profile.laps)
	var best := Hud.format_time(Profile.best_time) if Profile.best_time > 0.0 else "—"
	_profile_stats.text = "%d RACES  ·  %d WINS  ·  %d PODIUMS" % [Profile.races, Profile.wins, Profile.podiums]
	for k in [["RACES", str(Profile.races)], ["WINS", str(Profile.wins)], ["PODIUMS", str(Profile.podiums)], ["BEST", best]]:
		(_menu_pages["stat_" + k[0]] as Label).text = k[1]
	var ach := []
	for a in Achievements.LIST:
		var done := Achievements.is_done(a["id"])
		ach.append("%s  %s\n      %s%s" % ["✓" if done else "○", a["name"], a["desc"], ("  ·  " + String(a["reward"])) if a["reward"] != "" else ""])
	(_menu_pages["achievements"] as Label).text = "%d / %d earned\n\n" % [Achievements.count_done(), Achievements.LIST.size()] + "\n".join(ach)
	Neon.set_segmented(_menu_pages["touch_mode"], maxi(0, ["auto", "on", "off"].find(Profile.touch_mode)))
	Neon.set_segmented(_menu_pages["steer_style"], 1 if Profile.steer_style == "arrows" else 0)
	_sync_gfx_rows()
	_sync_cam_rows()
	Neon.set_slider(_menu_pages["vibration"], Profile.vibration)
	Neon.set_slider(_menu_pages["move_dz"], Profile.move_deadzone)
	Neon.set_switch(_menu_pages["auto_acc"], Profile.auto_accelerate)
	Neon.set_slider(_menu_pages["flip_dz"], Profile.flip_deadzone)
	Neon.set_slider(_menu_pages["steer_sens"], Profile.steer_sensitivity)
	(_menu_pages["guide"] as Label).text = InputSetup.guide_text()
	if _name_edit.text != Profile.player_name and not _name_edit.has_focus():
		_name_edit.text = Profile.player_name
		(_menu_pages["initials"] as Label).text = Profile.player_name.substr(0, 1)
	var col := Profile.paint_for(car_index)
	for i in _swatch_buttons.size():
		var b := _swatch_buttons[i]
		var sw: Color = b.get_meta("color")
		var need: String = b.get_meta("need")
		var locked := need != "" and not Achievements.is_done(need)
		b.text = "?" if locked else ""
		b.modulate.a = 0.4 if locked else 1.0
		b.tooltip_text = ("Unlock: " + String(Achievements.entry(need)["name"])) if locked else ""
		var picked: bool = sw.is_equal_approx(col)
		var sb: StyleBoxFlat = b.get_theme_stylebox("normal").duplicate()
		sb.border_color = Color.WHITE if picked else Color(sw, 0.9)
		sb.set_border_width_all(4 if picked else 2)
		b.add_theme_stylebox_override("normal", sb)
	_refresh_style_rows()
	_refresh_chip()


func _refresh_chip() -> void:
	_profile_chip.text = "  %s   ·   %d WINS   ·   %d CR  " % [Profile.player_name, Profile.wins, Profile.credits]


func show_garage(index: int) -> void:
	visible = true
	show_car(index)
	_root.modulate.a = 0.0
	create_tween().tween_property(_root, "modulate:a", 1.0, 0.3)


## Drag-to-scroll for the side menu (touch on phones, left mouse button on
## PC). The built-in scroll container never sees drags that start on a
## button or card, so this does it by hand. Sliders keep their own drags.
func _input(event: InputEvent) -> void:
	if not _menu_open or _menu_scroll == null or BindingEditor.is_open:
		return
	var touch := DisplayServer.is_touchscreen_available()
	var pos := Vector2.ZERO
	var kind := ""
	var rel := Vector2.ZERO
	if touch and event is InputEventScreenTouch:
		pos = event.position
		kind = "down" if event.pressed else "up"
	elif touch and event is InputEventScreenDrag:
		pos = event.position
		rel = event.relative
		kind = "move"
	elif not touch and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		pos = event.position
		kind = "down" if event.pressed else "up"
	elif not touch and event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		pos = event.position
		rel = event.relative
		kind = "move"
	else:
		return
	match kind:
		"down":
			_drag_active = _menu_scroll.get_global_rect().has_point(pos)
			_drag_moved = false
			_drag_start = pos
			var hit := get_viewport().gui_get_hovered_control()
			_drag_on_slider = hit is Range
			_drag_button = hit as BaseButton
		"move":
			if not _drag_active or _drag_on_slider:
				return
			if not _drag_moved and pos.distance_to(_drag_start) < 12.0:
				return
			if not _drag_moved:
				_drag_moved = true
				# The press must not turn into a click when the finger lifts.
				if _drag_button != null and is_instance_valid(_drag_button):
					_drag_button.disabled = true
			_menu_scroll.scroll_vertical -= int(rel.y)
			get_viewport().set_input_as_handled()
		"up":
			if _drag_moved and _drag_button != null and is_instance_valid(_drag_button):
				_enable_later(_drag_button)
			_drag_active = false
			_drag_moved = false
			_drag_button = null


func _enable_later(b: BaseButton) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(b):
		b.disabled = false


func _unhandled_input(event: InputEvent) -> void:
	if not visible or BindingEditor.is_open:
		return
	if event.is_action_pressed("pause"):
		toggle_menu()
		get_viewport().set_input_as_handled()
	elif not _menu_open and (event.is_action_pressed("ui_accept") or event.is_action_pressed("jump")):
		race_requested.emit()
		get_viewport().set_input_as_handled()
