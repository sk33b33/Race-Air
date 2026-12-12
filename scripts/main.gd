extends Node3D
## Race Air entry point and race manager.
## Owns match flow (menu -> countdown -> racing -> results), car progress,
## placings, respawns and the light AI catch-up. UI only reads from here.
##
## Command-line test modes (after `--`):
##   --autotest   all-AI race, prints results and quits (headless friendly)
##   --mechtest   scripted check of jump / double jump / air roll / boost
##   --shot=PATH  saves a screenshot a few seconds into the race, then quits
##   --low        start with LOW graphics quality

enum State { TITLE, GARAGE, INTRO, COUNTDOWN, RACING, DONE, REPLAY }

const AI_NAMES := ["VOLT", "NOVA", "RIFT", "BLAZE"]
const FINISH_GRACE := 25.0  ## seconds the race keeps going for AIs after you finish
const SPACE_GRAVITY := 0.45     ## gravity multiplier while airborne in a space-jump zone
const SPACE_ROLL_BOOST := 50.0  ## boost for a full air roll over a space gap

var track: Track
var world: WorldBuilder
var scenery: Scenery
var screen_fx: ScreenFx
var showroom: Showroom
var garage: GarageUI
var title: TitleScreen
var touch: TouchControls
var bindings: BindingEditor
var track_select: TrackSelect
var sound: Sound
var _recorded := false
var _spin_at_start := 0.0
var _tunnel_test := {}
var camera: ChaseCamera
var hud: Hud
var cars: Array[Car] = []
var human: Car = null
var state := State.TITLE
var num_players := 4
var laps := 3
var race_time := 0.0
var countdown := 0.0
var done_timer := 0.0
var _last_count_shown := -1
var _human_lap := 0
var match_mode := "race"   ## race / trial / champ
var ghost: Ghost
var _lap_times: Array = []
var _new_best := false
var _trial_test := false
var _trial_runs := 0
var tutorial: Tutorial
var replay := Replay.new()
var podium: Podium
var _podium_on := false
var _champ_awarded := false
var _champ_test := false
var toast: Toast
var _boosted_this_race := false
var _roll_accum := 0.0
var _demo_timers := {}      ## wrecked Car -> seconds until it respawns
var demos := 0              ## demolitions this race (tests print it)
var _demo_test := false
var _orb_test := false
var _space_test := false
var _magnet_test := false
var _worm_test := false
var _fork_test := false
const DEMO_RESPAWN := 1.0
const DEMO_REACH := 4.6     ## m between car centres that counts as a hit (bodies are 3.9 m long)
var _intro_t := 0.0
var _intro_skip := false
var _intro_from := Vector3.ZERO
var _intro_mid := Vector3.ZERO
var _intro_to := Vector3.ZERO
var replay_ui: ReplayUI
var photo: PhotoMode
var _replay_t := 0.0
var _tv_anchor := -1
var _replay_test := false
var _tutorial_end := -1.0
var _tutorial_test := false
var _tut_bot_t := 0.0
var _human_sector := 0
var _lap_start := 0.0

var _autotest := false
var _mechtest := false
var _shot_path := ""
var _shot_time := 9.0
var _shot_at := ""        ## "loop" | "cork" | "air": trigger by track position instead of time
var _capturing := false
var _stunt_t := -1.0
var _stunt_shots := 0
var _test_time := 0.0


func _ready() -> void:
	InputSetup.setup()
	Profile.load_profile()
	InputSetup.apply_saved()
	sound = Sound.new()
	add_child(sound)
	if "--low" in OS.get_cmdline_user_args():
		Graphics.set_preset("low")
	world = WorldBuilder.new()
	add_child(world)
	world.build()
	camera = ChaseCamera.new()
	add_child(camera)
	camera.make_current()
	_build_track(_wanted_layout())
	ghost = Ghost.new()
	add_child(ghost)
	hud = Hud.new()
	add_child(hud)
	hud.restart_requested.connect(_on_restart)
	hud.menu_requested.connect(_to_garage)
	screen_fx = ScreenFx.new()
	screen_fx.camera = camera
	add_child(screen_fx)
	showroom = Showroom.new()
	add_child(showroom)
	garage = GarageUI.new()
	add_child(garage)
	garage.race_requested.connect(_on_race_requested)
	garage.nudge.connect(func(d: int): showroom.nudge(d))
	garage.paint_picked.connect(_on_paint_picked)
	garage.style_picked.connect(func(kind: String, i: int):
		CarStyle.set_choice(showroom.selected, kind, i)
		showroom.apply_style(showroom.selected)
		garage.show_car(showroom.selected))
	garage.graphics_changed.connect(_on_graphics_changed)
	garage.track_previewed.connect(func(i: int): world.set_theme(i))
	garage.effects_changed.connect(func(on: bool): camera.reduced_effects = not on)
	showroom.selected_changed.connect(_on_showroom_selected)
	touch = TouchControls.new()
	add_child(touch)
	garage.customize_controls.connect(func(): touch.start_edit())
	bindings = BindingEditor.new()
	add_child(bindings)
	garage.customize_keys.connect(func(): bindings.open())
	garage.tutorial_requested.connect(_on_tutorial_requested)
	track_select = TrackSelect.new()
	add_child(track_select)
	track_select.chosen.connect(_on_track_chosen)
	track_select.back.connect(func():
		track_select.close()
		garage.show_garage(showroom.selected))
	replay_ui = ReplayUI.new()
	add_child(replay_ui)
	replay_ui.exit_requested.connect(_exit_replay)
	replay_ui.photo_requested.connect(func():
		replay_ui.playing = false
		replay_ui.visible = false
		photo.open(replay.cars[replay_ui.focus]))
	replay_ui.seek.connect(func(t: float): _replay_t = t)
	photo = PhotoMode.new()
	add_child(photo)
	toast = Toast.new()
	add_child(toast)
	Achievements.on_unlocked = func(a: Dictionary):
		toast.achievement(a)
		garage.refresh()
	photo.closed.connect(func():
		if state == State.REPLAY:
			replay_ui.visible = true
		else:
			hud.set_photo(false, get_tree().paused))
	hud.replay_requested.connect(_start_replay)
	hud.photo_requested.connect(func():
		if human != null:
			hud.set_photo(true, true)
			photo.open(human))
	bindings.closed.connect(func(): garage.refresh())
	title = TitleScreen.new()
	add_child(title)
	Graphics.apply.call_deferred(get_tree())   # after every gfx node exists
	title.entered.connect(func():
		Sound.ui("enter", -2.0)
		_to_garage())
	showroom.selected_changed.connect(func(_i: int):
		if state == State.GARAGE:
			Sound.ui("tick", -8.0))
	showroom.locked.connect(func(_i: int):
		if state == State.GARAGE:
			Sound.ui("lock", -4.0))
	var testing := false
	for arg in OS.get_cmdline_user_args():
		if arg in ["--autotest", "--mechtest", "--trialtest", "--tutorialtest"] or arg.begins_with("--shot="):
			testing = true
	if testing and not "--menu" in OS.get_cmdline_user_args():
		title.visible = false
	elif not testing:
		sound.music("menu")
	if not testing:
		add_child(IntroSplash.new())   # credits fade in/out over the title screen

	for arg in OS.get_cmdline_user_args():
		if arg == "--autotest":
			_autotest = true
		elif arg == "--mechtest":
			_mechtest = true
		elif arg == "--trialtest":
			_trial_test = true
		elif arg == "--tutorialtest":
			_tutorial_test = true
		elif arg == "--traptest":
			_trap_test = true
			_autotest = true
		elif arg == "--demotest":
			_demo_test = true
			_autotest = true
		elif arg == "--orbtest":
			_orb_test = true
			_autotest = true
		elif arg == "--forktest":
			_fork_test = true
			_autotest = true
		elif arg == "--wormtest":
			_worm_test = true
			_autotest = true
		elif arg == "--magnettest":
			_magnet_test = true
			_autotest = true
		elif arg == "--spacetest":
			_space_test = true
			_autotest = true
		elif arg == "--champtest":
			_champ_test = true
			_autotest = true
		elif arg == "--replaytest":
			_replay_test = true
			_autotest = true
		elif arg.begins_with("--shot="):
			_shot_path = arg.substr(7)
		elif arg.begins_with("--shot-time="):
			_shot_time = float(arg.substr(12))
		elif arg.begins_with("--shot-at="):
			_shot_at = arg.substr(10)
		elif arg == "--touch":
			Profile.touch_mode = "on"   # force on-screen controls (screenshots on desktop)
		elif arg == "--arrows":
			Profile.steer_style = "arrows"
		elif arg.begins_with("--camstyle="):
			Profile.cam_style = clampi(int(arg.substr(11)), 0, 2)   # screenshots: chase view style
	if _shot_path != "":
		# Screenshot runs on a software renderer: render fewer frames by letting
		# physics catch up in bigger chunks (does not change the simulation).
		Engine.max_physics_steps_per_frame = 120
	var args := OS.get_cmdline_user_args()
	if "--tunneltest" in args:
		_tunnel_test_setup()
		return
	if "--carouseltest" in args:
		_carousel_test()
		return
	if "--upgradetest" in args:
		_upgrade_test()
		return
	if "--garage" in args:
		title.visible = false
		_to_garage()
		for arg in args:
			if arg.begins_with("--garage-tab="):
				garage._select_tab(int(arg.substr(13)))
			elif arg.begins_with("--spin="):
				_spin_at_start = float(arg.substr(7))
		if "--trackselect" in args:
			garage.visible = false
			track_select.open()
		if "--toast" in args:
			toast.achievement(Achievements.entry("air_roll_pro"))
		if "--touchedit" in args:
			touch.start_edit()
			touch._selected = "b"        # show the ✕ on one control
		if "--sidemenu" in args:
			garage.toggle_menu()
			if "--keys" in args:
				bindings.open()
				bindings._start_capture("boost", "k1")
			for arg in args:
				if arg.begins_with("--menu-page="):
					garage._open_menu_page(arg.substr(12).to_upper())
				elif arg == "--menu-dragtest":
					await get_tree().create_timer(0.8).timeout
					var sc: ScrollContainer = garage._menu_scroll
					var p0 := Vector2(220, 700)
					var mm := InputEventMouseMotion.new()
					mm.position = p0
					Input.parse_input_event(mm)
					await get_tree().process_frame
					var md := InputEventMouseButton.new()
					md.button_index = MOUSE_BUTTON_LEFT
					md.pressed = true
					md.position = p0
					Input.parse_input_event(md)
					for k in 10:
						await get_tree().process_frame
						var mv := InputEventMouseMotion.new()
						mv.position = p0 + Vector2(0, -30 * (k + 1))
						mv.relative = Vector2(0, -30)
						mv.button_mask = MOUSE_BUTTON_MASK_LEFT
						Input.parse_input_event(mv)
					await get_tree().process_frame
					var mu := InputEventMouseButton.new()
					mu.button_index = MOUSE_BUTTON_LEFT
					mu.pressed = false
					mu.position = p0 + Vector2(0, -300)
					Input.parse_input_event(mu)
					await get_tree().process_frame
					print("[menudrag] scroll_vertical=", sc.scroll_vertical, "  max=", sc.get_v_scroll_bar().max_value)
					print("[menudrag] RESULT ", "PASS" if sc.scroll_vertical > 100 else "FAIL")
				elif arg.begins_with("--menu-scroll="):
					await get_tree().create_timer(0.8).timeout
					for sc in garage._menu_panel.find_children("*", "ScrollContainer", true, false):
						(sc as ScrollContainer).scroll_vertical = int(arg.substr(14))
		return
	if _trap_test:
		Trapdoor.force_open = true
		start_match(3, 2, true)
		countdown = 0.7
	elif _demo_test:
		start_match(3, 3, true)
		countdown = 0.7
	elif _orb_test or _space_test or _magnet_test or _worm_test or _fork_test:
		start_match(3, 3, true)
		countdown = 0.7
	elif _champ_test:
		match_mode = "champ"
		Championship.start()
		start_match(4, 1, true)
	elif _autotest:
		if "--dump" in OS.get_cmdline_user_args():
			print("[dump] gaps=%s forks=%s mags=%s worms=%s orbs=%s tunnels=%s" % [str(track.space_gaps), str(track.fork_ranges), str(track.magnet_indices), str(track.wormhole_indices), str(track.orb_spots.map(func(o): return int(o.x))), str(track.tunnels)])
			for k in range(0, track.count, 20):
				print("[dump] %d %s" % [k, str(track.point(k).snapped(Vector3.ONE))])
		print("[autotest] track samples=%d length=%.0fm gap=%d..%d loop=%s top=%d cork=%s mid=%d" % [track.count, track.count * Track.SPACING, track.gap_start, track.gap_end, track.loop_range, track.loop_top, track.cork_range, track.cork_mid])
		start_match(4, 3, true)
	elif _mechtest:
		start_match(3, 1)
		countdown = 0.01
	elif _tutorial_test:
		match_mode = "tutorial"
		start_match(1, 1)
		human.controller = TutorialBot.new(self)
		countdown = 0.7
	elif _trial_test:
		DirAccess.remove_absolute(Ghost.path_for(track.layout_id))
		match_mode = "trial"
		start_match(1, 2)
		human.controller = AIController.new(track, 0.0, 1.0)
		countdown = 0.7
	elif _shot_path != "" and "--showcase" in OS.get_cmdline_user_args():
		# All four roster cars side by side on the start straight.
		start_match(4, 3, true)
		for k in cars.size():
			var i := track.wrapi_idx(-8)
			cars[k].transform = track.spawn_transform(i, -6.75 + k * 4.5, 0.9)
		camera.fixed = true
		camera.global_position = track.point(-8) + track.fwd(-8) * 13.0 + track.right(-8) * 2.5 + Vector3.UP * 3.6
		camera.look_at(track.point(-8) - track.fwd(-8) * 1.0 + Vector3.UP * 0.4, Vector3.UP)
		camera.fov = 58.0
	elif _shot_path != "" and not ("--menu" in OS.get_cmdline_user_args() or "--garage" in OS.get_cmdline_user_args()):
		var shot_laps := 3
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--laps="):
				shot_laps = int(arg.substr(7))
		if "--trial" in OS.get_cmdline_user_args():
			match_mode = "trial"
		if "--replayshot" in OS.get_cmdline_user_args() or "--podiumshot" in OS.get_cmdline_user_args():
			start_match(4, 1, true)
			camera.process_mode = Node.PROCESS_MODE_ALWAYS
			return
		if "--tutorial" in OS.get_cmdline_user_args():
			match_mode = "tutorial"
		start_match(4, shot_laps)
		human.controller = AIController.new(track, 0.0, 0.93 if match_mode == "trial" else 1.0)
		human.controller.force_drift = "--drift" in OS.get_cmdline_user_args()
		human.controller.force_boost = "--boost" in OS.get_cmdline_user_args()
		camera.process_mode = Node.PROCESS_MODE_ALWAYS  # keeps framing while a capture pauses the game
		if "--trapcam" in OS.get_cmdline_user_args() and track.trapdoor.x >= 0:
			Trapdoor.force_open = "--open" in OS.get_cmdline_user_args()
			camera.fixed = true
			var ti := (track.trapdoor.x + track.trapdoor.y) / 2
			camera.global_position = track.point(ti) + track.right(ti) * 30.0 - Vector3.UP * 2.0 - track.fwd(ti) * 34.0
			camera.look_at(track.point(ti) - Vector3.UP * 4.0, Vector3.UP)
			camera.fov = 60.0
		if "--loopcam" in OS.get_cmdline_user_args():
			# Outside view of the loop, from beside it.
			camera.fixed = true
			var c := Vector3(Track.LOOP_OFFSET * 0.5, Track.LOOP_RADIUS, Track.LOOP_CENTER_Z)
			camera.global_position = c + Vector3(-62, 4, 22)
			camera.look_at(c + Vector3(0, -2, 0), Vector3.UP)
			camera.fov = 62.0
		if "--magnetcam" in OS.get_cmdline_user_args() and not track.magnet_traps.is_empty():
			# Shows the first magnetic trap with its ceiling switched on.
			camera.fixed = true
			var mt: MagnetTrap = track.magnet_traps[0]
			mt._fade = 1.0
			mt.preview = true
			var mp := track.point(mt.index) + track.up_at(mt.index) * 3.0
			camera.global_position = mp - track.fwd(mt.index) * 24.0 + track.up_at(mt.index) * 4.0
			camera.look_at(mp + track.fwd(mt.index) * 20.0 + track.up_at(mt.index) * 3.0, Vector3.UP)
			camera.fov = 75.0
		if "--wormcam" in OS.get_cmdline_user_args() and not track.wormholes.is_empty():
			camera.fixed = true
			var wh: Wormhole = track.wormholes[0]
			var wp := track.point(wh.entry) + track.up_at(wh.entry) * 6.0
			camera.global_position = wp - track.fwd(wh.entry) * 30.0 + track.up_at(wh.entry) * 3.0
			camera.look_at(wp, Vector3.UP)
			camera.fov = 70.0
		if "--forkcam" in OS.get_cmdline_user_args() and not track.fork_ranges.is_empty():
			camera.fixed = true
			var fr: Vector2i = track.fork_ranges[0]
			var fm: int = fr.x + Track.FORK_RAMP + Track.FORK_MID / 2
			camera.global_position = track.point(fr.x - 4) + track.up_at(fr.x) * 14.0 - track.fwd(fr.x) * 18.0
			camera.look_at(track.point(fm) + Vector3.UP * 2.0, Vector3.UP)
			camera.fov = 75.0
		if "--spacecam" in OS.get_cmdline_user_args() and not track.space_gaps.is_empty():
			camera.fixed = true
			var sg: Vector2i = track.space_gaps[0]
			var sp := track.point(sg.x) + track.up_at(sg.x) * 1.0
			camera.global_position = sp - track.fwd(sg.x) * 26.0 + track.up_at(sg.x) * 7.0
			camera.look_at(sp + track.fwd(sg.x) * 10.0, Vector3.UP)
			camera.fov = 70.0
		if "--orbcam" in OS.get_cmdline_user_args() and not track.orb_indices.is_empty():
			# Looks at the first electric orb from behind and above.
			camera.fixed = true
			var oi: int = track.orb_indices[0]
			var op := track.point(oi) + track.right(oi) * Track.ORB_LATERAL[0] + track.up_at(oi) * ElectricOrb.HEIGHT
			camera.global_position = op - track.fwd(oi) * 16.0 + track.up_at(oi) * 4.0
			camera.look_at(op, Vector3.UP)
			camera.fov = 65.0
		if "--dockcam" in OS.get_cmdline_user_args():
			# Looks from the track ring out at the first docklands quay.
			camera.fixed = true
			var da := 0.3
			var dir := Vector3(cos(da), 0.0, sin(da))
			camera.global_position = WorldBuilder.CENTER + dir * 330.0 + Vector3(0, 30, 0)
			camera.look_at(WorldBuilder.CENTER + dir * 540.0 + Vector3(0, 25, 0), Vector3.UP)
			camera.fov = 70.0
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--view-dist="):
				camera.view_distance = float(arg.substr(12))
			elif arg.begins_with("--view-yaw="):
				camera.view_yaw = deg_to_rad(float(arg.substr(11)))
				camera.view_distance = -2.0


