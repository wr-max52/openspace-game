class_name CommunityNpc
extends RefCounted
## Issue #147: player-made stall keepers. Each is one small file in
## content/community/npcs/<id>.json, made in the NPC builder (CommunityNpcPanel)
## and sent in as a pull request, so two of them never touch the same file.
##
## A file holds only what the player picks (see `blank`). At load it is built
## into a full NpcBrain card from content/core/npcs/community_card_template.json
## (`card`): the template owns the rules, the tools (talk only: no jobs, items or
## drinks), what they hear (the market) and the canned lines, so a file can never
## loosen them. The town briefing tells them where they are, like the fence.
##
## Where they stand: a marker with the merchant profile (local_merchant) and no
## vendor of its own is a free stall (`free_stalls`). Each NPC asks for one; two
## asking for the same stall are settled by id, and the later goes to the first
## stall left (`assign`). The same answer on every machine.
##
## Issue #1182: a second kind of spot, a regular at the cantina's bar. The file
## says which (schema 2 "spot"; a schema 1 file is a stall keeper). community.json
## "spots" says, for each kind, the field naming its place ("stall", "seat"), where
## the free places come from (`free_places`: the market's stalls, the bar's
## `seats`), which part of the card template it is built from and which builder
## fields only it has (the stall's wares). `assign` settles each kind on its own.
##
## Settings: content/core/flow/community.json. Checked by
## tests/test_community_npc.gut.gd on every file in the folder.

const CONFIG_PATH := "res://content/core/flow/community.json"
const TEMPLATE_PATH := "res://content/core/npcs/community_card_template.json"
const VOICES_PATH := "res://content/core/npcs/voice_library.json"
const BLOCKLIST_PATH := "res://content/core/llm/ip_blocklist.json"
const CORE := "res://content/core/"
const CARD_PREFIX := "community_"
const DRAFT_PREFIX := "community_draft_"
const KEYS := ["schema", "spot", "id", "author", "town", "stall", "seat", "wares", "name", "label", "look", "voice", "temperament",
	"sentences", "side", "identity", "backstory", "speech", "knows", "secret", "greetings", "lines"]

static var _cfg: Dictionary = {}
static var _tpl: Dictionary = {}
static var _block: Dictionary = {}
static var _voices: Array = []
static var _known: Dictionary = {}      ## knowable id -> their name ("Oda Vell")
static var _towns: Dictionary = {}      ## issue #1181: town id -> planet id
static var _core_names: Array = []


# ------------------------------------------------------------------ data

static func config() -> Dictionary:
	if _cfg.is_empty():
		_cfg = _read(CONFIG_PATH)
	return _cfg


static func template() -> Dictionary:
	if _tpl.is_empty():
		_tpl = _read(TEMPLATE_PATH)
	return _tpl


static func limit(key: String) -> Dictionary:
	return config().get("limits", {}).get(key, {})


## The voices a stall keeper can have (voice_library.json).
static func voices() -> Array:
	if _voices.is_empty():
		_voices = (_read(VOICES_PATH).get("voices", {}) as Dictionary).keys()
		_voices.sort()
	return _voices


## Who they can say they know: { id: name }, the names from those characters' own cards.
## Issue #1181: off the home planet (`town` another planet's), only that planet's own
## cantina owner, by her own name.
static func knowable(town: String = "") -> Dictionary:
	var pid := planet_of_town(town)
	if pid != "" and pid != PlanetGen.home_id():
		return { "cantina_owner": owner_name(pid) }
	if _known.is_empty():
		var k: Dictionary = template().get("knowable", {})
		for id in k:
			var c := _read(CORE + str(k[id]))
			_known[id] = str(c.get("name", c.get("label", id)))
	return _known


## Issue #1181: the name of `planet_id`'s own cantina owner (PlanetOwner's: her
## first name and the surname the name book gives that planet).
static func owner_name(planet_id: String) -> String:
	var first := str(_read(PlanetOwner.CFG).get("first_name", "Oda"))
	return "%s %s" % [first, PlanetOwner.surname_for(planet_id, WorldState.names, str(_read(PlanetOwner.CFG).get("name_kind", "person_drift")))]


## Issue #1181: { town id: planet id } for every planet with a town (not open space
## or a sun): the planet file's "town", else "<id>_town", as PlanetGen names it.
static func town_map() -> Dictionary:
	if _towns.is_empty():
		var cc = load("res://src/systems/dataload/core_content.gd").shared()
		for id in cc.planets:
			var cfg: Dictionary = cc.planets[id]
			if PlanetGen.is_open_space(str(id)) or str(cfg.get("type", "")) == "sun":
				continue
			_towns[str(cfg.get("town", str(id) + "_town"))] = str(id)
	return _towns


static func planet_of_town(town: String) -> String:
	return str(town_map().get(town, "")) if town != "" else ""


## The towns with stalls to claim: community.json "towns", where "*" is every
## planet's town (a new planet joins by default), less "towns_except".
static func towns() -> Array:
	var list: Array = config().get("towns", [])
	if not list.has("*"):
		return list
	var except: Array = config().get("towns_except", [])
	return town_map().keys().filter(func(t): return not except.has(t))


## Every authored character's name, which no stall keeper may take.
static func core_names() -> Array:
	if _core_names.is_empty():
		for f in DirAccess.get_files_at(CORE + "npcs"):
			if f.ends_with("_card.json"):
				var c := _read(CORE + "npcs/" + f)
				if str(c.get("name", "")) != "":
					_core_names.append(str(c.name))
	return _core_names


