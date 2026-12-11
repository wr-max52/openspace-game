extends RefCounted
## Issue #1262 (epic #1250): each mountain town's own way of building. A place's
## palette names a recipe (content/look/settlements.json `recipes`; a place may
## name its own, "recipe"), and the recipe says which chunks of the city's chunk
## kit (HeightsChunks, content/look/heights_chunks.json) its houses take and how
## often: the miners' lean-tos, tanks and hazard paint, the pilgrims' domes,
## wall shrines, prayer lines and outside stairs, the farms' porches, hay doors
## and walled yards. The stall stands under a porch of the recipe's kind, and a
## ledge has its look-out (the layout's "ledge_lookout" box, SettlementGen.ledge).
##
## Nothing here moves a house: a chunk hangs on a wall of the box the layout
## already has, only where the ground beside it is free (clear of every other
## box, marker and walk, and on the town's own floor). `plan` is pure (a test
## reads it with nothing built); `dress` hangs the plan through the town's own
## building kit, in the materials the place already wears, so a town stays a
## mesh a material.

const Chunks := preload("res://src/systems/world/heights_chunks.gd")
const Kit := preload("res://src/systems/world/town_buildings.gd")
const LOOK_PATH := "res://content/look/settlements.json"

const WALK_HALF := 0.45

## A probe's switch: false leaves every place as it was before this issue.
static var on := true
static var _look := {}


static func look() -> Dictionary:
	if _look.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string(LOOK_PATH))
		_look = d if d is Dictionary else {}
	return _look


static func recipes() -> Dictionary:
	return look().get("recipes", {})


## The recipe a place builds by: its own "recipe", else its palette's.
static func name_of(place: Dictionary) -> String:
	var own := str(place.get("recipe", ""))
	if own != "":
		return own
	return str((look().get("palettes", {}) as Dictionary).get(str(place.get("palette", "pilgrim")), {}).get("recipe", ""))


static func is_house(b: Dictionary) -> bool:
	var lk := str(b.get("look", ""))
	return (lk.begins_with("hut_") or lk.begins_with("tower_")) and not b.has("plan")


## A layout box's frame as the building kit draws it (TownBuildings.build):
## [frame (+X its door side, its base on the origin), depth, width, height].
static func frame_of(b: Dictionary) -> Array:
	var mn := Vector3(float(b.min[0]), float(b.min[1]), float(b.min[2]))
	var mx := Vector3(float(b.max[0]), float(b.max[1]), float(b.max[2]))
	var size := mx - mn
	var face := str(b.get("face", "+x"))
	var along_x := face.ends_with("x")
	var yaw: float = { "+x": 0.0, "-x": PI, "+z": -PI * 0.5, "-z": PI * 0.5 }.get(face, 0.0)
	var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3((mn.x + mx.x) * 0.5, mn.y, (mn.z + mx.z) * 0.5))
	return [xf, size.x if along_x else size.z, size.z if along_x else size.x, size.y]


static func _rect(b: Dictionary) -> Rect2:
	return Rect2(float(b.min[0]), float(b.min[2]), float(b.max[0]) - float(b.min[0]), float(b.max[2]) - float(b.min[2]))


## What a chunk may not stand on: [Rect2, id, kind, leg?] of every box but the
## floors, every marker and every leg of a walk (its rect is the leg's bounds;
## `leg`: its two ends, WALK_HALF m of room each side).
static func obstacles(lay: Dictionary) -> Array:
	var out: Array = []
	for b in lay.get("boxes", []):
		if str(b.get("kind", "")) in ["floor", "ring"]:
			continue
		out.append([_rect(b), str(b.id), "box"])
	for m in lay.get("markers", []):
		out.append([Rect2(float(m.pos[0]) - 0.6, float(m.pos[2]) - 0.6, 1.2, 1.2), str(m.get("id", "")), "marker"])
	for r in lay.get("routes", []):
		var pts: Array = r.points
		for k in range(1, pts.size()):
			var a := Vector2(float(pts[k - 1][0]), float(pts[k - 1][1]))
			var c := Vector2(float(pts[k][0]), float(pts[k][1]))
			out.append([Rect2(a, Vector2.ZERO).expand(c).grow(WALK_HALF), str(r.id), "walk", [a, c]])
	return out


## The town's own floors (a chunk never hangs past them: off the rock, or into
## the city's streets round a paved top).
static func floors(lay: Dictionary) -> Array:
	var out: Array = []
	for b in lay.get("boxes", []):
		if str(b.get("kind", "")) == "floor":
			out.append(_rect(b))
	return out


