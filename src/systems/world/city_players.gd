extends RefCounted
## Issue #1173: the players the city's happenings (street events, the city's
## heat, the ramp checkpoint, the skyway race) can happen to, and how what
## happens reaches them.
##
## Alone, or a LAN guest on a planet of its own, it is you (peer LOCAL). On a LAN
## host it is you and every guest here: the host's game runs the city (#1172) and
## each of these for whichever player it picks, and what is a player's own (a
## line over the HUD, a choice card, credits, standing, what a search takes, the
## pointer) is sent to that guest's game (NetCity), which applies it there. A
## guest in the host's town runs none of them itself.
##
## A player: { peer, at, vel, riding, on_foot }. `at` is their feet on foot,
## their speeder riding; someone in a ship is neither and is left out.

const LOCAL := 0

## A LAN guest's: the street goods dropped for them ({ id, goods, drop }), till handed over.
static var held: Dictionary = {}


static func _city() -> Node:
	return NetSession.link.get_node_or_null("City") if NetSession.active() and NetSession.link != null else null


## Is this game a LAN guest in the host's town (it runs none of the city's happenings)?
static func guest_here(demo) -> bool:
	return NetSession.is_guest() and demo != null and (bool(demo.get("lan_shared")) or not bool(demo.get("_lan_decided")))


## You: { peer: LOCAL, ... }, or {} with no player.
static func you(demo) -> Dictionary:
	var p = demo.get("_player") if demo != null else null
	if not (p is Node3D) or not is_instance_valid(p):
		return {}
	var v = p.get("vehicle")
	var riding: bool = bool(p.get("piloting")) and v is SpeederNode and is_instance_valid(v)
	var at: Vector3 = (v as SpeederNode).model.position if riding else (p as Node3D).global_position
	var vel: Vector3 = (v as SpeederNode).threat_velocity() if riding else ((p as CharacterBody3D).velocity if p is CharacterBody3D else Vector3.ZERO)
	var on_foot: bool = not bool(p.get("piloting")) and (p as Node3D).visible
	if on_foot and (p as Node3D).is_inside_tree():
		for s in (p as Node3D).get_tree().get_nodes_in_group(SpeederNode.GROUP):
			if is_instance_valid(s) and bool(s.get("riding")):
				on_foot = false
	return { "peer": LOCAL, "at": at, "vel": vel, "riding": riding, "on_foot": on_foot }


## Guest `peer` here (LAN host only): on their speeder, or on foot; {} in a ship or gone.
static func guest(peer: int) -> Dictionary:
	if not NetSession.is_host():
		return {}
	var link = NetSession.link
	var here := GameFlow.current_planet_id()
	if str(link.states.get(peer, {}).get("planet", here)) != here:
		return {}
	var r = link.ride_bodies.get(peer)
	if r is Node3D and is_instance_valid(r) and (r as Node3D).visible:
		var rv = r.get("_vel")
		return { "peer": peer, "at": (r as Node3D).global_position, "vel": rv if rv is Vector3 else Vector3.ZERO, "riding": true, "on_foot": false }
	var b = link.bodies.get(peer)
	if b is Node3D and is_instance_valid(b) and (b as Node3D).is_visible_in_tree():
		var bv = b.get("velocity")
		return { "peer": peer, "at": (b as Node3D).global_position, "vel": bv if bv is Vector3 else Vector3.ZERO, "riding": false, "on_foot": true }
	return {}


## Everyone the city's happenings may pick here: you first, then a LAN host's guests.
static func all(demo) -> Array:
	var out: Array = []
	var y := you(demo)
	if not y.is_empty():
		out.append(y)
	if NetSession.is_host():
		for id in NetSession.link.roster:
			if int(id) == 1:
				continue
			var g := guest(int(id))
			if not g.is_empty():
				out.append(g)
	return out


## Player `peer` now ({} gone, or in a ship).
static func of(demo, peer: int) -> Dictionary:
	return you(demo) if peer == LOCAL else guest(peer)


## Player `peer`'s body here (your CharacterBody3D, a guest's RemotePlayer), or null.
static func body(demo, peer: int) -> Node3D:
	if peer == LOCAL:
		var p = demo.get("_player") if demo != null else null
		return p if p is Node3D and is_instance_valid(p) else null
	var b = NetSession.link.bodies.get(peer) if NetSession.active() else null
	return b if b is Node3D and is_instance_valid(b) else null


## Their credits: yours, or what that guest's game last said (NetCity.wallet).
static func credits(peer: int) -> int:
	if peer == LOCAL:
		return WorldState.credits
	var c := _city()
	return int(c.wallets.get(peer, {}).get("credits", 0)) if c != null else 0


## Does their game say they hold `goods` ({ credits } or { item, count }), picked up?
static func has_goods(peer: int) -> bool:
	var c := _city()
	return c != null and bool(c.wallets.get(peer, {}).get("has", false))


## Is their speeder hot (a LAN guest's game says so)?
static func riding_hot(peer: int) -> bool:
	var c := _city()
	return c != null and bool(c.wallets.get(peer, {}).get("hot", false))


## This game (a LAN guest): picked up the goods dropped for it, and still has them?
static func holding(demo) -> bool:
	if held.is_empty():
		return false
	var d = held.get("drop")
	if d != null and is_instance_valid(d) and not d.is_queued_for_deletion():
		return false                                 # still on the street
	var goods: Dictionary = held.goods
	if goods.has("credits"):
		return WorldState.credits >= int(goods.credits)
	var gear = demo.get("gear") if demo != null else null
	return gear != null and gear.inv().count(str(goods.item)) >= int(goods.get("count", 1))


