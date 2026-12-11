extends GutTest
## The stone shelves of the Red City (issue #1256; src/systems/world/
## heights_stone.gd, the recipe in content/look/heights_chunks.json
## `recipes.stone_block`, the stair in content/look/heights_city.json `stair`):
## a stone block has one of four ground floors and keeps its plot and height,
## an arcade is clear to walk under, and every stair street ends level with
## both shelves, has headroom, and keeps off the lifts, the ways through the
## rails and the towers.

const CoreScript := preload("res://src/systems/dataload/core_content.gd")
const Landforms := preload("res://src/systems/look/desert_landforms.gd")
const Heights := preload("res://src/systems/world/heights.gd")
const City := preload("res://src/systems/world/heights_city.gd")
const Stone := preload("res://src/systems/world/heights_stone.gd")
const Chunks := preload("res://src/systems/world/heights_chunks.gd")
const Kit := preload("res://src/systems/world/town_buildings.gd")

var planet: Dictionary
var sp: PlanetSphere
var centres: Array = []


func _mats() -> LookMaterials:
	var m := LookMaterials.new()
	m.style = TownStyle.parse("red_rock")
	return m


func before_all() -> void:
	var cc = CoreScript.new()
	cc.load_from()
	planet = PlanetGen.build("port_red", cc)
	sp = PlanetTerrain.for_planet(planet).sphere
	PlanetSphere.current = sp
	var g := WorldGround.new()
	g.setup({ "terrain": { "sphere_radius": sp.radius } })
	var h = Heights.new()
	add_child(h)
	h.setup(null, g, planet)
	h._start()
	centres = h.centres
	h.queue_free()


func before_each() -> void:
	Stone.shelf = true            # (as HeightsCity.dress_centre sets it for a shelf's block)


func after_each() -> void:
	Stone.shelf = false
	Stone.off = false
	Stone.centre = ""
	Stone.end_block = false
	Kit.audit = null


func _plan_of(i: int, lz := 10.0, plaza := false) -> Dictionary:
	return Stone.block_plan(i, 9.0, lz, 20.0, 3.2, plaza, true)


func test_a_stone_block_has_one_of_four_ground_floors_by_its_hash() -> void:
	var grounds := {}
	var uppers := {}
	var roofs := {}
	var sets := {}
	for i in 400:
		var p := _plan_of(i * 7 + 3, 8.0 + float(i % 7))
		assert_eq(p, _plan_of(i * 7 + 3, 8.0 + float(i % 7)), "the same block twice")
		grounds[str(p.ground)] = int(grounds.get(str(p.ground), 0)) + 1
		uppers[str(p.uppers)] = true
		roofs[str(p.roof)] = true
		sets[str(p.set)] = true
		assert_gte(float(p.clear), 2.2, "an arcade or a gate is 2.2 m clear or more")
		assert_eq(str(_plan_of(i * 7 + 3, 8.0 + float(i % 7), true).roof), "none", "a roof plaza keeps clear")
	for g in ["arcade", "shop", "shrine", "gateway"]:
		assert_gt(int(grounds.get(g, 0)), 40, "the %s ground floor is built (%s)" % [g, str(grounds)])
	for u in ["balconies", "shutters", "bay", "plain"]:
		assert_has(uppers, u)
	for r in ["pergola", "stair_hut", "tank", "washing"]:
		assert_has(roofs, r, "roofs are lived on")
	assert_gt(sets.size(), 60, "400 blocks, many sets (%d)" % sets.size())
	# A low block (no ground floor of its own) or a narrow one keeps a shut front.
	for i in 100:
		var low := Stone.block_plan(i, 6.0, 10.0, 6.4, 3.2, false, false)
		assert_true(str(low.ground) == "shop" or str(low.ground) == "shrine", "a low block does not open")
		assert_ne(str(Stone.block_plan(i, 9.0, 6.0, 20.0, 3.2, false, true).ground), "arcade", "nor a narrow one")
	# Every name the recipe lists is a chunk, a kind of its own, or `none`.
	var rc := Stone.recipe()
	for slot in ["over", "bench", "wall", "roof"]:
		for e in rc[slot]:
			assert_true(str(e[0]) == "none" or Chunks.names().has(str(e[0])), "%s is a chunk" % str(e[0]))
	for e in rc.gateway.yard:
		assert_true(Chunks.names().has(str(e[0])))
	Stone.off = true
	assert_true(_plan_of(5).is_empty(), "the switch turns the recipe off")
	Stone.off = false
	Stone.shelf = false
	assert_true(_plan_of(5).is_empty(), "a block that is not on a shelf (a quarter's tall lot) is left as it was")


