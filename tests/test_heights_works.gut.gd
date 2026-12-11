extends GutTest
## Issue #1257: the works district (src/systems/world/heights_works.gd, the
## recipe in content/look/heights_chunks.json `recipes.works`, the gantry's
## numbers in heights_city.json `districts.works.gantry`), on Sootwell Foundry
## and Kiln Stair as the game builds them: four ground floors, open bays you
## walk into, a gantry walk that is level end to end with a stair to the
## street, clear of the lifts and the rail's gaps; nothing on another's plane,
## no new material, a bounded share more triangles.

const CoreScript := preload("res://src/systems/dataload/core_content.gd")
const Landforms := preload("res://src/systems/look/desert_landforms.gd")
const Heights := preload("res://src/systems/world/heights.gd")
const City := preload("res://src/systems/world/heights_city.gd")
const Works := preload("res://src/systems/world/heights_works.gd")
const Chunks := preload("res://src/systems/world/heights_chunks.gd")
const Scenes := preload("res://src/systems/world/street_scenes.gd")
const Scene := preload("res://src/systems/world/street_scene.gd")
const Kit := preload("res://src/systems/world/town_buildings.gd")

const IDS := ["foundry", "kiln"]
const SHELVED := ["foundry"]        ## Kiln Stair's rock is a ledge: one block on a shelf, the rest its foot row. No bay and no gantry fits there.

var planet: Dictionary
var sites := {}                 # id -> { e, keep, lifts, st }


func _mats() -> LookMaterials:
	var m := LookMaterials.new()
	m.style = TownStyle.parse("red_rock")
	return m


func _kits(mats: LookMaterials) -> Array:
	var out: Array = []
	for i in int(City.data().far.sectors):
		out.append(Kit.new(mats, null))
	return out


func before_all() -> void:
	var cc = CoreScript.new()
	cc.load_from()
	planet = PlanetGen.build("port_red", cc)
	var sp: PlanetSphere = PlanetTerrain.for_planet(planet).sphere
	var data: Dictionary = Landforms.heights_of(planet.cfg)
	var spots := {}
	for m in Landforms.mountain_spots(Landforms.load_for(planet), sp):
		spots[str(m.id)] = m
	var roads: Array = RoadNetwork.plan(planet, sp)
	# As Heights._start: every centre on its rock, the roads in the air, then
	# each centre's keep, towers and lifts.
	var all: Array = []
	var ways: Array = []
	var k := 0
	for c in (data.get("centres", []) as Array) + (data.get("villages", []) as Array):
		k += 1
		var m: Dictionary = spots.get(str(c.rock), {})
		if m.is_empty():
			continue
		var e := Heights.site(c, sp, m, k)
		var w := Heights.way_of(c, sp, m)
		if not w.is_empty():
			Heights.way_piers(w, sp, roads)
			e["way"] = w
			ways.append(w)
		all.append(e)
	var sky := Heights.skyway_of(data, sp, spots.values(), roads, ways)
	if not sky.is_empty():
		ways.append(sky)
	var mats := _mats()
	for e: Dictionary in all:
		if not IDS.has(str(e.id)):
			continue
		var keep = City.keep_bins(Heights.keep_out(e, sp, spots.values(), roads, ways))
		e.towers = (e.towers as Array).filter(func(t): return not City.in_keep(keep, Vector2(t.xf.origin.x, t.xf.origin.z),
			0.0, Vector2.ONE * float(t.w) * 0.7, float(t.xf.origin.y) + float(t.h), true))
		var gate_keep: float = Heights.GATE_KEEP_M if e.gate else 0.0
		var lifts := City.lift_spots(e.plan, int(e.seed), gate_keep, keep, e.towers, false)
		var st: Dictionary = City.dress_centre(_kits(mats), mats, e.plan, e.rock, e.look, float(e.get("noir_below", 0.0)), e.seed, true, -1,
			gate_keep, keep, null, -INF, Callable(), lifts, [], e.towers)
		sites[str(e.id)] = { "e": e, "keep": keep, "lifts": lifts, "st": st }
		gut.p("%s: look %s, %d blocks, %d fronts, %d bays, %d gantries, %d lifts, %d towers" % [e.id, e.look, int(st.blocks),
			(st.fronts as Array).size(), (st.bays as Array).size(), (st.gantries as Array).size(), lifts.size(), (e.towers as Array).size()])


