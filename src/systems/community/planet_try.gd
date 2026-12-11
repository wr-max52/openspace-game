class_name PlanetTry
extends RefCounted
## Issue #1189: Try it. The planet builder's draft goes in this player's own
## "mine" folder (CommunityMine, kind "planets"), CoreContent reads it after the
## shipped folder, and the player is put in their ship in orbit over it.
##
##   keep      write the draft to mine/planets/<id>.json (the same orbit's older
##             file, under another name, goes) and make the game forget the
##             planet it had built, so the next build is the new one
##   arrival   where Try it puts the ship, in the planet's own scene: inside its
##             bubble, high over the town, nose on the planet (the way a warp
##             arrival places it)
##   go        keep, then travel there with that handoff. The ship, cargo,
##             credits and health are left as they are: a travel never touches
##             them. Landed on the planet, the same: they are in their ship.
##   remove    take it out of the game (the draft stays): the orbit is free again
##
## Only on this computer: never read in a LAN world, and a shipped planet with
## the same id wins (CommunityPlanet.add_to). Settings: community.json
## "planets" "builder" "try".

const KIND := "planets"
const CoreContentT := preload("res://src/systems/dataload/core_content.gd")


static func dir() -> String:
	return CommunityMine.dir(KIND)


static func _cc():
	return CoreContentT.shared()


static func cfg() -> Dictionary:
	return CommunityPlanet.builder().get("try", {})


## The planet configs CoreContent built from this player's own files: `id` is one.
static func is_mine(id: String) -> bool:
	if id == "":
		return false
	var c: Dictionary = _cc().planets.get(id, {})
	return bool(c.get("mine", false))


## This player's own planet in orbit `orbit` of `system` (the orbit it was built
## in), as its file holds it: {} when there is none.
static func file_at(system: String, orbit: int) -> Dictionary:
	for e in CommunityPlanet.load_files(dir()):
		if str(e.data.get("system", "")) == system and int(e.data.get("orbit", 0)) == orbit:
			return e.data
	return {}


## Whether `p`'s planet (its system and orbit) is in this player's game.
static func in_game(p: Dictionary) -> bool:
	return not file_at(str(p.get("system", "")), int(p.get("orbit", 0))).is_empty()


## The orbit `p`'s planet is in now (a shipped planet may have its own): 0 when
## it is not in the game.
static func orbit_now(p: Dictionary) -> int:
	var c: Dictionary = _cc().planets.get(str(p.get("id", "")), {})
	return int(c.get("orbit", 0)) if bool(c.get("mine", false)) else 0


## Try it is off in a LAN world (the others do not have the file).
static func why_not() -> String:
	return CommunityPlanet.label("try_lan") if NetSession.active() else ""


## Write `p` to the mine folder. A file of the same orbit under another id (the
## planet was renamed) goes, so one orbit is one planet. Returns its id ("" when
## it could not be written).
static func keep(p: Dictionary) -> String:
	var id := str(p.get("id", ""))
	if id == "":
		return ""
	_drop_orbit(p, id)
	if not CommunityMine.keep(KIND, id + ".json", CommunityPlanet.to_json(p)):
		return ""
	forget(id, str(p.get("system", "")))
	return id


## Take `p`'s planet out of this player's game; the draft is kept.
static func remove(p: Dictionary) -> void:
	_drop_orbit(p, "")
	CommunityMine.remove(KIND, str(p.get("id", "")) + ".json")
	forget(str(p.get("id", "")), str(p.get("system", "")))


static func _drop_orbit(p: Dictionary, keep_id: String) -> void:
	for e in CommunityPlanet.load_files(dir()):
		var d: Dictionary = e.data
		if str(d.get("system", "")) == str(p.get("system", "")) and int(d.get("orbit", 0)) == int(p.get("orbit", 0)) \
				and str(d.get("id", "")) != keep_id:
			CommunityMine.remove(KIND, str(e.file))
			forget(str(d.get("id", "")), str(d.get("system", "")))


## Forget everything built for planet `id` this session: the content, PlanetGen's
## planets, the map's chart of its system and its globe, the sky's balls, its
## landforms, terrain sites and town checks. The next build reads the files again.
static func forget(id: String, system := "") -> void:
	PlanetGen.clear_cache()
	CoreContentT._shared = null
	GlobeMap._system.erase(system if system != "" else PlanetGen.current_system())
	GlobeMap._others.erase(id)
	DesertLandforms._for_cache.erase(id)
	TownCheck._lock.lock()
	TownCheck._checks.erase(id)
	TownCheck._lock.unlock()
	for d in [SpaceTravel._body_meshes, SpaceTravel._ball_spheres, PlanetTerrain._flat_kept, PlanetTerrain._far_kept,
			PlanetTerrain._prewarmed, GlobeTerrain._kept]:
		_drop(d, id)
	var pooled = SpaceTravel._pool.get(id)
	SpaceTravel._pool.erase(id)
	if pooled is Node and is_instance_valid(pooled) and not (pooled as Node).is_inside_tree():
		(pooled as Node).queue_free()


