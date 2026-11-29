extends Node3D
## Race Air entry point and race manager.
## Owns match flow (menu -> countdown -> racing -> results), car progress,
## placings, respawns and the light AI catch-up. UI only reads from here.
##
## Command-line test modes (after `--`):
##   --autotest   all-AI race, prints results and quits (headless friendly)
##   --mechtest   scripted check of jump / double jump / air roll / boost
##   --shot=PATH  saves a screenshot a few seconds into the race, then quits

enum State { MENU, COUNTDOWN, RACING, DONE }

const CAR_COLORS := [Color(0.1, 0.85, 1.0), Color(1.0, 0.3, 0.75), Color(1.0, 0.7, 0.1), Color(0.45, 1.0, 0.35)]
const AI_NAMES := ["VOLT", "NOVA", "RIFT", "BLAZE"]
const FINISH_GRACE := 25.0  ## seconds the race keeps going for AIs after you finish

var track: Track
var camera: ChaseCamera
var hud: Hud
var cars: Array[Car] = []
var human: Car = null
var state := State.MENU
var num_players := 4
var laps := 3
var race_time := 0.0
var countdown := 0.0
var done_timer := 0.0
var _last_count_shown := -1
var _human_lap := 0

var _autotest := false
var _mechtest := false
var _shot_path := ""
var _shot_time := 9.0
var _test_time := 0.0


func _ready() -> void:
	InputSetup.setup()
	_build_environment()
	track = Track.new()
	add_child(track)
	track.build()
	camera = ChaseCamera.new()
	add_child(camera)
	camera.make_current()
	hud = Hud.new()
	add_child(hud)
	hud.start_requested.connect(_on_start_requested)
	hud.restart_requested.connect(func(): start_match(num_players, laps))
	hud.menu_requested.connect(_to_menu)

	for arg in OS.get_cmdline_user_args():
		if arg == "--autotest":
			_autotest = true
		elif arg == "--mechtest":
			_mechtest = true
		elif arg.begins_with("--shot="):
			_shot_path = arg.substr(7)
		elif arg.begins_with("--shot-time="):
			_shot_time = float(arg.substr(12))
	if _autotest:
		print("[autotest] track samples=%d length=%.0fm gap=%d..%d" % [track.count, track.count * Track.SPACING, track.gap_start, track.gap_end])
		start_match(4, 3, true)
	elif _mechtest:
		start_match(3, 1)
		countdown = 0.01
	elif _shot_path != "" and not "--menu" in OS.get_cmdline_user_args():
		var shot_laps := 3
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--laps="):
				shot_laps = int(arg.substr(7))
		start_match(4, shot_laps)
		human.controller = AIController.new(track, 0.0, 1.0)


func _on_start_requested(p: int, l: int) -> void:
	start_match(p, l)


func _to_menu() -> void:
	_clear_cars()
	state = State.MENU
	camera.target = null
	hud.show_menu()


func _clear_cars() -> void:
	for c in cars:
		c.queue_free()
	cars.clear()
	human = null


# ------------------------------------------------------------------- setup --

func start_match(p: int, l: int, all_ai := false) -> void:
	_clear_cars()
	num_players = clampi(p, 3, 4)
	laps = l
	race_time = 0.0
	done_timer = 0.0
	_human_lap = 0
	_last_count_shown = -1
	var lane_offsets := [-4.5, 4.5, -4.5, 4.5]
	for k in num_players:
		var car := Car.new()
		var is_player := (k == num_players - 1) and not all_ai
		car.is_human = is_player
		car.body_color = CAR_COLORS[k % CAR_COLORS.size()]
		car.display_name = "YOU" if is_player else (AI_NAMES[k] if k < AI_NAMES.size() else "AI %d" % k)
		var row := k / 2
		var start_idx := track.wrapi_idx(-6 - row * 5)
		car.transform = track.spawn_transform(start_idx, lane_offsets[k], 0.9)
		car.track_index = start_idx
		car.safe_index = start_idx
		car.progress = start_idx - track.count
		if is_player:
			car.controller = PlayerController.new()
			human = car
		else:
			var skill: float = [1.0, 0.97, 0.94][k % 3]
			car.controller = AIController.new(track, lane_offsets[k] * 0.5, skill)
		car.name = "Car_%d" % k
		add_child(car)
		cars.append(car)
		car.locked = true
	camera.target = human if human != null else cars[0]
	camera.snap()
	state = State.COUNTDOWN
	countdown = 3.6
	hud.show_race()
	get_tree().paused = false


# --------------------------------------------------------------------- loop --

