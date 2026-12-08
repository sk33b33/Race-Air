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

## Track layout lives in _layout(): control points (x, y, z in metres) with a
## roll angle each. Roll tilts the road around its direction of travel:
## positive tilts the road surface toward the driver's right (banks a right
## turn). The start line sits at the origin; cars launch toward -Z.
const LOOP_RADIUS := 18.0
const LOOP_OFFSET := 26.0     ## sideways shift across the loop so entry and exit roads clear
const LOOP_CENTER_Z := -100.0
const HEARTLINE := 0.9       ## roll axis height above the road (≈ car centre of mass)
const ROAD_STRIPS := 6        ## road split across its width so twisted sections stay smooth
const BOOST_PAD_FRACTIONS := [0.03, 0.30, 0.47, 0.62, 0.9]
const ORB_FRACTIONS := [0.10, 0.19, 0.38, 0.54, 0.70, 0.84]   ## where electric orbs hover (lap fractions)
const ORB_LATERAL := [-4.5, 3.5, 0.0, -3.0, 4.5, -1.0]      ## sideways offset per orb: always a free lane
var orb_indices: Array[int] = []
var orb_spots: Array[Vector2] = []   ## (sample, lateral offset m) of every orb, fork ones included; the AI steers round them

## Circuits. `layout` picks which one build() makes (Profile.track).
const LAYOUT_NAMES := ["SKYLINE CIRCUIT", "SPIRAL HEIGHTS", "CROSSOVER", "AURORA RIDGE"]
const LAYOUT_TAGS := ["2 km · two loops · helix · trapdoor · ceiling run", "Spiral · trapdoor · big jump · ceiling run", "Figure eight · 2 loops · jump · trapdoor · ceiling run", "Fast sweepers · chicane · loop · hill tunnel · jump"]
static var layout := 0

## Per-layout features, set by the layout function:
## jump gap (start, end) by XZ position, and 360-degree tunnels (start, end):
## the road curls up into a closed pipe you can drive all the way round.
var gap_xz: Array = []
var tunnels: Array = []
var layout_id := 0
var max_forks := 99                ## a layout can cap its forks (set in the layout function)
var space_after_main := 0          ## samples after the main jump's landing kept free of space gaps
var space_max_turn := 99.0         ## a space-jump run may turn at most this much (rad)
var fork_max_turn := 99.0          ## a fork site may turn at most this much (rad) over its length
var start_xz := Vector2.ZERO    ## the start line is the sample nearest this point
## Trapdoor (start, end XZ) dropping cars onto a lower road that runs under
## the main one and rises to merge back at lower_end_xz. Empty = none.
var trap_xz: Array = []
var lower_end_xz = Vector2.ZERO   ## Vector2 (XZ) or Vector3
const LOWER_DROP := 11.0       ## m the lower road sits beneath the main road
const LOWER_RAMP := 30         ## samples over which the lower road rises to merge
const MERGE_HOLE := 1.6        ## m: main deck is left open where the lower road is closer than this
var trapdoor := Vector2i(-1, -1)   ## main samples covered by the trapdoor
var lower_range := Vector2i(-1, -1)
var _drop := {}                    ## main sample -> lower road depth below it
var trap_node: Trapdoor
const TUNNEL_RADIUS := 10.5
const TUNNEL_BLEND := 7        ## samples over which road + walls morph into the pipe
const TUNNEL_SEGMENTS := 40    ## around the circumference

var _cp: Array[Vector3] = []
var _roll: Array[float] = []
var _loop_cps: Array[Vector2i] = []  ## first/last control point of each vertical loop
var _cork_cps: Array[Vector2i] = []  ## first/last control point of each roll section (ceiling runs)
var loop_ranges: Array[Vector2i] = []
var cork_ranges: Array[Vector2i] = []
var loop_range := Vector2i(-1, -1)  ## sample indices of the first loop (entry..exit)
var cork_range := Vector2i(-1, -1)  ## sample indices of the first roll section
var loop_top := -1                  ## sample index at the top of the loop
var tunnel_ranges: Array[Vector2i] = []  ## sample ranges of the tunnels (incl. blends)
var cork_mid := -1                  ## sample index where the corkscrew is upside down

var points := PackedVector3Array()
var fwds := PackedVector3Array()
var rights := PackedVector3Array()
var ups := PackedVector3Array()
var count := 0
var gap_start := 0
var gap_end := 0
## Extra "space jump" gaps (start, end sample) found by _find_space_gaps:
## a launch ramp, an open gap and a low-gravity flight zone to air roll in.
var space_gaps: Array[Vector2i] = []
## Magnetic traps: tile-row samples (each owns a temporary ceiling after it).
const MAGNET_FRACTIONS := [0.2, 0.5, 0.78]
var magnet_indices: Array[int] = []
var magnet_traps: Array[MagnetTrap] = []
## Wormholes: entrance samples; each throws the car WORMHOLE_SKIP samples ahead.
const WORMHOLE_FRACTIONS := [0.12, 0.40, 0.67]
const WORMHOLE_SKIP := 70
var wormhole_indices: Array[int] = []
var wormholes: Array[Wormhole] = []
## Forks: (start, end) samples where the road splits into two parallel roads
## (left = boost pads, right = electric orb) and comes back together.
const FORK_RAMP := 22          ## samples to pull apart / come back together
const FORK_MID := 12           ## samples run side by side
const FORK_SHIFT := 12.0       ## m each branch centre moves off the centre line
const FORK_FRACTIONS := [0.1, 0.33, 0.55, 0.78]
var fork_ranges: Array[Vector2i] = []
const SPACE_GAP_FRACTIONS := [0.28, 0.58, 0.86]
const SPACE_GAP_SAMPLES := 13        ## gap length: 26 m
const SPACE_RAMP_SAMPLES := 7        ## launch wedge length before the lip
const SPACE_RAMP_HEIGHT := 2.0
const SPACE_LAND_SAMPLES := 40      ## extra clearance after a space gap, where cars land
const SPACE_ZONE_PAD := 22           ## samples of low gravity either side of the gap
var length_m := 0.0


var _glass_mats: Array[ShaderMaterial] = []
var _glass_full := {}     ## material -> refracting shader
var _glass_lite := {}     ## material -> NO_REFRACTION variant


func build() -> void:
	add_to_group("gfx")
	_sample_spline()
	_find_gap()
	_find_space_gaps()
	_find_forks()
	_find_wormholes()
	_find_magnets()
	_build_road_and_walls()
	_build_lower_road()
	_build_rails()
	_build_pylons()
	_build_rings()
	_build_markers()
	_build_boost_pads()
	_build_space_ramps()
	_build_magnets()
	_build_wormholes()
	_build_forks()
	_build_orbs()
	_build_start_arch()
	_build_start_grid()
	if trapdoor.x >= 0:
		trap_node = Trapdoor.new()
		add_child(trap_node)
		trap_node.setup(self)


## Overhead info for menus, without building any geometry: centre line
## (XZ + height), length and feature counts of a layout.
static func preview(layout_index: int) -> Dictionary:
	var keep := layout
	layout = layout_index
	var t := Track.new()
	t._sample_spline()
	t._find_gap()
	layout = keep
	var pts := PackedVector3Array()
	for i in range(0, t.count, 2):
		pts.append(t.points[i])
	var inverted := 0
	for i in t.count:
		if t.ups[i].y < -0.5:
			inverted += 1
	var info := {
		"points": pts, "length": t.length_m, "loops": t.loop_ranges.size(),
		"tunnels": t.tunnel_ranges.size(), "trapdoor": t.trapdoor.x >= 0,
		"inverted_m": inverted * SPACING, "start": t.points[0], "start_dir": t.fwds[0],
	}
	t.free()
	return info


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


func _add(p: Vector3, roll_deg := 0.0) -> void:
	_cp.append(p)
	_roll.append(roll_deg)


func _layout() -> void:
	_cp.clear()
	_roll.clear()
	trap_xz = []
	start_xz = Vector2.ZERO
	_loop_cps.clear()
	_cork_cps.clear()
	max_forks = 99
	space_after_main = 0
	fork_max_turn = 99.0
	space_max_turn = 99.0
	layout_id = clampi(layout, 0, LAYOUT_NAMES.size() - 1)
	if layout_id == 3:
		_layout_aurora()
	elif layout_id == 2:
		_layout_crossover()
	elif layout_id == 1:
		_layout_spiral()
	else:
		_layout_skyline()


# ----------------------------------------------------------- turtle layouts --
# Layouts built from straights and arcs: a "turtle" with a position and a
# horizontal heading adds control points as it moves. Heights are given as
# the height at the END of each piece (linear, or eased when asked). Marks
# remember positions (jump, trapdoor...) by name for the layout's features.

var _tp := Vector3.ZERO           ## turtle position
var _th := Vector3.RIGHT          ## turtle heading (horizontal, unit)
var _marks := {}


func _t_begin(p: Vector3, heading: Vector3) -> void:
	_tp = p
	_th = heading.normalized()
	_marks = {}
	_add(p)


