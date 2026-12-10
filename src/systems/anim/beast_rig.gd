class_name BeastRig
extends RefCounted
## The wildlife's bones: the gait, the idle and the ragdoll death of an animal
## rigged by tools/look/rig_beast.gd (the sand pig, the mountain mobs). It drives
## the model's Skeleton3D; the model's "roles" (content/look/beast_rigs.json)
## name the hips, chest, head, tail and the legs, front and hind, each an
## [upper, lower] pair.
##
## Every rest is unrotated, so a pose is a rotation in the model's own axes (snout
## down +Z): about +X a negative angle swings a leg forward, a positive one tips
## the head down.
##
## The gait (animate): the legs swing on one phase that turns with the ground
## covered, so the feet do not skate whatever the speed. A walk steps one leg at a
## time (hind, front, other hind, other front); a run is a gallop, the front pair
## then the hind pair, with the back flexing. A lower leg folds while its foot is
## in the air. Standing, a pig noses the ground ("root") and a mob breathes and
## looks about ("breathe"). A mob's swing throws both arms up and down (lunge).
##
## The death (ragdoll_start, ragdoll_step): a point-mass ragdoll like the
## people's (Ragdoll), one particle per bone: the torso (hips, chest and where the
## legs, neck and tail join it) is one rigid block, every other bone keeps its
## length, the legs and the head cannot fold back through the body. The killing
## blow topples it onto its side away from the shooter: the torso keeps its shape
## and turns over about its length, easing in like a fall, while gravity and the
## ground decide where it lands and the legs, head and tail flop; the feet are
## kicked the other way. It lies on the ground under its
## middle (WorldGround, asked a few times a second, not per particle) and sleeps
## once still, after which it costs nothing.

const IDLE_ROOT := "root"
const IDLE_BREATHE := "breathe"

var sk: Skeleton3D
var idle := IDLE_BREATHE
var _hips := -1
var _chest := -1
var _head := -1
var _tail: Array[int] = []
var _front: Array = []            ## [[upper, lower], [upper, lower]]: left, right
var _hind: Array = []
var _rest: PackedVector3Array     ## each bone's rest origin, skeleton space
var _child: PackedInt32Array      ## each bone's first child (-1 for a tip)
var _leg_len := 0.5               ## hip to hoof, skeleton units
var _phase := 0.0
var _amp := 0.0                   ## 0 standing .. 1 moving
var _run := 0.0                   ## 0 walk .. 1 gallop
var _graze := 0.0
var _t := 0.0
var _rag_cfg: Dictionary = {}

# The ragdoll.
var rag_on := false
var _p := PackedVector3Array()
var _o := PackedVector3Array()
var _im := PackedFloat32Array()   ## inverse mass
var _r := PackedFloat32Array()    ## radius (world metres)
var _links: Array = []            ## [a, b, rest, stiffness]
var _mins: Array = []             ## [a, b, least distance]
var _torso: PackedInt32Array
var _ground: WorldGround
var _gp := Vector3.ZERO
var _gn := Vector3.UP
var _g_age := 0.0
var _rag_t := 0.0
var _still := 0.0
var _side := Vector3.ZERO          ## the way it falls (world, along the ground)
var _axis := Vector3.RIGHT         ## what it topples about (world: along its length)
var _rel0 := PackedVector3Array()  ## the torso's points about their middle when it died
var _scale := 1.0


## The rig in `model` (a Skeleton3D whose model root carries "roles"), or null.
static func find(model: Node) -> BeastRig:
	if model == null:
		return null
	var sks := model.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		return null
	var s := sks[0] as Skeleton3D
	var holder: Node = s.get_parent()
	if holder == null or not holder.has_meta("roles"):
		return null
	var rig := BeastRig.new()
	if not rig._bind(s, holder.get_meta("roles")):
		return null
	return rig


