extends GutTest
## Issue #1175: connecting a GitHub account in the game (GitHubAuth, GitHubClient).
## A fake transport answers for GitHub, so the device sign-in runs with no network:
## granted after a wait and a slow down, ran out, turned down. Only a granted
## sign-in leaves an account on disk, and the token is never written anywhere else.

const ACCOUNT := "user://test_github_auth/github.dat"


## Answers each request by the first rule whose url part matches, in order; a rule
## with a list of answers gives them one at a time and then repeats the last.
class FakeGitHub:
	var rules: Array = []          ## [[url part, [answer, ...]]]
	var sent: Array = []
	func on(part: String, answers: Array) -> FakeGitHub:
		rules.append([part, answers])
		return self
	func fetch(req: Dictionary) -> Dictionary:
		sent.append(req)
		for r in rules:
			if str(req.url).contains(str(r[0])):
				var a: Array = r[1]
				var ans: Dictionary = a[0] if a.size() == 1 else a.pop_front()
				return { "ok": true, "code": int(ans.get("code", 200)), "body": JSON.stringify(ans.get("json", {})) }
		return { "ok": false, "code": 0, "body": "" }


func _code(interval := 0) -> Dictionary:
	return { "json": { "device_code": "dev-1", "user_code": "WXYZ-1234", "verification_uri": "https://github.com/login/device",
		"expires_in": 900, "interval": interval } }


var _saved_cfg: Dictionary


func before_each() -> void:
	GitHubAuth.account_path = ACCOUNT
	GitHubAuth.forget()
	_saved_cfg = GitHubAuth.cfg().duplicate()
	GitHubAuth._cfg["client_id"] = "test-client"


func after_each() -> void:
	GitHubAuth.forget()
	GitHubAuth._cfg = _saved_cfg
	GitHubAuth.account_path = ""
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ACCOUNT.get_base_dir()))


func _client(fake: FakeGitHub) -> GitHubClient:
	var c := GitHubClient.new()
	c.transport = fake
	add_child_autofree(c)
	return c


# ------------------------------------------------------------------ the requests

func test_the_code_request_asks_for_public_repo_with_the_app_id() -> void:
	var r := GitHubAuth.code_request()
	assert_eq(str(r.method), "POST")
	assert_string_contains(str(r.url), "github.com/login/device/code")
	assert_string_contains(str(r.body), "client_id=test-client")
	assert_string_contains(str(r.body), "scope=public_repo")
	assert_true((r.headers as Array).has("Accept: application/json"))


func test_api_requests_carry_the_token_and_json() -> void:
	var r := GitHubAuth.api_request("tok", "POST", "/repos/a/b/forks", { "default_branch_only": true })
	assert_eq(str(r.url), "https://api.github.com/repos/a/b/forks")
	assert_true((r.headers as Array).has("Authorization: Bearer tok"))
	assert_eq(JSON.parse_string(str(r.body)), { "default_branch_only": true })


func test_poll_answers_read_as_states() -> void:
	var ok := func(j: Dictionary) -> Dictionary: return { "ok": true, "code": 200, "json": j }
	assert_eq(str(GitHubAuth.read_poll(ok.call({ "error": "authorization_pending" })).state), "waiting")
	assert_eq(int(GitHubAuth.read_poll(ok.call({ "error": "slow_down", "interval": 10 })).interval), 10)
	assert_eq(str(GitHubAuth.read_poll(ok.call({ "error": "expired_token" })).state), "expired")
	assert_eq(str(GitHubAuth.read_poll(ok.call({ "error": "access_denied" })).state), "denied")
	assert_eq(str(GitHubAuth.read_poll(ok.call({ "access_token": "t", "scope": "public_repo" })).state), "granted")
	assert_eq(str(GitHubAuth.read_poll({ "ok": false }).state), "error")


func test_errors_are_plain_words() -> void:
	assert_string_contains(GitHubAuth.error_text({ "ok": false }), "internet")
	assert_string_contains(GitHubAuth.error_text({ "ok": true, "code": 401 }), "Connect again")
	assert_string_contains(GitHubAuth.error_text({ "ok": true, "code": 403, "json": { "message": "API rate limit exceeded" } }), "limit")


# ------------------------------------------------------------------ the sign-in

