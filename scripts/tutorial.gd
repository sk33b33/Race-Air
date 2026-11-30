class_name Tutorial
extends RefCounted
## First-play tutorial: a list of steps, each with an instruction (built
## from the player's current key / pad / touch bindings) and a check on the
## car's state. The race manager calls update() every physics tick; the HUD
## shows text(). Reads car state only.

const STEPS := [
	{"id": "drive", "title": "DRIVE", "goal": "Reach 120 km/h"},
	{"id": "steer", "title": "STEER", "goal": "Steer left, then right"},
	{"id": "boost", "title": "BOOST", "goal": "Boost for a second"},
	{"id": "jump", "title": "JUMP", "goal": "Jump"},
	{"id": "double", "title": "DOUBLE JUMP", "goal": "Jump, then jump again in the air"},
	{"id": "flip", "title": "FLIP", "goal": "Jump, then jump again with the stick pushed forward"},
	{"id": "roll", "title": "AIR ROLL", "goal": "Jump and roll the car in the air"},
]

var step := 0
var done := false
var _hold := 0.0          ## seconds the current step's action has been held
var _steered := 0         ## bit 1 = left seen, bit 2 = right seen
var _jumps0 := 0
var _doubles0 := 0
var _flips0 := 0


func start(car: Car) -> void:
	step = 0
	done = false
	_begin(car)


func _begin(car: Car) -> void:
	_hold = 0.0
	_steered = 0
	_jumps0 = car.jumps_done
	_doubles0 = car.double_jumps_done
	_flips0 = car.flips_done


## Returns true on the tick a step is completed.
func update(car: Car, dt: float) -> bool:
	if done:
		return false
	var ok := false
	match STEPS[step]["id"]:
		"drive":
			ok = car.speed_kmh() >= 120.0
		"steer":
			if car.in_steer < -0.5:
				_steered |= 1
			if car.in_steer > 0.5 and _steered & 1:
				_steered |= 2
			ok = _steered == 3
		"boost":
			if car.boosting:
				_hold += dt
			ok = _hold >= 1.0
		"jump":
			ok = car.jumps_done > _jumps0
		"double":
			ok = car.double_jumps_done > _doubles0 or car.flips_done > _flips0
		"flip":
			ok = car.flips_done > _flips0
		"roll":
			if car.wheels_on == 0 and absf(car.in_roll) > 0.5:
				_hold += dt
			ok = _hold >= 0.35
	if ok:
		step += 1
		if step >= STEPS.size():
			done = true
		else:
			_begin(car)
		return true
	return false


## Instruction text for the HUD, using the current bindings.
func text() -> String:
	if done:
		return "TUTORIAL COMPLETE\nYou're ready to race!"
	var s: Dictionary = STEPS[step]
	return "STEP %d / %d  ·  %s\n%s\n%s" % [step + 1, STEPS.size(), s["title"], s["goal"], _how(s["id"])]


static func _how(id: String) -> String:
	var k := func(a: String): return InputSetup.keys_text(a)
	var p := func(a: String): return InputSetup.keys_text(a, true)
	match id:
		"drive":
			return "KEY %s  ·  PAD %s  ·  TOUCH stick up" % [k.call("accelerate"), p.call("accelerate")]
		"steer":
			return "KEY %s / %s  ·  PAD left stick  ·  TOUCH stick" % [k.call("steer_left"), k.call("steer_right")]
		"boost":
			return "KEY %s  ·  PAD %s  ·  TOUCH A" % [k.call("boost"), p.call("boost")]
		"jump":
			return "KEY %s  ·  PAD %s  ·  TOUCH B" % [k.call("jump"), p.call("jump")]
		"double":
			return "Press JUMP twice: %s  ·  PAD %s  ·  TOUCH B, B" % [k.call("jump"), p.call("jump")]
		"flip":
			return "JUMP, then JUMP + forward (%s)  ·  back = back flip, sideways = side flip" % k.call("accelerate")
		"roll":
			return "In the air: KEY %s / %s  ·  PAD %s / %s  ·  TOUCH X (or add RL / RR)" % [k.call("air_roll_left"), k.call("air_roll_right"), p.call("air_roll_left"), p.call("air_roll_right")]
	return ""