## A new file for the place `place` (a stall, or issue #1182 a seat at the bar:
## `kind`) in `town`, filled with defaults the player edits.
static func blank(town: String, place: String, author: String = "", kind: String = "stall") -> Dictionary:
	var look: Dictionary = config().get("look", {})
	var n := {
		"schema": int(config().get("schema", 1)),
		"spot": kind,
		"id": "",
		"author": author,
		"town": town,
		place_key(kind): place,
		"name": "",
		"label": "",
		"look": { "head": "local", "torso": "local", "legs": "local",
			"height": float(look.get("height", {}).get("default", 1.72)),
			"build": float(look.get("build", {}).get("default", 1.0)) },
		"voice": str(config().get("default_voice", "man_casual")),
		"temperament": "friendly",
		"sentences": 2,
		"side": "neutral",
		"identity": "",
		"backstory": "",
		"speech": [],
		"knows": {},
		"secret": "",
		"greetings": { "stranger": [], "regular": [] },
		"lines": { "small_talk": [], "bye": [] },
	}
	if has_field(kind, "wares"):
		n["wares"] = "pottery"
	return n


# ------------------------------------------------------------------ spots (issue #1182)

## community.json "spots": { kind: its row }.
static func spots() -> Dictionary:
	var out := {}
	var all: Dictionary = config().get("spots", {})
	for k in all:
		if all[k] is Dictionary:
			out[k] = all[k]
	return out


static func spot(kind: String) -> Dictionary:
	return spots().get(kind, {})


## The kind of spot a file asks for: its "spot"; a schema 1 file is a stall keeper.
static func spot_of(npc: Dictionary) -> String:
	return str(npc.get("spot", "stall")) if int(npc.get("schema", 1)) >= 2 else "stall"


## The file's field naming the place a kind asks for ("stall", "seat").
static func place_key(kind: String) -> String:
	return str(spot(kind).get("place", "stall"))


## The place a file asks for (its stall, or its seat at the bar).
static func place_of(npc: Dictionary) -> String:
	return str(npc.get(place_key(spot_of(npc)), ""))


static func has_field(kind: String, field: String) -> bool:
	return (spot(kind).get("fields", []) as Array).has(field)


## What the game calls one of a kind ("stall keeper", "regular").
static func title(kind: String) -> String:
	return str(spot(kind).get("title", "stall keeper"))


## How the builder and the sheet name a file's place: "stall 7 in the market".
static func place_name(npc: Dictionary) -> String:
	var row := spot(spot_of(npc))
	var n := place_of(npc).get_slice("_", 1)
	return str(row.get("place_name", "{n}")).replace("{n}", n) if n != "" else str(row.get("place_none", "a market stall"))


## The file's id from a name (or label): lower case, letters, digits and _.
static func slug(text: String) -> String:
	var out := ""
	for ch in text.to_lower().strip_edges():
		var c := ch.unicode_at(0)
		if (c >= 97 and c <= 122) or (c >= 48 and c <= 57):
			out += ch
		elif not out.ends_with("_") and out != "":
			out += "_"
	return out.trim_suffix("_").left(int(limit("id").get("max", 40)))


## Every file in the folder, sorted by id: [{ file, data }]. A file that does not
## parse comes back with data {} (the test names it).
static func load_files(folder: String = "") -> Array:
	var dir := folder if folder != "" else str(config().get("folder", "res://content/community/npcs"))
	var out: Array = []
	if not DirAccess.dir_exists_absolute(dir):
		return out
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".json"):
			out.append({ "file": f, "data": _read(dir.path_join(f)) })
	out.sort_custom(func(a, b): return str(a.data.get("id", a.file)) < str(b.data.get("id", b.file)))
	return out


## The valid NPCs whose town is `location` (a broken file is skipped, with a warning).
## Issue #1179: then this player's own (CommunityMine, "npcs"), marked "_mine" in
## memory, unless a shipped file has the same id (the shipped one wins) or this is
## a LAN world (the others may not have the file). `folder` set: that folder only.
static func in_town(location: String, folder: String = "") -> Array:
	var out: Array = []
	var seen: Array = []
	for e in load_files(folder):
		var d: Dictionary = e.data
		if str(d.get("town", "")) != location:
			continue
		var errs := validate(d, seen)
		if not errs.is_empty():
			push_warning("CommunityNpc: %s skipped: %s" % [e.file, errs[0].text])
			continue
		seen.append(d)
		out.append(d)
	if folder != "" or NetSession.active():
		return out
	var shipped_ids := load_files().map(func(e): return str(e.data.get("id", "")))
	for e in load_files(mine_dir()):
		var d: Dictionary = e.data
		if str(d.get("town", "")) != location or shipped_ids.has(str(d.get("id", ""))):
			continue
		if not validate(d, seen).is_empty():
			continue
		d["_mine"] = true
		seen.append(d)
		out.append(d)
	return out


## Issue #1179: the folder of this player's own stall keepers.
static func mine_dir() -> String:
	return CommunityMine.dir("npcs")


## Issue #1179: what is wrong with each of this player's own files (a later build
## may have tightened a limit): { file: reason }. Shipped ids are not wrong: theirs
## shipped and the copy steps aside.
static func mine_problems() -> Dictionary:
	var out := {}
	var shipped := load_files().map(func(e): return e.data)
	var shipped_ids := shipped.map(func(d): return str(d.get("id", "")))
	for e in load_files(mine_dir()):
		if shipped_ids.has(str(e.data.get("id", ""))):
			continue
		var errs := validate(e.data, shipped)
		if not errs.is_empty():
			out[str(e.file)] = str(errs[0].text)
	return out