func test_the_pilgrims_rest_has_more_shrines_and_the_crown_more_balconies_and_awnings() -> void:
	var count := func(id: String) -> Dictionary:
		Stone.centre = id
		var c := { "shrine": 0, "balconies": 0, "awning": 0 }
		for i in 600:
			var p := _plan_of(i * 11 + 1)
			if str(p.ground) == "shrine" or str(p.extra) == "shrine":
				c.shrine += 1
			if str(p.uppers) == "balconies":
				c.balconies += 1
			if bool(p.awning) or str(p.over) == "awning":
				c.awning += 1
		Stone.centre = ""
		return c
	var plain: Dictionary = count.call("")
	var rest: Dictionary = count.call("old_town")
	var crown: Dictionary = count.call("crown")
	assert_gt(int(rest.shrine), int(plain.shrine) * 13 / 10, "the Pilgrims' Rest: more shrines (%d over %d)" % [rest.shrine, plain.shrine])
	assert_gt(int(crown.balconies), int(plain.balconies) * 13 / 10, "the Crown: more balconies (%d over %d)" % [crown.balconies, plain.balconies])
	assert_gt(int(crown.awning), int(plain.awning) * 13 / 10, "and awnings (%d over %d)" % [crown.awning, plain.awning])
	# No neon on the Pilgrims' Rest: nothing of a stone shelf wears a neon.
	var mats := _mats()
	var rest_e: Dictionary = centres.filter(func(e): return str(e.id) == "old_town")[0]
	assert_eq(str(rest_e.look), "stone")
	assert_eq(float(rest_e.get("noir_below", 0.0)), 0.0, "stone from its foot up")
	var kit = Kit.new(mats, null)
	Stone.centre = "old_town"
	City.dress_centre([kit], mats, rest_e.plan, Transform3D.IDENTITY, "stone", 0.0, int(rest_e.seed), false, -1, 0.0, [], null, -INF,
		Callable(), rest_e.ways_up)
	for s in rest_e.stairs:
		City.stair(kit, mats, Transform3D.IDENTITY, s)
	var neons := {}
	for st in ["noir", "works", "market"]:
		for k in 6:
			neons[City.neon(mats, k, st).get_instance_id()] = true
	var root := Node3D.new()
	add_child_autofree(root)
	kit.flush_merged(root, Transform3D.IDENTITY)
	var worn := 0
	for ch in root.find_children("*", "GeometryInstance3D", true, false):
		var m: Material = (ch as GeometryInstance3D).material_override
		if m != null and neons.has(m.get_instance_id()):
			worn += 1
	assert_eq(worn, 0, "the Pilgrims' Rest has no neon")


