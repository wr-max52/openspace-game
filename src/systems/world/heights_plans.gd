extends RefCounted
## Issue #1252 (epic #1250): a building plan (BuildingPlan) in a building of the
## Red Heights. The first way in: a city block beside a market square gives the
## corner of its ground floor to a shop. The block keeps its place, its size
## and everything over its first storey; under that storey the plan's walls,
## counter and floor stand where the block's solid ground floor was.
##
## Who asks: a market's stall in a centre's `city_life` block says
##   { "vendor": "food_stall", "wares": "food", "shop": "corner_shop" }
## and the nearest lot on that stall's side of the square, in its row, within
## `shop_reach_m` (the life block's `market`), that the plan fits takes it, its
## open front to the square (issue #1253: the quarter scouts its lots first,
## so it is one lot a stall: scout, picked). A city block gives the corner of
## its ground floor. A home's lot becomes a shop house: a block of three
## storeys on the same footprint. No such lot and the stall stands in the
## square as it always did, with an error.
##
## The fit: the plan's plot [length, width] lies with its length along the
## block's front and its front edge on the block's end wall, in the middle of
## the block's depth. Its width must fit the block's depth, its height one
## storey, and `REST_M` of ground floor must be left beside it. A plan with a
## ramp or a ring does not go in a block yet.
##
## The frames: a block's own is +X its street side, +Z along its front, the
## origin under its middle (HeightsCity.block). `room.xf` is the plan's frame
## in that one: u (the plan's x) runs to the square, v across the block's depth.

const BuildingPlan := preload("res://src/systems/planets/building_plan.gd")
const Chunks := preload("res://src/systems/world/heights_chunks.gd")
const REST_M := 2.6             ## the least ground floor a block keeps beside its room (its own door stands there)
const FACES := { "+x": 0.0, "-z": 90.0, "-x": 180.0, "+z": 270.0 }      ## as CantinaPlanLook's: degrees about up from +x

static var off := false         ## probes: the city with no rooms in it (every stall in its square), for a before and after
static var _refused := {}       ## "<square>/<stall>": true once its error is logged (the far and the near pass both ask)


## The room the block at `p` takes ({} for none): its depth `dp` runs along `u`
## (out from the town's wall), it is `w` wide and `h` tall, in row `row`, built
## in frame `bx` of the top's. `fl`: a storey's height.
## { id, plan, square, stall, s, len, wid, top, xf }: `s` is the side of the
## block (its own z, 1 or -1) the square is on.
static func room_for(q: Dictionary, p: Vector2, u: Vector2, dp: float, w: float, h: float, row: int, bx: Transform3D, fl: float,
		n := -1, picks = null) -> Dictionary:
	if off:
		return {}
	var reach := float(((q.get("life", {}) as Dictionary).get("market", {}) as Dictionary).get("shop_reach_m", 6.0))
	for sq: Dictionary in q.get("squares", []):
		if str(sq.kind) != "market":
			continue
		var out: Vector2 = sq.out
		var along: Vector2 = sq.along
		if absf(u.dot(out)) < 0.999:
			continue                                 # round a corner of the wall: not this square's row
		var rel: Vector2 = p - (sq.at as Vector2)
		if rel.dot(out) < 0.0 or rel.dot(out) > float(sq.depth):
			continue
		var list: Array = (sq.cfg as Dictionary).get("stalls", [])
		for i in list.size():
			var id := str((list[i] as Dictionary).get("shop", ""))
			if id == "" or row != int(sq.ring) * 2 + (0 if i < 2 else 1):
				continue
			# The stalls stand down the square's two sides in turn (QuarterLife.market_stalls).
			var sgn := -1.0 if i % 2 == 0 else 1.0
			var gap := sgn * rel.dot(along) - float(sq.width) * 0.5 - w * 0.5
			if picks is Dictionary:
				# Issue #1253: the quarter chose one lot a stall (scout, picked).
				if gap < 0.0 or int((picks as Dictionary).get("%s/%d" % [str(sq.id), i], -1)) != n:
					continue
			elif gap < 0.0 or gap > reach:
				continue
			var plan := BuildingPlan.read(id)
			var why := _unfit(plan, id, dp, w, h, fl)
			if why != "":
				var key := "%s/%d" % [str(sq.id), i]
				if not _refused.has(key):
					_refused[key] = true
					push_error("HeightsPlans: %s stall %d keeps its stall: %s" % [str(sq.id), i + 1, why])
				return {}
			var zl := Vector2(bx.basis.z.x, bx.basis.z.z)
			var s := 1.0 if zl.dot(along * -sgn) > 0.0 else -1.0
			var plot: Array = plan.plot
			return { "id": id, "plan": plan, "square": str(sq.id), "stall": i, "s": s, "len": float(plot[0]), "wid": float(plot[1]),
				"top": float(plan.get("height", fl)),
				"xf": Transform3D(Basis(Vector3(0, 0, s), Vector3.UP, Vector3(-s, 0, 0)), Vector3(0, 0, s * (w * 0.5 - float(plot[0])))) }
	return {}


