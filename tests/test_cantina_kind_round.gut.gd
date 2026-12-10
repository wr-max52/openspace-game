extends GutTest
## Issue #1245: the 'round' cantina kind (the home port's jazz club). Its data
## checks out; paying takes the credits and a rumour becomes known (one you had
## not heard); too poor does nothing; the director's cooldown holds the offer.

const KIND := "res://src/systems/world/cantina_kinds/round.gd"


## The real director with its lines caught instead of shown.
class Dir extends CantinaInteractions:
	var said: Array = []
	func say(_who: String, text: String, _secs := 4.0) -> void:
		said.append(text)


var _credits := 0
var _flags := {}


func before_each() -> void:
	_credits = WorldState.credits
	_flags = WorldState.flags.duplicate()
	WorldState.flags = {}


func after_each() -> void:
	WorldState.credits = _credits
	WorldState.flags = _flags


## The home club's cantina entry (the one that names the round).
func _club() -> Dictionary:
	for e in CantinaIndex.on_planet("port_desert"):
		if str((e.block as Dictionary).get("interaction", {}).get("kind", "")) == "round":
			return e
	return {}


## A director with the club's slot on it, as setup() would make it.
func _dir(e: Dictionary) -> Dir:
	var d := Dir.new()
	add_child_autofree(d)
	var data: Dictionary = e.block.interaction
	var kind = CantinaInteractions.kind_script("round").new()
	var slot := { "cantina": e, "data": data, "kind": kind, "regular": null, "spot": null, "placed": true,
		"centre": Vector3.INF, "cooldown_until": 0.0, "choices": [], "near_m": 22.0 }
	d.slots.append(slot)
	d._cur = slot
	kind.setup(d, e, data)
	return d


func test_the_home_club_names_a_round_and_its_data_checks() -> void:
	var e := _club()
	assert_false(e.is_empty(), "the home port's cantina names the round")
	if e.is_empty():
		return
	assert_eq(CantinaInteractions.check(e), "", "the round's data is good")
	assert_eq(str(e.block.interaction.soldier), "local_patron", "an existing patron profile")
	for layout: String in ["port_square", "port_round"]:
		var t: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/core/towns/%s.json" % layout))
		var found := (t.markers as Array).filter(func(m): return str(m.id) == "round_regular")
		assert_eq(found.size(), 1, "%s has the regular's stool" % layout)
		if found.size() == 1:
			assert_eq(str(found[0].role), "waypoint", "nobody else is stood there")


func test_check_catches_bad_data() -> void:
	var sc := CantinaInteractions.kind_script("round")
	assert_ne(str(sc.call("check", {}, {})), "", "nothing")
	var e := _club()
	if e.is_empty():
		return
	var bad: Dictionary = e.block.interaction.duplicate(true)
	bad.lines.rumor = "no slot"
	assert_ne(str(sc.call("check", bad, e)), "", "a rumor line with no %s")
	bad = e.block.interaction.duplicate(true)
	bad.price = 0
	assert_ne(str(sc.call("check", bad, e)), "", "a free round")


func test_paying_takes_the_credits_and_a_rumour_becomes_known() -> void:
	var e := _club()
	if e.is_empty():
		fail_test("no round cantina")
		return
	var d := _dir(e)
	var s: Dictionary = d.slots[0]
	var price := int(e.block.interaction.price)
	WorldState.credits = price + 5
	d.offer_for(s)
	assert_true((s.choices as Array).any(func(c): return str(c.id) == "round"), "the round is offered")
	var want: Dictionary = s.kind.pick_rumor()
	assert_false(want.is_empty(), "something true to tell")
	assert_true(d.choose(s, "round"), "the round is bought")
	assert_eq(WorldState.credits, 5, "the price is taken")
	assert_true(WorldState.has_flag(s.kind.HEARD + str(want.id)), "the rumour is marked known")
	assert_string_contains(str(d.said[-1]), str(want.text), "the regular tells it")
	assert_true(d.busy(), "the round holds the room a moment")
	var next: Dictionary = s.kind.pick_rumor()
	assert_ne(str(next.get("id", "")), str(want.id), "next time, one you have not heard comes first")


func test_too_poor_does_nothing() -> void:
	var e := _club()
	if e.is_empty():
		fail_test("no round cantina")
		return
	var d := _dir(e)
	var s: Dictionary = d.slots[0]
	WorldState.credits = int(e.block.interaction.price) - 1
	var before := WorldState.credits
	assert_false(d.choose(s, "round"), "not bought")
	assert_eq(WorldState.credits, before, "nothing taken")
	assert_true(WorldState.flags.is_empty(), "no rumour known")
	assert_eq(str(d.said[-1]), str(e.block.interaction.lines.poor), "the poor line")
	assert_false(d.busy(), "nothing running")


func test_the_cooldown_holds_the_offer() -> void:
	var e := _club()
	if e.is_empty():
		fail_test("no round cantina")
		return
	var d := _dir(e)
	var s: Dictionary = d.slots[0]
	WorldState.credits = int(e.block.interaction.price) * 3
	assert_true(d.choose(s, "round"))
	s.kind.tick(60.0)
	assert_false(s.kind.running(), "the round is over")
	d._finished(s)
	var o: Dictionary = d.offer_for(s)
	assert_eq(str(o.say), str(e.block.interaction.lines.later), "come back later")
	assert_true((s.choices as Array).is_empty(), "nothing to buy while it cools")
