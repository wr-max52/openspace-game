class_name MarketRunStreet
extends Node
## Issue #1171: the market run on a city's streets (MarketRun is the job itself).
## Heights makes one for the planet once a quarter has life.
##
##   keepers    the keeper the run wants (MarketRun.keeper) gets an [E] prompt
##              within reach_m, on foot: they hand you the goods, or take them
##              and the fixer pays. Keepers at stalls with no vendor, so the
##              stall's own [E] (GearController) never sits on top of it.
##   halts      while you carry the goods, a guard of whoever holds the port who
##              sees you within spot_m (CityHeat.seen_by) rolls halt_chance, once
##              a guard a run (less with good standing with the holder:
##              standing_cut). Halted, the guard walks up (Garrison.halts) and,
##              once you stand still near them, the choice card:
##                comply  they search you (MarketRun.search)
##                talk    the ramp checkpoint's bluff: the guard's card on the bar's
##                        ConversationHost (let_go or search; insults lead to a
##                        search). With no host (headless) bluff_chance decides
##                run     the holder's alarm and the city heat chase (CityHeat);
##                        lose them and the run goes on. Walking off past run_m
##                        from a guard who halted you is running too.
##   keep_m     a cargo droid holding the goods left further than this: the run
##              is lost (MarketRun.check). Goods gone from you at all: lost.
##
## One at a time with the street events (StreetEvents.busy) and never while a talk
## is open. Numbers and lines: MarketRun.cfg().
##
## LAN (#1173): every game runs the keepers for its own player (a guest's finds the
## keeper by its post among the host's people it shows) and checks the goods on
## whoever holds them (MarketRun.mine). The halts are the host's: its guards halt
## the host, and a guest who holds the goods (their wallet says so) the same way,
## once a guard a run: the guard watches that guest (NpcBody.held_on) and walks up;
## the guest stands still for lan_wait_s and is searched in their own game
## (CityPlayers fx "search"), or goes past run_m and the heat's chase is on them.
## A guest gets no card: standing for it is complying.

enum Halt { NONE, WALK, CARD, TALK }

var demo                          ## town_demo.gd
var heights                       ## the Heights node
var hud: CheckpointHud
var halt := Halt.NONE
var guard: NpcBody                ## the guard who halted you
var garrison                      ## their Garrison
var halts := 0                    ## (tests, traces)
var searches := 0
var bluffs := 0
var runs := 0
var verdict := ""                 ## the last halt's end: "search", "let_go", "run", "gave_up"
var force_halt := false           ## tests: the next guard who sees you halts you, whatever the roll
var force_bluff := ""             ## tests: "let_go" or "search" for a bluff with no host
var host                          ## ConversationHost (the bar's) while a bluff is talked
var spot: TalkSpot
var rolled: Dictionary = {}       ## guard instance id -> true: rolled this run
var _run_key := -1                ## WorldState.smuggle.run that `rolled` is for
var _tick := 0.0
var _t := 0.0
var _lines := 0
var _insults := 0
var _insults_seen := 0
var _was_talking := false
var lan := {}                     ## host: guest peer -> { guard, t, still } while a guard has them halted
var lan_rolled := {}              ## host: "peer:guard id" -> true, rolled this run
const Players := preload("res://src/systems/world/city_players.gd")


static func n(key: String, fallback: float) -> float:
	return MarketRun.n(key, fallback)


static func line(key: String) -> String:
	return MarketRun.line(key)


## The QuarterLife whose posts begin like `post` ("crown_quarter/..."), or null.
static func life_of(heights_node, post: String):
	if heights_node == null or not is_instance_valid(heights_node):
		return null
	var place := post.get_slice("/", 0)
	for e in heights_node.centres:
		var l = (e as Dictionary).get("life")
		if l != null and is_instance_valid(l) and str(l.place) == place:
			return l
	return null


## Where the keeper at `post` stands (ObjectiveHud's "keeper:<post>"), INF when unknown.
static func keeper_pos(heights_node, post: String) -> Vector3:
	var l = life_of(heights_node, post)
	if l != null:
		return l.keeper_pos(post)
	var g := _shown_keeper(heights_node, post)
	return g.global_position if g != null else Vector3.INF


## A LAN guest: the keeper at `post` among the host's people this game shows.
static func _shown_keeper(heights_node, post: String) -> NpcBody:
	var d = heights_node.get("demo") if heights_node != null and is_instance_valid(heights_node) else null
	if d == null or not d.has_method("npc"):
		return null
	var g = d.npc(post)
	return g if g is NpcBody and is_instance_valid(g) and not g.dead else null


