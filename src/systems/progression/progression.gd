class_name Progression
extends RefCounted
## Issue #1123: XP and levels. Kills, objectives and quests give XP; XP is never
## spent, it fills levels, and every level banks one skill point (spent on the
## skill tree, issue #1124). Pure and static, like QuestNews: no autoload, no node.
##
## What pays, and how much, is content/core/progression/xp.json:
##   a kill        base x its kind's weight ("npc", "fauna", "ship", "beast", ...)
##   an objective  base x objective (5): QuestNews keys the "news" table names,
##                 and a story chapter's step
##   a quest       base x quest (10): the quest keys of "news", and a story
##                 chapter that ends with no job of its own (a job pays itself)
##
## The state is WorldState.progress = { xp, points }, saved with the world, so a
## story save and a free roam save each keep their own, and a LAN guest's stays
## in the guest's own save (like credits: whoever kills or finishes it earns it).
## The level is worked out from the XP, never stored.
##
## A level up queues the "Level Up" banner (QuestNews "level_up") and logs it.

const PATH := "res://content/core/progression/xp.json"

## While true nothing pays: a load replaying the story (WorldState.from_save).
static var hold := false

static var _cfg: Dictionary = {}


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		var f := FileAccess.open(PATH, FileAccess.READ)
		var d = JSON.parse_string(f.get_as_text()) if f != null else null
		_cfg = d if d is Dictionary else {}
	return _cfg


static func xp() -> int:
	return int(WorldState.progress.get("xp", 0))


## Skill points banked and not spent yet.
static func points() -> int:
	return int(WorldState.progress.get("points", 0))


## XP to go from `lvl` to `lvl + 1`.
static func step(lvl: int) -> int:
	var lv: Dictionary = cfg().get("levels", {})
	return maxi(1, int(lv.get("first", 100)) + int(lv.get("per_level", 10)) * maxi(0, lvl - 1))


## The total XP that reaches level `lvl` (level 1 is 0).
static func xp_for(lvl: int) -> int:
	var total := 0
	for l in range(1, maxi(1, lvl)):
		total += step(l)
	return total


## The level `amount` XP reaches.
static func level_at(amount: int) -> int:
	var lvl := 1
	var need := step(1)
	var left := amount
	while left >= need:
		left -= need
		lvl += 1
		need = step(lvl)
	return lvl


static func level() -> int:
	return level_at(xp())


## How far through this level, 0..1 (the HUD badge's bar).
static func progress_frac() -> float:
	var lvl := level()
	return clampf(float(xp() - xp_for(lvl)) / float(step(lvl)), 0.0, 1.0)


## XP a kill, objective or quest is worth.
static func worth(kind: String) -> int:
	var c := cfg()
	var base := int(c.get("base", 10))
	match kind:
		"objective", "quest":
			return base * int(c.get(kind, 5 if kind == "objective" else 10))
	return base * int(c.get("kills", {}).get(kind, 1))


## Add `amount` XP. Every level it crosses banks a point and queues a banner.
## Returns the levels gained.
static func give(amount: int) -> int:
	if amount <= 0 or hold:
		return 0
	var before := level()
	WorldState.progress["xp"] = xp() + amount
	var gained := level() - before
	if gained > 0:
		WorldState.progress["points"] = points() + gained
		var lvl := level()
		WorldState.log_event("Reached level %d." % lvl)
		QuestNews.push("level_up", "Level %d: %s" % [lvl,
			"one skill point" if gained == 1 else "%d skill points" % gained])
	return gained


## The player killed something of kind `kind` (a key of xp.json "kills").
static func kill(kind: String) -> int:
	return give(worth(kind))


## An objective or a quest was done ("objective" | "quest").
static func earn(kind: String) -> int:
	return give(worth(kind))


## QuestNews.push calls this with every banner's key: the ones in "news" pay.
static func on_news(key: String) -> int:
	var kind := str(cfg().get("news", {}).get(key, ""))
	return earn(kind) if kind != "" else 0