func test_waiting_then_slow_down_then_granted_connects() -> void:
	var fake := FakeGitHub.new() \
		.on("/login/device/code", [_code()]) \
		.on("/login/oauth/access_token", [{ "json": { "error": "authorization_pending" } },
			{ "json": { "error": "slow_down", "interval": 0 } }, { "json": { "access_token": "secret-token-123", "scope": "public_repo" } }]) \
		.on("/user", [{ "json": { "login": "sandy-dev" } }])
	var c := _client(fake)
	GitHubAuth._cfg["slow_down_s"] = 0
	watch_signals(c)
	var ok: bool = await c.sign_in()
	assert_true(ok)
	assert_signal_emitted_with_parameters(c, "code_ready", ["WXYZ-1234", "https://github.com/login/device", 900])
	assert_signal_emitted_with_parameters(c, "connected", ["sandy-dev"])
	assert_true(GitHubAuth.connected())
	assert_eq(GitHubAuth.login(), "sandy-dev")
	assert_eq(GitHubAuth.token(), "secret-token-123")
	var user_req: Dictionary = fake.sent[-1]
	assert_true((user_req.headers as Array).has("Authorization: Bearer secret-token-123"), "who the token belongs to")


func test_a_code_that_runs_out_connects_nothing() -> void:
	var fake := FakeGitHub.new().on("/login/device/code", [_code()]) \
		.on("/login/oauth/access_token", [{ "json": { "error": "authorization_pending" } }, { "json": { "error": "expired_token" } }])
	var c := _client(fake)
	watch_signals(c)
	assert_false(await c.sign_in())
	assert_signal_emitted(c, "failed")
	assert_string_contains(str(get_signal_parameters(c, "failed")[0]), "ran out")
	assert_false(GitHubAuth.connected())
	assert_false(FileAccess.file_exists(ACCOUNT))


func test_turned_down_connects_nothing() -> void:
	var fake := FakeGitHub.new().on("/login/device/code", [_code()]) \
		.on("/login/oauth/access_token", [{ "json": { "error": "access_denied" } }])
	var c := _client(fake)
	watch_signals(c)
	assert_false(await c.sign_in())
	assert_string_contains(str(get_signal_parameters(c, "failed")[0]), "turned down")
	assert_false(FileAccess.file_exists(ACCOUNT))


func test_no_internet_says_so() -> void:
	var c := _client(FakeGitHub.new())
	watch_signals(c)
	assert_false(await c.sign_in())
	assert_string_contains(str(get_signal_parameters(c, "failed")[0]), "internet")


func test_not_set_up_in_this_build() -> void:
	GitHubAuth._cfg["client_id"] = ""
	var fake := FakeGitHub.new()
	var c := _client(fake)
	watch_signals(c)
	assert_false(await c.sign_in())
	assert_true(fake.sent.is_empty(), "nothing is sent without an app id")
	assert_string_contains(str(get_signal_parameters(c, "failed")[0]), "not set up")


# ------------------------------------------------------------------ the account

func test_the_account_is_kept_and_forgotten() -> void:
	assert_true(GitHubAuth.save_account("tok-abc", "sandy-dev", "public_repo"))
	assert_eq(GitHubAuth.login(), "sandy-dev")
	assert_false(FileAccess.get_file_as_bytes(ACCOUNT).hex_encode().contains("tok-abc".to_utf8_buffer().hex_encode()), "the file is not plain text")
	GitHubAuth.forget()
	assert_false(GitHubAuth.connected())
	assert_eq(GitHubAuth.token(), "")


func test_the_token_is_not_in_drafts_or_the_shipped_files() -> void:
	GitHubAuth.save_account("tok-never-elsewhere", "sandy-dev")
	var npc := CommunityNpc.blank("port_town", "vendor_5", GitHubAuth.login())
	assert_false(CommunityNpc.to_json(npc).contains("tok-never-elsewhere"))
	assert_eq(str(npc.author), "sandy-dev")
	assert_false(GitHubAuth.path().begins_with("res://"))
	assert_ne(GitHubAuth.path().get_base_dir(), CommunityNpc.drafts_dir())


func test_the_shipped_build_has_no_secret() -> void:
	var gh: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GitHubAuth.CONFIG_PATH)).github
	assert_false(gh.has("client_secret"), "device sign-in needs no secret, and none ships")
	assert_eq(str(gh.scope), "public_repo")
