class_name MagnetTrap
extends Node3D
## A magnetic trap: a row of glowing tiles on the road. A car that drives over
## them is pulled up to a temporary ceiling track above the road and drives
## along it upside down with its controls reversed. The ceiling exists only
## while someone is held by it; it fades away when the last car lets go.

const CEILING_HEIGHT := 9.0     ## m above the road
const CEILING_SAMPLES := 60     ## ceiling length in track samples (x2 m)
const MAX_SECONDS := 5.0        ## longest a car stays magnetised
const COOLDOWN := 6.0           ## s before the same car can be grabbed again
const TILE_LENGTH := 6.0
const COLOR := Color(1.0, 0.8, 0.1)
const FIELD := Color(0.45, 0.25, 1.0)

var track: Track
var index := 0                  ## sample of the tile row
signal grabbed(car: Car)

var _riders := {}               ## Car -> true while held by this trap
var _last := {}                 ## instance id -> time of last grab
var _ceiling_body: StaticBody3D
var _ceiling_mat: StandardMaterial3D
var _deck_mat: ShaderMaterial
var _deck_mi: MeshInstance3D
var _fade := 0.0
var preview := false   # screenshot cam: keep the ceiling shown
var _tiles: Array[MeshInstance3D] = []
var _t := 0.0


func setup(t: Track, i: int) -> void:
	track = t
	index = i
	_build_tiles()
	_build_gantry()
	_build_ceiling()
	_build_trigger()


func is_active() -> bool:
	return not _riders.is_empty()


func _tile_mat(energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = COLOR
	m.emission_enabled = true
	m.emission = COLOR
	m.emission_energy_multiplier = energy
	return m


func _build_tiles() -> void:
	var half := Track.WIDTH * 0.5
	var n := 3
	var w := Track.WIDTH / n
	for k in n:
		var lat := -half + w * (k + 0.5)
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(w - 0.8, TILE_LENGTH)
		mi.mesh = pm
		mi.material_override = _tile_mat(2.0)
		mi.transform = Transform3D(Basis.looking_at(track.fwd(index), track.up_at(index)),
				track.point(index) + track.right(index) * lat + track.up_at(index) * 0.05)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_tiles.append(mi)
		# Dark inner square so the tile reads as a plate with a lit border.
		var inner := MeshInstance3D.new()
		var ip := PlaneMesh.new()
		ip.size = Vector2(w - 2.0, TILE_LENGTH - 1.2)
		inner.mesh = ip
		var dm := StandardMaterial3D.new()
		dm.albedo_color = Color(0.03, 0.02, 0.08)
		inner.material_override = dm
		inner.position = Vector3(0, 0.02, 0)
		inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.add_child(inner)


## Warning gantry over the tiles: two posts and a bar at ceiling height.
func _build_gantry() -> void:
	var half := Track.WIDTH * 0.5
	var mat := StandardMaterial3D.new()
	mat.albedo_color = FIELD
	mat.emission_enabled = true
	mat.emission = FIELD
	mat.emission_energy_multiplier = 4.0
	var base := track.point(index)
	var up := track.up_at(index)
	var rt := track.right(index)
	for side in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.5, CEILING_HEIGHT, 0.5)
		post.mesh = bm
		post.material_override = mat
		post.position = base + rt * (half + 0.4) * side + up * CEILING_HEIGHT * 0.5
		add_child(post)
	var bar := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(Track.WIDTH + 1.4, 0.5, 0.5)
	bar.mesh = bb
	bar.material_override = mat
	bar.transform = Transform3D(Basis.looking_at(track.fwd(index), up), base + up * CEILING_HEIGHT)
	add_child(bar)


