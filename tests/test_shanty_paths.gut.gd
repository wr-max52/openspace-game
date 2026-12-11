extends GutTest
## Issue #1260 (epic #1250): the stair paths up through the shanty belt
## (HeightsPaths) and what the shacks beside them do (HeightsCity.shanty), on
## the Crown and on Lantern Market as the game lays them. Every path joins the
## ground to the first shelf with no step higher than 0.3 m and no gap, keeps
## off the roads, the lift's side and the neighbouring rocks, and every door
## beside a path is at a landing. The belt keeps its footprint, a path adds no
## material to a wedge, and nothing of it shares a plane with another finish.

const CoreScript := preload("res://src/systems/dataload/core_content.gd")
const Landforms := preload("res://src/systems/look/desert_landforms.gd")
const Heights := preload("res://src/systems/world/heights.gd")
const City := preload("res://src/systems/world/heights_city.gd")
const Paths := preload("res://src/systems/world/heights_paths.gd")
const Chunks := preload("res://src/systems/world/heights_chunks.gd")
const Kit := preload("res://src/systems/world/town_buildings.gd")

var sites: Array = []          # { e, keep, ground, boxes, lifts, paths } a centre
var mats: LookMaterials


func before_all() -> void:
	var cc = CoreScript.new()
	cc.load_from()
	var planet: Dictionary = PlanetGen.build("port_red", cc)
	var sp: PlanetSphere = PlanetTerrain.for_planet(planet).sphere
	var data: Dictionary = Landforms.heights_of(planet.cfg)
	var spots := {}
	for m in Landforms.mountain_spots(Landforms.load_for(planet), sp):
		spots[str(m.id)] = m
	var roads: Array = RoadNetwork.plan(planet, sp)
	mats = LookMaterials.new()
	mats.style = TownStyle.parse("red_rock")
	var ways: Array = []
	var es: Array = []
	for i in (data.centres as Array).size():
		var c: Dictionary = data.centres[i]
		var e: Dictionary = Heights.site(c, sp, spots[str(c.rock)], i + 1)
		var w := Heights.way_of(c, sp, spots[str(c.rock)])
		if not w.is_empty():
			Heights.way_piers(w, sp, roads)
			e["way"] = w
			ways.append(w)
		es.append(e)
	var sky := Heights.skyway_of(data, sp, spots.values(), roads, ways)
	if not sky.is_empty():
		ways.append(sky)
	for id in ["crown", "lantern"]:
		for e: Dictionary in es:
			if str(e.id) != id:
				continue
			var keep = City.keep_bins(Heights.keep_out(e, sp, spots.values(), roads, ways))
			var rock: Transform3D = e.rock
			var inv := rock.affine_inverse()
			var ground := func(p: Vector2) -> float:
				var m := sp.world_to_map(rock * Vector3(p.x, 0.0, p.y))
				return (inv * sp.surface_at(m.x, m.y)).y
			var gate_keep: float = Heights.GATE_KEEP_M if e.gate else 0.0
			var lifts := City.lift_spots(e.plan, int(e.seed), gate_keep, keep, e.towers, false)
			var st: Dictionary = City.dress_centre(_kits(int(City.data().far.sectors)), mats, e.plan, rock, e.look, float(e.get("noir_below", 0.0)),
				e.seed, true, -1, gate_keep, keep, null, -INF, ground, lifts)
			var boxes: Array = st.boxes
			for t in e.towers:
				for b in City.tower(Kit.new(mats, null), mats, rock * (t.xf as Transform3D), float(t.h), float(t.w), str(t.look), int(t.i), true):
					boxes.append([(t.xf as Transform3D) * (b[0] as Transform3D), b[1]])
			var t0 := Time.get_ticks_msec()
			var paths := Paths.lay(e.plan, int(e.seed), bool(e.gate), keep, ground, boxes, lifts, st.spans)
			gut.p("%s: %d paths laid in %d ms, %d stacks taken of %d places, tries %s, stopped by %s" % [id, (paths.paths as Array).size(), Time.get_ticks_msec() - t0,
				(paths.gone as Dictionary).size(), int(paths.cells), (paths.paths as Array).map(func(p): return [int(p.sector), int(p.tries), int(p.bridges)]), paths.why])
			sites.append({ "e": e, "keep": keep, "ground": ground, "boxes": boxes, "lifts": lifts, "paths": paths })


func _kits(n: int) -> Array:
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


