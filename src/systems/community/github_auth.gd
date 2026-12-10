class_name GitHubAuth
extends RefCounted
## Issue #1175: the player's GitHub account, and every request the game makes to
## GitHub, as plain data. Pure: nothing here talks to the network. GitHubClient
## sends what these build and hands the answers back to be read, so the whole
## sign-in (and, in #1176, the send) is tested with canned answers.
##
## Sign-in is GitHub's device flow, for apps with no server and no secret:
##   1. code_request     the game asks GitHub for a code (read_code)
##   2. the player opens github.com/login/device and types the short code
##   3. poll_request     the game asks every few seconds whether it was approved
##                       (read_poll: waiting, slow down, granted, ran out, denied)
##   4. user_request     who the token belongs to (read_user): their handle
##
## The account (token and handle) is kept on this computer only, in its own file
## (account_path), outside every save, draft and export, and never logged.
##
## Settings: content/core/flow/community.json "github". Its client_id is the
## repo owner's GitHub OAuth App (device flow on). Empty: sign-in is not set up in
## this build and the game says so; the browser route still works.

const CONFIG_PATH := "res://content/core/flow/community.json"
const SALT := "openspace-community-account"

## Where the account is kept. Tests point it somewhere else.
static var account_path := ""

static var _cfg: Dictionary = {}


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH)) if FileAccess.file_exists(CONFIG_PATH) else null
		_cfg = (d.get("github", {}) as Dictionary) if d is Dictionary and d.get("github") is Dictionary else {}
	return _cfg


## Sign-in can work in this build: the repo owner's app id is set.
static func configured() -> bool:
	return str(cfg().get("client_id", "")).strip_edges() != ""


static func _ua() -> String:
	return str(cfg().get("user_agent", "OpenSpace-game"))


static func _form(fields: Dictionary) -> String:
	var parts: PackedStringArray = []
	for k in fields:
		parts.append("%s=%s" % [str(k).uri_encode(), str(fields[k]).uri_encode()])
	return "&".join(parts)


# ------------------------------------------------------------------ sign-in

## Step 1: ask GitHub for a code.
static func code_request() -> Dictionary:
	return { "method": "POST", "url": str(cfg().get("device_code_url", "https://github.com/login/device/code")),
		"headers": ["Accept: application/json", "Content-Type: application/x-www-form-urlencoded", "User-Agent: " + _ua()],
		"body": _form({ "client_id": str(cfg().get("client_id", "")), "scope": str(cfg().get("scope", "public_repo")) }) }


## GitHub's answer to step 1: { ok, device_code, user_code, verify_url, expires_in,
## interval, text } (text: what went wrong, in plain words).
static func read_code(resp: Dictionary) -> Dictionary:
	var j = resp.get("json")
	if not bool(resp.get("ok", false)) or not (j is Dictionary) or not (j as Dictionary).has("user_code"):
		return { "ok": false, "text": error_text(resp) }
	return { "ok": true, "device_code": str(j.device_code), "user_code": str(j.user_code),
		"verify_url": str(j.get("verification_uri", cfg().get("verify_url", "https://github.com/login/device"))),
		"expires_in": int(j.get("expires_in", 900)), "interval": int(j.get("interval", 5)) }


## Step 3: was it approved yet?
static func poll_request(device_code: String) -> Dictionary:
	return { "method": "POST", "url": str(cfg().get("token_url", "https://github.com/login/oauth/access_token")),
		"headers": ["Accept: application/json", "Content-Type: application/x-www-form-urlencoded", "User-Agent: " + _ua()],
		"body": _form({ "client_id": str(cfg().get("client_id", "")), "device_code": device_code,
			"grant_type": "urn:ietf:params:oauth:grant-type:device_code" }) }


