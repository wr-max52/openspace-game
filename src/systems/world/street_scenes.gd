extends RefCounted
## Issue #1157: where a city's small street scenes stand (a chai cart, two
## smokers on a wall, a trash heap, a queue at a water tap...), as a plan: nothing
## here draws or builds. StreetScene (street_scene.gd) builds one, QuarterLife
## puts them there by distance.
##
## The numbers are content/core/planets/street_scenes.json, with a centre's own
## `street_scenes` block (in its city_life) laid over them; a centre without one
## has none. Along every street of the quarter (QuarterStreets.plan's stretches)
## a scene about every `every_m`, looked for within `window_m` either way:
##
##   - first an empty lot (HeightsCity.quarter's `yards`), open to its lane: the
##     scene stands in it, set back from the lane, facing it;
##   - then the street's own edge (a kerb nook, its back on the edge, facing the
##     street), never across a home's door, a parked speeder's slot, a square,
##     the town's side of the wall street or a walker's line. A street the
##     quarter's traffic drives (its `traffic` block's streets) has none: its
##     kerbs are the walkers' and its middle the cars'.
##
## A scene's kind is picked by a hash, by weight, from those that fit there; one
## already on the street is passed over while another fits, and never the same as
## the one before it. Every pick is a hash of the street and the slot, so the same
## quarter has the same scenes every visit.
##
## All in the rock's frame, as the quarter is: Vector2(x, z) on the top.

const City := preload("res://src/systems/world/heights_city.gd")
const Streets := preload("res://src/systems/world/quarter_streets.gd")

const CoreData := preload("res://src/systems/dataload/core_content.gd")
const PATH := "res://content/core/planets/street_scenes.json"
const CELL := 12.0             ## the blockers' grid (a home is at most a cell from its middle)

static var _base: Dictionary = {}


## The shared numbers (street_scenes.json).
static func base() -> Dictionary:
	if _base.is_empty():
		_base = CoreData.read_json(PATH)
	return _base


## The shared numbers with a centre's own `street_scenes` block over them, key by
## key (a kind it names is laid over that kind). {} when the centre has none, or
## it says "on": false.
static func settings(life: Dictionary) -> Dictionary:
	var over = life.get("street_scenes", null)
	if not (over is Dictionary) or not bool((over as Dictionary).get("on", true)):
		return {}
	var out: Dictionary = base().duplicate(true)
	for k in over:
		if str(k) == "kinds":
			for kind in over.kinds:
				var kd: Dictionary = ((out.get("kinds", {}) as Dictionary).get(kind, {}) as Dictionary).duplicate(true)
				for kk in over.kinds[kind]:
					kd[kk] = over.kinds[kind][kk]
				out.kinds[kind] = kd
		else:
			out[k] = over[k]
	return out


## Who stands in a centre's scenes, by role: { resident: [soldier ids], merchant:
## id }: the block's own `folk`, or the centre's walkers (its merchants apart) and
## its market's keeper.
static func folk_of(life: Dictionary, cfg: Dictionary) -> Dictionary:
	var own: Dictionary = cfg.get("folk", {})
	var walkers: Array = (life.get("walkers", {}) as Dictionary).get("soldiers", [])
	var res: Array = own.get("resident", walkers.filter(func(s): return not str(s).ends_with("_merchant")))
	if res.is_empty():
		res = walkers.duplicate()
	var merchant := str(own.get("merchant", (life.get("market", {}) as Dictionary).get("keeper", "")))
	if merchant == "":
		for s in walkers:
			if str(s).ends_with("_merchant"):
				merchant = str(s)
		if merchant == "" and not res.is_empty():
			merchant = str(res[0])
	return { "resident": res, "merchant": merchant }


## The kinds that are on (weight over 0), in a fixed order: [{ id, w, d, weight,
## spots, people, cfg }].
static func kinds_of(cfg: Dictionary) -> Array:
	var out: Array = []
	var kd: Dictionary = cfg.get("kinds", {})
	var ids: Array = kd.keys()
	ids.sort()
	for id in ids:
		var k: Dictionary = kd[id]
		if float(k.get("weight", 1.0)) <= 0.0:
			continue
		var size: Array = k.get("size", [2.0, 1.5])
		out.append({ "id": str(id), "w": float(size[0]), "d": float(size[1]), "weight": float(k.get("weight", 1.0)),
			"spots": k.get("spots", ["kerb"]), "people": k.get("people", []), "cfg": k })
	return out


