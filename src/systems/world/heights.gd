extends Node3D
## The Red Heights' city centres in the game (docs/planets/red_heights/PLAN.md).
## A planet with a `heights` block names a file (content/core/heights/<planet>.json,
## written by tools/planets/red_heights_layout.py). DesertLandforms stands its
## peaks; this node dresses its `centres` with the city pieces
## (heights_city.gd, numbers in content/look/heights_city.json): blocks on every
## shelf of the centre's rock, footbridges, edge streets, towers.
##
## A centre is `far.sectors` wedges round its rock's middle:
##   - from the start: every block and tower section as a box in the ship's
##     ground (WorldGround, so a ship and a speeder know the roofs and walls),
##     and each wedge's plain far version, one mesh a material: the city's
##     shape from the air costs little;
##   - round each rock's foot the shanty belt (heights_city.json `shanty`), off
##     the roads, the lift's side and the neighbouring rocks, a wedge at a time
##     the same way;
##   - by sight: a wedge's full version (windows, ledges, rails, signs) and its
##     colliders, a wedge a step, once the camera is within far_m and `LEAD_M`;
##     from then the far version draws only past far.far_m.
## A centre with a `road` (the Crown, under the port) has a lit road down from
## its top to the valley floor: a mountain town's road up (HillRamp, Settlements'
## pieces) on piers of its own, ground and solid from the start. The planet's
## valley roads leave from its foot (RoadNetwork's "port" end).
## The file's `skyway` is one closed loop of deck a speeder rides, level all the
## way (60 m over the valley floor at the Crown's foot), on piers, with merge
## ramps: a lane beside the deck, then a spiral down to a valley road. Where the
## port's road down passes its height beside it the two are joined (the slip).
## It is the road down's kind of thing: boxes in the ship's ground from the
## start, meshes a material, colliders in bodies of a few dozen.
## A centre with `hide_low` (the Crown) has a wide top the player stands on:
## from up there the top itself hides what stands low on the shelves and the
## shanty, so a wedge keeps those as nodes of their own and they are not drawn
## while the eye is on the top (one small check a frame for that centre; nothing
## else here ticks).
## A centre that stands on a place's rock (its `rock` is "butte_<place>") keeps
## the place's top clear (the town is there) and the gate's side open (its lift
## and bridge). Render rules: kit boxes merged a material, glows not lights.

const City := preload("res://src/systems/world/heights_city.gd")
const Kit := preload("res://src/systems/world/town_buildings.gd")
const Streets := preload("res://src/systems/world/quarter_streets.gd")
const Life := preload("res://src/systems/world/quarter_life.gd")
const Paths := preload("res://src/systems/world/heights_paths.gd")
const Scenes := preload("res://src/systems/world/street_scenes.gd")
const SceneLife := preload("res://src/systems/world/street_scene_life.gd")
const Street := preload("res://src/systems/world/street_events.gd")
const Traffic := preload("res://src/systems/world/skyway_traffic.gd")
const RampCheckpoint := preload("res://src/systems/world/ramp_checkpoint.gd")
const SkywayRace := preload("res://src/systems/world/skyway_race.gd")
## How far before a wedge's full version shows it is built.
const LEAD_M := 160.0
## Half the width kept clear along the gate's side of a place's rock.
const GATE_KEEP_M := 9.0

var demo                           ## town_demo.gd, may be null (tests)
var ground: WorldGround
var planet: Dictionary = {}
var data: Dictionary = {}          ## the heights file
var centres: Array = []            ## { id, look, plan, rock, gate, seed, towers, wedges: [{ far, near, box, at }] }
var boxes := 0                     ## boxes put in the ship's ground
var shapes := 0                    ## box colliders made so far (the near wedges')
var shacks := 0                    ## shacks in the shanty belts
var homes := 0                     ## homes in the quarters on the tops
var sky: Dictionary = {}           ## the skyway (skyway_of), {} with none
var traffic                        ## the skyway's traffic (SkywayTraffic), null with none
var street                         ## issue #1103: street events (StreetEvents), null till a quarter has life
var scene_life                     ## issue #1157: every centre's street scenes (StreetSceneLife), null with no demo
var heat                           ## issue #1102: the city's guards after a stolen speeder (CityHeat), null with none
var checkpoint                     ## issue #1107: the Remnant checkpoint at a ramp's foot (RampCheckpoint), null with no block
var market_run                     ## issue #1171: the market run's keepers and street searches (MarketRunStreet), null till a quarter has life
var race                           ## issue #1108: a racer in its traffic who offers you a ring lap (SkywayRace), null with no traffic
var lifts: Array = []              ## the glass lifts between shelves built so far (Lift)
var _lift_wake := 120.0
var _lift_t := 0.0
var _queue: Array = []
var _watched: Array = []           ## the centres with `hide` (see _process)
var _started := false
var _whole := false


## Has the planet any city centre to dress?
static func on_planet(planet_cfg: Dictionary) -> bool:
	return not (DesertLandforms.heights_of(planet_cfg.get("cfg", planet_cfg)).get("centres", []) as Array).is_empty()


func setup(town_demo, world_ground: WorldGround, planet_cfg: Dictionary) -> void:
	demo = town_demo
	ground = world_ground
	planet = planet_cfg
	data = DesertLandforms.heights_of(planet.get("cfg", planet))
	name = "Heights"


## Everything now (a staged handoff calls build_step once a frame instead).
func build() -> void:
	_whole = true
	while not build_step():
		pass


## The next piece: a centre's ground boxes and far version, or one wedge's full
## version. True once what can be seen is built.
func build_step() -> bool:
	if not _started:
		_start()
	_take_in_sight()
	if _queue.is_empty():
		return true
	(_queue.pop_front() as Callable).call()
	return _queue.is_empty()


## After the first build: the next wedge that has come into sight. True if it built one.
func late_step() -> bool:
	if not _started:
		return false
	_take_in_sight()
	if _queue.is_empty():
		return false
	(_queue.pop_front() as Callable).call()
	return true


# ------------------------------------------------------------------ the plan

## Every centre on its rock: the rock's frame (RockMountain's mesh frame) and
## its towers placed on the shelves under them.
func _start() -> void:
	_started = true
	var sp := ground.sphere() if ground != null else null
	if sp == null or data.is_empty():
		return
	var lf: Dictionary = demo.landforms.data if demo != null and demo.get("landforms") != null \
		and not (demo.landforms.data as Dictionary).is_empty() else DesertLandforms.load_for(planet)
	var spots := {}
	for m in DesertLandforms.mountain_spots(lf, sp):
		spots[str(m.id)] = m
	var roads: Array = demo.roads.roads if demo != null and demo.get("roads") != null else RoadNetwork.plan(planet, sp)
	var k := 0
	var ways: Array = []
	# (After the centres, the villages' rocks dressed as theirs are: issue #1111.)
	for c in (data.get("centres", []) as Array) + (data.get("villages", []) as Array):
		k += 1
		var m: Dictionary = spots.get(str(c.rock), {})
		if m.is_empty():
			continue
		var e := site(c, sp, m, k)
		e["life_cfg"] = life_of(planet, str(c.id))
		var town: Dictionary = demo.town.data if demo != null and demo.get("town") != null else planet.get("town", {})
		var q := {}
		if str(c.rock).begins_with("butte_"):
			# A mountain town's own top (issue #1111): the rows stand round its layout.
			q = quarter_on_top(c, e, place_layout(planet, str(c.rock).trim_prefix("butte_")), life_of(planet, str(c.id)))
		else:
			q = quarter_of(c, sp, e, town, data.get("crown", {}), life_of(planet, str(c.id)))
		if not q.is_empty():
			q["id"] = str(c.id)         # issue #1263: which centre's top it is (how it signs)
			e["quarter"] = q
		var w := way_of(c, sp, m)
		if not w.is_empty():
			way_piers(w, sp, roads)
			e["way"] = w
			ways.append(w)
		centres.append(e)
	sky = skyway_of(data, sp, spots.values(), roads, ways)
	if not sky.is_empty():
		ways.append(sky)
	for e in centres:
		e["keep"] = keep_out(e, sp, spots.values(), roads, ways)
		e["bins"] = City.keep_bins(e.keep)
		# No tower through a road in the air.
		e.towers = (e.towers as Array).filter(func(t): return not City.in_keep(e.keep, Vector2(t.xf.origin.x, t.xf.origin.z),
			0.0, Vector2.ONE * float(t.w) * 0.7, float(t.xf.origin.y) + float(t.h), true))
		# Glass lifts from each shelf's street to the next one's up; to the top
		# only where nothing stands on it (no town, no quarter).
		e["lifts"] = City.lift_spots(e.plan, int(e.seed), GATE_KEEP_M if e.gate else 0.0, e.bins, e.towers,
			not e.gate and not e.has("quarter"))
		# Issue #1256: stair streets between its stone shelves, off the lifts
		# (in the same list for dress_centre: its blocks and rails keep off both).
		e["stairs"] = City.stair_spots(e.plan, int(e.seed), str(e.look), float(e.get("noir_below", 0.0)), e.lifts,
			GATE_KEEP_M if e.gate else 0.0, e.bins, e.towers, not e.gate and not e.has("quarter"))
		e["ways_up"] = (e.lifts as Array) + (e.stairs as Array)
		_queue.append(_far.bind(e))
	if not sky.is_empty():
		_queue.append(_sky_ground.bind(sky))
	_watched = centres.filter(func(e): return e.has("hide"))
	_lift_wake = float(City.data().get("lift", {}).get("wake_m", 120.0))
	var any_lift := centres.any(func(e): return not (e.get("lifts", []) as Array).is_empty())
	set_process((not _watched.is_empty() or any_lift) and demo != null and demo.has_method("sight_eye"))


## A centre's or a tower's style for the city kit: its look, or its centre's
## district where that look is noir (heights_city.json `districts`).
static func _style(look: String, c: Dictionary) -> String:
	return str(c.get("district", look)) if look == "noir" else look


## A centre on its rock: { id, look, plan, rock (the mesh's frame), gate (it
## stands on a place's rock), seed, towers: [{ xf (in the rock's frame), h, w,
## look, i, sector }] }.
static func site(c: Dictionary, sp: PlanetSphere, m: Dictionary, seed: int) -> Dictionary:
	var p: Dictionary = m.plan
	var g: Transform3D = RockMountain.placement(sp, m.map, p).frame
	var rock := rock_frame(sp, m)
	var gate := str(c.rock).begins_with("butte_") or bool(c.get("gate", false))
	var n := int(City.data().far.sectors)
	var min_h := float(City.data().tower.min_h)
	var inv := rock.affine_inverse()
	var towers: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var i := 0
	for t in c.get("towers", []):
		i += 1
		var yaw := rng.randf() * TAU
		# [m east, m south] of the middle on the map, onto the rock's own frame.
		var local := inv * (g * Vector3(float(t[0]), 0.0, float(t[1])))
		var at := Vector2(local.x, local.z)
		var base := City.rock_height(p, at)
		if gate and (base > float(p.height) - 0.5 or (at.x > 0.0 and absf(at.y) < GATE_KEEP_M + float(t[3]))):
			continue                  # the place's own top, and its lift's side
		towers.append({ "xf": Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, base, at.y)),
			"h": maxf(min_h, float(t[2]) - base), "w": float(t[3]), "look": _style(str(t[4]), c), "i": seed * 100 + i,
			"sector": City.sector_of(at, n) })
	var e := { "id": str(c.id), "look": _style(str(c.get("look", "stone")), c), "plan": p, "rock": rock, "gate": gate,
		"noir_below": float(c.get("noir_below_m", 0.0)),
		"seed": seed, "towers": towers, "map": m.map, "wedges": [] }
	if c.has("hide_low"):
		# The top's ground in the rock's frame, and what counts as low under it.
		var top := (inv * sp.surface_at((m.map as Vector2).x, (m.map as Vector2).y)).y
		e["hide"] = { "top": top, "within": float(c.hide_low.within_m), "under": float(c.hide_low.under_m),
			"low_y": top - float(c.hide_low.top_below_m), "on": false }
	return e


## A centre's quarter on its top, round the town that stands there (its
## `quarter` block; the Crown's: the port's small homes outside its wall), as
## HeightsCity.quarter takes it, all in the rock's frame: { y (the top's
## ground), centre, rect (the town's wall, from its layout's bounds), gates:
## [[where, which way out]] (the layout's "gate" markers), clear: [Rect2] (the
## apron by the main gate, `apron_keep` along the wall from the gate's middle:
## the speeder seller's post stands there), tier (the rock's top: the rim),
## rim (where the level ground ends), squares (QuarterStreets.squares of `life`,
## the planet's city_life for this centre: also in `clear`), life }. {} with no
## quarter or no town.
static func quarter_of(c: Dictionary, sp: PlanetSphere, e: Dictionary, town: Dictionary, crown: Dictionary,
		life: Dictionary = {}) -> Dictionary:
	var bd: Dictionary = town.get("bounds", {})
	if not c.has("quarter") or bd.is_empty():
		return {}
	var qc: Dictionary = c.quarter
	var inv := (e.rock as Transform3D).affine_inverse()
	var map: Vector2 = e.map
	# The town's floor (not the sand under its paving): what the quarter stands on.
	var y := (inv * sp.plateau_at(map.x, map.y)).y
	# The town's own frame is the world's: its floor is level at the middle.
	var a := inv * Vector3(float(bd.min[0]), 0.0, float(bd.min[1]))
	var b := inv * Vector3(float(bd.max[0]), 0.0, float(bd.max[1]))
	var rect := Rect2(minf(a.x, b.x), minf(a.z, b.z), absf(b.x - a.x), absf(b.z - a.z))
	var tiers: Array = e.plan.tiers
	var tier: Dictionary = tiers[tiers.size() - 1]
	var gates: Array = []
	var main := Vector2.ZERO
	for m in town.get("markers", []):
		var id := str(m.get("id", ""))
		if id != "gate" and not id.begins_with("gate_"):
			continue
		var g := inv * Vector3(float(m.pos[0]), 0.0, float(m.pos[2]))
		var at := Vector2(g.x, g.z)
		var sides := [[at.x - rect.position.x, Vector2.LEFT], [rect.end.x - at.x, Vector2.RIGHT],
			[at.y - rect.position.y, Vector2.UP], [rect.end.y - at.y, Vector2.DOWN]]
		sides.sort_custom(func(p, q): return float(p[0]) < float(q[0]))
		gates.append([at, sides[0][1]])
		if id == "gate":
			main = at
	var clear: Array = []
	var forecourts: Array = []
	var hole := rect
	var keep: Array = qc.get("apron_keep", [-20.0, 20.0])
	for bx in town.get("boxes", []):
		if str(bx.get("id", "")) == "gate_apron":
			var p0 := inv * Vector3(float(bx.min[0]), 0.0, float(bx.min[2]))
			var p1 := inv * Vector3(float(bx.max[0]), 0.0, float(bx.max[2]))
			clear.append(Rect2(minf(p0.x, p1.x), main.y + float(keep[0]), absf(p1.x - p0.x), float(keep[1]) - float(keep[0])))
			# The apron is the town's own ground: the top's paving butts it. A town
			# that leaves it as sand (`pave_apron`): a forecourt is laid over it
			# (HeightsCity.street_paint), so the gate's street runs on into the quarter's.
			var apron := Rect2(minf(p0.x, p1.x), minf(p0.z, p1.z), absf(p1.x - p0.x), absf(p1.z - p0.z))
			hole = hole.merge(apron)
			if bool(qc.get("pave_apron", false)):
				forecourts.append(apron)
	# The squares of its life (markets, speeder stalls): no home stands on one.
	var squares: Array = Streets.squares(life, rect, int(e.seed))
	for s in squares:
		clear.append(s.rect)
	return { "y": y, "centre": tier.centre, "rect": rect, "hole": hole, "gates": gates, "clear": clear, "tier": tier, "forecourts": forecourts,
		"rim": float(crown.get("rim_m", 200.0)), "squares": squares, "life": life }


