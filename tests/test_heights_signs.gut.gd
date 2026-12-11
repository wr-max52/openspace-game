extends GutTest
## Issue #1263 (epic #1250): the Red City's signs follow the life
## (src/systems/world/heights_signs.gd, data in content/look/heights_chunks.json
## `signs`). The signs are chunks, every building has a bustle from 0 to 1, a
## building on an artery carries three times the signs of one two rows back,
## every walk-in has its three, each district signs its own way, nothing hangs
## in a speeder's way and no sign shares a plane with its wall.

const CoreScript := preload("res://src/systems/dataload/core_content.gd")
const Landforms := preload("res://src/systems/look/desert_landforms.gd")
const Heights := preload("res://src/systems/world/heights.gd")
const City := preload("res://src/systems/world/heights_city.gd")
const Chunks := preload("res://src/systems/world/heights_chunks.gd")
const Signs := preload("res://src/systems/world/heights_signs.gd")
const Kit := preload("res://src/systems/world/town_buildings.gd")

const SIX := ["sign_painted", "sign_gable", "sign_neon", "sign_blade", "sign_banner", "sign_roof", "pennants"]
const GLOWS := ["neon", "neon2", "kind_glow", "sky", "bulb", "lit", "glow"]

var e: Dictionary
var q: Dictionary
var near: Dictionary             ## City.quarter's near pass over the Crown's top
var shown := 0                   ## pairs of finishes on one plane in it
var near_tris := 0


func _mats() -> LookMaterials:
	var m := LookMaterials.new()
	m.style = TownStyle.parse("red_rock")
	return m


func before_all() -> void:
	var cc = CoreScript.new()
	cc.load_from()
	var planet: Dictionary = PlanetGen.build("port_red", cc)
	var sp: PlanetSphere = PlanetTerrain.for_planet(planet).sphere
	var data: Dictionary = Landforms.heights_of(planet.cfg)
	var spots := {}
	for m in Landforms.mountain_spots(Landforms.load_for(planet), sp):
		spots[str(m.id)] = m
	var c: Dictionary = data.centres[0]
	e = Heights.site(c, sp, spots[str(c.rock)], 1)
	q = Heights.quarter_of(c, sp, e, planet.town, data.crown, Heights.life_of(planet, "crown"))
	q["id"] = str(c.id)
	var SameLevel = load("res://tests/same_level.gd")
	var mats := _mats()
	var kits: Array = []
	for i in int(City.data().far.sectors):
		kits.append(Kit.new(mats, null))
	Kit.audit = []
	near = City.quarter(kits, mats, e.rock, q, int(e.seed))
	near_tris = _tris(_flush(kits))
	var audit: Array = Kit.audit
	Kit.audit = null
	for a in audit:
		shown += SameLevel.seen(SameLevel.find(a.boxes)).size()


func _kits(mats: LookMaterials, n: int) -> Array:
	var out: Array = []
	for i in n:
		out.append(Kit.new(mats, null))
	return out


func _flush(kits: Array) -> Array:
	var roots: Array = []
	for k in kits:
		var root := Node3D.new()
		add_child_autofree(root)
		k.flush_merged(root, Transform3D.IDENTITY)
		roots.append(root)
	return roots


func _tris(roots: Array) -> int:
	var n := 0
	for root in roots:
		for ch in root.find_children("*", "MeshInstance3D", true, false):
			var m: Mesh = (ch as MeshInstance3D).mesh
			for s in m.get_surface_count():
				var idx: int = m.surface_get_array_index_len(s)
				n += (idx if idx > 0 else m.surface_get_array_len(s)) / 3
	return n


func _meshes(roots: Array) -> int:
	var n := 0
	for root in roots:
		n += root.find_children("*", "MeshInstance3D", true, false).size()
	return n


