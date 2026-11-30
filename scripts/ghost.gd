class_name Ghost
extends Node3D
## Time Trial ghost: records the player's lap (30 samples a second of
## position + rotation, plus sector split times) and replays the best lap
## as a see-through copy of the car. The best lap per track is saved in
## user://ghost_<track>.dat. Purely visual: the ghost car has no collision.

const RATE := 30.0               ## samples per second
const STRIDE := 8                ## t, px, py, pz, qx, qy, qz, qw
const FADE := 0.6                ## ghost transparency

## Recording of the lap in progress.
var _rec := PackedFloat32Array()
var _rec_splits: Array = []
var _next_sample := 0.0

## Loaded best lap.
var best := {}                    ## {time, model, samples, splits}
var _car: Car
var _cursor := 0


static func path_for(track: int) -> String:
	return "user://ghost_%d.dat" % track


## Loads the saved best lap for a track (empty if none).
func load_best(track: int) -> void:
	best = {}
	var f := FileAccess.open(path_for(track), FileAccess.READ)
	if f == null:
		return
	var d = f.get_var()
	if d is Dictionary and d.has("samples") and d.has("time"):
		best = d


func has_best() -> bool:
	return not best.is_empty()


func best_split(sector: int) -> float:
	var s: Array = best.get("splits", [])
	return float(s[sector - 1]) if sector - 1 < s.size() and sector >= 1 else -1.0


# ---------------------------------------------------------------- recording --

func start_lap() -> void:
	_rec = PackedFloat32Array()
	_rec_splits = []
	_next_sample = 0.0


## Called every physics tick with the time into the lap.
func record(t: float, xf: Transform3D) -> void:
	if t < _next_sample:
		return
	_next_sample = t + 1.0 / RATE
	var q := xf.basis.orthonormalized().get_rotation_quaternion()
	_rec.append_array(PackedFloat32Array([t, xf.origin.x, xf.origin.y, xf.origin.z, q.x, q.y, q.z, q.w]))


func record_split(t: float) -> void:
	_rec_splits.append(t)


## Finishes the lap; saves it as the new best if it beats the old one.
## Returns true if it was a new best.
func finish_lap(lap_time: float, track: int, model: int) -> bool:
	if _rec.size() < STRIDE * 10:
		return false
	if has_best() and lap_time >= float(best["time"]):
		return false
	best = {"time": lap_time, "model": model, "samples": _rec, "splits": _rec_splits.duplicate()}
	var f := FileAccess.open(path_for(track), FileAccess.WRITE)
	if f != null:
		f.store_var(best)
	return true


# ----------------------------------------------------------------- playback --

## Builds the see-through car for the loaded best lap.
func spawn_car() -> void:
	clear_car()
	if not has_best():
		return
	_car = Car.new()
	_car.model_index = int(best.get("model", 0))
	_car.is_human = true                       # no name tag
	_car.body_color = Color(0.4, 0.85, 1.0)
	_car.name = "Ghost"
	add_child(_car)
	_car.make_display()
	for n in _car.find_children("*", "GeometryInstance3D", true, false):
		(n as GeometryInstance3D).transparency = FADE
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for l in _car.find_children("*", "Light3D", true, false):
		(l as Light3D).visible = false
	_car.visible = false
	_cursor = 0


func clear_car() -> void:
	if _car != null:
		_car.queue_free()
		_car = null


## Places the ghost at time t into its lap (hidden before / after it).
func play(t: float) -> void:
	if _car == null:
		return
	var s: PackedFloat32Array = best["samples"]
	var n := s.size() / STRIDE
	if t < 0.0 or n < 2 or t > s[(n - 1) * STRIDE]:
		_car.visible = false
		return
	if t < s[_cursor * STRIDE]:
		_cursor = 0
	while _cursor < n - 2 and s[(_cursor + 1) * STRIDE] <= t:
		_cursor += 1
	var a := _cursor * STRIDE
	var b := a + STRIDE
	var k := clampf((t - s[a]) / maxf(s[b] - s[a], 1e-4), 0.0, 1.0)
	var pa := Vector3(s[a + 1], s[a + 2], s[a + 3])
	var pb := Vector3(s[b + 1], s[b + 2], s[b + 3])
	var qa := Quaternion(s[a + 4], s[a + 5], s[a + 6], s[a + 7])
	var qb := Quaternion(s[b + 4], s[b + 5], s[b + 6], s[b + 7])
	_car.global_transform = Transform3D(Basis(qa.slerp(qb, k)), pa.lerp(pb, k))
	_car.visible = true


func restart_playback() -> void:
	_cursor = 0
