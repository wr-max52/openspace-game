class_name CantinaDrinks
extends RefCounted
## Issue #1245: a drink at every bar. A cantina block's "drinks" list
## (CantinaIndex: a planet's or a place's `cantina_build`, a station's `cantina`,
## the home port's `town_cantina`):
##   [{ "id", "name", "price", "heal", "line" }]
## `line` is what the server says as they pour it; `heal` is health back.
## One buy path for every bar: buy() takes the credits from WorldState.credits
## and heals the player. An AI owner pours through their brain (NpcBrain._pour:
## the tab) and heals through heal(); a barkeep's stall menu sells through buy().
## A cantina with no "drinks" pours its owner card's list (fallback()).

const DEFAULT_HEAL := 5
const CARD := "res://content/core/npcs/cantina_owner_card.json"


## Buy `drink` for `player` (null: only the credits). Returns
## { ok, why ("" | "poor"), line, price, healed, credits }.
static func buy(drink: Dictionary, player) -> Dictionary:
	var price := maxi(0, int(drink.get("price", 0)))
	var out := { "ok": false, "why": "", "line": "", "price": price, "healed": 0, "credits": WorldState.credits }
	if WorldState.credits < price:
		out.why = "poor"
		return out
	WorldState.credits -= price
	out.ok = true
	out.credits = WorldState.credits
	out.healed = heal(drink, player)
	out.line = str(drink.get("line", ""))
	return out


## Heal `player` by the drink's "heal" (DEFAULT_HEAL when it names none). Returns
## how much it gave back.
static func heal(drink: Dictionary, player) -> int:
	if player == null or not is_instance_valid(player) or player.get("health") == null:
		return 0
	var h = player.health
	var before := int(h.hp)
	h.heal(maxi(0, int(drink.get("heal", DEFAULT_HEAL))))
	return int(h.hp) - before


## The drinks of cantina `block` (its own list), else `fallback_list`.
static func list_for(block: Dictionary, fallback_list: Array = []) -> Array:
	var d = block.get("drinks", [])
	if d is Array and not (d as Array).is_empty():
		return d
	return fallback_list if not fallback_list.is_empty() else fallback()


## The owner card's drinks (Oda's), the list a cantina with none of its own pours.
static func fallback() -> Array:
	var f := FileAccess.open(CARD, FileAccess.READ)
	if f == null:
		return []
	var c = JSON.parse_string(f.get_as_text())
	return c.get("drinks", []) if c is Dictionary else []


## The drink with id (or name) `want` in `list`, {} if none.
static func find(list: Array, want: String) -> Dictionary:
	var w := want.to_lower().strip_edges()
	for d in list:
		if d is Dictionary and (str(d.get("id", "")) == w or str(d.get("name", "")).to_lower() == w):
			return d
	return {}


## The drink a word in `text` names ("a lamp oil, please"), else the list's first.
static func pick(list: Array, text: String) -> Dictionary:
	var low := text.to_lower()
	for d in list:
		if d is Dictionary and str(d.get("name", "")) != "" and low.contains(str(d.name).to_lower()):
			return d
	return list[0] if not list.is_empty() and list[0] is Dictionary else {}