## The ground a chunk takes, in the place's frame: `half` each way along the
## wall from `at`'s origin, `out` m out of it.
static func foot(xf: Transform3D, at: Transform3D, half: float, out: float, from := 0.1) -> Rect2:
	var t := xf * at
	var r := Rect2()
	var first := true
	for p in [Vector3(from, 0, -half), Vector3(from, 0, half), Vector3(out, 0, -half), Vector3(out, 0, half)]:
		var w: Vector3 = t * p
		if first:
			r = Rect2(Vector2(w.x, w.z), Vector2.ZERO)
			first = false
		else:
			r = r.expand(Vector2(w.x, w.z))
	return r


class Ground:
	var blocks: Array = []
	var floors: Array = []
	var taken: Array = []

	var why := ""                   ## what the last `clear` found in the way

	## Whether `r` is free ground: on a floor, clear of every box, marker and
	## walk (but `own` ids, and `kinds` left out) and of what was taken before.
	func clear(r: Rect2, own: Array, skip_kinds: Array = []) -> bool:
		why = "off the floor"
		var on_floor := false
		for f: Rect2 in floors:
			if f.grow(-0.3).encloses(r):
				on_floor = true
				break
		if not on_floor:
			return false
		for o in blocks:
			if own.has(o[1]) or skip_kinds.has(o[2]):
				continue
			if not (o[0] as Rect2).intersects(r):
				continue
			var hit := true
			if o.size() > 3:                        # a walk's leg: along the leg, not its bounds
				hit = false
				var a: Vector2 = o[3][0]
				var b: Vector2 = o[3][1]
				var wide := r.grow(WALK_HALF)
				var n := maxi(1, ceili(a.distance_to(b) / 0.3))
				for k in n + 1:
					if wide.has_point(a.lerp(b, float(k) / float(n))):
						hit = true
						break
			if hit:
				why = str(o[1])
				return false
		why = "another chunk"
		for t: Rect2 in taken:
			if t.intersects(r):
				return false
		why = ""
		return true


static func _i(seed: int, id: String) -> int:
	return absi(hash([seed, id])) % 1000003


## A house's wall face `side` (0 front, 1 back, 2 and 3 its sides) where a chunk
## that leans on it at `y` m meets it: [frame, the face's width, the depth behind].
static func _face(sh: Dictionary, side: int, lx: float, lz: float, h: float, y: float) -> Array:
	if bool(sh.get("round", false)):
		var r := minf(lx, lz) * 0.5
		if side == 0:
			return [Transform3D(Basis.IDENTITY, Vector3(r - 0.04, 0, 0)), r * float(sh.get("front", 1.6)), 2.0 * r]
		var f: Array = Chunks.face_of(side, 2.0 * r * float(sh.get("flat", 0.94)), 2.0 * r * float(sh.get("flat", 0.94)))
		return [f[0], r, 2.0 * r]
	var k := 1.0 - float(sh.get("lean", 0.0)) * clampf(y, 0.0, h) / h
	var f2: Array = Chunks.face_of(side, lx * k, lz * k)
	return [f2[0], lz if side < 2 else lx, lx if side < 2 else lz]


static func _hang(chunk: String, at: Transform3D, w: float, d: float, h: float, l := 0.0) -> Dictionary:
	return { "chunk": chunk, "at": at, "w": w, "d": d, "h": h, "l": l }


static func _fits(ck: Dictionary, sh: Dictionary, h: float) -> bool:
	if float(ck.get("need_h", 0.0)) > h or h > float(ck.get("max_h", 999.0)):
		return false
	return not (bool(sh.get("round", false)) and bool(ck.get("flat_wall", false)))