## A line on their screen.
static func toast(demo, peer: int, text: String, secs := 4.0, after := false) -> void:
	if text == "":
		return
	if peer != LOCAL:
		var c := _city()
		if c != null:
			c.send_fx(peer, { "toast": [text, secs, after] })
		return
	var g = demo.get("gear") if demo != null else null
	if g != null and g.get("hud") != null:
		if after and g.hud.has_method("toast_after"):
			g.hud.toast_after(text, secs)
		else:
			g.hud.toast(text, secs)


## What happens to them: on their game. See apply_fx for the keys.
static func apply(demo, peer: int, fx: Dictionary) -> void:
	if fx.is_empty():
		return
	if peer == LOCAL:
		apply_fx(demo, fx)
		return
	var c := _city()
	if c != null:
		c.send_fx(peer, fx)


## The player's own side of what happened (your game, or a guest's on hearing it):
##   credits  +/- credits             standing  [[faction, delta, why], ...]
##   take     goods handed over       shut      [centre id, seconds, line]: its market keepers shut you out
##   log      a line in the log       best      [counter, ms]: a best time kept if better
##   search   { faction, found, clean, took, none }: searched; standing by what it took, the line said
##   toast    [text, seconds, after]  hot       true: the speeder you ride is hot (CityHeat)
##   drop     { id, goods, at }: a street thief's goods down on your street
##   park     off the speeder you ride, and it goes (brought back to its door)
##   kept     the speeder you ride is stolen and hot (not brought back)
##   bump     [keep, damage]: the speeder you ride is rammed (an escort's gang)
static func apply_fx(demo, fx: Dictionary) -> void:
	if fx.has("credits"):
		WorldState.credits = maxi(0, WorldState.credits + int(fx.credits))
	for s in fx.get("standing", []):
		if s is Array and (s as Array).size() >= 2:
			WorldState.change_standing(str(s[0]), int(s[1]), str(s[2]) if (s as Array).size() > 2 else "")
	if fx.has("drop"):
		var d: Dictionary = fx.drop
		var g: Dictionary = d.goods
		var gear0 = demo.get("gear") if demo != null else null
		var node = null
		if gear0 != null:
			if g.has("credits"):
				node = gear0.drop_credits(str(d.id), int(g.credits), d.at)
			else:
				node = gear0.drop_item({ "id": str(d.id), "item": str(g.item), "count": int(g.get("count", 1)), "reach": 2.2, "loose": true }, d.at)
		held = { "id": str(d.id), "goods": g, "drop": node }
	if fx.has("take"):
		held = {}
		var goods: Dictionary = fx.take
		var gear = demo.get("gear") if demo != null else null
		if goods.has("credits"):
			WorldState.credits = maxi(0, WorldState.credits - int(goods.credits))
		elif gear != null:
			gear.inv().remove(str(goods.item), int(goods.get("count", 1)))
			gear.sync_gear()
	if fx.has("shut"):
		var sh: Array = fx.shut
		var hs = demo.get("heights") if demo != null else null
		if hs != null:
			for e in hs.centres:
				var l = (e as Dictionary).get("life")
				if l != null and is_instance_valid(l) and str(e.get("id", "")) == str(sh[0]):
					l.shut(float(sh[1]), str(sh[2]))
	if fx.has("log"):
		WorldState.log_event(str(fx.log))
	if fx.has("best"):
		var key := str(fx.best[0])
		var ms := int(fx.best[1])
		var had := int(WorldState.counters.get(key, 0))
		if had <= 0 or ms < had:
			WorldState.counters[key] = ms
	if fx.has("search"):
		var sr: Dictionary = fx.search
		var took := WorldState.search_player()
		WorldState.change_standing(str(sr.get("faction", "imperial_remnant")), int(sr.get("found" if not took.is_empty() else "clean", 0)), str(sr.get("why", "")))
		var said := str(sr.get("took", "%s")) % ", ".join(PackedStringArray(took)) if not took.is_empty() and "%s" in str(sr.get("took", "")) else str(sr.get("none", ""))
		toast(demo, LOCAL, said)
	if fx.has("toast"):
		var t: Array = fx.toast
		toast(demo, LOCAL, str(t[0]), float(t[1]) if t.size() > 1 else 4.0, bool(t[2]) if t.size() > 2 else false)
	if bool(fx.get("park", false)) or bool(fx.get("kept", false)):
		var p0 = demo.get("_player") if demo != null else null
		var v0 = p0.get("vehicle") if p0 != null else null
		if v0 is SpeederNode and is_instance_valid(v0):
			if bool(fx.get("kept", false)):
				var hj = demo.get("hijack")
				if hj != null and hj.has_method("_mark_stolen"):
					hj._mark_stolen(v0)
				load("res://src/systems/world/city_heat.gd").set_hot(v0, true)
			else:
				if v0.riding:
					v0.dismount()
				(p0 as Node3D).global_position = v0.global_position + v0.global_basis.x * 1.6
				v0.queue_free()
	if fx.has("bump"):
		var pb = demo.get("_player") if demo != null else null
		var vb = pb.get("vehicle") if pb != null else null
		if vb is SpeederNode and is_instance_valid(vb) and bool(pb.get("piloting")):
			vb.bump(float(fx.bump[0]), float(fx.bump[1]))
	if bool(fx.get("hot", false)):
		var p = demo.get("_player") if demo != null else null
		var v = p.get("vehicle") if p != null else null
		if v is SpeederNode:
			load("res://src/systems/world/city_heat.gd").set_hot(v, true)