## Issue #1179: keep a stall keeper you sent in your own game, and note its pull
## request in My submissions.
static func keep_mine(npc: Dictionary, url: String, number: int = 0) -> void:
	CommunityMine.keep("npcs", str(npc.get("id", "")) + ".json", to_json(npc))
	var n := place_of(npc).get_slice("_", 1)
	CommunityMine.record("npc", str(npc.get("id", "")), display_name(npc),
		("%s, %s" % [place_name(npc), str(npc.get("town", ""))]) if n != "" else str(npc.get("town", "")), url, number)


# ------------------------------------------------------------------ stalls

## The town's free stalls, in the town's own marker order: markers with the
## merchant profile that no vendor of `location` (or the droid merchant) uses.
## None in a town not in community.json "towns".
static func free_stalls(town, location: String, content = null) -> Array:
	if not towns().has(location):
		return []
	var profile := str(config().get("merchant_profile", "local_merchant"))
	# Issue #1181: each planet has its own merchant (red_local_merchant...), and only
	# the market's own stalls (vendor_N), not a club's or a dome's stall.
	var marker_re := RegEx.create_from_string(str(config().get("stall_markers", "^vendor_[0-9]+$")))
	var used := {}
	if content != null:
		for v in content.vendors_in(location):
			used[str(v.get("marker", ""))] = true
	for key in ["vendor", "club_vendor"]:
		var dv: Dictionary = DroidRoster.config().get(key, {})
		if not dv.is_empty():
			used[str(dv.get("marker", ""))] = true
	var out: Array = []
	for m in town.markers():
		var so := str(m.get("soldier", ""))
		if (so == profile or so.ends_with("_" + profile)) and marker_re.search(str(m.id)) != null and not used.has(str(m.id)):
			out.append(str(m.id))
	return out


## Issue #1182: the free places of a kind of spot in a town, in order: the
## market's free stalls, or the bar's seats.
static func free_places(kind: String, town, location: String, content = null) -> Array:
	match str(spot(kind).get("from", "")):
		"market":
			return free_stalls(town, location, content)
		"bar":
			return seats(town, location).map(func(s): return str(s.id))
	return []


## Issue #1182: the regulars' places at the town's bar: [{ id, pos, face }] (town
## space, on the floor), the first spots.cantina "count" that are clear, in order
## along the bar. A place is a gap between two of the bar's stools (CantinaDressing
## sets them), out of the way of everyone the town already puts there: its
## patrons, band, dancer and club crowd, the owner and bar_front, the door, the
## walk routes, the stage and the tables (the "clear" distances). Its id is
## "bar_<gap>", the gap's number along the whole bar, so the same town data gives
## the same places on every machine. None in a town not in "towns" or with no bar.
static func seats(town, location: String) -> Array:
	var row := spot("cantina")
	if town == null or row.is_empty() or not towns().has(location) or not town.has_method("get_box"):
		return []
	var counter: Dictionary = town.get_box(str(row.get("counter", "bar_counter")))
	if counter.is_empty():
		return []
	# Issue #1224: a cantina built to a plan says where its regulars stand (its
	# "bar_seat_N" markers, in order): its bar may be round, or up a tower.
	var planned: Array = []
	for m in town.markers():
		if str(m.get("id", "")).begins_with("bar_seat_") and planned.size() < int(row.get("count", 3)):
			var at: Array = m.pos
			var to: Array = m.get("face", m.pos)
			planned.append({ "id": "bar_%d" % (planned.size() + 1), "pos": Vector3(float(at[0]), float(at[1]), float(at[2])),
				"face": Vector3(float(to[0]), float(to[1]), float(to[2])) })
	if not planned.is_empty():
		return planned
	var out_m := float(row.get("out_m", CantinaDressing.STOOL_OUT))
	var gaps: Array = []             # [where they stand, the point on the counter they face]
	if counter.has("arc"):
		var a: Dictionary = counter.arc
		var arc := { "c": _xz(a.c), "r": float(a.r), "back": _xz(a.back) }
		var half := deg_to_rad(float(a.half_deg))
		var hd := float(a.get("depth", 1.2)) * 0.5
		var n := CantinaDressing.arc_stools(float(a.r), hd, half)
		for i in range(1, n):
			var ang := lerpf(-half, half, float(i) / n)
			gaps.append([TownGen.bar_point(arc, ang, hd + out_m), TownGen.bar_point(arc, ang, 0.0)])
	else:
		var frame := CantinaDressing.bar_frame(counter)
		var lc := CantinaDressing.local_counter(counter)
		var zs := CantinaDressing.stool_zs(lc[0], lc[1])
		zs.sort()
		for i in range(1, zs.size()):
			var z := (float(zs[i - 1]) + float(zs[i])) * 0.5
			var p: Vector3 = frame * Vector3((lc[1] as Vector3).x + out_m, 0.0, z)
			var f: Vector3 = frame * Vector3((lc[0] as Vector3).x, 0.0, z)
			gaps.append([Vector2(p.x, p.z), Vector2(f.x, f.z)])
	var clear: Dictionary = row.get("clear", {})
	var people := float(clear.get("people", 1.2))
	var walks := float(clear.get("walks", 1.0))
	var boxes := float(clear.get("boxes", 0.9))
	var kinds: Array = row.get("box_kinds", ["cover"])
	var wide: Dictionary = clear.get("markers", {})
	var taken: Array = []            # everyone and everything the town already puts here: [point, how far to keep]
	for m in town.markers():
		var q := _xz(m.get("pos", []))
		if q != Vector2.INF:
			taken.append([q, float(wide.get(str(m.get("id", "")), people))])
	var segs: Array = []
	if town.has_method("routes"):
		for r in town.routes():
			var pts: Array = r.get("points", [])
			for i in range(pts.size() - 1):
				segs.append([_xz(pts[i]), _xz(pts[i + 1])])
	var rects: Array = []
	if town.has_method("boxes"):
		for b in town.boxes():
			if kinds.has(str(b.get("kind", ""))):
				rects.append(Rect2(float(b.min[0]), float(b.min[2]), float(b.max[0]) - float(b.min[0]), float(b.max[2]) - float(b.min[2])))
	var out: Array = []
	var want := int(row.get("count", 3))
	for i in gaps.size():
		if out.size() >= want:
			break
		var p: Vector2 = gaps[i][0]
		if _clear_of(p, taken, segs, rects, walks, boxes):
			var f: Vector2 = gaps[i][1]
			out.append({ "id": "bar_%d" % (i + 1), "pos": Vector3(p.x, 0.0, p.y), "face": Vector3(f.x, 0.0, f.y) })
	return out