## Within 10% (the epic's budget): the Crown's quarter and a market, a works
## and a stone centre's shelves, near and far, with the signs and as they were.
func test_the_city_with_its_signs_is_within_ten_percent_of_before() -> void:
	var mats := _mats()
	var n := int(City.data().far.sectors)
	var plan := {}
	for v in Landforms.load_data().mountain_sets.heights.variants:
		if v.id == "terrace_city":
			plan = RockMountain.plan(v, Landforms.load_data().mountain)
	var cases: Array = [["quarter", false], ["quarter", true]]
	for style in ["stone", "market", "works", "noir"]:
		cases.append([style, false])
		cases.append([style, true])
	for cs in cases:
		var tris := {}
		var meshes := {}
		for was in [true, false]:
			Signs.off = was
			var kits := _kits(mats, n)
			if str(cs[0]) == "quarter":
				City.quarter(kits, mats, e.rock, q, int(e.seed), bool(cs[1]))
			else:
				City.dress_centre(kits, mats, plan, Transform3D.IDENTITY, str(cs[0]), 0.0, 3, bool(cs[1]))
			var roots := _flush(kits)
			tris[was] = _tris(roots)
			meshes[was] = _meshes(roots)
		Signs.off = false
		gut.p("%s%s: %d -> %d triangles (%+.1f%%), %d -> %d merged meshes" % [str(cs[0]), " far" if cs[1] else "", int(tris[true]), int(tris[false]),
			100.0 * float(int(tris[false]) - int(tris[true])) / float(int(tris[true])), int(meshes[true]), int(meshes[false])])
		assert_lte(int(tris[false]), int(tris[true]) * 110 / 100, "%s%s: triangles within 10%% of before" % [str(cs[0]), " far" if cs[1] else ""])
		assert_lte(int(meshes[false]), int(meshes[true]) * 110 / 100, "%s%s: merged meshes (draws) within 10%% of before" % [str(cs[0]), " far" if cs[1] else ""])


func test_the_six_signs_and_the_pennants_are_chunks_painted_from_the_looks_own_list() -> void:
	var names := Chunks.names()
	for nm in SIX + ["sign_plate", "sign_blades", "sign_tube", "sign_arrow"]:
		assert_has(names, nm)
		assert_true(Chunks.chunk(nm).has("sign"), "%s is a sign" % nm)
	# A painted sign and a gable-end advert take the sun: no piece of them glows.
	for nm in ["sign_painted", "sign_gable", "sign_banner", "sign_blade", "pennants"]:
		for p in Chunks.chunk(nm).pieces:
			assert_does_not_have(GLOWS, str(p.mat), "%s is paint" % nm)
	# A neon board and roof letters glow.
	for nm in ["sign_neon", "sign_roof"]:
		var glows := 0
		for p in Chunks.chunk(nm).pieces:
			glows += 1 if GLOWS.has(str(p.mat)) or GLOWS.has(str(p.get("glyph_mat", ""))) else 0
		assert_gt(glows, 0, "%s glows" % nm)
	# Glyphs, not words: every board carries the facade's glyph strokes.
	for nm in ["sign_painted", "sign_neon", "sign_plate", "sign_gable", "sign_roof"]:
		assert_true((Chunks.chunk(nm).pieces as Array).any(func(p): return (p.get("glyphs", []) as Array).size() >= 2), "%s has glyphs" % nm)
	# Every chunk a way picks is one, in a slot it fills.
	var ways: Dictionary = Signs.cfg().ways
	for way in ways:
		for slot in ways[way].slots:
			assert_has(Signs.ORDER, slot)
			var sd: Dictionary = ways[way].slots[slot]
			for en in (sd.pick as Array) + (sd.get("loud", []) as Array):
				assert_true(str(en[0]) == "none" or str(Chunks.chunk(str(en[0])).get("sign", "")) == slot, "%s: %s fills %s" % [way, str(en[0]), slot])


