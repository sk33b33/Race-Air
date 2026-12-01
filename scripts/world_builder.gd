class_name WorldBuilder
extends Node3D
## Scene-wide look: post-processing environment, night sky, moonlight,
## the city skyline (MultiMesh towers with lit windows + beacons), the
## grid floor and floating holo-billboards. Quality-dependent features
## are switched in apply_quality().

const CENTER := Vector3(85, 0, -50)
const FLOOR_Y := -40.0
const CITY_INNER := 400.0   ## m from CENTER where the skyline starts (circuits stay inside)
const ACCENTS := [Color(0.1, 0.85, 1.0), Color(1.0, 0.3, 0.75), Color(1.0, 0.65, 0.15), Color(0.5, 0.35, 1.0)]

var env: Environment
var cam_attr: CameraAttributesPractical
var probe: ReflectionProbe
var sky_mat: ShaderMaterial
var towers := []   ## [position, size] of every skyline block (scenery adds screens/antennas)
var moon: DirectionalLight3D


func build() -> void:
	add_to_group("gfx")
	_build_environment()
	_build_floor()
	_build_city()
	_build_billboards()
	_build_megastructures()
	_build_reflection_probe()
	apply_quality()


func _build_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sky_mat = sm
	sm.shader = load("res://shaders/sky_night.gdshader")
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	# Spread lighting-capture updates over frames (the sky shader uses TIME).
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.6
	env.ambient_light_color = Color(0.3, 0.32, 0.55)
	env.ambient_light_energy = 1.9
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_normalized = false
	env.glow_intensity = 0.55
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.4
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	for lvl in 7:
		env.set_glow_level(lvl, lvl >= 1 and lvl <= 5)
	env.fog_enabled = true
	env.fog_light_color = Color(0.12, 0.04, 0.2)
	env.fog_density = 0.0007
	env.fog_sky_affect = 0.15
	# Height fog: the low city fades into mist, giving layered depth.
	env.fog_height = -5.0
	env.fog_height_density = 0.012
	env.ssil_radius = 6.0
	env.ssil_intensity = 0.8
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.15
	# Forward+ extras (toggled by quality).
	env.ssr_max_steps = 48
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.3
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	env.volumetric_fog_density = 0.006
	env.volumetric_fog_albedo = Color(0.6, 0.45, 0.9)
	env.volumetric_fog_emission = Color(0.03, 0.0, 0.06)
	env.volumetric_fog_length = 120.0
	env.volumetric_fog_ambient_inject = 0.3
	env.volumetric_fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	# Gentle blur on the far distance (High only) for depth.
	cam_attr = CameraAttributesPractical.new()
	cam_attr.dof_blur_far_distance = 420.0
	cam_attr.dof_blur_far_transition = 400.0
	cam_attr.dof_blur_amount = 0.06
	we.camera_attributes = cam_attr
	add_child(we)

	moon = DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-48, 145, 0)
	moon.light_color = Color(0.7, 0.75, 1.0)
	moon.light_energy = 0.8
	moon.shadow_enabled = true
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	moon.directional_shadow_max_distance = 140.0
	moon.light_volumetric_fog_energy = 0.4
	add_child(moon)


## Kept for older callers.
func apply_quality() -> void:
	apply_graphics()


## Applies the current Graphics settings (called via the "gfx" group).
func apply_graphics() -> void:
	env.glow_enabled = Graphics.get_value("bloom")
	var blur: float = Graphics.get_value("blur")
	cam_attr.dof_blur_far_enabled = blur > 0.01
	cam_attr.dof_blur_amount = 0.12 * blur
	var refl: bool = Graphics.get_value("reflections")
	env.ssr_enabled = refl
	if probe != null:
		probe.visible = refl
	var ao: bool = Graphics.get_value("ambient_occlusion")
	env.ssao_enabled = ao
	env.ssil_enabled = ao
	env.volumetric_fog_enabled = Graphics.get_value("fog")
	var shadows: int = Graphics.get_value("shadows")
	moon.shadow_enabled = shadows > 0
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if shadows >= 2 else DirectionalLight3D.SHADOW_ORTHOGONAL
	moon.directional_shadow_max_distance = 140.0 if shadows >= 2 else 70.0
	RenderingServer.directional_shadow_atlas_set_size(4096 if shadows >= 2 else 2048, true)
	if sky_mat != null:
		var moving: bool = Graphics.get_value("sky_motion")
		sky_mat.set_shader_parameter("animate", moving)
		# Without animation the sky lighting only needs updating when it changes.
		env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL if moving else Sky.PROCESS_MODE_QUALITY


