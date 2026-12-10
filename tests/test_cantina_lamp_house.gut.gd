extends GutTest
## Issue #1229: the Pilgrims' Rest's cantina is the Lamp House, the hall-and-dome
## plan (content/core/cantinas/lamp_house.json): a low stone hall joined through
## an open arch to a round story room, a roof terrace up an outside stair, on
## the plot the medium box had. Its layout validates rule for rule, the markers
## the rest of the game looks for keep their ids, the storyteller stands in the
## round room and can be walked to from the door, three lamp dancers stand on
## the dais, five quiet party-goers fill the gaps, nothing else in the town
## moved, and what the look draws shares no plane (render rule 7b).

const TownLayout := preload("res://src/systems/world/town_layout.gd")
const CantinaPlan := preload("res://src/systems/planets/cantina_plan.gd")
const CantinaPlanLook := preload("res://src/systems/world/cantina_plan_look.gd")
const RingWall := preload("res://src/systems/world/ring_wall.gd")
const Kit := preload("res://src/systems/world/town_buildings.gd")
const SameLevel := preload("res://tests/same_level.gd")
const CoreScript := preload("res://src/systems/dataload/core_content.gd")
const KEPT := ["cantina_door", "bar_front", "cantina_owner"]

var st: Dictionary
var place: Dictionary
var lay: Dictionary
var cc


func before_all() -> void:
	cc = CoreScript.new()
	cc.load_from()
	st = PlanetGen.build("port_red", cc).cfg.settlements
	for p in st.places:
		if str(p.id) == "pilgrims_rest":
			place = p
	lay = SettlementGen.layout(place, st)


func _marker(l: Dictionary, id: String) -> Dictionary:
	for m in l.markers:
		if str(m.id) == id:
			return m
	return {}


func _box(l: Dictionary, id: String) -> Dictionary:
	for b in l.boxes:
		if str(b.id) == id:
			return b
	return {}


func _xz(m: Dictionary) -> Vector2:
	return Vector2(float(m.pos[0]), float(m.pos[2]))


## Is the marker inside the box's footprint (its circle, for a round one) with
## its feet on the box's top?
func _on_top(m: Dictionary, b: Dictionary) -> bool:
	if b.is_empty() or absf(float(b.max[1]) - float(m.pos[1])) > 0.05:
		return false
	var p := _xz(m)
	if str(b.get("shape", "")) == "round":
		var c := Vector2((float(b.min[0]) + float(b.max[0])) * 0.5, (float(b.min[2]) + float(b.max[2])) * 0.5)
		return p.distance_to(c) <= (float(b.max[0]) - float(b.min[0])) * 0.5
	return p.x >= float(b.min[0]) and p.x <= float(b.max[0]) and p.y >= float(b.min[2]) and p.y <= float(b.max[2])


## Can someone 0.35 m wide walk the straight line from `a` to `b` on the ground?
## Every wall, counter, table and solid that stands on the ground, and every
## piece of a round wall, is in the way.
func _clear(a: Vector2, b: Vector2) -> String:
	var n := maxi(2, int(a.distance_to(b) / 0.1))
	for i in n + 1:
		var q := a.lerp(b, float(i) / n)
		for bx in lay.boxes:
			if float(bx.min[1]) > 0.3:
				continue
			if str(bx.kind) == "ring":
				if RingWall.distance(bx, q.x, q.y) < 0.35:
					return str(bx.id)
			elif str(bx.kind) in ["wall", "solid", "cover", "counter"]:
				var dx := maxf(maxf(float(bx.min[0]) - q.x, q.x - float(bx.max[0])), 0.0)
				var dz := maxf(maxf(float(bx.min[2]) - q.y, q.y - float(bx.max[2])), 0.0)
				if Vector2(dx, dz).length() < 0.35:
					return str(bx.id)
	return ""