func _physics_process(dt: float) -> void:
	if _autotest or _mechtest or _shot_path != "":
		_run_tests(dt)
	if state == State.MENU:
		return
	for car in cars:
		_update_progress(car)
	_update_places()

	match state:
		State.COUNTDOWN:
			countdown -= dt
			var n := int(ceil(countdown - 0.6))
			if n != _last_count_shown and n >= 1 and n <= 3:
				_last_count_shown = n
				hud.set_center(str(n))
			if countdown <= 0.6:
				state = State.RACING
				for c in cars:
					c.locked = false
				hud.set_center("GO!", Hud.CYAN)
		State.RACING, State.DONE:
			race_time += dt
			if race_time > 1.0 and state == State.RACING:
				hud.set_center("")
			_check_finishes()
			_apply_catch_up()

	if human != null and state != State.MENU:
		var lap := int(floor(human.progress / track.count)) + 1
		if lap != _human_lap and state == State.RACING and lap >= 2 and lap <= laps:
			hud.flash("FINAL LAP" if lap == laps else "LAP %d" % lap)
		_human_lap = lap
		var wrong := human.linear_velocity.length() > 5.0 and human.linear_velocity.dot(track.fwd(human.track_index)) < -3.0 and human.grounded
		hud.update_race(human, _sorted_cars(), cars.size(), lap, laps, race_time, wrong)




func _update_progress(car: Car) -> void:
	var n := track.count
	var idx := track.nearest_index(car.global_position, car.track_index)
	var d := idx - car.track_index
	if d > n / 2:
		d -= n
	elif d < -n / 2:
		d += n
	car.track_index = idx
	car.progress += d
	if car.wheels_on >= 3 and car.global_transform.basis.y.dot(Vector3.UP) > 0.6 and not track.is_gap(idx):
		car.safe_index = idx

	var out_of_bounds := car.global_position.y < -14.0
	var ai_stuck: bool = car.controller is AIController and car.controller.needs_respawn
	if out_of_bounds or ai_stuck or car.reset_requested:
		car.reset_requested = false
		if car.controller is AIController:
			car.controller.needs_respawn = false
		if state == State.RACING or state == State.DONE:
			respawn_car(car)


func respawn_car(car: Car) -> void:
	var i := car.safe_index
	if track.distance_to_gap(i) < 90.0 or track.is_gap(i):
		i = track.wrapi_idx(track.gap_start - 60)  # give a run-up for the jump
	else:
		i = track.wrapi_idx(i - 6)
	var d := i - car.track_index
	var n := track.count
	if d > n / 2:
		d -= n
	elif d < -n / 2:
		d += n
	car.track_index = i
	car.progress += d
	car.respawn(track.spawn_transform(i, 0.0, 1.0), track.fwd(i) * 24.0)
	if car == human:
		hud.flash("RESPAWN", 1.0)


func _sorted_cars() -> Array:
	var arr := cars.duplicate()
	arr.sort_custom(func(a: Car, b: Car) -> bool:
		if a.finished and b.finished:
			return a.finish_time < b.finish_time
		if a.finished != b.finished:
			return a.finished
		return a.progress > b.progress)
	return arr


func _update_places() -> void:
	var arr := _sorted_cars()
	for i in arr.size():
		arr[i].place = i + 1


func _check_finishes() -> void:
	var goal := float(laps * track.count)
	var all_done := true
	for c in cars:
		if not c.finished and c.progress >= goal:
			c.finished = true
			c.finish_time = race_time
			if c == human:
				_on_human_finished()
		if not c.finished:
			all_done = false
	if state == State.DONE:
		done_timer += get_physics_process_delta_time()
		hud.show_results(_sorted_cars(), human, all_done or done_timer > FINISH_GRACE)
		if all_done or done_timer > FINISH_GRACE:
			_freeze_unfinished()
	elif _autotest and all_done:
		state = State.DONE


func _on_human_finished() -> void:
	state = State.DONE
	done_timer = 0.0
	hud.paused_allowed = false
	hud.set_center("FINISH!", Hud.PINK)
	# Autopilot your car through the cool-down.
	human.controller = AIController.new(track, 0.0, 0.85)


func _freeze_unfinished() -> void:
	for c in cars:
		if not c.finished:
			c.locked = true


## Light catch-up so the pack stays together (never faster than skill allows).
func _apply_catch_up() -> void:
	if human == null:
		return
	for c in cars:
		if c.controller is AIController and c != human:
			var gap_m := (c.progress - human.progress) * Track.SPACING
			c.controller.pace_mult = clampf(1.0 - gap_m / 1500.0, 0.88, 1.06)


