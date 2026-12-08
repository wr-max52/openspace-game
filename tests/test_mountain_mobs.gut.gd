extends GutTest
## Issue #982: the home world's sand dogs on their mountain. Three tiers from data,
## standing on the rock; they come at a player in sight and hurt them; each kill
## pays its tier's credits and XP; a killed one stays dead while you stay near and
## is back once you have been far off; a planet with no `mobs` block has none.

const TownDemo := preload("res://scenes/town_demo.gd")
const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const DT := 1.0 / 30.0


func before_each() -> void:
	WorldState.reset()


func after_each() -> void:
	WorldState.reset()


func _town() -> Node:
	var t = TownDemo.new()
	t.use_look = false
	t.npc_brains = false
	add_child_autofree(t)
	for i in 900:
		if t.mountain_mobs != null:
			break
		await wait_physics_frames(1)
	if t.mountain_mobs != null and t.pilot.ground.columns.filter(func(c): return str(c.get("id", "")).ends_with("_top")).is_empty():
		# Greybox (use_look off) has no landforms in the ground: put the rocks in, as the look layer does.
		t.pilot.ground.add_landforms(DesertLandforms.load_for(t.planet), t.desert_site().floor)
		for c in t.pilot.ground.columns:
			if c.has("top_job"):
				(c.top_job as RockMountain.TopJob).done(true)     # no worker left running at exit
	return t


## A ground point `off` m out from the mountain's foot (along the map's x).
func _at_off(mm: MountainMobs, off: float) -> Vector3:
	var sp := mm.ground.sphere()
	var m: Vector2 = mm.mountain.map
	return sp.surface_at(m.x + mm.foot + off, m.y)


## The mobs built now for the player at the mountain's foot, by hand.
func _built(mm: MountainMobs) -> Array[Mob]:
	mm.update(_at_off(mm, 20.0))
	mm.finish_build()
	for m in mm.mobs:
		m.set_physics_process(false)
	return mm.mobs


func _by_tier(mobs: Array[Mob]) -> Dictionary:
	var out := {}
	for m in mobs:
		if not out.has(m.tier):
			out[m.tier] = []
		out[m.tier].append(m)
	return out


func test_the_home_world_builds_its_mobs_on_the_named_mountain() -> void:
	var t = await _town()
	var mm: MountainMobs = t.mountain_mobs
	assert_not_null(mm, "the home world has its mobs")
	if mm == null:
		return
	mm.set_physics_process(false)
	assert_eq(mm.mobs.size(), 0, "nothing is built while the player is at the port")
	var mobs := _built(mm)
	var want: Dictionary = MountainMobs.config(t.planet).tiers
	var tiers := _by_tier(mobs)
	for tid in want:
		assert_eq((tiers.get(tid, []) as Array).size(), int(want[tid].count), "%s: the count in the data" % tid)
	var inv := mm.frame.affine_inverse()
	var on_rock := 0
	for m in mobs:
		var lp := inv * m.global_position
		assert_lt(Vector2(lp.x, lp.z).length(), mm.foot + 15.0, "%s stands on or at the foot of the mountain" % m.tier)
		if lp.y > 2.0:
			on_rock += 1
	assert_gte(on_rock, mobs.size() - 1, "all but the cave mouth's stand up on the rock's shelves")
	var easy: Mob = tiers.mob_easy[0]
	var hard: Mob = tiers.mob_hard[0]
	assert_gt(float(hard.cfg.size[1]), float(easy.cfg.size[1]), "hard ones are bigger")
	assert_gt(Color(str(hard.cfg.look.fur)).get_luminance(), Color(str(easy.cfg.look.fur)).get_luminance(), "and lighter")


func test_a_player_in_sight_is_attacked_and_hurt() -> void:
	var t = await _town()
	var mm: MountainMobs = t.mountain_mobs
	if mm == null:
		return
	mm.set_physics_process(false)
	var m: Mob = _by_tier(_built(mm)).mob_medium[0]
	var p: CharacterBody3D = t._player
	p.set_physics_process(false)
	p.invulnerable_left = 0.0
	var hp0: int = p.health.hp
	var fwd := -m.global_transform.basis.z
	p.global_position = m.global_position + fwd * 6.0
	for i in 150:
		m.tick(DT)
	assert_true(m.chasing, "it came at the player")
	assert_gt(m.swings, 0, "it swung")
	assert_lt(p.health.hp, hp0, "the player lost health")


func test_each_kill_pays_its_tiers_credits_and_xp() -> void:
	var t = await _town()
	var mm: MountainMobs = t.mountain_mobs
	if mm == null:
		return
	mm.set_physics_process(false)
	var tiers := _by_tier(_built(mm))
	var c0: int = WorldState.credits
	var xp0 := Progression.xp()
	var want := 0
	for tid in ["mob_easy", "mob_medium", "mob_hard"]:
		var m: Mob = tiers[tid][0]
		want += int(m.cfg.credits)
		m.apply_damage_from(99999.0, t._player)
		assert_true(m.dead, "%s died" % tid)
	assert_eq(WorldState.credits - c0, want, "each kill paid its tier's credits (25 + 60 + 150)")
	assert_eq(want, 235, "the placeholder pay")
	assert_eq(Progression.xp() - xp0, Progression.worth("mob_easy") + Progression.worth("mob_medium") + Progression.worth("mob_hard"),
		"and its XP")
	assert_eq(mm.kills, 3)


func test_a_kill_stays_dead_nearby_and_comes_back_after_you_leave() -> void:
	var t = await _town()
	var mm: MountainMobs = t.mountain_mobs
	if mm == null:
		return
	mm.set_physics_process(false)
	var mobs := _built(mm)
	var full := mobs.size()
	mobs[0].apply_damage_from(99999.0, t._player)
	# A minute 300 m out: still built, and the dead one is still dead.
	for i in 120:
		mm.update(_at_off(mm, 300.0))
	assert_true(mm.built, "300 m out the mountain is still built")
	assert_eq(mm.dead_spots.size(), 1, "the kill is remembered")
	# Out to 450 m (freed, not far enough to clear) and back: one short.
	mm.update(_at_off(mm, 450.0))
	assert_false(mm.built, "freed past spawn_m")
	assert_eq(mm.mobs.size(), 0)
	await wait_physics_frames(2)
	assert_eq(_built(mm).size(), full - 1, "back at the foot: the dead one is not back")
	# Past respawn_clear_m and back: full again.
	mm.update(_at_off(mm, 620.0))
	assert_eq(mm.dead_spots.size(), 0, "far enough off: the mountain fills up")
	await wait_physics_frames(2)
	assert_eq(_built(mm).size(), full, "back at the foot: every mob is there")


func test_a_planet_with_no_mobs_block_builds_none() -> void:
	var manifest: Dictionary = CoreContent.read_json("res://content/core/manifest.json")
	for id in manifest.planets:
		var pl = CoreContent.read_json("res://content/core/planets/%s.json" % id)
		if id == "port_desert":
			assert_true(MountainMobs.lives_on(pl), "the home world has mobs")
		else:
			assert_false(MountainMobs.lives_on(pl), "%s has none" % id)
	assert_true(MountainMobs.config({}).is_empty())
