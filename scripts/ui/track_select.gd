class_name TrackSelect
extends CanvasLayer
## Track selection screen (after RACE ▶ in the garage): one card per circuit
## with an overhead map, its length, features and your best lap. Tap / click
## a card to pick it, tap it again or press RACE to go. ◀ ▶ / Enter / pad
## work too. Emits chosen(track) or back().

signal chosen(track: int)
signal back

const CARD_COLORS := [Neon.CYAN, Neon.PINK, Neon.AMBER, Neon.LIME]

var selected := 0
## True while open, so the garage carousel ignores swipes and arrows.
static var is_open := false
var _root: Control
var _cards: Array[PanelContainer] = []
var _maps: Array[TrackMap] = []
var _mode_label: Label
var _infos: Array = []


func _ready() -> void:
	layer = 7
	visible = false
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.01, 0.04, 0.82)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	Neon.place(v, Control.PRESET_FULL_RECT, 48, 30, -48, -30)
	_root.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var title := Neon.label("SELECT TRACK", 46, Neon.CYAN)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_mode_label = Neon.label("", 20, Neon.DIM, false)
	_mode_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(_mode_label)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(row)
	for i in Track.LAYOUT_NAMES.size():
		var info := Track.preview(i)
		_infos.append(info)
		row.add_child(_build_card(i, info))

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 16)
	v.add_child(foot)
	var back_btn := Neon.button("◀  GARAGE", Neon.VIOLET, 22, Vector2(240, 64))
	back_btn.focus_mode = Control.FOCUS_NONE
	back_btn.pressed.connect(func(): back.emit())
	foot.add_child(back_btn)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(spacer)
	var go := Neon.button("RACE  ▶", Neon.AMBER, 30, Vector2(300, 72))
	go.focus_mode = Control.FOCUS_NONE
	go.pressed.connect(_go)
	foot.add_child(go)


func _build_card(i: int, info: Dictionary) -> Control:
	var col: Color = CARD_COLORS[i % CARD_COLORS.size()]
	var card := Neon.panel(col, 0.1, 18, 8)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.gui_input.connect(func(e: InputEvent):
		if (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) \
				or (e is InputEventScreenTouch and e.pressed):
			if selected == i:
				_go()
			else:
				_select(i))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(v)
	var name := Neon.label(Track.LAYOUT_NAMES[i], 32, col.lightened(0.2))
	v.add_child(name)
	v.add_child(Neon.label(Track.LAYOUT_TAGS[i], 16, Neon.TEXT, false))
	var map := TrackMap.new()
	map.points = info["points"]
	map.start = info["start"]
	map.start_dir = info["start_dir"]
	map.color = col
	map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map.custom_minimum_size = Vector2(0, 260)
	map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(map)
	_maps.append(map)
	var stats := GridContainer.new()
	stats.columns = 3
	stats.add_theme_constant_override("h_separation", 10)
	stats.add_theme_constant_override("v_separation", 10)
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(stats)
	var best := Profile.best_lap_for(i)
	for st in [
			["LENGTH", "%.1f km" % (float(info["length"]) / 1000.0)],
			["LOOPS", str(info["loops"])],
			["TUNNELS", str(info["tunnels"])],
			["UPSIDE DOWN", "%d m" % int(info["inverted_m"])],
			["TRAPDOOR", "YES" if info["trapdoor"] else "—"],
			["BEST LAP", Hud.format_time(best) if best > 0.0 else "—"]]:
		var t := Neon.panel(col, 0.05, 10, 0)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tv := VBoxContainer.new()
		tv.add_theme_constant_override("separation", 0)
		tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t.add_child(tv)
		tv.add_child(Neon.label(st[0], 12, Neon.DIM, false))
		var val := Neon.label(st[1], 22, Color.WHITE)
		val.name = "Value_" + st[0].replace(" ", "_")
		tv.add_child(val)
		stats.add_child(t)
	_cards.append(card)
	return card


func open() -> void:
	selected = Profile.track
	var mode: String = {"race": "RACE · %d RACERS · %d LAPS" % [Profile.racers, Profile.laps],
		"trial": "TIME TRIAL · %d LAPS" % Profile.laps,
		"champ": "CHAMPIONSHIP · first race (tracks alternate)"}.get(Profile.mode, "")
	_mode_label.text = mode
	# Best laps may have changed since the cards were built.
	for i in _cards.size():
		var best := Profile.best_lap_for(i)
		var l := _cards[i].find_child("Value_BEST_LAP", true, false) as Label
		if l != null:
			l.text = Hud.format_time(best) if best > 0.0 else "—"
	_select(selected, false)
	visible = true
	is_open = true
	_root.modulate.a = 0.0
	create_tween().tween_property(_root, "modulate:a", 1.0, 0.25)


func close() -> void:
	visible = false
	is_open = false


func _select(i: int, sound := true) -> void:
	selected = clampi(i, 0, _cards.size() - 1)
	for k in _cards.size():
		var col: Color = CARD_COLORS[k % CARD_COLORS.size()]
		var on := k == selected
		var sb := Neon.glass(col, 0.3 if on else 0.05, 18, 26 if on else 4, 4 if on else 1)
		_cards[k].add_theme_stylebox_override("panel", sb)
		_cards[k].modulate.a = 1.0 if on else 0.6
		_maps[k].highlight = on
		_maps[k].queue_redraw()
	if sound:
		Sound.ui("tick")


func _go() -> void:
	Sound.ui("confirm")
	chosen.emit(selected)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_left") or event.is_action_pressed("steer_left"):
		_select(selected - 1)
	elif event.is_action_pressed("ui_right") or event.is_action_pressed("steer_right"):
		_select(selected + 1)
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("jump"):
		_go()
	elif event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		back.emit()
	else:
		return
	get_viewport().set_input_as_handled()
