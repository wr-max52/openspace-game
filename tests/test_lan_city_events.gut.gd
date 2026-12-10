extends GutTest
## Issue #1173: the city's happenings in a LAN game. The host's game runs the
## street events for whichever player they pick: a guest on foot by the quarter's
## walkers is picked, the walker walks up to the guest's body, the card opens on
## the guest's game (NetCity.send_street), and the guest's choice is applied on
## the host's event with what it costs and pays sent to the guest's game
## (NetCity.send_fx), never the host's own credits. A guest's own card sends its
## choice to the host. The network itself is NetCity's RPCs; here a fake NetLink
## holds the guest's body and a fake City node keeps what would be sent.

const Street := preload("res://src/systems/world/street_events.gd")
const Players := preload("res://src/systems/world/city_players.gd")

const GUEST := 2
const CoreScript := preload("res://src/systems/dataload/core_content.gd")


## What NetCity would send, kept; the guest's wallet as their game last said.
class FakeCity extends Node:
	var wallets := {}
	var ui: Array = []           ## [peer, op, args]
	var fx: Array = []           ## [peer, fx]
	var chosen: Array = []

	func send_street(peer: int, op: String, args: Array) -> void:
		ui.append([peer, op, args])

	func send_fx(peer: int, f: Dictionary) -> void:
		fx.append([peer, f])

	func send_choose(id: String) -> void:
		chosen.append(id)

	func ops(op: String) -> Array:
		return ui.filter(func(u): return u[1] == op)


## What CityPlayers reads off NetLink, and nothing sent.
class FakeLink extends Node:
	var bodies := {}
	var ride_bodies := {}
	var states := {}
	var roster := {}


## The quarter (QuarterLife's few parts the director reads).
class FakeLife extends Node:
	var walkers := {}
	var folk = null
	var plan := {}
	var cfg := {}
	var people: Array = []
	var shut_s := 0.0

	func world(q, _y := 0.0) -> Vector3:
		return Vector3(q.x, 0.0, q.y) if q is Vector2 else Vector3.ZERO

	func _join(_who, _pts) -> void:
		pass

	func shut(s: float, _line: String) -> void:
		shut_s = s


class FakeHeights extends Node:
	var centres: Array = []
	var traffic = null


## The town (no player of its own here: the host is off in its ship).
class FakeDemo extends Node3D:
	var _player = null
	var gear = null
	var heights = null
	var lan_shared := false
	var _lan_decided := true


var _role := ""
var _link: Node
var _city: FakeCity
var _demo: FakeDemo
var _life: FakeLife
var _st


func before_each() -> void:
	WorldState.reset()
	_role = NetSession.role
	_link = NetSession.link


func after_each() -> void:
	NetSession.role = _role
	NetSession.link = _link
	Objective.street = {}
	WorldState.reset()


func _walker(at: Vector3) -> NpcBody:
	var n := NpcBody.new()
	n.setup(CoreScript.new().get_soldier("gate_guard"), at, 0.0, null)
	add_child_autofree(n)
	return n


## A LAN host's town with a guest standing by two of the quarter's walkers.
func _host_with_guest(guest_at: Vector3) -> void:
	var link := FakeLink.new()
	add_child_autofree(link)
	_city = FakeCity.new()
	_city.name = "City"
	link.add_child(_city)
	link.roster = { 1: "Host", GUEST: "Pal" }
	link.states = { GUEST: { "planet": GameFlow.current_planet_id() } }
	var pal := Node3D.new()
	add_child_autofree(pal)
	pal.global_position = guest_at
	link.bodies = { GUEST: pal }
	NetSession.link = link
	NetSession.role = NetSession.HOST
	_demo = FakeDemo.new()
	add_child_autofree(_demo)
	var hs := FakeHeights.new()
	_demo.add_child(hs)
	_life = FakeLife.new()
	hs.add_child(_life)
	hs.centres = [{ "id": "crown", "life": _life }]
	_demo.heights = hs
	_life.walkers = { "w0": _walker(guest_at + Vector3(1.5, 0, 0)), "w1": _walker(guest_at + Vector3(6, 0, 3)) }
	_st = Street.new()
	_demo.add_child(_st)
	_st.setup(_demo, hs)
	_st.set_physics_process(false)


