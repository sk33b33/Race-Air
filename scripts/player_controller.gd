class_name PlayerController
extends RefCounted
## Reads the local player's input into the car's intent fields.

## Steering strength after the sensitivity setting (below 1 = gentler, above 1
## = reaches full lock sooner); always within -1..1.
static func scaled_steer(raw: float, sensitivity: float) -> float:
	return clampf(raw * sensitivity, -1.0, 1.0)


func update(car: Car, _dt: float) -> void:
	var brake := Input.get_action_strength("brake")
	car.in_throttle = Input.get_action_strength("accelerate") - brake
	# Auto accelerate: full throttle unless braking / reversing.
	if Profile.auto_accelerate and brake < 0.1:
		car.in_throttle = 1.0
	car.in_steer = Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")
	car.in_pitch = Input.get_action_strength("pitch_up") - Input.get_action_strength("pitch_down")
	car.in_roll = Input.get_action_strength("air_roll_right") - Input.get_action_strength("air_roll_left")
	# Free air roll: only while the button is held AND the stick is moved
	# (past the movement dead spot, already applied to the actions). Stick
	# left/right rolls instead of yawing; up/down still pitches.
	var stick := Vector2(car.in_steer, Input.get_action_strength("accelerate") - Input.get_action_strength("brake"))
	if Input.is_action_pressed("air_roll_hold") and car.wheels_on == 0 and stick.length() > 0.05:
		car.in_roll = clampf(car.in_roll + car.in_steer, -1.0, 1.0)
		car.in_steer = 0.0
	# Flip direction for the second jump: the stick, if pushed past the flip
	# dead spot (x = right, y = forward). Zero = plain double jump.
	car.in_flip = stick if stick.length() >= Profile.flip_deadzone else Vector2.ZERO
	car.in_steer = scaled_steer(car.in_steer, Profile.steer_sensitivity)
	car.in_boost = Input.is_action_pressed("boost")
	car.in_drift = Input.is_action_pressed("drift")
	if Input.is_action_just_pressed("jump"):
		car.jump_queued = true
	if Input.is_action_just_pressed("reset"):
		car.reset_requested = true