## Static callbacks must not outlive this node (a lambda capturing it in a
## static var crashes the engine at shutdown).
func _exit_tree() -> void:
	Achievements.on_unlocked = Callable()


func _on_graphics_changed() -> void:
	Graphics.apply(get_tree())


## RACE AGAIN / NEXT RACE / NEW CHAMPIONSHIP from the results screen.
func _on_restart() -> void:
	if match_mode == "champ":
		if Championship.is_last_race():
			Championship.start()
		else:
			Championship.race_no += 1
	start_match(num_players, laps, human == null and _is_test())


## The garage shows only the carousel against a calm, dimmed skyline: the
## race track, its scenery, the billboards and the giant spires are hidden.
func _set_garage_backdrop(on: bool) -> void:
	if track != null:
		track.visible = not on
	if scenery != null:
		scenery.visible = not on
	if world != null:
		world.set_calm(on)


func _to_garage() -> void:
	Championship.stop()
	if match_mode == "tutorial":
		# Finished or skipped: don't force it again.
		Profile.tutorial_done = true
		Profile.save_profile()
		match_mode = "race"
		hud.set_tutorial("")
	_clear_cars()
	get_tree().paused = false
	state = State.GARAGE
	title.visible = false
	hud.hide_all()
	touch.hide_controls()
	camera.reduced_effects = not Profile.camera_fx
	showroom.visible = true
	_set_garage_backdrop(true)
	world.set_theme(Profile.track)
	sound.music("menu")
	showroom.activate(camera, Profile.car_index)
	garage.show_garage(Profile.car_index)


func _on_showroom_selected(i: int) -> void:
	if state != State.GARAGE:
		return  # e.g. the headless carousel test: don't touch the saved profile
	Profile.car_index = i
	Profile.save_profile()
	garage.show_car(i)


func _on_paint_picked(col: Color) -> void:
	Profile.set_paint_for(showroom.selected, col)
	showroom.set_paint(showroom.selected, col)
	garage.show_car(showroom.selected)


## RACE ▶ in the garage: the tutorial goes straight in, everything else
## picks a track first.
func _on_race_requested() -> void:
	Sound.ui("confirm")
	Profile.car_index = showroom.selected
	Profile.save_profile()
	if Profile.tutorial_done or Profile.mode != "race":
		garage.visible = false
		track_select.open()
		return
	_begin_from_garage()


func _on_track_chosen(t: int) -> void:
	Profile.track = t
	Profile.save_profile()
	track_select.close()
	_begin_from_garage()


func _begin_from_garage() -> void:
	garage.visible = false
	showroom.deactivate()
	showroom.visible = false
	match_mode = Profile.mode
	if not Profile.tutorial_done and Profile.mode == "race":
		match_mode = "tutorial"   # first race: learn the controls first
	if match_mode == "champ":
		Championship.start()
	start_match(Profile.racers, Profile.laps)


func _on_tutorial_requested() -> void:
	garage.visible = false
	showroom.deactivate()
	showroom.visible = false
	match_mode = "tutorial"
	start_match(1, 1)


# ------------------------------------------------------------------ replay --

func _start_replay() -> void:
	if not replay.has_data():
		return
	podium.hide_podium()
	hud.set_results_side(false)
	state = State.REPLAY
	get_tree().paused = false
	replay.prepare()
	hud.hide_all()
	touch.hide_controls()
	ghost.clear_car()
	var names := []
	var focus := 0
	for k in replay.cars.size():
		var c: Car = replay.cars[k]
		names.append("YOU" if c == human else c.display_name)
		if c == human:
			focus = k
	_replay_t = 0.0
	_tv_anchor = -1
	replay_ui.open(replay.length, names, focus)
	replay.apply(0.0)


func _exit_replay() -> void:
	replay_ui.close()
	camera.fixed = false
	camera.fov = Profile.cam_fov
	camera.target = human if human != null else (cars[0] if not cars.is_empty() else null)
	replay.apply(replay.length)
	state = State.DONE
	hud.show_race()
	hud.paused_allowed = false
	if _podium_on:
		_show_podium()


## Plays the replay: poses the cars and runs the camera director.
func _replay_tick(dt: float) -> void:
	if replay_ui.playing:
		_replay_t += dt * replay_ui.speed
		if _replay_t >= replay.length:
			_replay_t = replay.length
			replay_ui.playing = false
			replay_ui._refresh()
	replay.apply(_replay_t)
	replay_ui.set_time(_replay_t)
	var focus: Car = replay.cars[clampi(replay_ui.focus, 0, replay.cars.size() - 1)]
	var idx := track.nearest_index(focus.global_position, focus.track_index)
	focus.track_index = idx
	# Auto mode: 6 s chase, 6 s trackside, alternating.
	var tv := replay_ui.cam_mode == 2 or (replay_ui.cam_mode == 0 and fmod(_replay_t, 12.0) >= 6.0)
	if tv:
		# Trackside camera every 50 m, a little ahead of the car; cut to the
		# next one once the car has passed it.
		var step := 25
		var anchor := track.wrapi_idx((idx / step + 1) * step)
		if anchor != _tv_anchor:
			_tv_anchor = anchor
		var side := 1.0 if (_tv_anchor / step) % 2 == 0 else -1.0
		var u := track.up_at(_tv_anchor)
		camera.fixed = true
		camera.global_position = track.point(_tv_anchor) + track.right(_tv_anchor) * side * (Track.WIDTH * 0.5 + 6.0) + u * 5.0
		var to_car := focus.global_position - camera.global_position
		if to_car.length() > 0.5:
			camera.look_at(focus.global_position + u * 0.6, u if absf(to_car.normalized().dot(u)) < 0.95 else Vector3.UP)
		camera.fov = clampf(1400.0 / maxf(to_car.length(), 1.0), 22.0, 70.0)
	else:
		_tv_anchor = -1
		if camera.fixed or camera.target != focus:
			camera.fixed = false
			camera.target = focus
			camera.fov = Profile.cam_fov
			camera.snap()


