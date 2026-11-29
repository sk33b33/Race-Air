class_name Track
extends Node3D
## Builds the circuit from a closed centripetal Catmull-Rom spline:
## road surface, side walls, a ramp + jump gap, boost pads and the
## start/finish arch. Also answers "where am I on the track?" queries
## for race progress, respawns and AI.

const WIDTH := 18.0
const WALL_HEIGHT := 3.0
const SLAB_DEPTH := 1.4      ## visual thickness of the road deck
const PYLON_EVERY := 26      ## samples between support pylons
const FLOOR_Y := -40.0
const RING_FRACTIONS := [0.16, 0.36, 0.64, 0.8, 0.94]
const SPACING := 2.0
const LAYER_TRACK := 1

## Control points (x, y, z) in metres. Start line sits at the origin,
## cars launch toward -Z. The tight cluster around x=170 is the ramp:
## lip at z=-42, an invisible apex inside the gap, landing at z=-16.
const CONTROL_POINTS := [
	Vector3(0, 0, 30), Vector3(0, 0, -60), Vector3(6, 0, -150), Vector3(36, 0, -214),
	Vector3(96, 0, -236), Vector3(150, 1, -206), Vector3(170, 3, -140), Vector3(170, 6.5, -80),
	Vector3(170, 10, -42), Vector3(170, 12.5, -29), Vector3(170, 8.5, -16), Vector3(170, 4, 20),
	Vector3(164, 1, 80), Vector3(134, 2, 124), Vector3(86, 5, 140), Vector3(40, 2, 116),
	Vector3(14, 0, 80)]
const GAP_START_XZ := Vector2(170, -42)
const GAP_END_XZ := Vector2(170, -16)
const BOOST_PAD_FRACTIONS := [0.06, 0.30, 0.47, 0.70, 0.86]

var points := PackedVector3Array()
var fwds := PackedVector3Array()
var rights := PackedVector3Array()
var ups := PackedVector3Array()
var count := 0
var gap_start := 0
var gap_end := 0
var length_m := 0.0


func build() -> void:
	_sample_spline()
	_find_gap()
	_build_road_and_walls()
	_build_rails()
	_build_pylons()
	_build_rings()
	_build_markers()
	_build_boost_pads()
	_build_start_arch()


# ---------------------------------------------------------------- sampling --

