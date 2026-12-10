extends GutTest
## Issue #1182: cantina regulars, a second kind of spot for player-made characters
## (community.json "spots", CommunityNpc.seats, CommunityStalls). Every planet's
## cantina gives its free places at the bar, out of everyone's way; a regular's
## file passes the checks and is seated; a schema 1 stall file still loads at its
## stall; a regular hears the cantina and has no wares; clashes settle by id.

const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const TownLayoutT := preload("res://src/systems/world/town_layout.gd")
const ROOT := "user://test_community_regulars"


func before_each() -> void:
	CommunityMine.root = ROOT + "/mine"
	CommunityMine.list_path = ROOT + "/submissions.json"


func after_each() -> void:
	_wipe(ProjectSettings.globalize_path(ROOT))
	CommunityMine.root = ""
	CommunityMine.list_path = ""


func _wipe(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for d in DirAccess.get_directories_at(dir):
		_wipe(dir.path_join(d))
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)


func _regular(id: String = "tessa_morrow", seat: String = "bar_4") -> Dictionary:
	var n := CommunityNpc.blank("port_town", seat, "someone", "cantina")
	n["id"] = id
	n["name"] = id.capitalize()
	n["label"] = "Old prospector"
	n["identity"] = "An old prospector who has drunk at this bar every night for thirty years."
	n["speech"] = ["Tells every story twice.", "Taps the bar for emphasis."]
	n["knows"] = { "cantina_owner": "Pours honest, and tells me when I've had enough." }
	n["greetings"] = { "stranger": ["Pull up a stool, stranger."], "regular": [] }
	n["lines"] = { "small_talk": ["Dry year.", "I found a seam once. Lost it the same week."], "bye": ["Mind the sand."] }
	return n


func _fields(errs: Array) -> Array:
	return errs.map(func(e): return str(e.field))


func _town(pid: String) -> Array:
	var cc = CoreContent.shared()
	var p := PlanetGen.build(pid, cc)
	if p.is_empty() or not p.has("town"):
		return []
	var t = TownLayoutT.new()
	t.load_from_dict(p.town)
	return [t, str(p.town_id)]


func _marla() -> Dictionary:
	return CommunityNpc.load_files().filter(func(f): return str(f.data.get("id", "")) == "marla_teague")[0].data


# ------------------------------------------------------------------ the places

func test_every_planets_cantina_gives_its_free_places() -> void:
	var cc = CoreContent.shared()
	var row := CommunityNpc.spot("cantina")
	var count := int(row.get("count", 3))
	var clear: Dictionary = row.get("clear", {})
	var cantinas := 0
	for pid in cc.planets:
		var tt := _town(str(pid))
		if tt.is_empty() or tt[0].get_box("bar_counter").is_empty() or not CommunityNpc.towns().has(tt[1]):
			continue
		cantinas += 1
		var town = tt[0]
		var seats := CommunityNpc.seats(town, tt[1])
		assert_between(seats.size(), 1, count, "%s: a few regulars' places at the bar" % pid)
		if not town.get_box("bar_counter").has("arc"):
			assert_eq(seats.size(), count, "%s: a plain cantina's bar has room for all %d" % [pid, count])
		var ids: Array = seats.map(func(s): return str(s.id))
		assert_eq(ids, CommunityNpc.seats(town, tt[1]).map(func(s): return str(s.id)), "%s: the same places every time" % pid)
		assert_eq(CommunityNpc.free_places("cantina", town, tt[1], cc), ids, "%s: free_places reads the bar" % pid)
		var stage: Dictionary = town.get_box("cantina_stage")
		for s in seats:
			assert_true(str(s.id).begins_with("bar_"), "%s: %s is a place at the bar" % [pid, s.id])
			assert_eq(ids.count(s.id), 1, "%s: %s once" % [pid, s.id])
			var p := Vector2(s.pos.x, s.pos.z)
			for m in town.markers():
				if str(m.id).begins_with("bar_seat_"):
					continue                 # issue #1224: a plan cantina's own seat markers are the places themselves
				var mp: Array = m.pos
				var need := float(clear.get("markers", {}).get(str(m.id), clear.get("people", 1.0)))
				assert_true(p.distance_to(Vector2(float(mp[0]), float(mp[2]))) >= need - 0.001,
					"%s: %s is clear of %s (band, crowd, owner, bar front)" % [pid, s.id, m.id])
			if not stage.is_empty():
				var r := Rect2(float(stage.min[0]), float(stage.min[2]), float(stage.max[0]) - float(stage.min[0]), float(stage.max[2]) - float(stage.min[2]))
				assert_false(r.grow(float(clear.get("boxes", 0.9))).has_point(p), "%s: %s is off the stage" % [pid, s.id])
	assert_gt(cantinas, 3, "the planets with a cantina were all looked at")


func test_no_bar_no_places() -> void:
	var tt := _town("open_space")
	if not tt.is_empty():
		assert_eq(CommunityNpc.seats(tt[0], tt[1]), [])
	assert_eq(CommunityNpc.seats(null, "port_town"), [])


# ------------------------------------------------------------------ the file

func test_a_regulars_file_passes_the_checks_and_is_seated() -> void:
	var n := _regular()
	assert_eq(CommunityNpc.validate(n), [], "a regular passes every check")
	assert_eq(CommunityNpc.spot_of(n), "cantina")
	assert_false(n.has("wares"), "the builder gives a regular no wares")
	assert_false(n.has("stall"), "nor a stall")
	var tt := _town("port_desert")
	var seats := CommunityNpc.seats(tt[0], "port_town").map(func(s): return str(s.id))
	assert_has(seats, "bar_4")
	var at := CommunityNpc.assign([n], seats, "cantina")
	assert_eq(str(at.get("bar_4", {}).get("id", "")), "tessa_morrow", "seated at the place they asked for")
	assert_eq(CommunityNpc.assign([n], ["vendor_6", "vendor_7"]), {}, "a regular never takes a stall")
	var text := CommunityNpc.to_json(n)
	assert_string_starts_with(text, "{\n  \"schema\": 2,\n  \"spot\": \"cantina\",")
	assert_eq(CommunityNpc.to_json(JSON.parse_string(text)), text, "the file reads back the same")