## A mountain town's layout by its place id (SettlementGen's: y 0 on its top,
## its floors' middle over the rock's), {} with no such place.
static func place_layout(planet_cfg: Dictionary, id: String) -> Dictionary:
	var st = (planet_cfg.get("cfg", planet_cfg) as Dictionary).get("settlements", {})
	if not (st is Dictionary):
		return {}
	for p in (st as Dictionary).get("places", []):
		if str(p.get("id", "")) == id:
			return SettlementGen.layout(p, st)
	return {}


## Issue #1111: a centre's quarter on a mountain town's own top (its `quarter`
## block), as quarter_of makes the Crown's: the same rows of homes, streets and
## paving round the town's layout `lay`, out to the rock's rim, all in the
## rock's frame. The paving is level with the town's own (`lift_m` over the
## rock's top) and is the floor everywhere (no level ground under it: `rim`
## is past the edge). clear: the way in from the gate to the rim, `way_half_m`
## each side of the gate's line (the lift's deck or the road's bridge lands
## there). {} with no quarter or no layout.
static func quarter_on_top(c: Dictionary, e: Dictionary, lay: Dictionary, life: Dictionary = {}) -> Dictionary:
	var bd: Dictionary = lay.get("bounds", {})
	if not c.has("quarter") or bd.is_empty():
		return {}
	var qc: Dictionary = c.quarter
	var mid := SettlementGen.centre(lay)
	var tiers: Array = e.plan.tiers
	var tier: Dictionary = tiers[tiers.size() - 1]
	var rect := Rect2(float(bd.min[0]) - mid.x, float(bd.min[1]) - mid.y, float(bd.max[0]) - float(bd.min[0]),
		float(bd.max[1]) - float(bd.min[1]))
	var hole := SettlementGen._floors(lay)
	hole.position -= mid
	hole = hole.merge(rect)
	# An outpost's yard on this top (`yards`: [x, z, reach]): no home or street on
	# it (cleared, below). The paving runs on under its sand, which lies a few
	# centimetres over it (PlanetTerrain.TOP_YARD_LIFT).
	var yards: Array = []
	for yd in c.get("yards", []):
		var yr := float(yd[2])
		yards.append(Rect2(float(yd[0]) - yr, float(yd[1]) - yr, yr * 2.0, yr * 2.0))
	var gates: Array = []
	var main := Vector2(rect.end.x, 0.0)
	for m in lay.get("markers", []):
		var id := str(m.get("id", ""))
		if id != "gate" and not id.begins_with("gate_"):
			continue
		var at := Vector2(float(m.pos[0]) - mid.x, float(m.pos[2]) - mid.y)
		var sides := [[at.x - rect.position.x, Vector2.LEFT], [rect.end.x - at.x, Vector2.RIGHT],
			[at.y - rect.position.y, Vector2.UP], [rect.end.y - at.y, Vector2.DOWN]]
		sides.sort_custom(func(p, q): return float(p[0]) < float(q[0]))
		gates.append([at, sides[0][1]])
		if id == "gate":
			main = at
	var half := float(qc.get("way_half_m", 8.0))
	var reach := RockMountain.wall(tier, 0.0, float(tier.top)) + 20.0
	# (The lift and the road's bridge are on the rock's own line, z 0.)
	# A gate road off the skyway lands beside them (`road_way`: [z, half]).
	var z0 := minf(main.y, 0.0) - half
	var z1 := maxf(main.y, 0.0) + half
	var rw: Array = qc.get("road_way", [])
	if rw.size() >= 2:
		z0 = minf(z0, float(rw[0]) - float(rw[1]))
		z1 = maxf(z1, float(rw[0]) + float(rw[1]))
	var clear: Array = [Rect2(minf(main.x, hole.end.x), z0, reach, z1 - z0)]
	clear.append_array(yards)
	# A gate road that lands round from the gate (`road_clear`: [[x, z, half]]).
	for rc in qc.get("road_clear", []):
		var rh := float(rc[2])
		clear.append(Rect2(float(rc[0]) - rh, float(rc[1]) - rh, rh * 2.0, rh * 2.0))
	var squares: Array = Streets.squares(life, rect, int(e.seed))
	for s in squares:
		clear.append(s.rect)
	return { "y": float(e.plan.height) + float(qc.get("lift_m", 0.02)), "centre": tier.centre, "rect": rect, "hole": hole,
		"gates": gates, "clear": clear, "tier": tier, "rim": 1.0e6, "squares": squares, "life": life }


## What lives on a centre's quarter: the planet's `city_life` block for it ({} with none).
static func life_of(planet_cfg: Dictionary, id: String) -> Dictionary:
	var all = (planet_cfg.get("cfg", planet_cfg) as Dictionary).get("city_life", {})
	return (all as Dictionary).get(id, {}) if all is Dictionary else {}


## A rock's mesh frame on the ground (RockMountain's placement, turned and sunk).
static func rock_frame(sp: PlanetSphere, m: Dictionary) -> Transform3D:
	var pl := RockMountain.placement(sp, m.map, m.plan)
	var g: Transform3D = pl.frame
	return Transform3D(g.basis * Basis(Vector3.UP, float(pl.yaw)), g.origin - g.basis.y * float(pl.sink))


# ------------------------------------------------------------------ the road down

## A centre's lit road down from its top to the valley floor (its `road` block:
## HillRamp's numbers, `from_m` where its bridge leaves the top, `lift_m` its deck
## over the top's ground), in the shape Settlements' way_up, way_parts and
## way_solids take: { id, height, kerb_h, ramp, rock, cfg, plan, piers: [] }.
## {} with no road.
static func way_of(c: Dictionary, sp: PlanetSphere, m: Dictionary) -> Dictionary:
	if not c.has("road"):
		return {}
	var rc: Dictionary = c.road
	var p: Dictionary = m.plan
	var rock := rock_frame(sp, m)
	var inv := rock.affine_inverse()
	var mid: Vector2 = m.map
	# The top it leaves from: the ground under its bridge's first stretch (the
	# port's plateau, outside its gate), and `lift_m` over the highest of it.
	var from := float(rc.get("from_m", 200.0))
	var top := -INF
	for i in 6:
		var q := sp.world_to_map(rock * Vector3(from + 3.0 * float(i), 0.0, 0.0))
		top = maxf(top, (inv * sp.surface_at(q.x, q.y)).y + sp.paving_over(q.x, q.y))
	top += float(rc.get("lift_m", 0.05))
	var r := float(p.radius) + float(rc.get("out_m", 16.0)) + float(rc.get("width_m", 10.0)) * 0.5
	var sand := func(a: float) -> float:
		var q := sp.world_to_map(rock * Vector3(cos(a) * r, 0.0, sin(a) * r))
		return (inv * sp.surface_at(q.x, q.y)).y
	var ramp := HillRamp.plan(rc, float(p.radius), top, from + 3.0, sand)
	return { "id": str(c.id), "height": top, "kerb_h": float(rc.get("kerb_h", 0.8)), "ramp": ramp, "rock": rock,
		"cfg": rc, "plan": p, "piers": [] }


## Where the planet's roads leave the port from when it stands on a rock with a
## road down: `hub_m` on from that road's foot (RoadNetwork.road_ends: a
## junction). `spots`: the planet's mountains by id. {} with no such road.
static func port_end(cfg: Dictionary, sp: PlanetSphere, spots: Dictionary) -> Dictionary:
	for c in DesertLandforms.heights_of(cfg).get("centres", []):
		var m: Dictionary = spots.get(str(c.get("rock", "")), {})
		if not c.has("road") or m.is_empty():
			continue
		var w := way_of(c, sp, m)
		var a0 := float(w.ramp.start_angle)
		var r := float(w.ramp.radius)
		var at := Vector3(cos(a0) * r, 0.0, sin(a0) * r) + Vector3(sin(a0), 0.0, -cos(a0)) * float(c.road.get("hub_m", 26.0))
		var q := sp.world_to_map((w.rock as Transform3D) * at)
		return { "at": q, "centre": q, "junction": true }
	return {}


## The road's piers, into `w.piers` ([Transform3D in the rock's frame, size]): one
## under every `pier_every`-th piece down to a metre under the ground (moved on a
## piece, or left out, where a valley road passes under), and one every
## `bridge_pier_m` under the bridge where it runs over the rock's shelves.
static func way_piers(w: Dictionary, sp: PlanetSphere, roads: Array) -> void:
	var rc: Dictionary = w.cfg
	var rock: Transform3D = w.rock
	var inv := rock.affine_inverse()
	var size: Array = rc.get("pier", [2.6, 3.8])
	var every := maxi(1, int(rc.get("pier_every", 3)))
	var keep := float(rc.get("pier_road_keep_m", 9.0))
	var mid := sp.world_to_map(rock.origin)
	var near: Array = []
	for road in roads:
		for q: Vector2 in road.pts:
			if q.distance_to(mid) < float(w.ramp.radius) + 40.0:
				near.append(q)
	var clear := func(at: Vector3) -> bool:
		var q := sp.world_to_map(rock * at)
		for n: Vector2 in near:
			if q.distance_to(n) < keep:
				return false
		return true
	var piers: Array = w.piers
	var segs: Array = w.ramp.segments
	var i := every - 1
	while i < segs.size():
		for j: int in [i, i + 1, i - 1]:
			if j >= segs.size() or not clear.call((segs[j].xf as Transform3D).origin):
				continue
			var xf: Transform3D = segs[j].xf
			var under := (float(segs[j].y0) + float(segs[j].y1)) * 0.5 - Settlements.SLAB
			var q := sp.world_to_map(rock * xf.origin)
			var foot := (inv * sp.surface_at(q.x, q.y)).y - 1.0
			if under - foot > 1.5:
				piers.append([xf * Transform3D(Basis.IDENTITY, Vector3(0, (under + foot) * 0.5, 0)), Vector3(float(size[0]), under - foot, float(size[1]))])
			break
		i += every
	var b: Dictionary = w.ramp.bridge
	var under := float(b.y) - Settlements.SLAB
	var step := float(rc.get("bridge_pier_m", 30.0))
	var x := float(b.x1) - float(w.ramp.width) - step
	while x > float(b.x0):
		var foot := City.rock_height(w.plan, Vector2(x, 0.0))
		if foot > 0.5 and under - foot > 3.0 and clear.call(Vector3(x, 0.0, 0.0)):
			piers.append([Transform3D(Basis.IDENTITY, Vector3(x, (under + foot - 1.0) * 0.5, 0)), Vector3(float(size[0]), under - foot + 1.0, float(size[1]))])
		x -= step


## What a road in the air keeps clear in centre `e`'s frame, as City.in_keep's
## circles: under each piece and along the bridge nothing as tall as the deck
## ([Vector2, radius, the height things stay under]); at a pier nothing at all.
static func way_keep(w: Dictionary, e: Dictionary) -> Array:
	if w.has("pieces"):
		return sky_keep(w, e)
	var to: Transform3D = (e.rock as Transform3D).affine_inverse() * (w.rock as Transform3D)
	var reach := float(e.plan.radius) + float(City.data().shanty.out_m) + 30.0
	var half := float(w.ramp.width) * 0.5 + 4.0
	var out: Array = []
	for sg in w.ramp.segments:
		var o: Vector3 = (sg.xf as Transform3D).origin
		var l := to * Vector3(o.x, (float(sg.y0) + float(sg.y1)) * 0.5, o.z)
		if Vector2(l.x, l.z).length() < reach:
			out.append([Vector2(l.x, l.z), half, l.y - Settlements.SLAB - 2.5])
	# The run in to its foot, from where the valley's roads leave (port_end).
	var a0 := float(w.ramp.start_angle)
	var r := float(w.ramp.radius)
	var d := 0.0
	while d < float(w.cfg.get("hub_m", 26.0)) + 12.0:
		var l := to * (Vector3(cos(a0) * r, 0.0, sin(a0) * r) + Vector3(sin(a0), 0.0, -cos(a0)) * d)
		if Vector2(l.x, l.z).length() < reach:
			out.append([Vector2(l.x, l.z), half])
		d += 5.0
	var b: Dictionary = w.ramp.bridge
	var x := float(b.x0)
	while x <= float(b.x1):
		var l := to * Vector3(x, float(b.y), 0.0)
		if Vector2(l.x, l.z).length() < reach:
			out.append([Vector2(l.x, l.z), half, l.y - Settlements.SLAB - 2.5])
		x += 6.0
	for p in w.piers:
		var l := to * (p[0] as Transform3D).origin
		if Vector2(l.x, l.z).length() < reach:
			out.append([Vector2(l.x, l.z), maxf((p[1] as Vector3).x, (p[1] as Vector3).z) * 0.5 + 1.5])
	return out


## What the city on centre `e` keeps off, as circles in the rock's frame
## (City.in_keep: [Vector2, radius] or [Vector2, radius, the height things stay
## under]): every other rock's foot, every road within reach, and each road in
## the air (`ways`: way_of's).
static func keep_out(e: Dictionary, sp: PlanetSphere, mountains: Array, roads: Array, ways: Array = []) -> Array:
	var sh: Dictionary = City.data().shanty
	var reach := float(e.plan.radius) + float(sh.out_m) + 12.0
	var inv: Transform3D = (e.rock as Transform3D).affine_inverse()
	var here: Vector2 = e.map
	var out: Array = []
	for m in mountains:
		var r := float(m.plan.radius)
		if (m.map as Vector2).distance_to(here) > reach + r or (m.map as Vector2).distance_to(here) < 1.0:
			continue
		var l := inv * sp.surface_at((m.map as Vector2).x, (m.map as Vector2).y)
		out.append([Vector2(l.x, l.z), r + 1.5])
	var half := float(sh.road_half_m)
	for road in roads:
		var pts: PackedVector2Array = road.pts
		for i in range(1, pts.size()):
			if minf(pts[i - 1].distance_to(here), pts[i].distance_to(here)) > reach + pts[i - 1].distance_to(pts[i]):
				continue
			var n := maxi(1, int(pts[i - 1].distance_to(pts[i]) / 4.0))
			for j in n:
				var q := pts[i - 1].lerp(pts[i], float(j) / float(n))
				if q.distance_to(here) < reach:
					var l := inv * sp.surface_at(q.x, q.y)
					out.append([Vector2(l.x, l.z), half])
	for w in ways:
		out.append_array(way_keep(w, e))
	return out


