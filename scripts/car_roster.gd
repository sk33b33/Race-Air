class_name CarRoster
extends RefCounted
## The cars on the grid: one model per slot, never repeated in a race.
## Slot 0 is always the player's car; AI slots take the rest in order.
##
## Each entry:
##   id, name       identifiers / display name
##   path           glTF model
##   split          (optional) material names of meshes that merge all four
##                  wheels into one; they are split into per-corner meshes
##   wheel_regex    matched against each mesh's name and its ancestors' names;
##                  matching meshes are rigged as wheels (spin + steer)
##   paint          material names recoloured to the racer's colour
##   trim           material names turned into glowing trim in that colour
##   rims           material names given a dark gunmetal finish
##   glass          material names of the windows (re-made as reflective tinted glass)
##   discs          material names of the brake discs (they glow when braking hard)
##   lamp           headlight position in the car's frame: (half spacing, height
##                  above the ground, z of the lens; the nose is at -z)
##   credit         attribution line (see CREDITS.md)
##   tagline        one-line description shown in the showroom
##   color          default paint (AI racers use it; the player can repaint)
##   stats          handling multipliers (small and balanced): speed (top speed),
##                  accel, handling (turn rate + grip), boost, air (air control)

const ENTRIES := [
	{
		"id": "golf", "name": "Golf GTI", "tagline": "All-rounder", "color": Color(0.1, 0.6, 1.0),
		"stats": {"speed": 1.0, "accel": 1.0, "handling": 1.0, "boost": 1.0, "air": 1.0},
		"glass": ["glass_toughened_damage_outside", "glass_windscreen_laminated_inside_rain", "glass_simple_interior"],
		"discs": ["disc_ceramic_01_right", "anisotropic_disc_steel_damage_l"],
		"lamp": Vector3(0.6, 0.64, -2.1),
		"path": "res://assets/models/golf_gti.glb",
		"wheel_regex": "^(WHEEL|DISC|HUB)_(FL|FR|BL|BR)Shape$",
		"paint": ["body_livery_metal_damage"],
		"trim": ["paint_colour"],
		"rims": ["wheel_paint_damage_chrome"],
		"credit": "\"2013 Volkswagen Golf Design Vision GTI\" by Ddiaz Design (skfb.ly/pQDEW), CC BY-NC-SA 4.0",
	},
	{
		"id": "focus", "name": "Focus RS", "tagline": "Grip and launch", "color": Color(1.0, 0.3, 0.75),
		"stats": {"speed": 0.97, "accel": 1.07, "handling": 1.04, "boost": 0.97, "air": 0.97},
		"glass": ["glass"],
		"discs": [],
		"lamp": Vector3(0.62, 0.7, -2.1),
		"path": "res://assets/models/focus_rs.glb",
		"wheel_regex": "^(Mesh(46|48|50|120)_|.*lod0_wheel_)",
		"paint": ["CarPaint"],
		"trim": [],
		"rims": ["material"],
		"credit": "\"2009 Ford Focus RS\" by Ddiaz Design (skfb.ly/pDzXT), CC BY-NC-SA 4.0",
	},
	{
		"id": "tesla", "name": "Roadster", "tagline": "Instant torque", "color": Color(1.0, 0.62, 0.1),
		"stats": {"speed": 0.98, "accel": 1.1, "handling": 0.95, "boost": 1.04, "air": 0.94},
		"glass": ["Glass"],
		"discs": ["Disk"],
		"lamp": Vector3(0.6, 0.7, -2.16),
		"path": "res://assets/models/tesla_roadster.glb",
		"wheel_regex": "^(FL|FR|RL|RR) wheel",
		"paint": ["Paint"],
		"trim": [],
		"rims": ["Rims"],
		"credit": "\"2008 Tesla Roadster\" by the 86 guy (skfb.ly/oP8Mt), CC BY 4.0",
	},
	{
		"id": "bmw", "name": "M3 E30", "tagline": "Agile in the air", "color": Color(0.45, 1.0, 0.35),
		"stats": {"speed": 0.97, "accel": 0.97, "handling": 1.07, "boost": 0.97, "air": 1.1},
		"glass": ["Material", "Material.005", "Material.011", "Material.015", "Material.022"],
		"discs": ["brake_disc", "brake_disc1"],
		"lamp": Vector3(0.56, 0.65, -2.12),
		"path": "res://assets/models/bmw_m3_e30.glb",
		# Tyres and brake discs are merged into one mesh each in this model;
		# "split" breaks them into four per-corner meshes (named *_SPLIT_n).
		"split": ["rubber.001", "brake_disc", "brake_disc1"],
		"wheel_regex": "^(Object_(28|29|30|31)$|.*_SPLIT_)",
		"paint": ["Material.001"],
		"trim": [],
		"rims": ["Material.009"],
		"credit": "\"BMW M3 Coupe (E30) 1986\" by Lexyc16 (skfb.ly/o6OOR), CC BY-NC 4.0",
	},
]


## Applies an entry's handling multipliers to a car's tuning.
static func apply_stats(car: Car, i: int) -> void:
	var s: Dictionary = get_entry(i)["stats"]
	car.max_speed *= s["speed"]
	car.boost_max_speed *= s["speed"]
	car.accel *= s["accel"]
	car.turn_rate *= s["handling"]
	car.grip_rate *= s["handling"]
	car.boost_accel *= s["boost"]
	car.air_pitch_rate *= s["air"]
	car.air_yaw_rate *= s["air"]
	car.air_roll_rate *= s["air"]


## Showroom rating 0..100 for a multiplier (1.0 shows as 70).
static func rating(mult: float) -> float:
	return clampf(70.0 + (mult - 1.0) * 250.0, 5.0, 100.0)


static func get_entry(i: int) -> Dictionary:
	return ENTRIES[clampi(i, 0, ENTRIES.size() - 1)]


## Credits line for the menu: every third-party model in the roster.
static func credits_text() -> String:
	var lines := []
	for e in ENTRIES:
		if e["credit"] != "":
			lines.append(e["credit"])
	return "Car models: " + " · ".join(lines) + ". Not affiliated with any manufacturer. See CREDITS.md"
