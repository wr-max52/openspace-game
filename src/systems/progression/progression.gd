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
