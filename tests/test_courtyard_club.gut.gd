extends GutTest
## Issue #1230: the Crown's cantina is the Courtyard Club, a cantina plan
## (content/core/cantinas/courtyard.json): a U of two-storey wings round a
## courtyard open to the sky, on the plot the casa box had. Its town validates
## rule for rule, the markers the rest of the game looks for keep their ids, the
## fixer is where she was, the band, the crowd, the six dancers and the
## party-goers stand on walkable tops, nothing else in the town moved, the
## courtyard is under the sky, and what the look draws shares no plane (render
## rule 7b) with fewer real lights than the box had.

const TownLayout := preload("res://src/systems/world/town_layout.gd")
const CantinaPlanLook := preload("res://src/systems/world/cantina_plan_look.gd")
const Kit := preload("res://src/systems/world/town_buildings.gd")
const SameLevel := preload("res://tests/same_level.gd")
const CoreScript := preload("res://src/systems/dataload/core_content.gd")
const KEPT := ["cantina_door", "bar_front", "cantina_owner"]
const BOX_LIGHTS := 4           ## the casa box: three lamps along the bar and one at the door (TownDecor._add_lamps)

var lay: Dictionary
var was: Dictionary             ## the same town with no plan: the box it was
var town: TownLayout


func before_all() -> void:
	var plain = CoreScript.new()
	plain.load_from()
	(plain.planets.port_red as Dictionary).erase("cantina_build")
	PlanetGen._cache.erase("port_red")
	was = (PlanetGen.build("port_red", plain).town as Dictionary).duplicate(true)
	PlanetGen._cache.erase("port_red")
	var cc = CoreScript.new()
	cc.load_from()
	lay = (PlanetGen.build("port_red", cc).town as Dictionary).duplicate(true)
	PlanetGen._cache.erase("port_red")
	town = TownLayout.new()
	town.load_from_dict(lay)


func _layout(l: Dictionary) -> TownLayout:
	var t := TownLayout.new()
	t.load_from_dict(l)
	return t


func _zone(l: Dictionary) -> Dictionary:
	for z in l.zones:
		if str(z.id) == "cantina":
			return z
	return {}


## The box (a floor, a solid or a standable one) whose top the marker stands on;
## "ground" for the town's paving.
func _stands_on(m: Dictionary) -> String:
	for b in lay.boxes:
		var ok: bool = str(b.kind) in ["floor", "solid"] or bool(b.get("standable", false))
		if ok and str(b.get("zone", "")) == "cantina" and absf(float(b.max[1]) - float(m.pos[1])) < 0.05 \
				and float(m.pos[0]) >= float(b.min[0]) and float(m.pos[0]) <= float(b.max[0]) \
				and float(m.pos[2]) >= float(b.min[2]) and float(m.pos[2]) <= float(b.max[2]):
			return str(b.id)
	return "ground" if absf(float(m.pos[1])) < 0.05 else ""


## In the plan's own frame: [u, v] of a town point (u from the plot's back wall,
## v across from its middle line).
func _uv(pos: Array) -> Vector2:
	var z := _zone(lay)
	return Vector2(float(pos[0]) - float(z.min[0]), float(pos[2]) - (float(z.min[1]) + float(z.max[1])) * 0.5)


## Under the open sky: in the courtyard, clear of the wings and their balconies.
func _in_courtyard(pos: Array) -> bool:
	var p := _uv(pos)
	return p.x > 8.4 and p.x < 31.5 and absf(p.y) < 7.6


func _ours(m: Dictionary) -> bool:
	var id := str(m.id)
	return id in KEPT or id.begins_with("bar_seat_") or id.begins_with("patron_") or id.begins_with("cantina_dancer") \
		or id.begins_with("cantina_party_") or id.begins_with("crown_squid_") or id.begins_with("crown_patron_") or m.has("prop")


