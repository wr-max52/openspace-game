extends Node3D
## Traffic on the Red Heights' skyway (the planet's `skyway_traffic`): speeders
## that drive the deck both ways round, go up and down the merge ramps, give way
## to each other and pass, for ever. Heights makes one when the planet has the
## block and the skyway is in the ground.
##
## The driving is TrafficSim's (pure numbers) on SkywayRoutes' tracks. This
## node steps it and carries a speeder (SpeederNode.carry: scenery, no hover step,
## not rideable) for each car near the eye, and lets it go when you leave it
## behind (docs/RENDER_RULES.md 10, 11): `in_m`, `out_m`, at most `max` at once,
## never one appearing within `pop_seen_m` in front of the camera. Shoot one to
## bits and its car is off the road for `respawn_s`.
##
## Issue #1172, a LAN game: the host's game runs the traffic for everyone. Its
## cars wake, and their speeders are built, near any player here (the host's eye
## and each guest), up to `max` times the players here (at most `lan_max`), and
## they stop for a guest on foot and go round a guest's speeder as they do for
## you. NetCity sends where each built one is; a guest in the host's town
## (TownDemo.lan_shared) runs no traffic of its own and shows those (hear: copies,
## carried on at the speed heard between packets). A guest's shot on a copy lands
## on the host's car (SpeederNode.net_hit), a wreck there is a wreck on every
## screen, a hauler's crates lie on every deck (whoever picks one up has it, and it
## goes from the others'), and a guest's hijack takes the host's car off the road
## (its driver is the host's, a copy here like anyone).
##
## Issue #1106, highway robbery: a hauler carries a load (TrafficSim.rob). Wreck
## one and its two to four crates land on the deck round where it was, lie there
## for `cargo_keep_s` for you to pick up (GearController.drop_item, not saved),
## and the traffic goes round them. Robbing one costs `cargo_standing`. A loaded
## hauler rides `cargo_ride_low_m` lower, so you can tell which are worth it.

const Routes := preload("res://src/systems/world/skyway_routes.gd")
const Sim := preload("res://src/systems/world/traffic_sim.gd")

var demo
var ground: WorldGround
var cfg: Dictionary = {}
var tracks: Array = []
var sim
var nodes := {}                  ## car id -> its SpeederNode
var builds := 0
var frees := 0
var wrecks := 0
var taken := 0                   ## issue #1101: cars hijacked off the road
var robbed := 0                  ## loaded haulers shot to bits
var crates: Array = []           ## the crates lying on the deck: [node, seconds left, where, had a node]
var _drops := 0

var _tick := 0
var _speeders: Array = []        ## the rideable speeders in the world, looked up now and then
var _hover := {}                 ## model -> how high it rides
var people: Callable             ## street traffic: more people on foot, (eye) -> [[where, velocity, Sim.PERSON]]
var _basis := {}                 ## car id -> the basis it was last drawn with (eased)
var heard := {}                  ## issue #1172, a LAN guest: car id -> [where, rotation, speed, lean, when heard, model, paint, low]
var copies := 0                  ## a LAN guest: copies of the host's cars built (tests)
var net: Node                    ## issue #1172: NetCity, while a LAN game is on (it sets this)
var stolen_id := -1             ## issue #1173: the car a street event's thief drives (-1: none); a LAN guest's copy of it wears the mark

const GROUP := "city_traffic"    ## issue #1172: every traffic node, found by name by NetCity


func setup(town_demo, world_ground: WorldGround, sky: Dictionary, traffic_cfg: Dictionary) -> void:
	demo = town_demo
	ground = world_ground
	cfg = traffic_cfg
	name = "SkywayTraffic"
	var sp := ground.sphere() if ground != null else null
	tracks = Routes.plan(sky, sp, cfg)
	if ground != null:
		for t in tracks:
			_seat(t)
	if not tracks.is_empty():
		sim = Sim.new(tracks, cfg)
	add_to_group(GROUP)


