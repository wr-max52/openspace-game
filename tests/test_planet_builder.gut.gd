extends GutTest
## Issue #1188: the planet builder. Opened with Z by a free orbit's beacon in a
## frontier system's open space; every pick it offers makes a file that passes
## CommunityPlanet.validate; a draft per orbit, read back the same.

var system := ""
var orbit := 0
var panel: PlanetBuilderPanel


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(CommunityPlanet.drafts_dir())


func before_each() -> void:
	# An empty frontier system's first free orbit (the example planet takes one
	# of frontier_1's).
	for s in PlanetGen.frontier_ids():
		var free := PlanetGen.free_orbits(str(s))
		if not free.is_empty():
			system = str(s)
			orbit = int(free[0].index)
			break
	_drop_draft()


func after_each() -> void:
	if panel != null and is_instance_valid(panel):
		panel.close()
		panel.free()
	panel = null
	get_tree().paused = false
	_drop_draft()


func _drop_draft() -> void:
	if system != "" and FileAccess.file_exists(CommunityPlanet.draft_path(system, orbit)):
		DirAccess.remove_absolute(CommunityPlanet.draft_path(system, orbit))


## Open the builder on the orbit. The game stays paused only when asked: GUT
## goes on between tests.
func _open(keep_paused := false) -> PlanetBuilderPanel:
	panel = PlanetBuilderPanel.new()
	add_child(panel)
	panel.open(system, orbit)
	if not keep_paused:
		get_tree().paused = false
	return panel


func _fields(errs: Array) -> Array:
	return errs.map(func(e): return str(e.field))


## Pick `value` in the dropdown for `field`, as a player would.
func _pick(field: String, value: String) -> void:
	var ob: OptionButton = panel._f[field]
	for i in ob.item_count:
		if str(ob.get_item_metadata(i)) == value:
			assert_false(ob.is_item_disabled(i), "%s: %s may be picked" % [field, value])
			ob.select(i)
			ob.item_selected.emit(i)
			return
	fail_test("%s offers %s" % [field, value])


func _put(field: String, value) -> void:
	var c: Control = panel._f[field]
	if c is CheckBox:
		(c as CheckBox).button_pressed = bool(value)
	elif c is Range:
		(c as Range).value = float(value)
	elif c is LineEdit:
		(c as LineEdit).text = str(value)
		(c as LineEdit).text_changed.emit(str(value))


func _errors() -> Array:
	return CommunityPlanet.validate(panel.planet, panel.others, panel.authored)


# ------------------------------------------------------------------ opening

func test_opening_on_a_free_orbit_gives_a_blank_for_it() -> void:
	assert_ne(system, "", "a frontier system has a free orbit")
	_open(true)
	assert_true(panel.visible)
	assert_true(get_tree().paused, "the game pauses")
	var p := panel.planet
	assert_eq(str(p.system), system)
	assert_eq(int(p.orbit), orbit)
	assert_eq(str(p.type), str(CommunityPlanet.config().types[0]), "the first kind of world")
	assert_eq(str(p.town.kind), "generated")
	assert_eq(str(p.name), "", "no name: the name engine names it")
	assert_eq(panel.tabs.get_tab_count(), 5, "World, Town, Cantina, Name, Check & send")
	assert_eq(panel.try_button.disabled, not panel.errors.is_empty(), "Try it waits for a file with no errors (#1189)")
	assert_true(panel.send_button.disabled, "Send waits for a connected GitHub account (#1193)")
	assert_eq(panel.send_button.text, CommunityPlanet.label("send_connect"))
	panel.close()
	assert_false(get_tree().paused, "closing lets the game go on")


func test_the_prompt_is_only_by_a_beacon_in_frontier_open_space() -> void:
	var st := SpaceTravel.new()
	assert_eq(st.chart_orbit(), {}, "no open space, no beacons: nothing to chart")
	st.free()
	assert_gt(SpaceTravel.chart_reach(), 0.0, "the reach is data")
	assert_ne(GameFlow.label("chart_planet"), "", "the prompt is data")


# ------------------------------------------------------------------ the town kinds

func test_a_sealed_station_on_a_sand_world_is_refused_with_the_reason() -> void:
	var p := CommunityPlanet.blank(system, orbit, "someone")
	p["type"] = "sand"
	var kinds: Array = PlanetBuilderPanel.offers(p).kinds
	var station: Array = kinds.filter(func(it): return str(it[0]) == "station")[0]
	assert_eq(str(station[2]), CommunityPlanet.kind_problem("sand", "station"), "greyed out with the template's reason")
	assert_string_contains(str(station[2]), "asteroid")
	p.town["kind"] = "station"
	assert_has(_fields(CommunityPlanet.validate(p)), "town", "and the file is refused")
	_open()
	_pick("type", "sand")
	var ob: OptionButton = panel._f.kind
	for i in ob.item_count:
		if str(ob.get_item_metadata(i)) == "station":
			assert_true(ob.is_item_disabled(i), "the station is greyed out on a sand world")
			assert_eq(ob.get_item_tooltip(i), str(station[2]))
	assert_string_contains(panel._kind_why.text, str(station[2]), "the reason shows on the page")


