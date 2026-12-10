extends GutTest
## Issue #1189: Try it. The draft goes in this player's own "mine" folder, the
## game reads it after the shipped folder, and the player is put in their ship in
## orbit over the planet. Tested on the decided travel and handoff (GameFlow's
## change_scene is caught), not a real scene change.

const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const ROOT := "user://test_planet_try_it"
const SHIP := "interceptor"

var system := ""
var orbit := 0
var scenes: Array = []
var panel: PlanetBuilderPanel
var _credits := 0


func before_each() -> void:
	CommunityMine.root = ROOT + "/mine"
	CommunityMine.list_path = ROOT + "/submissions.json"
	_fresh()
	# A frontier system with every orbit free (the example takes one of frontier_1's).
	system = ""
	for s in PlanetGen.frontier_ids():
		if PlanetGen.free_orbits(str(s)).size() == PlanetGen.orbits(str(s)).size():
			system = str(s)
			break
	orbit = 2
	# A save parked in that system's open space, flying the interceptor.
	WorldState.system = system
	GameFlow.planet_id = PlanetGen.open_space_id()
	GameFlow.flown_ship = SHIP
	GameFlow.flown_key = ""
	_credits = WorldState.credits
	scenes = []
	GameFlow.change_scene = func(path: String): scenes.append(path)


func after_each() -> void:
	if panel != null and is_instance_valid(panel):
		panel.close()
		panel.free()
	panel = null
	get_tree().paused = false
	if system != "" and FileAccess.file_exists(CommunityPlanet.draft_path(system, orbit)):
		DirAccess.remove_absolute(CommunityPlanet.draft_path(system, orbit))
	_wipe(ProjectSettings.globalize_path(ROOT))
	CommunityMine.root = ""
	CommunityMine.list_path = ""
	GameFlow.reset()
	GameFlow.planet_id = ""
	GameFlow.flown_ship = ""
	WorldState.system = PlanetGen.HOME_SYSTEM
	WorldState.credits = _credits
	_fresh()


func _fresh() -> void:
	PlanetGen.clear_cache()
	CoreContent._shared = null
	GlobeMap._system = {}


func _wipe(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for d in DirAccess.get_directories_at(dir):
		_wipe(dir.path_join(d))
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)


## A good draft for the test orbit: a generated town of `size` on a sand world.
func _draft(size := 12) -> Dictionary:
	var p := CommunityPlanet.blank(system, orbit, "try-tester")
	p["town"]["size"] = size
	p["id"] = CommunityPlanet.id_for(p)
	return p


func _free(sys: String) -> Array:
	return PlanetGen.free_orbits(sys).map(func(o): return int(o.index))


# ------------------------------------------------------------------ Try it

func test_try_it_puts_you_in_your_ship_in_orbit_over_it() -> void:
	assert_ne(system, "", "an empty frontier system")
	var p := _draft()
	assert_eq(CommunityPlanet.validate(p, [], CommunityPlanet.authored()), [], "the draft passes")
	var pl := PlanetTry.go(p)
	var id := str(p.id)
	assert_false(pl.is_empty(), "Try it went")
	assert_true(FileAccess.file_exists(PlanetTry.dir().path_join(id + ".json")), "the file is in the mine folder")
	# In the game at once, from the local folder.
	var cfg: Dictionary = CoreContent.shared().planets.get(id, {})
	assert_true(bool(cfg.get("mine", false)), "loaded from the mine folder")
	assert_eq(int(cfg.get("orbit", 0)), orbit, "in the orbit it was built in")
	assert_does_not_have(_free(system), orbit, "the orbit is taken")
	assert_false(PlanetGen.build(id).get("town", {}).is_empty(), "it builds, town and all")
	# The game is on that system, on that planet, in a ship.
	assert_eq(GameFlow.planet_id, id, "travelled to it")
	assert_eq(WorldState.system, system, "on that system")
	assert_eq(scenes.size(), 1, "one scene change")
	assert_eq(str(GameFlow.arrival.get("mode", "")), "handoff", "flying in, as a warp arrival")
	assert_eq(GameFlow.flown_ship, SHIP, "the same ship")
	assert_eq(str(GameFlow.arrival.get("ship", "")), SHIP)
	# Inside its bubble, above the ground, nose on it.
	var h: Dictionary = GameFlow.arrival.get("handoff", {})
	var r := PlanetTry.radius(id)
	var centre := Vector3(0, -r, 0)
	var pos: Vector3 = h.get("position", Vector3.ZERO)
	var from_centre := pos.distance_to(centre)
	assert_lt(from_centre, PlanetGen.bubble_radius(id), "inside its bubble: its own scene flies you")
	assert_gt(from_centre - r, 1000.0, "well above the ground")
	assert_gt(pos.y, 1000.0, "above the town's ground too")
	var nose: Vector3 = -(h.get("basis", Basis.IDENTITY) as Basis).z
	assert_gt(nose.dot((centre - pos).normalized()), 0.3, "nose on the planet")
	assert_eq(WorldState.credits, _credits, "credits as they were")
	# Quit and come back: a fresh read still has it.
	var cc = CoreContent.new()
	cc.load_from()
	assert_true(cc.planets.has(id) and bool(cc.planets[id].get("mine", false)), "still there next time")


