class_name InputSetup
extends RefCounted
## Registers the game's input actions at startup (keyboard + gamepad).
## Defined in code so the bindings live in one readable place.
## Gamepad layout follows the Xbox naming used by Godot.

const DEADZONE := 0.2

static func setup() -> void:
	_action("accelerate", [KEY_W, KEY_UP], [], [[JOY_AXIS_TRIGGER_RIGHT, 1.0]])
	_action("brake", [KEY_S, KEY_DOWN], [], [[JOY_AXIS_TRIGGER_LEFT, 1.0]])
	_action("steer_left", [KEY_A, KEY_LEFT], [], [[JOY_AXIS_LEFT_X, -1.0]])
	_action("steer_right", [KEY_D, KEY_RIGHT], [], [[JOY_AXIS_LEFT_X, 1.0]])
	# Air pitch: keyboard re-uses W/S (W = nose down), gamepad uses left stick Y.
	_action("pitch_down", [KEY_W, KEY_UP], [], [[JOY_AXIS_LEFT_Y, -1.0]])
	_action("pitch_up", [KEY_S, KEY_DOWN], [], [[JOY_AXIS_LEFT_Y, 1.0]])
	_action("air_roll_left", [KEY_Q], [JOY_BUTTON_LEFT_SHOULDER], [])
	_action("air_roll_right", [KEY_E], [JOY_BUTTON_RIGHT_SHOULDER], [])
	_action("jump", [KEY_SPACE], [JOY_BUTTON_A], [])
	_action("boost", [KEY_SHIFT], [JOY_BUTTON_B], [])
	_action("drift", [KEY_CTRL], [JOY_BUTTON_X], [])
	_action("reset", [KEY_R], [JOY_BUTTON_Y], [])
	_action("pause", [KEY_ESCAPE], [JOY_BUTTON_START], [])
	# Hold while steering in the air to air-roll instead of yaw (touch "X").
	_action("air_roll_hold", [KEY_ALT], [], [])
	# Hold to look behind (touch "Y"); right-stick click on a pad.
	_action("look_back", [KEY_C], [JOY_BUTTON_RIGHT_STICK], [])


static func _action(name: String, keys: Array, buttons: Array, axes: Array) -> void:
	if InputMap.has_action(name):
		InputMap.erase_action(name)
	InputMap.add_action(name, DEADZONE)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(name, ev)
	for b in buttons:
		var jb := InputEventJoypadButton.new()
		jb.button_index = b
		jb.device = -1
		InputMap.action_add_event(name, jb)
	for a in axes:
		var jm := InputEventJoypadMotion.new()
		jm.axis = a[0]
		jm.axis_value = a[1]
		jm.device = -1
		InputMap.action_add_event(name, jm)


# ---------------------------------------------------------------- rebinding --
# Players can rebind every gameplay action: two keyboard/mouse slots ("k0",
# "k1") and one gamepad slot ("p"). Changes are stored in
# Profile.key_bindings as plain dictionaries and re-applied at startup.

## Rebindable actions, in the order the editor lists them.
const REBINDABLE := [
	["accelerate", "DRIVE"],
	["brake", "BRAKE / REVERSE"],
	["steer_left", "STEER LEFT"],
	["steer_right", "STEER RIGHT"],
	["jump", "JUMP / DOUBLE JUMP"],
	["boost", "BOOST"],
	["drift", "DRIFT"],
	["pitch_down", "AIR: NOSE DOWN"],
	["pitch_up", "AIR: NOSE UP"],
	["air_roll_left", "AIR ROLL LEFT"],
	["air_roll_right", "AIR ROLL RIGHT"],
	["air_roll_hold", "AIR ROLL (HOLD + STEER)"],
	["look_back", "LOOK BACK"],
	["reset", "RESET CAR"],
	["pause", "PAUSE"],
]
const SLOTS := ["k0", "k1", "p"]

## Pairs that share inputs on purpose (drive keys also pitch in the air).
const SHARED_OK := [["accelerate", "pitch_down"], ["brake", "pitch_up"],
	["steer_left", "air_roll_left"], ["steer_right", "air_roll_right"]]

