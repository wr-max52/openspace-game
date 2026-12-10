extends GutTest
## Issue #1231: Lantern Market's cantina is the Paper Moon, the tower plan
## (content/core/cantinas/paper_moon.json): a narrow brick tower between two
## blocks, one long bar room below with a mezzanine up a ramp, three solid
## floors of flats above. It is a place of its own ("bar": the cantina and a
## forecourt) on the Lantern Market centre's top, so nothing in the Heights
## moved. Its layout validates rule for rule, it has the five cantina markers,
## four dancers (one on the stage, three behind the paper screen), the bassist
## and the drummer on the mezzanine, five party-goers in the gaps, and what the
## look draws shares no plane (render rule 7b).

const TownLayout := preload("res://src/systems/world/town_layout.gd")
const CantinaPlan := preload("res://src/systems/planets/cantina_plan.gd")
const CantinaPlanLook := preload("res://src/systems/world/cantina_plan_look.gd")
const Kit := preload("res://src/systems/world/town_buildings.gd")
const SameLevel := preload("res://tests/same_level.gd")
const CoreScript := preload("res://src/systems/dataload/core_content.gd")

var st: Dictionary
var place: Dictionary
var lay: Dictionary
var cc


func before_all() -> void:
	cc = CoreScript.new()
	cc.load_from()
	st = PlanetGen.build("port_red", cc).cfg.settlements
	for p in st.places:
		if str(p.id) == "paper_moon":
			place = p
	lay = SettlementGen.layout(place, st)


func _marker(id: String) -> Dictionary:
	for m in lay.markers:
		if str(m.id) == id:
			return m
	return {}


func _box(id: String) -> Dictionary:
	for b in lay.boxes:
		if str(b.id) == id:
			return b
	return {}


func _starts(prefix: String) -> Array:
	return lay.markers.filter(func(m): return str(m.id).begins_with(prefix))


func _in(m: Dictionary, b: Dictionary, grow := 0.0) -> bool:
	return float(m.pos[0]) >= float(b.min[0]) - grow and float(m.pos[0]) <= float(b.max[0]) + grow \
		and float(m.pos[2]) >= float(b.min[2]) - grow and float(m.pos[2]) <= float(b.max[2]) + grow


func test_lantern_market_s_cantina_is_the_paper_moon_and_validates() -> void:
	assert_eq(str(place.get("kind", "")), "bar")
	assert_eq(str(lay.get("cantina", {}).get("plan", "")), "paper_moon")
	var t := TownLayout.new()
	t.load_from_dict(lay)
	var errs: Array = t.validate()
	assert_eq(errs.size(), 0, str(errs.slice(0, 6)))
	assert_true(CantinaPlan.fits(CantinaPlan.read("paper_moon"), 18.0, 28.0))


func test_the_five_cantina_markers() -> void:
	for id in ["cantina_door", "bar_front", "cantina_owner"]:
		assert_false(_marker(id).is_empty(), id)
	assert_eq(str(_box("bar_counter").get("kind", "")), "counter")
	assert_true(bool(_box("cantina_stage").get("standable", false)), "the small stage")
	assert_eq(str(_marker("cantina_owner").soldier), "red_local_barkeep", "its own barkeep")
	assert_eq(_starts("patron_").size(), 2, "two patrons")


func test_a_narrow_tower_with_three_solid_floors_of_flats() -> void:
	var flats := _box("cantina_flats")
	var w := _box("cantina_wall_w")
	assert_eq(str(flats.get("kind", "")), "solid", "nobody goes in")
	assert_almost_eq(float(flats.min[1]), float(w.max[1]), 0.01, "on the room's walls")
	assert_almost_eq(float(flats.max[1]) - float(flats.min[1]), 10.2, 0.01, "three floors")
	var deep := float(flats.max[0]) - float(flats.min[0])
	var wide := float(flats.max[2]) - float(flats.min[2])
	assert_gt(float(flats.max[1]), wide, "taller than it is wide")
	assert_gt(deep, wide, "a long narrow room")
	for id in ["cantina_block_s", "cantina_block_n"]:
		assert_eq(str(_box(id).get("kind", "")), "solid", id)
	assert_true(_box("cantina_roof").is_empty(), "no box roof: the flats are the room's ceiling")