func _in_box(b: Array, p: Vector3) -> bool:
	var l: Vector3 = (b[0] as Transform3D).affine_inverse() * p
	var half: Vector3 = (b[1] as Vector3) * 0.5
	return absf(l.x) < half.x and absf(l.y) < half.y and absf(l.z) < half.z


func _in_boxes(boxes: Array, p: Vector3) -> bool:
	for b in boxes:
		if _in_box(b, p):
			return true
	return false


## A gantry's pieces as flat boxes on its shelf: [middle (x, z), the way its
## length runs, half sizes (along, across)].
func _footprints(g: Dictionary) -> Array:
	var out: Array = []
	var w := float(g.width)
	for sg: Dictionary in g.segs:
		var xf: Transform3D = sg.xf
		var c := xf * Vector3(float(sg.x0) + w * 0.5, 0.0, (float(sg.z0) + float(sg.z1)) * 0.5)
		out.append([Vector2(c.x, c.z), Vector2(xf.basis.z.x, xf.basis.z.z).normalized(), Vector2((float(sg.z1) - float(sg.z0)) * 0.5, w * 0.5)])
	for l: Dictionary in g.links:
		var d: Vector3 = (l.p1 as Vector3) - (l.p0 as Vector3)
		var m: Vector3 = ((l.p0 as Vector3) + (l.p1 as Vector3)) * 0.5
		out.append([Vector2(m.x, m.z), Vector2(d.x, d.z).normalized(), Vector2(Vector2(d.x, d.z).length() * 0.5 + 0.25, w * 0.5)])
	var st: Dictionary = g.stair
	var sxf: Transform3D = st.xf
	var sc := sxf * Vector3(float(st.x), 0.0, (float(st.z_end) + float(st.z_bot)) * 0.5)
	out.append([Vector2(sc.x, sc.z), Vector2(sxf.basis.z.x, sxf.basis.z.z).normalized(), Vector2(absf(float(st.z_end) - float(st.z_bot)) * 0.5, float(st.w) * 0.5)])
	return out


func test_a_works_block_has_one_of_four_ground_floors_and_the_same_block_the_same_one() -> void:
	var nr := City.look_of("works")
	var fl := float(City.data().floor_m)
	var kinds := {}
	Works.site = { "k": 0, "free": 99.0 }
	for i in 600:
		var lz := 8.0 + float(i % 7)
		var p := Works.plan(nr, 9.0, lz, 16.0 + float(i % 3) * 4.0, fl, i * 31 + 7)
		assert_eq(p, Works.plan(nr, 9.0, lz, 16.0 + float(i % 3) * 4.0, fl, i * 31 + 7), "the same block twice")
		kinds[p.kind] = int(kinds.get(p.kind, 0)) + 1
		# Everything on its front is on its wall, and a chunk of the kit.
		for e in p.front:
			assert_true(Chunks.names().has(str(e[0])), "%s is a chunk" % str(e[0]))
			assert_lte(absf(float(e[1])) + float(Chunks.chunk(str(e[0])).get("half", 0.5)), lz * 0.5 + 0.001, "%s %s is on a %s m front" % [p.kind, e[0], lz])
		if p.has("bay"):
			assert_gte(lz * 0.5 - absf(float(p.bay.z)) - float(p.bay.w) * 0.5, 1.0, "a bay leaves a wall each side")
	gut.p("ground floors of 600 blocks: %s" % str(kinds))
	for kd in ["roller", "dock", "plate", "bay"]:
		assert_gt(int(kinds.get(kd, 0)), 20, "%s is built" % kd)
	# A dock needs its street; the foot row (on the land's slope) has no bay.
	Works.site = { "k": 0, "free": 3.8 }
	for i in 300:
		assert_ne(str(Works.plan(nr, 9.0, 11.0, 16.0, fl, i).kind), "dock", "no dock on a narrow street")
	Works.site = { "k": -1, "free": 99.0 }
	for i in 300:
		assert_ne(str(Works.plan(nr, 9.0, 11.0, 16.0, fl, i).kind), "bay", "no bay on the foot row")
	Works.site = { "k": 0, "free": 99.0 }
	assert_eq(Works.plan(City.look_of("noir"), 9.0, 11.0, 16.0, fl, 5), {}, "plain noir keeps its ground floor")
	assert_eq(Works.plan(City.look_of("market"), 9.0, 11.0, 16.0, fl, 5), {}, "and the market")


