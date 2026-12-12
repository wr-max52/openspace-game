extends CantinaKind
## Issue #1245: a bounty lead (the Lamp Tower, the tide world). An informant at the
## bar sells you where a runner is hiding: paying rolls a bounty contract here as
## the board's does (WorldState.lead_bounty), always a runner (BountyRunner: they
## flee on a speeder when you close in), at the cantina's own outpost (data
## "outpost", else the planet's first: the nearest), takes it, and sets the map's
## waypoint on that outpost (GlobeMap.set_waypoint). It pays as any bounty does
## (the town's fence). One contract at a time: with one out, unpaid, or during the
## story's bounty chapter the informant says "busy" and takes nothing.
##
## interaction keys: price, outpost, lines { offer, yes, no, poor, busy, sold }
## ("sold" may hold %s twice: the target's name, then the outpost's), choices
## { buy, no } (the buttons' labels).


static func check(interaction: Dictionary, _cantina: Dictionary) -> String:
	var why := CantinaKind.check_common(interaction)
	if why != "":
		return why
	if int(interaction.get("price", 0)) <= 0:
		return "bounty_lead needs a price"
	var lines = interaction.get("lines", {})
	if not lines is Dictionary:
		return "bounty_lead needs lines"
	for k: String in ["offer", "sold", "busy", "poor"]:
		if str(lines.get(k, "")) == "":
			return "bounty_lead needs lines.%s" % k
	var o := str(interaction.get("outpost", ""))
	if o != "" and not FileAccess.file_exists("res://content/core/locations/%s.json" % o):
		return "bounty_lead outpost %s is not a location" % o
	return ""


func _line(k: String, fallback := "") -> String:
	return str(data.get("lines", {}).get(k, fallback))


func _who() -> String:
	return str(director.regular_name()) if director != null and director.has_method("regular_name") else ""


func offer() -> Dictionary:
	if not WorldState.bounty_ready():
		return { "title": _who(), "line": _line("busy"), "price": 0, "choices": [] }
	var ch: Dictionary = data.get("choices", {})
	return { "title": _who(), "line": _line("offer"), "price": int(data.get("price", 0)),
		"choices": [ { "id": "buy", "label": str(ch.get("buy", "Buy the lead")) },
			{ "id": "no", "label": str(ch.get("no", "Not now")) } ] }


## Buying: refused (no charge) with a contract out; paid, the runner's contract is
## out and marked. Never "running": the chase is the bounty's, not the cantina's.
func start(choice: String) -> bool:
	if choice != "buy":
		director.say(_who(), _line("no"))
		return false
	if not WorldState.bounty_ready() or Story.chapter() == "bounty":
		director.say(_who(), _line("busy"))
		return false
	if WorldState.local_outposts().is_empty():
		director.say(_who(), _line("busy"))
		return false
	if not director.pay(int(data.get("price", 0))):
		director.say(_who(), _line("poor"))
		return false
	if not WorldState.lead_bounty(str(data.get("outpost", ""))):
		WorldState.credits += int(data.get("price", 0))     # could not place one: money back
		director.say(_who(), _line("busy"))
		return false
	var o := str(WorldState.bounty.outpost)
	mark(o)
	var sold := _line("sold")
	director.say(_who(), sold % [str(WorldState.bounty.name), Story.outpost_label(o)] if sold.count("%s") == 2 else sold, 6.0)
	return true


## The map's waypoint on outpost `id` (a landmark of this planet's world).
static func mark(id: String) -> bool:
	var planet := GameFlow.planet()
	for lm in planet.get("world", {}).get("landmarks", []):
		if str(lm.get("id", "")) != id or not lm.has("at"):
			continue
		var at: Array = lm.at
		GlobeMap.set_waypoint({ "id": id, "kind": "remnant_outpost", "label": Story.outpost_label(id),
			"map": Vector2(float(at[0]), float(at[2])) }, GameFlow.current_planet_id())
		return true
	return false


func running() -> bool:
	return false