# ------------------------------------------------------------------ the skyway

## The height of the skyway's level by distance from the port: the surface a
## speeder feels as level (square to PlanetSphere.up_at, which leans from the
## port's flat floor to the ball's own up further out), `alt` over the ball
## where it is `r0` from the port. { from, step, s: [m over the ball] }.
static func level_table(sp: PlanetSphere, alt: float, r0: float, r_min: float, r_max: float) -> Dictionary:
	var step := 4.0
	var lo := floorf(minf(r_min, r0) / step) * step
	var n := ceili((maxf(r_max, r0) - lo) / step) + 1
	var s := PackedFloat64Array()
	s.resize(n)
	var k0 := clampi(roundi((r0 - lo) / step), 0, n - 1)
	s[k0] = alt
	for dir: int in [1, -1]:
		var k := k0
		while k + dir >= 0 and k + dir < n:
			var r_a := lo + step * float(k)
			var r_b := lo + step * float(k + dir)
			var rad_a := sp.map_dir(0.0, -r_a)
			var rad_b := sp.map_dir(0.0, -r_b)
			var p := sp.center + rad_a * (sp.radius + s[k])
			var base := sp.center + rad_b * sp.radius
			var u := sp.up_at(p)
			var q := base + rad_b * ((p - base).dot(u) / rad_b.dot(u))
			u = sp.up_at((p + q) * 0.5)
			s[k + dir] = (p - base).dot(u) / rad_b.dot(u)
			k += dir
	return { "from": lo, "step": step, "s": s }


## The skyway's level over map point `m` (level_table).
static func level_at(sp: PlanetSphere, lv: Dictionary, m: Vector2) -> Vector3:
	var s: PackedFloat64Array = lv.s
	var f := clampf((m.length() - float(lv.from)) / float(lv.step), 0.0, float(s.size() - 1) - 0.001)
	var k := int(f)
	return sp.center + sp.map_dir(m.x, m.y) * (sp.radius + lerpf(s[k], s[k + 1], f - float(k)))


## One stretch of road from `a` to `b` as way_up's boxes, in a frame of its own
## (x along it and uphill, y the ball's up there): a floor `w` wide (a slab
## `thick` deep when it is level, a rise box when it climbs) and a kerb on its
## left and on its right, as it runs from a to b, where asked. `over`: how far
## it runs on past a and past b (_over: only a bend's outside edge needs it).
## `drop`: how far a level piece lies under its line, and how much narrower any
## piece is (half each side). Pieces that lap at a bend take turns at it, so the
## two never have a top, an underside or a side in one plane, which would flash
## (RENDER_RULES 7b); sloped ones that lap already tilt apart on top.
static func lane_piece(out: Array, sp: PlanetSphere, id: String, a: Vector3, b: Vector3, w: float, thick: float, kerb: float,
		left: bool, right: bool, over: Vector4, drop := 0.0, bank := 0.0) -> void:
	var mid := (a + b) * 0.5
	var up := sp.up_at(mid)
	var d := b - a
	var rise := d.dot(up)
	var fwd := rise >= 0.0
	if not fwd:
		d = -d
		rise = -rise
	var flat := d - up * rise
	var x := flat.normalized()
	var xf := Transform3D(Basis(x, up, x.cross(up)), mid)
	# Banked (`bank`, radians: + its right side down, as it runs from a to b):
	# rolled about its middle line, kerbs and all.
	if bank != 0.0:
		xf.basis = xf.basis.rotated(x, bank if fwd else -bank)
	var half := flat.length() * 0.5
	w -= drop
	var x0 := -half - (over.x if fwd else over.y)
	var x1 := half + (over.y if fwd else over.x)
	var level := rise < 0.02
	var y0 := -drop if level else 0.0
	var y1 := y0
	if level:
		out.append({ "id": id, "kind": "floor", "min": Vector3(x0, -thick - drop, -w * 0.5), "max": Vector3(x1, -drop, w * 0.5), "xf": xf })
	else:
		y0 = rise * 0.5 * x0 / half
		y1 = rise * 0.5 * x1 / half
		out.append({ "id": id, "kind": "floor", "rise": "+x", "min": Vector3(x0, y0, -w * 0.5), "max": Vector3(x1, y1, w * 0.5), "xf": xf })
	for side in 2:
		if not (left if side == 0 else right):
			continue
		# +z is the right of +x, and +x runs back along the road where it drops.
		var zs := (-1.0 if side == 0 else 1.0) * (1.0 if fwd else -1.0)
		# Through a bend the kerbs' road faces meet end to end, one unbroken wall
		# to slide along: on the inside of the bend a kerb stops short at the
		# corner (run on like the floor, its end would stand out into the road,
		# a face square on to whatever rides the kerb), on the outside it runs
		# on to close the corner. (over.z, over.w: the bend at each end, the
		# tangent of half its turn, + to the left.)
		var ends := [over.x, over.y]
		for e in 2:
			var t: float = over.z if e == 0 else over.w
			if t == 0.0:
				continue
			var inside := (t > 0.0) == (side == 0)
			ends[e] = -(w * 0.5 - 0.4) * absf(t) if inside else w * 0.5 * absf(t) + 0.02
		var k0 := -half - float(ends[0] if fwd else ends[1])
		var k1 := half + float(ends[1] if fwd else ends[0])
		var ky0 := y0 if level else rise * 0.5 * k0 / half
		var ky1 := y1 if level else rise * 0.5 * k1 / half
		out.append({ "id": "%s_kerb_%s" % [id, "l" if side == 0 else "r"], "kind": "wall",
			"min": Vector3(k0, ky0, minf(zs * w * 0.5, zs * (w * 0.5 - 0.4))),
			"max": Vector3(k1, ky1 + kerb, maxf(zs * w * 0.5, zs * (w * 0.5 - 0.4))), "xf": xf })


## How far a piece of a line of points runs on past its first point and past its
## second (x, y): nothing where the line runs straight on (the pieces butt), and
## at a bend enough to close its outside corner; and (z, w) the bend itself at
## each end, the tangent of half its turn, + to the left (lane_piece's kerbs).
static func _over(pts: PackedVector3Array, i: int, w: float, closed: bool) -> Vector4:
	var n := pts.size()
	var out := Vector4.ZERO
	for e in 2:
		var j := i + e
		var a := j - 1
		var c := j + 1
		if closed:
			a = posmod(a, n)
			c = posmod(c, n)
		elif a < 0 or c >= n:
			continue
		var p := pts[posmod(j, n)]
		var turn := (p - pts[a]).angle_to(pts[c] - p)
		if turn > 0.0005:
			out[e] = 0.05 + w * 0.5 * tan(turn * 0.5)       # (its outside edge runs on to the corner, no further)
			# (+ a turn to the left. The Heights sit near the top of the ball, the
			# port's: up is within a few degrees of +y all over them.)
			out[e + 2] = tan(turn * 0.5) * signf((p - pts[a]).cross(pts[c] - p).y)
	return out


## A piece's turn to lie low (lane_piece's `drop`): every other piece 4 cm down
## (the deck's up leans a little from piece to piece, which is 3 cm at a kerb),
## and the last of an odd loop of `n` 8 cm, so no two neighbours match.
static func _turn_drop(i: int, n: int) -> float:
	if n > 0 and n % 2 == 1 and i == n - 1:
		return 0.08
	return 0.04 * float(i % 2)


## The planet's skyway (the heights file's `skyway`), in the shape Settlements'
## way_up, way_parts and way_solids take, with its own boxes in the world's
## frame: { id, rock (identity), kerb_h, thick, width, pieces, piers: [[frame,
## size, "pier" | "core" | "arm"]], path (the deck's middle, a point a piece),
## ramps: [{ id, path, core (its spiral's foot), foot (the first point of
## path on the ground) }], slips: [{ at, half, way, from, count, deck }], slip: the skyway's of them or {} }. `mountains`: the planet's
## (mountain_spots); `roads`: its valley roads (no pier on one); `ways`: the
## roads down (way_of's), for the slip. {} with no skyway.
static func skyway_of(data: Dictionary, sp: PlanetSphere, mountains: Array, roads: Array, ways: Array) -> Dictionary:
	var sc: Dictionary = data.get("skyway", {})
	if (sc.get("pts", []) as Array).size() < 3:
		return {}
	var lk: Dictionary = City.data().skyway
	var w := float(sc.get("width_m", 16.0))
	var rw := float(sc.get("ramp_width_m", 9.0))
	var thick := float(lk.thick)
	var kerb := float(lk.kerb)
	var far := 0.0
	var near := INF
	for r in [sc] + (sc.get("ramps", []) as Array) + (sc.get("arcs", []) as Array) + (sc.get("grounds", []) as Array) + (sc.get("gates", []) as Array) \
			+ (sc.get("branches", []) as Array) + (sc.get("links", []) as Array):
		for q in r.pts:
			var d := Vector2(float(q[0]), float(q[1])).length()
			far = maxf(far, d)
			near = minf(near, d)
	var lv := level_table(sp, float(sc.get("alt_m", 0.0)), float(sc.get("alt_at_m", 410.0)), near - 60.0, far + 60.0)
	var loop := PackedVector3Array()
	for q in sc.pts:
		loop.append(level_at(sp, lv, Vector2(float(q[0]), float(q[1]))))
	var n := loop.size()
	var out := { "id": "skyway", "rock": Transform3D.IDENTITY, "kerb_h": kerb, "thick": thick, "width": w, "ramp_width": rw,
		"pieces": [], "piers": [], "path": loop, "ramps": [], "slip": {}, "cfg": sc }
	var pieces: Array = out.pieces
	# Which pieces have no kerb on a side: a ramp's lane runs beside them, or the
	# road down joins them. piece * 2 (its left) or piece * 2 + 1 (its right).
	var open := {}
	for r in sc.get("ramps", []):
		var i := int(r.lane[0])
		for _k in n:
			open[i * 2 + (0 if int(r.side) > 0 else 1)] = true
			if i == int(r.lane[1]):
				break
			i = (i + 1) % n
	var open_low := {}
	for r in sc.get("arcs", []):
		_open(open, r.lane, int(r.side), n)
		_open(open_low, r.low_lane, int(r.side), n)
	# A skyway to a borough (`branches`) has its own: by its id, piece * 2 (+ 1).
	var open_b := {}
	for b in sc.get("branches", []):
		open_b[str(b.id)] = {}
		if (b.from as Dictionary).has("mouth") and not (b.from as Dictionary).has("deck"):
			_open(open, b.from.mouth, 1, n)
	# One that leaves another's edge or ends on it (a T): no kerb across its mouth.
	for b in sc.get("branches", []):
		for key in ["from", "to"]:
			var t: Dictionary = b.get(key, {})
			if t.has("deck"):
				_open(open_b[str(t.deck)], t.mouth, int(t.side), 0)
	for l in sc.get("links", []):
		_open(open, l.ring_lane, 1, n)
		_open(open_b[str(l.deck)], l.deck_lane, -1 if str(l.kind) == "exit" else 1, 0)
	for r in sc.get("gates", []):
		if not r.has("lane"):
			continue
		if r.has("on"):
			_open(open_b[str(r.on)], r.lane, int(r.get("side", 1)), 0)
		else:
			_open(open, r.lane, int(r.get("side", 1)), n)
	out["slips"] = _slips(out, sp, ways)
	for sl in out.slips:
		var low_deck := str(sl.deck) == "low"
		if not low_deck and (out.slip as Dictionary).is_empty():
			out.slip = sl
		for i in n:
			var dn := (sp.up_at(loop[i]) * float((sc.get("low", {}) as Dictionary).get("drop_m", 0.0))) if low_deck else Vector3.ZERO
			var a := loop[i] - dn
			var b := loop[(i + 1) % n] - dn
			var mid := (a + b) * 0.5
			var to: Vector3 = (sl.at as Vector3) - mid
			var along := (b - a).normalized()
			# Beside the gap in the road's kerb, measured along the deck.
			if absf(to.dot(along)) < float(sl.half) + (b - a).length() * 0.5 and to.length() < w * 2.5:
				(open_low if low_deck else open)[i * 2 + (1 if to.dot(along.cross(sp.up_at(mid))) > 0.0 else 0)] = true
	for i in n:
		var a := loop[i]
		var b := loop[(i + 1) % n]
		lane_piece(pieces, sp, "road_s%03d" % i, a, b, w, thick, kerb, not open.has(i * 2), not open.has(i * 2 + 1), _over(loop, i, w, true),
			_turn_drop(i, n))
	var low: Array = []                # what stands under the deck: [where, half its width]
	for r in sc.get("ramps", []):
		_ramp(out, sp, lv, r, low)
	# The Low Loop: the same line `drop_m` under the deck, on the deck's own piers
	# (they stand through its middle), and the ramps that join the two and the
	# valley's roads to it.
	var drop := float((sc.get("low", {}) as Dictionary).get("drop_m", 0.0))
	out["low_drop"] = drop
	out["arcs"] = []
	if drop > 0.0:
		var lp := PackedVector3Array()
		for p in loop:
			lp.append(p - sp.up_at(p) * drop)
		out["low_path"] = lp
		for i in n:
			lane_piece(pieces, sp, "road_l%03d" % i, lp[i], lp[(i + 1) % n], w, thick, kerb, not open_low.has(i * 2), not open_low.has(i * 2 + 1),
				_over(lp, i, w, true), _turn_drop(i, n))
		var road_pts := _road_pts(roads, far + 60.0)
		var ak := 0
		for r in sc.get("arcs", []):
			_arc(out, sp, lv, r, drop, float(sc.get("arc_width_m", 10.0)), ak, road_pts)
			ak += 1
		ak = 0
		for r in sc.get("grounds", []):
			_ground_ramp(out, sp, lv, r, drop, float(sc.get("ground_width_m", 12.0)), ak, road_pts)
			ak += 1
	# The skyways to the boroughs, and the links between each and the ring.
	out["branches"] = []
	out["links"] = []
	out["stands"] = []                 # posts asked for under them: placed last, clear of every road below
	var bk := 0
	for b in sc.get("branches", []):
		var gate_at_end := false
		for r in sc.get("gates", []):
			if str(r.get("on", "")) == str(b.id) and int(r.get("lane_pieces", 0)) == 0:
				gate_at_end = true
		_branch(out, sp, lv, b, bk, open_b[str(b.id)], float(sc.get("gate_width_m", 12.0)) if gate_at_end else 0.0, sc.get("bank", {}))
		bk += 1
	bk = 0
	for l in sc.get("links", []):
		_link(out, sp, lv, l, float(sc.get("link_width_m", 10.0)), bk)
		bk += 1
	# The gate roads: from a lane beside the deck up to a borough's top.
	out["gates"] = []
	var gk := 0
	var gate_pts := _road_pts(roads, far + 60.0)
	for r in sc.get("gates", []):
		for m in mountains:
			if str(m.id) == str(r.get("rock", "")):
				_gate(out, sp, lv, r, m, float(sc.get("gate_width_m", 12.0)), gk, gate_pts)
		gk += 1
	_sky_piers(out, sp, mountains, roads, low, float(lk.pillar_every), lk.pillar)
	_stands(out, sp, mountains, gate_pts, float(lk.pillar_every), lk.pillar)
	return out