## The plan: [{ id, kind, spot ("yard" or "kerb"), at (its footprint's middle),
## face (the way it faces: to its street), w, d (its footprint: w along the
## street, d deep), a, b, sw (its street's middle line and width, for building
## what you can see down your own street first), people: [soldier ids], seed }].
## `q`: the quarter (Heights.quarter_of), `streets`: QuarterStreets.plan of it,
## `life`: its city_life block, `homes`: HeightsCity.quarter's boxes and `yards`
## its empty lots, `keep`: the centre's keep.
static func plan(q: Dictionary, streets: Dictionary, life: Dictionary, homes: Array, yards: Array, seed: int, keep = []) -> Array:
	var cfg := settings(life)
	var kinds := kinds_of(cfg)
	if cfg.is_empty() or kinds.is_empty() or streets.is_empty():
		return []
	var folk := folk_of(life, cfg)
	# Walkers moved by a plan before start from their own lines again (pts0), so
	# planning twice gives the same.
	for w in streets.get("walkers", []):
		if w.has("pts0"):
			w["pts"] = (w.pts0 as Array).duplicate()
	var grid := _blockers(q, streets, homes, cfg)
	var walk := _walk_bins(streets)
	var wr := float(cfg.get("walker_r_m", 0.6))
	var pass_m := float(cfg.get("pass_m", 1.6))
	var every := maxf(float(cfg.get("every_m", 50.0)), 8.0)
	var jitter := clampf(float(cfg.get("jitter", 0.15)), 0.0, 0.9)
	var window := float(cfg.get("window_m", every * 0.35))
	var step := maxf(float(cfg.get("step_m", 1.5)), 0.5)
	var back := float(cfg.get("yard_back_m", 0.4))
	var by_stretch := _yards_by_stretch(streets.stretches, yards)
	# The streets the quarter's traffic drives (StreetRoutes): their kerbs are the
	# walkers' and their middles the cars', so a scene there takes an empty lot only.
	var tc: Dictionary = life.get("traffic", {})
	var driven: Array = tc.get("streets", ["wall", "avenue"]) if not tc.is_empty() else []
	var used_yards := {}
	var out: Array = []
	var k := 0
	for st in streets.stretches:
		var a: Vector2 = st.a
		var b: Vector2 = st.b
		var length := a.distance_to(b)
		if length < 4.0:
			continue
		var dir := (b - a) / length
		var side := dir.orthogonal()
		var sw := float(st.w)
		var on_street: Array = []
		var last := ""
		var s := City._h(seed, k, 131) * every * 0.8 + every * 0.2
		k += 1
		var n := 0
		while s < length:
			var sid := "%s_s%d" % [st.id, n]
			var hk := absi(hash([sid, seed]))
			var order := _order(kinds, hk, on_street, last)
			var got := {}
			# An empty lot in the window, the nearest first.
			var near: Array = (by_stretch.get(str(st.id), []) as Array).filter(func(y): return absf(float(y.t) - s) <= window and not used_yards.has(y.i))
			near.sort_custom(func(p, r): return absf(float(p.t) - s) < absf(float(r.t) - s))
			var at_t := s
			for y in near:
				got = _in_yard(q, grid, y.yard, order, back, keep)
				if not got.is_empty():
					used_yards[y.i] = true
					at_t = float(y.t)
					break
			# Or the street's edge (not on a street with traffic).
			if got.is_empty() and not driven.has(str(st.kind)):
				var off := 0.0
				while off <= window and got.is_empty():
					for t in ([s] if off == 0.0 else [s + off, s - off]):
						if not got.is_empty():
							break
						var sides := [1.0, -1.0] if City._h(hk, int(t), 132) < 0.5 else [-1.0, 1.0]
						for sgn in sides:
							got = _on_kerb(q, grid, a + dir * t, dir, side * sgn, sw, length, t, order, keep, streets, walk, wr, pass_m)
							if not got.is_empty():
								at_t = t
								break
					off += step
			if not got.is_empty():
				var kd: Dictionary = got.kind
				var people := _people(kd, folk, sid)
				# What it stands on: a street's slab (HeightsCity.street_paint) or the paving.
				var floor_y := float(City.STREET_LIFT.get(str(st.kind), 0.0)) if str(got.spot) == "kerb" else 0.0
				var xf := frame_at(got.at, got.face, float(q.y) + floor_y)
				out.append({ "id": sid, "kind": str(kd.id), "spot": str(got.spot), "at": got.at, "face": got.face, "w": float(kd.w), "d": float(kd.d),
					"a": a, "b": b, "sw": sw, "floor": floor_y, "people": people, "seed": hk, "cfg": kd.cfg,
					"xf": xf, "hide": { "a": _flat(xf, a, float(q.y)), "b": _flat(xf, b, float(q.y)), "w": sw } })
				_add_box(grid, got.at, (got.face as Vector2).orthogonal(), Vector2(float(kd.w), float(kd.d)) * 0.5 + Vector2.ONE * 0.6)
				# The walkers whose lines ran through it walk round it from now on.
				var shifts: Dictionary = got.get("shifts", {})
				for wi in shifts:
					if not streets.walkers[wi].has("pts0"):
						streets.walkers[wi]["pts0"] = (streets.walkers[wi].pts as Array).duplicate()
					streets.walkers[wi]["pts"] = shifts[wi]
				on_street.append(str(kd.id))
				last = str(kd.id)
			# The next one about every_m on from where this one stood; none here: look
			# again just past the window.
			if got.is_empty():
				s += window
			else:
				s = at_t + every * lerpf(1.0 - jitter, 1.0 + jitter, City._h(hk, 0, 133))
			n += 1
	return out


