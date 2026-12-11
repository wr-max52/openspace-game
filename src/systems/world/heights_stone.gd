extends RefCounted
## The stone shelves of the Red City (issue #1256, epic #1250): the Crown above
## its noir line, the Pilgrims' Rest and the stone villages' rocks. Two things:
##
##   a block's recipe  what HeightsCity.block makes of a stone block: one of
##                     four ground floors (an arcade behind stone piers, a shop
##                     front painted shut, a plain door with a wall shrine, a
##                     gateway to a small yard), its uppers by floor (a stack of
##                     balconies, shutters, bay windows), corner stones on an
##                     end block, and a roof that is lived on (block_plan, body,
##                     scheme, dress, upper)
##   a stair street    the `stair` gap piece: two flights and a landing up the
##                     wall between two shelves, a rail, a lamp and a shrine,
##                     solid and walkable (stair; HeightsCity.stair_spots finds
##                     where)
##
## The recipe is data (content/look/heights_chunks.json `recipes.stone_block`),
## the stair's sizes too (content/look/heights_city.json `stair`). Everything is
## boxes on the town building kit in materials the shelf already wears, hung
## with the chunk kit (HeightsChunks), so a wedge stays a mesh a material.
## A block keeps its plot, footprint and height; where its ground floor opens,
## its collider is split (the upper block, the back room, the piers).

const Chunks := preload("res://src/systems/world/heights_chunks.gd")
const Facade := preload("res://src/systems/world/heights_facade.gd")
const TownBuildings := preload("res://src/systems/world/town_buildings.gd")

static var off := false           ## probes and tests: the shelves as they were (no recipe, no stairs)
static var centre := ""           ## the centre being dressed (Heights sets it): its mix of the recipe
static var shelf := false         ## HeightsCity.dress_centre: the block it is about to build stands on a shelf (a quarter's tall lot is not ours)
static var end_block := false     ## and ends a row


## 0 to 1, the same every run for the same three numbers.
static func _h(a: int, b: int, c: int) -> float:
	return float(absi(hash([a, b, c, 1256])) % 10007) / 10007.0


static func recipe() -> Dictionary:
	return Chunks.recipe("stone_block")


## Where a block's door stands along its front (as HeightsCity.block puts it).
static func door_z(lz: float) -> float:
	return clampf(-lz * 0.18, -lz * 0.5 + 1.0, 0.0)


# ---------------------------------------------------------------- a block's recipe

