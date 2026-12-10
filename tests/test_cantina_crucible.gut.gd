extends GutTest
## Issue #1226: Sootwell's cantina is the Crucible, the drum plan
## (content/core/cantinas/crucible.json): a round furnace hall with a walkable
## catwalk, a lean-to bar hall and three stacked crew boxes, on the plot the
## large box had. Its layout validates rule for rule, the markers the rest of
## the game looks for keep their ids, six ember dancers and the DJ and the
## drummer stand on walkable tops, nothing else in the town moved, and what the
## look draws shares no plane (render rule 7b).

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


func before_all() -> void:
	var cc = CoreScript.new()
	cc.load_from()
	st = PlanetGen.build("port_red", cc).cfg.settlements
	for p in st.places:
		if str(p.id) == "sootwell":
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


## The box (a floor, a solid or a standable one) whose top the marker stands on:
## the one whose top is nearest its feet (a deck lies 2 cm over the catwalk).
func _stands_on(l: Dictionary, m: Dictionary) -> String:
	var best := ""
	var off := 0.05
	for b in l.boxes:
		var ok: bool = str(b.kind) in ["floor", "solid"] or bool(b.get("standable", false))
		var dy := absf(float(b.max[1]) - float(m.pos[1]))
		if ok and dy < off \
				and float(m.pos[0]) >= float(b.min[0]) and float(m.pos[0]) <= float(b.max[0]) \
				and float(m.pos[2]) >= float(b.min[2]) and float(m.pos[2]) <= float(b.max[2]):
			best = str(b.id)
			off = dy
	return best


func test_sootwell_s_cantina_is_the_crucible_and_validates() -> void:
	assert_eq(str(lay.get("cantina", {}).get("plan", "")), "crucible")
	var t := TownLayout.new()
	t.load_from_dict(lay)
	var errs: Array = t.validate()
	assert_eq(errs.size(), 0, str(errs.slice(0, 6)))
	var drum := _box(lay, "cantina_drum")
	assert_eq(str(drum.get("kind", "")), "ring", "a round hall")
	assert_almost_eq(float(drum.max[0]) - float(drum.min[0]), 14.0, 0.01, "14 m across")
	assert_almost_eq(float(drum.max[1]), 9.0, 0.01, "9 m tall")
	assert_eq(lay.boxes.filter(func(b): return str(b.id).begins_with("cantina_flat_")).size(), 3, "three crew boxes")
	assert_true(lay.boxes.filter(func(b): return str(b.id).begins_with("cantina_flat_")).all(func(b): return str(b.kind) == "solid"), "solid, not rooms")


func test_the_markers_the_game_looks_for_keep_their_ids() -> void:
	for id in KEPT:
		assert_false(_marker(lay, id).is_empty(), id)
	assert_eq(str(_box(lay, "bar_counter").get("kind", "")), "counter")
	assert_true(bool(_box(lay, "cantina_stage").get("standable", false)), "the stage")
	assert_eq(str(_marker(lay, "cantina_owner").soldier), "soot_barkeep", "the barkeep, as before")
	assert_eq(lay.markers.filter(func(m): return str(m.id).begins_with("patron_")).size(), 2, "two patrons, as before")
	# The door is where the box's was: on the street's middle, a metre out from the plot.
	var zone: Dictionary = lay.zones.filter(func(z): return str(z.id) == "cantina")[0]
	var door: Array = _marker(lay, "cantina_door").pos
	assert_eq(Vector3(door[0], door[1], door[2]), Vector3(float(zone.max[0]) + 1.0, 0.0, 0.0))


func test_six_dancers_and_two_players_stand_on_walkable_tops() -> void:
	var dancers: Array = lay.markers.filter(func(m): return str(m.id).begins_with("cantina_dancer"))
	assert_eq(dancers.size(), 6)
	var on := {}
	for m in dancers:
		var top := _stands_on(lay, m)
		assert_ne(top, "", str(m.id))
		on[top] = int(on.get(top, 0)) + 1
		assert_true(str(m.soldier) in ["dancer_sootwell", "dancer_sootwell_roll"], "%s is an ember dancer" % m.id)
	assert_eq(int(on.get("cantina_stage", 0)), 3, "three on the grate")
	for k in 3:
		assert_eq(int(on.get("cantina_cage_%d" % (k + 1), 0)), 1, "one in cage %d" % (k + 1))
	assert_eq(str(_marker(lay, "cantina_dancer").soldier), "dancer_sootwell", "the stage's own (issue #1222's hook finds her)")
	assert_true(dancers.any(func(m): return str(m.soldier) == "dancer_sootwell_roll"), "the plan mixes the two profiles")
	var band: Array = lay.markers.filter(func(m): return m.has("prop"))
	assert_eq(band.map(func(m): return str(m.prop)), ["dj_desk", "drum_kit"], "a DJ and a drummer")
	assert_eq(band.map(func(m): return str(m.soldier)), ["band_sootwell_dj", "band_sootwell_drummer"])
	for m in band:
		assert_eq(_stands_on(lay, m), "cantina_band_deck", "%s plays on the catwalk's deck" % m.id)


