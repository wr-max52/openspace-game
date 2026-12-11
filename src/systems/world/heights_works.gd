extends RefCounted
## Issue #1257 (epic #1250): the works district of the Red City (Sootwell
## Foundry, Kiln Stair). A works block keeps its plot, its height and
## everything over its first storey; this gives it one of four ground floors,
## pipes with a logic, something on its roof, and one gantry walk a centre.
## All of it is chunks (HeightsChunks) and boxes through the town building kit
## in the look's own materials; the recipe is content/look/heights_chunks.json
## `recipes.works`, the gantry's numbers heights_city.json `districts.works.gantry`.
##
##   plan     what a block's ground floor is, with nothing built: a roller door
##            and a side door, a loading dock with a stair, a blank plate wall
##            with risers and a vent bank, or an open workshop bay (about one
##            block in eight)
##   body     a bay block's body: the storeys over the bay in one box, the
##            ground floor in four round the bay (its three walls and its
##            lintel), a collider each, so you walk in
##   dress    the ground floor's chunks, the hazard stripe along the foot, the
##            riser, header and returns, the roof's tank farm or crane
##   window   a grille or a vent on a window over the ground floor
##   drop     the pipe from a header's return to a pipe bridge
##   gantry_plan, gantry_build   the gantry walk: a deck along the fronts of
##            four or five neighbouring blocks at the first floor, a span over
##            each gap, a rail, a stair down to the street at one end
##
## The frames are HeightsCity.block's: +X a block's street side, +Z along its
## front, the origin under its middle.
##
## (HeightsCity is loaded here, not preloaded: it preloads this.)

const Chunks := preload("res://src/systems/world/heights_chunks.gd")

static var off := false                          ## probes: the works as it was, for a before and after
static var site := { "k": 0, "free": 99.0 }      ## where the block being built stands (dress_centre sets it): its shelf (-1: the foot row) and the street before it
static var _city = null


static func city():
	if _city == null:
		_city = load("res://src/systems/world/heights_city.gd")
	return _city


## 0 to 1, the same every run for the same three numbers (HeightsCity._h's).
static func _h(a: int, b: int, c: int) -> float:
	return float(absi(hash([a, b, c])) % 10007) / 10007.0


## A recipe's number: plain, or a sum of w (the front's width), d (the block's
## depth) and h (its height), as a chunk's.
static func _num(v, lz: float, lx: float, h: float) -> float:
	return Chunks._val(Chunks._coef(v), PackedFloat32Array([1.0, lz, lx, h, 0.0]))


# ---------------------------------------------------------------- the plan

