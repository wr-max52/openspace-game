extends GutTest
## Issue #1157: street scenes on the Crown's quarter (StreetScenes plans them on
## the streets QuarterStreets plans; StreetScene builds one). Where they stand:
## about one every every_m of street, each kind somewhere, never in a home, before
## a door, on a parked speeder's slot, in a square, on the town's side of the
## wall street or across a walker's line; the same seed, the same scenes. Each
## kind builds its props and its people.

const CoreScript := preload("res://src/systems/dataload/core_content.gd")
const Landforms := preload("res://src/systems/look/desert_landforms.gd")
const Heights := preload("res://src/systems/world/heights.gd")
const City := preload("res://src/systems/world/heights_city.gd")
const Streets := preload("res://src/systems/world/quarter_streets.gd")
const Scenes := preload("res://src/systems/world/street_scenes.gd")
const Scene := preload("res://src/systems/world/street_scene.gd")
const Kit := preload("res://src/systems/world/town_buildings.gd")

var cc
var planet: Dictionary
var life: Dictionary
var e: Dictionary
var q: Dictionary
var keep
var plan: Dictionary
var homes: Array = []
var yards: Array = []
var scenes: Array = []
var plan_ms := 0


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
	var roads: Array = RoadNetwork.plan(planet, sp)
	var w := Heights.way_of(c, sp, spots[str(c.rock)])
	Heights.way_piers(w, sp, roads)
	e["way"] = w
	var ways: Array = [w]
	var sky := Heights.skyway_of(data, sp, spots.values(), roads, ways)
	if not sky.is_empty():
		ways.append(sky)
	keep = City.keep_bins(Heights.keep_out(e, sp, spots.values(), roads, ways))
	plan = Streets.plan(q, int(e.seed), life, keep)
	var mats := LookMaterials.new()
	mats.style = TownStyle.parse("red_rock")
	var kits: Array = []
	for i in int(City.data().far.sectors):
		kits.append(Kit.new(mats, null))
	var qr: Dictionary = City.quarter(kits, mats, e.rock, q, int(e.seed), true, -1, keep)
	homes = qr.boxes
	yards = qr.yards
	var t0 := Time.get_ticks_msec()
	scenes = Scenes.plan(q, plan, life, homes, yards, int(e.seed), keep)
	plan_ms = Time.get_ticks_msec() - t0
	gut.p("street scenes: %d in %d ms (%d yards, %d stretches)" % [scenes.size(), plan_ms, yards.size(), plan.stretches.size()])


func _kinds() -> Dictionary:
	var out := {}
	for s in scenes:
		out[s.kind] = int(out.get(s.kind, 0)) + 1
	return out


func test_the_crown_has_street_scenes_turned_on() -> void:
	assert_false(Scenes.settings(life).is_empty(), "the Crown's city_life has a street_scenes block")
	assert_true(Scenes.settings({}).is_empty(), "a centre without one has none")
	assert_true(yards.size() > 20, "the quarter has empty lots for scenes (%d)" % yards.size())


func test_every_kind_stands_somewhere() -> void:
	var kinds := _kinds()
	gut.p("kinds: %s" % str(kinds))
	for kd in Scenes.kinds_of(Scenes.settings(life)):
		assert_true(int(kinds.get(kd.id, 0)) >= 1, "%s stands somewhere on the Crown" % kd.id)
	var spots := {}
	for s in scenes:
		spots[s.spot] = int(spots.get(s.spot, 0)) + 1
	gut.p("spots: %s" % str(spots))
	assert_true(int(spots.get("yard", 0)) > 0 and int(spots.get("kerb", 0)) > 0, "in empty lots and on the kerbs both")
	var driven: Array = (life.get("traffic", {}) as Dictionary).get("streets", ["wall", "avenue"]) if life.has("traffic") else []
	for s in scenes:
		if str(s.spot) == "kerb":
			for st in plan.stretches:
				if (st.a as Vector2).is_equal_approx(s.a) and (st.b as Vector2).is_equal_approx(s.b):
					assert_false(driven.has(str(st.kind)), "%s is not on the kerb of a street with traffic" % s.id)