## Who stands in a scene of kind `kd` (slot `sid`): soldier ids from `folk`, a
## role each.
static func _people(kd: Dictionary, folk: Dictionary, sid: String) -> Array:
	var people: Array = []
	var i := 0
	for role in kd.people:
		var who: Array = folk.resident if str(role) != "merchant" else ([folk.merchant] if str(folk.merchant) != "" else [])
		if not who.is_empty():
			people.append(str(who[absi(hash([sid, i])) % who.size()]))
		i += 1
	return people


## A scene's frame in the rock's frame: its middle `at` (the rock's x, z) at
## height `y`, +Z toward `face` (on the rock's level), +Y the rock's up.
static func frame_at(at: Vector2, face: Vector2, y: float) -> Transform3D:
	var f := Vector3(face.x, 0.0, face.y).normalized()
	return Transform3D(Basis(Vector3.UP.cross(f), Vector3.UP, f), Vector3(at.x, y, at.y))


## A point of the rock's level (x, z at height y) in a scene's frame `xf`, flat.
static func _flat(xf: Transform3D, p: Vector2, y: float) -> Vector2:
	var l := xf.affine_inverse() * Vector3(p.x, y, p.y)
	return Vector2(l.x, l.z)


## Issue #1157: the scenes before the shelves' blocks (HeightsCity.dress_centre's
## `fronts`): along each shelf about one every every_m, against a block's front
## beside its door (never before it, nor on an awning's stall or a lift's
## landing, nor by a tower standing on the shelf: `towers`, Heights' { xf, w }),
## the street in front still pass_m wide. Records as plan's, with `xf` and
## `hide` (no `at`: a shelf has no quarter's plane).
static func plan_shelves(fronts: Array, life: Dictionary, seed: int, towers: Array = []) -> Array:
	var cfg := settings(life)
	var kinds := kinds_of(cfg).filter(func(kd): return (kd.spots as Array).has("kerb"))
	if cfg.is_empty() or kinds.is_empty() or fronts.is_empty():
		return []
	var folk := folk_of(life, cfg)
	var every := maxf(float(cfg.get("every_m", 50.0)), 8.0)
	var jitter := clampf(float(cfg.get("jitter", 0.15)), 0.0, 0.9)
	var pass_m := float(cfg.get("pass_m", 1.6))
	var door_m := float(cfg.get("shelf_door_m", 0.9))
	var out: Array = []
	var since := {}                 # shelf -> metres walked since its last scene
	var next := {}                  # shelf -> metres to walk to its next one
	var prev := {}                  # shelf -> the last front's middle
	var last := {}                  # shelf -> the last scene's kind
	var on_shelf := {}              # shelf -> its kinds so far
	var n := 0
	for f in fronts:
		var k := int(f.k)
		var bx: Transform3D = f.xf
		var mid := bx.origin
		if prev.has(k):
			since[k] = float(since.get(k, 0.0)) + mid.distance_to(prev[k])
		else:
			since[k] = 0.0
			next[k] = City._h(seed, k, 141) * every
			on_shelf[k] = []
		prev[k] = mid
		# Issue #1257: an open workshop bay (HeightsWorks) takes the shelf's next
		# scene: one of its folk at the forge or the bench inside, and the count
		# starts again from there.
		var bay: Dictionary = f.get("bay", {})
		if str(bay.get("scene", "")) != "" and not bool(f.land):
			var bid := "shelf%d_%d" % [k, n]
			n += 1
			var bh := absi(hash([bid, seed]))
			var bsize: Array = (cfg.get("bay", {}) as Dictionary).get("size", [1.2, 1.2])
			var stand: Array = bay.stand
			var bface := bx.basis.x.normalized()
			var back := float(f.lx) * 0.5 - float(bay.d) + float(stand[1])
			var bxf := Transform3D(Basis(Vector3.UP.cross(bface), Vector3.UP, bface), bx * Vector3(back, 0.02, float(bay.z) + float(stand[0])))
			var bz0 := float(f.lx) * 0.5 - back + float(f.free) * 0.5
			out.append({ "id": bid, "kind": str(bay.scene), "spot": "bay", "w": float(bsize[0]), "d": float(bsize[1]),
				"people": _people({ "people": ["resident"] }, folk, bid), "seed": bh, "cfg": {}, "xf": bxf,
				"hide": { "a": Vector2(-25.0, bz0), "b": Vector2(25.0, bz0), "w": float(f.free) } })
			since[k] = 0.0
			next[k] = every * lerpf(1.0 - jitter, 1.0 + jitter, City._h(bh, 0, 142))
			continue
		if float(since[k]) < float(next[k]) or bool(f.land):
			continue
		var sid := "shelf%d_%d" % [k, n]
		n += 1
		var hk := absi(hash([sid, seed]))
		var lz := float(f.lz)
		var door := maxf(door_m, float(f.get("door_half", 0.0)) + 0.3)      # (the works: its roller door, its dock)
		var hi_z := lz * 0.5 - (3.9 if bool(f.stall) else 0.2)
		var got := {}
		var at_z := 0.0
		for kd in _order(kinds, hk, on_shelf[k], str(last.get(k, ""))):
			var hw := float(kd.w) * 0.5
			if float(kd.d) + pass_m > float(f.free):
				continue
			# Beside the door: the longer side of it that takes the scene.
			var left := [-lz * 0.5 + 0.2, float(f.door_z) - door]
			var right := [float(f.door_z) + door, hi_z]
			for seg in ([right, left] if right[1] - right[0] >= left[1] - left[0] else [left, right]):
				if float(seg[1]) - float(seg[0]) >= hw * 2.0:
					got = kd
					at_z = (float(seg[0]) + float(seg[1])) * 0.5
					break
			if not got.is_empty():
				break
		if got.is_empty():
			continue
		var d := float(got.d)
		var face := bx.basis.x.normalized()
		var c := bx * Vector3(float(f.lx) * 0.5 + d * 0.5 + 0.02, 0.0, at_z)
		var r := Vector2(float(got.w), d).length() * 0.5
		if towers.any(func(t): return absf((t.xf as Transform3D).origin.y - c.y) < 3.0 \
				and Vector2(t.xf.origin.x - c.x, t.xf.origin.z - c.z).length() < float(t.w) * 0.75 + r + 0.5):
			continue
		var xf := Transform3D(Basis(Vector3.UP.cross(face), Vector3.UP, face), c)
		var z0 := float(f.free) * 0.5 - d * 0.5
		out.append({ "id": sid, "kind": str(got.id), "spot": "shelf", "w": float(got.w), "d": d, "people": _people(got, folk, sid),
			"seed": hk, "cfg": got.cfg, "xf": xf, "hide": { "a": Vector2(-25.0, z0), "b": Vector2(25.0, z0), "w": float(f.free) } })
		(on_shelf[k] as Array).append(str(got.id))
		last[k] = str(got.id)
		since[k] = 0.0
		next[k] = every * lerpf(1.0 - jitter, 1.0 + jitter, City._h(hk, 0, 142))
	return out