## Story calls this: a chapter's step was done ("step") or a chapter ended ("chapter").
static func on_story(what: String) -> int:
	var kind := str(cfg().get("story", {}).get(what, ""))
	return earn(kind) if kind != "" else 0


## The free roam cheat: exactly one level (none in a story save, which earns its
## levels). Returns the level.
static func cheat_level_up() -> int:
	if WorldState.story_mode():
		return level()
	var was := hold
	hold = false
	give(xp_for(level() + 1) - xp())
	hold = was
	return level()


## Seconds within which a hit on an NPC still makes its death your kill.
static func kill_credit_s() -> float:
	return float(cfg().get("kill_credit_s", 8.0))


# ---- the skill tree (issue #1124) ------------------------------------------------
# content/core/progression/skills.json: six lanes of three upgrades, three ranks
# each. WorldState.progress.ranks = { upgrade id: 0..3 }, .stars = { lane id: n }
# (prestige, issue #1127). Every place a stat lives asks mult(stat): 1.0 with no
# ranks, so a level 1 save plays exactly as before.

const SKILLS_PATH := "res://content/core/progression/skills.json"

static var _skills: Dictionary = {}
static var _ups: Dictionary = {}          ## upgrade id -> { up, lane, at (0..2) }


static func skills() -> Dictionary:
	if _skills.is_empty():
		var f := FileAccess.open(SKILLS_PATH, FileAccess.READ)
		var d = JSON.parse_string(f.get_as_text()) if f != null else null
		_skills = d if d is Dictionary else { "lanes": [] }
		for lane in _skills.get("lanes", []):
			var ups: Array = lane.get("upgrades", [])
			for i in ups.size():
				_ups[str(ups[i].id)] = { "up": ups[i], "lane": lane, "at": i }
	return _skills


static func lanes() -> Array:
	return skills().get("lanes", [])


## The upgrade's data ({} for no such upgrade).
static func upgrade(id: String) -> Dictionary:
	skills()
	return _ups.get(id, {}).get("up", {})


static func lane_of(id: String) -> Dictionary:
	skills()
	return _ups.get(id, {}).get("lane", {})


static func max_rank() -> int:
	return int(skills().get("ranks", 3))


static func rank(id: String) -> int:
	return int(WorldState.progress.get("ranks", {}).get(id, 0))


static func stars(lane_id: String) -> int:
	return int(WorldState.progress.get("stars", {}).get(lane_id, 0))


## The upgrade before `id` in its lane, or "" for a lane's first.
static func before(id: String) -> String:
	skills()
	var e: Dictionary = _ups.get(id, {})
	if e.is_empty() or int(e.at) == 0:
		return ""
	return str(e.lane.upgrades[int(e.at) - 1].id)


## Open: the upgrade before it in its lane has a rank (a lane's first always is).
static func is_open(id: String) -> bool:
	var b := before(id)
	return not upgrade(id).is_empty() and (b == "" or rank(b) > 0)


## Why it can not be bought now: "" when it can.
static func why_not(id: String) -> String:
	if upgrade(id).is_empty():
		return "No such upgrade"
	if rank(id) >= max_rank():
		return "Maxed"
	if not is_open(id):
		return "Needs %s 1/%d" % [str(upgrade(before(id)).name), max_rank()]
	if points() <= 0:
		return "No points to spend"
	return ""


static func can_buy(id: String) -> bool:
	return why_not(id) == ""


## Spend a point on `id`: one rank up. Points are never taken back.
static func buy(id: String) -> bool:
	if not can_buy(id):
		return false
	var r: Dictionary = WorldState.progress.get("ranks", {})
	r[id] = rank(id) + 1
	WorldState.progress["ranks"] = r
	WorldState.progress["points"] = points() - 1
	WorldState.log_event("%s %d/%d." % [str(upgrade(id).name), rank(id), max_rank()])
	return true