static func _clear_of(p: Vector2, taken: Array, segs: Array, rects: Array, walks: float, boxes: float) -> bool:
	for q in taken:
		if p.distance_to(q[0]) < float(q[1]):
			return false
	for sg in segs:
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, sg[0], sg[1])) < walks:
			return false
	for rc in rects:
		var c := Vector2(clampf(p.x, rc.position.x, rc.end.x), clampf(p.y, rc.position.y, rc.end.y))
		if p.distance_to(c) < boxes:
			return false
	return true


## [x, y, z] (or [x, z]) as a point on the floor; INF for anything else.
static func _xz(a) -> Vector2:
	if a is Array and a.size() >= 3:
		return Vector2(float(a[0]), float(a[2]))
	if a is Array and a.size() == 2:
		return Vector2(float(a[0]), float(a[1]))
	return Vector2.INF


## Who keeps which place: { place: npc }. Only the files of `kind` (issue #1182:
## a regular never takes a stall). Each in id order (shipped before this
## player's own, issue #1179) takes the place it asks
## for if it is still free; the rest then take the first free places in order. More
## NPCs than places: the last ones (by id) wait for one.
static func assign(npcs: Array, stalls: Array, kind: String = "stall") -> Dictionary:
	var list := npcs.filter(func(n): return spot_of(n) == kind)
	# Issue #1179: the shipped keepers settle first, everywhere the same; this
	# player's own (_mine) then take what is left and never move a shipped one.
	list.sort_custom(func(a, b):
		var ma := bool(a.get("_mine", false))
		var mb := bool(b.get("_mine", false))
		if ma != mb:
			return mb
		return str(a.get("id", "")) < str(b.get("id", "")))
	var out := {}
	var waiting: Array = []
	for n in list:
		var want := place_of(n)
		if stalls.has(want) and not out.has(want):
			out[want] = n
		else:
			waiting.append(n)
	for n in waiting:
		for s in stalls:
			if not out.has(s):
				out[s] = n
				break
	return out


# ------------------------------------------------------------------ the card

## The id their brain, memory and transcripts go by.
static func card_id(npc: Dictionary, draft: bool = false) -> String:
	return (DRAFT_PREFIX if draft else CARD_PREFIX) + str(npc.get("id", ""))


## What the prompt and the chat box call them: their name, or "The <label>".
static func display_name(npc: Dictionary) -> String:
	var n := str(npc.get("name", "")).strip_edges()
	return n if n != "" else "The " + str(npc.get("label", "stall keeper")).strip_edges()


## Issue #1180: who made them, the line under their name on the chat card only
## (community.json "credit": "Community Built: @<author>"). "" with no author: the
## game's own characters' cards have none, and neither does a draft left blank.
static func credit(npc: Dictionary) -> String:
	var who := str(npc.get("author", "")).strip_edges()
	return str(config().get("credit", "Community Built: @%s")) % who if who != "" else ""


## Issue #1180: where clicking the credit goes, the author's GitHub page
## (community.json "credit_url"). "" with no author.
static func credit_url(npc: Dictionary) -> String:
	var who := str(npc.get("author", "")).strip_edges()
	return str(config().get("credit_url", "https://github.com/%s")) % who.uri_encode() if who != "" else ""