func test_each_district_signs_its_own_way() -> void:
	var ways: Dictionary = Signs.cfg().ways
	var picks := func(way: String, loud: bool) -> Array:
		var out: Array = []
		for slot in ways[way].slots:
			var sd: Dictionary = ways[way].slots[slot]
			for en in (sd.pick as Array) + ((sd.get("loud", []) as Array) if loud else []):
				out.append(str(en[0]))
		return out
	# The stone shelves and the Pilgrims' Rest: paint and cloth, no neon.
	for nm in ["sign_neon", "sign_roof", "sign_blades", "sign_tube"]:
		assert_does_not_have(picks.call("stone", true), nm, "no neon on the stone shelves")
	assert_has(picks.call("stone", false), "sign_painted")
	assert_has(picks.call("stone", false), "sign_banner")
	assert_eq(Signs.quarter_way({ "id": "old_town" }), "stone", "the Pilgrims' Rest signs in paint")
	# The Crown's top: neon only on the arteries.
	assert_eq(Signs.quarter_way({ "id": "crown" }), "crown")
	assert_does_not_have(picks.call("crown", false), "sign_neon")
	assert_does_not_have(picks.call("crown", false), "sign_roof")
	assert_has(picks.call("crown", true), "sign_neon")
	# Lantern Market: neon boards and stacked blades. The works: plates and tubes.
	assert_has(picks.call("market", false), "sign_neon")
	assert_has(picks.call("market", false), "sign_blades")
	assert_has(picks.call("works", false), "sign_plate")
	assert_has(picks.call("works", false), "sign_tube")
	for i in 300:
		for en: Dictionary in Signs.block_plan("crown", i, 7.5, 12.0, 16.0, -2.0, 0.5, { "open": 1.0, "across": 6.5 }):
			assert_does_not_have(["sign_neon", "sign_roof"], str(en.chunk), "a back street of the Crown has no neon")
	# A kind's colour is the same on every building of a way.
	assert_eq((Signs.cfg().kinds as Array).size(), 4)
	assert_eq(Signs.kind_of_wares("food"), 0)
	assert_eq(Signs.kind_of_wares("fabric"), 2)
	var mats := _mats()
	var kit = Kit.new(mats, null)
	var pal := City.facade_pal(kit, mats, "stone")
	assert_eq(Signs.paint_x(kit, pal, "crown", 0).kind, Signs.paint_x(kit, pal, "stone", 0).kind, "food is one paint")
	assert_ne(Signs.paint_x(kit, pal, "crown", 0).kind, Signs.paint_x(kit, pal, "crown", 1).kind, "gear is another")


func test_bustle_is_a_number_from_data_and_falls_with_distance_from_an_artery() -> void:
	var bc: Dictionary = Signs.cfg().bustle
	var qq := { "gates": [[Vector2(0, 0), Vector2.RIGHT]], "squares": [{ "kind": "market", "rect": Rect2(40, 60, 16, 16) }] }
	var bx := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)       # its width along x, its depth along z
	var at := func(p: Vector2, row: int) -> Dictionary:
		return Signs.quarter(qq, p, Vector2.DOWN, 7.0, 10.0, row, bx, 7.0, 3.5)
	assert_almost_eq(float(at.call(Vector2(200, 200), 0).b), float(bc.wall_street), 0.001, "the wall street")
	assert_almost_eq(float(at.call(Vector2(200, 200), 3).b), float(bc.lane), 0.001, "a back lane")
	var by: Dictionary = at.call(Vector2(20, 3.5 + 3.5 + 0.5), 3)
	assert_gt(float(by.b), 0.9, "beside the avenue")
	assert_eq(absf(float(by.open)), 0.0, "its front is on the avenue, not an end wall")
	var last := 1.0
	for d in [2.0, 6.0, 10.0, 20.0]:
		var b := float(at.call(Vector2(20, 7.0 + d), 3).b)
		assert_lte(b, last, "further from the avenue, quieter")
		last = b
	assert_almost_eq(last, float(bc.lane), 0.001)
	assert_gt(float(at.call(Vector2(48, 85), 3).b), 0.4, "by a square")
	assert_almost_eq(float(Signs.quarter(qq, Vector2(200, 200), Vector2.DOWN, 7.0, 10.0, 3, bx, 7.0, 3.5, true).b), float(bc.walk_in), 0.001, "a walk-in")
	# A shelf: its district's own number, a ramp's foot and a lift's landing.
	assert_almost_eq(float(Signs.shelf("market", 1.0, 0.05, 100.0, [], [], true).b), float(bc.shelf.market), 0.001)
	assert_lt(float(Signs.shelf("market", 1.0, 0.05, 100.0, [], [], false).b), float(bc.shelf.market), "behind a lower row")
	var foot := Signs.shelf("noir", 1.0, 0.05, 100.0, [[1.18, 0.1]], [], true)
	assert_gt(float(foot.b), 0.8, "by a ramp's foot")
	assert_eq(float(foot.open), 1.0, "its end wall towards the ramp stands open")
	assert_gt(float(Signs.shelf("noir", 1.0, 0.05, 100.0, [], [[0.8, 0.05]], true).b), float(bc.shelf.noir), "by a lift")
	assert_lt(Signs.scale(0.0), Signs.scale(0.5))
	assert_almost_eq(Signs.scale(1.0), 1.0, 0.001)


