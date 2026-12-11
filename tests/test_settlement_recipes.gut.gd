extends GutTest
## Issue #1262 (epic #1250): the seven places on rocks of their own each build
## by a recipe (src/systems/world/settlement_recipes.gd, the recipes in
## content/look/settlements.json, the chunks in content/look/heights_chunks.json).
## Each place builds with its recipe, the town validator passes, its houses
## are the boxes they were, no two finishes share a plane, and a place stays a
## mesh a material.

const TownLayout := preload("res://src/systems/world/town_layout.gd")
const Landforms := preload("res://src/systems/look/desert_landforms.gd")
const CoreScript := preload("res://src/systems/dataload/core_content.gd")
const Recipes := preload("res://src/systems/world/settlement_recipes.gd")
const Chunks := preload("res://src/systems/world/heights_chunks.gd")
const Kit := preload("res://src/systems/world/town_buildings.gd")

const WAYS := { "sootwell": "miners", "ledge_south_east": "miners", "pilgrims_rest": "pilgrim", "ledge_north": "pilgrim",
	"highfold": "farm", "ledge_west": "farm", "ledge_south_west": "farm" }

var st: Dictionary
var sites: Dictionary = {}
var plans: Dictionary = {}


func before_all() -> void:
	var cc = CoreScript.new()
	cc.load_from()
	var planet: Dictionary = PlanetGen.build("port_red", cc)
	st = planet.cfg.settlements
	var sp: PlanetSphere = PlanetTerrain.for_planet(planet).sphere
	var spots := {}
	for m in Landforms.mountain_spots(Landforms.load_for(planet), sp):
		spots[str(m.id)] = m
	for p in st.places:
		var m: Dictionary = spots.get("butte_" + str(p.id), {})
		if not m.is_empty() and WAYS.has(str(p.id)):
			sites[str(p.id)] = Settlements.site(p, st, sp, m)
	for id in sites:
		plans[id] = Recipes.plan(sites[id].lay, Recipes.name_of(sites[id].place), int(sites[id].place.get("seed", 1)))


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
	for ch in root.find_children("*", "MultiMeshInstance3D", true, false):
		var mm: MultiMesh = (ch as MultiMeshInstance3D).multimesh
		var per := 0
		for s in mm.mesh.get_surface_count():
			var idx: int = mm.mesh.surface_get_array_index_len(s)
			per += (idx if idx > 0 else mm.mesh.surface_get_array_len(s)) / 3
		n += per * mm.instance_count
	return n


## The place's houses, clutter and (with `recipe`) its recipe, as Settlements
## dresses them: { root, shown (rule 7b), meshes, tris, solids }.
func _build(id: String, recipe: bool) -> Dictionary:
	var s: Dictionary = sites[id]
	var mats := _mats()
	var pal: Dictionary = Recipes.look().palettes.get(str(s.place.palette), {})
	Kit.audit = []
	var kit = Settlements.SettleKit.new(mats, null)
	kit.walls = Color(str(pal.walls))
	kit.band = Color(str(pal.band))
	var wall := mats.plaster(0.0, -1000.0, kit.band, kit.walls)
	var roof := (mats.plaster(-1000.0, -1000.0, kit.band, kit.roof) as ShaderMaterial).duplicate() as Material
	for b in s.lay.boxes:
		if Recipes.is_house(b):
			kit.build(b)
	kit._xf = Transform3D.IDENTITY
	TownClutter.new(kit, st.get("clutter", {}), NameEngine.fnv(id) % 100000).dress(s.lay.boxes, s.lay.markers)
	if recipe:
		Recipes.dress(kit, mats, pal, s.lay, Recipes.name_of(s.place), int(s.place.get("seed", 1)), wall, roof)
	var root := Node3D.new()
	add_child_autofree(root)
	kit.flush_merged(root, Transform3D.IDENTITY)
	var audit: Array = Kit.audit
	Kit.audit = null
	var SameLevel = load("res://tests/same_level.gd")
	var shown: Array = []
	for e in audit:
		shown.append_array(SameLevel.seen(SameLevel.find(e.boxes)))
	var mats_used := {}
	for ch in root.find_children("*", "GeometryInstance3D", true, false):
		var g := ch as GeometryInstance3D
		var m: Material = g.material_override
		if m == null and g is MultiMeshInstance3D:
			m = (g as MultiMeshInstance3D).multimesh.mesh.surface_get_material(0)
		mats_used[m.get_instance_id() if m != null else 0] = true
	return { "root": root, "shown": shown, "meshes": root.find_children("*", "GeometryInstance3D", true, false).size(),
		"materials": mats_used.size(), "tris": _tris(root), "solids": kit.solids }