## True for any headless test / screenshot run.
func _is_test() -> bool:
	return _autotest or _mechtest or _trial_test or _tutorial_test or _shot_path != ""


func _show_podium() -> void:
	_podium_on = true
	var order := _sorted_cars()
	var champion := false
	if match_mode == "champ" and Championship.is_last_race():
		# Final round: the podium shows the championship top three.
		var by_name := {}
		for c in cars:
			by_name[c.display_name] = c
		order = Championship.standings(order.map(func(c): return c.display_name)).map(func(n): return by_name[n])
		champion = order[0] == human
		if champion and not _is_test():
			_pay(Upgrades.CHAMPION_BONUS, "Championship won")
			Achievements.unlock("champion")
	podium.show_podium(order, camera)
	podium.show_trophy(champion or "--trophy" in OS.get_cmdline_user_args())
	hud.set_results_side(true)
	touch.hide_controls()


# ------------------------------------------------------------------- intro --

## Pre-race flyover: from high above the grid, swooping down to the chase
## view behind the player's car. Any input skips it.
func _begin_intro() -> void:
	var focus: Car = human if human != null else cars[0]
	state = State.INTRO
	_intro_t = 0.0
	_intro_skip = false
	_intro_to = camera.global_position     # where the chase camera sits (after snap)
	var i := focus.track_index
	var f := track.fwd(i)
	var r := track.right(i)
	var g := focus.global_position
	_intro_from = g + f * 70.0 + r * 28.0 + Vector3.UP * 38.0
	_intro_mid = g + r * 22.0 + Vector3.UP * 12.0 - f * 6.0
	camera.fixed = true
	hud.flash("%s  ·  %s" % [Track.LAYOUT_NAMES[track.layout_id], "TIME TRIAL" if match_mode == "trial" else "%d LAPS" % laps], 3.6)
	_intro_tick(0.0)


const INTRO_TIME := 4.0

func _intro_tick(dt: float) -> void:
	_intro_t += dt
	var focus: Car = human if human != null else cars[0]
	var k := smoothstep(0.0, 1.0, clampf(_intro_t / INTRO_TIME, 0.0, 1.0))
	# Quadratic Bezier from high and ahead, past the side, to the chase spot.
	var a := _intro_from.lerp(_intro_mid, k)
	var b := _intro_mid.lerp(_intro_to, k)
	camera.global_position = a.lerp(b, k)
	var look := (focus.global_position + track.fwd(focus.track_index) * 18.0).lerp(focus.global_position + Vector3.UP * 0.9, k)
	camera.look_at(look, Vector3.UP)
	camera.fov = lerpf(55.0, Profile.cam_fov, k)
	if _intro_t >= INTRO_TIME or _intro_skip:
		camera.fixed = false
		camera.fov = Profile.cam_fov
		camera.snap()
		state = State.COUNTDOWN
		countdown = 3.6


func _input(event: InputEvent) -> void:
	if state != State.INTRO:
		return
	if (event is InputEventKey and event.pressed and not event.echo) \
			or (event is InputEventMouseButton and event.pressed) \
			or (event is InputEventScreenTouch and event.pressed) \
			or (event is InputEventJoypadButton and event.pressed):
		_intro_skip = true
		get_viewport().set_input_as_handled()


func _clear_cars() -> void:
	for c in cars:
		c.queue_free()
	cars.clear()
	human = null


# ------------------------------------------------------------------- setup --

## The circuit to race: --track=N on the command line (tests / shots),
## otherwise the one picked in the RACE tab.
func _wanted_layout() -> int:
	if match_mode == "tutorial":
		return 0
	if match_mode == "champ" and Championship.active:
		return Championship.track_for_race()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--track="):
			return clampi(int(arg.substr(8)), 0, Track.LAYOUT_NAMES.size() - 1)
	var testing := false
	for arg in OS.get_cmdline_user_args():
		if arg in ["--autotest", "--mechtest", "--tunneltest"] or arg.begins_with("--shot="):
			testing = true
	return 0 if testing else Profile.track


## (Re)builds the track and its scenery for `layout`.
func _build_track(layout: int) -> void:
	if track != null:
		remove_child(track)
		track.queue_free()
	if scenery != null:
		remove_child(scenery)
		scenery.queue_free()
	Track.layout = layout
	world.set_theme(layout)
	track = Track.new()
	add_child(track)
	track.build()
	scenery = Scenery.new()
	add_child(scenery)
	scenery.build(track, world)
	scenery.follow = camera
	if podium != null:
		remove_child(podium)
		podium.queue_free()
	podium = Podium.new()
	add_child(podium)
	podium.build(track)
	Graphics.apply(get_tree())


func start_match(p: int, l: int, all_ai := false) -> void:
	_clear_cars()
	if track.layout_id != _wanted_layout() or world.theme_id != track.layout_id:
		_build_track(_wanted_layout())
	num_players = 1 if match_mode in ["trial", "tutorial"] else clampi(p, 3, 4)
	if match_mode == "tutorial":
		l = 99
		tutorial = Tutorial.new()
		tutorial.setup(track)
		_tutorial_end = -1.0
	_set_garage_backdrop(false)
	_lap_times = []
	_new_best = false
	_lap_done_on_finish = false
	ghost.clear_car()
	ghost.load_best(track.layout_id)
	if match_mode == "trial":
		ghost.spawn_car()
	hud.set_mode(match_mode)
	hud.set_track(track)
	laps = l
	race_time = 0.0
	done_timer = 0.0
	_human_lap = 0
	_human_sector = 0
	_lap_start = 0.0
	_last_count_shown = -1
	_recorded = false
	scenery.set_start_lights(0, false)
	if showroom != null:
		showroom.deactivate()
		showroom.visible = false
	if garage != null:
		garage.visible = false
	if title != null:
		title.visible = false
	camera.fov = Profile.cam_fov
	sound.music("race")
	if not (_autotest or _mechtest):
		touch.show_for_race()
		hud.set_touch_layout(touch.visible)
	# One model per grid slot, never repeated: the player drives the car
	# picked in the showroom (car 0 in tests, so saved profiles don't change
	# test results); the AIs take the remaining models in roster order.
	var testing := _autotest or _mechtest or _shot_path != ""
	var player_model := 0 if testing else Profile.car_index
	var ai_models := []
	for m in CarRoster.ENTRIES.size():
		if all_ai or m != player_model:
			ai_models.append(m)
	var lane_offsets := [-4.5, 4.5, -4.5, 4.5]
	for k in num_players:
		var car := Car.new()
		var is_player := (k == num_players - 1) and not all_ai
		car.is_human = is_player
		car.model_index = player_model if is_player else ai_models[k]
		car.body_color = Profile.paint_for(car.model_index) if is_player and not testing else CarRoster.get_entry(car.model_index)["color"]
		CarRoster.apply_stats(car, car.model_index)
		car.shocked.connect(func(_s: float):
			Sound.sfx("zap", null if car == human else car.global_position, 0.0)
			if car == human:
				camera.shake(0.5)
				Haptics.pulse(400, 0.9))
		car.warped.connect(func():
			Sound.sfx("wormhole", null if car == human else car.global_position, 0.0)
			if car == human:
				hud.flash("WORMHOLE!", 1.2)
				camera.shake(0.25)
				Haptics.pulse(200, 0.6))
		car.magnetized.connect(func(_s: float):
			Sound.sfx("magnet", null if car == human else car.global_position, 0.0)
			if car == human:
				hud.flash("MAGNETIC TRAP  -  CONTROLS REVERSED", 2.5)
				camera.shake(0.3)
				Haptics.pulse(250, 0.7))
		if is_player and not testing:
			Upgrades.apply(car, car.model_index)
		car.display_name = "YOU" if is_player else (AI_NAMES[k] if k < AI_NAMES.size() else "AI %d" % k)
		var row := k / 2
		var start_idx := track.wrapi_idx(-6 - row * 5)
		car.transform = track.spawn_transform(start_idx, 0.0 if num_players == 1 else lane_offsets[k], 0.9)
		car.track_index = start_idx
		car.safe_index = start_idx
		car.progress = start_idx - track.count
		if is_player:
			car.controller = PlayerController.new()
			human = car
			car.landed.connect(func(air: float):
				camera.shake(clampf(air * 0.35, 0.1, 0.8))
				Haptics.landing(air))
			car.jumped.connect(func(is_double: bool):
				camera.shake(0.25 if is_double else 0.1)
				Haptics.jump(is_double))
			car.boost_collected.connect(Haptics.boost_pad)
		else:
			var d: Dictionary = DIFFICULTY[_difficulty()]
			var skill: float = d["skill"][k % 3]
			var ai := AIController.new(track, lane_offsets[k] * 0.5, skill)
			ai.corner_bonus = d["corner"]
			ai.boost_reserve = d["reserve"]
			car.controller = ai
			car.max_speed *= d["car"]
			car.boost_max_speed *= d["car"]
			car.accel *= d["car"]
		car.name = "Car_%d" % k
		add_child(car)
		cars.append(car)
		if is_player and not testing:
			car.visuals.apply_style(CarStyle.colors_for(car.model_index))
		car.locked = true
	camera.target = human if human != null else cars[0]
	camera.snap()
	camera.fixed = false
	replay_ui.close()
	replay.begin(cars)
	podium.hide_podium()
	_podium_on = false
	_champ_awarded = false
	_boosted_this_race = false
	_roll_accum = 0.0
	_demo_timers.clear()
	demos = 0
	hud.set_results_side(false)

	state = State.COUNTDOWN
	countdown = 3.6
	hud.show_race()
	get_tree().paused = false
	if (not _is_test() and match_mode != "tutorial") or "--intro" in OS.get_cmdline_user_args():
		_begin_intro()


# --------------------------------------------------------------------- loop --

func _physics_process(dt: float) -> void:
	if _tunnel_test:
		_tunnel_test_step(dt)
	if _spin_at_start != 0.0 and _test_time > 0.5:
		showroom.spin = _spin_at_start
		_spin_at_start = 0.0
	if _autotest or _mechtest or _trial_test or _tutorial_test or _shot_path != "":
		_run_tests(dt)
	if state == State.TITLE or state == State.GARAGE:
		return
	if state == State.REPLAY:
		_replay_tick(dt)
		return
	if state == State.INTRO:
		_intro_tick(dt)
	if state != State.COUNTDOWN and race_time < 900.0:
		replay.record(race_time)
	for car in cars:
		_update_progress(car)
	_update_places()

	match state:
		State.COUNTDOWN:
			countdown -= dt
			# Start lamps: five reds fill up over the countdown, then all green.
			scenery.set_start_lights(clampi(int((3.6 - countdown) / 3.0 * 5.0) + 1, 0, 5), false)
			var n := int(ceil(countdown - 0.6))
			if n != _last_count_shown and n >= 1 and n <= 3:
				_last_count_shown = n
				hud.set_center(str(n))
				Sound.sfx("beep", null, -4.0)
			if countdown <= 0.6:
				state = State.RACING
				for c in cars:
					c.locked = false
				hud.set_center("GO!", Hud.CYAN)
				scenery.set_start_lights(0, true)
				Sound.sfx("go", null, -2.0)
		State.RACING, State.DONE:
			race_time += dt
			_demolitions(dt)
			if race_time > 1.0 and state == State.RACING:
				hud.set_center("")
			_check_finishes()
			_apply_catch_up()

	if human != null:
		camera.look_back = Input.is_action_pressed("look_back") and human.controller is PlayerController
		_haptics_tick(dt)
		_achievement_tick(dt)
		var lap := int(floor(human.progress / track.count)) + 1
		_update_sector_split(lap)
		if state == State.RACING and _human_lap >= 1:
			ghost.record(race_time - _lap_start, human.global_transform)
		if match_mode == "tutorial":
			_tutorial_tick(dt)
		if match_mode == "trial":
			ghost.play(race_time - _lap_start if _human_lap >= 1 and state == State.RACING else -1.0)
			hud.set_trial_info(_trial_info())
		if lap != _human_lap and state == State.RACING and lap >= 2 and lap <= laps:
			hud.flash("FINAL LAP" if lap == laps else "LAP %d" % lap)
			Sound.sfx("final_lap" if lap == laps else "lap", null, -3.0)
		_human_lap = lap
		var wrong := human.linear_velocity.length() > 5.0 and human.linear_velocity.dot(track.fwd(human.track_index)) < -3.0 and human.grounded
		hud.update_race(human, _sorted_cars(), cars.size(), lap, laps, race_time, wrong)
		var gp := Vector3.INF
		if match_mode == "trial" and ghost._car != null and ghost._car.visible:
			gp = ghost._car.global_position
		hud.update_minimap(cars, human, gp)