func test_both_works_centres_are_the_works() -> void:
	for id in IDS:
		assert_true(sites.has(id), "%s is built" % id)
		if sites.has(id):
			assert_eq(str(sites[id].e.look), "works")


## Headless test of the issue: every open bay is 2.2 m clear or more (and you
## can stand in it: it is hollow to the colliders' boxes).
func test_every_open_bay_is_clear_and_hollow() -> void:
	var fl := float(City.data().floor_m)
	assert_lt((sites.kiln.st.fronts as Array).size(), 4, "Kiln Stair has next to no shelf (if it gets one, add it to SHELVED)")
	for id in SHELVED:
		var st: Dictionary = sites[id].st
		var bays: Array = st.bays
		var fronts := (st.fronts as Array).filter(func(f): return str(f.get("style", "works")) == "works")
		assert_gt(bays.size(), 0, "%s has open bays" % id)
		gut.p("%s: %d bays of %d works fronts (one in %.1f)" % [id, bays.size(), fronts.size(), float(fronts.size()) / maxf(1.0, float(bays.size()))])
		assert_between(float(fronts.size()) / maxf(1.0, float(bays.size())), 5.0, 14.0, "%s: about one block in eight" % id)
		for f: Dictionary in bays:
			var b: Dictionary = f.bay
			assert_gte(float(b.clear), 2.2, "a bay is 2.2 m clear or more")
			assert_lt(float(b.clear), fl, "under its own storey")
			assert_gte(float(b.w), 3.0)
			assert_gte(float(b.d), 2.5)
			var xf: Transform3D = f.xf
			var lx := float(f.lx)
			# Inside it, from the street in to its back wall, feet to head: no box.
			for dx in [0.3, float(b.d) * 0.5, float(b.d) - 0.3]:
				for dz in [-float(b.w) * 0.5 + 0.3, 0.0, float(b.w) * 0.5 - 0.3]:
					for y in [0.3, 1.1, float(b.clear) - 0.1]:
						assert_false(_in_boxes(st.boxes, xf * Vector3(lx * 0.5 - float(dx), float(y), float(b.z) + float(dz))), "the bay is open inside")
			# Round it: its two side walls, its back wall and its lintel are solid.
			assert_true(_in_boxes(st.boxes, xf * Vector3(lx * 0.5 - 1.0, 1.1, float(b.z) - float(b.w) * 0.5 - 0.3)), "a wall on one side")
			assert_true(_in_boxes(st.boxes, xf * Vector3(lx * 0.5 - 1.0, 1.1, float(b.z) + float(b.w) * 0.5 + 0.3)), "and the other")
			assert_true(_in_boxes(st.boxes, xf * Vector3(lx * 0.5 - float(b.d) - 0.3, 1.1, float(b.z))), "a back wall")
			assert_true(_in_boxes(st.boxes, xf * Vector3(lx * 0.5 - 1.0, float(b.clear) + 0.2, float(b.z))), "a lintel over it")
			assert_true(_in_boxes(st.boxes, xf * Vector3(0.0, fl + 1.0, float(b.z))), "and the block over it")


