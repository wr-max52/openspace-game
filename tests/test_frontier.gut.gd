extends GutTest
## Issue #1186: frontier systems: a sun and free orbits, empty until players build
## there. The orbits are spaced for the biggest planet a player may make, trips
## between them fit their band, and a warp there lands in open space by the sun.

const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const DT := 1.0 / 60.0

var cc


func before_all() -> void:
	cc = CoreContent.new()
	cc.load_from()


func after_each() -> void:
	WorldState.system = PlanetGen.HOME_SYSTEM
	GameFlow.planet_id = ""
	PlanetGen.clear_cache()


## A frontier system nobody has built in (the example planet, #1187, is in frontier_1).
func _empty_system() -> String:
	for sys in PlanetGen.frontier_ids():
		if PlanetGen.free_orbits(str(sys), cc).size() == PlanetGen.orbits(str(sys)).size():
			return str(sys)
	return ""


func test_every_frontier_system_has_a_sun_orbits_and_a_name() -> void:
	var ids := PlanetGen.frontier_ids()
	assert_eq(ids.size(), 6, "six to start (data)")
	var count := int(PlanetGen.frontier_cfg().orbits.count)
	for sys in ids:
		assert_true(PlanetGen.system_sun(null, str(sys)).is_finite(), str(sys) + " has its sun")
		assert_eq(PlanetGen.orbits(str(sys)).size(), count, str(sys))
		var built := PlanetGen.orbits(str(sys)).filter(func(o): return PlanetGen.orbit_planet(str(sys), int(o.index), cc) != "").size()
		assert_eq(PlanetGen.free_orbits(str(sys), cc).size(), count - built, str(sys) + ": empty but for players' planets (#1187)")
		assert_eq(PlanetGen.main_planet(str(sys)), "", "no main planet")
		var label := PlanetGen.system_label(str(sys))
		assert_ne(label, str(sys), "named by the name engine")
		assert_ne(label, "")
		assert_ne(GalaxyView.spot(str(sys)), Vector2.ZERO, str(sys) + " is on the galaxy map")


func test_the_biggest_planet_fits_in_every_orbit() -> void:
	var bubble := PlanetGen.frontier_bubble(cc)
	assert_gt(bubble, 10000.0, "the sand world's bubble, the biggest offered")
	var margin := float(PlanetGen.space_cfg().get("bubble_margin", 1000.0))
	var sun_clear := float(PlanetGen.frontier_cfg().get("sun_clear_m", 0.0))
	for sys in PlanetGen.frontier_ids():
		var sun := PlanetGen.system_sun(null, str(sys))
		var os := PlanetGen.orbits(str(sys))
		for i in os.size():
			var a: Vector3 = os[i].centre
			assert_gte(a.distance_to(sun) - bubble, sun_clear, "%s orbit %d clear of the sun" % [sys, i + 1])
			for j in range(i + 1, os.size()):
				var gap := a.distance_to(os[j].centre) - 2.0 * bubble
				assert_gte(gap, margin, "%s orbits %d and %d: bubbles %.0f m apart" % [sys, i + 1, j + 1, gap])


## Open space with a sand world (the biggest ball) in every orbit of `sys`.
func _void(sys: String) -> WorldGround:
	var world: Dictionary = PlanetGen.build(PlanetGen.open_space_id(), cc).world.duplicate(true)
	var r := PlanetGen.ball_radius({ "type": "sand" }, cc)
	var bubble := PlanetGen.frontier_bubble(cc)
	world["void_bodies"] = PlanetGen.orbits(sys).map(func(o): return [o.centre, r, 350.0, 450.0, bubble])
	var g := WorldGround.new()
	g.setup(world)
	return g


## The trips ship flown straight from just outside orbit a's bubble to orbit b's.
func _leg(g: WorldGround, a: Vector3, b: Vector3) -> float:
	var bubble := PlanetGen.frontier_bubble(cc)
	var dir := (b - a).normalized()
	var atmo := AtmoFlight.new()
	atmo.setup(cc.get_ship(str(PlanetGen.space_cfg().get("trips", {}).get("ship", "courier"))), g)
	var edge := atmo.p("max_speed", 0.0) * atmo.p("edge_speed_mult", 1.0)
	atmo.place_flying(a + dir * (bubble + 1.0), dir, edge, 1.0)
	atmo.set_command(0.0, 0.0, 0.0, 1.0, false)
	var arrive := bubble - PlanetGen.hysteresis()
	var t := 0.0
	while atmo.position().distance_to(b) > arrive and t < 600.0:
		atmo.step(DT)
		t += DT
	return t


