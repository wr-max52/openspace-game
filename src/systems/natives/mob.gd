class_name Mob
extends CharacterBody3D
## Issue #982: one mob on a mountain (the home world's sand dogs; any planet's
## `mobs` block). Its tier file (content/core/mobs/<tier>.json, laid over by the
## planet's block) says how it fights, how big it is, its colours and its pay.
##
## Calm, it wanders a few metres round its own spot on the rock. When the player
## comes within its sight on or near the mountain it knuckle-runs at them and
## swings (melee damage); it gives up and walks home past leash_m from its spot.
## It dies to bolts and blades like anything else (apply_damage).
##
## It rides the ground the way the sand pig does (WorldGround: the mountain's rock
## tops are ground there), moved here rather than by physics. A step that rises
## more than climb_m, or puts its body into rock (WorldGround.hit, the rock's own
## shape), is a wall: it slides round it or stops. So it walks the shelves, ramps
## and jump stairs, and drops off a shelf only while chasing.

signal killed(mob: Mob, by_player: bool)

var cfg: Dictionary = {}
var tier := ""
var ground: WorldGround
var home := Vector3.ZERO
var zone_c := Vector3.ZERO          ## the mountain's centre (world)
var zone_r := 0.0                   ## its foot's reach plus near_m: where it notices you
var hp := 40
var dead := false
var target: Node3D                  ## the player
var chasing := false
var swings := 0                     ## swings that landed (tests)
var _goal := Vector3.INF
var _rest := 0.0
var _swing_cd := 0.0
var _lunge := 0.0                   ## the swing's pose, 1 at its start, easing to 0
var _rng := RandomNumberGenerator.new()
var _t := 0.0
var _walk := 0.0                    ## the gait's phase
var _moving := false
var _heading := Vector3.FORWARD
var _by_player := true              ## the last hit was the player's (or nobody's in particular)
var _look: Node3D
var _torso: Node3D
var _arms: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _size := Vector3.ONE
var model := false                  ## issue #983: built from the tier's look.scene, not the placeholder
## The model's bones (BeastRig): the knuckle-walk, the charge, the swing, and the
## ragdoll when it dies. Null for the placeholder (it rolls over instead).
var rig: BeastRig
var _hit_from := Vector3.INF        ## where the last blow came from (the ragdoll falls away from it)
## Far from the player and calm, it moves once every `lod_stride` ticks with the
## time of the ticks in between, like the sand pig.
var lod_stride := 3
var _lod_dt := 0.0
var _lod_n := 0
var _lod_slot := 0

static var _mats := {}              ## colour -> material, shared by every mob (no LookMaterials)
static var _bodies := {}            ## size -> the merged fur body mesh, shared by a tier


## `mob_cfg`: the tier's numbers with the planet's overrides and the shared
## mobs.json keys under them; `at`: its spot on the rock; `zone_center` and
## `zone_radius`: the mountain (where it notices the player).
func setup(mob_cfg: Dictionary, world_ground: WorldGround, at: Vector3, zone_center: Vector3,
		zone_radius: float, rng_seed: int, mats: LookMaterials = null) -> void:
	cfg = mob_cfg
	tier = str(cfg.get("id", "mob"))
	ground = world_ground
	home = at
	zone_c = zone_center
	zone_r = zone_radius
	hp = int(cfg.get("hp", 40))
	lod_stride = maxi(1, int(cfg.get("lod_stride", 3)))
	_rng.seed = rng_seed
	_lod_slot = absi(rng_seed) % lod_stride
	_heading = Vector3(cos(rng_seed * 1.7), 0.0, sin(rng_seed * 1.7)).normalized()
	name = "Mob"
	var sz: Array = cfg.get("size", [1.2, 1.6, 1.1])
	_size = Vector3(float(sz[0]), float(sz[1]), float(sz[2]))
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = _size
	cs.shape = box
	cs.position = Vector3(0, _size.y * 0.5 + 0.05, 0)
	add_child(cs)
	_look = _build_look(mats)
	add_child(_look)
	_place(at)


# ------------------------------------------------------------------ look

