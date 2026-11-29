class_name CarAudio
extends Node3D
## Per-car sound: engine (pitch follows speed, swells with throttle/boost),
## boost roar, drift screech, wind, and one-shots for jumps, landings, boost
## bursts, boost-pad pickups, impacts and respawns. Reads car state only.
## The player's car is full-presence; AI cars are positional and quieter.

const LOOP_DIR := "res://assets/audio/loops/"

var car: Car
var _engine: AudioStreamPlayer3D
var _boost: AudioStreamPlayer3D
var _drift: AudioStreamPlayer3D
var _wind: AudioStreamPlayer3D
var _was_boosting := false
var _prev_vel := Vector3.ZERO
var _impact_cool := 0.0
var _land_time := 0.0
var _one_shot_db := 0.0
var _boost_off_time := 1.0   ## seconds since boost was last on (debounces the burst sound)


func _ready() -> void:
	_one_shot_db = 0.0 if car.is_human else -7.0
	_engine = _loop("engine", -6.0)
	_boost = _loop("boost", -80.0)
	_drift = _loop("drift", -80.0)
	_wind = _loop("wind", -80.0) if car.is_human else null
	car.jumped.connect(func(is_double: bool): _shot("double_jump" if is_double else "jump", -2.0))
	car.landed.connect(_on_landed)
	car.boost_collected.connect(func(): _shot("pickup", -3.0))
	car.respawned.connect(func(): _shot("respawn", -2.0))


func _exit_tree() -> void:
	for p in [_engine, _boost, _drift, _wind]:
		if p != null:
			p.stop()
			p.stream = null


func _loop(name: String, db: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	var stream: AudioStreamOggVorbis = load(LOOP_DIR + name + ".ogg").duplicate()
	stream.loop = true
	p.stream = stream
	p.bus = "SFX"
	p.volume_db = db
	if car.is_human:
		# The player's car sounds the same wherever the camera is.
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		p.panning_strength = 0.3
	else:
		p.unit_size = 10.0
		p.max_distance = 160.0
	add_child(p)
	p.play()
	return p


func _shot(name: String, db := 0.0, pitch := 1.0) -> void:
	if car.is_human:
		Sound.sfx(name, null, db + _one_shot_db, pitch)
	else:
		Sound.sfx(name, global_position, db + _one_shot_db, pitch)


func _on_landed(air_time: float) -> void:
	_land_time = 0.3
	_shot("land", clampf(-12.0 + air_time * 8.0, -12.0, 0.0), randf_range(0.9, 1.1))


func _process(delta: float) -> void:
	# Showroom display cars (frozen) are silent.
	if car.freeze:
		for p in [_engine, _boost, _drift, _wind]:
			if p != null:
				p.volume_db = -80.0
		return
	var v := car.linear_velocity
	var speed := v.length()
	var throttle := absf(car.in_throttle) if not car.locked else 0.0
	var k := 1.0 - exp(-8.0 * delta)
	# Engine: pitch with speed (plus a lift under throttle / in the air).
	var pitch := 0.6 + clampf(speed / 60.0, 0.0, 1.3) * 1.15 + throttle * 0.08 + (0.12 if car.wheels_on == 0 and throttle > 0.1 else 0.0)
	_engine.pitch_scale = lerpf(_engine.pitch_scale, pitch, k)
	var eng_db := -14.0 + throttle * 6.0 + clampf(speed / 60.0, 0.0, 1.0) * 4.0 + (3.0 if car.boosting else 0.0)
	_engine.volume_db = lerpf(_engine.volume_db, eng_db, k)
	# Boost roar.
	_boost.volume_db = lerpf(_boost.volume_db, -4.0 if car.boosting else -60.0, 1.0 - exp(-12.0 * delta))
	# Burst sound only for a real boost start (boost was off for a moment),
	# not every flicker of a tapped boost button.
	if car.boosting and not _was_boosting and _boost_off_time > 0.4:
		_shot("boost_start", -3.0)
	_boost_off_time = 0.0 if car.boosting else _boost_off_time + delta
	_was_boosting = car.boosting
	# Drift screech while sliding on the ground.
	var drifting := car.in_drift and car.grounded and speed > 10.0
	_drift.volume_db = lerpf(_drift.volume_db, -9.0 if drifting else -60.0, 1.0 - exp(-10.0 * delta))
	_drift.pitch_scale = 0.9 + clampf(speed / 50.0, 0.0, 0.4)
	# Wind: rises with speed, louder in the air (player only).
	if _wind != null:
		var wind_db := -36.0 + clampf(speed / 55.0, 0.0, 1.0) * 22.0 + (5.0 if car.wheels_on == 0 else 0.0)
		_wind.volume_db = lerpf(_wind.volume_db, wind_db, k)
		_wind.pitch_scale = 0.8 + clampf(speed / 60.0, 0.0, 0.6)
	# Impacts: a sudden velocity change while touching something (not a landing).
	_impact_cool = maxf(0.0, _impact_cool - delta)
	_land_time = maxf(0.0, _land_time - delta)
	var dv := (v - _prev_vel).length()
	if dv > 12.0 and _impact_cool <= 0.0 and _land_time <= 0.0 and car.get_contact_count() > 0:
		_impact_cool = 0.5
		_shot("impact", clampf(-14.0 + dv * 0.5, -14.0, 0.0), randf_range(0.85, 1.15))
	_prev_vel = v
