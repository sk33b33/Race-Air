class_name TouchControls
extends CanvasLayer
## On-screen controls for touch devices (Android): a joystick and buttons
## that press the normal input actions, so PlayerController doesn't care
## where input comes from. Includes an edit mode to customise the layout:
## tap a control to show an ✕ that removes it, long-press and drag to move
## it, "+ ADD BUTTON" to bring back removed / extra buttons. Layouts are
## stored in the Profile as fractions of the screen.
##
## Steering style (☰ → Controls): joystick, or two left / right arrow buttons
## that replace it (`Profile.steer_style`).
##
## Joystick: left/right steers; up accelerates (and noses down in the air);
## down brakes / reverses (and noses up in the air). X = air roll left;
## AR (addable) is free air roll: hold it and move the stick to roll.

signal edit_finished

const DEFS := {
	"stick": {"label": "", "kind": "stick", "color": Neon.CYAN, "size": 112.0, "hint": "STEER / DRIVE"},
	"arrow_l": {"label": "", "action": "steer_left", "arrow": -1, "color": Neon.CYAN, "size": 54.0, "hint": "STEER LEFT"},
	"arrow_r": {"label": "", "action": "steer_right", "arrow": 1, "color": Neon.CYAN, "size": 54.0, "hint": "STEER RIGHT"},
	"gas": {"label": "", "action": "accelerate", "arrow_y": -1, "color": Neon.LIME, "size": 44.0, "hint": "UP ARROW: ACCELERATE"},
	"brake": {"label": "", "action": "brake", "arrow_y": 1, "color": Color(1, 0.35, 0.35), "size": 44.0, "hint": "DOWN ARROW: BRAKE / REVERSE"},
	"y": {"label": "Y", "action": "look_back", "color": Neon.LIME, "size": 46.0, "hint": "LOOK BACK"},
	"x": {"label": "X", "action": "air_roll_left", "color": Neon.CYAN, "size": 46.0, "hint": "AIR ROLL LEFT"},
	"b": {"label": "B", "action": "jump", "color": Neon.PINK, "size": 46.0, "hint": "JUMP"},
	"a": {"label": "A", "action": "boost", "color": Neon.AMBER, "size": 46.0, "hint": "BOOST"},
	"drift": {"label": "DR", "action": "drift", "color": Neon.VIOLET, "size": 38.0, "hint": "DRIFT"},
	"reset": {"label": "R", "action": "reset", "color": Color(1, 0.35, 0.35), "size": 34.0, "hint": "RESET"},
	"pause": {"label": "II", "action": "pause", "color": Color(0.85, 0.9, 1.0), "size": 30.0, "hint": "PAUSE"},
	"roll_l": {"label": "RL", "action": "air_roll_left", "color": Neon.CYAN, "size": 38.0, "hint": "AIR ROLL LEFT"},
	"roll_r": {"label": "RR", "action": "air_roll_right", "color": Neon.CYAN, "size": 38.0, "hint": "AIR ROLL RIGHT"},
	"free_roll": {"label": "AR", "action": "air_roll_hold", "color": Neon.VIOLET, "size": 40.0, "hint": "AIR ROLL (HOLD + STICK)"},
}
## Default: joystick bottom-left; Y/X/B/A diamond bottom-right; small pause.
const DEFAULT_LAYOUT := [
	{"id": "stick", "x": 0.13, "y": 0.72},
	{"id": "y", "x": 0.865, "y": 0.555},
	{"id": "x", "x": 0.795, "y": 0.70},
	{"id": "b", "x": 0.935, "y": 0.70},
	{"id": "a", "x": 0.865, "y": 0.845},
	{"id": "pause", "x": 0.5, "y": 0.075},
]
const LONG_PRESS := 0.35        ## seconds held still before a control can be dragged
const TAP_SLOP := 14.0          ## pixels a finger may wander and still count as a tap
const STICK_ACTIONS := ["steer_left", "steer_right", "accelerate", "brake", "pitch_up", "pitch_down"]

