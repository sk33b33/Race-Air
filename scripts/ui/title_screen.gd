class_name TitleScreen
extends CanvasLayer
## "Touch to enter" screen showing the Race Air key art. Any tap, click,
## key or pad button enters the garage.

signal entered

var _root: Control
var _prompt: Label
var _sweeps: Array[ColorRect] = []
var _left := false
var _time := 0.0
var _art: TextureRect


func _ready() -> void:
	layer = 5
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# Key art, filling the screen (cropped, never stretched).
	_art = TextureRect.new()
	_art.texture = load("res://assets/ui/title.png")
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_art)

	# Dark fade at the bottom so the prompt reads over the artwork.
	var shade := TextureRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.62, 1.0])
	g.colors = PackedColorArray([Color(0, 0, 0.03, 0.0), Color(0, 0, 0.03, 0.0), Color(0, 0, 0.05, 0.8)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	shade.texture = gt
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	_root.add_child(shade)

	# A neon sweep that glides across the art now and then.
	var sweep := ColorRect.new()
	sweep.color = Color(1, 1, 1, 0.07)
	sweep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sweep.size = Vector2(160, 4000)
	sweep.rotation = 0.35
	_root.add_child(sweep)
	_sweeps.append(sweep)

	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_END
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Neon.place(v, Control.PRESET_FULL_RECT, 0, 0, 0, -36)
	_root.add_child(v)
	_prompt = Neon.label("TOUCH TO ENTER", 44, Color.WHITE)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_color_override("font_shadow_color", Color(Neon.CYAN, 0.8))
	_prompt.add_theme_constant_override("shadow_outline_size", 14)
	v.add_child(_prompt)
	var hint := Neon.label("tap · click · any key · any button", 18, Neon.TEXT, false)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.modulate.a = 0.75
	v.add_child(hint)


func _process(delta: float) -> void:
	_time += delta
	_prompt.modulate.a = 0.35 + 0.65 * (0.5 + 0.5 * sin(_time * 3.2))
	var vs := _root.get_viewport_rect().size
	# Slow push-in on the artwork so the screen feels alive.
	var z := 1.0 + 0.04 * (0.5 - 0.5 * cos(_time * 0.25))
	_art.pivot_offset = vs * 0.5
	_art.scale = Vector2(z, z)
	# The sweep crosses every 6 s.
	for bar in _sweeps:
		bar.position = Vector2(fmod(_time, 6.0) / 6.0 * (vs.x + 1600.0) - 800.0, -1500.0)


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