## Flashes a split time when the player crosses a sector gate.
func _update_sector_split(lap: int) -> void:
	if state != State.RACING or human.progress < 0.0:
		return
	var pos := fposmod(human.progress, float(track.count))
	var sector := 0
	for k in scenery.sector_marks.size():
		if pos >= scenery.sector_marks[k]:
			sector = k
	if lap != _human_lap:
		if lap >= 2 and _human_lap >= 1:
			_on_lap_done(race_time - _lap_start)
		_lap_start = race_time
		_human_sector = 0
		ghost.start_lap()
		ghost.restart_playback()
	elif sector > _human_sector:
		_human_sector = sector
		var t := race_time - _lap_start
		ghost.record_split(t)
		var text := "SECTOR %d  ·  %s" % [sector + 1, Hud.format_time(t)]
		var g := ghost.best_split(sector)
		if g > 0.0:
			text += "  ·  %s%.2f" % ["+" if t >= g else "−", absf(t - g)]
		hud.flash(text, 1.4)
		Sound.ui("tick", -6.0, 1.5)


var _lap_done_on_finish := false

## A lap is complete: keep its time, save a new best lap and its ghost.
func _on_lap_done(lap_time: float) -> void:
	if _lap_done_on_finish:
		return
	_lap_times.append(lap_time)
	var persist := not (_autotest or _mechtest or _shot_path != "" or match_mode == "tutorial")
	var t := track.layout_id
	var best := Profile.best_lap_for(t)
	if best < 0.0 or lap_time < best:
		if persist and not _trial_test:
			Profile.best_laps[t] = lap_time
			Profile.save_profile()
			if Profile.best_laps.size() >= Track.LAYOUT_NAMES.size():
				Achievements.unlock("both_tracks")
		if best > 0.0:
			_new_best = true
			hud.flash("NEW BEST LAP  ·  %s" % Hud.format_time(lap_time), 2.0)
	if persist:
		ghost.finish_lap(lap_time, t, human.model_index)


var _hap_sonic := false
var _hap_prev_vel := Vector3.ZERO
var _hap_cool := 0.0

## In-race achievement checks for the player (never in test runs).
var _max_roll := 0.0   ## largest single-jump roll so far (tests print it)

func _achievement_tick(dt: float) -> void:
	if state != State.RACING:
		return
	var counts := not _is_test() and human.controller is PlayerController
	if human.boosting:
		_boosted_this_race = true
	if human.wheels_on == 0:
		# Roll = rotation about the car's own forward axis while airborne.
		_roll_accum += human.angular_velocity.dot(human.global_transform.basis.z.normalized()) * dt
		_max_roll = maxf(_max_roll, absf(_roll_accum))
		if counts and absf(_roll_accum) >= TAU * 0.97:
			Achievements.unlock("air_roll_pro")
		if counts and human.air_time >= 3.0:
			Achievements.unlock("big_air")
	else:
		_roll_accum = 0.0


## Pays credits (profile + banner). Never in tests.
func _pay(amount: int, reason: String) -> void:
	if _is_test() or match_mode == "tutorial" or amount <= 0:
		return
	Upgrades.award(amount)
	toast.credits(amount, reason)
	garage.refresh()


func _pay_race_prize() -> void:
	if human.place < 1:
		return
	_pay(Upgrades.race_prize(human.place, _difficulty()),
			"%s place%s" % [Hud.ordinal(human.place), "  ·  Hard bonus" if _difficulty() == 2 else ""])


## Achievements decided when the player finishes a race.
func _finish_achievements() -> void:
	if _is_test() or match_mode == "tutorial":
		return
	if match_mode in ["race", "champ"] and human.place == 1:
		Achievements.unlock("first_win")
		if not _boosted_this_race:
			Achievements.unlock("no_boost_win")
		if _difficulty() == 2:
			Achievements.unlock("hard_win")
	if Profile.podiums >= 5:
		Achievements.unlock("podium_5")


## Vibration for hard knocks (landings / jumps / pads use the car's signals).
func _haptics_tick(dt: float) -> void:
	if human.controller is not PlayerController:
		_hap_prev_vel = human.linear_velocity
		return
	# Boosting itself never vibrates or shakes; only the sonic crack (sound).
	var sonic := human.linear_velocity.length() >= human.supersonic_speed
	if sonic and not _hap_sonic:
		Sound.sfx("supersonic", null, -6.0)
	_hap_sonic = sonic
	_hap_cool = maxf(0.0, _hap_cool - dt)
	var dv := (human.linear_velocity - _hap_prev_vel).length()
	if dv > 10.0 and _hap_cool <= 0.0 and human.get_contact_count() > 0:
		_hap_cool = 0.4
		Haptics.impact(clampf(dv / 30.0, 0.0, 1.0))
	_hap_prev_vel = human.linear_velocity


## Advances the tutorial; back to the garage a few seconds after the end.
func _tutorial_tick(dt: float) -> void:
	if tutorial == null:
		return
	if state == State.RACING:
		if human.controller is PlayerController or human.controller is TutorialBot:
			if tutorial.update(human, dt):
				Sound.ui("confirm")
				hud.flash("✓  NICE!", 1.0)
				if tutorial.done:
					_tutorial_end = race_time + 4.0
					if not _tutorial_test:
						Profile.tutorial_done = true
						Profile.save_profile()
						Achievements.unlock("tutorial")
	hud.set_tutorial(tutorial.text() if state == State.RACING else "")
	if _tutorial_end > 0.0 and race_time > _tutorial_end and not _tutorial_test:
		_to_garage()


## Time Trial side panel: best and last lap, ghost gap.
func _trial_info() -> String:
	var lines := ["BEST  %s" % Hud.format_time(Profile.best_lap_for(track.layout_id))]
	if not _lap_times.is_empty():
		lines.append("LAST  %s" % Hud.format_time(_lap_times[-1]))
	if ghost.has_best():
		lines.append("GHOST  %s" % Hud.format_time(float(ghost.best["time"])))
	else:
		lines.append("GHOST  set a lap")
	return "\n".join(lines)


func _update_progress(car: Car) -> void:
	if car.warping:
		return   # a wormhole jump is queued: the wormhole already moved the car's index and progress
	var n := track.count
	var idx := track.nearest_index(car.global_position, car.track_index)
	var d := idx - car.track_index
	if d > n / 2:
		d -= n
	elif d < -n / 2:
		d += n
	car.track_index = idx
	car.progress += d
	_update_space_zone(car, idx)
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


# ------------------------------------------------------------ demolitions --

## Supersonic hits: a car above its supersonic speed that drives into
## another car wrecks it. The wreck explodes, vanishes and respawns
## DEMO_RESPAWN seconds later, standing still on the track.
func _demolitions(dt: float) -> void:
	for c in _demo_timers.keys():
		_demo_timers[c] -= dt
		if _demo_timers[c] <= 0.0:
			_demo_timers.erase(c)
			_unwreck(c)
	if state != State.RACING:
		return
	for a in cars:
		if a.demolished or a.finished:
			continue
		var va: Vector3 = a.linear_velocity
		if va.length() < a.supersonic_speed:
			continue
		for b in cars:
			if b == a or b.demolished or b.finished:
				continue
			var d: Vector3 = b.global_position - a.global_position
			if d.length() > DEMO_REACH:
				continue
			# Must be driving into it, and faster than it in that direction.
			var into := va.dot(d.normalized())
			if into > a.supersonic_speed * 0.5 and into > b.linear_velocity.dot(d.normalized()) + 8.0:
				_wreck(b, a)


func _wreck(c: Car, by: Car) -> void:
	demos += 1
	if _autotest:
		print("[demo] %s wrecked by %s at idx=%d speed=%.0f km/h" % [c.display_name, by.display_name, c.track_index, by.speed_kmh()])
	var boom := Explosion.new()
	add_child(boom)
	boom.global_position = c.global_position
	Sound.sfx("explosion", null if c == human or by == human else c.global_position, 0.0)
	if c == human:
		hud.flash("DEMOLISHED!", 1.2)
		Haptics.pulse(300, 1.0)
		camera.shake(0.9)
	elif by == human:
		hud.flash("DEMOLITION!  ·  %s" % c.display_name, 1.2)
		camera.shake(0.4)
		if not _is_test():
			Achievements.unlock("demolition")
	c.demolished = true
	c.locked = true
	c.visible = false
	c.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	c.freeze = true
	c.collision_layer = 0
	c.collision_mask = 0
	_demo_timers[c] = DEMO_RESPAWN


func _unwreck(c: Car) -> void:
	if not is_instance_valid(c):
		return
	c.freeze = false
	c.collision_layer = 2
	c.collision_mask = 1 | 2
	c.visible = true
	c.demolished = false
	c.locked = state != State.RACING and state != State.DONE
	if c.finished:
		c.locked = c.controller == null
	respawn_car(c, 0.0)   # standing start


## Space jumps: low gravity while airborne in a zone, and a full air roll
## there refills boost. The roll is the car's spin about its own nose.
var _space_roll := {}


func _update_space_zone(car: Car, idx: int) -> void:
	var zone := track.in_space_zone(idx) and car.wheels_on == 0
	car.gravity_mul = SPACE_GRAVITY if zone else 1.0
	if not track.in_space_zone(idx):
		_space_roll.erase(car)
		return
	if not zone:
		return
	var st: Array = _space_roll.get(car, [0.0, false])
	if st[1]:
		return
	var b := car.global_transform.basis
	st[0] += absf(car.angular_velocity.dot(-b.z)) * get_physics_process_delta_time()
	if st[0] >= TAU * 0.85:
		st[1] = true
		car.add_boost(SPACE_ROLL_BOOST)
		if car == human:
			hud.flash("SPACE ROLL  +%d BOOST" % int(SPACE_ROLL_BOOST))
			Sound.sfx("pickup")
	_space_roll[car] = st


func respawn_car(car: Car, start_speed := 24.0) -> void:
	if _autotest:
		print("[respawn] %s at idx=%d pos=%s y=%.1f" % [car.display_name, car.track_index, str(car.global_position.snapped(Vector3.ONE)), car.global_position.y])
	var i := car.safe_index
	if track.in_fork(i):
		i = track.fork_ranges[track.fork_at(i)].x - 12   # not between the branches
	if track.distance_to_gap(i) < 90.0 or track.is_gap(i):
		i = track.wrapi_idx(track.next_gap_start(i) - 60)  # give a run-up for the jump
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
	car.respawn(track.spawn_transform(i, 0.0, 1.0), track.fwd(i) * start_speed)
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
		if match_mode == "trial":
			hud.show_trial_results(_lap_times, Profile.best_lap_for(track.layout_id), _new_best)
		elif match_mode == "champ":
			hud.show_champ_results(_sorted_cars(), human, _champ_awarded)
		else:
			hud.show_results(_sorted_cars(), human, all_done or done_timer > FINISH_GRACE)
		if all_done or done_timer > FINISH_GRACE:
			_freeze_unfinished()
			if match_mode == "champ" and not _champ_awarded:
				_champ_awarded = true
				Championship.award(_sorted_cars().map(func(c): return c.display_name))
			if not _podium_on and match_mode in ["race", "champ"] and (not _is_test() or "--podiumshot" in OS.get_cmdline_user_args() or _champ_test):
				_show_podium()
	elif (_autotest or human == null) and all_done:
		state = State.DONE


func _on_human_finished() -> void:
	state = State.DONE
	# The final lap ends here (the lap counter stops updating once done).
	_on_lap_done(human.finish_time - _lap_start)
	_lap_done_on_finish = true
	ghost.clear_car()
	if match_mode == "trial":
		if not _recorded and not _is_test() and _lap_times.size() > 0:
			_recorded = true
			_pay(Upgrades.TRIAL_BASE + (Upgrades.TRIAL_NEW_BEST if _new_best else 0),
					"Time trial" + ("  ·  new best lap" if _new_best else ""))
		done_timer = 0.0
		hud.paused_allowed = false
		hud.set_center("FINISH!", Hud.PINK)
		Sound.sfx("finish", null, -1.0)
		human.controller = AIController.new(track, 0.0, 0.85)
		return
	if not _recorded and not (_autotest or _mechtest or _shot_path != ""):
		_recorded = true
		_update_places()
		Profile.record_race(human.place, human.finish_time)
		_pay_race_prize()
		_finish_achievements()
	done_timer = 0.0
	hud.paused_allowed = false
	hud.set_center("FINISH!", Hud.PINK)
	Sound.sfx("finish", null, -1.0)
	# Autopilot your car through the cool-down.
	human.controller = AIController.new(track, 0.0, 0.85)


