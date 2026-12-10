extends GutTest
## Issue #1240: an island's resort (the `resort` block of one of a planet's
## `islands`): the tide world's far isle has a tiki bar and casa houses on its
## beach. The tide world builds with it; its bar is a cantina plan with the ids
## the game looks for; the barkeep, dancers, band, party-goers and guests are
## people the tide world already has and stand on a deck or on the sand; it is
## on the far side from the crater and out of sight of every post of the
## outpost on the summit; what it draws shares no plane (render rule 7b); it is
## on the map with a name; and with the block removed the island is as it was.

const CoreScript := preload("res://src/systems/dataload/core_content.gd")
const Kit := preload("res://src/systems/world/town_buildings.gd")
const SameLevel := preload("res://tests/same_level.gd")
const GlobeMap := preload("res://src/systems/flow/globe_map.gd")
const OUTPOST := "res://content/core/locations/remnant_outpost_tide_far.json"

var cc
var planet: Dictionary
var sp: PlanetSphere
var isl: Dictionary
var s: Dictionary
var lay: Dictionary


func before_all() -> void:
	cc = CoreScript.new()
	cc.load_from()
	planet = PlanetGen.build("port_tide", cc)
	sp = PlanetTerrain.for_planet(planet).sphere
	isl = IslandProfile.islands_of(planet, sp)[0]
	var sites := IslandResort.sites(planet, sp)
	s = sites[0] if sites.size() > 0 else {}
	lay = s.get("lay", {})


func _markers(prefix: String) -> Array:
	return (lay.markers as Array).filter(func(m): return str(m.id).begins_with(prefix))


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


## The box whose top a marker stands on ("" for none).
func _stands_on(m: Dictionary) -> String:
	for b in lay.boxes:
		var ok: bool = str(b.kind) in ["floor", "solid"] or bool(b.get("standable", false))
		if ok and absf(float(b.max[1]) - float(m.pos[1])) < 0.05 \
				and float(m.pos[0]) >= float(b.min[0]) and float(m.pos[0]) <= float(b.max[0]) \
				and float(m.pos[2]) >= float(b.min[2]) and float(m.pos[2]) <= float(b.max[2]):
			return str(b.id)
	return ""


func _ground(u: float, v: float) -> float:
	return IslandResort.ground_y(s.ball, sp, u, v)


## Metres over the still sea of the island's own ground at [u, v] (the seabed
## where it is under water: the ball's ground there is the sea's top).
func _over_sea(u: float, v: float) -> float:
	return IslandProfile.height(isl.island, ((s.ball as Transform3D) * Vector3(u, 0.0, v)).normalized())


func test_the_tide_world_builds_with_the_resort() -> void:
	assert_true(IslandResort.on_planet(planet))
	assert_eq(IslandResort.sites(planet, sp).size(), 1, "one island, one resort")
	assert_eq(str(lay.cantina.plan), "tiki_bar", "its bar is a cantina plan")
	for id in ["bar_counter", "cantina_stage", "cantina_deck", "cantina_walk", "cantina_pavilion"]:
		assert_false(_box(id).is_empty(), "box " + id)
	for id in ["cantina_door", "bar_front", "cantina_owner"]:
		assert_false(_marker(id).is_empty(), "marker " + id)
	var houses: Array = (lay.boxes as Array).filter(func(b): return str(b.get("look", "")) != "")
	assert_between(houses.size(), 4, 6, "four to six houses")
	for h in houses:
		assert_true(str(h.look).begins_with("hut_"), "a town house of the kit")
		assert_eq(str(h.get("villa", "")), "casa", "a casa, as the tide town's")


