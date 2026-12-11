extends GutTest
## Issue #1252: a building plan that is not a cantina (BuildingPlan), and the
## first one in the world: the corner shop a stall of the Crown's north market
## moved into, carved out of the ground floor of the block beside the square
## (HeightsPlans). The room in the game (walking in, trading) is the user's to
## walk; here: the plan is sound, it lands in the right block, it is hollow,
## nothing in it shares a plane, and the keeper and the vendor are the stall's.

const CoreScript := preload("res://src/systems/dataload/core_content.gd")
const Landforms := preload("res://src/systems/look/desert_landforms.gd")
const Heights := preload("res://src/systems/world/heights.gd")
const City := preload("res://src/systems/world/heights_city.gd")
const Chunks := preload("res://src/systems/world/heights_chunks.gd")
const Plans := preload("res://src/systems/world/heights_plans.gd")
const BuildingPlan := preload("res://src/systems/planets/building_plan.gd")
const Kit := preload("res://src/systems/world/town_buildings.gd")
const QuarterLife := preload("res://src/systems/world/quarter_life.gd")

var cc
var planet: Dictionary
var e: Dictionary
var q: Dictionary
var life: Dictionary
var far: Dictionary              ## City.quarter's far pass: what the Heights reads at load


func before_all() -> void:
	cc = CoreScript.new()
	cc.load_from()
	planet = PlanetGen.build("port_red", cc)
	var sp: PlanetSphere = PlanetTerrain.for_planet(planet).sphere
	var data: Dictionary = Landforms.heights_of(planet.cfg)
	var spots := {}
	for m in Landforms.mountain_spots(Landforms.load_for(planet), sp):
		spots[str(m.id)] = m
	var c: Dictionary = data.centres[0]
	e = Heights.site(c, sp, spots[str(c.rock)], 1)
	life = Heights.life_of(planet, "crown")
	q = Heights.quarter_of(c, sp, e, planet.town, data.crown, life)
	far = City.quarter(_kits(int(City.data().far.sectors)), _mats(), e.rock, q, int(e.seed), true)


func _mats() -> LookMaterials:
	var mats := LookMaterials.new()
	mats.style = TownStyle.parse("red_rock")
	return mats


func _kits(n: int) -> Array:
	var kits: Array = []
	for i in n:
		kits.append(Kit.new(_mats(), null))
	return kits


## A square of our own beside a block at the origin (its depth along +X out of
## the town, `w` wide along z), the square on the block's +z side, with one
## stall that asks for `plan`.
func _site(plan: String, w: float) -> Dictionary:
	return { "life": {}, "squares": [{ "id": "sq", "kind": "market", "ring": 0, "at": Vector2(-3.75, w * 0.5 + 1.6 + 8.0), "out": Vector2.RIGHT,
		"along": Vector2.DOWN, "depth": 15.6, "width": 16.0, "cfg": { "stalls": [{ "wares": "food", "shop": plan }] } }] }


func test_a_plan_says_what_it_is_and_a_cantina_is_still_a_cantina() -> void:
	var shop := BuildingPlan.read("corner_shop")
	assert_eq(BuildingPlan.kind_of(shop), "shop")
	assert_true(BuildingPlan.KINDS.has(BuildingPlan.kind_of(shop)))
	assert_false(BuildingPlan.look("corner_shop").is_empty(), "its look is in content/look/buildings/")
	var hay := BuildingPlan.read("hayloft")
	assert_false(hay.is_empty(), "a cantina's plan reads from its own folder")
	assert_eq(BuildingPlan.kind_of(hay), "cantina")
	assert_false(BuildingPlan.look("hayloft").is_empty())
	assert_true(BuildingPlan.read("no_such_plan").is_empty())


