class_name PlayerController
extends RefCounted
## Reads the local player's input into the car's intent fields.

func update(car: Car, _dt: float) -> void:
	car.in_throttle = Input.get_action_strength("accelerate") - Input.get_action_strength("brake")
	car.in_steer = Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")
	car.in_pitch = Input.get_action_strength("pitch_up") - Input.get_action_strength("pitch_down")
	car.in_roll = Input.get_action_strength("air_roll_right") - Input.get_action_strength("air_roll_left")
	# Air-roll modifier: in the air, steering rolls the car instead of yawing.
	if Input.is_action_pressed("air_roll_hold") and car.wheels_on == 0:
		car.in_roll = clampf(car.in_roll + car.in_steer, -1.0, 1.0)
		car.in_steer = 0.0
	car.in_boost = Input.is_action_pressed("boost")
	car.in_drift = Input.is_action_pressed("drift")
	if Input.is_action_just_pressed("jump"):
		car.jump_queued = true
	if Input.is_action_just_pressed("reset"):
		car.reset_requested = true