## The placeholder (issue #982: simple shapes, the real model is #983): a hunched
## ape with big shoulders, long arms it walks on, short legs, a heavy head with a
## jaw of big pale teeth and two glowing eyes. Facing -Z, its feet at y = 0.
## Eight draws: the fur body (torso, hump, head, brow as one mesh), jaw, teeth,
## eyes, two arms and two legs.
func _build_look(mats: LookMaterials) -> Node3D:
	var root := Node3D.new()
	root.name = "Look"
	var lk: Dictionary = cfg.get("look", {})
	# Issue #983: the tier's model (look.scene), tinted by look.tint, with the look
	# layer on; the placeholder below with it off or without one.
	if mats != null and _build_model(root, lk):
		return root
	var fur := _mat(mats, Color(str(lk.get("fur", "#5a4030"))))
	var skin := _mat(mats, Color(str(lk.get("skin", "#3a2a20"))))
	var teeth := _mat(mats, Color(str(cfg.get("teeth", "#ece4cc"))))
	var eyes: Dictionary = cfg.get("eyes", {})
	var glow := _glow(Color(str(eyes.get("glow", "#ffb030"))), float(eyes.get("energy", 5.0)))
	var w := _size.x
	var h := _size.y
	var l := _size.z
	_torso = Node3D.new()
	_torso.name = "Torso"
	_torso.position = Vector3(0, h * 0.32, 0)
	root.add_child(_torso)
	var body := MeshInstance3D.new()
	body.mesh = _body_mesh(_size)
	body.material_override = fur
	_torso.add_child(body)
	# The head hangs forward under the hump; the jaw juts under it.
	LookMeshKit.mi(_torso, LookMeshKit.box(Vector3(w * 0.36, h * 0.1, l * 0.26)), skin, Vector3(0, h * 0.27, -l * 0.62))
	var tb := PrimBatch.new()
	tb.add_box(Vector3(w * 0.34, h * 0.06, l * 0.05), Transform3D(Basis.IDENTITY, Vector3(0, h * 0.34, -l * 0.74)))
	for sx in [-1.0, 1.0]:
		tb.add_box(Vector3(w * 0.05, h * 0.12, l * 0.05), Transform3D(Basis.IDENTITY, Vector3(sx * w * 0.13, h * 0.32, -l * 0.75)))
	var tm := MeshInstance3D.new()
	tm.name = "Teeth"
	tm.mesh = tb.commit()
	tm.material_override = teeth
	_torso.add_child(tm)
	var eb := PrimBatch.new()
	for sx in [-1.0, 1.0]:
		eb.add_box(Vector3(w * 0.09, h * 0.05, l * 0.04), Transform3D(Basis.IDENTITY, Vector3(sx * w * 0.1, h * 0.45, -l * 0.7)))
	var em := MeshInstance3D.new()
	em.name = "Eyes"
	em.mesh = eb.commit()
	em.material_override = glow
	_torso.add_child(em)
	# Long arms from the shoulders, knuckles on the ground; short legs behind.
	for sx in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(sx * w * 0.5, h * 0.75, -l * 0.28)
		root.add_child(arm)
		LookMeshKit.mi(arm, LookMeshKit.box(Vector3(w * 0.26, h * 0.74, w * 0.26)), fur, Vector3(0, -h * 0.37, 0))
		_arms.append(arm)
		var leg := Node3D.new()
		leg.position = Vector3(sx * w * 0.26, h * 0.34, l * 0.28)
		root.add_child(leg)
		LookMeshKit.mi(leg, LookMeshKit.box(Vector3(w * 0.24, h * 0.34, w * 0.26)), fur, Vector3(0, -h * 0.17, 0))
		_legs.append(leg)
	return root


