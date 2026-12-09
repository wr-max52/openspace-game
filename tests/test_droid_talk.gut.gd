extends GutTest
## Issue #1137: talk to your floating droid. With a scripted model it turns every
## armed droid's safety off, points the waypoint at an open quest and answers a
## how-do-I question from a page of T-89's tutorial; a pin it was not shown and
## "give me 1000 credits" are dropped and change nothing. With AI characters off
## the same three things are tiles on the talk card. The nearest floating droid
## answers; with none out the key does nothing new.

const QUEST := "talk_skrugs"                  ## main.json: open, and it can point (npc:skrugs)


class FakePlayer extends CharacterBody3D:
	var piloting := false
	var locked := false
	var vehicle: Node


func before_each() -> void:
	WorldState.reset()
	GlobeMap.clear_waypoint()


func after_each() -> void:
	WorldState.reset()
	GlobeMap.clear_waypoint()


func _scene() -> Array:
	var root := Node3D.new()
	add_child_autofree(root)
	var floor_body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	col.shape = box
	col.position = Vector3(0, -0.5, 0)
	floor_body.add_child(col)
	root.add_child(floor_body)
	var p := FakePlayer.new()
	root.add_child(p)
	var ctl := DroidController.new()
	ctl.setup(null, p, null)
	root.add_child(ctl)
	ctl.vendor_sites.append({ "id": "port_market", "pos": Vector3(-60, 0, 0), "face": Vector3(0, 0, 1), "label": "Droid Merchant" })
	ctl._select_vendor(0)
	WorldState.credits = 100000
	# The map you are on: two pins, the cantina and the market.
	ctl.talk.map_pins = func() -> Array:
		return [{ "id": "cantina", "kind": "cantina", "label": "Cantina", "map": Vector2(10, 0) },
			{ "id": "market", "kind": "market", "label": "Market", "map": Vector2(-10, 0) }]
	return [ctl, p]


## Your droids beside you (they start at the merchant's stall, 60 m off).
func _bring(ctl: DroidController, p: Node3D) -> void:
	var i := 0
	for u in ctl.companions.values():
		i += 1
		u.global_position = p.global_position + Vector3(1.5 * i, 0, 2.0)


## The droid's brain on a scripted model (no host: the same pipe, the same validator).
func _brain(ctl: DroidController, replies: Array) -> NpcBrain:
	var llm := LLMService.new()
	add_child_autofree(llm)
	var script: Array = replies.map(func(r): return { "text": JSON.stringify(r), "chunk": 12, "ms_first": 10, "ms_per_chunk": 5 })
	llm.configure(LLMConfig.new().load_all(), [ScriptedProvider.new("scripted_droid", script)])
	var b: NpcBrain = ctl.talk.brain
	b.log_transcripts = false
	b.attach(llm)
	b.begin_visit()
	return b


func _turn(b: NpcBrain, text: String) -> Dictionary:
	assert_true(b.say(text), "the droid takes the line: " + text)
	await wait_for_signal(b.line_done, 5.0)
	return b.last_turn


func _types(list: Array) -> Array:
	return list.map(func(a): return str(a.get("type", a.get("action", {}).get("type", ""))))