func setup(town_demo, heights_node) -> void:
	demo = town_demo
	heights = heights_node
	name = "MarketRunStreet"
	hud = CheckpointHud.new()
	add_child(hud)
	hud.chosen.connect(choose)


func _player() -> CharacterBody3D:
	var p = demo.get("_player") if demo != null else null
	return p if p is CharacterBody3D and is_instance_valid(p) else null


## You, or the speeder you ride.
func _player_at() -> Vector3:
	var p := _player()
	if p == null:
		return Vector3.INF
	if bool(p.get("piloting")) and p.get("vehicle") is SpeederNode:
		return (p.vehicle as SpeederNode).model.position
	return p.global_position


func _speed() -> float:
	var p := _player()
	if p == null:
		return 0.0
	if bool(p.get("piloting")) and p.get("vehicle") is SpeederNode:
		return (p.vehicle as SpeederNode).threat_velocity().length()
	return p.velocity.length()


func _physics_process(dt: float) -> void:
	if demo == null:
		return
	if not MarketRun.on():
		if halt != Halt.NONE:
			_end_halt("")
		_end_lan_all()
		return
	var s := WorldState.smuggle
	if int(s.get("run", 0)) != _run_key:
		_run_key = int(s.get("run", 0))
		rolled.clear()                    # a new run: every guard rolls again
	if str(s.get("location", "")) != WorldState.current_town_id():
		return
	var lost := MarketRun.check(droid_far())
	if lost != "":
		_toast(line(lost))
		_end_halt("")
		return
	_tick_prompt()
	if Players.guest_here(demo):
		return                            # a LAN guest: the host's guards do the halting
	if NetSession.is_host():
		_tick_lan(dt)
	match halt:
		Halt.WALK:
			_walk_step(dt)
		Halt.CARD:
			_card_step()
		Halt.TALK:
			_talk_step()
		_:
			_tick += dt
			if _tick >= n("look_s", 0.5):
				_tick = 0.0
				try_halt()


# ------------------------------------------------------------------ the keepers

## The keeper the run wants now, built and alive, else null.
func keeper_body() -> NpcBody:
	var post := str(MarketRun.keeper().get("post", ""))
	var l = life_of(heights, post) if post != "" else null
	if l != null:
		return l.keeper_body(post)
	return _shown_keeper(heights, post) if post != "" else null


func _tick_prompt() -> void:
	var p := _player()
	if p == null or bool(p.get("piloting")) or halt != Halt.NONE:
		return
	var g := keeper_body()
	if g == null or p.global_position.distance_to(g.global_position) > n("reach_m", 2.6):
		return
	var gear = demo.get("gear")
	if gear == null or not gear.focus.is_empty() or gear.get("hud") == null:
		return
	var who := str(MarketRun.keeper().get("name", "the keeper"))
	gear.hud.set_prompt(line("prompt_hand" if MarketRun.picked() else "prompt_pick") % who)
	if not bool(p.get("locked")) and InputMap.has_action("interact") and Input.is_action_just_pressed("interact"):
		interact(g)


## [E] at the keeper: take the goods, or hand them over and be paid.
func interact(g: NpcBody = null) -> bool:
	if MarketRun.picked():
		var pay := MarketRun.hand_over()
		if pay <= 0:
			_toast(line("short"))
			return false
		_say(g, line("keeper_thanks"))
		_toast(line("paid") % pay)
		return true
	if not MarketRun.pick_up():
		_toast(line("full"))
		return false
	_say(g, line("keeper_hands"))
	_toast(line("picked") % WorldState.smuggle_goods_text())
	return true


## A cargo droid holding the goods is out past keep_m (only droids that are out
## walking with you: one not built while you ride is not "left behind").
func droid_far() -> bool:
	var item := str(WorldState.smuggle.get("item", ""))
	var dc = demo.get("droids") if demo != null else null
	var at := _player_at()
	if dc == null or not is_instance_valid(dc) or at == Vector3.INF:
		return false
	for d in WorldState.droids.owned:
		if int((d.get("cargo", {}) as Dictionary).get(item, 0)) <= 0:
			continue
		var u = dc.companions.get(int(d.get("uid", -1)))
		if u is Node3D and is_instance_valid(u) and (u as Node3D).global_position.distance_to(at) > n("keep_m", 40.0):
			return true
	return false


# ------------------------------------------------------------------ halts

