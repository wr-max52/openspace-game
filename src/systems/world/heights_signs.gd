extends RefCounted
## The Red City's signs (issue #1263, epic #1250): signs follow the life. Every
## building has a bustle from 0 to 1 (how close it is to an artery: the wall
## street, an avenue, a square, a landing field, a ramp's foot, a lift, a
## walk-in door), and the share of its signs scales with it, so the arteries
## are loud and the lanes behind them quiet.
##
## The signs are chunks (HeightsChunks, content/look/heights_chunks.json: a
## painted wall sign, a gable-end advert, a neon board, a plate sign, blades,
## a banner on a pole, roof letters, pennants, a lit arrow). Which of them a
## district hangs, how often, and every number of the bustle are the `signs`
## block of that file. Nothing here makes a material: a sign is painted from
## its building's own palette (paint_x), so a wedge stays a mesh a material.
##
##   bustle        quarter (a top's rows) and shelf (a rock's shelves)
##   block_plan    which signs a block carries and where, with nothing built
##   hang          the plan through the chunk kit (far: only what reads far off)
##   walk_in       the signs beside a walk-in's open front

const Chunks := preload("res://src/systems/world/heights_chunks.gd")

## Off: the city's signs as they were before this issue (a probe's before).
static var off := false

const ORDER := ["front", "blade", "beside", "end", "roof", "street"]


static func cfg() -> Dictionary:
	return Chunks.data().get("signs", {})


## 0 to 1, the same every run for the same three numbers.
static func _h(a: int, b: int, c: int) -> float:
	return float(absi(hash([a, b, c, 613])) % 10007) / 10007.0


## How much of a slot's share a building of bustle `b` keeps (the `curve`).
static func scale(b: float) -> float:
	var cv: Dictionary = cfg().get("curve", {})
	return lerpf(float(cv.get("quiet", 0.1)), 1.0, pow(clampf(b, 0.0, 1.0), float(cv.get("power", 1.0))))


static func _fall(d: float, reach: float) -> float:
	return clampf(1.0 - maxf(d, 0.0) / maxf(reach, 0.1), 0.0, 1.0)


static func _rect_dist(r: Rect2, p: Vector2) -> float:
	return Vector2(maxf(maxf(r.position.x - p.x, p.x - r.end.x), 0.0), maxf(maxf(r.position.y - p.y, p.y - r.end.y), 0.0)).length()


## Which way a centre's quarter signs (`quarter_way`, by the centre's id).
static func quarter_way(q: Dictionary) -> String:
	var qw: Dictionary = cfg().get("quarter_way", {})
	return str(qw.get(str(q.get("id", "")), qw.get("", "stone")))


## Which of the kinds (food, gear, cloth, speeders) building `i` is, by turn.
static func kind_of(i: int) -> int:
	return absi(hash([i, 97])) % maxi(1, (cfg().get("kinds", []) as Array).size())


## The kind a stall's wares are (`wares`), -1 when the list does not say.
static func kind_of_wares(wares: String) -> int:
	return (cfg().get("kinds", []) as Array).find(str((cfg().get("wares", {}) as Dictionary).get(wares, "")))


## The kind of a walk-in (HeightsPlans' `room`, in quarter `q`): its stall's
## wares, the same across the city; block `i`'s own turn when they do not say.
static func kind_of_room(q: Dictionary, room: Dictionary, i: int) -> int:
	for sq: Dictionary in q.get("squares", []):
		if str(sq.id) != str(room.get("square", "")):
			continue
		var list: Array = (sq.cfg as Dictionary).get("stalls", [])
		var st := int(room.get("stall", -1))
		if st >= 0 and st < list.size():
			var k := kind_of_wares(str((list[st] as Dictionary).get("wares", "")))
			if k >= 0:
				return k
	return kind_of(i)


# ---------------------------------------------------------------- bustle