## Headless test of the issue: every gantry is level end to end, its stair
## meets the street, and it keeps off the lifts and the rail's gaps.
func test_every_gantry_is_level_meets_the_street_and_keeps_off_the_lifts_and_the_rails_gaps() -> void:
	var d := City.data()
	var fl := float(d.floor_m)
	var rt := float(d.lift.car_radius) + 0.35
	assert_eq((sites.kiln.st.gantries as Array).size(), 0, "no run of four blocks on Kiln Stair's one shelf")
	for id in SHELVED:
		var e: Dictionary = sites[id].e
		var st: Dictionary = sites[id].st
		var tiers: Array = e.plan.tiers
		var gs: Array = st.gantries
		assert_eq(gs.size(), 1, "%s has a gantry walk" % id)
		for g: Dictionary in gs:
			var cfg: Dictionary = City.look_of(str(g.style)).gantry
			var k := int(g.k)
			var y := float(tiers[k].top)
			var segs: Array = g.segs
			gut.p("%s: a gantry on shelf %d (%.1f m), %d blocks, %d spans, deck at %.2f" % [id, k, y, segs.size(), (g.links as Array).size(), float(g.top)])
			assert_between(segs.size(), int(cfg.blocks[0]), int(cfg.blocks[1]), "along four or five blocks")
			assert_eq((g.links as Array).size(), segs.size() - 1, "a span over every gap")
			# On the widest shelf of the centre that has works blocks with room.
			# Level: every deck stands on a block that stands on the shelf, at one
			# height; a span lies from one deck's end to the next one's start.
			assert_almost_eq(float(g.top), y + fl + float(cfg.lift), 0.001, "at the first floor")
			for j in segs.size():
				var sg: Dictionary = segs[j]
				var xf: Transform3D = sg.xf
				assert_almost_eq(xf.origin.y, y, 0.001, "its block stands on the shelf")
				assert_true(xf.basis.y.is_equal_approx(Vector3.UP), "and stands up")
				assert_almost_eq(City.rock_height(e.plan, Vector2(xf.origin.x, xf.origin.z)), y, 0.01)
				assert_gt(float(sg.x0), 0.0)
			for j in (g.links as Array).size():
				var l: Dictionary = g.links[j]
				assert_almost_eq((l.p0 as Vector3).y, float(g.top), 0.001, "a span is level")
				assert_almost_eq((l.p1 as Vector3).y, float(g.top), 0.001)
				var a: Dictionary = segs[j]
				var b: Dictionary = segs[j + 1]
				var end_a: Vector3 = (a.xf as Transform3D) * Vector3(float(a.x0) + float(g.width) * 0.5, fl + float(cfg.lift), float(a.z1))
				var start_b: Vector3 = (b.xf as Transform3D) * Vector3(float(b.x0) + float(g.width) * 0.5, fl + float(cfg.lift), float(b.z0))
				assert_lt(end_a.distance_to(l.p0), 0.01, "from one deck's end")
				assert_lt(start_b.distance_to(l.p1), 0.01, "to the next one's start")
				assert_lte(Vector2(l.p1.x - l.p0.x, l.p1.z - l.p0.z).length(), float(cfg.link_max))
			assert_lte(float(g.step), 0.03, "a span is no step to speak of under the decks")
			# The stair: from the deck's level down to the street, on the shelf.
			var sr: Dictionary = g.stair
			var sxf: Transform3D = sr.xf
			var foot: Vector3 = sxf * Vector3(float(sr.x), 0.0, float(sr.z_bot))
			var head: Vector3 = sxf * Vector3(float(sr.x), fl + float(cfg.lift), float(sr.z_top))
			assert_almost_eq(foot.y, y, 0.001, "its stair meets the street")
			assert_almost_eq(City.rock_height(e.plan, Vector2(foot.x, foot.z)), y, 0.01, "which is the shelf's")
			var past: Vector3 = sxf * Vector3(float(sr.x), 0.0, float(sr.z_bot) - float(sr.s) * 1.0)
			assert_almost_eq(City.rock_height(e.plan, Vector2(past.x, past.z)), y, 0.01, "with street to step onto")
			assert_almost_eq(head.y, float(g.top), 0.001, "and its head the deck")
			var pitch := rad_to_deg(atan2(head.y - foot.y, absf(float(sr.z_top) - float(sr.z_bot))))
			assert_between(pitch, 20.0, 40.0, "a stair you can walk (%.1f degrees)" % pitch)
			assert_false(_in_boxes(st.boxes, foot + Vector3(0, 0.5, 0)), "its foot is in no block")
			# Off the lifts: a tube on this shelf, a landing deck onto it.
			var prints := _footprints(g)
			for l: Dictionary in sites[id].lifts:
				var dir := Vector2.from_angle(float(l.a))
				var spots: Array = []
				if int(l.k) == k:
					spots.append([l.p as Vector2, rt + 1.0])
				if int(l.k) + 1 == k:
					spots.append([(l.p as Vector2) + dir * float(l.deck[0]), float(d.lift.deck_w) * 0.5 + 1.0])
				for s: Array in spots:
					for fp: Array in prints:
						var rel: Vector2 = (s[0] as Vector2) - (fp[0] as Vector2)
						var ax: Vector2 = fp[1]
						var q := Vector2(maxf(absf(rel.dot(ax)) - float(fp[2].x), 0.0), maxf(absf(rel.dot(ax.orthogonal())) - float(fp[2].y), 0.0))
						assert_gt(q.length(), float(s[1]), "%s: the gantry keeps off a lift" % id)
			# Off the rail's gaps: the ways up onto this shelf, a road in the air.
			for fp: Array in prints:
				var rel: Vector2 = (fp[0] as Vector2) - (tiers[k].centre as Vector2)
				assert_false(City._in_ways(tiers[k].smooth, rel.angle(), 0.0), "%s: no piece in a way up" % id)
				if k + 1 < tiers.size():
					assert_false(City._in_ways(tiers[k + 1].smooth, ((fp[0] as Vector2) - (tiers[k + 1].centre as Vector2)).angle(), 0.0), "nor in one on")
				assert_false(City.in_keep(sites[id].keep, fp[0], (fp[1] as Vector2).angle(), fp[2], float(g.top) + 1.0), "nor under a road in the air")
				assert_almost_eq(City.rock_height(e.plan, fp[0]), y, 0.01, "%s: every piece is over its own shelf" % id)
			for t in e.towers:
				var to: Vector3 = (t.xf as Transform3D).origin
				if to.y < float(g.top) + 2.0 and to.y + float(t.h) > y:
					for fp: Array in prints:
						assert_gt(Vector2(to.x, to.z).distance_to(fp[0]), float(t.w) * 0.5 + 0.5, "clear of a tower")