func _freeze_unfinished() -> void:
	for c in cars:
		if not c.finished:
			c.locked = true


## AI difficulty (Profile.difficulty): car = engine scale for AI cars,
## skill = top-speed share per AI, corner = speed carried through bends,
## reserve = boost kept back, pace = catch-up range (slower when ahead,
## a little faster when behind; Easy never speeds up).
const DIFFICULTY := [
	{"car": 0.93, "skill": [0.93, 0.91, 0.89], "corner": 0.9, "reserve": 45.0, "pace": [0.85, 1.0]},
	{"car": 1.0, "skill": [1.0, 0.97, 0.94], "corner": 1.0, "reserve": 20.0, "pace": [0.88, 1.06]},
	{"car": 1.04, "skill": [1.0, 1.0, 0.98], "corner": 1.12, "reserve": 8.0, "pace": [0.95, 1.08]},
]


## Difficulty in use: --difficulty=N for tests, else the RACE tab choice
## (tests default to Normal so saved settings don't change results).
func _difficulty() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--difficulty="):
			return clampi(int(arg.substr(13)), 0, 2)
	if _autotest or _mechtest or _shot_path != "":
		return 1
	return Profile.difficulty


## Light catch-up so the pack stays together (never faster than skill allows).
func _apply_catch_up() -> void:
	if human == null:
		return
	for c in cars:
		if c.controller is AIController and c != human:
			var gap_m := (c.progress - human.progress) * Track.SPACING
			var pace: Array = DIFFICULTY[_difficulty()]["pace"]
			c.controller.pace_mult = clampf(1.0 - gap_m / 1500.0, pace[0], pace[1])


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
		if _champ_test:
			_champ_test_step()
			return
		if _demo_test:
			_demo_test_step()
			return
		if _orb_test:
			_orb_test_step()
			return
		if _space_test:
			_space_test_step()
			return
		if _magnet_test:
			_magnet_test_step()
			return
		if _worm_test:
			_worm_test_step()
			return
		if _fork_test:
			_fork_test_step()
			return
		if _trap_test:
			_trap_test_step()
			return
		if _replay_test and state == State.DONE:
			_start_replay()
			return
		if _replay_test and state == State.REPLAY:
			if replay_ui.speed != 2.0:
				replay_ui.speed = 2.0
			var c: Car = replay.cars[0]
			if _replay_t > replay.length * 0.5 and _replay_t < replay.length * 0.5 + dt * 3.0:
				print("[replay] half-way t=%.1f/%.1f car0 at %s (tv=%s)" % [_replay_t, replay.length, str(c.global_position.snapped(Vector3.ONE)), str(camera.fixed)])
			if _replay_t >= replay.length:
				var ok := replay.length > 30.0 and c.global_position.distance_to(track.point(c.track_index)) < 30.0
				print("[replay] samples=%d length=%.1fs end_on_track=%s" % [replay.tracks[0].size() / Replay.STRIDE, replay.length, str(ok)])
				print("[replay] RESULT ", "PASS" if ok else "FAIL")
				get_tree().quit(0 if ok else 1)
			return
		if state == State.DONE or _test_time > 600.0:
			print("[autotest] RESULT finished_all=%s" % str(state == State.DONE))
			print("[autotest] demolitions: %d" % demos)
			print("[autotest] sounds played: ", sound.play_counts, "  music: ", sound._music_current)
			for c in _sorted_cars():
				print("[autotest]   %d. %s time=%s respawns=%d shocks=%d jumps=%d double=%d" % [c.place, c.display_name, Hud.format_time(c.finish_time), c.respawns, c.shocks_taken, c.jumps_done, c.double_jumps_done])
			get_tree().quit(0 if state == State.DONE else 1)
	elif _mechtest:
		_mech_step()
	elif _trial_test:
		_trial_test_step()
	elif _tutorial_test:
		if tutorial.done or _test_time > 300.0:
			print("[tutorial] steps completed=%d/%d in %.1fs" % [tutorial.step, tutorial.total_steps(), _test_time])
			print("[tutorial] RESULT ", "PASS" if tutorial.done else "FAIL")
			get_tree().quit(0 if tutorial.done else 1)
	elif _shot_path != "" and _shot_at != "":
		_triggered_shot(dt)
	elif _shot_path != "" and "--replayshot" in OS.get_cmdline_user_args():
		if state == State.DONE and done_timer > 0.2:
			_start_replay()
			replay_ui.cam_mode = 2 if "--tv" in OS.get_cmdline_user_args() else 1
			replay_ui._refresh()
			_replay_t = replay.length * 0.35
		elif state == State.REPLAY and _replay_t > replay.length * 0.35 + 1.0 and not _capturing:
			_capture(_shot_path, true)
	elif _shot_path != "" and "--podiumshot" in OS.get_cmdline_user_args():
		if _podium_on and podium._t > 2.5 and not _capturing:
			_capture(_shot_path, true)
	elif _shot_path != "" and "--photoshot" in OS.get_cmdline_user_args():
		if _test_time > _shot_time and not photo.visible:
			hud.set_photo(true, false)
			photo.open(human)
			_shot_time = _test_time + 0.5
		elif photo.visible and _test_time > _shot_time and not _capturing:
			_capture(_shot_path, true)
	elif _shot_path != "":
		if _test_time > _shot_time and not _capturing:
			_capture(_shot_path, true)


var _trap_test := false
var _trap := {}
var _demo_phase := 0
var _demo_t := 0.0

## Headless trapdoor check (Spiral Heights, doors held open): an AI car is
## placed just before the trapdoor; it must fall onto the lower road, drive
## it, and merge back onto the main road with no respawn.
func _trap_test_step() -> void:
	if state != State.RACING:
		return
	var c: Car = cars[0]
	if _trap.is_empty():
		var i := track.wrapi_idx(track.trapdoor.x - 12)
		c.respawn(track.spawn_transform(i, 0.0, 1.0), track.fwd(i) * 30.0)
		c.track_index = i
		_trap = {"t": 0.0, "resp": c.respawns, "lowest": 999.0, "on_lower": false}
		return
	_trap["t"] += get_physics_process_delta_time()
	var idx := c.track_index
	if track.has_lower(idx) and c.wheels_on >= 2:
		var below_main := track.point(idx).y - c.global_position.y
		if below_main > Track.LOWER_DROP - 3.0:
			_trap["on_lower"] = true
		_trap["lowest"] = minf(_trap["lowest"], c.global_position.y)
	var past := idx > track.lower_range.y + 15 and idx < track.lower_range.y + 60
	if past and c.wheels_on >= 2:
		var on_main := absf(c.global_position.y - track.point(idx).y) < 2.5
		var ok: bool = _trap["on_lower"] and on_main and c.respawns == _trap["resp"]
		print("[trap] fell onto the lower road: %s  lowest y=%.1f  back on main road: %s  respawns: %d  (%.1fs)" % [str(_trap["on_lower"]), _trap["lowest"], str(on_main), c.respawns - _trap["resp"], _trap["t"]])
		print("[trap] RESULT ", "PASS" if ok else "FAIL")
		get_tree().quit(0 if ok else 1)
	elif _trap["t"] > 40.0:
		print("[trap] RESULT FAIL (timeout at idx %d, respawns %d)" % [idx, c.respawns - _trap["resp"]])
		get_tree().quit(1)


## Headless demolition check: one AI car is put just behind another at
## supersonic speed; the one in front must be wrecked, stay gone for a
## second, then come back standing still on the track.
var _orb_phase := 0
var _orb_t := 0.0
var _orb_v0 := 0.0
var _orb_v_hit := 0.0
var _orb_fail := ""
var _orb2: ElectricOrb = null


## --orbtest: a car drives straight into an electric orb. It must lose all
## control for about 2 s, slow right down, then recover and speed up again.
func _orb_test_step() -> void:
	if state != State.RACING:
		return
	var dt := get_physics_process_delta_time()
	_orb_t += dt
	var c: Car = cars[0]
	for oc in cars:
		if oc.controller is AIController:
			oc.controller.wander_amp = 0.0   # hold a lane, so a dodge can't hide a broken orb
	match _orb_phase:
		0:
			if c.speed_kmh() > 80.0 and c.wheels_on == 4:
				_orb_v0 = c.linear_velocity.length()
				var orb := ElectricOrb.new()
				track.add_child(orb)
				orb.global_position = c.global_position + c.linear_velocity.normalized() * 28.0 + Vector3.UP * 0.6
				print("[orb] orb placed 28 m ahead of a car doing %.0f km/h" % c.speed_kmh())
				_orb_phase = 1
				_orb_t = 0.0
			elif _orb_t > 20.0:
				print("[orb] RESULT FAIL (car never got up to speed)")
				get_tree().quit(1)
		1:
			if c.shocks_taken > 0:
				_orb_v_hit = c.linear_velocity.length()
				print("[orb] shocked after %.2fs  shock_time=%.2f" % [_orb_t, c.shock_time])
				_orb_phase = 2
				_orb_t = 0.0
			elif _orb_t > 3.0:
				print("[orb] RESULT FAIL (orb never hit the car)")
				get_tree().quit(1)
		2:
			if c.shock_time > 0.0 and (c.in_throttle != 0.0 or c.in_steer != 0.0 or c.in_boost):
				_orb_fail = "controls not cut while shocked"
			if _orb_t > 1.5 and _orb_fail == "" and c.linear_velocity.length() > _orb_v_hit * 0.55:
				_orb_fail = "not slowed enough (%.1f of %.1f m/s)" % [c.linear_velocity.length(), _orb_v_hit]
			if c.shock_time <= 0.0:
				var dur := _orb_t
				print("[orb] shock lasted %.2fs, speed now %.1f m/s (was %.1f)" % [dur, c.linear_velocity.length(), _orb_v_hit])
				if absf(dur - ElectricOrb.SHOCK_SECONDS) > 0.2 and _orb_fail == "":
					_orb_fail = "shock lasted %.2fs, expected 2.0" % dur
				_orb_v_hit = c.linear_velocity.length()
				_orb_phase = 3
				_orb_t = 0.0
		3:
			if _orb_t > 2.5:
				var ok := _orb_fail == "" and c.linear_velocity.length() > _orb_v_hit + 6.0 and c.shocks_taken == 1
				print("[orb] two seconds later: %.1f m/s, shocks=%d  %s" % [c.linear_velocity.length(), c.shocks_taken, _orb_fail])
				if not ok:
					print("[orb] RESULT FAIL")
					get_tree().quit(1)
				_orb_phase = 4
				_orb_t = 0.0
		4:
			# Same for an AI car: an orb straight ahead of it.
			var ai: Car = cars[1]
			if ai.controller == null:
				print("[orb] RESULT FAIL (car 1 has no AI controller)")
				get_tree().quit(1)
			if _orb2 == null:
				if ai.wheels_on == 4 and ai.speed_kmh() > 80.0 and not track.is_gap(ai.track_index) and track.distance_to_gap(ai.track_index) > 80.0:
					_orb2 = ElectricOrb.new()
					track.add_child(_orb2)
					var ti: int = track.index_ahead(ai.track_index, 24.0)
					# In the AI car's own lane, so lane wander can't steer it clear.
					var lat := (ai.global_position - track.point(ai.track_index)).dot(track.right(ai.track_index))
					_orb2.global_position = track.point(ti) + track.right(ti) * lat + track.up_at(ti) * 0.6
					_orb_t = 0.0
					_orb_v0 = float(ai.shocks_taken)
					print("[orb] AI car %s doing %.0f km/h, orb 24 m ahead" % [ai.display_name, ai.speed_kmh()])
				elif _orb_t > 20.0:
					print("[orb] RESULT FAIL (AI car never got a clear run)")
					get_tree().quit(1)
				return
			if float(ai.shocks_taken) > _orb_v0:
				if ai.shock_time > 1.9:
					return   # the hit frame: intents are cut from the next physics step on
				if ai.in_throttle != 0.0 or ai.in_steer != 0.0 or ai.in_boost:
					print("[orb] RESULT FAIL (AI controls not cut while shocked)")
					get_tree().quit(1)
					return
				print("[orb] AI shocked after %.2fs, shock_time=%.2f" % [_orb_t, ai.shock_time])
				print("[orb] RESULT PASS")
				get_tree().quit(0)
			elif _orb_t > 4.0:
				print("[orb] RESULT FAIL (the orb never shocked the AI car)")
				get_tree().quit(1)


