extends CantinaKind
## Issue #1245, the "story" kind: a story from the storyteller (the Lamp House's
## Grandfather Ossel). Pay his price and he tells one tale from the stories file
## (content/core/rumors/port_red_stories.json) and marks its place on your map:
## the F11 map's waypoint (GlobeMap.set_waypoint), the same pointer a pin you
## click sets. Stories you have not heard come first; each one told is kept in
## WorldState (the flag "story_told:<id>", so it is saved with the rest).
##
## The kind adds no person: its regular is the storyteller already sat in the
## cantina: no "soldier", "at": { "marker": "storyteller" } (the person on it)
## and "talker": true, so the director puts the pay choice on his own TalkSpot
## (his AI card) instead of making a second one. Canned, so it works with the
## AI off: the line is the story's own text.
##
## interaction keys: "price", "stories" (the file), "lines": { offer, choice,
## marked, poor, none, busy, later }, "cooldown_s".

const STORIES := "res://content/core/rumors/port_red_stories.json"
const FLAG := "story_told:"

static var _files: Dictionary = {}       ## path -> { planet, stories }
static var _pins: Dictionary = {}        ## planet id -> { pin id -> pin } (from its data, built once)

# ------------------------------------------------------------------ data

static func file_of(interaction: Dictionary) -> String:
	return str(interaction.get("stories", STORIES))


## { planet, stories: [{ id, place, text }] } from a stories file ({} if none).
static func load_file(path: String) -> Dictionary:
	if _files.has(path):
		return _files[path]
	var out := {}
	if FileAccess.file_exists(path):
		var d = JSON.parse_string(FileAccess.get_file_as_string(path))
		if d is Dictionary:
			out = d
	_files[path] = out
	return out


static func told(id: String) -> bool:
	return WorldState.flags.has(FLAG + id)


static func mark_told(id: String) -> void:
	WorldState.flags[FLAG + id] = true


## The next story to tell: one not yet heard (in the file's order: he tells them
## in turn), else any one at random (he has told them all). {} if there are none.
static func pick(stories: Array) -> Dictionary:
	for s in stories:
		if s is Dictionary and not told(str(s.get("id", ""))):
			return s
	return stories[randi() % stories.size()] if not stories.is_empty() else {}


## Every F11 map pin on `planet_id`, by id. The planet you stand on is read from
## the scene (`demo`'s world and planet), another from its data (built once).
static func pins_on(planet_id: String, demo = null) -> Dictionary:
	if demo != null and demo.get("planet") is Dictionary and str((demo.planet as Dictionary).get("id", "")) == planet_id \
			and demo.get("world") is Dictionary:
		return _by_id(GlobeMap.pins(demo.world, demo.planet))
	if _pins.has(planet_id):
		return _pins[planet_id]
	var planet: Dictionary = GlobeMap.other_planet(planet_id).get("planet", {})
	var out := _by_id(GlobeMap.pins(planet.get("world", {}), planet)) if not planet.is_empty() else {}
	_pins[planet_id] = out
	return out


static func _by_id(pins: Array) -> Dictionary:
	var out := {}
	for p in pins:
		out[str(p.get("id", ""))] = p
	return out


## "" if the interaction is good, else why.
static func check(interaction: Dictionary, _cantina: Dictionary) -> String:
	var why := CantinaKind.check_common(interaction)
	if why != "":
		return why
	if int(interaction.get("price", 0)) <= 0:
		return "story: no price"
	var f := load_file(file_of(interaction))
	if f.is_empty():
		return "story: no stories file at " + file_of(interaction)
	if str(f.get("planet", "")) == "":
		return "story: the stories file names no planet"
	var stories: Array = f.get("stories", [])
	if stories.is_empty():
		return "story: no stories"
	var seen := {}
	for s in stories:
		if not (s is Dictionary) or str(s.get("id", "")) == "" or str(s.get("text", "")) == "" or str(s.get("place", "")) == "":
			return "story: every story needs an id, a text and a place"
		if seen.has(str(s.id)):
			return "story: two stories are called " + str(s.id)
		seen[str(s.id)] = true
	return ""


# ------------------------------------------------------------------ the kind

func _lines() -> Dictionary:
	return data.get("lines", {})


func price() -> int:
	return int(data.get("price", 0))


func offer() -> Dictionary:
	if director == null:
		return {}
	return { "title": str(_lines().get("title", "A story")), "line": str(_lines().get("offer", "")),
		"price": price(),
		"choices": [{ "id": "story", "label": str(_lines().get("choice", "Pay for a story (%d cr)")) % price() }] }


func start(choice: String) -> bool:
	if choice != "story" or director == null or director.busy():
		return false
	var f := load_file(file_of(data))
	var s := pick(f.get("stories", []))
	if s.is_empty():
		director.say(director.regular_name(), str(_lines().get("none", "")))
		return false
	if not director.pay(price()):
		director.say(director.regular_name(), str(_lines().get("poor", "")))
		return false
	return tell(s, str(f.get("planet", "")))


## Tell story `s` and point the map at its place on `planet_id`.
func tell(s: Dictionary, planet_id: String) -> bool:
	mark_told(str(s.id))
	var pin: Dictionary = pins_on(planet_id, demo).get(str(s.place), {})
	var text := str(s.text)
	if not pin.is_empty():
		GlobeMap.set_waypoint(pin, planet_id)
		var marked := str(_lines().get("marked", ""))
		if marked != "":
			text += " " + (marked % str(pin.get("label", "")) if marked.contains("%s") else marked)
	director.say(director.regular_name(), text, 9.0)
	return true


func running() -> bool:
	return false      # one line and it is done: the director starts the cooldown next frame