## Issue #1157: the scenes in the shanty belt's empty lots (HeightsCity.shanty's
## `lots`), each at least lot_apart_m from the last ones, facing out from the
## rock, its front by the lot's outer alley.
static func plan_lots(lots: Array, life: Dictionary, seed: int) -> Array:
	var cfg := settings(life)
	var kinds := kinds_of(cfg).filter(func(kd): return (kd.spots as Array).has("yard"))
	if cfg.is_empty() or kinds.is_empty() or lots.is_empty():
		return []
	var folk := folk_of(life, cfg)
	var apart := float(cfg.get("lot_apart_m", float(cfg.get("every_m", 50.0)) * 0.8))
	var out: Array = []
	var placed: Array = []          # [middle, kind]
	var n := 0
	for lt in lots:
		var p: Vector2 = lt.p
		var near_kind := ""
		var near_d := INF
		var crowded := false
		for pk in placed:
			var dd := p.distance_to(pk[0])
			if dd < apart:
				crowded = true
				break
			if dd < near_d:
				near_d = dd
				near_kind = str(pk[1])
		if crowded:
			continue
		var sid := "lot_%d" % n
		n += 1
		var hk := absi(hash([sid, seed]))
		var got := {}
		for kd in _order(kinds, hk, [], near_kind):
			if float(kd.w) <= float(lt.w) - 0.3 and float(kd.d) <= float(lt.dp) - 0.2:
				got = kd
				break
		if got.is_empty():
			continue
		var out_dir := Vector2.from_angle(float(lt.a))
		var d := float(got.d)
		var c := p + out_dir * (float(lt.dp) * 0.5 - d * 0.5 - 0.1)
		out.append({ "id": sid, "kind": str(got.id), "spot": "lot", "w": float(got.w), "d": d, "people": _people(got, folk, sid),
			"seed": hk, "cfg": got.cfg, "xf": frame_at(c, out_dir, float(lt.y)), "hide": { "a": Vector2(0.0, d * 0.5 + 1.0), "b": Vector2(0.0, d * 0.5 + 1.0), "w": 16.0 } })
		placed.append([p, str(got.id)])
	return out