## Unit vector to the turtle's right.
func _t_right() -> Vector3:
	return _th.cross(Vector3.UP).normalized()


func _t_mark(name: String) -> void:
	_marks[name] = _tp


## Straight of `length` m, ending at height `y_end` (INF = keep height).
func _t_straight(length: float, y_end := INF, ease := false, add_last := true) -> void:
	var start := _tp
	var y0 := _tp.y
	var y1 := y0 if y_end == INF else y_end
	var n := maxi(1, roundi(length / 20.0))
	for k in range(1, n + 1):
		var t := float(k) / n
		var p := start + _th * (length * t)
		p.y = lerpf(y0, y1, smoothstep(0.0, 1.0, t) if ease else t)
		if k < n or add_last:
			_add(p)
	_tp = start + _th * length
	_tp.y = y1


## Arc turning `degrees` (+ = right, - = left) with `radius`, banked into the
## turn, ending at height `y_end`.
func _t_arc(radius: float, degrees: float, y_end := INF, bank := 0.0, add_last := true) -> void:
	var y0 := _tp.y
	var y1 := y0 if y_end == INF else y_end
	var sgn := signf(degrees)
	var centre := _tp + _t_right() * radius * sgn
	var r0 := _tp - centre
	var n := maxi(2, ceili(absf(degrees) / 22.5))
	for k in range(1, n + 1):
		var t := float(k) / n
		var p := centre + r0.rotated(Vector3.UP, -deg_to_rad(degrees) * t)
		p.y = lerpf(y0, y1, t)
		if k < n or add_last:
			_add(p, bank * sgn * (0.35 if k == n else 1.0))
	_th = _th.rotated(Vector3.UP, -deg_to_rad(degrees))
	_tp = centre + r0.rotated(Vector3.UP, -deg_to_rad(degrees))
	_tp.y = y1


## Vertical loop drifting `side` (+1 right, -1 left) by LOOP_OFFSET.
func _t_loop(side: float, radius := LOOP_RADIUS) -> void:
	var sd := _t_right() * side
	var first := _cp.size() - 1
	var start := _tp
	for k in range(1, 13):
		var th := TAU * k / 12.0
		_add(start + sd * (LOOP_OFFSET * th / TAU) + Vector3.UP * (radius - radius * cos(th)) + _th * (radius * sin(th)))
	_loop_cps.append(Vector2i(first, _cp.size() - 1))
	_tp = start + sd * LOOP_OFFSET


## Points at given forward offsets from here: [[forward, y, optional mark]].
func _t_profile(pairs: Array) -> void:
	var start := _tp
	for pr in pairs:
		var p := start + _th * float(pr[0])
		p.y = float(pr[1])
		_add(p)
		if pr.size() > 2:
			_marks[pr[2]] = p
		_tp = p


## Ceiling run of `length` m: rolls to inverted, holds `hold` points at 180
## degrees, then rolls on to 360 (eased in and out).
func _t_ceiling(length: float, hold: int) -> void:
	var rolls: Array = [0.0, 40.0, 130.0, 175.0]
	for k in hold:
		rolls.append(180.0)
	rolls += [185.0, 230.0, 320.0, 360.0]
	var first := _cp.size() - 1
	var start := _tp
	for k in range(1, rolls.size()):
		var t := float(k) / (rolls.size() - 1)
		_add(start + _th * (length * t) + Vector3.UP * sin(t * PI) * 1.5, rolls[k])
	_cork_cps.append(Vector2i(first, _cp.size() - 1))
	_tp = start + _th * length


## Crossover (~2 km): a figure eight whose two halves cross at C, one road
## over the other on a bridge. From the jump: under the bridge, a loop, a
## right-hand lobe with a trapdoor over a lower road, back up onto the
## bridge, a loop, a left-hand lobe with a long ceiling run, and home.
func _layout_crossover() -> void:
	var cx := 195.0                   # the crossing C
	var cz := -40.0
	var rn := 80.0                    # radius of the left-hand (north) lobe
	var re := 80.0                    # radius of the right-hand (east) lobe
	var lw := 200.0                   # the north lobe's west straight (ceiling run)
	var ls := 80.0                    # the east lobe's south straight (trapdoor)
	start_xz = Vector2(105, cz)
	tunnels = []
	_t_begin(Vector3(cx - LOOP_OFFSET - rn - lw, 0.0, cz), Vector3.RIGHT)
	# Ramp jump, then on to the crossing (under the bridge).
	_t_straight(80.0)
	_t_profile([[16, 2.5], [32, 6.0], [44, 8.5, "gap_a"], [58, 10.5], [72, 7.5, "gap_b"], [93, 3.0], [118, 1.0]])
	_t_straight(cx - _tp.x, 0.0)
	# East lobe: flat past the crossing, a loop, a right-hand turn.
	_t_straight(45.0)
	_t_loop(1.0)
	_t_straight(re - 45.0)
	_t_arc(re, 90.0, 3.0, 12.0)
	# South straight with the trapdoor.
	_t_straight(14.0)
	_t_mark("trap_a")
	_t_straight(52.0)
	_t_mark("trap_b")
	_t_straight(ls - 66.0)
	_t_arc(re, 90.0, 1.5, 12.0)
	_t_mark("lower_end")
	_t_arc(re, 90.0, 0.0, 12.0)
	# Back north: climb onto the bridge over the crossing.
	var back := _tp.z - cz
	_t_straight(40.0)
	_t_straight(back - 40.0, 13.0, true)
	# North lobe: a loop on the bridge level, a left-hand turn, and a long
	# ceiling run, then a big left-hand bend home.
	_t_straight(45.0)
	_t_loop(-1.0)
	_t_straight(rn - 45.0)
	_t_arc(rn, -90.0, 11.0, 12.0)
	_t_straight(14.0, 10.4)
	_t_ceiling(lw - 28.0, 4)
	_t_straight(14.0, 8.0)
	_t_arc(rn, -180.0, 0.0, 12.0, false)
	gap_xz = [_marks["gap_a"], _marks["gap_b"]]
	trap_xz = [_marks["trap_a"], _marks["trap_b"]]
	lower_end_xz = _marks["lower_end"]


## Aurora Ridge (~2 km): a fast rectangle of sweepers under the northern
## lights. Ramp jump on the east leg, a chicane and a loop on the south leg,
## a hill with a tunnel on the west leg, then a long north straight home
## (room for the space jump, fork and traps).
func _layout_aurora() -> void:
	var r := 70.0                     # corner radius
	max_forks = 2
	space_after_main = 60
	fork_max_turn = 0.3
	space_max_turn = 0.15
	var x0 := -79.0
	var z0 := -225.0
	start_xz = Vector2(x0 + 305.0, z0)   # after the jump, like Crossover: the run-up is the previous lap
	tunnels = []
	_t_begin(Vector3(x0, 0.0, z0), Vector3.RIGHT)
	# East leg: a long run-up, the ramp jump, then more level road.
	_t_straight(150.0)
	_t_profile([[16, 2.5], [32, 6.0], [44, 8.5, "gap_a"], [58, 10.5], [72, 7.5, "gap_b"], [93, 3.0], [118, 1.0]])
	_t_straight(120.0, 0.0)
	_t_arc(r, 90.0, 0.0, 12.0)
	# South leg: a chicane, then a loop.
	_t_straight(20.0)
	_t_arc(60.0, -50.0, 0.0, 10.0)
	_t_arc(60.0, 50.0, 0.0, 10.0)
	_t_straight(30.0)
	_t_straight(45.0)
	_t_loop(1.0)
	_t_straight(20.0)
	_t_arc(r, 90.0, 0.0, 12.0)
	# West leg: over a hill, through a tunnel on its crest.
	_t_straight(50.0, 7.0, true)
	var tun_a := _tp
	_t_straight(110.0)
	var tun_b := _tp
	_t_straight(60.0, 1.0, true)
	_t_straight(maxf(10.0, _tp.x - (x0 - 40.0)))
	_t_arc(r, 90.0, 0.0, 12.0)
	# North leg: long, level and clear.
	var back := _tp.z - (z0 + r)
	_t_straight(back)
	_t_arc(r, 90.0, 0.0, 12.0)
	_t_straight(maxf(10.0, x0 - _tp.x) , 0.0, false, false)
	gap_xz = [_marks["gap_a"], _marks["gap_b"]]
	tunnels = [[Vector2(tun_a.x, tun_a.z), Vector2(tun_b.x, tun_b.z)]]


