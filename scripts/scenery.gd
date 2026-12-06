class_name Scenery
extends Node3D
## Track-side dressing and city life, built from Track / WorldBuilder data:
## street-lamp gantries, animated corner chevron boards, the corkscrew ring
## tunnel, glowing deck ribs, the start-light gantry,
## sweeping searchlights, holographic ad screens and rooftop antennas.
## Purely visual (no collision). Repeated objects are MultiMeshes.

const LAMP_EVERY := 22          ## samples between lamp gantries (~44 m)
const BOARD_EVERY := 6          ## samples between chevron boards in corners
const RING_EVERY := 4           ## samples between corkscrew tunnel rings
const RIB_EVERY := 5            ## samples between glowing deck ribs
const TURN_THRESHOLD := 0.12    ## sideways turn over 24 m that counts as a corner

var track: Track
var world: WorldBuilder
var _start_lamps: Array[StandardMaterial3D] = []
var _searchlights: Array[Node3D] = []
var _time := 0.0
var follow: Node3D                         ## camera: the floating motes move with it
var sector_marks: Array[int] = [0]         ## sample index where each sector starts
var _motes: GPUParticles3D
var _lamp_lights: Array[SpotLight3D] = []


func build(t: Track, w: WorldBuilder) -> void:
	add_to_group("gfx")
	track = t
	world = w
	_build_lamps()
	_build_chevron_boards()
	_build_barrier_posts()
	_build_cork_tunnel()
	_build_tunnel_hoops()
	_build_deck_ribs()
	_build_start_gantry()
	_build_searchlights()
	_build_tower_screens()
	_build_antennas()
	_build_haze()
	_build_sector_gates()
	_build_motes()


# ------------------------------------------------------------------ helpers --

static func _mat(color: Color, metallic := 0.8, rough := 0.3) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = rough
	return m


static func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


func _multimesh(mesh: Mesh, xforms: Array, material: Material = null, custom := [], colors := []) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = not custom.is_empty()
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		if mm.use_custom_data:
			mm.set_instance_custom_data(i, custom[i])
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	if material != null:
		mmi.material_override = material
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi


## Basis whose columns are x, y, z scaled per axis.
static func _scaled_basis(x: Vector3, y: Vector3, z: Vector3, s: Vector3) -> Basis:
	return Basis(x.normalized() * s.x, y.normalized() * s.y, z.normalized() * s.z)


func _clear_spot(i: int, margin: int) -> bool:
	if not track.is_upright(i) or track.near_feature(i, margin):
		return false
	if track.is_gap(i) or track.distance_to_gap(i) < 12.0 or track._near_fork(i, 6):
		return false
	if i < 8 or i > track.count - 10:  # keep the start gantry clear
		return false
	return true


# -------------------------------------------------------------------- lamps --