## The kinds in the order to try them at a slot: by weight, shuffled by `hk`;
## those already on the street after the rest, and `last` never (unless it is all
## there is).
static func _order(kinds: Array, hk: int, on_street: Array, last: String) -> Array:
	var keyed: Array = []
	var i := 0
	for kd in kinds:
		# A weighted shuffle: a smaller key goes first (an exponential draw over the weight).
		var u := clampf(City._h(hk, i, 134), 0.0001, 0.9999)
		var key := -log(u) / float(kd.weight)
		if on_street.has(str(kd.id)):
			key += 1000.0
		if str(kd.id) == last and kinds.size() > 1:
			key += 1000000.0
		keyed.append([key, kd])
		i += 1
	keyed.sort_custom(func(p, r): return float(p[0]) < float(r[0]))
	var out: Array = []
	for e in keyed:
		if str(e[1].id) == last and kinds.size() > 1:
			continue
		out.append(e[1])
	return out


## A scene in empty lot `y`: the first of `order` that fits, at its front, set
## back `back` from its lane. { kind, spot, at, face } or {}.
static func _in_yard(q: Dictionary, grid: Dictionary, y: Dictionary, order: Array, back: float, keep) -> Dictionary:
	var front: Vector2 = y.front
	var f: Vector2 = (y.at as Vector2) + front * float(y.dp) * 0.5
	for kd in order:
		if not (kd.spots as Array).has("yard"):
			continue
		if float(kd.w) > float(y.w) - 0.3 or float(kd.d) + back > float(y.dp):
			continue
		var at := f - front * (back + float(kd.d) * 0.5)
		if _fits(q, grid, at, front.orthogonal(), Vector2(float(kd.w), float(kd.d)) * 0.5, keep):
			return { "kind": kd, "spot": "yard", "at": at, "face": front }
	return {}


## A kerb nook at `p` on a street (its middle line along `dir`, `sw` wide), on
## the side `out` points to: its back on that edge, facing the street. The first
## of `order` that fits. { kind, spot, at, face } or {}.
static func _on_kerb(q: Dictionary, grid: Dictionary, p: Vector2, dir: Vector2, out: Vector2, sw: float, length: float, t: float,
		order: Array, keep, streets: Dictionary = {}, walk: Dictionary = {}, wr := 0.6, pass_m := 1.6) -> Dictionary:
	for kd in order:
		if not (kd.spots as Array).has("kerb"):
			continue
		var hw := float(kd.w) * 0.5
		if float(kd.d) > sw - pass_m or t < hw or t > length - hw:
			continue
		var at := p + out * (sw * 0.5 - float(kd.d) * 0.5)
		var half := Vector2(hw, float(kd.d) * 0.5)
		if not _fits(q, grid, at, dir, half, keep):
			continue
		var shifts = _walkers_round(streets, walk, grid, at, dir, half, out, sw, wr)
		if shifts != null:
			return { "kind": kd, "spot": "kerb", "at": at, "face": -out, "shifts": shifts }
	return {}


