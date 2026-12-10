extends GutTest
## Issue #1245, the "story" kind: Grandfather Ossel in the Lamp House (the
## Pilgrims' Rest on the red world) tells a story for a price and marks its place
## on your map. Headless, AI off: a stand-in director (the real one needs the
## town's look) with the CantinaInteractions helpers the kind calls.

const StoryKind := preload("res://src/systems/world/cantina_kinds/story.gd")


class FakeDirector:
	extends RefCounted
	var demo = null
	var said: Array = []
	var is_busy := false

	func say(who: String, text: String, _secs := 4.0) -> void:
		said.append([who, text])

	func pay(price: int) -> bool:
		if WorldState.credits < price:
			return false
		WorldState.credits -= price
		return true

	func busy() -> bool:
		return is_busy

	func regular() -> Node3D:
		return null

	func regular_name() -> String:
		return "Grandfather Ossel"


func before_each() -> void:
	WorldState.reset()
	GameFlow.reset()


func after_all() -> void:
	WorldState.reset()
	GameFlow.reset()


func _entry() -> Dictionary:
	return CantinaIndex.find("port_red", "pilgrims_rest")


func _kind(d: FakeDirector) -> Object:
	var e := _entry()
	var k = StoryKind.new()
	k.setup(d, e, e.block.interaction)
	return k


func test_the_lamp_house_names_the_story_kind_and_its_data_is_good() -> void:
	var e := _entry()
	assert_false(e.is_empty(), "the Lamp House is a cantina in the index")
	var data: Dictionary = e.block.get("interaction", {})
	assert_eq(str(data.get("kind", "")), "story")
	assert_false(data.has("soldier"), "no new person: the storyteller already sat there is the regular")
	assert_eq(str(data.get("at", {}).get("marker", "")), "storyteller", "he is the person on the storyteller marker")
	assert_true(bool(data.get("talker", false)), "the pay choice goes on his own talk")
	assert_eq(StoryKind.check(data, e), "", "the kind's check passes")
	assert_eq(CantinaInteractions.check(e), "", "the director finds the kind file and it checks out")


func test_every_story_marks_a_real_place() -> void:
	var f := StoryKind.load_file(StoryKind.STORIES)
	var pins := StoryKind.pins_on(str(f.planet))
	assert_false(pins.is_empty(), "the red world's map has pins")
	for s in f.stories:
		assert_true(pins.has(str(s.place)), "%s's place %s is a pin on the map" % [str(s.id), str(s.place)])


func test_paying_tells_an_unheard_story_and_sets_the_waypoint() -> void:
	var d := FakeDirector.new()
	var k = _kind(d)
	var o: Dictionary = k.offer()
	assert_eq((o.choices as Array).size(), 1)
	var price := int(o.price)
	assert_gt(price, 0)
	WorldState.credits = price + 3
	assert_true(k.start(str(o.choices[0].id)), "paid, he tells one")
	assert_eq(WorldState.credits, 3, "the price was taken")
	var stories: Array = StoryKind.load_file(StoryKind.STORIES).stories
	var first: Dictionary = stories[0]
	assert_true(StoryKind.told(str(first.id)), "the story is marked told")
	assert_eq(GlobeMap.waypoint_id(), str(first.place), "the waypoint is the story's place")
	assert_eq(str(WorldState.map_waypoint.get("planet", "")), "port_red")
	assert_true(str(WorldState.map_waypoint.get("target", "")).begins_with("map:"), "a point on the map")
	assert_eq(d.said.size(), 1)
	assert_true(str(d.said[0][1]).begins_with(str(first.text)), "he says the story")
	# the next one is one he has not told yet
	WorldState.credits = price
	assert_true(k.start("story"))
	assert_true(StoryKind.told(str(stories[1].id)), "an unheard story next")
	assert_eq(GlobeMap.waypoint_id(), str(stories[1].place))


func test_too_poor_gets_nothing() -> void:
	var d := FakeDirector.new()
	var k = _kind(d)
	WorldState.credits = 1
	assert_false(k.start("story"), "no money, no story")
	assert_eq(WorldState.credits, 1)
	assert_eq(GlobeMap.waypoint_id(), "", "no waypoint")
	assert_eq(str(d.said[0][1]), str(_entry().block.interaction.lines.poor))
	assert_false(k.start("no"), "an unknown choice does nothing")


class FakeHost:
	extends RefCounted
	var spots: Array = []
	var ended := 0

	func end_talk() -> void:
		ended += 1


class FakeDemo:
	extends RefCounted
	var bar = null


func test_the_pay_choice_joins_his_own_talk() -> void:
	# "talker": true: the director puts the story on the storyteller's own TalkSpot
	# (his AI card) as a keyword, instead of making a second spot for him.
	var e := _entry()
	var demo := FakeDemo.new()
	demo.bar = FakeHost.new()
	var body := Node3D.new()
	add_child_autofree(body)
	var his := TalkSpot.new(null, body, Vector3.ZERO)
	demo.bar.spots.append(his)
	var ci := CantinaInteractions.new()
	add_child_autofree(ci)
	ci.demo = demo
	var k = StoryKind.new()
	var slot := { "cantina": e, "data": e.block.interaction, "kind": k, "regular": null, "spot": null, "placed": true,
		"centre": Vector3.INF, "cooldown_until": 0.0, "choices": [], "near_m": 22.0 }
	ci.slots.append(slot)
	k.setup(ci, e, e.block.interaction)
	assert_true(ci._join_talk(slot, body), "found his talk")
	assert_eq(slot.spot, his, "no second spot: his own")
	var keys: Array = his.shortcuts.call()
	assert_eq(keys.size(), 1)
	assert_eq(str(keys[0].id), "story")
	WorldState.credits = 100
	his.on_shortcut.call("story")
	assert_eq(demo.bar.ended, 1, "the talk ends")
	assert_lt(WorldState.credits, 100, "he was paid")
	assert_ne(GlobeMap.waypoint_id(), "", "and the map points at his story's place")
	assert_eq(ci.running_slot, slot, "the kind ran (the cooldown starts next frame)")
