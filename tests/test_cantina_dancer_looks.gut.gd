extends GutTest
## Issue #1222: a dancer look for every cantina and a band look for every new
## band, all on the kit we have. Every new profile is in the manifest and loads,
## every new look names only kit pieces, colours and casts that exist, every
## dancer dances something the game knows, and the two that can be seen today
## (Sootwell's stage, the Crown's) are placed.

const CoreContent := preload("res://src/systems/dataload/core_content.gd")

## profile -> its look (characters.json)
const DANCERS := {
	"dancer_crown": "dancer_crown", "dancer_pilgrim": "dancer_pilgrim",
	"dancer_sootwell": "dancer_sootwell", "dancer_sootwell_roll": "dancer_sootwell",
	"dancer_highfold": "dancer_highfold", "dancer_highfold_groove": "dancer_highfold",
	"dancer_lantern": "dancer_lantern", "dancer_tide": "dancer_tide",
	"dancer_ring": "dancer_ring", "dancer_dark": "dancer_dark", "dancer_home": "dancer_home",
}
const BANDS := ["sootwell", "highfold", "tide", "ring", "dark", "lantern"]
## role -> [the profile it is built on, its ClubMoves loop, its instrument (ClubProps)]
const PLAYERS := { "dj": ["club_dj", "dj", "dj_desk"], "drummer": ["club_drummer", "drum", "drum_kit"], "bassist": ["club_bassist", "bass", "upright_bass"] }
const PARTS := ["head", "torso", "legs", "body"]

var cc
var kit: CharacterKit


func before_all() -> void:
	cc = CoreContent.new()
	cc.load_from()
	kit = CharacterKit.new(LookMaterials.new())


func _looks() -> Array:
	var out := []
	for id in DANCERS:
		if not out.has(DANCERS[id]):
			out.append(DANCERS[id])
	for b in BANDS:
		out.append("band_" + b)
	return out


func test_every_dancer_profile_loads_and_dances() -> void:
	var looks := {}
	for id in DANCERS:
		assert_true(cc.soldiers.has(id), id + " is in the manifest")
		var s: Dictionary = cc.get_soldier(id)
		assert_eq(str(s.get("archetype", "")), DANCERS[id], id + " wears its look")
		assert_true(bool(s.get("ambient", false)), id + " is a performer")
		assert_eq(s.get("weapon", { "x": 1 }), {}, id + " is unarmed")
		var style := str(s.get("dance_style", ""))
		var known := FloatDances.is_dance(style) or (style == "" and (bool(s.get("dance_loop", false)) or s.has("groove")))
		assert_true(known, "%s dances something the game knows ('%s')" % [id, style])
		looks[DANCERS[id]] = true
	assert_eq(looks.size(), 9, "nine new dancer looks (AZ-406 keeps its field dancers)")
	assert_true(cc.soldiers.has("field_dancer_stage"), "AZ-406's dancer is still there")


func test_every_band_has_its_three_players_on_the_instruments_we_have() -> void:
	for b in BANDS:
		for role in PLAYERS:
			var id := "band_%s_%s" % [b, role]
			assert_true(cc.soldiers.has(id), id + " is in the manifest")
			var s: Dictionary = cc.get_soldier(id)
			assert_eq(str(cc.soldiers.get(id, {}).get("base", "")), str(PLAYERS[role][0]), id + " is built on the club's player")
			assert_eq(str(s.get("archetype", "")), "band_" + b, id + " wears the band's look")
			assert_eq(str(s.get("perform", "")), str(PLAYERS[role][1]), id + " plays a loop that exists")
			assert_true(ClubMoves.KINDS.has(str(s.get("perform", ""))), id + " has playing moves")
			assert_true(bool(s.get("band", false)), id + " is the band")


func test_every_look_names_only_kit_pieces_colours_and_casts_that_exist() -> void:
	var scene := load(str(kit.palettes["player_smuggler"].model.scene)) as PackedScene
	var parts := scene.instantiate()
	var seen := {}
	for look in _looks():
		assert_true(kit.palettes.has(look), look + " is a look")
		var p: Dictionary = kit.palettes.get(look, {})
		assert_eq(str(p.get("base", "")), "player_smuggler", look + " is written on the player (a base is one level deep)")
		var model: Dictionary = p.get("model", {})
		var colors := str(kit.palettes["player_smuggler"].model.colors)
		var worn := 0
		var players := 0
		for part in model.get("parts", {}):
			assert_true(PARTS.has(part), "%s: %s is a part of the kit" % [look, part])
			for choice in model.parts[part]:
				worn += 1
				var pc := str(choice).split(":", true, 1)
				players += 1 if CharacterKit.is_player_piece(str(choice)) else 0
				assert_not_null(parts.find_child("%s_%s" % [pc[0], part], true, false), "%s: the kit has the piece %s_%s" % [look, pc[0], part])
				if pc.size() == 2:
					var own := ResourceLoader.exists(colors % ("%s_%s_%s" % [pc[0], part, pc[1]]))
					assert_true(own or ResourceLoader.exists(colors % ("%s_%s" % [pc[0], pc[1]])), "%s: the kit has the colour %s" % [look, choice])
		assert_gt(worn, 1, look + " wears something")
		assert_lt(players, 2, look + " wears at most one of the player's pieces")
		for k in model.get("tint", {}):
			assert_true(["albedo", "emission"].has(k), "%s: a cast is albedo or emission" % look)
			assert_true(Color.html_is_valid(str(model.tint[k])), "%s: %s is a colour" % [look, model.tint[k]])
		var key := JSON.stringify([model.get("parts", {}), model.get("tint", {})])
		assert_false(seen.has(key), "%s is not %s again" % [look, seen.get(key, "")])
		seen[key] = look
	parts.free()


func test_every_look_builds_on_the_one_skeleton() -> void:
	for look in _looks():
		var c := kit.build(look)
		assert_true(c.has_meta("skin"), look + " has the kit model")
		if c.has_meta("skin"):
			var listed: Dictionary = kit.palettes[look].model.parts
			var want := {}
			for part in listed:
				if not (listed[part] as Array).is_empty():
					want[part] = str(listed[part][0])
			assert_eq(c.get_meta("outfit", {}), want, look + " wears what it lists")
		c.free()


func test_sootwell_and_the_crown_show_theirs_today() -> void:
	var planet: Dictionary = PlanetGen.build("port_red", cc)
	var crown := ""
	for m in planet.town.get("markers", []):
		if str(m.get("id", "")) == "cantina_dancer":
			crown = str(m.get("soldier", ""))
	assert_eq(crown, "dancer_crown", "the Crown has its first stage dancer")
	var st: Dictionary = planet.cfg.get("settlements", {})
	var soot := ""
	for place in st.get("places", []):
		if str(place.get("id", "")) != "sootwell":
			continue
		var lay := SettlementGen.layout(place, st)
		Settlements._stage_dancer(lay, place)
		for m in lay.get("markers", []):
			if str(m.get("id", "")) == "cantina_dancer":
				soot = str(m.get("soldier", ""))
	assert_eq(soot, "dancer_sootwell", "Sootwell's stage dancer is the ember dancer")
