extends GutTest
## Issue #1245: a drink at every bar, and the hook each cantina's interaction
## plugs into. Every cantina CantinaIndex lists has its own drinks; buying one
## takes the credits and heals; too poor is refused (or tabbed, at an owner's);
## any interaction names a kind file that exists and passes its check. Each kind
## has its own test file (tests/test_cantina_kind_<kind>.gut.gd).

const HealthT := preload("res://src/systems/combat/health.gd")
const CARD := "res://content/core/npcs/cantina_owner_card.json"
const CANTINAS := ["port_desert", "port_red", "highfold", "sootwell", "pilgrims_rest", "port_tide", "far_isle_resort",
	"scatter_field", "dark_station", "orbital_station"]

var _credits := 0


class FakePlayer extends Node3D:
	var health = HealthT.new(100)


func before_each() -> void:
	_credits = WorldState.credits


func after_each() -> void:
	WorldState.credits = _credits


func _hurt_player() -> FakePlayer:
	var p := FakePlayer.new()
	add_child_autofree(p)
	p.health.apply_damage(50)
	return p


func test_every_cantina_is_listed_from_data() -> void:
	var ids: Array = CantinaIndex.all().map(func(e): return str(e.id))
	for want: String in CANTINAS:
		assert_true(ids.has(want), "%s is in the index" % want)
	for e in CantinaIndex.all():
		for k: String in ["id", "label", "planet", "where", "block"]:
			assert_true(e.has(k), "%s has %s" % [str(e.get("id", "?")), k])
		assert_true(str(e.where) in ["town", "place", "resort", "station"], "%s: a known where" % str(e.id))
		assert_ne(str(e.label), "", "%s has a name" % str(e.id))


func test_every_cantina_has_its_own_drinks() -> void:
	for e in CantinaIndex.all():
		var drinks = (e.block as Dictionary).get("drinks", [])
		assert_true(drinks is Array and (drinks as Array).size() >= 3 and (drinks as Array).size() <= 5,
			"%s: 3 to 5 drinks" % str(e.id))
		for d in drinks:
			for k: String in ["id", "name", "price", "heal", "line"]:
				assert_true((d as Dictionary).has(k), "%s's %s has %s" % [str(e.id), str(d.get("id", "?")), k])
			assert_gt(int(d.get("price", 0)), 0, "a drink costs something")
			assert_gt(int(d.get("heal", 0)), 0, "and heals a little")


func test_the_owner_of_a_town_pours_its_cantina_list() -> void:
	assert_eq(str(CantinaIndex.town_entry("port_desert").get("id", "")), "port_desert", "the home port's own block")
	assert_eq(str(CantinaIndex.town_entry("port_red").get("id", "")), "port_red", "the Courtyard, not a village's")
	assert_eq(str(CantinaIndex.town_entry("ringed_giant").get("id", "")), "orbital_station", "a station town: the station's")
	assert_true(CantinaIndex.town_entry("grit_station").is_empty(), "a moon's plain cantina has no block")
	var fallback := CantinaDrinks.list_for({})
	assert_eq(fallback, JSON.parse_string(FileAccess.get_file_as_string(CARD)).drinks, "no list: the owner card's")


func test_buying_a_drink_takes_the_credits_and_heals() -> void:
	var p := _hurt_player()
	var d: Dictionary = (CantinaIndex.find("port_tide", "port_tide").block.drinks as Array)[0]
	WorldState.credits = 100
	var r := CantinaDrinks.buy(d, p)
	assert_true(bool(r.ok), "bought")
	assert_eq(WorldState.credits, 100 - int(d.price), "the price is taken")
	assert_eq(p.health.hp, 50 + int(d.heal), "a little health back")
	assert_eq(str(r.line), str(d.line), "the server's line")


func test_too_poor_is_refused() -> void:
	var p := _hurt_player()
	var d := { "id": "x", "name": "x", "price": 9, "heal": 5, "line": "" }
	WorldState.credits = 3
	var r := CantinaDrinks.buy(d, p)
	assert_false(bool(r.ok), "refused")
	assert_eq(str(r.why), "poor")
	assert_eq(WorldState.credits, 3, "nothing taken")
	assert_eq(p.health.hp, 50, "no health")


func test_an_owner_pours_from_the_list_and_tabs_the_poor() -> void:
	var card: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CARD))
	card["drinks"] = CantinaIndex.find("port_tide", "port_tide").block.drinks
	var brain := NpcBrain.new(null, card)
	brain.log_transcripts = false
	var turn := brain.canned_reply("a fog gin, please", "drink")
	assert_eq(str((turn.actions as Array)[0].get("id", "")), "fog_gin", "the drink they named, from this bar's list")
	WorldState.credits = 0
	var poured := []
	brain.drink_poured.connect(func(x): poured.append(x))
	brain._pour({ "id": "fog_gin", "name": "fog gin", "price": 7 })
	assert_eq(WorldState.credits, 0, "nothing taken")
	assert_eq(brain.rel.tab, 7, "on the tab, as before")
	assert_false(bool(poured[0].paid))


func test_every_interaction_names_a_kind_that_exists_and_checks() -> void:
	for e in CantinaIndex.all():
		assert_eq(CantinaInteractions.check(e), "", "%s's interaction" % str(e.id))
	var bad := { "id": "t", "block": { "interaction": { "kind": "no_such_kind", "at": { "marker": "bar_front" }, "lines": { "offer": "?" } } } }
	assert_ne(CantinaInteractions.check(bad), "", "a kind with no file is caught")
	assert_eq(CantinaKind.check_common({ "kind": "x", "at": { "role": "bouncer" }, "lines": { "offer": "Hi." }, "price": 5 }), "")
	assert_ne(CantinaKind.check_common({ "kind": "x", "at": {}, "lines": { "offer": "Hi." } }), "", "no spot")
	assert_ne(CantinaKind.check_common({ "kind": "x", "at": { "marker": "a" }, "lines": {} }), "", "no offer line")
	assert_eq(CantinaKind.check_common({ "kind": "x", "at": { "marker": "a" }, "self_start": true }), "", "a grudge needs no offer")
	assert_ne(CantinaKind.check_common({ "kind": "x", "at": { "marker": "a" }, "soldier": "nobody_at_all", "lines": { "offer": "Hi." } }), "",
		"a soldier profile that exists")