## Deck pieces lane[0] to lane[1] have no kerb on `side` (1 left, -1 right): into
## `open` as piece * 2 (left) or piece * 2 + 1.
static func _open(open: Dictionary, lane: Array, side: int, n: int) -> void:
	var i := int(lane[0])
	for _k in (n if n > 0 else int(lane[1]) - i + 1):
		open[i * 2 + (0 if side > 0 else 1)] = true
		if i == int(lane[1]):
			break
		i = (i + 1) % n if n > 0 else i + 1


## The valley roads' points within `reach` of the port (map metres).
static func _road_pts(roads: Array, reach: float) -> Array:
	var near: Array = []
	for road in roads:
		for q: Vector2 in road.pts:
			if q.length() < reach:
				near.append(q)
	return near


## A post under a ramp's piece from `a` to `b`, where it is well over the ground
## and off the valley's roads: into sky.piers.
static func _post(sky: Dictionary, sp: PlanetSphere, a: Vector3, b: Vector3, near: Array) -> void:
	var mid := (a + b) * 0.5
	var q := sp.world_to_map(mid)
	var size: Array = City.data().skyway.get("post", [1.6, 1.6])
	for r: Vector2 in near:
		if q.distance_to(r) < 9.0 + float(size[0]):
			return
	# None in a slip (the way across between a deck and the port's road).
	for sl in sky.get("slips", []):
		if q.distance_to(sp.world_to_map(sl.at)) < float(sl.half) + 6.0:
			return
	var up := sp.up_at(mid)
	var tall := (mid - sp.surface_at(q.x, q.y)).dot(up) - Settlements.SLAB + 1.0
	if tall < 4.0:
		return
	var x := (b - a - up * (b - a).dot(up)).normalized()
	(sky.piers as Array).append([Transform3D(Basis(x, up, x.cross(up)), mid - up * (Settlements.SLAB + tall * 0.5)), Vector3(float(size[0]), tall, float(size[1])), "post"])


## An arc ramp into `sky` (the heights file's `arcs`): one way, beside the loop
## and following it, from the deck's height down `drop` to the Low Loop's or up
## the other way. Its level ends are lanes beside a deck with no kerb between;
## the slope has a kerb each side; its `mouth` pieces at the low end have none
## on the far side (a ground ramp joins there). A post under every third piece.
static func _arc(sky: Dictionary, sp: PlanetSphere, lv: Dictionary, r: Dictionary, drop: float, rw: float, k: int, near: Array) -> void:
	var rp: Array = r.pts
	var kerb := float(sky.kerb_h)
	var pts := PackedVector3Array()
	for q in rp:
		var p := level_at(sp, lv, Vector2(float(q[0]), float(q[1])))
		pts.append(p - sp.up_at(p) * (drop * float(q[2])))
	var m := pts.size() - 1
	var deck_right := int(r.way) * int(r.side) > 0      # the deck is on the right of the way it is driven
	var low_first := float(rp[0][2]) > 0.5
	var mouth := int(r.get("mouth", 0))
	var pieces: Array = sky.pieces
	for i in m:
		var level := absf(float(rp[i + 1][2]) - float(rp[i][2])) < 0.0001
		var at_mouth := level and (i < mouth if low_first else i >= m - mouth) and float(rp[i][2]) > 0.5
		lane_piece(pieces, sp, "road_a%d_%03d" % [k, i], pts[i], pts[i + 1], rw, float(sky.thick) if level else Settlements.SLAB, kerb,
			not at_mouth and (not level or deck_right), not at_mouth and (not level or not deck_right), _over(pts, i, rw, false), _turn_drop(i, 0))
		if i % 3 == 1:
			_post(sky, sp, pts[i], pts[i + 1], near)
	# Its top lane ends in a kerb drawn across it over two pieces, shallow enough
	# to slide along onto the deck (HoverModel's kerb slide), not a wall to stop at.
	var e0 := m if low_first else 0                       # the lane's end, and two pieces in from it
	var e2 := m - 2 if low_first else 2
	var up := sp.up_at(pts[e0])
	var along := (pts[e0] - pts[e2])
	along = (along - up * along.dot(up)).normalized()
	var to_deck := along.cross(up) * (1.0 if (deck_right == low_first) else -1.0)
	var p0 := pts[e2] - to_deck * (rw * 0.5 - 0.2)
	var p1 := pts[e0] + to_deck * (rw * 0.5)
	var tx := p1 - p0
	tx = tx - up * tx.dot(up)
	var tl := tx.length()
	tx /= tl
	pieces.append({ "id": "road_a%d_taper_kerb" % k, "kind": "wall", "min": Vector3(-tl * 0.5, 0.0, -0.2), "max": Vector3(tl * 0.5, kerb, 0.2),
		"xf": Transform3D(Basis(tx, up, tx.cross(up)), (p0 + p1) * 0.5) })
	# How long its level ends are: the lane beside the skyway and the one beside the Low Loop.
	var top_m := 0.0
	var low_m := 0.0
	for i in m:
		if absf(float(rp[i + 1][2]) - float(rp[i][2])) < 0.0001:
			if float(rp[i][2]) < 0.5:
				top_m += pts[i].distance_to(pts[i + 1])
			else:
				low_m += pts[i].distance_to(pts[i + 1])
	(sky.arcs as Array).append({ "id": str(r.id), "path": pts, "way": int(r.way), "side": int(r.side), "half": rw * 0.5, "low_first": low_first,
		"top_m": top_m, "low_m": low_m })


## A gate road into `sky` (the heights file's `gates`): two way, from a lane
## beside the deck (its first `lane_pieces` pieces, no kerb between) on its own
## way round rock `m` and over a bridge onto the rock's top, where its last
## point is `PROUD` over the top as a town's own road's bridge is. Its points'
## t is how much of that climb they have made. Kerbs both sides past the lane, a
## shallow kerb across the lane's back end, posts where it is not over the deck.
## Pieces `road_tK_NNN`; into sky.gates: { id, path, rock (the mountain's id) }.
static func _gate(sky: Dictionary, sp: PlanetSphere, lv: Dictionary, r: Dictionary, m: Dictionary, rw: float, k: int, near: Array) -> void:
	var rp: Array = r.pts
	var kerb := float(sky.kerb_h)
	var f := rock_frame(sp, m)
	var last := level_at(sp, lv, Vector2(float(rp[-1][0]), float(rp[-1][1])))
	var l := f.affine_inverse() * last
	# (Up at its end leans a little in the rock's frame: far enough along it to
	# reach the top's own height there.)
	var rise := (float(m.plan.height) + Settlements.PROUD - l.y) / maxf((f.basis.inverse() * sp.up_at(last)).y, 0.5)
	var pts := PackedVector3Array()
	for q in rp:
		var p := level_at(sp, lv, Vector2(float(q[0]), float(q[1])))
		pts.append(p + sp.up_at(p) * (rise * float(q[2])))
	var loop: PackedVector3Array = sky.path
	var lane := int(r.get("lane_pieces", 0))
	# Off a skyway to a borough (`on`): its lane lies beside that deck's own edge
	# (measured here, where a map metre is not quite a real one), or it starts at
	# the deck's end.
	var host := {}
	for b in sky.get("branches", []):
		if str(b.id) == str(r.get("on", "")):
			host = b
	if not host.is_empty():
		var hp: PackedVector3Array = host.path
		if lane > 0:
			for i in lane + 1:
				pts[i] = _beside(sp, hp, int(r.lane[0]) + i, (float(host.half) + rw * 0.5) * float(int(r.get("side", 1))), false)
		else:
			pts[0] = hp[hp.size() - 1]
	# The deck is on the left of the way it is driven up, on either half of the
	# ring; `deck` -1: on the right (a lane on the left of a deck's own points).
	var deck_left := int(r.get("deck", 1)) > 0
	var no_kerb: Array = r.get("open", [])       # its lane's pieces another road joins across
	var pieces: Array = sky.pieces
	for i in pts.size() - 1:
		var far_side := not no_kerb.has(float(i)) and not no_kerb.has(i)
		# (Off a deck's end its first piece laps under that end, lower than it.)
		var from_end := i == 0 and lane == 0 and not host.is_empty()
		var over := _over(pts, i, rw, false)
		if from_end:
			over.x = 0.3
		lane_piece(pieces, sp, "road_t%d_%03d" % [k, i], pts[i], pts[i + 1], rw, float(sky.thick) if i < lane else Settlements.SLAB, kerb,
			(i >= lane) if deck_left else far_side, far_side if deck_left else (i >= lane), over, 0.08 if from_end else _turn_drop(i, 0))
		if i >= lane and i % 3 == 1:
			if not host.is_empty():
				(sky.stands as Array).append([pts[i], pts[i + 1], "road_t%d_" % k, 0.0])
				continue
			var mid := (pts[i] + pts[i + 1]) * 0.5
			var clear := true
			for q in loop:
				var d := q - mid
				var u := sp.up_at(mid)
				if (d - u * d.dot(u)).length() < float(sky.width) * 0.5 + rw * 0.5 + 2.0:
					clear = false
					break
			if clear:
				_post(sky, sp, pts[i], pts[i + 1], near)
	if lane >= 2:
		_taper(pieces, sp, "road_t%d_taper_kerb" % k, pts[2], pts[0], rw, kerb, deck_left)
	(sky.gates as Array).append({ "id": str(r.id), "path": pts, "rock": str(m.id), "half": rw * 0.5, "on": str(r.get("on", "")) })


## A lane's back end closed by a kerb drawn across it over two pieces, from its
## far edge at `p_in` (two points in) to the deck's edge at `p_end`: shallow
## enough to slide along onto the deck (HoverModel's kerb slide), not a wall to
## stop at. `deck_right`: facing from p_in to p_end the deck is on the right.
static func _taper(pieces: Array, sp: PlanetSphere, id: String, p_in: Vector3, p_end: Vector3, rw: float, kerb: float, deck_right: bool) -> void:
	var up := sp.up_at(p_end)
	var along := p_end - p_in
	along = (along - up * along.dot(up)).normalized()
	var to_deck := along.cross(up) * (1.0 if deck_right else -1.0)
	var p0 := p_in - to_deck * (rw * 0.5 - 0.2)
	var p1 := p_end + to_deck * (rw * 0.5)
	var tx := p1 - p0
	tx = tx - up * tx.dot(up)
	var tl := tx.length()
	tx /= tl
	pieces.append({ "id": id, "kind": "wall", "min": Vector3(-tl * 0.5, 0.0, -0.2), "max": Vector3(tl * 0.5, kerb, 0.2),
		"xf": Transform3D(Basis(tx, up, tx.cross(up)), (p0 + p1) * 0.5) })


## Point `j` of a line moved `off` m to the left of the way it runs (right: a
## negative off), level.
static func _beside(sp: PlanetSphere, path: PackedVector3Array, j: int, off: float, closed: bool) -> Vector3:
	var n := path.size()
	var a := path[posmod(j - 1, n) if closed else maxi(j - 1, 0)]
	var b := path[posmod(j + 1, n) if closed else mini(j + 1, n - 1)]
	var p := path[posmod(j, n) if closed else clampi(j, 0, n - 1)]
	var up := sp.up_at(p)
	var t := b - a
	t = (t - up * t.dot(up)).normalized()
	return p + up.cross(t) * off


## A skyway to a borough into `sky` (the heights file's `branches`): an open
## deck at the skyway's own level, `width_m` wide, from the ring's outer edge
## (or `off` further out, past a gate road's lane) along its pts. Pieces
## `road_bK_NNN`; kerbs both sides but where a link's or a gate road's lane runs
## beside it (`open`: piece * 2, + 1 for its right). Its end is kerbed across,
## but for `gate_w` in its middle where a gate road goes on from it. A pier is
## asked for every few pieces (_stands). Into sky.branches: { id, label, names:
## [[id, label, first piece]], path, half }.
static func _branch(sky: Dictionary, sp: PlanetSphere, lv: Dictionary, b: Dictionary, k: int, open: Dictionary, gate_w: float,
		bank_cfg: Dictionary = {}) -> void:
	var w := float(b.get("width_m", 24.0))
	var kerb := float(sky.kerb_h)
	var pts := PackedVector3Array()
	for q in b.pts:
		pts.append(level_at(sp, lv, Vector2(float(q[0]), float(q[1]))))
	var m := pts.size() - 1
	var pieces: Array = sky.pieces
	var ends_on := (b.get("to", {}) as Dictionary).has("deck")
	var bank := banks(pts, sp, open, bank_cfg)
	for i in m:
		var over := _over(pts, i, w, false)
		# Its first piece laps under the edge it leaves (the ring bulges a hand's
		# width past the straight line across its mouth), lower than either
		# neighbour there (RENDER_RULES 7b); so does its last, where it ends on
		# another skyway's edge.
		var lap := i == 0 or (ends_on and i == m - 1)
		if i == 0:
			over.x = 0.3
		elif lap:
			over.y = 0.3
		lane_piece(pieces, sp, "road_b%d_%03d" % [k, i], pts[i], pts[i + 1], w, float(sky.thick), kerb,
			not open.has(i * 2), not open.has(i * 2 + 1), over, 0.08 if lap else _turn_drop(i + 1, 0), bank[i])
		if i % 3 == 1:
			(sky.stands as Array).append([pts[i], pts[i + 1], "road_b%d_" % k, w])
	var up := sp.up_at(pts[m])
	var x := pts[m] - pts[m - 1]
	x = (x - up * x.dot(up)).normalized()
	var xf := Transform3D(Basis(x, up, x.cross(up)), pts[m])
	if ends_on:
		pass
	elif gate_w <= 0.0:
		pieces.append({ "id": "road_b%d_0_kerb_end" % k, "kind": "wall", "min": Vector3(-0.4, 0.0, -w * 0.5 + 0.4), "max": Vector3(0.0, kerb, w * 0.5 - 0.4), "xf": xf })
	else:
		pieces.append({ "id": "road_b%d_0_kerb_end" % k, "kind": "wall", "min": Vector3(-0.4, 0.0, -w * 0.5 + 0.4), "max": Vector3(0.0, kerb, -gate_w * 0.5), "xf": xf })
		pieces.append({ "id": "road_b%d_1_kerb_end" % k, "kind": "wall", "min": Vector3(-0.4, 0.0, gate_w * 0.5), "max": Vector3(0.0, kerb, w * 0.5 - 0.4), "xf": xf })
	var names: Array = b.get("names", [[str(b.id), str(b.get("label", b.id)), 0]])
	(sky.branches as Array).append({ "id": str(b.id), "label": str(b.get("label", b.id)), "names": names, "path": pts, "half": w * 0.5,
		"from": int((b.from as Dictionary).get("piece", -1)), "from_deck": str((b.from as Dictionary).get("deck", "")),
		"to_deck": str((b.get("to", {}) as Dictionary).get("deck", "")), "bank": bank })


