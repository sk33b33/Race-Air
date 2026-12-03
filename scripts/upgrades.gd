class_name Upgrades
extends RefCounted
## Car upgrades bought with credits. Every roster car has its own level
## (0..MAX_LEVEL) in each part; Profile.upgrades keeps them as
## {car id: {part id: level}}. Credits are earned by finishing races,
## time trials and achievements (no purchases with real money).
## The race manager applies them to the player's car only (rivals stay as
## they are). Pure data + helpers: physics stays in car.gd.

const MAX_LEVEL := 5
const BASE_COST := 100          ## cost of level n+1 is BASE_COST * (n + 1)

## id, name, blurb, and the stat multipliers each level adds (see mults()).
const PARTS := [
	{"id": "engine", "icon": "engine", "name": "ENGINE", "blurb": "Top speed and acceleration", "color": Neon.CYAN,
		"per_level": {"speed": 0.02, "accel": 0.04}},
	{"id": "handling", "icon": "wheel", "name": "HANDLING", "blurb": "Turning rate and tyre grip", "color": Neon.PINK,
		"per_level": {"handling": 0.03}},
	{"id": "brakes", "icon": "brakes", "name": "BRAKES", "blurb": "Stopping power and reverse", "color": Color(1, 0.35, 0.35),
		"per_level": {"brakes": 0.1}},
	{"id": "boost", "icon": "flame", "name": "BOOST", "blurb": "Boost thrust and tank refill", "color": Neon.AMBER,
		"per_level": {"boost": 0.05, "recharge": 0.08}},
	{"id": "aero", "icon": "wing", "name": "AERO", "blurb": "Air control: pitch, yaw and roll", "color": Neon.VIOLET,
		"per_level": {"air": 0.04}},
]

## Race prize by finishing place (index 0 = 1st); scaled by difficulty.
const PRIZES := [300, 200, 120, 60]
const DIFFICULTY_SCALE := [0.7, 1.0, 1.5]
const TRIAL_BASE := 100
const TRIAL_NEW_BEST := 150
const CHAMPION_BONUS := 500
const ACHIEVEMENT_DEFAULT := 150


static func part(id: String) -> Dictionary:
	for p in PARTS:
		if p["id"] == id:
			return p
	return {}


static func level(car_index: int, part_id: String) -> int:
	var d: Dictionary = Profile.upgrades.get(CarRoster.get_entry(car_index)["id"], {})
	return clampi(int(d.get(part_id, 0)), 0, MAX_LEVEL)


## Credits needed for the next level of a part, or -1 at the maximum.
static func next_cost(car_index: int, part_id: String) -> int:
	var l := level(car_index, part_id)
	return -1 if l >= MAX_LEVEL else BASE_COST * (l + 1)


static func can_buy(car_index: int, part_id: String) -> bool:
	var c := next_cost(car_index, part_id)
	return c >= 0 and Profile.credits >= c


## Buys the next level. Returns true on success. `save` is false in tests.
static func buy(car_index: int, part_id: String, save := true) -> bool:
	if not can_buy(car_index, part_id):
		return false
	var cid: String = CarRoster.get_entry(car_index)["id"]
	Profile.credits -= next_cost(car_index, part_id)
	var d: Dictionary = Profile.upgrades.get(cid, {})
	d[part_id] = level(car_index, part_id) + 1
	Profile.upgrades[cid] = d
	if save:
		Profile.save_profile()
	return true


## Multipliers from the car's upgrades: speed, accel, handling, brakes,
## boost, recharge, air (all 1.0 with no upgrades).
static func mults(car_index: int) -> Dictionary:
	var m := {"speed": 1.0, "accel": 1.0, "handling": 1.0, "brakes": 1.0, "boost": 1.0, "recharge": 1.0, "air": 1.0}
	for p in PARTS:
		var l := level(car_index, p["id"])
		for k in p["per_level"]:
			m[k] += p["per_level"][k] * l
	return m


## A showroom stat (speed / accel / handling / boost / air / brakes) with
## the car's base value and its upgrades combined.
static func stat(car_index: int, key: String) -> float:
	var base: float = CarRoster.get_entry(car_index)["stats"].get(key, 1.0)
	return base * float(mults(car_index).get(key, 1.0))


## Applies the upgrades on top of the roster stats (call after
## CarRoster.apply_stats).
static func apply(car: Car, car_index: int) -> void:
	var m := mults(car_index)
	car.max_speed *= m["speed"]
	car.boost_max_speed *= m["speed"]
	car.accel *= m["accel"]
	car.turn_rate *= m["handling"]
	car.grip_rate *= m["handling"]
	car.brake_accel *= m["brakes"]
	car.reverse_max *= m["brakes"]
	car.boost_accel *= m["boost"]
	car.boost_recharge *= m["recharge"]
	car.air_pitch_rate *= m["air"]
	car.air_yaw_rate *= m["air"]
	car.air_roll_rate *= m["air"]


## Prize for a finished race.
static func race_prize(place: int, difficulty: int) -> int:
	var base: int = PRIZES[clampi(place - 1, 0, PRIZES.size() - 1)]
	return roundi(base * DIFFICULTY_SCALE[clampi(difficulty, 0, 2)])


## Adds credits to the profile (and saves). Returns the amount.
static func award(amount: int, save := true) -> int:
	if amount <= 0:
		return 0
	Profile.credits += amount
	Profile.credits_earned += amount
	if save:
		Profile.save_profile()
	return amount
