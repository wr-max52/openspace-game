class_name EscortRun
extends Node3D
## Issue #1170: the escort job at play (Escort holds its rules; numbers and lines
## in content/core/flow/escort.json). Added by the town scene; it does nothing
## while no escort is on.
##
##   wait     the courtier (escort.json 'soldier', dealt one of 'looks') stands in
##            the palace forecourt ('wait': a town marker plus an offset), made now
##            in no garrison and no townsfolk, like the heist crew. The pointer is
##            on it. Within greet_m it joins you.
##   go       it follows you on foot (the heist crew's follow: a few steps behind,
##            running when you get ahead) and takes a free rider seat when you
##            climb on a speeder within board_m (SpeederNode.seat_npc); you get off,
##            it gets off on the other side. It never shoots. While it rides,
##            ride_hit_share of each hit your speeder takes lands on it too; a burst
##            throws you both clear (the heist rule) and it follows on foot. The
##            pointer is on the destination (Escort.dest). Partway (gang.at_frac of
##            the way, or gang.after_s riding), the speeder gang comes in at full
##            boost from out of sight behind you: crimson speeders, bandits aboard,
##            enemies on the map (GlobeMap.vehicles reads gang_speeders()), riding
##            you down as the heist's getaway chaser does (SpeederBrain HARASS). You
##            get off: they pull up and fight on foot (a townsfolk of their own,
##            no standing). Burst: thrown clear, they fight on. Once an escort.
##   done     within arrive_m of the destination alive: it steps off, says its line
##            and the fixer pays (Escort.finish). Dead, or more than leave_m from you
##            for leave_s (or you left the planet): lost (Escort.lose). Either way
##            it walks off and is gone; any gang speeder still riding drives off.
##
## Barks on the way, when the gang shows up, when it is hit, when it arrives.
##
## Issue #1173, LAN: the job is everyone's (NetJobs' book) and the host's game runs
## it. The courtier joins whichever player comes within greet_m (`peer`); for a
## guest it rides their speeder as the host hears it (carried, `_lan_seat`), the
## gang rides after them, a ram lands on their speeder, and the pay is theirs. The
## guests' games make no courtier of their own: they show the host's (a copy, set
## on their own speeder while they carry it) and its pointer (NetCity).
## EscortRun.goal (static) is the pointer's place (Objective "escort").
## The headless test drives tick() with its own player node.

enum Phase { NONE, WAIT, GO, DONE }

const Players := preload("res://src/systems/world/city_players.gd")

static var goal := {}                 ## { text, at } for the pointer, or {}
static var lan_seated := false        ## a LAN guest: the host says the courtier rides with you

var demo                              ## town_demo.gd (or a test's stand-in)
var player: Node3D
var gear
var ground: WorldGround
var body: NpcBody                     ## the courtier, while one is out
var seat: SpeederNode                 ## the speeder it rides with you on, or null
var phase := Phase.NONE
var wait_at := Vector3.INF            ## where it waits (tests may set it before it is made)
var dest_at := Vector3.INF            ## where it goes (tests may set it; else from the destination's data)
var start_at := Vector3.INF           ## where it joined you (the gang's "partway" is from here)
var ride_s := 0.0                     ## seconds it has ridden with you this escort
var ganged := false                   ## the gang came (once an escort)
var gang: Array = []                  ## { sp, riders, state: chase | pull | flee | off | gone, t, far_t }
var hits := 0                         ## hits it took (a clean run tips)
var rides := 0                        ## times it climbed on (tests, traces)
var paid := 0                         ## what the last escort paid (tests)
var outcome := ""                     ## "paid" | "dead" | "left" (tests, traces)
var last_bark := ""
var _job := ""
var _run := 0
var _seat_hp := -1.0
var _away_t := 0.0
var _warned := false
var _bark_cd := 0.0
var _leaving := 0.0
var _free_walk_left := 0.0
var _fails_seen := 0
var _gang_n := 0
var peer := 0                         ## issue #1173: whose escort (0 you, else the LAN guest it joined)
var _lan_seat := false                ## riding a LAN guest's speeder (carried where the host hears it)
var _goal_t := 0.0


