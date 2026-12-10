class_name CantinaInteractions
extends Node
## Issue #1245: one thing to do in each cantina. A cantina block (CantinaIndex)
## names an "interaction"; this director stands its regular, puts them on the
## town's talk host and runs the kind. One node, made once by TownDemo (after the
## talk host); not an autoload. docs/cantina/INTERACTIONS.md has the data.
##
##   kinds    loaded by file name: res://src/systems/world/cantina_kinds/<kind>.gd,
##            each a CantinaKind (cantina_kind.gd has the contract). No registry.
##   regular  one person a cantina: `soldier` (a profile that exists) in `look`
##            (an archetype, optional), at `at`:
##              { "marker": id }   a marker of the cantina (town, place, resort:
##                                 its layout's markers; a station: cantina_owner,
##                                 bar_front or a cantina_people id)
##              { "role": r }      a station layout's crowd role (the first spot of
##                                 that role); elsewhere the first marker whose id
##                                 starts with r ("patron" -> patron_1)
##              { "pos", "face" }  [x, y, z] in the cantina's own frame (the town's,
##                                 the place's, the station's)
##            No `soldier`: the person already standing on that spot is the regular
##            (the Undertow's bouncer). Stood once you are within PLACE_M.
##   talk     [E] Talk to <name>: the chat box opens on the kind's offer line and
##            its choices as buttons; a pick ends the talk and starts the kind.
##   ticks    only the cantina you are in (within its near_m) is polled for a
##            self-starting kind; a running kind ticks every frame till it ends.
##            Render rules 6 and 10: the cantinas are scanned twice a second, no
##            tree walks a frame.
##   busy()   a kind running, a street event, the skyway race (counting or racing),
##            the city's heat (a chase), an escort, a market run or a heist.

const KINDS := "res://src/systems/world/cantina_kinds/%s.gd"
const SkywayRaceT := preload("res://src/systems/world/skyway_race.gd")
const PLACE_M := 90.0           ## stand the regular once you are this near the cantina
const NEAR_M := 22.0            ## "in" the cantina (an interaction's "near_m" overrides)
const SCAN_S := 0.5
const REUSE_M := 1.5            ## no soldier: the person within this of the spot is the regular

var demo                         ## TownDemo
var slots: Array = []            ## { cantina, data, kind, regular, spot, placed, centre, cooldown_until, choices }
var here: Dictionary = {}        ## the slot you are in, or {}
var running_slot: Dictionary = {}
var hud: CheckpointHud
var clock := 0.0
var _cur: Dictionary = {}        ## the slot whose kind is being called (the helpers answer for it)
var _scan_t := 0.0


## The kind's script (a CantinaKind), or null when there is no such file.
static func kind_script(kind: String) -> Script:
	if kind == "" or not kind.is_valid_filename() or not ResourceLoader.exists(KINDS % kind):
		return null
	return load(KINDS % kind) as Script


## "" if cantina entry `e`'s interaction (if any) names a kind that exists and
## passes its check, else why not.
static func check(e: Dictionary) -> String:
	var data = (e.get("block", {}) as Dictionary).get("interaction", {})
	if not (data is Dictionary) or (data as Dictionary).is_empty():
		return ""
	var sc := kind_script(str(data.get("kind", "")))
	if sc == null:
		return "no kind file " + (KINDS % str(data.get("kind", "")))
	return str(sc.call("check", data, e))


func setup(town_demo) -> void:
	demo = town_demo
	name = "CantinaInteractions"
	var pl = demo.get("planet") if demo != null else null
	var pid := str((pl as Dictionary).get("id", "")) if pl is Dictionary else ""
	for e in CantinaIndex.on_planet(pid):
		var data = (e.block as Dictionary).get("interaction", {})
		if not (data is Dictionary) or (data as Dictionary).is_empty():
			continue
		var why := check(e)
		if why != "":
			push_warning("CantinaInteractions: %s's interaction: %s" % [str(e.id), why])
			continue
		var kind = kind_script(str(data.kind)).new()
		var slot := { "cantina": e, "data": data, "kind": kind, "regular": null, "spot": null, "placed": false,
			"centre": Vector3.INF, "cooldown_until": 0.0, "choices": [], "near_m": float(data.get("near_m", NEAR_M)) }
		slots.append(slot)
		_cur = slot
		kind.setup(self, e, data)
	_cur = {}


