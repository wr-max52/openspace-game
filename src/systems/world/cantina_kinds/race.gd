extends CantinaKind
## Issue #1245, the Crown's cantina (the Courtyard Club): a racer at the bar
## offers one lap of the skyway for a stake. The skyway race (#1108,
## SkywayRace) can only start with you riding its deck, so saying yes books it:
## the stake is paid now, and the next time you ride a speeder onto a raced
## deck the rival pulls alongside at once (SkywayRace.book) and the usual
## offer, count and lap run, the stake not taken again. Not on the deck within
## `expire_s` (or the call waved off) and `refund` of the stake comes back.
##
## interaction keys: price (the stake; 0 or none: the skyway crew's buy_in),
## expire_s, refund (0..1), cooldown_s (after a race before the next offer),
## name (who says it), title, lines { offer, yes, no, poor, busy, no_skyway }
## ({stake}, {pot}, {mins} in any).

const SkywayRace := preload("res://src/systems/world/skyway_race.gd")

var _booked := false       ## this cantina's racer booked the race now on (or waiting)
var _next_ms := 0          ## no offer before this (Time.get_ticks_msec)


static func check(interaction: Dictionary, _cantina: Dictionary) -> String:
	if int(interaction.get("price", 0)) < 0:
		return "race: price below zero"
	if float(interaction.get("expire_s", 600.0)) <= 0.0:
		return "race: expire_s must be above zero"
	var refund := float(interaction.get("refund", 0.5))
	if refund < 0.0 or refund > 1.0:
		return "race: refund is a share, 0 to 1"
	var lines = interaction.get("lines", {})
	if not lines is Dictionary or str(lines.get("offer", "")) == "" or str(lines.get("yes", "")) == "":
		return "race: lines need an offer and a yes"
	return ""


## The city's skyway race (Red City's heights), or null on a world with none.
func _race():
	var h = demo.get("heights") if demo != null else null
	if h == null or not is_instance_valid(h):
		return null
	var r = h.get("race")
	return r if r != null and is_instance_valid(r) else null


func _stake(r) -> int:
	var p := int(data.get("price", 0))
	return p if p > 0 else (r._buy() if r != null else 250)


func _line(key: String, r) -> String:
	var stake := _stake(r)
	var multiple: int = int(r.crew.get("rules", {}).get("multiple", 3)) if r != null else 3
	return str(data.get("lines", {}).get(key, "")).format({ "stake": stake, "pot": stake * multiple, "mins": int(ceil(float(data.get("expire_s", 600.0)) / 60.0)) })


func _who() -> String:
	return str(data.get("name", "Racer"))


func offer() -> Dictionary:
	var r = _race()
	if r == null or r.rings.is_empty() or running() or Time.get_ticks_msec() < _next_ms:
		return {}
	if r.booked or r.state != SkywayRace.State.IDLE:
		return {}
	var stake := _stake(r)
	return {
		"title": str(data.get("title", "A lap of the skyway")),
		"line": _line("offer", r),
		"price": stake,
		"choices": [
			{ "id": "race", "label": "Race one lap (%d cr)" % stake },
			{ "id": "no", "label": "Not now" },
		],
	}


func start(choice: String) -> bool:
	var r = _race()
	if choice != "race":
		director.say(_who(), _line("no", r))
		return false
	if r == null or r.rings.is_empty():
		director.say(_who(), _line("no_skyway", r))
		return false
	if r.booked or r.state != SkywayRace.State.IDLE:
		director.say(_who(), _line("busy", r))
		return false
	var stake := _stake(r)
	if not director.pay(stake):
		director.say(_who(), _line("poor", r))
		return false
	r.book(stake, float(data.get("expire_s", 600.0)), float(data.get("refund", 0.5)))
	_booked = true
	director.say(_who(), _line("yes", r), 6.0)
	return true


## From booking till the race is over (the rival gone back to the traffic).
func running() -> bool:
	if not _booked:
		return false
	var r = _race()
	if r != null and (r.booked or r.state != SkywayRace.State.IDLE):
		return true
	_booked = false
	_next_ms = Time.get_ticks_msec() + int(float(data.get("cooldown_s", 0.0)) * 1000.0)
	return false


## Leaving the cantina does not call the race off: it was paid for, and it is
## run outside, by SkywayRace.
func stop() -> void:
	pass
