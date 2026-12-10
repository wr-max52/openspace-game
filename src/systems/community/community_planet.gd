class_name CommunityPlanet
extends RefCounted
## Issue #1187: player-made planets, one small file each in a folder the game
## reads (content/community/planets/), the way #147's stall keepers are. The file
## holds only what a player may pick; the template
## (content/core/planets/community_planet_template.json) adds everything else, so
## a file can not switch on a block the builder does not offer.
##
##   blank     a new file for a frontier system's orbit
##   validate  every field against its limits (content/core/flow/community.json
##             "planets"), in plain words, as the builder shows them
##   assign    which orbit each file gets: two asking for one go by id, the later
##             to the next free orbit; a full system leaves it waiting
##   planet    the full planet config PlanetGen builds from (a file + the template)
##   add_to    every valid file in the folder, as planet configs, beside the
##             manifest's (CoreContent): from there on it is an ordinary planet
##   submission  issue #1193: one planet's pull request (its file, its two
##             pictures and a planet sheet as the body), sent by CommunitySubmission
##
## A player's planet is a full free-play world (its own Oda, merchants, contracts)
## and never part of the story.

const CONFIG_PATH := "res://content/core/flow/community.json"
const KEYS := ["schema", "id", "author", "name", "system", "orbit", "type", "look", "town", "cantina", "mountains", "mountain_seed", "places", "places_seed"]

static var _cfg: Dictionary = {}
static var _tpl: Dictionary = {}


static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if d is Dictionary else {}


## community.json "planets".
static func config() -> Dictionary:
	if _cfg.is_empty():
		_cfg = _read(CONFIG_PATH).get("planets", {})
	return _cfg


static func template() -> Dictionary:
	if _tpl.is_empty():
		_tpl = _read(str(config().get("template", "res://content/core/planets/community_planet_template.json")))
	return _tpl


static func folder() -> String:
	return str(config().get("folder", "res://content/community/planets"))


## A new planet for orbit `orbit` of frontier system `system`: the first type and
## town kind that fit, a seed from the place, the rest left for the player.
static func blank(system: String, orbit: int, author: String = "") -> Dictionary:
	var type := str((config().get("types", ["sand"]) as Array)[0])
	return {
		"schema": int(config().get("schema", 1)),
		"id": "", "author": author, "name": "",
		"system": system, "orbit": orbit,
		"type": type,
		"look": {},
		"town": { "kind": "generated", "size": 20, "style": "desert", "seed": NameEngine.fnv("%s:%d" % [system, orbit]) % 100000 },
		"cantina": { "club": false, "act": "", "mix": "", "owner_look": "" },
		"mountains": "some",
		"places": {},
	}


## The planet files in `dir` (the folder by default): [{ file, data }], by file name.
static func load_files(dir: String = "") -> Array:
	var d := dir if dir != "" else folder()
	var out: Array = []
	if not DirAccess.dir_exists_absolute(d):
		return out
	var names := Array(DirAccess.get_files_at(d)).filter(func(f): return str(f).ends_with(".json"))
	names.sort()
	for f in names:
		var data = JSON.parse_string(FileAccess.get_file_as_string(d.path_join(str(f))))
		if data is Dictionary:
			out.append({ "file": str(f), "data": data })
		else:
			push_warning("CommunityPlanet: %s is not a JSON object" % f)
	return out


## Why town kind `kind` does not fit `type`, or "" when it does.
static func kind_problem(type: String, kind: String) -> String:
	var tk: Dictionary = template().get("town_kinds", {}).get(kind, {})
	if tk.is_empty():
		return "Pick a main town."
	if not (tk.get("types", []) as Array).has(type):
		return str(tk.get("why", "%s does not fit this kind of world." % str(tk.get("label", kind))))
	return ""


