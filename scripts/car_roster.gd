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
##   credit         attribution line (see CREDITS.md)

const ENTRIES := [
	{
		"id": "golf", "name": "Golf GTI",
		"path": "res://assets/models/golf_gti.glb",
		"wheel_regex": "^(WHEEL|DISC|HUB)_(FL|FR|BL|BR)Shape$",
		"paint": ["body_livery_metal_damage"],
		"trim": ["paint_colour"],
		"rims": ["wheel_paint_damage_chrome"],
		"credit": "\"2013 Volkswagen Golf Design Vision GTI\" by Ddiaz Design (skfb.ly/pQDEW), CC BY-NC-SA 4.0",
	},
	{
		"id": "focus", "name": "Focus RS",
		"path": "res://assets/models/focus_rs.glb",
		"wheel_regex": "^(Mesh(46|48|50|120)_|.*lod0_wheel_)",
		"paint": ["CarPaint"],
		"trim": [],
		"rims": [],
		"credit": "\"2009 Ford Focus RS\" by Ddiaz Design (skfb.ly/pDzXT), CC BY-NC-SA 4.0",
	},
	{
		"id": "tesla", "name": "Roadster",
		"path": "res://assets/models/tesla_roadster.glb",
		"wheel_regex": "^(FL|FR|RL|RR) wheel",
		"paint": ["Paint"],
		"trim": [],
		"rims": [],
		"credit": "\"2008 Tesla Roadster\" by the 86 guy (skfb.ly/oP8Mt), CC BY 4.0",
	},
	{
		"id": "bmw", "name": "M3 E30",
		"path": "res://assets/models/bmw_m3_e30.glb",
		# Tyres and brake discs are merged into one mesh each in this model;
		# "split" breaks them into four per-corner meshes (named *_SPLIT_n).
		"split": ["rubber.001", "brake_disc", "brake_disc1"],
		"wheel_regex": "^(Object_(28|29|30|31)$|.*_SPLIT_)",
		"paint": ["Material.001"],
		"trim": [],
		"rims": [],
		"credit": "\"BMW M3 Coupe (E30) 1986\" by Lexyc16 (skfb.ly/o6OOR), CC BY-NC 4.0",
	},
]


static func get_entry(i: int) -> Dictionary:
	return ENTRIES[clampi(i, 0, ENTRIES.size() - 1)]


## Credits line for the menu: every third-party model in the roster.
static func credits_text() -> String:
	var lines := []
	for e in ENTRIES:
		if e["credit"] != "":
			lines.append(e["credit"])
	return "Car models: " + " · ".join(lines) + ". Not affiliated with any manufacturer. See CREDITS.md"
