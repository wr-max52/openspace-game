class_name MountainMobs
extends Node3D
## Issue #982: a planet's mobs on one of its mountains (the home world's sand
## dogs). The planet's `mobs` block names the mountain (an index into
## DesertLandforms.mountain_spots), the label the player sees, the locals' lines
## and how many of each tier stand there; content/core/mobs/mobs.json holds what
## every planet's mobs share and content/core/mobs/<tier>.json each tier's fight,
## size, colours and pay. The block's `tiers` can override any key of a tier.
##
## Spots are on the mountain's shelves (each tier between its `shelf` fractions
## of the height), the easy tier's first at a cave mouth, each round its own
## spot. Nothing is built until the player is within spawn_m of the mountain's
## foot, one mob a tick, and they are freed past spawn_m + free_extra_m. A killed
## mob stays dead until the player has been respawn_clear_m off the foot; come
## back after that and the mountain is full again. Each kill pays its tier's
## credits (WorldState.credits, with a toast) and XP (Progression.kill(tier)).

signal mob_killed(mob: Mob, by_player: bool)

const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const SHARED_PATH := "res://content/core/mobs/mobs.json"
const TIER_DIR := "res://content/core/mobs/"
const CHECK_S := 0.5

var demo
var ground: WorldGround
var player: Node3D
var block: Dictionary = {}           ## the planet's `mobs` block
var shared: Dictionary = {}          ## mobs.json
var label := "mob"
var mountain: Dictionary = {}        ## DesertLandforms.mountain_spots' entry
var frame := Transform3D.IDENTITY    ## the mountain's plan frame (RockMountain.columns' xf)
var centre := Vector3.ZERO           ## its centre on the sand
var foot := 0.0                      ## how far its foot reaches from the centre
var spots: Array = []                ## { tier, cfg, at } once planned
var dead_spots := {}                 ## spot index -> true: killed, not back yet
var mobs: Array[Mob] = []            ## built now
var built := false
var kills := 0
var credits_paid := 0
var mats: LookMaterials
var _queue: Array = []               ## spot indices still to build
var _check := 0.0
var _mob_spot := {}                  ## Mob -> its spot index


## The planet's `mobs` block, or {} without one.
static func config(planet: Dictionary) -> Dictionary:
	var b = planet.get("mobs", {})
	return b if b is Dictionary else {}


static func lives_on(planet: Dictionary) -> bool:
	return not config(planet).is_empty()


## One tier's numbers: mobs.json under the tier file under the planet's own keys
## for it (its `count` too). {} when the tier file is missing.
static func tier_cfg(tier_id: String, planet_block: Dictionary, shared_cfg: Dictionary) -> Dictionary:
	var own = CoreContent.read_json(TIER_DIR + tier_id + ".json")
	if not (own is Dictionary) or (own as Dictionary).is_empty():
		return {}
	var c: Dictionary = shared_cfg.duplicate(true)
	c.merge(own, true)
	var over = planet_block.get("tiers", {}).get(tier_id, {})
	if over is Dictionary:
		for k in over:
			if k == "look" and c.get("look") is Dictionary:
				var lk: Dictionary = (c.look as Dictionary).duplicate()
				lk.merge(over.look, true)
				c.look = lk
			else:
				c[k] = over[k]
	c["id"] = tier_id
	return c


func setup(town_demo, world_ground: WorldGround, planet: Dictionary, look_mats: LookMaterials = null) -> void:
	demo = town_demo
	ground = world_ground
	player = demo.get("_player") if demo != null else null
	mats = look_mats
	name = "MountainMobs"
	block = config(planet)
	shared = CoreContent.read_json(SHARED_PATH)
	label = str(block.get("label", "mob"))
	var sp := ground.sphere() if ground != null else null
	if sp == null:
		return
	var all := DesertLandforms.mountain_spots(DesertLandforms.load_for(planet), sp)
	var i := int(block.get("mountain", 0))
	if i < 0 or i >= all.size():
		push_warning("MountainMobs: the planet has no mountain %d" % i)
		return
	mountain = all[i]
	var plan: Dictionary = mountain.plan
	var pl := RockMountain.placement(sp, mountain.map, plan)
	var g: Transform3D = pl.frame
	frame = Transform3D(g.basis * Basis(Vector3.UP, float(pl.yaw)), g.origin - g.basis.y * float(pl.sink))
	centre = g.origin
	var tiers: Array = plan.tiers
	foot = float(Array((tiers[0] as Dictionary).table).max()) if not tiers.is_empty() else float(plan.radius)


