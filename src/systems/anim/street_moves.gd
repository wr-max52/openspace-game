extends RefCounted
## Issue #1157: what the people in a street scene do (StreetScene), as pure math
## like ClubMoves: a move and a time give joint rotations (degrees) and where the
## hips are. Every move returns every joint (BodyAnimator.JOINTS), so a figure
## switching moves never keeps a stale one.
##
##   pour     a tea keeper: the glass low in the left hand, the kettle in the
##            right raised high and the tea poured down in a long stream, then
##            back down (`pouring` true while it runs)
##   sit_sip  sat on a stool, a glass at the chest, a sip now and then
##   smoke    standing easy on one leg, the left arm across the waist, the right
##            hand up to the mouth for a drag (`puff` true just after)
##   rummage  crouched over a heap, hands going through it, a look round
##   queue    waiting in line: weight from foot to foot, a hand on a hip or both
##            down, looking about
##   fill     crouched at a tap, both hands steadying a jar under it
##   kneel    on both knees before a shrine, hands together, head bowed, a deeper
##            bow now and then
##   sit_rest sat on a bench, hands on the thighs, looking about
##   tend     crouched at a bed, one hand working the soil, the other on a knee
##   drum     sat on a crate, a hand drum between the knees, the hands striking
##            it in turn on the beat (BPM), the head nodding
##   listen   standing, nodding to the beat, arms folded or hands in front
##   dance    a dance of FloatDances, by seed
##
## The beat moves (drum, listen, dance) are not shifted by the seed: a scene's
## busker and listeners keep the one beat.
##
## A crouch and a sit put the hips behind the feet: the feet stay where the
## figure stands (its origin), pelvis_z moves the hips back.
##
## Conventions are CharacterKit's (see ClubMoves): the model faces +Z, its left is
## +X. A negative X on a shoulder lifts the arm forward, a negative Z on the right
## shoulder (positive on the left) lifts it out to the side, a negative X on an
## elbow bends it, a negative X on a hip swings the leg forward, a positive X on a
## knee bends the shin back. A positive X on the spine or chest bows forward, a
## positive X on the head looks down and a positive Y turns it to the left.

const BA := preload("res://src/systems/anim/body_animator.gd")
const CM := preload("res://src/systems/anim/club_moves.gd")

const FD := preload("res://src/systems/anim/float_dances.gd")

const MOVES := ["pour", "sit_sip", "smoke", "rummage", "queue", "fill", "kneel", "sit_rest", "tend", "drum", "listen", "dance"]
const BPM := 104.0              ## the busker's beat
const DANCES := ["moon_sway", "body_roll"]
const STAND_Y := 0.965
const POUR_S := 5.0             ## a pour, up and down
const SIP_EVERY_S := 7.0
const DRAG_EVERY_S := 8.0
const RUMMAGE_S := 2.6


## The move at `t` seconds; `seed` shifts it so two people never move together.
## { joints, pelvis_y, pelvis_z, pelvis_x } and, for some moves, pouring / puff.
static func pose(move: String, t: float, seed := 0) -> Dictionary:
	var ph := float(absi(seed) % 997) * 0.731
	match move:
		"pour":
			return _pour(t + ph * 0.3)
		"sit_sip":
			return _sit_sip(t + ph, seed)
		"smoke":
			return _smoke(t + ph, seed)
		"rummage":
			return _rummage(t + ph)
		"fill":
			return _fill(t + ph)
		"kneel":
			return _kneel(t + ph)
		"sit_rest":
			return _sit_rest(t + ph, seed)
		"tend":
			return _tend(t + ph)
		"drum":
			return _drum(t)
		"listen":
			return _listen(t, seed)
		"dance":
			return FD.pose(DANCES[absi(seed) % DANCES.size()], t + float(absi(seed) % 7))
		_:
			return _queue(t + ph, seed)


static func zero() -> Dictionary:
	var j := {}
	for n in BA.JOINTS:
		j[n] = Vector3.ZERO
	return j


static func _out(j: Dictionary, py: float, pz := 0.0, px := 0.0) -> Dictionary:
	return { "joints": j, "pelvis_y": py, "pelvis_z": pz, "pelvis_x": px }