func test_buildings_on_an_artery_carry_three_times_the_signs_of_buildings_two_rows_back() -> void:
	var from := float(Signs.cfg().bustle.artery_from)
	var on := [0, 0]
	var back := [0, 0]
	var lane := [0, 0]
	for s: Dictionary in near.signs:
		if float(s.b) >= from:
			on[0] += 1
			on[1] += int(s.n)
		elif int(s.row) >= 2 and float(s.b) <= 0.2:
			back[0] += 1
			back[1] += int(s.n)
			if not bool(s.block):
				lane[0] += 1
				lane[1] += int(s.n)
	assert_gt(on[0], 60, "buildings on the arteries (%d)" % on[0])
	assert_gt(back[0], 300, "buildings two rows back and more (%d)" % back[0])
	var loud := float(on[1]) / float(on[0])
	var quiet := float(back[1]) / float(back[0])
	gut.p("signs a building: %.2f on an artery (%d), %.2f two rows back (%d), %.2f a lane home (%d)" % [loud, on[0], quiet, back[0],
		float(lane[1]) / float(maxi(1, lane[0])), lane[0]])
	assert_gte(loud, 3.0 * quiet, "an artery is three times as loud (%.2f to %.2f)" % [loud, quiet])
	assert_gt(loud, 1.5, "an artery building has signs")
	# The lane's count goes down: a lane home's signs with the bustle, and with none.
	var with := 0
	var without := 0
	for i in 400:
		with += Signs.count_home(Chunks.home_plan(i * 7 + 3, "block", i / 40, 8.0, 4.8, 0.0, 3.5, float(Signs.cfg().bustle.lane)))
		without += Signs.count_home(Chunks.home_plan(i * 7 + 3, "block", i / 40, 8.0, 4.8, 0.0, 3.5))
	assert_lt(with * 2, without, "a lane's homes carry fewer signs than before (%d to %d)" % [with, without])


func test_every_walk_in_has_its_three() -> void:
	assert_gt((near.shops as Array).size(), 0, "the Crown has a walk-in")
	assert_eq((near.walkins as Array).size(), (near.shops as Array).size(), "every walk-in is marked")
	for w: Dictionary in near.walkins:
		assert_eq(str(Chunks.chunk(str(w.over)).get("sign", "")), "front", "%s: a sign over its door" % str(w.plan))
		assert_eq(str(Chunks.chunk(str(w.blade)).get("sign", "")), "blade", "%s: a blade to read from along the street" % str(w.plan))
		assert_has(["sign_arrow", "sign_banner"], str(w.beside), "%s: a lit arrow or a banner beside it" % str(w.plan))
	# On a wall with room beside the opening it is the arrow.
	var mats := _mats()
	var kit = Kit.new(mats, null)
	var c := Chunks.paints(City.facade_pal(kit, mats, "stone"), 5, City.wall_mat(mats, "stone", 1), kit.panel)
	assert_eq(str(Signs.walk_in(kit, c, Chunks.face_of(2, 12.0, 9.0)[0], 12.0, 5.2, 9.6).beside), "sign_arrow")


