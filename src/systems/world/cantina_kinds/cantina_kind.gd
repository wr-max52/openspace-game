class_name CantinaKind
extends RefCounted
## Issue #1245: one kind of cantina interaction (a round, a story, a race, a
## grudge...). The base every kind extends. A kind is ONE FILE,
## res://src/systems/world/cantina_kinds/<kind>.gd, named by a cantina block's
## `interaction.kind`; the director (CantinaInteractions) loads it by that name,
## so adding a kind edits no registry and no other file.
##
## The data (a cantina block's "interaction", docs/cantina/INTERACTIONS.md):
##   { "kind", "soldier", "look"?, "at": { "marker" } | { "role" } | { "pos", "face" },
##     "price", "lines": { "offer", "yes", "no", "poor", "busy"?, ... },
##     "cooldown_s", ...this kind's own keys }
##
## What the director does for you (do not redo it):
##   - stands the regular (`soldier` + `look`, at `at`) once the cantina is near,
##     and wraps them in a TalkSpot: [E] Talk to <name>;
##   - on [E] calls offer(); shows `line` in the chat box and `choices` as buttons
##     (with a "busy" line instead while busy() is true); a picked choice ends the
##     talk and calls start(choice);
##   - while running() is true: calls tick(dt) every physics frame (wherever the
##     player is: a race runs outside) and busy() reads true for every cantina;
##   - while you are in this cantina, not busy and past `cooldown_s` since the last
##     run: polls wants_to_start(dt) every physics frame (a grudge comes to you);
##     true means "I began" (same as start returning true);
##   - when running() turns false: starts the cooldown. stop() is called when the
##     scene goes (or the director cancels you): drop what you made.
##
## What a kind may call on `director` (CantinaInteractions):
##   director.player() -> Node3D            the player (CharacterBody; `.health`)
##   director.say(who, text, secs := 4.0)   a subtitle line ("who" is a name)
##   director.toast(text, secs := 3.0)      a toast at the top
##   director.pay(price) -> bool            takes `price` credits if you have them
##   director.regular() -> Node3D           this cantina's regular (NpcBody), or null
##   director.regular_name() -> String      what the prompt calls them
##   director.marker(id) -> Vector3         a marker of this cantina in the world, INF if none
##   director.centre() -> Vector3           the cantina's middle (its bar front)
##   director.people() -> Array             the NpcBody people standing in this cantina now
##   director.busy() -> bool                something else is going on (do not start)
##   director.line(key, fallback := "")     data.lines[key], else fallback
##   director.demo                          TownDemo (heights, stations, settlements, bar, gear...)
## Credits are WorldState.credits; drinks are CantinaDrinks.
##
## Keep it cheap (docs/RENDER_RULES.md 6, 10): no tree scans or allocations in
## tick(); people() walks lists, so call it on start, not every frame.

var director          ## CantinaInteractions
var demo              ## TownDemo (director.demo)
var cantina: Dictionary = {}   ## the CantinaIndex entry { id, label, planet, where, block, ... }
var data: Dictionary = {}      ## cantina.block.interaction


## "" if `interaction` is good data for this kind, else why not (the test reads it).
## The base checks what every kind needs; a kind adds its own keys:
##   static func check(interaction, cantina) -> String:
##       var why := CantinaKind.check_common(interaction)
##       ...
static func check(interaction: Dictionary, _cantina: Dictionary) -> String:
	return check_common(interaction)


## The keys every interaction shares: "kind", an "at" of a known form (none for
## a self-starting kind with no soldier: nobody stands for it), "lines"
## with an "offer" (a kind that starts itself may leave "offer" out by setting
## "self_start": true), a "price" that is a number when given, a soldier profile
## that exists when given.
static func check_common(interaction: Dictionary) -> String:
	if str(interaction.get("kind", "")) == "":
		return "no kind"
	var at = interaction.get("at", {})
	if not interaction.has("at") and bool(interaction.get("self_start", false)) and str(interaction.get("soldier", "")) == "":
		at = { "role": "" }          # issue #1245: a kind that comes to you (the grudge) needs no regular, so no spot
	if not (at is Dictionary) or not (at.has("marker") or at.has("role") or (at.has("pos") and at.has("face"))):
		return "at needs marker, role, or pos and face"
	if interaction.has("price") and not (interaction.price is float or interaction.price is int):
		return "price is not a number"
	var lines = interaction.get("lines", {})
	if not (lines is Dictionary):
		return "lines is not a dictionary"
	if not bool(interaction.get("self_start", false)) and str(lines.get("offer", "")) == "":
		return "no lines.offer"
	var soldier := str(interaction.get("soldier", ""))
	if soldier != "" and not FileAccess.file_exists("res://content/core/soldiers/%s.json" % soldier):
		return "no soldier profile " + soldier
	return ""


func setup(p_director, p_cantina: Dictionary, p_data: Dictionary) -> void:
	director = p_director
	demo = p_director.demo if p_director != null else null
	cantina = p_cantina
	data = p_data


## What the regular offers now: { title, line, price, choices: [{ id, label }] }.
## Choice ids are node-name safe (no ":"); include a "no" choice. {} = nothing to
## offer now (the director has them say lines.no or a shrug). The base offers
## lines.offer with Yes (price) / No.
func offer() -> Dictionary:
	var price := int(data.get("price", 0))
	var yes := "Yes" if price <= 0 else "Yes (%d cr)" % price
	return { "title": str(cantina.get("label", "")), "line": str(data.get("lines", {}).get("offer", "")), "price": price,
		"choices": [{ "id": "yes", "label": yes }, { "id": "no", "label": "No" }] }


## The player picked `choice` from offer(). True if the kind began (running()).
## Say your own lines (yes / no / poor) through director.say.
func start(_choice: String) -> bool:
	return false


## True while this kind is going on. The director's busy() is true meanwhile.
func running() -> bool:
	return false


## A kind that starts itself (a grudge) returns true when it has just begun.
## Polled only while you are in this cantina, nothing else is busy and the
## cooldown is over. Default: never.
func wants_to_start(_dt: float) -> bool:
	return false


## Every physics frame while running().
func tick(_dt: float) -> void:
	pass


## Stop now and drop anything made (the scene is going, or the director cancels).
func stop() -> void:
	pass
