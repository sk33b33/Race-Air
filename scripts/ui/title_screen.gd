class_name TitleScreen
extends CanvasLayer
## "Touch to enter" screen over the orbiting city view. Any tap, click,
## key or pad button enters the garage.

signal entered

var _root: Control
var _prompt: Label
var _sweeps: Array[ColorRect] = []
var _left := false
var _time := 0.0


func _ready() -> void:
	layer = 5
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# Dark gradient top and bottom so the text reads over the city.
	var shade := TextureRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.35, 0.65, 1.0])
	g.colors = PackedColorArray([Color(0, 0, 0.03, 0.75), Color(0, 0, 0.03, 0.15), Color(0, 0, 0.03, 0.15), Color(0, 0, 0.03, 0.85)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	shade.texture = gt
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	_root.add_child(shade)

	# Sweeping neon light bars.
	for i in 3:
		var bar := ColorRect.new()
		bar.color = Color([Neon.CYAN, Neon.PINK, Neon.VIOLET][i], 0.35)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.size = Vector2(4000, 2 + i)
		bar.position = Vector2(-1000, 250 + i * 40)
		_root.add_child(bar)
		_sweeps.append(bar)

	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 18)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Neon.place(v, Control.PRESET_FULL_RECT, 0, 0, 0, 0)
	_root.add_child(v)
	var logo := Neon.label("RACE AIR", 170, Neon.CYAN)
	logo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	logo.add_theme_constant_override("shadow_outline_size", 40)
	v.add_child(logo)
	var sub := Neon.label("DRIVE  ·  BOOST  ·  JUMP  ·  FLY", 28, Neon.PINK)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 110)
	v.add_child(gap)
	_prompt = Neon.label("TOUCH TO ENTER", 38, Color.WHITE)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_prompt)
	var hint := Neon.label("tap · click · any key · any button", 18, Neon.DIM, false)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(hint)


func _process(delta: float) -> void:
	_time += delta
	_prompt.modulate.a = 0.35 + 0.65 * (0.5 + 0.5 * sin(_time * 3.2))
	var w := _root.get_viewport_rect().size.x
	for i in _sweeps.size():
		var bar := _sweeps[i]
		bar.position.x = fmod(_time * (420.0 + i * 160.0), w * 2.0) - w * 1.5
		bar.position.y = _root.get_viewport_rect().size.y * (0.28 + i * 0.05)


func _input(event: InputEvent) -> void:
	if _left or not visible:
		return
	var go := false
	if event is InputEventScreenTouch and event.pressed:
		go = true
	elif event is InputEventMouseButton and event.pressed:
		go = true
	elif event is InputEventKey and event.pressed and not event.echo:
		go = true
	elif event is InputEventJoypadButton and event.pressed:
		go = true
	if go:
		get_viewport().set_input_as_handled()
		enter()


func enter() -> void:
	if _left:
		return
	_left = true
	entered.emit()
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 0.0, 0.35)
	tw.tween_callback(func(): visible = false)


func show_again() -> void:
	_left = false
	visible = true
	_root.modulate.a = 1.0