## Street traffic over a quarter's streets (StreetRoutes.tracks): the same
## driving on tracks made elsewhere; `people` adds the street's walkers to who it
## stops for. With `see_others` false in `traffic_cfg` the cars stop for nobody.
func setup_tracks(town_demo, world_ground: WorldGround, track_list: Array, traffic_cfg: Dictionary, node_name := "StreetTraffic") -> void:
	demo = town_demo
	ground = world_ground
	cfg = traffic_cfg
	name = node_name
	tracks = track_list
	if not tracks.is_empty():
		sim = Sim.new(tracks, cfg)
	add_to_group(GROUP)


## A ramp's foot runs out onto the open ground, which is not as flat as the plan:
## where a track turns round there, lift it onto whatever is under it.
func _seat(t: Dictionary) -> void:
	var n := int(t.n)
	var kind: PackedByteArray = t.kind
	var pts: PackedVector3Array = t.pts
	var ups: PackedVector3Array = t.ups
	var lift := PackedFloat32Array()
	lift.resize(n)
	var any := false
	for i in n:
		if int(kind[i]) != Routes.TURN:
			continue
		for k in range(-24, 25):
			var j := posmod(i + k, n)
			if lift[j] != 0.0 or int(kind[j]) == Routes.DECK:
				continue
			var h := 1.5 - ground.height_above(pts[j] + ups[j] * 1.5)
			lift[j] = clampf(h, 0.0, 1.5) if absf(h) < 1.5 else 0.0
			lift[j] = maxf(lift[j], 0.0001)        # (looked at)
			any = any or lift[j] > 0.02
	if not any:
		return
	# Eased along the line, so it is a rise and not a step.
	for i in n:
		if lift[i] == 0.0:
			continue
		var most := 0.0
		for k in range(-6, 7):
			most = maxf(most, lift[posmod(i + k, n)] * (1.0 - absf(float(k)) / 7.0))
		pts[i] += ups[i] * most
	t.pts = pts


func _eye() -> Vector3:
	return demo.sight_eye() if demo != null and demo.is_inside_tree() and demo.has_method("sight_eye") else Vector3.INF