func test_the_crown_s_cantina_is_the_courtyard_club_and_validates() -> void:
	assert_eq(str(lay.get("cantina", {}).get("plan", "")), "courtyard")
	var errs: Array = town.validate()
	assert_eq(errs.size(), 0, str(errs.slice(0, 6)))
	assert_true(was.get("cantina", {}).get("plan", "") == "" and not _layout(was).get_box("cantina_roof").is_empty(), "the box it was had one roof")
	# Three wings of flats, solid, each with a balcony on the courtyard; a tower; a gate.
	var flats: Array = lay.boxes.filter(func(b): return str(b.id).begins_with("cantina_flat_"))
	assert_eq(flats.size(), 3, "flats over three wings")
	assert_true(flats.all(func(b): return str(b.kind) == "solid"), "solid blocks, not rooms")
	assert_eq(lay.boxes.filter(func(b): return str(b.id).begins_with("cantina_balcony_") and str(b.kind) == "floor").size(), 3, "a balcony a wing")
	assert_gte(lay.boxes.filter(func(b): return str(b.id).begins_with("cantina_pillar_")).size(), 10, "arcades on pillars")
	var tower: Dictionary = town.get_box("cantina_tower")
	assert_gt(float(tower.max[1]), float(flats[0].max[1]) + 3.0, "the corner tower stands over the wings")
	var gate: Dictionary = town.get_box("cantina_door_lintel")
	assert_eq(str(gate.kind), "overhead", "the gate")
	assert_lt(float(town.get_box("cantina_gate_s").max[1]), float(flats[0].min[1]), "in a wall lower than the flats")


func test_the_markers_the_game_looks_for_keep_their_ids() -> void:
	for id in KEPT:
		assert_false(town.get_marker(id).is_empty(), id)
		assert_eq(_stands_on(town.get_marker(id)), "ground", id)
	assert_eq(str(town.get_box("bar_counter").get("kind", "")), "counter")
	assert_true(bool(town.get_box("cantina_stage").get("standable", false)), "the bandstand")
	for id in ["fixer_table", "cantina_table_1", "cantina_table_2", "cantina_table_3", "cantina_table_4"]:
		assert_false(town.get_box(id).is_empty(), id)
	assert_eq(town.marker_pos("cantina_door"), _layout(was).marker_pos("cantina_door"), "the door's waypoint where it was")
	# Who runs it is who ran it, behind a bar under the back wing.
	for key in ["npc", "card", "look", "planet"]:
		assert_eq(str(town.get_marker("cantina_owner").get(key, "")), str(_layout(was).get_marker("cantina_owner").get(key, "")), key)
	assert_lt(_uv(town.get_marker("cantina_owner").pos).x, 6.6, "Oda is under the back wing")
	var patrons: Array = lay.markers.filter(func(m): return str(m.id).begins_with("patron_"))
	assert_eq(patrons.size(), was.markers.filter(func(m): return str(m.id).begins_with("patron_")).size(), "the bar's patrons, as before")
	for m in patrons:
		assert_lt(_uv(m.pos).x, 6.6, "%s is at the bar" % m.id)
	var seats: Array = CommunityNpc.seats(town, "port_red_town")
	if not seats.is_empty():                # (only where the community has regulars at this bar)
		for s in seats:
			assert_lt(absf((s.pos as Vector3).x - float(town.get_box("bar_counter").max[0])), 1.5, "%s stands at the counter" % s.id)


func test_the_fixer_is_where_she_was() -> void:
	var her: Dictionary = town.get_marker("fixer")
	var then: Dictionary = _layout(was).get_marker("fixer")
	assert_false(her.is_empty())
	var moved := Vector2(float(her.pos[0]) - float(then.pos[0]), float(her.pos[2]) - float(then.pos[2])).length()
	assert_lt(moved, float(then.get("reach", 2.6)), "within her reach of where she stood (%.2f m)" % moved)
	assert_eq(str(her.get("talk_card", "")), str(then.get("talk_card", "")))
	assert_eq(_stands_on(her), "ground")
	# Her booth: under the south arcade, clear of the wall, her table an arm away.
	var p := _uv(her.pos)
	assert_true(p.y < -8.2 and p.y > -13.5 and p.x > 8.4, "under the south arcade, past the bar's end (%s)" % p)
	var t: Dictionary = town.get_box("fixer_table")
	var c := Vector2((float(t.min[0]) + float(t.max[0])) * 0.5, (float(t.min[2]) + float(t.max[2])) * 0.5)
	assert_between(c.distance_to(Vector2(float(her.pos[0]), float(her.pos[2]))), 1.0, 2.4, "her table")


