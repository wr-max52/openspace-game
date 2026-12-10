extends Node
## Issue #1108: a race that starts from the road. Ride the Red Heights skyway's
## deck fast enough and now and then a racer already in its traffic drops in
## beside you and calls you on the comms: one lap of the ring, through whatever
## is on it, for a stake (road_crews/skyway.json, road_courses/skyway_ring.json).
##
##   the offer   while you ride the deck above `min_ms`, a roll every `check_s`
##               (`chance`, never sooner than `gap_s` after the last); the rival is
##               the nearest racer on the ring going your way (one nobody can see
##               is set down behind you); it matches your pace alongside, then
##               calls you. [Z] takes it; ignore it and it pulls away
##   the race    the buy-in is taken, a count over the comms, then one lap of the
##               ring back to where you both were. The rival is a traffic car at
##               race pace (TrafficSim.keen): it uses the passing lane and goes
##               through no car. Lines over the comms as the crews' are
##   the stake   win and you are paid the crew's multiple of it; lose and it is
##               gone. Off the deck (a ramp, the edge), stopped, or off your
##               speeder, and you forfeit. Your best ring lap is kept, as the
##               crews keep best laps (WorldState counter race_best_<course>)
##   booked      issue #1245: a racer in the Crown's cantina takes your stake on
##               foot (`book`); the next time you ride onto a raced deck the
##               rival pulls alongside at once (no roll, no gap) and the stake
##               is not taken again on [Z]. Not on a deck by `expire_s`, or the
##               offer waved off, and you get `refund` of it back

const CREW := "res://content/core/racing/road_crews/skyway.json"
const COURSES := "res://content/core/racing/road_courses/"

enum State { IDLE, PACING, OFFER, COUNT, RACE, AWAY }

const Players := preload("res://src/systems/world/city_players.gd")

## Tests: the roll always comes up.
static var force := false

var demo
var traffic                      ## SkywayTraffic: its sim and its tracks
var crew: Dictionary = {}
var course: Dictionary = {}
var rings: Array = []            ## track indices it is raced on
var courses: Array = []          ## every course the crew races (its "courses"), the first its home one
var course_of := {}              ## track index: its course
var state := State.IDLE
var peer := 0                    ## issue #1173: whose race (0 you, else a LAN guest's peer id: the host runs it for them)
var rival := -1                  ## the rival's car id (-1: none)
var ring := -1                   ## the track it is raced on
var stake := 0
var lap_len := 0.0
var you_m := 0.0                 ## how far round you have come since the start
var rival_m := 0.0
var race_t := 0.0
var offers := 0
var races := 0
var wins := 0
var losses := 0
var forfeits := 0
var said := ""                   ## the rival's last line (tests)
var result := ""                 ## "win", "lose", "forfeit" for the last race
var booked := false              ## issue #1245: a race paid for in the cantina, waiting for you on the deck
var booked_stake := 0            ## what was paid for it
var booked_left := 0.0           ## seconds till the booking lapses
var booked_refund := 0.5         ## the share of the stake you get back if it lapses
var no_shows := 0

var _t := 0.0
var _check_t := 0.0
var _last_t := -INF              ## when the last offer was
var _state_t := 0.0
var _along_t := 0.0
var _count := 0
var _you_i := -1                 ## your point on the ring, last step
var _you_s := 0.0
var _rival_s := 0.0
var _off_t := 0.0
var _stop_t := 0.0
var _chat_t := 0.0
var _chat_i := 0


func setup(town_demo, skyway_traffic) -> void:
	demo = town_demo
	traffic = skyway_traffic
	name = "SkywayRace"
	crew = read(CREW)
	courses.clear()
	for id in crew.get("courses", [crew.get("course", "skyway_ring")]):
		var cs := read(COURSES + str(id) + ".json")
		if not cs.is_empty():
			courses.append(cs)
	course = courses[0] if not courses.is_empty() else {}
	rings.clear()
	course_of.clear()
	if traffic == null or traffic.sim == null or course.is_empty():
		return
	for cs: Dictionary in courses:
		for ti in traffic.tracks.size():
			if (cs.get("circuits", []) as Array).has(str(traffic.tracks[ti].id)):
				rings.append(ti)
				course_of[ti] = cs


static func read(path: String) -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	return d if d is Dictionary else {}