func _cr_point(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	# Centripetal Catmull-Rom (alpha = 0.5): no cusps with uneven spacing.
	var t0 := 0.0
	var t1 := t0 + pow(p0.distance_to(p1), 0.5)
	var t2 := t1 + pow(p1.distance_to(p2), 0.5)
	var t3 := t2 + pow(p2.distance_to(p3), 0.5)
	var tt := lerpf(t1, t2, t)
	var a1 := p0 * ((t1 - tt) / (t1 - t0)) + p1 * ((tt - t0) / (t1 - t0))
	var a2 := p1 * ((t2 - tt) / (t2 - t1)) + p2 * ((tt - t1) / (t2 - t1))
	var a3 := p2 * ((t3 - tt) / (t3 - t2)) + p3 * ((tt - t2) / (t3 - t2))
	var b1 := a1 * ((t2 - tt) / (t2 - t0)) + a2 * ((tt - t0) / (t2 - t0))
	var b2 := a2 * ((t3 - tt) / (t3 - t1)) + a3 * ((tt - t1) / (t3 - t1))
	return b1 * ((t2 - tt) / (t2 - t1)) + b2 * ((tt - t1) / (t2 - t1))


func _sample_spline() -> void:
	var cp := CONTROL_POINTS
	var n := cp.size()
	var dense := PackedVector3Array()
	for i in n:
		var p0: Vector3 = cp[(i - 1 + n) % n]
		var p1: Vector3 = cp[i]
		var p2: Vector3 = cp[(i + 1) % n]
		var p3: Vector3 = cp[(i + 2) % n]
		for s in 80:
			dense.append(_cr_point(p0, p1, p2, p3, s / 80.0))
	# Resample at uniform arc length.
	var raw := PackedVector3Array()
	raw.append(dense[0])
	var carry := 0.0
	var total := 0.0
	for i in range(1, dense.size() + 1):
		var a := dense[i - 1]
		var b := dense[i % dense.size()]
		var seg := a.distance_to(b)
		total += seg
		var d := SPACING - carry
		while d <= seg:
			raw.append(a.lerp(b, d / seg))
			d += SPACING
		carry = seg - (d - SPACING)
	if raw[raw.size() - 1].distance_to(raw[0]) < SPACING * 0.5:
		raw.remove_at(raw.size() - 1)
	length_m = total
	# Rotate so index 0 is the start line (closest to the origin).
	var start := 0
	var best := INF
	for i in raw.size():
		var dd := Vector2(raw[i].x, raw[i].z).length()
		if dd < best:
			best = dd
			start = i
	count = raw.size()
	points.resize(count)
	for i in count:
		points[i] = raw[(i + start) % count]
	fwds.resize(count)
	rights.resize(count)
	ups.resize(count)
	for i in count:
		var f := (points[(i + 1) % count] - points[(i - 1 + count) % count]).normalized()
		var r := f.cross(Vector3.UP).normalized()
		fwds[i] = f
		rights[i] = r
		ups[i] = r.cross(f).normalized()


func _find_gap() -> void:
	gap_start = _nearest_xz(GAP_START_XZ)
	gap_end = _nearest_xz(GAP_END_XZ)


func _nearest_xz(p: Vector2) -> int:
	var best := INF
	var idx := 0
	for i in count:
		var d := Vector2(points[i].x, points[i].z).distance_squared_to(p)
		if d < best:
			best = d
			idx = i
	return idx


# ------------------------------------------------------------------ queries --

func wrapi_idx(i: int) -> int:
	return posmod(i, count)


func point(i: int) -> Vector3:
	return points[posmod(i, count)]


func fwd(i: int) -> Vector3:
	return fwds[posmod(i, count)]


func right(i: int) -> Vector3:
	return rights[posmod(i, count)]


func up_at(i: int) -> Vector3:
	return ups[posmod(i, count)]


func index_ahead(i: int, metres: float) -> int:
	return posmod(i + int(metres / SPACING), count)


func is_gap(i: int) -> bool:
	return posmod(i - gap_start, count) <= posmod(gap_end - gap_start, count)


## Metres from index i forward to the lip of the gap (0 if inside it).
func distance_to_gap(i: int) -> float:
	if is_gap(i):
		return 0.0
	return posmod(gap_start - i, count) * SPACING


## Nearest sample, searching a window around `hint` first.
func nearest_index(pos: Vector3, hint: int) -> int:
	var best := INF
	var idx := hint
	for k in range(-12, 40):
		var i := posmod(hint + k, count)
		var d := points[i].distance_squared_to(pos)
		if d < best:
			best = d
			idx = i
	if best > 35.0 * 35.0:
		for i in count:
			var d := points[i].distance_squared_to(pos)
			if d < best:
				best = d
				idx = i
	return idx


func spawn_transform(i: int, lateral: float, height := 1.1) -> Transform3D:
	var p := point(i) + right(i) * lateral + up_at(i) * height
	return Transform3D(Basis.looking_at(fwd(i), up_at(i)), p)


# ----------------------------------------------------------------- geometry --

func _build_road_and_walls() -> void:
	var road := SurfaceTool.new()
	road.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wall := SurfaceTool.new()
	wall.begin(Mesh.PRIMITIVE_TRIANGLES)
	var under := SurfaceTool.new()
	under.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var no_collide := PackedVector3Array()
	var half := WIDTH * 0.5
	var dist := 0.0
	for i in count:
		var j := (i + 1) % count
		var seg := points[i].distance_to(points[j])
		if is_gap(i) and i != gap_end:
			dist += seg
			continue
		var li := points[i] - rights[i] * half
		var ri := points[i] + rights[i] * half
		var lj := points[j] - rights[j] * half
		var rj := points[j] + rights[j] * half
		var v0 := dist
		var v1 := dist + seg
		_quad(road, faces, li, ri, rj, lj, ups[i], ups[j], Vector2(0, v0), Vector2(1, v0), Vector2(1, v1), Vector2(0, v1))
		# Walls (inner faces), u = distance along, v = 0 bottom .. 1 top.
		var hi := ups[i] * WALL_HEIGHT
		var hj := ups[j] * WALL_HEIGHT
		_quad(wall, faces, li, lj, lj + hj, li + hi, rights[i], rights[j], Vector2(v0, 0), Vector2(v1, 0), Vector2(v1, 1), Vector2(v0, 1))
		_quad(wall, faces, ri, ri + hi, rj + hj, rj, -rights[i], -rights[j], Vector2(v0, 0), Vector2(v0, 1), Vector2(v1, 1), Vector2(v1, 0))
		# Deck underside: outer skirts and the bottom face (visual only).
		var di := -ups[i] * SLAB_DEPTH
		var dj := -ups[j] * SLAB_DEPTH
		_quad(under, no_collide, li, li + di, lj + dj, lj, -rights[i], -rights[j], Vector2(0, v0), Vector2(0.08, v0), Vector2(0.08, v1), Vector2(0, v1))
		_quad(under, no_collide, ri, rj, rj + dj, ri + di, rights[i], rights[j], Vector2(1, v0), Vector2(1, v1), Vector2(0.92, v1), Vector2(0.92, v0))
		_quad(under, no_collide, li + di, ri + di, rj + dj, lj + dj, -ups[i], -ups[j], Vector2(0.08, v0), Vector2(0.92, v0), Vector2(0.92, v1), Vector2(0.08, v1))
		dist += seg
	# Front face of the landing so short jumps hit a wall instead of slipping under.
	var g := gap_end
	var gl := points[g] - rights[g] * half
	var gr := points[g] + rights[g] * half
	var down := Vector3.DOWN * 4.0
	_quad(wall, faces, gl, gr, gr + down, gl + down, -fwds[g], -fwds[g], Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0))

	var road_mat := ShaderMaterial.new()
	road_mat.shader = load("res://shaders/road.gdshader")
	var wall_mat := ShaderMaterial.new()
	wall_mat.shader = load("res://shaders/wall.gdshader")
	var road_mesh := MeshInstance3D.new()
	road_mesh.mesh = road.commit()
	road_mesh.material_override = road_mat
	add_child(road_mesh)
	var under_mesh := MeshInstance3D.new()
	under_mesh.mesh = under.commit()
	var under_mat := ShaderMaterial.new()
	under_mat.shader = load("res://shaders/track_under.gdshader")
	under_mesh.material_override = under_mat
	add_child(under_mesh)
	var wall_mesh := MeshInstance3D.new()
	wall_mesh.mesh = wall.commit()
	wall_mesh.material_override = wall_mat
	wall_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wall_mesh)

	var body := StaticBody3D.new()
	body.collision_layer = LAYER_TRACK
	body.collision_mask = 0
	var pm := PhysicsMaterial.new()
	pm.friction = 0.2
	body.physics_material_override = pm
	var cs := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	cs.shape = shape
	body.add_child(cs)
	add_child(body)


