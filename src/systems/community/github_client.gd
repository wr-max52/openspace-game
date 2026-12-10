class_name GitHubClient
extends Node
## Issue #1175: the one place the game talks to GitHub. GitHubAuth builds every
## request and reads every answer; this node only sends them and waits.
##
##   sign_in   GitHub's device sign-in: code_ready gives the short code and the
##             page to type it on; connected(login) once it is approved, or
##             failed(text) in plain words. The account is saved by GitHubAuth.
##   api       one call to GitHub's API as the connected player (#1176's send).
##
## `transport` stands in for the network in tests: any object with
## fetch(req: Dictionary) -> { ok, code, body, json }. null sends for real with an
## HTTPRequest. Runs while the game is paused (the builder pauses it).

signal code_ready(user_code: String, verify_url: String, expires_in: int)
signal connected(login: String)
signal failed(text: String)

var transport: Object = null
var busy := false
var _stop := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## Sign in with the device flow. Await it, or listen to the signals.
func sign_in() -> bool:
	if busy:
		return false
	if not GitHubAuth.configured():
		failed.emit("GitHub sign-in is not set up in this build yet.")
		return false
	busy = true
	_stop = false
	var code := GitHubAuth.read_code(await send(GitHubAuth.code_request()))
	if not bool(code.ok):
		return _fail(str(code.text))
	code_ready.emit(str(code.user_code), str(code.verify_url), int(code.expires_in))
	var wait := float(code.interval)
	var until := Time.get_ticks_msec() + int(code.expires_in) * 1000
	var max_tries := int(GitHubAuth.cfg().get("max_polls", 400))
	for i in max_tries:
		await _sleep(wait)
		if _stop:
			busy = false
			return false
		if Time.get_ticks_msec() > until:
			return _fail("The code ran out before it was approved. Try again for a new one.")
		var p := GitHubAuth.read_poll(await send(GitHubAuth.poll_request(str(code.device_code))))
		if _stop:
			busy = false
			return false
		match str(p.state):
			"waiting":
				continue
			"slow_down":
				wait = maxf(float(p.get("interval", 0)), wait + float(GitHubAuth.cfg().get("slow_down_s", 5)))
				continue
			"granted":
				var who := GitHubAuth.read_user(await send(GitHubAuth.user_request(str(p.token))))
				if not bool(who.ok):
					return _fail(str(who.text))
				if not GitHubAuth.save_account(str(p.token), str(who.login), str(p.get("scope", ""))):
					return _fail("Could not keep the sign-in on this computer.")
				busy = false
				connected.emit(str(who.login))
				return true
			_:
				return _fail(str(p.get("text", "Sign-in failed.")))
	return _fail("The code ran out before it was approved. Try again for a new one.")


## Stop waiting for an approval.
func cancel() -> void:
	_stop = true


func _fail(text: String) -> bool:
	busy = false
	failed.emit(text)
	return false


## One API call as the connected player: { ok, code, body, json }.
func api(method: String, path: String, body = null) -> Dictionary:
	return await send(GitHubAuth.api_request(GitHubAuth.token(), method, path, body))


## Send a request built by GitHubAuth and wait for the answer.
func send(req: Dictionary) -> Dictionary:
	var r: Dictionary
	if transport != null:
		r = await transport.fetch(req)
	else:
		r = await _http(req)
	if not r.has("json"):
		r["json"] = JSON.parse_string(str(r.get("body", ""))) if str(r.get("body", "")) != "" else null
	return r


const METHODS := { "GET": HTTPClient.METHOD_GET, "POST": HTTPClient.METHOD_POST, "PUT": HTTPClient.METHOD_PUT,
	"PATCH": HTTPClient.METHOD_PATCH, "DELETE": HTTPClient.METHOD_DELETE }


func _http(req: Dictionary) -> Dictionary:
	if not is_inside_tree():
		return { "ok": false, "code": 0, "body": "" }
	var h := HTTPRequest.new()
	h.timeout = float(GitHubAuth.cfg().get("timeout_s", 30))
	h.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(h)
	var err := h.request(str(req.url), PackedStringArray(req.get("headers", [])), int(METHODS.get(str(req.get("method", "GET")), HTTPClient.METHOD_GET)), str(req.get("body", "")))
	if err != OK:
		h.queue_free()
		return { "ok": false, "code": 0, "body": "" }
	var done: Array = await h.request_completed
	h.queue_free()
	var bytes: PackedByteArray = done[3]
	return { "ok": int(done[0]) == HTTPRequest.RESULT_SUCCESS, "code": int(done[1]), "headers": done[2], "body": bytes.get_string_from_utf8() }


func _sleep(s: float) -> void:
	if s <= 0.0 or not is_inside_tree():
		return
	await get_tree().create_timer(s, true, false, true).timeout