## A building of a top's quarter (HeightsCity.quarter): middle `p`, `dp` deep
## along `u` and `w` wide, in row `row` (0: on the wall street), built in frame
## `bx` of the top's. `street`: the wall street's width, `ave_half`: half an
## avenue's. { b, open: which of its end walls (its own z, 1 or -1) stands on
## an avenue or a square, 0 for neither }.
static func quarter(q: Dictionary, p: Vector2, u: Vector2, dp: float, w: float, row: int, bx: Transform3D,
		street: float, ave_half: float, walk_in := false) -> Dictionary:
	var bc: Dictionary = cfg().bustle
	var reach := float(bc.reach_m)
	var open_m := float(bc.open_m)
	var b := float(bc.wall_street) if row == 0 else float(bc.lane)
	var t := u.orthogonal()
	var zl := Vector2(bx.basis.z.x, bx.basis.z.z)
	var open := 0.0
	for g in q.get("gates", []):
		var v: Vector2 = p - (g[0] as Vector2)
		var gd: Vector2 = g[1]
		if v.dot(gd) <= -street:
			continue
		var perp := gd.orthogonal()
		var d := absf(v.dot(perp)) - ave_half - absf(perp.dot(u)) * dp * 0.5 - absf(perp.dot(t)) * w * 0.5
		b = maxf(b, float(bc.avenue) * _fall(d, reach))
		var toward := -perp * signf(v.dot(perp))
		if d < open_m and absf(zl.dot(toward)) > 0.7:
			open = signf(zl.dot(toward))
	for sq: Dictionary in q.get("squares", []):
		var r: Rect2 = sq.rect
		var near := Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y))
		var dir := near - p
		if dir.length() < 0.01:
			continue
		var n := dir.normalized()
		var d := dir.length() - absf(n.dot(u)) * dp * 0.5 - absf(n.dot(t)) * w * 0.5
		b = maxf(b, float(bc.landing if str(sq.kind) == "landing" else bc.square) * _fall(d, reach))
		if d < open_m and absf(zl.dot(n)) > 0.7:
			open = signf(zl.dot(n))
	if walk_in:
		b = maxf(b, float(bc.walk_in))
	return { "b": clampf(b, 0.0, 1.0), "open": open }


## A block on a rock's shelf (HeightsCity.dress_centre) at angle `ac`, `half`
## its half angle, `r` metres from the tier's middle. `ramps`: the arcs
## ([angle, half]) where a way crosses the shelf (a ramp's foot), `lifts`: the
## arcs of the lifts' landings. `open_street`: its door is on the shelf's
## street (false: a lower row stands before it, so it looks onto an alley).
static func shelf(way: String, ac: float, half: float, r: float, ramps: Array, lifts: Array, open_street: bool) -> Dictionary:
	var bc: Dictionary = cfg().bustle
	var b := float((bc.shelf as Dictionary).get(way, 0.25))
	var reach := float(bc.shelf_reach_m)
	var open := 0.0
	for kind in 2:
		for arc in (ramps if kind == 0 else lifts):
			var diff := angle_difference(ac, float(arc[0]))
			var d := (absf(diff) - float(arc[1]) - half) * r
			b = maxf(b, float(bc.ramp if kind == 0 else bc.lift) * _fall(d, reach))
			# (Its end wall towards a ramp's foot stands in the open.)
			if kind == 0 and d < float(bc.open_m):
				open = signf(diff)
	if not open_street:
		b *= float(bc.behind_x)
	return { "b": clampf(b, 0.0, 1.0), "open": open }


# ---------------------------------------------------------------- a block's signs

## The signs block `i` carries, with nothing built: [{ chunk, slot, side (a
## face of the block as Chunks.face_of, -1 its roof), z (along that face), and
## the chunk's own w, h, l where it needs them }]. `way`: its district's way of
## signing (`ways`), `b`: its bustle, `dz`: where its door stands on its front.
## `o`: { open (its open end wall, 0: none), across (m of street before it to
## where a pole can stand, 0: none), lane (the lane before it, 0: none), noir,
## plaza, stack, rib (ribs between its window columns), vent (the end wall a
## vent is on, 0: none), n (its window columns) }.
static func block_plan(way: String, i: int, lx: float, lz: float, h: float, dz: float, b: float, o := {}) -> Array:
	var sg := cfg()
	var wc: Dictionary = (sg.get("ways", {}) as Dictionary).get(way, {})
	var out: Array = []
	if wc.is_empty():
		return out
	var sc := scale(b)
	var loud := b >= float(sg.bustle.artery_from)
	var slots: Dictionary = wc.get("slots", {})
	for k in ORDER.size():
		var slot: String = ORDER[k]
		if not slots.has(slot):
			continue
		var sd: Dictionary = slots[slot]
		if _h(i, k, 1) >= float(sd.share) * sc:
			continue
		var nm := Chunks.pick(sd.loud if loud and sd.has("loud") else sd.pick, {}, i, 40 + k, h)
		if nm == "none":
			continue
		var e := _place(slot, nm, i, lx, lz, h, dz, o)
		if not e.is_empty():
			out.append(e)
	return out


