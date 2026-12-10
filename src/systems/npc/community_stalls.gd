class_name CommunityStalls
extends Node
## Issue #147: the market's player-made stall keepers, in one town.
## Issue #1182: and the cantina's player-made regulars, at the bar.
##
##   setup     which free places there are and who keeps each (CommunityNpc.assign,
##             one kind of spot at a time), before the people are built: TownDemo
##             dresses the body at a kept stall in its keeper's look (look_for)
##             and names it (dressed)
##   attach    once the people and the cantina's host are up: a regular's body at
##             their place at the bar (a merchant who holds the spot, in their
##             look: at most spots.cantina "count" of them, so a few more bodies a
##             cantina, drawn by distance with the town's other people), a talk
##             spot for each keeper and regular ([E] Talk to <name>), talk only,
##             the town briefing as their world, who made them on the chat card
##             (credit), and the claim prompt at every
##             free place
##   builder   [E] at a free place opens the NPC builder (CommunityNpcPanel) on
##             that place's draft. "Try them out" dresses the body there in the
##             draft (a free seat at the bar gets one) and puts a talk spot there
##             that is never saved, with a "Back to the builder" button over the
##             chat box
##
## Their wares go on the counter through TownDecor (CommunityNpc.assign there too).

const REACH := 3.5                 ## metres from the keeper: the prompt shows (as the vendors')

var demo
var location := "port_town"
var stalls: Array = []             ## free stall markers, in the town's order
var seats: Array = []              ## issue #1182: the bar's free places [{ id, pos, face }], in order
var keepers: Dictionary = {}       ## place -> the NPC file of a merged keeper (or regular)
var drafts: Dictionary = {}        ## place -> the draft being tried out there
var spots: Dictionary = {}         ## place -> its TalkSpot
var host: ConversationHost
var folk: Townsfolk
var panel: CommunityNpcPanel
var claim_marker := ""             ## the free place whose prompt is up ("" none)
var _layer: CanvasLayer
var _prompt: Label
var _editing := ""                 ## the place the builder is open on
var _seat_bodies: Dictionary = {}  ## issue #1182: seat id -> the body standing there


## Before the people are built.
func setup(town_demo, town, location_id: String, content) -> void:
	demo = town_demo
	location = location_id
	stalls = CommunityNpc.free_places("stall", town, location, content)
	seats = CommunityNpc.seats(town, location)
	var all := CommunityNpc.in_town(location)
	keepers = CommunityNpc.assign(all, stalls, "stall")
	keepers.merge(CommunityNpc.assign(all, seat_ids(), "cantina"))


func seat_ids() -> Array:
	return seats.map(func(s): return str(s.id))


func seat(place: String) -> Dictionary:
	for s in seats:
		if str(s.id) == place:
			return s
	return {}


## The kind of spot a place is ("stall", "cantina").
func kind_of(place: String) -> String:
	return "cantina" if not seat(place).is_empty() else "stall"


func _reach(place: String) -> float:
	return float(CommunityNpc.spot(kind_of(place)).get("reach", REACH))


## The soldier profile's look for the body at `marker` ({} = the merchant's own).
func look_for(marker: String) -> Dictionary:
	if not keepers.has(marker) or kind_of(marker) != "stall":
		return {}
	return CommunityNpc.soldier({}, keepers[marker])


## The body at `marker` is built: their name and build.
func dressed(marker: String, body: NpcBody) -> void:
	if body == null or not keepers.has(marker):
		return
	body.display_name = CommunityNpc.display_name(keepers[marker])
	body.set_look_scale(CommunityNpc.scale_of(keepers[marker]))


## Once the people and the host are up.
func attach(conversation_host: ConversationHost, townsfolk: Townsfolk) -> void:
	host = conversation_host
	folk = townsfolk
	for place in keepers:
		if kind_of(place) == "cantina":
			_seat_body(place, keepers[place])
		_talker(place, keepers[place], false)
	_layer = CanvasLayer.new()
	_layer.layer = 5
	add_child(_layer)
	_prompt = Label.new()
	_prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt.offset_left = -300
	_prompt.offset_right = 300
	_prompt.offset_top = -140
	_prompt.offset_bottom = -108
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_font_size_override("font_size", 22)
	_prompt.add_theme_color_override("font_outline_color", Color.BLACK)
	_prompt.add_theme_constant_override("outline_size", 6)
	_prompt.visible = false
	RetroUI.prompt(_prompt)
	_layer.add_child(_prompt)
	panel = CommunityNpcPanel.new()
	add_child(panel)
	panel.tried.connect(_try)
	panel.sent.connect(_sent)
	panel.closed.connect(func(): _editing = "")


func body_at(marker: String) -> NpcBody:
	var b = _seat_bodies.get(marker)
	if b != null and is_instance_valid(b):
		return b
	if folk == null:
		return null
	for g in folk.members:
		if is_instance_valid(g) and g.post_id == marker:
			return g
	return null


## Issue #1182: the body at a seat at the bar, in `npc`'s look (built the first
## time: the spot's "soldier", a merchant who holds the spot, facing the counter).
## One of the town's locals, so it ducks and fights back with them.
func _seat_body(place: String, npc: Dictionary) -> NpcBody:
	var g := body_at(place)
	if g != null or demo == null or not demo.has_method("make_soldier"):
		return g
	var s := seat(place)
	if s.is_empty():
		return null
	var here: Vector3 = s.pos
	var face: Vector3 = s.face
	var soldier := str(CommunityNpc.spot("cantina").get("soldier", "local_merchant"))
	var key := "npc:%s/%s" % [location, place]
	g = demo.make_soldier(soldier, here, atan2(face.x - here.x, face.z - here.z), place, key, null, CommunityNpc.soldier({}, npc))
	if g == null:
		return null
	g.display_name = CommunityNpc.display_name(npc)
	g.set_look_scale(CommunityNpc.scale_of(npc))
	_seat_bodies[place] = g
	if folk != null:
		folk.add_member(g)
	return g