var editing := false
var layout: Array = []          ## [{id, x, y}] in screen fractions

var _canvas: Control
var _toolbar: Control
var _add_panel: PanelContainer
var _add_list: VBoxContainer
var _touches := {}              ## touch index -> control id (play mode)
var _stick_index := -1
var _stick_vec := Vector2.ZERO
var _selected := ""             ## edit mode: control showing the ✕
var _press := {}                ## edit mode: {index, id, start, t, moved, dragging, offset}
var _mouse_is_touch := true


func _ready() -> void:
	layer = 6
	process_mode = Node.PROCESS_MODE_ALWAYS   # the pause button must work while paused
	_mouse_is_touch = not DisplayServer.is_touchscreen_available()
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_controls)
	add_child(_canvas)
	_build_toolbar()
	layout = Profile.touch_layout.duplicate(true) if not Profile.touch_layout.is_empty() else DEFAULT_LAYOUT.duplicate(true)
	_sync_style()
	visible = false


## Swaps the joystick for the arrow buttons (or back) to match the setting.
func _sync_style() -> void:
	var arrows := Profile.steer_style == "arrows"
	var stick := _find("stick")
	if arrows and not stick.is_empty():
		var x: float = stick["x"]
		var y: float = stick["y"]
		_remove("stick")
		layout.append({"id": "arrow_l", "x": maxf(x - 0.065, 0.05), "y": y + 0.03})
		layout.append({"id": "arrow_r", "x": x + 0.065, "y": y + 0.03})
		layout.append({"id": "gas", "x": x + 0.2, "y": y - 0.1})
		layout.append({"id": "brake", "x": x + 0.2, "y": y + 0.03})
	elif not arrows and (not _find("arrow_l").is_empty() or not _find("arrow_r").is_empty()):
		_remove("gas")
		_remove("brake")
		var xs := 0.0
		var ys := 0.0
		var n := 0
		for id in ["arrow_l", "arrow_r"]:
			var it := _find(id)
			if not it.is_empty():
				xs += it["x"]
				ys += it["y"]
				n += 1
				_remove(id)
		if _find("stick").is_empty():
			layout.append({"id": "stick", "x": xs / n, "y": ys / n - 0.03})
	_canvas.queue_redraw()


## Should touch controls show in races? "auto" = only on touchscreens.
static func enabled() -> bool:
	match Profile.touch_mode:
		"on":
			return true
		"off":
			return false
	return DisplayServer.is_touchscreen_available() or OS.has_feature("mobile")


func show_for_race() -> void:
	editing = false
	_sync_style()
	_toolbar.visible = false
	visible = enabled()
	_canvas.queue_redraw()


func hide_controls() -> void:
	_release_all()
	visible = false


# --------------------------------------------------------------- geometry --

func _vp() -> Vector2:
	return _canvas.get_viewport_rect().size


func _scale() -> float:
	return _vp().y / 720.0


func _pos(item: Dictionary) -> Vector2:
	return Vector2(item["x"], item["y"]) * _vp()


func _radius(id: String) -> float:
	return float(DEFS[id]["size"]) * _scale()


func _hit(p: Vector2) -> String:
	var best := ""
	var best_d := INF
	for item in layout:
		var d := _pos(item).distance_to(p)
		if d < _radius(item["id"]) * 1.25 and d < best_d:
			best_d = d
			best = item["id"]
	return best


func _find(id: String) -> Dictionary:
	for item in layout:
		if item["id"] == id:
			return item
	return {}


## Where the ✕ badge of a selected control sits.
func _badge_pos(id: String) -> Vector2:
	var item := _find(id)
	var r := _radius(id)
	return _pos(item) + Vector2(r * 0.8, -r * 0.8)


# ------------------------------------------------------------------ drawing --