## The streets the Crown's traffic drives have scenes in empty lots only (their
## kerbs are the walkers', their middles the cars'), so the measure is the rest.
func test_about_one_every_fifty_metres_of_street() -> void:
	var every := float(Scenes.settings(life).every_m)
	var driven: Array = (life.get("traffic", {}) as Dictionary).get("streets", ["wall", "avenue"]) if life.has("traffic") else []
	var total := 0.0
	for st in plan.stretches:
		if not driven.has(str(st.kind)):
			total += (st.a as Vector2).distance_to(st.b)
	var per := total / maxf(1.0, float(scenes.size()))
	gut.p("%.0f m of street without traffic, a scene every %.1f m" % [total, per])
	assert_between(per, every * 0.8, every * 2.2, "about one every %.0f m of street" % every)
	assert_lt(plan_ms, 1500, "the plan is quick enough to make at load")


func test_scenes_stand_clear_of_homes_doors_parking_squares_town_and_walkers() -> void:
	var grid := Scenes._blockers(q, plan, homes, Scenes.settings(life))
	for s in scenes:
		var ax := (s.face as Vector2).orthogonal()
		var half := Vector2(float(s.w), float(s.d)) * 0.5
		assert_true(Scenes._fits(q, {}, s.at, ax, half, keep), "%s stands on the top, off the cleared rects" % s.id)
		var hit := false
		for cell in grid:
			for it in grid[cell]:
				if it.size() == 2:
					var d: Vector2 = (it[0] as Vector2) - (s.at as Vector2)
					hit = hit or (absf(d.dot(ax)) < half.x + float(it[1]) and absf(d.dot(ax.orthogonal())) < half.y + float(it[1]))
				else:
					hit = hit or Scenes._obb_hit(s.at, ax, half, it[0], it[1], it[2])
		assert_false(hit, "%s (%s) is clear of homes, doors, parked speeders, squares, the town and the walkers" % [s.id, s.kind])
	# The walkers' lines (moved over where a scene stands) never run through one.
	for w in plan.walkers:
		var pts: Array = w.pts
		for i in range(pts.size() - 1):
			for s in scenes:
				var ax := (s.face as Vector2).orthogonal()
				assert_false(Scenes._line_hits_box(pts[i], pts[i + 1], s.at, ax, Vector2(float(s.w), float(s.d)) * 0.5 + Vector2.ONE * 0.4),
					"walker %s does not walk through %s" % [w.id, s.id])
	# And of each other.
	for i in scenes.size():
		for j in range(i + 1, scenes.size()):
			var a: Dictionary = scenes[i]
			var b: Dictionary = scenes[j]
			assert_false(Scenes._obb_hit(a.at, (a.face as Vector2).orthogonal(), Vector2(a.w, a.d) * 0.5, b.at, (b.face as Vector2).orthogonal(), Vector2(b.w, b.d) * 0.5),
				"%s and %s do not overlap" % [a.id, b.id])


func test_no_two_of_a_kind_side_by_side_on_a_street() -> void:
	var by_street := {}
	for s in scenes:
		var key := str(s.id).rsplit("_s", true, 1)[0]
		if not by_street.has(key):
			by_street[key] = []
		(by_street[key] as Array).append(s)
	for key in by_street:
		var list: Array = by_street[key]
		for i in range(1, list.size()):
			assert_ne(str(list[i].kind), str(list[i - 1].kind), "%s: the next scene along is another kind" % list[i].id)


func test_the_same_seed_gives_the_same_scenes() -> void:
	var again := Scenes.plan(q, plan, life, homes, yards, int(e.seed), keep)
	assert_eq(again.size(), scenes.size(), "as many scenes")
	for i in mini(again.size(), scenes.size()):
		assert_eq(str(again[i].kind), str(scenes[i].kind), "the same kind at %s" % scenes[i].id)
		assert_true((again[i].at as Vector2).is_equal_approx(scenes[i].at), "in the same place")
		assert_eq(again[i].people, scenes[i].people, "with the same people")


func test_every_scene_has_its_people_from_the_centres_folk() -> void:
	var folk := Scenes.folk_of(life, Scenes.settings(life))
	for s in scenes:
		assert_eq((s.people as Array).size(), (s.cfg.people as Array).size(), "%s has everyone it should" % s.id)
		for who in s.people:
			assert_true(folk.resident.has(who) or who == folk.merchant, "%s's %s is one of the Crown's folk" % [s.id, who])
			assert_false(cc.get_soldier(str(who)).is_empty(), "%s is a soldier profile" % who)