## The words a town style may use: the presets and every word town_styles.json knows.
static func style_words() -> Array:
	var s := _read("res://content/look/town_styles.json")
	var out: Array = []
	for k in ["presets", "colors", "shades", "finishes", "materials", "roofs", "accent_words"]:
		var v = s.get(k, {})
		if v is Dictionary:
			out.append_array((v as Dictionary).keys().filter(func(w): return str(w) != "note"))
		elif v is Array:
			out.append_array(v)
	return out.map(func(w): return str(w).to_lower())


## What is wrong with `p`, in plain words: [{ field, text }]; [] when it is good.
## `others`: other planet files (ids must differ); `authored`: the manifest's ids.
static func validate(p: Dictionary, others: Array = [], authored: Array = []) -> Array:
	var errs: Array = []
	var add := func(field: String, text: String) -> void:
		errs.append({ "field": field, "text": text })
	var c := config()
	if int(p.get("schema", 0)) != int(c.get("schema", 1)):
		add.call("schema", "Made by a different version of the builder.")
	var id := str(p.get("id", ""))
	var lid: Dictionary = c.get("id", {})
	if id.length() < int(lid.get("min", 3)) or id.length() > int(lid.get("max", 40)) or CommunityNpc.slug(id) != id:
		add.call("id", "Needs an id of %d to %d letters, digits and _." % [int(lid.get("min", 3)), int(lid.get("max", 40))])
	if authored.has(id):
		add.call("id", "A planet of the game already has the id '%s'." % id)
	for o in others:
		if str(o.get("id", "")) == id and o != p:
			add.call("id", "Another planet already has the id '%s'." % id)
	var author := str(p.get("author", ""))
	if author == "" or not RegEx.create_from_string("^[A-Za-z0-9-]+$").search(author):
		add.call("author", "Your handle: letters, digits and - only (your GitHub name).")
	var nm := str(p.get("name", "")).strip_edges()
	if nm.length() > int(c.get("name", {}).get("max", 24)):
		add.call("name", "The name: at most %d characters." % int(c.get("name", {}).get("max", 24)))
	elif nm != "" and not CommunityNpc.name_ok(nm):
		add.call("name", "That name can not be used. Try another, or leave it empty for one from the name engine.")
	var sys := str(p.get("system", ""))
	if not PlanetGen.is_frontier(sys):
		add.call("system", "Planets can only be built in a frontier system.")
	elif int(p.get("orbit", 0)) < 1 or int(p.get("orbit", 0)) > PlanetGen.orbits(sys).size():
		add.call("orbit", "That system has orbits 1 to %d." % PlanetGen.orbits(sys).size())
	var type := str(p.get("type", ""))
	if not (c.get("types", []) as Array).has(type):
		add.call("type", "Pick a kind of world.")
	var town = p.get("town", {})
	if not (town is Dictionary):
		add.call("town", "Pick a main town.")
		town = {}
	var kind := str(town.get("kind", ""))
	var why := kind_problem(type, kind)
	if why != "":
		add.call("town", why)
	elif bool(template().town_kinds[kind].get("sized", false)):
		var lim: Dictionary = c.get("town_size", {})
		var n := int(town.get("size", 0))
		if n < int(lim.get("min", 1)) or n > int(lim.get("max", 50)):
			add.call("town_size", "Town size: %d to %d." % [int(lim.get("min", 1)), int(lim.get("max", 50))])
	var seed_lim: Dictionary = c.get("seed", {})
	var sd = town.get("seed", -1)
	if not (sd is float or sd is int) or int(sd) < int(seed_lim.get("min", 0)) or int(sd) > int(seed_lim.get("max", 99999)):
		add.call("seed", "The layout seed: a whole number from %d to %d." % [int(seed_lim.get("min", 0)), int(seed_lim.get("max", 99999))])
	var words := style_words()
	for w in str(town.get("style", "")).to_lower().replace(",", " ").split(" ", false):
		if not words.has(w):
			add.call("style", "The town style: '%s' is not a style word. Pick a preset or words from the list." % w)
			break
	if str(town.get("style", "")).strip_edges() == "":
		add.call("style", "Pick a town style.")
	var look = p.get("look", {})
	if look is Dictionary:
		for k in ["color", "dark"]:
			if look.has(k) and not Color.html_is_valid(str(look[k])):
				add.call("look", "The %s colour is not a colour." % k)
		if float(look.get("bands", 0.0)) < 0.0 or float(look.get("bands", 0.0)) > float(c.get("bands_max", 12.0)):
			add.call("look", "Bands: 0 to %d." % int(c.get("bands_max", 12.0)))
	else:
		add.call("look", "How it looks from space is not readable.")
	var can = p.get("cantina", {})
	if can is Dictionary and bool(can.get("club", false)):
		var act: Dictionary = template().get("acts", {}).get(str(can.get("act", "")), {})
		if act.is_empty():
			add.call("cantina", "Pick a band or a DJ for the club night.")
		elif not (act.get("kinds", []) as Array).has(kind):
			add.call("cantina", "%s does not fit this main town." % str(act.get("label", "That act")))
		if not (c.get("mixes", []) as Array).has(str(can.get("mix", ""))):
			add.call("cantina", "Pick the club's mix.")
	if can is Dictionary and str(can.get("owner_look", "")) != "" and not (c.get("owner_looks", []) as Array).has(str(can.owner_look)):
		add.call("cantina", "Pick one of the owner's looks.")
	if not (c.get("mountains", []) as Array).has(str(p.get("mountains", "none"))):
		add.call("mountains", "Pick how mountainous it is.")
	elif str(p.get("mountains", "none")) != "none" and not mountain_types().has(type):
		add.call("mountains", "Mountains need dune ground: a sand or red desert world.")
	_check_places(p, type, add)
	var hits := CommunityNpc.ip_hits(JSON.stringify(p))
	if not hits.is_empty():
		add.call("name", "Uses a name from another story: %s." % ", ".join(hits))
	return errs