## Both legs bent: the hip `hip` degrees forward, the knee `knee` back, the foot
## flat. { pelvis_y, ahead (how far the feet are ahead of the hips) }.
static func legs(j: Dictionary, hip: float, knee: float, splay := 8.0) -> Dictionary:
	j.l_hip = Vector3(-hip, 0.0, splay)
	j.r_hip = Vector3(-hip, 0.0, -splay)
	j.l_knee = Vector3(knee, 0.0, 0.0)
	j.r_knee = Vector3(knee, 0.0, 0.0)
	j.l_ankle = Vector3(hip - knee, 0.0, 0.0)
	j.r_ankle = Vector3(hip - knee, 0.0, 0.0)
	var h := deg_to_rad(hip)
	var s := deg_to_rad(hip - knee)
	return { "pelvis_y": BA.ANKLE_ABOVE_SOLE + BA.THIGH * cos(h) + BA.SHIN * cos(s) - BA.HIP_Y,
		"ahead": BA.THIGH * sin(h) + BA.SHIN * sin(s) }


## Standing easy: the weight on one leg (side 1 left, -1 right), that hip out a
## little, the other knee soft.
static func _stand(j: Dictionary, side: float, k: float) -> float:
	var soft := 10.0 * k
	if side > 0.0:
		j.r_hip = Vector3(-soft * 0.5, 0.0, -3.0)
		j.r_knee = Vector3(soft, 0.0, 0.0)
		j.r_ankle = Vector3(-soft * 0.5, 0.0, 0.0)
		j.l_hip = Vector3(0.0, 0.0, 2.0)
	else:
		j.l_hip = Vector3(-soft * 0.5, 0.0, 3.0)
		j.l_knee = Vector3(soft, 0.0, 0.0)
		j.l_ankle = Vector3(-soft * 0.5, 0.0, 0.0)
		j.r_hip = Vector3(0.0, 0.0, -2.0)
	j.pelvis = Vector3(0.0, 0.0, 3.0 * side * k)
	j.spine = Vector3(0.0, 0.0, -2.0 * side * k)
	return STAND_Y - 0.012 * k


static func _smooth(x: float) -> float:
	var u := clampf(x, 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)


## A bump 0..1..0 over [a, b] in a loop position u, `ease` seconds each way.
static func _bump(u: float, a: float, b: float, ease: float) -> float:
	return _smooth((u - a) / ease) * (1.0 - _smooth((u - b) / ease))


# ------------------------------------------------------------------ moves

static func _pour(t: float) -> Dictionary:
	var j := zero()
	var py := _stand(j, 1.0, 0.6)
	var u := fposmod(t, POUR_S)
	var up := _bump(u, 0.6, 3.4, 0.9)                 # the kettle goes up, holds, comes down
	# The glass low in front, in the left hand.
	j.l_shoulder = Vector3(-30.0, 0.0, 6.0)
	j.l_elbow = Vector3(-58.0 + 12.0 * up, 0.0, 0.0)
	j.l_wrist = Vector3(0.0, 0.0, -10.0)
	# The kettle: from the chest up over the head and forward.
	j.r_shoulder = Vector3(lerpf(-28.0, -142.0, up), 0.0, lerpf(-6.0, -12.0, up))
	j.r_elbow = Vector3(lerpf(-78.0, -26.0, up), 0.0, 0.0)
	j.r_wrist = Vector3(lerpf(0.0, 28.0, _bump(u, 1.6, 3.0, 0.3)), 0.0, 0.0)
	j.chest = Vector3(-4.0 * up, 0.0, 0.0)
	j.neck = Vector3(10.0, 0.0, 0.0)
	j.head = Vector3(14.0 - 8.0 * up, 0.0, 0.0)       # eyes on the glass
	var out := _out(j, py)
	out["pouring"] = u > 1.7 and u < 2.9
	return out


