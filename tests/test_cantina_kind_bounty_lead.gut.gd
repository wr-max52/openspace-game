extends GutTest
## Issue #1245: the Lamp Tower's bounty lead. Its data checks; paying takes the
## credits and leaves a bounty contract out that is a runner at one of this
## planet's real outposts, with the map's waypoint on it; with a contract already
## out the informant takes nothing.

const Kind := preload("res://src/systems/world/cantina_kinds/bounty_lead.gd")


class FakeDirector:
	extends RefCounted
	var said: Array = []
	func say(who: String, text: String, _secs := 4.0) -> void:
		said.append(text)
	func pay(price: int) -> bool:
		if WorldState.credits < price:
			return false
		WorldState.credits -= price
		return true
	func regular():
		return null
	func regular_name() -> String:
		return "Informant"
	func busy() -> bool:
		return false


var _was_planet := ""


func before_each() -> void:
	WorldState.reset()
	WorldState.mode = WorldState.FREEPLAY
	WorldState.story = { "chapter": "free", "told": true }
	WorldState.counters["bounties_paid"] = 1
	_was_planet = GameFlow.planet_id
	GameFlow.planet_id = "port_tide"


func after_each() -> void:
	GameFlow.planet_id = _was_planet
	WorldState.reset()


func _kind() -> Array:
	var data := _tide_interaction()
	var k = Kind.new()
	var d := FakeDirector.new()
	k.director = d                 # setup() reads director.demo; the fake has none
	k.data = data
	k.cantina = { "id": "port_tide", "label": "The Lamp Tower", "block": { "interaction": data } }
	return [k, d]


func _tide_interaction() -> Dictionary:
	var f = JSON.parse_string(FileAccess.get_file_as_string("res://content/core/planets/port_tide.json"))
	return f.cantina_build.interaction


func test_the_lamp_towers_data_checks() -> void:
	var data := _tide_interaction()
	assert_eq(str(data.kind), "bounty_lead")
	assert_eq(Kind.check(data, {}), "", "the Lamp Tower's lead checks")
	assert_ne(Kind.check({ "kind": "bounty_lead" }, {}), "", "no price, no lines: refused")


func test_paying_puts_a_runner_out_at_a_real_outpost() -> void:
	var kd := _kind()
	var k = kd[0]
	var price := int(k.data.price)
	WorldState.credits = price + 50
	assert_false(k.offer().is_empty(), "an offer")
	assert_true(k.start("buy"), "bought")
	assert_eq(WorldState.credits, 50, "the price is taken")
	var b := WorldState.bounty
	assert_eq(str(b.state), "out", "a contract is out")
	assert_true(bool(b.get("runner", false)), "and it runs")
	assert_true(WorldState.local_outposts().has(str(b.outpost)), "at one of this planet's outposts (%s)" % b.outpost)
	assert_eq(str(b.outpost), str(k.data.get("outpost", b.outpost)), "the one the data names")
	assert_eq(GlobeMap.waypoint_id(), str(b.outpost), "marked on the map")


func test_a_bounty_already_out_costs_nothing() -> void:
	var kd := _kind()
	var k = kd[0]
	WorldState.bounty = { "run": 4, "key": "npc:bounty/4", "name": "Vel Ankor", "crime": "x",
		"outpost": WorldState.local_outposts()[0], "pay": 2000, "state": "out" }
	WorldState.credits = 1000
	assert_false(k.start("buy"), "refused")
	assert_eq(WorldState.credits, 1000, "no charge")
	assert_eq(str(WorldState.bounty.name), "Vel Ankor", "the contract out is untouched")
	assert_eq(str(kd[1].said[-1]), str(k.data.lines.busy), "and says so")


func test_too_poor_costs_nothing() -> void:
	var k = _kind()[0]
	WorldState.credits = 0
	assert_false(k.start("buy"))
	assert_true(WorldState.bounty_ready(), "no contract")