## Spiral Heights: a climbing 360-degree spiral (the road passes over its own
## entry), an elevated straight into a big jump, a sweeping banked turn, a
## tunnel, rollercoaster hills and a banked hairpin home.
func _layout_spiral() -> void:
	gap_xz = [Vector2(0, -192), Vector2(0, -222)]
	tunnels = [[Vector2(181, -178), Vector2(181, -104)]]
	# Trapdoor on the elevated straight; the lower road runs underneath (also
	# under the jump, catching short jumps) and merges back on the sweeper.
	trap_xz = [Vector2(0, -116), Vector2(0, -168)]   # long enough that even boosting cars drop below the far lip
	lower_end_xz = Vector2(106, -287.5)
	_add(Vector3(0, 0, 40))
	_add(Vector3(0, 0, 0))
	_add(Vector3(0, 0, -50))
	# Spiral: a full left-hand turn of radius 40 round (-40, -100), climbing
	# 24 m, so it exits directly above its own entry heading the same way.
	var c := Vector2(-40, -100)
	for k in range(0, 17):
		var th := -TAU * k / 16.0
		var climb := 24.0 * smoothstep(0.0, 1.0, float(k) / 16.0)
		_add(Vector3(c.x + 40.0 * cos(th), climb, c.y + 40.0 * sin(th)), -14.0 if k > 0 and k < 16 else -6.0)
	# Elevated straight, kick-up and the jump gap (apex sits in the gap).
	_add(Vector3(0, 24.5, -140))
	_add(Vector3(0, 27, -175))
	_add(Vector3(0, 29.5, -192))
	_add(Vector3(0, 30.5, -207))
	_add(Vector3(0, 26.5, -222))
	_add(Vector3(0, 24.5, -246))
	# Sweeping banked right onto the far side, descending gently all the way
	# (a steep drop straight after the landing would launch cars off).
	_add(Vector3(10, 22, -272), 10.0)
	_add(Vector3(48, 18.5, -291), 18.0)
	_add(Vector3(100, 14.5, -289), 20.0)
	_add(Vector3(148, 10.5, -262), 16.0)
	_add(Vector3(176, 6.5, -220), 8.0)
	# Tunnel straight, then a ceiling run (about 60 m upside down).
	_add(Vector3(181, 3, -170))
	_add(Vector3(181, 3, -110))
	_add_ceiling_run(Vector3(182, 4, -84), Vector3(180, 4, 66), 1)
	# Long level straight south (room for a space jump), then a wide banked
	# turn and the run back north to the start straight.
	_add(Vector3(178, 3.5, 130))
	_add(Vector3(176, 3, 190))
	_add(Vector3(175, 2.5, 255))
	_add(Vector3(170, 2, 280), 12.0)
	_add(Vector3(150, 1.5, 296), 22.0)
	_add(Vector3(116, 1, 298), 20.0)
	_add(Vector3(80, 1, 282), 16.0)
	_add(Vector3(46, 0.8, 240), 12.0)
	_add(Vector3(20, 0.5, 175), 6.0)
	_add(Vector3(6, 0.5, 108))


## Vertical loop starting at `entry` heading `f` (horizontal), drifting
## LOOP_OFFSET toward `side` so the exit road clears the entry road.
func _add_loop(entry: Vector3, f: Vector3, side: Vector3, radius := LOOP_RADIUS) -> void:
	var first := _cp.size()
	for k in 13:
		var th := TAU * k / 12.0
		_add(entry + side * (LOOP_OFFSET * th / TAU) + Vector3.UP * (radius - radius * cos(th)) + f * (radius * sin(th)))
	_loop_cps.append(Vector2i(first, _cp.size() - 1))


## Helix: a full 360-degree turn of `radius` round `centre`, climbing `climb`
## metres, starting at angle `a0` (radians, 0 = -Z of the centre) and
## turning `turn` = +1 (clockwise from above = right turn) or -1. Banked by
## `bank` degrees into the turn. Exits above its own entry.
func _add_helix(centre: Vector2, radius: float, y0: float, climb: float, a0: float, turn: float, bank: float, steps := 16) -> void:
	for k in range(0, steps + 1):
		var a := a0 + turn * TAU * k / steps
		var h := y0 + climb * smoothstep(0.0, 1.0, float(k) / steps)
		var roll := bank * turn if k > 0 and k < steps else bank * turn * 0.4
		_add(Vector3(centre.x + radius * sin(a), h, centre.y - radius * cos(a)), roll)


## Ceiling run along `from` → `to` (straight): the road rolls to inverted,
## holds upside down for the middle part, then rolls on to 360 degrees.
## `hold` control points stay at 180.
func _add_ceiling_run(from: Vector3, to: Vector3, hold: int) -> void:
	# Eased in and out: the roll speeds up and slows down gradually (an
	# abrupt start or stop of the rotation throws cars off the road).
	var rolls := [0.0, 40.0, 130.0, 175.0]
	for k in hold:
		rolls.append(180.0)
	rolls += [185.0, 230.0, 320.0, 360.0]
	var first := _cp.size()
	for k in rolls.size():
		var t := float(k) / (rolls.size() - 1)
		var p := from.lerp(to, t) + Vector3.UP * sin(t * PI) * 1.5
		_add(p, rolls[k])
	_cork_cps.append(Vector2i(first, _cp.size() - 1))


## Skyline Circuit (~2 km): start tunnel into a vertical loop, banked
## sweeper, ramp jump, a climbing helix, an elevated straight with a
## trapdoor over a lower road, a descent into a second loop, a banked turn
## and a long ceiling run back to the start.
func _layout_skyline() -> void:
	gap_xz = [Vector2(156, -263), Vector2(184, -265)]
	tunnels = [[Vector2(0, -10), Vector2(0, -94)], [Vector2(366, 66), Vector2(362, 128)]]
	trap_xz = [Vector3(268, 24.5, -266), Vector3(320, 25, -266)]
	lower_end_xz = Vector3(392, 7, -60)
	# Start straight (through the first tunnel).
	_add(Vector3(0, 0, 40))
	_add(Vector3(0, 0, 0))
	_add(Vector3(0, 0, -50))
	# Loop 1.
	_add_loop(Vector3(0, 0, -100), Vector3(0, 0, -1), Vector3(1, 0, 0))
	# Banked right sweeper onto the south straight.
	_add(Vector3(LOOP_OFFSET, 0, -150))
	_add(Vector3(LOOP_OFFSET + 8, 0, -196), 8.0)
	_add(Vector3(68, 0, -236), 20.0)
	_add(Vector3(108, 1, -255), 12.0)
	# Ramp and jump gap (apex inside the gap), then a long run-out so
	# landing cars can settle before the helix.
	_add(Vector3(128, 2.5, -261))
	_add(Vector3(144, 6, -263))
	_add(Vector3(156, 8.5, -264))
	_add(Vector3(170, 10.5, -265))
	_add(Vector3(184, 7.5, -265))
	_add(Vector3(205, 3, -266))
	_add(Vector3(230, 1, -266))
	# Helix: one full right-hand turn climbing 24 m, exits over its entry.
	_add_helix(Vector2(252, -226), 40.0, 0.5, 24.0, 0.0, 1.0, 12.0)
	# Elevated straight with the trapdoor.
	_add(Vector3(285, 24.6, -266))
	_add(Vector3(320, 25, -266))
	# Banked right, descending north along the east side (the lower road
	# runs underneath and merges back here).
	_add(Vector3(352, 24, -258), 10.0)
	_add(Vector3(380, 22, -232), 18.0)
	_add(Vector3(392, 19, -195), 10.0)
	_add(Vector3(394, 15, -150))
	_add(Vector3(394, 10, -100))
	_add(Vector3(394, 5, -55))
	_add(Vector3(393, 1.5, -15))
	# Loop 2 heading north, drifting west.
	_add_loop(Vector3(392, 0, 20), Vector3(0, 0, 1), Vector3(-1, 0, 0))
	# North straight through the second tunnel.
	_add(Vector3(366, 0, 66))
	_add(Vector3(364, 0, 96))
	_add(Vector3(362, 0, 128))
	# Banked left turn onto the north side, heading west.
	_add(Vector3(350, 1, 162), -14.0)
	_add(Vector3(318, 2, 186), -20.0)
	_add(Vector3(272, 3, 196), -8.0)
	# Long ceiling run: about 90 m upside down.
	_add_ceiling_run(Vector3(250, 4, 198), Vector3(66, 4, 194), 3)
	# Long level straight west (room for a space jump), then a wide loop
	# out to the west and back to the start straight.
	_add(Vector3(20, 3.5, 194))
	_add(Vector3(-40, 3.5, 194))
	_add(Vector3(-100, 3.5, 194))
	_add(Vector3(-162, 3.5, 194))
	# Right-hand U-turn (R 40) round (-162, 154), then back east.
	for k in range(1, 6):
		var ph := deg_to_rad(30.0 * k)
		_add(Vector3(-162.0 - 40.0 * sin(ph), 3.0 - 0.3 * k, 154.0 + 40.0 * cos(ph)), [6.0, 12.0, 15.0, 12.0, 6.0][k - 1])
	_add(Vector3(-110, 1.4, 114))
	_add(Vector3(-60, 1.2, 114))
	# Left-hand turn (R 36) round (-36, 78) onto the start straight.
	_add(Vector3(-26, 1, 114), -4.0)
	_add(Vector3(-13, 0.7, 110.5), -8.0)
	_add(Vector3(-3.4, 0.5, 100.0), -8.0)
	_add(Vector3(0, 0.3, 84))


