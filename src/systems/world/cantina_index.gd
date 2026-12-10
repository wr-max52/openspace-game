class_name CantinaIndex
extends RefCounted
## Issue #1245: every cantina in the game, from data. One entry a cantina:
##   { id, label, planet, where, block, place?, station?, plan? }
##   where   "town"    the planet's own town: its `cantina_build` (a generated
##                     town) or its `town_cantina` (an authored one: the home port)
##           "place"   a settlement place's `cantina_build` (settlements.places[])
##           "resort"  an island resort's `cantina_build` (islands[].resort)
##           "station" a station's `cantina` block (content/core/stations/<id>.json),
##                     for each planet that hangs that station (a "station" landmark)
##   id      the planet id (town), the place's or resort's id, or the station id
##   place   the place's / resort's id (place, resort)
##   station the station config id (station)
##   block   the cantina's own dictionary: it holds "drinks" and "interaction"
##           (and the plan keys it had before)
## A cantina with no block (the moons' plain cantinas) is not listed: their owner
## pours from their own card.

const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const STATIONS :="res://content/core/stations/%s.json"
const PLANS := "res://content/core/cantinas/%s.json"

static var _cache: Array = []


## Every cantina. `cc` is a CoreContent (CoreContent.shared() when null).
## Cached for the run unless `fresh`.
static func all(cc = null, fresh := false) -> Array:
	if not _cache.is_empty() and not fresh and cc == null:
		return _cache
	if cc == null:
		cc = CoreContent.shared()
	var out: Array = []
	var stations_seen := {}
	var ids: Array = (cc.planets as Dictionary).keys()
	ids.sort()
	for pid in ids:
		var cfg: Dictionary = cc.planets[pid]
		var p := str(pid)
		if cfg.get("cantina_build") is Dictionary:
			out.append(_entry(p, p, "town", cfg.cantina_build, str(cfg.get("town_name", ""))))
		elif cfg.get("town_cantina") is Dictionary:
			out.append(_entry(p, p, "town", cfg.town_cantina, ""))
		for place in (cfg.get("settlements", {}) as Dictionary).get("places", []):
			if place is Dictionary and place.get("cantina_build") is Dictionary:
				var e := _entry(str(place.get("id", "")), p, "place", place.cantina_build, str(place.get("label", "")))
				e["place"] = str(place.get("id", ""))
				out.append(e)
		for isl in cfg.get("islands", []):
			var r = isl.get("resort", {}) if isl is Dictionary else {}
			if r is Dictionary and r.get("cantina_build") is Dictionary:
				var e := _entry(str(r.get("id", "")), p, "resort", r.cantina_build, str(r.get("name", "")))
				e["place"] = str(r.get("id", ""))
				out.append(e)
		for lm in _landmarks(cc, cfg):
			if str(lm.get("kind", "")) != "station":
				continue
			var sid := str(lm.get("station", ""))
			var key := p + "/" + sid
			if sid == "" or stations_seen.has(key):
				continue
			stations_seen[key] = true
			var sc := CoreContent.read_json(STATIONS % sid)
			if sc.get("cantina") is Dictionary and not (sc.cantina as Dictionary).is_empty():
				var e := _entry(sid, p, "station", sc.cantina, str(sc.get("label", "")))
				e["station"] = sid
				out.append(e)
	if cc == CoreContent.shared():
		_cache = out
	return out


## The entries on planet `pid`.
static func on_planet(pid: String, cc = null) -> Array:
	return all(cc).filter(func(e): return str(e.planet) == pid)


## The entry with this id on planet `pid` ({} if none).
static func find(pid: String, id: String, cc = null) -> Dictionary:
	for e in all(cc):
		if str(e.planet) == pid and str(e.id) == id:
			return e
	return {}


## The town cantina of planet `pid` (the one its town's owner stands in): its own
## town block, else, for a planet whose town is a station (the ringed giant), that
## station's. {} if none.
static func town_entry(pid: String, cc = null) -> Dictionary:
	var station := {}
	for e in on_planet(pid, cc):
		if str(e.where) == "town":
			return e
		if str(e.where) == "station" and station.is_empty():
			var cfg: Dictionary = (cc if cc != null else CoreContent.shared()).planets.get(pid, {})
			if str(cfg.get("station_town", "")) != "" and _station_of(cc, cfg, str(cfg.station_town)) == str(e.station):
				station = e
	return station


static func _station_of(cc, cfg: Dictionary, lm_id: String) -> String:
	for lm in _landmarks(cc if cc != null else CoreContent.shared(), cfg):
		if str(lm.get("id", "")) == lm_id:
			return str(lm.get("station", ""))
	return ""


static func _landmarks(cc, cfg: Dictionary) -> Array:
	var out: Array = (cfg.get("landmarks", []) as Array).duplicate()
	if str(cfg.get("world", "")) != "":
		var w: Dictionary = (cc.worlds as Dictionary).get(str(cfg.world), {})
		out.append_array(w.get("landmarks", []) if w.get("landmarks") is Array else [])
	return out.filter(func(l): return l is Dictionary)


static func _entry(id: String, planet: String, where: String, block: Dictionary, name: String) -> Dictionary:
	var plan := str(block.get("plan", block.get("layout", "")))
	var label := str(block.get("label", ""))
	if label == "" and str(block.get("plan", "")) != "" and FileAccess.file_exists(PLANS % plan):
		label = str(CoreContent.read_json(PLANS % plan).get("label", ""))
	if label == "":
		label = name if name != "" else "the cantina"
	return { "id": id, "label": label, "planet": planet, "where": where, "block": block, "plan": plan }