## Issue #1191: the places block: each kind a whole number up to its maximum, the
## total up to its own, the seed in range, and only on a world with open ground.
## An over-maximum count names its field ("places.racers_camp").
static func _check_places(p: Dictionary, type: String, add: Callable) -> void:
	var places = p.get("places", {})
	if not (places is Dictionary):
		add.call("places", "Camps and posts are not readable.")
		return
	var lim: Dictionary = config().get("places", {})
	var most: Dictionary = lim.get("max", {})
	var total := 0
	for k in places:
		var n = places[k]
		var label := str(PlanetPlaces.cfg().get("kinds", {}).get(k, {}).get("label", k))
		if not most.has(k):
			add.call("places", "'%s' is not a kind of place the builder offers." % str(k))
		elif not (n is float or n is int) or float(n) != floorf(float(n)) or int(n) < 0:
			add.call("places." + str(k), "%s: a whole number from 0 to %d." % [label, int(most[k])])
		elif int(n) > int(most[k]):
			add.call("places." + str(k), "%s: at most %d." % [label, int(most[k])])
		else:
			total += int(n)
	if total > int(lim.get("total_max", 6)):
		add.call("places", "At most %d camps and posts in all." % int(lim.get("total_max", 6)))
	if total > 0:
		var why := PlanetPlaces.type_problem(type)
		if why != "":
			add.call("places", why)
	if p.has("places_seed"):
		var seed_lim: Dictionary = config().get("seed", {})
		var sd = p.places_seed
		if not (sd is float or sd is int) or int(sd) < int(seed_lim.get("min", 0)) or int(sd) > int(seed_lim.get("max", 99999)):
			add.call("places_seed", "The places seed: a whole number from %d to %d." % [int(seed_lim.get("min", 0)), int(seed_lim.get("max", 99999))])


