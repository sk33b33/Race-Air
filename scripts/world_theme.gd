class_name WorldTheme
extends RefCounted
## Per-track look of the world: sky, lighting, fog, ground, buildings and
## extras. One theme per Track layout (index = Track.layout). Everything
## here is data; WorldBuilder.set_theme() applies it.
##
## 0 Neon City (Skyline Circuit): the original purple / magenta night, dense
##   skyline, aurora, grid floor.
## 1 Sunset Highlands (Spiral Heights): low sun, warm clouds, a sea of cloud
##   far below with tall towers poking through, amber windows.
## 2 Chrome Docklands (Crossover): a night harbour: dark reflective water,
##   quays of containers, gantry cranes, ships, orange dock lamps.
## 3 Aurora Fjord (Aurora Ridge): a freezing clear night, strong green and
##   blue northern lights, icy water far below, pale towers on the horizon.

const NAMES := ["NEON CITY", "SUNSET HIGHLANDS", "CHROME DOCKLANDS", "AURORA FJORD"]

## Sky shader values every theme sets (so nothing leaks between themes).
const SKY_BASE := {
	"top_color": Color(0.005, 0.005, 0.03), "horizon_color": Color(0.09, 0.03, 0.16),
	"glow_color": Color(0.55, 0.12, 0.55), "star_density": 0.982, "star_brightness": 3.0,
	"nebula_a": Color(0.25, 0.05, 0.45), "nebula_b": Color(0.02, 0.25, 0.45),
	"cloud_strength": 0.55, "cloud_color": Color(0.615, 0.148, 0.715), "cloud_top": 0.42,
	"aurora_a": Color(0.1, 0.9, 0.7), "aurora_b": Color(0.7, 0.2, 1.0), "aurora_strength": 0.35,
	"sun_strength": 0.0, "sun_dir": Vector3(-0.88, 0.09, -0.4), "sun_color": Color(1.0, 0.78, 0.45), "sun_size": 0.05,
}


static func get_theme(layout: int) -> Dictionary:
	var i := clampi(layout, 0, NAMES.size() - 1)
	var t: Dictionary = [_neon(), _sunset(), _docks(), _aurora()][i].duplicate(true)
	var sky: Dictionary = SKY_BASE.duplicate()
	sky.merge(t["sky"], true)
	t["sky"] = sky
	t["id"] = i
	t["name"] = NAMES[i]
	return t


static func _neon() -> Dictionary:
	return {
		"accents": [Color(0.1, 0.85, 1.0), Color(1.0, 0.3, 0.75), Color(1.0, 0.65, 0.15), Color(0.5, 0.35, 1.0)],
		"sky": {},
		"env": {"ambient": Color(0.3, 0.32, 0.55), "ambient_energy": 1.9, "fog_color": Color(0.12, 0.04, 0.2),
			"fog_density": 0.0007, "fog_height": -5.0, "fog_height_density": 0.012,
			"vol_albedo": Color(0.6, 0.45, 0.9), "vol_emission": Color(0.03, 0.0, 0.06), "vol_density": 0.006,
			"exposure": 1.05, "saturation": 1.15, "contrast": 1.08},
		"light": {"color": Color(0.7, 0.75, 1.0), "energy": 0.8, "rot": Vector3(-48, 145, 0), "fog": 0.4},
		"city": {"count": 220, "r_min": 400.0, "r_max": 1400.0, "h_min": 30.0, "h_max": 120.0, "far_h": 260.0,
			"podium": 0.2, "needles": 16, "mega": true, "billboards": true},
		"tower": {"facade": Color(0.025, 0.03, 0.055), "warm": Color(1.0, 0.78, 0.5), "lit": 0.33, "street": 24.0},
		"floor": "grid", "floor_y": -40.0, "extras": "",
		"searchlights": true, "haze": {"color": Color(0.35, 0.12, 0.55), "y": -24.0},
	}


static func _sunset() -> Dictionary:
	return {
		"accents": [Color(1.0, 0.62, 0.18), Color(1.0, 0.35, 0.5), Color(1.0, 0.82, 0.3), Color(1.0, 0.45, 0.25)],
		"sky": {"top_color": Color(0.09, 0.06, 0.3), "horizon_color": Color(0.95, 0.38, 0.2),
			"glow_color": Color(1.0, 0.5, 0.14), "star_density": 0.996, "star_brightness": 1.4,
			"nebula_a": Color(0.08, 0.02, 0.12), "nebula_b": Color(0.12, 0.04, 0.16),
			"cloud_strength": 0.95, "cloud_color": Color(1.0, 0.5, 0.36), "cloud_top": 0.72,
			"aurora_strength": 0.0, "sun_strength": 1.0, "sun_dir": Vector3(-0.88, 0.1, -0.42),
			"sun_color": Color(1.0, 0.78, 0.45), "sun_size": 0.05},
		"env": {"ambient": Color(0.62, 0.36, 0.45), "ambient_energy": 1.6, "fog_color": Color(0.6, 0.27, 0.3),
			"fog_density": 0.0009, "fog_height": -20.0, "fog_height_density": 0.004,
			"vol_albedo": Color(1.0, 0.6, 0.45), "vol_emission": Color(0.06, 0.02, 0.01), "vol_density": 0.004,
			"exposure": 1.0, "saturation": 1.12, "contrast": 1.06},
		"light": {"color": Color(1.0, 0.62, 0.35), "energy": 1.8, "sun": true, "fog": 0.9},
		"city": {"count": 100, "r_min": 400.0, "r_max": 1400.0, "h_min": 70.0, "h_max": 190.0, "far_h": 340.0,
			"podium": 0.1, "needles": 12, "mega": true, "billboards": true},
		"tower": {"facade": Color(0.05, 0.035, 0.06), "warm": Color(1.0, 0.7, 0.35), "lit": 0.4, "street": 1.0},
		"floor": "clouds", "floor_y": -26.0, "extras": "",
		"searchlights": false, "haze": {},
	}


