class_name MarketRun
extends RefCounted
## Issue #1171: the market run, a fixer's drop that stays inside the city. It is
## a smuggling drop (WorldState.smuggle, kind "smuggle") whose job says
## "deliver_to": "keeper": no drop in the sand, but one market keeper who hands
## you the goods and another, in a different market, who takes them. The fixer
## pays a flat `pay` and the job's standing (WorldState.job_standing), which
## counts it on his career's rung like any drop. Credits, not a fence sale.
##
##   roll       the job's `keepers` (content/core/board/bar_board.json): the one
##              who hands it over and the one it goes to, never the same market
##   pick up    [E] at the first keeper (MarketRunStreet): the goods in your pockets
##   hand over  [E] at the second: paid once, the drop delivered
##   lost       the goods gone from you (a search took them, you sold them) or left
##              behind on a cargo droid past keep_m: nothing paid, the drop over
##   search     a city guard's street search (comply, or a bluff that fails):
##              WorldState.search_player, and found, standing with the port's holder
##
## LAN (#1173): the run is everyone's (NetJobs' book carries WorldState.smuggle).
## Whoever picks it up holds it (`by`, their peer id): only the holder's game checks
## the goods are still on them and hands them over; the host's guards halt a guest
## who holds it (MarketRunStreet).
##
## Pure and static over WorldState.smuggle, like Objective: the street side (the
## [E] prompts, the guards who halt you) is MarketRunStreet. Every number and
## line: content/core/flow/market_run.json.

const CFG_PATH := "res://content/core/flow/market_run.json"
const CoreContent := preload("res://src/systems/dataload/core_content.gd")

static var _cfg: Dictionary = {}


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		var d = CoreContent.parse_json(CFG_PATH)
		_cfg = d if d is Dictionary else {}
	return _cfg


static func n(key: String, fallback: float) -> float:
	return float(cfg().get(key, fallback))


static func line(key: String) -> String:
	return str(cfg().get("lines", {}).get(key, ""))


## A board job or a drop that is a market run.
static func is_run(d: Dictionary) -> bool:
	return str(d.get("deliver_to", d.get("to", ""))) == "keeper"


static func _s() -> Dictionary:
	return WorldState.smuggle


## A market run is out and not yet over (delivered or lost).
static func on() -> bool:
	var s := _s()
	return is_run(s) and bool(s.get("out", false)) and not bool(s.get("delivered", false)) and not bool(s.get("lost", false))


## The goods are in hand (picked up from the first keeper).
static func picked() -> bool:
	return on() and bool(_s().get("picked", false))


## This game's peer id in a LAN game, 0 alone.
static func me() -> int:
	if not NetSession.active():
		return 0
	var t := Engine.get_main_loop() as SceneTree
	return t.get_multiplayer().get_unique_id() if t != null else 0


## The goods are (or are to be) this game's player's: alone always; in a LAN game,
## whoever picked them up.
static func mine() -> bool:
	return not NetSession.active() or int(_s().get("by", me())) == me()


## You hold the run's goods here (picked up by you, on you).
static func held_here() -> bool:
	return picked() and mine() and goods_on_you() > 0


## The keeper the run wants now: { post, label, ... } (the first before the pick
## up, the second after), {} when no run is on.
static func keeper() -> Dictionary:
	if not on():
		return {}
	return _s().get("hand_to" if picked() else "from", {})


## Where the pointer goes: "keeper:<post>", "" with no run.
static func target() -> String:
	var k := keeper()
	return "keeper:" + str(k.post) if k.has("post") else ""


# ------------------------------------------------------------------ the offer