func test_the_pilgrims_rest_s_cantina_is_the_lamp_house_and_validates() -> void:
	assert_eq(str(lay.get("cantina", {}).get("plan", "")), "lamp_house")
	var t := TownLayout.new()
	t.load_from_dict(lay)
	var errs: Array = t.validate()
	assert_eq(errs.size(), 0, str(errs.slice(0, 6)))
	var room := _box(lay, "cantina_story_room")
	assert_eq(str(room.get("kind", "")), "ring", "a round story room")
	assert_lt(float(_box(lay, "cantina_wall_w").max[1]), 5.0, "a low hall")
	var cells: Array = lay.boxes.filter(func(b): return str(b.id).begins_with("cantina_cell_"))
	assert_eq(cells.size(), 3, "three pilgrim cells")
	var roof := _box(lay, "cantina_roof_hall")
	assert_true(cells.all(func(b): return str(b.kind) == "solid" and is_equal_approx(float(b.min[1]), float(roof.max[1]))), "solid, on the roof")
	var stair := _box(lay, "cantina_stair")
	assert_eq(str(stair.get("kind", "")), "ramp", "an outside stair")
	assert_lt(rad_to_deg(atan2(float(stair.max[1]), float(stair.max[0]) - float(stair.min[0]))), 35.0, "a slope you can walk")
	assert_almost_eq(float(_box(lay, "cantina_stair_landing").max[1]), float(roof.max[1]), 0.05, "up to the terrace")
	assert_true(lay.markers.filter(func(m): return m.has("prop")).is_empty(), "no band: the storyteller is the act")


func test_the_markers_the_game_looks_for_keep_their_ids() -> void:
	for id in KEPT:
		assert_false(_marker(lay, id).is_empty(), id)
	assert_eq(str(_box(lay, "bar_counter").get("kind", "")), "counter")
	assert_true(bool(_box(lay, "cantina_stage").get("standable", false)), "the dais")
	assert_eq(str(_marker(lay, "cantina_owner").soldier), "pilgrim_barkeep", "the barkeep, as before")
	assert_eq(lay.markers.filter(func(m): return str(m.id).begins_with("patron_")).size(), 2, "two patrons, as before")
	assert_true(_marker(lay, "storyteller_seat").is_empty(), "the seat is the storyteller's, not a marker of its own")


func test_the_storyteller_is_in_the_round_room_and_reachable_from_the_door() -> void:
	var teller := _marker(lay, "storyteller")
	assert_eq(str(teller.get("soldier", "")), "pilgrim_storyteller")
	var room := RingWall.info(_box(lay, "cantina_story_room"))
	var c := Vector2(room.c.x, room.c.z)
	assert_lt(_xz(teller).distance_to(c), float(room.ri) - 0.6, "inside the round wall")
	for id in ["patron_1", "patron_2"]:
		assert_lt(_xz(_marker(lay, id)).distance_to(c), float(room.ri) - 0.6, id + " listens in the round room")
		assert_gt(_xz(_marker(lay, id)).distance_to(_xz(teller)), 1.0, id + " is not on top of him")
	# Faces the fire in the room's middle.
	assert_lt(Vector2(float(teller.face[0]), float(teller.face[2])).distance_to(c), 0.5, "facing the fire")
	# The way in: the door marker, through the doorway, across the hall, through the
	# arch (the ring's gap), round the fire bowl, to within his reach.
	var plan: Dictionary = CantinaPlan.read("lamp_house")
	var o := Vector2(float(lay.cantina.at[0]), float(lay.cantina.at[1]))
	var arch: Dictionary = (plan.doors as Array).filter(func(d): return str(d.id) == "story")[0]
	var au := float(arch.at[0])
	var way: Array = [_xz(_marker(lay, "cantina_door")), o + Vector2(19.6, 0.0), o + Vector2(au, 0.6), o + Vector2(au, 3.4),
		o + Vector2(au + 1.4, 4.4), o + Vector2(au + 1.4, 6.6), _xz(teller) + Vector2(1.0, -0.4)]
	for i in range(1, way.size()):
		assert_eq(_clear(way[i - 1], way[i]), "", "leg %d of the way to the storyteller" % i)
	assert_lt((way[-1] as Vector2).distance_to(_xz(teller)), float(place.storyteller.reach), "close enough to talk")
	# And a wall is a wall: straight through the round wall is not a way.
	assert_ne(_clear(o + Vector2(au + 3.0, 0.6), _xz(teller)), "", "not through the wall")