func _in_view(at: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam != null and cam.is_position_in_frustum(at)


## Issue #1172: how this game runs the traffic. "run": its own (alone, the LAN
## host, or a guest on a planet of its own); "copy": a LAN guest in the host's
## town, showing the host's; "wait": a guest whose town has not yet said which.
func lan_mode() -> String:
	if not NetSession.is_guest():
		return "run"
	if demo == null or not bool(demo.get("_lan_decided")):
		return "wait"
	return "copy" if bool(demo.get("lan_shared")) else "run"


## Where a LAN host's guests here stand (none alone, or for a guest).
static func guest_spots() -> Array:
	var out: Array = []
	if NetSession.is_host():
		for o in NetSession.others():
			out.append(o.pos)
	return out


func _physics_process(dt: float) -> void:
	if sim == null or demo == null:
		return
	var mode := lan_mode()
	if mode == "wait":
		return
	_tick += 1
	_keep_crates(dt)
	if mode == "copy":
		_copy_step(dt)
		return
	if not heard.is_empty():
		_drop_copies()                    # was a guest in the host's town: its own from here on
	var eye := _eye()
	var spots := guest_spots()
	sim.eyes = spots
	sim.step(dt, eye, _others(eye))
	if _tick % 4 == 0 and eye != Vector3.INF:
		_build_step(eye, spots)
	for id in nodes:
		var s = nodes[id]
		if is_instance_valid(s):
			_carry(sim.cars[id], s, dt)


## What else is on the road: you, and every speeder that can be ridden (yours,
## wherever you left it). [where, velocity, kind] each: you on foot are a person
## (stopped for), a speeder is a vehicle (gone round; you riding it, too).
func _others(eye: Vector3) -> Array:
	var out: Array = []
	if eye == Vector3.INF or not bool(cfg.get("see_others", true)):
		return out
	if _tick % 30 == 1 or _speeders.is_empty():
		_speeders = get_tree().get_nodes_in_group(SpeederNode.GROUP)
	var reach := float(cfg.get("awake_m", 450.0))
	var riding := false
	for s in _speeders:
		if is_instance_valid(s) and s.model != null:
			riding = riding or s.riding
			if (s.model.position as Vector3).distance_squared_to(eye) < reach * reach:
				out.append([s.model.position, s.threat_velocity(), 0])
	var p = demo.get("_player")
	if p is CharacterBody3D and is_instance_valid(p) and not riding and not bool(p.get("piloting")):
		out.append([(p as CharacterBody3D).global_position, (p as CharacterBody3D).velocity, Sim.PERSON])
	if people.is_valid():
		out.append_array(people.call(eye))
	for e in crates:
		out.append([e[2], Vector3.ZERO, 0])    # a crate in the lane: they go round it, as a thing in the road
	out.append_array(lan_others())
	return out


## Issue #1172: a LAN host's guests on the road: riding, a vehicle (their speeder
## here); on foot, a person (their body here). [where, velocity, kind] each.
static func lan_others() -> Array:
	var out: Array = []
	if not NetSession.is_host():
		return out
	var link = NetSession.link
	for id in link.ride_bodies:
		var r = link.ride_bodies[id]
		if r is Node3D and is_instance_valid(r) and (r as Node3D).visible:
			var rv = r.get("_vel")
			out.append([(r as Node3D).global_position, rv if rv is Vector3 else Vector3.ZERO, 0])
	for id in link.bodies:
		var b = link.bodies[id]
		if b is Node3D and is_instance_valid(b) and (b as Node3D).is_visible_in_tree() and not link.ride_bodies.has(id):
			var v = b.get("velocity")
			out.append([(b as Node3D).global_position, v if v is Vector3 else Vector3.ZERO, Sim.PERSON])
	return out


func _build_step(eye: Vector3, spots: Array = []) -> void:
	var in_m := float(cfg.get("in_m", 320.0))
	var out_m := float(cfg.get("out_m", 380.0))
	for id in nodes.keys():
		var s = nodes[id]
		var c = sim.cars[id]
		if not is_instance_valid(s):
			_forget(id)
		elif c.out_s > 0.0 or nearest(c.pos, eye, spots) > out_m:
			s.queue_free()
			_forget(id)
			frees += 1
	var most := int(cfg.get("max", 12))
	if not spots.is_empty():
		most = mini(most * (spots.size() + 1), int(cfg.get("lan_max", 24)))
	if nodes.size() >= most:
		return
	var best = null
	var best_d := in_m
	var seen := float(cfg.get("pop_seen_m", 60.0))
	for c in sim.cars:
		if c.out_s > 0.0 or nodes.has(c.id):
			continue
		var d := nearest(c.pos, eye, spots)
		if d >= best_d or ((c.pos as Vector3).distance_to(eye) < seen and _in_view(c.pos)):
			continue
		best = c
		best_d = d
	if best != null:
		_node(best)


## How far `at` is from the nearest of your eye and `spots` (issue #1172).
static func nearest(at: Vector3, eye: Vector3, spots: Array) -> float:
	var d := at.distance_to(eye)
	for s in spots:
		d = minf(d, at.distance_to(s))
	return d


func _node(c) -> void:
	var mc := HoverModel.load_config(c.model)
	if mc.is_empty():
		return
	var s := SpeederNode.new()
	s.setup(demo, ground, mc, false, c.paint)
	add_child(s)
	s.name = "Traffic_%d" % c.id
	s.set_physics_process(false)
	s.set_meta("traffic", c.id)
	s.destroyed.connect(_on_wreck.bind(c.id))
	_hover[c.model] = float(mc.get("hover_height", 1.05))
	nodes[c.id] = s
	builds += 1
	_carry(c, s, 0.0)


func _carry(c, s: SpeederNode, dt: float) -> void:
	var up: Vector3 = c.up
	var right := (c.fwd as Vector3).cross(up)
	var fwd: Vector3 = ((c.fwd as Vector3) * maxf(float(c.v), 2.0) + right * float(c.lat_v)).normalized()
	var b := Basis.looking_at(fwd, up)
	if _basis.has(c.id) and dt > 0.0:
		b = (_basis[c.id] as Basis).slerp(b, 0.3).orthonormalized()
	_basis[c.id] = b
	var lean := clampf(float(c.turn) * float(c.v) * float(c.v) * 0.03 - float(c.lat_v) * 0.05, -0.3, 0.3)
	var ride := float(_hover.get(c.model, 1.05)) - (float(cfg.get("cargo_ride_low_m", 0.0)) if int(c.cargo) >= 0 else 0.0)
	s.carry(Transform3D(b, (c.pos as Vector3) + up * ride), float(c.v), lean, dt)


func _on_wreck(_at: Vector3, id: int) -> void:
	wrecks += 1
	var c = sim.cars[id]
	var load: Array = sim.rob(id)
	if not load.is_empty():
		_spill(c, load)
	sim.wreck(id, float(cfg.get("respawn_s", 90.0)))
	_forget(id)
	if _net():
		net.send_wreck(self, id)          # issue #1172: it blows up on every screen


func _net() -> bool:
	return net != null and is_instance_valid(net)


## Issue #1101: car `id`'s speeder was hijacked (Hijack): its car is off the
## road for `respawn_s` (then another drives it), its scenery let go.
func take(id: int, from: Vector3 = Vector3.INF) -> void:
	if sim == null or id < 0 or id >= sim.cars.size():
		return
	if lan_mode() == "copy":
		# Issue #1172: a guest took the host's car: the host's game takes it off its
		# road and puts its driver out at `from`; here only the copy goes.
		if _net():
			net.send_take(self, id, from)
		gone(id)
		taken += 1
		return
	if _net():
		net.send_gone(self, id)
	sim.wreck(id, float(cfg.get("respawn_s", 90.0)))
	var s = nodes.get(id)
	if s != null and is_instance_valid(s):
		s.queue_free()
	_forget(id)
	taken += 1


## A hauler's load on the deck: each crate a pickup within `cargo_scatter_m` of
## where it was, along its lane and towards the deck's middle (never off the
## edge; on a ramp, along its line only), turned to the deck's up. Robbing it is
## a crime the locals hear about.
func _spill(c, load: Array) -> void:
	robbed += 1
	var tr: Dictionary = tracks[int(c.track)]
	var on_deck := int((tr.kind as PackedByteArray)[int(float(c.s) / float(tr.step)) % int(tr.n)]) == Routes.DECK
	var up: Vector3 = c.up
	var fwd: Vector3 = (c.fwd as Vector3).normalized()
	var right := fwd.cross(up).normalized()
	var reach := float(cfg.get("cargo_scatter_m", 4.5))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(cfg.get("seed", 1)) + robbed * 7919 + int(c.id)
	var n := load.size()
	var line: Vector3 = (c.pos as Vector3) - right * float(c.lat)    # its lane's own line
	for k in n:
		# Nose to tail along the lane, a little to either side of it: on the deck
		# towards its middle (the kerb is nearer on the right), on a ramp only along it.
		var along := (float(k) - float(n - 1) * 0.5) * 1.8 + rng.randf_range(-0.4, 0.4)
		var side := rng.randf_range(-3.0, 0.8) if on_deck else rng.randf_range(-0.4, 0.4)
		var off := line + fwd * along + right * side - (c.pos as Vector3)
		if off.length() > reach:
			off = off.normalized() * reach      # towards where it was, which is on the road
		var at: Vector3 = (c.pos as Vector3) + off
		_drops += 1
		var e: Dictionary = (load[k] as Dictionary).duplicate()
		e["id"] = "skyway_cargo_%d" % _drops
		e["reach"] = float(cfg.get("cargo_reach_m", 2.4))
		e["loose"] = true
		e["still"] = true
		var node := drop_crate(e, at, fwd, up)
		crates.append([node, float(cfg.get("cargo_keep_s", 120.0)), at, node != null, str(e.id), false])
		if _net():
			net.send_crate(self, e, at, fwd, up)     # issue #1172: on every deck
	for f in (cfg.get("cargo_standing", {}) as Dictionary):
		WorldState.change_standing(str(f), int(cfg.cargo_standing[f]), "A hauler was robbed on the skyway." if f == "locals" else "")


## One crate on the deck at `at`: a pickup (GearController.drop_item), or null.
func drop_crate(e: Dictionary, at: Vector3, fwd: Vector3, up: Vector3) -> Node3D:
	var gear = demo.get("gear") if demo != null else null
	var node: Node3D = gear.drop_item(e, at) if gear != null and gear.has_method("drop_item") else null
	if node != null:
		node.basis = Basis.looking_at(fwd, up)
		node.position = at
	return node


## Issue #1172, a LAN guest: the host's hauler spilled crate `e` here.
func hear_crate(e: Dictionary, at: Vector3, fwd: Vector3, up: Vector3) -> void:
	for c in crates:
		if str(c[4]) == str(e.get("id", "")):
			return
	var node := drop_crate(e, at, fwd, up)
	crates.append([node, float(cfg.get("cargo_keep_s", 120.0)), at, node != null, str(e.get("id", "")), false])


## Issue #1172: crate `cid` was picked up in another game: it goes from this deck.
func crate_gone(cid: String) -> void:
	for c in crates:
		if str(c[4]) == cid:
			c[1] = 0.0
			c[5] = true                    # gone elsewhere: nobody here took it


## Crates lie on the deck for `cargo_keep_s`, then are gone (and so is one you took).
func _keep_crates(dt: float) -> void:
	for k in range(crates.size() - 1, -1, -1):
		var e: Array = crates[k]
		var node = e[0]
		e[1] = float(e[1]) - dt
		var taken: bool = bool(e[3]) and not is_instance_valid(node)
		if float(e[1]) > 0.0 and not taken:
			continue
		if taken and not bool(e[5]) and _net():
			net.send_crate_taken(self, str(e[4]))    # issue #1172: picked up here, gone from the others' decks
		if bool(e[3]) and is_instance_valid(node):
			var gear = demo.get("gear") if demo != null else null
			if gear != null and "pickups" in gear:
				gear.pickups.erase(node)
			node.queue_free()
		crates.remove_at(k)


func _forget(id: int) -> void:
	nodes.erase(id)
	_basis.erase(id)


# ------------------------------------------------------------------ LAN guest (issue #1172)

## The host's built cars, heard: [id, where, rotation, speed, lean, model, paint, low] each.
func hear(rows: Array) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for r in rows:
		if not (r is Array) or (r as Array).size() < 8:
			continue
		heard[int(r[0])] = [r[1], r[2], float(r[3]), float(r[4]), now, str(r[5]), str(r[6]), bool(r[7])]


## A guest in the host's town: a copy for each car heard lately, carried on at
## the speed heard (as RemoteSpeeder), let go once the host stops saying it.
func _copy_step(dt: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var stale := float(cfg.get("lan_stale_s", 1.5))
	for id in nodes.keys():
		var h = heard.get(id)
		if h == null or now - float(h[4]) > stale:
			gone(int(id))
	for id in heard.keys():
		var h: Array = heard[id]
		if now - float(h[4]) > stale:
			heard.erase(id)
			continue
		var s = nodes.get(id)
		if s == null:
			s = _copy(int(id), str(h[5]), str(h[6]))
			if s == null:
				continue
		elif not is_instance_valid(s):
			continue
		if int(id) == stolen_id and not s.has_meta("street_stolen"):
			s.set_meta("street_stolen", true)   # the hop takes it from a speeder too (Hijack.find)
		var rot := (h[1] as Quaternion).normalized()
		var since := clampf(now - float(h[4]), 0.0, 0.25)
		var b := Basis(rot)
		var to: Vector3 = (h[0] as Vector3) - b.z * float(h[2]) * since
		var cur: Transform3D = s.global_transform
		var k := 1.0 - exp(-NetSession.n("smooth_rate", 14.0) * dt)
		var at := to if cur.origin.distance_to(to) > maxf(NetSession.n("snap_m", 8.0), float(h[2]) * 0.5) else cur.origin.lerp(to, k)
		var rb := Basis(cur.basis.get_rotation_quaternion().slerp(rot, k)) if at != to else b
		s.carry(Transform3D(rb, at), float(h[2]), float(h[3]), dt)


## A copy of the host's car `id`: the same model and paint; a shot on it is sent
## to the host's game (its hits are the host's to say).
func _copy(id: int, model_id: String, paint: String) -> SpeederNode:
	var mc := HoverModel.load_config(model_id)
	if mc.is_empty():
		return null
	var s := SpeederNode.new()
	s.setup(demo, ground, mc, false, paint)
	add_child(s)
	s.name = "Traffic_%d" % id
	s.set_physics_process(false)
	s.set_meta("traffic", id)
	s.net_hit = func(amount: float):
		if _net():
			net.send_hit(self, id, amount)
	nodes[id] = s
	copies += 1
	builds += 1
	var h: Array = heard[id]
	s.carry(Transform3D(Basis((h[1] as Quaternion).normalized()), h[0]), float(h[2]), 0.0, 0.0)
	return s


## Issue #1173: car `id` is the street thief's now (-1: none). The host's game
## tells the guests, whose copy of it wears the mark.
func mark_stolen(id: int) -> void:
	if stolen_id >= 0 and stolen_id != id:
		var was = nodes.get(stolen_id)
		if was != null and is_instance_valid(was) and lan_mode() == "copy":
			was.remove_meta("street_stolen")
	stolen_id = id
	if lan_mode() == "run" and _net():
		net.send_stolen(self, id)


## Host -> here: car `id` blew up there: the copy bursts here.
func hear_wreck(id: int) -> void:
	heard.erase(id)
	var s = nodes.get(id)
	_forget(id)
	if s != null and is_instance_valid(s):
		s.net_hit = Callable()
		s.apply_damage(1.0e6)
		wrecks += 1


## Car `id` left the road (taken): its copy goes now, not when it goes quiet.
func gone(id: int) -> void:
	heard.erase(id)
	var s = nodes.get(id)
	_forget(id)
	if s != null and is_instance_valid(s):
		s.queue_free()
		frees += 1


## No longer a guest in the host's town: the copies go (this game runs its own).
func _drop_copies() -> void:
	for id in heard.keys():
		gone(int(id))
	heard.clear()


## Host: what NetCity sends of the cars built: [id, where, rotation, speed, lean, model, paint, low].
func rows() -> Array:
	var out: Array = []
	if sim == null:
		return out
	for id in nodes:
		var s = nodes[id]
		if not is_instance_valid(s) or not s.model.alive():
			continue
		var c = sim.cars[id]
		var xf: Transform3D = s.global_transform
		out.append([int(id), xf.origin, xf.basis.get_rotation_quaternion(), float(c.v), float((s.get("_lean") as Vector2).y) if s.get("_lean") is Vector2 else 0.0,
			str(c.model), str(c.paint), int(c.cargo) >= 0])
	return out


func _clear() -> void:
	_keep_crates(INF)
	for id in nodes.keys():
		if is_instance_valid(nodes[id]):
			nodes[id].queue_free()
	nodes.clear()
	_basis.clear()