## What block `i`'s ground floor is ({}: the look has no recipe, so the block
## is built as it always was). `nr`: its look (HeightsCity.look_of), `lx` deep,
## `lz` wide, `h` tall, `fl` a storey.
## { kind (roller, dock, plate, bay), recipe, front: [[chunk, z, y]], dz and
## door_half (the stretch of its front that must stay clear: its doors, its
## dock or its bay), roof ("" or a chunk) and roof_z, bay: { z, w, d, clear },
## inside (the chunk at the bay's back wall) }.
static func plan(nr: Dictionary, lx: float, lz: float, h: float, fl: float, i: int, plaza := false) -> Dictionary:
	var rid := str(nr.get("recipe", ""))
	if off or rid == "":
		return {}
	var rc := Chunks.recipe(rid)
	if rc.is_empty():
		return {}
	var free := float(site.get("free", 99.0))
	var level := int(site.get("k", 0)) >= 0
	var furnace := nr.has("furnace_share") and _h(i, 23, 0) < float(nr.furnace_share)
	var bay: Dictionary = rc.get("bay", {})
	var kind := ""
	if furnace:
		kind = "plate"
	elif level and not bay.is_empty() and lz >= float(bay.min_w) and lx >= float(bay.d) + 2.0 and h >= fl * 2.0 - 0.01 \
			and _h(i, 31, 7) < float(bay.share):
		kind = "bay"
	else:
		kind = Chunks.pick(rc.get("ground", [["plate", 1]]), {}, i, 32)
		if float((rc.get(kind, {}) as Dictionary).get("need_free", 0.0)) > free:
			kind = str(rc.get("narrow", "plate"))
	var own: Dictionary = rc.get(kind, {})
	var out := { "kind": kind, "recipe": rid, "front": [], "dz": 0.0, "door_half": 0.0, "roof": "", "roof_z": 0.0 }
	var lo := INF
	var hi := -INF
	var any_lo := INF
	var any_hi := -INF
	if kind == "bay":
		var bw := float(bay.w)
		var room := maxf(lz * 0.5 - bw * 0.5 - float(bay.get("side", 1.0)), 0.0)
		var bz := clampf(snappedf(_num(bay.get("z", 0.0), lz, lx, h), 0.1), -room, room)
		out["bay"] = { "z": bz, "w": bw, "d": float(bay.d), "clear": minf(float(bay.clear), fl - 0.3) }
		out["inside"] = Chunks.pick(bay.get("inside", []), {}, i, 33)
		lo = bz - bw * 0.5
		hi = bz + bw * 0.5
	else:
		for e: Array in own.get("front", []):
			if e.size() > 3 and lz < float(e[3]):
				continue
			var nm := str(e[0])
			var z := snappedf(_num(e[1], lz, lx, h), 0.05)
			(out.front as Array).append([nm, z, float(e[2])])
			var ch := Chunks.chunk(nm)
			var half := float(ch.get("half", 0.5))
			any_lo = minf(any_lo, z - half)
			any_hi = maxf(any_hi, z + half)
			if str(ch.get("slot", "")) == "door" or str(ch.get("slot", "")) == "ground":
				lo = minf(lo, z - half)
				hi = maxf(hi, z + half)
	if hi < lo:
		lo = any_lo
		hi = any_hi
	if hi >= lo:
		out["dz"] = (lo + hi) * 0.5
		out["door_half"] = (hi - lo) * 0.5
	# The roof: the kind's own piece (a crane over a dock), or one of the
	# recipe's where the block has no tank and no stack.
	if not plaza:
		if own.has("roof"):
			out["roof"] = str(own.roof)
			out["roof_z"] = snappedf(_num(own.get("roof_at", 0.0), lz, lx, h), 0.05)
		elif not (nr.has("stack_share") and _h(i, 20, 0) < float(nr.stack_share)) and not _h(i, 10, 0) < float(nr.get("tank_share", 0.0)):
			var rf := Chunks.pick(rc.get("roof", []), {}, i, 34)
			out["roof"] = "" if rf == "none" else rf
	return out


## What of a bay block is solid, in the block's own frame: [[Transform3D,
## size]]. The first is its body over the ground floor (the bay's ceiling is
## the lintel under it); then the ground floor left of the bay, right of it
## and behind it, and the lintel over it.
static func solids(wk: Dictionary, lx: float, lz: float, h: float, fl: float) -> Array:
	var b: Dictionary = wk.bay
	var z0 := float(b.z) - float(b.w) * 0.5
	var z1 := float(b.z) + float(b.w) * 0.5
	var d := float(b.d)
	var clear := float(b.clear)
	return [
		[Transform3D(Basis.IDENTITY, Vector3(0, fl + (h - fl) * 0.5, 0)), Vector3(lx, h - fl, lz)],
		[Transform3D(Basis.IDENTITY, Vector3(0, fl * 0.5, (z0 - lz * 0.5) * 0.5)), Vector3(lx, fl, z0 + lz * 0.5)],
		[Transform3D(Basis.IDENTITY, Vector3(0, fl * 0.5, (z1 + lz * 0.5) * 0.5)), Vector3(lx, fl, lz * 0.5 - z1)],
		[Transform3D(Basis.IDENTITY, Vector3(-d * 0.5, fl * 0.5, float(b.z))), Vector3(lx - d, fl, float(b.w))],
		[Transform3D(Basis.IDENTITY, Vector3(lx * 0.5 - d * 0.5, (clear + fl) * 0.5, float(b.z))), Vector3(d, fl - clear, float(b.w))],
	]


## A bay block's body in frame `at` (kit._xf is `at`): the storeys over the bay
## in `wall`, the ground floor round it in `base`, a collider each.
static func body(kit, at: Transform3D, wk: Dictionary, base: Material, wall: Material, lx: float, lz: float, h: float, fl: float) -> void:
	var list := solids(wk, lx, lz, h, fl)
	for k in list.size():
		var size: Vector3 = list[k][1]
		var xf: Transform3D = list[k][0]
		kit.part(kit.box(snappedf(size.x, 0.01), snappedf(size.y, 0.01), snappedf(size.z, 0.01)), wall if k == 0 else base, xf.origin)
		kit.add_collider(at * xf, size)