# ------------------------------------------------------------- environment --

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.02, 0.01, 0.08)
	sm.sky_horizon_color = Color(0.16, 0.04, 0.24)
	sm.ground_horizon_color = Color(0.1, 0.02, 0.16)
	sm.ground_bottom_color = Color(0.01, 0.0, 0.03)
	sm.sun_angle_max = 10.0
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.4, 0.6)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_light_color = Color(0.1, 0.03, 0.16)
	env.fog_density = 0.0008
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.light_color = Color(0.75, 0.8, 1.0)
	sun.light_energy = 0.9
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 160.0
	add_child(sun)

	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(4000, 4000)
	var fm := ShaderMaterial.new()
	fm.shader = load("res://shaders/grid_floor.gdshader")
	pm.material = fm
	floor_mi.mesh = pm
	floor_mi.position = Vector3(85, -40, -50)
	add_child(floor_mi)

	# Distant towers for scale and speed reference (original greybox shapes).
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var tower_mat := StandardMaterial3D.new()
	tower_mat.albedo_color = Color(0.05, 0.05, 0.1)
	var cap_mats := [CAR_COLORS[0], CAR_COLORS[1], CAR_COLORS[2]]
	for i in 70:
		var ang := rng.randf() * TAU
		var r := rng.randf_range(330.0, 900.0)
		var h := rng.randf_range(40.0, 260.0)
		var w := rng.randf_range(14.0, 40.0)
		var t := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(w, h, w)
		bm.material = tower_mat
		t.mesh = bm
		t.position = Vector3(85 + cos(ang) * r, -40 + h * 0.5, -50 + sin(ang) * r)
		t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(t)
		var cap := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(w + 0.5, 1.5, w + 0.5)
		var em := StandardMaterial3D.new()
		var col: Color = cap_mats[i % 3]
		em.albedo_color = col
		em.emission_enabled = true
		em.emission = col
		em.emission_energy_multiplier = 2.5
		cm.material = em
		cap.mesh = cm
		cap.position = t.position + Vector3(0, h * 0.5, 0)
		cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(cap)


# ------------------------------------------------------------------- tests --

var _mech := {}
var _log_t := 0.0

func _run_tests(dt: float) -> void:
	_test_time += dt
	if _autotest:
		_log_t += dt
		if _log_t >= 10.0:
			_log_t = 0.0
			var parts := []
			for c in _sorted_cars():
				parts.append("%s lap%.2f v=%d resp=%d" % [c.display_name, c.progress / track.count, int(c.speed_kmh()), c.respawns])
			print("[autotest] t=%.0f  %s" % [race_time, " | ".join(parts)])
		if state == State.DONE or _test_time > 300.0:
			print("[autotest] RESULT finished_all=%s" % str(state == State.DONE))
			for c in _sorted_cars():
				print("[autotest]   %d. %s time=%s respawns=%d jumps=%d double=%d" % [c.place, c.display_name, Hud.format_time(c.finish_time), c.respawns, c.jumps_done, c.double_jumps_done])
			get_tree().quit(0 if state == State.DONE else 1)
	elif _mechtest:
		_mech_step()
	elif _shot_path != "":
		if _test_time > _shot_time:
			var img := get_viewport().get_texture().get_image()
			img.save_png(_shot_path)
			print("[shot] saved ", _shot_path)
			get_tree().quit()


func _mech_step() -> void:
	var c := human
	var ctl = c.controller
	if ctl is PlayerController:
		c.controller = null  # drive inputs by script
	var t := _test_time
	c.in_throttle = 1.0 if t < 3.0 else 0.0
	c.in_steer = 0.0
	if not _mech.has("ground_y") and t > 1.5 and c.grounded:
		_mech["ground_y"] = c.global_position.y
		_mech["speed_before"] = c.linear_velocity.length()
	if t > 1.8 and not _mech.has("jumped"):
		_mech["jumped"] = true
		c.jump_queued = true
	if t > 2.15 and not _mech.has("dj"):
		_mech["dj"] = true
		_mech["vy_before_dj"] = c.linear_velocity.y
		c.jump_queued = true
	if t > 2.17 and not _mech.has("vy_after_dj"):
		_mech["vy_after_dj"] = c.linear_velocity.y
		_mech["air_jump_left"] = c.air_jump_available
	if t > 1.8 and t < 3.5:
		_mech["max_h"] = maxf(_mech.get("max_h", -100.0), c.global_position.y - _mech.get("ground_y", 0.0))
	# Air roll while airborne after the double jump.
	if t > 2.2 and t < 2.7:
		c.in_roll = 1.0
		var lav := c.global_transform.basis.orthonormalized().transposed() * c.angular_velocity
		_mech["roll_rate"] = minf(_mech.get("roll_rate", 0.0), lav.z)
	else:
		c.in_roll = 0.0
	if t > 3.0 and t < 4.0:
		c.in_boost = true
		if not _mech.has("boost_start"):
			_mech["boost_start"] = c.boost
		_mech["boost_used"] = _mech["boost_start"] - c.boost
	else:
		c.in_boost = false
	if t > 6.0:
		var ok_jump: bool = _mech.get("max_h", 0.0) > 1.5
		var ok_dj: bool = _mech.get("vy_after_dj", 0.0) > _mech.get("vy_before_dj", 0.0) + 5.0 and c.double_jumps_done == 1
		var ok_roll: bool = _mech.get("roll_rate", 0.0) < -3.0
		var ok_boost: bool = _mech.get("boost_used", 0.0) > 5.0
		print("[mechtest] ", _mech)
		print("[mechtest] jump=%s double_jump=%s air_roll=%s boost=%s" % [ok_jump, ok_dj, ok_roll, ok_boost])
		get_tree().quit(0 if (ok_jump and ok_dj and ok_roll and ok_boost) else 1)
