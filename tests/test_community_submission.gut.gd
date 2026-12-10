extends GutTest
## Issue #1176: sending from the game (CommunitySubmission). A fake GitHub that
## keeps state (forks, branches, commits, pull requests) answers instead of the
## network: a first send forks, makes one branch, one commit with every file and
## one pull request; sending again updates it; a fork under another name is used;
## a file outside its kind's folders is refused before anything is sent; an expired
## sign-in stops with "connect again".

const ACCOUNT := "user://test_community_submission/github.dat"
const UP := "wr-max52/openspace-game"


## Just enough of GitHub's REST API, with state.
class FakeGitHub:
	var login := "sandy-dev"
	var fork_name := "sandy-dev/openspace-game"
	var can_push := false
	var fork_made := false
	var expired := false
	var refs := {}                 ## "repo|branch" -> sha
	var commits := {}              ## sha -> { tree, parents, message }
	var trees := {}                ## sha -> { base, entries }
	var blobs := {}                ## sha -> content (base64)
	var pulls: Array = []          ## { number, head, title, body, state, html_url }
	var main_files := {}           ## path -> text already in the game
	var sent: Array = []
	var _n := 0

	func _init() -> void:
		commits["base0"] = { "tree": "tree0", "parents": [], "message": "main" }
		refs[UP + "|main"] = "base0"

	func _id(p: String) -> String:
		_n += 1
		return "%s%d" % [p, _n]

	func fetch(req: Dictionary) -> Dictionary:
		sent.append(req)
		if expired:
			return _a(401, { "message": "Bad credentials" })
		var url := str(req.url).replace("https://api.github.com", "")
		var path := url.get_slice("?", 0)
		var query := url.get_slice("?", 1) if url.contains("?") else ""
		var m := str(req.method)
		var body = JSON.parse_string(str(req.body)) if str(req.body) != "" else null
		var parts := path.split("/", false)
		if m == "GET" and path == "/repos/" + UP:
			return _a(200, { "full_name": UP, "permissions": { "push": can_push } })
		if m == "POST" and path == "/repos/%s/forks" % UP:
			fork_made = true
			refs[fork_name + "|main"] = refs[UP + "|main"]
			return _a(202, { "full_name": fork_name })
		if m == "GET" and path.begins_with("/repos/%s/pulls" % UP):
			var head := query.get_slice("head=", 1).get_slice("&", 0).uri_decode()
			return _a(200, pulls.filter(func(p): return p.head == head and p.state == "open"))
		if m == "GET" and path.contains("/contents/"):
			var fp := path.get_slice("/contents/", 1).uri_decode()
			if main_files.has(fp):
				return _a(200, { "content": Marshalls.utf8_to_base64(main_files[fp]) })
			return _a(404, { "message": "Not Found" })
		if path.contains("/git/"):
			var repo := "%s/%s" % [parts[1], parts[2]]
			var rest := path.get_slice("/git/", 1)
			if m == "GET" and rest.begins_with("ref/heads/"):
				var key := repo + "|" + rest.trim_prefix("ref/heads/")
				return _a(200, { "object": { "sha": refs[key] } }) if refs.has(key) else _a(404, { "message": "Not Found" })
			if m == "GET" and rest.begins_with("commits/"):
				var sha := rest.trim_prefix("commits/")
				return _a(200, { "sha": sha, "tree": { "sha": commits[sha].tree } }) if commits.has(sha) else _a(404, {})
			if m == "POST" and rest == "blobs":
				var b := _id("blob")
				blobs[b] = body.content
				return _a(201, { "sha": b })
			if m == "POST" and rest == "trees":
				var t := _id("tree")
				trees[t] = { "base": body.base_tree, "entries": body.tree }
				return _a(201, { "sha": t })
			if m == "POST" and rest == "commits":
				var c := _id("commit")
				commits[c] = { "tree": body.tree, "parents": body.parents, "message": body.message }
				return _a(201, { "sha": c })
			if m == "POST" and rest == "refs":
				refs[repo + "|" + str(body.ref).trim_prefix("refs/heads/")] = body.sha
				return _a(201, {})
			if m == "PATCH" and rest.begins_with("refs/heads/"):
				refs[repo + "|" + rest.trim_prefix("refs/heads/")] = body.sha
				return _a(200, {})
		if m == "POST" and path == "/repos/%s/pulls" % UP:
			var p := { "number": 900 + pulls.size(), "head": body.head, "title": body.title, "body": body.body, "state": "open",
				"maintainer_can_modify": body.maintainer_can_modify, "html_url": "https://github.com/%s/pull/%d" % [UP, 900 + pulls.size()] }
			pulls.append(p)
			return _a(201, p)
		if m == "PATCH" and path.begins_with("/repos/%s/pulls/" % UP):
			var n := int(path.get_file())
			for p in pulls:
				if int(p.number) == n:
					p.title = body.title
					p.body = body.body
					return _a(200, p)
		return _a(404, { "message": "fake: no route for %s %s" % [m, path] })

	func _a(code: int, j) -> Dictionary:
		return { "ok": true, "code": code, "body": JSON.stringify(j) }

	func posts(part: String) -> int:
		return sent.filter(func(r): return str(r.method) != "GET" and str(r.url).contains(part)).size()


