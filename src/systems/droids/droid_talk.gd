class_name DroidTalk
extends Node
## Issue #1137: talk to your floating droid. While a floating droid of yours is out
## (the nearest within its card's "reach"), the droid_talk key ([T]) opens a short
## talk with it, from anywhere: a radio call, not the two-shot. The camera stays
## yours and the world keeps running.
##
## It does three things and no more, each an existing game function:
##   answer_tutorial  a page of T-89's tutorial (content/core/npcs/t89.json), by the
##                    card's "tutorial_topics"; the page goes up on a TutorialCard
##   set_waypoint     an open quest that can point (Quests.toggle_waypoint) or a pin
##                    on the map you are on (GlobeMap.set_waypoint), only one it was
##                    shown this turn
##   droid_safety     every armed droid's safety on or off (DroidController.set_all_safety,
##                    the weapon wheel's slot 9)
##
## With AI characters on it is an AI character (content/core/npcs/floating_droid_card.json)
## on the town's ConversationHost: a TalkSpot with radio set, the one LLM pipe
## (NpcBrain, LLMService). Its briefing each turn is the tutorial topics, the
## waypoints it may set and the armed droids (extra_ids); ActionValidator drops any
## other action and any id it was not shown, and the F3 overlay shows why. With AI
## characters off (or no host) the same key opens the talk card (#951) with the same
## three things as tiles (the card's "menu"). A turn with no model answers from the
## card's canned lines and still does the three things (canned_hook).
##
## Typed by default: what the player says goes through PushToTalk (the M7 door),
## which uses Whisper when its runtime is set up and degrades to typed otherwise.
## Replies are spoken in the card's voice_profile over the radio, with the droid's
## beep as its tic.

const CARD_PATH := "res://content/core/npcs/floating_droid_card.json"
const TUTORIAL_PATH := "res://content/core/npcs/t89.json"     ## T-89's pages ("tutorial")
const PushToTalkT := preload("res://src/systems/voice/push_to_talk.gd")
const NpcVoiceT := preload("res://src/systems/voice/npc_voice.gd")

var ctl                                 ## DroidController (its droids, roster, beep, toast)
var card: Dictionary = {}
var brain: NpcBrain
var spot: TalkSpot
var host: ConversationHost              ## the town's, once the droid has joined it
var unit: Node3D                        ## the droid talking now (DroidController.DroidUnit)
var menu: TalkCard                      ## the AI-off card
var page: TutorialCard                  ## the tutorial page it answered with
var push = PushToTalkT.new()            ## typed by default, Whisper when set up
var map_pins: Callable                  ## () -> Array of GlobeMap pins on the map you are on; unset: the scene's
var shown: Dictionary = {}              ## the last briefing's waypoints: id -> { id, label, kind, quest | pin }
var last_page := ""                     ## the tutorial topic last put up (tests)
var _bye := false


func _ready() -> void:
	name = "DroidTalk"
	card = NpcBrain._read(CARD_PATH)
	brain = NpcBrain.new(null, card)
	brain.extra_ids = briefing
	brain.canned_hook = _canned
	brain.tutorial_asked.connect(show_tutorial)
	brain.waypoint_asked.connect(set_waypoint)
	brain.safety_asked.connect(set_safety)
	brain.line_done.connect(_on_line_done)
	spot = TalkSpot.new(brain, null, Vector3.ZERO)
	spot.manual = true                  # never the host's [E]: the droid_talk key
	spot.radio = true
	spot.near_voice = true
	menu = TalkCard.new()
	add_child(menu)
	page = TutorialCard.new()
	add_child(page)
	page.next_pressed.connect(page.close)
	page.end_pressed.connect(page.close)


## The card's tunables.
func reach() -> float:
	return float(card.get("reach", 40.0))


func _l(key: String) -> String:
	return str(card.get("menu", {}).get(key, key))


func _canned_line(key: String) -> String:
	var lines: Array = card.get("canned", {}).get(key, [])
	return str(lines[randi() % lines.size()]) if not lines.is_empty() else ""


func menu_open() -> bool:
	return menu != null and menu.is_open()


# ------------------------------------------------------------------ the key

