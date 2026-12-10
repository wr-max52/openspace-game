extends CantinaKind
## Issue #1245: request a song (the Long Pour). Tip the band (the price) and pick
## from a short list of requests; the club's mix switches to a song with that
## mood, the way the owner's club_vibe action does (Sound.club_vibe). A request
## that names a "playlist" (one of sound.json's club playlists) puts that mix on
## this cantina's own ClubMusic first; it stays on until a request names another.
## A request is one go: start() changes the song and the kind is done, so the
## director's cooldown ("cooldown_s") starts at once.
##
## Data (the cantina block's "interaction"; the rest is CantinaKind's):
##   "lines": { "offer", "yes" (%s: the request's label), "no", "poor", "later", "busy" }
##   "requests": [{ "id", "label", "mood", "playlist"? }]
##   "title": the offer's title, "name": who says the lines when the regular has no name

static func check(interaction: Dictionary, _cantina: Dictionary) -> String:
	var why := CantinaKind.check_common(interaction)
	if why != "":
		return why
	if int(interaction.get("price", 0)) <= 0:
		return "song: a tip needs a price"
	if float(interaction.get("cooldown_s", -1.0)) < 0.0:
		return "song: no cooldown_s"
	var reqs = interaction.get("requests", [])
	if not reqs is Array or (reqs as Array).is_empty():
		return "song: no requests"
	var club: Dictionary = Sound.lib().cfg.get("club", {})
	var moods: Array = club.get("moods", [])
	var lists: Dictionary = club.get("playlists", {})
	var ids := {}
	for r in reqs:
		if not r is Dictionary:
			return "song: a request is not an object"
		var id := str(r.get("id", ""))
		if id == "" or id == "no" or id.contains(":") or ids.has(id):
			return "song: request id '%s' is empty, 'no', has a ':' or is repeated" % id
		ids[id] = true
		if str(r.get("label", "")) == "":
			return "song: request %s has no label" % id
		if not moods.has(str(r.get("mood", ""))):
			return "song: request %s's mood '%s' is not one of sound.json's club moods" % [id, r.get("mood", "")]
		var pl := str(r.get("playlist", ""))
		if pl != "" and not lists.has(pl):
			return "song: request %s's playlist '%s' is not one of sound.json's" % [id, pl]
	for k: String in ["yes", "poor"]:
		if str((interaction.get("lines", {}) as Dictionary).get(k, "")) == "":
			return "song: no lines.%s" % k
	return ""


## The requests, each with the tip on it, and a No.
func offer() -> Dictionary:
	var p := price()
	var choices: Array = []
	for r in data.get("requests", []):
		choices.append({ "id": str(r.id), "label": "%s (%d cr)" % [str(r.label), p] })
	choices.append({ "id": "no", "label": "No" })
	return { "title": str(data.get("title", cantina.get("label", ""))), "line": director.line("offer"),
		"price": p, "choices": choices }


## The player picked request `choice`: the tip is taken and the mix changes.
## False (nothing taken) for No, when they can not pay, or with no club in
## earshot to play it.
func start(choice: String) -> bool:
	var req := request(choice)
	if req.is_empty():
		director.say(_who(), director.line("no"))
		return false
	var club := club_music()
	if club == null:
		return false
	if not director.pay(price()):
		director.say(_who(), director.line("poor"))
		return false
	var pl := str(req.get("playlist", ""))
	if pl != "" and club.playlist != pl:
		club.playlist = pl
		club.measure()                    # Sound hears the new playlist before the song is picked
	Sound.club_vibe(str(req.mood))
	var yes: String = director.line("yes")
	director.say(_who(), yes % str(req.label) if yes.contains("%s") else yes)
	return true


func price() -> int:
	return int(data.get("price", 0))


## The request with this id ({} none).
func request(id: String) -> Dictionary:
	for r in data.get("requests", []):
		if r is Dictionary and str(r.get("id", "")) == id:
			return r
	return {}


## This cantina's ClubMusic: the club nearest the regular (else the player)
## within earshot, as ClubMusic.band_died finds a band's. Null with none.
func club_music() -> ClubMusic:
	var at := Vector3.INF
	var reg: Node3D = director.regular()
	if reg != null and reg.is_inside_tree():
		at = reg.global_position
	else:
		var p: Node3D = director.player()
		if p != null and p.is_inside_tree():
			at = p.global_position
	if at == Vector3.INF:
		return null
	var best: ClubMusic = null
	var best_d := INF
	for c: ClubMusic in ClubMusic._all:
		if not is_instance_valid(c):
			continue
		var d := c.metres_from(at)
		if d <= c.hear and d < best_d:
			best = c
			best_d = d
	return best


func _who() -> String:
	return director.regular_name()