## The full NpcBrain card. `draft`: a try-out in the builder (its own id).
static func card(npc: Dictionary, draft: bool = false) -> Dictionary:
	var t := card_part(spot_of(npc))
	var name := display_name(npc)
	var label := str(npc.get("label", "")).strip_edges()
	var wares := str(t.get("wares", {}).get(str(npc.get("wares", "")), "goods"))
	var sentences := str(t.get("sentences", {}).get(str(clampi(int(npc.get("sentences", 2)), 1, 3)), "two sentences"))
	# Issue #1181: where they are. Off the home planet, a town on that kind of world.
	var pid := planet_of_town(str(npc.get("town", "")))
	var away := pid != "" and pid != PlanetGen.home_id()
	var where := str(t.get("where_home", "a frontier desert spaceport"))
	if away:
		var kind := str(PlanetGen.types().get("types", {}).get(str(load("res://src/systems/dataload/core_content.gd").shared().planets.get(pid, {}).get("type", "")), {}).get("label", "world"))
		where = str(t.get("where_away", "a frontier town on a {kind}")).replace("{kind}", kind.to_lower())
	var ctx := { "name": name, "label": label, "wares": wares, "sentences": sentences, "where": where }
	var temper: Dictionary = t.get("temperaments", {}).get(str(npc.get("temperament", "")), {})
	var voice: Array = []
	for l in npc.get("speech", []):
		voice.append(str(l))
	for l in temper.get("voice", []):
		voice.append(str(l))
	if str(npc.get("name", "")).strip_edges() == "":
		voice.append("You never give your name. People call you by your trade.")
	voice.append(fill("Keep 'say' to {sentences} at most.", ctx))
	var rules: Array = []
	for r in t.get("rules", []):
		rules.append(fill(str(r), ctx))
	rules.insert(rules.size() - 1, fill(str(t.get("stall_rule", "")), ctx))     # a regular's own rule (card_part)
	var people: PackedStringArray = []
	var known := knowable(str(npc.get("town", "")))
	var knows: Dictionary = npc.get("knows", {})
	for id in known:
		if knows.has(id) and str(knows[id]).strip_edges() != "":
			people.append("%s: %s" % [known[id], str(knows[id]).strip_edges()])
	var actions: Array = (t.get("actions", []) as Array).duplicate()
	var secrets: Array = []
	if str(npc.get("secret", "")).strip_edges() != "":
		secrets.append({ "id": "s_" + card_id(npc, draft), "tier": "trusted", "text": str(npc.secret).strip_edges() })
		actions.insert(1, str(t.get("secret_action", "hint_secret")))
	var g: Dictionary = npc.get("greetings", {})
	var stranger: Array = _lines(g.get("stranger", []))
	if stranger.is_empty():
		stranger = (t.get("greetings_fallback", ["Yes?"]) as Array).duplicate()
	var regular: Array = _lines(g.get("regular", []))
	if regular.is_empty():
		regular = stranger
	var lines: Dictionary = npc.get("lines", {})
	var canned: Dictionary = (t.get("canned", {}) as Dictionary).duplicate(true)
	var fallback: Dictionary = t.get("lines_fallback", {})
	for k in [["default", "small_talk"], ["bye", "bye"]]:
		var got := _lines(lines.get(k[1], []))
		canned[k[0]] = got if not got.is_empty() else (fallback.get(k[1], ["Mm."]) as Array).duplicate()
	var identity := fill(str(t.get("identity", "")), ctx) + " " + str(npc.get("identity", "")).strip_edges()
	var c := {
		"id": card_id(npc, draft),
		"name": name,
		"label": label if label != "" else name,
		"note": "Community NPC (issue #147) by %s: content/community/npcs/%s.json, built by src/systems/npc/community_npc.gd from community_card_template.json." % [str(npc.get("author", "")), str(npc.get("id", ""))],
		"community": true,
		"temperature": float(temper.get("temperature", 0.7)),
		"hears": (t.get("hears", ["market"]) as Array).duplicate(),
		"voice_profile": str(npc.get("voice", config().get("default_voice", "man_casual"))),
		"actions": actions,
		"place": str(t.get("place", "")),
		"identity": identity.strip_edges(),
		"backstory": str(npc.get("backstory", "")).strip_edges(),
		"voice": voice,
		"neutrality": str(t.get("sides", {}).get(str(npc.get("side", "")), {}).get("text", "")),
		"rules": rules,
		"secrets": secrets,
		"greetings": { "stranger": stranger, "regular": regular, "trusted": regular, "confidant": regular },
		"canned": canned,
		"meta_deflections": (t.get("meta_deflections", []) as Array).duplicate(),
		"hostile_words": (t.get("hostile_words", []) as Array).duplicate(),
		"topic_words": (t.get("topic_words", {}) as Dictionary).duplicate(true),
		"mood_rules": (t.get("mood_rules", []) as Array).duplicate(true),
	}
	if not people.is_empty():
		c["people"] = ". ".join(people) + "."
	if away:
		# Issue #1181: their own planet's town in the briefing (its owner's THE TOWN,
		# as she has it), none of the home port's landmarks, flags or weather.
		var planet := PlanetGen.build(pid)
		if not planet.is_empty():
			c["world_text"] = (PlanetOwner.card(planet).get("world_text", {}) as Dictionary).duplicate(true)
	return c


## Issue #1182: the card template for a kind of spot: the template, with the part
## community.json names for it (template "parts") over the top. A part's "rule"
## takes the place of "stall_rule"; a regular has no wares.
static func card_part(kind: String) -> Dictionary:
	var t := template()
	var part_id := str(spot(kind).get("card", ""))
	if part_id == "":
		return t
	var part: Dictionary = t.get("parts", {}).get(part_id, {})
	var out := t.duplicate(true)
	out.erase("parts")
	out.erase("wares")
	for k in part:
		out["stall_rule" if k == "rule" else k] = part[k]
	return out


static func fill(text: String, ctx: Dictionary) -> String:
	var out := text
	for k in ctx:
		out = out.replace("{%s}" % k, str(ctx[k]))
	return out


static func _lines(a) -> Array:
	var out: Array = []
	if a is Array:
		for l in a:
			if str(l).strip_edges() != "":
				out.append(str(l).strip_edges())
	return out


# ------------------------------------------------------------------ the body

## The kit pieces a stall keeper may wear: the player's builder's catalog, only
## the pieces community.json allows. { part: { piece: [colour, ...] } }
static func look_catalog() -> Dictionary:
	var allow: Array = config().get("look", {}).get("pieces", [])
	var out := {}
	var cat := PlayerOutfit.catalog()
	for part in PlayerOutfit.PARTS:
		var pieces := {}
		for piece in cat.get(part, {}):
			if allow.has(piece):
				pieces[piece] = cat[part][piece]
		out[part] = pieces
	return out


## The outfit for CharacterKit: { head, torso, legs } as "<piece>[:<colour>]".
static func outfit(npc: Dictionary) -> Dictionary:
	var look: Dictionary = npc.get("look", {})
	var o := {}
	for part in PlayerOutfit.PARTS:
		if str(look.get(part, "")) != "":
			o[part] = str(look[part])
	return o


## Their soldier profile: the merchant's, in their outfit (their size is set once
## the body stands: NpcBody.set_look_scale(scale_of)).
static func soldier(base: Dictionary, npc: Dictionary) -> Dictionary:
	var s := base.duplicate(true)
	s["archetype"] = str(config().get("look", {}).get("archetype", "local"))
	s["outfit"] = outfit(npc)
	return s


