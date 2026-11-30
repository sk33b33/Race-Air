class_name PhotoMode
extends CanvasLayer
## Photo mode: the game stays paused while a free camera orbits the chosen
## car. Drag to orbit, mouse wheel / pinch / slider to zoom, FOV slider,
## HIDE UI for a clean view, SAVE writes a PNG. Runs while paused.

signal closed

var target: Node3D
var cam: Camera3D
var _prev_cam: Camera3D
var _yaw := 0.6
var _pitch := 0.25
var _dist := 9.0
var _root: Control
var _status: Label
var _zoom_row: VBoxContainer
var _dragging := false
var _touches := {}
var _pinch0 := 0.0
var _dist0 := 0.0
var _ui_hidden := false


func _ready() -> void:
	layer = 9
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	cam = Camera3D.new()
	cam.process_mode = Node.PROCESS_MODE_ALWAYS
	cam.far = 3000.0
	cam.fov = 60.0
	add_child(cam)
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	var bar := Neon.panel(Neon.CYAN, 0.25, 14, 10)
	Neon.place(bar, Control.PRESET_CENTER_BOTTOM, -560, -132, 560, -20)
	_root.add_child(bar)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	bar.add_child(h)
	var title := Neon.label("◉ PHOTO", 22, Neon.CYAN)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(title)
	_zoom_row = Neon.slider_row("Zoom", Neon.CYAN, 3.0, 30.0, 0.1, _dist, func(x): return "%.0f m" % x, func(x): _dist = x)
	_zoom_row.custom_minimum_size.x = 210
	h.add_child(_zoom_row)
	var fov := Neon.slider_row("Lens", Neon.PINK, 25.0, 100.0, 1.0, cam.fov, func(x): return "%d°" % roundi(x), func(x): cam.fov = x)
	fov.custom_minimum_size.x = 210
	h.add_child(fov)
	var hide := Neon.button("HIDE UI", Neon.VIOLET, 16, Vector2(110, 56))
	hide.pressed.connect(_toggle_ui)
	h.add_child(hide)
	var save := Neon.button("SAVE", Neon.LIME, 18, Vector2(100, 56))
	save.pressed.connect(save_photo)
	h.add_child(save)
	var done := Neon.button("DONE", Neon.AMBER, 18, Vector2(100, 56))
	done.pressed.connect(close)
	h.add_child(done)
	for b in [hide, save, done]:
		b.focus_mode = Control.FOCUS_NONE
	_status = Neon.label("Drag to orbit · scroll / pinch to zoom · tap the screen to bring back the UI", 16, Neon.TEXT, false)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Neon.place(_status, Control.PRESET_CENTER_BOTTOM, -560, -170, 560, -138)
	_root.add_child(_status)


func open(focus: Node3D) -> void:
	target = focus
	_prev_cam = get_viewport().get_camera_3d()
	if _prev_cam != null:
		var to_cam := _prev_cam.global_position - focus.global_position
		_dist = clampf(to_cam.length(), 4.0, 20.0)
		_yaw = atan2(to_cam.x, to_cam.z)
		_pitch = clampf(asin(clampf(to_cam.normalized().y, -1.0, 1.0)), -0.2, 1.3)
		cam.fov = _prev_cam.fov
	Neon.set_slider(_zoom_row, _dist)
	visible = true
	_ui_hidden = false
	_root.visible = true
	cam.make_current()
	_place_cam()


func close() -> void:
	visible = false
	if _prev_cam != null and is_instance_valid(_prev_cam):
		_prev_cam.make_current()
	closed.emit()


func _toggle_ui() -> void:
	_ui_hidden = not _ui_hidden
	_root.visible = not _ui_hidden


func _place_cam() -> void:
	if target == null or not is_instance_valid(target):
		return
	var focus := target.global_position + Vector3.UP * 0.8
	var dir := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch))
	cam.global_position = focus + dir * _dist
	cam.look_at(focus, Vector3.UP)


func _process(_delta: float) -> void:
	if visible:
		_place_cam()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
		else:
			_touches.erase(event.index)
		if _touches.size() == 2:
			var p: Array = _touches.values()
			_pinch0 = (p[0] as Vector2).distance_to(p[1])
			_dist0 = _dist
		if _ui_hidden and event.pressed:
			_toggle_ui()
	elif event is InputEventScreenDrag:
		_touches[event.index] = event.position
		if _touches.size() == 2 and _pinch0 > 0.0:
			var p: Array = _touches.values()
			var d := (p[0] as Vector2).distance_to(p[1])
			_dist = clampf(_dist0 * _pinch0 / maxf(d, 1.0), 3.0, 30.0)
			Neon.set_slider(_zoom_row, _dist)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed
			if event.pressed and _ui_hidden:
				_toggle_ui()
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_dist = clampf(_dist * 0.9, 3.0, 30.0)
			Neon.set_slider(_zoom_row, _dist)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_dist = clampf(_dist * 1.1, 3.0, 30.0)
			Neon.set_slider(_zoom_row, _dist)
	elif event is InputEventMouseMotion and _dragging and _touches.size() < 2:
		_yaw -= event.relative.x * 0.006
		_pitch = clampf(_pitch + event.relative.y * 0.005, -0.2, 1.35)
	elif event.is_action_pressed("pause"):
		close()
	else:
		return
	get_viewport().set_input_as_handled()


## Saves the current view (without the UI) as a PNG. Tries the device's
## Pictures folder first, then the game's own data folder.
func save_photo() -> void:
	_root.visible = false
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	_root.visible = not _ui_hidden
	var name := "race_air_%s.png" % Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var saved := ""
	for dir in [OS.get_system_dir(OS.SYSTEM_DIR_PICTURES), ProjectSettings.globalize_path("user://photos")]:
		if dir == "":
			continue
		DirAccess.make_dir_recursive_absolute(dir)
		var path: String = dir.path_join(name)
		if img.save_png(path) == OK:
			saved = path
			break
	_status.text = ("Saved: " + saved) if saved != "" else "Could not save the photo"
	Sound.ui("confirm")
