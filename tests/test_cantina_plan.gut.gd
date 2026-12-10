extends GutTest
## Issue #1221: cantina plans. A cantina that names a plan is that plan's shape
## (CantinaPlan stamps content/core/cantinas/<plan>.json into ordinary town
## boxes), on the plot the box had: Highfold's is the Hayloft. Its layout
## validates rule for rule, the markers the rest of the game looks for keep
## their ids, the dancers and the band stand on walkable tops, the building
## stays on the cantina's plot, what the look draws shares no plane (render
## rule 7b), and a cantina with no plan is the box it always was.

const TownLayout := preload("res://src/systems/world/town_layout.gd")
const CantinaPlan := preload("res://src/systems/planets/cantina_plan.gd")
const CantinaPlanLook := preload("res://src/systems/world/cantina_plan_look.gd")
const Kit := preload("res://src/systems/world/town_buildings.gd")
const SameLevel := preload("res://tests/same_level.gd")
const CoreScript := preload("res://src/systems/dataload/core_content.gd")
const KEPT := ["cantina_door", "bar_front", "cantina_owner"]
const BOX := ["cantina_wall_w", "cantina_wall_n", "cantina_wall_s", "cantina_wall_e_s", "cantina_wall_e_n",
	"cantina_door_lintel", "cantina_roof", "bar_counter", "cantina_stage"]

var st: Dictionary
var place: Dictionary
var lay: Dictionary


func before_all() -> void:
	var cc = CoreScript.new()
	cc.load_from()
	st = PlanetGen.build("port_red", cc).cfg.settlements
	for p in st.places:
		if str(p.id) == "highfold":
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


## The box (a floor, a solid or a standable one) whose top the marker stands on.
func _stands_on(l: Dictionary, m: Dictionary) -> String:
	for b in l.boxes:
		var ok: bool = str(b.kind) in ["floor", "solid"] or bool(b.get("standable", false))
		if ok and absf(float(b.max[1]) - float(m.pos[1])) < 0.05 \
				and float(m.pos[0]) >= float(b.min[0]) and float(m.pos[0]) <= float(b.max[0]) \
				and float(m.pos[2]) >= float(b.min[2]) and float(m.pos[2]) <= float(b.max[2]):
			return str(b.id)
	return ""


func test_highfold_s_cantina_is_the_hayloft_and_validates() -> void:
	assert_eq(str(lay.get("cantina", {}).get("plan", "")), "hayloft")
	var t := TownLayout.new()
	t.load_from_dict(lay)
	var errs: Array = t.validate()
	assert_eq(errs.size(), 0, str(errs.slice(0, 4)))
	assert_gt(lay.boxes.filter(func(b): return b.has("plan")).size(), 15, "the barn, the loft, the silo and the porch")


func test_the_markers_the_game_looks_for_keep_their_ids() -> void:
	for id in KEPT:
		assert_false(_marker(lay, id).is_empty(), id)
	assert_eq(str(_box(lay, "bar_counter").get("kind", "")), "counter")
	assert_true(bool(_box(lay, "cantina_stage").get("standable", false)), "the stage")
	assert_eq(str(_marker(lay, "cantina_owner").soldier), "highfold_barkeep", "the barkeep, as before")
	assert_eq(lay.markers.filter(func(m): return str(m.id).begins_with("patron_")).size(), 2, "two patrons, as before")


func test_four_dancers_and_a_duo_stand_on_walkable_tops() -> void:
	var dancers: Array = lay.markers.filter(func(m): return str(m.id).begins_with("cantina_dancer"))
	assert_eq(dancers.size(), 4)
	assert_eq(_stands_on(lay, _marker(lay, "cantina_dancer")), "cantina_stage", "one on the stage")
	for m in dancers:
		assert_ne(_stands_on(lay, m), "", str(m.id))
		assert_eq(str(m.soldier), "dancer_highfold", "Highfold's own dancers (issue #1226)")
	var band: Array = lay.markers.filter(func(m): return m.has("prop"))
	assert_eq(band.size(), 2)
	for m in band:
		assert_eq(_stands_on(lay, m), "cantina_loft", "%s plays in the loft" % m.id)
		assert_true(str(m.prop) in ["drum_kit", "upright_bass"], "only the instruments there are")
		assert_true(str(m.soldier) in ["band_highfold_drummer", "band_highfold_bassist"], "Highfold's own players (issue #1226)")


