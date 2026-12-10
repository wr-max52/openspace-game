extends GutTest
## Issue #1245: the grudge, in the Hayloft (Highfold) and the Crucible
## (Sootwell). Both blocks pass their check; a forced start picks a fighter from
## the room's party, never the barkeep; they walk up and the line is said on your
## own HUD (the old _say_to looped forever for the local player); a push is a fist
## fight with that body (the pistol put away); the director's cooldown holds; it
## will not start while something else is on. A real CantinaInteractions on a
## fake Red City demo: the Hayloft laid out at the origin, you at its bar front.

const Street := preload("res://src/systems/world/street_events.gd")
const CoreScript := preload("res://src/systems/dataload/core_content.gd")


class FakePlayer extends CharacterBody3D:
	var piloting := false
	var vehicle = null


class FakeHeights extends Node:
	var centres: Array = []
	var traffic = null
	var street = null
	var race = null
	var heat = null


class FakeSettlements extends Node:
	var places: Array = []
	var people: Array = []


class FakeDemo extends Node3D:
	var _player = null
	var gear = null
	var heights = null
	var settlements = null
	var resorts = null
	var planet := { "id": "port_red" }
	var npc_brains := false
	var stage_performers: Array = []
	var locals: Array = []
	var npcs: Array = []
	var lan_shared := false
	var _lan_decided := true


var _demo: FakeDemo
var _st
var _dir: CantinaInteractions
var _slot: Dictionary
var _party: Array = []
var _barkeep: NpcBody


func before_each() -> void:
	WorldState.reset()
	_demo = FakeDemo.new()
	add_child_autofree(_demo)
	var p := FakePlayer.new()
	_demo.add_child(p)
	p.global_position = Vector3.ZERO
	_demo._player = p
	var hs := FakeHeights.new()
	_demo.add_child(hs)
	_demo.heights = hs
	_st = Street.new()
	_demo.add_child(_st)
	_st.setup(_demo, hs)
	_st.set_physics_process(false)
	hs.street = _st
	var se := FakeSettlements.new()
	_demo.add_child(se)
	se.places = [{ "id": "highfold", "xf": Transform3D.IDENTITY, "lay": { "markers": [{ "id": "bar_front", "pos": [0, 0, 0] }] } }]
	_demo.settlements = se
	_barkeep = _body("highfold_barkeep", "highfold/highfold_barkeep", Vector3(-2, 0, 0))
	_party = []
	for i in 3:
		_party.append(_body("highfold_raver", "highfold/cantina_party_%d" % (i + 1), Vector3(4 + i, 0, 3)))
	se.people = [_barkeep] + _party
	_dir = CantinaInteractions.new()
	_demo.add_child(_dir)
	_dir.setup(_demo)
	_dir.set_physics_process(false)
	_slot = {}
	for s in _dir.slots:
		if str(s.cantina.id) == "highfold":
			_slot = s


func after_each() -> void:
	Objective.street = {}
	WorldState.reset()


func _body(soldier: String, post: String, at: Vector3) -> NpcBody:
	var n := NpcBody.new()
	n.setup(CoreScript.new().get_soldier(soldier), at, 0.0, null)
	n.post_id = post
	_demo.add_child(n)
	return n


func test_both_blocks_pass_their_check() -> void:
	var found := []
	for e in CantinaIndex.on_planet("port_red"):
		var data = (e.block as Dictionary).get("interaction", {})
		if data is Dictionary and str(data.get("kind", "")) == "grudge":
			found.append(str(e.id))
			assert_eq(CantinaInteractions.check(e), "", "%s's grudge is good data" % e.id)
	found.sort()
	assert_eq(found, ["highfold", "paper_moon", "sootwell"], "the Hayloft, the Paper Moon and the Crucible")
	var bad := { "kind": "grudge", "self_start": true, "crowd": [], "odds": 0.5, "roll_s": 30, "cooldown_s": 60 }
	assert_ne(load("res://src/systems/world/cantina_kinds/grudge.gd").check(bad, {}), "", "no crowd: refused")


func test_no_regular_stands_for_it() -> void:
	assert_false(_slot.is_empty(), "the Hayloft's slot")
	_dir._scan()
	assert_true(bool(_slot.placed))
	assert_null(_slot.regular, "nobody is stood for a grudge")


func test_a_forced_start_picks_the_party_and_push_is_a_fist_fight() -> void:
	assert_true(_dir.choose(_slot, ""), "a grudge starts")
	var k = _slot.kind
	var g: NpcBody = k.fighter
	assert_true(_party.has(g), "a party-goer has the grudge")
	assert_ne(g, _barkeep, "never the barkeep")
	assert_eq(_st.who, g, "the street's grudge runs with that body")
	assert_eq(_st.phase, Street.Phase.WALK, "they walk up")
	assert_true(_dir.busy(), "busy while it runs")
	g.global_position = Vector3(1.0, 0, 0)
	_st._physics_process(0.016)             # beside you: the line (on your HUD, no loop) and the card
	assert_eq(_st.phase, Street.Phase.TALK, "the talk opens")
	assert_true(_st.choose("push"), "push back")
	assert_true(_st.fighters.has(g), "that one person fights you")
	assert_true(g.has_meta("street_fight"))
	assert_eq(int(g.weapon_cfg.get("damage", 0)), 7, "with their fists (the event's fists block)")
	assert_eq(float(g.weapon_cfg.get("range", 0.0)), 1.6, "a punch's reach")
	assert_true(bool(g.profile.combat.brawl), "the brain walks in and swings")
	assert_false(bool(CoreScript.new().get_soldier("highfold_raver").get("combat", {}).get("brawl", false)),
		"the shared profile is untouched")


func test_the_cooldown_holds() -> void:
	var k = _slot.kind
	k.data = (k.data as Dictionary).duplicate(true)
	k.data["odds"] = 1.0
	k._cool = 0.0
	_dir._scan()
	assert_eq(_dir.here, _slot, "you are in the Hayloft")
	var roll := float(k.data.roll_s) + 0.1
	_dir._physics_process(roll)
	assert_eq(k.picked, 1, "odds 1: the first roll brings one")
	k.fighter.global_position = Vector3(1.0, 0, 0)
	_st._physics_process(0.016)
	_st.choose("calm")
	_dir._physics_process(0.016)             # over: the director's cooldown starts
	assert_true(_dir.running_slot.is_empty())
	for i in 5:
		_dir._physics_process(roll)
	assert_eq(k.picked, 1, "none inside cooldown_s")
	_dir.clock = float(_slot.cooldown_until) + 0.1
	_dir._physics_process(roll)
	assert_eq(k.picked, 2, "and another once it is over")


func test_it_will_not_start_while_busy() -> void:
	var k = _slot.kind
	k.data = (k.data as Dictionary).duplicate(true)
	k.data["odds"] = 1.0
	k._cool = 0.0
	assert_true(_st.start_with("grudge", _party[2]), "a street grudge already on")
	_dir._cur = _slot
	for i in 3:
		assert_false(k.wants_to_start(float(k.data.roll_s) + 0.1), "not while busy()")
	assert_eq(k.picked, 0)
	assert_false(_dir.choose(_slot, ""), "nor started by hand")