func _c(key: String, fallback: float) -> float:
	return float((course.get("challenge", {}) as Dictionary).get(key, fallback))


func _r(key: String, fallback: float) -> float:
	return float((course.get("race", {}) as Dictionary).get(key, fallback))


func _physics_process(dt: float) -> void:
	if demo == null:
		return
	var p = demo.get("_player")
	var key: bool = p is Node3D and is_instance_valid(p) and not bool(p.get("locked")) and InputMap.has_action("bay_land") and Input.is_action_just_pressed("bay_land")
	if Players.guest_here(demo):
		# A LAN guest: the host's game runs it; [Z] on its offer is sent there.
		var c := Players._city()
		if key and c != null:
			c.send_accept()
		return
	if rings.is_empty():
		return
	# Issue #1173: idle, the offer may go to anyone riding (a LAN host's guests
	# too, taking turns); then it is theirs till it is over.
	if state == State.IDLE:
		var all: Array = Players.all(demo).filter(func(t): return bool(t.riding) and (not booked or int(t.peer) == Players.LOCAL))
		if all.is_empty():
			step(dt, Vector3.INF, Vector3.ZERO, false)
			return
		var t: Dictionary = all[int(_t / maxf(_c("check_s", 2.0), 0.1)) % all.size()]
		peer = int(t.peer)
		step(dt, t.at, t.vel, true)
		return
	var t := Players.of(demo, peer)
	if t.is_empty():
		step(dt, Vector3.INF, Vector3.ZERO, false)
	else:
		step(dt, t.at, t.vel if bool(t.riding) else Vector3.ZERO, bool(t.riding))
	if state == State.OFFER and peer == Players.LOCAL and key:
		accept()


## You, at `at` going `vel` (`riding`: on a speeder): the offer, the race.
func step(dt: float, at: Vector3, vel: Vector3, riding: bool) -> void:
	_t += dt
	_state_t += dt
	if booked and state == State.IDLE:
		booked_left -= dt
		if booked_left <= 0.0:
			_lapse()
			return
	match state:
		State.IDLE:
			_look_for_offer(dt, at, vel, riding)
		State.PACING, State.OFFER:
			_pace(dt, at, vel, riding)
		State.COUNT:
			_pace(dt, at, vel, riding)
			if state == State.COUNT and _state_t >= _r("count_s", 1.0) * float(_count + 1):
				var counts: Array = crew.get("lines", {}).get("count", ["3", "2", "1", "Go!"])
				_say(str(counts[mini(_count, counts.size() - 1)]))
				_count += 1
				if _count >= counts.size():
					_go(at)
		State.RACE:
			_race(dt, at, vel, riding)
		State.AWAY:
			if _state_t >= _c("pull_away_s", 8.0):
				_release()


# ------------------------------------------------------------------ the offer

func _look_for_offer(dt: float, at: Vector3, vel: Vector3, riding: bool) -> void:
	if not riding:
		return
	# Booked in the cantina: the rival is waiting for you, no roll, no gap.
	if not booked:
		if vel.length() < _c("min_ms", 16.0) or _t - _last_t < _c("gap_s", 240.0):
			return
		if Escort.on():
			return                       # issue #1170: no race offer with an escort on
		_check_t += dt
		if _check_t < _c("check_s", 2.0):
			return
		_check_t = 0.0
		if not force and randf() >= _c("chance", 0.12):
			return
	# A course going your way, and you on its deck: of them all (the ring's
	# south side is the Grand Tour's too), the one with the nearest racer.
	var best_ti := -1
	var loc: Array = []
	var models: Array = crew.get("models", ["racer"])
	var pick = null
	var pick_d := _c("find_m", 1200.0)
	var home := course
	for ti in rings:
		course = course_of.get(ti, home)       # (its own off_deck numbers)
		var l := locate(ti, at, -1)
		if l.is_empty() or not _on_deck(l):
			continue
		var tr: Dictionary = traffic.tracks[ti]
		if vel.dot((tr.tans as PackedVector3Array)[int(l[0])]) <= 0.0:
			continue
		var len := float(tr.len)
		for c in traffic.sim.cars:
			if c.track != ti or c.out_s > 0.0 or not models.has(c.model):
				continue
			var d := absf(fposmod(float(c.s) - float(l[1]) + len * 0.5, len) - len * 0.5)
			if d < pick_d:
				pick_d = d
				pick = c
				best_ti = ti
				loc = l
	course = home
	if pick == null:
		return
	course = course_of.get(best_ti, home)
	ring = best_ti
	rival = int(pick.id)
	_you_i = int(loc[0])
	_you_s = float(loc[1])
	offers += 1
	_last_t = _t
	var sim = traffic.sim
	sim.keen(rival, true, _r("pace_ms", 33.0), _r("limit_x", 1.22))
	# One nobody can see drops in behind you; one in sight comes up as it is.
	if not traffic.nodes.has(rival):
		_drop_in(pick, float(loc[2]), vel.length())
	_go_to(State.PACING)


