class_name Championship
extends RefCounted
## A championship: RACES races in a row, alternating the tracks, with points
## per finishing place. Lives only for the current series (not saved).

const RACES := 4
const POINTS := [10, 6, 3, 1]

static var active := false
static var race_no := 0               ## 0-based index of the current race
static var points := {}               ## racer name -> points


static func start() -> void:
	active = true
	race_no = 0
	points = {}


## Track for the current race: alternates, starting with the picked one.
static func track_for_race() -> int:
	return (Profile.track + race_no) % Track.LAYOUT_NAMES.size()


static func stop() -> void:
	active = false