func test_its_people_are_the_tide_world_s_own() -> void:
	assert_eq(str(_marker("cantina_owner").soldier), "tide_barkeep", "a plain barkeep (her trade is the bar's: the profile ends _barkeep)")
	var dancers := _markers("cantina_dancer")
	assert_eq(dancers.size(), 3, "three reef dancers")
	for m in dancers:
		assert_eq(str(m.soldier), "dancer_tide")
	assert_eq(str(_marker("band_drums").soldier), "band_tide_drummer")
	assert_eq(str(_marker("band_drums").prop), "drum_kit")
	assert_eq(str(_marker("band_bass").soldier), "band_tide_bassist")
	assert_eq(str(_marker("band_bass").prop), "upright_bass")
	assert_between(_markers("cantina_party_").size(), 3, 5, "three to five party-goers")
	var guests := (lay.markers as Array).filter(func(m): return str(m.id).begins_with("guest_") and m.has("soldier"))
	assert_between(guests.size(), 2, 3, "two or three resort guests")
	var n := 0
	for m in lay.markers:
		if not m.has("soldier"):
			continue
		n += 1
		assert_false(cc.get_soldier(str(m.soldier)).is_empty(), "soldier profile " + str(m.soldier))
		assert_true(m.has("face"), "%s faces somewhere" % m.id)
	assert_between(n, 11, 14, "barkeep, three dancers, two players, party-goers and guests: nobody else")
	assert_false(cc.get_vendor(str(s.place.trade.bar)).is_empty(), "the bar sells a vendor the game has")


func test_every_spot_is_on_a_deck_or_on_the_sand() -> void:
	for m in lay.markers:
		if not m.has("soldier") and str(m.id) != "bar_front":
			continue
		var on := _stands_on(m)
		if on != "":
			continue
		var gy := _ground(float(m.pos[0]), float(m.pos[2]))
		assert_almost_eq(float(m.pos[1]), gy, 0.1, "%s stands on a box's top or on the ground" % m.id)
		assert_gt(gy + float(s.place.deck_m), 0.3, "%s on dry sand" % m.id)
	for id in ["cantina_owner", "bar_front", "cantina_dancer", "cantina_dancer_2", "cantina_dancer_3", "band_drums", "band_bass",
			"cantina_party_1", "guest_spot_1", "guest_spot_2"]:
		assert_ne(_stands_on(_marker(id)), "", "%s on the deck" % id)
	# Nobody stands inside a post, a totem, a table or the counter.
	for m in lay.markers:
		if not m.has("soldier"):
			continue
		for b in lay.boxes:
			if not (str(b.kind) in ["solid", "counter", "cover", "building"]) or bool(b.get("standable", false)):
				continue
			var inside: bool = float(m.pos[0]) > float(b.min[0]) - 0.3 and float(m.pos[0]) < float(b.max[0]) + 0.3 \
				and float(m.pos[2]) > float(b.min[2]) - 0.3 and float(m.pos[2]) < float(b.max[2]) + 0.3 \
				and float(m.pos[1]) < float(b.max[1]) - 0.05 and float(m.pos[1]) + 1.8 > float(b.min[1])
			assert_false(inside, "%s clear of %s" % [m.id, b.id])


func test_the_deck_is_part_on_the_sand_and_part_over_the_water() -> void:
	var deck := _box("cantina_deck")
	var mid := (float(deck.min[0]) + float(deck.max[0])) * 0.5
	assert_gt(_over_sea(float(deck.min[0]) + 0.5, 0.0), 0.2, "its land side over dry sand")
	assert_lt(_ground(float(deck.min[0]) + 0.5, 0.0), float(deck.min[1]), "and clear of it")
	assert_lt(_over_sea(float(deck.max[0]) - 0.5, 0.0), 0.0, "its sea side over the water")
	assert_gt(mid, -1.0)
	var pav := _box("cantina_pavilion")
	assert_lt(_over_sea(float(pav.min[0]), 0.0), -0.5, "the pavilion stands in the sea")
	# The ramp's foot is in the sand: you walk up it from the beach.
	var ramp := _box("cantina_ramp")
	assert_gt(_ground(float(ramp.min[0]), 0.0), float(ramp.min[1]), "the ramp's foot is in the sand")
	assert_almost_eq(float(ramp.max[1]), float(deck.max[1]), 0.05, "and its head at the deck")