## How far each piece of an open skyway's line leans into its bend (radians, +
## its right side down), from the heights file's `skyway.bank`: a bend tighter
## than under_m leans, max_deg at tight_m and under; flat at both ends and
## wherever a kerb is open (`open`: a mouth, a lane, a link). It comes on before
## the bend and goes off after it by step_deg a piece (twice that between two
## bends that turn opposite ways), so no piece stands far proud of the next at
## its kerb.
static func banks(pts: PackedVector3Array, sp: PlanetSphere, open: Dictionary, cfg: Dictionary) -> PackedFloat32Array:
	var m := pts.size() - 1
	var out := PackedFloat32Array()
	out.resize(m)
	var top := deg_to_rad(float(cfg.get("max_deg", 0.0)))
	if top <= 0.0 or m < 12:
		return out
	var under := float(cfg.get("under_m", 150.0))
	var tight := float(cfg.get("tight_m", 60.0))
	var step := deg_to_rad(float(cfg.get("step_deg", 0.5)))
	var flat_ends := int(cfg.get("flat_ends", 4))
	# What each piece would like: by the bend at its two ends.
	var want := PackedFloat32Array()
	want.resize(m)
	var cap := PackedFloat32Array()        # how far it may lean at all: flat at the ends and by an open kerb
	cap.resize(m)
	for i in m:
		cap[i] = top
		if i < flat_ends or i >= m - flat_ends or open.has(i * 2) or open.has(i * 2 + 1):
			cap[i] = 0.0
			continue
		var a := pts[i] - pts[i - 1]
		var c := pts[i + 2] - pts[i + 1]
		var d := pts[i + 1] - pts[i]
		var up := sp.up_at(pts[i])
		var turn := a.angle_to(c)
		if turn < 0.0005:
			continue
		var r := (a.length() + c.length() + d.length() * 2.0) * 0.5 / turn
		var lean := top * clampf((under - r) / maxf(under - tight, 1.0), 0.0, 1.0)
		# (to the right: where the line ahead swings to the right of this piece)
		want[i] = lean * signf(c.dot(d.cross(up)) - a.dot(d.cross(up)))
	for i in range(1, m):
		cap[i] = minf(cap[i], cap[i - 1] + step)
	for i in range(m - 2, -1, -1):
		cap[i] = minf(cap[i], cap[i + 1] + step)
	# Eased: each way round on its own, coming on before the bend and going
	# off after it by a step a piece.
	for sgn: float in [1.0, -1.0]:
		var v := PackedFloat32Array()
		v.resize(m)
		for i in m:
			v[i] = maxf(want[i] * sgn, 0.0)
		for i in range(1, m):
			v[i] = maxf(v[i], v[i - 1] - step)
		for i in range(m - 2, -1, -1):
			v[i] = maxf(v[i], v[i + 1] - step)
		for i in m:
			out[i] += minf(v[i], cap[i]) * sgn
	return out


## A link into `sky` (the heights file's `links`): a one-way lane, `rw` wide,
## for a right turn between the ring's outer half and a skyway to a borough. Its
## pts run the way it is driven, both decks on its left: lane_pieces pieces
## beside one deck (no kerb between), a turn with a kerb each side, and as many
## beside the other. The points beside a deck are measured off that deck's own
## edge here. A shallow kerb across each end; posts are asked for under the
## turn. Pieces `road_kK_NNN`; into sky.links: { id, kind, deck, path, half }.
static func _link(sky: Dictionary, sp: PlanetSphere, lv: Dictionary, l: Dictionary, rw: float, k: int) -> void:
	var host := {}
	for b in sky.branches:
		if str(b.id) == str(l.deck):
			host = b
	if host.is_empty():
		return
	var kerb := float(sky.kerb_h)
	var pts := PackedVector3Array()
	for q in l.pts:
		pts.append(level_at(sp, lv, Vector2(float(q[0]), float(q[1]))))
	var m := pts.size() - 1
	var ln := int(l.lane_pieces)
	var loop: PackedVector3Array = sky.path
	var hp: PackedVector3Array = host.path
	var ring_off := float(sky.width) * 0.5 + rw * 0.5
	var deck_off := float(host.half) + rw * 0.5
	var exit := str(l.kind) == "exit"
	for i in ln + 1:
		# (An exit leaves the ring's points backwards and joins the deck's right
		# side forwards; an entry leaves the deck's left side backwards and joins
		# the ring's points backwards.)
		var on_ring := _beside(sp, loop, int(l.ring_from) - i, ring_off, true)
		if exit:
			pts[i] = on_ring
			pts[m - ln + i] = _beside(sp, hp, int(l.deck_from) + i, -deck_off, false)
		else:
			pts[m - ln + i] = on_ring
			pts[i] = _beside(sp, hp, int(l.deck_from) - i, deck_off, false)
	var pieces: Array = sky.pieces
	for i in m:
		var beside := i < ln or i >= m - ln
		lane_piece(pieces, sp, "road_k%d_%03d" % [k, i], pts[i], pts[i + 1], rw, float(sky.thick) if beside else Settlements.SLAB, kerb,
			not beside, true, _over(pts, i, rw, false), _turn_drop(i, 0))
		if not beside and i % 3 == 1:
			(sky.stands as Array).append([pts[i], pts[i + 1], "road_k%d_" % k, 0.0])
	_taper(pieces, sp, "road_k%d_0_taper_kerb" % k, pts[2], pts[0], rw, kerb, true)
	_taper(pieces, sp, "road_k%d_1_taper_kerb" % k, pts[m - 2], pts[m], rw, kerb, false)
	(sky.links as Array).append({ "id": str(l.id), "kind": str(l.kind), "deck": str(l.deck), "path": pts, "half": rw * 0.5 })


## The piers and posts asked for under the skyways to the boroughs, their links
## and their gate roads (sky.stands: [a, b, the asker's pieces' id, its deck's
## width or 0 for a post]), into sky.piers. None on a valley road, in a free
## peak, or through any other road that passes under: a deck over a road stands
## on a leg at each edge instead of a pier in its middle.
static func _stands(sky: Dictionary, sp: PlanetSphere, mountains: Array, near: Array, every: float, size: Array) -> void:
	var stands: Array = sky.get("stands", [])
	if stands.is_empty():
		return
	var floors: Array = []             # [middle, reach, id]
	for p in sky.pieces:
		if str(p.kind) != "floor":
			continue
		var mn: Vector3 = p.min
		var mx: Vector3 = p.max
		floors.append([(p.xf as Transform3D) * ((mn + mx) * 0.5), Vector2(mx.x - mn.x, mx.z - mn.z).length() * 0.5, str(p.id)])
	var peaks: Array = []
	for m in mountains:
		if not ((m.plan as Dictionary).has("tiers") or str(m.id).begins_with("centre_") or str(m.id).begins_with("butte_")):
			peaks.append([m.map, float(m.plan.radius)])
	var post: Array = City.data().skyway.get("post", [1.6, 1.6])
	var free := func(at: Vector3, half: float, own: String) -> bool:
		var q := sp.world_to_map(at)
		for r: Vector2 in near:
			if q.distance_to(r) < 9.0 + half:
				return false
		for pk in peaks:
			if q.distance_to(pk[0]) < float(pk[1]) + half + 1.0:
				return false
		var up := sp.up_at(at)
		for f in floors:
			var d: Vector3 = (f[0] as Vector3) - at
			if absf(d.x) > 60.0 or absf(d.z) > 60.0 or absf(d.y) > 110.0 or (f[2] as String).begins_with(own):
				continue
			var h := d.dot(up)
			if h < -1.5 and (d - up * h).length() < float(f[1]) + half + 1.0:
				return false
		return true
	var last := {}                     # the asker's last pier: [its piece's start]
	for s in stands:
		var a: Vector3 = s[0]
		var b: Vector3 = s[1]
		var own := str(s[2])
		var w := float(s[3])
		var mid := (a + b) * 0.5
		var up := sp.up_at(mid)
		var x := (b - a - up * (b - a).dot(up)).normalized()
		var spots: Array = []
		var sz := Vector2(float(size[0]), float(size[1])) if w > 0.0 else Vector2(float(post[0]), float(post[1]))
		if w > 0.0:
			if last.has(own) and (last[own] as Vector3).distance_to(mid) < every - 2.0:
				continue
			if free.call(mid, maxf(sz.x, sz.y) * 0.5, own):
				spots.append(mid)
			else:
				var side := x.cross(up) * (w * 0.5 - 1.4)
				if free.call(mid + side, 1.0, own) and free.call(mid - side, 1.0, own):
					spots = [mid + side, mid - side]
					sz = Vector2(float(post[0]), float(post[1]))
		elif free.call(mid, sz.x * 0.5, own):
			spots.append(mid)
		if spots.is_empty():
			continue
		last[own] = mid
		var thick := float(sky.thick) if w > 0.0 else Settlements.SLAB
		for at: Vector3 in spots:
			var q := sp.world_to_map(at)
			var tall := (at - sp.surface_at(q.x, q.y)).dot(up) - thick + 1.0
			if tall < 4.0:
				continue
			(sky.piers as Array).append([Transform3D(Basis(x, up, x.cross(up)), at - up * (thick + tall * 0.5)), Vector3(sz.x, tall, sz.y),
				"pier" if spots.size() == 1 and w > 0.0 else "post"])


## A ground ramp into `sky` (the heights file's `grounds`): two way, from the
## outer low lane's edge down to a valley road. It lies on the ground from the
## first point within ramp_foot_m of it and has no kerbs where it is low, so the
## road and the ramp are one surface at its foot. Into sky.ramps as a merge
## ramp is ({ id, path, core, foot }, kind "ground"): the checkpoint stands at
## its foot as at a spiral's.
static func _ground_ramp(sky: Dictionary, sp: PlanetSphere, lv: Dictionary, r: Dictionary, drop: float, rw: float, k: int, near: Array) -> void:
	var rp: Array = r.pts
	var lk: Dictionary = City.data().skyway
	var kerb := float(sky.kerb_h)
	var tops := PackedVector3Array()
	for q in rp:
		var p := level_at(sp, lv, Vector2(float(q[0]), float(q[1])))
		tops.append(p - sp.up_at(p) * drop)
	# It falls to the ground under the first point that is all the way down, and
	# lies on the ground from there (its run out along the road).
	var land := tops.size() - 1
	for i in rp.size():
		if float(rp[i][2]) >= 0.999:
			land = i
			break
	var end := tops[land]
	var em := sp.world_to_map(end)
	var fall := (end - sp.surface_at(em.x, em.y)).dot(sp.up_at(end)) - 0.05
	var pts := PackedVector3Array()
	var over := PackedFloat32Array()
	var foot := -1
	for i in rp.size():
		var u := sp.up_at(tops[i])
		var p := tops[i] - u * (fall * float(rp[i][2]))
		var g := sp.surface_at(float(rp[i][0]), float(rp[i][1]))
		var h := (p - g).dot(u)
		if foot < 0 and (i >= land or (float(rp[i][2]) > 0.5 and h < float(lk.get("ramp_foot_m", 0.8)))):
			foot = i
		if foot >= 0 or h < 0.05:
			p = g + u * 0.05
			h = 0.05
		pts.append(p)
		over.append(h)
	var kerb_off := float(lk.get("ramp_kerb_off_m", 1.5))
	var pieces: Array = sky.pieces
	# Its apron: a strip of deck outside the outer low lanes, no kerb between, a
	# kerb on its far side but where the ramp starts, and a wall across each end.
	var ap: Array = r.get("apron", [])
	var aw := float(r.get("apron_width_m", 0.0))
	var apts := PackedVector3Array()
	for q in ap:
		var p := level_at(sp, lv, Vector2(float(q[0]), float(q[1])))
		apts.append(p - sp.up_at(p) * drop)
	for i in apts.size() - 1:
		lane_piece(pieces, sp, "road_p%d_%03d" % [k, i], apts[i], apts[i + 1], aw, float(sky.thick), kerb,
			false, i != int(r.get("apron_open", -1)), _over(apts, i, aw, false), _turn_drop(i, 0))
		for f: float in [0.3, 0.7]:
			var a := apts[i].lerp(apts[i + 1], f - 0.1)
			var b := apts[i].lerp(apts[i + 1], f + 0.1)
			var side := (b - a).normalized().cross(sp.up_at(a)) * (aw * 0.25)
			_post(sky, sp, a + side, b + side, near)
	for e: int in ([0, apts.size() - 1] if apts.size() >= 2 else []):
		var o := apts[1 if e == 0 else e - 1]
		var up := sp.up_at(apts[e])
		var x := apts[e] - o
		x = (x - up * x.dot(up)).normalized()
		pieces.append({ "id": "road_p%d_%d_kerb_end" % [k, e], "kind": "wall", "min": Vector3(-0.2, 0.0, -aw * 0.5), "max": Vector3(0.2, kerb, aw * 0.5),
			"xf": Transform3D(Basis(x, up, x.cross(up)), apts[e]) })
	for i in pts.size() - 1:
		var kerbed := minf(over[i], over[i + 1]) >= kerb_off
		var level := absf((pts[i + 1] - pts[i]).dot(sp.up_at(pts[i]))) < 0.02
		lane_piece(pieces, sp, "road_g%d_%03d" % [k, i], pts[i], pts[i + 1], rw, float(sky.thick) if level and i == 0 else Settlements.SLAB, kerb,
			kerbed, kerbed, _over(pts, i, rw, false), _turn_drop(i, 0))
		if i % 3 == 1:
			_post(sky, sp, pts[i], pts[i + 1], near)
	var m0 := sp.world_to_map(pts[0])
	(sky.ramps as Array).append({ "id": str(r.id), "path": pts, "core": sp.surface_at(m0.x, m0.y), "foot": foot if foot >= 0 else pts.size() - 1, "kind": "ground", "half": rw * 0.5 })


