extends GutTest
## Issue #1193: Send a planet. One planet per pull request: its file and its two
## pictures, inside the planet kind's folders, with a planet sheet as the body.
## A fake GitHub (tests/test_community_submission.gut.gd's) answers instead of
## the network: a first send opens one pull request, a second updates it; two
## planet files are refused before anything is sent. Headless there are no
## pictures: the submission still works and the sheet says so.

const SubmissionTest := preload("res://tests/test_community_submission.gut.gd")
const EXAMPLE := "ember_hollow"
const ACCOUNT := "user://test_planet_send/github.dat"
const ROOT := "user://test_planet_send"
## Not real pictures: the submission only carries the bytes.
const ORBIT_PNG := [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3]
const TOWN_PNG := [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 4, 5, 6, 7]

var _gh
var _client: GitHubClient
var panel: PlanetBuilderPanel


func before_each() -> void:
	GitHubAuth.account_path = ACCOUNT
	GitHubAuth.save_account("tok", "sandy-dev")
	CommunityMine.root = ROOT + "/mine"
	CommunityMine.list_path = ROOT + "/submissions.json"
	_gh = SubmissionTest.FakeGitHub.new()
	_client = GitHubClient.new()
	_client.transport = _gh
	add_child_autofree(_client)


func after_each() -> void:
	if panel != null and is_instance_valid(panel):
		panel.close()
		panel.free()
	panel = null
	get_tree().paused = false
	var draft := CommunityPlanet.draft_path("frontier_1", 3)
	if FileAccess.file_exists(draft):
		DirAccess.remove_absolute(draft)
	GitHubAuth.forget()
	GitHubAuth.account_path = ""
	CommunityMine.root = ""
	CommunityMine.list_path = ""
	_wipe(ProjectSettings.globalize_path(ROOT))


func _wipe(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for d in DirAccess.get_directories_at(dir):
		_wipe(dir.path_join(d))
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)


func _example() -> Dictionary:
	return CommunityPlanet.load_files().filter(func(e): return str(e.data.id) == EXAMPLE)[0].data.duplicate(true)


func _pics() -> Dictionary:
	return { "orbit": PackedByteArray(ORBIT_PNG), "town": PackedByteArray(TOWN_PNG) }


func _paths(sub: Dictionary) -> Array:
	return (sub.files as Array).map(func(f): return str(f.path))


# ------------------------------------------------------------------ the submission

func test_the_example_is_one_json_and_two_pngs_in_the_kinds_folders() -> void:
	var sub := CommunityPlanet.submission(_example(), _pics())
	assert_eq(str(sub.kind), "planet")
	assert_eq(_paths(sub), ["content/community/planets/ember_hollow.json",
		"docs/community/planets/ember_hollow_orbit.png", "docs/community/planets/ember_hollow_town.png"])
	assert_eq(_paths(sub).filter(func(p): return str(p).ends_with(".json")).size(), 1, "one planet file")
	assert_eq(_paths(sub).filter(func(p): return str(p).ends_with(".png")).size(), 2, "two pictures")
	assert_eq(CommunitySubmission.problems(sub), [], "every file inside the planet kind's folders")
	var folders: Array = CommunitySubmission.kind_cfg("planet").folders
	for p in _paths(sub):
		assert_true(folders.any(func(f): return str(p).begins_with(str(f) + "/")), "%s is in a planet folder" % p)
	assert_eq((sub.files[1].bytes as PackedByteArray), PackedByteArray(ORBIT_PNG), "the orbit picture's bytes")
	assert_eq(str(sub.files[0].text), CommunityPlanet.to_json(_example()), "the file as the builder writes it")
	assert_eq(str(sub.branch), "community/planet-ember_hollow")


func test_the_title_says_what_and_where() -> void:
	var p := _example()
	var sub := CommunityPlanet.submission(p, _pics())
	var system := PlanetGen.system_label("frontier_1")
	assert_eq(str(sub.title), "Community planet: %s, red desert world (%s, orbit 3)" % [CommunityPlanet.display_name(p), system])
	assert_eq(str(sub.commit), str(sub.title))
	p["name"] = "Cinderfall"
	assert_string_starts_with(str(CommunityPlanet.submission(p).title), "Community planet: Cinderfall, red desert world")


func test_the_sheet_names_the_system_orbit_kind_and_town() -> void:
	var body := str(CommunityPlanet.submission(_example(), _pics()).body)
	assert_string_contains(body, "@wr-max52")
	assert_string_contains(body, PlanetGen.system_label("frontier_1"))
	assert_string_contains(body, "orbit 3")
	assert_string_contains(body, "Red desert world")
	assert_string_contains(body, "A generated town")
	assert_string_contains(body, "18 of 50", "the town's size")
	assert_string_contains(body, "red_rock", "the town's style")
	assert_string_contains(body, "A band on the stage", "the club night")
	assert_string_contains(body, "Desert cantina owner")
	assert_string_contains(body, "| Mountains | some |")
	assert_string_contains(body, "## Camps and posts\n1 droid post, 1 racers camp", "the example's camp and post (#1191)")
	assert_string_contains(body, "{fork}/{commit}/docs/community/planets/ember_hollow_orbit.png", "the orbit picture, linked once the commit is made")
	assert_string_contains(body, "{fork}/{commit}/docs/community/planets/ember_hollow_town.png")
	assert_false(body.contains("No picture"))
	assert_false(RegEx.create_from_string("\\{[a-z_]+\\}").search(body.replace("{fork}", "").replace("{commit}", "")) != null,
		"every blank of the sheet is filled")


