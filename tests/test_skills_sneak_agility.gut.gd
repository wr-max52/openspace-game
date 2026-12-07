extends GutTest
## Issue #1125: Sneak and Agility. Only the player's numbers change: guards hear
## and see them less, unaware targets take more, and they sprint, fly and block
## longer. NPCs perceive each other as before.

const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const BodyScript := preload("res://src/systems/player/character_body.gd")
const Jetpack := preload("res://src/systems/player/jetpack.gd")
const EnergyBlade := preload("res://src/systems/combat/energy_blade.gd")

var content


func before_each() -> void:
	WorldState.reset()
	Progression.hold = false
	content = CoreContent.new()
	content.load_from()


func after_each() -> void:
	WorldState.reset()


## Buy `n` ranks of `id`, opening its lane up to it first.
func _ranks(id: String, n: int) -> void:
	var lane: Dictionary = Progression.lane_of(id)
	for up in lane.upgrades:
		if str(up.id) == id:
			break
		if Progression.rank(str(up.id)) == 0:
			WorldState.progress["points"] = Progression.points() + 1
			Progression.buy(str(up.id))
	WorldState.progress["points"] = Progression.points() + n
	for i in n:
		assert_true(Progression.buy(id), "bought %s %d" % [id, i + 1])


func _guard(target: Node3D) -> NpcBody:
	var n := NpcBody.new()
	n.setup(content.get_soldier("gate_guard"), Vector3.ZERO, 0.0, null)
	n.target = target
	add_child_autofree(n)
	return n


func _you() -> Node3D:
	var b = BodyScript.new()
	add_child_autofree(b)
	return b


func _perception() -> Perception:
	return Perception.new(content.get_soldier("gate_guard").get("perception", {}))


func test_part_of_the_wall_hides_a_crouched_player() -> void:
	var p := _perception()
	var at := Vector3(0, 0, -p.sight_range * 0.4)          # straight ahead, 40% of the range
	assert_true(p.cone_check(Vector3.ZERO, Vector3.FORWARD, at, true), "seen crouched at 0/3")
	_ranks("part_of_the_wall", 3)
	p.crouch_share = Progression.mult("crouch_sight")
	assert_almost_eq(p.crouch_sight_mult * p.crouch_share, 0.3, 0.001, "60% down to 30%")
	assert_false(p.cone_check(Vector3.ZERO, Vector3.FORWARD, at, true), "not seen at 3/3")
	assert_true(p.cone_check(Vector3.ZERO, Vector3.FORWARD, Vector3(0, 0, -p.close_range * 0.9), true),
		"still felt up close")


func test_quiet_boots_go_unheard_behind_a_guard() -> void:
	var p := _perception()
	var s := { "self_pos": Vector3.ZERO, "forward": Vector3.FORWARD, "target_pos": Vector3(0, 0, 3),
		"crouched": false, "armed": false, "los_clear": false, "target_speed": 4.0, "noises": [] }
	p.update(0.016, s)
	assert_true(p.heard, "walking upright 3 m behind: heard at 0/3")
	_ranks("quiet_boots", 3)
	var q := _perception()
	q.step_share = Progression.mult("footstep_range")
	q.update(0.016, s)
	assert_false(q.heard, "heard only inside 2 m at 3/3")


func test_the_shares_are_the_players_only() -> void:
	_ranks("quiet_boots", 3)
	_ranks("part_of_the_wall", 3)
	var you := _you()
	var g := _guard(you)
	assert_true(g.target_is_player())
	g._sense(0.016)
	assert_almost_eq(g.perception.step_share, Progression.mult("footstep_range"), 0.0001)
	assert_almost_eq(g.perception.crouch_share, Progression.mult("crouch_sight"), 0.0001)
	var other := _guard(you)
	var g2 := _guard(other)
	assert_false(g2.target_is_player(), "another NPC")
	g2._sense(0.016)
	assert_eq(g2.perception.step_share, 1.0, "NPCs hear each other as before")
	assert_eq(g2.perception.crouch_share, 1.0)


func test_never_saw_it_coming_hits_the_unaware_harder() -> void:
	var you := _you()
	var g := _guard(you)
	var hp := int(g.health.hp)
	g.apply_damage_from(10.0, you)
	assert_eq(int(g.health.hp), hp - 10, "0/3: as before")
	_ranks("never_saw_it_coming", 3)
	var g2 := _guard(you)
	g2.apply_damage_from(10.0, you)
	assert_eq(int(g2.health.hp), hp - 30, "3x on a guard who has not noticed you")
	g2.perception.awareness = 1.0
	g2.perception.noticed = true
	g2.apply_damage_from(10.0, you)
	assert_eq(int(g2.health.hp), hp - 40, "normal once he has")
	var g3 := _guard(you)
	g3.apply_damage_from(10.0, _you())
	assert_eq(int(g3.health.hp), hp - 10, "someone else's shot is theirs")


func test_cut_and_run_sprints_faster() -> void:
	var body = _you()
	var base: float = body.controller.sprint_speed
	_ranks("cut_and_run", 3)
	var gear := GearController.new()
	gear.content = content
	gear.labels = CoreContent.read_json("res://content/core/flow/gear.json").labels
	gear.player = body
	gear._sync_armour()
	assert_almost_eq(float(body.controller.sprint_speed), base * 1.15, 0.001)
	gear._sync_armour()
	assert_almost_eq(float(body.controller.sprint_speed), base * 1.15, 0.001, "not stacked")
	gear.free()


func test_hang_time_gives_more_fuel() -> void:
	var cfg: Dictionary = content.get_item("jetpack").get("jetpack", {})
	var base := float(cfg.get("fuel", 1.8))
	assert_almost_eq(Jetpack.new(cfg).fuel_max(), base, 0.0001)
	_ranks("hang_time", 3)
	assert_almost_eq(Jetpack.new(cfg).fuel_max(), base * 1.45, 0.0001)


func test_never_tired_blocks_cost_less() -> void:
	_ranks("never_tired", 3)
	var mine := EnergyBlade.new({ "block_cost_stamina": 10.0 })
	mine.block_stat = "block_stamina"
	var theirs := EnergyBlade.new({ "block_cost_stamina": 10.0 })
	assert_almost_eq(mine._block_share(), 0.55, 0.0001)
	assert_eq(theirs._block_share(), 1.0, "a duelist's blade is unchanged")