## Street-lamp gantries: pole beside the barrier, arm over the road, glowing
## lamp head (+ a real spotlight on High graphics).
func _build_lamps() -> void:
	var poles := []
	var arms := []
	var heads := []
	var head_cols := []
	var side := 1.0
	var half := Track.WIDTH * 0.5
	for i in range(0, track.count, LAMP_EVERY):
		if not _clear_spot(i, 6):
			continue
		side = -side
		var p := track.point(i)
		var f := track.fwd(i)
		var r := track.right(i)
		var u := track.up_at(i)
		var base := p + r * side * (half + 1.4) - u * 1.2
		var top := base + u * 11.0
		poles.append(Transform3D(_scaled_basis(r, u, -f, Vector3(1, 12.2, 1)), base + u * 6.1))
		var arm_mid := top - r * side * 3.2
		arms.append(Transform3D(_scaled_basis(r, u, -f, Vector3(6.6, 0.3, 0.3)), arm_mid))
		var head_pos := top - r * side * 6.0 - u * 0.35
		heads.append(Transform3D(_scaled_basis(r, u, -f, Vector3(2.6, 0.18, 0.7)), head_pos))
		var col: Color = Color(0.75, 0.9, 1.0) if heads.size() % 2 == 0 else Color(1.0, 0.75, 0.95)
		head_cols.append(col)
		# Lamp light: always built, shown or hidden by the "track lamp lights" setting.
		var spot := SpotLight3D.new()
		spot.light_color = col
		spot.light_energy = 2.6
		spot.spot_range = 18.0
		spot.spot_angle = 55.0
		spot.spot_attenuation = 0.8
		spot.shadow_enabled = false
		add_child(spot)
		spot.global_transform = Transform3D(Basis.looking_at(-u, f), head_pos - u * 0.2)
		_lamp_lights.append(spot)
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.16
	cyl.bottom_radius = 0.26
	cyl.height = 1.0
	cyl.radial_segments = 8
	_multimesh(cyl, poles, _mat(Color(0.06, 0.065, 0.09)))
	_multimesh(BoxMesh.new(), arms, _mat(Color(0.06, 0.065, 0.09)))
	var head_mat := StandardMaterial3D.new()
	head_mat.vertex_color_use_as_albedo = true
	head_mat.emission_enabled = true
	head_mat.emission = Color(0.85, 0.9, 1.0)
	head_mat.emission_energy_multiplier = 2.2
	_multimesh(BoxMesh.new(), heads, head_mat, [], head_cols)


# ----------------------------------------------------------- barrier posts --

## Dark metal posts along both barriers with a glowing cap (cyan on the left,
## pink on the right, matching the rails): a rhythm that sells the speed.
func _build_barrier_posts() -> void:
	var half := Track.WIDTH * 0.5
	var step := 5 if Graphics.high_quality else 8
	var bodies := []
	var caps := {-1.0: [], 1.0: []}
	for i in range(0, track.count, step):
		var j := (i + 1) % track.count
		if (track.is_gap(i) and not track.is_gap_end(i)) or track.is_hole(i) or track.in_fork(i) \
				or (track.in_tunnel(i) and track.in_tunnel(j)):
			continue
		var u := track.up_at(i)
		var r := track.right(i)
		var f := track.fwd(i)
		for side in [-1.0, 1.0]:
			var base: Vector3 = track.point(i) + r * (half + 0.16) * side
			var h := Track.WALL_HEIGHT + 0.45
			bodies.append(Transform3D(_scaled_basis(r, u, f, Vector3(0.3, h, 0.3)), base + u * (h * 0.5 - 0.05)))
			caps[side].append(Transform3D(_scaled_basis(r, u, f, Vector3(0.46, 0.16, 0.46)), base + u * (h - 0.02)))
	var post := BoxMesh.new()
	_multimesh(post, bodies, _mat(Color(0.05, 0.055, 0.09), 0.85, 0.3))
	_multimesh(BoxMesh.new(), caps[-1.0], _glow(Color(0.1, 0.9, 1.0), 3.2))
	_multimesh(BoxMesh.new(), caps[1.0], _glow(Color(1.0, 0.3, 0.8), 3.2))


# ----------------------------------------------------------- chevron boards --

func _build_chevron_boards() -> void:
	var xforms := []
	var custom := []
	var half := Track.WIDTH * 0.5
	for i in range(0, track.count, BOARD_EVERY):
		if not _clear_spot(i, 4):
			continue
		var f := track.fwd(i)
		var u := track.up_at(i)
		var turn := f.cross(track.fwd(track.index_ahead(i, 24.0))).dot(u)
		if absf(turn) < TURN_THRESHOLD:
			continue
		var outer := signf(turn)  # right turn (turn < 0) -> boards on the left barrier
		var r := track.right(i)
		var z := -r * outer       # board faces the road
		var x := u.cross(z)       # along the track (points with travel on the left side)
		var pos := track.point(i) + r * outer * (half + 0.25) + u * (Track.WALL_HEIGHT + 1.15)
		xforms.append(Transform3D(_scaled_basis(x, u, z, Vector3(1, 1, 1)), pos))
		var dir := 1.0 if x.dot(f) > 0.0 else 0.0
		custom.append(Color(dir, float(xforms.size()) * 0.13, 0, 0))
	var q := QuadMesh.new()
	q.size = Vector2(9.0, 1.9)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/chevron_board.gdshader")
	_multimesh(q, xforms, mat, custom)
	# Dark backing frames behind the boards.
	var backs := []
	for xf in xforms:
		var b: Transform3D = xf
		backs.append(Transform3D(b.basis * Basis.from_scale(Vector3(9.4, 2.3, 0.25)), b.origin - b.basis.z.normalized() * 0.15))
	_multimesh(BoxMesh.new(), backs, _mat(Color(0.04, 0.04, 0.06)))