func _unhandled_input(event: InputEvent) -> void:
	if not InputMap.has_action("droid_talk") or not event.is_action_pressed("droid_talk") or event.is_echo():
		return
	if open() != "":
		get_viewport().set_input_as_handled()


## The droid_talk key: the nearest floating droid of yours answers. "radio" (an AI
## talk on the host), "menu" (the talk card) or "" (no floating droid out, or
## something else has you: nothing new happens).
func open() -> String:
	if menu_open() or _busy():
		return ""
	var u = ctl.nearest_floating(reach()) if ctl != null else null
	if u == null:
		return ""
	unit = u
	spot.body = u
	spot.stand = u.global_position
	var h := _host()
	if h != null and h.llm != null and h.llm.ai_on():
		join(h)
		h.start_talk(spot)
		return "radio" if h.active == spot else ""
	open_menu()
	return "menu"


## Something else has the player: a talk, a menu, the ship, a speeder.
func _busy() -> bool:
	var p = ctl.player if ctl != null else null
	if p == null or p.get("piloting") == true or p.get("riding") == true:
		return true
	var h := _host()
	if h != null and h.is_talking():
		return true
	if ctl.menu.is_open() or ctl.shop.is_open():
		return true
	return p.get("locked") == true


func _host() -> ConversationHost:
	if host != null:
		return host
	var d = ctl.demo if ctl != null else null
	if d != null and "bar" in d and d.bar is ConversationHost:
		return d.bar
	return null


## Join the town's host (its model service, chat box, save): once.
func join(h: ConversationHost) -> void:
	if host == h:
		return
	host = h
	h.add_spot(spot)


## What the player says over the radio: through PushToTalk (typed by default, a
## voice sample when Whisper is set up), then into the talk like the text field.
func radio_says(sample) -> bool:
	var text := str(push.capture(sample, 0, 0))
	if text == "":
		return false
	if host != null and host.active == spot:
		return host.player_says(text)
	return brain.say(text)


# ------------------------------------------------------------------ the briefing

## The tutorial topics with T-89's page text: [{ id, label, text, words }].
func tutorial_topics() -> Array:
	var pages: Array = NpcBrain._read(TUTORIAL_PATH).get("tutorial", [])
	var out: Array = []
	for t in card.get("tutorial_topics", []):
		var i := int(t.get("page", -1))
		if i < 0 or i >= pages.size():
			continue
		out.append({ "id": str(t.id), "label": str(t.get("label", t.id)), "text": str(pages[i]), "words": t.get("words", []) })
	return out


func topic(id: String) -> Dictionary:
	for t in tutorial_topics():
		if str(t.id) == id:
			return t
	return {}


## Every waypoint it may set now: each open quest that can point ("quest:<id>"),
## then the pins on the map you are on, nearest first, at most max_pins ("pin:<id>").
func waypoints() -> Array:
	var out: Array = []
	for q in Quests.entries():
		if bool(q.get("can_point", false)):
			out.append({ "id": "quest:" + str(q.id), "label": _l("quest_prefix") + str(q.title), "kind": "quest", "quest": str(q.id) })
	var pins: Array = map_pins.call() if map_pins.is_valid() else _scene_pins()
	var n := 0
	for pin in pins:
		if n >= int(card.get("max_pins", 20)):
			break
		if str(pin.get("id", "")) == "" or str(pin.get("label", "")) == "":
			continue
		out.append({ "id": "pin:" + str(pin.id), "label": str(pin.label), "kind": "pin", "pin": pin })
		n += 1
	return out


## The pins the F11 map shows for the planet you are on (its places and the town's
## stops), nearest to the player first. [] off a planet's ball.
func _scene_pins() -> Array:
	var d = ctl.demo if ctl != null else null
	var sp := PlanetSphere.current
	if d == null or sp == null or not (d.get("planet") is Dictionary) or not (d.get("world") is Dictionary):
		return []
	var town: Array = []
	if d.get("town") != null:
		town = GlobeMap.town_pins(d.town, WorldState.current_town_id(), sp.world_to_map, GameFlow.current_planet_id())
	var pins: Array = GlobeMap.pins(d.world, d.planet, town).filter(func(p): return p.get("map") is Vector2 and str(p.get("kind", "")) != "spot")
	var here: Vector2 = sp.world_to_map.call(ctl.player.global_position) if ctl.player != null else Vector2.ZERO
	pins.sort_custom(func(a, b): return (a.map as Vector2).distance_squared_to(here) < (b.map as Vector2).distance_squared_to(here))
	return pins