func _sample_spline() -> void:
	_layout()
	var cp := _cp
	var n := cp.size()
	var dense := PackedVector3Array()
	var dense_param := PackedFloat32Array()   # control-point parameter (i + t)
	for i in n:
		var p0: Vector3 = cp[(i - 1 + n) % n]
		var p1: Vector3 = cp[i]
		var p2: Vector3 = cp[(i + 1) % n]
		var p3: Vector3 = cp[(i + 2) % n]
		for s in 80:
			dense.append(_cr_point(p0, p1, p2, p3, s / 80.0))
			dense_param.append(i + s / 80.0)
	# Resample at uniform arc length, carrying the parameter along.
	var raw := PackedVector3Array()
	var raw_param := PackedFloat32Array()
	raw.append(dense[0])
	raw_param.append(dense_param[0])
	var carry := 0.0
	var total := 0.0
	for i in range(1, dense.size() + 1):
		var a := dense[i - 1]
		var b := dense[i % dense.size()]
		var pa := dense_param[i - 1]
		var pb := dense_param[i % dense.size()] if i < dense.size() else float(n)
		var seg := a.distance_to(b)
		total += seg
		var d := SPACING - carry
		while d <= seg:
			raw.append(a.lerp(b, d / seg))
			raw_param.append(lerpf(pa, pb, d / seg))
			d += SPACING
		carry = seg - (d - SPACING)
	if raw[raw.size() - 1].distance_to(raw[0]) < SPACING * 0.5:
		raw.remove_at(raw.size() - 1)
		raw_param.remove_at(raw_param.size() - 1)
	length_m = total
	# Rotate so index 0 is the start line (closest to start_xz).
	var start := 0
	var best := INF
	for i in raw.size():
		var dd := Vector2(raw[i].x, raw[i].z).distance_to(start_xz)
		if dd < best:
			best = dd
			start = i
	count = raw.size()
	points.resize(count)
	var param := PackedFloat32Array()
	param.resize(count)
	for i in count:
		points[i] = raw[(i + start) % count]
		param[i] = raw_param[(i + start) % count]
	_build_frames(param)


func _range_for_cps(param: PackedFloat32Array, cps: Vector2i) -> Vector2i:
	var r := Vector2i(-1, -1)
	for i in count:
		if param[i] >= cps.x and param[i] <= cps.y:
			if r.x < 0:
				r.x = i
			r.y = i
	return r


## Builds forward/right/up per sample. Normal road: up from world-up. In the
## loop: parallel-transport the up vector (it turns over the top), with the
## leftover twist spread evenly. Then roll (banking / corkscrew) is applied.
func _build_frames(param: PackedFloat32Array) -> void:
	fwds.resize(count)
	rights.resize(count)
	ups.resize(count)
	for i in count:
		var f := (points[(i + 1) % count] - points[(i - 1 + count) % count]).normalized()
		fwds[i] = f
		var r := f.cross(Vector3.UP)
		if r.length() < 0.2:
			r = Vector3.RIGHT
		r = r.normalized()
		rights[i] = r
		ups[i] = r.cross(f).normalized()

	loop_ranges.clear()
	cork_ranges.clear()
	for c in _loop_cps:
		loop_ranges.append(_range_for_cps(param, c))
	for c in _cork_cps:
		cork_ranges.append(_range_for_cps(param, c))
	loop_range = loop_ranges[0] if not loop_ranges.is_empty() else Vector2i(-1, -1)
	cork_range = cork_ranges[0] if not cork_ranges.is_empty() else Vector2i(-1, -1)
	for lr in loop_ranges:
		_transport_loop(lr)
	_apply_roll(param)


## Loop frames: parallel-transport the up vector through the loop (it turns
## over the top), with the leftover twist spread evenly. Records loop_top
## for the first loop.
func _transport_loop(lr: Vector2i) -> void:
	var a := lr.x
	var b := lr.y
	if a >= 0 and b > a:
		var pt := ups.duplicate()
		for i in range(a + 1, b + 1):
			var axis := fwds[i - 1].cross(fwds[i])
			var u: Vector3 = pt[i - 1]
			if axis.length() > 1e-7:
				u = u.rotated(axis.normalized(), fwds[i - 1].angle_to(fwds[i]))
			pt[i] = (u - fwds[i] * u.dot(fwds[i])).normalized()
		# Twist needed at the exit to meet the normal frame again.
		var fe := fwds[b]
		var twist := atan2(fe.dot(pt[b].cross(ups[b])), pt[b].dot(ups[b]))
		for i in range(a, b + 1):
			var u: Vector3 = pt[i].rotated(fwds[i], twist * float(i - a) / float(b - a))
			ups[i] = u
			rights[i] = fwds[i].cross(u).normalized()
		if lr == loop_range:
			var highest := -INF
			for i in range(a, b + 1):
				if points[i].y > highest:
					highest = points[i].y
					loop_top = i


func _apply_roll(param: PackedFloat32Array) -> void:
	# Roll from control points (smoothstep between them, shortest way round).
	var n := _cp.size()
	for i in count:
		var ci := int(floor(param[i])) % n
		var t: float = param[i] - floor(param[i])
		var r0: float = _roll[ci]
		var r1: float = _roll[(ci + 1) % n]
		var delta := wrapf(r1 - r0, -180.0, 180.0)
		# Banks ease in/out; big rolls (corkscrew) turn at a constant rate.
		var ease := t if absf(delta) >= 60.0 else smoothstep(0.0, 1.0, t)
		var roll := deg_to_rad(r0 + delta * ease)
		if absf(roll) < 1e-4:
			continue
		var u := ups[i]
		var r := rights[i]
		ups[i] = (u * cos(roll) + r * sin(roll)).normalized()
		rights[i] = (r * cos(roll) - u * sin(roll)).normalized()
		# Heartline roll: rotate around a line at car-centre height, not the
		# road surface, so rolling doesn't fling cars off the deck.
		points[i] += (u - ups[i]) * HEARTLINE
	# The heartline shift moved the road; re-derive forward from the final
	# points and re-orthogonalise so surface and frame agree exactly.
	for i in count:
		var f := (points[(i + 1) % count] - points[(i - 1 + count) % count]).normalized()
		var u := (ups[i] - f * ups[i].dot(f)).normalized()
		fwds[i] = f
		ups[i] = u
		rights[i] = f.cross(u).normalized()
	if cork_range.x >= 0:
		var lowest := INF
		for i in range(cork_range.x, cork_range.y + 1):
			if ups[i].y < lowest:
				lowest = ups[i].y
				cork_mid = i


## True within `margin` samples of the loop or the corkscrew.
func near_feature(i: int, margin: int) -> bool:
	i = posmod(i, count)
	for r in loop_ranges + cork_ranges + tunnel_ranges:
		if r.x >= 0 and i >= r.x - margin and i <= r.y + margin:
			return true
	return false


## True within `margin` samples of the trapdoor (or its open merge hole).
func near_trapdoor(i: int, margin: int) -> bool:
	i = posmod(i, count)
	return (trapdoor.x >= 0 and i >= trapdoor.x - margin and i <= trapdoor.y + margin) or is_hole(i)


## True within `margin` samples of a roll section (ceiling run).
func near_roll(i: int, margin: int) -> bool:
	i = posmod(i, count)
	for r in cork_ranges:
		if i >= r.x - margin and i <= r.y + margin:
			return true
	return false


## True if another stretch of road passes within a deck-width of this
## sample's column (pylons would pierce it).
func _road_above_or_below(i: int) -> bool:
	var p := points[i]
	for j in range(0, count, 2):
		if absi(j - i) < 20 or absi(j - i) > count - 20:
			continue
		var q := points[j]
		if Vector2(p.x - q.x, p.z - q.z).length() < WIDTH * 0.75 and q.y < p.y:
			return true
	return false


## True where the road is near-upright (used to keep pads, pylons and rings
## off the loop and corkscrew).
func is_upright(i: int) -> bool:
	return ups[posmod(i, count)].y > 0.9


func _find_gap() -> void:
	gap_start = _feature_index(gap_xz[0])
	gap_end = _feature_index(gap_xz[1])
	space_gaps.clear()
	tunnel_ranges.clear()
	for t in tunnels:
		var a := _feature_index(t[0])
		var b := _feature_index(t[1])
		tunnel_ranges.append(Vector2i(mini(a, b), maxi(a, b)))
	trapdoor = Vector2i(-1, -1)
	lower_range = Vector2i(-1, -1)
	_drop.clear()
	if not trap_xz.is_empty():
		var ta := _feature_index(trap_xz[0])
		var tb := _feature_index(trap_xz[1])
		trapdoor = Vector2i(mini(ta, tb), maxi(ta, tb))
		lower_range = Vector2i(trapdoor.x - 4, _feature_index(lower_end_xz))
		var ramp0 := lower_range.y - LOWER_RAMP
		for i in range(lower_range.x, lower_range.y + 1):
			var t := clampf(float(i - ramp0) / LOWER_RAMP, 0.0, 1.0)
			_drop[i] = LOWER_DROP * (1.0 - smoothstep(0.0, 1.0, t))