## The ship's ground: a bay block is hollow there too. `boxes`' last entry is
## the block's one box (dress_centre just added it); a bay block's is split.
static func hollow(boxes: Array, wk: Dictionary, bx: Transform3D, lx: float, lz: float, h: float, fl: float) -> void:
	if not wk.has("bay"):
		return
	boxes.pop_back()
	for sb in solids(wk, lx, lz, h, fl):
		boxes.append([bx * (sb[0] as Transform3D), sb[1]])


## What a block's front says of its ground floor, for the street scenes
## (StreetScenes.plan_shelves) and the gantry (gantry_plan): `more` as given,
## its clear stretch over door_z, and its bay.
static func note_front(f: Dictionary, wk: Dictionary, more: Dictionary) -> void:
	f.merge(more, true)
	if wk.is_empty():
		return
	f["works"] = str(wk.kind)
	f["door_z"] = float(wk.dz)
	f["door_half"] = float(wk.door_half)
	if wk.has("bay"):
		var bay: Dictionary = Chunks.recipe(str(wk.recipe)).bay
		var inside := str(wk.inside)
		f["bay"] = { "z": float(wk.bay.z), "w": float(wk.bay.w), "d": float(wk.bay.d), "clear": float(wk.bay.clear), "inside": inside,
			"scene": str((bay.get("scene", {}) as Dictionary).get(inside, "")), "stand": (bay.get("stand", {}) as Dictionary).get(inside, [0.0, 1.5]) }


# ---------------------------------------------------------------- dressing

## The ground floor, the pipes and the roof of a works block (kit._xf: its
## frame). `c`: its paints (HeightsCity.works_paints). `roof_clear`: nothing of
## the facade's stands at the roof's front edge (a roof sign), so a crane may.
static func dress(kit, c: Dictionary, wk: Dictionary, lx: float, lz: float, h: float, fl: float, roof_clear: bool) -> void:
	var rc := Chunks.recipe(str(wk.recipe))
	var front: Transform3D = Chunks.face_of(0, lx, lz)[0]
	var foot := str(rc.get("foot", ""))
	if wk.has("bay"):
		var b: Dictionary = wk.bay
		var bz := float(b.z)
		var bw := float(b.w)
		var bd := float(b.d)
		var bay: Dictionary = rc.bay
		# The stripe along the foot stops at the opening.
		if foot != "":
			for seg: Array in [[-lz * 0.5, bz - bw * 0.5], [bz + bw * 0.5, lz * 0.5]]:
				Chunks.hang(kit, c, foot, front * Transform3D(Basis.IDENTITY, Vector3(0, 0, (float(seg[0]) + float(seg[1])) * 0.5)),
					float(seg[1]) - float(seg[0]), lx, h)
		if bay.has("front"):
			Chunks.hang(kit, c, str(bay.front), front * Transform3D(Basis.IDENTITY, Vector3(0, 0, bz)), bw, bd, float(b.clear))
		if str(wk.inside) != "none":
			Chunks.hang(kit, c, str(wk.inside), Transform3D(Basis.IDENTITY, Vector3(lx * 0.5 - bd, 0, bz)), bw, bd, float(b.clear))
		# Its floor: a plate 4 cm over the street, wall to wall.
		kit.part(kit.box(snappedf(bd, 0.01), 0.04, snappedf(bw, 0.01)), (c.own as Dictionary).get("deck", c.wall), Vector3(lx * 0.5 - bd * 0.5, 0.02, bz))
	else:
		if foot != "":
			Chunks.hang(kit, c, foot, front, lz, lx, h)
		for e: Array in wk.front:
			Chunks.hang(kit, c, str(e[0]), front * Transform3D(Basis.IDENTITY, Vector3(0, float(e[2]), float(e[1]))), lz, lx, h)
	if rc.has("pipes") and h >= fl * 2.0 - 0.01:
		Chunks.hang(kit, c, str(rc.pipes), front, lz, lx, h)
	var roof := str(wk.roof)
	if roof != "" and (roof_clear or not (rc.get(str(wk.kind), {}) as Dictionary).has("roof")):
		Chunks.hang(kit, c, roof, Transform3D(Basis.IDENTITY, Vector3(0, h, float(wk.roof_z))), lz, lx, h)