## One of the shelf's own folk is in a bay: a street scene's figure, nobody new
## and nobody who sells.
func test_a_bay_has_one_of_the_shelfs_folk_at_its_forge_or_bench() -> void:
	for id in sites:
		var e: Dictionary = sites[id].e
		var st: Dictionary = sites[id].st
		var life := Heights.life_of(planet, id)
		var cfg := Scenes.settings(life)
		if cfg.is_empty():
			gut.p("%s has no street scenes" % id)
			continue
		var recs := Scenes.plan_shelves(st.fronts, life, int(e.seed), e.towers)
		# (Nobody new: a bay takes the shelf's next scene, so the shelves have
		# about as many scenes as with no bays, each bay's being one figure.)
		var plain: Array = []
		for f: Dictionary in st.fronts:
			var g := f.duplicate()
			g.erase("bay")
			plain.append(g)
		var before := Scenes.plan_shelves(plain, life, int(e.seed), e.towers)
		var heads := func(list: Array) -> int:
			var n := 0
			for s in list:
				n += (s.people as Array).size()
			return n
		gut.p("%s: with no bays %d scenes and %d figures; with them %d and %d" % [id, before.size(), heads.call(before), recs.size(), heads.call(recs)])
		assert_lte(int(heads.call(recs)), int(heads.call(before)) * 115 / 100 + 2, "the shelves' figures are the shelves' own count, give or take")
		var in_bays := recs.filter(func(s): return str(s.spot) == "bay")
		var open := (st.bays as Array).filter(func(f): return not bool(f.land))
		gut.p("%s: %d shelf scenes, %d of them in the %d bays" % [id, recs.size(), in_bays.size(), open.size()])
		assert_eq(in_bays.size(), open.size(), "every bay has its figure")
		var folk: Array = Scenes.folk_of(life, cfg).resident
		for s: Dictionary in in_bays:
			assert_eq((s.people as Array).size(), 1, "one figure")
			assert_has(folk, s.people[0], "one of the shelf's own")
			assert_has(["bay_forge", "bay_bench"], str(s.kind))
			var at: Vector3 = (s.xf as Transform3D).origin
			assert_false(_in_boxes(st.boxes, at + Vector3(0, 1.0, 0)), "who stands in the open bay")
			var kit = Kit.new(_mats(), null)
			var spec: Dictionary = Scene.dress(str(s.kind), kit, Transform3D.IDENTITY, Vector2(float(s.w), float(s.d)), int(s.seed))
			assert_eq((spec.people as Array).size(), 1, "posed, with nothing to sell")
			assert_true((spec.get("use", {}) as Dictionary).is_empty())
		# The other scenes keep off a works block's doors, dock and bay.
		for s: Dictionary in recs:
			if str(s.spot) != "bay":
				assert_false(_in_boxes(st.boxes, (s.xf as Transform3D).origin + Vector3(0, 0.5, 0)), "a scene is in no block")


