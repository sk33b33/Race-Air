class_name Hud
extends CanvasLayer
## All 2D UI: main menu, race HUD, countdown, pause and results.
## Displays race state; it never owns race logic.

signal start_requested(players: int, laps: int)
signal restart_requested
signal menu_requested
signal graphics_changed(high: bool)
signal effects_changed(enabled: bool)

const CYAN := Color(0.1, 0.9, 1.0)
const PINK := Color(1.0, 0.3, 0.8)
const AMBER := Color(1.0, 0.65, 0.1)

var players := 4
var laps := 3
var paused_allowed := false

var _menu: Control
var _race: Control
var _results: Control
var _pause: Control
var _players_btns: Array[Button] = []
var _laps_label: Label
var _pos_label: Label
var _lap_label: Label
var _time_label: Label
var _speed_label: Label
var _boost_bar: ProgressBar
var _boost_label: Label
var _jump_label: Label
var _standings: Label
var _center: Label
var _flash: Label
var _results_list: Label
var _results_title: Label
var _start_btn: Button
var _again_btn: Button
var _resume_btn: Button
var _flash_time := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_menu()
	_build_race()
	_build_results()
	_build_pause()
	show_menu()


# ------------------------------------------------------------------ helpers --

func _label(text: String, size: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", maxi(4, size / 8))
	return l


func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(260, 56)
	b.add_theme_font_size_override("font_size", 26)
	return b


func _panel(alpha := 0.78) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.04, 0.1, alpha)
	sb.border_color = CYAN
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 36
	sb.content_margin_right = 36
	sb.content_margin_top = 28
	sb.content_margin_bottom = 28
	p.add_theme_stylebox_override("panel", sb)
	return p


func _place(c: Control, preset: int, l: float, t: float, r: float, b: float) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = l
	c.offset_top = t
	c.offset_right = r
	c.offset_bottom = b


func _centered(child: Control) -> Control:
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.add_child(child)
	add_child(c)
	return c


# --------------------------------------------------------------------- menu --

func _build_menu() -> void:
	var panel := _panel()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(v)
	var title := _label("RACE AIR", 96, CYAN)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var sub := _label("Drive  ·  Boost  ·  Jump  ·  Double Jump  ·  Air Roll", 22, PINK)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	v.add_child(HSeparator.new())

	var prow := HBoxContainer.new()
	prow.alignment = BoxContainer.ALIGNMENT_CENTER
	prow.add_theme_constant_override("separation", 12)
	prow.add_child(_label("Racers:", 26))
	for n in [3, 4]:
		var b := _button("%d  (you + %d AI)" % [n, n - 1])
		b.toggle_mode = true
		b.pressed.connect(_set_players.bind(n))
		prow.add_child(b)
		_players_btns.append(b)
	v.add_child(prow)

	var lrow := HBoxContainer.new()
	lrow.alignment = BoxContainer.ALIGNMENT_CENTER
	lrow.add_theme_constant_override("separation", 12)
	lrow.add_child(_label("Laps:", 26))
	var minus := _button("-")
	minus.custom_minimum_size = Vector2(56, 56)
	minus.pressed.connect(func(): _set_laps(laps - 1))
	_laps_label = _label(str(laps), 30, AMBER)
	_laps_label.custom_minimum_size = Vector2(50, 0)
	_laps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var plus := _button("+")
	plus.custom_minimum_size = Vector2(56, 56)
	plus.pressed.connect(func(): _set_laps(laps + 1))
	lrow.add_child(minus)
	lrow.add_child(_laps_label)
	lrow.add_child(plus)
	v.add_child(lrow)

	var grow := HBoxContainer.new()
	grow.alignment = BoxContainer.ALIGNMENT_CENTER
	grow.add_theme_constant_override("separation", 12)
	var gfx := _button("GRAPHICS: HIGH")
	gfx.pressed.connect(func():
		Graphics.high_quality = not Graphics.high_quality
		gfx.text = "GRAPHICS: HIGH" if Graphics.high_quality else "GRAPHICS: LOW"
		graphics_changed.emit(Graphics.high_quality))
	var fx := _button("CAMERA FX: ON")
	fx.pressed.connect(func():
		var on := fx.text.ends_with("OFF")
		fx.text = "CAMERA FX: ON" if on else "CAMERA FX: OFF"
		effects_changed.emit(on))
	grow.add_child(gfx)
	grow.add_child(fx)
	v.add_child(grow)

	_start_btn = _button("START RACE")
	_start_btn.custom_minimum_size = Vector2(360, 64)
	_start_btn.pressed.connect(func(): start_requested.emit(players, laps))
	var srow := CenterContainer.new()
	srow.add_child(_start_btn)
	v.add_child(srow)
	v.add_child(HSeparator.new())

	var help := _label(
		"KEYBOARD   W/S drive · A/D steer · SPACE jump (again in air = double jump)\n" +
		"           SHIFT boost · Q/E air roll · W/S pitch in air · CTRL drift · R reset · ESC pause\n" +
		"GAMEPAD    RT/LT drive · L-stick steer & pitch · A jump · B boost · LB/RB air roll\n" +
		"           X drift · Y reset · START pause", 17, Color(0.8, 0.85, 1.0))
	v.add_child(help)
	var credit := _label("Car model: \"2013 Volkswagen Golf Design Vision GTI\" by Ddiaz Design (skfb.ly/pQDEW), CC BY-NC-SA 4.0. Not affiliated with Volkswagen. See CREDITS.md", 13, Color(0.6, 0.62, 0.75))
	credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	credit.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	credit.custom_minimum_size = Vector2(700, 0)
	v.add_child(credit)
	_menu = _centered(panel)
	_set_players(players)