func _build_floor() -> void:
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(5000, 5000)
	var fm := ShaderMaterial.new()
	fm.shader = load("res://shaders/grid_floor.gdshader")
	pm.material = fm
	floor_mi.mesh = pm
	floor_mi.position = Vector3(CENTER.x, FLOOR_Y, CENTER.z)
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_mi)


## Skyline: one MultiMesh for towers (window shader) and one for
## blinking roof beacons. Towers keep clear of the circuit's footprint.
func _build_city() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	towers.clear()
	for i in 220:
		var ang := rng.randf() * TAU
		var r := rng.randf_range(CITY_INNER, 1400.0)
		var far := clampf((r - CITY_INNER) / 1000.0, 0.0, 1.0)
		var h := rng.randf_range(30.0, 120.0) + far * rng.randf_range(40.0, 260.0)
		var w := rng.randf_range(16.0, 42.0)
		var d := w * rng.randf_range(0.7, 1.4)
		var pos := Vector3(CENTER.x + cos(ang) * r, FLOOR_Y + h * 0.5, CENTER.z + sin(ang) * r)
		towers.append([pos, Vector3(w, h, d)])
		# Some towers get a narrower setback tier on top.
		if rng.randf() < 0.45:
			var h2 := h * rng.randf_range(0.2, 0.45)
			towers.append([pos + Vector3(0, h * 0.5 + h2 * 0.5, 0), Vector3(w * 0.6, h2, d * 0.6)])

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var box := BoxMesh.new()
	mm.mesh = box
	mm.instance_count = towers.size()
	for i in towers.size():
		var t: Array = towers[i]
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(t[1]), t[0]))
		var accent: Color = ACCENTS[rng.randi() % ACCENTS.size()]
		mm.set_instance_custom_data(i, Color(accent.r, accent.g, accent.b, rng.randf()))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/tower.gdshader")
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

	# Roof beacons (aircraft warning lights) on the taller towers.
	var beacon_mm := MultiMesh.new()
	beacon_mm.transform_format = MultiMesh.TRANSFORM_3D
	var sphere := SphereMesh.new()
	sphere.radius = 1.2
	sphere.height = 2.4
	sphere.radial_segments = 8
	sphere.rings = 4
	var bmat := ShaderMaterial.new()
	bmat.shader = load("res://shaders/beacon.gdshader")
	sphere.material = bmat
	beacon_mm.mesh = sphere
	var tops := []
	for t in towers:
		if t[1].y > 110.0:
			tops.append(t[0] + Vector3(0, t[1].y * 0.5 + 1.5, 0))
	beacon_mm.instance_count = tops.size()
	for i in tops.size():
		beacon_mm.set_instance_transform(i, Transform3D(Basis(), tops[i]))
	var bmi := MultiMeshInstance3D.new()
	bmi.multimesh = beacon_mm
	bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bmi)