## Issue #1253: one lot a stall. The quarter walks its lots once with nothing
## built (HeightsCity.quarter's scout pass) and offers each one here: `best`
## keeps, a stall that asks for a shop, the nearest lot on that stall's side of
## its square, in its row, that the plan fits ({ "<square>/<stall>": { n, gap } }),
## and the nearest lot of any kind ("near/<square>/<stall>": gap): a shop is
## the lot on the square, never one behind a neighbour.
## `h`: the lot's height as a shop house (a home's lot is raised to a block).
static func scout(best: Dictionary, q: Dictionary, p: Vector2, u: Vector2, dp: float, w: float, h: float, row: int, fl: float, n: int) -> void:
	if off:
		return
	var reach := float(((q.get("life", {}) as Dictionary).get("market", {}) as Dictionary).get("shop_reach_m", 20.0))
	for sq: Dictionary in q.get("squares", []):
		if str(sq.kind) != "market":
			continue
		var out: Vector2 = sq.out
		if absf(u.dot(out)) < 0.999:
			continue
		var rel: Vector2 = p - (sq.at as Vector2)
		if rel.dot(out) < 0.0 or rel.dot(out) > float(sq.depth):
			continue
		var list: Array = (sq.cfg as Dictionary).get("stalls", [])
		for i in list.size():
			var id := str((list[i] as Dictionary).get("shop", ""))
			if id == "" or row != int(sq.ring) * 2 + (0 if i < 2 else 1):
				continue
			var sgn := -1.0 if i % 2 == 0 else 1.0
			var gap := sgn * rel.dot(sq.along as Vector2) - float(sq.width) * 0.5 - w * 0.5
			if gap < 0.0 or gap > reach:
				continue
			var key := "%s/%d" % [str(sq.id), i]
			# The nearest lot of any kind: a shop behind a neighbour would open onto its wall.
			if not best.has("near/" + key) or gap < float(best["near/" + key]):
				best["near/" + key] = gap
			if _unfit(BuildingPlan.read(id), id, dp, w, h, fl) != "":
				continue
			if not best.has(key) or gap < float(best[key].gap):
				best[key] = { "n": n, "gap": gap }


## The scout's choice as { "<square>/<stall>": lot n }: a lot takes one shop
## (the nearer stall's). A stall that asked and found no lot keeps its stall,
## with an error.
static func picked(best: Dictionary, q: Dictionary) -> Dictionary:
	var out := {}
	var taken := {}
	var keys := best.keys().filter(func(k): return not str(k).begins_with("near/") and float(best[k].gap) <= float(best["near/" + str(k)]) + 0.01)
	keys.sort_custom(func(a, b): return float(best[a].gap) < float(best[b].gap) or (float(best[a].gap) == float(best[b].gap) and str(a) < str(b)))
	for key: String in keys:
		var n := int(best[key].n)
		if not taken.has(n):
			taken[n] = true
			out[key] = n
	if off:
		return out
	for sq: Dictionary in q.get("squares", []):
		if str(sq.kind) != "market":
			continue
		var list: Array = (sq.cfg as Dictionary).get("stalls", [])
		for i in list.size():
			var key := "%s/%d" % [str(sq.id), i]
			var id := str((list[i] as Dictionary).get("shop", ""))
			if id != "" and not out.has(key) and not _refused.has(key):
				_refused[key] = true
				push_error("HeightsPlans: %s stall %d keeps its stall: the lot beside the square does not take plan '%s'" % [str(sq.id), i + 1, id])
	return out


