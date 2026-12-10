extends GutTest
## Issue #1190: how mountainous a player's dune world is. One setting becomes
## mountain pockets placed from the planet's seed, the town kept clear, the same
## on every machine, capped so riding across stays smooth.

const CoreContent := preload("res://src/systems/dataload/core_content.gd")

var cc


func before_all() -> void:
	cc = CoreContent.new()
	cc.load_from()


func after_each() -> void:
	PlanetGen.clear_cache()
	DesertLandforms._for_cache = {}


func _file(type: String, level: String, seed := 1190) -> Dictionary:
	var f := CommunityPlanet.blank("frontier_2", 1, "sandy-dev")
	f.id = "test_%s_%s_%d" % [type, level, seed]
	f.type = type
	f.mountains = level
	f.mountain_seed = seed
	return f


func _peaks(f: Dictionary) -> Array:
	var p := PlanetGen.make(CommunityPlanet.planet(f), cc)
	return DesertLandforms.load_for(p).get("planet_mountains", [])


func _dir(pk: Array) -> Vector3:
	return DesertLandforms._dir_of(float(pk[0]), float(pk[1]))


func test_each_setting_gives_its_pockets_and_none_near_the_town() -> void:
	var tpl: Dictionary = CommunityPlanet.template().mountains
	var keep := float(tpl.keep_town_m)
	for type in ["sand", "red_desert"]:
		var r := float(CommunityPlanet.template().sphere_radius[type])
		var last := -1
		for level in ["none", "some", "many", "country"]:
			var f := _file(type, level)
			assert_eq(CommunityPlanet.validate(f), [], "%s %s passes" % [type, level])
			var cfg := CommunityPlanet.planet(f)
			assert_eq((cfg.landforms.mountain_clusters as Array).size(), int(tpl.levels[level].clusters), "%s %s pockets" % [type, level])
			var peaks := _peaks(f)
			gut.p("%s %s: %d peaks" % [type, level, peaks.size()])
			assert_gt(peaks.size() + 1, last, "%s: more mountains as the setting goes up" % type)
			last = peaks.size()
			assert_lte(peaks.size(), int(tpl.max_peaks), "capped")
			for pk in peaks:
				assert_gt(_dir(pk).angle_to(Vector3.UP) * r, keep, "%s %s: a peak clear of the town" % [type, level])
		assert_gt(last, 0, type + ": mountain country has mountains")


func test_the_same_seed_gives_the_same_mountains_and_reroll_moves_them() -> void:
	var a := _peaks(_file("sand", "many", 7))
	var b := _peaks(_file("sand", "many", 7))
	var c := _peaks(_file("sand", "many", 8))
	assert_eq(a, b, "the same everywhere")
	assert_ne(a, c, "another seed, other mountains")


func test_worlds_without_dune_ground_have_none() -> void:
	for type in ["water_ball", "asteroid", "lava_moon"]:
		var f := _file(type, "some")
		f.town.kind = "station" if type != "water_ball" else "generated"
		var errs := CommunityPlanet.validate(f).filter(func(e): return e.field == "mountains")
		assert_eq(errs.size(), 1, type + ": mountains refused, with the reason")
		f.mountains = "none"
		assert_false(CommunityPlanet.planet(f).has("landforms"), type + ": no landforms block")


func test_none_takes_the_home_worlds_mountains_away() -> void:
	assert_eq(_peaks(_file("sand", "none")), [], "not the home world's twelve")


func test_riding_across_mountain_country_stays_inside_the_budget() -> void:
	var p := PlanetGen.make(CommunityPlanet.planet(_file("sand", "country")), cc)
	var pt := PlanetTerrain.for_planet(p)
	assert_not_null(pt)
	var spots := DesertLandforms.mountain_spots(DesertLandforms.load_for(p), pt.sphere)
	assert_false(spots.is_empty())
	var mid: Vector2 = spots[0].map           # a row of samples straight through a pocket
	var budget_us := 40.0
	var t0 := Time.get_ticks_usec()
	var n := 0
	for i in 400:
		for k in 5:
			pt.height_at(mid.x - 1200.0 + i * 6.0, mid.y - 40.0 + k * 20.0)
			n += 1
	var per := float(Time.get_ticks_usec() - t0) / n
	gut.p("height_at: %.1f us a sample over mountain country" % per)
	assert_lt(per, budget_us, "a row of ground samples stays cheap")
	pt.free()