## A window over the ground floor (`x`: the front's face, `wy` and `z` the
## window's middle): a grille, a vent or nothing, by the recipe's `window`.
static func window(kit, c: Dictionary, wk: Dictionary, x: float, wy: float, z: float, storey: int, col: int) -> void:
	var nm := Chunks.pick(Chunks.recipe(str(wk.recipe)).get("window", []), {}, int(c.i), 40 + storey * 16 + col)
	if nm != "none":
		Chunks.hang(kit, c, nm, Transform3D(Basis.IDENTITY, Vector3(x, wy, z)))


## The pipe on a block's end wall (`side`: its +Z or -Z end; kit frame `at`)
## from its header's return, under its roof at `h`, to the pipe bridge that
## lands there at `y_bridge` (both in the block's own frame).
static func drop(kit, at: Transform3D, lz: float, h: float, y_bridge: float, side: float) -> void:
	var y0 := minf(y_bridge, h - 0.9)
	var y1 := maxf(y_bridge, h - 0.9)
	kit._xf = at
	kit.part(kit.box(0.2, snappedf(y1 - y0 + 0.2, 0.05), 0.2), kit.metal, Vector3(-0.3, (y0 + y1) * 0.5, side * (lz * 0.5 + 0.34)))


# ---------------------------------------------------------------- the gantry

## A centre's gantry walks (none, or one): on its widest shelf with room, along
## the fronts of the first run of neighbouring blocks that takes one. `fronts`:
## dress_centre's, with note_front's keys (row, a, half, room, h, style,
## joined, gap); `y_of`: a shelf's height by its number; `towers`: Heights'
## { xf, w, h } in the rock's frame. Everything is in the rock's frame.
## [{ k, y (the shelf), top (the deck), width, i, style, segs: [{ xf (the
## block's frame), x0 (the deck's inner edge), z0, z1, rails: [[z, z]] }],
## links: [{ p0, p1 }] (a span's ends on the deck's middle line, at `top`),
## step (how much lower a span lies), ends: [[seg, side]] (the walk's two open
## ends), stair: { xf, x (its middle), s (the way it comes down: -1 or 1 along
## the block's z), z_end, z_top, z_bot, w, landing } }].
static func gantry_plan(tiers: Array, fronts: Array, keep, towers: Array, fl: float) -> Array:
	if off:
		return []
	var c = city()
	var by_k := {}
	for f: Dictionary in fronts:
		if int(f.get("row", -1)) != 0:
			continue
		if not by_k.has(int(f.k)):
			by_k[int(f.k)] = []
		(by_k[int(f.k)] as Array).append(f)
	var order: Array = []
	for k in by_k:
		var fs: Array = by_k[k]
		var cfg: Dictionary = c.look_of(str(fs[0].style)).get("gantry", {}) if c.is_noir(str(fs[0].style)) else {}
		if cfg.is_empty():
			continue
		var sum := 0.0
		for f in fs:
			sum += float(f.room)
		order.append([sum / float(fs.size()), k, cfg])
	order.sort_custom(func(a, b): return a[0] > b[0] if a[0] != b[0] else a[1] < b[1])
	for o in order:
		var g := _gantry_on(int(o[1]), by_k[o[1]], o[2], float(tiers[int(o[1])].top), keep, towers, fl)
		if not g.is_empty():
			return [g]
	return []


static func _gantry_on(k: int, fs: Array, cfg: Dictionary, y: float, keep, towers: Array, fl: float) -> Dictionary:
	var need := float(cfg.off) + float(cfg.width) + float(cfg.pass_m)
	var least := int(cfg.blocks[0])
	var most := int(cfg.blocks[1])
	for s in fs.size():
		for n in range(most, least - 1, -1):
			if s + n > fs.size():
				continue
			var ok := true
			for j in n:
				var f: Dictionary = fs[s + j]
				if bool(f.land) or float(f.free) < need or float(f.h) < fl * 2.0 - 0.01 or (j > 0 and not bool(f.joined)):
					ok = false
					break
			if not ok:
				continue
			for at_end in [false, true]:
				var g := _gantry_of(fs.slice(s, s + n), at_end, cfg, k, y, keep, towers, fl)
				if not g.is_empty():
					return g
	return {}


