extends GutTest
## Issue #1173, the city jobs in a LAN game. The host's game runs the escort's
## courtier for whichever player greets it: a guest walks up, it joins them, rides
## their speeder as the host hears it (a share of each hit their hull takes lands
## on it), and brought there alive the pay goes to the guest's game, not the
## host's credits. The market run: whoever picks the goods up holds them (the
## host never loses a run a guest carries), and the host's guard halts a guest who
## carries them and searches them in their own game once they stand still, or
## puts the city's chase on them if they run. A fake NetLink holds the guest's
## bodies and a fake City node keeps what would be sent.

const CoreScript := preload("res://src/systems/dataload/core_content.gd")
const Players := preload("res://src/systems/world/city_players.gd")
const ESCORT := "j_red_escort"
const RUN := "j_red_market_run"
const GUEST := 2


## What NetCity would send, kept; the guest's wallet as their game last said.
class FakeCity extends Node:
	var wallets := {}
	var fx: Array = []           ## [peer, fx]
	var goals: Array = []        ## [goal, seated]

	func send_fx(peer: int, f: Dictionary) -> void:
		fx.append([peer, f])

	func send_escort(goal: Dictionary, seated: int) -> void:
		goals.append([goal.duplicate(), seated])

	func sent(key: String) -> Array:
		return fx.filter(func(e): return e[0] == GUEST and (e[1] as Dictionary).has(key))


class FakeLink extends Node:
	var bodies := {}
	var ride_bodies := {}
	var states := {}
	var roster := {}


## A guest's speeder in the host's game (NetLink.ride_bodies: a RideCopy).
class FakeRide extends Node3D:
	var _vel := Vector3.ZERO


class FakePlayer extends CharacterBody3D:
	var piloting := false
	var vehicle = null
	var locked := false


class FakeDemo extends Node3D:
	var content
	var _player
	var nav = null
	var gear = null
	var heights = null
	var npc_brains := false
	var lan_shared := false
	var _lan_decided := true
	var locals: Array = []
	var npcs: Array = []
	func _content():
		return content
	func make_npc(soldier: Dictionary, at: Vector3, yaw: float, post: String, _key: String, _parent = null) -> NpcBody:
		var n := NpcBody.new()
		n.post_id = post
		n.setup(soldier, at, yaw, null)
		add_child(n)
		return n
	func make_soldier(id: String, at: Vector3, yaw: float, post: String, key: String, _parent = null, _extra = {}) -> NpcBody:
		return make_npc(content.get_soldier(id), at, yaw, post, key)
	func npc(post: String) -> NpcBody:
		for n in npcs + locals:
			if is_instance_valid(n) and n.post_id == post:
				return n
		return null


## The city's guards, as the market run's halts read them.
class FakeGarrison extends Node:
	var members: Array = []
	var halts := {}


class FakeHeat extends Node:
	var state := 0
	var chase_peer := 0
	var alarms: Array = []
	var gar: FakeGarrison
	var guard: NpcBody
	func garrison():
		return gar
	func alarm_up() -> bool:
		return not alarms.is_empty()
	func seen_by(_at: Vector3, _reach := -1.0, _guards := false) -> NpcBody:
		return guard
	func _holder_here() -> String:
		return "imperial_remnant"
	func _alarm(at: Vector3, why: String) -> void:
		alarms.append([at, why])


class FakeHeights extends Node:
	var centres: Array = []
	var heat = null
	var street = null
	var demo = null


var _role := ""
var _link: Node
var content
var root: Node3D
var demo: FakeDemo
var city: FakeCity
var link: FakeLink
var pal: CharacterBody3D
var ride: FakeRide


func before_each() -> void:
	WorldState.reset()
	WorldState.mode = WorldState.FREEPLAY
	WorldState.story = { "chapter": "free", "told": true }
	GameFlow.planet_id = Escort.planet()
	_role = NetSession.role
	_link = NetSession.link
	content = CoreScript.new()
	content.load_from()
	root = Node3D.new()
	add_child_autofree(root)
	demo = FakeDemo.new()
	demo.content = content
	root.add_child(demo)
	var me := FakePlayer.new()
	root.add_child(me)
	me.global_position = Vector3(900, 0, 900)       # the host is far off
	demo._player = me
	link = FakeLink.new()
	add_child_autofree(link)
	city = FakeCity.new()
	city.name = "City"
	link.add_child(city)
	link.roster = { 1: "Host", GUEST: "Pal" }
	link.states = { GUEST: { "planet": GameFlow.current_planet_id() } }
	pal = CharacterBody3D.new()
	root.add_child(pal)
	ride = FakeRide.new()
	ride.visible = false
	root.add_child(ride)
	link.bodies = { GUEST: pal }
	link.ride_bodies = { GUEST: ride }
	NetSession.link = link
	NetSession.role = NetSession.HOST


func after_each() -> void:
	NetSession.role = _role
	NetSession.link = _link
	EscortRun.goal = {}
	WorldState.reset()
	GameFlow.planet_id = ""


## The guest climbs on their speeder at `at` (the host hears it as a ride body).
func _guest_rides(at: Vector3, hull: float) -> void:
	ride.visible = true
	ride.global_position = at
	ride._vel = Vector3(0, 0, -20)
	pal.visible = false
	city.wallets[GUEST] = { "credits": 200, "ride_hp": hull }


# ------------------------------------------------------------------ the escort