## Set the rival down `drop_in_m` behind you (out of the camera's sight), in the
## lane you are not in (`lat`: you, right of the ring's line), clear of the cars
## there, going a little faster than you (`v`).
func _drop_in(c, lat: float, v: float) -> void:
	var sim = traffic.sim
	var tr: Dictionary = traffic.tracks[ring]
	var len := float(tr.len)
	var pass_lat := -(float(traffic.cfg.get("lane_m", 5.4)) - float(traffic.cfg.get("pass_m", 2.0)))
	var lane := pass_lat if lat > pass_lat * 0.5 else 0.0
	var back := _c("drop_in_m", 45.0)
	for _k in 8:
		c.s = fposmod(_you_s - back, len)
		c.lat = lane
		c.lat_to = lane
		sim._place(c)
		var clear := true
		for o in sim.cars:
			if o != c and o.out_s <= 0.0 and (o.pos as Vector3).distance_to(c.pos) < 14.0:
				clear = false
				break
		if clear:
			break
		back += 12.0
	c.v = v + 4.0
	c.goal = c.v
	c.zone = -1
	c.waiting = false


## The rival matches your pace beside you; alongside long enough, it calls you.
func _pace(dt: float, at: Vector3, vel: Vector3, riding: bool) -> void:
	var c = _car()
	var l := locate(ring, at, _you_i)
	if c == null or l.is_empty():
		_pull_away()
		return
	_you_i = int(l[0])
	var tr: Dictionary = traffic.tracks[ring]
	var len := float(tr.len)
	var tan: Vector3 = (tr.tans as PackedVector3Array)[_you_i]
	var gap := fposmod(float(l[1]) - float(c.s) + len * 0.5, len) - len * 0.5    # +: you are ahead of it
	var yours := maxf(0.0, vel.dot(tan))
	c.chase_v = clampf(yours + gap * 0.6, 3.0, _r("pace_ms", 33.0))
	if state == State.COUNT:
		if not riding or not _on_deck(l):
			_say(_line("forfeit"))
			_pull_away()
		return
	if absf(gap) < _c("alongside_m", 10.0):
		_along_t += dt
	else:
		_along_t = 0.0
	if state == State.PACING:
		if _along_t >= _c("alongside_s", 1.5):
			_say(_pick("booked" if booked and crew.get("lines", {}).has("booked") else "challenge"))
			_prompt(_line("booked_prompt" if booked and crew.get("lines", {}).has("booked_prompt") else "prompt"))
			_go_to(State.OFFER)
		elif _state_t > 60.0 or not riding:
			_pull_away()                           # it never caught you
	elif state == State.OFFER and (_state_t >= _c("offer_s", 8.0) or not riding or not _on_deck(l)):
		_say(_pick("wave_off"))
		if booked:
			_lapse()                               # paid for, then waved off
		_pull_away()


## Take it: the buy-in, then the count.
func accept() -> bool:
	if state != State.OFFER:
		return false
	if booked:
		stake = booked_stake                       # paid in the cantina: not taken twice
		booked = false
		booked_stake = 0
	else:
		var buy := int(crew.get("rules", {}).get("buy_in", 250))
		if Players.credits(peer) < buy:
			_say(_line("poor"))
			_pull_away()
			return false
		Players.apply(demo, peer, { "credits": -buy })
		stake = buy
	races += 1
	_count = 0
	_say(_pick("accept"))
	_go_to(State.COUNT)
	return true


# ------------------------------------------------------------------ booked

## Issue #1245: a race paid for on foot (the Crown's racer takes `paid` now).
## The next ride onto a raced deck brings the rival straight alongside; not
## there within `expire_s` and `refund` of it comes back. False if a race is on
## or one is booked already.
func book(paid: int, expire_s := 600.0, refund := 0.5) -> bool:
	if booked or state != State.IDLE:
		return false
	booked = true
	booked_stake = paid
	booked_left = expire_s
	booked_refund = clampf(refund, 0.0, 1.0)
	return true