func test_the_building_stays_on_the_plot_the_box_had() -> void:
	var plain: Dictionary = place.duplicate(true)
	plain.erase("cantina_build")
	var was := SettlementGen.layout(plain, st)
	var zone := func(l: Dictionary) -> Dictionary:
		for z in l.zones:
			if str(z.id) == "cantina":
				return z
		return {}
	assert_eq(zone.call(lay), zone.call(was), "the same cantina zone")
	# Nothing else in the town moved: every box and marker that is not the cantina's.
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


func test_no_plan_is_the_box_it_always_was() -> void:
	var plain: Dictionary = place.duplicate(true)
	for k in ["cantina_build", "dancer", "band"]:
		plain.erase(k)
	var was := SettlementGen.layout(plain, st)
	var ids: Array = was.boxes.filter(func(b): return str(b.zone) == "cantina").map(func(b): return str(b.id))
	assert_eq(ids, BOX, "five walls, a lintel, a roof, the bar and the stage")
	assert_eq(was.boxes.filter(func(b): return b.has("plan")).size(), 0)
	assert_false(was.has("cantina"), "no plan block")
	assert_eq(_marker(was, "cantina_door").pos, [-13.0, 0, 0.0], "the door where it was")
	assert_true(_marker(was, "cantina_dancer").is_empty() and was.markers.filter(func(m): return m.has("prop")).is_empty())
	# And every other place on the planet names no plan (Sootwell's is the Crucible, issue #1226;
	# the Pilgrims' Rest's the Lamp House, issue #1229; the Paper Moon is its own, issue #1231).
	for p in st.places:
		if not str(p.id) in ["highfold", "sootwell", "pilgrims_rest", "paper_moon"]:
			assert_false(SettlementGen.layout(p, st).has("cantina") and SettlementGen.layout(p, st).cantina.has("plan"), str(p.id))


func test_a_town_takes_a_plan_as_a_ring_does() -> void:
	var p := { "id": "t", "kind": "town", "size": 6, "seed": 3, "cantina": "small", "cantina_build": { "plan": "hayloft" }, "dancer": true }
	var out := SettlementGen.layout(p, st)
	assert_eq(str(out.get("cantina", {}).get("plan", "")), "hayloft")
	var t := TownLayout.new()
	t.load_from_dict(out)
	var errs: Array = t.validate()
	assert_eq(errs.size(), 0, str(errs.slice(0, 4)))
	assert_eq(out.markers.filter(func(m): return str(m.id).begins_with("cantina_dancer")).size(), 4)


func test_a_plan_must_fit_its_plot() -> void:
	var plan: Dictionary = CantinaPlan.read("hayloft")
	assert_true(CantinaPlan.fits(plan, 14.0, 12.0))
	assert_true(CantinaPlan.fits(plan, 22.0, 18.0), "a bigger plot takes it too")
	assert_false(CantinaPlan.fits(plan, 13.0, 12.0))


func test_what_the_look_draws_shares_no_plane() -> void:
	var mats := LookMaterials.new()
	var kit = Kit.new(mats, null)
	var res: Dictionary = CantinaPlanLook.dress(kit, mats, lay, mats.plaster(0.0, -1000.0))
	assert_eq((res.lights as Array).size(), 1, "one real light: the rest are glows")
	var root := Node3D.new()
	Kit.audit = []
	kit.flush_merged(root, Transform3D.IDENTITY)
	var audit: Array = Kit.audit
	Kit.audit = null
	root.free()
	var boxes: Array = []
	for e in audit:
		boxes.append_array(e.boxes)
	assert_gt(boxes.size(), 60)
	var hits: Array = SameLevel.seen(SameLevel.find(boxes))
	assert_eq(hits.size(), 0, str(hits.map(func(h): return "%s on %s at %s" % [h.a, h.b, h.at]).slice(0, 8)))


## Issue #1226: four party-goers round the Hayloft, off the stage and the dancers' row.
func test_four_party_goers_fill_the_edges() -> void:
	var party: Array = lay.markers.filter(func(m): return str(m.id).begins_with("cantina_party_"))
	assert_eq(party.size(), 4)
	for m in party:
		assert_eq(str(m.soldier), "highfold_raver")
		assert_eq(_stands_on(lay, m), "ground", "%s on the barn floor, the porch or the yard" % m.id)
	var fire := _marker(lay, "fire")
	assert_true(party.any(func(m): return Vector2(float(m.pos[0]) - float(fire.pos[0]), float(m.pos[2]) - float(fire.pos[2])).length() < 3.5), "one by the fire")