func test_the_corner_shop_is_a_sound_room() -> void:
	var plan := BuildingPlan.read("corner_shop")
	assert_eq(BuildingPlan.outside(plan), "", "every box inside its own plot and height")
	assert_eq(BuildingPlan.overlaps(plan).size(), 0, "no two boxes overlap %s" % str(BuildingPlan.overlaps(plan)))
	for key in ["keeper", "counter_front"]:
		assert_true(plan.has(key), "a shop has a %s spot" % key)
		assert_almost_eq(float(plan[key][1]), 0.0, 0.001, "%s stands on the floor" % key)
		assert_gte(BuildingPlan.clearance(plan, plan[key]), 0.6, "%s has 0.6 m round it" % key)
		assert_gte(BuildingPlan.headroom(plan, plan[key]), 2.2, "%s has headroom" % key)
	assert_gt((plan.patrons as Array).size(), 0, "and somewhere for a patron")
	for p: Dictionary in plan.patrons:
		assert_gte(BuildingPlan.clearance(plan, p.pos), 0.6)
	# The way in: a gap with a lintel at 2.2 m or more.
	for d: Dictionary in plan.doors:
		assert_gte(float(d.height), 2.2, "door %s" % d.id)
		assert_gte(BuildingPlan.headroom(plan, [float(d.at[0]) - 0.15, 0.0, float(d.at[2])]), 2.2, "under the lintel of %s" % d.id)
	# The keeper is behind the counter and you are in front of it.
	var counter := BuildingPlan.box(plan, "shop_counter")
	assert_lt(float(plan.keeper[0]), float(counter.min[0]))
	assert_gt(float(plan.counter_front[0]), float(counter.max[0]))
	for wr: Dictionary in plan.wares:
		assert_false(BuildingPlan.box(plan, str(wr.on)).is_empty(), "wares lie on a box of the plan: %s" % wr.on)


func test_the_north_markets_food_stall_is_a_shop_in_the_block_beside_it() -> void:
	var s := {}
	for x: Dictionary in far.shops:
		if str(x.square) == "north_market" and int(x.stall) == 0:
			s = x
	assert_false(s.is_empty(), "the north market's first stall has its shop")
	assert_eq(str(s.plan), "corner_shop")
	var sq: Dictionary
	for x in q.squares:
		if str(x.id) == "north_market":
			sq = x
	# The vendor is the one the stall had.
	assert_eq(str(sq.cfg.stalls[0].vendor), "food_stall")
	assert_false((cc.get_vendor("food_stall") as Dictionary).is_empty())
	# Its open front faces the square, within reach of its edge, on the stall's side.
	var plan := BuildingPlan.read("corner_shop")
	var xf: Transform3D = s.xf
	var front := xf * Vector3(float(plan.plot[0]), 0.0, 0.0)
	var rel := Vector2(front.x, front.z) - (sq.at as Vector2)
	var gap := -rel.dot(sq.along) - float(sq.width) * 0.5
	assert_between(gap, 0.0, float(life.market.shop_reach_m), "its front is %.2f m off the square's edge" % gap)
	var u := xf.basis.x
	assert_gt(Vector2(u.x, u.z).dot(sq.along), 0.99, "and opens onto the square")
	assert_almost_eq(xf.origin.y, float(q.y), 0.001, "on the top's paving")
	# The quarter still counts the same homes: the block is where it was.
	var kits := _kits(int(City.data().far.sectors))
	assert_eq(int(far.homes), int(City.quarter(kits, _mats(), e.rock, q, int(e.seed), true, 0).homes))


func test_the_keeper_stands_in_the_shop_at_the_stalls_own_post() -> void:
	var ql = QuarterLife.new()
	ql.e = e.duplicate()
	ql.e["quarter"] = q
	ql.e["shops"] = far.shops
	ql.cfg = life
	ql.place = "crown_quarter"
	ql.plan = { "squares": q.squares }
	var sq: Dictionary
	for x in q.squares:
		if str(x.id) == "north_market":
			sq = x
	var stalls: Array = ql.market_stalls(sq)
	assert_eq(stalls.size(), 4, "the market keeps its four stalls' posts")
	assert_true(stalls[0].has("shop"), "the first is a shop")
	assert_true(stalls[2].has("shop"), "and the third (issue #1253)")
	for i in [1, 3]:
		assert_false(stalls[i].has("shop"), "the others stand in the square")
	var plan := BuildingPlan.read("corner_shop")
	var at: Vector3 = ql.keeper_pos("crown_quarter/north_market_1")
	var local: Vector3 = ((e.rock as Transform3D) * (far.shops[0].xf as Transform3D)).affine_inverse() * at
	assert_almost_eq(local.x, float(plan.keeper[0]), 0.01)
	assert_almost_eq(local.z, float(plan.keeper[2]), 0.01)
	assert_almost_eq(local.y, 0.05, 0.01, "on the room's floor")
	# The wares lie on the counter and the bench, inside the room.
	var tops := Plans.ware_tops(plan, Transform3D.IDENTITY, "x")
	assert_eq(tops.size(), 2)
	assert_almost_eq((tops[0].size as Vector3).z, 3.6, 0.01, "the counter is a stall's length")
	assert_almost_eq((tops[1].size as Vector3).x, 0.9, 0.01, "the bench's depth, turned to the room")
	ql.free()