## Issue #1137: this turn's briefing lines and the ids the validator accepts for
## them (NpcBrain.extra_ids). The waypoints are kept (shown) for set_waypoint.
func briefing() -> Dictionary:
	var lines: Array = []
	var topics := tutorial_topics()
	var ts: PackedStringArray = []
	for t in topics:
		ts.append("[%s] %s: %s" % [t.id, t.label, t.text])
	lines.append("TUTORIAL PAGES (topic id, the page):\n" + "\n".join(ts) if not ts.is_empty() else "TUTORIAL PAGES: none.")
	shown.clear()
	var ws: PackedStringArray = []
	for w in waypoints():
		shown[str(w.id)] = w
		ws.append("[%s] %s" % [w.id, w.label])
	lines.append("WAYPOINTS YOU CAN SET:\n" + "\n".join(ws) if not ws.is_empty() else "WAYPOINTS YOU CAN SET: none right now.")
	var armed := armed_count()
	var safe: bool = ctl != null and ctl.all_safe()
	lines.append("THE PILOT'S ARMED DROIDS: %d%s." % [armed, "" if armed == 0 else (", safeties on" if safe else ", safeties off or mixed")])
	var wp := {}
	for id in shown:
		wp[id] = { "label": str(shown[id].label) }
	return { "lines": lines, "ids": { "tutorial": topics.map(func(t): return str(t.id)), "waypoints": wp, "armed": armed } }


func armed_count() -> int:
	return WorldState.droids.armed_owned().size()


## The three actions as tool definitions (a name, a description, the ids allowed
## now), for any droid or a later outside bridge: [{ name, description, input_schema }].
func tool_defs() -> Array:
	var ids: Dictionary = briefing().ids
	var out: Array = []
	for t in card.get("tools", []):
		var prop := { "type": "boolean" } if str(t.get("arg", "")) == "on" else { "type": "string" }
		var from := str(t.get("ids_from", ""))
		if from == "tutorial":
			prop["enum"] = ids.tutorial
		elif from == "waypoints":
			prop["enum"] = (ids.waypoints as Dictionary).keys()
		out.append({ "name": str(t.name), "description": str(t.get("description", "")),
			"input_schema": { "type": "object", "properties": { str(t.get("arg", "id")): prop }, "required": [str(t.get("arg", "id"))] } })
	return out


# ------------------------------------------------------------------ the three things

## answer_tutorial: put the page up on the tutorial card (the world stays live).
func show_tutorial(id: String) -> void:
	var t := topic(id)
	if t.is_empty():
		return
	last_page = id
	page.show_page("%s: %s" % [str(card.get("name", "")), str(t.label)], str(t.text), _l("page_hint"))


## set_waypoint: a waypoint from the last briefing (never anything else).
func set_waypoint(id: String) -> bool:
	var w: Dictionary = shown.get(id, {})
	if w.is_empty():
		return false
	if str(w.kind) == "quest":
		var q := str(w.quest)
		if not Quests.can_point(q):
			return false
		if not bool(WorldState.quests[q].get("waypoint", false)):
			Quests.toggle_waypoint(q)       # on (an already-on one stays on)
		return true
	GlobeMap.set_waypoint(w.pin, GameFlow.current_planet_id())
	return true


## droid_safety: every armed droid at once, the wheel's slot 9's toast and beep.
func set_safety(on: bool) -> bool:
	return ctl != null and ctl.set_all_safety(on)


func _on_line_done(_turn: Dictionary) -> void:
	if ctl != null and unit != null and is_instance_valid(unit):
		ctl._beep(unit)                 # its tic
	if _bye:
		_bye = false
		if host != null and host.active == spot:
			host._end_soon("bye")


# ------------------------------------------------------------------ no model