func _bind(s: Skeleton3D, roles: Dictionary) -> bool:
	sk = s
	_hips = sk.find_bone(str(roles.get("hips", "hips")))
	_chest = sk.find_bone(str(roles.get("chest", "chest")))
	_head = sk.find_bone(str(roles.get("head", "head")))
	if _hips < 0 or _chest < 0:
		return false
	idle = str(roles.get("idle", IDLE_BREATHE))
	_rag_cfg = roles.get("rag", {})
	for nm in roles.get("tail", []):
		var b := sk.find_bone(str(nm))
		if b >= 0:
			_tail.append(b)
	for key in ["front", "hind"]:
		var into: Array = _front if key == "front" else _hind
		for pair: Array in roles.get(key, []):
			var u := sk.find_bone(str(pair[0]))
			var l := sk.find_bone(str(pair[1]))
			if u < 0 or l < 0:
				return false
			into.append([u, l])
	if _front.size() != 2 or _hind.size() != 2:
		return false
	var n := sk.get_bone_count()
	_rest.resize(n)
	_child.resize(n)
	_child.fill(-1)
	for i in n:
		var par := sk.get_bone_parent(i)
		_rest[i] = sk.get_bone_rest(i).origin + (_rest[par] if par >= 0 else Vector3.ZERO)
		if par >= 0 and _child[par] < 0:
			_child[par] = i
	var tot := 0.0
	for leg: Array in _front + _hind:
		var tip := _child[int(leg[1])]
		tot += _rest[int(leg[0])].distance_to(_rest[tip if tip >= 0 else int(leg[1])])
	_leg_len = maxf(0.1, tot / 4.0)
	return true


## Hang `node` on the head bone where it is now (a mob's glowing eyes), so it
## turns with the head and falls with the ragdoll.
func attach_to_head(node: Node3D) -> void:
	if _head < 0 or node == null:
		return
	var rel := _chain(sk).affine_inverse() * _chain(node)
	var ba := BoneAttachment3D.new()
	ba.name = "HeadAttach"
	ba.bone_name = sk.get_bone_name(_head)
	sk.add_child(ba)
	node.get_parent().remove_child(node)
	ba.add_child(node)
	node.transform = Transform3D(Basis.IDENTITY, -_rest[_head]) * rel


## `n`'s transform from the top of its branch (it need not be in the tree yet).
static func _chain(n: Node3D) -> Transform3D:
	var t := n.transform
	var p := n.get_parent()
	while p is Node3D:
		t = (p as Node3D).transform * t
		p = p.get_parent()
	return t


# ------------------------------------------------------------------ gait

## One frame of the gait. `speed`: m/s over the ground (measured, so a LAN copy
## walks too); `running`: the gallop; `lunge`: a mob's swing, 1 at its start
## easing to 0.
func animate(dt: float, speed: float, running: bool, lunge := 0.0) -> void:
	if sk == null or rag_on:
		return
	_t += dt
	_amp = move_toward(_amp, clampf(speed / 0.6, 0.0, 1.0), dt * 3.0)
	_run = move_toward(_run, 1.0 if running and speed > 0.5 else 0.0, dt * 3.0)
	var a := lerpf(0.34, 0.62, _run)          # upper leg swing, radians either way
	var k := lerpf(0.5, 1.0, _run)            # lower leg fold in the air
	var duty := lerpf(0.62, 0.42, _run)
	var scale := sk.global_basis.get_scale().x
	var stride := 2.0 * _leg_len * scale * sin(a) / duty
	_phase = fposmod(_phase + speed * dt / maxf(0.05, stride), 1.0)
	var ph := _phase * TAU
	# Walk: hind L, front L, hind R, front R a quarter apart. Gallop: the front
	# pair then the hind pair.
	var walk_off := [[0.25, 0.75], [0.0, 0.5]]
	var gal_off := [[0.0, 0.1], [0.5, 0.6]]
	for set_i in 2:
		var legs: Array = _front if set_i == 0 else _hind
		for side in 2:
			var leg: Array = legs[side]
			var uw := _leg_angles(ph + TAU * float(walk_off[set_i][side]), a, k)
			var ug := _leg_angles(ph + TAU * float(gal_off[set_i][side]), a, k)
			var ang := uw.lerp(ug, _run) * _amp
			var up_rot := ang.x
			if set_i == 0 and lunge > 0.0:
				up_rot -= 2.1 * lunge
			_rot(int(leg[0]), Vector3.RIGHT, up_rot)
			_rot(int(leg[1]), Vector3.RIGHT, ang.y)
	# The body: a bob twice a step walking, once a stride galloping, a sway from
	# side to side walking, the back pitching and flexing galloping.
	var bob := (absf(sin(ph * 2.0)) * 0.03 * (1.0 - _run) + (0.5 + 0.5 * sin(ph)) * 0.07 * _run) * _leg_len * _amp
	sk.set_bone_pose_position(_hips, sk.get_bone_rest(_hips).origin - Vector3.UP * bob)
	var hips_q := Quaternion(Vector3.RIGHT, 0.1 * sin(ph) * _run * _amp) \
		* Quaternion(Vector3.FORWARD, 0.045 * sin(ph) * (1.0 - _run) * _amp)
	sk.set_bone_pose_rotation(_hips, hips_q)
	var standing := 1.0 - _amp
	var chest := -0.1 * cos(ph) * _run * _amp - 0.3 * lunge
	var head_x := 0.06 * sin(ph * 2.0) * _amp - 0.2 * lunge
	var head_y := 0.0
	if idle == IDLE_ROOT:
		_graze = move_toward(_graze, standing if standing > 0.95 else 0.0, dt * 1.6)
		chest += 0.12 * _graze
		head_x += _graze * (0.42 + 0.07 * sin(_t * 7.0))
		head_y = _graze * 0.12 * sin(_t * 0.9)
	else:
		chest += 0.03 * sin(_t * 1.7) * standing
		head_y = 0.28 * sin(_t * 0.37) * standing
		head_x += 0.05 * sin(_t * 0.61) * standing
	sk.set_bone_pose_rotation(_chest, Quaternion(Vector3.RIGHT, chest))
	if _head >= 0:
		sk.set_bone_pose_rotation(_head, Quaternion(Vector3.UP, head_y) * Quaternion(Vector3.RIGHT, head_x))
	for i in _tail.size():
		var sway := (0.35 * sin(ph + i * 0.8) * _amp + 0.15 * sin(_t * 2.3 + i)) * (1.0 + i * 0.5)
		_rot(_tail[i], Vector3.FORWARD, sway)