var _gh: FakeGitHub
var _client: GitHubClient


func before_each() -> void:
	GitHubAuth.account_path = ACCOUNT
	GitHubAuth.save_account("tok", "sandy-dev")
	_gh = FakeGitHub.new()
	_client = GitHubClient.new()
	_client.transport = _gh
	add_child_autofree(_client)


func after_each() -> void:
	GitHubAuth.forget()
	GitHubAuth.account_path = ""
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ACCOUNT.get_base_dir()))


func _sub(id := "dorrin_vale", files: Array = []) -> Dictionary:
	if files.is_empty():
		files = [{ "path": "content/community/npcs/%s.json" % id, "text": "{ \"id\": \"%s\", \"author\": \"sandy-dev\" }\n" % id },
			{ "path": "content/community/npcs/%s_notes.json" % id, "text": "{}\n" }]
	return CommunitySubmission.make("npc", id, "Dorrin Vale, Water seller", files, "body")


func test_a_first_send_forks_commits_once_and_opens_one_pull_request() -> void:
	var res: Dictionary = await CommunitySubmission.send(_client, _sub())
	assert_true(bool(res.ok), str(res.get("text", "")))
	assert_false(bool(res.updated))
	assert_true(_gh.fork_made, "made a copy on the player's account")
	assert_eq(_gh.pulls.size(), 1)
	var pr: Dictionary = _gh.pulls[0]
	assert_eq(str(pr.head), "sandy-dev:community/npc-dorrin_vale")
	assert_eq(str(pr.title), "Community NPC: Dorrin Vale, Water seller")
	assert_true(bool(pr.maintainer_can_modify))
	assert_eq(str(res.url), str(pr.html_url))
	assert_eq(_gh.posts("/git/commits"), 1, "one commit")
	var head := str(_gh.refs["sandy-dev/openspace-game|community/npc-dorrin_vale"])
	var c: Dictionary = _gh.commits[head]
	assert_eq(c.parents, ["base0"], "on the repo's latest main")
	assert_eq((_gh.trees[c.tree].entries as Array).size(), 2, "both files in that one commit")


func test_sending_again_adds_a_commit_to_the_open_pull_request() -> void:
	await CommunitySubmission.send(_client, _sub())
	var first := str(_gh.refs["sandy-dev/openspace-game|community/npc-dorrin_vale"])
	var res: Dictionary = await CommunitySubmission.send(_client, _sub())
	assert_true(bool(res.ok), str(res.get("text", "")))
	assert_true(bool(res.updated))
	assert_eq(_gh.pulls.size(), 1, "never a twin")
	var second := str(_gh.refs["sandy-dev/openspace-game|community/npc-dorrin_vale"])
	assert_ne(second, first)
	assert_eq(_gh.commits[second].parents, [first], "on top of the open branch")


func test_after_it_is_closed_sending_again_opens_a_new_one() -> void:
	await CommunitySubmission.send(_client, _sub())
	_gh.pulls[0].state = "closed"
	var res: Dictionary = await CommunitySubmission.send(_client, _sub())
	assert_true(bool(res.ok), str(res.get("text", "")))
	assert_false(bool(res.updated))
	assert_eq(_gh.pulls.size(), 2)
	var head := str(_gh.refs["sandy-dev/openspace-game|community/npc-dorrin_vale"])
	assert_eq(_gh.commits[head].parents, ["base0"], "starts again from main")


func test_a_fork_under_another_name_is_used() -> void:
	_gh.fork_name = "sandy-dev/my-space-game"
	var res: Dictionary = await CommunitySubmission.send(_client, _sub())
	assert_true(bool(res.ok), str(res.get("text", "")))
	assert_true(_gh.refs.has("sandy-dev/my-space-game|community/npc-dorrin_vale"))
	assert_eq(str(_gh.pulls[0].head), "sandy-dev:community/npc-dorrin_vale")


func test_the_repo_owner_sends_from_the_repo_itself() -> void:
	_gh.can_push = true
	var res: Dictionary = await CommunitySubmission.send(_client, _sub())
	assert_true(bool(res.ok), str(res.get("text", "")))
	assert_false(_gh.fork_made, "no fork of your own repo")
	assert_eq(str(_gh.pulls[0].head), "community/npc-dorrin_vale")


func test_a_file_outside_the_kinds_folders_is_refused_before_anything_is_sent() -> void:
	var bad := _sub("dorrin_vale", [{ "path": "src/main.gd", "text": "x" }])
	assert_false(CommunitySubmission.problems(bad).is_empty())
	var res: Dictionary = await CommunitySubmission.send(_client, bad)
	assert_false(bool(res.ok))
	assert_string_contains(str(res.text), "src/main.gd")
	assert_true(_gh.sent.is_empty(), "no request left the computer")
	var sneaky := _sub("dorrin_vale", [{ "path": "content/community/npcs/../../../project.godot", "text": "x" }])
	assert_false(CommunitySubmission.problems(sneaky).is_empty())