var _fk_phase := 0
var _fk_t := 0.0
var _fk_n := 0
var _fk_side := -1.0
var _fk_fail := ""
var _fk_mid_lat := 0.0
var _fk_off := 0
var _fk_resp0 := 0
const FORK_MID_IDX := Track.FORK_RAMP + Track.FORK_MID / 2


## Headless check of every fork: a scripted car drives each branch (left,
## then right) from before the split to after the merge. It must stay on a
## road (wheels down, no respawn), sit about FORK_SHIFT off the centre line
## in the middle, and come out with race progress advanced normally.
func _fork_test_step() -> void:
	if state != State.RACING:
		return
	var dt := get_physics_process_delta_time()
	_fk_t += dt
	var c: Car = cars[0]
	if track.fork_ranges.is_empty():
		print("[fork] RESULT PASS (this layout has no clear stretch for a fork)")
		get_tree().quit(0)
		return
	if _fk_n >= track.fork_ranges.size():
		print("[fork] RESULT PASS")
		get_tree().quit(0)
		return
	var r: Vector2i = track.fork_ranges[_fk_n]
	var bs := c.global_transform.basis.orthonormalized()
	var ti := track.index_ahead(c.track_index, 12.0)
	var target := track.point(ti) + track.right(ti) * track.fork_offset(ti) * _fk_side
	var tl := bs.transposed() * (target - c.global_position)
	var pursuit := clampf(atan2(tl.x, -tl.z) * 2.4, -1.0, 1.0)
	match _fk_phase:
		0:
			var i := track.wrapi_idx(r.x - 25)
			for k in range(1, cars.size()):
				cars[k].locked = true
				cars[k].controller = null
			c.controller = null
			c.locked = false
			c.respawn(track.spawn_transform(i, 0.0, 1.0), track.fwd(i) * 40.0)
			c.track_index = i
			c.safe_index = i
			_fk_resp0 = c.respawns
			_fk_mid_lat = 0.0
			print("[fork] fork %d/%d samples %d..%d, driving the %s branch" % [_fk_n + 1, track.fork_ranges.size(), r.x, r.y, "left" if _fk_side < 0.0 else "right"])
			_fk_phase = 1
			_fk_t = 0.0
		1:
			c.in_throttle = 0.7 if c.linear_velocity.length() > 40.0 else 1.0
			c.in_steer = pursuit
			var mid := r.x + FORK_MID_IDX
			if absi(c.track_index - mid) <= 1:
				_fk_mid_lat = (c.global_position - track.point(c.track_index)).dot(track.right(c.track_index))
			if c.respawns != _fk_resp0:
				_fk_fail = "respawned inside the fork"
			elif c.global_position.y < track.point(c.track_index).y - 6.0:
				_fk_fail = "fell off the branch at sample %d" % c.track_index
			elif _fk_t > 0.4 and c.track_index > r.y + 15 and c.track_index < r.y + 60:
				var want := _fk_side * Track.FORK_SHIFT
				print("[fork]   mid-fork lateral %.1f m (want %.1f), out at sample %d, wheels %d" % [_fk_mid_lat, want, c.track_index, c.wheels_on])
				if absf(_fk_mid_lat - want) > 5.0:
					_fk_fail = "was %.1f m off the centre line mid-fork, expected %.1f" % [_fk_mid_lat, want]
				elif c.wheels_on < 3:
					_fk_fail = "not on the road after the merge"
				elif _fk_side < 0.0:
					_fk_side = 1.0
					_fk_phase = 0
				else:
					_fk_side = -1.0
					_fk_n += 1
					_fk_phase = 0
			elif _fk_t > 12.0:
				_fk_fail = "never got through the fork"
	if _fk_fail != "":
		print("[fork] RESULT FAIL (%s)" % _fk_fail)
		get_tree().quit(1)


var _wm_phase := 0
var _wm_t := 0.0
var _wm_n := 0
var _wm_prog0 := 0.0
var _wm_speed0 := 0.0
var _wm_fail := ""


## Headless check of every wormhole: a scripted car drives into the entrance
## and must come out near the exit with its speed kept and its race progress
## advanced by the skipped distance, then stay on the road.
func _worm_test_step() -> void:
	if state != State.RACING:
		return
	var dt := get_physics_process_delta_time()
	_wm_t += dt
	var c: Car = cars[0]
	if track.wormholes.is_empty():
		print("[worm] RESULT PASS (this layout has no clear stretch for a wormhole)")
		get_tree().quit(0)
		return
	if _wm_n >= track.wormholes.size():
		print("[worm] RESULT PASS")
		get_tree().quit(0)
		return
	var w: Wormhole = track.wormholes[_wm_n]
	var bs := c.global_transform.basis.orthonormalized()
	var tl := bs.transposed() * (track.point(track.index_ahead(c.track_index, 12.0)) - c.global_position)
	var pursuit := clampf(atan2(tl.x, -tl.z) * 2.4, -1.0, 1.0)
	match _wm_phase:
		0:
			var i := track.wrapi_idx(w.entry - 25)
			for k in range(1, cars.size()):
				cars[k].locked = true
				cars[k].controller = null
			c.controller = null
			c.locked = false
			c.respawn(track.spawn_transform(i, 0.0, 1.0), track.fwd(i) * 40.0)
			c.track_index = i
			c.safe_index = i
			_wm_prog0 = c.progress + 0.0
			_wm_speed0 = 40.0
			print("[worm] wormhole %d/%d: entrance %d -> exit %d (skips %d samples)" % [_wm_n + 1, track.wormholes.size(), w.entry, w.exit, w.skip()])
			_wm_phase = 1
			_wm_t = 0.0
		1:
			c.in_throttle = 1.0
			c.in_steer = pursuit
			if c.warping or absi(c.track_index - w.exit) < 6:
				_wm_phase = 2
				_wm_t = 0.0
			elif _wm_t > 4.0:
				_wm_fail = "never went through the wormhole"
		2:
			c.in_throttle = 1.0
			c.in_steer = pursuit
			# Settle: wait until the car is past the exit and back on its wheels.
			if _wm_t > 1.2 and c.wheels_on >= 3:
				var off := absi(c.track_index - w.exit)
				var gained := c.progress - _wm_prog0
				print("[worm]   now at sample %d (exit %d), %.0f km/h, progress +%.0f samples, wheels %d" % [c.track_index, w.exit, c.speed_kmh(), gained, c.wheels_on])
				if off > 70:
					_wm_fail = "ended up %d samples from the exit" % off
				elif c.speed_kmh() < _wm_speed0 * 3.6 * 0.6:
					_wm_fail = "lost its speed (%.0f km/h)" % c.speed_kmh()
				elif gained < w.skip() + 25.0 - 15.0 or gained > w.skip() + 25.0 + 70.0:
					_wm_fail = "progress off: +%.0f for a %d sample skip" % [gained, w.skip()]
				else:
					_wm_n += 1
					_wm_phase = 0
			elif _wm_t > 6.0:
				_wm_fail = "never settled on the road after the jump"
	if _wm_fail != "":
		print("[worm] RESULT FAIL (%s)" % _wm_fail)
		get_tree().quit(1)


var _mg_phase := 0
var _mg_t := 0.0
var _mg_n := 0
var _mg_fail := ""
var _mg_ceiling_t := 0.0


## Headless check of every magnetic trap: a scripted car drives over the
## tiles, must be lifted onto the ceiling (upside down, controls reversed),
## ride it, then be released, fall and land right-way-up, with the ceiling gone.
func _magnet_test_step() -> void:
	if state != State.RACING:
		return
	var dt := get_physics_process_delta_time()
	_mg_t += dt
	var c: Car = cars[0]
	if track.magnet_indices.is_empty():
		print("[magnet] RESULT PASS (this layout has no clear stretch for a magnetic trap)")
		get_tree().quit(0)
		return
	if _mg_n >= track.magnet_indices.size():
		print("[magnet] RESULT PASS")
		get_tree().quit(0)
		return
	var m: int = track.magnet_indices[_mg_n]
	var trap: MagnetTrap = track.magnet_traps[_mg_n]
	var bs := c.global_transform.basis.orthonormalized()
	var tl := bs.transposed() * (track.point(track.index_ahead(c.track_index, 12.0)) - c.global_position)
	var pursuit := clampf(atan2(tl.x, -tl.z) * 2.4, -1.0, 1.0)
	var road_y := track.point(c.track_index).y
	match _mg_phase:
		0:
			var i := track.wrapi_idx(m - 30)
			for k in range(1, cars.size()):
				cars[k].locked = true   # parked: only the test car may trigger the trap
				cars[k].controller = null
			c.controller = null
			c.locked = false
			c.respawn(track.spawn_transform(i, 0.0, 1.0), track.fwd(i) * 40.0)
			c.track_index = i
			c.safe_index = i
			print("[magnet] trap %d/%d at sample %d" % [_mg_n + 1, track.magnet_indices.size(), m])
			_mg_phase = 1
			_mg_t = 0.0
		1:
			c.in_throttle = 1.0
			c.in_steer = pursuit
			if c.magnet_time > 0.0:
				print("[magnet]   grabbed after %.2fs" % _mg_t)
				_mg_phase = 2
				_mg_t = 0.0
				_mg_ceiling_t = 0.0
			elif _mg_t > 6.0:
				_mg_fail = "never grabbed by the tiles"
		2:
			# Airborne / on the ceiling: counter the reversal so the test car steers properly.
			c.in_throttle = 1.0
			c.in_steer = 0.0
			var up_down := c.global_transform.basis.y.y < -0.5
			var high := c.global_position.y - road_y > 6.0
			if c.wheels_on >= 2 and up_down and high:
				_mg_ceiling_t += dt
			if _shot_path != "" and _mg_ceiling_t > 0.25 and not _capturing:
				# Screenshot mode: view the glass ceiling from the road, behind the car.
				var u := track.up_at(c.track_index)
				camera.fixed = true
				camera.global_position = c.global_position - track.fwd(c.track_index) * 16.0 - u * 9.0
				camera.look_at(c.global_position + track.fwd(c.track_index) * 8.0, Vector3.UP)
				camera.fov = 70.0
				_capture(_shot_path, true)
				return
			if c.magnet_time > 0.0 and not c.controls_reversed and _mg_t > 0.1:
				_mg_fail = "controls not reversed while held"
			if c.magnet_time <= 0.0:
				print("[magnet]   released after %.2fs, %.2fs spent driving on the ceiling" % [_mg_t, _mg_ceiling_t])
				if _mg_ceiling_t < 0.5:
					_mg_fail = "never drove on the ceiling (%.2fs)" % _mg_ceiling_t
				_mg_phase = 3
				_mg_t = 0.0
			elif _mg_t > 7.0:
				_mg_fail = "never released"
		3:
			c.in_throttle = 0.5
			c.in_steer = pursuit
			if c.wheels_on >= 3 and c.global_transform.basis.y.y > 0.7:
				print("[magnet]   back on the road right-way-up after %.2fs (ceiling active=%s)" % [_mg_t, str(trap.is_active())])
				_mg_phase = 4
				_mg_t = 0.0
			elif _mg_t > 6.0:
				_mg_fail = "did not land right-way-up (up.y=%.2f wheels=%d)" % [c.global_transform.basis.y.y, c.wheels_on]
		4:
			c.in_throttle = 0.5
			c.in_steer = pursuit
			if _mg_t > 1.5:
				if trap._ceiling_body.collision_layer != 0 and c.magnet_time <= 0.0:
					_mg_fail = "ceiling still solid after release (layer=%d fade=%.2f riders=%d)" % [trap._ceiling_body.collision_layer, trap._fade, trap._riders.size()]
				else:
					_mg_n += 1
					_mg_phase = 0
	if _mg_fail != "":
		print("[magnet] RESULT FAIL (%s)" % _mg_fail)
		get_tree().quit(1)


var _sp_phase := 0
var _sp_t := 0.0
var _sp_n := 0            ## which space gap is being flown
var _sp_boost0 := 0.0
var _sp_low_g := false
var _sp_fail := ""
var _sp_roll := 0.0
var _sp_paid := false