## One block of each ground floor: no two finishes on one plane, the collider
## is the upper block plus what stands under it, and an arcade is clear.
func test_each_ground_floor_builds_with_no_two_finishes_on_one_plane_and_an_arcade_is_clear() -> void:
	var SameLevel = load("res://tests/same_level.gd")
	var mats := _mats()
	var lx := 9.0
	var lz := 11.0
	var h := 20.0
	var fl := float(City.data().floor_m)
	var want := { "arcade": 3, "shop": 2, "shrine": 2, "gateway": 3 }
	var got := {}
	for end in [false, true]:
		for i in range(1, 400):
			Stone.end_block = end
			var p := Stone.block_plan(i, lx, lz, h, fl, false, true)
			var g := str(p.ground)
			if int(got.get(g + str(end), 0)) >= int(want[g]):
				continue
			got[g + str(end)] = int(got.get(g + str(end), 0)) + 1
			Kit.audit = []
			var kit = Kit.new(mats, null)
			City.block(kit, mats, Transform3D.IDENTITY, lx, lz, h, "stone", i)
			Stone.end_block = false
			var solids: Array = (kit._solids as Array).duplicate()
			var root := Node3D.new()
			add_child_autofree(root)
			kit.flush_merged(root, Transform3D.IDENTITY)
			var audit: Array = Kit.audit
			Kit.audit = null
			var shown: Array = []
			var boxes: Array = []
			for e in audit:
				boxes.append_array(e.boxes)
				shown.append_array(SameLevel.seen(SameLevel.find(e.boxes)))
			assert_eq(shown.size(), 0, "%s block %d: no two finishes on one plane %s" % [g, i, str(shown.slice(0, 2))])
			if g == "arcade":
				var piers := Stone.piers(lz)
				# (The upper block, the back room, the piers; then the parapet's four and the roof's mast.)
				var big := solids.filter(func(s): return (s[1] as Vector3).y >= fl - 0.01 and (s[0] as Transform3D).origin.y < h)
				assert_eq(big.size(), 2 + piers.size(), "an arcade's collider is the upper block, the back room and the piers")
				# The walk under it: 2.2 m clear from the paving, between the back wall's
				# things and the piers, the whole front long.
				var sb := float(Stone.recipe().arcade.set_back)
				var pw := float(Stone.recipe().arcade.pier)
				var walk := AABB(Vector3(lx * 0.5 - sb + 1.0, 0.1, -lz * 0.5 + pw + 0.05), Vector3(sb - 1.0 - pw - 0.05, 2.1, lz - pw * 2.0 - 0.1))
				assert_gt(walk.size.x, 0.7, "room to walk")
				for b in boxes:
					var half: Vector3 = (b[1] as Vector3) * 0.5
					var o: Vector3 = (b[0] as Transform3D).origin
					assert_false(AABB(o - half, half * 2.0).intersects(walk), "nothing in the arcade's walk: %s" % str(b[2]))
				assert_gte(float(p.clear), 2.2)
			elif g == "gateway":
				var gw: Dictionary = Stone.recipe().gateway
				var gate := AABB(Vector3(lx * 0.5 - float(gw.depth), 0.1, Stone.door_z(lz) - float(gw.width) * 0.5 + 0.05),
					Vector3(float(gw.depth) + 1.0, 2.1, float(gw.width) - 0.1))
				for s in solids:
					var half: Vector3 = (s[1] as Vector3) * 0.5
					var o: Vector3 = (s[0] as Transform3D).origin
					assert_false(AABB(o - half, half * 2.0).intersects(gate), "the gate is open")
	for g in want:
		assert_gt(int(got.get(g + "false", 0)), 0, "a %s block was built" % g)


## Blocks keep their plots and heights: with the recipe on, every block's box
## is the box it had; a stair street takes the plots it stands on and moves
## no other.
func test_blocks_keep_their_plots_and_heights() -> void:
	var mats := _mats()
	for e in centres:
		if str(e.look) != "stone" and float(e.get("noir_below", 0.0)) <= 0.0:
			continue
		var boxes := func(ways: Array) -> Array:
			var kits: Array = []
			for j in int(City.data().far.sectors):
				kits.append(Kit.new(mats, null))
			var st: Dictionary = City.dress_centre(kits, mats, e.plan, Transform3D.IDENTITY, str(e.look), float(e.get("noir_below", 0.0)), int(e.seed), true, -1,
				0.0, e.get("bins", []), null, -INF, Callable(), ways)
			return (st.boxes as Array).map(func(b): return "%s %s" % [str(((b[0] as Transform3D).origin).snappedf(0.01)), str((b[1] as Vector3).snappedf(0.01))])
		var before: Array = boxes.call(e.lifts)
		var after: Array = boxes.call(e.ways_up)
		var had := {}
		for b in before:
			had[b] = true
		for b in after:
			assert_true(had.has(b), "%s: a block stands where it stood" % e.id)
		var gone := before.size() - after.size()
		gut.p("%s: %d of %d blocks give their plots to %d stair streets" % [e.id, gone, before.size(), (e.stairs as Array).size()])
		assert_lte(gone, (e.stairs as Array).size() * 4, "%s: a stair takes its own plots only (%d for %d stairs)" % [e.id, gone, (e.stairs as Array).size()])


func _inside(b: Array, p: Vector3) -> bool:
	var q: Vector3 = (b[0] as Transform3D).affine_inverse() * p
	var half: Vector3 = (b[1] as Vector3) * 0.5
	return absf(q.x) < half.x and absf(q.y) < half.y and absf(q.z) < half.z