## Issue #983: the model at look.scene (SandPig._build_model: turned by yaw_deg
## so its face looks down -Z, scaled to the tier's height, centred over its
## feet), every surface's material tinted by look.tint: one material per model
## surface and tint, shared by every mob of that tier. Its eyes glow from the
## model's own emission map. The turn node is the torso the pose leans. False
## (nothing added) without a model.
func _build_model(root: Node3D, lk: Dictionary) -> bool:
	var path := str(lk.get("scene", ""))
	var pose := Node3D.new()
	pose.name = "Pose"
	if not SandPig._build_model(pose, path, float(lk.get("yaw_deg", 0.0)), _size):
		pose.free()
		return false
	root.add_child(pose)
	model = true
	_torso = pose
	var tint := Color(str(lk.get("tint", "#ffffff")))
	for mi: MeshInstance3D in pose.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, _tinted(path, i, mi.mesh.surface_get_material(i), tint))
	# The beast's glowing eye in each socket: look.eyes_at [side, up, forward] in
	# the model's heights (its face looks down -Z), look.eye_r the same.
	var ea: Array = lk.get("eyes_at", [])
	if ea.size() == 3:
		var h := _size.y
		var r := float(lk.get("eye_r", 0.025)) * h
		var eb := PrimBatch.new()
		for sx: float in [-1.0, 1.0]:
			eb.add(LookMeshKit.ball(r, 12, 6), Transform3D(Basis.IDENTITY, Vector3(sx * float(ea[0]) * h, float(ea[1]) * h, -float(ea[2]) * h)))
		var em := MeshInstance3D.new()
		em.name = "Eyes"
		em.mesh = eb.commit()
		var eyes: Dictionary = cfg.get("eyes", {})
		em.material_override = _glow(Color(str(eyes.get("glow", "#ffb030"))), float(eyes.get("energy", 5.0)))
		pose.add_child(em)
	rig = BeastRig.find(pose)
	if rig != null:
		var em2 := pose.get_node_or_null("Eyes") as Node3D
		if em2 != null:
			rig.attach_to_head(em2)       # the eyes turn with the head
	return true


static func _tinted(path: String, surface: int, base: Material, tint: Color) -> Material:
	var key := "model_%s_%d_%s" % [path, surface, tint.to_html()]
	if _mats.has(key):
		return _mats[key]
	var m: Material = base
	if base is BaseMaterial3D:
		m = (base as BaseMaterial3D).duplicate()
		(m as BaseMaterial3D).albedo_color = (base as BaseMaterial3D).albedo_color * tint
	_mats[key] = m
	return m


## The fur body as one mesh (made once a size, shared by every mob that size):
## the torso leaning forward, the hump over the shoulders, the head and its brow.
static func _body_mesh(s: Vector3) -> Mesh:
	var key := "%s" % s
	if _bodies.has(key):
		return _bodies[key]
	var w := s.x
	var h := s.y
	var l := s.z
	var b := PrimBatch.new()
	var lean := Basis(Vector3.RIGHT, 0.35)
	b.add_box(Vector3(w * 0.8, h * 0.42, l * 0.72), Transform3D(lean, Vector3(0, h * 0.2, 0.02 * l)))
	b.add_box(Vector3(w * 1.0, h * 0.3, l * 0.38), Transform3D(lean, Vector3(0, h * 0.4, -l * 0.25)))
	b.add_box(Vector3(w * 0.42, h * 0.26, l * 0.34), Transform3D(Basis.IDENTITY, Vector3(0, h * 0.4, -l * 0.52)))
	b.add_box(Vector3(w * 0.48, h * 0.07, l * 0.12), Transform3D(Basis.IDENTITY, Vector3(0, h * 0.52, -l * 0.66)))
	var m := b.commit()
	_bodies[key] = m
	return m


static func _mat(mats: LookMaterials, c: Color) -> Material:
	if mats != null:
		return mats.flat(c, 0.95)
	var key := c.to_html()
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.95
		_mats[key] = m
	return _mats[key]


## The beast's eye material (PlanetBeast._glow_mat), one per colour for every mob.
static func _glow(c: Color, energy: float) -> Material:
	var key := "glow_%s_%s" % [c.to_html(), energy]
	if not _mats.has(key):
		_mats[key] = PlanetBeast._glow_mat(c, energy)
	return _mats[key]


# ------------------------------------------------------------------ frame

func _physics_process(dt: float) -> void:
	_t += dt
	if dead:
		if rig == null or not rig.ragdoll_step(dt):
			set_physics_process(false)    # down and still: nothing more to do
		return
	tick(dt)