## What the place hangs, with nothing built: { recipe, houses: { box id: { xf,
## i, look, h, hangs: [{ chunk, at, w, d, h, l }] } }, loose: [{ xf, hangs }]
## (lines, porches, the look-out), set: { chunk: how many }, once: the box id
## that took the recipe's one-off }.
static func plan(lay: Dictionary, name: String, seed: int) -> Dictionary:
	var out := { "recipe": name, "houses": {}, "loose": [], "set": {}, "once": "", "blocked": [] }
	var all := recipes()
	var rc: Dictionary = all.get(name, {})
	if rc.is_empty():
		return out
	var shapes: Dictionary = all.get("shapes", {})
	var g := Ground.new()
	g.blocks = obstacles(lay)
	g.floors = floors(lay)
	var houses: Array = []
	for b in lay.get("boxes", []):
		if is_house(b) and shapes.has(str(b.look)):
			houses.append(b)
	houses.sort_custom(func(a, b): return str(a.id) < str(b.id))
	var once: Dictionary = rc.get("once", {})
	var count := func(nm: String) -> void: out.set[nm] = int(out.set.get(nm, 0)) + 1
	for b: Dictionary in houses:
		var id := str(b.id)
		var sh: Dictionary = shapes[str(b.look)]
		var fr := frame_of(b)
		var xf: Transform3D = fr[0]
		var lx: float = fr[1]
		var lz: float = fr[2]
		var h: float = fr[3]
		var i := _i(seed, id)
		var round := bool(sh.get("round", false))
		var tall := bool(sh.get("tall", false))
		var hangs: Array = []
		var dz := 0.0 if round else clampf(lz * float(sh.get("door", 0.0)), -lz * 0.5 + 1.0, lz * 0.5 - 1.0)
		# At the door: on the ground in front of it, over it, and higher up the wall.
		var salt := 20
		for slot in ["step", "over", "upper"]:
			salt += 1
			var nm := Chunks.pick(rc.get(slot, []), {}, i, salt, h)
			if nm == "none" or (slot == "upper" and tall):
				continue
			var ck := Chunks.chunk(nm)
			if not _fits(ck, sh, h):
				continue
			var f := _face(sh, 0, lx, lz, h, float(ck.get("lean_y", 0.1)))
			# (A chunk as wide as the wall stands on the wall's middle, not the door's.)
			var wide := bool(ck.get("wide", false))
			var at: Transform3D = (f[0] as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.0 if wide else dz))
			var r := foot(xf, at, float(f[1]) * 0.5 if wide else float(ck.get("half", 0.9)), float(ck.get("out", 0.0)))
			# People walk up to a door and stand at it: what lies flat there only has
			# to be clear of the buildings, a post of everyone too.
			var ok := float(ck.get("out", 0.0)) <= 0.0 or g.clear(r, [id], ["marker", "walk"])
			if ok and ck.has("post"):
				for side: float in [-1.0, 1.0]:
					var pu: float = side * (float(f[1]) * 0.5 - float(ck.post[0]) if wide else float(ck.post[0]))
					var pw: Vector3 = xf * at * Vector3(float(ck.post[1]), 0, pu)
					ok = ok and g.clear(Rect2(pw.x - 0.25, pw.z - 0.25, 0.5, 0.5), [id])
			if not ok:
				out.blocked.append([id, nm, g.why])
				continue
			if float(ck.get("out", 0.0)) > 0.0:
				g.taken.append(r)
			hangs.append(_hang(nm, at, f[1], f[2], h))
			count.call(nm)
		# On the front wall, in its widest bare stretch.
		var front := Chunks.pick(rc.get("front", []), {}, i, 24, h)
		if front != "none" and round and sh.has("front_at"):
			# (On a round wall: round from the door, away from its window.)
			var r := minf(lx, lz) * 0.5
			hangs.append(_hang(front, Kit.on_round(r - 0.03, 0.0, float(sh.front_at)), r, 2.0 * r, h))
			count.call(front)
		elif front != "none" and not round and _fits(Chunks.chunk(front), sh, h):
			var ck := Chunks.chunk(front)
			var half := float(ck.get("half", 0.6))
			var cuts: Array = [[dz, 0.85]]
			if sh.has("window"):
				cuts.append([minf(lz * float(sh.window), lz * 0.5 - 0.9), 0.6])
			var gap := Chunks._gap(cuts, -lz * 0.5 + 0.3, lz * 0.5 - 0.3)
			if gap.y - gap.x >= half * 2.0:
				var f := _face(sh, 0, lx, lz, h, float(ck.get("lean_y", 1.9)))
				hangs.append(_hang(front, (f[0] as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(0, 0, (gap.x + gap.y) * 0.5)), f[1], f[2], h))
				count.call(front)
		# On its side walls, where the ground beside them is free: the one-off
		# first (a workshop's open bay), then the recipe's two picks.
		var sides: Array = [2, 3] if _i(seed, id + "s") % 2 == 0 else [3, 2]
		var used := {}
		var took := ""
		var picks: Array = [Chunks.pick(rc.get("side", []), {}, i, 25, h), Chunks.pick(rc.get("side2", []), {}, i, 26, h)]
		if once.has("side") and str(out.once) == "":
			picks[0] = str(once.side)
		for k in 2:
			var nm: String = picks[k]
			if nm == "none" or not _fits(Chunks.chunk(nm), sh, h):
				continue
			var ck := Chunks.chunk(nm)
			var why := "no wall"
			for side: int in sides + ([1] if k == 1 else []):
				if used.has(side):
					continue
				var f := _face(sh, side, lx, lz, h, float(ck.get("lean_y", 1.2)))
				if float(ck.get("half", 0.5)) > float(f[1]) * 0.5 + 0.35:
					continue
				var r := foot(xf, f[0], float(ck.get("half", 0.5)), float(ck.get("out", 0.5)))
				if not g.clear(r, [id]):
					why = g.why
					if side == (sides[1] if k == 0 else 1):
						out.blocked.append([id, nm, why])
					continue
				g.taken.append(r)
				used[side] = true
				hangs.append(_hang(nm, f[0], f[1], f[2], h))
				count.call(nm)
				if k == 0:
					took = nm
					if once.has("side") and nm == str(once.side):
						out.once = id
				break
		# On a flat roof (a bare one takes what a side pick brings with it: the stair's terrace).
		if str(sh.get("roof", "")) == "flat":
			var roof := Chunks.pick(rc.get("roof", []), {}, i, 27, h)
			var pair: Dictionary = (rc.get("pairs", {}) as Dictionary).get(took, {})
			if pair.has("roof") and roof == "none":
				roof = str(pair.roof)
			if roof != "none":
				var ins := float(sh.get("roof_in", 0.9))
				hangs.append(_hang(roof, Transform3D(Basis.IDENTITY, Vector3(0, h, 0)), lz * ins, lx * ins, h))
				count.call(roof)
		out.houses[id] = { "xf": xf, "i": i, "look": str(b.look), "h": h, "band": float(sh.get("band", 0.0)), "hangs": hangs }
	_lines(out, rc, houses, shapes, g, seed)
	_stalls(out, rc, lay, g)
	for b in lay.get("boxes", []):
		if str(b.get("look", "")) == "ledge_lookout":
			var fr := frame_of(b)
			var nm := str(rc.get("lookout", all.get("lookout", "lookout")))
			out.loose.append({ "xf": fr[0], "hangs": [_hang(nm, Transform3D.IDENTITY, fr[2], fr[1], fr[3])] })
			count.call(nm)
	return out


