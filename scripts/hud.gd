class_name Hud
extends CanvasLayer
## All 2D UI: main menu, race HUD, countdown, pause and results.
## Displays race state; it never owns race logic.

signal restart_requested
signal menu_requested
signal replay_requested
signal photo_requested

const CYAN := Color(0.1, 0.9, 1.0)
const PINK := Color(1.0, 0.3, 0.8)
const AMBER := Color(1.0, 0.65, 0.1)

var paused_allowed := false

var _race: Control
var _results: Control
var _pause: Control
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
var _again_btn: Button
var _resume_btn: Button
var _flash_time := 0.0
var _speed_block: Control
var _speedo: Speedometer
var _fps: Label
var _fps_t := 0.0
var _mode := "race"
var _results_row: BoxContainer
var _minimap: Minimap
var _tut_panel: PanelContainer
var _tut_label: Label
var _trial_info := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("gfx")
	_build_race()
	_build_results()
	_build_pause()
	hide_all()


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

	_tut_panel = PanelContainer.new()
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color(0.02, 0.03, 0.09, 0.82)
	tsb.border_color = Color(CYAN, 0.9)
	tsb.set_border_width_all(2)
	tsb.set_corner_radius_all(14)
	tsb.shadow_color = Color(CYAN, 0.4)
	tsb.shadow_size = 12
	tsb.set_content_margin_all(18)
	_tut_panel.add_theme_stylebox_override("panel", tsb)
	_place(_tut_panel, Control.PRESET_CENTER_TOP, -520, 190, 520, 330)
	_tut_label = _label("", 26)
	_tut_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tut_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tut_panel.add_child(_tut_label)
	_tut_panel.visible = false
	_race.add_child(_tut_panel)

	_minimap = Minimap.new()
	_place(_minimap, Control.PRESET_TOP_RIGHT, -262, 210, -32, 440)
	_race.add_child(_minimap)

	var br := VBoxContainer.new()
	_place(br, Control.PRESET_BOTTOM_RIGHT, -372, -190, -32, -24)
	_speed_block = br
	# The old text block is replaced by the digital speedometer (bottom centre).
	br.visible = false
	_speedo = Speedometer.new()
	_place(_speedo, Control.PRESET_CENTER_BOTTOM, -330, -146, 330, -18)
	_race.add_child(_speedo)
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
	_pos_label.text = {"trial": "TIME TRIAL", "tutorial": "TUTORIAL"}.get(_mode, "%s / %d" % [ordinal(player.place), total])
	_lap_label.text = "PAUSE to skip" if _mode == "tutorial" else "LAP %d / %d" % [clampi(lap, 1, max_laps), max_laps]
	_time_label.text = format_time(player.finish_time if player.finished else race_time)
	var jump_status := "JUMP READY" if player.grounded else ("AIR JUMP READY" if player.air_jump_available else "AIR JUMP USED")
	if player.linear_velocity.length() >= player.supersonic_speed:
		jump_status = "SUPERSONIC"
	_speedo.set_values(player.speed_kmh(), player.boost, player.boosting, jump_status)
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
	_standings.text = _trial_info if _mode == "trial" else ("" if _mode == "tutorial" else "\n".join(lines))
	if wrong_way and _flash_time <= 0.0:
		_flash.text = "WRONG WAY"
		_flash.modulate.a = 1.0
	elif _flash_time <= 0.0:
		_flash.text = ""


func set_track(track: Track) -> void:
	_minimap.set_track(track)


## Feeds the minimap (cars and, in Time Trial, the ghost position).
func update_minimap(cars: Array, player: Car, ghost_pos := Vector3.INF) -> void:
	_minimap.update_cars(cars, player, ghost_pos)


func set_mode(mode: String) -> void:
	_mode = mode
	_pos_label.add_theme_font_size_override("font_size", 64 if mode in ["race", "champ"] else 44)
	if mode != "tutorial":
		set_tutorial("")


## Tutorial instruction panel ("" hides it).
func set_tutorial(text: String) -> void:
	_tut_label.text = text
	_tut_panel.visible = text != ""


func set_trial_info(text: String) -> void:
	_trial_info = text