func _build_ceiling() -> void:
	# Deck: the same glass material as the road (UV.x across, UV.y metres
	# along). Side walls: a faint translucent field. Both fade with _fade.
	var deck := SurfaceTool.new()
	deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var half := Track.WIDTH * 0.5
	var wall_h := 3.0
	for k in CEILING_SAMPLES:
		var i := track.wrapi_idx(index + k)
		var j := track.wrapi_idx(i + 1)
		var ci := track.point(i) + track.up_at(i) * CEILING_HEIGHT
		var cj := track.point(j) + track.up_at(j) * CEILING_HEIGHT
		var li := ci - track.right(i) * half
		var ri := ci + track.right(i) * half
		var lj := cj - track.right(j) * half
		var rj := cj + track.right(j) * half
		var dn_i := -track.up_at(i)
		var dn_j := -track.up_at(j)
		var v0 := k * Track.SPACING
		var v1 := (k + 1) * Track.SPACING
		track._quad(deck, faces, li, ri, rj, lj, dn_i, dn_j, Vector2(0, v0), Vector2(1, v0), Vector2(1, v1), Vector2(0, v1))
		# Side walls hanging down so the car can't slide off the ceiling.
		track._quad(st, faces, li, lj, lj + dn_j * wall_h, li + dn_i * wall_h, track.right(i), track.right(j), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
		track._quad(st, faces, ri, ri + dn_i * wall_h, rj + dn_j * wall_h, rj, -track.right(i), -track.right(j), Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0))
	deck.generate_tangents()
	_deck_mi = MeshInstance3D.new()
	_deck_mi.mesh = deck.commit()
	_deck_mat = ShaderMaterial.new()
	_deck_mat.shader = load("res://shaders/road.gdshader")
	_deck_mat.set_shader_parameter("fade", 0.0)
	track._register_glass(_deck_mat)
	_deck_mi.material_override = _deck_mat
	_deck_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_deck_mi.visible = false
	add_child(_deck_mi)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	_ceiling_mat = StandardMaterial3D.new()
	_ceiling_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ceiling_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ceiling_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ceiling_mat.albedo_color = Color(FIELD.r, FIELD.g, FIELD.b, 0.0)
	mi.material_override = _ceiling_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_ceiling_body = StaticBody3D.new()
	_ceiling_body.collision_layer = 0          # switched on only while active
	_ceiling_body.collision_mask = 0
	var pm := PhysicsMaterial.new()
	pm.friction = 0.2
	_ceiling_body.physics_material_override = pm
	var cs := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	cs.shape = shape
	_ceiling_body.add_child(cs)
	add_child(_ceiling_body)


func _build_trigger() -> void:
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 2
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(Track.WIDTH, 3.0, TILE_LENGTH)
	cs.shape = box
	area.add_child(cs)
	area.transform = Transform3D(Basis.looking_at(track.fwd(index), track.up_at(index)),
			track.point(index) + track.up_at(index) * 1.0)
	add_child(area)
	area.body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node) -> void:
	if not (body is Car):
		return
	var car := body as Car
	if car.demolished or car.magnet_time > 0.0 or car.shock_time > 0.0:
		return
	var now := Time.get_ticks_msec() / 1000.0
	var id := car.get_instance_id()
	if _last.has(id) and now - _last[id] < COOLDOWN:
		return
	_last[id] = now
	car.magnetize(MAX_SECONDS)
	_riders[car] = true
	_ceiling_body.collision_layer = Track.LAYER_TRACK
	_fade = maxf(_fade, 0.3)
	grabbed.emit(car)


func _physics_process(delta: float) -> void:
	for car in _riders.keys():
		var gone: bool = not is_instance_valid(car) or car.magnet_time <= 0.0
		if not gone:
			var f := track.fwd(car.track_index)
			var fh := Vector3(f.x, 0.0, f.z)
			car.magnet_heading = fh.normalized() if fh.length() > 0.2 else Vector3.ZERO
			# Past the end of the ceiling: let go.
			var ahead := posmod(car.track_index - index + 6, track.count) - 6   # -6 .. count-7
			var high: bool = car.global_position.y - track.point(car.track_index).y > CEILING_HEIGHT + 5.0
			if ahead > CEILING_SAMPLES - 4 or ahead < -6 or high:
				car.end_magnet()
				gone = true
		if gone:
			_riders.erase(car)
	var target := 1.0 if (is_active() or preview) else 0.0
	_fade = move_toward(_fade, target, delta * (4.0 if target > _fade else 2.5))
	if _fade <= 0.01 and not is_active():
		_ceiling_body.collision_layer = 0


func _process(delta: float) -> void:
	_t += delta
	var pulse := 2.0 + 1.2 * sin(_t * 5.0)
	for tile in _tiles:
		(tile.material_override as StandardMaterial3D).emission_energy_multiplier = pulse
	_ceiling_mat.albedo_color = Color(FIELD.r, FIELD.g, FIELD.b, _fade * 0.28)
	_deck_mi.visible = _fade > 0.01
	_deck_mat.set_shader_parameter("fade", _fade)
