class_name Escort
extends RefCounted
## Issue #1170: the escort job's rules (bar board kind "escort": j_red_escort, the
## red port's fixer, rung 1). Pure and static, like Heist: the job on is the one
## in WorldState.jobs_taken ("active"); where the courtier goes is the job's next
## destination in turn (escorts taken so far, a saved counter), so nothing new is
## saved. EscortRun (src/systems/world/escort_run.gd) runs the courtier, the ride
## and the speeder gang in the town scene and calls finish() or lose().
## Numbers and lines: content/core/flow/escort.json.

const CFG_PATH := "res://content/core/flow/escort.json"
const KIND := "escort"

static var _cfg: Dictionary = {}


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		var f := FileAccess.open(CFG_PATH, FileAccess.READ)
		if f != null:
			var d = JSON.parse_string(f.get_as_text())
			_cfg = d if d is Dictionary else {}
	return _cfg


static func line(key: String) -> String:
	return str(cfg().get("lines", {}).get(key, ""))


static func gang_cfg() -> Dictionary:
	return cfg().get("gang", {})


## The planet escorts run on.
static func planet() -> String:
	return str(cfg().get("planet", "port_red"))


static func is_job(j: Dictionary) -> bool:
	return str(j.get("kind", "")) == KIND


## The board entry of escort job `id` (its raw data), or {}.
static func board_job(id: String) -> Dictionary:
	for b in WorldState.board():
		if str(b.get("id", "")) == id and is_job(b):
			return b
	return {}


## The escort job on now (its board id), or "".
static func active_id() -> String:
	for id in WorldState.jobs_taken:
		if str(WorldState.jobs_taken[id]) == "active" and not board_job(str(id)).is_empty():
			return str(id)
	return ""


static func on() -> bool:
	return active_id() != ""


## Where job `j`'s courtiers go: the job's own "to", else escort.json's.
static func destinations(j: Dictionary) -> Array:
	var own: Array = j.get("to", [])
	return own if not own.is_empty() else cfg().get("destinations", [])


## The destination of escort `j`: while it is on, the one it was taken for; before,
## the one it would be taken for (in turn, by escorts taken so far).
static func dest_for(j: Dictionary) -> Dictionary:
	var list := destinations(j)
	if list.is_empty():
		return {}
	var n := WorldState.count("escorts_taken")
	if str(WorldState.jobs_taken.get(str(j.get("id", "")), "")) == "active":
		n -= 1
	return list[posmod(n, list.size())]


## The destination of the escort on now, or {}.
static func dest() -> Dictionary:
	var id := active_id()
	return dest_for(board_job(id)) if id != "" else {}


static func dest_label(d: Dictionary) -> String:
	return str(d.get("label", d.get("id", "")))


## The courtier's look for the escort on (or the next): one of escort.json's
## "looks", in turn.
static func look() -> String:
	var looks: Array = cfg().get("looks", [])
	if looks.is_empty():
		return ""
	return str(looks[posmod(WorldState.count("escorts_taken") - 1, looks.size())])


## The job as the giver shows it: its text with the destination and the pay.
static func job_view(j: Dictionary) -> Dictionary:
	var out := j.duplicate()
	var pay := WorldState.job_pay(int(j.get("pay", 0)))
	var text := str(j.get("text", ""))
	if text.count("%s") == 1 and text.count("%d") == 1:
		text = text % [dest_label(dest_for(j)), pay]
	out.text = text
	out.pays = pay
	return out


## Offered while no escort is on, somewhere to go, on its own planet.
static func can_offer(j: Dictionary) -> bool:
	return not on() and not destinations(j).is_empty() and GameFlow.current_planet_id() == planet()


## Taken: it is on (the job log shows it), and the next destination is this one's.
static func start(j: Dictionary) -> bool:
	var id := str(j.get("id", ""))
	if id == "" or on() or WorldState.jobs_taken.has(id):
		return false
	WorldState.jobs_taken[id] = "active"
	WorldState.bump("escorts_taken")
	WorldState.log_event("Took the job: " + str(j.get("title", id)))
	return true


## The courtier arrived alive: the fixer pays the job's pay (and its tip when it
## took no hit: `clean`), the locals' standing moves, and the job is off the log
## and back on the board. Returns what was paid (0 with no escort on).
static func finish(clean: bool) -> int:
	var id := active_id()
	if id == "":
		return 0
	var j := board_job(id)
	var paid := WorldState.job_pay(int(j.get("pay", 0)) + (int(j.get("tip", 0)) if clean else 0))
	WorldState.jobs_taken.erase(id)
	WorldState.credits += paid
	WorldState.bump("escorts_done")
	WorldState.set_flag("job_done_" + id)
	var said := line("log_paid")
	WorldState.log_event(said % dest_label(dest_for(j)) if "%s" in said else ("Finished the job: " + str(j.get("title", id))))
	QuestNews.push("job_done", str(j.get("title", id)))
	WorldState.job_standing(id)
	return paid


## The escort is lost (`why`: "dead", the courtier was killed; "left", you left it
## behind): off the log, no pay, a log line. Back on the board.
static func lose(why: String) -> bool:
	var id := active_id()
	if id == "":
		return false
	var j := board_job(id)
	WorldState.jobs_taken.erase(id)
	WorldState.bump("escorts_lost")
	var said := line("log_lost_" + why)
	WorldState.log_event(said if said != "" else "Lost the job: " + str(j.get("title", id)))
	return true


## The pointer: EscortRun.goal while the courtier is out here, else {}.
static func objective() -> Dictionary:
	if not on() or EscortRun.goal.is_empty() or EscortRun.goal.get("at", Vector3.INF) == Vector3.INF:
		return {}
	return { "text": str(EscortRun.goal.get("text", "")), "target": "escort" }
