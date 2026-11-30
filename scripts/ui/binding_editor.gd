class_name BindingEditor
extends CanvasLayer
## Keyboard / mouse / gamepad rebinding screen (PC and any device with a
## keyboard or pad). Each action has two key slots and one gamepad slot:
## click a slot, then press the new key, mouse button or pad input.
## Esc cancels, Backspace / Delete clears the slot. Bindings are saved in
## the profile through InputSetup.

signal closed

## True while the editor is open, so the garage and carousel ignore input.
static var is_open := false

const SLOT_W := 190.0
const SLOT_COLORS := {"k0": Neon.CYAN, "k1": Neon.CYAN, "p": Neon.LIME}

var _root: Control
var _rows := {}            ## action -> {"k0": Button, "k1": Button, "p": Button, "warn": Label}
var _capture := {}         ## {"action", "slot"} while waiting for an input
var _hint: Label
var _blink := 0.0
var _first_button: Button


func _ready() -> void:
	layer = 8
	visible = false
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0.03, 0.75)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)

	var panel := Neon.panel(Neon.CYAN, 0.3, 16, 22)
	var sb: StyleBoxFlat = panel.get_theme_stylebox("panel").duplicate()
	sb.bg_color = Color(0.02, 0.03, 0.08, 0.95)
	sb.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", sb)
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.offset_left = -470
	panel.offset_right = 470
	panel.offset_top = 40
	panel.offset_bottom = -40
	_root.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)

	var head := HBoxContainer.new()
	var title := Neon.label("⌨  KEYS & GAMEPAD", 30, Neon.CYAN)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	v.add_child(head)
	_hint = Neon.label("", 15, Neon.DIM, false)
	v.add_child(_hint)

	# Column headings.
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 8)
	var c0 := Neon.label("ACTION", 14, Neon.DIM, false)
	c0.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(c0)
	for t in [["KEY", Neon.CYAN], ["ALT KEY", Neon.CYAN], ["GAMEPAD", Neon.LIME]]:
		var l := Neon.label(t[0], 14, t[1], false)
		l.custom_minimum_size.x = SLOT_W
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cols.add_child(l)
	v.add_child(cols)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for a in InputSetup.REBINDABLE:
		list.add_child(_build_row(a[0], a[1]))

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	var reset := Neon.button("RESET ALL", Neon.PINK, 18, Vector2(200, 50))
	reset.pressed.connect(func():
		_capture = {}
		InputSetup.reset_all()
		refresh())
	foot.add_child(reset)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(spacer)
	var done := Neon.button("DONE", Neon.AMBER, 20, Vector2(200, 50))
	done.pressed.connect(close)
	foot.add_child(done)
	v.add_child(foot)


func _build_row(action: String, text: String) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	var l := Neon.label(text, 17, Neon.TEXT, false)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var entry := {}
	for slot in InputSetup.SLOTS:
		var b := Neon.button("", SLOT_COLORS[slot], 16, Vector2(SLOT_W, 42))
		b.clip_text = true
		b.pressed.connect(func(): _start_capture(action, slot))
		row.add_child(b)
		entry[slot] = b
		if _first_button == null:
			_first_button = b
	var warn := Neon.label("", 13, Neon.AMBER, false)
	warn.visible = false
	box.add_child(warn)
	entry["warn"] = warn
	_rows[action] = entry
	return box


func open() -> void:
	visible = true
	is_open = true
	_capture = {}
	refresh()
	_root.modulate.a = 0.0
	create_tween().tween_property(_root, "modulate:a", 1.0, 0.2)
	if _first_button != null:
		_first_button.grab_focus()   # keyboard / pad navigation works too


func close() -> void:
	if not visible:
		return
	_capture = {}
	visible = false
	is_open = false
	closed.emit()


func refresh() -> void:
	for action in _rows:
		for slot in InputSetup.SLOTS:
			(_rows[action][slot] as Button).modulate.a = 1.0
		var b := InputSetup.bindings(action)
		var entry: Dictionary = _rows[action]
		for slot in InputSetup.SLOTS:
			(entry[slot] as Button).text = InputSetup.describe(b[slot])
		var c := InputSetup.conflicts(action)
		var warn: Label = entry["warn"]
		warn.visible = not c.is_empty()
		warn.text = "⚠ also used by: " + ", ".join(c)
	_hint.text = "Click a slot, then press a key, mouse button or gamepad input.  Esc cancels · Backspace clears."


func _start_capture(action: String, slot: String) -> void:
	refresh()
	_capture = {"action": action, "slot": slot}
	(_rows[action][slot] as Button).text = "PRESS…"
	_hint.text = ("Press a key or mouse button" if slot != "p" else "Press a gamepad button, trigger or stick") + " for " + _label(action) + "   (Esc cancels · Backspace clears)"


func _label(action: String) -> String:
	for a in InputSetup.REBINDABLE:
		if a[0] == action:
			return a[1]
	return action


func _finish(event: InputEvent) -> void:
	InputSetup.set_binding(_capture["action"], _capture["slot"], event)
	Sound.ui("click")
	_capture = {}
	refresh()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _capture.is_empty():
		# Esc / pad B closes; everything else goes to the buttons (focus nav).
		if (event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE) \
				or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B):
			get_viewport().set_input_as_handled()
			close()
		return
	var pad: bool = _capture["slot"] == "p"
	if event is InputEventKey and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		var code: int = event.physical_keycode
		if code == KEY_ESCAPE and _capture["action"] == "pause" and not pad:
			code = 0   # Esc is a sensible pause key: bind it instead of cancelling
			var esc := InputEventKey.new()
			esc.physical_keycode = KEY_ESCAPE
			_finish(esc)
			return
		match code:
			KEY_ESCAPE:
				_capture = {}
				refresh()
			KEY_BACKSPACE, KEY_DELETE:
				_finish(null)
			_:
				if not pad:
					var k := InputEventKey.new()
					k.physical_keycode = event.physical_keycode if event.physical_keycode != 0 else event.keycode
					_finish(k)
	elif event is InputEventMouseButton and event.pressed:
		get_viewport().set_input_as_handled()
		# Left click is for the UI: clicking anywhere cancels.
		if event.button_index == MOUSE_BUTTON_LEFT:
			_capture = {}
			refresh()
		elif not pad:
			var m := InputEventMouseButton.new()
			m.button_index = event.button_index
			_finish(m)
	elif event is InputEventJoypadButton and event.pressed:
		get_viewport().set_input_as_handled()
		if pad:
			var jb := InputEventJoypadButton.new()
			jb.button_index = event.button_index
			jb.device = -1
			_finish(jb)
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.6:
		get_viewport().set_input_as_handled()
		if pad:
			var jm := InputEventJoypadMotion.new()
			jm.axis = event.axis
			jm.axis_value = signf(event.axis_value)
			jm.device = -1
			_finish(jm)
	elif event is InputEventMouseMotion or event is InputEventJoypadMotion:
		pass
	else:
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _capture.is_empty():
		return
	_blink += delta
	var b: Button = _rows[_capture["action"]][_capture["slot"]]
	b.modulate.a = 0.55 + 0.45 * absf(sin(_blink * 5.0))
	for action in _rows:
		for slot in InputSetup.SLOTS:
			var other: Button = _rows[action][slot]
			if other != b:
				other.modulate.a = 1.0
