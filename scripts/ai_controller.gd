class_name AIController
extends RefCounted
## Track-following AI driver. Steers toward a look-ahead point on its lane,
## slows for bends, boosts on straights and into the ramp, levels itself in
## the air with pitch/roll and uses a double jump if it comes up short.

var track: Track
var lane := 0.0          ## preferred lateral offset (m)
var skill := 1.0         ## 0.9 .. 1.0, scales top speed and boost use
var pace_mult := 1.0     ## set by the race manager (light catch-up)
var corner_bonus := 1.0  ## difficulty: >1 carries more speed through bends
var boost_reserve := 20.0  ## difficulty: boost kept back before using it on straights
var force_drift := false ## screenshots / debug: drift whenever moving
var force_boost := false ## screenshots / debug: boost all the time (meter stays full)
var stuck_timer := 0.0
## Speed to take the jump at: enough to clear the gap on both circuits,
## not so much that the fastest cars overshoot the landing.
const RAMP_SPEED := 50.0
## Speed to drive the roll sections (ceiling runs) at.
const ROLL_SPEED := 42.0
var needs_respawn := false
var _wander := 0.0
var wander_amp := 1.5     ## m of slow lane drift (tests set 0 so cars hold a lane)


func _init(t: Track, lane_offset: float, skill_level: float) -> void:
	track = t
	lane = lane_offset
	skill = skill_level
	_wander = randf() * TAU


var _orb_seen := {}   ## orb sample -> true when this driver spotted it
var _fork_side := {}   ## fork index -> -1 (left, boost pads) or +1 (right, orb)


func update(car: Car, dt: float) -> void:
	var idx := car.track_index
	var pos := car.global_position
	var v := car.linear_velocity
	var speed := v.length()
	var b := car.global_transform.basis.orthonormalized()
	var fwd_speed := v.dot(-b.z)
	var gap_dist := track.distance_to_gap(idx)
	var near_ramp := (gap_dist < 140.0 or track.is_gap(idx)) and not track.on_lower(idx, pos)
	var in_feature := track.near_feature(idx, 10)  # loop / corkscrew: commit, centre line, full throttle

	_wander += dt * 0.35
	var my_lane := 0.0 if (near_ramp or in_feature) else lane + sin(_wander) * wander_amp
	var look := 9.0 + speed * 0.5
	var ti := track.index_ahead(idx, look)
	var target := track.path_point(ti, pos, idx) + track.right(ti) * my_lane
	# Steer round an orb coming up (skilled drivers see it; others sometimes
	# still hit one): hold a line well to one side of it until it is passed.
	if gap_dist > 45.0 and not track.is_gap(idx) and not in_feature:
		var dl := _orb_dodge(idx, int(look / Track.SPACING) + 26, pos)
		if not is_nan(dl):
			target = track.path_point(ti, pos, idx) + track.right(ti) * dl
	var fk := track.fork_at(ti)
	if fk >= 0:
		# Pick a branch for this fork (once) and follow it.
		if not _fork_side.has(fk):
			_fork_side[fk] = -1.0 if randf() < 0.5 else 1.0
		# Centre on the chosen branch (no lane wander): the branch is only 18 m wide.
		target = track.path_point(ti, pos, idx) + track.right(ti) * track.fork_offset(ti) * float(_fork_side[fk])
	var local := b.transposed() * (target - pos)
	var ang := atan2(local.x, -local.z)
	car.in_steer = clampf(ang * 2.4, -1.0, 1.0)

	# How sharp is the road ahead? Compare headings over the braking zone.
	# Measured sideways relative to the road (not in world XZ), so the loop
	# and corkscrew don't read as hairpins.
	var i1 := track.index_ahead(idx, 6.0)
	var f1 := track.fwd(i1)
	var f2 := track.fwd(track.index_ahead(idx, 20.0 + speed * 0.9))
	var lat := clampf(f2.dot(track.right(i1)), -1.0, 1.0)
	var bend := absf(asin(lat))
	if f2.dot(f1) < 0.0 and absf(lat) > 0.2:
		bend = PI - bend
	var top := car.max_speed * skill * pace_mult
	var corner_speed := lerpf(top, 17.0 * corner_bonus, clampf(bend / 1.4, 0.0, 1.0))

	var rolling := track.near_roll(idx, 25)
	if rolling and fwd_speed > ROLL_SPEED + 3.0:
		car.in_throttle = -0.5
	elif rolling and fwd_speed > ROLL_SPEED:
		car.in_throttle = 0.0
	elif near_ramp or in_feature:
		car.in_throttle = 1.0
	elif fwd_speed > corner_speed + 4.0:
		car.in_throttle = -0.6
	elif fwd_speed > corner_speed:
		car.in_throttle = 0.0
	else:
		car.in_throttle = 1.0
	car.in_drift = (bend > 1.0 and speed > 28.0 and not in_feature) or (force_drift and speed > 15.0 and not in_feature)

	var aligned := absf(ang) < 0.2
	var want_boost := false
	if near_ramp and gap_dist < 110.0 and fwd_speed < RAMP_SPEED:
		want_boost = car.boost > 0.0
	elif bend < 0.12 and aligned and car.boost > boost_reserve * skill and fwd_speed > 18.0 and fwd_speed < top + 10.0:
		want_boost = true
	car.in_boost = (want_boost and not rolling) or force_boost
	if force_boost:
		car.boost = Car.BOOST_MAX

	# Air: level the car to world up; double jump if sinking short of the landing.
	car.in_pitch = 0.0
	car.in_roll = 0.0
	if car.wheels_on == 0 and car.air_time > 0.05:
		var u := b.transposed() * Vector3.UP
		car.in_pitch = clampf(u.z * 3.0, -1.0, 1.0)
		car.in_roll = clampf(u.x * 3.0, -1.0, 1.0)
		car.in_steer = 0.0
		if track.is_gap(idx) and car.air_jump_available and v.y < -2.0:
			var land := track.point(track.gap_end_at(idx))
			if pos.y < land.y + 1.5:
				car.jump_queued = true

	# Stuck detection (wall-pinned, flipped, etc.).
	if car.locked:
		stuck_timer = 0.0
	elif speed < 3.0:
		stuck_timer += dt
		if stuck_timer > 2.5:
			stuck_timer = 0.0
			needs_respawn = true
	else:
		stuck_timer = 0.0


## Lateral offset (m from the centre line) that takes the car's line clear
## of an orb up to `reach` samples ahead, or NAN when none is near. Each
## driver notices a given orb with chance (skill - 0.5) * 2, so weaker AI
## still get shocked now and then.
func _orb_dodge(idx: int, reach: int, pos: Vector3) -> float:
	for spot in track.orb_spots:
		var oi := int(spot.x)
		var d := posmod(oi - idx, track.count)
		if d > reach or d < 2:
			continue
		if not _orb_seen.has(oi):
			_orb_seen[oi] = randf() < (skill - 0.5) * 2.0
		if not _orb_seen[oi]:
			continue
		# Pass on the side with more road (the orb's lateral spot is never
		# more than ~4.5 m off centre, the road is 9 m each side).
		var side := 1.0 if spot.y <= 0.0 else -1.0
		if absf(spot.y) < 1.5:
			side = 1.0 if lane >= 0.0 else -1.0
		return spot.y + side * 6.0
	return NAN