static func _docks() -> Dictionary:
	return {
		"accents": [Color(0.2, 0.9, 1.0), Color(1.0, 0.55, 0.12), Color(0.85, 0.92, 1.0), Color(0.3, 1.0, 0.7)],
		"sky": {"top_color": Color(0.006, 0.012, 0.045), "horizon_color": Color(0.04, 0.08, 0.13),
			"glow_color": Color(0.7, 0.32, 0.1), "star_density": 0.975, "star_brightness": 3.2,
			"nebula_a": Color(0.03, 0.08, 0.18), "nebula_b": Color(0.02, 0.14, 0.2),
			"cloud_strength": 0.6, "cloud_color": Color(0.7, 0.38, 0.2), "cloud_top": 0.45,
			"aurora_strength": 0.0},
		"env": {"ambient": Color(0.12, 0.2, 0.32), "ambient_energy": 1.7, "fog_color": Color(0.03, 0.07, 0.1),
			"fog_density": 0.0012, "fog_height": -15.0, "fog_height_density": 0.01,
			"vol_albedo": Color(0.5, 0.7, 0.9), "vol_emission": Color(0.0, 0.02, 0.03), "vol_density": 0.007,
			"exposure": 1.1, "saturation": 1.1, "contrast": 1.1},
		"light": {"color": Color(0.55, 0.7, 1.0), "energy": 0.7, "rot": Vector3(-42, 130, 0), "fog": 0.4},
		"city": {"count": 70, "r_min": 820.0, "r_max": 1400.0, "h_min": 35.0, "h_max": 110.0, "far_h": 120.0,
			"podium": 0.15, "needles": 6, "mega": false, "billboards": true},
		"tower": {"facade": Color(0.04, 0.05, 0.07), "warm": Color(1.0, 0.72, 0.4), "lit": 0.3, "street": 16.0},
		"floor": "water", "floor_y": -18.0, "extras": "docks",
		"searchlights": true, "haze": {"color": Color(0.1, 0.28, 0.4), "y": -8.0},
	}


static func _aurora() -> Dictionary:
	return {
		"accents": [Color(0.3, 1.0, 0.7), Color(0.4, 0.7, 1.0), Color(0.85, 0.95, 1.0), Color(0.7, 0.45, 1.0)],
		"sky": {"top_color": Color(0.0, 0.02, 0.06), "horizon_color": Color(0.05, 0.16, 0.22),
			"glow_color": Color(0.1, 0.5, 0.5), "star_density": 0.968, "star_brightness": 3.6,
			"nebula_a": Color(0.02, 0.15, 0.2), "nebula_b": Color(0.1, 0.05, 0.3),
			"cloud_strength": 0.2, "cloud_color": Color(0.3, 0.7, 0.8), "cloud_top": 0.4,
			"aurora_a": Color(0.15, 1.0, 0.55), "aurora_b": Color(0.3, 0.5, 1.0), "aurora_strength": 1.0},
		"env": {"ambient": Color(0.18, 0.32, 0.45), "ambient_energy": 1.8, "fog_color": Color(0.04, 0.12, 0.16),
			"fog_density": 0.0009, "fog_height": -12.0, "fog_height_density": 0.01,
			"vol_albedo": Color(0.55, 0.9, 0.9), "vol_emission": Color(0.0, 0.04, 0.03), "vol_density": 0.005,
			"exposure": 1.1, "saturation": 1.15, "contrast": 1.08},
		"light": {"color": Color(0.6, 0.85, 1.0), "energy": 0.75, "rot": Vector3(-40, 120, 0), "fog": 0.45},
		"city": {"count": 90, "r_min": 560.0, "r_max": 1400.0, "h_min": 40.0, "h_max": 130.0, "far_h": 200.0,
			"podium": 0.1, "needles": 8, "mega": false, "billboards": false},
		"tower": {"facade": Color(0.04, 0.06, 0.08), "warm": Color(0.7, 0.95, 1.0), "lit": 0.28, "street": 14.0},
		"floor": "water", "floor_y": -22.0, "extras": "",
		"searchlights": false, "haze": {"color": Color(0.1, 0.4, 0.4), "y": -10.0},
	}
