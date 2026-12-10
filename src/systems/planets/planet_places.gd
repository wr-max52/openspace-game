class_name PlanetPlaces
extends RefCounted
## Issue #1191: a planet's `places` block, { "racers_camp": 2, "droid_post": 3,
## "speeder_post": 1 }, made into the landmarks the game already knows, so the
## nodes that dress them (Ranches for a racers' camp, DroidMerchantOutposts for a
## droid post, SpeederPost) are handed generated places instead of authored ones.
## No file per place: each is a "location" landmark naming one of its kind's
## template locations (content/core/planets/places.json), with an id of its own.
##
## The spots are spread over the ball from the planet's `places_seed` (its town
## seed when it has none): never in the town, on a peak, by a native camp, nor
## within a ride of another place. The same seed gives the same spots on every
## machine; another seed (the builder's Reroll) another spread.
##
## Being "location" landmarks, they are solid (WorldGround), pinned on the map
## (GlobeMap), levelled (PlanetTerrain), and built by sight like any place.

const PATH := "res://content/core/planets/places.json"

static var _cfg: Dictionary = {}


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
		_cfg = d if d is Dictionary else {}
	return _cfg


## The kinds of place, in the order they are placed.
static func kinds() -> Array:
	return (cfg().get("kinds", {}) as Dictionary).keys()


## How many of `kind` planet config `pcfg` asks for.
static func count(pcfg: Dictionary, kind: String) -> int:
	var p = pcfg.get("places", {})
	return maxi(int(p.get(kind, 0)), 0) if p is Dictionary else 0


## Why a world of `type` can have no camps or posts, or "" when it can.
static func type_problem(type: String) -> String:
	if (cfg().get("types", []) as Array).has(type):
		return ""
	return str(cfg().get("why", {}).get(type, cfg().get("why_default", "Camps and posts need open ground.")))


## The landmark ids `pcfg`'s places get (tests, the builder's pins).
static func landmark_id(planet_id: String, kind: String, i: int) -> String:
	return "%s_%s_%d" % [planet_id, kind, i + 1]


## The generated landmarks for planet config `pcfg` whose town is `town` (its
## bounds keep the places out) and natives `natives` (NativesData.resolve: their
## camps keep the places off). [] on a world that can have none. A kind that is
## `at_town` (the speeder post) is not placed here: PlanetGen puts it by the gate.
static func landmarks(pcfg: Dictionary, town: Dictionary = {}, natives: Dictionary = {}) -> Array:
	var c := cfg()
	var places = pcfg.get("places", {})
	if not (places is Dictionary) or (places as Dictionary).is_empty() or type_problem(str(pcfg.get("type", ""))) != "":
		return []
	var r := float(pcfg.get("sphere_radius", 0.0))
	if r <= 0.0:
		push_warning("PlanetPlaces: %s is not a ball; its places need one" % str(pcfg.get("id", "")))
		return []
	var sp := PlanetSphere.new(r)
	var id := str(pcfg.get("id", "planet"))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(pcfg.get("places_seed", pcfg.get("seed", NameEngine.fnv(id) % 100000))) * 7919 + 1191
	var avoid := _avoid(pcfg, sp, town, natives)       # [unit dir, keep m]
	var placed: Array = []                              # unit dirs of the places so far
	var lat: Array = c.get("lat_deg", [-40.0, 70.0])
	var s0 := sin(deg_to_rad(float(lat[0])))
	var s1 := sin(deg_to_rad(float(lat[1])))
	var apart := float(c.get("apart_m", 800.0))
	var tries := int(c.get("tries", 400))
	var out: Array = []
	for kind in kinds():
		var kc: Dictionary = c.kinds[kind]
		if bool(kc.get("at_town", false)):
			continue
		var locs: Array = kc.get("locations", [])
		var half := float(kc.get("half_m", 20.0))
		for i in mini(count(pcfg, kind), locs.size()):
			var spot := Vector3.ZERO
			for t in tries:
				# Uniform over the band's area: sin(latitude) evenly spread.
				var la := rad_to_deg(asin(rng.randf_range(s0, s1)))
				var lo := rng.randf_range(-180.0, 180.0)
				var mp := sp.map_from_lat_lon(la, lo)
				var dir := sp.map_dir(mp.x, mp.y)
				if _clear(dir, half, r, avoid) and placed.all(func(q): return (q as Vector3).angle_to(dir) * r >= apart):
					spot = dir
					break
			if spot == Vector3.ZERO:
				push_warning("PlanetPlaces: no room for %s %d on %s" % [kind, i + 1, id])
				continue
			placed.append(spot)
			var m := sp.dir_map(spot)
			# Its gate (+x) toward the town (the map's middle), give or take.
			var yaw := rad_to_deg(atan2(m.y, -m.x)) + rng.randf_range(-1.0, 1.0) * float(c.get("yaw_jitter_deg", 25.0))
			var lm := { "id": landmark_id(id, kind, i), "kind": "location", "location": str(locs[i]),
				"at": [snappedf(m.x, 0.1), 0.0, snappedf(m.y, 0.1)], "yaw_deg": snappedf(wrapf(yaw, -180.0, 180.0), 0.1),
				"place": kind }
			if kc.has("clear"):
				lm["clear"] = kc.clear
			out.append(lm)
	return out


