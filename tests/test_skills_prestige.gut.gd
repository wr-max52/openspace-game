extends GutTest
## Issue #1127: prestige. A full lane (9/9) starts over at 0/9 with a star; each
## star adds a third of every upgrade's top rank for good; about a level's worth
## of XP comes back; three stars at most; saved.


func before_each() -> void:
	WorldState.reset()
	Progression.hold = false
	QuestNews.clear()


func after_each() -> void:
	WorldState.reset()


func _fill(lane_id: String) -> void:
	for up in Progression.lane(lane_id).upgrades:
		WorldState.progress["points"] = Progression.points() + Progression.max_rank()
		for i in Progression.max_rank():
			assert_true(Progression.buy(str(up.id)))


func test_a_full_lane_starts_over_with_a_star() -> void:
	assert_false(Progression.can_prestige("strength"), "0/9")
	WorldState.progress["points"] = 8
	for id in ["thick_hide", "second_wind", "walk_it_off"]:
		Progression.buy(id)
		Progression.buy(id)
	Progression.buy("thick_hide")
	Progression.buy("second_wind")
	assert_eq(Progression.lane_ranks("strength"), 8)
	assert_false(Progression.can_prestige("strength"), "8/9 is not full")
	WorldState.progress["points"] = 1
	Progression.buy("walk_it_off")
	assert_eq(Progression.lane_ranks("strength"), 9)
	assert_true(Progression.can_prestige("strength"))
	var pts := Progression.points()
	assert_true(Progression.prestige("strength"))
	assert_eq(Progression.lane_ranks("strength"), 0, "back to 0/9")
	assert_eq(Progression.stars("strength"), 1)
	assert_eq(Progression.points() - pts, Progression.level() - Progression.level_at(Progression.xp() - Progression.prestige_xp()),
		"no points refunded: only what the XP back levels you to")


func test_a_star_raises_the_base_for_good() -> void:
	_fill("strength")
	Progression.prestige("strength")
	assert_almost_eq(Progression.mult("max_health"), 1.10, 0.001, "one star at 0/3: +10%")
	WorldState.progress["points"] = Progression.points() + 3
	for i in 3:
		Progression.buy("thick_hide")
	assert_almost_eq(Progression.mult("max_health"), 1.40, 0.001, "one star at 3/3: +40%")
	WorldState.progress["stars"]["strength"] = 3
	assert_almost_eq(Progression.mult("max_health"), 1.60, 0.001, "three stars at 3/3: +60%")
	assert_eq(Progression.next_text("second_wind"), "Health back 40% sooner and faster", "1/3 is 10%, plus three stars of 10%")


func test_the_unlock_order_is_kept() -> void:
	_fill("charisma")
	Progression.prestige("charisma")
	WorldState.progress["points"] = 2
	assert_false(Progression.is_open("grease_the_palm"), "upgrade 2 waits on upgrade 1 again")
	assert_true(Progression.buy("know_a_guy"))
	assert_true(Progression.is_open("grease_the_palm"))


func test_xp_back_and_a_banner() -> void:
	_fill("agility")
	var before := Progression.xp()
	var back := Progression.prestige_xp()
	assert_eq(back, Progression.step(Progression.level()), "a level's worth at your level")
	Progression.prestige("agility")
	assert_eq(Progression.xp() - before, back)
	var keys: Array = QuestNews.queue.map(func(b): return str(b.key))
	assert_true(keys.has("prestige"))
	var b: Dictionary = QuestNews.queue[keys.find("prestige")]
	assert_eq(str(b.sub), "Agility: Star 1")
	assert_true(keys.has("level_up"), "the XP back can level you up")


func test_three_stars_at_most() -> void:
	for i in 3:
		_fill("pilot")
		assert_true(Progression.prestige("pilot"))
	assert_eq(Progression.stars("pilot"), 3)
	_fill("pilot")
	assert_false(Progression.can_prestige("pilot"), "no button at 3 stars")
	assert_false(Progression.prestige("pilot"))


func test_the_warning_names_the_lane() -> void:
	assert_eq(Progression.prestige_warning("strength"),
		"Thick Hide, Second Wind and Walk It Off go back to 0/3. You keep a star.")


func test_save_and_load_keep_the_stars() -> void:
	_fill("sneak")
	Progression.prestige("sneak")
	var d := WorldState.to_save()
	WorldState.reset()
	assert_eq(Progression.stars("sneak"), 0)
	WorldState.from_save(JSON.parse_string(JSON.stringify(d)))
	assert_eq(Progression.stars("sneak"), 1)
	assert_eq(Progression.lane_ranks("sneak"), 0)


func test_the_player_page_shows_the_button_and_stars() -> void:
	var panel = load("res://src/ui/dev_settings_panel.gd").new()
	add_child_autofree(panel)
	var page := VBoxContainer.new()
	panel.add_child(page)
	panel._skills_page(page)
	var lane: Dictionary = panel.skill_lanes[0]
	assert_eq(str(lane.id), "strength")
	assert_false(lane.prestige.visible, "not below 9/9")
	assert_false(lane.stars[0].visible)
	_fill("strength")
	panel.refresh_skills()
	assert_true(lane.prestige.visible)
	assert_true(panel.prestige_lane("strength"))
	assert_false(lane.prestige.visible)
	assert_true(lane.stars[0].visible, "one star on the lane")
	assert_false(lane.stars[1].visible)
	assert_eq(panel.skill_cards[0].pips.have, 0)


func test_each_lane_has_its_own_colour() -> void:
	var seen := {}
	for l in Progression.lanes():
		assert_true(Color.html_is_valid(str(l.get("color", ""))), str(l.name) + " has a colour")
		seen[str(l.color)] = true
	assert_eq(seen.size(), 6, "six different colours")
	var panel = load("res://src/ui/dev_settings_panel.gd").new()
	add_child_autofree(panel)
	var page := VBoxContainer.new()
	panel.add_child(page)
	panel._skills_page(page)
	var pilot := Color.html(str(Progression.lane("pilot").color))
	var card: Dictionary = panel.skill_cards[12]
	assert_eq(str(card.id), "punch_it")
	assert_eq(card.button.get_theme_color("icon_normal_color"), pilot, "the icon in the lane's colour")
	assert_eq(card.button.get_theme_color("font_color"), pilot, "and its name")
	assert_eq(card.pips.ink, pilot, "and its pips")
	assert_eq(panel.skill_lanes[4].stars[0].modulate, pilot, "and its stars")
