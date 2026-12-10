extends Node
## Issue #1172, LAN: the city's traffic for everyone. The host's game runs every
## SkywayTraffic (the skyway's and each quarter's street traffic: they wake and
## build cars near any player there); a guest in the host's town runs none and
## shows the host's (SkywayTraffic.hear: copies). The walkers ride NetWorld with
## the town's other people (they are the town's locals).
##
## Host -> guests: traffic_snap (every built car: where, which way, how fast, its
## model and paint; `traffic_rate` a second), traffic_wreck (one blew up: the copy
## bursts), traffic_gone (one left the road: hijacked), traffic_crate (a robbed
## hauler's crate on the deck) and crate_gone (someone picked one up).
## Guests -> host: traffic_hit (a shot on a copy lands on the host's car),
## traffic_take (a guest hijacked a copy: the host's car leaves the road and its
## driver gets out in the host's game, a copy on everyone else's), driver_out (a
## parked one taken: its owner comes out in the host's game), crate_taken.
##
## Each traffic is found by its node name (SkywayTraffic, CrownTraffic, ...), the
## same in every game. Lives at /root/NetLink/City (NetLink makes it).

const Traffic := preload("res://src/systems/world/skyway_traffic.gd")

var _left := 0.0
var snaps_sent := 0              ## tests
var snaps_heard := 0             ## tests


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _link() -> Node:
	return get_parent()


func _mp() -> MultiplayerAPI:
	return get_tree().get_multiplayer()


func _live() -> bool:
	var l := _link()
	return l != null and l.has_method("_connected") and l._connected() and (_mp().is_server() or bool(l.welcomed_in))


func _all() -> Array:
	return get_tree().get_nodes_in_group(Traffic.GROUP)


func _named(key: String):
	for t in _all():
		if is_instance_valid(t) and str(t.name) == key:
			return t
	return null


func _planet() -> String:
	return GameFlow.current_planet_id()


func _physics_process(dt: float) -> void:
	if not _live():
		return
	for t in _all():
		if is_instance_valid(t):
			t.net = self
	if not _mp().is_server() or _link().roster.size() < 2:
		return
	_left -= dt
	if _left > 0.0:
		return
	_left = 1.0 / maxf(1.0, NetSession.n("traffic_rate", 10.0))
	for t in _all():
		if not is_instance_valid(t) or t.lan_mode() != "run":
			continue
		var rows: Array = t.rows()
		var chunk := maxi(1, int(NetSession.n("npc_chunk", 14)))
		for i in range(0, rows.size(), chunk):
			traffic_snap.rpc(_planet(), str(t.name), rows.slice(i, i + chunk))
			snaps_sent += 1


# ------------------------------------------------------------------ the host's word

@rpc("authority", "call_remote", "unreliable_ordered")
func traffic_snap(planet: String, key: String, rows: Array) -> void:
	if planet != _planet():
		return
	var t = _named(key)
	if t != null and t.lan_mode() == "copy":
		t.hear(rows)
		snaps_heard += 1


func send_wreck(t: Node, id: int) -> void:
	if _live() and _mp().is_server():
		traffic_wreck.rpc(_planet(), str(t.name), id)


@rpc("authority", "call_remote", "reliable")
func traffic_wreck(planet: String, key: String, id: int) -> void:
	var t = _named(key) if planet == _planet() else null
	if t != null and t.lan_mode() == "copy":
		t.hear_wreck(id)


func send_gone(t: Node, id: int) -> void:
	if _live() and _mp().is_server():
		traffic_gone.rpc(_planet(), str(t.name), id)


@rpc("authority", "call_remote", "reliable")
func traffic_gone(planet: String, key: String, id: int) -> void:
	var t = _named(key) if planet == _planet() else null
	if t != null and t.lan_mode() == "copy":
		t.gone(id)


func send_crate(t: Node, e: Dictionary, at: Vector3, fwd: Vector3, up: Vector3) -> void:
	if _live() and _mp().is_server():
		traffic_crate.rpc(_planet(), str(t.name), e, at, fwd, up)


@rpc("authority", "call_remote", "reliable")
func traffic_crate(planet: String, key: String, e: Dictionary, at: Vector3, fwd: Vector3, up: Vector3) -> void:
	var t = _named(key) if planet == _planet() else null
	if t != null and t.lan_mode() == "copy":
		t.hear_crate(e, at, fwd, up)


## Someone here picked crate `cid` up: on the host, it goes from every guest's
## deck; on a guest, the host is told (and tells the rest).
func send_crate_taken(t: Node, cid: String) -> void:
	if not _live():
		return
	if _mp().is_server():
		crate_gone.rpc(_planet(), str(t.name), cid)
	else:
		crate_taken.rpc_id(1, str(t.name), cid)


@rpc("any_peer", "call_remote", "reliable")
func crate_taken(key: String, cid: String) -> void:
	if not _mp().is_server():
		return
	var t = _named(key)
	if t != null:
		t.crate_gone(cid)
	var from := _mp().get_remote_sender_id()
	for id in _link().roster:
		if int(id) != 1 and int(id) != from:
			crate_gone.rpc_id(int(id), _planet(), key, cid)


@rpc("authority", "call_remote", "reliable")
func crate_gone(planet: String, key: String, cid: String) -> void:
	var t = _named(key) if planet == _planet() else null
	if t != null:
		t.crate_gone(cid)


# ------------------------------------------------------------------ a guest's word

func send_hit(t: Node, id: int, amount: float) -> void:
	if _live() and not _mp().is_server() and amount > 0.0:
		traffic_hit.rpc_id(1, str(t.name), id, amount)


@rpc("any_peer", "call_remote", "reliable")
func traffic_hit(key: String, id: int, amount: float) -> void:
	if not _mp().is_server():
		return
	var t = _named(key)
	if t == null:
		return
	var s = t.nodes.get(id)
	if s != null and is_instance_valid(s):
		s.apply_damage(clampf(amount, 0.0, 1.0e6))


func send_take(t: Node, id: int, from: Vector3) -> void:
	if _live() and not _mp().is_server():
		traffic_take.rpc_id(1, str(t.name), id, from)


## A guest hijacked the host's car `id`: off the road here (and gone from the
## other guests' roads), and its driver out at `from`, where it was.
@rpc("any_peer", "call_remote", "reliable")
func traffic_take(key: String, id: int, from: Vector3) -> void:
	if not _mp().is_server():
		return
	var t = _named(key)
	if t == null or t.sim == null or id < 0 or id >= t.sim.cars.size():
		return
	var at: Vector3 = t.sim.cars[id].pos
	t.take(id)
	var scene := get_tree().current_scene
	var hj = scene.get("hijack") if scene != null else null
	if hj != null and is_instance_valid(hj) and hj.has_method("lan_driver"):
		hj.lan_driver(from if from != Vector3.INF else at, at)


func send_driver(from: Vector3, at: Vector3) -> void:
	if _live() and not _mp().is_server():
		driver_out.rpc_id(1, from, at)


## A guest took a parked speeder: its owner comes out at `from` in the host's game.
@rpc("any_peer", "call_remote", "reliable")
func driver_out(from: Vector3, at: Vector3) -> void:
	if not _mp().is_server():
		return
	var scene := get_tree().current_scene
	var hj = scene.get("hijack") if scene != null else null
	if hj != null and is_instance_valid(hj) and hj.has_method("lan_driver"):
		hj.lan_driver(from, at)