static func _sit_sip(t: float, seed: int) -> Dictionary:
	var sp := BA.sit_pose()
	var j: Dictionary = zero()
	for n in sp.joints:
		j[n] = sp.joints[n]
	# The hands off the grips: the left on the thigh, the glass at the chest.
	j.l_shoulder = Vector3(-34.0, 0.0, 6.0)
	j.l_elbow = Vector3(-52.0, 0.0, 0.0)
	j.r_shoulder = CM.HOLD.r_shoulder
	j.r_elbow = CM.HOLD.r_elbow
	j.r_wrist = Vector3.ZERO
	j.spine = Vector3(6.0, 0.0, 0.0)                  # leaning in to talk
	var every := SIP_EVERY_S + float(absi(seed) % 5)
	var u := fposmod(t, every)
	if u < CM.SIP_S:
		var s: Dictionary = CM.sip_pose(u / CM.SIP_S)
		for n in s:
			j[n] = s[n]
	else:
		j.head = Vector3(6.0 * sin(t * 0.7), 18.0 * sin(t * 0.31 + float(seed % 7)), 0.0)
	var h := deg_to_rad(BA.SIT_HIP)
	return _out(j, float(sp.pelvis_y), -(BA.THIGH * sin(h) + BA.SHIN * sin(deg_to_rad(BA.SIT_HIP - BA.SIT_KNEE))))


static func _smoke(t: float, seed: int) -> Dictionary:
	var j := zero()
	var side := 1.0 if seed % 2 == 0 else -1.0
	var py := _stand(j, side, 1.0)
	# The left arm across the waist, the right elbow resting on it.
	j.l_shoulder = Vector3(-22.0, 0.0, -14.0)
	j.l_elbow = Vector3(-100.0, 0.0, 0.0)
	j.l_wrist = Vector3(0.0, 0.0, 10.0)
	var every := DRAG_EVERY_S + float(absi(seed) % 4)
	var u := fposmod(t, every)
	var drag := _bump(u, 0.0, 1.6, 0.6)
	j.r_shoulder = Vector3(lerpf(-24.0, -50.0, drag), 0.0, lerpf(-8.0, -22.0, drag))
	j.r_elbow = Vector3(lerpf(-96.0, -138.0, drag), 0.0, 0.0)
	j.r_wrist = Vector3(lerpf(0.0, -12.0, drag), 0.0, 0.0)
	j.head = Vector3(-6.0 * _bump(u, 2.1, 3.0, 0.4), 22.0 * sin(t * 0.23 + float(seed % 5)) * (1.0 - drag), 0.0)
	j.neck = Vector3(2.0, 0.0, 0.0)
	var out := _out(j, py)
	out["puff"] = u > 2.2 and u < 3.0              # breathed out after the drag
	return out


static func _rummage(t: float) -> Dictionary:
	var j := zero()
	var lg := legs(j, 96.0, 128.0, 14.0)
	j.spine = Vector3(22.0, 0.0, 0.0)
	j.chest = Vector3(16.0, 0.0, 0.0)
	var u := fposmod(t, RUMMAGE_S * 4.0)
	var look := _bump(u, RUMMAGE_S * 3.0, RUMMAGE_S * 3.8, 0.5)   # every fourth: up for a look round
	var a := sin(t * TAU / RUMMAGE_S)
	j.r_shoulder = Vector3(lerpf(-58.0 + 16.0 * a, -20.0, look), 0.0, -6.0)
	j.r_elbow = Vector3(lerpf(-24.0 - 14.0 * maxf(a, 0.0), -60.0, look), 0.0, 0.0)
	j.l_shoulder = Vector3(lerpf(-58.0 - 16.0 * a, -14.0, look), 0.0, 6.0)
	j.l_elbow = Vector3(lerpf(-24.0 - 14.0 * maxf(-a, 0.0), -30.0, look), 0.0, 0.0)
	j.spine = j.spine.lerp(Vector3(6.0, 0.0, 0.0), look)
	j.chest = j.chest.lerp(Vector3(0.0, 0.0, 0.0), look)
	j.neck = Vector3(lerpf(14.0, 0.0, look), 0.0, 0.0)
	j.head = Vector3(lerpf(10.0, -4.0, look), 34.0 * look * sin(t * 1.3), 0.0)
	return _out(j, float(lg.pelvis_y), -float(lg.ahead))


static func _queue(t: float, seed: int) -> Dictionary:
	var j := zero()
	var shift := sin(t * TAU / (9.0 + float(absi(seed) % 4)))
	var py := _stand(j, signf(shift) if absf(shift) > 0.05 else 1.0, absf(shift))
	if seed % 3 == 0:
		j.r_shoulder = Vector3(-8.0, 0.0, -24.0)       # a hand on the hip
		j.r_elbow = Vector3(-92.0, 0.0, 0.0)
		j.r_wrist = Vector3(0.0, 0.0, -20.0)
	else:
		j.r_shoulder = Vector3(-4.0, 0.0, -4.0)
	j.l_shoulder = Vector3(-4.0, 0.0, 4.0)
	j.l_elbow = Vector3(-8.0, 0.0, 0.0)
	j.head = Vector3(4.0 * sin(t * 0.5), 26.0 * sin(t * 0.19 + float(seed % 9)), 0.0)
	return _out(j, py)