## Which orbit each file gets: { id: orbit }, files sorted by id. A file takes the
## orbit it asks for if it is free (not an authored planet's, not an earlier
## file's), else the next free one round that system; a full system leaves it out
## (waiting). `taken`: { system: [orbits] } already used by the manifest's planets.
static func assign(files: Array, taken: Dictionary = {}) -> Dictionary:
	var list := files.duplicate()
	list.sort_custom(func(a, b): return str(a.get("id", "")) < str(b.get("id", "")))
	var used := taken.duplicate(true)
	var out := {}
	for p in list:
		var sys := str(p.get("system", ""))
		var count := PlanetGen.orbits(sys).size()
		if count == 0:
			continue
		var mine: Array = used.get(sys, [])
		var want := clampi(int(p.get("orbit", 1)), 1, count)
		for k in count:
			var o := (want - 1 + k) % count + 1
			if not mine.has(o):
				mine.append(o)
				out[str(p.id)] = o
				break
		used[sys] = mine
	return out


## The full planet config PlanetGen builds: the template's base, then only the
## fields the file may set, read through the template (its town kind, its act).
## Anything else in the file is ignored.
static func planet(p: Dictionary, orbit: int = -1) -> Dictionary:
	var t := template()
	var cfg: Dictionary = (t.get("base", {}) as Dictionary).duplicate(true)
	var id := str(p.get("id", ""))
	cfg["id"] = id
	cfg["name"] = str(p.get("name", "")).strip_edges()
	cfg["author"] = str(p.get("author", ""))
	cfg["type"] = str(p.get("type", "sand"))
	var sr := float(t.get("sphere_radius", {}).get(cfg.type, 0.0))
	if sr > 0.0:
		cfg["sphere_radius"] = sr              # a whole ball, not a flat dune world
	cfg["system"] = str(p.get("system", ""))
	cfg["orbit"] = orbit if orbit > 0 else int(p.get("orbit", 1))
	var town: Dictionary = p.get("town", {})
	cfg["seed"] = int(town.get("seed", NameEngine.fnv(id) % 100000))
	cfg["style"] = str(town.get("style", "desert"))
	var tk: Dictionary = t.get("town_kinds", {}).get(str(town.get("kind", "generated")), {})
	if tk.has("layout"):
		cfg["town"] = id + "_town"
		cfg["town_layout"] = str(tk.layout)
		cfg["own_cantina_owner"] = true          # her own Oda, not the home port's
	else:
		var lim: Dictionary = config().get("town_size", {})
		cfg["town_size"] = int(tk.get("size", clampi(int(town.get("size", 20)), int(lim.get("min", 1)), int(lim.get("max", 50)))))
	var look: Dictionary = p.get("look", {}) if p.get("look") is Dictionary else {}
	var body: Dictionary = (PlanetGen.types().get("types", {}).get(cfg.type, {}).get("body", {}) as Dictionary).duplicate(true)
	for k in ["color", "dark"]:
		if look.has(k):
			body[k] = str(look[k])
	if float(look.get("bands", 0.0)) > 0.0:
		body["bands"] = float(look.bands)
	if bool(look.get("ring", false)):
		body["ring"] = { "inner": 1.4, "outer": 2.1 }
	cfg["body"] = body
	var can: Dictionary = p.get("cantina", {}) if p.get("cantina") is Dictionary else {}
	if str(can.get("owner_look", "")) != "":
		cfg["cantina_owner"] = { "look": str(can.owner_look) }
	if bool(can.get("club", false)):
		cfg["club"] = str(can.get("mix", ""))
		var act: Dictionary = t.get("acts", {}).get(str(can.get("act", "")), {})
		for k in act:
			if not ["label", "kinds", "why"].has(k):
				cfg[k] = (act[k] as Variant) if not (act[k] is Dictionary or act[k] is Array) else act[k].duplicate(true)
	cfg["mountains"] = str(p.get("mountains", "none"))
	if mountain_types().has(cfg.type):
		cfg["landforms"] = landforms(cfg.mountains, int(p.get("mountain_seed", cfg.seed)))
	cfg["places"] = (p.get("places", {}) as Dictionary).duplicate(true) if p.get("places") is Dictionary else {}
	cfg["places_seed"] = int(p.get("places_seed", cfg.seed))      # issue #1191: the builder's Reroll changes it
	return cfg