func test_a_block_with_a_room_is_hollow_and_shares_no_plane() -> void:
	var SameLevel = load("res://tests/same_level.gd")
	var mats := _mats()
	var fl := float(City.data().floor_m)
	var lx := 7.5
	var lz := 15.0
	var h := fl * 5.0
	var room := Plans.room_for(_site("corner_shop", lz), Vector2.ZERO, Vector2.RIGHT, lx, lz, h, 0, Transform3D.IDENTITY, fl)
	assert_false(room.is_empty(), "the block takes the plan")
	assert_eq(float(room.s), 1.0, "the square is on its +z side")
	# Hollow: its solids fill the block's box but for the room, and none overlap.
	var sl := Plans.solids(room, lx, lz, h, fl)
	var boxes: Array = []
	for b in sl.boxes:
		var xf: Transform3D = b[0]
		var half: Vector3 = (xf.basis * ((b[1] as Vector3) * 0.5)).abs()
		boxes.append(AABB(xf.origin - half, half * 2.0))
	var whole := AABB(Vector3(-lx * 0.5, 0, -lz * 0.5), Vector3(lx, h, lz)).grow(0.001)
	for i in boxes.size():
		assert_true(whole.encloses(boxes[i]), "solid %d is inside the block's own box" % i)
		for j in range(i + 1, boxes.size()):
			var both: AABB = (boxes[i] as AABB).intersection(boxes[j])
			assert_lt(both.size.x * both.size.y * both.size.z, 0.0001, "solids %d and %d do not overlap" % [i, j])
	var keeper: Vector3 = Plans.spot(room.xf, room.plan.keeper, 1.0)
	for i in boxes.size():
		assert_false((boxes[i] as AABB).has_point(keeper), "nothing solid where the keeper stands (%d)" % i)
	assert_true((boxes[0] as AABB).has_point(Vector3(keeper.x, fl + 1.0, keeper.z)), "and the block's body is over the room")
	# Built: one collider a solid, and no two finishes on one plane.
	Kit.audit = []
	var kit = Kit.new(mats, null)
	City.use_frame(Transform3D.IDENTITY)
	var wall := City.wall_mat(mats, "stone", 3)
	var base := City.part_mat(mats, "stone", "base")
	City.block(kit, mats, Transform3D.IDENTITY, lx, lz, h, "stone", 3, false, false, room)
	(kit._solids as Array).resize(1)
	Plans.build(kit, mats, Transform3D.IDENTITY, room, lx, lz, h, fl, base if base != null else wall,
		Chunks.paints(City.facade_pal(kit, mats, "stone"), 3, wall, City.door_mat(kit, 3)))
	assert_eq((kit._solids as Array).size(), (sl.boxes as Array).size(), "a collider a solid")
	var root := Node3D.new()
	add_child_autofree(root)
	kit.flush_merged(root, Transform3D.IDENTITY)
	var audit: Array = Kit.audit
	Kit.audit = null
	var shown: Array = []
	for a in audit:
		shown.append_array(SameLevel.seen(SameLevel.find(a.boxes)))
	assert_eq(shown.size(), 0, "no two finishes on one plane %s" % str(shown.slice(0, 3)))