func setup(p_demo, p_player: Node3D, p_gear = null) -> void:
	demo = p_demo
	player = p_player
	gear = p_gear
	name = "EscortRun"
	var pilot = demo.get("pilot") if demo != null else null
	if pilot != null and pilot.get("ground") != null:
		ground = pilot.ground


func c(key: String, fallback: float) -> float:
	return float(Escort.cfg().get(key, fallback))


func g(key: String, fallback: float) -> float:
	return float(Escort.gang_cfg().get(key, fallback))


func alive() -> bool:
	return body != null and is_instance_valid(body) and not body.dead


func _physics_process(dt: float) -> void:
	tick(dt)


func _exit_tree() -> void:
	goal = {}


# ------------------------------------------------------------------ the frame

func tick(dt: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	if Players.guest_here(demo):
		return                           # a LAN guest: the host's courtier (NetCity sends its pointer)
	_send_goal(dt)
	_tick_gang(dt)
	if not Escort.on():
		_wind_down(dt)
		return
	if GameFlow.current_planet_id() != Escort.planet():
		_lose("left")                    # flown off with it still on
		return
	if Escort.active_id() != _job or phase == Phase.NONE or phase == Phase.DONE:
		_begin()
	if body == null:
		_spawn()
		if body == null:
			return
	if not alive():
		_lose("dead")
		return
	_bark_cd -= dt
	if phase == Phase.WAIT:
		goal = { "text": Escort.line("pointer_wait"), "at": body.global_position }
		# Whoever comes up to it first (a LAN host's guests too).
		for t in Players.all(demo):
			if body.global_position.distance_to(t.at) <= c("greet_m", 7.0):
				peer = int(t.peer)
				_join()
				break
		return
	goal = { "text": Escort.line("pointer_go") % Escort.dest_label(Escort.dest()), "at": dest_point() }
	if peer != Players.LOCAL:
		_tick_lan_ride_hits()
	else:
		_tick_ride_hits()
	if _arrived():
		_pay()
		return
	if _ride_along():
		ride_s += dt
		_away_t = 0.0
		_warned = false
		_maybe_gang()
		return
	_follow(dt)
	_check_left(dt)


## A new escort: everything back to the start, the courtier made at its spot.
func _begin() -> void:
	_drop_body()
	_job = Escort.active_id()
	_run = WorldState.count("escorts_taken")
	phase = Phase.WAIT
	peer = Players.LOCAL
	_lan_seat = false
	ride_s = 0.0
	ganged = false
	hits = 0
	outcome = ""
	paid = 0
	start_at = Vector3.INF
	_away_t = 0.0
	_warned = false
	_seat_hp = -1.0


func _join() -> void:
	phase = Phase.GO
	start_at = body.global_position
	_bark("start", true)
	_toast(Escort.line("joined") % Escort.dest_label(Escort.dest()))


# ------------------------------------------------------------------ the courtier

func _spawn() -> void:
	if demo == null or not demo.has_method("make_npc") or not demo.has_method("_content"):
		return
	var soldier: Dictionary = demo._content().get_soldier(str(Escort.cfg().get("soldier", "escort_squid")))
	if soldier.is_empty():
		return
	soldier = soldier.duplicate(true)
	var look := Escort.look()
	if look != "":
		soldier["archetype"] = look
	var at := wait_point()
	body = demo.make_npc(soldier, at, 0.0, "escort_courtier", "npc:escort_courtier/%d" % _run)
	if body == null:
		return
	body.set_meta("escort", true)
	body.show_bar = true
	if NetSession.is_host() and demo.get("locals") is Array:
		(demo.locals as Array).append(body)   # issue #1173: shared with the guests as one of the town's people
	body.died.connect(_on_died)
	body.hit_by.connect(_on_hit)
	if player.is_inside_tree() and body.is_inside_tree():
		body.face_point(player.global_position)


## Where the courtier waits: wait_at, else escort.json's town marker plus offset,
## else beside you.
func wait_point() -> Vector3:
	if wait_at != Vector3.INF:
		return wait_at
	var w: Dictionary = Escort.cfg().get("wait", {})
	var town = demo.get("town") if demo != null else null
	if town != null and town.has_method("get_marker") and not (town.get_marker(str(w.get("marker", ""))) as Dictionary).is_empty():
		var off: Array = w.get("offset", [0.0, 0.0, 0.0])
		return town.marker_pos(str(w.marker)) + Vector3(float(off[0]), float(off[1]), float(off[2])) + Vector3(0, 0.05, 0)
	return _behind(c("follow_m", 3.0))


func _on_died() -> void:
	if phase == Phase.WAIT or phase == Phase.GO:
		_lose("dead")


func _on_hit(_shooter: Node, _amount: float) -> void:
	_hurt()


func _hurt() -> void:
	hits += 1
	if not alive():
		return
	if body.health_bar_fill() <= c("low_hp", 0.4):
		_bark("low", _bark_cd <= -2.0)
	else:
		_bark("hit")


func _bark(kind: String, now := false) -> bool:
	var lines: Array = Escort.cfg().get("barks", {}).get(kind, [])
	if not alive() or lines.is_empty() or (not now and _bark_cd > 0.0):
		return false
	last_bark = str(lines[randi() % lines.size()])
	body.say(last_bark, 3.5)
	_bark_cd = c("bark_s", 6.0)
	return true


func _toast(text: String) -> void:
	if peer != Players.LOCAL:
		Players.toast(demo, peer, text, 5.0)
	elif text != "" and gear != null and gear.get("hud") != null:
		gear.hud.toast(text, 5.0)


# ------------------------------------------------------------------ whose escort (#1173)

## Where they are (their speeder riding), INF gone.
func _you_at() -> Vector3:
	if peer == Players.LOCAL:
		return player.global_position
	var t := Players.guest(peer)
	return t.at if not t.is_empty() else Vector3.INF


## Their body: yours, or the LAN guest's here (null gone).
func _you_node() -> Node3D:
	return player if peer == Players.LOCAL else Players.body(demo, peer)


## The speeder they ride: { at, fwd, up, speed, node }, {} on foot. A LAN guest's
## is their speeder as the host hears it (node null).
func _ride() -> Dictionary:
	if peer == Players.LOCAL:
		var veh := _riding()
		if veh == null:
			return {}
		return { "at": veh.model.position, "fwd": veh.model.forward(), "up": veh.model.up(), "speed": veh.model.speed, "node": veh }
	var r = NetSession.link.ride_bodies.get(peer) if NetSession.active() else null
	if not (r is Node3D) or not is_instance_valid(r) or not (r as Node3D).visible:
		return {}
	var b: Basis = (r as Node3D).global_basis
	var v = r.get("_vel")
	return { "at": (r as Node3D).global_position, "fwd": -b.z, "up": b.y, "speed": (v as Vector3).length() if v is Vector3 else 0.0, "node": null }


## Hull of the speeder a LAN guest rides, as their game last said (-1: none).
func _guest_hull() -> float:
	var c := Players._city()
	return float(c.wallets.get(peer, {}).get("ride_hp", -1.0)) if c != null else -1.0


## A LAN host: the pointer (and whether it rides with that guest) to every guest's game.
func _send_goal(dt: float) -> void:
	if not NetSession.is_host():
		return
	_goal_t -= dt
	if _goal_t > 0.0:
		return
	_goal_t = 0.5
	var c := Players._city()
	if c != null:
		c.send_escort(goal, peer if _lan_seat else 0)


# ------------------------------------------------------------------ riding along (as the heist crew)

func _riding() -> SpeederNode:
	var veh = player.get("vehicle")
	return veh if player.get("piloting") == true and veh is SpeederNode and is_instance_valid(veh) else null


## Climb on with you, ride, get off when you do. True while it is aboard.
func _ride_along() -> bool:
	if peer != Players.LOCAL:
		return _lan_ride_along()
	var veh := _riding()
	if seat != null:
		if not is_instance_valid(seat) or not alive() or not seat.npc_seats.values().has(body):
			seat = null                  # thrown clear (it burst): on foot again
			_seat_hp = -1.0
		elif veh != seat:
			seat.step_off(body, true)    # you got off on the left: it gets off on the right
			seat = null
			_seat_hp = -1.0
			return false
		else:
			return true
	if veh != null and alive() and body.global_position.distance_to(veh.model.position) <= c("board_m", 15.0):
		var free: Array = veh.free_rider_seats(body.global_position)
		if not free.is_empty() and veh.seat_npc(body, str(free[0])):
			seat = veh
			_seat_hp = float(veh.model.hp)
			rides += 1
			_bark("ride", true)
			return true
	return false


## Issue #1173: riding a LAN guest's speeder: carried on its seat where the host
## hears it (their game sets their copy of it on their own speeder); off when they get off.
func _lan_ride_along() -> bool:
	var r := _ride()
	if _lan_seat:
		if r.is_empty() or not alive():
			_lan_off()
			return false
		var at: Vector3 = (r.at as Vector3) + (r.up as Vector3) * 0.6 - (r.fwd as Vector3) * 0.9
		body.global_position = at
		body.velocity = (r.fwd as Vector3) * float(r.speed)
		return true
	if not r.is_empty() and alive() and body.global_position.distance_to(r.at) <= c("board_m", 15.0):
		_lan_seat = true
		body.stop()
		body.set_physics_process(false)
		_seat_hp = _guest_hull()
		rides += 1
		_bark("ride", true)
		return true
	return false


func _lan_off() -> void:
	if not _lan_seat:
		return
	_lan_seat = false
	_seat_hp = -1.0
	if body != null and is_instance_valid(body):
		body.set_physics_process(true)
		var n := _you_node()
		if n != null:
			body.global_position = n.global_position + n.global_basis.x * 1.4


func _tick_lan_ride_hits() -> void:
	if not _lan_seat or not alive():
		return
	var hp := _guest_hull()
	if _seat_hp >= 0.0 and hp >= 0.0 and hp < _seat_hp:
		var share := (_seat_hp - hp) * c("ride_hit_share", 0.5)
		if share >= 0.5:
			body.apply_damage(share)
			_hurt()
	_seat_hp = hp


## While it rides, a share of each hit your speeder takes lands on it too.
func _tick_ride_hits() -> void:
	if seat == null or not is_instance_valid(seat) or not alive():
		return
	var hp := float(seat.model.hp)
	if _seat_hp >= 0.0 and hp < _seat_hp:
		var share := (_seat_hp - hp) * c("ride_hit_share", 0.5)
		if share >= 0.5:
			body.apply_damage(share)
			_hurt()
	_seat_hp = hp


## On foot: a few steps behind you, running once you get ahead.
func _follow(dt: float) -> void:
	_walk_mode(dt)
	if _you_at() == Vector3.INF:
		return
	var d := body.global_position.distance_to(_you_at())
	var follow := c("follow_m", 3.0)
	body.clear_face()
	if d > follow + 1.0:
		body.go_to(_behind(follow), d > c("catch_up_m", 9.0))
		if d > c("catch_up_m", 9.0) * 2.0:
			_bark("walk")
	elif body.command.go_to != Vector3.INF:
		body.stop()


## Left too far behind for too long: lost.
func _check_left(dt: float) -> void:
	var d := body.global_position.distance_to(_you_at()) if _you_at() != Vector3.INF else INF
	if d <= c("leave_m", 140.0):
		_away_t = 0.0
		_warned = false
		return
	_away_t += dt
	if not _warned:
		_warned = true
		_toast(Escort.line("warn_left"))
	if _away_t >= c("leave_s", 30.0):
		_lose("left")


## The navmesh where it has a path, straight over open ground where it does not.
func _walk_mode(dt: float) -> void:
	if demo == null:
		return
	if _free_walk_left > 0.0:
		_free_walk_left -= dt
		if _free_walk_left <= 0.0:
			body.nav = demo.get("nav")
			body.free_walk = false
			_fails_seen = body.path_failures
		return
	if body.path_failures > _fails_seen:
		_fails_seen = body.path_failures
		body.nav = null
		body.free_walk = true
		_free_walk_left = 3.0


## A point `back` metres behind you (you face +Z), pulled in short of a wall.
func _behind(back: float) -> Vector3:
	var who := _you_node()
	if who == null:
		return _you_at()
	var fwd := who.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.01:
		fwd = Vector3.BACK
	var from: Vector3 = who.global_position
	var at: Vector3 = from - fwd.normalized() * back
	if who == player and player.is_inside_tree():
		var lift := Vector3(0, 0.5, 0)
		var q := PhysicsRayQueryParameters3D.create(from + lift, at + lift, 1)
		if player is CollisionObject3D:
			q.exclude = [player.get_rid()]
		var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty() and absf((hit.normal as Vector3).y) < 0.7:
			at = (hit.position as Vector3) - lift - (at - from).normalized() * 0.6
	return at + Vector3(0, 0.3, 0)


# ------------------------------------------------------------------ where to

## The destination in the world: dest_at, else from its data (a settlement's lift
## foot, or out past a centre's rock's foot toward where it joined you).
func dest_point() -> Vector3:
	if dest_at != Vector3.INF:
		return dest_at
	var d := Escort.dest()
	var at := Vector3.INF
	if d.has("settlement"):
		var st = demo.get("settlements") if demo != null else null
		if st != null and is_instance_valid(st):
			var s: Dictionary = st.place_by_id(str(d.settlement))
			if s.has("lift"):
				at = (s.rock as Transform3D) * Vector3(float(s.lift.x), float(s.lift.bottom), 0.0)
			elif s.has("xf"):
				at = (s.xf as Transform3D).origin
	elif d.has("centre"):
		var h = demo.get("heights") if demo != null else null
		if h != null and is_instance_valid(h):
			for e in h.centres:
				if str(e.id) != str(d.centre):
					continue
				var rock: Transform3D = e.rock
				var from := start_at if start_at != Vector3.INF else player.global_position
				var local := rock.affine_inverse() * from
				var dir := Vector2(local.x, local.z)
				dir = dir.normalized() if dir.length() > 0.1 else Vector2(1, 0)
				var r := float(e.plan.get("radius", 100.0)) + float(d.get("out_m", 18.0))
				at = rock * Vector3(dir.x * r, 0.0, dir.y * r)
				if ground != null:
					at = ground.surface_below(at + rock.basis.y * 300.0)
	if at != Vector3.INF:
		dest_at = at                     # it does not move
	return at


func _arrived() -> bool:
	var to := dest_point()
	if to == Vector3.INF:
		return false
	var here: Vector3 = seat.model.position if seat != null and is_instance_valid(seat) else body.global_position
	if _lan_seat:
		var r := _ride()
		if not r.is_empty():
			here = r.at                  # on a LAN guest's speeder: where it is now
	return here.distance_to(to) <= c("arrive_m", 30.0)


## Issue #1173: the escort was a LAN guest's: the pay, and the fixer's standing,
## are theirs (Escort.finish pays this game: put back here, sent to theirs).
func _finish_for(who: int, clean: bool) -> int:
	if who == Players.LOCAL:
		return Escort.finish(clean)
	var cr := WorldState.credits
	var st := WorldState.standing.duplicate()
	var got := Escort.finish(clean)
	WorldState.credits = cr
	var moved: Array = []
	for f in WorldState.standing:
		var d := int(WorldState.standing[f]) - int(st.get(f, 0))
		if d != 0:
			moved.append([str(f), d])
	WorldState.standing = st
	Players.apply(demo, who, { "credits": got, "standing": moved, "log": "Finished an escort for %d cr." % got })
	return got


# ------------------------------------------------------------------ the end

func _pay() -> void:
	if seat != null and is_instance_valid(seat):
		seat.step_off(body, true)
	seat = null
	_lan_off()
	_bark("arrive", true)
	paid = _finish_for(peer, hits == 0)
	outcome = "paid"
	_toast(Escort.line("paid") % paid)
	_end()


func _lose(why: String) -> void:
	if not Escort.lose(why):
		return
	outcome = why
	_toast(Escort.line("lost_" + why))
	if seat != null and is_instance_valid(seat) and alive():
		seat.step_off(body, true)
	seat = null
	_lan_off()
	_bark("lost", true)
	_end()


func _end() -> void:
	phase = Phase.DONE
	goal = {}
	_leaving = 0.0
	for e in gang:
		if str(e.state) == "chase" or str(e.state) == "pull":
			_give_up(e)


## No escort on: the courtier walks off and is gone.
func _wind_down(dt: float) -> void:
	goal = {}
	if phase == Phase.WAIT or phase == Phase.GO:
		phase = Phase.DONE                # called off from outside (a new game, a save loaded)
	if body == null:
		return
	if not is_instance_valid(body):
		body = null
		return
	if seat != null:
		if is_instance_valid(seat) and alive() and seat.npc_seats.values().has(body):
			seat.step_off(body, true)
		seat = null
	_lan_off()
	if _leaving <= 0.0 and not body.dead:
		_leaving = c("walk_off_s", 8.0)
		var from := _you_at() if _you_at() != Vector3.INF else player.global_position
		var away: Vector3 = body.global_position - from
		away.y = 0.0
		body.go_to(body.global_position + (away.normalized() if away.length() > 0.1 else Vector3.BACK) * 40.0)
		return
	_leaving -= dt
	if _leaving <= 0.0 or body.dead:
		_drop_body()


func _drop_body() -> void:
	if body != null and demo != null and demo.get("locals") is Array:
		(demo.locals as Array).erase(body)
	if body != null and is_instance_valid(body):
		if seat != null and is_instance_valid(seat) and seat.npc_seats.values().has(body):
			seat.step_off(body, true)
		body.queue_free()
	body = null
	seat = null
	_leaving = 0.0


# ------------------------------------------------------------------ the gang

## Partway along (gang.at_frac of the way from where it joined you, or gang.after_s
## riding): the gang comes, once an escort.
func _maybe_gang() -> void:
	var r := _ride()
	if ganged or (seat == null and not _lan_seat) or r.is_empty():
		return
	var to := dest_point()
	var frac := 0.0
	if to != Vector3.INF and start_at != Vector3.INF:
		frac = 1.0 - (r.at as Vector3).distance_to(to) / maxf(start_at.distance_to(to), 1.0)
	if frac >= g("at_frac", 0.35) or ride_s >= g("after_s", 45.0):
		send_gang()


## The gang: count speeders spawn_m behind you, out of sight, a bandit or two on
## each, riding you down at full boost. Returns how many came.
func send_gang() -> int:
	if ganged or demo == null or not demo.has_method("make_soldier"):
		return 0
	var mine := _ride()
	if mine.is_empty():
		return 0
	ganged = true
	var gc := Escort.gang_cfg()
	var span: Array = gc.get("count", [2, 3])
	var n := int(span[0]) + posmod(_run, int(span[-1]) - int(span[0]) + 1)
	var riders: Array = gc.get("riders", [1, 2])
	var up: Vector3 = mine.up
	var back: Vector3 = -(mine.fwd as Vector3)
	var side := back.cross(up).normalized()
	var made := 0
	for i in n:
		var at: Vector3 = (mine.at as Vector3) + back * g("spawn_m", 380.0) + side * (float(i) - float(n - 1) * 0.5) * g("spread_m", 24.0)
		if ground != null:
			at = ground.surface_below(at + up * 80.0)
		var sp := _speeder(str(gc.get("paint", "crimson")), at, mine.at)
		var seats: Array = ["driver"] + sp.seat_names().filter(func(sn): return str(sn) != "driver")
		var count := mini(int(riders[0]) + (i % (int(riders[-1]) - int(riders[0]) + 1)), seats.size())
		var crew: Array = []
		for k in count:
			_gang_n += 1
			var b: NpcBody = demo.make_soldier(str(gc.get("soldier", "city_bandit")), at, 0.0,
				"escort_gang_%d" % _gang_n, "npc:escort_gang/%d#%d" % [_run, _gang_n])
			if b == null:
				continue
			b.set_meta("escort_gang", _run)
			sp.seat_npc(b, str(seats[k]))
			crew.append(b)
		if not sp.npc_driven():
			for b in crew:
				b.queue_free()
			sp.queue_free()
			continue
		var skill := str(gc.get("skill", "getaway"))
		sp.brain = SpeederBrain.new(sp.model, skill, 1170 + i)
		sp.aim_error_deg = SpeederBrain.skill_block(skill).get("aim_error_deg", 6.0)
		sp.brain.may_boost = true
		sp.brain.route = sp.nav_route
		sp.brain.harass()
		var e := { "sp": sp, "riders": crew, "state": "chase", "t": 0.0, "far_t": 0.0 }
		sp.destroyed.connect(_on_gang_burst.bind(e))
		gang.append(e)
		made += 1
	if made > 0:
		_bark("gang", true)
		_toast(Escort.line("gang"))
	return made


## The gang speeders still riding (enemies on the map).
func gang_speeders() -> Array:
	var out: Array = []
	for e in gang:
		var sp = e.sp
		if str(e.state) in ["chase", "pull", "flee"] and sp is SpeederNode and is_instance_valid(sp) and not sp.is_queued_for_deletion():
			out.append(sp)
	return out


## Every bandit made for the gang, alive or not (tests, traces).
func bandits() -> Array:
	var out: Array = []
	for e in gang:
		out.append_array((e.riders as Array).filter(func(b): return is_instance_valid(b)))
	return out


func _tick_gang(dt: float) -> void:
	if gang.is_empty():
		return
	var r := _ride()
	var veh: SpeederNode = r.get("node") if not r.is_empty() else null
	var riding := not r.is_empty()
	var target: Vector3 = r.at if riding else (_you_at() if _you_at() != Vector3.INF else player.global_position)
	for e in gang:
		var sp = e.sp
		if str(e.state) in ["off", "gone"]:
			continue
		if not (sp is SpeederNode) or not is_instance_valid(sp):
			e.state = "gone"
			continue
		match str(e.state):
			"chase":
				if not sp.npc_driven() or sp.brain == null:
					_riders_off(e)
					continue
				if not riding:
					# You got off: pull up near you, then off and fight on foot.
					sp.brain.shoot_at = Vector3.INF
					sp.brain.park(sp.pull_up_spot(target, g("pull_up_m", 16.0)), sp.model.yaw)
					e.state = "pull"
					e.t = 0.0
					continue
				sp.brain.target_pos = target
				sp.brain.target_vel = (r.fwd as Vector3) * float(r.speed)
				if sp.brain.rammed_now:
					var block := SpeederBrain.skill_block(str(Escort.gang_cfg().get("skill", "getaway")))
					if veh != null:
						veh.bump(float(block.get("ram_slow", 0.55)), float(block.get("ram_damage", 8.0)))
					else:
						Players.apply(demo, peer, { "bump": [float(block.get("ram_slow", 0.55)), float(block.get("ram_damage", 8.0))] })
				if sp.model.position.distance_to(target) > g("give_up_m", 600.0):
					e.far_t = float(e.far_t) + dt
					if float(e.far_t) >= g("give_up_s", 8.0):
						_give_up(e)
				else:
					e.far_t = 0.0
			"pull":
				if riding and sp.brain != null:
					e.state = "chase"
					sp.brain.harass()
					continue
				e.t = float(e.t) + dt
				if sp.brain == null or sp.brain.done or float(e.t) >= g("pull_up_max_s", 6.0) \
						or sp.model.position.distance_to(target) <= g("pull_up_m", 16.0) + 4.0:
					_riders_off(e)
			"flee":
				if sp.model.position.distance_to(target) > g("give_up_m", 600.0) * 1.5:
					for b in e.riders:
						if is_instance_valid(b):
							b.queue_free()
					sp.queue_free()
					e.state = "gone"


## Off their speeder (pulled up): it stays, empty and rideable; they fight.
func _riders_off(e: Dictionary) -> void:
	var sp = e.sp
	if sp is SpeederNode and is_instance_valid(sp):
		sp.step_off()
		sp.brain = null
		sp.aim_error_deg = 0.0
		sp.set_meta("loose", true)
	e.state = "off"
	_fight(e.riders)


func _on_gang_burst(_at: Vector3, e: Dictionary) -> void:
	if str(e.state) in ["off", "gone"]:
		return
	e.state = "off"                      # thrown clear: they fight on foot
	_fight(e.riders)


## Given up (or the escort is over): drive off, away from you, and go.
func _give_up(e: Dictionary) -> void:
	var sp = e.sp
	if not (sp is SpeederNode) or not is_instance_valid(sp) or sp.brain == null:
		return
	e.state = "flee"
	sp.brain.target_pos = _you_at() if _you_at() != Vector3.INF else player.global_position
	sp.brain.shoot_at = Vector3.INF
	sp.brain.pace = 0.7
	sp.brain.flee()


## Bandits on foot fight you: a townsfolk of their own, already up, that costs no
## standing (they are a gang, not the city's people).
func _fight(riders: Array) -> void:
	var up: Array = riders.filter(func(b): return is_instance_valid(b) and not b.dead)
	if up.is_empty() or demo == null or not bool(demo.get("npc_brains")) or not demo.has_method("make_townsfolk"):
		return
	var folk = demo.make_townsfolk("EscortGang_%d" % _gang_n, up, "")
	if folk == null:
		return
	folk.standing = false
	folk.provoke()


func _speeder(paint: String, at: Vector3, face: Vector3) -> SpeederNode:
	var sp := SpeederNode.new()
	sp.setup(demo, ground, {}, true, paint)
	add_child(sp)
	var to := face - at
	sp.place(at, atan2(-to.x, -to.z))      # the hover faces (-sin yaw, -cos yaw)
	return sp



# ------------------------------------------------------------------ a LAN guest's courtier (#1173)

## A LAN guest carrying the host's courtier: its copy here sits on your speeder
## (drawn there each frame, after the host's word has moved it).
func _process(_dt: float) -> void:
	if not lan_seated or not Players.guest_here(demo) or player == null or not is_instance_valid(player):
		return
	var veh := _riding()
	var copy := _lan_copy()
	if veh == null or copy == null:
		return
	copy.global_position = veh.model.position + veh.model.up() * 0.6 - veh.model.forward() * 0.9
	copy.global_basis = Basis.looking_at(veh.model.forward(), veh.model.up())


func _lan_copy() -> NpcBody:
	var sc = demo
	for list in [sc.get("npcs"), sc.get("locals")]:
		if list is Array:
			for n in list:
				if n is NpcBody and is_instance_valid(n) and str(n.soldier_id) == str(Escort.cfg().get("soldier", "escort_squid")):
					return n
	return null
