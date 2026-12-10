extends GutTest
## Issue #1242: every cantina plays the club mix, not just a planet's main
## town's. Without a scene: each cantina's ClubMusic is made the way its builder
## makes it (the town's zone as town_demo, a place through ClubMusic.for_place as
## Settlements and IslandResorts, a station room through
## SpaceStation.club_music_for), the player is stood inside each, and what Sound
## is told is read back (ClubMusic.playing). Inside each: its own playlist at
## its own full level. 100 m away: none. In Sootwell: never the Crown's. A band
## member shot in one cantina silences that one only.

const TownLayout := preload("res://src/systems/world/town_layout.gd")
const Landforms := preload("res://src/systems/look/desert_landforms.gd")
const CoreScript := preload("res://src/systems/dataload/core_content.gd")

var cc
var who: Node3D
var clubs: Dictionary = {}     ## place id ("" the main town's) -> { music, inside: Vector3, far: Vector3 }


func before_all() -> void:
	cc = CoreScript.new()
	cc.load_from()


func before_each() -> void:
	who = add_child_autofree(Node3D.new())
	clubs = {}


func after_each() -> void:
	for id in clubs:
		(clubs[id].music as Node).free()
	clubs = {}
	Sound.set_club("", 0.0, false)
	Sound.set_club_live(true)


func _add(id: String, music: ClubMusic, inside: Vector3, far: Vector3) -> void:
	assert_not_null(music, "%s has a ClubMusic" % id)
	if music == null:
		return
	add_child(music)
	music.set_process(false)       # the test measures; nothing naps
	clubs[id] = { "music": music, "inside": inside, "far": far }


## Stand the player at `p` and have every club measure, as a frame does.
func _stand(p: Vector3) -> Dictionary:
	who.global_position = p
	for id in clubs:
		(clubs[id].music as ClubMusic).measure()
	return ClubMusic.playing()


func _zone(zones: Array, id: String) -> Dictionary:
	for z in zones:
		if str(z.get("id", "")) == id:
			return z
	return {}


## The main town's cantina, as town_demo._add_club_music makes it.
func _main_town(planet: Dictionary) -> void:
	var t := TownLayout.new()
	t.load_from_dict(planet.town)
	var z := _zone(t.zones(), "cantina")
	assert_false(z.is_empty(), "the main town has a cantina zone")
	var mid := Vector3((float(z.min[0]) + float(z.max[0])) * 0.5, 1.0, (float(z.min[1]) + float(z.max[1])) * 0.5)
	_add("", ClubMusic.new().setup(ClubMusic.playlist_for({}, planet.cfg), z, who), mid, Vector3(float(z.max[0]) + 100.0, 1.0, mid.z))


## A place in its own frame (a mountain town, a resort), as Settlements._club.
func _place(s: Dictionary, planet: Dictionary) -> void:
	var z := _zone(s.lay.get("zones", []), "cantina")
	assert_false(z.is_empty(), "%s has a cantina zone" % s.id)
	var xf: Transform3D = s.xf
	var mid := Vector3((float(z.min[0]) + float(z.max[0])) * 0.5, 1.0, (float(z.min[1]) + float(z.max[1])) * 0.5)
	_add(str(s.id), ClubMusic.for_place(s.place, planet.cfg, str(s.id), s.lay.zones, xf, who),
		xf * mid, xf * Vector3(float(z.max[0]) + 100.0, 1.0, mid.z))


## A station's cantina room, as SpaceStation._build_club_music.
func _station(lm: Dictionary, world: Dictionary, planet: Dictionary) -> void:
	PlanetSphere.current = PlanetSphere.new(float(world.terrain.sphere_radius))
	var g := WorldGround.new()
	g.setup(world)
	var h := StationHull.for_id(str(lm.station))
	var frame := StationHull.frame(g, str(lm.id))
	var bar := h.cantina_bar()
	var up := frame.basis.y.normalized()
	_add(str(lm.id), SpaceStation.club_music_for(h, frame, str(lm.id), planet.cfg, who),
		frame * (bar.front as Vector3) + up, frame * (bar.front as Vector3) + up + frame.basis.x.normalized() * 400.0)


func _red() -> Dictionary:
	var planet: Dictionary = PlanetGen.build("port_red", cc)
	_main_town(planet)
	var sp: PlanetSphere = PlanetTerrain.for_planet(planet).sphere
	var st: Dictionary = planet.cfg.settlements
	var spots := {}
	for m in Landforms.mountain_spots(Landforms.load_for(planet), sp):
		spots[str(m.id)] = m
	for p in st.places:
		if str(p.id) in ["pilgrims_rest", "highfold", "sootwell"]:
			_place(Settlements.site(p, st, sp, spots["butte_" + str(p.id)]), planet)
	for lm in StationHull.landmarks(planet.world):
		if str(lm.station) == "dark_station":
			_station(lm, planet.world, planet)
	return planet


func _check_all(want: Dictionary) -> void:
	for id in clubs:
		var c: Dictionary = clubs[id]
		var p := _stand(c.inside)
		assert_eq(str(p.get("place", "?")), id, "inside %s you hear %s" % [id, id])
		assert_true(bool(p.get("inside", false)), "%s: inside" % id)
		assert_eq(str(p.get("playlist", "")), str(want[id][0]), "%s: its playlist" % id)
		assert_almost_eq(float(p.get("level", 0.0)), float(want[id][1]), 0.001, "%s: at its full level" % id)
		var s := Sound.lib()
		assert_eq(s.club, str(want[id][0]), "%s: Sound has its playlist" % id)
		assert_true(s.club_inside, "%s: Sound has you inside" % id)
		assert_eq(s.club_target(), 1.0, "%s: the score is ducked all the way" % id)
		assert_almost_eq(s.club_gain, float(want[id][1]), 0.001, "%s: the club deck's level" % id)
		assert_eq(_stand(c.far), {}, "100 m from %s: none" % id)
		assert_eq(Sound.lib().club_target(), 0.0, "100 m from %s: Sound plays none" % id)