static func _gantry_of(run: Array, at_end: bool, cfg: Dictionary, k: int, y: float, keep, towers: Array, fl: float) -> Dictionary:
	var c = city()
	var w := float(cfg.width)
	var off_m := float(cfg.off)
	var sw := float(cfg.stair_w)
	var landing := float(cfg.landing)
	var top_l := fl + float(cfg.lift)
	var run_m := top_l / tan(deg_to_rad(float(cfg.stair_pitch_deg)))
	var sf: Dictionary = run[run.size() - 1] if at_end else run[0]
	var s := 1.0 if at_end else -1.0
	if bool(sf.get("gap", false)) or float(sf.free) < off_m + w + sw + float(cfg.pass_m) or float(sf.lz) < landing + run_m + 0.6:
		return {}
	var segs: Array = []
	var links: Array = []
	for j in run.size():
		var f: Dictionary = run[j]
		var xf: Transform3D = f.xf
		var lz := float(f.lz)
		var x0 := float(f.lx) * 0.5 + off_m
		var rails: Array = [[-lz * 0.5, lz * 0.5]]
		if is_same(f, sf):
			rails = [[-lz * 0.5, lz * 0.5 - landing]] if at_end else [[-lz * 0.5 + landing, lz * 0.5]]
		segs.append({ "xf": xf, "x0": x0, "z0": -lz * 0.5, "z1": lz * 0.5, "rails": rails })
		# Nothing of it under a road in the air, in a way kept clear or in a tower.
		var wide := w + (sw if is_same(f, sf) else 0.0)
		var mid := xf * Vector3(x0 + wide * 0.5, 0.0, 0.0)
		var p2 := Vector2(mid.x, mid.z)
		var half := Vector2(wide * 0.5, lz * 0.5)
		if c.in_keep(keep, p2, atan2(xf.basis.x.z, xf.basis.x.x), half, y + top_l + float(cfg.rail)):
			return {}
		for t in towers:
			var to: Vector3 = (t.xf as Transform3D).origin
			if to.y < y + top_l + 2.0 and to.y + float(t.get("h", 40.0)) > y \
					and Vector2(to.x, to.z).distance_to(p2) < float(t.w) * 0.75 + half.length() + 0.5:
				return {}
		if j > 0:
			var pf: Dictionary = run[j - 1]
			var p0: Vector3 = (pf.xf as Transform3D) * Vector3(float(pf.lx) * 0.5 + off_m + w * 0.5, top_l, float(pf.lz) * 0.5)
			var p1: Vector3 = xf * Vector3(x0 + w * 0.5, top_l, -lz * 0.5)
			if Vector2(p1.x - p0.x, p1.z - p0.z).length() > float(cfg.link_max):
				return {}
			links.append({ "p0": p0, "p1": p1 })
	var z_end := s * float(sf.lz) * 0.5
	var z_top := z_end - s * landing
	var stair := { "xf": sf.xf, "x": float(sf.lx) * 0.5 + off_m + w + sw * 0.5, "s": s, "z_end": z_end, "z_top": z_top,
		"z_bot": z_top - s * run_m, "w": sw, "landing": landing }
	# (Its stair's foot is on this front's street: no street scene there, as on a lift's landing.)
	sf["land"] = true
	return { "k": k, "y": y, "top": y + top_l, "width": w, "i": int(run[0].get("i", 0)), "style": str(run[0].style), "segs": segs,
		"links": links, "step": float(cfg.link_step), "ends": [[0, -1.0], [run.size() - 1, 1.0]], "stair": stair }