## Issue #1190: the worlds that can have mountains (dune ground).
static func mountain_types() -> Array:
	return template().get("mountains", {}).get("types", ["sand", "red_desert"])


## Issue #1190: a dune world's landforms block (DesertLandforms.load_for) for
## mountains setting `level`: none of the home world's mountains, race towers or
## tunnel ranges; `clusters` pockets of peaks whose middles are spread from `seed`,
## the town kept clear (keep_town_m), the whole planet capped at max_peaks.
static func landforms(level: String, seed: int) -> Dictionary:
	var m: Dictionary = template().get("mountains", {})
	var lv: Dictionary = m.get("levels", {}).get(level, {})
	var rng := RandomNumberGenerator.new()
	rng.seed = seed * 7919 + 1190
	var lat: Array = m.get("lat_deg", [-60.0, 45.0])
	var budget := int(m.get("max_peaks", 40))
	var clusters: Array = []
	var lon0 := rng.randf_range(-180.0, 180.0)
	var n := int(lv.get("clusters", 0))
	for i in n:
		var count := mini(int(lv.get("count", 0)), budget)
		if count <= 0:
			break
		budget -= count
		# Spread round the ball: each middle a share of the way round, nudged.
		var lon := wrapf(lon0 + 360.0 * i / maxf(n, 1) + rng.randf_range(-20.0, 20.0), -180.0, 180.0)
		clusters.append({ "id": "pocket_%d" % (i + 1), "lat": snappedf(rng.randf_range(float(lat[0]), float(lat[1])), 0.1),
			"lon": snappedf(lon, 0.1), "spread_deg": float(lv.get("spread_deg", 10.0)), "count": count,
			"gap_m": float(lv.get("gap_m", 60.0)), "versions": [i % 3, (i + 1) % 3, (i + 2) % 3], "seed": seed + i })
	return { "note": "Issue #1190: made by CommunityPlanet.landforms from the mountains setting.",
		"planet_mountains": [], "course_mountains": [], "hoodoos": [],
		"mountain_clusters": clusters, "keep_town_m": float(m.get("keep_town_m", 1400.0)) }


## Every valid planet file, as planet configs added to `planets` (the manifest's,
## by id). A broken file is skipped with a warning; a file whose orbit is full
## waits. Returns the ids added.
## Issue #1189: `mine`: this player's own folder (CommunityMine "planets", read
## after the shipped one). Never in a LAN world; a file whose id is already in
## (a shipped planet's) steps aside quietly; each is marked "mine", with the
## orbit it asked for in "asked_orbit" (a shipped planet may have taken it).
static func add_to(planets: Dictionary, dir: String = "", mine := false) -> Array:
	if mine and NetSession.active():
		return []
	var authored := planets.keys()
	var taken := {}
	for pid in planets:
		var c: Dictionary = planets[pid]
		if c.has("system") and c.has("orbit"):
			var l: Array = taken.get(str(c.system), [])
			l.append(int(c.orbit))
			taken[str(c.system)] = l
	var good: Array = []
	for e in load_files(dir):
		if mine and planets.has(str(e.data.get("id", ""))):
			continue                     # theirs shipped: the shipped one is used
		var errs := validate(e.data, good, authored)
		if not errs.is_empty():
			push_warning("CommunityPlanet: %s skipped: %s" % [e.file, errs[0].text])
			continue
		good.append(e.data)
	var orbits := assign(good, taken)
	var added: Array = []
	for p in good:
		var id := str(p.id)
		if not orbits.has(id):
			push_warning("CommunityPlanet: %s waits: no free orbit in %s" % [id, str(p.system)])
			continue
		planets[id] = planet(p, int(orbits[id]))
		if mine:
			planets[id]["mine"] = true
			planets[id]["asked_orbit"] = int(p.get("orbit", 0))
		added.append(id)
	return added


