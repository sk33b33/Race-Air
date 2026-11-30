class_name Haptics
extends RefCounted
## Vibration feedback for the player's car: phone vibration on Android /
## iOS and rumble on gamepads. Strength 0..1 is scaled by the player's
## setting (Profile.vibration, 0 = off). Called by the race manager.

## Short pulse: ms of vibration at strength 0..1.
static func pulse(ms: int, strength: float) -> void:
	var s := clampf(strength * Profile.vibration, 0.0, 1.0)
	if s <= 0.01:
		return
	if OS.has_feature("mobile"):
		Input.vibrate_handheld(ms, s)
	for pad in Input.get_connected_joypads():
		Input.start_joy_vibration(pad, s * 0.6, s, ms / 1000.0)


static func landing(air_time: float) -> void:
	pulse(int(clampf(40.0 + air_time * 60.0, 40.0, 160.0)), clampf(0.3 + air_time * 0.35, 0.3, 1.0))


static func jump(is_double: bool) -> void:
	pulse(25, 0.35 if is_double else 0.2)


static func boost_start() -> void:
	pulse(60, 0.45)


static func boost_pad() -> void:
	pulse(45, 0.5)


static func impact(strength: float) -> void:
	pulse(int(clampf(50.0 + strength * 80.0, 50.0, 140.0)), clampf(strength, 0.3, 1.0))


static func ui_tick() -> void:
	pulse(12, 0.15)
