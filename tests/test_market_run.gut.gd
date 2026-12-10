extends GutTest
## Issue #1171: the market run. The red port's fixer offers it on his first rung
## with the drops; the goods come from one market keeper and go to a keeper in
## another market for a flat pay; a street search that finds them loses the run;
## the skyway checkpoint's search finds them too. The street node is driven by its
## public calls (no city, no guards headless).

const JOB := "j_red_market_run"
const CAREER := "red_broker"


func before_each() -> void:
	GameFlow.reset()
	WorldState.reset()
	WorldState.mode = WorldState.FREEPLAY
	WorldState.story = { "chapter": "free", "told": true }
	GameFlow.planet_id = "port_red"


func after_each() -> void:
	WorldState.reset()
	GameFlow.reset()


func _offered() -> Dictionary:
	for j in WorldState.open_jobs("stranger"):
		if str(j.get("id", "")) == JOB:
			return j
	return {}


func _street() -> MarketRunStreet:
	var st := MarketRunStreet.new()
	autofree(st)
	return st


## A halt at the card stage, as if a guard had walked up (no guard headless).
func _halted(st: MarketRunStreet) -> void:
	st.halt = MarketRunStreet.Halt.CARD


func _take_and_pick() -> void:
	assert_true(WorldState.accept_job(JOB), "took the market run")
	assert_true(MarketRun.on(), "the run is out")
	assert_true(WorldState.smuggle_drop().is_empty(), "nothing lies in the sand")
	assert_true(MarketRun.pick_up(), "the first keeper hands over the goods")
	assert_true(MarketRun.picked())
	assert_eq(WorldState.inventory.count(str(WorldState.smuggle.item)), int(WorldState.smuggle.count), "the goods are in your pockets")


func test_the_fixer_offers_it_on_the_first_rung() -> void:
	var j := _offered()
	assert_false(j.is_empty(), "offered in the red port with the drops")
	assert_false(str(j.text).contains("%"), "its text is filled in")
	assert_eq(int(j.pays), 1000, "a flat 1,000 cr")
	var fixer := NpcBrain.new(null, "res://content/core/npcs/red_broker_card.json")
	assert_true(fixer.my_jobs("stranger").any(func(x): return str(x.id) == JOB), "the fixer offers it")
	GameFlow.planet_id = "port_tide"
	assert_true(_offered().is_empty(), "not on the tide world's board")


func test_two_different_markets_every_time() -> void:
	var j: Dictionary = {}
	for b in WorldState.board():
		if str(b.id) == JOB:
			j = b
	var rng := RandomNumberGenerator.new()
	for seed in 40:
		rng.seed = seed
		var s := MarketRun.roll(j, rng)
		assert_false(s.is_empty())
		assert_ne(MarketRun._market(s.from), MarketRun._market(s.hand_to), "never the same market")


func test_the_pointer_goes_keeper_to_keeper() -> void:
	assert_true(WorldState.accept_job(JOB))
	var from := str(WorldState.smuggle.from.post)
	assert_eq(str(Objective.current().get("target", "")), "keeper:" + from, "first to the keeper with the goods")
	MarketRun.pick_up()
	assert_eq(str(Objective.current().get("target", "")), "keeper:" + str(WorldState.smuggle.hand_to.post), "then to the far keeper")
	assert_true(Objective.log_entries().any(func(e): return str(e.key) == "smuggle"), "it is in the job log")
	GameFlow.planet_id = "port_tide"
	assert_eq(str(Objective.current().get("target", "")), "", "off the red port: fly back first")


func test_a_street_search_takes_the_goods_and_the_job() -> void:
	_take_and_pick()
	var before := WorldState.credits
	var standing := int(WorldState.standing.get("locals", 0))
	var st := _street()
	_halted(st)
	assert_true(st.choose("comply"), "you let them search you")
	assert_eq(st.searches, 1)
	assert_eq(st.verdict, "search")
	assert_false(WorldState.carrying_contraband(), "the goods are gone")
	assert_false(MarketRun.on(), "the job is lost")
	assert_true(bool(WorldState.smuggle.get("lost", false)))
	assert_eq(WorldState.credits, before, "no credits")
	assert_lt(int(WorldState.standing.get("locals", 0)), standing, "the port's holder thinks less of you")
	assert_eq(MarketRun.hand_over(), 0, "nothing to hand over")
	assert_eq(WorldState.count("career_%s_0" % CAREER), 0, "a lost run counts for nothing")
	assert_false(_offered().is_empty(), "the fixer has another")


func test_a_run_handed_over_pays_once_and_counts_toward_the_hits() -> void:
	_take_and_pick()
	var st := _street()
	_halted(st)
	st.force_bluff = "let_go"
	assert_true(st.choose("talk"), "you talk your way out")
	assert_eq(st.verdict, "let_go")
	assert_true(MarketRun.picked(), "still carrying")
	var before := WorldState.credits
	var standing := int(WorldState.standing.get("locals", 0))
	assert_true(st.interact(), "the far keeper takes the goods")
	assert_eq(WorldState.credits - before, 1000, "paid `pay`")
	assert_false(WorldState.carrying_contraband(), "the goods went to the keeper, not the fence")
	assert_false(MarketRun.on())
	assert_eq(MarketRun.hand_over(), 0, "paid once")
	assert_eq(WorldState.credits - before, 1000)
	assert_gt(int(WorldState.standing.get("locals", 0)), standing, "the locals' standing")
	assert_eq(WorldState.count("career_%s_0" % CAREER), 1, "it counts on the drops rung")
	for i in 2:
		_take_and_pick()
		assert_gt(MarketRun.hand_over(), 0)
	assert_true(WorldState.career_rung_open(CAREER, 1), "three runs: the hits open")


func test_a_bluff_that_fails_is_a_search() -> void:
	_take_and_pick()
	var st := _street()
	_halted(st)
	st.force_bluff = "search"
	st.choose("talk")
	assert_false(MarketRun.on(), "searched: the run is lost")


func test_the_skyway_checkpoint_finds_the_goods() -> void:
	_take_and_pick()
	var took := WorldState.search_player()       # what RampCheckpoint.decide("search") does
	assert_true(took.has(str(WorldState.smuggle.item)), "the checkpoint's search finds the run's goods")
	assert_eq(MarketRun.check(), "lost_gone", "and the run is lost")
	assert_false(MarketRun.on())


func test_goods_left_on_a_far_droid_lose_the_run() -> void:
	_take_and_pick()
	assert_eq(MarketRun.check(), "", "on you: still on")
	assert_eq(MarketRun.check(true), "lost_left", "a cargo droid with them left past keep_m: lost")
	assert_false(MarketRun.on())


func test_one_run_at_a_time_with_the_drops() -> void:
	assert_true(WorldState.accept_job(JOB))
	var ids := WorldState.open_jobs("stranger").map(func(j): return str(j.id))
	assert_false(ids.has("j_red_drop_hills"), "no drop while the run waits on its pick up")
	assert_false(ids.has(JOB))