static func height(npc: Dictionary) -> float:
	var h: Dictionary = config().get("look", {}).get("height", {})
	return clampf(float(npc.get("look", {}).get("height", h.get("default", 1.72))), float(h.get("min", 1.6)), float(h.get("max", 1.9)))


static func build(npc: Dictionary) -> float:
	var b: Dictionary = config().get("look", {}).get("build", {})
	return clampf(float(npc.get("look", {}).get("build", b.get("default", 1.0))), float(b.get("min", 0.9)), float(b.get("max", 1.15)))


## Their look's size: height over the local body's, widened or slimmed by build.
static func scale_of(npc: Dictionary) -> Vector3:
	var y := height(npc) / float(config().get("base_height", 1.72))
	var k := build(npc)
	return Vector3(y * k, y, y * k)


# ------------------------------------------------------------------ checks

## Everything wrong with a file, in the builder's order: [{ field, text }]. []
## is good to send. `others`: the NPCs already in (their names and ids are taken).
static func validate(npc: Dictionary, others: Array = []) -> Array:
	var errs: Array = []
	var add := func(field: String, text: String) -> void:
		errs.append({ "field": field, "text": text })
	var t := template()
	# Issue #1182: schema 1 (a stall keeper, no "spot") and schema 2 (says its spot) both load.
	var schema := int(npc.get("schema", 0))
	var schemas: Array = config().get("schemas", [config().get("schema", 1)])
	if not schemas.map(func(x): return int(x)).has(schema):
		add.call("schema", "Made by a different version of the builder.")
	var kind := spot_of(npc)
	if schema >= 2 and not spots().has(str(npc.get("spot", ""))):
		add.call("spot", "Pick where they are: %s." % ", ".join(PackedStringArray(spots().keys())))
		kind = "stall"
	elif schema < 2 and npc.has("spot"):
		add.call("schema", "A schema 1 file is a stall keeper and has no 'spot'.")
	var who := title(kind)
	var id := str(npc.get("id", ""))
	var lid := limit("id")
	if id.length() < int(lid.get("min", 3)) or id.length() > int(lid.get("max", 40)) or slug(id) != id:
		add.call("id", "Needs a name or label of at least 3 letters.")
	for o in others:
		if str(o.get("id", "")) == id and o != npc:
			add.call("id", "Someone else already has the id '%s'. Change the name." % id)
	_text(add, npc, "author", "Your handle", true)
	if not RegEx.create_from_string("^[A-Za-z0-9-]*$").search(str(npc.get("author", ""))):
		add.call("author", "Your handle: letters, digits and - only (your GitHub name).")
	if str(npc.get("town", "")) == "":
		add.call("town", "No town.")
	elif not towns().has(str(npc.town)):
		add.call("town", "%ss can not be in %s." % [who.left(1).to_upper() + who.substr(1), str(npc.town)])
	var pk := place_key(kind)
	if str(npc.get(pk, "")) == "":
		add.call(pk, "No %s." % pk)
	for k in spots():
		if place_key(k) != pk and npc.has(place_key(k)):
			add.call("schema", "A %s has no '%s'." % [who, place_key(k)])
	if has_field(kind, "wares"):
		if not t.get("wares", {}).has(str(npc.get("wares", ""))):
			add.call("wares", "Pick what is on the counter.")
	elif npc.has("wares"):
		add.call("wares", "A %s has nothing on a counter." % who)
	var name := str(npc.get("name", "")).strip_edges()
	if name != "":
		_text(add, npc, "name", "The name", true)
		if not RegEx.create_from_string("^[A-Za-z][A-Za-z '\\-]*$").search(name):
			add.call("name", "The name: letters, spaces, ' and - only.")
		if not name_ok(name):
			add.call("name", "That name is not allowed here. Try another.")
		for n in core_names():
			if NameEngine.normalize(n) == NameEngine.normalize(name):
				add.call("name", "%s is already someone in the game." % n)
		for o in others:
			if o != npc and NameEngine.normalize(str(o.get("name", ""))) == NameEngine.normalize(name):
				add.call("name", "Someone else is already called %s." % name)
	_text(add, npc, "label", "What people call them", true)
	if str(npc.get("label", "")) != "" and not name_ok(str(npc.label)):
		add.call("label", "That label is not allowed here. Try another.")
	var look: Dictionary = npc.get("look", {})
	var cat := look_catalog()
	for part in PlayerOutfit.PARTS:
		var pc := PlayerOutfit.split(str(look.get(part, "")))
		var pieces: Dictionary = cat.get(part, {})
		if not pieces.has(pc[0]) or (pc[1] != "" and not (pieces[pc[0]] as Array).has(pc[1])):
			add.call("look", "Pick a %s." % ("head" if part == "head" else "upper body" if part == "torso" else "lower body"))
	if not voices().has(str(npc.get("voice", ""))):
		add.call("voice", "Pick a voice.")
	if not t.get("temperaments", {}).has(str(npc.get("temperament", ""))):
		add.call("temperament", "Pick a temperament.")
	if int(npc.get("sentences", 0)) < 1 or int(npc.get("sentences", 0)) > 3:
		add.call("sentences", "They say 1, 2 or 3 sentences at a time.")
	if not t.get("sides", {}).has(str(npc.get("side", ""))):
		add.call("side", "Pick their side in the war.")
	_text(add, npc, "identity", "Who they are", true)
	_text(add, npc, "backstory", "Their backstory", false)
	_list(add, npc.get("speech", []), "speech", "How they speak")
	var knows = npc.get("knows", {})
	if not knows is Dictionary:
		add.call("knows", "Who they know is broken.")
	else:
		for k in knows:
			if not knowable(str(npc.get("town", ""))).has(k):
				add.call("knows", "They can not know '%s'." % k)
			elif str(knows[k]).length() > int(limit("knows").get("max", 140)):
				add.call("knows", "What they think of %s is too long." % knowable(str(npc.get("town", "")))[k])
	if str(npc.get("secret", "")).length() > int(limit("secret").get("max", 240)):
		add.call("secret", "The secret is too long.")
	var g: Dictionary = npc.get("greetings", {}) if npc.get("greetings", {}) is Dictionary else {}
	_list(add, g.get("stranger", []), "greetings_stranger", "Greetings for a stranger")
	_list(add, g.get("regular", []), "greetings_regular", "Greetings for a regular")
	var l: Dictionary = npc.get("lines", {}) if npc.get("lines", {}) is Dictionary else {}
	_list(add, l.get("small_talk", []), "small_talk", "Small talk")
	_list(add, l.get("bye", []), "bye", "Goodbyes")
	for k in npc:
		if not KEYS.has(k):
			add.call("schema", "Unknown field '%s'." % k)
	var hits := ip_hits(all_text(npc))
	if not hits.is_empty():
		add.call("text", "Words from another franchise are not allowed: %s." % ", ".join(PackedStringArray(hits)))
	return errs