func _heat():
	var h = heights.get("heat") if heights != null and is_instance_valid(heights) else null
	return h if h != null and is_instance_valid(h) else null


## Whose standing a street search moves: the port's holder.
func holder_faction() -> String:
	var h = _heat()
	var who: String = h._holder_here() if h != null else "locals"
	return "locals" if who == "locals" else "imperial_remnant"


## A guard who sees you may call a halt: their roll, once a run.
func try_halt() -> bool:
	if halt != Halt.NONE or not MarketRun.held_here():
		return false
	var h = _heat()
	if h == null or h.alarm_up() or h.state == GateChase.State.CHASE:
		return false
	var st = heights.get("street")
	if st != null and is_instance_valid(st) and st.busy():
		return false                      # one thing at a time on the street
	var bar = demo.get("bar")
	if bar != null and is_instance_valid(bar) and bar.has_method("is_talking") and bar.is_talking():
		return false
	var at := _player_at()
	if at == Vector3.INF:
		return false
	var g: NpcBody = h.seen_by(at, n("spot_m", 18.0), true)
	if g == null or rolled.has(g.get_instance_id()):
		return false
	rolled[g.get_instance_id()] = true
	if not force_halt and randf() >= halt_chance():
		return false
	force_halt = false
	return start_halt(g)


## halt_chance, cut by your standing with the holder (good standing only).
func halt_chance() -> float:
	var st := float(WorldState.standing.get(holder_faction(), 0)) / 100.0
	return n("halt_chance", 0.35) * (1.0 - n("standing_cut", 0.5) * clampf(st, 0.0, 1.0))


## Guard `g` calls a halt and walks up to you.
func start_halt(g: NpcBody) -> bool:
	var h = _heat()
	var gar = h.garrison() if h != null else null
	if g == null or gar == null or not gar.members.has(g):
		return false
	garrison = gar
	guard = g
	halt = Halt.WALK
	halts += 1
	_t = 0.0
	verdict = ""
	garrison.halts[g] = n("talk_m", 2.2)
	_say(g, line("halt"), true)
	_toast(line("halt"))
	return true


func _guard_ok() -> bool:
	return guard != null and is_instance_valid(guard) and not guard.dead and not guard.hostile


func _dist() -> float:
	var at := _player_at()
	return guard.global_position.distance_to(at) if _guard_ok() and at != Vector3.INF else INF


func _walk_step(dt: float) -> void:
	_t += dt
	if not _guard_ok():
		_end_halt("gave_up")
		return
	var d := _dist()
	if d <= n("talk_m", 2.2) + 0.8 and _speed() < n("stop_ms", 1.6):
		open_card()
	elif d > n("run_m", 30.0):
		run_off()
	elif _t > n("walk_up_s", 20.0):
		_end_halt("gave_up")              # never got to you: they let it go


## The choice card: comply, talk, run.
func open_card() -> void:
	halt = Halt.CARD
	_t = 0.0
	var who := _guard_name()
	_say(guard, line("ask"))
	if hud == null:
		return
	hud.say(who, line("ask"), 4.0)
	hud.show_card(line("card_title") % who if "%s" in line("card_title") else line("card_title"), [
		{ "id": "comply", "label": line("choice_comply"), "enabled": true },
		{ "id": "talk", "label": line("choice_talk"), "enabled": true },
		{ "id": "run", "label": line("choice_run"), "enabled": true },
	])


func _card_step() -> void:
	if not _guard_ok():
		_end_halt("gave_up")
	elif _dist() > n("run_m", 30.0):
		run_off()


## A card choice (the card, or tests).
func choose(id: String) -> bool:
	if halt != Halt.WALK and halt != Halt.CARD:
		return false
	if hud != null:
		hud.hide_card()
	match id:
		"comply":
			_search()
		"talk":
			_bluff()
		"run":
			run_off()
		_:
			return false
	return true


func _search() -> void:
	searches += 1
	var took := MarketRun.search(holder_faction())
	var said := line("search_took") % ", ".join(PackedStringArray(took)) if not took.is_empty() else line("search_clean")
	_say(guard, said)
	_toast(said)
	_end_halt("search")


## Talk your way out: the guard's card on the bar's host, else the dice.
func _bluff() -> void:
	bluffs += 1
	if _open_talk():
		halt = Halt.TALK
		return
	var kind := force_bluff if force_bluff != "" else ("let_go" if randf() < n("bluff_chance", 0.4) else "search")
	decide(kind)