func test_trips_between_orbits_fit_the_band() -> void:
	var band: Array = PlanetGen.frontier_cfg().get("trip_s", [15.0, 95.0])
	# Every system's orbits are the same shape turned, so one system covers them all.
	var sys := str(PlanetGen.frontier_ids()[0])
	WorldState.system = sys
	GameFlow.planet_id = PlanetGen.open_space_id()
	PlanetGen.clear_cache()
	var g := _void(sys)
	var origin := PlanetGen.system_port(PlanetGen.open_space_id(), cc)
	var os := PlanetGen.orbits(sys)
	for i in os.size():
		for j in range(i + 1, os.size()):
			var t := _leg(g, (os[i].centre as Vector3) - origin, (os[j].centre as Vector3) - origin)
			gut.p("orbit %d -> %d: %.1f s" % [i + 1, j + 1, t])
			assert_between(t, float(band[0]), float(band[1]), "orbit %d -> %d" % [i + 1, j + 1])


func test_a_warp_lands_in_open_space_by_the_sun_facing_orbit_one() -> void:
	var sys := _empty_system()
	assert_true(WarpDrive.destinations().has(sys), "the picker offers it")
	var hand := WarpDrive.arrival(sys)
	var pos: Vector3 = hand.position
	assert_almost_eq(pos.length(), float(PlanetGen.frontier_cfg().arrive_m), 1.0, "arrive_m from the sun")
	var first: Vector3 = PlanetGen.orbits(sys)[0].centre - PlanetGen.system_sun(null, sys)
	assert_gt((-(hand.basis as Basis).z).dot((first - pos).normalized()), 0.99, "nose on orbit 1")
	for o in PlanetGen.orbits(sys):
		assert_gt(pos.distance_to((o.centre as Vector3) - PlanetGen.system_sun(null, sys)), PlanetGen.frontier_bubble(cc), "outside every bubble")
	WorldState.system = sys
	GameFlow.planet_id = PlanetGen.open_space_id()
	PlanetGen.clear_cache()
	assert_eq(PlanetGen.current_system(), sys)
	var space := PlanetGen.build(PlanetGen.open_space_id(), cc)
	assert_eq(str(space.ground), "none", "open space")
	assert_eq((space.neighbours as Array).size(), 0, "no planet to load")


func test_a_planet_in_an_orbit_takes_it() -> void:
	var sys := _empty_system()
	cc.planets["test_orbit_world"] = { "id": "test_orbit_world", "type": "sand", "system": sys, "orbit": 2 }
	assert_eq(PlanetGen.system_centre("test_orbit_world", cc), PlanetGen.orbits(sys)[1].centre)
	assert_eq(PlanetGen.orbit_planet(sys, 2, cc), "test_orbit_world")
	var free := PlanetGen.free_orbits(sys, cc).map(func(o): return int(o.index))
	assert_does_not_have(free, 2, "taken")
	assert_eq(free.size(), PlanetGen.orbits(sys).size() - 1)
	cc.planets.erase("test_orbit_world")


func test_the_authored_systems_are_unchanged() -> void:
	for sys in ["home", "red_reach"]:
		assert_false(PlanetGen.is_frontier(sys))
		assert_eq(PlanetGen.orbits(sys), [], sys + " has no free orbits")
		assert_ne(PlanetGen.main_planet(sys), "")
	assert_eq(PlanetGen.system_label("home"), "Home system")
	assert_eq(PlanetGen.system_label("red_reach"), "Red system")
	assert_eq(GlobeMap.free_orbits("home"), [])
	var home_hand := WarpDrive.arrival("red_reach")
	assert_gt((home_hand.position as Vector3).length(), 10000.0, "the red system still drops you by its main planet")