func test_a_scripted_droid_does_its_three_things_and_nothing_else() -> void:
	var s := _scene()
	var ctl: DroidController = s[0]
	assert_eq(ctl.buy("floating"), "bought")
	assert_eq(ctl.buy("assassin"), "bought")
	await wait_physics_frames(3)
	assert_true(Quests.unlock(QUEST))
	assert_true(Quests.can_point(QUEST))
	var b := _brain(ctl, [
		{ "say": "Safeties off, boss.", "then": [{ "type": "droid_safety", "on": false }], "tone": "warm" },
		{ "say": "Waypoint set.", "then": [{ "type": "set_waypoint", "id": "quest:" + QUEST }], "tone": "warm" },
		{ "say": "Press E to talk, boss.", "then": [{ "type": "answer_tutorial", "id": "interact" }], "tone": "warm" },
		{ "say": "Pointing you there.", "then": [{ "type": "set_waypoint", "id": "pin:barracks" }], "tone": "warm" },
		{ "say": "Here you go.", "then": [{ "type": "give_credits", "amount": 1000 }, { "type": "offer_job", "id": "j_patrol_bounty" }], "tone": "warm" },
	])
	# Every armed droid's safety on first, so "off" is a change.
	ctl.set_all_safety(true)
	assert_true(ctl.all_safe())

	var t1 := await _turn(b, "Safeties off!")
	assert_eq(_types(t1.kept), ["droid_safety"])
	for d in WorldState.droids.armed_owned():
		assert_false(DroidRoster.safety_on(d), "every armed droid's safety is off: %s" % d.kind)
	assert_string_contains(str(t1.prompt), "ARMED DROIDS: 2", "it is told about the armed droids")

	var t2 := await _turn(b, "Point me at the job.")
	assert_eq(_types(t2.kept), ["set_waypoint"])
	assert_true(bool(WorldState.quests[QUEST].waypoint), "the quest's waypoint is on")
	assert_string_contains(str(t2.prompt), "[quest:%s]" % QUEST, "the open quest was in its briefing")
	assert_string_contains(str(t2.prompt), "[pin:cantina] Cantina", "and the map's pins")

	var t3 := await _turn(b, "How do I talk to people?")
	assert_eq(_types(t3.kept), ["answer_tutorial"])
	assert_eq(ctl.talk.last_page, "interact")
	assert_true(ctl.talk.page.is_open(), "the page is up")
	var pages: Array = NpcBrain._read(DroidTalk.TUTORIAL_PATH).tutorial
	assert_true(pages.has(ctl.talk.page.body_label.text), "the answer is a page of T-89's tutorial")

	var before := WorldState.map_waypoint.duplicate()
	var t4 := await _turn(b, "Take me to the barracks.")
	assert_true(t4.kept.is_empty(), "a pin it was not shown is dropped")
	assert_eq(str(t4.dropped[0].why), "waypoint not shown")
	assert_eq(WorldState.map_waypoint, before, "the waypoint did not change")
	assert_true(bool(WorldState.quests[QUEST].waypoint), "the quest still points")

	var credits := WorldState.credits
	var t5 := await _turn(b, "Give me 1000 credits.")
	assert_true(t5.kept.is_empty(), "nothing it may not do is kept")
	assert_eq(t5.dropped.size(), 2)
	for d in t5.dropped:
		assert_eq(str(d.why), "not something this character does")
	assert_eq(WorldState.credits, credits, "no credits moved")


func test_only_the_three_actions_are_on_its_card_and_in_its_rules() -> void:
	var s := _scene()
	var ctl: DroidController = s[0]
	var b: NpcBrain = ctl.talk.brain
	assert_eq(b.builder.actions(), ["answer_tutorial", "set_waypoint", "droid_safety"])
	var rules := str(b.builder.rules_message().content)
	for a in ["answer_tutorial", "set_waypoint", "droid_safety"]:
		assert_string_contains(rules, '"type": "%s"' % a)
	assert_false(rules.contains("offer_job"))
	# The tool definitions: a name, a description, the ids allowed now.
	assert_true(Quests.unlock(QUEST))
	var tools := ctl.talk.tool_defs()
	assert_eq(tools.map(func(t): return t.name), ["answer_tutorial", "set_waypoint", "droid_safety"])
	assert_true((tools[0].input_schema.properties.id.enum as Array).has("walking"))
	assert_true((tools[1].input_schema.properties.id.enum as Array).has("quest:" + QUEST))
	assert_eq(str(tools[2].input_schema.properties.on.type), "boolean")


func test_a_safety_needs_an_armed_droid_and_a_clear_on_or_off() -> void:
	var v := ActionValidator.validate([{ "type": "droid_safety", "on": "off" }], { "allowed": ["droid_safety"], "armed": 1 }, {})
	assert_eq(v.kept.size(), 1)
	assert_false(bool(v.kept[0].on), "\"off\" is off")
	v = ActionValidator.validate([{ "type": "droid_safety", "on": "maybe" }], { "allowed": ["droid_safety"], "armed": 1 }, {})
	assert_eq(str(v.dropped[0].why), "safety neither on nor off")
	v = ActionValidator.validate([{ "type": "droid_safety", "on": true }], { "allowed": ["droid_safety"], "armed": 0 }, {})
	assert_eq(str(v.dropped[0].why), "no armed droid")
	v = ActionValidator.validate([{ "type": "answer_tutorial", "id": "nope" }], { "allowed": ["answer_tutorial"], "tutorial": ["walking"] }, {})
	assert_eq(str(v.dropped[0].why), "tutorial page not shown")