## A text field's length (limits[field]); `need`: it may not be empty.
static func _text(add: Callable, npc: Dictionary, field: String, what: String, need: bool) -> void:
	var s := str(npc.get(field, "")).strip_edges()
	var lim := limit(field)
	var lo := int(lim.get("min", 1 if need else 0))
	if s.length() < lo:
		add.call(field, "%s: at least %d characters." % [what, lo] if lo > 1 else "%s: fill it in." % what)
	elif s.length() > int(lim.get("max", 300)):
		add.call(field, "%s: at most %d characters (now %d)." % [what, int(lim.max), s.length()])


static func _list(add: Callable, a, field: String, what: String) -> void:
	var lim := limit(field)
	var lines := _lines(a)
	if not a is Array:
		add.call(field, "%s is broken." % what)
		return
	if lines.size() < int(lim.get("min_lines", 0)):
		add.call(field, "%s: at least %d." % [what, int(lim.min_lines)])
	elif lines.size() > int(lim.get("max_lines", 5)):
		add.call(field, "%s: at most %d." % [what, int(lim.max_lines)])
	for l in lines:
		if str(l).length() > int(lim.get("max", 140)):
			add.call(field, "%s: each line at most %d characters." % [what, int(lim.max)])
			return


## A name or label passes the name book's own checks (its deny lists and the
## franchise names, as whole words).
static func name_ok(text: String) -> bool:
	var b := _blocklist()
	var low := text.to_lower()
	var squashed := NameEngine.normalize(text)
	var words := low.replace("-", " ").replace("'", " ").split(" ", false)
	for w in b.get("name_terms", []):
		if words.has(str(w)) or squashed == NameEngine.normalize(str(w)):
			return false
	if WorldState.names != null and WorldState.names.engine != null:
		return WorldState.names.engine.acceptable(text, { "min_len": 2, "max_len": 40 })
	return true


## The franchise terms in `text` (the shared IP blocklist, as test_ip_neutral reads it).
static func ip_hits(text: String) -> Array:
	var low := text.to_lower()
	var out: Array = []
	for term in _blocklist().get("terms", []):
		if low.contains(str(term).to_lower()):
			out.append(str(term))
	return out


static func all_text(npc: Dictionary) -> String:
	return JSON.stringify(npc)


static func _blocklist() -> Dictionary:
	if _block.is_empty():
		_block = _read(BLOCKLIST_PATH)
	return _block


# ------------------------------------------------------------------ send

## The file as it goes in the repo: the fields in KEYS order, two-space indents.
static func to_json(npc: Dictionary) -> String:
	var ordered := {}
	for k in KEYS:
		if npc.has(k):
			ordered[k] = npc[k]
	for k in ["schema", "sentences"]:            # whole numbers, not 1.0 (JSON reads every number as a float)
		if ordered.has(k):
			ordered[k] = int(ordered[k])
	if ordered.get("look") is Dictionary:
		var look: Dictionary = (ordered.look as Dictionary).duplicate()
		for k in ["height", "build"]:
			if look.has(k):
				look[k] = snappedf(float(look[k]), 0.01)
		ordered["look"] = look
	return JSON.stringify(ordered, "  ", false) + "\n"


static func repo_path(npc: Dictionary) -> String:
	return "%s/%s.json" % [str(config().get("repo_folder", "content/community/npcs")), str(npc.get("id", ""))]


## Issue #1176: the file as a submission the game sends for the player
## (CommunitySubmission): kind "npc", the file at repo_path and, with #1177, their
## still at still_path, with the character sheet as the body.
## `still`: their picture as PNG bytes (issue #1177), empty for none.
static func submission(npc: Dictionary, still: PackedByteArray = PackedByteArray()) -> Dictionary:
	var who := display_name(npc)
	var label := str(npc.get("label", ""))
	var title := who if label == "" or who.ends_with(label) else "%s, %s" % [who, label]
	var files: Array = [{ "path": repo_path(npc), "text": to_json(npc) }]
	if not still.is_empty():
		files.append({ "path": still_path(npc), "bytes": still })
	return CommunitySubmission.make("npc", str(npc.get("id", "")), title, files, pr_body(npc, not still.is_empty()))


