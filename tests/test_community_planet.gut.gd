extends GutTest
## Issue #1187: player-made planets are one file each (content/community/planets),
## built into a full planet by a template, in a frontier orbit (#1186).

const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const EXAMPLE := "ember_hollow"

var cc


func before_all() -> void:
	cc = CoreContent.new()
	cc.load_from()


func after_each() -> void:
	GameFlow.planet_id = ""
	PlanetGen.clear_cache()


func _example() -> Dictionary:
	return CommunityPlanet.load_files().filter(func(e): return str(e.data.id) == EXAMPLE)[0].data.duplicate(true)


func _fields(errs: Array) -> Array:
	return errs.map(func(e): return str(e.field))


func _town(p: Dictionary):
	var t = load("res://src/systems/world/town_layout.gd").new()
	t.load_from_dict(p.town)
	return t


func test_the_example_passes_and_is_an_ordinary_planet() -> void:
	assert_eq(CommunityPlanet.validate(_example(), [], []), [], "the example passes")
	assert_true(cc.planets.has(EXAMPLE), "loaded beside the manifest's planets")
	assert_true(PlanetGen.is_planet(EXAMPLE, cc))
	assert_eq(PlanetGen.system_of(EXAMPLE, cc), "frontier_1")
	assert_eq(PlanetGen.orbit_planet("frontier_1", 3, cc), EXAMPLE, "in the orbit it asked for")
	assert_eq(PlanetGen.system_centre(EXAMPLE, cc), PlanetGen.orbits("frontier_1")[2].centre)
	assert_does_not_have(PlanetGen.free_orbits("frontier_1", cc).map(func(o): return int(o.index)), 3, "that orbit is taken")
	assert_true(bool(cc.planets[EXAMPLE].get("community", false)))
	assert_eq(str(cc.planets[EXAMPLE].get("encounter", "x")), "", "no fights: never part of the story")


## Issue #1193: the GitHub check runs this. Every file in the folder passes every
## check and builds a valid town; a bad one fails it, naming the file, each field
## and the builder's words.
func test_every_file_in_the_folder_is_valid_and_builds_a_valid_town() -> void:
	var files := CommunityPlanet.load_files()
	assert_gt(files.size(), 0, "the folder has at least the example")
	var authored := CommunityPlanet.authored(cc)
	var seen: Array = []
	for e in files:
		var d: Dictionary = e.data
		assert_eq(str(d.get("id", "")) + ".json", str(e.file), "%s is named by its id" % e.file)
		var errs := CommunityPlanet.validate(d, seen, authored)
		var why := PackedStringArray(errs.map(func(x): return "field '%s': %s" % [x.field, x.text]))
		assert_true(errs.is_empty(), "%s passes every check%s" % [e.file, "" if why.is_empty() else " -- " + "; ".join(why)])
		seen.append(d)
		if not errs.is_empty():
			continue
		var p := PlanetGen.make(CommunityPlanet.planet(d), cc)
		assert_false((p.get("town", {}) as Dictionary).is_empty(), "%s builds a town" % e.file)
		if not (p.get("town", {}) as Dictionary).is_empty():
			var bad: Array = _town(p).validate()
			assert_eq(bad.size(), 0, "%s: its town is valid (V1 to V9)%s" % [e.file, "" if bad.is_empty() else " -- " + str(bad)])


func test_the_example_builds_a_valid_town_with_its_own_oda() -> void:
	var p := PlanetGen.build(EXAMPLE, cc)
	assert_false(p.town.is_empty())
	assert_eq(_town(p).validate().size(), 0, "V1 to V9")
	assert_eq(float(p.world.terrain.get("sphere_radius", 0.0)), 4000.0, "a whole ball, as the red planet is")
	var owner: Array = (p.town.markers as Array).filter(func(m): return str(m.get("id", "")) == "cantina_owner")
	assert_eq(owner.size(), 1)
	assert_eq(str(owner[0].get("planet", "")), EXAMPLE, "her own Oda, generated for this planet")
	assert_eq(str(p.cfg.get("club", "")), "dust_lounge", "club night on, with its mix")
	assert_true(p.cfg.has("cantina_band"), "the band from the template")
	GameFlow.planet_id = EXAMPLE
	assert_true(WorldState.always_jobs_here(), "contracts are always on the board off the home planet")