## A talk spot for the keeper at `marker` (replacing any there). `draft`: a try-out.
func _talker(marker: String, npc: Dictionary, draft: bool) -> TalkSpot:
	var g := body_at(marker)
	if g == null or host == null:
		return null
	if spots.has(marker):
		host.remove_spot(spots[marker])
	var s := TalkSpot.new(NpcBrain.new(null, CommunityNpc.card(npc, draft)), g, g.post_pos)
	s.radius = _reach(marker)
	s.remember = not draft
	s.credit = CommunityNpc.credit(npc)          # issue #1180: on the chat card only
	s.credit_url = CommunityNpc.credit_url(npc)
	s.available = func() -> bool: return is_instance_valid(g) and folk.vendor_open(marker)
	if draft or bool(npc.get("_mine", false)):
		# Issue #1179: your own keeper (sent, in your game only) can be edited too.
		s.shortcuts = func(): return [{ "id": "back_to_builder", "label": "Back to the builder" if draft else "Edit in the builder" }]
		s.on_shortcut = func(_k: String) -> void:
			host.end_talk()
			open_builder(marker)
	host.add_spot(s)
	spots[marker] = s
	return s


# ------------------------------------------------------------------ the claim prompt

## A free place (no merged keeper, nothing being tried) within reach of the player:
## a stall whose merchant is there and open, or a free seat at the bar.
func claimable_in_range() -> String:
	if demo == null or host == null or host.is_talking() or host.spot_in_range() != null:
		return ""
	var p: Node3D = demo._player
	if p == null or not is_instance_valid(p) or p.get("piloting") == true or p.get("riding") == true:
		return ""
	var best := ""
	var best_d := INF
	for marker in stalls + seat_ids():
		if keepers.has(marker) or spots.has(marker):
			continue
		var at := Vector3.INF
		var g := body_at(marker)
		if kind_of(marker) == "cantina":
			at = seat(marker).pos
			if folk != null and folk.alarm.active():
				continue
		elif g != null and not g.dead and folk.vendor_open(marker):
			at = g.post_pos
		if at == Vector3.INF:
			continue
		var d := Vector2(p.global_position.x - at.x, p.global_position.z - at.z).length()
		if d <= _reach(marker) and d < best_d and absf(p.global_position.y - at.y) < 1.5:
			best_d = d
			best = marker
	return best


func _process(_dt: float) -> void:
	if _prompt == null:
		return
	claim_marker = "" if panel.visible else claimable_in_range()
	_prompt.visible = claim_marker != ""
	if claim_marker == "":
		return
	var row := CommunityNpc.spot(kind_of(claim_marker))
	var has_draft := not CommunityNpc.load_draft(location, claim_marker).is_empty()
	_prompt.text = "[E]  %s" % str(row.get("carry_on" if has_draft else "claim", "Make this stall keeper yours"))
	if InputMap.has_action("interact") and Input.is_action_just_pressed("interact"):
		open_builder(claim_marker)


# ------------------------------------------------------------------ the builder

func open_builder(marker: String) -> void:
	if panel == null:
		return
	var kind := kind_of(marker)
	var draft := CommunityNpc.load_draft(location, marker)
	if draft.is_empty() and keepers.has(marker) and bool(keepers[marker].get("_mine", false)):
		draft = (keepers[marker] as Dictionary).duplicate(true)       # issue #1179: edit your own
		draft.erase("_mine")
	if draft.is_empty():
		draft = CommunityNpc.blank(location, marker, CommunityNpc.saved_author(), kind)
	# Issue #1182: what is sent is always this build's file shape for this spot.
	draft["schema"] = int(CommunityNpc.config().get("schema", 1))
	draft["spot"] = kind
	draft["town"] = location
	draft[CommunityNpc.place_key(kind)] = marker
	if not CommunityNpc.has_field(kind, "wares"):
		draft.erase("wares")
	elif not draft.has("wares"):
		draft["wares"] = "pottery"
	_editing = marker
	_prompt.visible = false
	panel.open(draft, keepers.values().filter(func(k): return CommunityNpc.place_of(k) != marker or not bool(k.get("_mine", false))))


## Dress the place's body in the draft (a free seat gets one) and let the player talk to them.
func _try(npc: Dictionary) -> void:
	var marker := CommunityNpc.place_of(npc)
	var g := body_at(marker)
	if g == null and kind_of(marker) == "cantina":
		g = _seat_body(marker, npc)
	if g == null:
		return
	drafts[marker] = npc
	g.redress(str(CommunityNpc.config().get("look", {}).get("archetype", "local")), CommunityNpc.outfit(npc), CommunityNpc.scale_of(npc))
	g.display_name = CommunityNpc.display_name(npc)
	_talker(marker, npc, true)


## Issue #1179: sent from the builder: they keep the place in your game from now
## on (CommunityNpc.keep_mine wrote their file), not a try-out any more.
func _sent(npc: Dictionary, _url: String) -> void:
	var marker := CommunityNpc.place_of(npc)
	if marker == "":
		return
	var kept := npc.duplicate(true)
	kept["_mine"] = true
	keepers[marker] = kept
	drafts.erase(marker)
	if kind_of(marker) == "cantina" and body_at(marker) == null:
		_seat_body(marker, kept)
	_talker(marker, kept, false)