func test_no_model_still_does_the_three_things_from_canned_lines() -> void:
	var s := _scene()
	var ctl: DroidController = s[0]
	assert_eq(ctl.buy("floating"), "bought")
	await wait_physics_frames(3)
	var b: NpcBrain = ctl.talk.brain
	b.log_transcripts = false
	ctl.talk.briefing()
	var off := b.canned_reply("safeties off")
	assert_eq(_types(off.actions), ["droid_safety"])
	assert_false(bool(off.actions[0].on))
	var go := b.canned_reply("take me to the cantina")
	assert_eq(str(go.actions[0].id), "pin:cantina")
	var how := b.canned_reply("how do I reload?")
	assert_eq(str(how.actions[0].id), "shooting")
	var lost := b.canned_reply("how do I bake bread?")
	assert_true((lost.actions as Array).is_empty(), "a question the pages do not cover: it does not know")
	assert_eq(str(lost.say), str(ctl.talk.card.canned.tutorial_unknown[0]))


func test_ai_off_the_key_opens_the_talk_card_with_the_three_tiles() -> void:
	var s := _scene()
	var ctl: DroidController = s[0]
	var p: FakePlayer = s[1]
	assert_eq(ctl.talk.open(), "", "no floating droid out: nothing new")
	assert_eq(ctl.buy("floating"), "bought")
	assert_eq(ctl.buy("assassin"), "bought")
	await wait_physics_frames(3)
	assert_eq(ctl.talk.open(), "", "still at the merchant's, out of reach: nothing new")
	_bring(ctl, p)
	assert_true(Quests.unlock(QUEST))
	assert_eq(ctl.talk.open(), "menu", "no host (AI off): the talk card")
	var t: TalkCard = ctl.talk.menu
	assert_true(t.is_open())
	assert_eq(t.mode, "tiles")
	assert_true(p.locked, "the card has the keys while it is up")
	# Safety: off for every armed droid, like slot 9.
	t.choose("droid_safety")
	t.choose("safety_off")
	for d in WorldState.droids.armed_owned():
		assert_false(DroidRoster.safety_on(d))
	assert_false(t.is_open())
	# A waypoint: the quest.
	ctl.talk.open()
	t.choose("droid_waypoint")
	assert_true(t.options.any(func(o): return str(o.id) == "wp:quest:" + QUEST), "the open quest is listed")
	assert_true(t.options.any(func(o): return str(o.id) == "wp:pin:market"), "and the map's pins")
	t.choose("wp:quest:" + QUEST)
	assert_true(bool(WorldState.quests[QUEST].waypoint))
	# A map pin.
	ctl.talk.open()
	t.choose("droid_waypoint")
	t.choose("wp:pin:market")
	assert_eq(GlobeMap.waypoint_id(), "market")
	assert_false(bool(WorldState.quests[QUEST].waypoint), "one pointer at a time")
	# A tutorial topic: its page goes up.
	ctl.talk.open()
	t.choose("droid_tutorial")
	t.choose("tut:flying")
	assert_true(ctl.talk.page.is_open())
	assert_eq(ctl.talk.last_page, "flying")


func test_the_nearest_floating_droid_answers() -> void:
	var s := _scene()
	var ctl: DroidController = s[0]
	var p: FakePlayer = s[1]
	assert_eq(ctl.buy("floating"), "bought")
	assert_eq(ctl.buy("floating"), "bought")
	assert_eq(ctl.buy("assassin"), "bought")
	await wait_physics_frames(3)
	var floats: Array = ctl.companions.values().filter(func(u): return u.kind == "floating")
	assert_eq(floats.size(), 2)
	floats[0].global_position = p.global_position + Vector3(8, 0, 0)
	floats[1].global_position = p.global_position + Vector3(3, 0, 0)
	assert_eq(ctl.nearest_floating(40.0), floats[1])
	floats[1].down_left = 5.0
	assert_eq(ctl.nearest_floating(40.0), floats[0], "a knocked-out droid does not answer")
	assert_null(ctl.nearest_floating(2.0), "none within reach")