func test_each_kind_builds_props_and_people() -> void:
	var mats := LookMaterials.new()
	for kd in Scenes.kinds_of(Scenes.settings(life)):
		var kit := Kit.new(mats, null)
		var spec := Scene.dress(kd.id, kit, Transform3D.IDENTITY, Vector2(kd.w, kd.d), 7)
		var parts := 0
		for key in kit._groups:
			parts += (kit._groups[key][2] as Array).size()
		assert_gt(parts, 12, "%s is dressed in pieces (%d)" % [kd.id, parts])
		assert_eq((spec.people as Array).size(), (kd.people as Array).size(), "%s has a spot and a move for each of its people" % kd.id)
		for p in spec.people:
			var at: Vector3 = p.at
			assert_true(absf(at.x) <= kd.w * 0.5 + 0.3 and absf(at.z) <= kd.d * 0.5 + 0.6, "%s: %s stands in the scene" % [kd.id, p.move])
		# No two of its boxes' faces on one plane (docs/RENDER_RULES.md 7b).
		var SameLevel = load("res://tests/same_level.gd")
		Kit.audit = []
		var root := Node3D.new()
		kit.flush_merged(root, Transform3D.IDENTITY)
		var shown := 0
		for a in Kit.audit:
			for hit in SameLevel.seen(SameLevel.find(a.boxes)):
				shown += 1
				gut.p("%s: %s and %s share a plane" % [kd.id, hit.a, hit.b])
		Kit.audit = null
		root.free()
		assert_eq(shown, 0, "%s: no two faces on one plane" % kd.id)


## A scene built as QuarterLife builds it (props, its people one by one, the
## dog), then run for a while: everyone posed every step, the tea poured, the
## queue turned over, the stray off when you walk up and back when you go.
func _built(kd: Dictionary, ck: CharacterKit, mats: LookMaterials) -> Node3D:
	var sc = Scene.new()
	sc.setup(str(kd.id), {}, kd.cfg, mats, 15.0)
	add_child_autofree(sc)
	var kit := Kit.new(mats, null)
	sc.spec = Scene.dress(str(kd.id), kit, Transform3D.IDENTITY, Vector2(kd.w, kd.d), 11)
	kit.flush_merged(sc, Transform3D.IDENTITY)
	sc.start_fx()
	var folk := Scenes.folk_of(life, Scenes.settings(life))
	for i in (sc.spec.people as Array).size():
		var role := str(kd.people[i])
		var who: String = folk.merchant if role == "merchant" else str(folk.resident[i % (folk.resident as Array).size()])
		sc.add_figure(i, ck, cc.get_soldier(who))
	if sc.spec.get("dog") != null:
		sc.add_dog()
	return sc