func test_a_plan_too_big_for_its_block_leaves_the_block() -> void:
	var plan := BuildingPlan.read("corner_shop")
	var fl := float(City.data().floor_m)
	assert_eq(Plans._unfit(plan, "corner_shop", 7.5, 15.0, fl * 5.0, fl), "", "it fits the block it was drawn for")
	assert_ne(Plans._unfit(plan, "corner_shop", 7.5, 8.0, fl * 5.0, fl), "", "too long for a block 8 m wide")
	assert_ne(Plans._unfit(plan, "corner_shop", 6.0, 15.0, fl * 5.0, fl), "", "too wide for a block 6 m deep")
	assert_ne(Plans._unfit(plan, "corner_shop", 7.5, 15.0, fl * 5.0, 2.8), "", "too tall for a 2.8 m storey")
	assert_ne(Plans._unfit(plan, "corner_shop", 7.5, 15.0, fl * 2.0, fl), "", "a block of two storeys has no body to roof it")
	assert_ne(Plans._unfit(BuildingPlan.read("hayloft"), "hayloft", 40.0, 60.0, fl * 5.0, 20.0), "", "a cantina is not carved out of a block")
	assert_ne(Plans._unfit({}, "no_such_plan", 7.5, 15.0, fl * 5.0, fl), "")
	# A block nowhere near a square, and a block past the reach, take nothing.
	assert_true(Plans.room_for(_site("corner_shop", 15.0), Vector2(0, -40.0), Vector2.RIGHT, 7.5, 15.0, fl * 5.0, 0, Transform3D.IDENTITY, fl).is_empty())
	assert_true(Plans.room_for(_site("corner_shop", 15.0), Vector2.ZERO, Vector2.RIGHT, 7.5, 15.0, fl * 5.0, 1, Transform3D.IDENTITY, fl).is_empty(),
		"the row behind is not the stall's")


# ------------------------------------------------------------------ a town's lot (TownPlans)

const TownGen := preload("res://src/systems/planets/town_gen.gd")
const TownPlans := preload("res://src/systems/planets/town_plans.gd")
const TownLayout := preload("res://src/systems/world/town_layout.gd")


func _crown(shops: Array) -> Dictionary:
	var kit: Dictionary = CoreScript.read_json(TownGen.KIT_PATH).duplicate(true)
	kit.merge(planet.cfg.get("town_kit", {}), true)
	return TownGen.generate("crown_probe", int(planet.cfg.town_size), int(planet.cfg.get("seed", 1)), { "shops": shops } if not shops.is_empty() else {}, kit)


func test_a_shop_takes_a_house_lot_of_a_town_and_the_stalls_keeper() -> void:
	var asks: Array = planet.cfg.get("shops", [])
	assert_eq(asks.size(), 1, "the Crown inside its wall asks for a shop")
	var before := _crown([])
	var after := _crown(asks)
	assert_eq((after.shops as Array).size(), 1, "one shop stands")
	var s: Dictionary = after.shops[0]
	var plan := BuildingPlan.read(str(s.plan))
	# Every other house is the house it was; one is gone, and so is the stall.
	var was := {}
	for b: Dictionary in before.boxes:
		was[str(b.id)] = b
	var kept := 0
	for b: Dictionary in after.boxes:
		if was.has(str(b.id)):
			kept += 1
			assert_eq(str(b.min) + str(b.max), str(was[str(b.id)].min) + str(was[str(b.id)].max), "%s stands where it stood" % b.id)
	assert_eq(before.boxes.size() - kept, 3, "a house, a stall's counter and its back panel are gone")
	var mine: Array = (after.boxes as Array).filter(func(b): return int(b.get("shop", 0)) == 1)
	assert_eq(mine.size(), (plan.boxes as Array).size() + 1, "the plan's boxes and a roof")
	# No box of the shop shares space with any other box of the town.
	for a: Dictionary in mine:
		for b: Dictionary in after.boxes:
			if int(b.get("shop", 0)) == 1 or str(b.kind) in ["floor", "zone"]:
				continue
			var apart := false
			for k in [0, 2]:
				if float(a.max[k]) <= float(b.min[k]) + 0.001 or float(b.max[k]) <= float(a.min[k]) + 0.001:
					apart = true
			assert_true(apart or float(b.max[1]) <= 0.01, "%s is clear of %s" % [a.id, b.id])
	# The keeper is the stall's own marker, behind the counter, a reach from where you stand.
	var keeper := {}
	for m: Dictionary in after.markers:
		if str(m.id) == str(s.vendor):
			keeper = m
	var xf := TownPlans.frame_of(s)
	var at := xf * Vector3(float(plan.keeper[0]), 0.0, float(plan.keeper[2]))
	assert_almost_eq(float(keeper.pos[0]), at.x, 0.02)
	assert_almost_eq(float(keeper.pos[2]), at.z, 0.02)
	var front := xf * Vector3(float(plan.counter_front[0]), 0.0, float(plan.counter_front[2]))
	assert_lt(front.distance_to(at), 3.5, "the trader's reach covers the counter's front")
	# The data is a town TownLayout takes.
	var lay := TownLayout.new()
	lay.load_from_dict(after)
	assert_eq(lay.validate(), [], "and is valid")