func test_every_cantina_on_the_red_planet_plays_its_own() -> void:
	_red()
	assert_eq(clubs.size(), 5, "the Crown, three mountain towns and the dark station")
	_check_all({ "": ["dust_lounge", 1.0], "highfold": ["dust_lounge", 1.0], "sootwell": ["salvage_rave", 1.0],
		"pilgrims_rest": ["dust_lounge", 0.45], "dark_station": ["salvage_rave", 1.0] })


func test_in_sootwell_you_never_hear_the_crown() -> void:
	_red()
	var p := _stand(clubs["sootwell"].inside)
	assert_eq(str(p.place), "sootwell")
	assert_ne(str(p.playlist), (clubs[""].music as ClubMusic).playlist, "not the Crown's playlist")
	# One club at a time: every other club reports out of earshot from in here.
	for id in clubs:
		if id != "sootwell":
			assert_eq(float(ClubMusic._levels[(clubs[id].music as ClubMusic).get_instance_id()][1]), 0.0, "%s is out of earshot" % id)


func test_a_band_shot_in_one_cantina_does_not_silence_another() -> void:
	_red()
	assert_true(ClubMusic.band_died(clubs["sootwell"].inside), "the Crucible's drummer")
	var s := Sound.lib()
	assert_false(bool(_stand(clubs["sootwell"].inside).live), "the Crucible is quiet")
	assert_false(s._club_on(), "no music in the Crucible")
	assert_eq(s.club_target(), 1.0, "and the score stays ducked in there")
	for id in ["", "highfold", "pilgrims_rest", "dark_station"]:
		assert_true(bool(_stand(clubs[id].inside).live), "%s still plays" % id)
		assert_true(s._club_on(), "%s: music" % id)
	assert_true(s.club_live, "the scene's own flag is untouched")
	assert_false(ClubMusic.band_died(clubs["sootwell"].far), "nobody's band out on the rock")


func test_a_mountain_band_ticks_only_while_heard_and_alive() -> void:
	_red()
	var music: ClubMusic = clubs["highfold"].music
	var props := ClubProps.new("jazz")
	add_child_autofree(props)
	props.set_process(false)
	props.live_fn = music.is_live
	music.wake.append(props)
	_stand(clubs["highfold"].inside)
	assert_true(props.is_processing(), "the instruments move while you hear the Hayloft")
	assert_true(props._live())
	_stand(clubs["highfold"].far)
	assert_false(props.is_processing(), "and do not tick from 100 m")
	ClubMusic.band_died(clubs["highfold"].inside)
	_stand(clubs["highfold"].inside)
	assert_false(props._live(), "nor move once the band is shot")


func test_a_far_room_naps() -> void:
	_red()
	var music: ClubMusic = clubs["highfold"].music
	who.global_position = clubs["highfold"].inside + Vector3(0, 0, 5000)
	music._nap = 0.0
	music._process(0.016)
	assert_gt(music._nap, 0.0, "far away: it looks again later")
	who.global_position = clubs["highfold"].inside
	music._process(music.nap_s + 0.01)
	assert_eq(str(ClubMusic.playing().get("place", "")), "highfold", "and wakes")
	assert_eq(music._nap, 0.0)


func test_the_tide_world_plays_at_the_tower_and_the_resort() -> void:
	var planet: Dictionary = PlanetGen.build("port_tide", cc)
	_main_town(planet)
	var sp: PlanetSphere = PlanetTerrain.for_planet(planet).sphere
	var sites := IslandResort.sites(planet, sp)
	assert_eq(sites.size(), 1)
	_place(sites[0], planet)
	_check_all({ "": ["dust_lounge", 1.0], "far_isle_resort": ["dust_lounge", 1.0] })


func test_the_ring_station_plays_in_the_long_pour() -> void:
	var planet: Dictionary = PlanetGen.build("ringed_giant", cc)
	for lm in StationHull.landmarks(planet.world):
		if str(lm.station) == "orbital_station":
			_station(lm, planet.world, planet)
	_check_all({ "orbital_station": ["dust_lounge", 1.0] })


func test_the_club_key_falls_back_to_the_planet_then_the_default() -> void:
	assert_eq(ClubMusic.playlist_for({ "club": "salvage_rave" }, { "club": "dust_lounge" }), "salvage_rave", "the place's own")
	assert_eq(ClubMusic.playlist_for({}, { "club": "salvage_rave" }), "salvage_rave", "the planet's")
	assert_eq(ClubMusic.playlist_for({ "club": { "style": "jazz" } }, {}), str(Sound.lib().cfg.club.default), "a town's club block is not a playlist")
	assert_eq(ClubMusic.volume_for({}), 1.0)
	assert_eq(ClubMusic.volume_for({ "club_volume": 0.45 }), 0.45)
	var lists: Dictionary = Sound.lib().cfg.club.playlists
	for f in ["res://content/core/planets/port_red.json", "res://content/core/planets/port_tide.json"]:
		var d: Dictionary = CoreScript.read_json(f)
		for place in (d.get("settlements", {}) as Dictionary).get("places", []) + (d.get("islands", []) as Array).map(func(i): return i.get("resort", {})):
			if place.has("club"):
				assert_true(lists.has(str(place.club)), "%s names a playlist that exists" % place.id)
	for sid in ["orbital_station", "dark_station"]:
		assert_true(lists.has(str(StationHull.for_id(sid).cfg.cantina.club)), sid)
