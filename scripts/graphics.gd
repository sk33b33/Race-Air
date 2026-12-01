class_name Graphics
extends RefCounted
## All graphics settings, presets and live application.
##
## Settings are plain values in `s`; presets fill them in. apply(tree)
## pushes viewport / engine settings and calls apply_graphics() on every
## node in the "gfx" group (world, scenery, track, cars, HUD), so changes
## take effect immediately, mid-race too. Saved in the Profile.
## `high_quality` mirrors the "detail" setting for things decided when a
## car / the scenery is built (car interiors, track-lamp lights).

const PRESETS := {
	"low": {
		"render_scale": 0.67, "fps_limit": 60, "msaa": 0, "bloom": false, "blur": 0.0, "motion_blur": false,
		"reflections": false, "ambient_occlusion": false, "fog": false, "shadows": 0,
		"refraction": false, "particles": false, "car_lights": false, "lamp_lights": false,
		"sky_motion": false, "searchlights": false, "motes": false, "detail": false,
	},
	"medium": {
		"render_scale": 0.85, "fps_limit": 60, "msaa": 0, "bloom": true, "blur": 0.0, "motion_blur": false,
		"reflections": false, "ambient_occlusion": false, "fog": false, "shadows": 1,
		"refraction": true, "particles": true, "car_lights": true, "lamp_lights": false,
		"sky_motion": true, "searchlights": true, "motes": false, "detail": false,
	},
	"high": {
		"render_scale": 1.0, "fps_limit": 0, "msaa": 2, "bloom": true, "blur": 0.5, "motion_blur": true,
		"reflections": true, "ambient_occlusion": true, "fog": true, "shadows": 2,
		"refraction": true, "particles": true, "car_lights": true, "lamp_lights": true,
		"sky_motion": true, "searchlights": true, "motes": true, "detail": true,
	},
}

static var preset := "high"           ## "low" / "medium" / "high" / "custom"
static var s: Dictionary = PRESETS["high"].duplicate()
static var show_fps := false
static var high_quality := true       ## = s["detail"]


static func get_value(key: String):
	return s.get(key, PRESETS["high"][key])


static func set_preset(name: String) -> void:
	if PRESETS.has(name):
		preset = name
		s = PRESETS[name].duplicate()
		high_quality = s["detail"]


## Changing any single setting turns the preset into "custom".
static func set_value(key: String, value) -> void:
	s[key] = value
	if key == "detail":
		high_quality = value
	preset = "custom"
	for name in PRESETS:
		if PRESETS[name] == s:
			preset = name


## Particle count for things built now (0 effectively disables).
static func particles(amount: int) -> int:
	if not get_value("particles"):
		return 1
	return amount if high_quality else maxi(4, amount / 2)


## Pushes viewport / engine settings and notifies every "gfx" node.
static func apply(tree: SceneTree) -> void:
	if tree == null:
		return
	var vp := tree.root
	var scale: float = get_value("render_scale")
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = clampf(scale, 0.4, 1.0)
	var msaa: int = get_value("msaa")
	# Distance blur (depth of field) combined with MSAA reads a wrong depth
	# and smears the whole frame, near cars included. When blur is on, the
	# anti-aliasing switches to screen-space SMAA, which works with it.
	var use_smaa: bool = msaa > 0 and float(get_value("blur")) > 0.01
	vp.msaa_3d = Viewport.MSAA_DISABLED if use_smaa else (Viewport.MSAA_4X if msaa >= 4 else (Viewport.MSAA_2X if msaa >= 2 else Viewport.MSAA_DISABLED))
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA if use_smaa else Viewport.SCREEN_SPACE_AA_DISABLED
	Engine.max_fps = int(get_value("fps_limit"))
	tree.call_group("gfx", "apply_graphics")


static func to_dict() -> Dictionary:
	return {"preset": preset, "settings": s, "show_fps": show_fps}


static func from_dict(d: Dictionary) -> void:
	var p: String = d.get("preset", "high")
	set_preset(p if PRESETS.has(p) else "high")
	if p == "custom":
		var saved: Dictionary = d.get("settings", {})
		for k in PRESETS["high"]:
			if saved.has(k):
				s[k] = saved[k]
		preset = "custom"
		high_quality = s["detail"]
	show_fps = d.get("show_fps", false)