## A merge ramp into `sky`: its lane beside the deck, its spiral down and its
## run out as pieces, the spiral's core and the arms under its lane as piers.
static func _ramp(sky: Dictionary, sp: PlanetSphere, lv: Dictionary, r: Dictionary, low: Array) -> void:
	var rp: Array = r.pts
	var rw := float(sky.ramp_width)
	var kerb := float(sky.kerb_h)
	# The spiral stands straight (one up for the whole ramp: the up at its top),
	# so its core is a straight column: `cg` is where that axis meets the ground.
	var cm := Vector2(float(r.helix.x), float(r.helix.z))
	var top := level_at(sp, lv, cm)
	var cu := sp.up_at(top)
	var cg := sp.surface_at(cm.x, cm.y)
	for _k in 3:
		var q := sp.world_to_map(top - cu * (top - cg).dot(cu))
		cg = sp.surface_at(q.x, q.y)
	cg = top - cu * (top - cg).dot(cu)
	# How far it comes down: to the ground where its run out ends.
	var end := level_at(sp, lv, Vector2(float(rp[-1][0]), float(rp[-1][1])))
	var drop := (end - cg).dot(cu)
	for _k in 3:
		var q := sp.world_to_map(end - cu * drop)
		drop = (end - sp.surface_at(q.x, q.y)).dot(cu) - 0.05
	# From the first point within `ramp_foot_m` of the ground it lies on the ground
	# (its foot): the run out is an apron along the valley road.
	var lk: Dictionary = City.data().skyway
	var pts := PackedVector3Array()
	var over := PackedFloat32Array()   # how far each point is over the ground
	var foot := -1
	for q in rp:
		var p := level_at(sp, lv, Vector2(float(q[0]), float(q[1]))) - cu * (drop * float(q[2]))
		var m := sp.world_to_map(p)
		var h := (p - sp.surface_at(m.x, m.y)).dot(cu)
		if float(q[2]) > 0.5:
			if foot < 0 and h < float(lk.get("ramp_foot_m", 0.8)):
				foot = pts.size()
			if foot >= 0:
				for _k in 3:               # the ground is not square to the spiral's up
					p += cu * (0.05 - h)
					m = sp.world_to_map(p)
					h = (p - sp.surface_at(m.x, m.y)).dot(sp.up_at(p))
		pts.append(p)
		over.append(h)
	var kerb_off := float(lk.get("ramp_kerb_off_m", 1.5))
	var pieces: Array = sky.pieces
	var tag := str(r.id).substr(0, 1)
	for i in pts.size() - 1:
		var beside := float(rp[i + 1][2]) <= 0.0
		var mid := (pts[i] + pts[i + 1]) * 0.5
		# Beside the deck its only kerb is on the spiral's side.
		var core_right := (top - mid).dot((pts[i + 1] - pts[i]).cross(sp.up_at(mid))) > 0.0
		# ...and none at all where it is nearly down: a valley road runs by its foot.
		var kerbed := minf(over[i], over[i + 1]) >= kerb_off
		lane_piece(pieces, sp, "road_%s%03d" % [tag, i], pts[i], pts[i + 1], rw, float(sky.thick) if beside else Settlements.SLAB, kerb,
			kerbed and (not beside or not core_right), kerbed and (not beside or core_right), _over(pts, i, rw, false), _turn_drop(i, 0))
		if float(rp[i][2]) > 0.0:
			low.append([mid, rw * 0.5])
	# The lane starts with a kerb across it.
	var first: Dictionary = pieces[pieces.size() - 1]
	for p in pieces:
		if str(p.id) == "road_%s000" % tag:
			first = p
	var at0 := (first.xf as Transform3D).affine_inverse() * pts[0]
	# (Between the lane's edges, short of its side kerb: not through it.)
	var z_lo := -rw * 0.5
	var z_hi := rw * 0.5
	for p in pieces:
		if str(p.id).begins_with("road_%s000_kerb_" % tag):
			if float(p.max.z) > 0.0:
				z_hi = float(p.min.z)
			else:
				z_lo = float(p.max.z)
	pieces.append({ "id": "road_%s_kerb_end" % tag, "kind": "wall", "min": Vector3(-0.2, 0.0, z_lo), "max": Vector3(0.2, kerb, z_hi),
		"xf": (first.xf as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(at0.x, 0.0, 0.0)) })
	# The core: from under the ground to the lane's kerb where the spiral starts.
	var core: Array = City.data().skyway.get("core", [7.0, 7.0])
	var ch := (top - cg).dot(cu) + kerb + 1.0
	(sky.piers as Array).append([Transform3D(PlanetSphere.tilt_to(cu), cg + cu * (ch * 0.5 - 1.0)), Vector3(float(core[0]), ch, float(core[1])), "core",
		float(r.helix.r) + rw * 0.5])
	var arm: Array = City.data().skyway.get("arm", [1.2, 1.6])
	var every := maxi(1, int(City.data().skyway.get("arm_every", 5)))
	for i in range(0, pts.size(), every):
		if float(rp[i][2]) <= 0.0:
			continue
		var rel := pts[i] - cg
		var h := rel.dot(cu)
		var flat := rel - cu * h
		if absf(flat.length() - float(r.helix.r)) > 1.5 or h < 4.0:
			continue                   # the run out, and the last of the spiral: on the ground
		var x := flat.normalized()
		var len := float(r.helix.r) + rw * 0.5
		(sky.piers as Array).append([Transform3D(Basis(x, cu, x.cross(cu)), cg + cu * (h - Settlements.SLAB - float(arm[0]) * 0.5) + x * (len * 0.5)),
			Vector3(len, float(arm[0]), float(arm[1])), "arm"])
	(sky.ramps as Array).append({ "id": str(r.id), "path": pts, "core": cg, "foot": foot if foot >= 0 else pts.size() - 1 })


## Where a road down (a way_of in `ways`) is at a deck's height beside it, the
## two are joined (the heights file's `slips`: { centre, deck: "skyway" or "low",
## len_m }): that road's outer kerb is left out for len_m (its pieces get
## `open`), sloped boxes fill the gap to the deck's edge (into sky.pieces:
## road_x the skyway's, road_y the Low Loop's), and the deck's kerb is left out
## there too (skyway_of, from what this returns: [{ at, half, way, from, count,
## deck }], none for a road that never comes near).
static func _slips(sky: Dictionary, sp: PlanetSphere, ways: Array) -> Array:
	var sc: Dictionary = sky.cfg
	var list: Array = sc.get("slips", [sc.slip] if sc.has("slip") else [])
	var out: Array = []
	for cfg in list:
		var low := str(cfg.get("deck", "skyway")) == "low"
		var loop: PackedVector3Array = sky.path
		if low:
			var drop := float((sc.get("low", {}) as Dictionary).get("drop_m", 0.0))
			if drop <= 0.0:
				continue
			loop = PackedVector3Array()
			for p: Vector3 in sky.path:
				loop.append(p - sp.up_at(p) * drop)
		var s := _slip(sky, sp, ways, cfg, loop, "y" if low else "x")
		if not s.is_empty():
			s["deck"] = "low" if low else "skyway"
			out.append(s)
	return out


static func _slip(sky: Dictionary, sp: PlanetSphere, ways: Array, cfg: Dictionary, loop: PackedVector3Array, tag: String) -> Dictionary:
	for way in ways:
		if not way.has("ramp") or str(way.id) != str(cfg.get("centre", "")):
			continue
		var rock: Transform3D = way.rock
		var inv := rock.affine_inverse()
		var segs: Array = way.ramp.segments
		var rw := float(way.ramp.width)
		# The piece nearest the deck's height where the deck is beside it.
		var best := -1
		var best_dy := INF
		var beside: Array = []
		for i in segs.size():
			var o: Vector3 = (segs[i].xf as Transform3D).origin
			var mid := rock * Vector3(o.x, (float(segs[i].y0) + float(segs[i].y1)) * 0.5, o.z)
			var j := 0
			for k in loop.size():
				if loop[k].distance_squared_to(mid) < loop[j].distance_squared_to(mid):
					j = k
			beside.append(j)
			var l := inv * loop[j]
			if Vector2(l.x - o.x, l.z - o.z).length() > rw + float(sky.width):
				continue
			var dy := absf(l.y - (float(segs[i].y0) + float(segs[i].y1)) * 0.5)
			if dy < best_dy:
				best_dy = dy
				best = i
		if best < 0 or best_dy > 2.0:
			continue
		# (On a level landing every piece is as near: the middle one.)
		var level: Array = []
		for i in segs.size():
			var l := inv * loop[beside[i]]
			var o: Vector3 = (segs[i].xf as Transform3D).origin
			if Vector2(l.x - o.x, l.z - o.z).length() <= rw + float(sky.width) \
					and absf(l.y - (float(segs[i].y0) + float(segs[i].y1)) * 0.5) < best_dy + 0.3:
				level.append(i)
		best = level[level.size() / 2]
		var count := maxi(1, roundi(float(cfg.get("len_m", 18.0)) / maxf(1.0, float(segs[best].len) - 0.6)))
		var from := clampi(best - (count - 1) / 2, 0, segs.size() - count)
		if level.size() >= count:
			from = clampi(int(level[(level.size() - count) / 2]), 0, segs.size() - count)
		var at := Vector3.ZERO
		for i in range(from, from + count):
			var sg: Dictionary = segs[i]
			sg["open"] = true
			var xf: Transform3D = sg.xf
			var run := float(sg.len) - 0.6
			var deck := inv * loop[beside[i]]
			for c in 2:
				var f := (float(c) + 0.5) / 2.0
				var edge := xf * Vector3((f - 0.5) * run, 0.0, -rw * 0.5 + 0.2)   # the road's outer edge here
				var h_road := lerpf(float(sg.y0), float(sg.y1), f)
				var out_dir := Vector3(edge.x, 0.0, edge.z).normalized()
				var r_a := Vector2(edge.x, edge.z).length()
				var r_b := Vector2(deck.x, deck.z).length() - float(sky.width) * 0.5 + 0.2
				# Where the deck runs at a slant to the road, its edge straight out
				# from here: where this line out crosses the deck's middle, less
				# half the deck along the line.
				var n_l := loop.size()
				for dk in range(-8, 8):
					var q0 := inv * loop[posmod(beside[i] + dk, n_l)]
					var q1 := inv * loop[posmod(beside[i] + dk + 1, n_l)]
					var side := Vector2(out_dir.x, out_dir.z)
					var c0 := side.cross(Vector2(q0.x, q0.z))
					var c1 := side.cross(Vector2(q1.x, q1.z))
					if (c0 <= 0.0) == (c1 <= 0.0) or Vector2(q0.x, q0.z).dot(side) < 0.0:
						continue
					var hit := q0.lerp(q1, c0 / (c0 - c1))
					var run_dir := Vector2(q1.x - q0.x, q1.z - q0.z).normalized()
					r_b = Vector2(hit.x, hit.z).length() - float(sky.width) * 0.5 / maxf(absf(run_dir.cross(side)), 0.5) + 0.2
					deck = hit
					break
				var up_hill := deck.y >= h_road
				var x := out_dir if up_hill else -out_dir
				var hl := (r_b - r_a) * 0.5 + 0.3
				var lo := minf(h_road, deck.y)
				(sky.pieces as Array).append({ "id": "road_%s%02d%d" % [tag, i, c], "kind": "floor", "rise": "+x",
					"min": Vector3(-hl, lo, -run * 0.25 - 0.15), "max": Vector3(hl, maxf(maxf(h_road, deck.y), lo + 0.02), run * 0.25 + 0.15),
					"xf": rock * Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), out_dir * ((r_a + r_b) * 0.5)) })
			at += rock * Vector3(xf.origin.x, (float(sg.y0) + float(sg.y1)) * 0.5, xf.origin.z) / float(count)
		# No lamp post in the gap.
		var a_lo := float(segs[from].a0)
		var a_hi := float(segs[from + count - 1].a1)
		way.ramp.lamps = (way.ramp.lamps as Array).filter(func(q: Vector3) -> bool:
			var a := atan2(q.z, q.x)
			return a < a_lo - 0.005 or a > a_hi + 0.005 or absf(Vector2(q.x, q.z).length() - float(way.ramp.radius)) > rw)
		return { "at": at, "half": float(count) * (float(segs[best].len) - 0.6) * 0.5, "way": str(way.id), "from": from, "count": count }
	return {}


## The deck's piers, into sky.piers: one about every `every` m under the deck's
## middle, down to a metre under the ground or onto a centre's rock; moved a
## piece, or left out, where a peak, a valley road or a ramp is under it.
static func _sky_piers(sky: Dictionary, sp: PlanetSphere, mountains: Array, roads: Array, low: Array, every: float, size: Array) -> void:
	var loop: PackedVector3Array = sky.path
	var n := loop.size()
	var thick := float(sky.thick)
	var half := maxf(float(size[0]), float(size[1])) * 0.5
	var near: Array = []
	var reach := 0.0
	for p in loop:
		reach = maxf(reach, sp.world_to_map(p).length())
	for road in roads:
		for q: Vector2 in road.pts:
			if q.length() < reach + 30.0:
				near.append(q)
	var rocks: Array = []              # the rocks a pier may stand on: [frame, its inverse, plan, map, radius]
	var peaks: Array = []              # the rest: [map, radius]
	for m in mountains:
		if (m.map as Vector2).length() > reach + float(m.plan.radius) + 30.0:
			continue
		if (m.plan as Dictionary).has("tiers") or str(m.id).begins_with("centre_") or str(m.id).begins_with("butte_"):
			var f := rock_frame(sp, m)
			rocks.append([f, f.affine_inverse(), m.plan, m.map, float(m.plan.radius)])
		else:
			peaks.append([m.map, float(m.plan.radius)])
	var step := maxi(1, roundi(every / maxf(1.0, (loop[1] - loop[0]).length())))
	var i := step / 2
	while i < n:
		for j: int in [i, i + 1, i - 1]:
			var a := loop[posmod(j, n)]
			var b := loop[posmod(j + 1, n)]
			var mid := (a + b) * 0.5
			var q := sp.world_to_map(mid)
			var clear := true
			for pk in peaks:
				if q.distance_to(pk[0]) < float(pk[1]) + half + 1.0:
					clear = false
					break
			if clear:
				for r: Vector2 in near:
					if q.distance_to(r) < 9.0 + half:
						clear = false
						break
			if clear:
				for l in low:
					if (l[0] as Vector3).distance_to(mid) > 90.0:
						continue
					var rel: Vector3 = (l[0] as Vector3) - mid
					var up0 := sp.up_at(mid)
					if (rel - up0 * rel.dot(up0)).length() < float(l[1]) + half + 1.5:
						clear = false
						break
			if not clear:
				continue
			var up := sp.up_at(mid)
			var g := sp.surface_at(q.x, q.y)
			for rk in rocks:
				if q.distance_to(rk[3]) > float(rk[4]) + 2.0:
					continue
				var l: Vector3 = (rk[1] as Transform3D) * mid
				var h := City.rock_height(rk[2], Vector2(l.x, l.z))
				if h > 0.5:
					var on: Vector3 = (rk[0] as Transform3D) * Vector3(l.x, h, l.z)
					if (on - g).dot(up) > 0.0:
						g = on
			var tall := (mid - g).dot(up) - thick + 1.0
			if tall > 4.0:
				var x := (b - a - up * (b - a).dot(up)).normalized()
				(sky.piers as Array).append([Transform3D(Basis(x, up, x.cross(up)), g + up * (tall * 0.5 - 1.0)),
					Vector3(float(size[0]), tall, float(size[1])), "pier"])
			break
		i += step


