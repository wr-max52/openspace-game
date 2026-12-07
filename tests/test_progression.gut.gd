extends GutTest
## Issue #1123: XP and levels (Progression). Kills, objectives (5x) and quests
## (10x) give XP; XP fills levels; each level banks a skill point. Saved with the
## world; a load is not XP; the free roam cheat gives exactly one level.

const CoreScript := preload("res://src/systems/dataload/core_content.gd")


func before_each() -> void:
	WorldState.reset()
	Progression.hold = false


func test_a_fresh_save_is_level_one() -> void:
	assert_eq(Progression.xp(), 0)
	assert_eq(Progression.level(), 1)
	assert_eq(Progression.points(), 0)
	assert_eq(Progression.progress_frac(), 0.0)


func test_what_things_are_worth() -> void:
	assert_eq(Progression.worth("npc"), 10, "a kill is the base")
	assert_eq(Progression.worth("ship"), 20, "an enemy ship is two kills")
	assert_eq(Progression.worth("objective"), 50, "an objective is five kills")
	assert_eq(Progression.worth("quest"), 100, "a quest is ten kills")
	assert_eq(Progression.worth("beast"), 200, "a beast is two quests")
	assert_eq(Progression.worth("mob_hard"), 30, "a hard mob is three kills (#982)")
	assert_eq(Progression.worth("something_new"), 10, "a kind with no weight is the base")


func test_the_level_curve_is_fast_early_and_slower_later() -> void:
	assert_eq(Progression.step(1), 100, "level 1 to 2: one small quest")
	assert_eq(Progression.step(20), 290, "level 20: about three quests")
	assert_eq(Progression.xp_for(1), 0)
	assert_eq(Progression.xp_for(3), 210)
	assert_eq(Progression.level_at(99), 1)
	assert_eq(Progression.level_at(100), 2)
	assert_eq(Progression.level_at(209), 2)
	assert_eq(Progression.level_at(210), 3)


func test_quest_banners_pay_their_xp() -> void:
	QuestNews.push("cargo_found", "spice")
	assert_eq(Progression.xp(), 50, "an objective")
	QuestNews.push("job_done", "A run")
	assert_eq(Progression.xp(), 150, "a quest")
	QuestNews.push("job_done", "A run")
	assert_eq(Progression.xp(), 250, "a repeat banner is one banner, but still a quest done")
	QuestNews.push("job_taken", "B run")
	QuestNews.push("objective", "Go to the bar")
	assert_eq(Progression.xp(), 250, "taking a job or a new objective pays nothing")
	QuestNews.push("target_killed", "Vex", false)
	assert_eq(Progression.xp(), 250, "news heard from a LAN host is their XP")


func test_crossing_a_level_banks_a_point_and_says_so() -> void:
	QuestNews.clear()
	assert_eq(Progression.give(90), 0)
	assert_eq(Progression.points(), 0)
	assert_eq(Progression.kill("npc"), 1, "100 XP: level 2")
	assert_eq(Progression.level(), 2)
	assert_eq(Progression.points(), 1)
	var banner := QuestNews.take()
	assert_eq(str(banner.get("key", "")), "level_up")
	assert_eq(str(banner.get("head", "")), "Level Up")
	assert_string_contains(str(banner.get("sub", "")), "Level 2")
	Progression.give(Progression.xp_for(5) - Progression.xp())
	assert_eq(Progression.level(), 5)
	assert_eq(Progression.points(), 4, "one point a level, even several at once")


func test_the_bar_fills_through_a_level() -> void:
	Progression.give(150)
	assert_eq(Progression.level(), 2)
	assert_almost_eq(Progression.progress_frac(), 50.0 / 110.0, 0.0001)


func test_save_and_load_keep_it() -> void:
	Progression.give(345)
	var lvl := Progression.level()
	var pts := Progression.points()
	var d := WorldState.to_save()
	WorldState.reset()
	assert_eq(Progression.xp(), 0)
	WorldState.from_save(JSON.parse_string(JSON.stringify(d)))
	assert_eq(Progression.xp(), 345)
	assert_eq(Progression.level(), lvl)
	assert_eq(Progression.points(), pts)
	assert_false(Progression.hold, "XP pays again after the load")