func test_a_shop_that_can_not_stand_leaves_the_town_as_it_was() -> void:
	var before := _crown([])
	var after := _crown([{ "plan": "courtyard", "vendor": "vendor_1" }])
	assert_push_error("is a cantina")
	assert_eq((after.shops as Array).size(), 0)
	assert_eq(str(after.boxes), str(before.boxes), "every box as before")
	assert_eq(str(after.markers), str(before.markers), "every marker as before")


# ------------------------------------------------------------------ the market squares (issue #1253)

## Every centre's top with a quarter: { centre id: { q, far } }.
func _tops() -> Dictionary:
	var sp: PlanetSphere = PlanetTerrain.for_planet(planet).sphere
	var data: Dictionary = Landforms.heights_of(planet.cfg)
	var spots := {}
	for m in Landforms.mountain_spots(Landforms.load_for(planet), sp):
		spots[str(m.id)] = m
	var out := {}
	var k := 0
	for c: Dictionary in data.centres:
		k += 1
		if not spots.has(str(c.rock)) or not c.has("quarter"):
			continue
		var site: Dictionary = Heights.site(c, sp, spots[str(c.rock)], k)
		var lf: Dictionary = Heights.life_of(planet, str(c.id))
		var qq: Dictionary
		if str(c.rock).begins_with("butte_"):
			qq = Heights.quarter_on_top(c, site, Heights.place_layout(planet, str(c.rock).trim_prefix("butte_")), lf)
		else:
			qq = Heights.quarter_of(c, sp, site, planet.town, data.crown, lf)
		if qq.is_empty():
			continue
		out[str(c.id)] = { "q": qq, "far": City.quarter(_kits(int(City.data().far.sectors)), _mats(), site.rock, qq, int(site.seed), true) }
	return out


func test_every_market_square_builds_its_listed_shops() -> void:
	var tops := _tops()
	var squares := 0
	var shops := 0
	for id: String in tops:
		var built := {}
		for s: Dictionary in tops[id].far.shops:
			built["%s/%d" % [str(s.square), int(s.stall)]] = s
		for sq: Dictionary in tops[id].q.squares:
			if str(sq.kind) != "market":
				continue
			squares += 1
			var list: Array = (sq.cfg as Dictionary).get("stalls", [])
			var open := 0
			for i in list.size():
				var want := str((list[i] as Dictionary).get("shop", ""))
				if want == "":
					open += 1
					continue
				var key := "%s/%d" % [str(sq.id), i]
				assert_true(built.has(key), "%s stall %d has its %s" % [sq.id, i + 1, want])
				if not built.has(key):
					continue
				shops += 1
				assert_eq(str(built[key].plan), want)
				var plan := BuildingPlan.read(want)
				assert_eq(BuildingPlan.kind_of(plan), "shop")
				assert_eq(BuildingPlan.outside(plan), "", "%s stays in its plot" % want)
				assert_eq(BuildingPlan.overlaps(plan), [], "%s: no two boxes share space" % want)
				assert_gt(BuildingPlan.headroom(plan, plan.keeper), 2.2, "%s: the keeper has headroom" % want)
				assert_gt(BuildingPlan.clearance(plan, plan.keeper), 0.3, "%s: the keeper stands clear" % want)
				assert_gt(BuildingPlan.clearance(plan, plan.counter_front), 0.3, "%s: you stand clear at the counter" % want)
				var a := Vector3(float(plan.keeper[0]), 0, float(plan.keeper[2]))
				var b := Vector3(float(plan.counter_front[0]), 0, float(plan.counter_front[2]))
				assert_lt(a.distance_to(b), 3.5, "%s: the trader's reach covers the counter's front" % want)
			assert_gte(open, 2, "%s keeps two stalls in the open" % sq.id)
	assert_eq(squares, 11, "eleven market squares")
	# (The north lanes market has no lot beside it that takes a shop: it keeps its three stalls.)
	assert_eq(shops, 13, "thirteen shops")