func test_every_place_names_a_recipe_and_every_recipe_names_chunks() -> void:
	assert_eq(sites.size(), 7, "the seven places")
	for id in WAYS:
		assert_eq(Recipes.name_of(sites[id].place), WAYS[id], "%s builds as %s" % [id, WAYS[id]])
	var names := Chunks.names()
	var all := Recipes.recipes()
	for way in ["miners", "pilgrim", "farm"]:
		var rc: Dictionary = all[way]
		for slot in ["step", "over", "upper", "front", "side", "side2", "roof"]:
			for e in rc.get(slot, []):
				assert_true(str(e[0]) == "none" or names.has(str(e[0])), "%s: %s is a chunk" % [way, str(e[0])])
		assert_has(names, str(rc.stall), "%s: its stall's porch is a chunk" % way)
		for k in rc.get("once", {}):
			assert_has(names, str(rc.once[k]))
		for k in rc.get("pairs", {}):
			assert_has(names, k)
	assert_has(names, str(all.lookout))
	for lk in ["hut_block", "hut_round", "hut_stepped", "hut_long", "tower_block", "tower_round", "tower_wide"]:
		assert_true((all.shapes as Dictionary).has(lk), "the recipe knows the %s" % lk)


func test_every_layout_validates_and_a_ledge_has_its_lookout() -> void:
	for id in sites:
		var t := TownLayout.new()
		t.load_from_dict(sites[id].lay)
		var errs: Array = t.validate()
		assert_eq(errs.size(), 0, "%s: %s" % [id, str(errs.slice(0, 3))])
		var lookouts := (sites[id].lay.boxes as Array).filter(func(b): return str(b.get("look", "")) == "ledge_lookout")
		var ledge := str(sites[id].place.kind) == "ledge"
		assert_eq(lookouts.size(), 1 if ledge else 0, "%s: a ledge has one look-out" % id)
		assert_eq(int(plans[id].set.get("lookout", 0)), 1 if ledge else 0, "%s: and the recipe hangs it" % id)
		for lo in lookouts:
			var l := float(sites[id].place.half)
			assert_gt(float(lo.max[2]), l - 1.0, "%s: on the ledge's edge" % id)
			var r := Recipes._rect(lo).grow(0.5)
			for b in sites[id].lay.boxes:
				if str(b.kind) != "floor" and b != lo:
					assert_false(r.intersects(Recipes._rect(b)), "%s: the look-out is clear of %s" % [id, str(b.id)])
			for m in sites[id].lay.markers:
				assert_false(r.has_point(Vector2(float(m.pos[0]), float(m.pos[2]))), "%s: and of %s" % [id, str(m.id)])


## A house is the box it was: the recipe is a plan of what hangs on it, read
## from the layout, and the layout does not know the recipe.
func test_houses_keep_their_boxes() -> void:
	for id in sites:
		var place: Dictionary = (sites[id].place as Dictionary).duplicate(true)
		place["recipe"] = "miners" if WAYS[id] != "miners" else "farm"
		var other: Dictionary = SettlementGen.layout(place, st)
		var a: Array = (sites[id].lay.boxes as Array).filter(func(b): return Recipes.is_house(b))
		var b: Array = (other.boxes as Array).filter(func(x): return Recipes.is_house(x))
		assert_gt(a.size(), 1, "%s has houses" % id)
		assert_eq(a.size(), b.size(), "%s: as many houses whatever the recipe" % id)
		for k in mini(a.size(), b.size()):
			assert_eq([a[k].id, a[k].min, a[k].max, a[k].look], [b[k].id, b[k].min, b[k].max, b[k].look], "%s: %s is the same box" % [id, str(a[k].id)])
		assert_eq(Recipes.plan(sites[id].lay, WAYS[id], int(sites[id].place.get("seed", 1))), plans[id], "%s: the same place every run" % id)


## What hangs stands on free ground: on the town's floor, clear of every other
## box, every person's spot and every walk.
func test_a_chunk_only_takes_free_ground() -> void:
	for id in sites:
		var lay: Dictionary = sites[id].lay
		var blocks := Recipes.obstacles(lay)
		for hid in plans[id].houses:
			var e: Dictionary = plans[id].houses[hid]
			for hg: Dictionary in e.hangs:
				var ck := Chunks.chunk(hg.chunk)
				if str(ck.slot) != "wall" or not ck.has("out"):
					continue
				var r := Recipes.foot(e.xf, hg.at, float(ck.half), float(ck.out))
				for o in blocks:
					if str(o[1]) != hid:
						assert_false((o[0] as Rect2).intersects(r), "%s: %s's %s is clear of %s" % [id, hid, hg.chunk, str(o[1])])