func _set_players(n: int) -> void:
	players = n
	for i in _players_btns.size():
		var on := (i + 3 == n)
		_players_btns[i].button_pressed = on
		_players_btns[i].add_theme_color_override("font_color", CYAN if on else Color(0.7, 0.7, 0.8))
		_players_btns[i].add_theme_color_override("font_pressed_color", CYAN)


func _set_laps(n: int) -> void:
	laps = clampi(n, 1, 9)
	_laps_label.text = str(laps)


# ------------------------------------------------------------------ race HUD --

func _build_race() -> void:
	_race = Control.new()
	_race.set_anchors_preset(Control.PRESET_FULL_RECT)
	_race.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_race)

	var tl := VBoxContainer.new()
	tl.position = Vector2(32, 24)
	_pos_label = _label("1st / 4", 64, CYAN)
	_lap_label = _label("LAP 1 / 3", 32)
	_time_label = _label("0:00.00", 32, Color(0.85, 0.9, 1.0))
	tl.add_child(_pos_label)
	tl.add_child(_lap_label)
	tl.add_child(_time_label)
	_race.add_child(tl)

	_standings = _label("", 22)
	_place(_standings, Control.PRESET_TOP_RIGHT, -320, 28, -32, 200)
	_race.add_child(_standings)

	var br := VBoxContainer.new()
	_place(br, Control.PRESET_BOTTOM_RIGHT, -372, -190, -32, -24)
	_speed_label = _label("0 km/h", 48)
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_boost_label = _label("BOOST 33", 22, AMBER)
	_boost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_boost_bar = ProgressBar.new()
	_boost_bar.max_value = 100
	_boost_bar.show_percentage = false
	_boost_bar.custom_minimum_size = Vector2(320, 22)
	var fill := StyleBoxFlat.new()
	fill.bg_color = AMBER
	fill.set_corner_radius_all(6)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.55)
	bg.set_corner_radius_all(6)
	_boost_bar.add_theme_stylebox_override("fill", fill)
	_boost_bar.add_theme_stylebox_override("background", bg)
	_jump_label = _label("AIR JUMP READY", 20, CYAN)
	_jump_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	br.add_child(_speed_label)
	br.add_child(_boost_label)
	br.add_child(_boost_bar)
	br.add_child(_jump_label)
	_race.add_child(br)

	_center = _label("", 160, AMBER)
	_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_center.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_race.add_child(_center)

	_flash = _label("", 44, PINK)
	_place(_flash, Control.PRESET_CENTER_TOP, -400, 120, 400, 180)
	_flash.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_race.add_child(_flash)