func test_a_layout_town_has_her_own_oda_too() -> void:
	var f := _example()
	f["id"] = "test_square_world"
	f["town"] = { "kind": "port_square", "style": "desert", "seed": 4 }
	assert_has(_fields(CommunityPlanet.validate(f)), "cantina", "the band act is for a generated town")
	f["cantina"] = { "club": false, "act": "", "mix": "", "owner_look": "" }
	assert_eq(CommunityPlanet.validate(f), [])
	var cfg := CommunityPlanet.planet(f)
	var p := PlanetGen.make(cfg, cc)
	assert_eq(_town(p).validate().size(), 0, "the square port is valid")
	var owner: Array = (p.town.markers as Array).filter(func(m): return str(m.get("id", "")) == "cantina_owner")
	assert_eq(str(owner[0].get("planet", "")), "test_square_world", "not the home port's Oda")


func test_the_port_is_unchanged() -> void:
	var p := PlanetGen.build("port_desert", cc)
	assert_eq(str(p.town_id), "port_town")
	assert_false(bool(cc.planets.port_desert.get("community", false)))
	var plain: Array = PlanetGen.ids(cc).filter(func(i): return not bool(cc.planets[i].get("community", false)))
	assert_eq(plain.size(), (cc.manifest.get("planets", []) as Array).size(), "the manifest's planets, as before")


func test_limits_are_checked_with_the_field_named() -> void:
	var f := _example()
	f.town.size = 80
	assert_has(_fields(CommunityPlanet.validate(f)), "town_size")
	f = _example()
	f.town.kind = "station"
	var errs := CommunityPlanet.validate(f)
	assert_has(_fields(errs), "town", "a sealed station on a red desert is refused")
	assert_string_contains(str(errs.filter(func(e): return e.field == "town")[0].text), "asteroid")
	f.type = "asteroid"
	f.mountains = "none"         # issue #1190: no mountains without dune ground
	f.places = {}                # issue #1191: no camps or posts without open ground
	f.cantina = { "club": true, "act": "dj", "mix": "salvage_rave", "owner_look": "cantina_owner_station" }
	assert_eq(CommunityPlanet.validate(f), [], "a station on an asteroid with a DJ is fine")
	f = _example()
	f.look.color = "not a colour"
	assert_has(_fields(CommunityPlanet.validate(f)), "look")
	f = _example()
	f.town.style = "desert neonwobble"
	assert_has(_fields(CommunityPlanet.validate(f)), "style")
	f = _example()
	f.system = "home"
	assert_has(_fields(CommunityPlanet.validate(f)), "system", "only frontier systems")
	f = _example()
	assert_has(_fields(CommunityPlanet.validate(f, [], [EXAMPLE])), "id", "an authored id is taken")


func test_two_files_asking_for_one_orbit_end_in_two_orbits() -> void:
	var a := _example()
	a["id"] = "aaa_world"
	var b := _example()
	b["id"] = "bbb_world"
	var got := CommunityPlanet.assign([b, a])
	assert_eq(int(got.aaa_world), 3, "the first by id keeps it")
	assert_eq(int(got.bbb_world), 4, "the later takes the next free one")
	var full := {}
	full["frontier_1"] = [1, 2, 3, 4, 5]
	assert_false(CommunityPlanet.assign([a], full).has("aaa_world"), "a full system leaves it waiting")


func test_a_block_the_template_does_not_allow_is_ignored() -> void:
	var f := _example()
	f["barge"] = { "route": "everywhere" }
	f["encounter"] = "orbital_skirmish"
	f["town_size"] = 100
	var cfg := CommunityPlanet.planet(f)
	assert_false(cfg.has("barge"))
	assert_eq(str(cfg.encounter), "", "the template's, not the file's")
	assert_eq(int(cfg.town_size), 18, "the town block's size, not a stray key")


func test_the_map_card_credits_the_author() -> void:
	PlanetGen.clear_cache()
	GlobeMap._system = {}
	var mine: Array = GlobeMap.system("frontier_1").filter(func(b): return str(b.id) == EXAMPLE)
	assert_eq(mine.size(), 1, "on the system chart")
	assert_string_contains(str(mine[0].kind), "Community Built: @wr-max52")
	var home: Array = GlobeMap.system("home")
	for b in home:
		assert_false(str(b.kind).contains("Community Built"), "only on players' planets")
