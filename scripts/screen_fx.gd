class_name ScreenFx
extends CanvasLayer
## Full-screen speed lines, boost tint and vignette drawn under the HUD.
## Reads the followed car's speed from the camera; owns no game state.

var camera: ChaseCamera
var _mat: ShaderMaterial
var _amount := 0.0
var _boost := 0.0
var _kick := 0.0
var _was_boosting := false


func _ready() -> void:
	layer = 0
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/screen_speed.gdshader")
	rect.material = _mat
	add_child(rect)


func _process(delta: float) -> void:
	var car: Car = camera.target if camera != null else null
	var speed := 0.0
	var boosting := false
	if car != null and is_instance_valid(car):
		speed = car.linear_velocity.length()
		boosting = car.boosting
	var reduced := camera == null or camera.reduced_effects
	var target := 0.0 if reduced else clampf((speed - 30.0) / 30.0, 0.0, 1.0)
	_amount = lerpf(_amount, target, 1.0 - exp(-5.0 * delta))
	_boost = lerpf(_boost, 1.0 if boosting and not reduced else 0.0, 1.0 - exp(-8.0 * delta))
	# A short surge of edge glow and colour split when the boost lights.
	if boosting and not _was_boosting and not reduced:
		_kick = 1.0
	_was_boosting = boosting
	_kick = maxf(0.0, _kick - delta * 3.0)
	_mat.set_shader_parameter("kick", _kick)
	_mat.set_shader_parameter("blur_amount", 1.0 if Graphics.get_value("motion_blur") else 0.0)
	_mat.set_shader_parameter("amount", _amount)
	_mat.set_shader_parameter("boost", _boost)
	_mat.set_shader_parameter("vignette", 0.35 if car != null else 0.2)