## Build gantry `g` (gantry_plan's) standing in `frame`. `kit_at`: the kit for
## a spot of the rock's frame (Vector2), null where this pass does not build.
## `far`: its decks only.
static func gantry_build(kit_at: Callable, mats, frame: Transform3D, g: Dictionary, far := false) -> int:
	var c = city()
	var style := str(g.style)
	var cfg: Dictionary = c.look_of(style).gantry
	var w := float(g.width)
	var thick := float(cfg.thick)
	var rail_h := float(cfg.rail)
	var top_l := float(g.top) - float(g.y)
	var deck: Material = c.floor_mat(mats, "footbridge")
	var edge: Material = c.neon(mats, int(g.i), style)
	var n := 0
	var segs: Array = g.segs
	for j in segs.size():
		var sg: Dictionary = segs[j]
		var xf: Transform3D = sg.xf
		var kit = kit_at.call(Vector2(xf.origin.x, xf.origin.z))
		if kit == null:
			continue
		var hazard: Material = c.part_mat(mats, style, "accent")
		if hazard == null:
			hazard = kit.metal
		var trim: Material = c.trim_mat(kit, mats, style)
		kit._xf = frame * xf
		var x0 := float(sg.x0)
		var z0 := float(sg.z0)
		var z1 := float(sg.z1)
		var length := snappedf(z1 - z0, 0.01)
		var zc := (z0 + z1) * 0.5
		var xr := x0 + w - 0.05
		n += 1
		if far:
			kit.part(kit.box(w, thick, length), deck, Vector3(x0 + w * 0.5, top_l - thick * 0.5, zc))
			continue
		kit.solid_part(kit.box(w, thick, length), deck, Vector3(x0 + w * 0.5, top_l - thick * 0.5, zc))
		# Two brackets under it, off the ledge.
		for e: float in [-1.0, 1.0]:
			kit.part(kit.box(w + 0.04, 0.12, 0.12), trim, Vector3(x0 + w * 0.5 - 0.02, top_l - thick - 0.06, zc + e * (length * 0.5 - 1.0)))
		for r: Array in sg.rails:
			_rail(kit, hazard, edge, xr, x0 + w, top_l, float(r[0]), float(r[1]), rail_h, float(cfg.post_m))
		# The walk's open ends: a bar across.
		for en: Array in g.ends:
			if int(en[0]) == j:
				var ze := (z1 - 0.05) if float(en[1]) > 0.0 else (z0 + 0.05)
				kit.part(kit.box(w - 0.1, 0.06, 0.06), kit.metal, Vector3(x0 + w * 0.5 - 0.05, top_l + rail_h, ze))
				kit.add_collider(kit._xf * Transform3D(Basis.IDENTITY, Vector3(x0 + w * 0.5, top_l + rail_h * 0.5, ze)), Vector3(w, rail_h, 0.08))
	for l: Dictionary in g.links:
		var p0: Vector3 = l.p0
		var p1: Vector3 = l.p1
		var mid := (p0 + p1) * 0.5
		var kit = kit_at.call(Vector2(mid.x, mid.z))
		if kit == null:
			continue
		var dlt := p1 - p0
		var length := snappedf(Vector2(dlt.x, dlt.z).length() + 0.5, 0.1)
		# (A step lower than the decks its ends lie under: never level with them, RENDER_RULES 7b.)
		kit._xf = frame * Transform3D(Basis(Vector3.UP, atan2(-dlt.z, dlt.x)), mid - Vector3(0, float(g.step), 0))
		n += 1
		if far:
			kit.part(kit.box(length, thick, w), deck, Vector3(0, -thick * 0.5, 0))
			continue
		kit.solid_part(kit.box(length, thick, w), deck, Vector3(0, -thick * 0.5, 0))
		var rl := maxf(snappedf(length - 1.2, 0.1), 0.4)
		for e: float in [-1.0, 1.0]:
			var z: float = e * (w * 0.5 - 0.05)
			kit.part(kit.box(rl, 0.06, 0.06), kit.metal, Vector3(0, rail_h, z))
			kit.part(kit.box(0.06, rail_h, 0.06), kit.metal, Vector3(0, rail_h * 0.5, z))
			kit.add_collider(kit._xf * Transform3D(Basis.IDENTITY, Vector3(0, rail_h * 0.5, z)), Vector3(rl, rail_h, 0.08))
	var st: Dictionary = g.stair
	var sxf: Transform3D = st.xf
	var skit = kit_at.call(Vector2(sxf.origin.x, sxf.origin.z))
	if skit != null:
		skit._xf = frame * sxf
		var s := float(st.s)
		var sw := float(st.w)
		var x := float(st.x)
		var z_end := float(st.z_end)
		var z_top := float(st.z_top)
		var z_bot := float(st.z_bot)
		var run_m := absf(z_top - z_bot)
		var slope := sqrt(run_m * run_m + top_l * top_l)
		var basis := Basis(Vector3.RIGHT, -s * atan2(top_l, run_m))
		var slab := 0.16
		var mid := Vector3(x, top_l * 0.5, (z_top + z_bot) * 0.5)
		var slab_mesh: Mesh = skit.box(sw, slab, snappedf(slope, 0.01))
		n += 1
		if far:
			skit.part(slab_mesh, deck, mid - basis.y * slab * 0.5, basis)
			return n
		# The landing beside the deck's end, then the flight down to the street.
		var lz := absf(z_end - z_top)
		skit.solid_part(skit.box(sw, thick, snappedf(lz, 0.01)), deck, Vector3(x, top_l - thick * 0.5, (z_end + z_top) * 0.5))
		skit.solid_part(slab_mesh, deck, mid - basis.y * slab * 0.5, basis)
		var hazard: Material = c.part_mat(mats, style, "accent")
		var steps := maxi(4, int(round(top_l / 0.4)))
		for q in steps:
			var t := (float(q) + 0.5) / float(steps)
			skit.part(skit.box(sw, 0.05, 0.3), hazard if hazard != null else skit.metal, Vector3(x, top_l * (1.0 - t) + 0.09, lerpf(z_top, z_bot, t)))
		# Rails: the flight's two sides, the landing's outer side and its end.
		for e: float in [-1.0, 1.0]:
			var rx: float = x + e * (sw * 0.5 - 0.05)
			skit.part(skit.box(0.06, 0.06, snappedf(slope, 0.01)), skit.metal, mid + Vector3(e * (sw * 0.5 - 0.05), rail_h, 0), basis)
			skit.part(skit.box(0.06, rail_h, 0.06), skit.metal, Vector3(rx, top_l * 0.5 + rail_h * 0.5, (z_top + z_bot) * 0.5))
			skit.add_collider(skit._xf * Transform3D(basis, mid + Vector3(e * (sw * 0.5 - 0.05), rail_h * 0.5, 0)), Vector3(0.08, rail_h, slope))
		var ox := x + sw * 0.5 - 0.05
		skit.part(skit.box(0.06, 0.06, snappedf(lz, 0.01)), skit.metal, Vector3(ox, top_l + rail_h, (z_end + z_top) * 0.5))
		skit.add_collider(skit._xf * Transform3D(Basis.IDENTITY, Vector3(ox, top_l + rail_h * 0.5, (z_end + z_top) * 0.5)), Vector3(0.08, rail_h, lz))
		skit.part(skit.box(sw - 0.1, 0.06, 0.06), skit.metal, Vector3(x - 0.05, top_l + rail_h, z_end - s * 0.05))
		skit.part(skit.box(0.06, rail_h, 0.06), skit.metal, Vector3(ox, top_l + rail_h * 0.5, z_end - s * 0.05))
		skit.add_collider(skit._xf * Transform3D(Basis.IDENTITY, Vector3(x, top_l + rail_h * 0.5, z_end - s * 0.05)), Vector3(sw, rail_h, 0.08))
	return n