# ------------------------------------------------------------------ the builder (issue #1188)

## community.json "planets" "builder": drafts, labels, sizes.
static func builder() -> Dictionary:
	return config().get("builder", {})


static func label(key: String) -> String:
	return str(builder().get("labels", {}).get(key, key))


## The id a builder's file gets: from its name when that gives one long enough,
## else from the handle, the system and the orbit (so it is the same each time).
static func id_for(p: Dictionary) -> String:
	var lid: Dictionary = config().get("id", {})
	var from_name := CommunityNpc.slug(str(p.get("name", "")))
	if from_name.length() >= int(lid.get("min", 3)):
		return from_name
	return CommunityNpc.slug("%s %s %d" % [str(p.get("author", "")), str(p.get("system", "")), int(p.get("orbit", 0))])


## The planet files already in (their ids are taken), but not this planet sent
## before (the same id, system and orbit). `files`: load_files(), read once.
static func others_of(p: Dictionary, files = null) -> Array:
	var list: Array = files if files != null else load_files()
	return list.map(func(e): return e.data).filter(func(d): return not (str(d.get("id", "")) == str(p.get("id", ""))
		and str(d.get("system", "")) == str(p.get("system", "")) and int(d.get("orbit", 0)) == int(p.get("orbit", 0))))


## The manifest's planet ids (a player's id may not be one of them).
static func authored(cc = null) -> Array:
	var c = cc if cc != null else load("res://src/systems/dataload/core_content.gd").shared()
	return c.planets.keys().filter(func(k): return not bool(c.planets[k].get("community", false)))


## The file as it goes in the repo: the fields in KEYS order, whole numbers as
## whole numbers, two-space indents.
static func to_json(p: Dictionary) -> String:
	var ordered := {}
	for k in KEYS:
		if p.has(k):
			ordered[k] = p[k]
	for k in ["schema", "orbit"]:
		if ordered.has(k):
			ordered[k] = int(ordered[k])
	if ordered.get("town") is Dictionary:
		var t: Dictionary = (ordered.town as Dictionary).duplicate()
		for k in ["size", "seed"]:
			if t.has(k):
				t[k] = int(t[k])
		ordered["town"] = t
	if ordered.get("look") is Dictionary and (ordered.look as Dictionary).has("bands"):
		var l: Dictionary = (ordered.look as Dictionary).duplicate()
		l["bands"] = int(l.bands)
		ordered["look"] = l
	return JSON.stringify(ordered, "  ", false) + "\n"


static func repo_path(p: Dictionary) -> String:
	return "%s/%s.json" % [str(builder().get("repo_folder", "content/community/planets")), str(p.get("id", ""))]


## Write the file where the player can find it: the Desktop (or the builder's
## export_dir). Returns the path written, "" if it could not be.
static func export_file(p: Dictionary) -> String:
	var where := str(builder().get("export_dir", "desktop"))
	var dir := OS.get_system_dir(OS.SYSTEM_DIR_DESKTOP) if where == "desktop" else ProjectSettings.globalize_path(where)
	if dir == "" or not DirAccess.dir_exists_absolute(dir):
		dir = ProjectSettings.globalize_path(drafts_dir().get_base_dir())
		DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join(str(p.get("id", "planet")) + ".json")
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(to_json(p))
	f.close()
	return path


# ------------------------------------------------------------------ drafts

static func drafts_dir() -> String:
	return str(builder().get("drafts", "user://community_planets/drafts"))


## The draft kept for an orbit: "<system>_<orbit>.json", so coming back to the
## same orbit carries on where you left off.
static func draft_path(system: String, orbit: int) -> String:
	return drafts_dir().path_join("%s_%d.json" % [system, orbit])


