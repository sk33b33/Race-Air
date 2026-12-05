class_name ElectricOrb
extends Area3D
## A hovering plasma ball. A car that touches it is electrocuted for
## SHOCK_SECONDS (Car.shock: no control, heavy slow-down, sparks). Each car
## can only be hit once per COOLDOWN. Visual flair only; the car owns the
## physics effect.

const SHOCK_SECONDS := 2.0
const COOLDOWN := 4.0
const HIT_RADIUS := 2.1
const HEIGHT := 1.3             ## m above the road
const COLOR := Color(0.3, 0.85, 1.0)

signal zapped(car: Car)

var _last := {}
var _mat: ShaderMaterial
var _flash := 0.0
var _body: MeshInstance3D


## Places the orb `HEIGHT` above `road_pos` (road up = `up`).
func place(road_pos: Vector3, up: Vector3) -> void:
	position = road_pos + up * HEIGHT
	basis = Basis.looking_at(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT, up)


func _ready() -> void:
	add_to_group("gfx")
	collision_layer = 0
	collision_mask = 2
	monitoring = true
	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = HIT_RADIUS
	cs.shape = sph
	add_child(cs)
	body_entered.connect(_on_body_entered)
	# Plasma shell.
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/electric_orb.gdshader")
	_mat.set_shader_parameter("color", COLOR)
	var sm := SphereMesh.new()
	sm.radius = 1.45
	sm.height = 2.9
	sm.radial_segments = 32
	sm.rings = 16
	sm.material = _mat
	_body = MeshInstance3D.new()
	_body.mesh = sm
	_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_body)
	# Bright core.
	var core := MeshInstance3D.new()
	var cm := SphereMesh.new()
	cm.radius = 0.5
	cm.height = 1.0
	cm.radial_segments = 16
	cm.rings = 8
	var cmat := StandardMaterial3D.new()
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmat.albedo_color = Color(0.85, 0.97, 1.0)
	cm.material = cmat
	core.mesh = cm
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(core)
	# Warning ring painted on the road under the orb.
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = HIT_RADIUS - 0.12
	tm.outer_radius = HIT_RADIUS + 0.12
	tm.rings = 40
	tm.ring_segments = 6
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = COLOR
	rm.emission_enabled = true
	rm.emission = COLOR
	rm.emission_energy_multiplier = 2.5
	tm.material = rm
	ring.mesh = tm
	ring.position = Vector3(0, -HEIGHT + 0.08, 0)
	ring.scale = Vector3(1, 0.15, 1)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	apply_graphics()


## Cheaper at LOW: no per-orb light.
var _light: OmniLight3D

func apply_graphics() -> void:
	var want: bool = Graphics.get_value("lamp_lights")
	if want and _light == null:
		_light = OmniLight3D.new()
		_light.light_color = COLOR
		_light.light_energy = 1.6
		_light.omni_range = 14.0
		_light.shadow_enabled = false
		add_child(_light)
	elif not want and _light != null:
		_light.queue_free()
		_light = null


func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta * 2.0)
	_mat.set_shader_parameter("flash", _flash)
	if _light != null:
		_light.light_energy = 1.6 + _flash * 6.0 + sin(Time.get_ticks_msec() * 0.05) * 0.3
	_body.rotate_y(delta * 0.7)


func _on_body_entered(body: Node) -> void:
	if body is not Car:
		return
	var car := body as Car
	var now := Time.get_ticks_msec() / 1000.0
	var id := car.get_instance_id()
	if _last.has(id) and now - _last[id] < COOLDOWN:
		return
	_last[id] = now
	if car.demolished or car.finished:
		return
	car.shock(SHOCK_SECONDS)
	_flash = 1.0
	zapped.emit(car)