## The walkers' lines binned by CELL (walk.bins: cell -> [walker index]): a
## kerb scene moves them over (_walkers_round).
static func _walk_bins(streets: Dictionary) -> Dictionary:
	var bins := {}
	var list: Array = streets.get("walkers", [])
	for i in list.size():
		var pts: Array = list[i].pts
		var lo_p: Vector2 = pts[0]
		var hi_p: Vector2 = pts[0]
		for p in pts:
			lo_p = Vector2(minf(lo_p.x, p.x), minf(lo_p.y, p.y))
			hi_p = Vector2(maxf(hi_p.x, p.x), maxf(hi_p.y, p.y))
		# Every cell the line (moved up to 4 m either way) can be in.
		var lo := _cell(lo_p - Vector2.ONE * 4.0)
		var hi := _cell(hi_p + Vector2.ONE * 4.0)
		for cx in range(lo.x, hi.x + 1):
			for cy in range(lo.y, hi.y + 1):
				var key := Vector2i(cx, cy)
				if not bins.has(key):
					bins[key] = []
				(bins[key] as Array).append(i)
	return { "bins": bins }


## The walkers whose lines would run through a kerb scene (its middle
## `c`, x along `dir`, `half`; on the side `out` points to of a street `sw`
## wide), each moved over toward the street's middle to clear it by `r`: walker
## index -> its new points. null when one can not be moved (it crosses the
## street, or there is no room, or its new line would run through a scene
## already there).
static func _walkers_round(streets: Dictionary, walk: Dictionary, grid: Dictionary, c: Vector2, dir: Vector2, half: Vector2,
		out: Vector2, sw: float, r: float):
	var shifts := {}
	if walk.is_empty():
		return shifts
	var bins: Dictionary = walk.bins
	var seen := {}
	var list: Array = streets.walkers
	for idx in bins.get(_cell(c), []):
		if seen.has(idx):
			continue
		seen[idx] = true
		var w: Dictionary = list[idx]
		var pts: Array = w.pts
		var hit := false
		for i in range(pts.size() - 1):
			if not _line_hits_box(pts[i], pts[i + 1], c, dir, half + Vector2.ONE * r):
				continue
			var wd: Vector2 = ((pts[i + 1] as Vector2) - (pts[i] as Vector2)).normalized()
			if absf(wd.dot(dir)) < 0.99:
				return null                 # it crosses this street there: it can not go round
			hit = true
		if not hit:
			continue
		# One keeping to the kerb of a street with traffic is not moved out into
		# its lanes: its stroll stops short of the scene instead.
		if bool(w.get("kerb", false)):
			var cut = _cut_short(pts, c, dir, half.x + r)
			if cut == null:
				return null
			for i in range((cut as Array).size() - 1):
				if _line_hits_grid(grid, cut[i], cut[i + 1], r):
					return null
			shifts[idx] = cut
			continue
		# Its first leg is along its own street (a turner's next legs run along an
		# avenue across it, so moving the whole line slides them along that avenue).
		var o := ((pts[0] as Vector2) - (w.a as Vector2)).dot(out)
		var limit := sw * 0.5 - half.y * 2.0 - r - 0.1
		if limit < -(sw * 0.5 - r - 0.1):
			return null
		var delta := out * (minf(o, limit) - o)
		var moved: Array = []
		for p in pts:
			moved.append((p as Vector2) + delta)
		for i in range(moved.size() - 1):
			if _line_hits_grid(grid, moved[i], moved[i + 1], r):
				return null
		shifts[idx] = moved
	return shifts


## A walker's points with its first leg cut short of a scene (its middle `c`,
## `reach` along `dir` either side of it): the longer end that is left, at least
## 10 m (a turner keeps the end its turn hangs off). null: none is left, or the
## scene is on a later leg.
static func _cut_short(pts: Array, c: Vector2, dir: Vector2, reach: float):
	var p0: Vector2 = pts[0]
	var p1: Vector2 = pts[1]
	var ld := (p1 - p0).normalized()
	var L := p0.distance_to(p1)
	var tc := (c - p0).dot(ld)
	var span := reach / maxf(absf(ld.dot(dir)), 0.5)
	if tc + span < 0.0 or tc - span > L:
		return null                      # it hits on a later leg
	var after := L - (tc + span)         # p0 moved up past it
	var before := tc - span              # p1 moved back short of it
	if pts.size() > 2:
		before = -1.0
	if maxf(after, before) < 10.0:
		return null
	var out: Array = pts.duplicate()
	if after >= before:
		out[0] = p0 + ld * (tc + span)
	else:
		out[1] = p0 + ld * before
	return out