static var _defaults := {}   ## action -> {"k0", "k1", "p"} as dictionaries (or null)


## Gamepad stick dead spot for the driving actions (Profile.move_deadzone).
static func apply_deadzones() -> void:
	for a in ["accelerate", "brake", "steer_left", "steer_right", "pitch_up", "pitch_down"]:
		if InputMap.has_action(a):
			InputMap.action_set_deadzone(a, maxf(0.05, Profile.move_deadzone))


## Captures the defaults, then applies the player's saved bindings.
static func apply_saved() -> void:
	if _defaults.is_empty():
		for a in REBINDABLE:
			_defaults[a[0]] = _read(a[0])
	for action in Profile.key_bindings:
		if _defaults.has(action):
			_write(action, Profile.key_bindings[action])
	apply_deadzones()


## Current binding of one action as {"k0", "k1", "p"} (dictionaries or null).
static func bindings(action: String) -> Dictionary:
	return _read(action)


static func set_binding(action: String, slot: String, event: InputEvent) -> void:
	var b := _read(action)
	b[slot] = to_dict(event) if event != null else null
	if slot == "k1" and b["k0"] == null:   # keep the primary slot filled first
		b["k0"] = b["k1"]
		b["k1"] = null
	_write(action, b)
	Profile.key_bindings[action] = b
	Profile.save_profile()


static func reset_all() -> void:
	for action in _defaults:
		_write(action, _defaults[action])
	Profile.key_bindings = {}
	Profile.save_profile()


## Other actions using the same input as `action` (ignoring intended pairs).
static func conflicts(action: String) -> Array:
	var mine := _read(action).values().filter(func(d): return d != null)
	var out := []
	for a in REBINDABLE:
		var other: String = a[0]
		if other == action or _shared_ok(action, other):
			continue
		for d in _read(other).values():
			if d != null and d in mine:
				out.append(a[1])
				break
	return out


static func _shared_ok(a: String, b: String) -> bool:
	for p in SHARED_OK:
		if (p[0] == a and p[1] == b) or (p[0] == b and p[1] == a):
			return true
	return false


static func _read(action: String) -> Dictionary:
	var keys := []
	var pad = null
	for e in InputMap.action_get_events(action):
		if e is InputEventKey or e is InputEventMouseButton:
			keys.append(to_dict(e))
		elif pad == null and (e is InputEventJoypadButton or e is InputEventJoypadMotion):
			pad = to_dict(e)
	return {"k0": keys[0] if keys.size() > 0 else null, "k1": keys[1] if keys.size() > 1 else null, "p": pad}


static func _write(action: String, b: Dictionary) -> void:
	InputMap.action_erase_events(action)
	for slot in SLOTS:
		var d = b.get(slot)
		if d != null:
			var e := from_dict(d)
			if e != null:
				InputMap.action_add_event(action, e)


## Serialisable form of an input event.
static func to_dict(e: InputEvent):
	if e is InputEventKey:
		return {"t": "key", "c": int(e.physical_keycode if e.physical_keycode != 0 else e.keycode)}
	if e is InputEventMouseButton:
		return {"t": "mouse", "b": int(e.button_index)}
	if e is InputEventJoypadButton:
		return {"t": "btn", "b": int(e.button_index)}
	if e is InputEventJoypadMotion:
		return {"t": "axis", "a": int(e.axis), "v": 1.0 if e.axis_value > 0.0 else -1.0}
	return null


static func from_dict(d: Dictionary) -> InputEvent:
	match d.get("t", ""):
		"key":
			var k := InputEventKey.new()
			k.physical_keycode = int(d["c"])
			return k
		"mouse":
			var m := InputEventMouseButton.new()
			m.button_index = int(d["b"])
			return m
		"btn":
			var jb := InputEventJoypadButton.new()
			jb.button_index = int(d["b"])
			jb.device = -1
			return jb
		"axis":
			var jm := InputEventJoypadMotion.new()
			jm.axis = int(d["a"])
			jm.axis_value = float(d["v"])
			jm.device = -1
			return jm
	return null


