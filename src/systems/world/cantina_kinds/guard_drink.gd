extends CantinaKind
## Issue #1245: buy a guard a drink (the Wreck Room, AZ-406). An off-duty guard
## clears your heat for the price of a round:
##
##   the alarm   every garrison that holds the town (the Remnant's, the locals')
##               forgives you (Garrison.forgive_player): the alarm stands down,
##               the fight and your face are forgotten.
##   the speeder the hot mark on the speeder you are on and on every one you keep
##               (its saved fit's "hot") is cleared, as a respray does (CityHeat).
##   the chase   a gate chase or the Red City's heat chase (demo.heights.heat)
##               after you is called off (GateChase.call_off).
##   clean       nothing hot, no alarm up, nobody after you: he says so (lines.clean)
##               and takes nothing.
##   cooldown    paid, the director holds the cantina for cooldown_s (lines.later).
##
## Works wherever there is a garrison; it is only placed in the Wreck Room.
## Data (the cantina's interaction block): price, cooldown_s, lines { offer, yes,
## no, poor, clean, later, busy }, choices { yes, no } (the button labels).

const CityHeatScript := preload("res://src/systems/world/city_heat.gd")

var cleared := 0                      ## times paid (tests, traces)


static func check(interaction: Dictionary, _cantina: Dictionary) -> String:
	var why := CantinaKind.check_common(interaction)
	if why != "":
		return why
	if int(interaction.get("price", 0)) <= 0:
		return "guard_drink: price must be above 0"
	if not interaction.has("cooldown_s"):
		return "guard_drink: no cooldown_s"
	var lines: Dictionary = interaction.get("lines", {})
	for k: String in ["yes", "poor", "clean"]:
		if str(lines.get(k, "")) == "":
			return "guard_drink: no lines." + k
	return ""


func price() -> int:
	return int(data.get("price", 0))


func _line(key: String) -> String:
	return str(data.get("lines", {}).get(key, ""))


func _who() -> String:
	return director.regular_name() if director != null else "Guard"


func offer() -> Dictionary:
	var labels: Dictionary = data.get("choices", {})
	var no := { "id": "no", "label": str(labels.get("no", "No")) }
	if not hot():
		return { "title": str(cantina.get("label", "")), "line": _line("clean"), "price": 0, "choices": [no] }
	var yes := { "id": "yes", "label": str(labels.get("yes", "Buy him a drink (%d cr)")).replace("%d", str(price())) }
	return { "title": str(cantina.get("label", "")), "line": _line("offer"), "price": price(), "choices": [yes, no] }


## True when paid (the director then runs the cooldown); the heat is gone at once.
func start(choice: String) -> bool:
	if choice != "yes":
		director.say(_who(), _line("no"))
		return false
	if not hot():
		director.say(_who(), _line("clean"))
		return false
	if not director.pay(price()):
		director.say(_who(), _line("poor"))
		return false
	clear_heat()
	cleared += 1
	director.say(_who(), _line("yes"))
	return true


func running() -> bool:
	return false                      # done at once: the director's next frame starts the cooldown


# ------------------------------------------------------------------ the heat

## The garrisons that hold this town: the Remnant's and the locals' (either may
## be missing). Outposts are their own places with their own alarms.
func garrisons() -> Array:
	var out: Array = []
	if demo == null:
		return out
	for key: String in ["garrison", "locals_garrison"]:
		var g = demo.get(key)
		if g != null and is_instance_valid(g) and not out.has(g):
			out.append(g)
	return out


## The chases that can be after you: the gate chase, and the Red City's heat.
func chases() -> Array:
	var out: Array = []
	if demo == null:
		return out
	var gc = demo.get("gate_chase")
	if gc != null and is_instance_valid(gc):
		out.append(gc)
	var hs = demo.get("heights")
	if hs != null and is_instance_valid(hs):
		var heat = hs.get("heat")
		if heat != null and is_instance_valid(heat):
			out.append(heat)
	return out


## Speeders that can carry a hot mark: the one you are on and the ones you keep.
func speeders() -> Array:
	var out: Array = []
	var p = director.player() if director != null else null
	if p != null and is_instance_valid(p):
		var v = p.get("vehicle")
		if v is SpeederNode:
			out.append(v)
	var post = demo.get("speeder_post") if demo != null else null
	if post != null and is_instance_valid(post):
		for s in post.speeders:
			if s is SpeederNode and is_instance_valid(s) and not out.has(s):
				out.append(s)
	return out


func _speeder_hot(s: SpeederNode) -> bool:
	if bool(s.get_meta("hot", false)):
		return true
	var post = demo.get("speeder_post") if demo != null else null
	return post != null and post.speeders.has(s) and bool(post.fit_for(int(s.get_meta("slot", 0))).get("hot", false))


## Anything to clear: an alarm up, a chase on, or a hot speeder (ridden, kept, or
## kept in the save).
func hot() -> bool:
	for g in garrisons():
		if g.alarm != null and g.alarm.active():
			return true
	for c in chases():
		if c.state == GateChase.State.CHASE or c.state == GateChase.State.PULL_UP:
			return true
	for s in speeders():
		if _speeder_hot(s):
			return true
	for f in WorldState.speeder_fits:
		if f is Dictionary and bool(f.get("hot", false)):
			return true
	return false


func clear_heat() -> void:
	for c in chases():
		c.call_off()
	for g in garrisons():
		g.forgive_player()
	for s in speeders():
		CityHeatScript.cool(s)
	for f in WorldState.speeder_fits:
		if f is Dictionary:
			f.erase("hot")