## Issue #1254: three of the Crown's five speeder places are garages: each plan
## sound, on its square, its mechanic and customer on its floor, the seller's
## line of speeders clear of its walls, and the same shop inside.
func test_three_speeder_squares_are_garages() -> void:
	var ql = QuarterLife.new()
	ql.e = e.duplicate()
	ql.e["quarter"] = q
	ql.cfg = life
	ql.place = "crown_quarter"
	ql.plan = { "squares": q.squares }
	var want := { "gate_lot": "garage_two_bay", "north_bench": "garage_bench", "west_bench": "garage_shed" }
	var seen := 0
	var places := 0
	for sq: Dictionary in q.squares:
		if not str(sq.kind).begins_with("speeder_"):
			continue
		places += 1
		var id := str(sq.cfg.get("garage", ""))
		assert_eq(id, str(want.get(str(sq.id), "")), "%s" % sq.id)
		if id == "":
			continue
		seen += 1
		var plan := BuildingPlan.read(id)
		assert_eq(BuildingPlan.kind_of(plan), "garage", id)
		assert_eq(BuildingPlan.outside(plan), "", "%s: every box inside its plot" % id)
		assert_eq(BuildingPlan.overlaps(plan), [], "%s: no two boxes share space" % id)
		assert_false(SpeederUpgrades.shop(str(sq.cfg.shop)).is_empty(), "%s: the stall's own shop" % sq.id)
		var xf: Transform3D = ql.garage_frame(sq)
		var inv: Transform3D = ((e.rock as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(0, float(q.y), 0))).affine_inverse()
		var l := float(plan.plot[0])
		var hw := float(plan.plot[1]) * 0.5
		var rect: Rect2 = (sq.rect as Rect2).grow(0.05)
		for c in [Vector3(0, 0, -hw), Vector3(0, 0, hw), Vector3(l, 0, -hw), Vector3(l, 0, hw)]:
			var p: Vector3 = inv * (xf * c)
			assert_true(rect.has_point(Vector2(p.x, p.z)), "%s: corner %s on its square (%s in %s)" % [sq.id, c, Vector2(p.x, p.z), rect])
			assert_almost_eq(p.y, 0.0, 0.01, "on the paving")
		var fr: Array = plan.floors[0].rect
		for k in ["keeper", "counter_front"]:
			var at: Array = plan[k]
			assert_true(float(at[0]) > float(fr[0]) and float(at[0]) < float(fr[2]) and float(at[2]) > float(fr[1]) and float(at[2]) < float(fr[3]), "%s %s on the floor" % [id, k])
			assert_gt(BuildingPlan.headroom(plan, at), 2.2, "%s %s headroom" % [id, k])
			assert_gt(BuildingPlan.clearance(plan, at), 0.3, "%s %s room to stand" % [id, k])
		# A bay takes a speeder: wide and tall, and the lift's bay is open.
		for d: Dictionary in plan.doors:
			assert_gte(float(d.half) * 2.0, 4.0, "%s %s wide" % [id, d.id])
			assert_gte(float(d.height), 3.0, "%s %s tall" % [id, d.id])
		assert_gt(BuildingPlan.headroom(plan, plan.lift), 2.5, "%s: room over the lift" % id)
		# You park on the forecourt, outside the bays, on the square.
		var bay: Vector3 = inv * (xf * Vector3(float(plan.bay[0]), 0, float(plan.bay[2])))
		assert_gt(float(plan.bay[0]), l + 2.0)
		assert_true(rect.has_point(Vector2(bay.x, bay.z)), "%s: the pad on the square" % sq.id)
		# The speeders for show stand clear of the walls.
		for s: Dictionary in ql.display_spots(sq):
			var lp: Vector3 = xf.affine_inverse() * (s.at as Vector3)
			assert_true(lp.x > l + 1.5 or absf(lp.z) > hw + 1.5, "%s: a show speeder %s clear of the garage" % [sq.id, lp])
	assert_eq(places, 5, "five speeder places")
	assert_eq(seen, 3, "three are garages")
	ql.free()