## What stone block `i` is made of, with nothing built: { ground (arcade, shop,
## shrine, gateway), set_back (how far its ground floor's face stands behind
## its front), clear (an arcade's or a gateway's clear height), door_clear (no
## ground window nearer its door than this), keep_z (nor within keep_half of
## this: a shrine), over, bench [name, z], extra (one more wall chunk), uppers
## (balconies, shutters, bay, plain), col and col2 (the stack's columns), roof,
## end, awning, set: its picks in order }. `split`: it has a ground floor of
## its own (over two storeys, a look with a base). {}: the recipe is off, or
## the block is not on a shelf.
static func block_plan(i: int, lx: float, lz: float, h: float, fl: float, plaza: bool, split: bool) -> Dictionary:
	var rc := recipe()
	if off or not shelf or rc.is_empty():
		return {}
	var mix: Dictionary = ((rc.get("mixes", {}) as Dictionary).get(centre, {}) as Dictionary).duplicate()
	var ar: Dictionary = rc.arcade
	var gw: Dictionary = rc.gateway
	if not split or lz < float(ar.min_w):
		mix["arcade"] = 0.0
	if not split or lz < float(gw.min_w) or lx < float(gw.min_d):
		mix["gateway"] = 0.0
	var ground := Chunks.pick(rc.ground, mix, i, 31)
	var n := maxi(1, int(lz / 3.6))
	var dz := door_z(lz)
	var out := { "ground": ground, "set_back": 0.0, "clear": fl, "door_clear": 1.7, "keep_z": INF, "keep_half": 1.8,
		"over": "none", "bench": [], "extra": "none", "awning": false,
		"uppers": Chunks.pick(rc.uppers, mix, i, 32), "col": int(_h(i, 33, 0) * float(n)) % n, "col2": -1,
		"roof": "none" if plaza else Chunks.pick(rc.roof, mix, i, 34), "end": end_block }
	if str(out.uppers) == "balconies" and n >= 4:
		out["col2"] = (int(out.col) + 2) % n
	match ground:
		"arcade":
			out["set_back"] = float(ar.set_back)
			out["clear"] = fl - float(ar.beam)
			out["over"] = "lamp"
			out["extra"] = Chunks.pick(rc.wall, mix, i, 36)
			if str(out.extra) != "none":
				out["keep_z"] = dz + 1.9
			var b := Chunks.pick(rc.bench, mix, i, 35)
			var bz := dz + (2.2 if str(out.extra) == "none" else 3.6)
			if b != "none" and absf(bz) + 0.9 <= lz * 0.5 - float(ar.pier) - 0.05:
				out["bench"] = [b, bz]
		"shop":
			out["door_clear"] = float(Chunks.chunk("shop_shutter").get("half", 1.6)) + 1.2
			out["awning"] = Chunks.pick(rc.get("shop_over", [["none", 1]]), mix, i, 38) == "awning"
		"shrine":
			out["keep_z"] = dz + 1.9
			out["over"] = Chunks.pick(rc.over, mix, i, 37)
		"gateway":
			out["clear"] = float(gw.height)
			out["door_clear"] = float(gw.width) * 0.5 + 1.3
			out["over"] = "lamp"
			out["extra"] = Chunks.pick(rc.wall, mix, i, 36)
			var y := Chunks.pick(gw.yard, mix, i, 35)
			if y != "none":
				out["bench"] = [y, 2.0]
	var names: Array = [ground, out.uppers, out.roof, out.over, out.extra, "end" if out.end else "none"]
	if not (out.bench as Array).is_empty():
		names.append(out.bench[0])
	out["set"] = names.filter(func(nm): return str(nm) != "none")
	return out


## Does this plan open the block's ground floor (so `body` builds the block)?
static func opens(sp: Dictionary) -> bool:
	return not sp.is_empty() and (str(sp.ground) == "arcade" or str(sp.ground) == "gateway")


## Where an arcade's piers stand along the front: their middles.
static func piers(lz: float) -> PackedFloat32Array:
	var ar: Dictionary = recipe().arcade
	var pw := float(ar.pier)
	var np := maxi(2, int(round(lz / float(ar.pier_m))) + 1)
	var out := PackedFloat32Array()
	for j in np:
		out.append(-lz * 0.5 + pw * 0.5 + float(j) * (lz - pw) / float(np - 1))
	return out