## Erase `id` and every "id/..." key.
static func _drop(d: Dictionary, id: String) -> void:
	for k in d.keys():
		if str(k) == id or str(k).begins_with(id + "/"):
			d.erase(k)


# ------------------------------------------------------------------ where Try it puts you

## Where Try it puts the ship, in planet `id`'s own scene (its port the origin,
## its ball's centre straight under it): inside its bubble at altitude_frac of
## its handoff, tilted tilt_deg from over the port toward the sun, nose on the
## port. { position, basis, speed, throttle }, as a warp's handoff.
static func arrival(id: String) -> Dictionary:
	var t := cfg()
	var cc = _cc()
	var c: Dictionary = cc.planets.get(id, {})
	if c.is_empty():
		return {}
	var r := radius(id)
	var alt := PlanetGen.handoff_altitude(str(c.get("type", ""))) * clampf(float(t.get("altitude_frac", 0.7)), 0.2, 0.95)
	var centre := Vector3(0, -r, 0)
	var sun := PlanetGen.system_sun(null, str(c.get("system", ""))) - PlanetGen.system_port(id)
	var side := Vector3(sun.x, 0.0, sun.z)
	side = side.normalized() if side.length() > 1.0 else Vector3.BACK
	var tilt := deg_to_rad(clampf(float(t.get("tilt_deg", 25.0)), 10.0, 60.0))
	var out := (Vector3.UP * cos(tilt) + side * sin(tilt)).normalized()
	var at := centre + out * (r + alt)
	return { "position": at, "basis": Basis.looking_at((Vector3.ZERO - at).normalized(), out),
		"speed": float(t.get("speed", 120.0)), "throttle": float(t.get("throttle", 0.3)) }


## The planet's ball radius as its scene takes it (SpaceTravel.setup).
static func radius(id: String) -> float:
	var built := PlanetGen.build(id)
	var r := float(built.get("world", {}).get("terrain", {}).get("sphere_radius", 0.0))
	return r if r > 0.0 else PlanetGen.ball_radius(_cc().planets.get(id, {}))


## What Try it decides: { to, system, ship, extra } (extra carries the handoff
## and the hour, so the light stays put). `pilot`: the ShipPilot, or null.
static func plan(id: String, pilot = null) -> Dictionary:
	var extra := { "handoff": arrival(id), "tried": id }
	var ship := GameFlow.flown_ship      # no pilot (a test): the ship you last flew
	if pilot != null:
		ship = str(pilot.ship_id)
		var look = pilot.demo.get("look") if pilot.get("demo") != null else null
		if look != null:
			extra["hour"] = float(look.hour)
			extra["preset"] = str(look.current)
		var chase = pilot.get("chase")
		if chase != null:
			extra["handoff"]["camera_mode"] = chase.mode
	return { "to": id, "system": str(_cc().planets.get(id, {}).get("system", "")), "ship": ship, "extra": extra }


## Try it: keep `p`, then travel to it, in their ship in orbit over it. Returns
## the plan ({} when the file could not be written or it is not in the game).
static func go(p: Dictionary, pilot = null, tree: SceneTree = null) -> Dictionary:
	if why_not() != "":
		return {}
	var id := keep(p)
	if id == "" or not _cc().planets.has(id):
		return {}
	var pl := plan(id, pilot)
	if pilot != null:
		# Your own ship, wherever you are (on foot: the one you came in).
		var b: int = pilot.berth_of(str(pilot.pit_key)) if "pit_key" in pilot else -1
		GameFlow.flown_key = pilot.berth_key(b) if b >= 0 else pilot.berth_key()
		GameFlow.flown_taken = pilot.taken_marks(b) if pilot.has_method("taken_marks") else {}
		if b >= 0:
			pl["ship"] = str(pilot.berths[b].get("ship_id", pl.ship))
	GameFlow.travel(tree, id, str(pl.ship), PlanetGen.display_name(PlanetGen.build(id)), pl.extra)
	return pl


## Remove from my game while in its scene (flying near it, or on it): open space
## takes over, the ship where the planet was. Call before remove().
static func leave_plan(id: String, pilot = null) -> Dictionary:
	var here := PlanetGen.system_port(id)
	var open := PlanetGen.system_port(PlanetGen.open_space_id())
	if here == Vector3.INF:
		return {}
	var h := arrival(id)
	var at: Vector3 = h.position
	if pilot != null and pilot.piloting:
		at = pilot.atmo.position()
		h["basis"] = pilot.atmo.flight.basis
		h["speed"] = pilot.atmo.speed()
		h["throttle"] = pilot._throttle
	# Just outside where its bubble was, so nothing hands back.
	var centre := Vector3(0, -radius(id), 0)
	var dirv := (at - centre).normalized() if (at - centre).length() > 1.0 else Vector3.UP
	var reach := PlanetGen.bubble_radius(id, true) + PlanetGen.hysteresis()
	if (at - centre).length() < reach:
		at = centre + dirv * reach
	h["position"] = at + here - open
	return { "to": PlanetGen.open_space_id(), "extra": { "handoff": h } }