## Whether the line p0 -> p1 passes through a box (middle, x axis, half sizes).
static func _line_hits_box(p0: Vector2, p1: Vector2, c: Vector2, ax: Vector2, half: Vector2) -> bool:
	# In the box's own frame, the segment clipped to it (exact, no sampling).
	var ay := ax.orthogonal()
	var a := Vector2((p0 - c).dot(ax), (p0 - c).dot(ay))
	var d := Vector2((p1 - c).dot(ax), (p1 - c).dot(ay)) - a
	var t0 := 0.0
	var t1 := 1.0
	for k in 2:
		var o := a.x if k == 0 else a.y
		var v := d.x if k == 0 else d.y
		var h := half.x if k == 0 else half.y
		if absf(v) < 1e-9:
			if absf(o) >= h:
				return false
			continue
		var ta := (-h - o) / v
		var tb := (h - o) / v
		t0 = maxf(t0, minf(ta, tb))
		t1 = minf(t1, maxf(ta, tb))
		if t0 >= t1:
			return false
	return true


## Whether the line p0 -> p1 runs within `r` of a box in the grid (a home, a
## scene...).
static func _line_hits_grid(grid: Dictionary, p0: Vector2, p1: Vector2, r: float) -> bool:
	var n := maxi(1, ceili(p0.distance_to(p1)))
	for j in n + 1:
		var p := p0.lerp(p1, float(j) / float(n))
		var key := _cell(p)
		for cx in range(key.x - 1, key.x + 2):
			for cy in range(key.y - 1, key.y + 2):
				for it in grid.get(Vector2i(cx, cy), []):
					if it.size() == 3:
						var d: Vector2 = p - (it[0] as Vector2)
						var ax: Vector2 = it[1]
						var h: Vector2 = it[2]
						if absf(d.dot(ax)) < h.x + r and absf(d.dot(ax.orthogonal())) < h.y + r:
							return true
	return false


## Whether a footprint (its middle `c`, its x along `ax`, half sizes `half`)
## is clear of every blocker and stands on the top, off the cleared rects and
## what `keep` keeps.
static func _fits(q: Dictionary, grid: Dictionary, c: Vector2, ax: Vector2, half: Vector2, keep) -> bool:
	var ay := ax.orthogonal()
	var reach := half.length()
	var lo := _cell(c - Vector2.ONE * reach)
	var hi := _cell(c + Vector2.ONE * reach)
	for cx in range(lo.x - 1, hi.x + 2):
		for cy in range(lo.y - 1, hi.y + 2):
			for it in grid.get(Vector2i(cx, cy), []):
				if it.size() == 2:
					# A point (a walker's line), its radius.
					var d: Vector2 = (it[0] as Vector2) - c
					if absf(d.dot(ax)) < half.x + float(it[1]) and absf(d.dot(ay)) < half.y + float(it[1]):
						return false
				elif _obb_hit(c, ax, half, it[0], it[1], it[2]):
					return false
	for sx in [-1.0, 0.0, 1.0]:
		for sy in [-1.0, 0.0, 1.0]:
			if not Streets.free_at(q, c + ax * half.x * sx + ay * half.y * sy, keep, 0.3, 0.5):
				return false
	return true


## Whether two boxes (middle, x axis, half sizes) overlap: the separating axes.
static func _obb_hit(c1: Vector2, x1: Vector2, h1: Vector2, c2: Vector2, x2: Vector2, h2: Vector2) -> bool:
	var y1 := x1.orthogonal()
	var y2 := x2.orthogonal()
	var d := c2 - c1
	for axis in [x1, y1, x2, y2]:
		var r1 := h1.x * absf(x1.dot(axis)) + h1.y * absf(y1.dot(axis))
		var r2 := h2.x * absf(x2.dot(axis)) + h2.y * absf(y2.dot(axis))
		if absf(d.dot(axis)) >= r1 + r2:
			return false
	return true


static func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.y / CELL))