## A turn with no model (AI on but every model down): the same three things from
## the player's words, in the card's canned lines. {} for the card's default line.
func _canned(text: String, topic_id: String) -> Dictionary:
	var low := text.to_lower()
	var tw: Dictionary = card.get("topic_words", {})
	var has := func(key: String) -> bool: return (tw.get(key, []) as Array).any(func(w): return low.contains(str(w)))
	if topic_id == "bye" or has.call("bye"):
		_bye = true
		return { "say": _canned_line("bye"), "actions": [] }
	for key in ["safety_off", "safety_on"]:
		if has.call(key):
			if armed_count() == 0:
				return { "say": _canned_line("no_armed"), "actions": [] }
			return { "say": _canned_line(key), "actions": [{ "type": "droid_safety", "on": key == "safety_on" }] }
	if has.call("waypoint"):
		for id in shown:
			if _names(low, str(shown[id].label)):
				return { "say": _canned_line("waypoint") % str(shown[id].label), "actions": [{ "type": "set_waypoint", "id": id }] }
		return { "say": _canned_line("waypoint_unknown"), "actions": [] }
	for t in tutorial_topics():
		if (t.words as Array).any(func(w): return low.contains(str(w))):
			return { "say": _canned_line("tutorial") % str(t.label), "actions": [{ "type": "answer_tutorial", "id": str(t.id) }] }
	if low.contains("how do") or low.contains("how can"):
		return { "say": _canned_line("tutorial_unknown"), "actions": [] }
	return {}


## The player's words name this place: a word of its label (four letters or more).
static func _names(low: String, label: String) -> bool:
	for w in label.to_lower().replace(":", " ").split(" ", false):
		if w.length() >= 4 and low.contains(w):
			return true
	return false


# ------------------------------------------------------------------ AI off: the talk card

## The talk card's top: the three things as tiles, and Radio off.
func open_menu(body: String = "") -> void:
	var opts: Array = (card.get("menu", {}).get("tiles", []) as Array).duplicate(true)
	menu.open(_l("title"), opts, _on_pick, body if body != "" else _l("body"))
	_lock()


func _lock() -> void:
	var p = ctl.player if ctl != null else null
	if p != null and not p.locked:
		p.locked = true
		ctl._was_locked = true          # DroidController._tick_focus lets go once the card is down


## The card is down (DroidMenu.choose hid it): the keys back at once, not a frame later.
func _close_menu() -> void:
	if ctl != null and ctl._was_locked and ctl.player != null:
		ctl.player.locked = false
		ctl._was_locked = false


func _sub(body_key: String, opts: Array) -> void:
	opts.append({ "id": "back", "text": _l("back") })
	menu.open(_l("title"), opts, _on_pick, _l(body_key))


func _on_pick(id: String) -> void:
	match id:
		"droid_tutorial":
			_sub("tutorial_body", tutorial_topics().map(func(t): return { "id": "tut:" + str(t.id), "text": str(t.label) }))
		"droid_waypoint":
			briefing()
			var opts: Array = shown.values().map(func(w): return { "id": "wp:" + str(w.id), "text": str(w.label) })
			if opts.is_empty():
				opts.append({ "id": "", "text": _l("no_waypoints"), "note": true })
			_sub("waypoint_body", opts)
		"droid_safety":
			if armed_count() == 0:
				open_menu(_canned_line("no_armed"))
				return
			_sub("safety_body", [{ "id": "safety_on", "text": _l("safety_on") }, { "id": "safety_off", "text": _l("safety_off") }])
		"back":
			open_menu()
		"safety_on", "safety_off":
			_close_menu()
			set_safety(id == "safety_on")
			say(_canned_line(id))
		_:
			if id.begins_with("tut:"):
				_close_menu()
				show_tutorial(id.substr(4))
				say(str(topic(id.substr(4)).get("text", "")))
			elif id.begins_with("wp:"):
				_close_menu()
				var wid := id.substr(3)
				if set_waypoint(wid):
					say(_canned_line("waypoint") % str(shown[wid].label))
			else:
				_close_menu()             # Radio off, or walked away


## The droid says a line itself (the talk card's answers): over the radio, with its beep.
func say(text: String) -> void:
	if unit == null or not is_instance_valid(unit) or text.strip_edges() == "":
		return
	if ctl != null:
		ctl._beep(unit)
	var v = NpcVoiceT.get_singleton()
	if v != null:
		v.speak(text, str(card.get("voice_profile", "robot_male")), "warm", unit, false, false, true, true)
