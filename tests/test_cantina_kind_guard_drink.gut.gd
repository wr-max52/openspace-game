extends GutTest
## Issue #1245: buy a guard a drink (the Wreck Room, AZ-406). Its data checks; with
## the alarm up and a hot speeder, paying takes the credits, stands the alarm down
## and cools the speeder (the one you ride and the kept fit in the save); then the
## cantina waits its cooldown. Clean, he takes nothing.
##
## The director (CantinaInteractions) is only made with the look on, so this makes
## one by hand over a headless home town (it has a garrison and gate speeders: the
## kind works wherever there is a garrison) and gives it the Wreck Room's slot.

const TownDemo := preload("res://scenes/town_demo.gd")
const Kind := preload("res://src/systems/world/cantina_kinds/guard_drink.gd")
const CityHeatScript := preload("res://src/systems/world/city_heat.gd")


func before_each() -> void:
	WorldState.reset()


func after_each() -> void:
	WorldState.reset()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _entry() -> Dictionary:
	for e in CantinaIndex.on_planet("scatter_field"):
		var d = (e.block as Dictionary).get("interaction", {})
		if d is Dictionary and str(d.get("kind", "")) == "guard_drink":
			return e
	return {}


func _town() -> Node:
	var t = TownDemo.new()
	t.use_look = false
	add_child_autofree(t)
	for i in 600:
		if t.garrison != null and not t.gate_speeders.is_empty():
			break
		await wait_physics_frames(1)
	return t


## The director by hand, and the Wreck Room's slot in it (stood already, far away,
## so its scan never stands anyone or counts you in it).
func _director(t) -> Array:
	var d := CantinaInteractions.new()
	d.demo = t
	add_child_autofree(d)
	var e := _entry()
	var data: Dictionary = e.block.interaction
	var k = Kind.new()
	var slot := { "cantina": e, "data": data, "kind": k, "regular": null, "spot": null, "placed": true,
		"centre": Vector3(1e6, 0, 1e6), "cooldown_until": 0.0, "choices": [], "near_m": 22.0 }
	d.slots.append(slot)
	k.setup(d, e, data)
	return [d, slot, k]


func test_the_wreck_room_names_the_kind_and_it_checks() -> void:
	var e := _entry()
	assert_false(e.is_empty(), "the Wreck Room's block names a guard_drink interaction")
	assert_eq(str(e.get("planet", "")), "scatter_field", "on AZ-406")
	assert_eq(CantinaInteractions.check(e), "", "its data passes the kind's check")
	assert_eq(Kind.check(e.block.interaction, e), "", "and the kind's own")
	var no_price: Dictionary = (e.block.interaction as Dictionary).duplicate(true)
	no_price.erase("price")
	assert_ne(Kind.check(no_price, e), "", "no price is refused")
	assert_true(FileAccess.file_exists("res://content/core/soldiers/%s.json" % str(e.block.interaction.soldier)),
		"the regular is an existing off-duty profile")


func test_paying_stands_the_alarm_down_and_cools_the_speeder() -> void:
	var t = await _town()
	var parts := _director(t)
	var d: CantinaInteractions = parts[0]
	var slot: Dictionary = parts[1]
	var k = parts[2]
	var g: Garrison = t.garrison
	var s: SpeederNode = t.gate_speeders[0]
	# A hot speeder you are on, a kept fit marked hot in the save, and the alarm up.
	t._player.global_position = s.model.position + Vector3(1.5, 0.5, 0)
	await wait_physics_frames(2)
	s.mount()
	await wait_physics_frames(2)
	assert_eq(t._player.vehicle, s, "riding the speeder")
	CityHeatScript.set_hot(s, true)
	var kept := SpeederUpgrades.new_fit("")
	kept["hot"] = true
	WorldState.speeder_fits.append(kept)
	g._raise("speeder_stolen", s.model.position)
	assert_true(g.alarm.active(), "the alarm is up")
	assert_true(k.hot(), "there is heat to clear")
	var price := int(slot.data.price)
	WorldState.credits = price + 10
	d.offer_for(slot)
	assert_has((slot.choices as Array).map(func(c): return str(c.id)), "yes", "he offers")
	d.choose(slot, "yes")
	assert_eq(WorldState.credits, 10, "the round is paid for")
	assert_false(g.alarm.active(), "the alarm is down")
	assert_false(bool(s.get_meta("hot", false)), "the speeder is not hot")
	assert_false(bool(WorldState.speeder_fits[-1].get("hot", false)), "nor the kept one in the save")
	assert_false(k.hot(), "nothing left to clear")
	await wait_physics_frames(3)
	assert_gt(float(slot.cooldown_until), d.clock, "the cantina waits its cooldown")
	assert_eq(str(d.offer_for(slot).get("say", "")), str(slot.data.lines.later), "and says so")


func test_clean_costs_nothing() -> void:
	var t = await _town()
	var parts := _director(t)
	var d: CantinaInteractions = parts[0]
	var slot: Dictionary = parts[1]
	var k = parts[2]
	if t.garrison.alarm.active():
		t.garrison.forgive_player()
	assert_false(k.hot(), "no alarm, no hot speeder")
	WorldState.credits = 500
	var o: Dictionary = k.offer()
	assert_eq(str(o.line), str(slot.data.lines.clean), "he says you're clean")
	assert_false((o.choices as Array).any(func(c): return str(c.id) == "yes"), "and offers nothing to buy")
	assert_false(d.choose(slot, "yes"), "nothing starts")
	assert_eq(WorldState.credits, 500, "no charge")
	assert_eq(k.cleared, 0)


func test_too_poor_is_refused() -> void:
	var t = await _town()
	var parts := _director(t)
	var d: CantinaInteractions = parts[0]
	var slot: Dictionary = parts[1]
	t.garrison._raise("speeder_stolen", Vector3.ZERO)
	WorldState.credits = 1
	assert_false(d.choose(slot, "yes"), "nothing starts")
	assert_eq(WorldState.credits, 1, "nothing taken")
	assert_true(t.garrison.alarm.active(), "the alarm stays up")