func test_each_scene_runs() -> void:
	var mats := LookMaterials.new()
	var ck := CharacterKit.new(mats, 0.0)
	for kd in Scenes.kinds_of(Scenes.settings(life)):
		var sc = _built(kd, ck, mats)
		assert_eq(sc.figures.size(), (kd.people as Array).size(), "%s: everyone stands in it" % kd.id)
		assert_gt(sc.get_child_count(), sc.figures.size(), "%s: its props are meshes under it" % kd.id)
		var first_at: Array = sc.figures.map(func(f): return (f.holder as Node3D).position)
		var at_tap := {}
		for n in 400:                     # 400 steps of 1/15 s: almost 27 s
			sc.step(1.0 / 15.0)
			if str(kd.id) == "water_tap":
				for f in sc.figures:
					if (f.holder as Node3D).position.distance_to(sc.spec.queue.slots[0]) < 0.05:
						at_tap[f.i] = true
		for f in sc.figures:
			var pel: Node3D = f.joints.get("pelvis")
			assert_true(pel != null and pel.position.y > 0.3 and pel.position.y < 1.1, "%s: %s is posed" % [kd.id, f.p.move])
		match str(kd.id):
			"chai_cart":
				assert_gt(sc._streams, 0, "the keeper pours the tea from high")
				assert_true(sc.fx.size() >= 1, "the boiler steams")
			"smokers":
				assert_eq(sc.fx.size(), 2, "a breath of smoke for each smoker")
			"water_tap":
				assert_eq(at_tap.size(), 3, "the queue turns over: all three get to the tap (%s)" % str(at_tap.keys()))
				assert_gt(sc._streams, 0, "the tap runs into the jar")
				for i in sc.figures.size():
					assert_lt((sc.figures[i].holder as Node3D).position.distance_to(sc.spec.queue.slots[0]) + 0.0, 4.0, "the queue stays by the tap")
			"wall_shrine":
				assert_not_null(sc._flame_mat, "the candles have their own flame")
				var e1: float = sc._flame_mat.emission_energy_multiplier
				sc.step(0.13)
				assert_ne(sc._flame_mat.emission_energy_multiplier, e1, "and it flickers")
				assert_eq(sc.fx.size(), 1, "the incense smokes")
			"busker":
				assert_not_null(sc.music, "the busker's music is there")
				if sc.music != null:
					assert_lt(sc.music.max_distance, 40.0, "heard only close by")
					assert_eq(sc.music.bus, "Music")
			"trash_heap":
				assert_not_null(sc.dog, "the stray is there")
				var home: Vector3 = sc.dog.position
				sc.eye = home + Vector3(-1.5, 1.6, 0.5)
				for n in 60:
					sc.step(1.0 / 15.0)
				assert_gt(sc.dog.position.distance_to(home), 3.0, "it trots off when you walk up")
				assert_gt(sc.dog.position.x, home.x, "away from you")
				sc.eye = home + Vector3(-20.0, 1.6, 0.0)
				for n in 90:
					sc.step(1.0 / 15.0)
				assert_lt(Vector2(sc.dog.position.x, sc.dog.position.z).distance_to(Vector2(home.x, home.z)), 0.2, "and comes back once you go")
		var _unused = first_at
		sc.set_awake(false)
		assert_eq(sc.process_mode, Node.PROCESS_MODE_DISABLED, "%s: far off it holds still" % kd.id)


## The could-haves: a glass of chai and a coin for the busker, paid in credits.
func test_buy_chai_and_tip_the_busker() -> void:
	var Life = load("res://src/systems/world/street_scene_life.gd")
	var mats := LookMaterials.new()
	var ck := CharacterKit.new(mats, 0.0)
	var life = Life.new()
	life.demo = Node.new()
	var kinds := {}
	for kd in Scenes.kinds_of(Scenes.settings(life_cfg())):
		kinds[kd.id] = kd
	var was: int = WorldState.credits
	var chai = _built(kinds.chai_cart, ck, mats)
	var busker = _built(kinds.busker, ck, mats)
	assert_eq(str(chai.use_spot().what), "buy", "the chai cart sells")
	assert_eq(str(busker.use_spot().what), "tip", "the busker takes tips")
	WorldState.credits = 10
	var said: String = life.use_scene(chai, "buy")
	assert_eq(WorldState.credits, 10 - int(kinds.chai_cart.cfg.buy.price), "a glass costs its price")
	assert_eq(said, str(kinds.chai_cart.cfg.buy.done))
	said = life.use_scene(busker, "tip")
	assert_eq(WorldState.credits, 10 - int(kinds.chai_cart.cfg.buy.price) - int(kinds.busker.cfg.tip.price), "a coin in the tin")
	assert_gt(busker._nod_until, busker.t, "the busker nods")
	WorldState.credits = 0
	said = life.use_scene(busker, "tip")
	assert_eq(WorldState.credits, 0, "nothing to give, nothing given")
	assert_eq(said, str(kinds.busker.cfg.tip.broke))
	WorldState.credits = was
	life.demo.free()
	life.free()


func life_cfg() -> Dictionary:
	return life


func _box2(b: Array) -> Array:
	var xf: Transform3D = b[0]
	var ax := Vector2(xf.basis.x.x, xf.basis.x.z).normalized()
	return [Vector2(xf.origin.x, xf.origin.z), ax, Vector2((b[1] as Vector3).x, (b[1] as Vector3).z) * 0.5, xf.origin.y - (b[1] as Vector3).y * 0.5, xf.origin.y + (b[1] as Vector3).y * 0.5]