## The body of a block whose ground floor opens, drawn and solid (kit._xf: the
## block's frame, +X its street). The upper block is one box over the ground
## floor, as it was. An arcade: the back room and a pier every few metres along
## the front, a lintel under the upper floors, paving between. A gateway: the
## front each side of the gate and over it, a wall round the yard behind,
## paving through the gate and across the yard.
static func body(kit, sp: Dictionary, lx: float, lz: float, h: float, fl: float, base: Material, wall: Material, paving: Material) -> void:
	var rc := recipe()
	kit.solid_part(kit.box(lx, h - fl, lz), wall, Vector3(0, fl + (h - fl) * 0.5, 0))
	var x := lx * 0.5
	if str(sp.ground) == "arcade":
		var ar: Dictionary = rc.arcade
		var sb := float(ar.set_back)
		var pw := float(ar.pier)
		var beam := float(ar.beam)
		var ft := float(ar.floor)
		kit.solid_part(kit.box(lx - sb, fl, lz), base, Vector3(-sb * 0.5, fl * 0.5, 0))
		for z in piers(lz):
			kit.solid_part(kit.box(pw, fl, pw), base, Vector3(x - pw * 0.5, fl * 0.5, z))
		# (The lintel's face is 5 cm behind the piers', its ends 5 cm inside the corners.)
		kit.part(kit.box(pw - 0.1, beam, lz - 0.1), base, Vector3(x - 0.05 - (pw - 0.1) * 0.5, fl - beam * 0.5, 0))
		# (The paving stops 2 cm inside the front and the ends: never in a pier's face.)
		kit.part(kit.box(sb - 0.02, ft, lz - 0.04), paving, Vector3(x - 0.02 - (sb - 0.02) * 0.5, ft * 0.5, 0))
		return
	var gw: Dictionary = rc.gateway
	var gz := door_z(lz)
	var gwid := float(gw.width)
	var gh := float(gw.height)
	var pd := float(gw.depth)
	var wt := float(gw.wall)
	var ft2 := float(rc.arcade.floor)
	var za := gz - gwid * 0.5 + lz * 0.5            # the front left of the gate
	var zb := lz * 0.5 - gz - gwid * 0.5            # and right of it
	kit.solid_part(kit.box(pd, fl, za), base, Vector3(x - pd * 0.5, fl * 0.5, -lz * 0.5 + za * 0.5))
	kit.solid_part(kit.box(pd, fl, zb), base, Vector3(x - pd * 0.5, fl * 0.5, lz * 0.5 - zb * 0.5))
	kit.solid_part(kit.box(pd, fl - gh, gwid), base, Vector3(x - pd * 0.5, gh + (fl - gh) * 0.5, gz))
	var yd := lx - pd                               # the yard's walls: two sides and the back
	for e: float in [-1.0, 1.0]:
		kit.solid_part(kit.box(yd, fl, wt), base, Vector3(-x + yd * 0.5, fl * 0.5, e * (lz * 0.5 - wt * 0.5)))
	kit.solid_part(kit.box(wt, fl, lz - wt * 2.0), base, Vector3(-x + wt * 0.5, fl * 0.5, 0))
	kit.part(kit.box(pd - 0.02, ft2, gwid), paving, Vector3(x - 0.02 - (pd - 0.02) * 0.5, ft2 * 0.5, gz))
	kit.part(kit.box(yd - wt, ft2, lz - wt * 2.0), paving, Vector3(-x + wt + (yd - wt) * 0.5, ft2 * 0.5, 0))


## The block's facade scheme (HeightsFacade.scheme) as its recipe has it: the
## recipe owns the balconies, the roof and the corner stones, and what a
## ground floor has no wall for is left off.
static func scheme(fs: Dictionary, sp: Dictionary) -> void:
	fs.roof = false
	fs.balcony = false
	fs.quoin = bool(sp.end)
	if sp.end:
		fs.pilaster = false
	match str(sp.uppers):
		"shutters": fs.shutter = true
		"plain": fs.shutter = false
	if str(sp.ground) == "shop":
		fs.shop = true
		fs.planter = false
		fs.awning = bool(sp.awning)
	else:
		fs.shop = false


