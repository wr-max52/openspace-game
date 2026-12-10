extends GutTest
## Issue #147: player-made stall keepers (content/community/npcs, CommunityNpc).
## Every file in the folder must pass the builder's own checks, build into a card
## a brain can run on, and keep to talk only. Runs on every pull request that adds one.

const PORT := "res://content/core/towns/port_round.json"
const CoreContent := preload("res://src/systems/dataload/core_content.gd")


class FakeTown:
	var data: Dictionary
	func _init(d: Dictionary) -> void:
		data = d
	func markers() -> Array:
		return data.get("markers", [])


func _good() -> Dictionary:
	var n := CommunityNpc.blank("port_town", "vendor_5", "someone")
	n["id"] = "dorrin_vale"
	n["name"] = "Dorrin Vale"
	n["label"] = "Water seller"
	n["wares"] = "water"
	n["identity"] = "A water seller who knows every well in the district by taste."
	n["backstory"] = "Lost a brother to the desert and never lets anyone leave thirsty."
	n["speech"] = ["Speaks slowly.", "Never wastes a word."]
	n["knows"] = { "fence": "Cheats everyone but pays on time." }
	n["greetings"] = { "stranger": ["Water?"], "regular": [] }
	n["lines"] = { "small_talk": ["Hot one.", "Wells are low."], "bye": ["Drink up."] }
	return n


func _fields(errs: Array) -> Array:
	return errs.map(func(e): return str(e.field))


# ------------------------------------------------------------------ the folder

func test_every_file_is_valid_and_named_by_its_id() -> void:
	var files := CommunityNpc.load_files()
	assert_gt(files.size(), 0, "the folder has at least the sample stall keeper")
	var seen: Array = []
	for e in files:
		var d: Dictionary = e.data
		assert_false(d.is_empty(), "%s parses as a JSON object" % e.file)
		assert_eq(str(d.get("id", "")) + ".json", str(e.file), "%s is named by its id" % e.file)
		var errs := CommunityNpc.validate(d, seen)
		# Each problem in full, field and the builder's words (issue #1178: the
		# GitHub log says what failed).
		var why := PackedStringArray(errs.map(func(x): return "field '%s': %s" % [x.field, x.text]))
		assert_true(errs.is_empty(), "%s passes every check%s" % [e.file, "" if why.is_empty() else " -- " + "; ".join(why)])
		seen.append(d)


func test_every_file_builds_a_card_that_only_talks() -> void:
	for e in CommunityNpc.load_files():
		var c := CommunityNpc.card(e.data)
		assert_eq(str(c.id), "community_" + str(e.data.id))
		assert_true(bool(c.get("community", false)))
		for banned in ["offer_job", "offer_item", "pour_drink", "offer_speeder", "offer_ship", "club_vibe"]:
			assert_false((c.actions as Array).has(banned), "%s can not %s" % [e.file, banned])
		assert_eq(c.hears, ["market"], "they hear the market")
		assert_false((c.canned.default as Array).is_empty(), "small talk with no model")
		assert_false((c.greetings.stranger as Array).is_empty())
		var brain := NpcBrain.new(null, c)
		var persona: String = brain.builder.persona_message().content
		assert_string_contains(persona, str(c.name))
		assert_string_contains(str(brain.builder.rules_message().content), "<player_says>", "the template's rules are in")
		assert_false((brain.builder.actions() as Array).has("offer_job"), "the brain offers no jobs")


# ------------------------------------------------------------------ checks

func test_a_good_file_passes() -> void:
	assert_eq(CommunityNpc.validate(_good()), [])


func test_a_blank_file_lists_what_is_missing() -> void:
	var f := _fields(CommunityNpc.validate(CommunityNpc.blank("port_town", "vendor_5", "")))
	for want in ["id", "author", "label", "identity", "greetings_stranger", "small_talk", "bye"]:
		assert_has(f, want, "a blank file is missing %s" % want)


func test_franchise_words_are_caught() -> void:
	var blocked: Array = CommunityNpc._blocklist().get("terms", [])
	var n := _good()
	n["backstory"] = "Once flew a " + str(blocked[0]) + " for a living."
	assert_has(_fields(CommunityNpc.validate(n)), "text")


func test_an_authored_name_is_taken() -> void:
	var n := _good()
	n["name"] = CommunityNpc.knowable().values()[0]
	n["id"] = CommunityNpc.slug(n.name)
	assert_has(_fields(CommunityNpc.validate(n)), "name")


func test_two_files_can_not_share_a_name_or_id() -> void:
	var a := _good()
	var b := _good()
	b["label"] = "Other"
	var f := _fields(CommunityNpc.validate(b, [a]))
	assert_has(f, "id")
	assert_has(f, "name")


