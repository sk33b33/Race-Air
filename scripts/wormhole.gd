class_name Wormhole
extends Node3D
## A pair of portals on the track. Driving through the entrance throws the car
## out of the exit further along the road (a shortcut), keeping its speed.
## The race manager's progress is shifted so places stay correct.

const RADIUS := 9.5            ## portal disc radius (m); the road is 18 m wide
const COOLDOWN := 3.0          ## s before the same car can use a portal again
const COLOR_IN := Color(0.2, 0.75, 1.0)
const COLOR_OUT := Color(1.0, 0.55, 0.15)

var track: Track
var entry := 0                 ## entrance sample
var exit := 0                  ## exit sample (further along the road)
signal used(car: Car)

var _last := {}
var _discs: Array[ShaderMaterial] = []
var _flash := 0.0


func setup(t: Track, a: int, b: int) -> void:
	track = t
	entry = a
	exit = b
	_build_portal(a, COLOR_IN)
	_build_portal(b, COLOR_OUT)
	_build_trigger()


## Samples skipped by the jump.
func skip() -> int:
	return posmod(exit - entry, track.count)


func _build_portal(i: int, color: Color) -> void:
	var up := track.up_at(i)
	var centre := track.point(i) + up * (RADIUS * 0.8)
	var basis := Basis.looking_at(track.fwd(i), up)
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(RADIUS * 2.0, RADIUS * 2.0)
	mi.mesh = qm
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/wormhole.gdshader")
	mat.set_shader_parameter("color", color)
	mi.material_override = mat
	mi.transform = Transform3D(basis, centre)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_discs.append(mat)
	# Glowing frame: a torus around the disc.
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = RADIUS - 0.25
	tm.outer_radius = RADIUS + 0.25
	tm.rings = 48
	tm.ring_segments = 8
	ring.mesh = tm
	var rm := StandardMaterial3D.new()
	rm.albedo_color = color
	rm.emission_enabled = true
	rm.emission = color
	rm.emission_energy_multiplier = 3.0
	ring.material_override = rm
	# TorusMesh lies in the XZ plane; stand it up so its axis points along the road.
	ring.transform = Transform3D(basis * Basis(Vector3.RIGHT, PI / 2.0), centre)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)


func _build_trigger() -> void:
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 2
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(Track.WIDTH, RADIUS * 1.6, 2.0)
	cs.shape = box
	area.add_child(cs)
	area.transform = Transform3D(Basis.looking_at(track.fwd(entry), track.up_at(entry)),
			track.point(entry) + track.up_at(entry) * RADIUS * 0.7)
	add_child(area)
	area.body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node) -> void:
	if not (body is Car):
		return
	var car := body as Car
	if car.demolished or car.warping or car.magnet_time > 0.0:
		return
	var now := Time.get_ticks_msec() / 1000.0
	var id := car.get_instance_id()
	if _last.has(id) and now - _last[id] < COOLDOWN:
		return
	_last[id] = now
	# Keep the lateral position and the speed, re-aimed along the exit road.
	var lateral := (car.global_position - track.point(entry)).dot(track.right(entry))
	lateral = clampf(lateral, -Track.WIDTH * 0.35, Track.WIDTH * 0.35)
	var speed := maxf(car.linear_velocity.length(), 12.0)
	var xf := track.spawn_transform(exit, lateral, 1.2)
	var skipped := skip()
	car.warp(xf, track.fwd(exit) * speed)
	car.track_index = exit
	car.safe_index = exit
	car.progress += skipped
	_flash = 1.0
	used.emit(car)


func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta * 2.5)
	for m in _discs:
		m.set_shader_parameter("flash", _flash * 1.5)