## Lower road centre under main sample i (the main road shifted down along
## its own up vector, so banking matches where they merge).
func lower_point(i: int) -> Vector3:
	i = posmod(i, count)
	var a := gap_start - 10
	var b := gap_end + 10
	if i > a and i < b and _drop.has(a) and _drop.has(b):
		# Under the jump the lower road runs straight instead of copying the
		# main road's crest (which would launch cars off it).
		return _raw_lower(a).lerp(_raw_lower(b), float(i - a) / float(b - a))
	return _raw_lower(i)


func _raw_lower(i: int) -> Vector3:
	return points[i] - ups[i] * float(_drop.get(i, 0.0))


## True if pos (near main sample i) is on the lower road rather than the main one.
func on_lower(i: int, pos: Vector3) -> bool:
	i = posmod(i, count)
	return _drop.has(i) and pos.distance_to(lower_point(i)) < pos.distance_to(points[i])


## Centre of whichever road (main or lower) a car at pos is following, at sample i.
func path_point(i: int, pos: Vector3, near_i: int) -> Vector3:
	i = posmod(i, count)
	if on_lower(near_i, pos) and _drop.has(i):
		return lower_point(i)
	return points[i]


func has_lower(i: int) -> bool:
	return _drop.has(posmod(i, count))


## Main-deck samples left open: the trapdoor (doors fill it) and the end of
## the merge, where the lower road comes up within MERGE_HOLE of it.
func is_hole(i: int) -> bool:
	i = posmod(i, count)
	if trapdoor.x >= 0 and i >= trapdoor.x and i <= trapdoor.y:
		return true
	return _drop.has(i) and i > lower_range.x + 10 and float(_drop[i]) < MERGE_HOLE


## 0 = open road, 1 = closed pipe; ramps over TUNNEL_BLEND at each end.
func tunnel_weight(i: int) -> float:
	i = posmod(i, count)
	for r in tunnel_ranges:
		if i >= r.x and i <= r.y:
			var into := float(mini(i - r.x, r.y - i)) / TUNNEL_BLEND
			return smoothstep(0.0, 1.0, clampf(into, 0.0, 1.0))
	return 0.0


func in_tunnel(i: int) -> bool:
	i = posmod(i, count)
	for r in tunnel_ranges:
		if i >= r.x and i <= r.y:
			return true
	return false


## Cross-section point (lateral, height) at angle phi (0 = road centre,
## +-PI = top) for tunnel weight w: open road with walls at w=0, circle at 1.
static func tunnel_profile(phi: float, w: float) -> Vector2:
	var half := WIDTH * 0.5
	var flat := Vector2.ZERO
	if absf(phi) <= PI * 0.5:
		flat = Vector2(half * phi / (PI * 0.5), 0.0)
	else:
		flat = Vector2(half * signf(phi), (absf(phi) - PI * 0.5) / (PI * 0.5) * WALL_HEIGHT)
	var circle := Vector2(TUNNEL_RADIUS * sin(phi), TUNNEL_RADIUS * (1.0 - cos(phi)))
	return flat.lerp(circle, w)


## Sample nearest a feature position: Vector2 = XZ only, Vector3 = full 3D
## (use it where roads are stacked, e.g. over a helix).
func _feature_index(p) -> int:
	if p is Vector3:
		var best := INF
		var idx := 0
		for i in count:
			var d := points[i].distance_squared_to(p)
			if d < best:
				best = d
				idx = i
		return idx
	return _nearest_xz(p)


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
	return gap_end_at(i) >= 0


## All jump gaps: the layout's main one, then the space gaps.
func all_gaps() -> Array[Vector2i]:
	var g: Array[Vector2i] = [Vector2i(gap_start, gap_end)]
	g.append_array(space_gaps)
	return g


## End sample of the gap that contains i, or -1.
func gap_end_at(i: int) -> int:
	for g in all_gaps():
		if posmod(i - g.x, count) <= posmod(g.y - g.x, count):
			return g.y
	return -1


func is_gap_end(i: int) -> bool:
	for g in all_gaps():
		if g.y == posmod(i, count):
			return true
	return false


## True inside a space gap's low-gravity flight zone (gap plus padding).
func in_space_zone(i: int) -> bool:
	for g in space_gaps:
		if posmod(i - (g.x - SPACE_ZONE_PAD), count) <= posmod(g.y - g.x, count) + 2 * SPACE_ZONE_PAD:
			return true
	return false


## Metres from index i forward to the lip of the nearest gap (0 if inside one).
func distance_to_gap(i: int) -> float:
	if is_gap(i):
		return 0.0
	var best := INF
	for g in all_gaps():
		best = minf(best, posmod(g.x - i, count) * SPACING)
	return best


## Start sample of the gap nearest ahead of i (for run-ups after a respawn).
func next_gap_start(i: int) -> int:
	var best := count
	var res := gap_start
	for g in all_gaps():
		var d := posmod(g.x - i, count)
		if d < best:
			best = d
			res = g.x
	return res


## Picks straight, flat, upright stretches clear of every other feature and
## cuts a gap in each.
func _find_space_gaps() -> void:
	space_gaps.clear()
	for f in SPACE_GAP_FRACTIONS:
		var i := int(f * count)
		for _try in count / 3:
			if _space_site_ok(i):
				var g := Vector2i(i, wrapi_idx(i + SPACE_GAP_SAMPLES))
				space_gaps.append(g)
				break
			i = wrapi_idx(i + 3)


## Picks clear stretches for magnetic traps (tiles, then a ceiling run).
func _find_magnets() -> void:
	magnet_indices.clear()
	for f in MAGNET_FRACTIONS:
		var i := int(f * count)
		for _try in count / 3:
			if _magnet_site_ok(i):
				magnet_indices.append(i)
				break
			i = wrapi_idx(i + 3)


func _magnet_site_ok(i: int) -> bool:
	var n := MagnetTrap.CEILING_SAMPLES
	if i < 60 or i + n + 10 > count - 60:
		return false
	for k in range(-10, n + 10, 3):
		var j := wrapi_idx(i + k)
		if near_feature(j, 12) or near_trapdoor(j, 14) or has_lower(j) or ups[j].y < 0.92 or in_tunnel(j) \
				or is_gap(j) or _near_space_gap(j, 16) or _road_above_or_below(j) or _near_fork(j, 16):
			return false
		if posmod(gap_end + 24 - j, count) <= posmod(gap_end - gap_start, count) + 24 + 80:
			return false
	for m in magnet_indices:
		if absi(posmod(i - m + count / 2, count) - count / 2) < n + 60:
			return false
	for w in wormhole_indices:   # never inside a wormhole's skipped stretch
		if i + n + 20 > w - 20 and i < w + WORMHOLE_SKIP + 40:
			return false
	return true


## ---- forks -------------------------------------------------------------

func fork_length() -> int:
	return 2 * FORK_RAMP + FORK_MID


## Index of the fork whose zone contains sample i, or -1.
func fork_at(i: int) -> int:
	i = posmod(i, count)
	for n in fork_ranges.size():
		if i >= fork_ranges[n].x and i <= fork_ranges[n].y:
			return n
	return -1


func in_fork(i: int) -> bool:
	return fork_at(i) >= 0


## How far (m, >= 0) each branch centre sits off the centre line at sample i.
func fork_offset(i: int) -> float:
	var n := fork_at(i)
	if n < 0:
		return 0.0
	var r := fork_ranges[n]
	i = posmod(i, count)
	var d := minf(float(i - r.x), float(r.y - i)) / float(FORK_RAMP)
	var t := clampf(d, 0.0, 1.0)
	return FORK_SHIFT * t * t * (3.0 - 2.0 * t)   # smoothstep


## Branch sides to build / drive at sample i: [0] on the single road,
## [-1, 1] (left, right) inside a fork.
func _fork_sides(i: int) -> Array:
	return [-1.0, 1.0] if in_fork(i) else [0.0]


## True within `margin` samples of a fork zone.
func _near_fork(i: int, margin: int) -> bool:
	for r in fork_ranges:
		if posmod(i - (r.x - margin), count) <= (r.y - r.x) + 2 * margin:
			return true
	return false


func _find_forks() -> void:
	fork_ranges.clear()
	for f in FORK_FRACTIONS:
		if fork_ranges.size() >= max_forks:
			break
		var i := int(f * count)
		for _try in count / 3:
			if _fork_site_ok(i):
				fork_ranges.append(Vector2i(i, i + fork_length()))
				break
			i = wrapi_idx(i + 3)


## Another stretch of road within `dist` m (in the ground plane) that is not
## this one: crossings would run into a branch.
func _other_road_near(i: int, dist: float) -> bool:
	var p := points[i]
	for j in range(0, count, 2):
		if absi(j - i) < 40 or absi(j - i) > count - 40:
			continue
		var q := points[j]
		if Vector2(p.x - q.x, p.z - q.z).length() < dist:
			return true
	return false