func test_remnant_armour_and_unknown_fields_are_refused() -> void:
	var n := _good()
	n["look"]["torso"] = "guard:gunmetal"
	n["price"] = 10
	var f := _fields(CommunityNpc.validate(n))
	assert_has(f, "look", "no Remnant armour on a stall keeper")
	assert_has(f, "schema", "no fields the builder does not make")


func test_unknown_people_are_refused() -> void:
	var n := _good()
	n["knows"] = { "the_emperor": "Hates him." }
	assert_has(_fields(CommunityNpc.validate(n)), "knows")


# ------------------------------------------------------------------ the card

func test_no_name_means_known_by_their_trade() -> void:
	var n := _good()
	n["name"] = ""
	var c := CommunityNpc.card(n)
	assert_eq(str(c.name), "The Water seller")
	assert_true(" ".join(PackedStringArray(c.voice)).contains("never give your name"))


func test_a_secret_adds_the_hint_tool_and_a_trusted_secret() -> void:
	var n := _good()
	assert_false((CommunityNpc.card(n).actions as Array).has("hint_secret"))
	n["secret"] = "Waters down the barrels for troopers."
	var c := CommunityNpc.card(n)
	assert_true((c.actions as Array).has("hint_secret"))
	assert_eq(str(c.secrets[0].tier), "trusted")


func test_the_briefing_puts_them_at_a_stall() -> void:
	var brain := NpcBrain.new(null, CommunityNpc.card(_good()))
	var b: Dictionary = brain.builder.briefing({ "place": { "town": "Dustwell", "planet": "Ochre" } }, Relationship.new(), [], [])
	assert_string_contains(str(b.message.content), "you keep a stall in the market of Dustwell")


func test_a_draft_has_its_own_id() -> void:
	assert_eq(str(CommunityNpc.card(_good(), true).id), "community_draft_dorrin_vale")


# ------------------------------------------------------------------ stalls

func test_the_port_has_eight_free_stalls() -> void:
	var town := FakeTown.new(CommunityNpc._read(PORT))
	var cc := CoreContent.new()
	cc.load_from()
	var free := CommunityNpc.free_stalls(town, "port_town", cc)
	assert_eq(free.size(), 8, "vendor_6 to vendor_13: the merchants with nothing to sell")
	for used in ["vendor_1", "vendor_2", "vendor_3", "vendor_4", "vendor_5"]:
		assert_does_not_have(free, used, "%s is a vendor's" % used)
	assert_eq(CommunityNpc.free_stalls(town, "moon_town", cc), [], "V1: the port only")


func test_clashes_are_settled_by_id() -> void:
	var a := { "id": "aaa", "stall": "s2" }
	var b := { "id": "bbb", "stall": "s2" }
	var c := { "id": "ccc", "stall": "nowhere" }
	var d := { "id": "ddd", "stall": "s1" }
	var got := CommunityNpc.assign([d, c, b, a], ["s1", "s2", "s3"])
	assert_eq(str(got.s2.id), "aaa", "the first id keeps the stall it asked for")
	assert_eq(str(got.s1.id), "ddd")
	assert_eq(str(got.s3.id), "bbb", "the next takes the first stall left")
	assert_eq(got.size(), 3, "no stall for the last one")


# ------------------------------------------------------------------ send

func test_the_link_opens_github_with_the_file() -> void:
	var n := _good()
	var link := CommunityNpc.pr_url(n)
	assert_true(bool(link.full))
	assert_string_starts_with(str(link.url), "https://github.com/wr-max52/openspace-game/new/main?filename=content%2Fcommunity%2Fnpcs%2Fdorrin_vale.json&value=")
	var value := str(link.url).get_slice("&value=", 1).uri_decode()
	assert_eq(value, CommunityNpc.to_json(n))


func test_a_long_file_goes_as_a_blank_page() -> void:
	var n := _good()
	n["backstory"] = "x".repeat(9000)
	var link := CommunityNpc.pr_url(n)
	assert_false(bool(link.full))
	assert_false(str(link.url).contains("&value="))


func test_the_file_reads_back_the_same() -> void:
	var n := _good()
	var text := CommunityNpc.to_json(n)
	assert_string_starts_with(text, "{\n  \"schema\": 2,\n  \"spot\": \"stall\",")
	var back = JSON.parse_string(text)
	assert_eq(CommunityNpc.validate(back), [])
	assert_eq(CommunityNpc.to_json(back), text, "stable: the same file every time")


# ------------------------------------------------------------------ credit (issue #1180)

func test_a_community_file_is_credited_to_its_author() -> void:
	var marla: Dictionary = {}
	for e in CommunityNpc.load_files():
		if str(e.data.get("id", "")) == "marla_teague":
			marla = e.data
	assert_false(marla.is_empty(), "the sample stall keeper is in the folder")
	var line := CommunityNpc.credit(marla)
	assert_eq(line, str(CommunityNpc.config().credit) % str(marla.author), "the wording is community.json's")
	assert_string_contains(line, "@" + str(marla.author))
	assert_eq(CommunityNpc.credit_url(marla), "https://github.com/" + str(marla.author))
	var brain := NpcBrain.new(null, CommunityNpc.card(marla))
	assert_false(str(brain.builder.persona_message().content).contains(line), "they do not know who made them")