func test_a_regular_with_wares_or_a_stall_is_refused() -> void:
	var n := _regular()
	n["wares"] = "water"
	assert_has(_fields(CommunityNpc.validate(n)), "wares")
	n = _regular()
	n["stall"] = "vendor_6"
	assert_has(_fields(CommunityNpc.validate(n)), "schema")
	n = _regular()
	n["spot"] = "rooftop"
	assert_has(_fields(CommunityNpc.validate(n)), "spot")
	n = _regular()
	n.erase("seat")
	assert_has(_fields(CommunityNpc.validate(n)), "seat")


func test_a_schema_1_stall_file_still_loads_at_its_stall() -> void:
	var m := _marla()
	assert_eq(int(m.schema), 1, "the file in the repo is untouched")
	assert_false(m.has("spot"))
	assert_eq(CommunityNpc.validate(m), [], "schema 1 still passes")
	assert_eq(CommunityNpc.spot_of(m), "stall")
	assert_eq(CommunityNpc.place_of(m), "vendor_7")
	var tt := _town("port_desert")
	var stalls := CommunityNpc.free_stalls(tt[0], "port_town", CoreContent.shared())
	var keep := CommunityNpc.assign(CommunityNpc.in_town("port_town"), stalls)
	assert_eq(str(keep.get("vendor_7", {}).get("id", "")), "marla_teague", "she keeps her stall")
	assert_false(CommunityNpc.assign(CommunityNpc.in_town("port_town"), ["bar_1", "bar_4"], "cantina").values().has(m),
		"a stall keeper never takes a place at the bar")
	assert_eq(CommunityNpc.card(m).hears, ["market"], "she still hears the market")


func test_a_new_stall_file_says_its_spot() -> void:
	var n := CommunityNpc.blank("port_town", "vendor_6", "someone")
	assert_eq(int(n.schema), 2)
	assert_eq(str(n.spot), "stall")
	assert_true(n.has("wares"))
	assert_false(n.has("seat"))


# ------------------------------------------------------------------ the card

func test_a_regulars_card_hears_the_cantina_and_has_no_wares() -> void:
	var c := CommunityNpc.card(_regular())
	assert_eq(c.hears, ["cantina"], "a regular hears the cantina, not the market")
	assert_false(str(c.identity).contains("stall"), "no stall in who they are")
	assert_string_contains(str(c.identity), "cantina")
	var rules := " ".join(PackedStringArray(c.rules))
	assert_false(rules.contains("not for sale to this stranger"), "no stall rule")
	assert_string_contains(rules, "send them to the cantina owner")
	for banned in ["offer_job", "offer_item", "pour_drink", "offer_speeder", "offer_ship", "club_vibe"]:
		assert_false((c.actions as Array).has(banned), "a regular can not %s" % banned)
	var brain := NpcBrain.new(null, c)
	var b: Dictionary = brain.builder.briefing({ "place": { "town": "Dustwell", "planet": "Ochre" } }, Relationship.new(), [], [])
	assert_string_contains(str(b.message.content), "a regular at the bar of the cantina in Dustwell")


func test_a_regulars_sheet_says_where_they_sit() -> void:
	var body := CommunityNpc.pr_body(_regular())
	assert_string_contains(body, "A regular at place 4 at the cantina's bar in port_town.")
	assert_false(body.contains("selling"), "nothing for sale")
	assert_false(body.contains("{"), "every slot is filled")


# ------------------------------------------------------------------ clashes and your own

func test_two_files_asking_for_one_place_end_at_two_places() -> void:
	var a := _regular("aria_dunn", "bar_4")
	var b := _regular("brann_cole", "bar_4")
	var seats := ["bar_1", "bar_4", "bar_5"]
	var got := CommunityNpc.assign([b, a], seats, "cantina")
	assert_eq(str(got.bar_4.id), "aria_dunn", "the first id keeps the place it asked for")
	assert_eq(str(got.bar_1.id), "brann_cole", "the later takes the first place left")
	assert_eq(got.size(), 2, "two files, two places")
	assert_eq(CommunityNpc.assign([a, b], seats, "cantina"), got, "the same on every machine, whatever the order")


func test_a_sent_regular_is_in_your_game_at_once() -> void:
	var n := _regular("pell_rusk", "bar_5")
	assert_eq(CommunityNpc.validate(n, CommunityNpc.in_town("port_town")), [])
	CommunityNpc.keep_mine(n, "https://github.com/wr-max52/openspace-game/pull/902", 902)
	var here := CommunityNpc.in_town("port_town")
	var me: Array = here.filter(func(d): return str(d.id) == "pell_rusk")
	assert_eq(me.size(), 1, "there at once")
	assert_true(bool(me[0].get("_mine", false)))
	var at := CommunityNpc.assign(here, ["bar_1", "bar_4", "bar_5"], "cantina")
	assert_eq(str(at.get("bar_5", {}).get("id", "")), "pell_rusk", "at their place at the bar")
	assert_false(CommunityNpc.assign(here, ["vendor_5", "vendor_6", "vendor_7"]).values().any(func(d): return str(d.id) == "pell_rusk"),
		"never at a stall")
	assert_string_contains(str(CommunityMine.submissions()[0].where), "place 5 at the cantina's bar")