func _exit_tree() -> void:
	for s in slots:
		_cur = s
		s.kind.stop()
	_cur = {}


func _physics_process(dt: float) -> void:
	if slots.is_empty():
		return
	clock += dt
	if not running_slot.is_empty():
		_cur = running_slot
		running_slot.kind.tick(dt)
		if not running_slot.kind.running():
			_finished(running_slot)
	_scan_t -= dt
	if _scan_t <= 0.0:
		_scan_t = SCAN_S
		_scan()
	if not here.is_empty() and running_slot.is_empty() and clock >= float(here.cooldown_until) and not busy():
		_cur = here
		if here.kind.wants_to_start(dt):
			running_slot = here


func _finished(slot: Dictionary) -> void:
	slot.cooldown_until = clock + float(slot.data.get("cooldown_s", 0.0))
	running_slot = {}


## Which cantina you are in, and the regular of any you are near.
func _scan() -> void:
	var p := player()
	if p == null:
		return
	var best := {}
	var best_d := INF
	for s in slots:
		var c := _centre_of(s)
		if c == Vector3.INF:
			continue
		var d := p.global_position.distance_to(c)
		if d < PLACE_M and not bool(s.placed):
			_stand(s)
		if bool(s.placed) and not bool(s.get("talked", false)):
			_attach_talk(s)
		if d < float(s.near_m) and d < best_d:
			best = s
			best_d = d
	here = best


# ------------------------------------------------------------------ helpers (kinds call these)

func player() -> Node3D:
	var p = demo.get("_player") if demo != null else null
	return p as Node3D if p != null and is_instance_valid(p) else null


func say(who: String, text: String, secs := 4.0) -> void:
	if text == "":
		return
	_hud().say(who, text, secs)


func toast(text: String, secs := 3.0) -> void:
	if text != "":
		_hud().toast(text, secs)


## Take `price` credits if you have them.
func pay(price: int) -> bool:
	if price <= 0:
		return true
	if WorldState.credits < price:
		return false
	WorldState.credits -= price
	return true


func regular() -> Node3D:
	var r = _cur.get("regular")
	return r as Node3D if r != null and is_instance_valid(r) else null


func regular_name() -> String:
	var r := regular()
	var shown = r.get("display_name") if r != null else null
	if shown != null and str(shown) != "":
		return str(shown)
	return str(_cur.get("data", {}).get("name", "Regular"))


## The current cantina's interaction line `key`, else `fallback`.
func line(key: String, fallback := "") -> String:
	return str((_cur.get("data", {}) as Dictionary).get("lines", {}).get(key, fallback))


## The cantina's middle: its bar front (INF while it is not built here).
func centre() -> Vector3:
	return _centre_of(_cur) if not _cur.is_empty() else Vector3.INF


## Marker `id` of the current cantina in the world, INF if it has none.
func marker(id: String) -> Vector3:
	return _marker_of(_cur, id)


## The people standing in the current cantina now (NpcBody, alive, the regular too).
func people() -> Array:
	var c := centre()
	if c == Vector3.INF:
		return []
	var r := float(_cur.get("near_m", NEAR_M))
	var seen := {}
	var out: Array = []
	var lists: Array = [demo.get("stage_performers"), demo.get("locals"), demo.get("npcs")]
	for n in ["settlements", "resorts"]:
		var node = demo.get(n)
		if node != null and is_instance_valid(node):
			lists.append(node.people)
	if regular() != null:
		lists.append([regular()])
	for l in lists:
		if not (l is Array):
			continue
		for g in l:
			if g == null or not is_instance_valid(g) or seen.has(g) or bool(g.get("dead")):
				continue
			seen[g] = true
			if (g as Node3D).global_position.distance_to(c) <= r:
				out.append(g)
	return out