func test_the_band_plays_on_the_bandstand_in_the_fountain() -> void:
	var stage: Dictionary = town.get_box("cantina_stage")
	var fountain: Dictionary = town.get_box("cantina_fountain")
	assert_eq(str(fountain.kind), "ring", "a fountain ring")
	assert_true(_in_courtyard([(float(stage.min[0]) + float(stage.max[0])) * 0.5, 0, (float(stage.min[2]) + float(stage.max[2])) * 0.5]), "in the courtyard")
	assert_true(float(fountain.min[0]) < float(stage.min[0]) and float(fountain.max[0]) > float(stage.max[0]), "round the bandstand")
	var band: Array = lay.markers.filter(func(m): return m.has("prop"))
	var then: Array = was.markers.filter(func(m): return m.has("prop"))
	assert_eq(band.map(func(m): return [str(m.id), str(m.soldier), str(m.prop)]), then.map(func(m): return [str(m.id), str(m.soldier), str(m.prop)]),
		"the same three players with the same instruments")
	assert_eq(band.size(), 3)
	for m in band:
		assert_eq(_stands_on(m), "cantina_stage", str(m.id))
	assert_eq(JSON.stringify(lay.club), JSON.stringify(was.club), "the same club block: the same set, the same instruments")


func test_the_crowd_s_four_tables_stand_in_the_courtyard() -> void:
	var tables: Array = lay.boxes.filter(func(b): return str(b.id).begins_with("cantina_table_"))
	assert_eq(tables.size(), 4)
	for b in tables:
		assert_true(_in_courtyard([float(b.min[0]), 0, float(b.min[2])]) and _in_courtyard([float(b.max[0]), 0, float(b.max[2])]), "%s under the sky" % b.id)
	var crowd := func(l: Dictionary) -> Array:
		var out: Array = l.markers.filter(func(m): return str(m.id).begins_with("crown_squid_") or str(m.id).begins_with("crown_patron_"))
		return out.map(func(m): return [str(m.id), str(m.soldier), str(m.get("profile", {}))])
	assert_eq(crowd.call(lay), crowd.call(was), "the same squid cyborgs and locals, in the same looks")
	for m in lay.markers:
		if str(m.id).begins_with("crown_squid_") or str(m.id).begins_with("crown_patron_"):
			assert_eq(_stands_on(m), "ground", str(m.id))
			assert_true(_in_courtyard(m.pos), "%s in the courtyard" % m.id)


func test_six_veil_dancers_two_on_plinths_four_on_the_balconies() -> void:
	var dancers: Array = lay.markers.filter(func(m): return str(m.id).begins_with("cantina_dancer"))
	assert_eq(dancers.size(), 6)
	var on := {}
	for m in dancers:
		assert_eq(str(m.soldier), "dancer_crown", str(m.id))
		var top := _stands_on(m)
		assert_ne(top, "", str(m.id))
		on[top] = int(on.get(top, 0)) + 1
	assert_eq(_stands_on(town.get_marker("cantina_dancer")), "cantina_plinth_s", "the stage dancer the cantina had is one of the six")
	assert_eq(int(on.get("cantina_plinth_s", 0)) + int(on.get("cantina_plinth_n", 0)), 2, "two on the plinths by the fountain")
	assert_eq(int(on.get("cantina_balcony_s", 0)), 2, "two on the south wing's balcony")
	assert_eq(int(on.get("cantina_balcony_n", 0)), 2, "two on the north wing's")
	assert_eq(was.markers.filter(func(m): return str(m.id).begins_with("cantina_dancer")).size(), 1, "the box had the one")


## The user's ask on the issue: three to five people partying in the gaps, in
## looks the planet already has, away from the dancers, the band and the tables.
func test_party_goers_fill_the_gaps() -> void:
	var party: Array = lay.markers.filter(func(m): return str(m.id).begins_with("cantina_party_"))
	assert_between(party.size(), 3, 5)
	var cc = CoreScript.new()
	cc.load_from()
	var prof: Dictionary = cc.get_soldier("red_local_partygoer")
	assert_eq(str(prof.get("archetype", "")), "red_local", "the red locals' look, no new one")
	assert_true(FloatDances.is_dance(str(prof.get("dance_style", ""))) or str(prof.get("dance_style", "")) == "any", "a dance we have")
	var others: Array = lay.markers.filter(func(m):
		return str(m.id).begins_with("cantina_dancer") or str(m.id).begins_with("patron_") or m.has("prop") or str(m.id) in ["fixer", "cantina_owner"] or str(m.id).begins_with("crown_squid_") or str(m.id).begins_with("crown_patron_"))
	var stage: Dictionary = town.get_box("cantina_stage")
	for m in party:
		assert_eq(str(m.soldier), "red_local_partygoer", str(m.id))
		assert_eq(str(m.role), "ambient", str(m.id))
		assert_true(_stands_on(m) in ["ground", "cantina_balcony_s", "cantina_balcony_n", "cantina_balcony_w"], "%s on %s" % [m.id, _stands_on(m)])
		var p := Vector3(float(m.pos[0]), float(m.pos[1]), float(m.pos[2]))
		assert_false(p.x > float(stage.min[0]) and p.x < float(stage.max[0]) and p.z > float(stage.min[2]) and p.z < float(stage.max[2]), "%s is not on the stage" % m.id)
		for o in others:
			assert_gt(p.distance_to(Vector3(float(o.pos[0]), float(o.pos[1]), float(o.pos[2]))), 2.0, "%s clear of %s" % [m.id, o.id])


