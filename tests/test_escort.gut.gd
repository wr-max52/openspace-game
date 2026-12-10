extends GutTest
## Issue #1170: the red port's fixer's escort. Take the job, the squid courtier
## waits, joins you, rides in your speeder's rider seat; partway the speeder gang
## comes in. Killed: the job is lost, no credits. Brought there alive: paid `pay`
## once, and the job is gone from the log. Left behind: lost. While it is on, no
## street event starts.

const CoreScript := preload("res://src/systems/dataload/core_content.gd")
const Street := preload("res://src/systems/world/street_events.gd")
const JOB := "j_red_escort"

var content
var root: Node3D
var demo
var player
var run: EscortRun
var ground: WorldGround


class FakePlayer extends CharacterBody3D:
	var piloting := false
	var vehicle = null
	var locked := false


class FakeDemo extends Node3D:
	var content
	var _player
	var nav = null
	var gear = null
	var npc_brains := false
	var lan_shared := false
	func _content():
		return content
	func make_npc(soldier: Dictionary, at: Vector3, yaw: float, _post: String, _key: String, _parent = null) -> NpcBody:
		var n := NpcBody.new()
		n.setup(soldier, at, yaw, null)
		add_child(n)
		return n
	func make_soldier(id: String, at: Vector3, yaw: float, post: String, key: String, _parent = null, _extra = {}) -> NpcBody:
		return make_npc(content.get_soldier(id), at, yaw, post, key)


func before_each() -> void:
	WorldState.reset()
	WorldState.mode = WorldState.FREEPLAY
	WorldState.story = { "chapter": "free", "told": true }
	GameFlow.planet_id = Escort.planet()
	content = CoreScript.new()
	content.load_from()
	root = Node3D.new()
	add_child_autofree(root)
	var floor_body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3000, 1, 3000)
	col.shape = box
	col.position = Vector3(0, -0.5, 0)
	floor_body.add_child(col)
	root.add_child(floor_body)
	ground = WorldGround.new()
	ground.setup({ "terrain": { "extent": 8000.0 } })
	demo = FakeDemo.new()
	demo.content = content
	root.add_child(demo)
	player = FakePlayer.new()
	root.add_child(player)
	demo._player = player
	run = EscortRun.new()
	run.setup(demo, player)
	run.ground = ground
	run.set_physics_process(false)
	root.add_child(run)
	run.wait_at = Vector3(3, 0.05, 0)
	run.dest_at = Vector3(0, 0, -600)


func after_each() -> void:
	WorldState.reset()
	GameFlow.planet_id = ""
	EscortRun.goal = {}


func _speeder(at: Vector3) -> SpeederNode:
	var sp := SpeederNode.new()
	sp.setup(null, ground, HoverModel.load_config("speeder"))
	root.add_child(sp)
	sp.place(at, 0.0)
	return sp


## The escort taken, the courtier met, you and it on a speeder.
func _on_speeder() -> SpeederNode:
	assert_true(WorldState.accept_job(JOB), "took the escort")
	player.global_position = Vector3(30, 0, 0)
	run.tick(0.1)
	assert_not_null(run.body, "the courtier is out")
	assert_eq(run.phase, EscortRun.Phase.WAIT, "waiting in the forecourt")
	assert_eq(Objective.current().get("key", ""), "escort", "the pointer is on it")
	player.global_position = Vector3.ZERO
	run.tick(0.1)                              # you are within greet_m of it
	assert_eq(run.phase, EscortRun.Phase.GO, "it joined you")
	var sp := _speeder(player.global_position)
	player.piloting = true
	player.vehicle = sp
	run.tick(0.1)
	assert_eq(run.seat, sp, "it took the rider seat")
	assert_true(sp.npc_seats.values().has(run.body), "seated")
	return sp


# ------------------------------------------------------------------ the job

func test_the_fixer_has_an_escort_on_the_hits_rung() -> void:
	var b := Escort.board_job(JOB)
	assert_false(b.is_empty(), "on the board")
	assert_eq(str(b.get("giver", "")), "red_broker", "the red port's fixer")
	assert_eq(str(b.get("career", "")), "red_broker")
	assert_eq(int(b.get("rung", -1)), 1, "with the hits")
	assert_gt((b.get("words", []) as Array).size(), 0, "words to ask for it")
	var v := WorldState.job(JOB)
	assert_true(str(v.text).contains(Escort.dest_label(Escort.dest_for(b))), "names where it goes: %s" % v.text)
	assert_true(str(v.text).contains(str(int(b.pay))), "and the pay")
	assert_false(content.get_soldier("escort_squid").is_empty(), "the courtier's profile")
	assert_false(content.get_soldier("city_bandit").is_empty(), "the bandits'")
	assert_true(Escort.can_offer(b), "offered on the red world")
	GameFlow.planet_id = ""
	assert_false(Escort.can_offer(b), "not elsewhere")