func test_four_dancers_one_on_the_stage_three_behind_the_screen() -> void:
	var ds := _starts("cantina_dancer")
	assert_eq(ds.size(), 4)
	var stage := _box("cantina_stage")
	var screen := _box("cantina_screen")
	var on_stage := 0
	var behind := 0
	for d in ds:
		assert_eq(str(d.soldier), "dancer_lantern", str(d.id))
		if _in(d, stage) and absf(float(d.pos[1]) - float(stage.max[1])) < 0.05:
			on_stage += 1
		elif float(d.pos[0]) < float(screen.min[0]) and float(d.pos[2]) > float(screen.min[2]) and float(d.pos[2]) < float(screen.max[2]):
			behind += 1
	assert_eq(on_stage, 1, "one on the small stage")
	assert_eq(behind, 3, "three between the lit wall and the paper screen")
	assert_gt(float(stage.min[0]), float(screen.max[0]), "the stage is in front of the screen")


func test_the_bassist_and_the_drummer_play_on_the_mezzanine() -> void:
	var band: Array = lay.markers.filter(func(m): return m.has("prop"))
	assert_eq(band.size(), 2)
	var mezz := _box("cantina_mezz")
	var got := {}
	for m in band:
		got[str(m.soldier)] = str(m.prop)
		assert_true(_in(m, mezz), "%s on the mezzanine" % m.id)
		assert_almost_eq(float(m.pos[1]), float(mezz.max[1]), 0.05, str(m.id))
	assert_eq(got, { "band_lantern_drummer": "drum_kit", "band_lantern_bassist": "upright_bass" })
	var ramp := _box("cantina_mezz_ramp")
	assert_eq(str(ramp.get("kind", "")), "ramp")
	assert_lt(rad_to_deg(atan2(float(ramp.max[1]), float(ramp.max[0]) - float(ramp.min[0]))), 35.0, "a slope you can walk")


func test_party_goers_fill_the_gaps() -> void:
	var party := _starts("cantina_party")
	assert_between(party.size(), 3, 5)
	var stage := _box("cantina_stage")
	var others: Array = _starts("cantina_dancer") + _starts("patron_") + lay.markers.filter(func(m): return m.has("prop"))
	others.append(_marker("cantina_owner"))
	others.append(_marker("bar_front"))
	for p in party:
		assert_eq(str(p.soldier), "red_local_partygoer", str(p.id))
		assert_false(_in(p, stage, 0.3), "%s is not on the stage" % p.id)
		for o in others:
			var d := Vector3(float(p.pos[0]), float(p.pos[1]), float(p.pos[2])).distance_to(Vector3(float(o.pos[0]), float(o.pos[1]), float(o.pos[2])))
			assert_gt(d, 0.9, "%s is not where %s is" % [p.id, o.id])


func test_it_stands_on_lantern_market_and_no_other_place_moved() -> void:
	assert_eq(str(place.on.rock), "centre_lantern")
	assert_eq(str(place.get("pin", "")), "cantina", "on the map as a cantina")
	var ids: Array = (st.places as Array).map(func(p): return str(p.id))
	assert_eq(ids.slice(0, 7), ["pilgrims_rest", "highfold", "sootwell", "ledge_north", "ledge_west", "ledge_south_east", "ledge_south_west"])
	# A place that stands on a rock the city has makes no peak of its own.
	var cfg: Dictionary = PlanetGen.build("port_red", cc).cfg
	var rocks: Array = DesertLandforms.settlement_buttes(cfg)
	for r in rocks:
		assert_ne(str(r.get("id", "")), "butte_paper_moon")


func test_what_the_look_draws_shares_no_plane() -> void:
	var mats := LookMaterials.new()
	var kit = Kit.new(mats, null)
	var res: Dictionary = CantinaPlanLook.dress(kit, mats, lay, mats.plaster(0.0, -1000.0))
	assert_eq((res.lights as Array).size(), 2, "two real lights (the bar, the booths): the rest are glows")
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