## Something else is going on: no cantina interaction starts.
func busy() -> bool:
	if not running_slot.is_empty():
		return true
	var h = demo.get("heights") if demo != null else null
	if h != null and is_instance_valid(h):
		var st = h.get("street")
		if st != null and is_instance_valid(st) and st.busy():
			return true
		var race = h.get("race")
		if race != null and is_instance_valid(race) and int(race.state) in [SkywayRaceT.State.COUNT, SkywayRaceT.State.RACE]:
			return true
		var heat = h.get("heat")
		if heat != null and is_instance_valid(heat) and int(heat.state) in [GateChase.State.CHASE, GateChase.State.PULL_UP]:
			return true
	return Escort.on() or MarketRun.on() or Heist.on()


# ------------------------------------------------------------------ talking

## The opener of slot `s`'s TalkSpot: the kind's offer, or why not now.
func offer_for(s: Dictionary) -> Dictionary:
	_cur = s
	s.choices = []
	if busy():
		return { "say": line("busy", "Not now. Too much going on.") }
	if clock < float(s.cooldown_until):
		return { "say": line("later", "Come back later.") }
	var o: Dictionary = s.kind.offer()
	if o.is_empty():
		return { "say": line("none", line("no", "Nothing for you today.")) }
	s.choices = o.get("choices", [])
	return { "say": str(o.get("line", "")) }


## The player picked choice `id` of slot `s`'s offer. True if the kind began.
func choose(s: Dictionary, id: String) -> bool:
	_cur = s
	if not running_slot.is_empty() or busy():
		say(regular_name(), line("busy", "Not now. Too much going on."))
		return false
	if s.kind.start(id):
		running_slot = s
		return true
	return false


# ------------------------------------------------------------------ the regular

func _stand(s: Dictionary) -> void:
	if demo == null or not demo.has_method("make_soldier") or demo.get("with_npcs") == false or bool(demo.get("lan_shared")):
		s.placed = true
		return
	if not s.data.has("at"):
		s.placed = true                          # nobody stands for it (a grudge comes to you)
		return
	_cur = s
	var spot := _spot(s)
	if spot.is_empty():
		return                                   # not built yet (a place in sight later): try again
	var pos: Vector3 = spot.pos
	var up: Vector3 = spot.up
	var fw: Vector3 = (spot.face as Vector3) - pos
	fw -= up * fw.dot(up)
	var yaw := atan2(fw.x, fw.z) if fw.length() > 0.05 else 0.0
	var soldier := str(s.data.get("soldier", ""))
	var n: Node3D = null
	if soldier == "":
		n = _standing_at(s, pos)
		if n == null:
			return                               # whoever stands there is not built yet
	else:
		var extra := {}
		if str(s.data.get("look", "")) != "":
			extra["archetype"] = str(s.data.look)
		var post := "cantina/%s/regular" % str(s.cantina.id)
		n = demo.make_soldier(soldier, pos + up * 0.05, yaw, post, "npc:" + post, null, extra)
		if n == null:
			s.placed = true
			return
		if str(s.cantina.where) != "town" and n.has_method("align_to_ground"):
			n.align_to_ground()
	s.placed = true
	s.regular = n
	_attach_talk(s)


## The regular stands with the town's people (look or not); their talk joins the
## bar's talk host once it is built (a later, look-only stage), so `_scan` keeps
## trying until it takes.
func _attach_talk(s: Dictionary) -> void:
	var n = s.get("regular")
	if bool(s.get("talked", false)) or n == null or not is_instance_valid(n) or demo.get("bar") == null:
		return
	if bool(s.data.get("talker", false)):
		s.talked = _join_talk(s, n)              # their own talk is not on the host yet: try again
	else:
		_talk_spot(s, n)
		s.talked = true


func _standing_at(s: Dictionary, pos: Vector3) -> Node3D:
	var best: Node3D = null
	var bd := REUSE_M
	for g in people():
		var d := (g as Node3D).global_position.distance_to(pos)
		if d < bd:
			best = g
			bd = d
	return best