func test_camps_and_posts_are_counted() -> void:
	var p := _example()
	p["places"] = { "camps": 2, "posts": [{ "at": 1 }] }
	assert_eq(CommunityPlanet.places_text(p), "2 camps, 1 posts")


func test_headless_there_are_no_pictures_and_the_sheet_says_so() -> void:
	var p := _example()
	assert_eq(await StillShot.planet_orbit(self, p), PackedByteArray(), "no renderer, no picture")
	assert_eq(await StillShot.planet_town(self, p), PackedByteArray())
	var sub := CommunityPlanet.submission(p, { "orbit": PackedByteArray(), "town": PackedByteArray() })
	assert_eq(_paths(sub), ["content/community/planets/ember_hollow.json"], "the file alone")
	assert_eq(CommunitySubmission.problems(sub), [], "still good to send")
	assert_eq(str(sub.body).count("No picture: the game could not take one."), 2)


func test_the_town_picture_is_the_towns_boxes_with_one_floor() -> void:
	var built := PlanetGen.make(CommunityPlanet.planet(_example()))
	var layout = load("res://src/systems/world/town_layout.gd").new()
	layout.load_from_dict(built.town)
	var floors: Array = layout.boxes().filter(func(b): return str(b.get("kind", "")) == "floor")
	assert_gt(floors.size(), 1, "the example town has more than one floor box")
	var blocks := StillShot.town_blocks(layout.boxes(), CommunityPlanet.send_cfg().town_still.colors, Color.BLACK)
	var ground: Array = blocks.get_children().filter(func(m): return (m.material_override as StandardMaterial3D).albedo_color == Color.BLACK)
	assert_eq(ground.size(), 1, "one floor drawn, so no two surfaces share a level")
	assert_gt(blocks.get_child_count(), 5, "the town's walls and buildings")
	blocks.free()


func test_two_planet_files_are_refused_before_anything_is_sent() -> void:
	var a := _example()
	var b := _example()
	b["id"] = "second_world"
	var sub := CommunitySubmission.make("planet", "ember_hollow", "Two worlds", [
		{ "path": CommunityPlanet.repo_path(a), "text": CommunityPlanet.to_json(a) },
		{ "path": CommunityPlanet.repo_path(b), "text": CommunityPlanet.to_json(b) }], "body")
	var bad := CommunitySubmission.problems(sub)
	assert_eq(bad.size(), 1)
	assert_string_contains(str(bad[0]), "One at a time")
	var res: Dictionary = await CommunitySubmission.send(_client, sub)
	assert_false(bool(res.ok))
	assert_true(_gh.sent.is_empty(), "no request left the computer")


# ------------------------------------------------------------------ sending

func test_a_send_opens_one_pull_request_and_a_second_updates_it() -> void:
	var sub := CommunityPlanet.submission(_example(), _pics())
	var res: Dictionary = await CommunitySubmission.send(_client, sub)
	assert_true(bool(res.ok), str(res.get("text", "")))
	assert_false(bool(res.updated))
	assert_eq(_gh.pulls.size(), 1)
	assert_eq(str(_gh.pulls[0].head), "sandy-dev:community/planet-ember_hollow")
	assert_eq(str(_gh.pulls[0].title), str(sub.title))
	assert_string_contains(str(_gh.pulls[0].body), "sandy-dev/openspace-game/", "the pictures link the fork's commit")
	var head := str(_gh.refs["sandy-dev/openspace-game|community/planet-ember_hollow"])
	var entries: Array = _gh.trees[_gh.commits[head].tree].entries
	assert_eq(entries.map(func(e): return str(e.path)), _paths(sub), "the file and both pictures in one commit")
	res = await CommunitySubmission.send(_client, sub)
	assert_true(bool(res.ok), str(res.get("text", "")))
	assert_true(bool(res.updated), "sending again while it is open updates it")
	assert_eq(_gh.pulls.size(), 1, "never a twin")


func test_the_builders_send_opens_it_and_lists_it_in_my_submissions() -> void:
	panel = PlanetBuilderPanel.new()
	add_child(panel)
	var p := _example()
	p["name"] = "Ember Hollow"           # the builder's id comes from the name: ember_hollow
	panel.open_on(p)
	get_tree().paused = false
	panel.connect_box.client.transport = _gh
	panel._refresh_checks()
	assert_eq(str((panel._f.author as LineEdit).text), "sandy-dev", "the handle is the connected account's")
	assert_eq(str(panel.planet.author), "sandy-dev", "and so is the file's author")
	assert_eq(str(panel.planet.id), EXAMPLE)
	assert_eq(panel.errors, [], "the example has no errors")
	assert_false(panel.send_button.disabled, "connected and no errors: Send is on")
	var got: Array = []
	panel.sent.connect(func(p, url): got.append([str(p.id), url]))
	await panel.send()
	assert_eq(_gh.pulls.size(), 1, str(panel.status.text))
	assert_true(panel.sent_row.visible)
	assert_eq(got.size(), 1)
	var rows := CommunityMine.submissions()
	assert_eq(rows.size(), 1)
	assert_eq(str(rows[0].kind), "planet")
	assert_eq(str(rows[0].id), EXAMPLE)
	assert_eq(str(rows[0].url), str(_gh.pulls[0].html_url))
	assert_string_contains(str(rows[0].where), "orbit 3")
	await panel.send()
	assert_eq(_gh.pulls.size(), 1, "the second press updates it")
	assert_eq(CommunityMine.submissions().size(), 1, "one row for one pull request")
