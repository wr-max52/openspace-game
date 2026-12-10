extends GutTest
## Issue #1245: the Undertow's private dance (cantina_kinds/private_dance.gd).
## Checked as data with no scene, as test_station_cantina_layout does: the
## interaction's data passes the kind's check, the room it keeps is a real free
## room with its markers in the bay town, paying the bouncer takes the credits and
## takes the room (its door light red), and stopping frees it again.

const StationFill := preload("res://src/systems/world/station_fill.gd")
const TownBuildings := preload("res://src/systems/world/town_buildings.gd")
const DARK := "dark_station"
const KIND := "res://src/systems/world/cantina_kinds/private_dance.gd"


## The few director helpers the kind calls, with no TownDemo.
class FakeDirector extends RefCounted:
	var demo = null
	var said: Array = []
	var marks := {}
	func player() -> Node3D:
		return null
	func say(_who: String, text: String, _secs := 4.0) -> void:
		said.append(text)
	func pay(price: int) -> bool:
		if WorldState.credits < price:
			return false
		WorldState.credits -= price
		return true
	func regular() -> Node3D:
		return null
	func regular_name() -> String:
		return "Bouncer"
	func marker(id: String) -> Vector3:
		return marks.get(id, Vector3.INF)
	func people() -> Array:
		return []
	func busy() -> bool:
		return false


var _credits := 0


func before_each() -> void:
	_credits = WorldState.credits
	StationHull.set_private_taken(DARK, false)


func after_each() -> void:
	WorldState.credits = _credits
	StationHull.set_private_taken(DARK, false)


func _block() -> Dictionary:
	return StationHull.for_id(DARK).cfg.get("cantina", {})


func _cantina() -> Dictionary:
	return { "id": DARK, "label": "The Undertow", "planet": "port_red", "where": "station", "station": DARK, "block": _block() }


func _kind() -> Array:
	var d := FakeDirector.new()
	var h := StationHull.for_id(DARK)
	var pr := h.private_room()
	var bed: Transform3D = pr.bed
	d.marks = { "private_room_bed": bed.origin, "private_room_dance": pr.dance, "private_room_door": pr.door }
	var k = load(KIND).new()
	k.setup(d, _cantina(), _block().interaction)
	return [k, d]


func test_the_data_passes_check() -> void:
	var data: Dictionary = _block().get("interaction", {})
	assert_eq(str(data.get("kind", "")), "private_dance")
	assert_eq(str((data.get("at", {}) as Dictionary).get("role", "")), "bouncer", "offered by the bouncer who stands there")
	assert_false(data.has("soldier"), "no soldier: the bouncer already stood there is the regular, no new person")
	assert_true((_block().crowd as Dictionary).has("bouncer"), "and the layout stands one")
	assert_eq(load(KIND).check(data, _cantina()), "")
	var bad := data.duplicate(true)
	bad["private_room"] = [0, 1]
	assert_ne(load(KIND).check(bad, _cantina()), "", "a room already taken is refused")


func test_the_kept_room_is_free_and_has_its_markers() -> void:
	var h := StationHull.for_id(DARK)
	var id := h.private_room_id()
	assert_eq(id.size(), 2)
	var bar := h.cantina_bar()
	assert_false((bar.layout.taken as Array).has(id), "not one of the four taken rooms")
	var pr := h.private_room()
	assert_gt(int(pr.num), 0, "it has a door number")
	var bed: Transform3D = pr.bed
	assert_lt(bed.origin.distance_to(pr.dance as Vector3), 4.0, "the dancer in the room")
	assert_gt(bed.basis.z.dot((pr.dance as Vector3) - bed.origin), 0.0, "the bed faces her")
	# Were it a planet's bay town (as the ring station is the ringed giant's), its markers.
	var town := StationHull.town_for("t", { "id": DARK, "station": DARK, "at": [0, 0, 0] }, PlanetSphere.new(1500.0), {})
	var ids: Array = (town.markers as Array).map(func(m): return str(m.id))
	for want in ["private_room_bed", "private_room_dance", "private_room_door"]:
		assert_has(ids, want)


func test_the_fill_makes_its_door_light_switchable() -> void:
	var h := StationHull.for_id(DARK)
	var kit := TownBuildings.new(LookMaterials.new(), null)
	var fill = StationFill.new(kit, h, func(_f): return ShaderMaterial.new())
	var t: Dictionary = h.tower("main")
	var parent := Node3D.new()
	add_child_autofree(parent)
	fill.begin(parent, t, (t.floors as Array).size() - 1)
	while fill._q.size() > 1:
		(fill._q.pop_front() as Callable).call()
	assert_eq(int(fill.counts.get("private_light", 0)), 1, "one light of its own, in the owner's room only")
	var light: Array = parent.get_children().filter(func(n): return str(n.name).begins_with("Fill_private_light"))
	assert_eq(light.size(), 1)
	var mi: MeshInstance3D = light[0]
	var was_mat := mi.material_override
	StationHull.set_private_taken(DARK, true)
	assert_ne(mi.material_override, was_mat, "taken: it changes")
	StationHull.set_private_taken(DARK, false)
	assert_eq(mi.material_override, was_mat, "and back")


func test_paying_takes_credits_and_the_room_and_stopping_frees_it() -> void:
	var got := _kind()
	var k = got[0]
	var d: FakeDirector = got[1]
	var price := int(_block().interaction.price)
	WorldState.credits = price + 5
	var o: Dictionary = k.offer()
	assert_eq(int(o.price), price)
	assert_eq((o.choices as Array).size(), 2)
	assert_true(k.start("yes"), "it begins")
	assert_eq(WorldState.credits, 5, "the price is taken")
	assert_true(k.running())
	assert_true(StationHull.private_taken(DARK), "the room reads taken")
	assert_eq(StationHull.private_light(DARK), "red", "its light red")
	assert_false(d.said.is_empty(), "the bouncer names the room")
	k.stop()
	assert_false(k.running())
	assert_false(StationHull.private_taken(DARK), "freed")
	assert_eq(StationHull.private_light(DARK), "free", "the light back")


func test_no_credits_no_dance() -> void:
	var k = _kind()[0]
	WorldState.credits = 0
	assert_false(k.start("yes"))
	assert_false(StationHull.private_taken(DARK))
	assert_false(k.start("no"))


func test_it_ends_when_time_is_up() -> void:
	var k = _kind()[0]
	WorldState.credits = 1000
	assert_true(k.start("yes"))
	k.tick(float(_block().interaction.walk_s) + 1.0)
	assert_false(k.running(), "nobody came: the room is let go")
	assert_false(StationHull.private_taken(DARK))