## What the skyway keeps clear in centre `e`'s frame (City.in_keep's circles):
## under the deck and the ramps nothing as tall as they are, at a pier and in a
## spiral nothing at all.
static func sky_keep(w: Dictionary, e: Dictionary) -> Array:
	var to: Transform3D = (e.rock as Transform3D).affine_inverse()
	var reach := float(e.plan.radius) + float(City.data().shanty.out_m) + 30.0
	var out: Array = []
	var k := 0
	for p in w.pieces:
		if str(p.kind) != "floor":
			continue
		k += 1
		if k % 2 == 0:
			continue                   # every other piece, a circle wide enough for both
		var mn: Vector3 = p.min
		var mx: Vector3 = p.max
		var l := to * ((p.xf as Transform3D) * ((mn + mx) * 0.5))
		if Vector2(l.x, l.z).length() < reach:
			out.append([Vector2(l.x, l.z), Vector2((mx.z - mn.z) * 0.5 + 3.0, mx.x - mn.x).length(), l.y - 3.5])
	for b in w.piers:
		if str(b[2]) == "arm":
			continue
		var l := to * (b[0] as Transform3D).origin
		if Vector2(l.x, l.z).length() < reach + 40.0:
			out.append([Vector2(l.x, l.z), (float(b[3]) + 2.0) if b.size() > 3 else maxf((b[1] as Vector3).x, (b[1] as Vector3).z) * 0.5 + 1.5])
	return out


# ------------------------------------------------------------------ building

func _mats() -> LookMaterials:
	var d = demo.get("decor") if demo != null else null
	if d != null and d.get("mats") != null:
		return d.mats
	return demo._flat_mats() if demo != null and demo.has_method("_flat_mats") else LookMaterials.new()


func _look():
	return demo.get("look") if demo != null else null


## A centre's far version planned, every wedge of it, and its boxes in the
## ship's ground. Each wedge's mesh is a step of its own after it.
func _far(e: Dictionary) -> void:
	var n := int(City.data().far.sectors)
	var mats := _mats()
	var kits: Array = []
	for j in n:
		kits.append(Kit.new(mats, _look()))
	var rock: Transform3D = e.rock
	var st: Dictionary = City.dress_centre(kits, mats, e.plan, rock, e.look, float(e.get("noir_below", 0.0)), e.seed, true, -1,
		GATE_KEEP_M if e.gate else 0.0, e.get("bins", []), null, -INF, ground_of(e), e.get("ways_up", e.get("lifts", [])), [], e.get("towers", []))
	var all: Array = st.boxes
	for s in e.get("stairs", []):
		City.stair(kits[int(s.sector)], mats, rock, s, true)
		all.append_array(City.stair_boxes(s))
	# Each lift's tube in the ship's ground and, far off, a plain glass shaft
	# with its cap (its panes, doors and car come with the wedge's full version).
	var lm := City.lift_mats(mats)
	for l in e.get("lifts", []):
		var rt := float(City.data().lift.car_radius) + 0.35
		var t := float(l.top) + float(City.data().lift.tube_height_extra_m)
		var b := float(l.bottom)
		var kf = kits[int(l.sector)]
		kf.put(kf.cyl(rt, rt, t - b, 12), lm.glass, rock * (l.xf as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(0, (t + b) * 0.5, 0)))
		kf.put(kf.cyl(rt + 0.3, rt + 0.3, 0.4, 12), lm.frame, rock * (l.xf as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(0, t + 0.2, 0)))
		all.append([(l.xf as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(0, (t + b) * 0.5, 0)), Vector3(rt * 2.0, t - b, rt * 2.0)])
		all.append_array(City.lift_deck(null, mats, rock, l))
	City.use_frame(rock)
	for t in e.towers:
		for b in City.tower(kits[int(t.sector)], mats, rock * (t.xf as Transform3D), float(t.h), float(t.w), str(t.look), int(t.i), true):
			all.append([(t.xf as Transform3D) * (b[0] as Transform3D), b[1]])
	# Issue #1260: its stair paths up through the shanty, laid once here from
	# what stands at its foot; each wedge's shanty and rail read them.
	e["paths"] = Paths.lay(e.plan, int(e.seed), bool(e.gate), e.get("bins", []), ground_of(e), all, e.get("lifts", []), st.spans)
	var sh: Dictionary = City.shanty(kits, mats, e.plan, rock, e.look, e.seed, true, -1, e.gate, e.get("bins", []), ground_of(e), e.paths)
	e["unseated"] = int(sh.get("unseated", 0))
	all.append_array(sh.boxes)
	e["shacks"] = int(sh.shacks)
	shacks += int(sh.shacks)
	if e.has("quarter"):
		var qr: Dictionary = City.quarter(kits, mats, rock, e.quarter, e.seed, true, -1, e.get("bins", []))
		all.append_array(qr.boxes)
		e["homes"] = int(qr.homes)
		homes += int(qr.homes)
		# Its streets, planned once here at load (the plan takes a fifth of a
		# second): the paint on them (_quarter) and the life on them (QuarterLife)
		# both read this one.
		e["streets"] = Streets.plan(e.quarter, int(e.seed), (e.quarter as Dictionary).get("life", {}), e.get("bins", e.get("keep", [])))
		e["home_boxes"] = qr.boxes
		e["yards"] = qr.yards
		e["shops"] = qr.get("shops", [])        # issue #1252: the rooms its blocks gave to a plan (QuarterLife puts their keepers in)
		_queue.push_front(_terrace.bind(e))
	# Issue #1157: where its street scenes stand (before its quarter's life: they
	# move its walkers), from its shelves' block fronts and its shanty's lots too.
	e["fronts"] = st.fronts
	e["lots"] = sh.get("lots", [])
	_queue.push_front(_scenes_plan.bind(e))
	if ground != null:
		var i := 0
		for b in all:
			var hh: Vector3 = (b[1] as Vector3) * 0.5
			ground.add_box("heights/%s/%d" % [e.id, i], "building", -hh, hh, "", false, rock * (b[0] as Transform3D))
			i += 1
		if e.has("way"):
			boxes += _way_ground(e.way)
		ground.invalidate_index()
		boxes += all.size()
	e["blocks"] = int(st.blocks)
	if e.has("way"):
		_queue.push_front(_way_look.bind(e.way))
	for j in n:
		(e.wedges as Array).append({ "far": null, "near": null, "shanty": null, "box": AABB(), "at": Vector3.ZERO, "queued": false })
		_queue.push_front(_far_mesh.bind(e, n - 1 - j, kits[n - 1 - j]))


## Issue #1157: where a centre's street scenes stand (StreetScenes), planned
## once at load, a step of its own: on its quarter's streets (before its life is
## made: a scene on a street's edge moves the walkers' lines round it), before
## its shelves' blocks and in its shanty's empty lots. StreetSceneLife builds
## them by distance.
func _scenes_plan(e: Dictionary) -> void:
	var life: Dictionary = e.get("life_cfg", {})
	var recs: Array = []
	if e.has("quarter") and e.has("streets"):
		recs.append_array(Scenes.plan(e.quarter, e.streets, (e.quarter as Dictionary).get("life", life), e.get("home_boxes", []), e.get("yards", []),
			int(e.seed), e.get("bins", e.get("keep", []))))
	recs.append_array(Scenes.plan_shelves(e.get("fronts", []), life, int(e.seed), e.get("towers", [])))
	recs.append_array(Scenes.plan_lots(e.get("lots", []), life, int(e.seed)))
	for s in recs:
		s["id"] = "%s/%s" % [e.id, s.id]
	e["scenes"] = recs
	for key in ["home_boxes", "yards", "fronts", "lots"]:
		e.erase(key)
	if demo == null or recs.is_empty():
		return
	if scene_life == null:
		scene_life = SceneLife.new()
		scene_life.setup(demo, self)
		add_child(scene_life)
	scene_life.add(recs, e.rock)


## The paving a centre's quarter stands on: one mesh, and where it is the
## floor (past the level ground's end) boxes in the ship's ground and solid.
func _terrace(e: Dictionary) -> void:
	var rock: Transform3D = e.rock
	var root := Node3D.new()
	root.name = "%sTerrace" % str(e.id).to_pascal_case()
	add_child(root)
	var mi := MeshInstance3D.new()
	mi.mesh = City.terrace_mesh(e.quarter)
	mi.material_override = City.floor_mat(_mats(), "terrace")
	mi.transform = rock
	root.add_child(mi)
	# What walks on it stands on the mesh itself (one shape: the rim is ragged,
	# and boxes would leave holes or lips along it); the ship's ground has it as
	# a few boxes.
	var body := Kit._props_body()
	var cs := CollisionShape3D.new()
	cs.shape = mi.mesh.create_trimesh_shape()
	cs.transform = rock
	body.add_child(cs)
	root.add_child(body)
	shapes += 1
	var i := 0
	for b in City.terrace_boxes(e.quarter):
		var hh: Vector3 = (b[1] as Vector3) * 0.5
		if ground != null:
			ground.add_box("heights/%s/terrace_%d" % [e.id, i], "floor", -hh, hh, "", false, rock * (b[0] as Transform3D))
		i += 1
	if ground != null:
		ground.invalidate_index()
	boxes += i
	e["terrace"] = root
	# Who is on its streets (walkers, parked speeders, markets, speeder stalls):
	# its own node, which builds what is near and lets go of what is far.
	if demo != null and not (e.quarter.get("life", {}) as Dictionary).is_empty():
		var life = Life.new()
		life.setup(demo, ground, self, e)
		add_child(life)
		e["life"] = life
		# Issue #1103: and now and then one of them walks up to you (one for the planet).
		if street == null and not (Street.cfg().get("events", []) as Array).is_empty():
			street = Street.new()
			street.setup(demo, self)
			add_child(street)
		# Issue #1171: a market run's keepers and the guards who stop you (one for the planet).
		if market_run == null:
			market_run = MarketRunStreet.new()
			market_run.setup(demo, self)
			add_child(market_run)


## One wedge's far version as meshes, a material each.
func _far_mesh(e: Dictionary, j: int, kit) -> void:
	var root := Node3D.new()
	root.name = "%sFar%d" % [str(e.id).to_pascal_case(), j]
	add_child(root)
	kit.flush_merged(root, e.rock)
	# Shown at every distance until the wedge's full version is built, so the
	# city never blinks out while a wedge waits its turn.
	var w: Dictionary = (e.wedges as Array)[j]
	w.box = City.wedge_box(root)
	w.at = (w.box as AABB).get_center()
	w.far = root


## The road down in the ship's ground: its pieces (a speeder rides them), its
## kerbs, its bridge and its piers. How many boxes.
func _way_ground(w: Dictionary) -> int:
	var rock: Transform3D = w.rock
	var n := 0
	for p in Settlements.way_up(w):
		var span := Settlements.ground_span(p)
		ground.add_box("heights/%s/%s" % [w.id, p.id], str(p.kind), span[0], span[1], str(p.get("rise", "")), false, rock * (p.xf as Transform3D))
		n += 1
	for b in w.piers:
		var hh: Vector3 = (b[1] as Vector3) * 0.5
		ground.add_box("heights/%s/pier_%d" % [w.id, n], "building", -hh, hh, "", false, rock * (b[0] as Transform3D))
		n += 1
	return n


## The road down as meshes, a material each (deck, trim, lamp posts, lamp
## heads: glows, never lights), in the rock's frame; its colliders are the next
## steps, a body of Kit.SHAPES_PER_BODY each.
func _way_look(w: Dictionary) -> void:
	var mats := _mats()
	var kit = Kit.new(mats, _look())
	kit.solid = false
	var lk: Dictionary = City.data().way
	var trim := mats.flat(Color(str(lk.trim)), 0.8)
	kit._xf = w.rock
	City.use_frame(w.rock)
	Settlements.way_parts(kit, w, City.floor_mat(mats, "way"), trim, func(_q: Vector3) -> float: return 0.0)
	for b in w.piers:
		var sz: Vector3 = b[1]
		kit.part(kit.box(sz.x, sz.y, sz.z), trim, (b[0] as Transform3D).origin, (b[0] as Transform3D).basis)
	Settlements.lamp_parts(kit, w.ramp.lamps, mats.flat(Color(str(lk.post)), 0.7, 0.3),
		City.glow(mats, Color(str(lk.glow)), float(lk.energy)), float(lk.lamp_h))
	var root := Node3D.new()
	root.name = "%sWay" % str(w.id).to_pascal_case()
	add_child(root)
	kit.flush_merged(root, w.rock)
	w["root"] = root
	_way_bodies(w, root)


## The skyway in the ship's ground; its look and its colliders are the next steps.
func _sky_ground(w: Dictionary) -> void:
	if ground != null:
		boxes += _way_ground(w)
		ground.invalidate_index()
	_queue.push_front(_sky_look.bind(w))
	# Its traffic, once it is ground to drive on.
	var tc := traffic_of(planet)
	if demo != null and not tc.is_empty() and traffic == null:
		traffic = Traffic.new()
		traffic.setup(demo, ground, w, tc)
		add_child(traffic)
		race = SkywayRace.new()
		race.setup(demo, traffic)
		add_child(race)
	# Issue #1107: some visits, a Remnant checkpoint at one of its ramps' feet.
	var kc := checkpoint_of(planet)
	if demo != null and not kc.is_empty() and checkpoint == null:
		checkpoint = RampCheckpoint.new()
		add_child(checkpoint)
		checkpoint.setup(demo, ground, w, kc, traffic)
	var hc := heat_of(planet)
	if demo != null and not hc.is_empty() and heat == null:
		heat = load("res://src/systems/world/city_heat.gd").new()
		heat.setup_city(demo, ground, hc)
		add_child(heat)