# ------------------------------------------------------------------ the gang

func test_the_gang_comes_partway_once() -> void:
	var sp := _on_speeder()
	assert_false(run.ganged, "not yet")
	sp.place(Vector3(0, 0, -0.5 * 600.0), 0.0)  # half way there
	run.tick(0.1)
	assert_true(run.ganged, "the gang came partway")
	var g := run.gang_speeders()
	var span: Array = Escort.gang_cfg().count
	assert_between(g.size(), int(span[0]), int(span[1]), "2 to 3 speeders")
	for s in g:
		assert_true(s.npc_driven(), "each with a bandit driving")
		assert_eq(s.paint, str(Escort.gang_cfg().paint), "in the gang's paint")
		assert_gt(s.model.position.distance_to(sp.model.position), 300.0, "coming in from out of sight")
	assert_gte(run.bandits().size(), g.size(), "a bandit or two on each")
	assert_eq(run.send_gang(), 0, "one gang per escort")


# ------------------------------------------------------------------ the end

func test_courtier_killed_loses_the_job_and_pays_nothing() -> void:
	var cr := WorldState.credits
	_on_speeder()
	assert_gt(run.send_gang(), 0, "the gang wave")
	run.body.apply_damage(9999.0)
	run.tick(0.1)
	assert_eq(run.outcome, "dead", "killed")
	assert_false(Escort.on(), "the job is lost")
	assert_false(WorldState.jobs_taken.has(JOB), "off your list")
	assert_eq(WorldState.credits, cr, "no credits")
	assert_false(Objective.log_entries().any(func(e): return str(e.get("key", "")) == "escort"), "gone from the log")
	assert_true(Escort.can_offer(Escort.board_job(JOB)), "back on the board")


func test_brought_there_alive_pays_once_and_leaves_the_log() -> void:
	var cr := WorldState.credits
	var sp := _on_speeder()
	assert_true(Objective.log_entries().any(func(e): return str(e.get("key", "")) == "escort"), "in the log while on")
	assert_gt(run.send_gang(), 0, "the gang wave")
	sp.apply_damage(20.0)                      # a gang hit: a share lands on it
	run.tick(0.1)
	assert_lt(run.body.health.hp, run.body.health.max_hp, "it was hurt riding")
	assert_eq(run.hits, 1, "one hit: no tip")
	sp.place(run.dest_at + Vector3(5, 0, 0), 0.0)
	run.tick(0.1)
	var pay := WorldState.job_pay(int(Escort.board_job(JOB).pay))
	assert_eq(run.outcome, "paid", "arrived alive")
	assert_eq(WorldState.credits - cr, pay, "paid the job's pay")
	assert_false(Escort.on(), "done")
	assert_false(sp.npc_seats.values().has(run.body), "off the speeder")
	for i in 30:
		run.tick(0.1)
	assert_eq(WorldState.credits - cr, pay, "paid once")
	assert_false(Objective.log_entries().any(func(e): return str(e.get("key", "")) == "escort"), "gone from the log")
	assert_eq(WorldState.count("escorts_done"), 1)


func test_a_clean_run_tips() -> void:
	var cr := WorldState.credits
	var sp := _on_speeder()
	sp.place(run.dest_at, 0.0)
	run.tick(0.1)
	var b := Escort.board_job(JOB)
	assert_eq(WorldState.credits - cr, WorldState.job_pay(int(b.pay) + int(b.tip)), "pay and the tip for no hits")


func test_left_behind_is_lost() -> void:
	var cr := WorldState.credits
	_on_speeder()
	player.piloting = false
	player.vehicle = null
	run.tick(0.1)                              # it steps off with you
	player.global_position = Vector3(0, 0, Escort.cfg().leave_m + 60.0)
	for i in int(Escort.cfg().leave_s / 0.5) + 2:
		run.tick(0.5)
	assert_eq(run.outcome, "left", "left behind too long")
	assert_false(Escort.on())
	assert_eq(WorldState.credits, cr)


# ------------------------------------------------------------------ one thing at a time

func test_no_street_event_while_an_escort_is_on() -> void:
	var se = Street.new()
	autofree(se)
	se.force = "grudge"
	assert_true(WorldState.accept_job(JOB))
	assert_false(se.try_start(), "no street event with an escort on")
	assert_false(WorldState.accept_job(JOB), "one escort at a time")
