class_name Profile
extends RefCounted
## The player's profile and garage choices, saved locally in
## user://profile.cfg (per machine; nothing is sent anywhere).

const PATH := "user://profile.cfg"

static var player_name := "PILOT"
static var races := 0
static var wins := 0
static var podiums := 0
static var best_time := -1.0        ## best race time (any lap count), seconds
static var car_index := 0           ## CarRoster entry picked in the showroom
static var paints := {}             ## roster id -> Color chosen in CAR SETUP
static var styles := {}             ## roster id -> {rim, glow, flame} option indices (CarStyle)
static var credits := 0                ## spendable credits (races, trials, achievements)
static var credits_earned := 0         ## lifetime credits earned
static var upgrades := {}              ## roster id -> {part id: level} (see Upgrades)
static var achievements := {}       ## achievement id -> unix time earned
static var racers := 4
static var laps := 3
static var track := 0                 ## Track.layout picked in the RACE tab
static var mode := "race"             ## race / trial (time trial) / champ (championship)
static var difficulty := 1            ## AI: 0 easy, 1 normal, 2 hard
static var best_laps := {}            ## track index -> best lap time (s)
static var auto_accelerate := false     ## player's car drives forward on its own (brake still works)
static var move_deadzone := 0.15       ## stick dead spot for steering / driving (0..0.6)
static var steer_sensitivity := 1.0    ## steering strength multiplier (0.5 gentle .. 2.0 sharp)
static var flip_deadzone := 0.5        ## stick push needed for a flip on the second jump
static var vibration := 0.8           ## vibration / rumble strength, 0 = off
static var tutorial_done := false     ## the first-race tutorial has been played or skipped
static var music_volume := 0.8        ## 0..1
static var cam_distance := 7.8        ## chase camera distance behind the car (m)
static var cam_height := 2.7          ## chase camera height above the car (m)
static var cam_fov := 74.0            ## base field of view (degrees)
static var cam_style := 0             ## chase view: 0 dynamic (pulls back and widens with speed), 1 balanced, 2 steady (car keeps its size)
static var camera_fx := true          ## shake, speed lines, FOV kick
static var sfx_volume := 0.9          ## 0..1
static var steer_style := "stick"    ## touch steering: stick (joystick) / arrows (left + right buttons)
static var touch_mode := "auto"      ## on-screen controls: auto (touchscreens) / on / off
static var touch_layout := []         ## [{id, x, y}] screen fractions; empty = default
static var key_bindings := {}         ## action -> {k0, k1, p} rebinds (see InputSetup); empty = defaults
static var _loaded := false


static func load_profile() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		# First run: phones and tablets start on the LOW preset.
		if OS.has_feature("mobile"):
			Graphics.set_preset("low")
			auto_accelerate = true   # phones: one less thing to hold
		return
	player_name = cfg.get_value("profile", "name", player_name)
	races = cfg.get_value("stats", "races", races)
	wins = cfg.get_value("stats", "wins", wins)
	podiums = cfg.get_value("stats", "podiums", podiums)
	best_time = cfg.get_value("stats", "best_time", best_time)
	car_index = clampi(cfg.get_value("garage", "car_index", car_index), 0, CarRoster.ENTRIES.size() - 1)
	paints = cfg.get_value("garage", "paints", paints)
	styles = cfg.get_value("garage", "styles", styles)
	achievements = cfg.get_value("stats", "achievements", achievements)
	credits = maxi(0, int(cfg.get_value("garage", "credits", credits)))
	credits_earned = maxi(0, int(cfg.get_value("stats", "credits_earned", credits_earned)))
	upgrades = cfg.get_value("garage", "upgrades", upgrades)
	racers = clampi(cfg.get_value("race", "racers", racers), 3, 4)
	laps = clampi(cfg.get_value("race", "laps", laps), 1, 9)
	track = clampi(cfg.get_value("race", "track", track), 0, Track.LAYOUT_NAMES.size() - 1)
	mode = cfg.get_value("race", "mode", mode)
	if not mode in ["race", "trial", "champ"]:
		mode = "race"
	difficulty = clampi(cfg.get_value("race", "difficulty", difficulty), 0, 2)
	best_laps = cfg.get_value("stats", "best_laps", best_laps)
	tutorial_done = cfg.get_value("profile", "tutorial_done", races > 0)
	vibration = clampf(cfg.get_value("controls", "vibration", vibration), 0.0, 1.0)
	auto_accelerate = cfg.get_value("controls", "auto_accelerate", auto_accelerate)
	move_deadzone = clampf(cfg.get_value("controls", "move_deadzone", move_deadzone), 0.0, 0.6)
	flip_deadzone = clampf(cfg.get_value("controls", "flip_deadzone", flip_deadzone), 0.1, 0.95)
	steer_sensitivity = clampf(cfg.get_value("controls", "steer_sensitivity", steer_sensitivity), 0.5, 2.0)
	touch_mode = cfg.get_value("controls", "touch_mode", touch_mode)
	steer_style = cfg.get_value("controls", "steer_style", steer_style)
	music_volume = clampf(cfg.get_value("audio", "music", music_volume), 0.0, 1.0)
	sfx_volume = clampf(cfg.get_value("audio", "sfx", sfx_volume), 0.0, 1.0)
	touch_layout = cfg.get_value("controls", "touch_layout", touch_layout)
	key_bindings = cfg.get_value("controls", "key_bindings", key_bindings)
	if cfg.has_section_key("settings", "graphics"):
		Graphics.from_dict(cfg.get_value("settings", "graphics"))
	elif cfg.has_section_key("settings", "high_quality"):
		# Older profiles stored a single High/Low switch.
		Graphics.set_preset("high" if cfg.get_value("settings", "high_quality") else "low")
	cam_distance = clampf(cfg.get_value("camera", "distance", cam_distance), 4.0, 16.0)
	cam_height = clampf(cfg.get_value("camera", "height", cam_height), 1.0, 6.0)
	cam_fov = clampf(cfg.get_value("camera", "fov", cam_fov), 55.0, 100.0)
	camera_fx = cfg.get_value("camera", "fx", camera_fx)
	cam_style = clampi(int(cfg.get_value("camera", "style", cam_style)), 0, 2)