func test_three_lamp_dancers_stand_on_the_dais() -> void:
	var dancers: Array = lay.markers.filter(func(m): return str(m.id).begins_with("cantina_dancer"))
	assert_eq(dancers.size(), 3)
	var dais := _box(lay, "cantina_stage")
	for m in dancers:
		assert_true(_on_top(m, dais), "%s is on the dais" % m.id)
		assert_eq(str(m.soldier), "dancer_pilgrim", "%s is a lamp dancer" % m.id)
	assert_lt(float(dais.max[1]), 0.5, "a low dais")
	assert_lte(float(cc.soldiers.dancer_pilgrim.bpm), 100.0, "slow")


func test_five_quiet_party_goers_fill_the_gaps() -> void:
	var party: Array = lay.markers.filter(func(m): return str(m.id).begins_with("cantina_party_"))
	assert_between(party.size(), 3, 5)
	var others: Array = lay.markers.filter(func(m): return str(m.id) in ["storyteller", "cantina_owner", "patron_1", "patron_2"] or str(m.id).begins_with("cantina_dancer"))
	var on_roof := 0
	for m in party:
		assert_eq(str(m.soldier), "pilgrim_raver", "%s is one of the town's own" % m.id)
		assert_false(_on_top(m, _box(lay, "cantina_stage")), "%s is off the dais" % m.id)
		for x in others:
			if absf(float(x.pos[1]) - float(m.pos[1])) < 1.0:
				assert_gt(_xz(m).distance_to(_xz(x)), 1.5, "%s is not where %s is" % [m.id, x.id])
		if _on_top(m, _box(lay, "cantina_roof_hall")):
			on_roof += 1
	assert_eq(on_roof, 2, "two on the terrace")
	var raver: Dictionary = cc.soldiers.get("pilgrim_raver", {})
	assert_eq(str(raver.get("base", "")), "local_raver", "the raver's dance, which the game already has")
	assert_eq(str(raver.get("archetype", "")), "pilgrim_folk", "in a look the town already has")
	assert_lt(float(raver.get("groove", 1.0)), 0.5, "quietly")


func test_the_building_stays_on_the_plot_the_box_had() -> void:
	var plain: Dictionary = place.duplicate(true)
	for k in ["cantina_build", "dancer"]:
		plain.erase(k)
	var was := SettlementGen.layout(plain, st)
	var zone := func(l: Dictionary) -> Dictionary:
		for z in l.zones:
			if str(z.id) == "cantina":
				return z
		return {}
	assert_eq(zone.call(lay), zone.call(was), "the same cantina zone")
	var door: Array = _marker(lay, "cantina_door").pos
	var door_was: Array = _marker(was, "cantina_door").pos
	assert_eq(Vector3(door[0], door[1], door[2]), Vector3(door_was[0], door_was[1], door_was[2]), "the door where it was")
	# Nothing else in the town moved: every box, marker and route that is not the cantina's.
	var rest := func(l: Dictionary) -> Array:
		var out: Array = []
		for b in l.boxes:
			if str(b.zone) != "cantina":
				out.append(b)
		for m in l.markers:
			if not (str(m.id) in KEPT or str(m.id) == "storyteller" or str(m.id).begins_with("patron_") or str(m.id).begins_with("cantina_dancer") or str(m.id).begins_with("cantina_party")):
				out.append(m)
		return out + (l.routes as Array)
	assert_eq(JSON.stringify(rest.call(lay)), JSON.stringify(rest.call(was)))
	assert_true(CantinaPlan.fits(CantinaPlan.read("lamp_house"), 22.0, 18.0))


func test_what_the_look_draws_shares_no_plane() -> void:
	var mats := LookMaterials.new()
	var kit = Kit.new(mats, null)
	var res: Dictionary = CantinaPlanLook.dress(kit, mats, lay, mats.plaster(0.0, -1000.0))
	assert_eq((res.lights as Array).size(), 3, "one real light a room (the hall, the story room) and one for the terrace: the rest are glows")
	var root := Node3D.new()
	Kit.audit = []
	kit.flush_merged(root, Transform3D.IDENTITY)
	var audit: Array = Kit.audit
	Kit.audit = null
	root.free()
	var boxes: Array = []
	for e in audit:
		boxes.append_array(e.boxes)
	assert_gt(boxes.size(), 100)
	var hits: Array = SameLevel.seen(SameLevel.find(boxes))
	assert_eq(hits.size(), 0, str(hits.map(func(h): return "%s on %s at %s" % [h.a, h.b, h.at]).slice(0, 8)))