static func _fill(t: float) -> Dictionary:
	var j := zero()
	var lg := legs(j, 92.0, 124.0, 16.0)
	j.spine = Vector3(16.0, 0.0, 0.0)
	j.chest = Vector3(10.0, 0.0, 0.0)
	var b := 2.0 * sin(t * 1.7)
	j.r_shoulder = Vector3(-46.0 + b, 0.0, -4.0)
	j.r_elbow = Vector3(-34.0, 0.0, 0.0)
	j.l_shoulder = Vector3(-46.0 - b, 0.0, 4.0)
	j.l_elbow = Vector3(-34.0, 0.0, 0.0)
	j.neck = Vector3(12.0, 0.0, 0.0)
	j.head = Vector3(12.0, 0.0, 0.0)
	return _out(j, float(lg.pelvis_y), -float(lg.ahead))


## On both knees: thighs upright, shins flat behind, the toes pointing back.
static func _kneel(t: float) -> Dictionary:
	var j := zero()
	for side in ["l", "r"]:
		var sg := 1.0 if side == "l" else -1.0
		j[side + "_hip"] = Vector3(-4.0, 0.0, 6.0 * sg)
		j[side + "_knee"] = Vector3(92.0, 0.0, 0.0)
		j[side + "_ankle"] = Vector3(55.0, 0.0, 0.0)
	var u := fposmod(t, 11.0)
	var bow := _bump(u, 6.0, 8.6, 1.0)                 # every so often a deep bow
	var breath := 0.5 + 0.5 * sin(t * 1.3)
	j.spine = Vector3(8.0 + 26.0 * bow + 1.5 * breath, 0.0, 0.0)
	j.chest = Vector3(4.0 + 10.0 * bow, 0.0, 0.0)
	# The hands together before the chest.
	j.r_shoulder = Vector3(-34.0 - 6.0 * bow, 0.0, 16.0)
	j.r_elbow = Vector3(-118.0, 0.0, 0.0)
	j.r_wrist = Vector3(0.0, 0.0, 14.0)
	j.l_shoulder = Vector3(-34.0 - 6.0 * bow, 0.0, -16.0)
	j.l_elbow = Vector3(-118.0, 0.0, 0.0)
	j.l_wrist = Vector3(0.0, 0.0, -14.0)
	j.neck = Vector3(12.0, 0.0, 0.0)
	j.head = Vector3(18.0 + 10.0 * bow, 0.0, 0.0)
	return _out(j, 0.08 + BA.THIGH - BA.HIP_Y - 0.02 * bow)


## Sat on a bench, the hands on the thighs, looking about.
static func _sit_rest(t: float, seed: int) -> Dictionary:
	var sp := BA.sit_pose()
	var j: Dictionary = zero()
	for n in sp.joints:
		j[n] = sp.joints[n]
	j.l_shoulder = Vector3(-30.0, 0.0, 4.0)
	j.l_elbow = Vector3(-44.0, 0.0, 0.0)
	j.r_shoulder = Vector3(-30.0, 0.0, -4.0)
	j.r_elbow = Vector3(-44.0, 0.0, 0.0)
	j.spine = Vector3(-6.0, 0.0, 0.0)                 # sat back
	j.head = Vector3(4.0 + 4.0 * sin(t * 0.4), 30.0 * sin(t * 0.17 + float(seed % 7)), 0.0)
	var h := deg_to_rad(BA.SIT_HIP)
	return _out(j, float(sp.pelvis_y), -(BA.THIGH * sin(h) + BA.SHIN * sin(deg_to_rad(BA.SIT_HIP - BA.SIT_KNEE))))


