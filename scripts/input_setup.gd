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
