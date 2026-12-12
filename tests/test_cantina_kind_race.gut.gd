extends GutTest
## Issue #1245, the race kind: a racer at the Crown's bar (the Courtyard Club)
## takes a stake on foot and books a skyway race (SkywayRace.book). The next
## ride onto the ring brings the rival straight alongside (no roll, no gap), the
## stake is not taken again on [Z], and a booking left too long gives half back.
## The skyway set-up is test_skyway_traffic.gut.gd's.

const CoreScript := preload("res://src/systems/dataload/core_content.gd")
const Landforms := preload("res://src/systems/look/desert_landforms.gd")
const Heights := preload("res://src/systems/world/heights.gd")
const Routes := preload("res://src/systems/world/skyway_routes.gd")
const Sim := preload("res://src/systems/world/traffic_sim.gd")
const Traffic := preload("res://src/systems/world/skyway_traffic.gd")
const SkywayRace := preload("res://src/systems/world/skyway_race.gd")
const RaceKind := preload("res://src/systems/world/cantina_kinds/race.gd")

var cfg: Dictionary
var tracks: Array = []
var _credits := 0


class FakeHeights extends Node:
	var race


class FakeDemo extends Node:
	var heights


class FakeDirector extends RefCounted:
	var demo
	var said: Array = []
	func say(who: String, text: String, _secs := 4.0) -> void:
		said.append([who, text])
	func regular_name() -> String:
		return "Skyway racer"
	func pay(price: int) -> bool:
		if WorldState.credits < price:
			return false
		WorldState.credits -= price
		return true


func before_all() -> void:
	var cc = CoreScript.new()
	cc.load_from()
	var planet: Dictionary = PlanetGen.build("port_red", cc)
	var sp: PlanetSphere = PlanetTerrain.for_planet(planet).sphere
	var data: Dictionary = Landforms.heights_of(planet.cfg)
	var spots := {}
	for m in Landforms.mountain_spots(Landforms.load_for(planet), sp):
		spots[str(m.id)] = m
	var c: Dictionary = data.centres[0]
	var way: Dictionary = Heights.way_of(c, sp, spots[str(c.rock)])
	var sky: Dictionary = Heights.skyway_of(data, sp, spots.values(), RoadNetwork.plan(planet, sp), [way])
	cfg = Heights.traffic_of(planet)
	tracks = Routes.plan(sky, sp, cfg)


func before_each() -> void:
	_credits = WorldState.credits


func after_each() -> void:
	WorldState.credits = _credits


func _entry() -> Dictionary:
	for e in CantinaIndex.on_planet("port_red"):
		if str((e.block as Dictionary).get("interaction", {}).get("kind", "")) == "race":
			return e
	return {}


func _track(id: String) -> Dictionary:
	for t in tracks:
		if str(t.id) == id:
			return t
	return {}


## A race on the skyway traffic, a fake town holding it, a director and the kind.
func _rig() -> Dictionary:
	var traffic = Traffic.new()
	traffic.cfg = cfg
	traffic.tracks = tracks
	traffic.sim = Sim.new(tracks, cfg)
	var race = SkywayRace.new()
	race.setup(null, traffic)
	var h := FakeHeights.new()
	h.race = race
	var demo := FakeDemo.new()
	demo.heights = h
	add_child_autofree(demo)
	demo.add_child(h)
	h.add_child(race)
	race.set_physics_process(false)          # the test steps it
	var dir := FakeDirector.new()
	dir.demo = demo
	var e := _entry()
	var kind = RaceKind.new()
	kind.setup(dir, e, e.block.interaction)
	return { "traffic": traffic, "race": race, "dir": dir, "kind": kind }