## What the recipe hangs on the block (kit._xf: its frame): its ground floor's
## chunks and its roof's. `c`: HeightsChunks.paints for it.
static func dress(kit, c: Dictionary, sp: Dictionary, lx: float, lz: float, h: float) -> void:
	var rc := recipe()
	var x := lx * 0.5
	var gx := x - float(sp.set_back)
	var dz := door_z(lz)
	var on := func(fx: float, z: float) -> Transform3D: return Transform3D(Basis.IDENTITY, Vector3(fx, 0, z))
	var bench: Array = sp.bench
	match str(sp.ground):
		"arcade":
			Chunks.hang(kit, c, "lamp", on.call(gx, dz), lz, lx, h)
			if str(sp.extra) != "none":
				Chunks.hang(kit, c, sp.extra, on.call(gx, float(sp.keep_z)), lz, lx, h)
			if not bench.is_empty():
				Chunks.hang(kit, c, bench[0], on.call(gx, float(bench[1])), lz, lx, h)
		"shop":
			Chunks.hang(kit, c, "shop_shutter", on.call(x, dz), lz, lx, h)
		"shrine":
			Chunks.hang(kit, c, "shrine", on.call(x, float(sp.keep_z)), lz, lx, h)
			if str(sp.over) != "none":
				Chunks.hang(kit, c, sp.over, on.call(x, dz), lz, lx, h)
		"gateway":
			var gw: Dictionary = rc.gateway
			var gwid := float(gw.width)
			var gh := float(gw.height)
			var trim: Material = c.s.trim
			# The gate's stones, 6 cm proud of the front and 3 cm into the opening.
			# (The head sits between the jambs, 3 cm under the stone over the gate.)
			for e: float in [-1.0, 1.0]:
				kit.part(kit.box(0.3, gh + 0.27, 0.3), trim, Vector3(x - 0.09, (gh + 0.27) * 0.5, dz + e * (gwid * 0.5 + 0.12)))
			kit.part(kit.box(0.3, 0.3, gwid - 0.06), trim, Vector3(x - 0.09, gh + 0.12, dz))
			Chunks.hang(kit, c, "lamp", on.call(x + 0.06, dz), lz, lx, h)
			# The yard: a door in its back wall under a lamp, something beside it.
			var bx := -x + float(gw.wall)
			kit.door(TownBuildings.on_wall(bx - 0.02, 0, 0), 1.0)
			Chunks.hang(kit, c, "lamp", on.call(bx, 0.0), lz, lx, h)
			if not bench.is_empty():
				Chunks.hang(kit, c, bench[0], on.call(bx, float(bench[1])), lz, lx, h)
			if str(sp.extra) != "none":
				Chunks.hang(kit, c, sp.extra, on.call(bx, -1.9), lz, lx, h)
	if str(sp.roof) != "none":
		var ra: Array = (rc.get("roof_at", {}) as Dictionary).get(str(sp.roof), [0.0, 0.0])
		Chunks.hang(kit, c, sp.roof, Transform3D(Basis.IDENTITY, Vector3(float(ra[0]) * lx, h, float(ra[1]) * lz)), lz - 1.0, lx - 1.0, h)


## One upper window slot (`x` the front, `wy` and `z` the slot's middle,
## `storey` from 1, `col` its column): the stack's balcony under it, or a bay
## window in its place (true: the slot is taken, no pane or sill here).
static func upper(kit, c: Dictionary, fs: Dictionary, sp: Dictionary, x: float, wy: float, z: float, storey: int, col: int) -> bool:
	if storey < 1:
		return false
	match str(sp.uppers):
		"balconies":
			if col == int(sp.col) or col == int(sp.col2):
				Facade.balcony(kit, c.pal, fs, x, wy, z)
		"bay":
			if col == int(sp.col) and _h(int(c.i), storey, 39) < float(recipe().get("bay_share", 0.6)):
				Chunks.hang(kit, c, "bay", Transform3D(Basis.IDENTITY, Vector3(x, wy, z)))
				return true
	return false


# ---------------------------------------------------------------- a stair street

## A stair's flights in whole steps: `climb` m in two flights. { n (steps a
## flight), rise, run, len (a flight's run), half (the reach along the wall
## each side of its middle, landings and all) }.
static func stair_size(sc: Dictionary, climb: float) -> Dictionary:
	var n := maxi(2, int(ceil(climb * 0.5 / float(sc.rise))))
	var run := float(sc.run)
	return { "n": n, "rise": climb * 0.5 / float(n), "run": run, "len": float(n) * run,
		"half": float(n) * run * 0.5 + float(sc.landing_m) }


## The line a body walks up stair `s` (HeightsCity.stair_spots), in the
## stair's own frame: from the street at its foot, up the outer flight, across
## the landing, up the inner flight and in along the deck to the upper street.
static func stair_walk(s: Dictionary, sc: Dictionary) -> PackedVector3Array:
	var w := float(sc.lane_w)
	var lg := float(sc.landing_m)
	var t := float(s.len)
	var yb := float(s.bottom)
	var yt := float(s.top)
	var ym := (yb + yt) * 0.5
	var xo := w + float(sc.spine_m) + w * 0.5
	var xi := w * 0.5
	var zt := -t * 0.5 - lg * 0.5
	var out := PackedVector3Array([Vector3(xo, yb, zt)])
	var steps := maxi(2, int(t))
	for j in steps + 1:
		var f := float(j) / float(steps)
		out.append(Vector3(xo, lerpf(yb, ym, f), lerpf(-t * 0.5, t * 0.5, f)))
	out.append(Vector3(xo, ym, t * 0.5 + lg * 0.5))
	out.append(Vector3(xi, ym, t * 0.5 + lg * 0.5))
	for j in steps + 1:
		var f := float(j) / float(steps)
		out.append(Vector3(xi, lerpf(ym, yt, f), lerpf(t * 0.5, -t * 0.5, f)))
	out.append(Vector3(xi, yt, zt))
	var x_end := float(s.x_end)
	var k := 0
	while float(k) * 1.0 < xi - x_end - 0.3:
		out.append(Vector3(xi - float(k), yt, zt))
		k += 1
	out.append(Vector3(x_end + 0.3, yt, zt))
	return out


