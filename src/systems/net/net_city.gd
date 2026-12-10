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
##
## Issue #1173: the city's happenings (street events, the city's heat, the ramp
## checkpoint, the skyway race) run in the host's game for whichever player they
## pick (CityPlayers). What is that player's own reaches their game here:
## Host -> a guest: city_fx (credits, standing, goods, a search, a line: applied
## there), street_ui (the event's line, card and pointer).
## Host -> guests: stolen_car (the thief's traffic car wears the mark),
## checkpoint_at (today's checkpoint ramp), rides_snap (the chase speeders
## the host's NPCs drive: copies there).
## A guest -> host: wallet (their credits, the goods they hold, riding hot),
## street_choose (a choice on the card), race_accept, heat_theft (they stole a
## speeder: seen, the chase is on them), ride_hit (a shot on a chase speeder copy).
##
## The city jobs (#1170 escort, #1171 market run) are everyone's through NetJobs'
## book (jobs_taken, the drop). The host's game runs the escort's courtier and its
## gang (the courtier is shared as one of the town's locals, the gang's speeders as
## rides, the bandits as soldiers); escort_goal sends its pointer, and whether it
## rides that guest's speeder, to the guests. A market run is picked up and handed
## over in the game of whoever does it; the host's guards halt and search a guest
## who carries it (city_fx). The wallet carries the guest's speeder hull (a share
## of each hit lands on a courtier riding it) and whether they hold the run's goods.

const Traffic := preload("res://src/systems/world/skyway_traffic.gd")

const Players := preload("res://src/systems/world/city_players.gd")

var _left := 0.0
var _wallet_t := 0.0
var _city_t := 0.0
var snaps_sent := 0              ## tests
var snaps_heard := 0             ## tests
var wallets := {}                ## host: peer -> { credits, has, hot, run, ride_hp } as that guest's game last said
var fx_heard := 0                ## tests
var rides := {}                  ## a guest: host's speeder key -> { node, at, quat, v, t }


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
	if not _mp().is_server():
		_guest_city(dt)
		return
	if _link().roster.size() < 2:
		return
	_host_city(dt)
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
	# Issue #1173: the street thief's car: taken back by that guest (before it
	# leaves the road, or the event reads it as wrecked).
	var h = _heights()
	var st = h.street if h != null and h.get("street") != null else null
	var back: bool = st != null and is_instance_valid(st) and st.stolen != null and is_instance_valid(st.stolen) \
			and st.stolen.traffic == t and int(st.stolen.car_id) == id
	var scene := get_tree().current_scene
	var hj = scene.get("hijack") if scene != null else null
	var g: NpcBody = null
	if hj != null and is_instance_valid(hj) and hj.has_method("lan_driver"):
		g = hj.lan_driver(from if from != Vector3.INF else at, at)
	if back:
		st.on_retaken_by(_mp().get_remote_sender_id(), g)
	t.take(id)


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



# ------------------------------------------------------------------ the city's happenings (#1173)

func _scene() -> Node:
	return get_tree().current_scene


func _heights():
	var sc := _scene()
	var h = sc.get("heights") if sc != null else null
	return h if h != null and is_instance_valid(h) else null


## A guest: its wallet to the host twice a second; the chase speeders' copies.
func _guest_city(dt: float) -> void:
	_wallet_t -= dt
	if _wallet_t <= 0.0:
		_wallet_t = 0.5
		var sc := _scene()
		var hot := false
		var hp := -1.0
		var p = sc.get("_player") if sc != null else null
		var v = p.get("vehicle") if p != null else null
		if v is SpeederNode and bool(p.get("piloting")) and is_instance_valid(v):
			hot = bool(v.get_meta("hot", false))
			hp = float(v.model.hp)
		wallet.rpc_id(1, WorldState.credits, Players.holding(sc), hot, { "run": MarketRun.held_here(), "ride_hp": hp })
	_drive_rides(dt)


## The host: today's checkpoint every few seconds, and the chase speeders.
func _host_city(dt: float) -> void:
	_city_t -= dt
	if _city_t > 0.0:
		return
	_city_t = 1.0 / maxf(1.0, NetSession.n("traffic_rate", 10.0))
	_send_rides()
	_round += 1
	if _round % 40 == 0:
		var h = _heights()
		var kc = h.checkpoint if h != null and h.get("checkpoint") != null else null
		if kc != null and is_instance_valid(kc):
			checkpoint_at.rpc(_planet(), str(kc.ramp_id))