# ------------------------------------------------------------ ring tunnel --

## Glowing rings around the corkscrew's roll axis: the road twists through
## a tunnel of light.
func _build_cork_tunnel() -> void:
	var xforms := []
	var custom := []
	for cr in track.cork_ranges:
		_cork_rings(cr, xforms, custom)
	if xforms.is_empty():
		return
	_cork_ring_mesh(xforms, custom)


func _cork_rings(cr: Vector2i, xforms: Array, custom: Array) -> void:
	var r0 := cr.x - 10
	var r1 := cr.y + 10
	for i in range(r0, r1 + 1, RING_EVERY):
		var f := track.fwd(i)
		var axis_pt := track.point(i) + track.up_at(i) * Track.HEARTLINE
		var x := track.right(i)
		var z := x.cross(f)
		xforms.append(Transform3D(Basis(x, f, z), axis_pt))
		var t := float(i - r0) / float(r1 - r0)
		custom.append(Color(t, 0.5 + 0.5 * sin(t * TAU), 0, 0))


func _cork_ring_mesh(xforms: Array, custom: Array) -> void:
	var tm := TorusMesh.new()
	tm.inner_radius = 12.6
	tm.outer_radius = 13.3
	tm.rings = 48
	tm.ring_segments = 6
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/neon_ring.gdshader")
	_multimesh(tm, xforms, mat, custom)
	# Thin outer struts every other ring for a structural look.
	var frame := TorusMesh.new()
	frame.inner_radius = 13.5
	frame.outer_radius = 14.3
	frame.rings = 32
	frame.ring_segments = 4
	var fx := []
	for k in range(0, xforms.size(), 2):
		fx.append(xforms[k])
	_multimesh(frame, fx, _mat(Color(0.05, 0.05, 0.08), 0.9, 0.25))


## Glowing hoops around the outside of the 360-degree tunnels.
func _build_tunnel_hoops() -> void:
	var xforms := []
	var custom := []
	for r in track.tunnel_ranges:
		for i in range(r.x, r.y + 1, 3):
			var w := track.tunnel_weight(i)
			if w < 0.97:
				continue
			var f := track.fwd(i)
			var x := track.right(i)
			var c := track.point(i) + track.up_at(i) * Track.TUNNEL_RADIUS
			xforms.append(Transform3D(Basis(x, f, x.cross(f)), c))
			custom.append(Color(float(i - r.x) / maxf(1.0, r.y - r.x), 0.0 if (i / 3) % 2 == 0 else 1.0, 0, 0))
	var tm := TorusMesh.new()
	tm.inner_radius = Track.TUNNEL_RADIUS + 0.15
	tm.outer_radius = Track.TUNNEL_RADIUS + 0.55
	tm.rings = 48
	tm.ring_segments = 6
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/neon_ring.gdshader")
	mat.set_shader_parameter("energy", 1.6)
	_multimesh(tm, xforms, mat, custom)


# ---------------------------------------------------------------- deck ribs --

