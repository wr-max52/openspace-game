extends CantinaKind
## Issue #1245: a grudge, in a Red City cantina (the Hayloft, the Crucible). No
## regular offers it ("self_start": true, no soldier, no at): it comes to you.
## While you are in the room, nothing else is on and the director's cooldown_s
## since the last is over, a roll every `roll_s` (none before `first_s`) comes up
## with `odds`: someone in the room's crowd (director.people() on the plan's
## `crowd` spots: the party and the patrons, never the barkeep, band or dancers)
## has one with you. It is the street's grudge (street_events.json `event`, run
## by StreetEvents.start_with): they walk up, say why, and the calm / pay / push
## card opens. Push (or walk off) and it is a fist fight with that one person
## (the event's `fists` block, the holdout pistol put away); the room watches.

const Street := preload("res://src/systems/world/street_events.gd")

var street                    ## the StreetEvents that runs it: the city's (demo.heights.street), else our own
var fighter: NpcBody          ## who has the grudge now (null: none)
var picked := 0               ## grudges started here (tests, traces)
var _cool := 0.0              ## seconds till the first may come (first_s; the director keeps cooldown_s)
var _roll := 0.0              ## seconds since the last roll
var _rng := RandomNumberGenerator.new()


static func check(interaction: Dictionary, _cantina: Dictionary) -> String:
	var why := CantinaKind.check_common(interaction)
	if why != "":
		return why
	if not bool(interaction.get("self_start", false)):
		return "a grudge comes to you: self_start must be true"
	if not (interaction.get("crowd", []) is Array) or (interaction.get("crowd", []) as Array).is_empty():
		return "crowd needs the post ids (prefixes) the grudge comes from"
	var id := str(interaction.get("event", "grudge"))
	var ev := {}
	for e in Street.cfg().get("events", []):
		if str(e.get("id", "")) == id:
			ev = e
	if ev.is_empty():
		return "no street event '%s'" % id
	if str(ev.get("kind", "talk")) != "talk":
		return "street event '%s' is not a talk" % id
	var odds := float(interaction.get("odds", -1.0))
	if odds <= 0.0 or odds > 1.0:
		return "odds must be in (0, 1]"
	if float(interaction.get("roll_s", 0.0)) <= 0.0:
		return "roll_s must be above 0"
	if float(interaction.get("cooldown_s", 0.0)) <= 0.0:
		return "cooldown_s must be above 0"
	return ""


func setup(p_director, p_cantina: Dictionary, p_data: Dictionary) -> void:
	super(p_director, p_cantina, p_data)
	_rng.seed = hash(str(cantina.get("id", "grudge")))
	_cool = float(data.get("first_s", 60.0))


## Nobody offers a grudge.
func offer() -> Dictionary:
	return {}


## The StreetEvents to run it on: the city's own (one street event at a time,
## city-wide), else one of ours under the director (no quarter: it never starts
## one by itself).
func _street():
	if street != null and is_instance_valid(street):
		return street
	var h = demo.get("heights") if demo != null else null
	var s = h.get("street") if h != null and is_instance_valid(h) else null
	if s == null or not is_instance_valid(s):
		s = Street.new()
		director.add_child(s)
		s.setup(demo, null)
	street = s
	return street


## Someone in the room who may have it in for you: stood on one of the plan's
## `crowd` spots (their post id's last part starts with one: the party, the
## patrons), alive, not fighting, not already in a street event. People() walks
## lists: called when a roll comes up, not every frame.
func candidates() -> Array:
	var crowd: Array = data.get("crowd", [])
	var reg = director.regular()
	var out: Array = []
	for g in director.people():
		if not (g is NpcBody) or not is_instance_valid(g) or g.dead or g.hostile or g == reg:
			continue
		if g.has_meta("street_event") or g.has_meta("street_fight"):
			continue
		var spot := str(g.post_id).get_slice("/", str(g.post_id).get_slice_count("/") - 1)
		if crowd.any(func(c): return spot.begins_with(str(c))):
			out.append(g)
	return out


## Starts one now (`choice` is not used: nobody chose it; the director's own
## start path, tests). True if someone came.
func start(_choice: String) -> bool:
	if running():
		return false
	var pool := candidates()
	if pool.is_empty():
		return false
	var g: NpcBody = pool[_rng.randi() % pool.size()]
	var st = _street()
	if st.busy() or not st.start_with(str(data.get("event", "grudge")), g, true):
		return false
	fighter = g
	picked += 1
	_roll = 0.0
	return true


## Our grudge is under way: walking up, talking, or the fist fight still on.
func running() -> bool:
	if fighter == null or not is_instance_valid(fighter) or fighter.dead:
		return false
	if street != null and is_instance_valid(street) and street.busy() and street.who == fighter:
		return true
	return fighter.has_meta("street_fight") and fighter.hostile


## Polled by the director while you are in the room, nothing is busy and its
## cooldown_s is over: a roll every roll_s; true when one has just begun.
func wants_to_start(dt: float) -> bool:
	_cool -= dt
	if running() or _cool > 0.0 or director.busy():
		return false
	_roll += dt
	if _roll < float(data.get("roll_s", 30.0)):
		return false
	_roll = 0.0
	if _rng.randf() >= float(data.get("odds", 0.2)):
		return false
	return start("")


func tick(_dt: float) -> void:
	if fighter != null and not running():
		fighter = null


func stop() -> void:
	if street != null and is_instance_valid(street) and street.busy() and street.who == fighter:
		street._call_off()
	fighter = null
