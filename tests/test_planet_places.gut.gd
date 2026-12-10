extends GutTest
## Issue #1191: camps and posts on a player's planet. The planet file holds the
## counts; at build time they become landmarks of the template locations the game
## already knows, spread from the planet's seed: clear of the town, the peaks and
## each other, a ride apart, and the same on every machine.

const CoreContent := preload("res://src/systems/dataload/core_content.gd")

var cc


func before_all() -> void:
	cc = CoreContent.new()
	cc.load_from()


func after_each() -> void:
	PlanetGen.clear_cache()
	DesertLandforms._for_cache = {}


func _file(places: Dictionary, seed := 1191, type := "red_desert") -> Dictionary:
	var f := CommunityPlanet.blank("frontier_2", 1, "sandy-dev")
	f.id = "test_places_%s_%d" % [type, seed]
	f.type = type
	f.mountains = "many"
	f.places = places
	f.places_seed = seed
	return f


func _placed(p: Dictionary) -> Array:
	return (p.world.get("landmarks", []) as Array).filter(func(lm): return lm.has("place"))


func _fields(errs: Array) -> Array:
	return errs.map(func(e): return str(e.field))


func test_two_camps_and_three_droid_posts_on_valid_ground() -> void:
	var f := _file({ "racers_camp": 2, "droid_post": 3 })
	assert_eq(CommunityPlanet.validate(f), [], "the file passes")
	var p := PlanetGen.make(CommunityPlanet.planet(f), cc)
	var placed := _placed(p)
	assert_eq(placed.filter(func(lm): return lm.place == "racers_camp").size(), 2, "two racers' camps")
	assert_eq(placed.filter(func(lm): return lm.place == "droid_post").size(), 3, "three droid posts")
	assert_false((p.features as Array).has("speeders"), "no speeder post asked for")
	var pc := PlanetPlaces.cfg()
	var r := float(p.cfg.sphere_radius)
	var sp := PlanetSphere.new(r)
	var bd: Dictionary = p.town.bounds
	var town := Rect2(Vector2(float(bd.min[0]), float(bd.min[1])), Vector2(float(bd.max[0]) - float(bd.min[0]), float(bd.max[1]) - float(bd.min[1])))
	var peaks := PlanetPlaces.peaks(p.cfg, sp)
	assert_gt(peaks.size(), 0, "a mountainous world, so the peaks are a real test")
	var ids := {}
	for lm in placed:
		var kc: Dictionary = pc.kinds[lm.place]
		assert_true((kc.locations as Array).has(lm.location), "%s: a template location, no file of its own" % lm.id)
		assert_false(cc.get_location(str(lm.location)).is_empty(), "%s: the location exists" % lm.id)
		assert_eq(str(lm.kind), "location", "a landmark like any authored place")
		ids[str(lm.location)] = true
		var m := Vector2(float(lm.at[0]), float(lm.at[2]))
		var dir := sp.map_dir(m.x, m.y)
		var half := float(kc.half_m)
		assert_false(town.grow(half).has_point(m), "%s: not in the town" % lm.id)
		assert_gte(dir.angle_to(Vector3.UP) * r, float(pc.keep_town_m), "%s: well out of town" % lm.id)
		for pk in peaks:
			assert_gt(sp.map_dir(pk.map.x, pk.map.y).angle_to(dir) * r, float(pk.foot) + float(pc.peak_clear_m), "%s: off every peak" % lm.id)
		for other in placed:
			if other == lm:
				continue
			var o := Vector2(float(other.at[0]), float(other.at[2]))
			assert_gte(sp.map_dir(o.x, o.y).angle_to(dir) * r, float(pc.apart_m) - 1.0, "%s: a ride from %s" % [lm.id, other.id])
	assert_eq(ids.size(), placed.size(), "no two places share a location (each its own id in the dressing)")
	assert_eq(PlanetPlaces.type_problem("red_desert"), "", "dune ground: no lava, no water")
	# They are places like any other: solid for ships and speeders, and on the map.
	var g := WorldGround.new()
	g.setup(p.world, null, cc)
	for lm in placed:
		assert_true(g.boxes.any(func(b): return str(b.id).begins_with(str(lm.id) + "/")), "%s: solid" % lm.id)
	var pins := GlobeMap.pins(p.world, p).map(func(q): return str(q.get("id", "")))
	for lm in placed:
		assert_has(pins, str(lm.id), "%s: on the map" % lm.id)
	# The droid posts stand on level pads.
	var flat := PlanetTerrain.place_flat_sites(p, sp)
	assert_eq(flat.size(), 3, "a level pad for each droid post")