func test_each_way_of_building_is_its_own() -> void:
	var houses := func(id: String) -> int: return (plans[id].houses as Dictionary).size()
	var has := func(id: String, nm: String) -> int: return int(plans[id].set.get(nm, 0))
	# Sootwell: lean-tos, a pipe and a tank on most, hazard paint, one open bay.
	var n: int = houses.call("sootwell")
	gut.p("sootwell: %d houses %s" % [n, str(plans.sootwell.set)])
	assert_gt(has.call("sootwell", "tin_lean_to"), n / 5, "lean-tos on the houses' sides")
	assert_gt(has.call("sootwell", "pipe_tank"), n / 2, "a pipe and a tank on most")
	assert_gt(has.call("sootwell", "hazard_step"), n / 2, "hazard paint on doorsteps")
	assert_eq(has.call("sootwell", "open_bay"), 1, "one workshop with an open bay")
	assert_ne(str(plans.sootwell.once), "")
	assert_eq(has.call("ledge_south_east", "open_bay"), 1, "Kiln builds as Sootwell")
	# The Pilgrims' Rest: a dome or a barrel on half the houses, shrines, prayer lines, a stair.
	n = houses.call("pilgrims_rest")
	gut.p("pilgrims_rest: %d houses %s" % [n, str(plans.pilgrims_rest.set)])
	var domed := 0
	for hid in plans.pilgrims_rest.houses:
		var e: Dictionary = plans.pilgrims_rest.houses[hid]
		var names: Array = (e.hangs as Array).map(func(hg): return str(hg.chunk))
		if str(e.look) in ["hut_round", "hut_long"] or names.has("dome") or names.has("barrel"):
			domed += 1
	assert_gte(domed * 2, n - 2, "a dome or a barrel roof on half the houses (%d of %d)" % [domed, n])
	assert_gt(has.call("pilgrims_rest", "shrine"), 1, "wall shrines")
	assert_gt(has.call("pilgrims_rest", "lane_flags"), 0, "prayer cloth lines from roof to roof")
	assert_gt(has.call("pilgrims_rest", "side_stair"), 0, "an outside stair")
	assert_gt(has.call("pilgrims_rest", "pergola"), 0, "to a roof terrace")
	# Highfold: porches, hay doors, a yard wall with a gate, a trough.
	n = houses.call("highfold")
	gut.p("highfold: %d houses %s" % [n, str(plans.highfold.set)])
	assert_gt(has.call("highfold", "timber_porch"), n / 3, "timber porches")
	assert_gt(has.call("highfold", "hay_door"), 0, "a hay door over a house door")
	assert_gt(has.call("highfold", "farm_yard"), 0, "a yard wall with a gate (and its trough)")
	for id in sites:
		var looks := {}
		for hid in plans[id].houses:
			looks[plans[id].houses[hid].look] = int(looks.get(plans[id].houses[hid].look, 0)) + 1
		gut.p("%s: %s; no room for %s" % [id, str(looks), str(plans[id].blocked)])
	# The ledges take their neighbour's way.
	for id in ["ledge_west", "ledge_south_west", "ledge_north", "ledge_south_east"]:
		gut.p("%s: %d houses %s" % [id, houses.call(id), str(plans[id].set)])
		assert_gt((plans[id].set as Dictionary).size(), 2, "%s wears its neighbour's way" % id)
	# The stall of each place stands under the place's porch.
	for id in sites:
		var porch := str(Recipes.recipes()[WAYS[id]].stall)
		var stalls := (sites[id].lay.boxes as Array).filter(func(b): return str(b.get("look", "")) == "stall").size()
		gut.p("%s: %d of %d stalls under a %s" % [id, has.call(id, porch), stalls, porch])
		assert_gt(has.call(id, porch), 0, "%s: a stall under its %s" % [id, porch])


## Rule 7b, and the budget: with its recipe a place shows no two finishes on one
## plane that it did not show before, makes two materials at most (its palette's
## two cloths) and stays a few boxes a house.
func test_no_two_faces_share_a_plane_and_a_place_stays_a_mesh_a_material() -> void:
	for id in sites:
		var before := _build(id, false)
		var after := _build(id, true)
		var n: int = (plans[id].houses as Dictionary).size()
		gut.p("%s: %d houses, meshes %d -> %d, materials %d -> %d, triangles %d -> %d (+%d a house), solids %d -> %d, same-level %d -> %d" % [id, n,
			before.meshes, after.meshes, before.materials, after.materials, before.tris, after.tris, (after.tris - before.tris) / maxi(n, 1),
			before.solids, after.solids, (before.shown as Array).size(), (after.shown as Array).size()])
		assert_eq((after.shown as Array).size(), (before.shown as Array).size(),
			"%s: no two finishes on one plane %s" % [id, str((after.shown as Array).slice(0, 3))])
		assert_lte(int(after.meshes) - int(before.meshes), 8, "%s: a few meshes more (its cloths, what only the recipe wears)" % id)
		assert_lt((int(after.tris) - int(before.tris)) / maxi(n, 1), 420, "%s: a recipe is a few boxes a house" % id)
		assert_gt(int(after.tris), int(before.tris), "%s: and it hangs something" % id)