func test_a_street_event_picks_the_guest_and_their_choice_pays_on_their_game() -> void:
	_host_with_guest(Vector3(20, 0, 5))
	_city.wallets[GUEST] = { "credits": 300, "has": false, "hot": false }
	WorldState.credits = 1000
	var players := Players.all(_demo)
	assert_eq(players.size(), 1, "the host is in its ship: the guest on foot is the one player here")
	assert_eq(int(players[0].peer), GUEST)
	_st.force = "grudge"
	assert_true(_st.try_start(), "an event starts by the guest's walkers")
	assert_eq(int(_st.peer), GUEST, "it is the guest's event")
	_st._physics_process(0.016)           # the walker is beside them: the line and the card
	assert_eq(_st.phase, Street.Phase.TALK)
	assert_false(_city.ops("say").is_empty(), "the opening line goes to the guest's screen")
	var cards := _city.ops("card")
	assert_eq(cards.size(), 1, "the card opens on the guest's game")
	assert_eq(int(cards[0][0]), GUEST)
	var pay: Dictionary = (cards[0][2][1] as Array).filter(func(c): return c.id == "pay")[0]
	assert_true(bool(pay.enabled), "40 cr to pay: enabled by the guest's own 300, as their game said")
	assert_true(_st.choose("pay"), "the guest's choice, heard on the host's event")
	assert_eq(_city.fx.size(), 1, "what it costs and pays goes to the guest's game")
	var fx: Dictionary = _city.fx[0][1]
	assert_eq(int(_city.fx[0][0]), GUEST)
	assert_eq(int(fx.credits), -40, "the guest pays 40")
	assert_eq(str(fx.standing[0][0]), "locals")
	assert_eq(int(fx.standing[0][1]), 1)
	assert_eq(WorldState.credits, 1000, "never the host's own credits")
	assert_eq(_st.phase, Street.Phase.IDLE, "over: one event at a time")
	assert_false(_city.ops("hide").is_empty(), "and the guest's card goes")
	# On the guest's game: what the host sent, applied there.
	WorldState.reset()
	WorldState.credits = 300
	var before := int(WorldState.standing.get("locals", 0))
	Players.apply_fx(_demo, fx)
	assert_eq(WorldState.credits, 260, "the guest's credits")
	assert_eq(int(WorldState.standing.get("locals", 0)), before + 1, "the guest's standing with the locals")


func test_too_poor_on_the_guests_game_and_the_pay_is_greyed() -> void:
	_host_with_guest(Vector3(-30, 0, 12))
	_city.wallets[GUEST] = { "credits": 10, "has": false, "hot": false }
	WorldState.credits = 5000                 # the host could pay: no matter
	_st.force = "grudge"
	assert_true(_st.try_start())
	_st._physics_process(0.016)
	var pay: Dictionary = (_city.ops("card")[0][2][1] as Array).filter(func(c): return c.id == "pay")[0]
	assert_false(bool(pay.enabled), "the guest has 10 cr")
	assert_false(_st.choose("pay"), "and it is refused")
	assert_true(_city.fx.is_empty())


func test_a_guests_card_sends_its_choice_to_the_host() -> void:
	_host_with_guest(Vector3(0, 0, 0))
	NetSession.role = NetSession.GUEST
	_demo.lan_shared = true
	assert_false(_st.try_start(), "a guest in the host's town starts none")
	_st.hear_ui("card", ["Pal has a grudge", [{ "id": "calm", "label": "Easy.", "enabled": true }]])
	_st.hear_ui("pointer", [{ "text": "Get it back", "target": "street:thief", "key": "street" }])
	_st.hear_ui("mark", [Vector3(4, 0, 2)])
	assert_eq(_st.mark_pos(), Vector3(4, 0, 2), "the pointer points where the host says")
	assert_true(_st.choose("calm"))
	assert_eq(_city.chosen, ["calm"], "the choice goes to the host's game")