static func _place(slot: String, nm: String, i: int, lx: float, lz: float, h: float, dz: float, o: Dictionary) -> Dictionary:
	var sg := cfg()
	var noir := bool(o.get("noir", false))
	var e := { "chunk": nm, "slot": slot, "side": 0, "z": 0.0 }
	match slot:
		"front":
			var lim := lz * 0.5 - float(Chunks.chunk(nm).get("half", 1.5)) - 0.5
			if lim < 0.0:
				return {}
			e.z = clampf(dz, -lim, lim)
		"blade":
			if lz < 5.0:
				return {}
			e.z = blade_side(i, dz, noir) * (lz * 0.5 - 0.2)
		"beside":
			# A banner hangs between two window columns, clear of the door's.
			var n := int(o.get("n", maxi(1, int(lz / 3.6))))
			if n < 2 or bool(o.get("rib", false)):
				return {}
			var col := lz / float(n)
			e.z = col - lz * 0.5
			if absf(float(e.z) - dz) < 1.2:
				e.z = float(n - 1) * col - lz * 0.5
				if absf(float(e.z) - dz) < 1.2:
					return {}
			e["h"] = minf(h - 1.2, float(sg.banner_top_m))
		"end":
			var gb: Dictionary = sg.gable
			var open := float(o.get("open", 0.0))
			if open == 0.0 or h < float(gb.min_h) or lx < float(gb.noir_depth if noir else gb.depth) or float(o.get("vent", 0.0)) == open:
				return {}
			e.side = 2 if open > 0.0 else 3
			# (A noir block's pipes run up the back of its end walls: the advert
			# stands towards the front, clear of them.)
			var cx := lx * float(gb.noir_fwd) if noir else 0.0
			e.z = -cx if open > 0.0 else cx
			e["h"] = clampf(snappedf(h * float(gb.at), 0.1), float(gb.low_m), h - float(gb.under_roof_m))
		"roof":
			var rf: Dictionary = sg.roof
			if bool(o.get("plaza", false)) or bool(o.get("stack", false)) or lz < float(rf.min_w) or lx < float(rf.noir_depth if noir else rf.depth):
				return {}
			e.side = -1
		"street":
			var across := float(o.get("across", 0.0))
			var lane := float(o.get("lane", 0.0))
			e.z = dz
			if across >= float(sg.street.min_m) and across <= float(sg.street.max_m):
				e["l"] = across
			elif lane > 0.0 and across <= 0.0:
				e.chunk = str(sg.street.lane)
				e["l"] = lane
				e["h"] = float(sg.street.lane_h)
			else:
				return {}
	return e


## Which end of its front a block's blade hangs at (its own z, 1 or -1): the
## end away from a stone block's door, by a hash on a noir one (its fire escape
## takes the other end).
static func blade_side(i: int, dz: float, noir: bool) -> float:
	if noir:
		return 1.0 if _h(i, 7, 2) < 0.5 else -1.0
	return -1.0 if dz > 0.0 else 1.0


## Where a plan's blade hangs along the front (0: it has none).
static func blade_z(plan: Array) -> float:
	for e: Dictionary in plan:
		if str(e.slot) == "blade":
			return float(e.z)
	return 0.0


static func has(plan: Array, slot: String) -> bool:
	return plan.any(func(e): return str(e.slot) == slot)


# ---------------------------------------------------------------- painting and hanging

static func _ref(kit, pal: Dictionary, ref: String, walls: Array) -> Material:
	var parts := ref.split(":")
	var k := int(parts[1]) if parts.size() > 1 else 0
	match parts[0]:
		"cloth": return (pal.cloth as Array)[k % (pal.cloth as Array).size()]
		"neon":
			var ns: Array = pal.neons
			return ns[k % ns.size()] if not ns.is_empty() else (pal.bulbs as Array)[0]
		"bulb": return (pal.bulbs as Array)[k % (pal.bulbs as Array).size()]
		"board": return (pal.boards as Array)[k % (pal.boards as Array).size()]
		"letters": return pal.letters
		"trim": return pal.trim
		"lit": return kit.window_glow
		"door_glow": return kit.door_glow
		"wall2": return walls[0] if walls.size() > 0 else pal.metal
		"wall3": return walls[1] if walls.size() > 1 else pal.letters
	return pal.metal


## What a building's sign chunks are painted with over its own paints
## (Chunks.paints' `x`): the kind's paint and glow, and the way's own picks
## (`x`), every one a material its look's palette already has. `walls`: two
## more of its look's wall paints (a gable advert is painted in them, near and
## far). `kind`: which of the kinds it is.
static func paint_x(kit, pal: Dictionary, way: String, kind: int, walls: Array = []) -> Dictionary:
	var wc: Dictionary = (cfg().get("ways", {}) as Dictionary).get(way, {})
	var x := {}
	if wc.is_empty():
		return x
	var paint: Array = wc.paint
	var gl: Array = wc.glow
	x["kind"] = _ref(kit, pal, str(paint[absi(kind) % paint.size()]), walls)
	x["kind_glow"] = _ref(kit, pal, str(gl[absi(kind) % gl.size()]), walls)
	var own: Dictionary = wc.get("x", {})
	for key in own:
		var ref := str(own[key])
		x[key] = x[ref] if x.has(ref) else _ref(kit, pal, ref, walls)
	return x