## Whether `dir` (a place `half` metres across its middle) keeps clear of
## everything in `avoid` on a ball of radius `r`.
static func _clear(dir: Vector3, half: float, r: float, avoid: Array) -> bool:
	for a in avoid:
		if (a[0] as Vector3).angle_to(dir) * r < float(a[1]) + half:
			return false
	return true


## What the places keep off: the town (its walls plus a margin, at least
## keep_town_m), every peak's foot, every native camp. [[unit dir, keep m]].
static func _avoid(pcfg: Dictionary, sp: PlanetSphere, town: Dictionary, natives: Dictionary) -> Array:
	var c := cfg()
	var keep := float(c.get("keep_town_m", 1000.0))
	var bd: Dictionary = town.get("bounds", {})
	if bd.has("min") and bd.has("max"):
		var lo := Vector2(float(bd.min[0]), float(bd.min[1]))
		var hi := Vector2(float(bd.max[0]), float(bd.max[1]))
		keep = maxf(keep, maxf(lo.length(), hi.length()) + float(c.get("town_margin_m", 150.0)))
	var out: Array = [[Vector3.UP, keep]]
	for pk in peaks(pcfg, sp):
		out.append([sp.map_dir(pk.map.x, pk.map.y), float(pk.foot) + float(c.get("peak_clear_m", 120.0))])
	for pack in natives.get("packs", []):
		var camp = pack.get("camp", null)
		var at = camp.get("at", null) if camp is Dictionary else null
		if at is Vector2:
			out.append([sp.map_dir(at.x, at.y), float(c.get("native_clear_m", 150.0))])
		elif at is Array and at.size() >= 2:
			out.append([sp.map_dir(float(at[0]), float(at[1])), float(c.get("native_clear_m", 150.0))])
	return out


## The planet's peaks as the game places them (DesertLandforms.load_for, worked
## out fresh, not from its cache, so a rerolled mountain seed counts): [{ map, foot }].
static func peaks(pcfg: Dictionary, sp: PlanetSphere) -> Array:
	var id := str(pcfg.get("id", ""))
	var had := DesertLandforms._for_cache.has(id)
	var kept = DesertLandforms._for_cache.get(id)
	DesertLandforms._for_cache.erase(id)
	var d := DesertLandforms.load_for(pcfg)
	if had:
		DesertLandforms._for_cache[id] = kept
	else:
		DesertLandforms._for_cache.erase(id)
	var variants: Array = d.get("mountain_variants", [])
	var out: Array = []
	if variants.is_empty():
		return out
	for e in d.get("planet_mountains", []):
		var v: Dictionary = variants[int(e[2]) % variants.size()]
		out.append({ "map": sp.map_from_lat_lon(float(e[0]), float(e[1])), "foot": DesertLandforms._foot(v, d) })
	return out