func _draw_controls() -> void:
	var s := _scale()
	var font := ThemeDB.fallback_font
	if editing:
		_canvas.draw_rect(Rect2(Vector2.ZERO, _vp()), Color(0, 0, 0.03, 0.6))
	for item in layout:
		var id: String = item["id"]
		var def: Dictionary = DEFS[id]
		var c: Color = def["color"]
		var p := _pos(item)
		var r := _radius(id)
		var pressed := _touches.values().has(id)
		var lifted: bool = editing and not _press.is_empty() and _press["id"] == id and _press["dragging"]
		var a := 0.9 if editing else 0.55
		# Glow, glass fill and neon ring.
		for k in 3:
			_canvas.draw_circle(p, r + (3 - k) * 4.0 * s, Color(c, 0.05 * a))
		_canvas.draw_circle(p, r, Color(Neon.INK.lerp(c, 0.25 if pressed else 0.1), 0.45 * a + (0.3 if pressed else 0.0)))
		_canvas.draw_arc(p, r, 0, TAU, 48, Color(c, 0.95 * a), (4.0 if lifted else 2.5) * s, true)
		if def.get("kind", "") == "stick":
			var knob := p + (_stick_vec * r if not editing else Vector2.ZERO)
			_canvas.draw_circle(knob, r * 0.42, Color(c, 0.35 if not pressed else 0.6))
			_canvas.draw_arc(knob, r * 0.42, 0, TAU, 32, Color(c, 0.9), 2.0 * s, true)
		elif def.has("arrow_y"):
			var dy: float = def["arrow_y"]
			var qy := r * 0.42
			_canvas.draw_colored_polygon(PackedVector2Array([p + Vector2(0, dy * qy), p + Vector2(-qy, -dy * qy * 0.7), p + Vector2(qy, -dy * qy * 0.7)]),
					Color(c, 0.95 if pressed else 0.7))
		elif def.has("arrow"):
			var d: float = def["arrow"]
			var q := r * 0.42
			_canvas.draw_colored_polygon(PackedVector2Array([p + Vector2(d * q, 0), p + Vector2(-d * q * 0.7, -q), p + Vector2(-d * q * 0.7, q)]),
					Color(c, 0.95 if pressed else 0.7))
		else:
			var fs := int(r * 0.8)
			var label: String = def["label"]
			var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
			_canvas.draw_string(font, p + Vector2(-w * 0.5, fs * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.95 if editing else 0.8))
		if editing:
			var hint: String = def["hint"]
			var hs := int(13 * s)
			var hw := font.get_string_size(hint, HORIZONTAL_ALIGNMENT_CENTER, -1, hs).x
			_canvas.draw_string(font, p + Vector2(-hw * 0.5, r + 18 * s), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, hs, Color(c, 0.9))
	if editing and _selected != "" and not _find(_selected).is_empty():
		var bp := _badge_pos(_selected)
		var br := 18.0 * s
		_canvas.draw_circle(bp, br, Color(1, 0.2, 0.3, 0.95))
		_canvas.draw_line(bp + Vector2(-7, -7) * s, bp + Vector2(7, 7) * s, Color.WHITE, 3.0 * s, true)
		_canvas.draw_line(bp + Vector2(-7, 7) * s, bp + Vector2(7, -7) * s, Color.WHITE, 3.0 * s, true)


# -------------------------------------------------------------------- input --

func _input(event: InputEvent) -> void:
	if not visible:
		return
	var idx := -1
	var pos := Vector2.ZERO
	var kind := ""   # "down", "move", "up"
	if event is InputEventScreenTouch:
		idx = event.index
		pos = event.position
		kind = "down" if event.pressed else "up"
	elif event is InputEventScreenDrag:
		idx = event.index
		pos = event.position
		kind = "move"
	elif _mouse_is_touch and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		idx = 0
		pos = event.position
		kind = "down" if event.pressed else "up"
	elif _mouse_is_touch and event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		idx = 0
		pos = event.position
		kind = "move"
	else:
		return
	if editing:
		_edit_input(idx, pos, kind)
	else:
		if _play_input(idx, pos, kind):
			get_viewport().set_input_as_handled()


