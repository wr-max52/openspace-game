extends GutTest
## Issue #1124: the skill tree. Points from levels buy ranks; an upgrade opens once
## the one before it has a rank; Strength and Charisma change the numbers they
## name; with no ranks every number is as before.

const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const BodyScript := preload("res://src/systems/player/character_body.gd")

var content


func before_each() -> void:
	WorldState.reset()
	Progression.hold = false
	content = CoreContent.new()
	content.load_from()


func after_each() -> void:
	WorldState.reset()


func _points(n: int) -> void:
	WorldState.progress["points"] = n


func _ranks(id: String, n: int) -> void:
	_points(Progression.points() + n)
	for i in n:
		assert_true(Progression.buy(id), "bought %s rank %d" % [id, i + 1])


func test_six_lanes_of_three() -> void:
	var lanes := Progression.lanes()
	assert_eq(lanes.size(), 6)
	assert_eq(lanes.map(func(l): return str(l.name)),
		["Strength", "Charisma", "Sneak", "Marksman", "Pilot", "Agility"])
	for l in lanes:
		assert_eq((l.upgrades as Array).size(), 3, str(l.name))
		for up in l.upgrades:
			assert_ne(str(up.get("icon", "")), "", str(up.name) + " has an icon")
			assert_not_null(MenuIcons().svg(str(up.icon), 24, 1.9), str(up.name) + "'s icon draws")


func MenuIcons():
	return preload("res://src/ui/menu_icons.gd")


func test_no_ranks_change_nothing() -> void:
	for stat in ["max_health", "regen_rate", "regen_delay", "blast_taken", "buy_price", "sell_price",
			"bribe", "standing_gain", "trust_gain", "job_pay"]:
		assert_eq(Progression.mult(stat), 1.0, stat)
	assert_eq(WorldState.job_pay(200), 200)


func test_spending_and_the_unlock_order() -> void:
	assert_false(Progression.can_buy("thick_hide"), "no points")
	assert_eq(Progression.why_not("thick_hide"), "No points to spend")
	_points(2)
	assert_false(Progression.is_open("second_wind"), "Second Wind waits on Thick Hide")
	assert_string_contains(Progression.why_not("second_wind"), "Thick Hide 1/3")
	assert_false(Progression.buy("second_wind"))
	assert_eq(Progression.points(), 2, "a refused buy costs nothing")
	assert_true(Progression.buy("thick_hide"))
	assert_eq(Progression.rank("thick_hide"), 1)
	assert_eq(Progression.points(), 1)
	assert_true(Progression.is_open("second_wind"), "one rank opens the next")
	assert_false(Progression.is_open("walk_it_off"))
	assert_true(Progression.buy("second_wind"))
	assert_eq(Progression.points(), 0)
	assert_false(Progression.buy("thick_hide"), "out of points")


func test_three_ranks_then_maxed() -> void:
	_ranks("know_a_guy", 3)
	_points(1)
	assert_eq(Progression.why_not("know_a_guy"), "Maxed")
	assert_false(Progression.buy("know_a_guy"))
	assert_eq(Progression.next_text("know_a_guy"), "")
	assert_eq(Progression.next_text("grease_the_palm"), "-15% on every bribe")


func test_thick_hide_raises_max_health() -> void:
	_ranks("thick_hide", 1)
	assert_almost_eq(Progression.mult("max_health"), 1.1, 0.0001)
	var gear := GearController.new()
	gear.content = content
	gear.labels = CoreContent.read_json("res://content/core/flow/gear.json").labels
	var body = BodyScript.new()
	add_child_autofree(body)
	gear.player = body
	gear._sync_armour()
	assert_eq(int(body.max_health), 110)
	assert_eq(int(body.health.max_hp), 110)
	gear.free()


func test_second_wind_brings_health_back_sooner_and_faster() -> void:
	_ranks("thick_hide", 1)
	_ranks("second_wind", 3)
	var gear := GearController.new()
	gear.content = content
	gear.labels = CoreContent.read_json("res://content/core/flow/gear.json").labels
	var body = BodyScript.new()
	add_child_autofree(body)
	var delay: float = body.regen_delay_s
	var rate: float = body.regen_per_s
	gear.player = body
	gear._sync_armour()
	assert_almost_eq(float(body.regen_delay_s), delay * 0.7, 0.001)
	assert_almost_eq(float(body.regen_per_s), rate * 1.3, 0.001)
	gear._sync_armour()
	assert_almost_eq(float(body.regen_delay_s), delay * 0.7, 0.001, "from the body's own numbers, not stacked")
	gear.free()