## Whether scene record `s` stands in any of `boxes` (rock frame [xf, size]).
func _in_boxes(s: Dictionary, boxes: Array) -> String:
	var xf: Transform3D = s.xf
	var c := Vector2(xf.origin.x, xf.origin.z)
	var ax := Vector2(xf.basis.x.x, xf.basis.x.z).normalized()
	var half := Vector2(float(s.w), float(s.d)) * 0.5 - Vector2.ONE * 0.05
	for b in boxes:
		var bb := _box2(b)
		if float(bb[3]) > xf.origin.y + 2.0 or float(bb[4]) < xf.origin.y + 0.3:
			continue
		if Scenes._obb_hit(c, ax, half, bb[0], bb[1], bb[2]):
			return "a box at %s" % bb[0]
	return ""


## The shelves' block fronts and the shanty's empty lots have scenes too, clear
## of every block, shack and tower, one about every every_m along a shelf.
func test_shelves_and_the_shanty_have_scenes() -> void:
	var sp: PlanetSphere = PlanetTerrain.for_planet(planet).sphere
	var rock: Transform3D = e.rock
	var inv := rock.affine_inverse()
	var ground := func(p: Vector2) -> float:
		var m := sp.world_to_map(rock * Vector3(p.x, 0.0, p.y))
		return (inv * sp.surface_at(m.x, m.y)).y
	var mats := LookMaterials.new()
	mats.style = TownStyle.parse("red_rock")
	var kits: Array = []
	for i in int(City.data().far.sectors):
		kits.append(Kit.new(mats, null))
	var gate_keep: float = Heights.GATE_KEEP_M if e.gate else 0.0
	var lifts := City.lift_spots(e.plan, int(e.seed), gate_keep, keep, e.towers, false)
	var st: Dictionary = City.dress_centre(kits, mats, e.plan, rock, e.look, float(e.get("noir_below", 0.0)), e.seed, true, -1,
		gate_keep, keep, null, -INF, ground, lifts)
	var sh: Dictionary = City.shanty(kits, mats, e.plan, rock, e.look, e.seed, true, -1, e.gate, keep, ground)
	var t0 := Time.get_ticks_msec()
	var shelf := Scenes.plan_shelves(st.fronts, life, int(e.seed), e.towers)
	var lots := Scenes.plan_lots(sh.lots, life, int(e.seed))
	gut.p("shelves: %d fronts, %d scenes; shanty: %d lots, %d scenes (%d ms)" % [st.fronts.size(), shelf.size(), sh.lots.size(), lots.size(), Time.get_ticks_msec() - t0])
	assert_gt(shelf.size(), 10, "the shelves have scenes")
	assert_gt(lots.size(), 3, "the shanty has scenes")
	var towers: Array = []
	for t in e.towers:
		towers.append([t.xf, Vector3(float(t.w), 40.0, float(t.w))])
	var kinds := {}
	for s in shelf + lots:
		kinds[s.kind] = true
		assert_eq(_in_boxes(s, st.boxes + sh.boxes + towers), "", "%s (%s) stands clear" % [s.id, s.kind])
		assert_eq((s.people as Array).size(), (Scenes.kinds_of(Scenes.settings(life)).filter(func(k): return k.id == s.kind)[0].people as Array).size(), "%s has its people" % s.id)
		assert_true((s.xf as Transform3D).basis.y.is_equal_approx(Vector3.UP), "%s stands up" % s.id)
	assert_gt(kinds.size(), 4, "of many kinds (%s)" % [kinds.keys()])
	var prev := {}
	for s in shelf:
		var k := str(s.id).get_slice("_", 0)
		assert_ne(str(prev.get(k, "")), str(s.kind), "%s: the next one along a shelf is another kind" % s.id)
		prev[k] = str(s.kind)
	for s in lots:
		for o in lots:
			if o != s:
				assert_gt((s.xf as Transform3D).origin.distance_to((o.xf as Transform3D).origin), 20.0, "lots' scenes apart")
	# A centre with no quarter (no city_life of its own but the scenes') has its own folk.
	var lantern := Heights.life_of(planet, "lantern")
	var folk := Scenes.folk_of(lantern, Scenes.settings(lantern))
	assert_false((folk.resident as Array).is_empty(), "the Lantern's scenes have people")
	assert_ne(str(folk.merchant), "", "and a keeper")