func _play_input(idx: int, pos: Vector2, kind: String) -> bool:
	match kind:
		"down":
			var id := _hit(pos)
			if id == "":
				return false
			_touches[idx] = id
			if id == "stick":
				_stick_index = idx
				_update_stick(pos)
			else:
				Input.action_press(DEFS[id]["action"])
			_canvas.queue_redraw()
			return true
		"move":
			if idx == _stick_index:
				_update_stick(pos)
				return true
		"up":
			if _touches.has(idx):
				var id: String = _touches[idx]
				_touches.erase(idx)
				if id == "stick":
					_stick_index = -1
					_stick_vec = Vector2.ZERO
					_apply_stick()
				else:
					Input.action_release(DEFS[id]["action"])
				_canvas.queue_redraw()
				return true
	return false


func _update_stick(pos: Vector2) -> void:
	var item := _find("stick")
	if item.is_empty():
		return
	var v := (pos - _pos(item)) / _radius("stick")
	_stick_vec = v.limit_length(1.0)
	_apply_stick()
	_canvas.queue_redraw()


## Maps the stick to the same actions the keyboard/pad use, with strength.
func _apply_stick() -> void:
	var v := _stick_vec
	# Movement dead spot (☰ → Controls); outside it the strength is rescaled
	# so it still starts from zero.
	var dead := Profile.move_deadzone
	if v.length() < dead:
		v = Vector2.ZERO
	else:
		v = v.normalized() * clampf((v.length() - dead) / (1.0 - dead), 0.0, 1.0)
	var strengths := {
		"steer_left": maxf(-v.x, 0.0), "steer_right": maxf(v.x, 0.0),
		"accelerate": maxf(-v.y, 0.0), "pitch_down": maxf(-v.y, 0.0),
		"brake": maxf(v.y, 0.0), "pitch_up": maxf(v.y, 0.0)}
	for a in STICK_ACTIONS:
		var s: float = strengths[a]
		if s > 0.01:
			Input.action_press(a, s)
		else:
			Input.action_release(a)


func _release_all() -> void:
	for idx in _touches:
		var id: String = _touches[idx]
		if id != "stick":
			Input.action_release(DEFS[id]["action"])
	_touches.clear()
	_stick_index = -1
	_stick_vec = Vector2.ZERO
	for a in STICK_ACTIONS:
		Input.action_release(a)


# ---------------------------------------------------------------- edit mode --

func start_edit() -> void:
	_release_all()
	_sync_style()
	editing = true
	_selected = ""
	_press = {}
	visible = true
	_toolbar.visible = true
	_add_panel.visible = false
	_canvas.queue_redraw()


func _finish_edit() -> void:
	editing = false
	_selected = ""
	_toolbar.visible = false
	_add_panel.visible = false
	Profile.touch_layout = layout.duplicate(true)
	Profile.save_profile()
	visible = false
	edit_finished.emit()


func _edit_input(idx: int, pos: Vector2, kind: String) -> void:
	if _add_panel.visible or _over_toolbar(pos):
		return
	match kind:
		"down":
			# Tap on the ✕ of the selected control removes it.
			if _selected != "" and pos.distance_to(_badge_pos(_selected)) < 26.0 * _scale():
				_remove(_selected)
				return
			var id := _hit(pos)
			_press = {"index": idx, "id": id, "start": pos, "t": 0.0, "moved": false, "dragging": false}
			if id != "":
				var item := _find(id)
				_press["offset"] = _pos(item) - pos
		"move":
			if _press.is_empty() or _press["index"] != idx:
				return
			if pos.distance_to(_press["start"]) > TAP_SLOP:
				_press["moved"] = true
			if _press["dragging"]:
				var item := _find(_press["id"])
				var p: Vector2 = (pos + _press["offset"]).clamp(Vector2(24, 24), _vp() - Vector2(24, 24))
				item["x"] = p.x / _vp().x
				item["y"] = p.y / _vp().y
				_canvas.queue_redraw()
		"up":
			if _press.is_empty() or _press["index"] != idx:
				return
			var id: String = _press["id"]
			if not _press["dragging"] and not _press["moved"]:
				# Single tap: toggle the ✕ on that control (or clear it).
				_selected = "" if (id == "" or id == _selected) else id
			_press = {}
			_canvas.queue_redraw()