## Why plan `id` can not go in a block `dp` deep, `w` wide and `h` tall ("" when it can).
static func _unfit(plan: Dictionary, id: String, dp: float, w: float, h: float, fl: float) -> String:
	if plan.is_empty():
		return "no plan '%s' in content/core/buildings/" % id
	if BuildingPlan.kind_of(plan) == "cantina":
		return "plan '%s' is a cantina" % id
	if h <= fl * 2.0 + 0.001:
		return "the block has no storey over its ground floor"
	if not BuildingPlan.fits(plan, w - REST_M, dp, fl):
		return "plan '%s' (plot %s, %s high) does not fit a block %s deep and %s wide with %s m storeys" % [id, str(plan.get("plot", [])), str(plan.get("height", "?")), dp, w, fl]
	var bad := BuildingPlan.outside(plan)
	if bad != "":
		return "plan '%s': box '%s' reaches outside its own plot" % [id, bad]
	for b: Dictionary in plan.get("boxes", []):
		if str(b.kind) == "ramp" or str(b.kind) == "ring":
			return "plan '%s' has a %s ('%s'): not in a block yet" % [id, str(b.kind), str(b.id)]
	return ""


## Everything of a block with a room that is solid, in the block's own frame:
## [[Transform3D, size]]. The first is the block's body over its ground floor
## (the room's ceiling); then what is left of the ground floor (`fills` of
## them: beside the room, and round it where the plan is smaller than the
## block's depth or a storey); then the plan's own walls and furniture.
static func solids(room: Dictionary, lx: float, lz: float, h: float, fl: float) -> Dictionary:
	var s: float = room.s
	var l: float = room.len
	var wd: float = room.wid
	var top: float = room.top
	var out: Array = [[Transform3D(Basis.IDENTITY, Vector3(0, fl + (h - fl) * 0.5, 0)), Vector3(lx, h - fl, lz)]]
	out.append([Transform3D(Basis.IDENTITY, Vector3(0, fl * 0.5, -s * l * 0.5)), Vector3(lx, fl, lz - l)])
	var zc := s * (lz * 0.5 - l * 0.5)
	var strip := (lx - wd) * 0.5
	if strip > 0.01:
		for sx: float in [-1.0, 1.0]:
			out.append([Transform3D(Basis.IDENTITY, Vector3(sx * (lx * 0.5 - strip * 0.5), fl * 0.5, zc)), Vector3(strip, fl, l)])
	if fl - top > 0.01:
		out.append([Transform3D(Basis.IDENTITY, Vector3(0, (top + fl) * 0.5, zc)), Vector3(wd, fl - top, l)])
	var fills := out.size() - 1
	var xf: Transform3D = room.xf
	for b: Dictionary in (room.plan as Dictionary).get("boxes", []):
		if not BuildingPlan.SOLID.has(str(b.kind)):
			continue
		var mn := Vector3(float(b.min[0]), float(b.min[1]), float(b.min[2]))
		var mx := Vector3(float(b.max[0]), float(b.max[1]), float(b.max[2]))
		out.append([xf * Transform3D(Basis.IDENTITY, (mn + mx) * 0.5), mx - mn])
	return { "boxes": out, "fills": fills }