func test_walk_it_off_takes_less_from_explosions() -> void:
	var body = BodyScript.new()
	add_child_autofree(body)
	var cfg := { "player_damage": 60.0 }
	Blast.hit(body, Vector3.ZERO, cfg, null, body)
	assert_eq(body.health.hp, 40)
	_ranks("thick_hide", 1)
	_ranks("second_wind", 1)
	_ranks("walk_it_off", 3)
	var b2 = BodyScript.new()
	add_child_autofree(b2)
	Blast.hit(b2, Vector3.ZERO, cfg, null, b2)
	assert_eq(b2.health.hp, 100 - int(60 * 0.55), "45% less")


func test_know_a_guy_buys_cheaper_and_sells_dearer() -> void:
	var item := { "id": "thing", "value": 100, "kind": "junk" }
	var shop := { "sell_rate": 1.0, "buys": ["junk"], "buy_rate": 0.5 }
	assert_eq(Inventory.buy_price(item, shop), 100)
	assert_eq(Inventory.sell_price(item, shop), 50)
	_ranks("know_a_guy", 3)
	assert_eq(Inventory.buy_price(item, shop), 85)
	assert_eq(Inventory.sell_price(item, shop), 58, "50 x 1.15, rounded")
	assert_eq(Inventory.buy_price(item, { "prices": { "thing": 200 } }), 170, "a vendor's own price too")


func test_grease_the_palm_halves_a_bribe() -> void:
	var cfg: Dictionary = content.get_soldier("gate_guard").get("checkpoint", {})
	var cp := Checkpoint.new(cfg)
	var full := cp.bribe_price("search", false)
	_ranks("know_a_guy", 1)
	_ranks("grease_the_palm", 3)
	assert_eq(cp.bribe_price("search", false), int(round(full * 0.5)))


func test_ally_to_all_raises_standing_and_pay() -> void:
	_ranks("know_a_guy", 1)
	_ranks("grease_the_palm", 1)
	_ranks("ally_to_all", 1)
	var before := int(WorldState.standing.get("locals", 0))
	WorldState.change_standing("locals", 10)
	assert_eq(int(WorldState.standing.locals) - before, 11, "+10 at +15%, rounded down")
	WorldState.change_standing("locals", -10)
	assert_eq(int(WorldState.standing.locals) - before, 1, "a loss is a loss")
	assert_eq(WorldState.job_pay(200), 220)
	var rel := Relationship.new()
	assert_eq(rel.add_trust(4), 4, "4 at +15% is still 4")
	_points(2)
	Progression.buy("ally_to_all")
	Progression.buy("ally_to_all")
	var rel2 := Relationship.new()
	assert_eq(rel2.add_trust(4), 6, "4 at +50%")


func test_save_and_load_keep_the_ranks() -> void:
	_ranks("thick_hide", 2)
	_points(3)
	var d := WorldState.to_save()
	WorldState.reset()
	assert_eq(Progression.rank("thick_hide"), 0)
	WorldState.from_save(JSON.parse_string(JSON.stringify(d)))
	assert_eq(Progression.rank("thick_hide"), 2)
	assert_eq(Progression.points(), 3)
	assert_almost_eq(Progression.mult("max_health"), 1.2, 0.0001)


func test_the_player_page_spends_points() -> void:
	var panel = load("res://src/ui/dev_settings_panel.gd").new()
	add_child_autofree(panel)
	var page := VBoxContainer.new()
	panel.add_child(page)
	panel._skills_page(page)
	assert_eq(panel.skill_cards.size(), 18)
	_points(1)
	panel.refresh_skills()
	assert_string_contains(panel.skill_head.text, "1 POINT TO SPEND")
	var hide: Dictionary = panel.skill_cards[0]
	var wind: Dictionary = panel.skill_cards[1]
	assert_false(hide.button.disabled)
	assert_true(wind.button.disabled, "locked")
	assert_string_contains(str(wind.note.text), "Needs Thick Hide")
	assert_true(panel.buy_skill("thick_hide"))
	assert_eq(hide.pips.have, 1)
	assert_string_contains(panel.skill_head.text, "NO POINTS")
	assert_string_contains(str(hide.note.text), "+20%")
	assert_string_contains(str(hide.button.tooltip_text), "3/3  +30% max health")