## Stair `s`'s solid masses, [frame in the stair's own, size]: the landing on
## its pier, the deck and its pier, the two flights (boxes on the slope). What
## the ship's ground takes, and what the headroom is measured under.
static func stair_boxes(s: Dictionary, sc: Dictionary) -> Array:
	var w := float(sc.lane_w)
	var lg := float(sc.landing_m)
	var slab := float(sc.slab_m)
	var t := float(s.len)
	var yb := float(s.bottom)
	var yt := float(s.top)
	var ym := (yb + yt) * 0.5
	var full := w * 2.0 + float(sc.spine_m)
	var x_end := float(s.x_end)
	var zt := -t * 0.5 - lg * 0.5
	var out: Array = [
		[Transform3D(Basis.IDENTITY, Vector3(full * 0.5, (yb + ym) * 0.5, t * 0.5 + lg * 0.5)), Vector3(full, ym - yb, lg)],
		[Transform3D(Basis.IDENTITY, Vector3((w + x_end) * 0.5, yt - slab * 0.5, zt)), Vector3(w - x_end, slab, lg)],
		[Transform3D(Basis.IDENTITY, Vector3(w * 0.5, (yb + yt - slab) * 0.5, zt)), Vector3(w, yt - slab - yb, lg)]]
	for fl in [[w + float(sc.spine_m) + w * 0.5, -t * 0.5, t * 0.5, yb, ym], [w * 0.5, t * 0.5, -t * 0.5, ym, yt]]:
		var g := _slope(float(fl[1]), float(fl[2]), float(fl[3]), float(fl[4]))
		var basis: Basis = g.basis
		out.append([Transform3D(basis, Vector3(float(fl[0]), g.mid.y, g.mid.z) - basis.y * slab * 0.5), Vector3(w, slab, float(g.len))])
	return out


## A flight's slope from (z0, y0) up to (z1, y1): { basis (its +Z along the
## slope, +Y off it), mid (x 0), len }.
static func _slope(z0: float, z1: float, y0: float, y1: float) -> Dictionary:
	var th := atan2(y1 - y0, absf(z1 - z0))
	return { "basis": Basis(Vector3.RIGHT, -th * signf(z1 - z0)), "mid": Vector3(0, (y0 + y1) * 0.5, (z0 + z1) * 0.5),
		"len": Vector2(z1 - z0, y1 - y0).length() }


## A rail from `p0` to `p1` (its foot line): a top bar `rh` up, a post every
## `post_m` (`first`: one at p0 too), and one thin collider.
static func _rail(kit, metal: Material, p0: Vector3, p1: Vector3, rh: float, post_m: float, first := true) -> void:
	var dlt := p1 - p0
	var length := dlt.length()
	if length < 0.3:
		return
	var zd := dlt / length
	var xd := Vector3.UP.cross(zd).normalized()
	var basis := Basis(xd, zd.cross(xd), zd)
	var mid := (p0 + p1) * 0.5
	kit.part(kit.box(0.06, 0.06, snappedf(length, 0.01)), metal, mid + Vector3.UP * rh, basis)
	var n := maxi(1, int(ceil(Vector2(dlt.x, dlt.z).length() / post_m)))
	var post: Mesh = kit.box(0.06, rh, 0.06)
	for j in range(0 if first else 1, n + 1):
		kit.part(post, metal, p0.lerp(p1, float(j) / float(n)) + Vector3.UP * rh * 0.5)
	kit.add_collider(kit._xf * Transform3D(basis, mid + Vector3.UP * rh * 0.5), Vector3(0.1, rh, length))