func test_the_courtier_goes_with_the_guest_and_the_pay_is_theirs() -> void:
	var run := EscortRun.new()
	run.setup(demo, demo._player)
	run.set_physics_process(false)
	root.add_child(run)
	run.wait_at = Vector3(3, 0.05, 0)
	run.dest_at = Vector3(0, 0, -600)
	assert_true(WorldState.accept_job(ESCORT), "the escort is on (everyone's: NetJobs' book)")
	pal.global_position = Vector3(40, 0, 0)
	run.tick(0.1)
	assert_not_null(run.body, "the courtier waits")
	assert_true(demo.locals.has(run.body), "shared with the guests as one of the town's people")
	assert_eq(run.phase, EscortRun.Phase.WAIT)
	pal.global_position = Vector3(1, 0, 0)          # the guest walks up to it
	run.tick(0.1)
	assert_eq(run.phase, EscortRun.Phase.GO, "it joined the guest")
	assert_eq(run.peer, GUEST, "their escort")
	_guest_rides(Vector3(4, 0, 0), 100.0)
	run.tick(0.1)
	assert_true(run._lan_seat, "it climbed on the guest's speeder")
	assert_lt(run.body.global_position.distance_to(ride.global_position), 2.0, "carried on it")
	assert_false(city.goals.is_empty(), "its pointer goes to the guests")
	city.wallets[GUEST].ride_hp = 80.0              # the guest's speeder took a hit
	run.tick(0.1)
	assert_lt(run.body.health.hp, run.body.health.max_hp, "a share landed on the courtier")
	ride.global_position = Vector3(0, 0, -300)
	run.tick(0.1)
	assert_true(run.ganged, "the gang came partway, after the guest")
	ride.global_position = run.dest_at + Vector3(5, 0, 0)
	var cr := WorldState.credits
	run.tick(0.1)
	assert_eq(run.outcome, "paid", "brought there alive")
	assert_false(Escort.on(), "done for everyone")
	assert_eq(WorldState.credits, cr, "not the host's credits")
	var pays := city.sent("credits")
	assert_eq(pays.size(), 1, "the pay went to the guest's game")
	assert_eq(int(pays[0][1].credits), WorldState.job_pay(int(Escort.board_job(ESCORT).pay)), "the job's pay")
	assert_false(run._lan_seat, "off their speeder")


# ------------------------------------------------------------------ the market run

func _street() -> MarketRunStreet:
	var hs := FakeHeights.new()
	hs.demo = demo
	root.add_child(hs)
	demo.heights = hs
	var heat := FakeHeat.new()
	heat.gar = FakeGarrison.new()
	heat.add_child(heat.gar)
	hs.add_child(heat)
	hs.heat = heat
	var st := MarketRunStreet.new()
	st.set_physics_process(false)
	hs.add_child(st)
	st.setup(demo, hs)
	return st


func _guard(at: Vector3, st: MarketRunStreet) -> NpcBody:
	var g := demo.make_soldier("gate_guard", at, 0.0, "", "")
	var heat = st.heights.heat
	heat.guard = g
	heat.gar.members.append(g)
	return g


## The run taken, the goods picked up by the guest (their game says they hold them).
func _guest_holds_the_run() -> void:
	assert_true(WorldState.accept_job(RUN), "the market run is on")
	WorldState.smuggle["picked"] = true
	WorldState.smuggle["by"] = GUEST
	city.wallets[GUEST] = { "credits": 200, "run": true }


func test_the_host_never_loses_a_run_the_guest_holds() -> void:
	_guest_holds_the_run()
	assert_false(MarketRun.mine(), "the guest's goods")
	assert_eq(MarketRun.check(), "", "the host has no goods on them and the run goes on")
	assert_true(MarketRun.on())
	assert_false(MarketRun.held_here(), "no halt for the host")


func test_a_guard_halts_the_guest_and_searches_them_when_they_stand() -> void:
	_guest_holds_the_run()
	var st := _street()
	var g := _guard(Vector3(10, 0, 0), st)
	pal.global_position = Vector3(2, 0, 0)
	st.force_halt = true
	st._tick_lan(1.0)
	assert_true(st.lan.has(GUEST), "halted")
	assert_eq(g.held_on, pal, "the guard watches the guest, not the nearer player")
	assert_true(st.heights.heat.gar.halts.has(g), "and walks up")
	assert_false(city.sent("toast").is_empty(), "told on the guest's screen")
	g.global_position = Vector3(3.5, 0, 0)          # walked up; the guest stands still
	for i in 4:
		st._tick_lan(1.0)
	var searched := city.sent("search")
	assert_eq(searched.size(), 1, "searched once, in the guest's game")
	assert_eq(str(searched[0][1].search.faction), "imperial_remnant", "by the port's holder")
	assert_false(st.lan.has(GUEST), "the halt is over")
	assert_null(g.held_on, "the guard lets go of them")
	assert_false(st.heights.heat.gar.halts.has(g))
	st._tick_lan(1.0)
	assert_false(st.lan.has(GUEST), "once a guard a run")


func test_a_guest_who_runs_has_the_chase_on_them() -> void:
	_guest_holds_the_run()
	var st := _street()
	var g := _guard(Vector3(10, 0, 0), st)
	pal.global_position = Vector3(2, 0, 0)
	st.force_halt = true
	st._tick_lan(1.0)
	assert_true(st.lan.has(GUEST), "halted")
	pal.global_position = Vector3(80, 0, 0)          # off past run_m
	st._tick_lan(0.1)
	assert_false(st.lan.has(GUEST), "ran")
	assert_eq(st.heights.heat.chase_peer, GUEST, "the chase is on the guest")
	assert_eq(st.heights.heat.alarms.size(), 1, "the holder's alarm")
	assert_true(city.sent("search").is_empty(), "never searched")
	assert_null(g.held_on)