func update_race(player: Car, cars_by_place: Array, total: int, lap: int, max_laps: int, race_time: float, wrong_way: bool) -> void:
	if player == null:
		return
	_pos_label.text = "%s / %d" % [ordinal(player.place), total]
	_lap_label.text = "LAP %d / %d" % [clampi(lap, 1, max_laps), max_laps]
	_time_label.text = format_time(player.finish_time if player.finished else race_time)
	_speed_label.text = "%d km/h" % int(player.speed_kmh())
	_boost_bar.value = player.boost
	_boost_label.text = "BOOST %d" % int(player.boost)
	if player.grounded:
		_jump_label.text = "JUMP READY"
		_jump_label.modulate = Color(1, 1, 1, 0.6)
	elif player.air_jump_available:
		_jump_label.text = "AIR JUMP READY"
		_jump_label.modulate = Color(1, 1, 1, 1)
	else:
		_jump_label.text = "AIR JUMP USED"
		_jump_label.modulate = Color(1, 1, 1, 0.35)
	var lines := []
	for c in cars_by_place:
		var mark := "▶ " if c == player else "   "
		var status := ""
		if c.finished:
			status = "  " + format_time(c.finish_time)
		lines.append("%s%d. %s%s" % [mark, c.place, c.display_name, status])
	_standings.text = "\n".join(lines)
	if wrong_way and _flash_time <= 0.0:
		_flash.text = "WRONG WAY"
		_flash.modulate.a = 1.0
	elif _flash_time <= 0.0:
		_flash.text = ""


func set_center(text: String, color := AMBER) -> void:
	_center.text = text
	_center.add_theme_color_override("font_color", color)


func flash(text: String, seconds := 1.6) -> void:
	_flash.text = text
	_flash_time = seconds


func _process(delta: float) -> void:
	if _flash_time > 0.0:
		_flash_time -= delta
		_flash.modulate.a = clampf(_flash_time / 0.4, 0.0, 1.0)
		if _flash_time <= 0.0:
			_flash.text = ""
	if paused_allowed and Input.is_action_just_pressed("pause"):
		set_paused(not get_tree().paused)


# ------------------------------------------------------------- pause/results --

func _build_pause() -> void:
	var panel := _panel()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)
	var t := _label("PAUSED", 64, CYAN)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	_resume_btn = _button("RESUME")
	_resume_btn.pressed.connect(func(): set_paused(false))
	v.add_child(_resume_btn)
	var r := _button("RESTART RACE")
	r.pressed.connect(_on_pause_restart)
	v.add_child(r)
	var m := _button("MAIN MENU")
	m.pressed.connect(_on_pause_menu)
	v.add_child(m)
	_pause = _centered(panel)


func _on_pause_restart() -> void:
	set_paused(false)
	restart_requested.emit()


func _on_pause_menu() -> void:
	set_paused(false)
	menu_requested.emit()


func set_paused(p: bool) -> void:
	get_tree().paused = p
	_pause.visible = p
	if p:
		_resume_btn.grab_focus()


func _build_results() -> void:
	var panel := _panel(0.88)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	panel.add_child(v)
	_results_title = _label("RESULTS", 64, CYAN)
	_results_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_results_title)
	_results_list = _label("", 30)
	v.add_child(_results_list)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	_again_btn = _button("RACE AGAIN")
	_again_btn.pressed.connect(func(): restart_requested.emit())
	var menu := _button("MAIN MENU")
	menu.pressed.connect(func(): menu_requested.emit())
	row.add_child(_again_btn)
	row.add_child(menu)
	v.add_child(row)
	_results = _centered(panel)


func show_results(cars_by_place: Array, player: Car, final: bool) -> void:
	_results.visible = true
	_center.text = ""
	var lines := []
	for c in cars_by_place:
		var t := format_time(c.finish_time) if c.finished else "racing..." if not final else "DNF"
		var who: String = c.display_name
		lines.append("%s    %s    %s" % [ordinal(c.place), who, t])
	_results_list.text = "\n".join(lines)
	if player != null:
		_results_title.text = "YOU FINISHED %s" % ordinal(player.place).to_upper()
	if final:
		_again_btn.grab_focus()


# -------------------------------------------------------------------- states --

func show_menu() -> void:
	paused_allowed = false
	_menu.visible = true
	_race.visible = false
	_results.visible = false
	_pause.visible = false
	_start_btn.grab_focus()


func show_race() -> void:
	paused_allowed = true
	_menu.visible = false
	_race.visible = true
	_results.visible = false
	_pause.visible = false
	_flash.text = ""
	_center.text = ""


static func ordinal(n: int) -> String:
	var suffix := "th"
	if n % 100 < 11 or n % 100 > 13:
		match n % 10:
			1: suffix = "st"
			2: suffix = "nd"
			3: suffix = "rd"
	return "%d%s" % [n, suffix]


static func format_time(t: float) -> String:
	if t < 0.0:
		return "--:--.--"
	var m := int(t / 60.0)
	var s := fmod(t, 60.0)
	return "%d:%05.2f" % [m, s]
