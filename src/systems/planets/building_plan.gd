extends RefCounted
## Issue #1252: a building's plan. The cantinas got plans in #1221 (CantinaPlan):
## two data files give a building its walls, floors, doors and the spots people
## stand on. This is that format for any building you walk into, and the parts
## of it that are not the cantina's own: reading a plan, whether it fits a box,
## its boxes in whatever frame the building stands in.
##
## A plan says what it is with "kind": `cantina` (the default: every file in
## content/core/cantinas/), `shop`, `garage` or `atrium`. The cantina keeps its
## ids and its people (CantinaPlan.stamp: its zone, cantina_door, the owner, the
## band); the other kinds ask for none of them.
##
## The files (docs/cantina/PLANS.md has the format, which is the cantina's):
##   content/core/buildings/<plan>.json   the shape: plot, boxes, floors, doors
##   content/look/buildings/<plan>.json   the look (CantinaPlanLook draws it)
## A cantina's are still in content/core/cantinas/ and content/look/cantinas/;
## a plan is looked for in buildings/ first.
##
## What a plan that is not a cantina adds:
##   kind      "shop" | "garage" | "atrium"
##   height    how tall it is (the plot's third number): it must fit under the
##             storey it is carved out of
##   keeper    where the keeper stands; keeper_face: what they look at
##   counter_front   where you stand to trade
##   patrons   [{ pos, face }]: where a market's patrons stand instead
##   wares     [{ on: <box id>, face }]: the tops the stall's own wares lie on
##             (face: the customer's side of it, "+x" | "-x" | "+z" | "-z")
##
## Where a plan stands is its host's business. A town layout's cantina plot is
## CantinaPlan's; a block of the Red Heights is HeightsPlans'.

const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const KINDS := ["cantina", "shop", "garage", "atrium"]
const SHAPES := ["res://content/core/buildings/%s.json", "res://content/core/cantinas/%s.json"]
const LOOKS := ["res://content/look/buildings/%s.json", "res://content/look/cantinas/%s.json"]
const KEPT := ["id", "kind", "min", "max", "note"]
## The kinds of box you bump into (a floor is stood on, a ramp and a ring are
## their host's to build).
const SOLID := ["wall", "overhead", "counter", "solid", "cover", "roof"]

static var _read := {}          ## path -> Dictionary


static func _first(paths: Array, id: String) -> Dictionary:
	if id == "":
		return {}
	for p: String in paths:
		var path := p % id
		if not _read.has(path):
			_read[path] = CoreContent.read_json(path)
		if not (_read[path] as Dictionary).is_empty():
			return _read[path]
	return {}


## The plan's shape file ({} with no such plan).
static func read(id: String) -> Dictionary:
	return _first(SHAPES, id)


## The plan's look file.
static func look(id: String) -> Dictionary:
	return _first(LOOKS, id)


static func kind_of(plan: Dictionary) -> String:
	return str(plan.get("kind", "cantina"))


## How tall the plan is (INF when it does not say: a cantina stands in the open).
static func height(plan: Dictionary) -> float:
	return float(plan.get("height", INF))


## Does the plan fit a box `l` long, `w` wide and (when it says how tall it is)
## `h` high?
static func fits(plan: Dictionary, l: float, w: float, h := INF) -> bool:
	var plot: Array = plan.get("plot", [])
	if plot.size() != 2 or float(plot[0]) > l + 0.001 or float(plot[1]) > w + 0.001:
		return false
	return not plan.has("height") or float(plan.height) <= h + 0.001


## What a plan box carries besides its id, kind and corners (shape, standable,
## rise_toward, a ring's gaps), tagged with the plan it came from.
static func extras(b: Dictionary, id: String) -> Dictionary:
	var extra := {}
	for k in b:
		if not KEPT.has(k):
			extra[k] = b[k]
	extra["plan"] = id
	return extra


## The plan's boxes as town boxes ({ id, kind, min, max, plan, ... }) in its own
## frame: x is u, z is v. A host that stands the plan somewhere else moves them
## (CantinaPlan), or hands them over with the frame (HeightsPlans).
static func boxes(plan: Dictionary, id: String) -> Array:
	var out: Array = []
	for b: Dictionary in plan.get("boxes", []):
		var box := extras(b, id)
		box["id"] = str(b.id)
		box["kind"] = str(b.kind)
		box["min"] = (b.min as Array).duplicate()
		box["max"] = (b.max as Array).duplicate()
		out.append(box)
	return out


## The first box of the plan that reaches outside its own plot or over its
## height ("" when every one is inside): a plan is checked against the box it
## is carved out of by its plot alone, so nothing of it may stand outside that.
static func outside(plan: Dictionary) -> String:
	var plot: Array = plan.get("plot", [0, 0])
	var l := float(plot[0])
	var hw := float(plot[1]) * 0.5
	var top := height(plan)
	for b: Dictionary in plan.get("boxes", []):
		if float(b.min[0]) < -0.001 or float(b.max[0]) > l + 0.001 or float(b.min[2]) < -hw - 0.001 or float(b.max[2]) > hw + 0.001 \
				or float(b.min[1]) < -0.001 or float(b.max[1]) > top + 0.001:
			return str(b.id)
	return ""


## Every pair of the plan's boxes that share space: [[id, id]].
static func overlaps(plan: Dictionary) -> Array:
	var out: Array = []
	var list: Array = plan.get("boxes", [])
	for i in list.size():
		for j in range(i + 1, list.size()):
			var a: Dictionary = list[i]
			var b: Dictionary = list[j]
			var apart := false
			for k in 3:
				if float(a.max[k]) <= float(b.min[k]) + 0.001 or float(b.max[k]) <= float(a.min[k]) + 0.001:
					apart = true
			if not apart:
				out.append([str(a.id), str(b.id)])
	return out


## Box `id` of the plan ({} with none).
static func box(plan: Dictionary, id: String) -> Dictionary:
	for b: Dictionary in plan.get("boxes", []):
		if str(b.id) == id:
			return b
	return {}


## How much room there is over `pos` ([u, y, v]) before the first box above it,
## counting the plan's own height as a ceiling.
static func headroom(plan: Dictionary, pos: Array) -> float:
	var top := height(plan)
	for b: Dictionary in plan.get("boxes", []):
		if float(pos[0]) > float(b.min[0]) and float(pos[0]) < float(b.max[0]) and float(pos[2]) > float(b.min[2]) and float(pos[2]) < float(b.max[2]) \
				and float(b.max[1]) > float(pos[1]) + 0.01:
			top = minf(top, float(b.min[1]))
	return top - float(pos[1])


## How far `pos` stands from the nearest box that is in its way at body height
## (the room a person needs round them).
static func clearance(plan: Dictionary, pos: Array) -> float:
	var best := INF
	for b: Dictionary in plan.get("boxes", []):
		if not SOLID.has(str(b.kind)) or float(b.min[1]) > float(pos[1]) + 1.7 or float(b.max[1]) < float(pos[1]) + 0.05:
			continue
		var dx := maxf(maxf(float(b.min[0]) - float(pos[0]), float(pos[0]) - float(b.max[0])), 0.0)
		var dz := maxf(maxf(float(b.min[2]) - float(pos[2]), float(pos[2]) - float(b.max[2])), 0.0)
		best = minf(best, Vector2(dx, dz).length())
	return best