var _round := 0


@rpc("any_peer", "call_remote", "unreliable_ordered")
func wallet(credits: int, has: bool, hot: bool, more: Dictionary = {}) -> void:
	if _mp().is_server():
		wallets[_mp().get_remote_sender_id()] = { "credits": maxi(0, credits), "has": has, "hot": hot,
			"run": bool(more.get("run", false)), "ride_hp": float(more.get("ride_hp", -1.0)) }


## The host: the escort's pointer (EscortRun.goal) and the guest it rides with
## (`seated`, 0: none) to every guest.
func send_escort(goal: Dictionary, seated: int) -> void:
	if not _live() or not _mp().is_server():
		return
	var to := str(goal.get("text", ""))
	var at: Vector3 = goal.get("at", Vector3.INF)
	var key := "%s|%d|%d|%d" % [to, int(at.x) if at != Vector3.INF else 0, int(at.z) if at != Vector3.INF else 0, seated]
	if goal.is_empty() and _escort_sent == "":
		return
	if key == _escort_sent and _escort_round % 6 != 0:
		_escort_round += 1
		return
	_escort_round += 1
	_escort_sent = "" if goal.is_empty() else key
	escort_goal.rpc(to, at, seated)


var _escort_sent := ""
var _escort_round := 0


@rpc("authority", "call_remote", "reliable")
func escort_goal(text: String, at: Vector3, seated: int) -> void:
	EscortRun.goal = {} if text == "" or at == Vector3.INF else { "text": text, "at": at }
	EscortRun.lan_seated = seated != 0 and seated == _mp().get_unique_id()


## What happens to guest `peer` (CityPlayers.apply_fx's keys), on their game.
func send_fx(peer: int, fx: Dictionary) -> void:
	if _live() and _mp().is_server() and _link().roster.has(peer):
		city_fx.rpc_id(peer, fx)
		# Their wallet as it will be, till they next say (a second pay is checked against it).
		if fx.has("credits") and wallets.has(peer):
			wallets[peer]["credits"] = maxi(0, int(wallets[peer].credits) + int(fx.credits))


@rpc("authority", "call_remote", "reliable")
func city_fx(fx: Dictionary) -> void:
	fx_heard += 1
	Players.apply_fx(_scene(), fx)


func send_street(peer: int, op: String, args: Array) -> void:
	if _live() and _mp().is_server() and _link().roster.has(peer):
		street_ui.rpc_id(peer, op, args)


@rpc("authority", "call_remote", "reliable")
func street_ui(op: String, args: Array) -> void:
	var h = _heights()
	var st = h.street if h != null and h.get("street") != null else null
	if st != null and is_instance_valid(st):
		st.hear_ui(op, args)


func send_choose(id: String) -> void:
	if _live() and not _mp().is_server():
		street_choose.rpc_id(1, id)


## A guest chose on their card: the host's event takes it if it is theirs.
@rpc("any_peer", "call_remote", "reliable")
func street_choose(id: String) -> void:
	if not _mp().is_server():
		return
	var h = _heights()
	var st = h.street if h != null and h.get("street") != null else null
	if st != null and is_instance_valid(st) and int(st.peer) == _mp().get_remote_sender_id():
		st.choose(id)


func send_accept() -> void:
	if _live() and not _mp().is_server():
		race_accept.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func race_accept() -> void:
	if not _mp().is_server():
		return
	var h = _heights()
	var r = h.race if h != null and h.get("race") != null else null
	if r != null and is_instance_valid(r) and int(r.peer) == _mp().get_remote_sender_id():
		r.accept()


func send_theft(at: Vector3) -> void:
	if _live() and not _mp().is_server():
		heat_theft.rpc_id(1, at)


## A guest stole a speeder at `at`: the host's heat sees it or not, and comes after them.
@rpc("any_peer", "call_remote", "reliable")
func heat_theft(at: Vector3) -> void:
	if not _mp().is_server():
		return
	var h = _heights()
	var heat = h.heat if h != null and h.get("heat") != null else null
	if heat != null and is_instance_valid(heat):
		heat.on_theft_by(_mp().get_remote_sender_id(), at)


func send_stolen(t: Node, id: int) -> void:
	if _live() and _mp().is_server():
		stolen_car.rpc(_planet(), str(t.name), id)