## Crouched at a bed: the right hand works the soil, the left rests on a knee.
static func _tend(t: float) -> Dictionary:
	var j := zero()
	var lg := legs(j, 98.0, 130.0, 16.0)
	j.spine = Vector3(26.0, 0.0, 0.0)
	j.chest = Vector3(12.0, 0.0, 0.0)
	var a := sin(t * TAU / 1.8)
	var pause := _bump(fposmod(t, 12.0), 8.0, 10.5, 0.6)   # now and then sits back and looks
	j.r_shoulder = Vector3(lerpf(-62.0 + 10.0 * a, -30.0, pause), 0.0, -4.0)
	j.r_elbow = Vector3(lerpf(-20.0 - 12.0 * absf(a), -70.0, pause), 0.0, 0.0)
	j.r_wrist = Vector3(18.0 * a * (1.0 - pause), 0.0, 0.0)
	j.l_shoulder = Vector3(-40.0, 0.0, 10.0)
	j.l_elbow = Vector3(-50.0, 0.0, 0.0)
	j.spine = j.spine.lerp(Vector3(8.0, 0.0, 0.0), pause)
	j.neck = Vector3(lerpf(16.0, 0.0, pause), 0.0, 0.0)
	j.head = Vector3(lerpf(14.0, 0.0, pause), 30.0 * pause * sin(t * 0.9), 0.0)
	return _out(j, float(lg.pelvis_y), -float(lg.ahead))


## Sat on a crate, a hand drum between the knees: the hands strike it in turn on
## the beat, the head nods, the body rocks.
static func _drum(t: float) -> Dictionary:
	var sp := BA.sit_pose()
	var j: Dictionary = zero()
	for n in sp.joints:
		j[n] = sp.joints[n]
	j.l_hip = Vector3(-SIT_DRUM_HIP, 0.0, 16.0)        # knees apart round the drum
	j.r_hip = Vector3(-SIT_DRUM_HIP, 0.0, -16.0)
	var beat := t * BPM / 60.0
	var l := pow(maxf(0.0, sin(PI * beat)), 2.0)       # each hand up, then down on its beat
	var r := pow(maxf(0.0, -sin(PI * beat)), 2.0)
	j.spine = Vector3(14.0 + 3.0 * absf(sin(PI * beat)), 0.0, 0.0)
	j.l_shoulder = Vector3(-30.0 - 16.0 * l, 0.0, -2.0)
	j.l_elbow = Vector3(-58.0 - 22.0 * l, 0.0, 0.0)
	j.l_wrist = Vector3(-14.0 * l, 0.0, 0.0)
	j.r_shoulder = Vector3(-30.0 - 16.0 * r, 0.0, 2.0)
	j.r_elbow = Vector3(-58.0 - 22.0 * r, 0.0, 0.0)
	j.r_wrist = Vector3(-14.0 * r, 0.0, 0.0)
	j.neck = Vector3(6.0, 0.0, 0.0)
	j.head = Vector3(6.0 + 8.0 * absf(sin(PI * beat)), 10.0 * sin(t * 0.5), 0.0)
	var h := deg_to_rad(BA.SIT_HIP)
	return _out(j, float(sp.pelvis_y), -(BA.THIGH * sin(h) + BA.SHIN * sin(deg_to_rad(BA.SIT_HIP - BA.SIT_KNEE))))

const SIT_DRUM_HIP := 78.0


## Standing to listen: a nod and a sway on the beat; arms folded or hands
## clasped in front.
static func _listen(t: float, seed: int) -> Dictionary:
	var j := zero()
	var beat := t * BPM / 60.0
	var sway := sin(PI * beat * 0.5)
	var py := _stand(j, signf(sway) if absf(sway) > 0.05 else 1.0, absf(sway) * 0.6)
	if absi(seed) % 2 == 0:
		j.r_shoulder = Vector3(-26.0, 0.0, 22.0)        # arms folded
		j.r_elbow = Vector3(-112.0, 0.0, 0.0)
		j.l_shoulder = Vector3(-30.0, 0.0, -22.0)
		j.l_elbow = Vector3(-104.0, 0.0, 0.0)
	else:
		j.r_shoulder = Vector3(-12.0, 0.0, 10.0)        # hands together low in front
		j.r_elbow = Vector3(-34.0, 0.0, 0.0)
		j.l_shoulder = Vector3(-12.0, 0.0, -10.0)
		j.l_elbow = Vector3(-34.0, 0.0, 0.0)
	j.head = Vector3(4.0 + 7.0 * absf(sin(PI * beat)), 8.0 * sin(t * 0.3 + float(absi(seed) % 5)), 0.0)
	return _out(j, py)