## A deck's rail along its open side from `za` to `zb`: a top bar on posts, a
## toe board on the deck, a glow strip under its edge, and something to stop you.
static func _rail(kit, hazard: Material, edge: Material, xr: float, x_edge: float, top_l: float, za: float, zb: float, rail_h: float, post_m: float) -> void:
	var length := snappedf(zb - za, 0.01)
	if length < 0.3:
		return
	var zc := (za + zb) * 0.5
	kit.part(kit.box(0.06, 0.06, length), kit.metal, Vector3(xr, top_l + rail_h, zc))
	kit.part(kit.box(0.04, 0.14, length), hazard, Vector3(x_edge - 0.02, top_l + 0.07, zc))
	kit.part(kit.box(0.05, 0.05, length), edge, Vector3(x_edge + 0.025, top_l - 0.06, zc))
	var posts := maxi(2, int(ceil(length / post_m)) + 1)
	for q in posts:
		kit.part(kit.box(0.06, rail_h, 0.06), kit.metal, Vector3(xr, top_l + rail_h * 0.5, lerpf(za + 0.1, zb - 0.1, float(q) / float(posts - 1))))
	kit.add_collider(kit._xf * Transform3D(Basis.IDENTITY, Vector3(xr, top_l + rail_h * 0.5, zc)), Vector3(0.08, rail_h, length))