## What the upgrade's stat `stat` adds at `r` ranks and `st` stars (signed share).
static func value_at(up: Dictionary, stat: String, r: int, st: int) -> float:
	var per: Array = up.get("stats", {}).get(stat, [])
	if per.is_empty():
		return 0.0
	var v := float(per[clampi(r, 1, per.size()) - 1]) if r > 0 else 0.0
	var share := float(skills().get("prestige", {}).get("star_share", 1.0 / 3.0))
	return v + float(st) * share * float(per[per.size() - 1])


## The multiplier on `stat` from every rank and star you have: 1.0 with none.
static func mult(stat: String) -> float:
	var m := 1.0
	for lane in lanes():
		var st := stars(str(lane.id))
		for up in lane.get("upgrades", []):
			var r := rank(str(up.id))
			if r > 0 or st > 0:
				m += value_at(up, stat, r, st)
	return maxf(float(skills().get("floor", 0.1)), m)


## `n` scaled by mult(stat), rounded half up (prices, pay, health; the tiny nudge
## keeps 50 x 1.15 at 58, not the 57 a float's 57.4999 rounds to).
static func scaled(n: float, stat: String) -> int:
	return int(round(n * mult(stat) + 0.0001))


## The line under an upgrade: what its next rank gives ("" when maxed).
static func next_text(id: String) -> String:
	var up := upgrade(id)
	var r := rank(id)
	if up.is_empty() or r >= max_rank():
		return ""
	var stats: Dictionary = up.get("stats", {})
	var first := str(stats.keys()[0]) if not stats.is_empty() else ""
	var pct := absf(value_at(up, first, r + 1, stars(str(lane_of(id).get("id", ""))))) * 100.0
	return str(up.get("says", "%d%%")) % int(round(pct))



# ---- prestige (issue #1127) --------------------------------------------------------
# A lane with every rank bought (9/9) can start over: its upgrades go back to 0/3
# (the points are not refunded), it keeps a star for good (each star adds a third
# of every upgrade's top rank, value_at), and about a level's worth of XP comes
# back. Up to skills.json prestige.max_stars a lane.

static func lane(lane_id: String) -> Dictionary:
	for l in lanes():
		if str(l.id) == lane_id:
			return l
	return {}


## Ranks bought in the lane, and the most it can hold (9/9).
static func lane_ranks(lane_id: String) -> int:
	var n := 0
	for up in lane(lane_id).get("upgrades", []):
		n += rank(str(up.id))
	return n


static func lane_full(lane_id: String) -> int:
	return (lane(lane_id).get("upgrades", []) as Array).size() * max_rank()


static func max_stars() -> int:
	return int(skills().get("prestige", {}).get("max_stars", 3))


static func can_prestige(lane_id: String) -> bool:
	var full := lane_full(lane_id)
	return full > 0 and lane_ranks(lane_id) >= full and stars(lane_id) < max_stars()


## XP a prestige gives back: prestige.xp_levels of the level you are on.
static func prestige_xp() -> int:
	return int(round(float(skills().get("prestige", {}).get("xp_levels", 1.0)) * step(level())))


## The warning the button asks you to confirm.
static func prestige_warning(lane_id: String) -> String:
	var names := PackedStringArray()
	for up in lane(lane_id).get("upgrades", []):
		names.append(str(up.name))
	var list := ", ".join(names.slice(0, names.size() - 1)) + " and " + names[names.size() - 1] \
		if names.size() > 1 else "".join(names)
	return "%s go back to 0/%d. You keep a star." % [list, max_rank()]


## Start the lane over with a star. Returns whether it did.
static func prestige(lane_id: String) -> bool:
	if not can_prestige(lane_id):
		return false
	var r: Dictionary = WorldState.progress.get("ranks", {})
	for up in lane(lane_id).get("upgrades", []):
		r.erase(str(up.id))
	WorldState.progress["ranks"] = r
	var st: Dictionary = WorldState.progress.get("stars", {})
	st[lane_id] = stars(lane_id) + 1
	WorldState.progress["stars"] = st
	var label := "%s: Star %d" % [str(lane(lane_id).name), stars(lane_id)]
	WorldState.log_event("Prestige. %s." % label)
	QuestNews.push("prestige", label)
	give(prestige_xp())
	return true