## One flight in lane `xc` from (z0, y0) up to (z1, y1) in `n` steps: the
## steps, the stringer under them, a rail each side, and the slope a body
## walks (a body only steps 0.12 m: the slope runs a third of a step over the
## steps' line, so its foot and head meet the street and the landing).
static func _flight(kit, sc: Dictionary, m: Dictionary, xc: float, z0: float, z1: float, y0: float, y1: float, n: int, far: bool) -> void:
	var w := float(sc.lane_w)
	var slab := float(sc.slab_m)
	var g := _slope(z0, z1, y0, y1)
	var basis: Basis = g.basis
	var mid := Vector3(xc, g.mid.y, g.mid.z)
	var length := snappedf(float(g.len), 0.01)
	if far:
		kit.part(kit.box(w, slab, length), m.struct, mid - basis.y * slab * 0.5, basis)
		return
	var dirn := signf(z1 - z0)
	var rise := (y1 - y0) / float(n)
	var run := absf(z1 - z0) / float(n)
	var step: Mesh = kit.box(w, snappedf(rise * 2.0, 0.01), snappedf(run, 0.01))
	for j in n:
		kit.part(step, m.tread, Vector3(xc, y0 + float(j) * rise, z0 + dirn * (float(j) + 0.5) * run))
	# (4 cm narrower a side than the steps, its top inside their undersides.)
	kit.part(kit.box(w - 0.08, slab, length), m.struct, mid + Vector3.DOWN * rise * 0.9 - basis.y * slab * 0.5, basis)
	kit.add_collider(kit._xf * Transform3D(basis, mid + Vector3.UP * rise * 0.3 - basis.y * 0.15), Vector3(w, 0.3, float(g.len)))
	for e: float in [-1.0, 1.0]:
		var rx := xc + e * (w * 0.5 - 0.04)
		_rail(kit, m.metal, Vector3(rx, y0 + rise * 0.5, z0), Vector3(rx, y1 + rise * 0.5, z1), float(sc.rail_h), float(sc.post_m))


## A pier under a flight in lane `xc` at `z`, up to the stringer (`y`: the
## steps' line there).
static func _pier(kit, sc: Dictionary, m: Dictionary, xc: float, z: float, yb: float, y: float, far: bool) -> void:
	var ph := snappedf(y - 0.45 - yb, 0.01)
	if ph < 1.0:
		return
	var mesh: Mesh = kit.box(float(sc.lane_w) - 0.3, ph, float(sc.pier_m))
	if far:
		kit.part(mesh, m.struct, Vector3(xc, yb + ph * 0.5, z))
	else:
		kit.solid_part(mesh, m.struct, Vector3(xc, yb + ph * 0.5, z))