func test_the_catwalk_is_a_ring_up_a_ramp() -> void:
	var walk := _box(lay, "cantina_catwalk")
	var drum := _box(lay, "cantina_drum")
	assert_eq(str(walk.get("kind", "")), "ring")
	assert_almost_eq(float(walk.max[1]), 4.6, 0.05, "about 4.6 m up")
	var ramp := _box(lay, "cantina_catwalk_ramp")
	assert_eq(str(ramp.get("kind", "")), "ramp")
	assert_almost_eq(float(ramp.min[1]), 0.0, 0.001, "from the floor")
	assert_almost_eq(float(ramp.max[1]), float(_box(lay, "cantina_catwalk_landing").max[1]), 0.001, "to the landing")
	var run := float(ramp.max[0]) - float(ramp.min[0])
	assert_lt(rad_to_deg(atan2(float(ramp.max[1]), run)), 35.0, "a slope you can walk")
	# The ramp is inside the drum, and the catwalk is open over every part of it with less than 2 m of headroom.
	var c: Vector3 = RingWall.info(drum).c
	var inner := float(RingWall.info(drum).ri)
	var t := RingWall.info(walk)
	var steps := 30
	for i in steps + 1:
		for v: float in [float(ramp.min[2]), float(ramp.max[2])]:
			var x := lerpf(float(ramp.max[0]), float(ramp.min[0]), float(i) / steps)     # bottom to top
			var y := float(ramp.max[1]) * float(i) / steps
			var d := Vector2(x - c.x, v - c.z)
			assert_lt(d.length(), inner, "the ramp is inside the drum")
			var under: bool = d.length() > float(t.ri) and not RingWall.in_gap(t, atan2(d.y, d.x))
			if under and float(walk.min[1]) - y < 2.0 and y < float(walk.min[1]):
				fail_test("the catwalk is %.2f m over the ramp at %.2f, %.2f" % [float(walk.min[1]) - y, x, v])
	# The landing reaches the catwalk past the gap.
	var land := _box(lay, "cantina_catwalk_landing")
	var corner := Vector2(float(land.min[0]) - c.x, float(land.min[2]) - c.z)
	assert_true(corner.length() > float(t.ri) and not RingWall.in_gap(t, atan2(corner.y, corner.x)), "the landing laps the catwalk")


func test_the_building_stays_on_the_plot_the_box_had() -> void:
	var plain: Dictionary = place.duplicate(true)
	for k in ["cantina_build", "band"]:
		plain.erase(k)
	plain["dancer"] = true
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
			if not (str(m.id) in KEPT or str(m.id).begins_with("patron_") or str(m.id).begins_with("cantina_dancer") or str(m.id).begins_with("cantina_party") or m.has("prop")):
				out.append(m)
		return out + (l.routes as Array)
	assert_eq(JSON.stringify(rest.call(lay)), JSON.stringify(rest.call(was)))


func test_the_plan_fits_the_large_plot_only() -> void:
	var plan: Dictionary = CantinaPlan.read("crucible")
	assert_true(CantinaPlan.fits(plan, 28.0, 22.0))
	assert_false(CantinaPlan.fits(plan, 22.0, 18.0))


func test_what_the_look_draws_shares_no_plane() -> void:
	var mats := LookMaterials.new()
	var kit = Kit.new(mats, null)
	var res: Dictionary = CantinaPlanLook.dress(kit, mats, lay, mats.plaster(0.0, -1000.0))
	assert_eq((res.lights as Array).size(), 2, "one real light a room (the drum, the bar hall): the rest are glows")
	var root := Node3D.new()
	Kit.audit = []
	kit.flush_merged(root, Transform3D.IDENTITY)
	var audit: Array = Kit.audit
	Kit.audit = null
	root.free()
	var boxes: Array = []
	for e in audit:
		boxes.append_array(e.boxes)
	assert_gt(boxes.size(), 150)
	var hits: Array = SameLevel.seen(SameLevel.find(boxes))
	assert_eq(hits.size(), 0, str(hits.map(func(h): return "%s on %s at %s" % [h.a, h.b, h.at]).slice(0, 8)))


func test_five_party_goers_fill_the_empty_parts() -> void:
	var party: Array = lay.markers.filter(func(m): return str(m.id).begins_with("cantina_party_"))
	assert_eq(party.size(), 5)
	var on := {}
	for m in party:
		assert_eq(str(m.soldier), "soot_raver", "%s is Sootwell folk on the raver's dance" % m.id)
		var top := _stands_on(lay, m)
		assert_false(top in ["cantina_stage", "cantina_cage_1", "cantina_cage_2", "cantina_cage_3", ""], "%s is off the stage and the cages (on %s)" % [m.id, top])
		on[top] = int(on.get(top, 0)) + 1
	assert_eq(int(on.get("cantina_catwalk", 0)), 2, "two on the catwalk")
	assert_eq(int(on.get("ground", 0)), 3, "two on the drum floor and one in the bar hall")
	var cc = CoreScript.new()
	cc.load_from()
	assert_true(cc.soldiers.has("soot_raver") and str(cc.soldiers.soot_raver.get("base", "")) == "local_raver" and float(cc.soldiers.local_raver.get("groove", 0.0)) > 0.0, "the raver's dance, which the game already has")
	assert_eq(str(cc.soldiers.soot_raver.archetype), "soot_folk", "in a look the town already has")
