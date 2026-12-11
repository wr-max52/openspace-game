extends GutTest
## The Red City's chunk kit (src/systems/world/heights_chunks.gd, data in
## content/look/heights_chunks.json; issue #1251): every chunk hangs on any face
## of a box with no two finishes on one plane, a recipe makes many homes out of
## the same chunks, and the same home is the same home every run.

const City := preload("res://src/systems/world/heights_city.gd")
const Chunks := preload("res://src/systems/world/heights_chunks.gd")
const Kit := preload("res://src/systems/world/town_buildings.gd")

const KINDS := ["block", "block", "block", "block", "block", "stepped", "stepped", "stepped", "long", "long"]


func _mats() -> LookMaterials:
	var m := LookMaterials.new()
	m.style = TownStyle.parse("red_rock")
	return m


func _tris(root: Node3D) -> int:
	var n := 0
	for ch in root.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = (ch as MeshInstance3D).mesh
		for s in m.get_surface_count():
			var idx: int = m.surface_get_array_index_len(s)
			n += (idx if idx > 0 else m.surface_get_array_len(s)) / 3
	return n


func test_the_list_has_the_block_out_sheets_chunks_and_every_piece_names_a_paint() -> void:
	var names := Chunks.names()
	for nm in ["plank", "panel", "arch", "double", "shop_shutter", "shutter", "shut", "grille", "lit", "bay", "slot", "glass",
			"balcony", "awning", "awning_posts", "sign", "blade_sign", "lamp", "pipes", "stone_foot", "corner_stones", "mural",
			"shrine", "crates", "planter", "bench", "tank", "stair_hut", "pergola", "dish", "mast", "tin_roof", "tile_roof",
			"washing", "lane_line", "yard"]:
		assert_has(names, nm)
	var slots := ["door", "over", "window", "wall", "ground", "foot", "roof", "lane", "yard"]
	var paints := ["wall", "foot", "trim", "trim2", "shutter", "board", "door", "cloth", "cloth2", "bulb", "lit", "glow", "glass",
		"plant", "metal", "letters", "tile",
		"neon", "neon2", "kind", "kind_glow", "wall2", "ad", "sky",       # issue #1263: a sign's own picks from the same palette
		"hazard", "base", "hot", "band"]            # (the works' own, issue #1257: HeightsCity.works_paints)
	for nm in names:
		var c := Chunks.chunk(nm)
		assert_has(slots, str(c.get("slot", "")), "%s hangs in a slot" % nm)
		assert_gt((c.pieces as Array).size(), 0, "%s has pieces" % nm)
		for p in c.pieces:
			assert_has(paints, str(p.mat), "%s is painted from the look's own list" % nm)
	# Every name a recipe lists is a chunk (or `none`, or a variant of its own).
	var rc := Chunks.recipe("home")
	var variants := {}
	for k in rc.variants:
		for e in rc.variants[k]:
			variants[str(e[0])] = true
	for own in [rc] + variants.keys().map(func(v): return rc.get(v, {})):
		for slot in ["foot", "door", "over", "window", "wall", "ground", "roof", "lane"]:
			for e in (own as Dictionary).get(slot, []):
				assert_true(str(e[0]) == "none" or names.has(str(e[0])), "the recipe's %s is a chunk" % str(e[0]))


func test_a_number_is_a_sum_of_the_faces_sizes() -> void:
	var env := PackedFloat32Array([1.0, 8.0, 6.0, 4.0, 3.0])
	assert_almost_eq(Chunks._val(Chunks._coef(0.4), env), 0.4, 0.001)
	assert_almost_eq(Chunks._val(Chunks._coef("0.5*w-0.2"), env), 3.8, 0.001)
	assert_almost_eq(Chunks._val(Chunks._coef("-0.5*d+1.4"), env), -1.6, 0.001)
	assert_almost_eq(Chunks._val(Chunks._coef("h"), env), 4.0, 0.001)
	assert_almost_eq(Chunks._val(Chunks._coef("l - 0.1"), env), 2.9, 0.001)


## Rule 7b: hang every chunk on all four faces of a box, with a foot under it,
## and no two finishes share a plane.
func test_every_chunk_hangs_on_all_four_faces_with_no_two_finishes_on_one_plane() -> void:
	var SameLevel = load("res://tests/same_level.gd")
	var mats := _mats()
	var lx := 6.0
	var lz := 8.0
	var h := 5.4
	for nm in Chunks.names():
		var slot := str(Chunks.chunk(nm).slot)
		Kit.audit = []
		var kit = Kit.new(mats, null)
		var wall := City.home_mat(mats, 3, 0, 0.0)
		var c := Chunks.paints(City.facade_pal(kit, mats, "stone"), 7, wall, City.door_mat(kit, 7))
		kit._xf = Transform3D.IDENTITY
		kit.part(kit.box(lx, h, lz), wall, Vector3(0, h * 0.5, 0))
		var hung := 0
		if slot == "roof":
			hung = Chunks.hang(kit, c, nm, Transform3D(Basis.IDENTITY, Vector3(0, h, 0)), lz, lx, h)
		elif slot == "yard":
			kit._xf = Transform3D(Basis.IDENTITY, Vector3(30, 0, 0))
			hung = Chunks.hang(kit, c, nm, Transform3D.IDENTITY, lz, lx, 0.0)
		else:
			for side in 4:
				var f: Array = Chunks.face_of(side, lx, lz)
				var at: Transform3D = f[0]
				if slot != "foot":
					Chunks.hang(kit, c, "stone_foot", at, float(f[1]), float(f[2]), h)
				if slot == "window":
					at = at * Transform3D(Basis.IDENTITY, Vector3(0, 2.4, 0))
				hung += Chunks.hang(kit, c, nm, at, float(f[1]), float(f[2]), h, 3.5)
		assert_gt(hung, 0, "%s hangs something" % nm)
		var root := Node3D.new()
		add_child_autofree(root)
		kit.flush_merged(root, Transform3D.IDENTITY)
		var audit: Array = Kit.audit
		Kit.audit = null
		var shown: Array = []
		for e in audit:
			shown.append_array(SameLevel.seen(SameLevel.find(e.boxes)))
		assert_eq(shown.size(), 0, "%s: no two finishes on one plane %s" % [nm, str(shown.slice(0, 2))])