## Metres off the mountain's foot of a world point (along the sand), INF without one.
func off_foot(p: Vector3) -> float:
	if mountain.is_empty() or p == Vector3.INF:
		return INF
	var up := frame.basis.y.normalized()
	var rel := p - centre
	rel -= up * rel.dot(up)
	return maxf(0.0, rel.length() - foot)


func _player_pos() -> Vector3:
	if player == null or not is_instance_valid(player):
		return Vector3.INF
	if bool(player.get("piloting")):
		var v = player.get("vehicle")
		if v is SpeederNode:
			return (v as SpeederNode).model.global_position
		if v is Node3D:
			return (v as Node3D).global_position
		return Vector3.INF
	return player.global_position


func _physics_process(dt: float) -> void:
	if mountain.is_empty():
		return
	if not _queue.is_empty():
		_build_one()
	_check -= dt
	if _check > 0.0:
		return
	_check = CHECK_S
	update(_player_pos())


## Build, free or refill for the player at `ppos` (the frame calls it twice a
## second; tests call it by hand).
func update(ppos: Vector3) -> void:
	var off := off_foot(ppos)
	if off == INF:
		return
	if off > float(shared.get("respawn_clear_m", 500.0)) and not dead_spots.is_empty():
		dead_spots.clear()               # far enough away: the mountain fills up again
	if not built and off < float(shared.get("spawn_m", 350.0)):
		build_all()
	elif built and off > float(shared.get("spawn_m", 350.0)) + float(shared.get("free_extra_m", 60.0)):
		free_all()


## Queue every live spot's mob (one is made a tick).
func build_all() -> void:
	if spots.is_empty():
		_plan_spots()
	built = true
	_queue.clear()
	for i in spots.size():
		if not dead_spots.has(i):
			_queue.append(i)


## Build every queued mob now (tests; a handoff that must not wait).
func finish_build() -> void:
	while not _queue.is_empty():
		_build_one()


func free_all() -> void:
	built = false
	_queue.clear()
	for m in mobs:
		if is_instance_valid(m):
			m.queue_free()
	mobs.clear()
	_mob_spot.clear()


func _build_one() -> void:
	var i: int = _queue.pop_front()
	var s: Dictionary = spots[i]
	var m := Mob.new()
	add_child(m)
	m.setup(s.cfg, ground, s.at, centre, foot + float(shared.get("near_m", 40.0)), 7000 + i, mats)
	m.target = player
	m.killed.connect(_on_killed.bind(i))
	mobs.append(m)
	_mob_spot[m] = i


func _on_killed(m: Mob, by_player: bool, i: int) -> void:
	dead_spots[i] = true
	kills += 1
	WorldState.bump("mobs_killed")
	mob_killed.emit(m, by_player)
	if not by_player:
		return
	var pay := int(m.cfg.get("credits", 0))
	WorldState.credits += pay
	credits_paid += pay
	Progression.kill(m.tier)               # issue #1123: mob_easy / _medium / _hard in xp.json
	var hud = demo.get("gear").hud if demo != null and demo.get("gear") != null else null
	if hud != null:
		hud.toast(str(shared.get("toast", "%s down. +%d credits")) % [label.capitalize(), pay], 4.0)


# ------------------------------------------------------------------ spots