## Glowing ribs across the underside of the deck: visible from below, over
## the jump gap and around the outside of the loop.
func _build_deck_ribs() -> void:
	var xforms := []
	var cols := []
	for i in range(0, track.count, RIB_EVERY):
		if (track.is_gap(i) and not track.is_gap_end(i)) or track.in_tunnel(i) or track.in_fork(i):
			continue
		var u := track.up_at(i)
		var pos := track.point(i) - u * (Track.SLAB_DEPTH + 0.03)
		xforms.append(Transform3D(_scaled_basis(track.right(i), u, -track.fwd(i), Vector3(Track.WIDTH * 0.92, 0.06, 0.4)), pos))
		var in_loop := false
		for lr in track.loop_ranges:
			in_loop = in_loop or (i >= lr.x and i <= lr.y)
		cols.append(Color(1.0, 0.35, 0.85) if in_loop else Color(0.15, 0.8, 1.0))
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.emission_enabled = true
	mat.emission = Color(0.5, 0.7, 1.0)
	mat.emission_energy_multiplier = 2.5
	_multimesh(BoxMesh.new(), xforms, mat, [], cols)


# -------------------------------------------------------------- start lights --

## Five start lamps hung under the start arch, driven by the countdown.
func _build_start_gantry() -> void:
	var p := track.point(0)
	var f := track.fwd(0)
	var r := track.right(0)
	var panel := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(13.0, 1.6, 0.5)
	bm.material = _mat(Color(0.03, 0.03, 0.05), 0.7, 0.3)
	panel.mesh = bm
	panel.transform = Transform3D(Basis.looking_at(f, Vector3.UP), p + Vector3.UP * 7.3 - f * 0.8)
	add_child(panel)
	for k in 5:
		var lamp := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.52
		sm.height = 1.04
		sm.radial_segments = 16
		sm.rings = 8
		var m := _glow(Color(0.15, 0.02, 0.02), 0.2)
		sm.material = m
		lamp.mesh = sm
		lamp.position = p + Vector3.UP * 7.3 - f * 1.1 + r * (k - 2) * 2.4
		add_child(lamp)
		_start_lamps.append(m)


## lit: number of red lamps on (0..5); go: all green.
func set_start_lights(lit: int, go: bool) -> void:
	for k in _start_lamps.size():
		var m := _start_lamps[k]
		if go:
			m.albedo_color = Color(0.2, 1.0, 0.35)
			m.emission = Color(0.2, 1.0, 0.35)
			m.emission_energy_multiplier = 6.0
		elif k < lit:
			m.albedo_color = Color(1.0, 0.1, 0.08)
			m.emission = Color(1.0, 0.1, 0.08)
			m.emission_energy_multiplier = 6.0
		else:
			m.albedo_color = Color(0.15, 0.02, 0.02)
			m.emission = Color(0.15, 0.02, 0.02)
			m.emission_energy_multiplier = 0.2


# -------------------------------------------------------------- searchlights --