## The skyway as meshes, a material each: the deck's slabs, its kerbs and piers,
## a glow strip along every kerb (the deck's one colour, the ramps' another: a
## glow, never a light) and the lane dashes. Its colliders are the next steps.
func _sky_look(w: Dictionary) -> void:
	var mats := _mats()
	var kit = Kit.new(mats, _look())
	kit.solid = false
	var lk: Dictionary = City.data().skyway
	var trim := City.floor_mat(mats, "kerb")
	var pier := City.floor_mat(mats, "pier")
	var kerb := float(w.kerb_h)
	kit._xf = Transform3D.IDENTITY
	City.use_frame(Transform3D.IDENTITY)
	# The deck is a road plate; a ramp and its spiral a second tone.
	var deck_mat := City.floor_mat(mats, "deck")
	var ramp_mat := City.floor_mat(mats, "ramp")
	Settlements.way_parts(kit, w, deck_mat, trim, func(_q: Vector3) -> float: return 0.0,
		func(p: Dictionary) -> Material: return deck_mat if str(p.id).begins_with("road_s") or str(p.id).begins_with("road_l") or str(p.id).begins_with("road_b") else ramp_mat)
	var strip := City.glow(mats, Color(str(lk.glow)), float(lk.glow_energy))
	var ramp_strip := City.glow(mats, Color(str(lk.ramp_glow)), float(lk.glow_energy))
	var dash := mats.flat(Color(str(lk.dash)), 0.8)
	# The line between the cruise lane and the passing lane, each way (the
	# traffic's own lanes), where the planet has traffic.
	var tc: Dictionary = traffic_of(planet) if not planet.is_empty() else {}
	var lane_z := (float(tc.get("lane_m", 0.0)) + float(tc.get("pass_m", 0.0))) * 0.5 if not tc.is_empty() else 0.0
	for p in w.pieces:
		var xf: Transform3D = p.xf
		var mn: Vector3 = p.min
		var mx: Vector3 = p.max
		var len := mx.x - mn.x
		var on_deck := str(p.id).begins_with("road_s") or str(p.id).begins_with("road_l") or str(p.id).begins_with("road_b")
		if str(p.kind) == "wall":
			if str(p.id).ends_with("_kerb_end"):
				continue
			var y1 := mx.y - kerb
			var sl := HillRamp.slab(len, mn.y, y1, 0.0)
			kit.part(kit.box(sqrt(len * len + pow(y1 - mn.y, 2.0)), 0.12, 0.14), strip if on_deck else ramp_strip,
				xf * (sl.origin + sl.basis.y * (kerb + 0.06) + Vector3((mn.x + mx.x) * 0.5, 0, (mn.z + mx.z) * 0.5)), xf.basis * sl.basis)
		elif on_deck or not (str(p.id).begins_with("road_x") or str(p.id).begins_with("road_y")):
			var sloped := str(p.get("rise", "")) == "+x"
			var sl := HillRamp.slab(len, mn.y if sloped else mx.y, mx.y, 0.0)
			kit.part(kit.box(len * 0.45, 0.04, 0.3), dash, xf * (sl.origin + sl.basis.y * 0.02 + Vector3((mn.x + mx.x) * 0.5, 0, 0)), xf.basis * sl.basis)
			if on_deck and lane_z > 0.5 and lane_z < float(w.width) * 0.5 - 1.0 and mx.z - mn.z > lane_z * 2.0 + 1.0:
				for sz2 in [-lane_z, lane_z]:
					kit.part(kit.box(len * 0.3, 0.04, 0.16), dash, xf * (sl.origin + sl.basis.y * 0.02 + Vector3((mn.x + mx.x) * 0.5, 0, sz2)), xf.basis * sl.basis)
	for b in w.piers:
		var sz: Vector3 = b[1]
		var at: Transform3D = b[0]
		kit.part(kit.box(sz.x, sz.y, sz.z), pier, at.origin, at.basis)
		if str(b[2]) == "pier":
			kit.part(kit.box(sz.x + 0.8, 1.4, float(w.width) * 0.8), pier, at * Vector3(0, sz.y * 0.5 - 0.7, 0), at.basis)
	var root := Node3D.new()
	root.name = "Skyway"
	add_child(root)
	kit.flush_merged(root, Transform3D.IDENTITY)
	w["root"] = root
	_way_bodies(w, root)


## A road's colliders queued: its pieces and then its piers, a body of
## Kit.SHAPES_PER_BODY a step.
func _way_bodies(w: Dictionary, root: Node3D) -> void:
	var n := Settlements.way_up(w).size()
	for k in range(0, n, Kit.SHAPES_PER_BODY):
		_queue.push_front(_way_solid.bind(w, k))
	var piers: Array = (w.piers as Array).map(func(b): return [(w.rock as Transform3D) * (b[0] as Transform3D), b[1]])
	for k in range(0, piers.size(), Kit.SHAPES_PER_BODY):
		_queue.push_front(_solid.bind(root, piers.slice(k, k + Kit.SHAPES_PER_BODY)))
	shapes += n + piers.size()


func _way_solid(w: Dictionary, from: int) -> void:
	var body := StaticBody3D.new()
	body.name = "Way%d" % from
	Settlements.way_solids(body, w, from, Kit.SHAPES_PER_BODY)
	(w.root as Node3D).add_child(body)
	body.global_transform = w.rock


## Is the eye on a centre's wide top, where the top hides what stands low
## round it? (`on`: it was, so a little further before it is not.)
static func on_top(hide: Dictionary, rock: Transform3D, eye: Vector3, on: bool) -> bool:
	var l := rock.affine_inverse() * eye
	var h := l.y - float(hide.top)
	var ease := 1.0 if on else 0.0
	return Vector2(l.x, l.z).length() < float(hide.within) + 4.0 * ease and h < float(hide.under) + 1.5 * ease and h > -3.0


func _ready() -> void:
	set_process(false)


## The one thing checked a frame, and only for a centre with a wide top (the
## Crown): is the eye up on it? Its low parts are drawn or not on the change.
func _process(dt: float) -> void:
	_lift_t -= dt
	if _lift_t <= 0.0 and not lifts.is_empty():
		_lift_t = 0.25
		_wake_lifts()
	if _watched.is_empty():
		return
	var eye: Vector3 = demo.sight_eye()
	for e in _watched:
		var on := on_top(e.hide, to_global_xf(e.rock), eye, bool(e.hide.on))
		if on != bool(e.hide.on):
			e.hide.on = on
			for w in e.wedges:
				for part in [w.get("low"), w.get("shanty")]:
					if part != null:
						(part as Node3D).visible = not on


## A lift between shelves: its car and tube (Lift, in a frame of its own: +X
## out from the rock), its still parts on the wedge's kit and its deck solid
## there. It sleeps until someone comes within wake_m (_wake_lifts).
func _lift(e: Dictionary, l: Dictionary, kit) -> void:
	var lc: Dictionary = City.data().get("lift", {})
	var holder := Node3D.new()
	holder.name = "%sLift%d_%d" % [str(e.id).to_pascal_case(), int(l.k), lifts.size()]
	holder.transform = (e.rock as Transform3D) * (l.xf as Transform3D)
	add_child(holder)
	var lift := Lift.new()
	var who := func() -> Vector3:
		var p: Node3D = demo._player if demo != null else null
		return p.global_position if p != null and is_instance_valid(p) and p.is_inside_tree() else Vector3.INF
	lift.setup(lc, Vector2.ZERO, float(l.bottom), float(l.top), who)
	holder.add_child(lift)
	lift.walls(int(lc.get("panels", 10)), float(lc.get("tube_height_extra_m", 3.0)))
	shapes += 1
	var mats := _mats()
	var lm := City.lift_mats(mats)
	lift.tube_parts(kit, (e.rock as Transform3D) * (l.xf as Transform3D), lm.glass, lm.frame, lm.glow)
	City.lift_deck(kit, mats, e.rock, l)
	lift.dress(lm.car, lm.glow, lm.glass, lm.frame, float(lc.get("draw_m", 220.0)), 10.0)
	lift.set_awake(false)
	lifts.append(lift)


## Each lift runs only while someone is within wake_m of its shaft.
func _wake_lifts() -> void:
	var p: Node3D = demo._player if demo != null else null
	if p == null or not is_instance_valid(p):
		return
	var spots := NetSession.players_here(p)
	for l in lifts:
		var lift := l as Lift
		if lift == null or not is_instance_valid(lift):
			continue
		var mid := lift.to_global(Vector3(lift.at.x, (float(lift.stops[0]) + float(lift.stops[1])) * 0.5, lift.at.y))
		lift.set_awake(NetSession.nearest_m(mid, spots) <= _lift_wake)


func _take_in_sight() -> void:
	var eye: Vector3 = demo.sight_eye() if demo != null and demo.has_method("sight_eye") else Vector3.ZERO
	var fr: Dictionary = City.data().far
	var reach := float(fr.far_m) + float(fr.margin_m) + LEAD_M
	for e in centres:
		var ws: Array = e.wedges
		for j in ws.size():
			var w: Dictionary = ws[j]
			if w.far == null or bool(w.queued):
				continue                 # its far version first: the swap is off its box
			# The swap is measured from the box's middle, so is this.
			if _whole or eye.distance_to(to_global(w.at)) < reach:
				w.queued = true
				_queue.append(_near.bind(e, j))


## One wedge's full version planned; its meshes are the next step, its
## colliders the steps after.
func _near(e: Dictionary, j: int) -> void:
	var mats := _mats()
	var kit = Kit.new(mats, _look())
	var rock: Transform3D = e.rock
	var low = Kit.new(mats, _look()) if e.has("hide") else null
	City.Stone.centre = str(e.id)         # issue #1256: its stone blocks lean its own way
	City.dress_centre([kit], mats, e.plan, rock, e.look, float(e.get("noir_below", 0.0)), e.seed, false, j, GATE_KEEP_M if e.gate else 0.0,
		e.get("bins", []), low, float(e.hide.low_y) if e.has("hide") else -INF, ground_of(e), e.get("ways_up", e.get("lifts", [])),
		(e.get("paths", {}) as Dictionary).get("gaps", []), e.get("towers", []))
	City.Stone.centre = ""
	for s in e.get("stairs", []):
		if int(s.sector) == j:
			City.stair(low if low != null and float(s.top) + 6.0 < float(e.hide.low_y) else kit, mats, rock, s)
	for l in e.get("lifts", []):
		if int(l.sector) == j:
			_lift(e, l, low if low != null and float(l.top) + 6.0 < float(e.hide.low_y) else kit)
	City.use_frame(rock)
	for t in e.towers:
		if int(t.sector) == j:
			City.tower(kit, mats, rock * (t.xf as Transform3D), float(t.h), float(t.w), str(t.look), int(t.i))
	_queue.push_front(_shanty.bind(e, j))
	if e.has("quarter"):
		_queue.push_front(_quarter.bind(e, j))
	if low != null:
		_queue.push_front(_near_mesh.bind(e, j, low, "Low"))
	_queue.push_front(_near_mesh.bind(e, j, kit, "Near"))


## The land's height under a point of centre `e`'s rock frame ([x, z]), in that
## frame: what a shack stands on (HeightsCity.shanty). Not valid with no ball.
func ground_of(e: Dictionary) -> Callable:
	var sp := ground.sphere() if ground != null else null
	if sp == null:
		return Callable()
	var rock: Transform3D = e.rock
	var inv := rock.affine_inverse()
	return func(p: Vector2) -> float:
		var q := sp.world_to_map(rock * Vector3(p.x, 0.0, p.y))
		return (inv * sp.surface_at(q.x, q.y)).y


## One wedge of the shanty belt planned; its meshes and colliders after it.
func _shanty(e: Dictionary, j: int) -> void:
	var mats := _mats()
	var kit = Kit.new(mats, _look())
	var paths: Dictionary = e.get("paths", {})
	var sh: Dictionary = City.shanty([kit], mats, e.plan, e.rock, e.look, e.seed, false, j, e.gate, e.get("bins", []), ground_of(e), paths)
	# Its stair path in the same meshes; what is walked on (a ramp a flight, a box
	# a landing or a plank bridge) in one body of its own (_near_mesh).
	var walk: Array = Paths.build(kit, mats, e.plan, e.rock, e.look, paths, j)
	walk.append_array(sh.get("path_solids", []))
	if not walk.is_empty():
		kit.set_meta("path_solids", walk)
	_queue.push_front(_near_mesh.bind(e, j, kit, "Shanty"))


## One wedge of the quarter on the top planned; its meshes and colliders after it.
func _quarter(e: Dictionary, j: int) -> void:
	var mats := _mats()
	var kit = Kit.new(mats, _look())
	City.quarter([kit], mats, e.rock, e.quarter, e.seed, false, j, e.get("bins", []))
	# Its streets painted on the paving, each in its own surface.
	if not e.has("streets"):
		e["streets"] = Streets.plan(e.quarter, int(e.seed), (e.quarter as Dictionary).get("life", {}), e.get("bins", e.get("keep", [])))
	e["street_slabs"] = int(e.get("street_slabs", 0)) + City.street_paint(kit, mats, e.rock, e.quarter, e.streets, j)
	_queue.push_front(_near_mesh.bind(e, j, kit, "Quarter"))


func _near_mesh(e: Dictionary, j: int, kit, what: String) -> void:
	var root := Node3D.new()
	root.name = "%s%s%d" % [str(e.id).to_pascal_case(), what, j]
	add_child(root)
	# The colliders in bodies of Kit.SHAPES_PER_BODY, a body a step (render rules:
	# never hundreds of shapes on one frame).
	var solids: Array = (kit._solids as Array).duplicate()
	kit._solids.clear()
	kit.flush_merged(root, e.rock)
	for k in range(0, solids.size(), Kit.SHAPES_PER_BODY):
		_queue.push_front(_solid.bind(root, solids.slice(k, k + Kit.SHAPES_PER_BODY)))
	if kit.has_meta("path_solids"):
		_queue.push_front(_solid.bind(root, kit.get_meta("path_solids")))     # issue #1260: a stair path is one body
		shapes += (kit.get_meta("path_solids") as Array).size()
	var w: Dictionary = (e.wedges as Array)[j]
	City.set_range(root, w.box, false)
	shapes += solids.size()
	if what in ["Shanty", "Low"] and e.has("hide"):
		root.visible = not bool(e.hide.on)
	if what == "Quarter":
		w["quarter"] = root             # on the top: never hidden from it
		City.body_shadows_only(root)
	elif what == "Shanty":
		w.shanty = root                 # the wedge is whole: its far version steps back
		City.set_range(w.far, w.box, true)
	elif what == "Low":
		w["low"] = root
	else:
		w.near = root
	if what != "Quarter":
		City.flat_shadows_off(root)


func to_global_xf(xf: Transform3D) -> Transform3D:
	return global_transform * xf if is_inside_tree() else xf


func _solid(root: Node3D, some: Array) -> void:
	var body := Kit._props_body()
	for sp in some:
		body.add_child(Kit._box_shape(sp))
	root.add_child(body)


## The speeder mechanics' stalls on the quarters' squares (TownDemo watches them
## with the race crews').
func stalls() -> Array:
	var out: Array = []
	for e in centres:
		var life = e.get("life")
		if life != null and is_instance_valid(life):
			out.append_array(life.stalls())
	return out


## Issue #1107: the planet's `skyway_checkpoint` block ({} with none).
static func checkpoint_of(planet_cfg: Dictionary) -> Dictionary:
	var all = (planet_cfg.get("cfg", planet_cfg) as Dictionary).get("skyway_checkpoint", {})
	return all if all is Dictionary else {}


## What drives the skyway: the planet's `skyway_traffic` block ({} with none).
## Issue #1102: the city's heat, the planet's `city_heat` block ({} with none).
static func heat_of(planet_cfg: Dictionary) -> Dictionary:
	var all = (planet_cfg.get("cfg", planet_cfg) as Dictionary).get("city_heat", {})
	return all if all is Dictionary else {}


static func traffic_of(planet_cfg: Dictionary) -> Dictionary:
	var all = (planet_cfg.get("cfg", planet_cfg) as Dictionary).get("skyway_traffic", {})
	return all if all is Dictionary else {}


## The centre with this id ({} when it is not here).
func centre(id: String) -> Dictionary:
	for e in centres:
		if str(e.id) == id:
			return e
	return {}
