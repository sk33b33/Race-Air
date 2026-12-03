class_name Toast
extends CanvasLayer
## Slide-in banner for achievements, shown over everything (race, results
## and garage). Queues if several arrive together.

var _panel: PanelContainer
var _title: Label
var _body: Label
var _queue: Array = []
var _busy := false


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel = Neon.panel(Neon.AMBER, 0.35, 16, 18)
	Neon.place(_panel, Control.PRESET_CENTER_TOP, -360, -140, 360, -20)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	_panel.add_child(v)
	_title = Neon.label("", 26, Neon.AMBER)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_title)
	_body = Neon.label("", 17, Neon.TEXT, false)
	_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_body)


func achievement(a: Dictionary) -> void:
	var reward: String = a.get("reward", "")
	var cr := int(a.get("credits", Upgrades.ACHIEVEMENT_DEFAULT))
	_queue.append(["★  " + String(a["name"]), String(a["desc"]) + "   ·   +%d CREDITS" % cr + ("   ·   UNLOCKED: " + reward if reward != "" else "")])
	if not _busy:
		_next()


## "+300 CREDITS" banner for race prizes.
func credits(amount: int, reason: String) -> void:
	_queue.append(["+%d CREDITS" % amount, reason])
	if not _busy:
		_next()


func _next() -> void:
	if _queue.is_empty():
		_busy = false
		return
	_busy = true
	var item: Array = _queue.pop_front()
	_title.text = item[0]
	_body.text = item[1]
	Sound.ui("confirm")
	Haptics.pulse(80, 0.5)
	var tw := create_tween()
	tw.tween_property(_panel, "offset_top", 24.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(_panel, "offset_bottom", 144.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(3.2)
	tw.tween_property(_panel, "offset_top", -140.0, 0.3)
	tw.parallel().tween_property(_panel, "offset_bottom", -20.0, 0.3)
	tw.tween_callback(_next)