func test_the_games_own_characters_have_no_credit() -> void:
	var owner := CommunityNpc._read("res://content/core/npcs/cantina_owner_card.json")
	assert_false(owner.is_empty(), "the cantina owner's card reads")
	assert_eq(CommunityNpc.credit(owner), "")
	assert_eq(CommunityNpc.credit_url(owner), "")
	assert_eq(TalkSpot.new().credit, "", "a talk spot has no credit unless one is set")
	assert_eq(CommunityNpc.credit(CommunityNpc.blank("port_town", "vendor_5", "")), "", "a draft with no handle yet")


func test_the_chat_card_shows_the_credit_only_when_set() -> void:
	var panel := DialoguePanel.new()
	add_child_autofree(panel)
	panel.open("Marla Teague", "Pots?")
	assert_false(panel.credit_shown(), "no line on a fresh card")
	panel.set_credit("Community Built: @someone", "https://github.com/someone")
	assert_true(panel.credit_shown())
	assert_eq(panel.credit(), "Community Built: @someone")
	panel.open("Oda Vell", "What'll it be?")
	assert_false(panel.credit_shown(), "a new talk starts with none: the host sets it")
	assert_eq(panel.credit(), "")


# ------------------------------------------------------------------ issue #1181: every planet

class LayoutTown:
	var t
	func _init(d: Dictionary) -> void:
		t = load("res://src/systems/world/town_layout.gd").new()
		t.load_from_dict(d)
	func markers() -> Array:
		return t.markers()


func test_every_planet_town_takes_part_and_open_space_does_not() -> void:
	var towns := CommunityNpc.towns()
	for t in ["port_town", "port_red_town", "port_tide_town", "grit_station_town", "cinder_station_town"]:
		assert_has(towns, t)
	assert_does_not_have(towns, "open_space_town")


func test_other_planets_have_free_market_stalls() -> void:
	var cc = CoreContent.shared()
	for pid in ["port_red", "port_tide", "scatter_field"]:
		var p := PlanetGen.build(pid, cc)
		var free := CommunityNpc.free_stalls(LayoutTown.new(p.town), str(p.town_id), cc)
		assert_false(free.is_empty(), "%s has free stalls" % pid)
		for v in cc.vendors_in(str(p.town_id)):
			assert_does_not_have(free, str(v.marker), "%s: a vendor's stall is not free" % pid)
		for m in free:
			assert_true(str(m).begins_with("vendor_"), "%s: only the market's own stalls" % pid)
	# The stations' one market stall is the fence's; their other merchants work the
	# club's rave stalls. A bare station gives none away.
	for pid in ["grit_station", "cinder_station"]:
		var p := PlanetGen.build(pid, cc)
		assert_eq(CommunityNpc.free_stalls(LayoutTown.new(p.town), str(p.town_id), cc), [], pid)


func test_a_keeper_off_the_home_planet_knows_their_own_town() -> void:
	var n := _good()
	n["town"] = "port_red_town"
	n["stall"] = "vendor_2"
	var owner := CommunityNpc.owner_name("port_red")
	assert_eq(CommunityNpc.knowable("port_red_town"), { "cantina_owner": owner })
	n["knows"] = { "fence": "Cheats everyone." }
	assert_has(_fields(CommunityNpc.validate(n)), "knows", "the port's fence is not on the red planet")
	n["knows"] = { "cantina_owner": "Runs a tight bar." }
	assert_eq(CommunityNpc.validate(n), [])
	var c := CommunityNpc.card(n)
	assert_string_contains(str(c.get("people", "")), owner)
	assert_false(str(c.identity).contains("desert spaceport"), "not the home port")
	assert_true(c.has("world_text"), "their own town's briefing")
	assert_false(str(c.world_text.get("town", "")).contains("Skrugs"), "none of the home port's people")


func test_the_port_is_unchanged() -> void:
	var m: Dictionary = CommunityNpc.load_files().filter(func(f): return str(f.data.id) == "marla_teague")[0].data
	var c := CommunityNpc.card(m)
	assert_false(c.has("world_text"), "the port's keepers keep the port's briefing")
	assert_string_contains(str(c.identity), "frontier desert spaceport")
	assert_eq(CommunityNpc.knowable("port_town").size(), CommunityNpc.knowable().size())


func test_a_town_that_does_not_exist_is_refused() -> void:
	var n := _good()
	n["town"] = "nowhere_town"
	assert_has(_fields(CommunityNpc.validate(n)), "town")