## A line of cloths from roof to roof, between two houses that face each other
## across a lane (the recipe's `line`, `line_share` of the pairs, `line_reach`
## m apart at the least and the most).
static func _lines(out: Dictionary, rc: Dictionary, houses: Array, shapes: Dictionary, g: Ground, seed: int) -> void:
	var nm := str(rc.get("line", ""))
	if nm == "":
		return
	var reach: Array = rc.get("line_reach", [2.0, 9.0])
	var share := float(rc.get("line_share", 0.5))
	var used := {}
	for a in houses.size():
		if used.has(a):
			continue
		for b in range(a + 1, houses.size()):
			if used.has(b):
				continue
			var ra := _rect(houses[a])
			var rb := _rect(houses[b])
			var from := Vector2.ZERO
			var dir := Vector2.ZERO
			var gap := 0.0
			for axis in 2:
				var o := 1 - axis
				var lo := maxf(ra.position[o], rb.position[o])
				var hi := minf(ra.end[o], rb.end[o])
				if hi - lo < 1.5:
					continue
				var first := ra.end[axis] <= rb.position[axis]
				gap = (rb.position[axis] - ra.end[axis]) if first else (ra.position[axis] - rb.end[axis])
				if gap < float(reach[0]) or gap > float(reach[1]):
					gap = 0.0
					continue
				from[axis] = ra.end[axis] if first else ra.position[axis]
				from[o] = (lo + hi) * 0.5
				dir[axis] = 1.0 if first else -1.0
				break
			if gap <= 0.0 or float(_i(seed, str(houses[a].id) + str(houses[b].id)) % 1000) / 1000.0 >= share:
				continue
			var span := Rect2(from + dir * 0.2, Vector2.ZERO).expand(from + dir * (gap - 0.2)).grow(0.05)
			if not g.clear(span, [str(houses[a].id), str(houses[b].id)], ["marker", "walk"]):
				continue
			var h := minf(float(houses[a].max[1]), float(houses[b].max[1])) + float(rc.get("line_lift", 0.3))
			var inset := 0.3
			var at := Transform3D(Basis(Vector3.UP, atan2(-dir.y, dir.x)), Vector3(from.x - dir.x * inset, 0, from.y - dir.y * inset))
			out.loose.append({ "xf": Transform3D.IDENTITY, "hangs": [_hang(nm, at, 0.0, 0.0, h, gap + 2.0 * inset)] })
			out.set[nm] = int(out.set.get(nm, 0)) + 1
			used[a] = true
			used[b] = true
			break