func test_the_building_stays_on_the_plot_the_box_had() -> void:
	assert_eq(_zone(lay), _zone(was), "the same cantina zone")
	var z := _zone(lay)
	assert_almost_eq(float(z.max[0]) - float(z.min[0]), 32.0, 0.01)
	assert_almost_eq(float(z.max[1]) - float(z.min[1]), 28.0, 0.01)
	# Nothing else in the town moved: every box, marker and route that is not the cantina's.
	var rest := func(l: Dictionary) -> Array:
		var out: Array = []
		for b in l.boxes:
			if str(b.zone) != "cantina":
				out.append(b)
		for m in l.markers:
			if not _ours(m):
				out.append(m)
		return out + (l.routes as Array)
	assert_eq(JSON.stringify(rest.call(lay)), JSON.stringify(rest.call(was)))


## Only the bar's wing has a roof box: under it you are indoors (the day moves on,
## a storm does not reach you); the courtyard is open to the sky.
func test_the_courtyard_is_under_the_sky_and_the_bar_under_a_roof() -> void:
	var roofs: Array = lay.boxes.filter(func(b): return str(b.kind) == "roof" and str(b.get("zone", "")) == "cantina")
	assert_eq(roofs.size(), 1, "one roof box: the bar's wing")
	var over := func(pos: Array) -> bool:
		for b in roofs:
			if float(pos[0]) >= float(b.min[0]) and float(pos[0]) <= float(b.max[0]) and float(pos[2]) >= float(b.min[2]) and float(pos[2]) <= float(b.max[2]):
				return true
		return false
	assert_true(over.call(town.get_marker("cantina_owner").pos), "Oda is under it")
	assert_true(over.call(town.get_marker("bar_front").pos), "and so is the spot at the bar")
	var stage: Dictionary = town.get_box("cantina_stage")
	assert_false(over.call([(float(stage.min[0]) + float(stage.max[0])) * 0.5, 0, (float(stage.min[2]) + float(stage.max[2])) * 0.5]), "the bandstand is under the sky")
	for m in lay.markers:
		if str(m.id).begins_with("crown_squid_"):
			assert_false(over.call(m.pos), "%s is under the sky" % m.id)


func test_what_the_look_draws_shares_no_plane_and_needs_fewer_lights() -> void:
	var mats := LookMaterials.new()
	mats.style = TownStyle.parse("red_rock")
	var kit = Kit.new(mats, null)
	kit.town = town
	var res: Dictionary = CantinaPlanLook.dress(kit, mats, lay, mats.plaster(0.0, -1000.0))
	assert_lt((res.lights as Array).size(), BOX_LIGHTS, "fewer real lights than the box had: the rest are glows")
	assert_false(load("res://src/systems/world/town_decor.gd").door_lamp_wanted(town), "and no lamp of the town's at its door")
	# Every box part at its drawn size (the casa's parts are one unit box scaled,
	# which the kit's own audit does not measure: test_red_heights' _kit_boxes).
	var boxes: Array = []
	for key in kit._groups:
		var g: Array = kit._groups[key]
		if not (g[0] is BoxMesh):
			continue
		var m: Material = g[1]
		var nm := m.resource_name if m.resource_name != "" else m.get_class()
		for w: Transform3D in g[2]:
			var size := Vector3(w.basis.x.length(), w.basis.y.length(), w.basis.z.length()) * (g[0] as BoxMesh).size
			boxes.append([Transform3D(w.basis.orthonormalized(), w.origin), size, "%s %s" % [nm, size.snappedf(0.01)], m.get_instance_id()])
	assert_gt(boxes.size(), 100)
	var hits: Array = SameLevel.seen(SameLevel.find(boxes))
	assert_eq(hits.size(), 0, str(hits.map(func(h): return "%s on %s at %s" % [h.a, h.b, (h.at as Vector3) - Vector3(float(_zone(lay).min[0]), 0, (float(_zone(lay).min[1]) + float(_zone(lay).max[1])) * 0.5)]).slice(0, 12)))