## Big floating holographic signs with original slogans.
func _build_billboards() -> void:
	var signs := [
		["RACE AIR", Vector3(-40, 75, -480), 0.0, ACCENTS[0]],
		["BOOST · JUMP · FLY", Vector3(60, 50, -400), 0.0, ACCENTS[1]],
		["NEON SKYLINE", Vector3(90, 45, 230), 180.0, ACCENTS[2]],
		["DOUBLE JUMP ZONE", Vector3(330, 55, -40), -90.0, ACCENTS[3]]]
	var holo := load("res://shaders/hologram.gdshader")
	for s in signs:
		var root := Node3D.new()
		root.position = s[1]
		root.rotation_degrees.y = s[2]
		add_child(root)
		var panel := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(70, 16)
		var mat := ShaderMaterial.new()
		mat.shader = holo
		mat.set_shader_parameter("tint", s[3])
		qm.material = mat
		panel.mesh = qm
		panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(panel)
		if s[0] == "RACE AIR":
			# The game's logo artwork on both faces instead of plain text.
			for face in [0.0, PI]:
				var art := MeshInstance3D.new()
				var am := QuadMesh.new()
				am.size = Vector2(64, 21)
				var lm := StandardMaterial3D.new()
				lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				lm.albedo_texture = load("res://assets/ui/logo.png")
				lm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				lm.emission_enabled = true
				lm.emission_texture = lm.albedo_texture
				lm.emission_energy_multiplier = 0.6
				am.material = lm
				art.mesh = am
				art.rotation.y = face
				art.position = Vector3(0, 0, 0.15 if face == 0.0 else -0.15)
				art.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				root.add_child(art)
			qm.size = Vector2(70, 24)
		# Two back-to-back labels so the text reads correctly from both sides.
		for face in ([] if s[0] == "RACE AIR" else [0.0, PI]):
			var label := Label3D.new()
			label.text = s[0]
			label.font_size = 256
			label.pixel_size = 0.04
			label.modulate = Color(1, 1, 1).lerp(s[3], 0.35)
			label.outline_size = 0
			label.double_sided = false
			label.rotation.y = face
			label.position = Vector3(0, 0, 0.1 if face == 0.0 else -0.1)
			root.add_child(label)
		# Support mast down to the city floor.
		var mast := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.8
		cm.bottom_radius = 1.4
		var mh: float = s[1].y - FLOOR_Y - 8.0
		cm.height = mh
		var mm := StandardMaterial3D.new()
		mm.albedo_color = Color(0.04, 0.04, 0.07)
		mm.metallic = 0.8
		mm.roughness = 0.3
		cm.material = mm
		mast.mesh = cm
		mast.position = Vector3(0, -8.0 - mh * 0.5, 0)
		root.add_child(mast)


## Far layer for depth: colossal megastructure spires well beyond the
## skyline, dark with a few glowing bands, hazed by the fog.
func _build_megastructures() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	for i in 11:
		var ang := TAU * i / 11.0 + rng.randf_range(-0.15, 0.15)
		var r := rng.randf_range(1000.0, 1500.0)
		var h := rng.randf_range(380.0, 820.0)
		var base := Vector3(CENTER.x + cos(ang) * r, FLOOR_Y, CENTER.z + sin(ang) * r)
		var spire := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = rng.randf_range(6.0, 25.0)
		cm.bottom_radius = rng.randf_range(70.0, 140.0)
		cm.height = h
		cm.radial_segments = [4, 6, 8][rng.randi() % 3]
		var mega := ShaderMaterial.new()
		mega.shader = load("res://shaders/megastructure.gdshader")
		mega.set_shader_parameter("accent", ACCENTS[i % ACCENTS.size()])
		mega.set_shader_parameter("seed", float(i) * 0.137)
		cm.material = mega
		spire.mesh = cm
		spire.position = base + Vector3.UP * h * 0.5
		spire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(spire)
		var accent: Color = ACCENTS[i % ACCENTS.size()]
		for k in rng.randi_range(2, 4):
			var t := rng.randf_range(0.25, 0.9)
			var band := MeshInstance3D.new()
			var tm := TorusMesh.new()
			var rad := lerpf(cm.bottom_radius, cm.top_radius, t) + 2.0
			tm.inner_radius = rad
			tm.outer_radius = rad + 3.0
			tm.rings = cm.radial_segments * 4
			tm.ring_segments = 4
			var em := StandardMaterial3D.new()
			em.albedo_color = accent
			em.emission_enabled = true
			em.emission = accent
			em.emission_energy_multiplier = 1.8
			tm.material = em
			band.mesh = tm
			band.position = base + Vector3.UP * h * t
			band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(band)
		var tip := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 8.0
		sm.height = 16.0
		var bm := ShaderMaterial.new()
		bm.shader = load("res://shaders/beacon.gdshader")
		sm.material = bm
		tip.mesh = sm
		tip.position = base + Vector3.UP * (h + 6.0)
		add_child(tip)


## One large box-projected reflection probe over the circuit (High only),
## captured once: car paint and glass then reflect the neon track and city
## instead of only the sky.
func _build_reflection_probe() -> void:
	probe = ReflectionProbe.new()
	probe.position = Vector3(CENTER.x, 12.0, CENTER.z)
	probe.size = Vector3(460.0, 140.0, 520.0)
	probe.box_projection = true
	probe.max_distance = 1400.0
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.intensity = 1.0
	probe.enable_shadows = false
	add_child(probe)