## Every tier's spots on the rock: on the shelves its `shelf` fractions of the
## height cover, where the shelf is wide enough to stand on, each at least
## `spacing_m` from the others; the easy tier's first by a cave mouth. Checked on
## the ground itself (the rock's tops), so a spot is never inside a block.
func _plan_spots() -> void:
	spots.clear()
	var plan: Dictionary = mountain.plan
	RockMountain.top_job(plan).done(true)      # made on a worker thread at setup; long done by now
	var tiers: Array = plan.tiers
	var height := float(plan.height)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(mountain.get("id", "")))
	var taken: Array = []
	var spacing := float(shared.get("spacing_m", 10.0))
	var rock := _has_rock()       # without the look layer the mountain is not in the ground: they stand on the sand under their shelves
	var tier_ids: Array = block.get("tiers", {}).keys()
	for tid in tier_ids:
		var c := tier_cfg(str(tid), block, shared)
		if c.is_empty():
			push_warning("MountainMobs: no tier file for %s" % tid)
			continue
		var n := int(c.get("count", 0))
		var sh: Array = c.get("shelf", [0.0, 1.0])
		var ks: Array = []
		for k in tiers.size():
			var f := float(tiers[k].top) / maxf(1.0, height)
			if f >= float(sh[0]) - 0.001 and f <= float(sh[1]) + 0.001:
				ks.append(k)
		if ks.is_empty():
			ks.append(clampi(int(round(float(sh[0]) * float(tiers.size() - 1))), 0, tiers.size() - 1))
		var placed := 0
		if bool(c.get("cave_mouth", false)) and not (plan.caves as Array).is_empty() and n > 0:
			var a := float(plan.caves[0])
			var at := _on_rock(Vector3(cos(a) * (RockMountain._lobed(tiers[0], a) + 5.0), 3.0, sin(a) * (RockMountain._lobed(tiers[0], a) + 5.0)), 0.0, false)
			if at != Vector3.INF:
				spots.append({ "tier": str(tid), "cfg": c, "at": at })
				taken.append(at)
				placed += 1
		var tries := 0
		while placed < n and tries < 400:
			tries += 1
			var k: int = ks[(placed + tries) % ks.size()]
			var t: Dictionary = tiers[k]
			var a := rng.randf() * TAU
			var top := float(t.top)
			var outer := RockMountain.wall(t, a, top)
			var inner := RockMountain.wall(tiers[k + 1], a, top) if k + 1 < tiers.size() else 0.0
			if outer - inner < 5.0:
				continue                         # the cliff side: no shelf to stand on
			var r := lerpf(inner + 1.5, outer - 1.5, rng.randf_range(0.3, 0.7))
			var cc: Vector2 = t.centre
			var at := _on_rock(Vector3(cc.x + cos(a) * r, top + 2.0, cc.y + sin(a) * r), top, rock)
			if at == Vector3.INF:
				continue
			var near := false
			for q in taken:
				if (q as Vector3).distance_to(at) < spacing:
					near = true
					break
			if near:
				continue
			spots.append({ "tier": str(tid), "cfg": c, "at": at })
			taken.append(at)
			placed += 1


## Whether the mountain's rock is part of the ground (WorldGround's `<id>_top`
## column: the landforms join it with the look layer).
func _has_rock() -> bool:
	var id := "%s_top" % str(mountain.get("id", ""))
	for c in ground.columns:
		if str(c.get("id", "")) == id:
			return true
	return false


## The ground under a point of the mountain's plan frame, or INF when it is not
## where it should be (`on_top`: within 1.5 m of the shelf's height) or the spot
## is inside rock.
func _on_rock(local: Vector3, top: float, on_top: bool) -> Vector3:
	var probe := frame * local
	var p := ground.surface_below(probe)
	var up := frame.basis.y.normalized()
	if on_top and absf((frame.affine_inverse() * p).y - top) > 1.5:
		return Vector3.INF
	if ground.hit(p + up * 1.2, 0.6) != "":
		return Vector3.INF
	return p