## A leg's [upper, lower] angles at phase `ph`: the upper swings forward (a
## negative angle) and back; the lower folds while the foot comes forward.
static func _leg_angles(ph: float, a: float, k: float) -> Vector2:
	return Vector2(-a * sin(ph), k * maxf(0.0, cos(ph)))


func _rot(b: int, axis: Vector3, ang: float) -> void:
	sk.set_bone_pose_rotation(b, Quaternion(axis, ang))


# ------------------------------------------------------------------ ragdoll

## Go limp. `push`: the blow (world, m/s; zero if nobody in particular);
## `vel`: how it was moving; `world_ground` may be null (flat ground at its feet).
func ragdoll_start(push: Vector3, vel: Vector3, world_ground: WorldGround) -> void:
	if sk == null or rag_on:
		return
	rag_on = true
	_ground = world_ground
	_rag_t = 0.0
	_still = 0.0
	var xf := sk.global_transform
	var scale := xf.basis.get_scale().x
	_scale = scale
	var n := sk.get_bone_count()
	_p.resize(n)
	_o.resize(n)
	_im.resize(n)
	_r.resize(n)
	_links.clear()
	_mins.clear()
	var body_r := float(_rag_cfg.get("body_r", 0.35)) * scale
	var head_r := float(_rag_cfg.get("head_r", 0.18)) * scale
	for i in n:
		_p[i] = xf * sk.get_bone_global_pose(i).origin
		_im[i] = 1.0
		_r[i] = 0.05 * scale
	# The torso block: hips, chest and where everything joins them.
	var torso := [_hips, _chest]
	for i in n:
		var par := sk.get_bone_parent(i)
		if (par == _hips or par == _chest) and not torso.has(i):
			torso.append(i)
	_torso = PackedInt32Array(torso)
	for i in torso.size():
		var a: int = torso[i]
		_im[a] = 1.0 / 3.0
		for j in range(i + 1, torso.size()):
			_link(a, torso[j], 1.0)
	_r[_hips] = body_r
	_r[_chest] = body_r
	for i in n:
		var par := sk.get_bone_parent(i)
		if par >= 0 and not (torso.has(i) and torso.has(par)):
			_link(par, i, 1.0)
	# Legs and the head do not fold back through the body.
	for leg: Array in _front + _hind:
		var top := int(leg[0])
		var tip := _child[int(leg[1])]
		if tip >= 0:
			_mins.append([top, tip, _rest[top].distance_to(_rest[tip]) * scale * 0.55])
			_link(_hips if _hind.has(leg) else _chest, tip, 0.06)    # dead legs stay out, stiffly
	if _head >= 0:
		_r[_head] = head_r
		var tip := _child[_head]
		if tip >= 0:
			_r[tip] = head_r * 0.6
			_mins.append([tip, _chest, _rest[tip].distance_to(_rest[_chest]) * scale * 0.8])
			_mins.append([tip, _hips, _rest[tip].distance_to(_rest[_hips]) * scale * 0.9])
			_link(tip, _chest, 0.12)
	_refresh_ground()
	# The blow: it falls onto the side away from the shooter, its feet kicked the
	# other way and its knees buckling.
	var fwd := (_p[_chest] - _p[_hips])
	fwd -= _gn * fwd.dot(_gn)
	var side := _gn.cross(fwd).normalized() if fwd.length() > 0.01 else xf.basis.x.normalized()
	var flat := push - _gn * push.dot(_gn)
	var dir := signf(flat.dot(side))
	if dir == 0.0:
		dir = 1.0 if (hash(sk.get_instance_id()) & 1) == 0 else -1.0
	_side = side * dir
	_axis = _gn.cross(_side).normalized()
	var c0 := Vector3.ZERO
	for i in _torso:
		c0 += _p[i]
	c0 /= float(_torso.size())
	_rel0.resize(_torso.size())
	for k in _torso.size():
		_rel0[k] = _p[_torso[k]] - c0
	var kick := float(_rag_cfg.get("kick", 0.8)) + minf(flat.length() * 0.1, 0.6)
	var top_h := 0.01
	for i in n:
		top_h = maxf(top_h, (_p[i] - _gp).dot(_gn))
	var dt := 1.0 / 60.0
	for i in n:
		var h := clampf((_p[i] - _gp).dot(_gn) / top_h, 0.0, 1.0)
		var v := vel + side * dir * kick * (h - 0.35)
		_o[i] = _p[i] - v * dt
	for leg: Array in _front + _hind:
		var knee := int(leg[1])
		_o[knee] = _o[knee] + _gn * 0.6 * dt


