class_name ReplayUI
extends CanvasLayer
## Replay controls: play / pause, speed, timeline, camera mode, which car to
## follow, photo mode and exit. Holds only the viewer's choices; the race
## manager reads them and drives the playback.

signal exit_requested
signal photo_requested
signal seek(t: float)

var playing := true
var speed := 1.0
var cam_mode := 0           ## 0 auto (chase + TV cut), 1 chase, 2 TV cameras
var focus := 0              ## index into the replay's cars

var _root: Control
var _time: Label
var _timeline: HSlider
var _play_btn: Button
var _cam_btn: Button
var _car_btn: Button
var _len := 1.0
var _names: Array = []


func _ready() -> void:
	layer = 6
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	var tag := Neon.label("●  REPLAY", 34, Neon.PINK)
	Neon.place(tag, Control.PRESET_TOP_LEFT, 32, 24, 400, 80)
	_root.add_child(tag)
	_time = Neon.label("0:00.00", 26, Neon.TEXT, false)
	Neon.place(_time, Control.PRESET_TOP_LEFT, 36, 76, 400, 116)
	_root.add_child(_time)

	var bar := Neon.panel(Neon.PINK, 0.25, 14, 10)
	Neon.place(bar, Control.PRESET_CENTER_BOTTOM, -600, -150, 600, -20)
	_root.add_child(bar)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	bar.add_child(v)
	_timeline = HSlider.new()
	_timeline.step = 0.01
	_timeline.focus_mode = Control.FOCUS_NONE
	_timeline.custom_minimum_size = Vector2(0, 28)
	_timeline.value_changed.connect(func(x: float): seek.emit(x))
	v.add_child(_timeline)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	v.add_child(h)
	_play_btn = _btn("❚❚ PAUSE", Neon.PINK, func():
		playing = not playing
		_refresh())
	h.add_child(_play_btn)
	var sp := Neon.segmented(["0.5×", "1×", "2×"], 1, Neon.PINK, func(i: int): speed = [0.5, 1.0, 2.0][i])
	sp.custom_minimum_size.x = 230
	h.add_child(sp)
	_cam_btn = _btn("", Neon.CYAN, func():
		cam_mode = (cam_mode + 1) % 3
		_refresh())
	h.add_child(_cam_btn)
	_car_btn = _btn("", Neon.AMBER, func():
		focus = (focus + 1) % maxi(1, _names.size())
		_refresh())
	h.add_child(_car_btn)
	h.add_child(_btn("◉ PHOTO", Neon.LIME, func(): photo_requested.emit()))
	h.add_child(_btn("EXIT", Neon.VIOLET, func(): exit_requested.emit()))


func _btn(text: String, color: Color, cb: Callable) -> Button:
	var b := Neon.button(text, color, 16, Vector2(150, 52))
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b


func open(length: float, names: Array, focus_index: int) -> void:
	_len = maxf(length, 0.1)
	_names = names
	focus = focus_index
	playing = true
	speed = 1.0
	_timeline.max_value = _len
	_timeline.set_value_no_signal(0.0)
	visible = true
	_refresh()


func close() -> void:
	visible = false


func set_time(t: float) -> void:
	_timeline.set_value_no_signal(t)
	_time.text = "%s / %s" % [Hud.format_time(t), Hud.format_time(_len)]


func _refresh() -> void:
	_play_btn.text = "❚❚ PAUSE" if playing else "▶ PLAY"
	_cam_btn.text = ["CAM: AUTO", "CAM: CHASE", "CAM: TV"][cam_mode]
	_car_btn.text = "CAR: " + (str(_names[focus]) if focus < _names.size() else "-")


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		exit_requested.emit()