## Hang a block's sign plan (block_plan) in the kit's frame (the block's own):
## `c` its paints with paint_x in them. `far`: only the slots that read from far
## off (`far`), each in its plain version. How many pieces it queued.
static func hang(kit, c: Dictionary, plan: Array, lx: float, lz: float, h: float, far := false) -> int:
	var n := 0
	var far_slots: Array = cfg().get("far", [])
	for e: Dictionary in plan:
		var nm := str(e.chunk)
		if far:
			if not far_slots.has(str(e.slot)):
				continue
			nm = str(Chunks.chunk(nm).get("far", nm))
		if int(e.side) < 0:
			n += Chunks.hang(kit, c, nm, Transform3D(Basis.IDENTITY, Vector3(0, h, 0)), lz, lx, h)
			continue
		var f: Array = Chunks.face_of(int(e.side), lx, lz)
		n += Chunks.hang(kit, c, nm, (f[0] as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(0, 0, float(e.z))),
			float(e.get("w", f[1])), float(f[2]), float(e.get("h", h)), float(e.get("l", 0.0)))
	return n


## The signs of a walk-in (`walkin`): on the wall its open front is in (`face`:
## that wall's frame at the opening's middle, `wall_w` wide, `wide` the
## opening), a blade at one end of the wall you can read from along the street
## and a lit arrow beside the opening, or a banner on a pole where the wall has
## no room for the arrow. The sign over the door is the plan's own front
## recipe's (`over`: the shop's sign board, its glyphs in the kind's paint
## through paint_x's `letters`). Returns what marks it: { over, blade, beside }.
static func walk_in(kit, c: Dictionary, face: Transform3D, wall_w: float, wide: float, h: float, recipe := "shop") -> Dictionary:
	var wi: Dictionary = cfg().get("walkin", {})
	var out := { "over": "", "blade": "", "beside": "" }
	for e: Array in Chunks.recipe(recipe).get("front", []):
		if str(Chunks.chunk(str(e[0])).get("sign", "")) == "front":
			out.over = str(e[0])
	var edge := wall_w * 0.5
	var blade := str(wi.get("blade", "sign_blade"))
	if h >= float(Chunks.chunk(blade).get("need_h", 0.0)):
		Chunks.hang(kit, c, blade, face * Transform3D(Basis.IDENTITY, Vector3(0, 0, edge - 0.2)), wall_w, 0.0, h)
		out.blade = blade
	var arrow := str(wi.get("arrow", "sign_arrow"))
	var banner := str(wi.get("banner", "sign_banner"))
	var az := wide * 0.5 + float(wi.get("arrow_off_m", 0.55))
	if az <= edge - float(wi.get("arrow_edge_m", 0.6)) and h >= float(Chunks.chunk(arrow).get("need_h", 0.0)):
		Chunks.hang(kit, c, arrow, face * Transform3D(Basis.IDENTITY, Vector3(0, 0, -az)), wall_w, 0.0, h)
		out.beside = arrow
	elif h >= float(Chunks.chunk(banner).get("need_h", 0.0)):
		Chunks.hang(kit, c, banner, face * Transform3D(Basis.IDENTITY, Vector3(0, 0, -(edge - float(wi.get("banner_edge_m", 0.5))))),
			wall_w, 0.0, minf(h - 1.2, float(cfg().banner_top_m)))
		out.beside = banner
	return out


# ---------------------------------------------------------------- checks

## How many of a home's chunks (Chunks.home_plan's `set`) are signs.
static func count_home(plan: Dictionary) -> int:
	var n := 0
	for nm in plan.get("set", []):
		if Chunks.chunk(str(nm)).has("sign"):
			n += 1
	return n


## The lowest point of what chunk `nm` holds out over the street (a piece that
## reaches more than `proud_m` out from the wall), with the face's sizes
## `w`, `d`, `h`, `l`: INF when nothing of it does.
static func low_point(nm: String, w := 8.0, d := 8.0, h := 9.0, l := 6.0) -> float:
	var env := PackedFloat32Array([1.0, w, d, h, l])
	var proud := float(cfg().get("proud_m", 0.3))
	var low := INF
	for q: Dictionary in Chunks._pieces(nm):
		if q.has("cyl"):
			continue
		var at: Array = q.at
		var sz: Array = q.size
		var reach := Chunks._val(at[2], env) + Chunks._val(sz[2], env) * 0.5
		if str(q.axis) != "y" or float(q.yaw) != 0.0:
			reach = Chunks._val(at[2], env) + maxf(Chunks._val(sz[2], env), Chunks._val(sz[0], env)) * 0.5
		if reach <= proud:
			continue
		# (A post that stands on the street is not hung over it.)
		var bottom := Chunks._val(at[1], env) - Chunks._val(sz[1], env) * 0.5
		if bottom < 0.3:
			continue
		low = minf(low, bottom)
	return low