func _link(a: int, b: int, stiff: float) -> void:
	_links.append([a, b, _p[a].distance_to(_p[b]), stiff])


## One tick of the ragdoll; false once it sleeps (then it is never stepped again).
func ragdoll_step(dt: float) -> bool:
	if not rag_on or sk == null or not is_instance_valid(sk):
		return false
	_rag_t += dt
	_g_age += dt
	if _g_age > 0.15:
		_refresh_ground()
	var g := -_gn * 9.8
	var subs := 2
	var h := dt / subs
	var fastest := 0.0
	# The topple: the torso keeps its shape and turns, easing in over fall_s like a
	# fall, from standing onto its side (lie_deg about its own length, the way the
	# blow pushed it); where it goes is up to gravity and the ground, and the legs,
	# head and tail flop as they will.
	var u := clampf(_rag_t / float(_rag_cfg.get("fall_s", 0.7)), 0.0, 1.0)
	var topple := Basis(_axis, deg_to_rad(float(_rag_cfg.get("lie_deg", 84.0))) * u * u * (3.0 - 2.0 * u))
	var damp := 0.995 if _rag_t < 0.4 else 0.982
	for s in subs:
		for i in _p.size():
			var cur := _p[i]
			var vel := (cur - _o[i]) * damp
			_o[i] = cur
			_p[i] = cur + vel + g * h * h
		var c := Vector3.ZERO
		for i in _torso:
			c += _p[i]
		c /= float(_torso.size())
		for k in _torso.size():
			var i := _torso[k]
			_p[i] += (c + topple * _rel0[k] - _p[i]) * 0.4
		for it in 6:
			for l: Array in _links:
				var a: int = l[0]
				var b: int = l[1]
				var d := _p[b] - _p[a]
				var len := d.length()
				if len < 1e-5:
					continue
				var wsum := _im[a] + _im[b]
				var corr := d * ((len - float(l[2])) / (len * wsum)) * float(l[3])
				_p[a] += corr * _im[a]
				_p[b] -= corr * _im[b]
			for m: Array in _mins:
				var a: int = m[0]
				var b: int = m[1]
				var d := _p[b] - _p[a]
				var len := d.length()
				if len >= float(m[2]) or len < 1e-5:
					continue
				var wsum := _im[a] + _im[b]
				var corr := d * ((len - float(m[2])) / (len * wsum))
				_p[a] += corr * _im[a]
				_p[b] -= corr * _im[b]
			for i in _p.size():
				var above := (_p[i] - _gp).dot(_gn) - _r[i]
				if above < 0.0:
					_p[i] -= _gn * above
		# On the ground: no bounce, and friction on the small points (feet, snout);
		# the body's big round spheres roll.
		for i in _p.size():
			if (_p[i] - _gp).dot(_gn) - _r[i] < 0.005:
				var v := _p[i] - _o[i]
				var vn := _gn * v.dot(_gn)
				_o[i] += vn + (v - vn) * (0.02 if _r[i] > 0.12 * _scale else 0.2)
		if s == subs - 1:
			for i in _p.size():
				fastest = maxf(fastest, (_p[i] - _o[i]).length() / h)
	_write_pose()
	_still = _still + dt if fastest < 0.12 else 0.0
	if (_rag_t > 0.6 and _still > 0.35) or _rag_t > float(_rag_cfg.get("max_s", 5.0)):
		rag_on = false
		return false
	return true