@rpc("authority", "call_remote", "reliable")
func stolen_car(planet: String, key: String, id: int) -> void:
	var t = _named(key) if planet == _planet() else null
	if t != null and t.lan_mode() == "copy":
		t.mark_stolen(id)


@rpc("authority", "call_remote", "reliable")
func checkpoint_at(planet: String, ramp: String) -> void:
	if planet != _planet():
		return
	var h = _heights()
	var kc = h.checkpoint if h != null and h.get("checkpoint") != null else null
	if kc != null and is_instance_valid(kc):
		kc.hear_ramp(ramp)


# ------------------------------------------------------------------ the chase speeders

## The speeders the host's NPCs drive (the heat's, the checkpoint's): not the
## traffic's (those ride traffic_snap), not a player's.
func _driven() -> Array:
	var out: Array = []
	for s in get_tree().get_nodes_in_group(SpeederNode.GROUP):
		if s is SpeederNode and is_instance_valid(s) and not s.has_meta("traffic") and not s.riding and s.npc_driven():
			out.append(s)
	return out


func _send_rides() -> void:
	var rows: Array = []
	for s in _driven():
		rows.append([s.get_instance_id(), s.model.position, s.global_basis.get_rotation_quaternion(), s.model.speed, str(s.cfg.get("id", "speeder")), str(s.paint)])
	if not rows.is_empty() or not _rides_empty:
		rides_snap.rpc(_planet(), rows)
	_rides_empty = rows.is_empty()


var _rides_empty := true


@rpc("authority", "call_remote", "unreliable_ordered")
func rides_snap(planet: String, rows: Array) -> void:
	if planet != _planet():
		return
	var now := Time.get_ticks_msec() / 1000.0
	var seen := {}
	for r in rows:
		var key := int(r[0])
		seen[key] = true
		var e: Dictionary = rides.get(key, {})
		if e.is_empty() or not is_instance_valid(e.get("node")):
			var n := _ride_copy(key, str(r[4]), str(r[5]))
			if n == null:
				continue
			e = { "node": n }
			n.global_transform = Transform3D(Basis((r[2] as Quaternion).normalized()), r[1])
		e["at"] = r[1]
		e["quat"] = r[2]
		e["v"] = float(r[3])
		e["t"] = now
		rides[key] = e
	for key in rides.keys():
		if not seen.has(key):
			var n = rides[key].get("node")
			if n != null and is_instance_valid(n):
				n.queue_free()
			rides.erase(key)


func _ride_copy(key: int, model_id: String, paint: String) -> SpeederNode:
	var sc := _scene()
	var mc := HoverModel.load_config(model_id)
	if sc == null or mc.is_empty():
		return null
	var h = _heights()
	var s := SpeederNode.new()
	s.setup(sc, h.ground if h != null else null, mc, false, paint)
	sc.add_child(s)
	s.name = "LanRide_%d" % key
	s.set_physics_process(false)
	s.net_hit = func(amount: float) -> void:
		if _live():
			ride_hit.rpc_id(1, key, amount)
	return s


func _drive_rides(dt: float) -> void:
	var k := 1.0 - exp(-NetSession.n("smooth_rate", 14.0) * dt)
	for key in rides:
		var e: Dictionary = rides[key]
		var n = e.get("node")
		if n == null or not is_instance_valid(n) or not e.has("at"):
			continue
		var b := Basis((e.quat as Quaternion).normalized())
		var to: Vector3 = (e.at as Vector3) - b.z * float(e.v) * clampf(Time.get_ticks_msec() / 1000.0 - float(e.t), 0.0, 0.25)
		var cur: Transform3D = n.global_transform
		var at := to if cur.origin.distance_to(to) > NetSession.n("snap_m", 8.0) else cur.origin.lerp(to, k)
		n.carry(Transform3D(Basis(cur.basis.get_rotation_quaternion().slerp(b.get_rotation_quaternion(), k)), at), float(e.v), 0.0, dt)


@rpc("any_peer", "call_remote", "reliable")
func ride_hit(key: int, amount: float) -> void:
	if not _mp().is_server():
		return
	var s = instance_from_id(key)
	if s is SpeederNode and is_instance_valid(s) and _driven().has(s):
		s.apply_damage(clampf(amount, 0.0, 1.0e6))