func _quad(st: SurfaceTool, faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		na: Vector3, nb: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2) -> void:
	var tris := [[a, na, ua], [b, na, ub], [c, nb, uc], [a, na, ua], [c, nb, uc], [d, nb, ud]]
	for t in tris:
		st.set_normal(t[1])
		st.set_uv(t[2])
		st.add_vertex(t[0])
		faces.append(t[0])


func _emissive(color: Color, energy := 4.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


func _strip(i: int, length: float, width: float, color: Color, lateral := 0.0, energy := 4.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(width, length)
	pm.material = _emissive(color, energy)
	mi.mesh = pm
	mi.transform = Transform3D(Basis.looking_at(fwd(i), up_at(i)), point(i) + right(i) * lateral + up_at(i) * 0.03)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _build_markers() -> void:
	var amber := Color(1.0, 0.55, 0.05)
	# Chevrons on the ramp run-up warn about the jump.
	for k in range(4, 40, 6):
		_strip(gap_start - k, 0.9, WIDTH * 0.8, amber, 0.0, 1.4)
	_strip(gap_start, 1.2, WIDTH, Color(1.0, 0.2, 0.1), 0.0, 3.0)
	_strip(gap_end, 1.2, WIDTH, amber, 0.0, 3.0)
	# Glowing posts at the lip so the gap reads from distance.
	for side in [-1.0, 1.0]:
		for gi in [gap_start, gap_end]:
			var post := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.6, 6.0, 0.6)
			bm.material = _emissive(amber, 5.0)
			post.mesh = bm
			post.position = point(gi) + right(gi) * (WIDTH * 0.5 + 0.4) * side + Vector3.UP * 3.0
			add_child(post)


func _build_boost_pads() -> void:
	var shader := load("res://shaders/boost_pad.gdshader")
	for f in BOOST_PAD_FRACTIONS:
		var i := int(f * count)
		for lateral in [-4.5, 4.5]:
			var mi := MeshInstance3D.new()
			var pm := PlaneMesh.new()
			pm.size = Vector2(4.0, 6.0)
			var mat := ShaderMaterial.new()
			mat.shader = shader
			pm.material = mat
			mi.mesh = pm
			var xf := Transform3D(Basis.looking_at(fwd(i), up_at(i)), point(i) + right(i) * lateral + up_at(i) * 0.04)
			mi.transform = xf
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			var area := BoostPad.new()
			area.transform = xf
			add_child(area)


func _build_start_arch() -> void:
	var i := 0
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/checker.gdshader")
	var line := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(WIDTH, 2.0)
	pm.material = mat
	line.mesh = pm
	line.transform = Transform3D(Basis.looking_at(fwd(i), up_at(i)), point(i) + up_at(i) * 0.03)
	add_child(line)
	var cyan := Color(0.1, 0.9, 1.0)
	var pink := Color(1.0, 0.25, 0.8)
	for side in [-1.0, 1.0]:
		var pillar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.0, 9.0, 1.0)
		bm.material = _emissive(cyan, 3.0)
		pillar.mesh = bm
		pillar.position = point(i) + right(i) * (WIDTH * 0.5 + 0.8) * side + Vector3.UP * 4.5
		add_child(pillar)
	var beam := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(WIDTH + 2.6, 1.2, 1.0)
	bb.material = _emissive(pink, 3.0)
	beam.mesh = bb
	beam.transform = Transform3D(Basis.looking_at(fwd(i), Vector3.UP), point(i) + Vector3.UP * 9.0)
	add_child(beam)
	var sign_label := Label3D.new()
	sign_label.text = "RACE AIR"
	sign_label.font_size = 160
	sign_label.pixel_size = 0.01
	sign_label.outline_size = 0
	sign_label.modulate = Color(1, 1, 1)
	sign_label.transform = Transform3D(Basis.looking_at(fwd(i), Vector3.UP), point(i) + Vector3.UP * 9.0 - fwd(i) * 0.55)
	add_child(sign_label)