func _fork_site_ok(a: int) -> bool:
	var n := fork_length()
	if a < 60 or a + n + 12 > count - 36:
		return false
	for k in range(-10, n + 12, 3):
		var j := a + k
		if near_feature(j, 8) or near_trapdoor(j, 10) or has_lower(j) or ups[j].y < 0.97 \
				or in_tunnel(j) or is_gap(j) or distance_to_gap(j) < 20.0 \
				or _near_space_gap(j, 14) or _near_magnet(j, 14) or _near_wormhole(j, 14) \
				or _other_road_near(j, 42.0) \
				or fwds[j].angle_to(fwds[a]) > fork_max_turn \
				or fwds[j].angle_to(fwds[wrapi_idx(j + 3)]) > 0.14:   # gentle bends only: branches stay clear of walls and banking
			return false
	for w in wormhole_indices:
		if a + n + 20 > w - 20 and a < w + WORMHOLE_SKIP + 40:
			return false
	for r in fork_ranges:
		if absi(r.x - a) < n + 60:
			return false
	return true


## Signs over each branch, boost pads on the left one, an electric orb in
## the right one.
func _build_forks() -> void:
	orb_spots.clear()
	for r in fork_ranges:
		var mid := r.x + FORK_RAMP + FORK_MID / 2
		var sign_i := r.x + FORK_RAMP
		var half := WIDTH * 0.5
		for side in [-1.0, 1.0]:
			var col: Color = Color(0.1, 0.9, 1.0) if side < 0.0 else Color(1.0, 0.3, 0.8)
			var off: float = side * fork_offset(sign_i)
			var base := point(sign_i) + right(sign_i) * off
			var mat := _emissive(col, 4.0)
			var bar := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(WIDTH + 1.0, 0.7, 0.7)
			bar.mesh = bm
			bar.material_override = mat
			bar.transform = Transform3D(Basis.looking_at(fwd(sign_i), up_at(sign_i)), base + up_at(sign_i) * 9.0)
			add_child(bar)
			for ps in [-1.0, 1.0]:
				var post := MeshInstance3D.new()
				var pb := BoxMesh.new()
				pb.size = Vector3(0.6, 9.0, 0.6)
				post.mesh = pb
				post.material_override = mat
				post.position = base + right(sign_i) * (half + 0.4) * ps + up_at(sign_i) * 4.5
				add_child(post)
		# Left branch: two boost pad rows.
		for k in [-4, 4]:
			var pi: int = mid + int(k)
			for lat in [-4.5, 4.5]:
				_add_pad(pi, -fork_offset(pi) + lat)
		# Right branch: an electric orb in the middle, dodgeable.
		var orb := ElectricOrb.new()
		add_child(orb)
		orb.place(point(mid) + right(mid) * (fork_offset(mid) + 2.0), up_at(mid))
		orb_spots.append(Vector2(mid, fork_offset(mid) + 2.0))


func _find_wormholes() -> void:
	wormhole_indices.clear()
	for f in WORMHOLE_FRACTIONS:
		var i := int(f * count)
		for _try in count / 3:
			if _wormhole_site_ok(i):
				wormhole_indices.append(i)
				break
			i = wrapi_idx(i + 3)


func _wormhole_clear(j: int) -> bool:
	return not (near_feature(j, 5) or near_trapdoor(j, 8) or has_lower(j) or ups[j].y < 0.88 or in_tunnel(j)
			or is_gap(j) or distance_to_gap(j) < 14.0 or _near_space_gap(j, 10) or _near_magnet(j, 6) or _road_above_or_below(j) or _near_fork(j, 12))


func _wormhole_site_ok(a: int) -> bool:
	var b := a + WORMHOLE_SKIP
	if a < 60 or b + 30 > count - 60:
		return false
	for k in range(-4, 6, 2):
		if not _wormhole_clear(a + k):
			return false
	for k in range(-4, 14, 2):
		if not _wormhole_clear(b + k):
			return false
	# Keep other hazards out of the whole skipped stretch (and the run-up),
	# so a wormhole never swallows a space jump, magnetic trap or the trapdoor.
	for k in range(-52, WORMHOLE_SKIP + 12, 4):
		var j := a + k
		if _near_space_gap(j, 8) or _near_magnet(j, 8) or _near_fork(j, 12):
			return false
		if trapdoor.x >= 0 and j >= trapdoor.x - 20 and j <= lower_range.y + 75:
			return false
	for w in wormhole_indices:
		if absi(w - a) < WORMHOLE_SKIP + 60:
			return false
	return true


func _near_wormhole(i: int, margin: int) -> bool:
	for w in wormhole_indices:
		if (i >= w - margin and i <= w + margin) or (i >= w + WORMHOLE_SKIP - margin and i <= w + WORMHOLE_SKIP + margin + 20):
			return true
	return false


func _build_wormholes() -> void:
	wormholes.clear()
	for w in wormhole_indices:
		var wh := Wormhole.new()
		add_child(wh)
		wh.setup(self, w, w + WORMHOLE_SKIP)
		wormholes.append(wh)


func _near_magnet(i: int, margin: int) -> bool:
	for m in magnet_indices:
		if posmod(i - (m - margin), count) <= MagnetTrap.CEILING_SAMPLES + 2 * margin:
			return true
	return false


func _build_magnets() -> void:
	magnet_traps.clear()
	for m in magnet_indices:
		var trap := MagnetTrap.new()
		add_child(trap)
		trap.setup(self, m)
		magnet_traps.append(trap)