## The recipe's porch over every stall that has the room: its posts outside the
## counter's ends, in front of the counter's face and behind its back panel.
static func _stalls(out: Dictionary, rc: Dictionary, lay: Dictionary, g: Ground) -> void:
	var nm := str(rc.get("stall", ""))
	if nm == "":
		return
	var ck := Chunks.chunk(nm)
	var front := float(ck.get("front", 0.8))
	var back := float(ck.get("back", 3.85))
	for b in lay.get("boxes", []):
		if str(b.get("look", "")) != "stall":
			continue
		var fr := frame_of(b)
		var w: float = float(fr[2]) + float(ck.get("wider", 1.0))
		var d := front + back
		var at := Transform3D(Basis.IDENTITY, Vector3((front - back) * 0.5, 0, 0))
		# Its four posts' ground, each on its own.
		var ok := true
		var spots: Array = []
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var p: Vector3 = (fr[0] as Transform3D) * at * Vector3(sx * d * 0.5, 0, sz * w * 0.5)
				var r := Rect2(p.x - 0.3, p.z - 0.3, 0.6, 0.6)
				spots.append(r)
				if ok and not g.clear(r, [], []):
					ok = false
		if not ok:
			out.blocked.append([str(b.id), nm, g.why])
			continue
		g.taken.append_array(spots)
		out.loose.append({ "xf": fr[0], "hangs": [_hang(nm, at, w, d, 0.0)], "stall": str(b.id) })
		out.set[nm] = int(out.set.get(nm, 0)) + 1


## What the place's chunks are painted with: the materials its town already
## wears (the kit's metals, woods and lights, the clutter's stone and green,
## the place's trim, roof and the two cloths of its palette). `wall`: the
## place's plain stone, for what stands on its own.
static func paints(kit, mats: LookMaterials, pal: Dictionary, wall: Material, roof: Material) -> Dictionary:
	var cloths: Array = pal.get("cloth", ["#c46a4a", "#d9c7a0"])
	var cloth := mats.cloth(Color(str(cloths[0])))
	var cloth2 := mats.cloth(Color(str(cloths[1 % cloths.size()])))
	var stone := mats.flat(Dressing.c("market", "stone", "#9a8a72"), 0.95)
	var trim := mats.flat(Color(str(pal.get("trim", "#8a6a44"))), 0.8)
	var look_pal := { "trims": [stone], "metal": kit.metal, "glass": mats.flat(Color("#1c2226"), 0.2),
		"plant": mats.flat(Dressing.c("market", "herb", "#6b7a3a"), 0.9), "letters": kit.seam, "shutters": [kit.crate_woods[2], roof] }
	var s := { "trim": trim, "trim2": kit.trim, "shutter_m": kit.crate_woods[2], "board": kit.crate_woods[0],
		"cloth": cloth, "cloth2": cloth2, "bulb": kit.window_glow }
	return { "pal": look_pal, "s": s, "wall": wall, "door": kit.panel, "i": 0 }


## Hang the place's plan (kit: the town's building kit, a SettleKit). Returns
## the plan, with `pieces`: how many pieces it queued.
static func dress(kit, mats: LookMaterials, pal: Dictionary, lay: Dictionary, name: String, seed: int, wall: Material, roof: Material) -> Dictionary:
	var p := plan(lay, name, seed)
	var c := paints(kit, mats, pal, wall, roof)
	var n := 0
	var by_id := {}
	for b in lay.get("boxes", []):
		by_id[str(b.id)] = b
	for id in p.houses:
		var e: Dictionary = p.houses[id]
		if (e.hangs as Array).is_empty():
			continue
		kit._xf = e.xf
		c["wall"] = kit._plaster(by_id[id], float(e.band) if float(e.band) > 0.0 else float(e.h) - 0.5)
		c["i"] = int(e.i)
		for hg: Dictionary in e.hangs:
			n += Chunks.hang(kit, c, hg.chunk, hg.at, hg.w, hg.d, hg.h, hg.l)
	c["wall"] = wall
	c["i"] = seed
	for e: Dictionary in p.loose:
		kit._xf = e.xf
		for hg: Dictionary in e.hangs:
			n += Chunks.hang(kit, c, hg.chunk, hg.at, hg.w, hg.d, hg.h, hg.l)
	kit._xf = Transform3D.IDENTITY
	p["pieces"] = n
	return p