## One wedge's shanty as the game builds it near: { kit, sh, walk }.
func _wedge(s: Dictionary, j: int, with_paths := true) -> Dictionary:
	var e: Dictionary = s.e
	var kit = Kit.new(mats, null)
	var paths: Dictionary = s.paths if with_paths else {}
	var sh: Dictionary = City.shanty([kit], mats, e.plan, e.rock, e.look, e.seed, false, j, e.gate, s.keep, s.ground, paths)
	var walk: Array = Paths.build(kit, mats, e.plan, e.rock, e.look, paths, j)
	walk.append_array(sh.path_solids)
	return { "kit": kit, "sh": sh, "walk": walk }


## The top of what is walked on under a point (the world's frame, as the
## colliders are), or -INF where there is nothing.
func _floor_under(walk: Array, at: Vector3, rock: Transform3D) -> float:
	var best := -INF
	var up := rock.basis.y.normalized()
	for b in walk:
		var xf: Transform3D = b[0]
		var size: Vector3 = b[1]
		# Where the plumb line through `at` meets the box's top face.
		var n := xf.basis.y.normalized()
		var top := xf.origin + n * size.y * 0.5
		var den := up.dot(n)
		if absf(den) < 0.2:
			continue
		var t := (top - at).dot(n) / den
		var hit := at + up * t
		var l := xf.affine_inverse() * hit
		if absf(l.x) <= size.x * 0.5 + 0.01 and absf(l.z) <= size.z * 0.5 + 0.01:
			best = maxf(best, (rock.affine_inverse() * hit).y)
	return best


func test_the_numbers_and_the_chunks_are_there() -> void:
	var pc := Paths.cfg()
	assert_between(float(pc.width_m), 1.2, 1.5, "a path is 1.2 to 1.5 m wide")
	assert_lte(float(pc.riser_m), 0.3, "no step is higher than 0.3 m")
	assert_gte(float(pc.clear_m), 2.2, "2.2 m clear over it")
	var rc: Dictionary = Chunks.recipe("shack")
	for key in ["window", "patch", "extra"]:
		for pick in rc[key]:
			assert_true(Chunks.names().has(str(pick[0])), "%s is a chunk" % str(pick[0]))
	for key in ["door", "gallery", "bridge", "lamp", "line"]:
		assert_true(Chunks.names().has(str(rc[key])), "%s is a chunk" % str(rc[key]))


## The planner walks the belt's places as the shanty does: the stacks it took
## are the stacks that are not built.
func test_the_belt_keeps_its_footprint() -> void:
	for s: Dictionary in sites:
		var e: Dictionary = s.e
		var n := int(City.data().far.sectors)
		var before: Dictionary = City.shanty(_kits(n), mats, e.plan, e.rock, e.look, e.seed, true, -1, e.gate, s.keep, s.ground)
		var after: Dictionary = City.shanty(_kits(n), mats, e.plan, e.rock, e.look, e.seed, true, -1, e.gate, s.keep, s.ground, s.paths)
		var took := int(before.shacks) - int(after.shacks)
		gut.p("%s: %d shacks, %d with its paths" % [e.id, int(before.shacks), int(after.shacks)])
		assert_gt(took, 0, "a path takes a stack out where it needs to")
		assert_lte(took, (s.paths.gone as Dictionary).size(), "only the stacks the paths took")
		assert_lte(float(took), float(before.shacks) * float(Paths.cfg().gone_share), "at most one stack in twenty (%d of %d)" % [took, int(before.shacks)])
		# Every shack that is left stands where it stood (one beside a path square to it).
		var was := {}
		for b in before.boxes:
			var o: Vector3 = (b[0] as Transform3D).origin
			was[Vector2i(roundi(o.x * 10.0), roundi(o.z * 10.0))] = b
		var moved := 0
		var taller := 0
		for b in after.boxes:
			var o: Vector3 = (b[0] as Transform3D).origin
			var key := Vector2i(roundi(o.x * 10.0), roundi(o.z * 10.0))
			if not was.has(key):
				moved += 1
			elif not is_equal_approx((was[key][1] as Vector3).y, (b[1] as Vector3).y):
				taller += 1
				assert_lte((b[1] as Vector3).y, float(int(City.data().shanty.storeys_in)) * float(City.data().shanty.floor_m) + 0.01,
					"a stack beside a path is no taller than the belt's tallest")
		assert_lte(moved, (s.paths.beside as Dictionary).size(), "the same rows, the same places (a shack whose front is on a landing is as deep as the deepest: %d)" % moved)
		assert_lte(taller, (s.paths.beside as Dictionary).size(), "only the stacks beside a path change floors (%d)" % taller)
		assert_eq((after.lots as Array).size() + (s.paths.lots as Dictionary).size() >= (before.lots as Array).size(), true, "a lot a path took has no street scene")