func _space_site_ok(i: int) -> bool:
	var back := SPACE_RAMP_SAMPLES + 14
	var fwd_n := SPACE_GAP_SAMPLES + 44   # landing room: a boosting car flies a long way in low gravity
	if i < back + 40 or i + fwd_n > count - 60:
		return false  # keep clear of the start grid and line
	for k in range(-back, fwd_n, 3):
		var j := wrapi_idx(i + k)
		if posmod(gap_end + 24 + space_after_main - j, count) <= posmod(gap_end - gap_start, count) + 24 + 80 + space_after_main:
			return false  # the layout's own jump and its kick-up
		if near_feature(j, 12) or near_trapdoor(j, 14) or has_lower(j) or ups[j].y < 0.92 or in_tunnel(j) or is_gap(j) or _near_fork(j, 16) \
				or fwds[j].angle_to(fwds[i]) > space_max_turn:
			return false
	# Nearly straight and level over the whole stretch.
	var a := fwds[wrapi_idx(i - SPACE_RAMP_SAMPLES - 4)]
	var b := fwds[wrapi_idx(i + SPACE_GAP_SAMPLES + 6)]
	if a.dot(b) < 0.985:
		return false
	if absf(points[wrapi_idx(i + fwd_n)].y - points[wrapi_idx(i - back)].y) > 9.0:
		return false
	for g in space_gaps:
		if absi(posmod(i - g.x + count / 2, count) - count / 2) < 300:
			return false
	return true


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
	var tube := SurfaceTool.new()
	tube.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var no_collide := PackedVector3Array()
	var half := WIDTH * 0.5
	var dist := 0.0
	for i in count:
		var j := (i + 1) % count
		var seg := points[i].distance_to(points[j])
		if is_gap(i) and not is_gap_end(i):
			dist += seg
			continue
		var dist0 := dist
		for fside in _fork_sides(i):
			dist = dist0
			var oi: float = fork_offset(i) * fside
			var oj: float = fork_offset(j) * fside
			var pi0 := points[i] + rights[i] * oi
			var pj0 := points[j] + rights[j] * oj
			var li := pi0 - rights[i] * half
			var ri := pi0 + rights[i] * half
			var lj := pj0 - rights[j] * half
			var rj := pj0 + rights[j] * half
			var v0 := dist
			var v1 := dist + seg
			if in_tunnel(i) and in_tunnel(j):
				# Tunnel: one surface that morphs from road + walls into a pipe.
				var wi := tunnel_weight(i)
				var wj := tunnel_weight(j)
				var ci := points[i] + ups[i] * TUNNEL_RADIUS
				var cj := points[j] + ups[j] * TUNNEL_RADIUS
				for k in TUNNEL_SEGMENTS:
					var p0 := -PI + TAU * k / TUNNEL_SEGMENTS
					var p1 := -PI + TAU * (k + 1) / TUNNEL_SEGMENTS
					var a := _tube_point(i, p0, wi)
					var b := _tube_point(i, p1, wi)
					var c := _tube_point(j, p1, wj)
					var d := _tube_point(j, p0, wj)
					var na := (ci - a).normalized() if wi > 0.05 else ups[i]
					var nd := (cj - d).normalized() if wj > 0.05 else ups[j]
					var u0 := float(k) / TUNNEL_SEGMENTS
					var u1 := float(k + 1) / TUNNEL_SEGMENTS
					_quad(tube, faces, a, b, c, d, na, nd, Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1))
				dist += seg
				continue
			if is_hole(i):
				# Open deck (trapdoor / merge): walls only.
				var hi0 := ups[i] * WALL_HEIGHT
				var hj0 := ups[j] * WALL_HEIGHT
				_quad(wall, faces, li, lj, lj + hj0, li + hi0, rights[i], rights[j], Vector2(v0, 0), Vector2(v1, 0), Vector2(v1, 1), Vector2(v0, 1))
				_quad(wall, faces, ri, ri + hi0, rj + hj0, rj, -rights[i], -rights[j], Vector2(v0, 0), Vector2(v0, 1), Vector2(v1, 1), Vector2(v1, 0))
				dist += seg
				continue
			for k in ROAD_STRIPS:
				var u0 := float(k) / ROAD_STRIPS
				var u1 := float(k + 1) / ROAD_STRIPS
				_quad(road, faces, li.lerp(ri, u0), li.lerp(ri, u1), lj.lerp(rj, u1), lj.lerp(rj, u0), ups[i], ups[j],
						Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1))
			# Walls (inner faces), u = distance along, v = 0 bottom .. 1 top.
			var hi := ups[i] * WALL_HEIGHT
			var hj := ups[j] * WALL_HEIGHT
			# Inside a fork the inner wall only stands once the two roads no
			# longer overlap (otherwise the walls would cross each other).
			var apart := absf(oi) >= half and absf(oj) >= half
			if fside <= 0.0 or apart:
				_quad(wall, faces, li, lj, lj + hj, li + hi, rights[i], rights[j], Vector2(v0, 0), Vector2(v1, 0), Vector2(v1, 1), Vector2(v0, 1))
			if fside >= 0.0 or apart:
				_quad(wall, faces, ri, ri + hi, rj + hj, rj, -rights[i], -rights[j], Vector2(v0, 0), Vector2(v0, 1), Vector2(v1, 1), Vector2(v1, 0))
			# Deck underside: outer skirts and the bottom face (visual only),
			# left out where the lower road comes up close underneath.
			if float(_drop.get(i, 99.0)) < SLAB_DEPTH + 2.0:
				dist += seg
				continue
			var di := -ups[i] * SLAB_DEPTH
			var dj := -ups[j] * SLAB_DEPTH
			_quad(under, no_collide, li, li + di, lj + dj, lj, -rights[i], -rights[j], Vector2(0, v0), Vector2(0.08, v0), Vector2(0.08, v1), Vector2(0, v1))
			_quad(under, no_collide, ri, rj, rj + dj, ri + di, rights[i], rights[j], Vector2(1, v0), Vector2(1, v1), Vector2(0.92, v1), Vector2(0.92, v0))
			_quad(under, no_collide, li + di, ri + di, rj + dj, lj + dj, -ups[i], -ups[j], Vector2(0.08, v0), Vector2(0.92, v0), Vector2(0.92, v1), Vector2(0.08, v1))
			dist += seg
		dist = dist0 + seg
	# Far lip of the trapdoor: a face down from the deck edge, so cars that
	# fly the open trapdoor at speed hit it and drop instead of skimming over.
	if trapdoor.x >= 0:
		var e := trapdoor.y + 1
		var el := points[e] - rights[e] * half
		var er := points[e] + rights[e] * half
		var ed := -ups[e] * 3.0
		_quad(wall, faces, el, er, er + ed, el + ed, -fwds[e], -fwds[e], Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0))
	# Front face of the landing so short jumps hit a wall instead of slipping under.
	for gg in all_gaps():
		var g: int = gg.y
		var gl := points[g] - rights[g] * half
		var gr := points[g] + rights[g] * half
		var down := Vector3.DOWN * 4.0
		_quad(wall, faces, gl, gr, gr + down, gl + down, -fwds[g], -fwds[g], Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0))

	var road_mat := ShaderMaterial.new()
	road_mat.shader = load("res://shaders/road.gdshader")
	_register_glass(road_mat)
	var wall_mat := ShaderMaterial.new()
	wall_mat.shader = load("res://shaders/wall.gdshader")
	var road_mesh := MeshInstance3D.new()
	road.generate_tangents()  # needed for the road shader's procedural normal map
	road_mesh.mesh = road.commit()
	road_mesh.material_override = road_mat
	add_child(road_mesh)
	var tube_mesh := MeshInstance3D.new()
	if not tunnels.is_empty():
		tube.generate_tangents()  # the road shader's procedural normal map needs them
	tube_mesh.mesh = tube.commit()
	# Tunnels use the same glass deck material as the road, wrapped round the
	# pipe (UV.x = 0.5 at the road centre, 0 / 1 at the top).
	var tube_mat := ShaderMaterial.new()
	tube_mat.shader = load("res://shaders/road.gdshader")
	tube_mat.set_shader_parameter("road_width", TAU * TUNNEL_RADIUS)
	_register_glass(tube_mat)
	tube_mesh.material_override = tube_mat
	tube_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tube_mesh)
	var under_mesh := MeshInstance3D.new()
	under_mesh.mesh = under.commit()
	var under_mat := ShaderMaterial.new()
	under_mat.shader = load("res://shaders/track_under.gdshader")
	_register_glass(under_mat)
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


## Glass materials get a cheap NO_REFRACTION shader variant (no screen
## copy) that Graphics can switch to when "glass refraction" is off.
func _register_glass(mat: ShaderMaterial) -> void:
	var full: Shader = mat.shader
	var lite := Shader.new()
	lite.code = full.code.replace("shader_type spatial;", "shader_type spatial;\n#define NO_REFRACTION")
	_glass_mats.append(mat)
	_glass_full[mat] = full
	_glass_lite[mat] = lite


## Applies the current Graphics settings (called via the "gfx" group).
func apply_graphics() -> void:
	var refract: bool = Graphics.get_value("refraction")
	for m in _glass_mats:
		m.shader = _glass_full[m] if refract else _glass_lite[m]


func _tube_point(i: int, phi: float, w: float) -> Vector3:
	var p := tunnel_profile(phi, w)
	return points[i] + rights[i] * p.x + ups[i] * p.y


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
		while near_feature(i, 12) or is_gap(i) or near_trapdoor(i, 10) or _near_space_gap(i, 24) or _near_magnet(i, 6) or _near_wormhole(i, 12) or _near_fork(i, 6):
			i = wrapi_idx(i + 5)
		for lateral in [-4.5, 4.5]:
			_add_pad(i, lateral)


## Electric orbs hovering over the road. Each one covers a small part of the
## width, so there is always a clear lane. Only on upright, plain road.
func _add_pad(i: int, lateral: float) -> void:
	var shader := load("res://shaders/boost_pad.gdshader")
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
	# A column of light so pads show from far away.
	var col := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.35
	cm.bottom_radius = 1.0
	cm.height = 7.0
	cm.radial_segments = 12
	cm.cap_top = false
	cm.cap_bottom = false
	var cmat := ShaderMaterial.new()
	cmat.shader = load("res://shaders/headlight_beam.gdshader")
	cmat.set_shader_parameter("color", Color(1.0, 0.55, 0.1))
	cmat.set_shader_parameter("intensity", 0.7)
	cmat.set_shader_parameter("beam_length", 7.0)
	cm.material = cmat
	col.mesh = cm
	col.transform = Transform3D(xf.basis, xf.origin + up_at(i) * 3.5)
	col.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(col)



func _build_orbs() -> void:
	orb_indices.clear()
	for k in ORB_FRACTIONS.size():
		var i := int(ORB_FRACTIONS[k] * count)
		var guard := 0
		while guard < 80 and (near_feature(i, 16) or is_gap(i) or _near_space_gap(i, 24) or _near_magnet(i, 8) or _near_wormhole(i, 12) or _near_fork(i, 8) or near_trapdoor(i, 14) or ups[i].y < 0.8 or _near_pad(i, 14) or _in_bend(i, 10) or _near_orb(i, 40)):
			i = wrapi_idx(i + 4)
			guard += 1
		orb_indices.append(i)
		var orb := ElectricOrb.new()
		add_child(orb)
		orb.place(point(i) + right(i) * ORB_LATERAL[k], up_at(i))
		orb_spots.append(Vector2(i, ORB_LATERAL[k]))


## True within `margin` samples of an orb already placed.
func _near_orb(i: int, margin: int) -> bool:
	for o in orb_spots:
		if absi(posmod(i - int(o.x) + count / 2, count) - count / 2) < margin:
			return true
	return false


## True where the road turns noticeably within `n` samples either side: an
## orb there can't be steered round at speed.
func _in_bend(i: int, n: int) -> bool:
	return fwds[wrapi_idx(i - n)].angle_to(fwds[wrapi_idx(i + n)]) > 0.18


## True within `margin` samples of a boost pad.
func _near_space_gap(i: int, margin: int) -> bool:
	for g in space_gaps:
		if posmod(i - (g.x - SPACE_RAMP_SAMPLES - margin), count) <= posmod(g.y - g.x, count) + SPACE_RAMP_SAMPLES + 2 * margin + SPACE_LAND_SAMPLES:
			return true
	return false