## The guard's verdict on a bluff (the AI's, the game's, or the dice).
func decide(kind: String) -> bool:
	if halt == Halt.NONE or not kind in ["let_go", "search"]:
		return false
	var said := line("let_go")
	if kind == "search":
		var took := MarketRun.search(holder_faction())
		searches += 1
		said = line("search_took") % ", ".join(PackedStringArray(took)) if not took.is_empty() else line("search_clean")
	_say(guard, said)
	_toast(said)
	_close_talk(said)
	_end_halt(kind)
	return true


## Off you go before they are done with you: their alarm, and the heat's chase.
func run_off() -> void:
	runs += 1
	if hud != null:
		hud.hide_card()
	_close_talk("")
	var at := guard.global_position if _guard_ok() else _player_at()
	_end_halt("run")
	var h = _heat()
	if h != null:
		h._alarm(at, "market_run")
	_toast(line("run"))


func _end_halt(why: String) -> void:
	if garrison != null and is_instance_valid(garrison) and guard != null:
		garrison.halts.erase(guard)
	if halt == Halt.CARD and hud != null:
		hud.hide_card()
	if why != "":
		verdict = why
	halt = Halt.NONE
	guard = null
	_t = 0.0


# ------------------------------------------------------------------ a LAN guest's halts (#1173)

## The host: a guard who sees a guest holding the goods may halt them (their own
## roll, once a guard a run); a halted guest is walked up to, then searched or chased.
func _tick_lan(dt: float) -> void:
	for peer in lan.keys():
		_lan_step(int(peer), dt)
	_lan_look_t += dt
	if _lan_look_t < n("look_s", 0.5):
		return
	_lan_look_t = 0.0
	var h = _heat()
	var c := Players._city()
	if h == null or c == null or h.alarm_up() or h.state == GateChase.State.CHASE:
		return
	for peer in c.wallets:
		if lan.has(peer) or not bool(c.wallets[peer].get("run", false)):
			continue
		var t := Players.guest(int(peer))
		if t.is_empty():
			continue
		var g: NpcBody = h.seen_by(t.at, n("spot_m", 18.0), true)
		if g == null or _busy_guard(g):
			continue
		var key := "%d:%d" % [int(peer), g.get_instance_id()]
		if lan_rolled.has(key):
			continue
		lan_rolled[key] = true
		if not force_halt and randf() >= n("halt_chance", 0.35):
			continue
		force_halt = false
		start_lan_halt(int(peer), g)


var _lan_look_t := 0.0


func _busy_guard(g: NpcBody) -> bool:
	if g == guard:
		return true
	for e in lan.values():
		if e.guard == g:
			return true
	return false


## Guard `g` halts guest `peer`: watches them and walks up.
func start_lan_halt(peer: int, g: NpcBody) -> bool:
	var h = _heat()
	var gar = h.garrison() if h != null else null
	var b := Players.body(demo, peer)
	if g == null or gar == null or not gar.members.has(g) or b == null:
		return false
	garrison = gar
	g.held_on = b
	garrison.halts[g] = n("talk_m", 2.2)
	lan[peer] = { "guard": g, "t": 0.0, "still": 0.0 }
	halts += 1
	_say(g, line("halt"), true)
	Players.toast(demo, peer, line("halt"))
	return true


func _lan_step(peer: int, dt: float) -> void:
	var e: Dictionary = lan[peer]
	var g: NpcBody = e.guard
	var t := Players.guest(peer)
	if g == null or not is_instance_valid(g) or g.dead or g.hostile or t.is_empty():
		_end_lan(peer)
		return
	e.t = float(e.t) + dt
	var d := g.global_position.distance_to(t.at)
	if d > n("run_m", 30.0):
		runs += 1
		var h = _heat()
		var at := g.global_position
		_end_lan(peer)
		if h != null:
			if h.state != GateChase.State.CHASE:
				h.chase_peer = peer
			h._alarm(at, "market_run")
		Players.toast(demo, peer, line("run"))
		return
	var near := d <= n("talk_m", 2.2) + 1.5
	if near and (t.vel as Vector3).length() < n("stop_ms", 1.6):
		if float(e.still) == 0.0:
			_say(g, line("ask"))
			Players.toast(demo, peer, line("lan_stand"))
		e.still = float(e.still) + dt
		if float(e.still) >= n("lan_wait_s", 3.0):
			searches += 1
			verdict = "search"
			Players.apply(demo, peer, { "search": {
				"faction": holder_faction(), "found": int(MarketRun.cfg().get("standing", {}).get("search_found", -4)),
				"clean": 0, "why": line("standing_found"), "took": line("search_took"), "none": line("search_clean") } })
			_end_lan(peer)
	elif float(e.t) > n("walk_up_s", 20.0):
		verdict = "gave_up"
		_end_lan(peer)