func test_the_same_seed_gives_the_same_spots_and_another_seed_others() -> void:
	var at := func(seed: int) -> Array:
		DesertLandforms._for_cache = {}
		return _placed(PlanetGen.make(CommunityPlanet.planet(_file({ "racers_camp": 2, "droid_post": 3 }, seed)), cc)).map(func(lm): return lm.at)
	var a: Array = at.call(7)
	var b: Array = at.call(7)
	var c: Array = at.call(8)
	assert_eq(a.size(), 5)
	assert_eq(a, b, "the same everywhere")
	assert_ne(a, c, "a reroll, another spread")


func test_a_speeder_post_stands_by_the_town_gate() -> void:
	var p := PlanetGen.make(CommunityPlanet.planet(_file({ "speeder_post": 1 })), cc)
	assert_true((p.features as Array).has("speeders"), "the town sells speeders")
	assert_true(PlanetGen.has_landmark(p.world, SpeederPost.LANDMARK), "its post, outside the gate")


func test_a_count_over_its_maximum_names_the_field() -> void:
	var most: Dictionary = CommunityPlanet.config().places.max
	var f := _file({ "racers_camp": int(most.racers_camp) + 1 })
	assert_has(_fields(CommunityPlanet.validate(f)), "places.racers_camp", "too many camps")
	f.places = { "droid_post": 3, "racers_camp": 3, "speeder_post": 1 }
	assert_has(_fields(CommunityPlanet.validate(f)), "places", "over the total")
	f.places = { "droid_post": 1.5 }
	assert_has(_fields(CommunityPlanet.validate(f)), "places.droid_post", "a whole number")
	f.places = { "villages": 1 }
	assert_has(_fields(CommunityPlanet.validate(f)), "places", "not a kind the builder offers")


func test_a_sea_world_asking_for_a_camp_fails_with_the_reason() -> void:
	var f := _file({ "racers_camp": 1 }, 1191, "water_ball")
	f.mountains = "none"
	var errs := CommunityPlanet.validate(f).filter(func(e): return e.field == "places")
	assert_eq(errs.size(), 1, "refused")
	assert_eq(str(errs[0].text), PlanetPlaces.type_problem("water_ball"), "with the reason")
	assert_string_contains(str(errs[0].text), "sea")
	for type in ["asteroid", "lava_moon"]:
		var g := _file({ "droid_post": 1 }, 1191, type)
		g.mountains = "none"
		g.town.kind = "station"
		assert_has(_fields(CommunityPlanet.validate(g)), "places", type + ": a station world has no open ground")
	assert_eq(_placed(PlanetGen.make(CommunityPlanet.planet(f), cc)), [], "and nothing is placed there")


func test_the_example_has_a_camp_and_a_droid_post() -> void:
	var p := PlanetGen.build("ember_hollow", cc)
	var placed := _placed(p)
	assert_eq(placed.map(func(lm): return str(lm.place)), ["racers_camp", "droid_post"])
	assert_true(Ranches.on_world(p.world), "its camp is dressed (Ranches)")
	assert_true(DroidMerchantOutposts.on_world(p.world), "its post is dressed (DroidMerchantOutposts)")