static func save_profile() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("profile", "name", player_name)
	cfg.set_value("stats", "races", races)
	cfg.set_value("stats", "wins", wins)
	cfg.set_value("stats", "podiums", podiums)
	cfg.set_value("stats", "best_time", best_time)
	cfg.set_value("garage", "car_index", car_index)
	cfg.set_value("garage", "paints", paints)
	cfg.set_value("garage", "styles", styles)
	cfg.set_value("stats", "achievements", achievements)
	cfg.set_value("garage", "credits", credits)
	cfg.set_value("stats", "credits_earned", credits_earned)
	cfg.set_value("garage", "upgrades", upgrades)
	cfg.set_value("race", "racers", racers)
	cfg.set_value("race", "laps", laps)
	cfg.set_value("race", "track", track)
	cfg.set_value("race", "mode", mode)
	cfg.set_value("race", "difficulty", difficulty)
	cfg.set_value("stats", "best_laps", best_laps)
	cfg.set_value("profile", "tutorial_done", tutorial_done)
	cfg.set_value("controls", "vibration", vibration)
	cfg.set_value("controls", "auto_accelerate", auto_accelerate)
	cfg.set_value("controls", "move_deadzone", move_deadzone)
	cfg.set_value("controls", "flip_deadzone", flip_deadzone)
	cfg.set_value("controls", "steer_sensitivity", steer_sensitivity)
	cfg.set_value("controls", "touch_mode", touch_mode)
	cfg.set_value("controls", "steer_style", steer_style)
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("controls", "touch_layout", touch_layout)
	cfg.set_value("controls", "key_bindings", key_bindings)
	cfg.set_value("settings", "graphics", Graphics.to_dict())
	cfg.set_value("camera", "distance", cam_distance)
	cfg.set_value("camera", "height", cam_height)
	cfg.set_value("camera", "fov", cam_fov)
	cfg.set_value("camera", "fx", camera_fx)
	cfg.set_value("camera", "style", cam_style)
	cfg.save(PATH)


## Best lap on a track (any mode), or -1.
static func best_lap_for(t: int) -> float:
	return float(best_laps.get(t, -1.0))


## Paint for a roster car: the player's choice, else the car's default.
static func paint_for(i: int) -> Color:
	var e := CarRoster.get_entry(i)
	return paints.get(e["id"], e["color"])


static func set_paint_for(i: int, col: Color) -> void:
	paints[CarRoster.get_entry(i)["id"]] = col
	save_profile()


## Records a finished race for the profile stats.
static func record_race(place: int, time: float) -> void:
	races += 1
	if place == 1:
		wins += 1
	if place <= 3:
		podiums += 1
	if time > 0.0 and (best_time < 0.0 or time < best_time):
		best_time = time
	save_profile()