## Launch wedge before each space gap, with glowing edges, chevrons and
## arch posts so the jump reads from far away.
func _build_space_ramps() -> void:
	if space_gaps.is_empty():
		return
	var violet := Color(0.65, 0.3, 1.0)
	var cyan := Color(0.2, 0.9, 1.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var half := WIDTH * 0.5
	for g in space_gaps:
		var n := SPACE_RAMP_SAMPLES
		for k in n:
			var i := wrapi_idx(g.x - n + k)
			var j := wrapi_idx(i + 1)
			var hi := SPACE_RAMP_HEIGHT * float(k) / n
			var hj := SPACE_RAMP_HEIGHT * float(k + 1) / n
			var li := points[i] - rights[i] * half + ups[i] * hi
			var ri := points[i] + rights[i] * half + ups[i] * hi
			var lj := points[j] - rights[j] * half + ups[j] * hj
			var rj := points[j] + rights[j] * half + ups[j] * hj
			_quad(st, faces, li, ri, rj, lj, ups[i], ups[j], Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
		# Chevrons up the wedge, bright lip, and glowing arch posts.
		for k in range(1, n, 2):
			var ci := wrapi_idx(g.x - n + k)
			var strip := _strip(ci, 0.9, WIDTH * 0.7, cyan, 0.0, 2.5)
			strip.position += ups[ci] * SPACE_RAMP_HEIGHT * float(k) / n
		var lip := _strip(g.x, 1.2, WIDTH, violet, 0.0, 4.0)
		lip.position += ups[g.x] * SPACE_RAMP_HEIGHT
		_strip(g.y, 1.2, WIDTH, violet, 0.0, 4.0)
		for gi in [g.x, g.y]:
			for side in [-1.0, 1.0]:
				var post := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(0.6, 9.0, 0.6)
				bm.material = _emissive(violet, 5.0)
				post.mesh = bm
				post.position = point(gi) + right(gi) * (half + 0.4) * side + up_at(gi) * 4.5
				add_child(post)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := _emissive(Color(0.16, 0.06, 0.32), 0.6)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var body := StaticBody3D.new()
	body.collision_layer = LAYER_TRACK
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	cs.shape = shape
	body.add_child(cs)
	add_child(body)


func _near_pad(i: int, margin: int) -> bool:
	for f in BOOST_PAD_FRACTIONS:
		var p := int(f * count)
		if absi(posmod(i - p, count)) <= margin or absi(posmod(p - i, count)) <= margin:
			return true
	return false


## Painted grid slots behind the start line (where the cars line up): a thin
## glowing outline per slot, with a tick on the front bar.
func _build_start_grid() -> void:
	var col := Color(0.85, 0.95, 1.0)
	var rows := [-6, -11]            # sample indices of the grid rows (see start_match)
	var mat := _emissive(col, 2.2)
	for row in rows:
		var i := wrapi_idx(row)
		for lateral in [-4.5, 4.5]:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var hw := 1.35              # half width / half length of the slot
			var hl := 2.4
			var t := 0.07
			for bar in [[Vector2(-hw, -hl), Vector2(hw, -hl + t)],      # front
					[Vector2(-hw, hl - t), Vector2(hw, hl)],             # rear (short)
					[Vector2(-hw, -hl), Vector2(-hw + t, hl)],           # left
					[Vector2(hw - t, -hl), Vector2(hw, hl)]]:            # right
				var a: Vector2 = bar[0]
				var b: Vector2 = bar[1]
				for tri in [[a, Vector2(b.x, a.y), b], [a, b, Vector2(a.x, b.y)]]:
					for p in tri:
						st.set_normal(Vector3.UP)
						st.add_vertex(Vector3(p.x, 0.0, p.y))
			var mi := MeshInstance3D.new()
			mi.mesh = st.commit()
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var centre: Vector3 = point(i) + right(i) * lateral + up_at(i) * 0.035
			mi.transform = Transform3D(Basis.looking_at(fwd(i), up_at(i)), centre)
			add_child(mi)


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
			if is_gap(i) and not is_gap_end(i):
				continue
			if in_tunnel(i) and in_tunnel(j):
				continue  # the tunnel's own surface replaces walls and rails
			for fside in _fork_sides(i):
				if fside != 0.0 and sd[0] * fside < 0.0 and (fork_offset(i) < WIDTH * 0.5 or fork_offset(j) < WIDTH * 0.5):
					continue   # inner rail only once the two roads are apart
				var ci: Vector3 = points[i] + rights[i] * ((WIDTH * 0.5) * sd[0] + fork_offset(i) * fside) + ups[i] * WALL_HEIGHT
				var cj: Vector3 = points[j] + rights[j] * ((WIDTH * 0.5) * sd[0] + fork_offset(j) * fside) + ups[j] * WALL_HEIGHT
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
		if is_gap(i) or not is_upright(i) or _road_above_or_below(i) or has_lower(i) or in_fork(i):
			continue
		cols.append(i)
	# The lower road's own columns (skipped where other road lies below).
	for i in range(lower_range.x + 6, lower_range.y - LOWER_RAMP, PYLON_EVERY / 2):
		if lower_range.x < 0 or not is_upright(i) or _lower_has_road_below(i):
			continue
		cols.append(-1 - i)   # negative = lower road column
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
		if i < 0:
			i = -1 - i
			top = lower_point(i) - ups[i] * SLAB_DEPTH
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


func _lower_has_road_below(i: int) -> bool:
	var p := lower_point(i)
	for j in range(0, count, 2):
		if has_lower(j):
			continue
		var q := points[j]
		if Vector2(p.x - q.x, p.z - q.z).length() < WIDTH * 0.85 and q.y < p.y:
			return true
	return false


## Lower road: same width / walls / glass as the main road, under it from
## just before the trapdoor to the merge. Its own collision body.
func _build_lower_road() -> void:
	if lower_range.x < 0:
		return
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
	for i in range(lower_range.x, lower_range.y):
		var j := i + 1
		var pi := lower_point(i)
		var pj := lower_point(j)
		var seg := pi.distance_to(pj)
		var li := pi - rights[i] * half
		var ri := pi + rights[i] * half
		var lj := pj - rights[j] * half
		var rj := pj + rights[j] * half
		var v0 := dist
		var v1 := dist + seg
		for k in ROAD_STRIPS:
			var u0 := float(k) / ROAD_STRIPS
			var u1 := float(k + 1) / ROAD_STRIPS
			_quad(road, faces, li.lerp(ri, u0), li.lerp(ri, u1), lj.lerp(rj, u1), lj.lerp(rj, u0), ups[i], ups[j],
					Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1))
		var hi := ups[i] * WALL_HEIGHT
		var hj := ups[j] * WALL_HEIGHT
		_quad(wall, faces, li, lj, lj + hj, li + hi, rights[i], rights[j], Vector2(v0, 0), Vector2(v1, 0), Vector2(v1, 1), Vector2(v0, 1))
		_quad(wall, faces, ri, ri + hi, rj + hj, rj, -rights[i], -rights[j], Vector2(v0, 0), Vector2(v0, 1), Vector2(v1, 1), Vector2(v1, 0))
		if float(_drop.get(i, 0.0)) > SLAB_DEPTH + 2.0:
			var di := -ups[i] * SLAB_DEPTH
			var dj := -ups[j] * SLAB_DEPTH
			_quad(under, no_collide, li + di, ri + di, rj + dj, lj + dj, -ups[i], -ups[j], Vector2(0.08, v0), Vector2(0.92, v0), Vector2(0.92, v1), Vector2(0.08, v1))
			_quad(under, no_collide, li, li + di, lj + dj, lj, -rights[i], -rights[j], Vector2(0, v0), Vector2(0.08, v0), Vector2(0.08, v1), Vector2(0, v1))
			_quad(under, no_collide, ri, rj, rj + dj, ri + di, rights[i], rights[j], Vector2(1, v0), Vector2(1, v1), Vector2(0.92, v1), Vector2(0.92, v0))
		dist += seg
	# Back wall across the start so nothing drives off the open end.
	var s := lower_range.x
	var sl := lower_point(s) - rights[s] * half
	var sr := lower_point(s) + rights[s] * half
	var su := ups[s] * WALL_HEIGHT
	_quad(wall, faces, sl, sl + su, sr + su, sr, fwds[s], fwds[s], Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0))
	var road_mat := ShaderMaterial.new()
	road_mat.shader = load("res://shaders/road.gdshader")
	_register_glass(road_mat)
	var rm := MeshInstance3D.new()
	road.generate_tangents()
	rm.mesh = road.commit()
	rm.material_override = road_mat
	add_child(rm)
	var wm := MeshInstance3D.new()
	wm.mesh = wall.commit()
	var wall_mat := ShaderMaterial.new()
	wall_mat.shader = load("res://shaders/wall.gdshader")
	wm.material_override = wall_mat
	wm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wm)
	var um := MeshInstance3D.new()
	um.mesh = under.commit()
	var under_mat := ShaderMaterial.new()
	under_mat.shader = load("res://shaders/track_under.gdshader")
	_register_glass(under_mat)
	um.material_override = under_mat
	add_child(um)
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


## Holographic rings the track threads through.
func _build_rings() -> void:
	var shader := load("res://shaders/holo_ring.gdshader")
	var colors := [Color(0.1, 0.9, 1.0), Color(1.0, 0.3, 0.8)]
	for n in RING_FRACTIONS.size():
		var i := int(RING_FRACTIONS[n] * count)
		if is_gap(i) or distance_to_gap(i) < 60.0 or near_feature(i, 25) or _near_space_gap(i, 30) or _near_magnet(i, 20) or _near_wormhole(i, 18) or _near_fork(i, 24):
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