## What it costs, on the city test's rock: the works with its new ground floors
## against the works as it was (Works.off). Boxes only, in the materials the
## works has; none on another's plane (RENDER_RULES 7b); one more mesh a wedge
## at most (the footbridges' deck, where a wedge had no footbridge).
func test_the_works_costs_a_bounded_share_more_and_makes_no_material() -> void:
	var SameLevel = load("res://tests/same_level.gd")
	var data := Landforms.load_data()
	var plan := {}
	for v in data.mountain_sets.heights.variants:
		if v.id == "terrace_city":
			plan = RockMountain.plan(v, data.mountain)
	var mats := _mats()
	var lifts := City.lift_spots(plan, 3, 0.0, [], [], false)
	var made := {}
	for was in [true, false]:
		Works.off = was
		Kit.audit = []
		var kits := _kits(mats)
		var st: Dictionary = City.dress_centre(kits, mats, plan, Transform3D.IDENTITY, "works", 0.0, 3, false, -1, 0.0, [], null, -INF, Callable(), lifts)
		var tris := 0
		var mat_ids := {}
		var most := 0
		var solids := 0
		for kit in kits:
			solids += (kit._solids as Array).size()
			var root := Node3D.new()
			add_child_autofree(root)
			kit.flush_merged(root, Transform3D.IDENTITY)
			var meshes := root.find_children("*", "MeshInstance3D", true, false)
			most = maxi(most, meshes.size())
			for ch in meshes:
				var m: Mesh = (ch as MeshInstance3D).mesh
				mat_ids[(ch as MeshInstance3D).material_override.get_instance_id()] = true
				for s in m.get_surface_count():
					var idx: int = m.surface_get_array_index_len(s)
					tris += (idx if idx > 0 else m.surface_get_array_len(s)) / 3
		var audit: Array = Kit.audit
		Kit.audit = null
		var shown: Array = []
		for a in audit:
			shown.append_array(SameLevel.seen(SameLevel.find(a.boxes)))
		made[was] = { "st": st, "tris": tris, "mats": mat_ids, "most": most, "solids": solids, "shown": shown }
	Works.off = false
	var on: Dictionary = made[false]
	var off: Dictionary = made[true]
	gut.p("the works on the test rock: %d blocks; triangles %d -> %d (%+.1f%%); colliders %d -> %d; most meshes a wedge %d -> %d; materials %d -> %d; %d gantries, %d bays" % [
		int(on.st.blocks), int(off.tris), int(on.tris), 100.0 * (float(on.tris) / float(off.tris) - 1.0), int(off.solids), int(on.solids),
		int(off.most), int(on.most), (off.mats as Dictionary).size(), (on.mats as Dictionary).size(), (on.st.gantries as Array).size(), (on.st.bays as Array).size()])
	assert_eq((on.shown as Array).size(), 0, "no two finishes on one plane %s" % str((on.shown as Array).slice(0, 3)))
	assert_eq(int(on.st.blocks), int(off.st.blocks), "blocks keep their plots")
	for j in (on.st.boxes as Array).size():
		if j < (off.st.boxes as Array).size() and (on.st.boxes as Array).size() == (off.st.boxes as Array).size():
			assert_eq(on.st.boxes[j], off.st.boxes[j])
	assert_eq((off.st.gantries as Array).size(), 0)
	assert_eq((on.st.gantries as Array).size(), 1, "one gantry a centre")
	assert_lt(int(on.tris), int(off.tris) * 110 / 100, "within 10% of the works as it was")
	# (A kit's own materials are made a kit, so the two builds are counted, not matched.)
	assert_lte((on.mats as Dictionary).size(), (off.mats as Dictionary).size(), "no material the works did not have")
	assert_lte(int(on.most), int(off.most), "a wedge is a mesh a material still, and no more of them")