func _process(delta: float) -> void:
	if editing and not _press.is_empty() and _press["id"] != "" and not _press["dragging"]:
		_press["t"] += delta
		if _press["t"] >= LONG_PRESS and not _press["moved"]:
			_press["dragging"] = true      # long press: pick it up
			_selected = ""
			_canvas.queue_redraw()


func _remove(id: String) -> void:
	for i in layout.size():
		if layout[i]["id"] == id:
			layout.remove_at(i)
			break
	_selected = ""
	_canvas.queue_redraw()


func _add(id: String) -> void:
	layout.append({"id": id, "x": 0.5, "y": 0.5})
	_add_panel.visible = false
	_selected = id
	_canvas.queue_redraw()


func _over_toolbar(p: Vector2) -> bool:
	return _toolbar.visible and _toolbar.get_global_rect().has_point(p)


func _build_toolbar() -> void:
	_toolbar = VBoxContainer.new()
	_toolbar.alignment = BoxContainer.ALIGNMENT_CENTER
	Neon.place(_toolbar, Control.PRESET_CENTER_TOP, -360, 18, 360, 150)
	add_child(_toolbar)
	var title := Neon.label("CUSTOMIZE CONTROLS", 30, Neon.CYAN)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toolbar.add_child(title)
	var hint := Neon.label("Tap a control for ✕ to remove  ·  hold then drag to move", 16, Neon.DIM, false)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toolbar.add_child(hint)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	_toolbar.add_child(row)
	var add := Neon.button("+ ADD BUTTON", Neon.LIME, 20, Vector2(200, 52))
	add.pressed.connect(_open_add)
	var reset := Neon.button("RESET LAYOUT", Neon.AMBER, 20, Vector2(200, 52))
	reset.pressed.connect(func():
		layout = DEFAULT_LAYOUT.duplicate(true)
		_selected = ""
		_canvas.queue_redraw())
	var done := Neon.button("DONE", Neon.CYAN, 20, Vector2(140, 52))
	done.pressed.connect(_finish_edit)
	row.add_child(add)
	row.add_child(reset)
	row.add_child(done)
	_toolbar.visible = false

	_add_panel = Neon.panel(Neon.LIME, 0.3, 14, 14)
	Neon.place(_add_panel, Control.PRESET_CENTER, -190, -220, 190, 220)
	add_child(_add_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_add_panel.add_child(v)
	v.add_child(Neon.label("ADD BUTTON", 24, Neon.LIME))
	_add_list = VBoxContainer.new()
	_add_list.add_theme_constant_override("separation", 6)
	v.add_child(_add_list)
	var cancel := Neon.button("CANCEL", Neon.PINK, 18, Vector2(0, 46))
	cancel.pressed.connect(func(): _add_panel.visible = false)
	v.add_child(cancel)
	_add_panel.visible = false


func _open_add() -> void:
	for c in _add_list.get_children():
		c.queue_free()
	var any := false
	var arrows := Profile.steer_style == "arrows"
	for id in DEFS:
		if not _find(id).is_empty():
			continue
		if id == "stick" and arrows or (id.begins_with("arrow") or id in ["gas", "brake"]) and not arrows:
			continue   # the other steering style: change it in the menu
		any = true
		var def: Dictionary = DEFS[id]
		var text: String = def["hint"] if def["label"] == "" else "%s  ·  %s" % [def["label"], def["hint"]]
		var b := Neon.button(text, def["color"], 18, Vector2(0, 44))
		b.pressed.connect(_add.bind(id))
		_add_list.add_child(b)
	if not any:
		_add_list.add_child(Neon.label("Every control is already on screen.", 16, Neon.DIM, false))
	_add_panel.visible = true