## The booking lapses: `booked_refund` of the stake back, the rest kept.
func _lapse() -> void:
	if not booked:
		return
	booked = false
	no_shows += 1
	var back := int(round(float(booked_stake) * booked_refund))
	booked_stake = 0
	if back > 0:
		WorldState.credits += back
	if demo != null:
		Players.toast(demo, Players.LOCAL, str(crew.get("lines", {}).get("no_show", "No show. {back} cr back.")).format({ "back": back }), 4.0)


# ------------------------------------------------------------------ the race

## Go: from where you both are, once round.
func _go(at: Vector3) -> void:
	var c = _car()
	var l := locate(ring, at, _you_i)
	if c == null or l.is_empty():
		_pull_away()
		return
	c.chase_v = -1.0                               # race pace
	var tr: Dictionary = traffic.tracks[ring]
	lap_len = _r("lap_m", 0.0) if _r("lap_m", 0.0) > 0.0 else float(tr.len)
	_you_i = int(l[0])
	_you_s = float(l[1])
	_rival_s = float(c.s)
	you_m = 0.0
	rival_m = 0.0
	race_t = 0.0
	_off_t = 0.0
	_stop_t = 0.0
	_chat_t = 0.0
	result = ""
	_go_to(State.RACE)


func _race(dt: float, at: Vector3, vel: Vector3, riding: bool) -> void:
	race_t += dt
	var c = _car()
	var tr: Dictionary = traffic.tracks[ring]
	var len := float(tr.len)
	if c != null:
		rival_m += fposmod(float(c.s) - _rival_s + len * 0.5, len) - len * 0.5
		_rival_s = float(c.s)
	var l := locate(ring, at, _you_i)
	var on := not l.is_empty() and _on_deck(l)
	if not l.is_empty():
		_you_i = int(l[0])
		you_m += fposmod(float(l[1]) - _you_s + len * 0.5, len) - len * 0.5
		_you_s = float(l[1])
	# Forfeits: off the deck, stopped, or off your speeder.
	_off_t = 0.0 if on else _off_t + dt
	_stop_t = _stop_t + dt if vel.length() < _r("stop_ms", 4.0) else 0.0
	if not riding or _off_t >= _r("off_deck_s", 1.2) or _stop_t >= _r("stop_s", 3.0):
		_end("forfeit")
		return
	if you_m >= lap_len:
		_end("win")
		return
	if rival_m >= lap_len:
		_end("lose")
		return
	_chat_t += dt
	if _chat_t >= _r("chatter_s", 11.0):
		_chat_t = 0.0
		var lines: Array = crew.get("lines", {}).get("chatter_ahead" if rival_m > you_m else "chatter_behind", [])
		if not lines.is_empty():
			_say(str(lines[_chat_i % lines.size()]))
			_chat_i += 1


func _end(how: String) -> void:
	result = how
	var pot := stake * int(crew.get("rules", {}).get("multiple", 3))
	match how:
		"win":
			wins += 1
			Players.apply(demo, peer, { "credits": pot, "log": "Won a ring lap on the skyway for %d cr." % pot })
			_say(_line("win").format({ "pot": pot }))
			_best(race_t)
		"lose":
			losses += 1
			_say(_line("lose"))
			if you_m >= lap_len * 0.98:
				_best(race_t)
		_:
			forfeits += 1
			_say(_line("forfeit"))
	_pull_away()


## A ring lap: your best is kept as the crews keep theirs.
func _best(seconds: float) -> void:
	var key := "race_best_" + str(course.get("id", "skyway_ring"))
	var ms := int(seconds * 1000.0)
	if peer != Players.LOCAL:
		Players.apply(demo, peer, { "best": [key, ms] })     # kept on their game if it is their best
		return
	var had := int(WorldState.counters.get(key, 0))
	if had <= 0 or ms < had:
		WorldState.counters[key] = ms
		_prompt(_line("best").format({ "time": "%d:%04.1f" % [int(seconds) / 60, fmod(seconds, 60.0)] }))


func best_lap() -> float:
	return float(WorldState.counters.get("race_best_" + str(course.get("id", "skyway_ring")), 0)) / 1000.0