func test_a_second_try_with_another_town_size_loads_the_new_town() -> void:
	var p := _draft(8)
	PlanetTry.go(p)
	var id := str(p.id)
	var first: Dictionary = PlanetGen.build(id)
	assert_eq(int(first.cfg.get("town_size", 0)), 8)
	var boxes := (first.town.get("boxes", []) as Array).size()
	scenes = []
	var p2 := _draft(30)
	assert_eq(str(p2.id), id, "the same planet")
	PlanetTry.go(p2)
	var second: Dictionary = PlanetGen.build(id)
	assert_eq(int(second.cfg.get("town_size", 0)), 30, "rebuilt with the change")
	assert_ne((second.town.get("boxes", []) as Array).size(), boxes, "a new town")
	assert_eq(GameFlow.planet_id, id)
	assert_eq(scenes.size(), 1, "back in orbit over it")
	assert_eq(CommunityPlanet.load_files(PlanetTry.dir()).size(), 1, "one file for the orbit")


func test_renaming_it_keeps_one_planet_in_the_orbit() -> void:
	var p := _draft()
	PlanetTry.go(p)
	var p2 := _draft()
	p2["name"] = "Tamsin"
	p2["id"] = CommunityPlanet.id_for(p2)
	assert_ne(str(p2.id), str(p.id))
	PlanetTry.go(p2)
	var files := CommunityPlanet.load_files(PlanetTry.dir())
	assert_eq(files.size(), 1, "the old name's file went")
	assert_eq(str(files[0].data.id), str(p2.id))
	assert_false(CoreContent.shared().planets.has(str(p.id)))


func test_remove_frees_the_orbit_and_keeps_the_draft() -> void:
	var p := _draft()
	CommunityPlanet.save_draft(p)
	PlanetTry.go(p)
	assert_does_not_have(_free(system), orbit)
	assert_true(PlanetTry.in_game(p))
	PlanetTry.remove(p)
	assert_has(_free(system), orbit, "the orbit is free again")
	assert_false(CoreContent.shared().planets.has(str(p.id)), "out of the game")
	assert_false(PlanetTry.in_game(p))
	assert_true(CommunityPlanet.has_draft(system, orbit), "the draft is kept")


func test_leaving_on_remove_puts_you_outside_where_it_was() -> void:
	var p := _draft()
	PlanetTry.go(p)
	var id := str(p.id)
	var leave := PlanetTry.leave_plan(id)
	assert_eq(str(leave.get("to", "")), PlanetGen.open_space_id())
	var at: Vector3 = leave.extra.handoff.position
	var centre: Vector3 = PlanetGen.system_centre(id) - PlanetGen.system_port(PlanetGen.open_space_id())
	assert_gt(at.distance_to(centre), PlanetGen.bubble_radius(id), "outside its bubble: nothing hands back")


# ------------------------------------------------------------------ shipped and orbits

func test_a_shipped_file_with_the_same_id_wins() -> void:
	var shipped: Dictionary = CommunityPlanet.load_files().filter(func(e): return str(e.data.id) == "ember_hollow")[0].data
	var mine: Dictionary = shipped.duplicate(true)
	mine["author"] = "someone-else"
	mine["town"]["size"] = 5
	PlanetTry.keep(mine)
	var cfg: Dictionary = CoreContent.shared().planets.get("ember_hollow", {})
	assert_false(bool(cfg.get("mine", false)), "the shipped one is used")
	assert_eq(str(cfg.get("author", "")), str(shipped.author))
	assert_eq(int(cfg.get("town_size", 0)), int(shipped.town.size), "the local copy steps aside")


func test_a_shipped_planet_in_your_orbit_moves_yours_on_and_the_map_says_so() -> void:
	var p := CommunityPlanet.blank("frontier_1", 3, "try-tester")      # ember_hollow ships in orbit 3
	p["id"] = CommunityPlanet.id_for(p)
	PlanetTry.keep(p)
	var cfg: Dictionary = CoreContent.shared().planets.get(str(p.id), {})
	assert_true(bool(cfg.get("mine", false)))
	assert_eq(int(cfg.get("asked_orbit", 0)), 3)
	assert_ne(int(cfg.get("orbit", 0)), 3, "theirs moved to the next free orbit")
	assert_eq(PlanetTry.orbit_now(p), int(cfg.orbit))
	var body := (GlobeMap.system("frontier_1") as Array).filter(func(b): return str(b.id) == str(p.id))
	assert_eq(body.size(), 1, "on the chart")
	assert_string_contains(str(body[0].kind), GlobeMap.line("mine_moved") % [3, int(cfg.orbit)], "the map says so")


# ------------------------------------------------------------------ the builder

func test_the_builder_tries_it_and_offers_remove() -> void:
	panel = PlanetBuilderPanel.new()
	add_child(panel)
	panel.open(system, orbit)
	get_tree().paused = false
	var a: LineEdit = panel._f.author
	a.text = ""
	a.text_changed.emit(a.text)
	assert_true(panel.try_button.disabled, "no handle: a check fails, no Try it")
	a.text = "try-tester"
	a.text_changed.emit(a.text)
	assert_eq(panel.errors, [], "the file passes")
	assert_false(panel.try_button.disabled, "Try it is there")
	assert_false(panel.remove_button.visible, "not in your game yet")
	var got: Array = []
	panel.tried.connect(func(d): got.append(d))
	panel.try_it()
	assert_false(panel.visible, "Try it closes the builder")
	assert_eq(got.size(), 1)
	PlanetTry.go(got[0])
	panel.open_on(got[0])
	get_tree().paused = false
	assert_true(panel.remove_button.visible, "in your game: Remove from my game")
	assert_string_contains(panel._where.text, CommunityPlanet.label("in_game"))
	panel.remove_it()
	assert_has(_free(system), orbit, "removed from the builder")
	assert_false(panel.remove_button.visible)
