class_name IntroSplash
extends CanvasLayer
## Start-up credits: "A SK33B33 Production", Godot, Claude, each fading in
## and out on its own background, then the layer fades away and the Race Air
## "touch to enter" screen underneath is revealed. A tap / key skips a slide.

signal finished

## Slides: image, background colour, share of the screen width the image
## fills (0 = cover the whole screen).
const SLIDES := [
	{"tex": "res://assets/splash/sk33b33.png", "bg": Color(0, 0, 0), "width": 0.0},
	{"tex": "res://assets/splash/godot.jpg", "bg": Color(0.27, 0.27, 0.46), "width": 0.0},
	{"tex": "res://assets/splash/claude.jpg", "bg": Color(0.035, 0.055, 0.067), "width": 0.0},
]
@export var fade_in := 0.7
@export var hold := 1.2
@export var fade_out := 0.7

var _root: ColorRect
var _slide: Control
var _tween: Tween
var _idx := 0


func _ready() -> void:
	layer = 20
	_root = ColorRect.new()
	_root.color = Color.BLACK
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	# Dev preview: --introslide=N --introsave=PATH shows slide N and saves a screenshot.
	var only := -1
	var save_path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--introslide="):
			only = int(arg.substr(13))
		elif arg.begins_with("--introsave="):
			save_path = arg.substr(12)
	if only >= 0:
		_make_slide(SLIDES[only]).modulate.a = 1.0
		await get_tree().create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(save_path)
		get_tree().quit()
		return
	_play()


func _make_slide(s: Dictionary) -> Control:
	if _slide != null:
		_slide.queue_free()
	var bg := ColorRect.new()
	bg.color = s["bg"]
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.modulate.a = 0.0
	_root.add_child(bg)
	var img := TextureRect.new()
	img.texture = load(s["tex"])
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	img.set_anchors_preset(Control.PRESET_FULL_RECT)
	if float(s["width"]) <= 0.0:
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	else:
		# Centred, keeping its aspect, at a fixed share of the screen width.
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var w := get_viewport().get_visible_rect().size.x * float(s["width"])
		var tex_size: Vector2 = img.texture.get_size()
		var h := w * tex_size.y / tex_size.x
		img.anchor_left = 0.5
		img.anchor_right = 0.5
		img.anchor_top = 0.5
		img.anchor_bottom = 0.5
		img.offset_left = -w * 0.5
		img.offset_right = w * 0.5
		img.offset_top = -h * 0.5
		img.offset_bottom = h * 0.5
	bg.add_child(img)
	_slide = bg
	return bg


func _play() -> void:
	_run(0)


## Runs the slides from `first` on, then fades the whole layer out.
func _run(first: int) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	for k in range(first, SLIDES.size()):
		_tween.tween_callback(func():
			_idx = k
			_make_slide(SLIDES[k])
			_slide.modulate.a = 0.0)
		_tween.tween_method(_set_alpha, 0.0, 1.0, fade_in)
		_tween.tween_interval(hold)
		_tween.tween_method(_set_alpha, 1.0, 0.0, fade_out)
	# Reveal the title screen underneath.
	_tween.tween_property(_root, "modulate:a", 0.0, 0.6)
	_tween.tween_callback(_done)


func _set_alpha(a: float) -> void:
	if is_instance_valid(_slide):
		_slide.modulate.a = a


func _done() -> void:
	finished.emit()
	queue_free()


func _input(event: InputEvent) -> void:
	# A tap / key / button skips to the next slide (or the end).
	var press: bool = (event is InputEventScreenTouch and event.pressed) \
			or (event is InputEventMouseButton and event.pressed) \
			or (event is InputEventKey and event.pressed and not event.echo) \
			or (event is InputEventJoypadButton and event.pressed)
	if not press or _tween == null:
		return
	get_viewport().set_input_as_handled()
	if is_instance_valid(_slide):
		_slide.modulate.a = 0.0
	_run(_idx + 1)