# ------------------------------------------------------------------ the rival

func _car():
	if rival < 0 or traffic == null or traffic.sim == null or rival >= traffic.sim.cars.size():
		return null
	var c = traffic.sim.cars[rival]
	return c if c.out_s <= 0.0 else null


## It goes on at race pace for a while, then back to its own ways.
func _pull_away() -> void:
	var c = _car()
	if c != null:
		c.chase_v = -1.0
	_go_to(State.AWAY)


func _release() -> void:
	if rival >= 0 and traffic != null and traffic.sim != null:
		traffic.sim.keen(rival, false)
	rival = -1
	ring = -1
	_go_to(State.IDLE)


func _go_to(s: State) -> void:
	state = s
	_state_t = 0.0
	_along_t = 0.0


# ------------------------------------------------------------------ the ring

## Where `at` is on track `ti`: [point index, m along it, m off its line across,
## m above it], or [] when it is nowhere near. `hint`: last step's index (-1: look
## along the whole track).
func locate(ti: int, at: Vector3, hint: int) -> Array:
	if ti < 0:
		return []
	var tr: Dictionary = traffic.tracks[ti]
	var n := int(tr.n)
	var pts: PackedVector3Array = tr.pts
	var best := -1
	var bd := INF
	# Near last step's point, else every third point along the whole track.
	var ks := range(-60, 61) if hint >= 0 else range(0, n, 3)
	for k in ks:
		var j := posmod(maxi(hint, 0) + k, n)
		var d := pts[j].distance_squared_to(at)
		if d < bd:
			bd = d
			best = j
	if best < 0:
		return []
	# Settle on the nearest point round it.
	for k in range(-3, 4):
		var j := posmod(best + k, n)
		var d := pts[j].distance_squared_to(at)
		if d < bd:
			bd = d
			best = j
	var rel := at - pts[best]
	var up: Vector3 = (tr.ups as PackedVector3Array)[best]
	var tan: Vector3 = (tr.tans as PackedVector3Array)[best]
	var along := clampf(rel.dot(tan), -float(tr.step), float(tr.step))
	return [best, fposmod(float(best) * float(tr.step) + along, float(tr.len)), rel.dot((tr.rights as PackedVector3Array)[best]), rel.dot(up)]


func _on_deck(l: Array) -> bool:
	return absf(float(l[3])) < _r("off_deck_up_m", 3.0) and absf(float(l[2])) < _r("off_deck_side_m", 13.0)


# ------------------------------------------------------------------ the comms

func _line(key: String) -> String:
	var v = crew.get("lines", {}).get(key, "")
	var st := booked_stake if booked else (stake if stake > 0 else _buy())
	return str(v[0] if v is Array and not v.is_empty() else v).format({ "stake": st, "pot": st * int(crew.get("rules", {}).get("multiple", 3)), "lap": _lap() })


func _pick(key: String) -> String:
	var v = crew.get("lines", {}).get(key, [])
	var list: Array = v if v is Array else [v]
	if list.is_empty():
		return ""
	var b := booked_stake if booked else _buy()
	return str(list[randi() % list.size()]).format({ "stake": b, "pot": b * int(crew.get("rules", {}).get("multiple", 3)), "lap": _lap() })


## What the racer calls the course being raced ("the ring", "the East Loop").
func _lap() -> String:
	return str(course.get("lap", "the ring"))


func _buy() -> int:
	return int(crew.get("rules", {}).get("buy_in", 250))


## Over the comms: the crews' scratchy radio voice from its speeder, and a caption.
func _say(text: String) -> void:
	said = text
	if text == "":
		return
	Players.toast(demo, peer, "%s: %s" % [str(crew.get("name", "Racer")), text], 3.0, true)
	var node = traffic.nodes.get(rival) if traffic != null and rival >= 0 else null
	var voice = Engine.get_main_loop().root.get_node_or_null(^"NpcVoice") if Engine.get_main_loop() is SceneTree else null
	if voice != null and node != null and is_instance_valid(node):
		var profile: String = voice.profile_for_npc("skyway_racer_%d" % rival, crew)
		voice.speak(text, profile, str(crew.get("voice_mood", "")), node, false, false, false, true)


func _prompt(text: String) -> void:
	Players.toast(demo, peer, text, _c("offer_s", 8.0))