## Stair street `s` (HeightsCity.stair_spots) on `kit` (kit._xf: the stair's
## frame: +X out from the rock, +Z along the wall, y the rock's own). The
## outer flight climbs along the wall from the street to a landing half way
## up; the inner flight comes back over to the deck, which runs in across the
## upper shelf's rail. `m`: { struct (the stone it is built of), tread (its
## steps and landings: the shelf's paving), metal, lamp }. `c`: the chunk
## kit's paints for its shrine (null: none). `far`: slopes for flights, no
## steps, rails or shrine; nothing solid.
static func stair(kit, s: Dictionary, sc: Dictionary, m: Dictionary, c = null, far := false) -> void:
	var w := float(sc.lane_w)
	var sp := float(sc.spine_m)
	var lg := float(sc.landing_m)
	var slab := float(sc.slab_m)
	var rh := float(sc.rail_h)
	var post_m := float(sc.post_m)
	var t := float(s.len)
	var n := int(s.n)
	var yb := float(s.bottom)
	var yt := float(s.top)
	var ym := (yb + yt) * 0.5
	var full := w * 2.0 + sp
	var xo := w + sp + w * 0.5
	var xi := w * 0.5
	var x_end := float(s.x_end)
	_flight(kit, sc, m, xo, -t * 0.5, t * 0.5, yb, ym, n, far)
	_flight(kit, sc, m, xi, t * 0.5, -t * 0.5, ym, yt, n, far)
	_pier(kit, sc, m, xo, -t * 0.5 + t * 0.6, yb, lerpf(yb, ym, 0.6), far)
	for f: float in [0.34, 0.67]:
		_pier(kit, sc, m, xi, t * 0.5 - t * f, yb, lerpf(ym, yt, f), far)
	# The landing half way up: one slab on a pier (4 cm inside it all round).
	var zm := t * 0.5 + lg * 0.5
	kit.part(kit.box(full, slab, lg), m.tread, Vector3(full * 0.5, ym - slab * 0.5, zm))
	var mh := snappedf(ym - slab * 0.5 - yb, 0.01)
	kit.part(kit.box(full - 0.08, mh, lg - 0.08), m.struct, Vector3(full * 0.5, yb + mh * 0.5, zm))
	# The deck at the top, in across the upper shelf's rail, and the pier under its head.
	var zt := -t * 0.5 - lg * 0.5
	kit.part(kit.box(snappedf(w - x_end, 0.01), slab, lg), m.tread, Vector3((w + x_end) * 0.5, yt - slab * 0.5, zt))
	var th := snappedf(yt - slab * 0.5 - yb, 0.01)
	kit.part(kit.box(w - 0.08, th, lg - 0.08), m.struct, Vector3(w * 0.5, yb + th * 0.5, zt))
	# The lamp on the landing's far corner (far off: its glow).
	var lh := float(sc.lamp_h)
	var lamp_at := Vector3(full - 0.25, ym, t * 0.5 + lg - 0.25)
	kit.part(kit.box(0.45, 0.25, 0.45), m.lamp, lamp_at + Vector3(0, lh + 0.125, 0))
	if far:
		return
	kit.part(kit.box(0.14, lh, 0.14), m.metal, lamp_at + Vector3(0, lh * 0.5, 0))
	# Solid: the landing on its pier, the deck, its pier. (Not drawn, so the
	# landing and the deck lap 6 cm under the head of the flight that meets them:
	# a body on the joint never falls through it, RENDER_RULES 7b.)
	var lap := Vector3(0, 0, 0.06)
	var masses := stair_boxes(s, sc)
	kit.add_collider(kit._xf * (masses[0][0] as Transform3D).translated(-lap * 0.5), (masses[0][1] as Vector3) + lap)
	kit.add_collider(kit._xf * (masses[1][0] as Transform3D).translated(lap * 0.5), (masses[1][1] as Vector3) + lap)
	kit.add_collider(kit._xf * (masses[2][0] as Transform3D), masses[2][1])
	# Rails: round the landing's three open sides, along the deck and across its head.
	var ze := t * 0.5 + lg - 0.04
	_rail(kit, m.metal, Vector3(0.04, ym, ze), Vector3(full - 0.04, ym, ze), rh, post_m)
	_rail(kit, m.metal, Vector3(full - 0.04, ym, t * 0.5), Vector3(full - 0.04, ym, ze), rh, post_m, false)
	_rail(kit, m.metal, Vector3(0.04, ym, t * 0.5), Vector3(0.04, ym, ze), rh, post_m, false)
	var zo := zt - lg * 0.5 + 0.04
	_rail(kit, m.metal, Vector3(x_end + 0.6, yt, zo), Vector3(w - 0.04, yt, zo), rh, post_m)
	_rail(kit, m.metal, Vector3(x_end + 0.6, yt, -t * 0.5 - 0.04), Vector3(0.04, yt, -t * 0.5 - 0.04), rh, post_m)
	_rail(kit, m.metal, Vector3(w - 0.04, yt, zo), Vector3(w - 0.04, yt, -t * 0.5), rh, post_m, false)
	# A shrine at its foot, on the street face of the deck's pier.
	if c != null:
		Chunks.hang(kit, c, "shrine", Transform3D(Basis.IDENTITY, Vector3(w - 0.04, yb, zt)))