## Headless check: a scripted car takes every space jump at speed, holds
## air roll in the low-gravity zone, must clear the gap without falling,
## feel low gravity and be paid the roll bonus.
func _space_test_step() -> void:
	if state != State.RACING:
		return
	var dt := get_physics_process_delta_time()
	_sp_t += dt
	var c: Car = cars[0]
	if track.space_gaps.is_empty():
		print("[space] RESULT PASS (this layout has no clear straight for a space jump)")
		get_tree().quit(0)
		return
	if _sp_n >= track.space_gaps.size():
		print("[space] RESULT PASS")
		get_tree().quit(0)
		return
	var g: Vector2i = track.space_gaps[_sp_n]
	match _sp_phase:
		0:
			var i := track.wrapi_idx(g.x - 50)
			c.controller = null
			c.locked = false
			c.respawn(track.spawn_transform(i, 0.0, 1.0), track.fwd(i) * 40.0)
			c.track_index = i
			c.safe_index = i
			c.boost = 60.0
			_sp_boost0 = c.boost
			_space_roll.erase(c)
			_sp_low_g = false
			_sp_roll = 0.0
			_sp_paid = false
			_sp_phase = 1
			_sp_t = 0.0
			print("[space] gap %d/%d  samples %d..%d" % [_sp_n + 1, track.space_gaps.size(), g.x, g.y])
		1:
			var air := c.wheels_on == 0
			c.in_throttle = 1.0
			c.in_boost = not air and c.boost > 5.0
			# Roll in the zone, and keep going until upright again so it lands on its wheels.
			var upright := c.global_transform.basis.y.dot(track.up_at(c.track_index))
			c.in_roll = 1.0 if (air and (track.in_space_zone(c.track_index) or (_sp_roll > 1.0 and upright < 0.97))) else 0.0
			var bs := c.global_transform.basis.orthonormalized()
			var tl := bs.transposed() * (track.point(track.index_ahead(c.track_index, 12.0)) - c.global_position)
			c.in_steer = 0.0 if air else clampf(atan2(tl.x, -tl.z) * 2.4, -1.0, 1.0)
			if air and c.gravity_mul < 1.0:
				_sp_low_g = true
			var rs: Array = _space_roll.get(c, [0.0, false])
			_sp_roll = maxf(_sp_roll, rs[0])
			_sp_paid = _sp_paid or rs[1]
			if c.global_position.y < track.point(c.track_index).y - 8.0:
				_sp_fail = "fell into gap %d (speed %.0f m/s, idx %d, gap %d..%d, wheels %d)" % [_sp_n + 1, c.linear_velocity.length(), c.track_index, g.x, g.y, c.wheels_on]
			var past := posmod(c.track_index - g.y, track.count) < 80 and posmod(c.track_index - g.x, track.count) > 5
			if past and c.wheels_on >= 3:
				print("[space]   landed past the gap: low-g=%s roll=%.1f rad bonus=%s boost %.0f->%.0f" % [str(_sp_low_g), _sp_roll, str(_sp_paid), _sp_boost0, c.boost])
				if not _sp_low_g:
					_sp_fail = "no low gravity in the air"
				if not _sp_paid:
					_sp_fail = "air roll bonus not awarded"
				_sp_n += 1
				_sp_phase = 2
				_sp_t = 0.0
			elif _sp_t > 12.0 and _sp_fail == "":
				_sp_fail = "never landed past gap %d" % (_sp_n + 1)
			if _sp_fail != "":
				print("[space] RESULT FAIL (%s)" % _sp_fail)
				get_tree().quit(1)
		2:
			if _sp_n >= track.space_gaps.size():
				print("[space] RESULT PASS")
				get_tree().quit(0)
			else:
				_sp_phase = 0


func _demo_test_step() -> void:
	if state != State.RACING:
		return
	_demo_t += get_physics_process_delta_time()
	var a: Car = cars[0]
	var b: Car = cars[1]
	match _demo_phase:
		0:
			if _demo_t > 2.0:
				var i := b.track_index
				b.respawn(track.spawn_transform(i, 0.0, 1.0), track.fwd(i) * 18.0)
				var j := track.wrapi_idx(i - 4)
				a.respawn(track.spawn_transform(j, 0.0, 1.0), track.fwd(j) * 60.0)
				a.track_index = j
				_demo_phase = 1
				_demo_t = 0.0
		1:
			if b.demolished:
				print("[demo] wrecked after %.2fs  (attacker %.0f km/h, explosion spawned)" % [_demo_t, a.speed_kmh()])
				_demo_phase = 2
				_demo_t = 0.0
			elif _demo_t > 1.0:
				print("[demo] RESULT FAIL (no demolition)")
				get_tree().quit(1)
		2:
			if _shot_path != "" and _demo_t > 0.25 and not _capturing:
				var p := b.global_position
				var i := b.track_index
				camera.fixed = true
				camera.global_position = p + track.right(i) * 14.0 + track.fwd(i) * 6.0 + Vector3.UP * 4.0
				camera.look_at(p, Vector3.UP)
				_capture(_shot_path, true)
			if not b.demolished:
				print("[demo] respawned after %.2fs" % _demo_t)
				_demo_phase = 3
				_demo_t = 0.0
		3:
			if _demo_t > 0.03:
				var ok := absf(_demo_t) > 0.0 and b.visible and b.linear_velocity.length() < 1.5 and b.global_position.distance_to(track.point(b.track_index)) < 6.0
				print("[demo] after respawn: visible=%s speed=%.1f m/s on_track=%s demos=%d" % [str(b.visible), b.linear_velocity.length(), str(b.global_position.distance_to(track.point(b.track_index)) < 6.0), demos])
				print("[demo] RESULT ", "PASS" if ok else "FAIL")
				get_tree().quit(0 if ok else 1)


## Headless championship check: four all-AI rounds, points awarded after
## each, tracks alternate, and a champion at the end.
func _champ_test_step() -> void:
	if state == State.DONE and _champ_awarded and _podium_on:
		var st := Championship.standings([])
		print("[champ] race %d on %s  standings: %s" % [Championship.race_no + 1, Track.LAYOUT_NAMES[track.layout_id],
				", ".join(st.map(func(n): return "%s %d" % [n, Championship.points[n]]))])
		if Championship.is_last_race():
			var total := 0
			for n in Championship.points:
				total += Championship.points[n]
			var ok := total == 20 * Championship.RACES and st.size() == 4
			print("[champ] RESULT ", "PASS" if ok else "FAIL")
			get_tree().quit(0 if ok else 1)
		else:
			_on_restart()
	elif _test_time > 1500.0:
		print("[champ] RESULT FAIL (timeout)")
		get_tree().quit(1)


## Headless Time Trial check: an autopilot drives 2 laps; both laps must be
## timed and saved as a ghost, then a second session must replay the ghost.
## --upgradetest: buying, level limits, stat effects and prizes. Works on
## the Profile statics only (restored afterwards, never saved).
func _upgrade_test() -> void:
	var saved_credits := Profile.credits
	var saved_earned := Profile.credits_earned
	var saved_up := Profile.upgrades.duplicate(true)
	Profile.credits = 0
	Profile.upgrades = {}
	var failed := []
	var check := func(name: String, cond: bool):
		print("[upgrade] %s: %s" % [name, "ok" if cond else "FAIL"])
		if not cond:
			failed.append(name)
	check.call("cannot buy with no credits", not Upgrades.buy(0, "engine", false) and Upgrades.level(0, "engine") == 0)
	Upgrades.award(5000, false)
	check.call("first level costs 100", Upgrades.next_cost(0, "engine") == 100)
	check.call("buy engine 1", Upgrades.buy(0, "engine", false) and Profile.credits == 4900 and Upgrades.level(0, "engine") == 1)
	check.call("second level costs 200", Upgrades.next_cost(0, "engine") == 200)
	for k in 4:
		Upgrades.buy(0, "engine", false)
	check.call("engine maxed at 5", Upgrades.level(0, "engine") == 5 and Upgrades.next_cost(0, "engine") == -1 and not Upgrades.buy(0, "engine", false))
	check.call("credits spent 1500", Profile.credits == 5000 - 1500)
	check.call("upgrades are per car", Upgrades.level(1, "engine") == 0)
	Upgrades.award(20000, false)
	for p in Upgrades.PARTS:
		while Upgrades.buy(0, p["id"], false):
			pass
	var base := Car.new()
	CarRoster.apply_stats(base, 0)
	var up := Car.new()
	CarRoster.apply_stats(up, 0)
	Upgrades.apply(up, 0)
	check.call("top speed +10%", is_equal_approx(up.max_speed, base.max_speed * 1.1))
	check.call("accel +20%", is_equal_approx(up.accel, base.accel * 1.2))
	check.call("handling +15%", is_equal_approx(up.turn_rate, base.turn_rate * 1.15) and up.grip_rate > base.grip_rate)
	check.call("brakes +50%", is_equal_approx(up.brake_accel, base.brake_accel * 1.5))
	check.call("boost stronger, refills faster", up.boost_accel > base.boost_accel and up.boost_recharge > base.boost_recharge)
	check.call("air control +20%", is_equal_approx(up.air_roll_rate, base.air_roll_rate * 1.2))
	check.call("showroom stat follows", Upgrades.stat(0, "speed") > 1.09 and Upgrades.stat(1, "speed") < 1.0)
	check.call("steering sensitivity scales and clamps", is_equal_approx(PlayerController.scaled_steer(0.5, 1.0), 0.5) and is_equal_approx(PlayerController.scaled_steer(0.5, 0.5), 0.25) and PlayerController.scaled_steer(0.8, 2.0) == 1.0 and PlayerController.scaled_steer(-0.8, 2.0) == -1.0)
	check.call("prizes scale with place and difficulty", Upgrades.race_prize(1, 1) == 300 and Upgrades.race_prize(4, 1) == 60 and Upgrades.race_prize(1, 2) == 450 and Upgrades.race_prize(1, 0) == 210)
	base.free()
	up.free()
	Profile.credits = saved_credits
	Profile.credits_earned = saved_earned
	Profile.upgrades = saved_up
	print("[upgrade] RESULT ", "PASS" if failed.is_empty() else "FAIL")
	get_tree().quit(0 if failed.is_empty() else 1)


func _trial_test_step() -> void:
	if _trial_runs == 0 and state == State.DONE and done_timer > 0.5:
		var ok := _lap_times.size() == 2 and FileAccess.file_exists(Ghost.path_for(track.layout_id))
		print("[trial] laps=%s ghost_saved=%s" % [str(_lap_times.map(func(x): return snappedf(x, 0.01))), str(ok)])
		_trial_runs = 1
		_test_time = 0.0
		start_match(1, 1)
		human.controller = AIController.new(track, 0.0, 1.0)
		countdown = 0.7
		if not ok:
			print("[trial] RESULT FAIL")
			get_tree().quit(1)
	elif _trial_runs == 1 and _test_time > 12.0:
		var g := ghost._car
		var shown := g != null and g.visible
		# The ghost must sit where the saved lap says it was at this time into the lap.
		# (Not compared with the second run's AI driver: its pace varies from run to run.)
		var gap := -1.0
		if shown and ghost.has_best():
			var smp: PackedFloat32Array = ghost.best["samples"]
			var tl := race_time - _lap_start
			var nearest := INF
			for k in range(0, smp.size(), Ghost.STRIDE):
				if absf(smp[k] - tl) < nearest:
					nearest = absf(smp[k] - tl)
					gap = g.global_position.distance_to(Vector3(smp[k + 1], smp[k + 2], smp[k + 3]))
		print("[trial] ghost loaded=%s visible=%s distance_to_recorded_position=%.1f m" % [str(ghost.has_best()), str(shown), gap])
		var ok := ghost.has_best() and shown and gap >= 0.0 and gap < 6.0
		print("[trial] RESULT ", "PASS" if ok else "FAIL")
		get_tree().quit(0 if ok else 1)
	elif _test_time > 240.0:
		print("[trial] RESULT FAIL (timeout)")
		get_tree().quit(1)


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
	# The flip is tried on the flat start straight at a fixed speed, so its
	# result doesn't depend on where the earlier phases left the car.
	if t > 5.8 and not _mech.has("reset"):
		_mech["reset"] = true
		c.respawn(track.spawn_transform(3, 0.0, 1.0), track.fwd(3) * 14.0)
		c.track_index = 3
		c.safe_index = 3
	# Front flip: jump, then jump again with the stick forward.
	c.in_flip = Vector2.ZERO
	if t > 6.0 and not _mech.has("fj"):
		_mech["fj"] = true
		c.jump_queued = true
	if t > 6.3 and not _mech.has("flip"):
		_mech["flip"] = true
		_mech["fwd_before"] = c.linear_velocity.dot(-c.global_transform.basis.z)
		c.in_flip = Vector2(0, 1)
		c.jump_queued = true
	if t > 6.32 and t < 6.9 and c.flips_done > 0:
		var lav := c.global_transform.basis.orthonormalized().transposed() * c.angular_velocity
		_mech["flip_pitch"] = _mech.get("flip_pitch", 0.0) + lav.x * get_physics_process_delta_time()
		_mech["fwd_after"] = maxf(_mech.get("fwd_after", -99.0), Vector3(c.linear_velocity.x, 0, c.linear_velocity.z).length())
	if t > 8.5:
		var ok_jump: bool = _mech.get("max_h", 0.0) > 1.5
		var ok_dj: bool = _mech.get("vy_after_dj", 0.0) > _mech.get("vy_before_dj", 0.0) + 5.0 and c.double_jumps_done == 1
		var ok_roll: bool = _mech.get("roll_rate", 0.0) < -3.0
		var ok_boost: bool = _mech.get("boost_used", 0.0) > 5.0
		print("[mechtest] ", _mech)
		var ok_flip: bool = c.flips_done == 1 and _mech.get("flip_pitch", 0.0) < -TAU * 0.85 and _mech.get("fwd_after", 0.0) > _mech.get("fwd_before", 0.0) + 3.0
		print("[mechtest] front flip: rotation=%.0f deg  forward %.1f -> %.1f m/s" % [rad_to_deg(_mech.get("flip_pitch", 0.0)), _mech.get("fwd_before", 0.0), _mech.get("fwd_after", 0.0)])
		print("[mechtest] jump=%s double_jump=%s air_roll=%s boost=%s flip=%s" % [ok_jump, ok_dj, ok_roll, ok_boost, ok_flip])
		print("[mechtest] largest air roll in one jump: %.0f degrees" % rad_to_deg(_max_roll))
		get_tree().quit(0 if (ok_jump and ok_dj and ok_roll and ok_boost and ok_flip) else 1)