func test_a_path_a_wedge_from_the_ground_to_the_shelf() -> void:
	var pc := Paths.cfg()
	var sh: Dictionary = City.data().shanty
	for s: Dictionary in sites:
		var e: Dictionary = s.e
		var paths: Array = s.paths.paths
		var n := int(City.data().far.sectors)
		# (A wedge with no way up gives its path to a neighbour: the Crown's road
		# climbs round half its foot.)
		assert_eq(paths.size(), n, "%s has six paths, one a wedge where there is a way up (%s)" % [e.id, paths.map(func(p): return int(p.sector))])
		for p: Dictionary in paths:
			for q: Dictionary in paths:
				if p != q:
					assert_gt(absf(angle_difference(float(p.a), float(q.a))) * float(p.R), float(pc.apart_m) - 1.0, "never two side by side")
		var t0: Dictionary = e.plan.tiers[0]
		var seen := {}
		for p: Dictionary in paths:
			seen[int(p.sector)] = true
			var lands: Array = p.lands
			var flights: Array = p.flights
			var ground: Callable = s.ground
			# From the ground at the belt's outer edge ...
			var foot: Dictionary = lands[0]
			var foot_at := Paths.at(e.plan, float(p.a), float(p.R), float(foot.lo), float(flights[0].z))
			assert_almost_eq(float(foot.y), float(ground.call(foot_at)), 0.05, "its foot is on the ground")
			var rel: Vector2 = foot_at - (t0.centre as Vector2)
			var past := rel.length() - RockMountain.wall(t0, rel.angle(), 0.0)
			assert_gt(past, float(sh.in_m) + float(int((float(sh.out_m) - float(sh.in_m)) / float(sh.row_m)) - 1) * float(sh.row_m) + float(sh.depth[1]),
				"at the belt's outer edge (%.1f m out)" % past)
			# ... to the shelf, at a gap in its rail.
			var head: Dictionary = lands[lands.size() - 1]
			assert_almost_eq(float(head.y), float(t0.top) + float(pc.top_proud_m), 0.001, "its head is on the first shelf")
			var edge := RockMountain.wall(t0, float(p.a), float(t0.top)) - RockMountain.wall(t0, float(p.a), 0.0)
			assert_lt(float(head.lo), edge - City.EDGE_M + 0.3, "it reaches the rail's line")
			assert_gt(float(head.lo), edge - City.EDGE_M, "and stops short of the street's paving")
			# A flight a row and the foot's, a landing between each two.
			assert_eq(flights.size(), int(p.rows) + int(pc.foot_flights), "a flight a row of shacks, and the foot row's")
			assert_eq(lands.size(), flights.size() + 1)
			var straight := 0
			for i in flights.size():
				var fd: Dictionary = flights[i]
				var lo: Dictionary = lands[i]
				var hi: Dictionary = lands[i + 1]
				var rise := float(fd.y1) - float(fd.y0)
				var tread := (float(fd.from) - float(fd.to)) / float(fd.steps)
				assert_gt(rise, 0.0, "every flight climbs")
				assert_lte(rise / float(fd.steps), 0.3 + 0.0001, "no step higher than 0.3 m (%.3f)" % (rise / float(fd.steps)))
				assert_gte(tread, float(pc.tread_min_m) - 0.001, "a tread a foot fits on (%.2f)" % tread)
				# No gap: it leaves the lower landing's edge at that landing's height and
				# arrives on the upper one's, inside both.
				assert_almost_eq(float(fd.from), float(lo.lo), 0.001)
				assert_almost_eq(float(fd.to), float(hi.hi), 0.001)
				assert_almost_eq(float(fd.y0), float(lo.y), 0.001)
				assert_almost_eq(float(fd.y1), float(hi.y), 0.001)
				for ld: Dictionary in [lo, hi]:
					assert_true(float(fd.z) - float(p.w) * 0.5 >= float(ld.z0) - 0.001 and float(fd.z) + float(p.w) * 0.5 <= float(ld.z1) + 0.001,
						"a flight meets its landing inside it")
				if i > 0 and i < int(p.rows) and is_equal_approx(float(fd.z), float(flights[i - 1].z)):
					straight += 1
			assert_eq(straight, 0, "it steps sideways every row: never one straight line")
			assert_between(int(p.bridges), 1, 3, "plank bridges to the roofs behind it (%d)" % int(p.bridges))
		assert_gte(seen.size(), n / 2, "spread round the rock (%d wedges)" % seen.size())