func _end_lan(peer: int) -> void:
	var e: Dictionary = lan.get(peer, {})
	lan.erase(peer)
	var g = e.get("guard")
	if g is NpcBody and is_instance_valid(g):
		g.held_on = null
		if garrison != null and is_instance_valid(garrison):
			garrison.halts.erase(g)


func _end_lan_all() -> void:
	for peer in lan.keys():
		_end_lan(int(peer))
	lan_rolled.clear()


func _guard_name() -> String:
	if _guard_ok() and str(guard.display_name) != "":
		return str(guard.display_name)
	return line("guard")


# ------------------------------------------------------------------ the bluff, talked

func _open_talk() -> bool:
	var h = demo.get("bar") if demo != null else null
	if h == null or not is_instance_valid(h) or not h.has_method("add_spot") or not _guard_ok():
		return false
	host = h
	var tc: Dictionary = MarketRun.cfg().get("talk", {})
	var brain := NpcBrain.new(null, str(tc.get("card", "res://content/core/npcs/city_guard_halt_card.json")))
	spot = TalkSpot.new(brain, guard, guard.global_position)
	spot.manual = true
	spot.radius = float(tc.get("reach", 4.0))
	spot.face_height = 1.65
	spot.hold_line = line("hold")
	spot.near_voice = true
	spot.available = func(): return halt == Halt.TALK and _guard_ok()
	brain.builder.extra_actions = ["let_go", "search"]
	brain.verdict.connect(func(kind: String) -> void: decide(kind))
	brain.line_done.connect(_on_line)
	host.add_spot(spot)
	_lines = 0
	_insults = 0
	_insults_seen = brain.insults
	_was_talking = false
	if not host.is_talking():
		host.start_talk(spot)
	return true


## A line with no verdict: after enough of them the game gives the guard's.
func _on_line(turn: Dictionary) -> void:
	if halt != Halt.TALK:
		return
	if (turn.get("applied", []) as Array).has("end_conversation"):
		decide("let_go")
		return
	_lines += 1
	var tc: Dictionary = MarketRun.cfg().get("talk", {})
	var offline: bool = host != null and host.llm != null and not host.llm.ai_on()
	if _lines >= int(tc.get("turns_offline" if offline else "turns", 4)):
		decide(str(tc.get("default", "search")))


## Insults cost standing with the holder; too many and they search you. Walk off
## and it is running.
func _talk_step() -> void:
	if not _guard_ok() or host == null or spot == null:
		_end_halt("gave_up")
		return
	if _dist() > n("run_m", 30.0):
		run_off()
		return
	var tc: Dictionary = MarketRun.cfg().get("talk", {})
	var talking: bool = host.is_talking() and host.active == spot
	if talking:
		while _insults_seen < spot.brain.insults:
			_insults_seen += 1
			_insults += 1
			WorldState.change_standing(holder_faction(), int(tc.get("insult", -2)), line("standing_insult"))
			if _insults >= int(tc.get("search_after", 2)):
				decide("search")
				return
	elif _was_talking:
		decide(str(tc.get("default", "search")))    # closed with no verdict: the game gives one
		return
	_was_talking = talking


func _close_talk(said: String) -> void:
	if spot == null or host == null or not is_instance_valid(host):
		spot = null
		return
	var s := spot
	var h = host
	spot = null
	s.hold_line = ""
	s.near_voice = false
	s.brain.builder.extra_actions = []
	if h.is_talking() and h.active == s:
		if said != "":
			h.panel.post_notice(said)
		var t := get_tree().create_timer(float(MarketRun.cfg().get("talk", {}).get("end_delay", 2.5))) if is_inside_tree() else null
		if t != null:
			t.timeout.connect(func() -> void:
				if is_instance_valid(h):
					if h.is_talking() and h.active == s:
						h.end_talk()
					h.remove_spot(s))
			return
		h.end_talk()
	h.remove_spot(s)


# ------------------------------------------------------------------ voice

func _say(g: NpcBody, text: String, shout := false) -> void:
	if text != "" and g != null and is_instance_valid(g) and not g.dead:
		g.say(text, 3.5, shout)


func _toast(text: String) -> void:
	var g = demo.get("gear") if demo != null else null
	if text != "" and g != null and g.get("hud") != null:
		g.hud.toast(text, 4.0)