func _talk_spot(s: Dictionary, n: Node3D) -> void:
	var host = demo.get("bar")
	if host == null:
		return
	var shown = n.get("display_name")
	var who := str(shown) if shown != null and str(shown) != "" else str(s.data.get("name", "Regular"))
	var card := { "id": "cantina_regular_" + str(s.cantina.id), "name": who, "actions": [],
		"canned": { "default": [str(s.data.get("lines", {}).get("offer", "..."))] } }
	var spot := TalkSpot.new(NpcBrain.new(null, card), n, n.global_position)
	spot.radius = float(s.data.get("reach", 2.6))
	spot.remember = false
	spot.available = func() -> bool: return is_instance_valid(n) and not bool(n.get("dead"))
	spot.opener = func() -> Dictionary: return offer_for(s)
	spot.shortcuts = func() -> Array:
		return (s.choices as Array).map(func(c): return { "id": str(c.id), "label": str(c.get("label", c.id)) })
	spot.on_shortcut = func(id: String) -> void:
		host.end_talk()
		choose(s, id)
	host.add_spot(spot)
	s.spot = spot


## "talker": true (the Lamp House's storyteller, who has his own AI card): the
## regular already talks (a TalkSpot on the host whose body is `n`), so the
## kind's choices go on that talk's keyword row instead of a second spot; their
## greeting and their own topics stay theirs. False while that spot is not there.
func _join_talk(s: Dictionary, n: Node3D) -> bool:
	var host = demo.get("bar")
	if host == null:
		return false
	for spot in host.spots:
		if spot.body != n:
			continue
		var keys: Callable = spot.shortcuts
		var pick: Callable = spot.on_shortcut
		spot.shortcuts = func() -> Array:
			var out: Array = keys.call() if keys.is_valid() else []
			offer_for(s)
			for c in s.choices:
				out.append({ "id": str(c.id), "label": str(c.get("label", c.id)) })
			return out
		spot.on_shortcut = func(id: String) -> void:
			if (s.choices as Array).any(func(c): return str(c.id) == id):
				host.end_talk()
				choose(s, id)
			elif pick.is_valid():
				pick.call(id)
		s.spot = spot
		return true
	return false


## Where slot `s`'s regular stands: { pos, face, up }, {} while not built.
func _spot(s: Dictionary) -> Dictionary:
	var at: Dictionary = s.data.get("at", {})
	var up := _up(s)
	if at.has("marker"):
		var p := _marker_of(s, str(at.marker))
		if p == Vector3.INF:
			return {}
		var f := _marker_face(s, str(at.marker))
		return { "pos": p, "face": f if f != Vector3.INF else _centre_of(s), "up": up }
	if at.has("role"):
		var r := str(at.role)
		if str(s.cantina.where) == "station":
			var st = _station(s)
			if st == null:
				return {}
			for c in st.hull.cantina_people().crowd:
				if str(c.role) == r:
					return { "pos": st.to_world(c.at), "face": st.to_world(c.face), "up": up }
			return {}
		for m in _markers(s):
			if str(m.get("id", "")).begins_with(r):
				var p := _marker_of(s, str(m.id))
				var f := _marker_face(s, str(m.id))
				return { "pos": p, "face": f if f != Vector3.INF else _centre_of(s), "up": up }
		return {}
	var lp := _v3(at.get("pos", [0, 0, 0]))
	var lf := _v3(at.get("face", [0, 0, 1]))
	var xf = _frame(s)
	if xf == null:
		return {}
	return { "pos": xf * lp, "face": xf * lf, "up": up }


# ------------------------------------------------------------------ where a cantina is

func _centre_of(s: Dictionary) -> Vector3:
	if s.is_empty():
		return Vector3.INF
	if s.centre != Vector3.INF:
		return s.centre
	var c := Vector3.INF
	if str(s.cantina.where) == "station":
		var st = _station(s)
		if st != null:
			var bar: Dictionary = st.hull.cantina_bar()
			if bar.has("front"):
				c = st.to_world(bar.front)
	else:
		for id in ["bar_front", "cantina_owner", "cantina_door"]:
			c = _marker_of(s, id)
			if c != Vector3.INF:
				break
	s.centre = c
	return c