## Walked from foot to head over what the game makes solid: the floor never
## steps more than 0.3 m and is never missing.
func test_you_can_climb_it() -> void:
	for s: Dictionary in sites:
		var e: Dictionary = s.e
		var rock: Transform3D = e.rock
		var bodies := 0
		for j in int(City.data().far.sectors):
			var w := _wedge(s, j)
			var walk: Array = w.walk
			var mine: Array = (s.paths.paths as Array).filter(func(p): return int(p.sector) == j)
			# A ramp a flight, a box a landing (but the ground at its foot), a box a bridge.
			var pieces := (w.sh.path_solids as Array).size()
			for p: Dictionary in mine:
				pieces += (p.flights as Array).size() + (p.lands as Array).size() - 1
			assert_eq(walk.size(), pieces, "one piece a flight, a landing, a bridge")
			assert_lte(walk.size(), maxi(1, mine.size()) * 24, "a wedge's paths are one small body")
			assert_eq((w.kit._solids as Array).size(), int(w.sh.shacks), "a stack is still one collider")
			bodies += mine.size()
			for p: Dictionary in mine:
				_climb(e, j, p, walk)
		assert_eq(bodies, (s.paths.paths as Array).size())


func _climb(e: Dictionary, j: int, p: Dictionary, walk: Array) -> void:
	var rock: Transform3D = e.rock
	if true:
		if true:
			var pts: PackedVector3Array = p.pts
			var last := INF
			var worst := 0.0
			var holes := 0
			var samples := 0
			for k in range(1, pts.size() - 1):
				var a: Vector3 = pts[k]
				var b: Vector3 = pts[k + 1]
				var steps := maxi(1, int(a.distance_to(b) / 0.2))
				for q in steps + 1:
					var at := a.lerp(b, float(q) / float(steps))
					var y := _floor_under(walk, rock * at, rock)
					samples += 1
					if y == -INF:
						holes += 1
						continue
					if last != INF:
						worst = maxf(worst, absf(y - last))
					last = y
			assert_eq(holes, 0, "%s wedge %d: no gap under the path's line (%d samples)" % [e.id, j, samples])
			assert_lte(worst, 0.3, "%s wedge %d: no step higher than 0.3 m (%.2f)" % [e.id, j, worst])
			assert_almost_eq(last, float(e.plan.tiers[0].top) + float(Paths.cfg().top_proud_m), 0.05, "and it ends on the shelf")


func test_it_keeps_off_the_roads_the_lifts_side_and_the_neighbouring_rocks() -> void:
	var sh: Dictionary = City.data().shanty
	var clear := float(Paths.cfg().clear_m)
	for s: Dictionary in sites:
		var e: Dictionary = s.e
		var t0: Dictionary = e.plan.tiers[0]
		for p: Dictionary in s.paths.paths:
			var pts: PackedVector3Array = p.pts
			for k in pts.size() - 1:
				var steps := maxi(1, int(pts[k].distance_to(pts[k + 1]) / 0.5))
				for q in steps + 1:
					var at: Vector3 = pts[k].lerp(pts[k + 1], float(q) / float(steps))
					var m := Vector2(at.x, at.z)
					assert_false(bool(e.gate) and m.x > 0.0 and absf(m.y) < float(sh.gate_half_m), "off the lift's side")
					for list: Array in City.keep_lists(s.keep, m, 2.0):
						for kc in list:
							# (A road in the air may cross over a head.)
							if (kc as Array).size() > 2 and float(kc[2]) > at.y + clear:
								continue
							if m.distance_to(kc[0]) < float(kc[1]):
								fail_test("%s: the path at %s is on a road or a rock (%s)" % [e.id, at, kc])
			# Nothing that stands at the rock's foot is in the foot's flights.
			var lands: Array = p.lands
			var rows := int(p.rows)
			assert_false(Paths._blocked(e.plan, p, s.boxes, float(lands[lands.size() - 1].lo), float(lands[rows].lo), -float(p.w) * 0.5, float(p.w) * 0.5,
				-4.0, float(t0.top) + clear), "between the foot row's blocks, under nothing")
			for l in s.lifts:
				if int(l.k) <= 0:
					assert_gt(absf(angle_difference(float(l.a), float(p.a))), float(l.half), "off a lift")
		assert_eq((s.paths.gaps as Array).size(), (s.paths.paths as Array).size(), "a gap in the shelf's rail a path")
		pass_test("%s: every path is clear" % e.id)


