class_name Achievements
extends RefCounted
## Achievements and the free cosmetic unlocks they give (no purchases).
## Earned ones are kept in Profile.achievements (id -> unix time). The race
## manager calls unlock() when a goal is met; on_unlocked shows the toast.

const LIST := [
	{"id": "tutorial", "name": "LICENSED", "desc": "Finish the tutorial", "reward": ""},
	{"id": "first_win", "name": "FIRST VICTORY", "desc": "Win a race", "reward": "Gold rims", "credits": 250},
	{"id": "podium_5", "name": "PODIUM REGULAR", "desc": "Finish in the top 3 five times", "reward": "Red underglow"},
	{"id": "air_roll_pro", "name": "BARREL ROLLER", "desc": "Air roll a full 360° in one jump", "reward": "Plasma boost flame"},
	{"id": "big_air", "name": "BIG AIR", "desc": "Stay airborne for 3 seconds", "reward": "Sunset paint"},
	{"id": "no_boost_win", "name": "PURE DRIVER", "desc": "Win a race without boosting", "reward": "Pearl paint"},
	{"id": "hard_win", "name": "GIANT SLAYER", "desc": "Win a race on Hard", "reward": "Gold Leaf paint", "credits": 400},
	{"id": "both_tracks", "name": "TIME LORD", "desc": "Set a best lap on every track", "reward": ""},
	{"id": "champion", "name": "CHAMPION", "desc": "Win a championship", "reward": "Gold boost flame", "credits": 500},
	{"id": "demolition", "name": "WRECKING BALL", "desc": "Demolish a rival at supersonic speed", "reward": ""},
]

## Called with the achievement's entry when one is newly earned.
static var on_unlocked: Callable


static func is_done(id: String) -> bool:
	return Profile.achievements.has(id)


static func entry(id: String) -> Dictionary:
	for a in LIST:
		if a["id"] == id:
			return a
	return {}


static func count_done() -> int:
	var n := 0
	for a in LIST:
		if is_done(a["id"]):
			n += 1
	return n


## Marks an achievement as earned (once) and saves the profile.
static func unlock(id: String) -> void:
	if is_done(id) or entry(id).is_empty():
		return
	Profile.achievements[id] = int(Time.get_unix_time_from_system())
	Upgrades.award(int(entry(id).get("credits", Upgrades.ACHIEVEMENT_DEFAULT)), false)
	Profile.save_profile()
	if on_unlocked.is_valid():
		on_unlocked.call(entry(id))