func test_an_old_save_starts_at_level_one() -> void:
	WorldState.from_save({ "credits": 500 })
	assert_eq(Progression.xp(), 0)
	assert_eq(Progression.level(), 1)
	assert_eq(Progression.points(), 0)


func test_nothing_pays_while_held() -> void:
	Progression.hold = true
	Progression.kill("npc")
	QuestNews.push("job_done", "A run")
	assert_eq(Progression.xp(), 0)
	Progression.hold = false


func test_the_cheat_gives_one_level_in_free_roam_only() -> void:
	WorldState.mode = WorldState.FREEPLAY
	Progression.give(150)                      # level 2, part way
	assert_eq(Progression.cheat_level_up(), 3)
	assert_eq(Progression.xp(), Progression.xp_for(3), "exactly to the next level")
	assert_eq(Progression.points(), 2)
	WorldState.mode = WorldState.STORY
	assert_eq(Progression.cheat_level_up(), 3, "a story save earns its levels")
	assert_eq(Progression.points(), 2)


# ---- kills ----------------------------------------------------------------------

func _guard(you: Node3D) -> NpcBody:
	var content = CoreScript.new()
	content.load_from()
	var n := NpcBody.new()
	n.setup(content.get_soldier("gate_guard"), Vector3(0, 0, 0), 0.0, null)
	n.target = you
	add_child_autofree(n)
	return n


func _kill(n: NpcBody, shooter: Node) -> void:
	for i in 100:
		if n.dead:
			return
		n.apply_damage_from(50.0, shooter)


func test_killing_a_guard_is_your_kill() -> void:
	var you := Node3D.new()
	add_child_autofree(you)
	var g := _guard(you)
	_kill(g, you)
	assert_true(g.dead)
	assert_eq(Progression.xp(), 10)


func test_someone_elses_last_hit_is_their_kill() -> void:
	var you := Node3D.new()
	add_child_autofree(you)
	var other := Node3D.new()
	add_child_autofree(other)
	var g := _guard(you)
	g.apply_damage_from(10.0, you)
	_kill(g, other)
	assert_true(g.dead)
	assert_eq(Progression.xp(), 0, "they finished it after you")


func test_a_kill_long_after_your_hit_is_not_yours() -> void:
	var you := Node3D.new()
	add_child_autofree(you)
	var g := _guard(you)
	g.you_hit_ms = 1000
	g.last_hit_you = true
	assert_true(g.killed_by_you(1000 + int(Progression.kill_credit_s() * 1000.0)))
	assert_false(g.killed_by_you(1001 + int(Progression.kill_credit_s() * 1000.0)))
	g.last_hit_you = false
	assert_false(g.killed_by_you(1600), "someone hit it after you")


# ---- on screen ------------------------------------------------------------------

func test_xp_shows_under_the_credits() -> void:
	var t := CreditToast.new()
	add_child_autofree(t)
	t.watch()
	Progression.earn("objective")
	t.watch()
	assert_eq(t.rows.size(), 1)
	assert_eq(t.rows[0].text, "+50 XP")
	assert_eq(t.rows[0].get_theme_color("font_color"), RetroUI.accent)


func test_the_cheat_is_not_xp_on_screen() -> void:
	var t := CreditToast.new()
	add_child_autofree(t)
	t.watch()
	WorldState.mode = WorldState.FREEPLAY
	Progression.cheat_level_up()
	CreditToast.settle()
	t.watch()
	assert_eq(t.rows.size(), 0)


func test_the_hud_shows_the_level_badge() -> void:
	var hud := RetroHud.new()
	add_child_autofree(hud)
	assert_not_null(hud.level_badge)
	Progression.give(150)
	hud.refresh()
	assert_eq(hud.level_badge.level, 2)
	assert_almost_eq(hud.level_badge.frac, 50.0 / 110.0, 0.0001)
	assert_eq(LevelBadge.lit(0.0), 0)
	assert_eq(LevelBadge.lit(1.0), int(LevelBadge.cfg().get("bar_steps", 24)))
