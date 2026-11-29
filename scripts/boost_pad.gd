class_name BoostPad
extends Area3D
## Refills part of a car's boost meter when driven over. Short cooldown per car.

const AMOUNT := 40.0
const COOLDOWN := 1.5

var _last := {}


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	monitoring = true
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 2.5, 6.0)
	cs.shape = box
	cs.position = Vector3(0, 1.0, 0)
	add_child(cs)
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node) -> void:
	if body is Car:
		var now := Time.get_ticks_msec() / 1000.0
		var id := body.get_instance_id()
		if _last.has(id) and now - _last[id] < COOLDOWN:
			return
		_last[id] = now
		(body as Car).add_boost(AMOUNT)