func test_changing_the_world_settles_the_town_and_the_club() -> void:
	_open()
	_put("author", "someone")
	_pick("kind", "port_square")
	_pick("type", "asteroid")
	assert_eq(str(panel.planet.town.kind), "station", "a square port can not be on an asteroid: the station")
	_put("club", true)
	assert_eq(str(panel.planet.cantina.act), "dj", "a DJ in the station's dome")
	_pick("type", "sand")
	assert_eq(str(panel.planet.town.kind), "generated")
	assert_eq(str(panel.planet.cantina.act), "band", "a band in a generated town")
	assert_eq(_errors(), [])


# ------------------------------------------------------------------ every pick passes

func test_every_choice_the_pages_offer_makes_a_valid_file() -> void:
	_open()
	_put("author", "someone")
	var tried := 0
	for t in PlanetBuilderPanel.offers(panel.planet).types:
		_pick("type", str(t[0]))
		for k in PlanetBuilderPanel.offers(panel.planet).kinds:
			if str(k[2]) != "":
				continue
			_pick("kind", str(k[0]))
			for club in [false, true]:
				_put("club", club)
				var acts: Array = PlanetBuilderPanel.offers(panel.planet).acts.filter(func(a): return str(a[2]) == "")
				for a in (acts if club else [[""]]):
					if club:
						_pick("act", str(a[0]))
					assert_eq(_errors(), [], "%s, %s, club %s %s" % [t[0], k[0], club, a[0]])
					tried += 1
	assert_gt(tried, 10)
	# The rest on one planet: every style, mix, owner look, size, bands, ring, colours.
	_pick("type", "sand")
	_pick("kind", "generated")
	_put("club", true)
	var o := PlanetBuilderPanel.offers(panel.planet)
	for s in o.styles:
		_pick("style", str(s[0]))
		assert_eq(_errors(), [], "style %s" % s[0])
	_put("style_words", "pale blue glossy ceramic with gold trim")
	assert_eq(_errors(), [], "a line of style words")
	_put("style_words", "")
	for m in o.mixes:
		_pick("mix", str(m[0]))
		assert_eq(_errors(), [], "mix %s" % m[0])
	for w in o.owner_looks:
		_pick("owner_look", str(w[0]))
		assert_eq(_errors(), [], "owner look '%s'" % w[0])
	for n in [int(o.size.min), int(o.size.max)]:
		_put("size", n)
		assert_eq(int(panel.planet.town.size), n)
		assert_eq(_errors(), [], "size %d" % n)
	for n in [int(o.bands.min), int(o.bands.max)]:
		_put("bands", n)
		assert_eq(_errors(), [], "bands %d" % n)
	_put("ring", true)
	_put("own_colors", false)
	(panel._f.color as ColorPickerButton).color = Color("#336699")
	panel._changed()
	assert_eq(str(panel.planet.look.color), "#336699")
	assert_eq(_errors(), [], "a ring and colours of their own")
	for i in 3:
		var was := int(panel.planet.town.seed)
		panel.reroll_layout()
		assert_ne(int(panel.planet.town.seed), was, "Reroll layout: a new seed")
		assert_eq(_errors(), [], "seed %d" % int(panel.planet.town.seed))
	_put("name", "Ember Hollow")
	assert_has(_fields(_errors()), "id", "a name whose id a shipped planet has is refused")
	_put("name", "Ashfall Reach")
	assert_eq(_errors(), [], "a name of their own")
	assert_eq(str(panel.planet.id), "ashfall_reach", "the id follows the name")
	assert_string_contains(panel._name_check.text, "✓")


func test_every_slider_and_count_shows_its_limit() -> void:
	_open()
	var lim: Dictionary = CommunityPlanet.config()
	assert_eq((panel._f.size as HSlider).max_value, float(lim.town_size.max))
	assert_string_ends_with((panel._counts.size as Label).text, "/ %d" % int(lim.town_size.max))
	assert_eq((panel._f.bands as HSlider).max_value, float(lim.bands_max))
	assert_string_ends_with((panel._counts.bands as Label).text, "/ %d" % int(lim.bands_max))
	assert_string_ends_with((panel._counts.name as Label).text, "/ %d" % int(lim.name.max))
	assert_string_ends_with(panel._seed_label.text, "%d" % int(lim.seed.max))


func test_the_previews_draw_once_per_change() -> void:
	_open()
	panel._rebuild_map()
	assert_false((panel.town_map as PlanetBuilderPanel.TownMap).place.is_empty(), "the town from above")
	assert_false((panel.ball as PlanetBuilderPanel.BallPreview).body.is_empty(), "the ball")
	var n := panel.map_builds
	for i in 5:
		panel._process(0.016)
	assert_eq(panel.map_builds, n, "no change, no rebuild")


# ------------------------------------------------------------------ drafts

func test_the_draft_for_an_orbit_reads_back_the_same() -> void:
	_open()
	_put("author", "someone")
	_pick("type", "red_desert")
	_pick("kind", "port_round")
	_put("club", false)
	_put("name", "Cinder Gate")
	var made := CommunityPlanet.to_json(panel.planet)
	panel.close()
	assert_true(CommunityPlanet.has_draft(system, orbit))
	var back := CommunityPlanet.load_draft(system, orbit)
	assert_eq(CommunityPlanet.to_json(back), made, "read back the same")
	panel.free()
	_open()
	assert_eq(CommunityPlanet.to_json(panel.planet), made, "coming back to the orbit carries on")
	assert_eq(str((panel._f.name as LineEdit).text), "Cinder Gate")