func test_no_sign_shares_a_plane_with_its_wall() -> void:
	assert_eq(shown, 0, "the Crown's quarter with its signs: no two finishes on one plane")
	# Every way's block with every sign it can carry, on both ends.
	var SameLevel = load("res://tests/same_level.gd")
	var mats := _mats()
	var styles := { "stone": "stone", "crown": "stone", "market": "market", "works": "works", "noir": "noir" }
	for way in styles:
		Kit.audit = []
		var kit = Kit.new(mats, null)
		var hung := 0
		for i in 60:
			var sg := { "way": way, "b": 1.0, "open": 1.0 if i % 2 == 0 else -1.0, "across": 6.4 }
			City.block(kit, mats, Transform3D(Basis.IDENTITY, Vector3(float(i % 10) * 40.0, 0, float(i / 10) * 40.0)),
				8.0 + float(i % 3), 8.0 + float(i % 7), [9.6, 12.8, 16.0, 26.0][i % 4], str(styles[way]), 1000 + i * 17, false, false, {}, sg)
			hung += int(sg.n)
		assert_gt(hung, 90, "%s: an artery's blocks are signed (%d on 60)" % [way, hung])
		var root := Node3D.new()
		add_child_autofree(root)
		kit.flush_merged(root, Transform3D.IDENTITY)
		var audit: Array = Kit.audit
		Kit.audit = null
		var bad: Array = []
		for a in audit:
			bad.append_array(SameLevel.seen(SameLevel.find(a.boxes)))
		assert_eq(bad.size(), 0, "%s: no two finishes on one plane %s" % [way, str(bad.slice(0, 2))])


func test_nothing_hangs_in_the_way() -> void:
	var clear := float(Signs.cfg().clear_m)
	for nm in Chunks.names():
		var ch := Chunks.chunk(nm)
		if not ch.has("sign") or bool(ch.get("low", false)) or str(ch.slot) == "roof":
			continue                       # (roof letters stand on a roof)
		for h in [6.3, 9.0, 12.6]:
			assert_gte(Signs.low_point(nm, 8.0, 8.0, h, 6.0), clear, "%s clears a speeder's roof" % nm)
	# A sign that hangs low is never on a street traffic drives.
	for i in 300:
		for nm in Chunks.home_plan(i, "block", 2, 8.0, 4.8, 0.0, 0.0, 1.0).set:
			assert_false(bool(Chunks.chunk(str(nm)).get("low", false)), "no low sign on a driven street")
	# No pennants where a lift lands (a block there is given no street to cross).
	for i in 200:
		assert_false(Signs.has(Signs.block_plan("stone", i, 8.0, 10.0, 16.0, -1.8, 1.0, {}), "street"))


func test_roof_letters_and_gable_adverts_are_in_the_far_version_and_nothing_else() -> void:
	assert_eq(Signs.cfg().far, ["roof", "end"])
	var mats := _mats()
	for far in [false, true]:
		var kit = Kit.new(mats, null)
		var all := 0
		var reads := 0
		for i in 80:
			var sg := { "way": "market", "b": 1.0, "open": 1.0 }
			City.block(kit, mats, Transform3D(Basis.IDENTITY, Vector3(float(i) * 40.0, 0, 0)), 9.0, 12.0, 26.0, "market", 500 + i, false, far, {}, sg)
			all += int(sg.n)
			for en: Dictionary in sg.plan:
				reads += 1 if ["roof", "end"].has(str(en.slot)) else 0
		assert_gt(reads, 40, "roof letters and adverts on an artery (%d)" % reads)
		assert_gt(all, reads, "and signs that are near only")
	# The far chunks are the near ones without their frames.
	for nm in ["sign_roof", "sign_gable"]:
		var far_nm := str(Chunks.chunk(nm).far)
		assert_lte((Chunks.chunk(far_nm).pieces as Array).size(), (Chunks.chunk(nm).pieces as Array).size())
		assert_false((Chunks.chunk(far_nm).pieces as Array).any(func(p): return p.has("glyphs")), "far, a block a letter, no strokes")
	var kit2 = Kit.new(mats, null)
	var c := Chunks.paints(City.facade_pal(kit2, mats, "market"), 3, City.wall_mat(mats, "market", 1), kit2.panel)
	var plan := Signs.block_plan("market", 501, 9.0, 12.0, 26.0, -2.0, 1.0, { "open": 1.0, "noir": true })
	assert_lt(Signs.hang(kit2, c, plan, 9.0, 12.0, 26.0, true), Signs.hang(kit2, c, plan, 9.0, 12.0, 26.0, false))