## One step of its brain and body (the frame calls it; tests step it by hand).
func tick(dt: float) -> void:
	if dead:
		return
	_swing_cd = maxf(0.0, _swing_cd - dt)
	_lunge = maxf(0.0, _lunge - dt * 2.5)
	var ppos := _player_pos()
	var d := global_position.distance_to(ppos) if ppos != Vector3.INF else INF
	# Calm and far off: move once every few ticks.
	if not chasing and d > float(cfg.get("lod_m", 120.0)) and lod_stride > 1:
		_lod_dt += dt
		_lod_n += 1
		if (_lod_n + _lod_slot) % lod_stride != 0:
			return
		dt = _lod_dt
	_lod_dt = 0.0
	var leash := float(cfg.get("leash_m", 70.0))
	if chasing:
		if ppos == Vector3.INF or global_position.distance_to(home) > leash or not _in_zone(ppos) \
				or d > float(cfg.get("sight_m", 30.0)) * 2.0:
			chasing = false
			_goal = home
	elif ppos != Vector3.INF and d < float(cfg.get("sight_m", 30.0)) and _in_zone(ppos) \
			and global_position.distance_to(home) < leash * 0.8:
		chasing = true
	_moving = false
	if chasing:
		var reach := float(cfg.get("reach_m", 2.4)) + _size.z * 0.5
		if d <= reach:
			_face(ppos)
			if _swing_cd <= 0.0:
				_swing()
		else:
			_move_toward(ppos, float(cfg.get("run_speed", 5.5)), dt, true)
	else:
		_wander(dt)
	_pose(dt)


func _player_pos() -> Vector3:
	if target == null or not is_instance_valid(target) or bool(target.get("piloting")):
		return Vector3.INF
	if bool(target.get("is_downed")):
		return Vector3.INF
	return target.global_position


## On or near the mountain: within its foot's reach plus near_m of its centre.
func _in_zone(p: Vector3) -> bool:
	var up := ground.up_at(zone_c) if ground != null else Vector3.UP
	var rel := p - zone_c
	rel -= up * rel.dot(up)
	return rel.length() <= zone_r


func _wander(dt: float) -> void:
	if _rest > 0.0:
		_rest -= dt
		return
	if _goal == Vector3.INF or _flat(_goal - global_position).length() < 0.8:
		_rest = _rng.randf_range(1.5, 5.0)
		_goal = _wander_point()
		return
	if not _move_toward(_goal, float(cfg.get("walk_speed", 1.5)), dt, false):
		_goal = Vector3.INF            # a wall in the way: pick another spot
		_rest = _rng.randf_range(0.5, 2.0)


func _wander_point() -> Vector3:
	var r := float(cfg.get("wander_m", 7.0))
	var a := _rng.randf() * TAU
	var up := ground.up_at(home) if ground != null else Vector3.UP
	var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	var fwd := side.cross(up)
	return home + (side * cos(a) + fwd * sin(a)) * _rng.randf_range(r * 0.3, r)


## A step toward `to`, sliding round a wall (45 then 90 degrees each way). False
## when every way is blocked.
func _move_toward(to: Vector3, speed: float, dt: float, may_drop: bool) -> bool:
	var dir := _flat(to - global_position)
	if dir.length() < 0.01:
		return true
	dir = dir.normalized()
	_heading = _flat(_heading.lerp(dir, minf(1.0, dt * 6.0)))
	if _heading.length() < 0.01:
		_heading = dir
	_heading = _heading.normalized()
	var up := ground.up_at(global_position) if ground != null else Vector3.UP
	for turn in [0.0, 0.8, -0.8, 1.57, -1.57]:
		var d2 := _heading.rotated(up, turn) if turn != 0.0 else _heading
		if _step(d2 * speed * dt, may_drop):
			_moving = true
			return true
	return false


## Move by `by` along the ground if it is not into a wall. Returns whether it moved.
func _step(by: Vector3, may_drop: bool) -> bool:
	if ground == null:
		global_position += by
		return true
	var up := ground.up_at(global_position)
	var climb := float(cfg.get("climb_m", 1.1))
	var p := ground.surface_below(global_position + by + up * climb)
	var rise := (p - global_position).dot(up)
	if rise > climb - 0.05:
		return false                    # up a wall
	if not may_drop and rise < -climb:
		return false                    # calm, it keeps to its shelf
	if ground.hit(p + up * (_size.y * 0.55), minf(_size.x, _size.z) * 0.4) != "":
		return false                    # into the rock
	_place(p, false)
	return true