## Job `j`'s next run: goods from its `goods`, a keeper to pick up from and one in
## another market to hand to, both from its `keepers`. {} with fewer than two
## markets to choose from.
static func roll(j: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	var keepers: Array = j.get("keepers", [])
	var goods: Array = j.get("goods", [])
	if keepers.size() < 2 or goods.is_empty():
		return {}
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var from: Dictionary = keepers[rng.randi() % keepers.size()]
	var others := keepers.filter(func(k): return _market(k) != _market(from))
	if others.is_empty():
		return {}
	var to: Dictionary = others[rng.randi() % others.size()]
	var g: Dictionary = goods[rng.randi() % goods.size()]
	var span: Array = g.get("count", [1, 1])
	return {
		"job": str(j.get("id", "")), "to": "keeper", "item": str(g.item),
		"count": rng.randi_range(int(span[0]), int(span[1])),
		"from": from.duplicate(), "hand_to": to.duplicate(),
		"hint": str(from.get("label", "")), "out": false, "picked": false,
		"location": str(j.get("location", "")), "sell_at": WorldState.sold_at(j),
		"pay": int(j.get("pay", 0)),
	}


## The market a keeper stands in (their post less the stall's number).
static func _market(k: Dictionary) -> String:
	var post := str(k.get("post", ""))
	return post.substr(0, post.rfind("_")) if post.rfind("_") > 0 else post


## Job `j` as the fixer offers it, with drop `s`: its text with the goods and both
## keepers, and its pay.
static func job_view(j: Dictionary, s: Dictionary) -> Dictionary:
	var out := j.duplicate()
	var text := str(j.get("text", "%s %s %s %d"))
	out["text"] = text % [WorldState.smuggle_goods_text(j, s), str(s.from.get("label", "")), str(s.hand_to.get("label", "")),
		WorldState.job_pay(int(j.get("pay", 0)))]
	out["pays"] = WorldState.job_pay(int(j.get("pay", 0)))
	return out


# ------------------------------------------------------------------ on the street

## How many of the run's goods you have: pockets and cargo droids.
static func goods_on_you() -> int:
	var item := str(_s().get("item", ""))
	return WorldState.inventory.count(item) + int(WorldState.droids.all_cargo().get(item, 0))


## [E] at the first keeper: the goods into your pockets. False when the run is not
## waiting on a pick up, or your backpack has no room.
static func pick_up() -> bool:
	if not on() or picked():
		return false
	var s := _s()
	if not WorldState.inventory.has(str(s.item)) and not WorldState.inventory.room_for(str(s.item)):
		return false
	WorldState.inventory.add(str(s.item), int(s.count))
	s["picked"] = true
	s["by"] = me()
	WorldState.log_event(line("log_picked") % [WorldState.smuggle_goods_text(), str(s.from.get("label", ""))])
	QuestNews.push("cargo_found", WorldState.smuggle_goods_text())
	return true


## [E] at the second keeper: the goods out of your pockets (and droids), the flat
## pay, the drop delivered (its banner, its standing, its rung). The pay, or 0.
static func hand_over() -> int:
	if not picked() or goods_on_you() < int(_s().count):
		return 0
	var s := _s()
	var item := str(s.item)
	var left := int(s.count)
	var in_pockets := mini(left, WorldState.inventory.count(item))
	WorldState.inventory.remove(item, in_pockets)
	left -= in_pockets
	for d in WorldState.droids.owned:
		if left <= 0:
			break
		var c: Dictionary = d.get("cargo", {})
		var k := mini(left, int(c.get(item, 0)))
		if k > 0:
			c[item] = int(c[item]) - k
			if int(c[item]) <= 0:
				c.erase(item)
			left -= k
	var pay := WorldState.job_pay(int(s.get("pay", 0)))
	WorldState.credits += pay
	WorldState.bump("market_runs")
	WorldState.log_event(line("log_paid") % [str(s.hand_to.get("label", "")), pay])
	WorldState._cargo_delivered()          # the banner, the job's standing and its career rung, once
	return pay


## The run is over with nothing paid: `why` is a line key ("lost_search",
## "lost_gone", "lost_left").
static func lose(why: String) -> void:
	if not on():
		return
	var s := _s()
	s["lost"] = true
	WorldState.bump("market_runs_lost")
	WorldState.log_event(line("log_" + why) if line("log_" + why) != "" else line("log_lost"))
	QuestNews.push("quest_failed", _title())


static func _title() -> String:
	for b in WorldState.board():
		if str(b.get("id", "")) == str(_s().get("job", "")):
			return str(b.get("title", ""))
	return ""


## A city guard searches you (`holder`: the port's holder, "locals" or
## "imperial_remnant"). What they took (WorldState.search_player); the run's goods
## among it: the run is lost and the holder thinks less of you.
static func search(holder: String) -> Array:
	var item := str(_s().get("item", ""))
	var had := picked() and WorldState.inventory.has(item)
	var took := WorldState.search_player()
	if had and took.has(item):
		WorldState.change_standing(holder, int(cfg().get("standing", {}).get("search_found", -4)), line("standing_found"))
		lose("lost_search")
	return took


## Each tick on the street (and after anything that may take the goods): the
## goods not on you any more lose the run. `droid_far`: a cargo droid holding them
## is past keep_m (MarketRunStreet measures it). The line key of a loss, else "".
static func check(droid_far := false) -> String:
	if not picked() or not mine():
		return ""
	if goods_on_you() < int(_s().count):
		lose("lost_gone")
		return "lost_gone"
	if droid_far:
		lose("lost_left")
		return "lost_left"
	return ""


# ------------------------------------------------------------------ the pointer and the log

## { text, target } for the pointer while a run is on, else {}. Off the run's own
## town: fly there first.
static func objective() -> Dictionary:
	if not on():
		return {}
	var s := _s()
	if str(s.get("location", "")) != WorldState.current_town_id():
		return { "text": line("fly") % WorldState.town_label(str(s.get("location", ""))), "target": "" }
	var k := keeper()
	return { "text": line("hand" if picked() else "pick") % str(k.get("label", "")), "target": target() }


## The run's job log entry, {} with none on.
static func log_entry() -> Dictionary:
	if not on():
		return {}
	var s := _s()
	var text := line("log_hand") % [WorldState.smuggle_goods_text(), str(s.hand_to.get("label", ""))] if picked() \
		else line("log_pick") % [WorldState.smuggle_goods_text(), str(s.from.get("label", "")), str(s.hand_to.get("label", ""))]
	return { "title": _title().to_upper(), "text": text, "key": "smuggle" }