func test_every_stair_street_ends_level_with_both_shelves_with_headroom_off_the_lifts_rails_and_towers() -> void:
	var mats := _mats()
	var sc: Dictionary = City.data().stair
	var head := float(sc.headroom_m)
	var total := 0
	var by_centre := {}
	for e in centres:
		var stairs: Array = e.stairs
		by_centre[str(e.id)] = stairs.size()
		if stairs.is_empty():
			continue
		total += stairs.size()
		var tiers: Array = e.plan.tiers
		# Everything of the city that could stand over a stair: the blocks, the
		# towers, the lifts' decks, and the stairs themselves.
		var kits: Array = []
		for j in int(City.data().far.sectors):
			kits.append(Kit.new(mats, null))
		var st: Dictionary = City.dress_centre(kits, mats, e.plan, Transform3D.IDENTITY, str(e.look), float(e.get("noir_below", 0.0)), int(e.seed), true, -1,
			Heights.GATE_KEEP_M if e.gate else 0.0, e.get("bins", []), null, -INF, Callable(), e.ways_up)
		var over: Array = (st.boxes as Array).duplicate()
		for t in e.towers:
			for b in City.tower(kits[0], mats, t.xf, float(t.h), float(t.w), str(t.look), int(t.i), true):
				over.append([(t.xf as Transform3D) * (b[0] as Transform3D), b[1]])
		for l in e.lifts:
			over.append_array(City.lift_deck(null, mats, Transform3D.IDENTITY, l))
		for s in stairs:
			over.append_array(City.stair_boxes(s))
		var per_step := {}
		for s in stairs:
			var k := int(s.k)
			per_step[k] = int(per_step.get(k, 0)) + 1
			var yb := float(tiers[k].top)
			var yt := float(tiers[k + 1].top)
			assert_true((sc.styles as Array).has(str(s.style)), "%s: on a shelf of its own style" % e.id)
			var xf: Transform3D = s.xf
			var walk := Stone.stair_walk(s, sc)
			var foot: Vector3 = xf * walk[0]
			var top: Vector3 = xf * walk[walk.size() - 1]
			# Level with both shelves: its foot on the lower street, its deck's end
			# on the upper shelf, a body's step (0.12 m) over it.
			assert_almost_eq(foot.y, yb, 0.001, "%s: its foot is the lower street" % e.id)
			assert_almost_eq(City.rock_height(e.plan, Vector2(foot.x, foot.z)), yb, 0.05, "%s: which is the lower shelf" % e.id)
			assert_between(top.y - yt, 0.0, 0.121, "%s: its deck is level with the upper street" % e.id)
			assert_almost_eq(City.rock_height(e.plan, Vector2(top.x, top.z)), yt, 0.05, "%s: its deck lands on the upper shelf" % e.id)
			var inside_rail: float = RockMountain.wall(tiers[k + 1], float(s.land_a), yt) - City.EDGE_M
			assert_lt(Vector2(top.x, top.z).distance_to(tiers[k + 1].centre), inside_rail, "%s: inside its rail" % e.id)
			# Two flights of whole steps a body can climb.
			assert_almost_eq(float(s.n) * float(s.rise) * 2.0, float(s.top) - float(s.bottom), 0.001)
			assert_lte(float(s.rise), float(sc.rise) + 0.0001)
			assert_lt(rad_to_deg(atan2(float(s.rise), float(s.run))), 40.0, "no steeper than a body walks")
			# Headroom over every step of the walk.
			var low := 0
			for p in walk:
				var at: Vector3 = xf * p
				for b in over:
					for dy: float in [0.45, 1.0, 1.6, head]:
						if _inside(b, at + Vector3(0, dy, 0)):
							low += 1
			assert_eq(low, 0, "%s: %.1f m of headroom up stair %d" % [e.id, head, int(s.i)])
			# Off the lifts: their tubes, and their decks on the shelf it lands on.
			var mid: Vector2 = s.pc
			for l in e.lifts:
				if int(l.k) == k:
					assert_gt(absf(angle_difference(float(l.a), float(s.a))), float(l.half) + float(s.half), "%s: off the lift's tube" % e.id)
					assert_gt(absf(angle_difference(float(l.a), float(s.land_a))), float(l.land_half) + float(s.land_half), "%s: and off its deck" % e.id)
			# Off the towers.
			for t in e.towers:
				var tp := Vector2((t.xf as Transform3D).origin.x, (t.xf as Transform3D).origin.z)
				assert_gt(tp.distance_to(mid), float(t.w) * 0.7 + float(s.len) * 0.5, "%s: off the towers" % e.id)
			# Off the ways through the rails (issue #1111): no road or bridge meets
			# the edge where its deck crosses it, nor the gate's side.
			var t1: Dictionary = tiers[k + 1]
			var la := float(s.land_a)
			var lh := float(s.land_half)
			var q0: Vector2 = (t1.centre as Vector2) + Vector2.from_angle(la - lh) * (RockMountain.wall(t1, la - lh, yt) - City.EDGE_M)
			var q1: Vector2 = (t1.centre as Vector2) + Vector2.from_angle(la + lh) * (RockMountain.wall(t1, la + lh, yt) - City.EDGE_M)
			assert_false(City.rail_open(e.get("bins", []), q0, q1, yt, float(City.data().rail.height),
				minf(Heights.GATE_KEEP_M, float(City.data().rail.gate_half_m)) if e.gate else 0.0), "%s: off the rail's gaps" % e.id)
			assert_false(City._in_ways((t1.smooth as Array) + (tiers[k].smooth as Array), float(s.a), float(s.half)), "%s: off the rock's ramps" % e.id)
		for k in per_step:
			assert_lte(int(per_step[k]), int(sc.per_step), "about two a shelf")
	gut.p("stair streets: %s" % str(by_centre))
	assert_gt(total, 3, "the stone shelves have stair streets (%s)" % str(by_centre))
	for id in ["crown", "old_town"]:
		assert_gt(int(by_centre.get(id, 0)), 0, "%s has a stair street" % id)
	for e in centres:
		if str(e.look) != "stone":
			assert_eq(int(by_centre.get(str(e.id), 0)), 0, "%s (noir) has none" % e.id)


