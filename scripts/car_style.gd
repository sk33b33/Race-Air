class_name CarStyle
extends RefCounted
## Customisation options beyond paint: rim finish, underglow colour and
## boost-flame colour. Options with "unlock" need that achievement first
## (all unlocks are free, earned by playing). Choices are saved per car in
## Profile.styles as option indices.

const RIMS := [
	{"name": "STOCK", "color": null},
	{"name": "GUNMETAL", "color": Color(0.09, 0.09, 0.1)},
	{"name": "CHROME", "color": Color(0.85, 0.87, 0.9)},
	{"name": "GLOSS BLACK", "color": Color(0.015, 0.015, 0.02)},
	{"name": "WHITE", "color": Color(0.92, 0.93, 0.95)},
	{"name": "BRONZE", "color": Color(0.55, 0.36, 0.18)},
	{"name": "NEON CYAN", "color": Color(0.1, 0.85, 1.0)},
	{"name": "NEON PINK", "color": Color(1.0, 0.3, 0.8)},
	{"name": "GOLD", "color": Color(1.0, 0.78, 0.25), "unlock": "first_win"},
]
const GLOWS := [
	{"name": "MATCH PAINT", "color": null},
	{"name": "CYAN", "color": Color(0.1, 0.9, 1.0)},
	{"name": "PINK", "color": Color(1.0, 0.3, 0.8)},
	{"name": "AMBER", "color": Color(1.0, 0.65, 0.12)},
	{"name": "LIME", "color": Color(0.5, 1.0, 0.35)},
	{"name": "VIOLET", "color": Color(0.6, 0.4, 1.0)},
	{"name": "WHITE", "color": Color(0.95, 0.95, 1.0)},
	{"name": "OFF", "color": Color(0, 0, 0)},
	{"name": "RED", "color": Color(1.0, 0.15, 0.2), "unlock": "podium_5"},
]
const FLAMES := [
	{"name": "CLASSIC", "color": Color(1.0, 0.55, 0.2)},
	{"name": "BLUE", "color": Color(0.25, 0.55, 1.0)},
	{"name": "PINK", "color": Color(1.0, 0.3, 0.8)},
	{"name": "GREEN", "color": Color(0.4, 1.0, 0.35)},
	{"name": "VIOLET", "color": Color(0.65, 0.35, 1.0)},
	{"name": "PLASMA", "color": Color(0.75, 0.95, 1.0), "unlock": "air_roll_pro"},
	{"name": "GOLD", "color": Color(1.0, 0.82, 0.2), "unlock": "champion"},
]


static func options(kind: String) -> Array:
	return {"rim": RIMS, "glow": GLOWS, "flame": FLAMES}[kind]


static func is_unlocked(opt: Dictionary) -> bool:
	return not opt.has("unlock") or Achievements.is_done(opt["unlock"])


## Saved choice for a roster car (falls back to the default if locked).
static func index_for(car_index: int, kind: String) -> int:
	var id: String = CarRoster.get_entry(car_index)["id"]
	var i := int(Profile.styles.get(id, {}).get(kind, 0))
	var opts := options(kind)
	if i < 0 or i >= opts.size() or not is_unlocked(opts[i]):
		return 0
	return i


static func set_choice(car_index: int, kind: String, i: int) -> void:
	var id: String = CarRoster.get_entry(car_index)["id"]
	var d: Dictionary = Profile.styles.get(id, {})
	d[kind] = i
	Profile.styles[id] = d
	Profile.save_profile()


## Colours for a car: rim (null = the model's own), glow (null = follow
## paint, black = off), flame.
static func colors_for(car_index: int) -> Dictionary:
	return {
		"rim": RIMS[index_for(car_index, "rim")]["color"],
		"glow": GLOWS[index_for(car_index, "glow")]["color"],
		"flame": FLAMES[index_for(car_index, "flame")]["color"],
	}