func test_two_hundred_homes_are_many_homes_and_the_same_seed_is_the_same_home() -> void:
	var sets := {}
	var variants := {}
	for i in 200:
		var kind: String = KINDS[i % KINDS.size()]
		var p := Chunks.home_plan(i * 13 + 5, kind, i / 25, 6.0 + float(i % 8) * 0.5, 3.6 + float(i % 4) * 0.6, 0.6, 3.5)
		assert_eq(p, Chunks.home_plan(i * 13 + 5, kind, i / 25, 6.0 + float(i % 8) * 0.5, 3.6 + float(i % 4) * 0.6, 0.6, 3.5),
			"the same home twice")
		sets[str(p.set)] = true
		variants[str(p.variant)] = true
		# Nothing stands in the door, and everything is on the wall.
		var half := (6.0 + float(i % 8) * 0.5) * 0.5
		var dh := float(Chunks.chunk(p.door).half)
		for wn in p.windows:
			assert_gte(absf(float(wn[1]) - float(p.dz)), dh + float(Chunks.chunk(wn[0]).half), "a window clear of the door")
			assert_lte(absf(float(wn[1])) + float(Chunks.chunk(wn[0]).half), half, "and on the wall")
		if not (p.ground as Array).is_empty():
			assert_gte(absf(float(p.ground[1]) - float(p.dz)), dh + float(Chunks.chunk(p.ground[0]).half) - 0.01, "nothing in the doorway")
	assert_gte(sets.size(), 40, "200 homes, many chunk sets (%d)" % sets.size())
	for v in ["flat", "balcony", "shop", "terrace", "tile"]:
		assert_has(variants, v, "the %s house is built" % v)
	# A street leans the pick: two streets do not have the same mix of homes.
	var counts := {}
	for street in 8:
		var shops := 0
		for i in 120:
			if str(Chunks.home_plan(i * 7 + street * 1000, "block", street, 8.0, 4.8, 0.0).variant) == "shop":
				shops += 1
		counts[shops / 8] = true
	assert_gt(counts.size(), 1, "streets differ (%s)" % str(counts.keys()))
	# A line across the lane only where there is a lane, from a wall high enough.
	for i in 200:
		assert_eq(str(Chunks.home_plan(i, "block", 2, 8.0, 4.8, 0.0, 0.0).lane), "none", "nothing hangs over a street that is driven")
		assert_eq(str(Chunks.home_plan(i, "block", 2, 8.0, 3.0, 0.0, 3.5).lane), "none", "or lower than a head")


## The budget (the epic's "without making things more expensive"): a home in
## chunks is no more triangles than the test_heights_city budget, in the
## materials the look already has.
func test_a_home_in_chunks_keeps_its_budget_and_makes_no_material() -> void:
	var mats := _mats()
	var kit = Kit.new(mats, null)
	var pal := City.facade_pal(kit, mats, "stone")
	var known := {}
	for k in ["trims", "shutters", "boards", "cloth", "bulbs"]:
		for m in pal[k]:
			known[(m as Material).get_instance_id()] = true
	for m in [pal.glass, pal.plant, pal.metal, pal.letters, kit.window_glow, kit.door_glow, kit.trim]:
		known[(m as Material).get_instance_id()] = true
	var n := 240
	for i in n:
		kit._xf = Transform3D(Basis.IDENTITY, Vector3(float(i % 20) * 14.0, 0, float(i / 20) * 14.0))
		City.home(kit, mats, 6.5, 6.0 + float(i % 8) * 0.5, 3.6 + float(i % 4) * 0.6, i * 7 + 3, i / 20, KINDS[i % KINDS.size()], 0.0, false,
			3.5 if i % 3 > 0 else 0.0)
		known[City.home_mat(mats, i * 7 + 3, i / 20, 0.0).get_instance_id()] = true
		known[City.door_mat(kit, i * 7 + 3).get_instance_id()] = true
	var root := Node3D.new()
	add_child_autofree(root)
	kit.flush_merged(root, Transform3D.IDENTITY)
	assert_lt(_tris(root) / n, 320, "a home is a few boxes (%d triangles)" % (_tris(root) / n))
	for ch in root.find_children("*", "MeshInstance3D", true, false):
		assert_true(known.has((ch as MeshInstance3D).material_override.get_instance_id()), "every piece wears one of the look's materials")
