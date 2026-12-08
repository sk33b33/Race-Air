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

## Hazard tour after the controls: only the hazards this circuit has. They
## complete in whatever order the player reaches them, and the panel shows
## the nearest one ahead.
const PASS_WINDOW := 40            ## samples after a hazard that count as having passed it

var step := 0
var done := false
var track: Track
var _tour: Array = []              ## remaining hazards: {id, title, goal, at}
var _tour_total := 0
var _hold := 0.0          ## seconds the current step's action has been held
var _steered := 0         ## bit 1 = left seen, bit 2 = right seen
var _jumps0 := 0
var _doubles0 := 0
var _flips0 := 0
var _car_index := 0


func start(car: Car) -> void:
	step = 0
	done = false
	_begin(car)


## Builds the hazard tour for this circuit (call once, before the first update).
func setup(t: Track) -> void:
	track = t
	_tour.clear()
	if not t.orb_spots.is_empty():
		_tour.append({"id": "orb", "title": "ELECTRIC ORB", "goal": "Steer round the orbs: one touch stuns you for 2 s", "at": int(t.orb_spots[0].x)})
	if not t.fork_ranges.is_empty():
		var f := t.fork_ranges[0]
		_tour.append({"id": "fork", "title": "FORK", "goal": "The road splits: boost pads on the left, an orb on the right", "at": f.x + t.fork_length()})
	if not t.space_gaps.is_empty():
		_tour.append({"id": "space", "title": "SPACE JUMP", "goal": "Jump the gap, then air roll in low gravity for boost", "at": t.space_gaps[0].y})
	if not t.magnet_indices.is_empty():
		_tour.append({"id": "magnet", "title": "MAGNETIC TRAP", "goal": "Glowing tiles lift you to the glass ceiling: steering is reversed until you drop", "at": t.magnet_indices[0] + 20})
	if not t.wormhole_indices.is_empty():
		_tour.append({"id": "wormhole", "title": "WORMHOLE", "goal": "Drive through the ring to warp ahead, speed kept", "at": t.wormhole_indices[0] + Track.WORMHOLE_SKIP - 1})
	_tour_total = _tour.size()


func total_steps() -> int:
	return STEPS.size() + _tour_total


func in_tour() -> bool:
	return not done and step >= STEPS.size()


## Id of the step being taught (the nearest hazard ahead during the tour).
func current_id() -> String:
	if done:
		return ""
	if step < STEPS.size():
		return STEPS[step]["id"]
	var h := _nearest()
	return h["id"] if not h.is_empty() else ""


func _nearest() -> Dictionary:
	var best := {}
	var bd := 1 << 30
	for h in _tour:
		var d := posmod(h["at"] - _car_index, track.count)
		if d < bd:
			bd = d
			best = h
	return best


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
	_car_index = car.track_index
	if step >= STEPS.size():
		return _update_tour(car)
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
		if step >= total_steps():
			done = true
		else:
			_begin(car)
		return true
	return false


## Completes every hazard the car has just driven past (or was caught by).
func _update_tour(car: Car) -> bool:
	var finished := false
	for h in _tour.duplicate():
		var passed := posmod(car.track_index - int(h["at"]), track.count)
		var hit: bool = passed >= 1 and passed <= PASS_WINDOW
		if h["id"] == "magnet" and car.magnet_time > 0.0:
			hit = true
		if hit:
			_tour.erase(h)
			step += 1
			finished = true
	if step >= total_steps():
		done = true
	return finished


## Instruction text for the HUD, using the current bindings.
func text() -> String:
	if done:
		return "TUTORIAL COMPLETE\nYou're ready to race!"
	if step >= STEPS.size():
		var h := _nearest()
		if h.is_empty():
			return ""
		var dist := posmod(int(h["at"]) - _car_index, track.count) * Track.SPACING
		return "STEP %d / %d  ·  %s  ·  %d m ahead\n%s\n%s" % [step + 1, total_steps(), h["title"], int(dist), h["goal"], _how(h["id"])]
	var s: Dictionary = STEPS[step]
	return "STEP %d / %d  ·  %s\n%s\n%s" % [step + 1, total_steps(), s["title"], s["goal"], _how(s["id"])]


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
		"orb":
			return "Move over early: KEY %s / %s  ·  PAD left stick  ·  TOUCH stick" % [k.call("steer_left"), k.call("steer_right")]
		"fork":
			return "Pick a branch early and stay on it: both rejoin"
		"space":
			return "Air roll a full turn: KEY %s / %s  ·  PAD %s / %s" % [k.call("air_roll_left"), k.call("air_roll_right"), p.call("air_roll_left"), p.call("air_roll_right")]
		"magnet":
			return "Controls are mirrored while you are held; you drop at the end"
		"wormhole":
			return "Aim for the glowing ring and keep your speed"
	return ""