## GitHub's answer to step 3: { state, token, scope, interval, text }. state is
## "granted", "waiting", "slow_down" (interval: the new wait), "expired",
## "denied" or "error".
static func read_poll(resp: Dictionary) -> Dictionary:
	var j = resp.get("json")
	if not bool(resp.get("ok", false)) or not (j is Dictionary):
		return { "state": "error", "text": error_text(resp) }
	if str(j.get("access_token", "")) != "":
		return { "state": "granted", "token": str(j.access_token), "scope": str(j.get("scope", "")) }
	match str(j.get("error", "")):
		"authorization_pending":
			return { "state": "waiting" }
		"slow_down":
			return { "state": "slow_down", "interval": int(j.get("interval", 0)) }
		"expired_token":
			return { "state": "expired", "text": "The code ran out before it was approved. Try again for a new one." }
		"access_denied":
			return { "state": "denied", "text": "The sign-in was turned down on GitHub. Nothing was connected." }
		"device_flow_disabled", "incorrect_client_credentials", "unsupported_grant_type":
			return { "state": "error", "text": "GitHub sign-in is not set up right in this build (%s)." % str(j.error) }
	return { "state": "error", "text": "GitHub said: %s" % str(j.get("error_description", j.get("error", "something went wrong"))) }


## Step 4: who the token belongs to.
static func user_request(token: String) -> Dictionary:
	return api_request(token, "GET", "/user")


## { ok, login, text }.
static func read_user(resp: Dictionary) -> Dictionary:
	var j = resp.get("json")
	if int(resp.get("code", 0)) != 200 or not (j is Dictionary) or str(j.get("login", "")) == "":
		return { "ok": false, "text": error_text(resp) }
	return { "ok": true, "login": str(j.login) }


# ------------------------------------------------------------------ the API

## A call to GitHub's REST API as the player. `path` starts with "/"; `body` is
## sent as JSON when it is not null.
static func api_request(token: String, method: String, path: String, body = null) -> Dictionary:
	var h := ["Accept: application/vnd.github+json", "X-GitHub-Api-Version: 2022-11-28", "User-Agent: " + _ua()]
	if token != "":
		h.append("Authorization: Bearer " + token)
	var req := { "method": method, "url": str(cfg().get("api", "https://api.github.com")) + path, "headers": h, "body": "" }
	if body != null:
		h.append("Content-Type: application/json")
		req["body"] = JSON.stringify(body)
	return req


## What went wrong with an answer, in plain words.
static func error_text(resp: Dictionary) -> String:
	if not bool(resp.get("ok", false)):
		return "Could not reach GitHub. Check your internet and try again."
	var code := int(resp.get("code", 0))
	var j = resp.get("json")
	var said := str(j.get("message", "")) if j is Dictionary else ""
	if code == 401:
		return "Your GitHub sign-in has expired or was revoked. Connect again."
	if code == 403 and said.to_lower().contains("rate limit"):
		return "GitHub's limit for now is reached. Try again in a while."
	if code == 403:
		return "GitHub would not let the game do that%s." % ((": " + said) if said != "" else "")
	if code == 404:
		return "GitHub could not find that%s." % ((": " + said) if said != "" else "")
	if code >= 500:
		return "GitHub is having trouble right now. Try again in a while."
	if said != "":
		return "GitHub said: " + said
	return "GitHub answered with an error (%d)." % code


# ------------------------------------------------------------------ the account

static func path() -> String:
	if account_path != "":
		return account_path
	return str(cfg().get("account", "user://community/github.dat"))


static func _key() -> String:
	var id := OS.get_unique_id()
	return SALT + ":" + (id if id != "" else "local")


## The saved account: { token, login, scope, at }, or {} when not connected.
static func account() -> Dictionary:
	if not FileAccess.file_exists(path()):
		return {}
	var f := FileAccess.open_encrypted_with_pass(path(), FileAccess.READ, _key())
	if f == null:
		return {}
	var d = JSON.parse_string(f.get_as_text())
	f.close()
	return d if d is Dictionary and str(d.get("token", "")) != "" else {}


static func save_account(token: String, login: String, scope: String = "") -> bool:
	DirAccess.make_dir_recursive_absolute(path().get_base_dir())
	var f := FileAccess.open_encrypted_with_pass(path(), FileAccess.WRITE, _key())
	if f == null:
		return false
	f.store_string(JSON.stringify({ "token": token, "login": login, "scope": scope, "at": int(Time.get_unix_time_from_system()) }))
	f.close()
	return true


## Disconnect: the token is forgotten on this computer.
static func forget() -> void:
	if FileAccess.file_exists(path()):
		DirAccess.remove_absolute(path())


static func connected() -> bool:
	return not account().is_empty()


## The connected handle, "" when not connected.
static func login() -> String:
	return str(account().get("login", ""))


static func token() -> String:
	return str(account().get("token", ""))