func test_every_door_beside_a_path_is_at_a_landing() -> void:
	for s: Dictionary in sites:
		var e: Dictionary = s.e
		var doors := 0
		var bridges := 0
		for j in int(City.data().far.sectors):
			var w := _wedge(s, j)
			bridges += int(w.sh.get("bridges", 0))
			for d: Vector3 in w.sh.path_doors:
				doors += 1
				var ok := false
				for p: Dictionary in s.paths.paths:
					for ld: Dictionary in p.lands:
						if absf(d.y - float(ld.y)) > 0.05:
							continue
						# On the landing's inner edge (within half a metre of it), within its length.
						var l := (ld.xf as Transform3D).affine_inverse() * d
						if absf(l.x - (float(ld.hi) - float(ld.lo)) * 0.5) < 0.5 and absf(l.z) < (float(ld.z1) - float(ld.z0)) * 0.5 - 0.3:
							ok = true
				if not ok:
					for p: Dictionary in s.paths.paths:
						for ld: Dictionary in p.lands:
							if absf(d.y - float(ld.y)) <= 0.05:
								var l := (ld.xf as Transform3D).affine_inverse() * d
								if l.length() < 12.0:
									gut.p("  door %s on landing %d: x %.2f past the edge, z %.2f of %.2f" % [d, int(ld.i), l.x - (float(ld.hi) - float(ld.lo)) * 0.5, l.z, (float(ld.z1) - float(ld.z0)) * 0.5])
				assert_true(ok, "%s: a door at %s is at a landing" % [e.id, d])
		gut.p("%s: %d doors onto landings, %d plank bridges" % [e.id, doors, bridges])
		assert_gt(doors, (s.paths.paths as Array).size(), "doors face the paths (%d)" % doors)
		assert_gt(bridges, (s.paths.paths as Array).size() - 1, "plank bridges land on roofs (%d)" % bridges)


## A wedge with its path and every wall dressed: no material it had not, no two
## finishes on one plane (docs/RENDER_RULES.md 7b), and what it costs.
func test_it_adds_no_material_and_no_two_finishes_share_a_plane() -> void:
	var SameLevel = load("res://tests/same_level.gd")
	for s: Dictionary in sites:
		var e: Dictionary = s.e
		# (Which of the belt's colours a wedge has is chance: the most any wedge had.)
		var most := 0
		City.shanty_paint = false
		for jj in int(City.data().far.sectors):
			most = maxi(most, _flush([_wedge(s, jj, false).kit])[0].get_child_count())
		City.shanty_paint = true
		for j in [0, 3]:
			City.shanty_paint = false
			var plain := _wedge(s, j, false)
			City.shanty_paint = true
			var plain_roots := _flush([plain.kit])
			Kit.audit = []
			var w := _wedge(s, j)
			var roots := _flush([w.kit])
			var audit: Array = Kit.audit
			Kit.audit = null
			var boxes := 0
			var shown: Array = []
			for a in audit:
				boxes += (a.boxes as Array).size()
				shown.append_array(SameLevel.seen(SameLevel.find(a.boxes)))
			assert_gt(boxes, int(w.sh.shacks) * 3, "every box was looked at (%d)" % boxes)
			assert_eq(shown.size(), 0, "%s wedge %d: no two finishes on one plane%s" % [e.id, j, (": " + str(shown[0])) if not shown.is_empty() else ""])
			var mats_was: int = plain_roots[0].get_child_count()
			var mats_now: int = roots[0].get_child_count()
			var t0 := _tris(plain_roots)
			var t1 := _tris(roots)
			gut.p("%s wedge %d: %d shacks and %d tris, %d meshes before; %d shacks and %d tris, %d meshes painted (%+.1f%%)" % [e.id, j, int(plain.sh.shacks), t0,
				mats_was, int(w.sh.shacks), t1, mats_now, (float(t1) / float(t0) - 1.0) * 100.0])
			assert_lte(mats_now, most, "a path and the paint add no material: a mesh a material, as many as the belt had (%d, %d the most before)" % [mats_now, most])