# ------------------------------------------------------------- set dressing --

## Glowing tube rails along the top of both barriers.
func _build_rails() -> void:
	var sides := [[-1.0, Color(0.1, 0.9, 1.0)], [1.0, Color(1.0, 0.3, 0.8)]]
	var shader := load("res://shaders/rail.gdshader")
	for sd in sides:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var radius := 0.16
		var segs := 6
		for i in count:
			var j := (i + 1) % count
			if is_gap(i) and i != gap_end:
				continue
			var ci: Vector3 = points[i] + rights[i] * (WIDTH * 0.5) * sd[0] + ups[i] * WALL_HEIGHT
			var cj: Vector3 = points[j] + rights[j] * (WIDTH * 0.5) * sd[0] + ups[j] * WALL_HEIGHT
			for k in segs:
				var a0 := TAU * k / segs
				var a1 := TAU * (k + 1) / segs
				var ni0 := rights[i] * cos(a0) + ups[i] * sin(a0)
				var ni1 := rights[i] * cos(a1) + ups[i] * sin(a1)
				var nj0 := rights[j] * cos(a0) + ups[j] * sin(a0)
				var nj1 := rights[j] * cos(a1) + ups[j] * sin(a1)
				for vn in [[ci, ni0], [cj, nj0], [cj, nj1], [ci, ni0], [cj, nj1], [ci, ni1]]:
					st.set_normal(vn[1])
					st.add_vertex(vn[0] + vn[1] * radius)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("color", sd[1])
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


## Support pylons from the deck down to the city floor (MultiMesh).
func _build_pylons() -> void:
	var cols := []
	for i in range(0, count, PYLON_EVERY):
		if is_gap(i):
			continue
		cols.append(i)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.6
	cyl.bottom_radius = 2.4
	cyl.height = 1.0
	cyl.radial_segments = 10
	mm.mesh = cyl
	mm.instance_count = cols.size()
	var heads := MultiMesh.new()
	heads.transform_format = MultiMesh.TRANSFORM_3D
	var head_mesh := BoxMesh.new()
	head_mesh.size = Vector3(WIDTH * 0.75, 1.0, 3.0)
	heads.mesh = head_mesh
	heads.instance_count = cols.size()
	for n in cols.size():
		var i: int = cols[n]
		var top := points[i] - ups[i] * SLAB_DEPTH
		var h := top.y - FLOOR_Y
		mm.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3(1, h, 1)), Vector3(top.x, FLOOR_Y + h * 0.5, top.z)))
		var flat := Vector3(fwds[i].x, 0.0, fwds[i].z).normalized()
		heads.set_instance_transform(n, Transform3D(Basis.looking_at(flat, Vector3.UP), top - Vector3.UP * 0.5))
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/pylon.gdshader")
	for m in [mm, heads]:
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = m
		mmi.material_override = mat
		add_child(mmi)


## Holographic rings the track threads through.
func _build_rings() -> void:
	var shader := load("res://shaders/holo_ring.gdshader")
	var colors := [Color(0.1, 0.9, 1.0), Color(1.0, 0.3, 0.8)]
	for n in RING_FRACTIONS.size():
		var i := int(RING_FRACTIONS[n] * count)
		if is_gap(i) or distance_to_gap(i) < 60.0:
			continue
		for layer in 2:
			var tm := TorusMesh.new()
			tm.inner_radius = 13.2 + layer * 1.6
			tm.outer_radius = 13.8 + layer * 1.6 - layer * 0.35
			tm.rings = 64
			tm.ring_segments = 6
			var mat := ShaderMaterial.new()
			mat.shader = shader
			mat.set_shader_parameter("color", colors[n % 2])
			mat.set_shader_parameter("energy", 2.2 if layer == 0 else 0.9)
			tm.material = mat
			var mi := MeshInstance3D.new()
			mi.mesh = tm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# Torus axis is local Y: rotate it to point along the track.
			var b := Basis.looking_at(fwd(i), Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5)
			mi.transform = Transform3D(b, point(i) + up_at(i) * 3.0)
			add_child(mi)
