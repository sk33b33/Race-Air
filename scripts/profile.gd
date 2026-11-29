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
static var racers := 4
static var laps := 3
static var music_volume := 0.8        ## 0..1
static var sfx_volume := 0.9          ## 0..1
static var touch_mode := "auto"      ## on-screen controls: auto (touchscreens) / on / off
static var touch_layout := []         ## [{id, x, y}] screen fractions; empty = default
static var _loaded := false


static func load_profile() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		# First run: phones and tablets start on Low graphics.
		if OS.has_feature("mobile"):
			Graphics.high_quality = false
		return
	player_name = cfg.get_value("profile", "name", player_name)
	races = cfg.get_value("stats", "races", races)
	wins = cfg.get_value("stats", "wins", wins)
	podiums = cfg.get_value("stats", "podiums", podiums)
	best_time = cfg.get_value("stats", "best_time", best_time)
	car_index = clampi(cfg.get_value("garage", "car_index", car_index), 0, CarRoster.ENTRIES.size() - 1)
	paints = cfg.get_value("garage", "paints", paints)
	racers = clampi(cfg.get_value("race", "racers", racers), 3, 4)
	laps = clampi(cfg.get_value("race", "laps", laps), 1, 9)
	touch_mode = cfg.get_value("controls", "touch_mode", touch_mode)
	music_volume = clampf(cfg.get_value("audio", "music", music_volume), 0.0, 1.0)
	sfx_volume = clampf(cfg.get_value("audio", "sfx", sfx_volume), 0.0, 1.0)
	touch_layout = cfg.get_value("controls", "touch_layout", touch_layout)
	Graphics.high_quality = cfg.get_value("settings", "high_quality", Graphics.high_quality)


static func save_profile() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("profile", "name", player_name)
	cfg.set_value("stats", "races", races)
	cfg.set_value("stats", "wins", wins)
	cfg.set_value("stats", "podiums", podiums)
	cfg.set_value("stats", "best_time", best_time)
	cfg.set_value("garage", "car_index", car_index)
	cfg.set_value("garage", "paints", paints)
	cfg.set_value("race", "racers", racers)
	cfg.set_value("race", "laps", laps)
	cfg.set_value("controls", "touch_mode", touch_mode)
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("controls", "touch_layout", touch_layout)
	cfg.set_value("settings", "high_quality", Graphics.high_quality)
	cfg.save(PATH)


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