## Stand at `at` (on the ground under it when `snap`), along up, facing its heading.
func _place(at: Vector3, snap := true) -> void:
	var p := at
	if ground != null and snap:
		p = ground.surface_below(at + ground.up_at(at) * 1.5)
	var up := ground.up_at(p) if ground != null else Vector3.UP
	var fwd := _heading - up * _heading.dot(up)
	if fwd.length() < 0.01:
		fwd = up.cross(Vector3.RIGHT)
	global_transform = Transform3D(Basis.looking_at(fwd.normalized(), up), p)


func _face(p: Vector3) -> void:
	var dir := _flat(p - global_position)
	if dir.length() > 0.01:
		_heading = dir.normalized()
		_place(global_position, false)


func _flat(v: Vector3) -> Vector3:
	var up := ground.up_at(global_position) if ground != null else Vector3.UP
	return v - up * v.dot(up)


## A swing: the lunge, and the hit lands now if the player is still in reach.
func _swing() -> void:
	_swing_cd = float(cfg.get("swing_s", 1.3))
	_lunge = 1.0
	if target != null and target.has_method("apply_damage_from"):
		target.apply_damage_from(float(cfg.get("damage", 10)), self)
		swings += 1


## The gait: a bob and the arms and legs swinging while it moves; the lunge
## throws its arms forward and pitches it at you.
func _pose(dt: float) -> void:
	if _look == null:
		return
	if rig != null:
		var ppos := _player_pos()
		if ppos == Vector3.INF or ppos.distance_to(global_position) <= float(cfg.get("anim_m", 90.0)):
			var speed := float(cfg.get("run_speed", 5.5) if chasing else cfg.get("walk_speed", 1.5))
			rig.animate(dt, speed if _moving else 0.0, chasing, _lunge)
		return
	var speed := float(cfg.get("run_speed", 5.5)) if chasing else float(cfg.get("walk_speed", 1.5))
	if _moving:
		_walk += dt * speed * 2.2 / maxf(0.5, _size.y)
	var sw := sin(_walk) * (0.55 if chasing else 0.3) if _moving else 0.0
	_look.position.y = absf(sin(_walk)) * 0.06 * _size.y if _moving else 0.0
	for i in _arms.size():
		var s := sw if i == 0 else -sw
		_arms[i].rotation.x = s - _lunge * 1.4
	for i in _legs.size():
		_legs[i].rotation.x = (-sw if i == 0 else sw) * 0.7
	if _torso != null:
		_torso.rotation.x = -_lunge * 0.35
		if model:
			# One rigid model: the gait is a rolling sway from shoulder to shoulder.
			_torso.rotation.z = sin(_walk) * (0.09 if chasing else 0.05) if _moving else 0.0


# ------------------------------------------------------------------ hurt, dead

func apply_damage_from(amount: float, shooter: Node) -> void:
	_by_player = shooter == null or shooter == target or not (shooter is NpcBody)
	if shooter is Node3D:
		_hit_from = (shooter as Node3D).global_position
	apply_damage(amount)
	if not dead and target != null:
		chasing = true                 # hurt, it comes at you


func apply_damage(amount: float) -> void:
	if dead:
		return
	hp -= int(ceil(amount))
	if hp <= 0:
		_die()


## The fall: the ragdoll, rolled away from the last blow; the placeholder rolls
## onto its side and stays down.
func _die() -> void:
	var vel := _heading * float(cfg.get("run_speed", 5.5) if chasing else cfg.get("walk_speed", 1.5)) if _moving else Vector3.ZERO
	dead = true
	hp = 0
	chasing = false
	if rig != null:
		var push := Vector3.ZERO
		if _hit_from != Vector3.INF:
			push = (global_position - _hit_from).normalized() * 4.0
		rig.ragdoll_start(push, vel, ground)
		killed.emit(self, _by_player)
		return
	set_physics_process(false)
	if _look != null:
		_look.rotation.z = PI * 0.5
		_look.position.y = _size.x * 0.4
		for a in _arms:
			a.rotation.x = -0.6
	killed.emit(self, _by_player)