const _PAD_BUTTONS := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "BACK", JOY_BUTTON_GUIDE: "GUIDE", JOY_BUTTON_START: "START",
	JOY_BUTTON_LEFT_STICK: "L-STICK CLICK", JOY_BUTTON_RIGHT_STICK: "R-STICK CLICK",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_DPAD_UP: "D-PAD ↑", JOY_BUTTON_DPAD_DOWN: "D-PAD ↓",
	JOY_BUTTON_DPAD_LEFT: "D-PAD ←", JOY_BUTTON_DPAD_RIGHT: "D-PAD →",
}
const _MOUSE := {MOUSE_BUTTON_LEFT: "MOUSE L", MOUSE_BUTTON_RIGHT: "MOUSE R",
	MOUSE_BUTTON_MIDDLE: "MOUSE MIDDLE", MOUSE_BUTTON_WHEEL_UP: "WHEEL UP",
	MOUSE_BUTTON_WHEEL_DOWN: "WHEEL DOWN", MOUSE_BUTTON_XBUTTON1: "MOUSE 4",
	MOUSE_BUTTON_XBUTTON2: "MOUSE 5"}


## Short readable name of a binding ("—" when empty).
static func describe(d) -> String:
	if d == null:
		return "—"
	match d.get("t", ""):
		"key":
			var code: int = d["c"]
			var shown := DisplayServer.keyboard_get_keycode_from_physical(code) if DisplayServer.get_name() != "headless" else code
			var s := OS.get_keycode_string(shown if shown != 0 else code)
			return s.to_upper() if s != "" else "KEY %d" % code
		"mouse":
			return _MOUSE.get(int(d["b"]), "MOUSE %d" % int(d["b"]))
		"btn":
			return _PAD_BUTTONS.get(int(d["b"]), "BUTTON %d" % int(d["b"]))
		"axis":
			var neg: bool = float(d["v"]) < 0.0
			match int(d["a"]):
				JOY_AXIS_LEFT_X: return "L-STICK ←" if neg else "L-STICK →"
				JOY_AXIS_LEFT_Y: return "L-STICK ↑" if neg else "L-STICK ↓"
				JOY_AXIS_RIGHT_X: return "R-STICK ←" if neg else "R-STICK →"
				JOY_AXIS_RIGHT_Y: return "R-STICK ↑" if neg else "R-STICK ↓"
				JOY_AXIS_TRIGGER_LEFT: return "LT"
				JOY_AXIS_TRIGGER_RIGHT: return "RT"
			return "AXIS %d" % int(d["a"])
	return "?"


## "W / UP" style text of an action's keyboard keys (or its gamepad input).
static func keys_text(action: String, pad := false) -> String:
	var b := _read(action)
	if pad:
		return describe(b["p"])
	var parts := []
	for s in ["k0", "k1"]:
		if b[s] != null:
			parts.append(describe(b[s]))
	return " / ".join(parts) if not parts.is_empty() else "—"


## Controls guide built from the current bindings.
static func guide_text() -> String:
	var k := func(a): return keys_text(a)
	var p := func(a): return keys_text(a, true)
	return ("KEYBOARD\n%s drive · %s brake\n%s steer left · %s steer right\n%s jump (again in air = double jump)\n%s boost · %s drift\n%s roll left · %s roll right\n%s nose down · %s nose up (in air)\n%s + steer air roll\n%s look back · %s reset · %s pause"
		% [k.call("accelerate"), k.call("brake"), k.call("steer_left"), k.call("steer_right"), k.call("jump"),
			k.call("boost"), k.call("drift"), k.call("air_roll_left"), k.call("air_roll_right"),
			k.call("pitch_down"), k.call("pitch_up"), k.call("air_roll_hold"),
			k.call("look_back"), k.call("reset"), k.call("pause")]) \
		+ ("\n\nGAMEPAD\n%s drive · %s brake\n%s steer left · %s steer right\n%s jump · %s boost · %s drift\n%s roll left · %s roll right\n%s look back · %s reset · %s pause"
		% [p.call("accelerate"), p.call("brake"), p.call("steer_left"), p.call("steer_right"),
			p.call("jump"), p.call("boost"), p.call("drift"), p.call("air_roll_left"), p.call("air_roll_right"),
			p.call("look_back"), p.call("reset"), p.call("pause")])