func test_an_expired_sign_in_says_connect_again_and_keeps_the_draft() -> void:
	_gh.expired = true
	var res: Dictionary = await CommunitySubmission.send(_client, _sub())
	assert_false(bool(res.ok))
	assert_true(bool(res.connect_again))
	assert_string_contains(str(res.text), "Connect again")


func test_someone_elses_file_with_the_same_name_is_refused() -> void:
	_gh.main_files["content/community/npcs/dorrin_vale.json"] = "{ \"author\": \"another-player\" }"
	var res: Dictionary = await CommunitySubmission.send(_client, _sub())
	assert_false(bool(res.ok))
	assert_string_contains(str(res.text), "made by someone else")
	assert_eq(_gh.pulls.size(), 0)
	_gh.main_files["content/community/npcs/dorrin_vale.json"] = "{ \"author\": \"Sandy-Dev\" }"
	res = await CommunitySubmission.send(_client, _sub())
	assert_true(bool(res.ok), "your own merged one can be sent again")


func test_not_connected_sends_nothing() -> void:
	GitHubAuth.forget()
	var res: Dictionary = await CommunitySubmission.send(_client, _sub())
	assert_false(bool(res.ok))
	assert_true(_gh.sent.is_empty())


func test_a_stall_keeper_becomes_a_submission() -> void:
	var npc: Dictionary = CommunityNpc.load_files().filter(func(f): return str(f.data.get("id", "")) == "marla_teague")[0].data
	var sub := CommunityNpc.submission(npc)
	assert_eq(CommunitySubmission.problems(sub), [])
	assert_eq(str(sub.branch), "community/npc-marla_teague")
	assert_eq(str(sub.title), "Community NPC: Marla Teague, Potter")
	assert_eq(str(sub.files[0].path), "content/community/npcs/marla_teague.json")
	assert_eq(str(sub.files[0].text), CommunityNpc.to_json(npc))


# ------------------------------------------------------------------ issue #1177: the sheet and the still

func _marla() -> Dictionary:
	return CommunityNpc.load_files().filter(func(f): return str(f.data.get("id", "")) == "marla_teague")[0].data


func test_the_sheet_holds_everything_a_reviewer_reads() -> void:
	var m := _marla()
	var body := CommunityNpc.pr_body(m, true)
	for want in ["Marla Teague", "Potter", "stall 7 in the market", "@wr-max52", "pottery", str(m.identity), str(m.secret),
			"Calls everyone 'love'.", "Hello, love! Mind the jars, they bite.", "Kiln's hot, kettle's on, all's well.",
			"Come back when you need a jar!", "docs/community/npcs/marla_teague.png", "{fork}/{commit}"]:
		assert_string_contains(body, want)
	assert_false(body.contains("{identity}"), "every slot is filled")
	assert_string_contains(CommunityNpc.pr_body(m, false), "No picture")


func test_a_submission_with_a_still_is_two_files_in_the_kinds_folders() -> void:
	var img := Image.create(960, 540, false, Image.FORMAT_RGB8)
	img.fill(Color(0.3, 0.2, 0.1))
	var png := StillShot.fit(img, int(StillShot.cfg().get("max_bytes", 400000)))
	var sub := CommunityNpc.submission(_marla(), png)
	assert_eq(sub.files.size(), 2)
	assert_eq(CommunitySubmission.problems(sub), [])
	assert_eq(str(sub.files[1].path), "docs/community/npcs/marla_teague.png")
	assert_lt(png.size(), int(StillShot.cfg().max_bytes))
	assert_eq(png.slice(1, 4).get_string_from_ascii(), "PNG")


func test_a_big_picture_is_scaled_down_to_fit() -> void:
	var img := Image.create(960, 540, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for y in range(0, 540, 2):
		for x in range(0, 960, 2):
			img.set_pixel(x, y, Color(rng.randf(), rng.randf(), rng.randf()))
	var png := StillShot.fit(img, 200000)
	assert_lte(png.size(), 200000)


func test_the_pull_request_links_the_still_by_its_commit() -> void:
	var img := Image.create(64, 36, false, Image.FORMAT_RGB8)
	var res: Dictionary = await CommunitySubmission.send(_client, CommunityNpc.submission(_marla(), img.save_png_to_buffer()))
	assert_true(bool(res.ok), str(res.get("text", "")))
	var body := str(_gh.pulls[0].body)
	var head := str(_gh.refs["sandy-dev/openspace-game|community/npc-marla_teague"])
	assert_string_contains(body, "raw.githubusercontent.com/sandy-dev/openspace-game/%s/docs/community/npcs/marla_teague.png" % head)
	assert_false(body.contains("{commit}"))