static func _add_box(grid: Dictionary, c: Vector2, ax: Vector2, half: Vector2) -> void:
	var key := _cell(c)
	if not grid.has(key):
		grid[key] = []
	(grid[key] as Array).append([c, ax.normalized(), half])


static func _add_point(grid: Dictionary, p: Vector2, r: float) -> void:
	var key := _cell(p)
	if not grid.has(key):
		grid[key] = []
	(grid[key] as Array).append([p, r])


## What a scene must keep off, binned by CELL: the homes (and the space before
## each door, both its long faces, door_m), the parked speeders' slots, the
## squares, the town (the wall street's inner side) and the walkers' lines.
static func _blockers(q: Dictionary, streets: Dictionary, homes: Array, cfg: Dictionary) -> Dictionary:
	var grid := {}
	var door: Array = cfg.get("door_m", [2.4, 1.8])
	var across := float(door[0]) * 0.5
	var out_m := float(door[1])
	for hb in homes:
		var xf: Transform3D = hb[0]
		var sz: Vector3 = hb[1]
		var c := Vector2(xf.origin.x, xf.origin.z)
		var bx := xf.basis.x
		var ax := Vector2(bx.x, bx.z).normalized()
		var half := Vector2(sz.x, sz.z) * 0.5
		_add_box(grid, c, ax, half + Vector2.ONE * 0.15)
		# Its doors are on its faces across its depth (local x): keep the step clear.
		for sgn in [-1.0, 1.0]:
			_add_box(grid, c + ax * sgn * (half.x + out_m * 0.5), ax, Vector2(out_m * 0.5, across))
	for p in streets.get("parked", []):
		_add_box(grid, p.at, (p.dir as Vector2).normalized(), Vector2(3.2, 1.5))
	for sq in streets.get("squares", []):
		var r: Rect2 = (sq.rect as Rect2).grow(1.5)
		# A big square is a few boxes (the grid looks a cell round a blocker's own).
		var nx := maxi(1, ceili(r.size.x / CELL))
		var ny := maxi(1, ceili(r.size.y / CELL))
		var hs := Vector2(r.size.x / nx, r.size.y / ny)
		for ix in nx:
			for iy in ny:
				_add_box(grid, r.position + hs * Vector2(ix + 0.5, iy + 0.5), Vector2.RIGHT, hs * 0.5)
	# The town itself (a scene backs onto its edge, never stands in it), and the
	# wall street either side of every gate.
	var town: Rect2 = (q.rect as Rect2).grow(-0.05)
	var tx := maxi(1, ceili(town.size.x / CELL))
	var ty := maxi(1, ceili(town.size.y / CELL))
	var ts := Vector2(town.size.x / tx, town.size.y / ty)
	for ix in tx:
		for iy in ty:
			_add_box(grid, town.position + ts * Vector2(ix + 0.5, iy + 0.5), Vector2.RIGHT, ts * 0.5)
	var qd: Dictionary = City.data().quarter
	var gate_half := Vector2(float(qd.wall_street_m) * 0.5 + 1.0, float(qd.avenue_m) * 0.5 + float(cfg.get("gate_keep_m", 5.0)))
	for g in q.get("gates", []):
		_add_box(grid, (g[0] as Vector2) + (g[1] as Vector2) * gate_half.x, g[1], gate_half)
	return grid


## The empty lots that open onto each street: stretch id -> [{ t (metres along
## it), yard, i }]. A lot opens onto a street when its front face lies along the
## street's edge, within its length.
static func _yards_by_stretch(stretches: Array, yards: Array) -> Dictionary:
	var out := {}
	for i in yards.size():
		var y: Dictionary = yards[i]
		var front: Vector2 = y.front
		var f: Vector2 = (y.at as Vector2) + front * float(y.dp) * 0.5
		for st in stretches:
			var a: Vector2 = st.a
			var b: Vector2 = st.b
			var length := a.distance_to(b)
			if length < 1.0:
				continue
			var dir := (b - a) / length
			if absf(front.dot(dir)) > 0.1:
				continue
			var t := (f - a).dot(dir)
			var off := absf((f - a).dot(dir.orthogonal()))
			if t < 0.0 or t > length or off > float(st.w) * 0.5 + 1.0:
				continue
			if not out.has(str(st.id)):
				out[str(st.id)] = []
			(out[str(st.id)] as Array).append({ "t": t, "yard": y, "i": i })
			break
	return out