## Issue #1177: the pull request's body, a character sheet the reviewer reads
## without opening the file: content/core/flow/community_npc_sheet.md filled from
## it. `picture`: the still is in the pull request (its link is filled in once the
## commit is made: CommunitySubmission's {fork} and {commit}).
static func pr_body(npc: Dictionary, picture: bool = false) -> String:
	var t := template()
	var temps: Dictionary = t.get("temperaments", {})
	var sides: Dictionary = t.get("sides", {})
	var wares = t.get("wares", {})
	var g: Dictionary = npc.get("greetings", {})
	var lines: Dictionary = npc.get("lines", {})
	var known := knowable(str(npc.get("town", "")))
	var knows: Array = []
	for id in (npc.get("knows", {}) as Dictionary):
		knows.append("%s: %s" % [str(known.get(id, id)), str(npc.knows[id])])
	var l: Dictionary = npc.get("look", {})
	var ctx := {
		"identity": str(npc.get("identity", "")), "who": display_name(npc), "author": str(npc.get("author", "")),
		"place": place_name(npc), "town": str(npc.get("town", "")),
		"wares": str((wares as Dictionary).get(str(npc.get("wares", "")), npc.get("wares", ""))) if wares is Dictionary else str(npc.get("wares", "")),
		"picture": ("![%s](https://raw.githubusercontent.com/{fork}/{commit}/%s)" % [display_name(npc), still_path(npc)]) if picture else "_No picture: the game could not take one._",
		"name": _or_none(npc.get("name", ""), "none (they go by their label)"), "label": str(npc.get("label", "")),
		"temperament": str(temps.get(str(npc.get("temperament", "")), {}).get("label", npc.get("temperament", ""))),
		"side": str(sides.get(str(npc.get("side", "")), {}).get("label", npc.get("side", ""))),
		"sentences": str(int(npc.get("sentences", 1))), "voice": str(npc.get("voice", "")),
		"look": "head %s, body %s, legs %s, %.2f m, build %.2f" % [str(l.get("head", "")), str(l.get("torso", "")), str(l.get("legs", "")), height(npc), build(npc)],
		"backstory": _or_none(npc.get("backstory", ""), "none given"), "secret": _or_none(npc.get("secret", ""), "none"),
		"speech": _bullets(npc.get("speech", [])), "knows": _bullets(knows),
		"greetings_stranger": _bullets(g.get("stranger", [])), "greetings_regular": _bullets(g.get("regular", [])),
		"small_talk": _bullets(lines.get("small_talk", [])), "bye": _bullets(lines.get("bye", [])) }
	# Issue #1182: where they are, in the spot's own words ("Keeps stall 7 ...", "A regular at ...").
	ctx["where"] = fill(str(spot(spot_of(npc)).get("sheet", "Keeps {place} in {town}, selling {wares}.")), ctx)
	var sheet := FileAccess.get_file_as_string(str(config().get("sheet", "res://content/core/flow/community_npc_sheet.md")))
	return fill(sheet, ctx)


static func _or_none(v, none: String) -> String:
	return str(v) if str(v).strip_edges() != "" else none


static func _bullets(a) -> String:
	var out: PackedStringArray = []
	for x in _lines(a):
		out.append("* " + str(x))
	return "\n".join(out) if not out.is_empty() else "* (none)"


## Where their still goes in the repo (issue #1177).
static func still_path(npc: Dictionary) -> String:
	return "%s/%s.png" % [str(config().get("still_folder", "docs/community/npcs")), str(npc.get("id", ""))]


## GitHub's new-file page with the path and the file filled in: { url, full }.
## Too long for a link: the page with the path only (full false), and the
## caller puts the file on the clipboard to paste.
static func pr_url(npc: Dictionary) -> Dictionary:
	var c := config()
	var repo := str(c.get("repo", ""))
	var branch := str(c.get("branch", "main"))
	var path := repo_path(npc)
	var url := str(c.get("new_file_url", "")) % [repo, branch, path.uri_encode(), to_json(npc).uri_encode()]
	if url.length() <= int(c.get("max_url_chars", 7500)):
		return { "url": url, "full": true }
	return { "url": str(c.get("blank_file_url", "")) % [repo, branch, path.uri_encode()], "full": false }


## Write the file where the player can find it: the Desktop (or community.json's
## export_dir). Returns the path written, "" if it could not be.
static func export_file(npc: Dictionary) -> String:
	var where := str(config().get("export_dir", "desktop"))
	var dir := OS.get_system_dir(OS.SYSTEM_DIR_DESKTOP) if where == "desktop" else ProjectSettings.globalize_path(where)
	if dir == "" or not DirAccess.dir_exists_absolute(dir):
		dir = ProjectSettings.globalize_path("user://community_npcs")
		DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join(str(npc.get("id", "npc")) + ".json")
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(to_json(npc))
	f.close()
	return path


# ------------------------------------------------------------------ drafts

static func drafts_dir() -> String:
	return str(config().get("drafts", "user://community_npcs/drafts"))


## The draft kept for a stall: "<town>__<stall>.json", so coming back to the same
## stall carries on where you left off.
static func draft_path(town: String, stall: String) -> String:
	return drafts_dir().path_join("%s__%s.json" % [town, stall])


static func save_draft(npc: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(drafts_dir())
	var f := FileAccess.open(draft_path(str(npc.get("town", "")), place_of(npc)), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(npc, "  ", false))


static func load_draft(town: String, stall: String) -> Dictionary:
	return _read(draft_path(town, stall))


## The handle the player last typed, so the next stall keeper starts with it.
static func saved_author() -> String:
	return str(_read(drafts_dir().get_base_dir().path_join("me.json")).get("author", ""))


static func save_author(author: String) -> void:
	DirAccess.make_dir_recursive_absolute(drafts_dir().get_base_dir())
	var f := FileAccess.open(drafts_dir().get_base_dir().path_join("me.json"), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({ "author": author }))


static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if d is Dictionary else {}