## Championship results: this race with points earned, then the standings.
func show_champ_results(cars_by_place: Array, player: Car, awarded: bool) -> void:
	_results.visible = true
	_center.text = ""
	var lines := []
	for c in cars_by_place:
		var who: String = c.display_name
		var pts := "+%d" % int(Championship.last_awarded.get(who, 0)) if awarded else ""
		lines.append("%s  %s  %s  %s" % [ordinal(c.place), who, format_time(c.finish_time) if c.finished else "…", pts])
	if awarded:
		lines.append("")
		lines.append("STANDINGS")
		var st := Championship.standings(cars_by_place.map(func(c): return c.display_name))
		for k in st.size():
			lines.append("%d. %s   %d pts" % [k + 1, st[k], int(Championship.points[st[k]])])
	_results_list.text = "\n".join(lines)
	var last := Championship.is_last_race()
	if awarded and last:
		var st2 := Championship.standings(cars_by_place.map(func(c): return c.display_name))
		var pos := st2.find("YOU") + 1
		_results_title.text = "CHAMPION!" if pos == 1 else "CHAMPIONSHIP: %s" % ordinal(pos).to_upper()
	else:
		_results_title.text = "RACE %d / %d" % [Championship.race_no + 1, Championship.RACES]
	_again_btn.text = "NEW SERIES" if last else "NEXT RACE"
	_results_list.add_theme_font_size_override("font_size", 24)


## Time Trial results: every lap, the best one marked.
func show_trial_results(lap_times: Array, best: float, new_best: bool) -> void:
	_results.visible = true
	_center.text = ""
	var lines := []
	var fastest := INF
	for t in lap_times:
		fastest = minf(fastest, t)
	for k in lap_times.size():
		lines.append("LAP %d    %s%s" % [k + 1, format_time(lap_times[k]), "   ★" if lap_times[k] == fastest else ""])
	lines.append("")
	lines.append("BEST EVER    %s" % format_time(best))
	_results_list.text = "\n".join(lines)
	_results_title.text = "NEW BEST LAP!" if new_best else "TIME TRIAL"
	_again_btn.text = "GO AGAIN"


func set_center(text: String, color := AMBER) -> void:
	_center.text = text
	_center.add_theme_color_override("font_color", color)


func flash(text: String, seconds := 1.6) -> void:
	_flash.text = text
	_flash_time = seconds


## FPS counter (Graphics: show FPS).
func apply_graphics() -> void:
	if _fps == null:
		_fps = _label("", 18, Color(0.6, 1.0, 0.6))
		_place(_fps, Control.PRESET_CENTER_TOP, -60, 6, 60, 30)
		_fps.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_child(_fps)
	_fps.visible = Graphics.show_fps


func _process(delta: float) -> void:
	if _fps != null and _fps.visible:
		_fps_t -= delta
		if _fps_t <= 0.0:
			_fps_t = 0.5
			var f := Engine.get_frames_per_second()
			_fps.text = "%d FPS" % f
			_fps.add_theme_color_override("font_color", Color(0.6, 1.0, 0.6) if f >= 50 else (Color(1.0, 0.85, 0.3) if f >= 30 else Color(1.0, 0.4, 0.4)))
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
	var ph := _button("PHOTO MODE")
	ph.pressed.connect(func(): photo_requested.emit())
	v.add_child(ph)
	var m := _button("GARAGE")
	m.pressed.connect(_on_pause_menu)
	v.add_child(m)
	_pause = _centered(panel)


func _on_pause_restart() -> void:
	set_paused(false)
	restart_requested.emit()


func _on_pause_menu() -> void:
	set_paused(false)
	menu_requested.emit()


## Podium: results panel moves to the right so the podium stays visible.
func set_results_side(on: bool) -> void:
	_results.anchor_left = 0.56 if on else 0.0
	_results.offset_left = 0.0
	_results.offset_right = -24.0 if on else 0.0
	# Stack the buttons in a column so the panel fits the narrower space.
	_results_row.vertical = on
	for b in _results_row.get_children():
		(b as Control).custom_minimum_size.x = 320.0 if on else 260.0
	if on:
		_race.visible = false


## Hides / restores the race HUD and pause panel around photo mode.
func set_photo(on: bool, paused: bool) -> void:
	_race.visible = not on
	_pause.visible = (not on) and paused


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
	var row := BoxContainer.new()     # horizontal; stacked beside the podium
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	_results_row = row
	_again_btn = _button("RACE AGAIN")
	_again_btn.pressed.connect(func(): restart_requested.emit())
	var menu := _button("GARAGE")
	menu.pressed.connect(func(): menu_requested.emit())
	var rp := _button("REPLAY")
	rp.pressed.connect(func(): replay_requested.emit())
	row.add_child(rp)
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
	_again_btn.text = "RACE AGAIN"
	_results_list.add_theme_font_size_override("font_size", 30)
	if player != null:
		_results_title.text = "YOU FINISHED %s" % ordinal(player.place).to_upper()
	if final:
		_again_btn.grab_focus()


# -------------------------------------------------------------------- states --

## Hides every race screen (title / garage are separate layers).
func hide_all() -> void:
	paused_allowed = false
	_race.visible = false
	_results.visible = false
	_pause.visible = false


func show_race() -> void:
	paused_allowed = true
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


## Kept for callers; the layout already suits touch controls.
func set_touch_layout(_on: bool) -> void:
	# The speedometer sits bottom-centre, between the touch joystick and the
	# button diamond, so nothing needs to move for touch controls.
	pass