func _refresh_ground() -> void:
	_g_age = 0.0
	var c := Vector3.ZERO
	for i in _torso:
		c += _p[i]
	c /= maxf(1.0, float(_torso.size()))
	if _ground == null:
		if _gp == Vector3.ZERO:
			var lowest := INF
			for p in _p:
				lowest = minf(lowest, p.y)
			_gp = Vector3(c.x, lowest, c.z)
			_gn = Vector3.UP
		return
	var up := _ground.up_at(c)
	_gp = _ground.surface_below(c + up * 3.0)
	_gn = _ground.up_at(_gp)


## The particles back onto the bones: the torso's turn from three of its
## points, every other bone turned (from its parent's turn) to point at its child.
func _write_pose() -> void:
	var inv := sk.global_transform.affine_inverse()
	var q := PackedVector3Array()
	q.resize(_p.size())
	for i in _p.size():
		q[i] = inv * _p[i]
	var l_top := int(_front[0][0])
	var r_top := int(_front[1][0])
	var b0 := _frame(_rest[_hips], _rest[_chest], _rest[l_top], _rest[r_top])
	var b1 := _frame(q[_hips], q[_chest], q[l_top], q[r_top])
	var turn := (b1 * b0.inverse()).orthonormalized()
	sk.set_bone_pose_position(_hips, q[_hips])
	sk.set_bone_pose_rotation(_hips, turn.get_rotation_quaternion())
	sk.set_bone_pose_rotation(_chest, Quaternion.IDENTITY)
	var glob: Array[Basis] = []
	glob.resize(sk.get_bone_count())
	glob[_hips] = turn
	glob[_chest] = turn
	for i in sk.get_bone_count():
		if i == _hips or i == _chest:
			continue
		var par := sk.get_bone_parent(i)
		var pb: Basis = glob[par] if par >= 0 else Basis.IDENTITY
		var c := _child[i]
		if c < 0 or (_torso.has(c) and _torso.has(i)):
			glob[i] = pb
			sk.set_bone_pose_rotation(i, Quaternion.IDENTITY)
			continue
		var from := (pb * (_rest[c] - _rest[i])).normalized()
		var to := (q[c] - q[i]).normalized()
		var arc := _arc(from, to)
		glob[i] = Basis(arc) * pb
		sk.set_bone_pose_rotation(i, (pb.inverse() * glob[i]).get_rotation_quaternion())


static func _frame(hips: Vector3, chest: Vector3, l: Vector3, r: Vector3) -> Basis:
	var f := (chest - hips).normalized()
	var s := r - l
	s = (s - f * s.dot(f)).normalized()
	return Basis(s, f.cross(s), f)


static func _arc(a: Vector3, b: Vector3) -> Quaternion:
	var d := a.dot(b)
	if d > 0.99999:
		return Quaternion.IDENTITY
	if d < -0.9999:
		var axis := a.cross(Vector3.RIGHT)
		if axis.length() < 0.1:
			axis = a.cross(Vector3.UP)
		return Quaternion(axis.normalized(), PI)
	return Quaternion(a, b)
