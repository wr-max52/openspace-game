extends CantinaKind
## Issue #1245: buy the room a round (the home port's jazz club). A regular on a
## stool at the bar offers it for `price`; pay and the owner pours (her paid
## bottle beat), the regular raises a glass and tells you one rumour from the
## town's rumour file (WorldState.rumors at `tier`), one you have not heard first.
## Too poor: the `poor` line, nothing taken. The director's `cooldown_s` keeps it
## from being farmed (the offer reads `later` meanwhile).
##
## What you have heard is a WorldState flag per rumour (HEARD + id), not a
## Relationship: the regular has no brain of their own and no slot in the save,
## and a rumour heard over a round is heard by you, whoever told it. The flags
## save with the world. The owner's known_rumors are read too, so the regular does
## not repeat what she already told you while there is something new.
##
## Data keys (besides the shared ones): "tier" (the rumour tier a round buys,
## a Relationship tier, default "stranger"); lines "rumor" (with a %s for the
## rumour) and "no_rumor" (nothing true to tell).

const HEARD := "rumor_heard_"
const BEAT_S := 6.0             ## the round holds the room this long (the director is busy)
const OWNER := "cantina_owner"  ## the owner's TalkSpot on the talk host (her bottle beat)

var _t := 0.0


static func check(interaction: Dictionary, _cantina: Dictionary) -> String:
	var why := CantinaKind.check_common(interaction)
	if why != "":
		return why
	if int(interaction.get("price", 0)) <= 0:
		return "round: price must be above 0"
	if float(interaction.get("cooldown_s", 0.0)) <= 0.0:
		return "round: cooldown_s must be above 0"
	var lines: Dictionary = interaction.get("lines", {})
	for k: String in ["offer", "yes", "no", "poor", "rumor", "no_rumor"]:
		if str(lines.get(k, "")) == "":
			return "round: lines.%s is missing" % k
	if not str(lines.rumor).contains("%s"):
		return "round: lines.rumor needs a %s for the rumour"
	var tier := str(interaction.get("tier", "stranger"))
	if not Relationship.TIERS.has(tier):
		return "round: tier '%s' is not a Relationship tier" % tier
	return ""


func offer() -> Dictionary:
	var price := int(data.get("price", 0))
	return { "title": str(cantina.get("label", "")), "line": director.line("offer"), "price": price,
		"choices": [{ "id": "round", "label": "%s (%d cr)" % [director.line("choice", "Buy the room a round"), price] },
			{ "id": "no", "label": "No" }] }


func start(choice: String) -> bool:
	if choice != "round":
		director.say(director.regular_name(), director.line("no"))
		return false
	if not director.pay(int(data.get("price", 0))):
		director.say(director.regular_name(), director.line("poor"))
		return false
	_pour()
	var r := pick_rumor()
	var told: String = director.line("no_rumor")
	if not r.is_empty():
		WorldState.set_flag(HEARD + str(r.id))
		told = director.line("rumor") % str(r.text)
	director.say(director.regular_name(), "%s %s" % [director.line("yes"), told], BEAT_S)
	_t = BEAT_S
	return true


func running() -> bool:
	return _t > 0.0


func tick(dt: float) -> void:
	_t = maxf(0.0, _t - dt)


func stop() -> void:
	_t = 0.0


## The rumour the regular tells: true here and now (WorldState.rumors), at the
## round's tier, one you have not heard yet if there is one. {} = nothing true.
func pick_rumor() -> Dictionary:
	var rs := WorldState.rumors(str(data.get("tier", "stranger")), heard(), 64)
	return rs[0] if not rs.is_empty() else {}


## Rumour ids you have heard: over a round (the flags) or from the owner.
func heard() -> Array:
	var out: Array = []
	for f: String in WorldState.flags.keys():
		if f.begins_with(HEARD):
			out.append(f.substr(HEARD.length()))
	var owner := _owner_spot()
	if owner != null and owner.brain != null:
		for id in owner.brain.rel.known_rumors:
			if not out.has(id):
				out.append(id)
	return out


## The owner's serve beat: she pours and a bottle goes on the counter.
func _pour() -> void:
	var owner := _owner_spot()
	if owner == null:
		return
	owner.act("pouring", 1.4)
	if owner.body != null and owner.body.has_method("serve"):
		owner.body.serve({ "paid": true })


func _owner_spot() -> TalkSpot:
	if demo == null or not is_instance_valid(demo):
		return null
	var host = demo.get("bar")
	return host.spot(OWNER) if host != null and is_instance_valid(host) else null