## Builds the room into `kit` for the block standing in frame `at` (the kit's
## own space): what is left of the ground floor in `base` (the block's
## ground-floor finish), the plan in its look, its front in the chunk kit's
## `shop` recipe, and a collider for every solid but the body's (the block
## added that one). `c`: Chunks.paints for this block.
static func build(kit, mats: LookMaterials, at: Transform3D, room: Dictionary, lx: float, lz: float, h: float, fl: float, base: Material, c: Dictionary) -> void:
	var sl := solids(room, lx, lz, h, fl)
	var list: Array = sl.boxes
	kit._xf = at
	for i in range(1, list.size()):
		var b: Array = list[i]
		if i <= int(sl.fills):
			var size: Vector3 = b[1]
			kit.part(kit.box(snappedf(size.x, 0.01), snappedf(size.y, 0.01), snappedf(size.z, 0.01)), base, (b[0] as Transform3D).origin)
		kit.add_collider(at * (b[0] as Transform3D), b[1])
	# (Loaded here, not preloaded: the look reads HeightsCity, which reads this.)
	var look_script = load("res://src/systems/world/cantina_plan_look.gd")
	look_script.dress_at(kit, mats, at * (room.xf as Transform3D), str(room.id), BuildingPlan.boxes(room.plan, str(room.id)), base)
	# Its front, on the block's end wall: the chunk kit's shop recipe.
	kit._xf = at
	var face: Transform3D = Chunks.face_of(2 if float(room.s) > 0.0 else 3, lx, lz)[0]
	var wide := opening(room) + 0.6
	for e: Array in Chunks.recipe("shop").get("front", []):
		Chunks.hang(kit, c, str(e[0]), face * Transform3D(Basis.IDENTITY, Vector3(0, 0, float(e[1]))), wide, lz, h)
	kit._xf = at


## How wide the room's open front is: its plan's door on +x (HeightsSigns
## hangs a walk-in's signs clear of it).
static func opening(room: Dictionary) -> float:
	var wide := float(room.wid) - 2.3
	for d: Dictionary in (room.plan as Dictionary).get("doors", []):
		if str(d.get("face", "")) == "+x":
			wide = float(d.get("half", wide * 0.5)) * 2.0
	return wide


## The room as its square's life needs it (QuarterLife), in the top's frame:
## `bx` the block's frame there. { plan, square, stall, xf }.
static func record(room: Dictionary, bx: Transform3D) -> Dictionary:
	return { "plan": str(room.id), "square": str(room.square), "stall": int(room.stall), "xf": bx * (room.xf as Transform3D) }


## A spot of the plan ([u, y, v]) in the frame `xf` stands the plan in.
static func spot(xf: Transform3D, pos: Array, lift := 0.0) -> Vector3:
	return xf * Vector3(float(pos[0]), float(pos[1]) + lift, float(pos[2]))


## The tops the stall's wares lie on (the plan's `wares`), as TownMarket stalls:
## [{ id, xf (its frame: +X the customer's side, the origin on the floor under
## its middle), size: Vector3(depth, height, length) }], in the frame `xf`.
static func ware_tops(plan: Dictionary, xf: Transform3D, id: String) -> Array:
	var out: Array = []
	for wr: Dictionary in plan.get("wares", []):
		var b := BuildingPlan.box(plan, str(wr.get("on", "")))
		if b.is_empty():
			continue
		var yaw := deg_to_rad(float(FACES.get(str(wr.get("face", "+x")), 0.0)))
		var du := float(b.max[0]) - float(b.min[0])
		var dv := float(b.max[2]) - float(b.min[2])
		var turned := absf(sin(yaw)) > 0.5
		# (A counter's top is the look's slab, 8 cm over the box.)
		var top := float(b.max[1]) + (0.08 if str(b.kind) == "counter" else 0.0)
		var mid := Vector3((float(b.min[0]) + float(b.max[0])) * 0.5, float(b.min[1]), (float(b.min[2]) + float(b.max[2])) * 0.5)
		out.append({ "id": "%s_%d" % [id, out.size() + 1], "xf": xf * Transform3D(Basis(Vector3.UP, yaw), mid),
			"size": Vector3(dv if turned else du, top - float(b.min[1]), du if turned else dv) })
	return out
