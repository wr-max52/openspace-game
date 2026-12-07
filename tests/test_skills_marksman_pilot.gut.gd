extends GutTest
## Issue #1126: Marksman and Pilot. The player's guns, ship and speeder take the
## skills; NPC guns, AI pilots and the ship's own data never do.

const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const Weapon := preload("res://src/systems/combat/weapon.gd")
const FlightModel := preload("res://src/systems/flight/flight_model.gd")
const ShipDefense := preload("res://src/systems/flight/ship_defense.gd")
const Dogfight := preload("res://src/systems/flight/dogfight.gd")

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
	for up in Progression.lane_of(id).upgrades:
		if str(up.id) == id:
			break
		if Progression.rank(str(up.id)) == 0:
			WorldState.progress["points"] = Progression.points() + 1
			Progression.buy(str(up.id))
	WorldState.progress["points"] = Progression.points() + n
	for i in n:
		assert_true(Progression.buy(id), "bought %s %d" % [id, i + 1])


func _gun(id: String) -> Dictionary:
	return CoreContent.read_json("res://content/core/weapons/%s.json" % id)


func test_no_ranks_change_nothing() -> void:
	var rifle := _gun("rifle_blaster")
	assert_eq(PlayerWeapons.shot_spread_deg(rifle, false), float(rifle.spread_deg))
	assert_eq(PlayerWeapons.bolt_damage(_gun("pistol_blaster"), 10.0), 12.0)
	var w := Weapon.new(rifle)
	w.reload_stat = "reload_time"
	assert_eq(w.reload_s(), float(rifle.reload_time))


func test_steady_hand_narrows_the_spread_and_kick() -> void:
	_ranks("steady_hand", 3)
	var rifle := _gun("rifle_blaster")
	assert_almost_eq(PlayerWeapons.shot_spread_deg(rifle, false), float(rifle.spread_deg) * 0.55, 0.0001)
	assert_almost_eq(PlayerWeapons.shot_spread_deg(rifle, true), float(rifle.spread_deg) * 0.35 * 0.55, 0.0001)
	assert_almost_eq(PlayerWeapons.kick_size(rifle, 2.0, false), float(rifle.get("recoil", 2.0)) * 0.55, 0.0001)


func test_fast_hands_reloads_the_players_guns_only() -> void:
	_ranks("fast_hands", 3)
	var rifle := _gun("rifle_blaster")
	var mine := Weapon.new(rifle)
	mine.reload_stat = "reload_time"
	var theirs := Weapon.new(rifle)
	assert_almost_eq(mine.reload_s(), float(rifle.reload_time) * 0.55, 0.0001)
	assert_eq(theirs.reload_s(), float(rifle.reload_time), "an NPC's gun reloads as its data says")
	mine.ammo = 0
	mine.start_reloading()
	assert_almost_eq(mine.reload_progress(), 0.0, 0.0001)


func test_friend_of_none_hits_harder() -> void:
	_ranks("friend_of_none", 3)
	assert_almost_eq(PlayerWeapons.bolt_damage(_gun("pistol_blaster"), 10.0), 12.0 * 1.15, 0.0001)


func test_machine_spirit_toughens_your_ship_only() -> void:
	_ranks("machine_spirit", 2)
	var cfg: Dictionary = content.get_ship("interceptor")
	var hull := int(cfg.hull)
	var shield := float(cfg.shield.max)
	var mine = ShipDefense.for_player(cfg)
	assert_eq(mine.hull_max(), int(round(hull * 1.2)))
	assert_eq(mine.hull_hp(), mine.hull_max(), "full")
	assert_almost_eq(float(mine.shield_max), shield * 1.2, 0.001)
	var theirs = ShipDefense.new(cfg)
	assert_eq(theirs.hull_max(), hull, "the ship's own data")
	assert_eq(int(content.get_ship("interceptor").hull), hull, "the lot reads it unchanged")


func test_redline_and_punch_it_fly_with_you() -> void:
	_ranks("redline", 3)
	var fc: Dictionary = content.get_ship("interceptor").get("flight", {})
	var mine := FlightModel.new(fc)
	mine.skilled = true
	var theirs := FlightModel.new(fc)
	assert_almost_eq(mine.max_speed(), theirs.max_speed() * 1.15, 0.001)
	assert_almost_eq(mine.boost_speed(), theirs.boost_speed() * 1.15, 0.001)
	assert_almost_eq(mine.boost_recharge(), theirs.boost_recharge() * 1.1, 0.001, "Punch It 1/3 to reach Redline")
	var hm := HoverModel.new({ "max_speed": 36.0 }, null)
	assert_eq(hm._sk("top_speed"), 1.0, "a speeder nobody rides as you")
	hm.skilled = true
	assert_almost_eq(hm._sk("top_speed"), 1.15, 0.0001, "your speeder's top speed 115%")


func test_an_ai_pilots_ship_is_unchanged() -> void:
	_ranks("machine_spirit", 3)
	_ranks("redline", 3)
	var df = Dogfight.new(content, "orbital_skirmish", 1)
	df.start()
	var you := int(df.player_id)
	var foe := -1
	for s in df.ships:
		if not s.is_player:
			foe = int(s.id)
			break
	assert_gt(you, -1)
	assert_gt(foe, -1)
	var me: Dictionary = df.get_ship(you)
	var them: Dictionary = df.get_ship(foe)
	assert_true(me.flight.skilled)
	assert_false(them.flight.skilled, "an AI pilot flies as the data says")
	var foe_cfg: Dictionary = them.cfg
	assert_eq(them.defense.hull_max(), int(foe_cfg.get("hull", 100)))
	assert_gt(me.defense.hull_max(), int(me.cfg.get("hull", 100)))


func test_friend_of_none_and_ally_to_all_are_a_pair() -> void:
	assert_eq(str(Progression.upgrade("friend_of_none").get("pair", "")), "ally_to_all")
	assert_eq(str(Progression.upgrade("ally_to_all").get("pair", "")), "friend_of_none")
	var panel = load("res://src/ui/dev_settings_panel.gd").new()
	add_child_autofree(panel)
	assert_string_contains(panel.skill_tip("friend_of_none"), "The other side of Ally to All")
	assert_string_contains(panel.skill_tip("ally_to_all"), "The other side of Friend of None")