func _build_searchlights() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	if not world.theme["searchlights"]:
		return
	var count := 6 if Graphics.high_quality else 3
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/searchlight.gdshader")
	var beam := CylinderMesh.new()
	beam.top_radius = 26.0
	beam.bottom_radius = 1.0
	beam.height = 700.0
	beam.radial_segments = 24
	beam.cap_top = false
	beam.cap_bottom = false
	for k in count:
		var ang := TAU * k / count + rng.randf_range(-0.2, 0.2)
		var pivot := Node3D.new()
		pivot.position = WorldBuilder.CENTER + Vector3(cos(ang) * 420.0, WorldBuilder.FLOOR_Y + rng.randf_range(60.0, 150.0), sin(ang) * 420.0)
		add_child(pivot)
		var mi := MeshInstance3D.new()
		mi.mesh = beam
		mi.material_override = mat
		mi.position = Vector3(0, 350.0, 0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(mi)
		pivot.set_meta("speed", rng.randf_range(0.12, 0.25) * (1.0 if k % 2 == 0 else -1.0))
		pivot.set_meta("phase", rng.randf() * TAU)
		pivot.set_meta("tilt", rng.randf_range(0.35, 0.6))
		_searchlights.append(pivot)


## Applies the current Graphics settings (called via the "gfx" group).
func apply_graphics() -> void:
	for p in _searchlights:
		p.visible = Graphics.get_value("searchlights")
	if _motes != null:
		_motes.visible = Graphics.get_value("motes")
		_motes.emitting = _motes.visible
	for l in _lamp_lights:
		l.visible = Graphics.get_value("lamp_lights")


func _process(delta: float) -> void:
	_time += delta
	if follow != null and _motes != null and _motes.visible:
		_motes.global_position = follow.global_position
	for p in _searchlights:
		if not p.visible:
			continue
		var yaw: float = p.get_meta("phase") + _time * float(p.get_meta("speed"))
		var tilt: float = p.get_meta("tilt") + sin(_time * 0.3 + float(p.get_meta("phase"))) * 0.12
		p.rotation = Vector3(tilt, yaw, 0.0)


# ------------------------------------------------- tower screens / antennas --

func _build_tower_screens() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var xforms := []
	var custom := []
	for t in world.towers:
		var pos: Vector3 = t[0]
		var size: Vector3 = t[1]
		if size.y < 60.0 or rng.randf() > 0.45:
			continue
		var yaw: float = t[2] if t.size() > 2 else 0.0
		var to_c := (WorldBuilder.CENTER - pos)
		to_c.y = 0.0
		# Pick the face toward the city centre in the tower's own frame.
		var local := Basis(Vector3.UP, -yaw) * to_c
		var n_local := Vector3(signf(local.x), 0, 0) if absf(local.x) > absf(local.z) else Vector3(0, 0, signf(local.z))
		var n := Basis(Vector3.UP, yaw) * n_local
		var face_w := size.z if absf(n_local.x) > 0.0 else size.x
		var half_depth := (size.x if absf(n_local.x) > 0.0 else size.z) * 0.5
		var w := face_w * rng.randf_range(0.72, 0.92)
		var h := minf(size.y * 0.3, w * rng.randf_range(0.36, 0.62))   # wide, like the logo
		var cy := pos.y + size.y * rng.randf_range(0.0, 0.25)
		var center := Vector3(pos.x, cy, pos.z) + n * (half_depth + 0.4)
		var x := Vector3.UP.cross(n)
		xforms.append(Transform3D(_scaled_basis(x, Vector3.UP, n, Vector3(w, h, 1)), center))
		var tint: Color = WorldBuilder.ACCENTS[rng.randi() % WorldBuilder.ACCENTS.size()]
		custom.append(Color(tint.r, tint.g, tint.b, rng.randf() * 0.999))
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/holo_screen.gdshader")
	var logo: Texture2D = load("res://assets/ui/logo.png")
	mat.set_shader_parameter("logo_tex", logo)
	mat.set_shader_parameter("logo_aspect", float(logo.get_width()) / logo.get_height())
	_multimesh(q, xforms, mat, custom)


func _build_antennas() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 13
	var masts := []
	var tips := []
	for t in world.towers:
		var pos: Vector3 = t[0]
		var size: Vector3 = t[1]
		if size.y < 90.0 or rng.randf() > 0.6:
			continue
		var top := pos + Vector3(rng.randf_range(-0.3, 0.3) * size.x, size.y * 0.5, rng.randf_range(-0.3, 0.3) * size.z)
		var h := rng.randf_range(12.0, 34.0)
		masts.append(Transform3D(Basis.from_scale(Vector3(1, h, 1)), top + Vector3.UP * h * 0.5))
		tips.append(Transform3D(Basis(), top + Vector3.UP * (h + 0.6)))
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.15
	cyl.bottom_radius = 0.6
	cyl.height = 1.0
	cyl.radial_segments = 6
	_multimesh(cyl, masts, _mat(Color(0.08, 0.08, 0.1)))
	var sphere := SphereMesh.new()
	sphere.radius = 0.9
	sphere.height = 1.8
	sphere.radial_segments = 8
	sphere.rings = 4
	var bmat := ShaderMaterial.new()
	bmat.shader = load("res://shaders/beacon.gdshader")
	bmat.set_shader_parameter("color", Color(1.0, 0.25, 0.85))
	bmat.set_shader_parameter("rate", 0.7)
	_multimesh(sphere, tips, bmat)


# ---------------------------------------------------------------------- haze --

## A slow-drifting haze layer between the track and the city floor.
func _build_haze() -> void:
	var hz: Dictionary = world.theme["haze"]
	if hz.is_empty():
		return
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(3000, 3000)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/haze.gdshader")
	if hz.has("color"):
		mat.set_shader_parameter("color", hz["color"])
	pm.material = mat
	mi.mesh = pm
	mi.position = Vector3(WorldBuilder.CENTER.x, hz.get("y", -24.0), WorldBuilder.CENTER.z)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# ------------------------------------------------------------- sector gates --

## Holographic gates splitting the lap into three sectors (the HUD flashes
## a split time as you pass each one).
func _build_sector_gates() -> void:
	sector_marks = [0]
	var holo := load("res://shaders/hologram.gdshader")
	for k in [1, 2]:
		var i := int(track.count * k / 3.0)
		var guard := 0
		while not _clear_spot(i, 6) and guard < 120:
			i = track.wrapi_idx(i + 3)
			guard += 3
		sector_marks.append(i)
		var p := track.point(i)
		var r := track.right(i)
		var u := track.up_at(i)
		var f := track.fwd(i)
		var col: Color = [Neon.LIME, Neon.VIOLET][k - 1]
		var half := Track.WIDTH * 0.5 + 0.9
		for side in [-1.0, 1.0]:
			var pillar := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.5, 8.5, 0.5)
			bm.material = _glow(col, 2.2)
			pillar.mesh = bm
			pillar.transform = Transform3D(Basis(r, u, -f), p + r * half * side + u * 4.25)
			add_child(pillar)
		var band := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(Track.WIDTH + 2.0, 2.2)
		var mat := ShaderMaterial.new()
		mat.shader = holo
		mat.set_shader_parameter("tint", col)
		mat.set_shader_parameter("intensity", 1.1)
		q.material = mat
		band.mesh = q
		band.transform = Transform3D(Basis(r, u, -f), p + u * 7.6)
		band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(band)
		for face in [0.0, PI]:
			var label := Label3D.new()
			label.text = "SECTOR %d" % (k + 1)
			label.font_size = 96
			label.pixel_size = 0.012
			label.modulate = Color(1, 1, 1).lerp(col, 0.4)
			# Dark outline and a later draw than the holo band keep it legible.
			label.outline_size = 18
			label.outline_modulate = Color(0.02, 0.02, 0.06, 0.85)
			label.render_priority = 2
			label.outline_render_priority = 1
			label.double_sided = false
			label.transform = Transform3D(Basis(r, u, -f) * Basis(Vector3.UP, face), p + u * 7.6 + (-f if face == 0.0 else f) * 0.06)
			add_child(label)


# -------------------------------------------------------------------- motes --

## Tiny glowing motes drifting in the air around the camera: depth cues
## everywhere you look, for almost no cost.
func _build_motes() -> void:
	_motes = GPUParticles3D.new()
	_motes.amount = Graphics.particles(260)
	_motes.lifetime = 9.0
	_motes.preprocess = 9.0
	_motes.local_coords = false
	_motes.visibility_aabb = AABB(Vector3(-70, -40, -70), Vector3(140, 80, 140))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(55, 22, 55)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.2
	pm.initial_velocity_max = 1.1
	pm.gravity = Vector3(0, 0.08, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.4
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.colors = PackedColorArray([Color(0.1, 0.9, 1.0), Color(0.9, 0.9, 1.0), Color(1.0, 0.3, 0.8)])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_initial_ramp = gt
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 0.8, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	pm.color_ramp = ft
	_motes.process_material = pm
	_motes.draw_pass_1 = CarVisuals._glow_quad(0.14)
	add_child(_motes)