static func save_draft(p: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(drafts_dir())
	var f := FileAccess.open(draft_path(str(p.get("system", "")), int(p.get("orbit", 0))), FileAccess.WRITE)
	if f != null:
		f.store_string(to_json(p))


static func load_draft(system: String, orbit: int) -> Dictionary:
	return _read(draft_path(system, orbit))


static func has_draft(system: String, orbit: int) -> bool:
	return FileAccess.file_exists(draft_path(system, orbit))


## What the builder opens on at an orbit: its draft, else a blank with the handle
## the player last typed.
static func open_draft(system: String, orbit: int) -> Dictionary:
	var d := load_draft(system, orbit)
	if d.is_empty() or str(d.get("system", "")) != system or int(d.get("orbit", 0)) != orbit:
		d = blank(system, orbit, CommunityNpc.saved_author())
	return d


# ------------------------------------------------------------------ send (issue #1193)

## community.json "planets" "send": the sheet, the pictures, the title.
static func send_cfg() -> Dictionary:
	return config().get("send", {})


## The planet's name as players see it: its own, else the name engine's.
static func display_name(p: Dictionary) -> String:
	var nm := str(p.get("name", "")).strip_edges()
	if nm != "":
		return nm
	var id := str(p.get("id", ""))
	var given := WorldState.names.name_for("planet", "planet:" + id) if id != "" else ""
	return given if given != "" else id.capitalize()


## "Red desert world", as the builder names the kind.
static func type_label(p: Dictionary) -> String:
	var type := str(p.get("type", ""))
	return str(builder().get("type_labels", {}).get(type, type.capitalize()))


## The pull request's label: "Ember Hollow, red desert world (<system>, orbit 3)".
static func send_label(p: Dictionary) -> String:
	return str(send_cfg().get("title", "{name}, {kind} ({system}, orbit {orbit})")) \
		.replace("{name}", display_name(p)).replace("{kind}", type_label(p).to_lower()) \
		.replace("{system}", PlanetGen.system_label(str(p.get("system", "")))).replace("{orbit}", str(int(p.get("orbit", 0))))


## The pictures a send takes, in order ("orbit", "town").
static func stills() -> Array:
	return send_cfg().get("stills", ["orbit", "town"])


## Where picture `which` goes in the repo: docs/community/planets/<id>_<which>.png.
static func still_path(p: Dictionary, which: String) -> String:
	return "%s/%s_%s.png" % [str(send_cfg().get("still_folder", "docs/community/planets")), str(p.get("id", "")), which]


## One planet's pull request: its file and the pictures taken ({ which: PNG
## bytes }; an empty one, as when headless, is left out and the sheet says so).
static func submission(p: Dictionary, pictures: Dictionary = {}) -> Dictionary:
	var files: Array = [{ "path": repo_path(p), "text": to_json(p) }]
	var shown: Array = []
	for which in stills():
		var png = pictures.get(which, PackedByteArray())
		if png is PackedByteArray and not (png as PackedByteArray).is_empty():
			files.append({ "path": still_path(p, str(which)), "bytes": png })
			shown.append(str(which))
	return CommunitySubmission.make("planet", str(p.get("id", "")), send_label(p), files, pr_body(p, shown))


## The pull request's body, a planet sheet the reviewer reads without opening the
## file: content/core/flow/community_planet_sheet.md filled from it. `shown`: the
## pictures in the pull request (their links are filled in once the commit is
## made: CommunitySubmission's {fork} and {commit}).
static func pr_body(p: Dictionary, shown: Array = []) -> String:
	var t := template()
	var b := builder()
	var sc := send_cfg()
	var town: Dictionary = p.get("town", {}) if p.get("town") is Dictionary else {}
	var tk: Dictionary = t.get("town_kinds", {}).get(str(town.get("kind", "")), {})
	var can: Dictionary = p.get("cantina", {}) if p.get("cantina") is Dictionary else {}
	var look: Dictionary = p.get("look", {}) if p.get("look") is Dictionary else {}
	var who := display_name(p)
	var club := "none"
	if bool(can.get("club", false)):
		club = "%s, %s" % [str(t.get("acts", {}).get(str(can.get("act", "")), {}).get("label", can.get("act", ""))),
			str(b.get("mix_labels", {}).get(str(can.get("mix", "")), can.get("mix", ""))).to_lower()]
	var colours := "its usual colours"
	if look.has("color"):
		colours = ("%s with %s" % [str(look.color), str(look.dark)]) if look.has("dark") else str(look.color)
	if float(look.get("bands", 0.0)) > 0.0:
		colours += ", %d bands" % int(look.bands)
	if bool(look.get("ring", false)):
		colours += ", a ring"
	var pic := func(which: String, alt: String) -> String:
		return ("![%s](https://raw.githubusercontent.com/{fork}/{commit}/%s)" % [alt, still_path(p, which)]) if shown.has(which) \
			else "_No picture: the game could not take one._"
	var nm := str(p.get("name", "")).strip_edges()
	var ctx := {
		"who": who, "author": str(p.get("author", "")), "id": str(p.get("id", "")), "file": repo_path(p),
		"system": PlanetGen.system_label(str(p.get("system", ""))), "orbit": str(int(p.get("orbit", 0))),
		"kind": type_label(p), "kind_lower": type_label(p).to_lower(), "look": colours,
		"name": nm if nm != "" else "none: the name engine names it (%s in the sender's game)" % who,
		"town_kind": str(tk.get("label", town.get("kind", ""))),
		"town_size": ("%d of %d" % [int(town.get("size", 0)), int(config().get("town_size", {}).get("max", 50))]) if bool(tk.get("sized", false)) else "one size",
		"town_style": str(town.get("style", "")), "seed": str(int(town.get("seed", 0))),
		"mountains": str(sc.get("mountains", {}).get(str(p.get("mountains", "")), p.get("mountains", ""))),
		"club": club, "owner": str(b.get("owner_labels", {}).get(str(can.get("owner_look", "")), can.get("owner_look", ""))),
		"places": places_text(p),
		"picture_orbit": pic.call("orbit", "%s from orbit" % who),
		"picture_town": pic.call("town", "The town on %s" % who),
	}
	var sheet := FileAccess.get_file_as_string(str(sc.get("sheet", "res://content/core/flow/community_planet_sheet.md")))
	return CommunityNpc.fill(sheet, ctx)


## The camps and posts the file holds, with their counts ("2 camps, 1 posts"), or
## "none". A place kind's value is a count, a list, or a block with a "count".
static func places_text(p: Dictionary) -> String:
	var places = p.get("places", {})
	if not (places is Dictionary):
		return "none"
	var words: Dictionary = send_cfg().get("places", {})
	var out: PackedStringArray = []
	var keys: Array = (places as Dictionary).keys()
	keys.sort()
	for k in keys:
		var v = places[k]
		var n := 0
		if v is int or v is float:
			n = int(v)
		elif v is Array:
			n = (v as Array).size()
		elif v is Dictionary:
			n = int((v as Dictionary).get("count", (v as Dictionary).size()))
		if n > 0:
			out.append("%d %s" % [n, str(words.get(k, str(k).replace("_", " ")))])
	return ", ".join(out) if not out.is_empty() else "none"


## After a send: the pull request in Settings > Community > My submissions
## (CommunityMine). The planet itself goes in your game with Try it.
static func record_sent(p: Dictionary, url: String, number: int = 0) -> void:
	CommunityMine.record("planet", str(p.get("id", "")), display_name(p),
		"%s, orbit %d" % [PlanetGen.system_label(str(p.get("system", ""))), int(p.get("orbit", 0))], url, number)
