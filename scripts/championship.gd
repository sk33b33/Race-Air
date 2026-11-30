class_name Championship
extends RefCounted
## A championship: RACES races in a row, alternating the tracks (starting
## with the one picked), with points per finishing place. The same rivals
## race every round. Lives only for the current series (not saved).

const RACES := 4
const POINTS := [10, 6, 3, 1]

static var active := false
static var race_no := 0               ## 0-based index of the current race
static var points := {}               ## racer name -> total points
static var last_awarded := {}         ## racer name -> points from the last race


static func start() -> void:
	active = true
	race_no = 0
	points = {}
	last_awarded = {}


static func stop() -> void:
	active = false


## Track for the current race: alternates, starting with the picked one.
static func track_for_race() -> int:
	return (Profile.track + race_no) % Track.LAYOUT_NAMES.size()


static func is_last_race() -> bool:
	return race_no >= RACES - 1


## Adds points for a finished race (names in finishing order).
static func award(order: Array) -> void:
	last_awarded = {}
	for k in order.size():
		var name: String = order[k]
		var p: int = POINTS[k] if k < POINTS.size() else 0
		points[name] = int(points.get(name, 0)) + p
		last_awarded[name] = p


## Names sorted by total points (ties keep the latest race order).
static func standings(latest_order: Array) -> Array:
	var names := points.keys()
	names.sort_custom(func(a, b) -> bool:
		if points[a] != points[b]:
			return points[a] > points[b]
		return latest_order.find(a) < latest_order.find(b))
	return names