## You on track `t`, `lat` m right of its line, going `v` m/s: one step.
func _ride(race, sim, t: Dictionary, s: float, lat: float, v: float, dt: float) -> void:
	var n := int(t.n)
	var f := fposmod(s, float(t.len)) / float(t.step)
	var i := int(f) % n
	var at: Vector3 = (t.pts[i] as Vector3).lerp(t.pts[(i + 1) % n], f - floorf(f)) + (t.rights[i] as Vector3) * lat + (t.ups[i] as Vector3)
	var vel: Vector3 = (t.tans[i] as Vector3) * v
	sim.step(dt, at, [[at, vel]])
	race.step(dt, at, vel, true)


func test_the_crown_names_a_race_and_its_data_checks() -> void:
	var e := _entry()
	assert_false(e.is_empty(), "the Courtyard Club's block names a race")
	assert_eq(CantinaInteractions.check(e), "", "the race kind's check passes")
	assert_eq(RaceKind.check({ "kind": "race", "at": { "marker": "x" }, "lines": { "offer": "o", "yes": "y" }, "refund": 2.0 }, e), "race: refund is a share, 0 to 1")
	assert_ne(RaceKind.check({ "kind": "race", "at": { "marker": "x" }, "lines": { "offer": "o" } }, e), "", "a yes line is needed")


func test_booking_takes_the_stake_and_the_rival_comes_straight_alongside() -> void:
	var r := _rig()
	var race = r.race
	var kind = r.kind
	var stake := int(kind.data.price)
	assert_false(SkywayRace.force, "no forced roll: the booking alone brings the rival")
	race._last_t = race._t            # a race just offered: the gap would hold one back
	var o: Dictionary = kind.offer()
	assert_eq(int(o.price), stake, "offered for the data's stake")
	assert_eq((o.choices as Array).size(), 2)
	WorldState.credits = 1000
	assert_true(kind.start("race"), "yes books it")
	assert_eq(WorldState.credits, 1000 - stake, "the stake is taken now")
	assert_true(race.booked, "the skyway race is booked")
	assert_eq(race.booked_stake, stake)
	assert_true(kind.running(), "running from the booking")
	assert_eq(kind.offer(), {}, "nothing more to offer while booked")
	# Riding the ring: the rival drops in on the first step.
	var t := _track("ring_with")
	var sim = r.traffic.sim
	var dt := 1.0 / 30.0
	var s := 0.0
	_ride(race, sim, t, s, 0.0, 20.0, dt)
	assert_eq(race.state, SkywayRace.State.PACING, "straight into PACING, no roll and no gap")
	var waited := 0.0
	while waited < 20.0 and race.state != SkywayRace.State.OFFER:
		s += 20.0 * dt
		waited += dt
		_ride(race, sim, t, s, 0.0, 20.0, dt)
	assert_eq(race.state, SkywayRace.State.OFFER, "it calls you (%.1f s)" % waited)
	assert_true(race.accept(), "[Z] takes it")
	assert_eq(WorldState.credits, 1000 - stake, "the booked stake is not taken twice")
	assert_eq(race.stake, stake, "the race is for the booked stake")
	assert_false(race.booked, "the booking is used")
	assert_eq(race.state, SkywayRace.State.COUNT)
	assert_true(kind.running(), "still running through the race")
	r.traffic.free()


func test_a_booking_left_too_long_gives_half_back() -> void:
	var r := _rig()
	var race = r.race
	var kind = r.kind
	WorldState.credits = 1000
	var stake := int(kind.data.price)
	assert_true(kind.start("race"))
	var left := float(race.booked_left)
	assert_almost_eq(left, float(kind.data.expire_s), 0.01)
	race.step(left + 1.0, Vector3.INF, Vector3.ZERO, false)        # never rode on
	assert_false(race.booked, "lapsed")
	assert_eq(WorldState.credits, 1000 - stake + int(round(stake * float(kind.data.refund))), "half the stake back")
	assert_false(kind.running(), "over")
	assert_false(kind.start("no"), "no is no")
	WorldState.credits = 10
	assert_false(kind.start("race"), "too poor")
	assert_false(race.booked)
	assert_eq(WorldState.credits, 10)
	r.traffic.free()