func test_a_stair_is_solid_steps_rails_a_lamp_and_a_shrine_with_no_two_finishes_on_one_plane() -> void:
	var SameLevel = load("res://tests/same_level.gd")
	var mats := _mats()
	var sc: Dictionary = City.data().stair
	var s := {}
	for e in centres:
		if not (e.stairs as Array).is_empty():
			s = e.stairs[0]
			break
	assert_false(s.is_empty())
	if s.is_empty():
		return
	Kit.audit = []
	var kit = Kit.new(mats, null)
	var frame: Transform3D = (s.xf as Transform3D).affine_inverse()      # (so the audit's boxes are in the stair's own frame)
	City.stair(kit, mats, frame, s)
	var solids: Array = (kit._solids as Array).duplicate()
	var root := Node3D.new()
	add_child_autofree(root)
	kit.flush_merged(root, Transform3D.IDENTITY)
	var audit: Array = Kit.audit
	Kit.audit = null
	var boxes: Array = []
	var shown: Array = []
	for e in audit:
		boxes.append_array(e.boxes)
		shown.append_array(SameLevel.seen(SameLevel.find(e.boxes)))
	assert_eq(shown.size(), 0, "no two finishes on one plane %s" % str(shown.slice(0, 2)))
	assert_gte(boxes.size(), int(s.n) * 2 + 20, "two flights of steps, rails, landings")
	var lamp := City.glow(mats, Color(str(City.data().stone.lamp)), float(City.data().stone.lamp_energy))
	assert_true(boxes.any(func(b): return int(b[3]) == lamp.get_instance_id()), "a lamp on its landing")
	assert_gt(Chunks.hang(Kit.new(mats, null), Chunks.paints(City.facade_pal(kit, mats, "stone"), 1, lamp, lamp), "shrine", Transform3D.IDENTITY), 0)
	# Solid: two slopes to walk, the landing, the deck, and a rail on every open side.
	var slopes := solids.filter(func(c): return absf((c[0] as Transform3D).basis.y.y) < 0.99 and (c[1] as Vector3).x > 1.0)
	assert_eq(slopes.size(), 2, "a slope under each flight")
	assert_gte(solids.size(), 14, "landings, piers and rails are solid (%d)" % solids.size())
	# The walk stands on something solid the whole way (within a step of it).
	var off := 0
	for p in Stone.stair_walk(s, sc).slice(2):            # (its first two are on the street)
		var under := false
		for c in solids:
			for dy: float in [0.05, -0.05, -0.15, -0.25]:
				under = under or _inside(c, p + Vector3(0, dy, 0))
		if not under:
			off += 1
	assert_eq(off, 0, "solid under every step of the walk")
	# Far off it is a handful of boxes.
	var far = Kit.new(mats, null)
	Kit.audit = []
	City.stair(far, mats, frame, s, true)
	var far_solid := (far._solids as Array).size()
	var froot := Node3D.new()
	add_child_autofree(froot)
	far.flush_merged(froot, Transform3D.IDENTITY)
	var fboxes := 0
	for e in (Kit.audit as Array):
		fboxes += (e.boxes as Array).size()
	Kit.audit = null
	assert_lt(fboxes, 14, "the far stair is plain (%d boxes)" % fboxes)
	assert_eq(far_solid, 0, "and not solid")