## Pauses the game, waits for the frame to be drawn, saves it, then resumes
## (or quits). Used for screenshots tied to a moment on track.
func _capture(path: String, then_quit: bool) -> void:
	_capturing = true
	get_tree().paused = true
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("[shot] saved ", path)
	if then_quit:
		get_tree().quit()
		return
	get_tree().paused = false
	_capturing = false


func _triggered_shot(dt: float) -> void:
	if _capturing or human == null or state != State.RACING:
		return
	var idx := human.track_index
	match _shot_at:
		"loop":
			if absi(idx - track.loop_top) <= 1 and human.progress > 0.0:
				_capture(_shot_path, true)
		"cork":
			if absi(idx - track.cork_mid) <= 1:
				_capture(_shot_path, true)
		"tunnel":
			var r: Vector2i = track.tunnel_ranges[0]
			if idx >= r.x + Track.TUNNEL_BLEND + 6 and idx <= r.y - Track.TUNNEL_BLEND and human.progress > 0.0:
				_capture(_shot_path, true)
		"air":
			# Off the jump ramp: double jump and hold air roll right, capturing
			# three frames as the car rotates.
			if _stunt_t < 0.0 and track.is_gap(idx) and human.wheels_on == 0:
				_stunt_t = 0.0
				human.controller = null
				human.in_throttle = 0.0
				human.in_steer = 0.0
				human.in_pitch = 0.0
				human.in_boost = false
				human.jump_queued = true
			if _stunt_t >= 0.0:
				_stunt_t += dt
				human.in_roll = 1.0
				var times := [0.12, 0.26, 0.4]
				if _stunt_shots < times.size() and _stunt_t >= times[_stunt_shots]:
					_stunt_shots += 1
					_capture(_shot_path.replace(".png", "_%d.png" % _stunt_shots), _stunt_shots == times.size())


## Headless check of the showroom carousel: flings it at many speeds in
## both directions and verifies that the spin only loses energy while
## coasting, always locks exactly onto a car slot, and that arrow-key
## nudges land on the next / previous car.
func _carousel_test() -> void:
	var dt := 1.0 / 120.0
	var step := TAU / CarRoster.ENTRIES.size()
	var ok := true
	for v in [0.5, 1.5, 3.0, 5.0, 8.0, 12.0, -0.8, -2.5, -6.0, -11.0]:
		showroom.select_immediately(0)
		showroom.angle += 0.2  # start a little off-centre
		showroom.spin = v
		var t := 0.0
		var peak_after := 0.0
		var energy_ok := true
		var prev := absf(v)
		var max_lock_speed := 0.0
		while t < 20.0 and not showroom.is_settled():
			var coasting := showroom.is_coasting()
			showroom.step_physics(dt)
			t += dt
			var sp := absf(showroom.spin)
			# While coasting the spin must only ever lose energy.
			if coasting and showroom.is_coasting() and sp > prev + 1e-6:
				energy_ok = false
			if not coasting:
				max_lock_speed = maxf(max_lock_speed, sp)
			prev = sp
		var residual := absf(showroom.angle - roundf(showroom.angle / step) * step)
		var locked := showroom.is_settled() and residual < 0.001
		var slot := posmod(-roundi(showroom.angle / step), CarRoster.ENTRIES.size())
		print("[carousel] fling %+5.1f rad/s -> slot %d after %.2fs  residual=%.5f rad  coasting_energy_loss_only=%s  lock_peak=%.2f rad/s  locked=%s" % [v, slot, t, residual, energy_ok, max_lock_speed, locked])
		# The lock-in must be gentle: never faster than the speed it took over at.
		ok = ok and locked and energy_ok and slot == showroom.selected and max_lock_speed <= showroom.snap_speed + 0.05
	# Keyboard / button nudges.
	showroom.select_immediately(1)
	for d in [1, 1, -1, 1]:
		var want := posmod(showroom.selected + d, CarRoster.ENTRIES.size())
		showroom.nudge(d)
		var t2 := 0.0
		while t2 < 5.0 and not showroom.is_settled():
			showroom.step_physics(dt)
			t2 += dt
		print("[carousel] nudge %+d -> slot %d (want %d) in %.2fs" % [d, showroom.selected, want, t2])
		ok = ok and showroom.selected == want and showroom.is_settled()
	# Once settled it must stay perfectly still and report the lock once,
	# not every tick (that replayed the lock sound non-stop).
	var lock_count := [0]
	var count_lock := func(_i: int): lock_count[0] += 1
	showroom.locked.connect(count_lock)
	var rest_angle := showroom.angle
	var drift := 0.0
	for k in 240:
		showroom.step_physics(dt)
		drift = maxf(drift, absf(showroom.angle - rest_angle))
	showroom.locked.disconnect(count_lock)
	print("[carousel] at rest for 2 s: lock signals=%d  max movement=%.6f rad" % [lock_count[0], drift])
	ok = ok and lock_count[0] == 0 and drift == 0.0
	print("[carousel] RESULT ", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)


## Headless check that a car can drive a full 360 degrees around a tunnel:
## drop it into the first pipe at speed, steer a steep helix up the wall and
## measure how far round the pipe it gets while keeping its wheels down.
func _tunnel_test_setup() -> void:
	var r: Vector2i = track.tunnel_ranges[0]
	var i := r.x + Track.TUNNEL_BLEND + 2
	start_match(3, 1)
	countdown = 0.01
	title.visible = false
	human.controller = null
	human.transform = track.spawn_transform(i, 0.0, 1.0)
	human.linear_velocity = track.fwd(i) * 30.0
	camera.process_mode = Node.PROCESS_MODE_ALWAYS
	camera.snap()
	_tunnel_test = {"range": r, "around": 0.0, "last": 0.0, "t": 0.0, "min_dot": 1.0, "off": 0, "frames": 0, "init": false}


func _tunnel_test_step(dt: float) -> void:
	var c := human
	if c == null or state != State.RACING:
		return
	var T := _tunnel_test
	var i := track.nearest_index(c.global_position, c.track_index)
	var f := track.fwd(i)
	var road_up := track.up_at(i)
	var centre := track.point(i) + road_up * Track.TUNNEL_RADIUS
	# Where round the pipe the car is: 0 at the bottom, +-PI at the top.
	var d := c.global_position - centre
	var ang := atan2(d.dot(track.right(i)), -d.dot(road_up))
	if not T["init"]:
		T["last"] = ang
		T["init"] = true
	T["around"] += wrapf(ang - T["last"], -PI, PI)
	T["last"] = ang
	T["min_dot"] = minf(T["min_dot"], c.global_transform.basis.y.dot(road_up))
	T["frames"] += 1
	if c.wheels_on < 2:
		T["off"] += 1
	# Steer to hold a steep heading (~70 deg) across the pipe: a helix.
	var b := c.global_transform.basis
	var lat := f.cross(b.y)
	var heading := atan2((-b.z).dot(lat), (-b.z).dot(f))
	c.in_steer = clampf((1.2 - heading) * 2.5, -1.0, 1.0)
	c.in_throttle = 1.0
	T["t"] += dt
	# Screenshot mode: capture the moment the car is upside down on the ceiling.
	if _shot_path != "" and T["min_dot"] < -0.95 and not _capturing:
		if "--tunnelcam" in OS.get_cmdline_user_args():
			camera.fixed = true
			var side := track.right(i) * -38.0 + road_up * 12.0 - f * 6.0
			camera.global_position = centre + side
			camera.look_at(centre, Vector3.UP)
			camera.fov = 55.0
		_capture(_shot_path, true)
		return
	if _shot_path != "":
		return
	var done: bool = absf(T["around"]) >= TAU or T["t"] > 6.0 or not track.in_tunnel(i)
	if done:
		var ok: bool = absf(T["around"]) >= TAU and T["min_dot"] < -0.9 and T["off"] < T["frames"] * 0.05
		print("[tunnel] around=%.0f deg in %.2fs  upside_down=%s (min up.dot=%.2f)  wheels_off=%d/%d frames  still_in_tunnel=%s" % [rad_to_deg(T["around"]), T["t"], str(T["min_dot"] < -0.9), T["min_dot"], T["off"], T["frames"], str(track.in_tunnel(i))])
		print("[tunnel] RESULT ", "PASS" if ok else "FAIL")
		get_tree().quit(0 if ok else 1)


## Scripted driver for --tutorialtest: does whatever the current step asks.
class TutorialBot extends RefCounted:
	var main
	var _t := 0.0
	var _phase := 0
	var _ai: AIController
	var _stuck := 0.0

	func _init(m) -> void:
		main = m

	func update(car: Car, dt: float) -> void:
		_t += dt
		if main.tutorial.in_tour():
			# Hazard tour: drive the circuit like an AI racer.
			if _ai == null:
				_ai = AIController.new(main.track, 0.0, 1.0)
			_ai.update(car, dt)
			# A driver that gets stuck (e.g. upside down after a trap) is put back on the road.
			_stuck = _stuck + dt if car.speed_kmh() < 5.0 else 0.0
			if _stuck > 3.0:
				_stuck = 0.0
				main.respawn_car(car)
			return
		car.in_throttle = 1.0
		car.in_steer = 0.0
		car.in_boost = false
		car.in_roll = 0.0
		car.in_pitch = 0.0
		var step: int = main.tutorial.step
		match Tutorial.STEPS[mini(step, Tutorial.STEPS.size() - 1)]["id"]:
			"steer":
				car.in_steer = -0.8 if fmod(_t, 1.0) < 0.5 else 0.8
			"boost":
				car.in_boost = true
			"jump":
				if car.grounded and fmod(_t, 1.0) < dt * 1.5:
					car.jump_queued = true
			"double":
				if car.grounded and fmod(_t, 1.5) < dt * 1.5:
					car.jump_queued = true
				elif not car.grounded and car.air_jump_available and car.air_time > 0.25:
					car.jump_queued = true
			"flip":
				car.in_flip = Vector2(0, 1)
				if car.grounded and fmod(_t, 1.5) < dt * 1.5:
					car.jump_queued = true
				elif not car.grounded and car.air_jump_available and car.air_time > 0.25:
					car.jump_queued = true
			"roll":
				car.in_flip = Vector2.ZERO
				if car.grounded and fmod(_t, 1.5) < dt * 1.5:
					car.jump_queued = true
				car.in_roll = 1.0 if not car.grounded else 0.0