## The cantina's frame (local -> world): the town's identity, a place's xf, a
## station's frame; null while not built.
func _frame(s: Dictionary):
	match str(s.cantina.where):
		"town":
			return Transform3D.IDENTITY
		"place", "resort":
			var site := _site(s)
			return site.xf if not site.is_empty() else null
		"station":
			var st = _station(s)
			return Transform3D(st.frame.basis, st.to_world(Vector3.ZERO)) if st != null else null
	return null


func _up(s: Dictionary) -> Vector3:
	var xf = _frame(s)
	return ((xf as Transform3D).basis.y.normalized()) if xf != null else Vector3.UP


func _markers(s: Dictionary) -> Array:
	match str(s.cantina.where):
		"town":
			var t = demo.get("town")
			return t.markers() if t != null else []
		"place", "resort":
			var site := _site(s)
			return site.lay.markers if not site.is_empty() else []
	return []


func _marker_of(s: Dictionary, id: String) -> Vector3:
	if s.is_empty():
		return Vector3.INF
	match str(s.cantina.where):
		"town":
			var t = demo.get("town")
			if t == null or (t.get_marker(id) as Dictionary).is_empty():
				return Vector3.INF
			return t.marker_pos(id)
		"place", "resort":
			var site := _site(s)
			if site.is_empty():
				return Vector3.INF
			for m in site.lay.markers:
				if str(m.get("id", "")) == id:
					return (site.xf as Transform3D) * _v3(m.pos)
		"station":
			var st = _station(s)
			if st == null:
				return Vector3.INF
			var bar: Dictionary = st.hull.cantina_bar()
			if id == "cantina_owner" and bar.has("owner"):
				return st.to_world(bar.owner)
			if id == "bar_front" and bar.has("front"):
				return st.to_world(bar.front)
			var cp: Dictionary = st.hull.cantina_people()
			for p in (cp.dancers as Array) + (cp.band as Array) + (cp.crowd as Array):
				if str(p.id) == id:
					return st.to_world(p.at)
	return Vector3.INF


func _marker_face(s: Dictionary, id: String) -> Vector3:
	match str(s.cantina.where):
		"town":
			var m: Dictionary = demo.town.get_marker(id)
			return _v3(m.face) if m.has("face") else Vector3.INF
		"place", "resort":
			var site := _site(s)
			for m in (site.lay.markers if not site.is_empty() else []):
				if str(m.get("id", "")) == id and m.has("face"):
					return (site.xf as Transform3D) * _v3(m.face)
		"station":
			var st = _station(s)
			if st != null:
				var cp: Dictionary = st.hull.cantina_people()
				for p in (cp.dancers as Array) + (cp.band as Array) + (cp.crowd as Array):
					if str(p.id) == id:
						return st.to_world(p.face)
	return Vector3.INF


## A place's or resort's laid-out site (Settlements / IslandResorts `places`), {}
## until it is laid out.
func _site(s: Dictionary) -> Dictionary:
	var node = demo.get("settlements" if str(s.cantina.where) == "place" else "resorts")
	if node == null or not is_instance_valid(node):
		return {}
	var want := str(s.cantina.get("place", s.cantina.id))
	for site in node.places:
		if str(site.get("id", "")) == want or str((site.get("place", {}) as Dictionary).get("id", "")) == want:
			return site
	return {}


func _station(s: Dictionary):
	for st in demo.get("stations") if demo.get("stations") is Array else []:
		if is_instance_valid(st) and st.hull != null and str(st.hull.id) == str(s.cantina.get("station", "")):
			return st
	return null


func _hud() -> CheckpointHud:
	if hud == null:
		hud = CheckpointHud.new()
		add_child(hud)
	return hud


static func _v3(a) -> Vector3:
	if a is Vector3:
		return a
	if a is Array and (a as Array).size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO
