class_name CommunitySubmission
extends RefCounted
## Issue #1176: send what a player made as a pull request, from their account,
## with one press. It does not know what an NPC is: a submission is a set of files
## of one kind, so a planet or a town (#1185) goes through the same door.
##
##   { kind, id, title, body, commit, files: [{ path, text } or { path, bytes }] }
##
## `make` fills title, commit and branch from content/core/flow/community.json
## "kinds"; `problems` refuses a file outside its kind's folders before anything
## leaves the computer (and, for a kind with 'one_file_in', a second planet);
## `send` does the rest on GitHubClient:
##
##   1. your copy of the game   POST forks (GitHub hands back the fork you have,
##                              whatever you named it). A player who can push to
##                              the repo (its owner) works in it directly.
##   2. is it already open      your pull request for this branch, if open: then
##                              the new commit goes on top of it (no twin)
##   3. the files               blobs, one tree, one commit (many files, one commit)
##                              on the repo's latest main, or on your open branch
##   4. the branch              created, moved forward, or reset after an old pull
##                              request was merged or closed
##   5. the pull request        opened (edits from maintainers allowed), or its
##                              title and body brought up to date
##
## Every step can run again: a second press after a failure carries on.

const CONFIG_PATH := "res://content/core/flow/community.json"


static func config() -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH)) if FileAccess.file_exists(CONFIG_PATH) else null
	return d if d is Dictionary else {}


static func kind_cfg(kind: String) -> Dictionary:
	var k = config().get("kinds", {}).get(kind, {})
	return k if k is Dictionary else {}


## A submission of `kind` for `id` (its title, commit and branch from the kind),
## with `files` and `body`. `label`: what the title and commit call it.
static func make(kind: String, id: String, label: String, files: Array, body: String = "") -> Dictionary:
	var k := kind_cfg(kind)
	return { "kind": kind, "id": id, "files": files, "body": body,
		"title": str(k.get("title", "Community %s: %s")).replace("{label}", label).replace("{id}", id),
		"commit": str(k.get("commit", k.get("title", "Community: {label}"))).replace("{label}", label).replace("{id}", id),
		"branch": str(k.get("branch", "community/{kind}-{id}")).replace("{kind}", kind).replace("{id}", id) }


## What is wrong with a submission before it is sent ([] is good to send).
static func problems(sub: Dictionary) -> Array:
	var out: Array = []
	var k := kind_cfg(str(sub.get("kind", "")))
	if k.is_empty():
		return ["This kind of thing can not be sent yet (%s)." % str(sub.get("kind", ""))]
	var files: Array = sub.get("files", [])
	if files.is_empty():
		out.append("There is nothing to send.")
	var folders: Array = k.get("folders", [])
	for f in files:
		var p := str(f.get("path", ""))
		var ok := false
		for folder in folders:
			if p.begins_with(str(folder).trim_suffix("/") + "/") and not p.contains("..") and not p.contains("//"):
				ok = true
		if not ok:
			out.append("%s is not somewhere this kind may write (%s)." % [p, ", ".join(PackedStringArray(folders.map(func(x): return str(x))))])
	# Issue #1193: one planet per pull request. A kind's 'one_file_in' folder holds
	# at most one file of a submission.
	var one := str(k.get("one_file_in", "")).trim_suffix("/")
	if one != "":
		var in_it := files.filter(func(f): return str(f.get("path", "")).begins_with(one + "/"))
		if in_it.size() > 1:
			out.append("One at a time: a pull request holds one file in %s, and this one has %d (%s)." % [one, in_it.size(),
				", ".join(PackedStringArray(in_it.map(func(f): return str(f.get("path", "")).get_file())))])
	return out


static func repo() -> String:
	return str(config().get("repo", ""))


static func base_branch() -> String:
	return str(config().get("branch", "main"))


static func _b64(f: Dictionary) -> String:
	if f.has("bytes"):
		return Marshalls.raw_to_base64(f.bytes)
	return Marshalls.utf8_to_base64(str(f.get("text", "")))


## Send it. `step` is called with a short line for each step ("Adding your
## file..."). Returns { ok, url, number, updated, text, connect_again }.
static func send(client: GitHubClient, sub: Dictionary, step: Callable = Callable()) -> Dictionary:
	var bad := problems(sub)
	if not bad.is_empty():
		return _no("\n".join(PackedStringArray(bad)))
	if not GitHubAuth.connected():
		return _no("Connect GitHub first.", true)
	var say := func(t: String) -> void:
		if step.is_valid():
			step.call(t)
	var up := repo()
	var base := base_branch()
	var branch := str(sub.get("branch", ""))
	var login := GitHubAuth.login()

	# 1. Your copy of the game.
	say.call("Getting your copy of the game ready...")
	var r := await client.api("GET", "/repos/%s" % up)
	if int(r.get("code", 0)) != 200:
		return _from(r)
	var push := bool((r.json as Dictionary).get("permissions", {}).get("push", false)) if r.json is Dictionary else false
	var fork := up
	if not push:
		r = await client.api("POST", "/repos/%s/forks" % up, { "default_branch_only": true })
		if not [200, 202].has(int(r.get("code", 0))) or not (r.json is Dictionary):
			return _from(r)
		fork = str(r.json.get("full_name", ""))
		if not await _wait_ready(client, fork):
			return _no("GitHub is still making your copy of the game. Wait a minute and press Send again.")
	var owner := fork.get_slice("/", 0)

	# 2. Is it already open?
	r = await client.api("GET", "/repos/%s/pulls?state=open&head=%s:%s" % [up, owner.uri_encode(), branch.uri_encode()])
	if int(r.get("code", 0)) != 200:
		return _from(r)
	var open_pr: Dictionary = (r.json as Array)[0] if r.json is Array and not (r.json as Array).is_empty() else {}

	# 3. The files, as one commit.
	say.call("Adding your files...")
	r = await client.api("GET", "/repos/%s/git/ref/heads/%s" % [up, base])
	if int(r.get("code", 0)) != 200:
		return _from(r)
	var parent := str(r.json.object.sha)
	var have_branch := false
	r = await client.api("GET", "/repos/%s/git/ref/heads/%s" % [fork, branch])
	if int(r.get("code", 0)) == 200:
		have_branch = true
		if not open_pr.is_empty():
			parent = str(r.json.object.sha)
	if open_pr.is_empty():
		var taken := await _taken(client, sub, login)
		if taken != "":
			return _no(taken)
	r = await client.api("GET", "/repos/%s/git/commits/%s" % [fork if not open_pr.is_empty() and have_branch else up, parent])
	if int(r.get("code", 0)) != 200:
		return _from(r)
	var base_tree := str(r.json.tree.sha)
	var tree: Array = []
	for f in sub.files:
		r = await client.api("POST", "/repos/%s/git/blobs" % fork, { "content": _b64(f), "encoding": "base64" })
		if int(r.get("code", 0)) != 201:
			return _from(r)
		tree.append({ "path": str(f.path), "mode": "100644", "type": "blob", "sha": str(r.json.sha) })
	r = await client.api("POST", "/repos/%s/git/trees" % fork, { "base_tree": base_tree, "tree": tree })
	if int(r.get("code", 0)) != 201:
		return _from(r)
	var message := str(sub.get("commit", sub.get("title", "")))
	r = await client.api("POST", "/repos/%s/git/commits" % fork, { "message": message, "tree": str(r.json.sha), "parents": [parent] })
	if int(r.get("code", 0)) != 201:
		return _from(r)
	var commit := str(r.json.sha)

	# 4. The branch.
	if have_branch:
		r = await client.api("PATCH", "/repos/%s/git/refs/heads/%s" % [fork, branch], { "sha": commit, "force": open_pr.is_empty() })
		if int(r.get("code", 0)) != 200:
			return _from(r)
	else:
		r = await client.api("POST", "/repos/%s/git/refs" % fork, { "ref": "refs/heads/" + branch, "sha": commit })
		if int(r.get("code", 0)) != 201:
			return _from(r)

	# 5. The pull request.
	say.call("Opening the pull request...")
	# The body may link files of this commit (issue #1177's still): {fork} and {commit}.
	var body := str(sub.get("body", "")).replace("{fork}", fork).replace("{commit}", commit)
	if not open_pr.is_empty():
		var n := int(open_pr.get("number", 0))
		r = await client.api("PATCH", "/repos/%s/pulls/%d" % [up, n], { "title": str(sub.get("title", "")), "body": body })
		if int(r.get("code", 0)) != 200:
			return _from(r)
		return { "ok": true, "url": str(r.json.get("html_url", open_pr.get("html_url", ""))), "number": n, "updated": true, "text": "" }
	var head := branch if fork == up else "%s:%s" % [owner, branch]
	r = await client.api("POST", "/repos/%s/pulls" % up, { "title": str(sub.get("title", "")), "head": head, "base": base,
		"body": body, "maintainer_can_modify": fork != up })
	if int(r.get("code", 0)) != 201:
		return _from(r)
	return { "ok": true, "url": str(r.json.get("html_url", "")), "number": int(r.json.get("number", 0)), "updated": false, "text": "", "login": login }


## A file of this submission that is already in the game and is someone else's
## (another author's file at the same path): what to say, or "" when it is free.
static func _taken(client: GitHubClient, sub: Dictionary, login: String) -> String:
	for f in sub.files:
		var p := str(f.path)
		if not p.ends_with(".json"):
			continue
		var r := await client.api("GET", "/repos/%s/contents/%s?ref=%s" % [repo(), p.uri_encode().replace("%2F", "/"), base_branch()])
		if int(r.get("code", 0)) != 200 or not (r.json is Dictionary):
			continue
		var there = JSON.parse_string(Marshalls.base64_to_utf8(str(r.json.get("content", "")).replace("\n", "")))
		var author := str(there.get("author", "")) if there is Dictionary else ""
		if author.to_lower() != login.to_lower():
			return "%s is already in the game, made by someone else. Change the name and send again." % p.get_file()
	return ""


## A new fork takes a moment on GitHub: wait until its branches answer.
static func _wait_ready(client: GitHubClient, fork: String) -> bool:
	var tries := int(config().get("github", {}).get("fork_wait_tries", 20))
	var gap := float(config().get("github", {}).get("fork_wait_s", 3))
	for i in tries:
		var r := await client.api("GET", "/repos/%s/git/ref/heads/%s" % [fork, base_branch()])
		if int(r.get("code", 0)) == 200:
			return true
		if gap > 0.0 and client.is_inside_tree():
			await client.get_tree().create_timer(gap, true, false, true).timeout
	return false


static func _no(text: String, connect_again := false) -> Dictionary:
	return { "ok": false, "text": text, "connect_again": connect_again }


static func _from(r: Dictionary) -> Dictionary:
	return _no(GitHubAuth.error_text(r), int(r.get("code", 0)) == 401)