func test_the_houses_step_up_the_slope_on_plinths() -> void:
	var floors: Array = []
	for b in lay.boxes:
		if str(b.get("look", "")) == "":
			continue
		var pl := _box(str(b.id) + "_plinth")
		assert_false(pl.is_empty(), "%s has a plinth" % b.id)
		assert_almost_eq(float(pl.max[1]), float(b.min[1]), 0.001, "the house stands on it")
		var cu := (float(b.min[0]) + float(b.max[0])) * 0.5
		var cv := (float(b.min[2]) + float(b.max[2])) * 0.5
		assert_gt(float(b.min[1]), _ground(cu, cv), "%s's floor over the ground under its middle" % b.id)
		for sx: float in [0.0, 1.0]:
			for sz: float in [0.0, 1.0]:
				var u := lerpf(float(pl.min[0]), float(pl.max[0]), sx)
				var v := lerpf(float(pl.min[2]), float(pl.max[2]), sz)
				assert_lt(float(pl.min[1]), _ground(u, v), "%s's plinth reaches into the ground at every corner" % b.id)
		assert_lt(float(b.max[0]), float(_box("cantina_ramp").min[0]) - 3.0, "%s behind the bar" % b.id)
		floors.append(float(b.min[1]))
	assert_gt(floors.max() - floors.min(), 2.0, "stepped up the slope, not on one level")


func test_it_is_away_from_the_crater_and_out_of_the_outpost_s_sight() -> void:
	var p: Dictionary = isl.island
	var here: Vector3 = (s.ball as Transform3D).origin.normalized()
	var to_resort := here - (p.c as Vector3)
	var to_crater: Vector3 = (p.crater.c as Vector3) - (p.c as Vector3)
	assert_lt(to_resort.normalized().dot(to_crater.normalized()), -0.25, "on the far side from the crater")
	# Every box is off the summit (where the outpost and all that is its stand).
	var b: Dictionary = lay.bounds
	var corners: Array = []
	for u: float in [float(b.min[0]), float(b.max[0])]:
		for v: float in [float(b.min[1]), float(b.max[1])]:
			corners.append((s.ball as Transform3D) * Vector3(u, 0.0, v))
	for c: Vector3 in corners:
		var g := (c.normalized() - (p.c as Vector3)).length() * sp.radius
		assert_gt(g, float(p.top_r) + 40.0, "clear of the summit")
		assert_lt((c.normalized() - (p.c as Vector3)).normalized().dot(to_crater.normalized()), 0.0, "every corner on the half without the crater")
		assert_lt(g, float(p.shore_r) + 8.0, "and on the island")
	# Every post a trooper of the outpost stands or walks on is farther from the
	# resort than a trooper sees anything (a vehicle, the farthest) or runs.
	var lm := IslandProfile._landmark(planet, str(isl.cfg.landmark))
	var at := WorldGround._v3(lm.at)
	var ad := sp.map_dir(at.x, at.z)
	var basis := PlanetSphere.tilt_to(ad) * Basis(Vector3.UP, deg_to_rad(float(lm.get("yaw_deg", 0.0))))
	var loc: Dictionary = CoreScript.read_json(OUTPOST)
	var posts: Array = []
	for k in ["guard_a", "guard_b", "guard_c"]:
		posts.append(loc.points[k])
	posts.append_array(loc.points.patrol)
	posts.append_array(loc.garrison.points.locals)
	var trooper: Dictionary = cc.get_soldier(str(loc.garrison.remnant))
	var sees := maxf(float(trooper.perception.sight_range), float(trooper.perception.get("vehicle_sight_range", 0.0)))
	var reach := sees + float(trooper.combat.chase_leash)
	assert_gt(posts.size(), 12)
	var nearest := INF
	for q in posts:
		var dir := (ad * sp.radius + basis.x * float(q[0]) + basis.z * float(q[2])).normalized()
		var w := dir * (sp.radius + sp.elevation(dir))
		for bx in lay.boxes:
			for u: float in [float(bx.min[0]), float(bx.max[0])]:
				for v: float in [float(bx.min[2]), float(bx.max[2])]:
					nearest = minf(nearest, w.distance_to((s.ball as Transform3D) * Vector3(u, float(bx.max[1]), v)))
	gut.p("nearest outpost post to the resort: %.0f m (a trooper sees a vehicle at %.0f m, a person at %.0f m, chases %.0f m)" % [
		nearest, sees, float(trooper.perception.sight_range), float(trooper.combat.chase_leash)])
	assert_gt(nearest, sees, "no post is within a trooper's sight of anything at the resort, a vehicle included")
	assert_gt(nearest, reach - sees + float(trooper.perception.sight_range) + float(trooper.perception.hearing_range),
		"nor could one that ran to the end of his leash see or hear anyone on foot there")


func test_what_it_draws_shares_no_plane() -> void:
	var mats := LookMaterials.new()
	var kit = Kit.new(mats, null)
	# (The houses are the casa kit's own parts, scaled unit boxes the audit can
	# not size: the tide town's houses are the same. Everything else is checked.)
	var mine: Dictionary = s.duplicate()
	mine["lay"] = (lay as Dictionary).duplicate()
	mine.lay["boxes"] = (lay.boxes as Array).filter(func(b): return str(b.get("look", "")) == "")
	var lights: Array = IslandResorts.draw(kit, mats, mine)
	assert_eq(lights.size(), 1, "one real light: the rest are glows")
	var root := Node3D.new()
	Kit.audit = []
	kit.flush_merged(root, Transform3D.IDENTITY)
	var audit: Array = Kit.audit
	Kit.audit = null
	root.free()
	var boxes: Array = []
	for e in audit:
		boxes.append_array(e.boxes)
	assert_gt(boxes.size(), 150)
	var hits: Array = SameLevel.seen(SameLevel.find(boxes))
	assert_eq(hits.size(), 0, str(hits.map(func(h): return "%s on %s at %s" % [h.a, h.b, h.at]).slice(0, 8)))


func test_it_is_on_the_map_with_a_name() -> void:
	var pins := GlobeMap.resort_pins(planet)
	assert_eq(pins.size(), 1)
	assert_eq(str(pins[0].id), "resort_far_isle_resort")
	assert_gt(str(pins[0].label).length(), 3, "named by the name engine")
	assert_eq(str(pins[0].label), GlobeMap._cap(IslandResorts.place_name(s.place, str(s.id))), "the same name the place goes by")
	assert_almost_eq((pins[0].map as Vector2).distance_to(s.map), 0.0, 0.01)


func test_without_the_block_the_island_is_unchanged() -> void:
	var bare: Dictionary = planet.duplicate(true)
	for e in bare.cfg.islands:
		e.erase("resort")
	assert_false(IslandResort.on_planet(bare))
	assert_eq(IslandResort.sites(bare, sp).size(), 0)
	assert_eq(GlobeMap.resort_pins(bare).size(), 0)
	var was: Dictionary = IslandProfile.islands_of(bare, sp)[0]
	assert_eq(str(was.site.rect), str(isl.site.rect), "the same flat site")
	var fr: Transform3D = isl.frame
	for i in 400:
		var a := TAU * float(i) / 37.0
		var r := 300.0 * float(i) / 400.0
		var dir := (fr * Vector3(cos(a) * r, 0.0, sin(a) * r)).normalized()
		assert_eq(IslandProfile.height(was.island, dir), IslandProfile.height(isl.island, dir), "the same ground")
	var look := VolcanicIsland.load_look()
	assert_eq((VolcanicIsland._island_arrays(sp, was, look).palms as Array).size(),
		(VolcanicIsland._island_arrays(sp, isl, look).palms as Array).size(), "the same palms: the resort's are its own")
