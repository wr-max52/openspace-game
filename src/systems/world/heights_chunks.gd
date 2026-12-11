extends RefCounted
## The Red City's chunk kit (issue #1251, epic #1250): named chunks, each a few
## boxes hung on a wall face, and a recipe a kind of building that says which
## chunks it takes and how often. Chunks and recipes are data
## (content/look/heights_chunks.json, where the piece format is written down);
## this is the one function that hangs a chunk on a face (hang) and the recipe
## reader for the quarter's homes (home_plan, home, yard).
##
## A face is a frame on a wall in the building's own frame (kit._xf): +X out of
## the wall, +Y up, +Z along it. A chunk only knows that frame, so the same
## chunk hangs on any side of any building. Every piece goes through the town
## building kit in one of the look's shared materials (HeightsCity.facade_pal),
## so a wedge stays a mesh a material and a chunk never costs a draw.

const DATA := "res://content/look/heights_chunks.json"
const Facade := preload("res://src/systems/world/heights_facade.gd")
const TownBuildings := preload("res://src/systems/world/town_buildings.gd")

static var _data := {}
static var _compiled := {}      # chunk name -> [piece]
static var _terms := {}         # "0.5*w-0.2" -> [const, w, d, h, l]

const VARS := { "w": 1, "d": 2, "h": 3, "l": 4 }


static func data() -> Dictionary:
	if _data.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		_data = d if d is Dictionary else {}
	return _data


static func names() -> Array:
	return (data().get("chunks", {}) as Dictionary).keys()


static func chunk(name: String) -> Dictionary:
	return (data().get("chunks", {}) as Dictionary).get(name, {})


static func recipe(kind: String) -> Dictionary:
	return (data().get("recipes", {}) as Dictionary).get(kind, {})


## 0 to 1, the same every run for the same three numbers.
static func _h(a: int, b: int, c: int) -> float:
	return float(absi(hash([a, b, c, 409])) % 10007) / 10007.0


# ---------------------------------------------------------------- numbers

## A piece's number as [const, w, d, h, l]: a plain number, or a sum of terms
## ("0.5*w-0.2", "h-0.4", "-0.5*d+1.4").
static func _coef(v) -> PackedFloat32Array:
	if not (v is String):
		return PackedFloat32Array([float(v), 0.0, 0.0, 0.0, 0.0])
	var key: String = v
	if _terms.has(key):
		return _terms[key]
	var out := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])
	var txt := key.replace(" ", "").replace("-", "+-")
	for term in txt.split("+", false):
		var num := 1.0
		var slot := 0
		for f in term.split("*", false):
			var name := f.trim_prefix("-")
			if f.begins_with("-"):
				num = -num
			if VARS.has(name):
				slot = int(VARS[name])
			else:
				num *= float(name)
		out[slot] += num
	_terms[key] = out
	return out


static func _val(c: PackedFloat32Array, env: PackedFloat32Array) -> float:
	return c[0] + c[1] * env[1] + c[2] * env[2] + c[3] * env[3] + c[4] * env[4]


## A chunk's pieces read once: numbers as coefficients, the rest as given.
static func _pieces(name: String) -> Array:
	if _compiled.has(name):
		return _compiled[name]
	var out: Array = []
	for p in chunk(name).get("pieces", []):
		var q := { "mat": str(p.get("mat", "trim")), "mirror": bool(p.get("mirror", false)), "solid": bool(p.get("solid", false)),
			"tilt": float(p.get("tilt", 0.0)), "yaw": float(p.get("yaw", 0.0)), "squash": float(p.get("squash", 1.0)),
			"stack": p.get("stack", [1, 0.0]), "row": p.get("row", [1, 0.0]), "glyphs": p.get("glyphs", []),
			"axis": str(p.get("axis", "y")), "gm": str(p.get("glyph_mat", "letters")) }
		q["at"] = [_coef(p.at[0]), _coef(p.at[1]), _coef(p.at[2])]
		if p.has("cyl"):
			q["cyl"] = [_coef(p.cyl[0]), _coef(p.cyl[1]), _coef(p.cyl[2]), int(p.cyl[3])]
		else:
			q["size"] = [_coef(p.size[0]), _coef(p.size[1]), _coef(p.size[2])]
		out.append(q)
	_compiled[name] = out
	return out


# ---------------------------------------------------------------- hanging

## What a building's chunks are painted with: the look's palette, the
## building's scheme (HeightsFacade.scheme), its own wall and door.
static func paints(pal: Dictionary, i: int, wall: Material, door: Material) -> Dictionary:
	return { "pal": pal, "s": Facade.scheme(pal, i), "wall": wall, "door": door, "i": i }


static func _mat(kit, c: Dictionary, key: String) -> Material:
	var pal: Dictionary = c.pal
	var s: Dictionary = c.s
	# Issue #1263: a sign's own picks from the same palette (HeightsSigns.paint_x).
	var x = c.get("x")
	if x != null and (x as Dictionary).has(key):
		return x[key]
	match key:
		"neon": return s.neon
		"neon2": return s.neon2
		"kind", "ad": return s.cloth
		"kind_glow", "sky": return s.bulb
		"wall2": return c.wall
		"wall": return c.wall
		"door": return c.door
		"foot": return (pal.trims as Array)[(pal.trims as Array).size() - 1]
		"trim": return s.trim
		"trim2": return s.trim2
		"shutter": return s.shutter_m
		"board": return s.board
		"cloth": return s.cloth
		"cloth2": return s.cloth2
		"bulb": return s.bulb
		"lit": return kit.window_glow
		"glow": return kit.door_glow
		"glass": return pal.glass
		"plant": return pal.plant
		"letters": return pal.letters
		"tile":
			var sh: Array = pal.shutters
			return sh[1 + absi(hash([c.i, 83])) % maxi(1, sh.size() - 1)] if sh.size() > 1 else sh[0]
	# (A recipe's own paints by name, the look's too: the works' hazard, base, hot, band.)
	if c.has("own") and (c.own as Dictionary).has(key):
		return c.own[key]
	return pal.metal


## Hang chunk `name` on `face` (a frame in the building's own: +X out of the
## wall, the origin at the slot's middle). `w`: the face's width, `d`: the
## building's depth behind it, `h`: the wall's height, `l`: the lane in front.
## Returns how many pieces it queued.
static func hang(kit, c: Dictionary, name: String, face: Transform3D, w := 0.0, d := 0.0, h := 0.0, l := 0.0) -> int:
	var env := PackedFloat32Array([1.0, w, d, h, l])
	var n := 0
	for q: Dictionary in _pieces(name):
		var mat := _mat(kit, c, q.mat)
		var at: Array = q.at
		var u := _val(at[0], env)
		var y := _val(at[1], env)
		var o := _val(at[2], env)
		var mesh: Mesh
		var basis := Basis.IDENTITY
		var size := Vector3.ZERO
		if q.has("cyl"):
			var cy: Array = q.cyl
			var length := snappedf(_val(cy[2], env), 0.05)
			mesh = kit.cyl(snappedf(_val(cy[0], env), 0.05), snappedf(_val(cy[1], env), 0.05), length, int(cy[3]))
			match str(q.axis):
				"u": basis = TownBuildings.AXIS_Z
				"o": basis = TownBuildings.AXIS_X
			if float(q.squash) != 1.0:
				basis = Basis.from_scale(Vector3(1.0, float(q.squash), 1.0)) * basis
		else:
			var sz: Array = q.size
			size = Vector3(snappedf(_val(sz[2], env), 0.01), snappedf(_val(sz[1], env), 0.01), snappedf(_val(sz[0], env), 0.01))
			if size.x < 0.01 or size.y < 0.01 or size.z < 0.01:
				continue
			mesh = kit.box(size.x, size.y, size.z)
		if float(q.tilt) != 0.0:
			basis = Basis(Vector3.BACK, float(q.tilt)) * basis
		if float(q.yaw) != 0.0:
			basis = Basis(Vector3.UP, float(q.yaw)) * basis
		var stack: Array = q.stack
		var row: Array = q.row
		for side: float in ([1.0, -1.0] if q.mirror else [1.0]):
			for sy in int(stack[0]):
				for sx in int(row[0]):
					var pos := Vector3(o, y + float(sy) * float(stack[1]), side * (u + float(sx) * float(row[1])))
					kit._at(face, mesh, mat, pos, basis)
					n += 1
					if q.solid:
						kit.add_collider(kit._xf * face * Transform3D(basis, pos), size)
		var gl: Array = q.glyphs
		if gl.size() >= 2:
			var was: Transform3D = kit._xf
			kit._xf = was * face
			Facade.glyphs(kit, _mat(kit, c, str(q.gm)), o + size.x * 0.5, y, u, int(gl[0]), float(gl[1]), int(c.i), 2)
			kit._xf = was
	return n


## A face of a box `lx` deep and `lz` wide standing on the origin (+X its
## front): 0 front, 1 back, 2 left (+Z), 3 right. [frame at the wall's foot,
## its middle; the face's width; the depth behind it].
static func face_of(side: int, lx: float, lz: float) -> Array:
	match side:
		1: return [Transform3D(Basis(Vector3.UP, PI), Vector3(-lx * 0.5, 0, 0)), lz, lx]
		2: return [Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(0, 0, lz * 0.5)), lx, lz]
		3: return [Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0, -lz * 0.5)), lx, lz]
	return [Transform3D(Basis.IDENTITY, Vector3(lx * 0.5, 0, 0)), lz, lx]


# ---------------------------------------------------------------- recipes

## One name of a [name, weight] list, by a hash of the building: `mix` scales
## the weights of the names it lists (a street's own leaning), `wall_h` drops
## what needs a higher wall.
static func pick(list: Array, mix: Dictionary, i: int, salt: int, wall_h := 99.0) -> String:
	var sum := 0.0
	var ws: Array = []
	for e in list:
		var nm := str(e[0])
		var wt := float(e[1]) * float(mix.get(nm, 1.0))
		if float(chunk(nm).get("need_h", 0.0)) > wall_h:
			wt = 0.0
		ws.append(wt)
		sum += wt
	if sum <= 0.0:
		return "none"
	var r := _h(i, salt, 3) * sum
	for k in list.size():
		r -= float(ws[k])
		if r < 0.0:
			return str(list[k][0])
	return str(list[list.size() - 1][0])


## Issue #1263: a mix with every sign chunk's weight leaned by the building's
## `bustle` (0 to 1, HeightsSigns): the `signs` block's weight_x from a quiet
## lane to an artery. `driven`: on a street traffic drives a sign that hangs
## low (`low`) is left out.
static var _sign_names: Array = []
static func sign_mix(mix: Dictionary, bustle: float, driven: bool) -> Dictionary:
	if _sign_names.is_empty():
		for nm in names():
			if chunk(nm).has("sign"):
				_sign_names.append(nm)
	var wx: Array = (data().get("signs", {}) as Dictionary).get("weight_x", [1.0, 1.0])
	var x := lerpf(float(wx[0]), float(wx[1]), clampf(bustle, 0.0, 1.0))
	var out := mix.duplicate()
	for nm in _sign_names:
		out[nm] = 0.0 if driven and bool(chunk(nm).get("low", false)) else float(mix.get(nm, 1.0)) * x
	return out


## The mix a street takes (the recipe's `mixes`, by the street's number).
static func mix_of(rc: Dictionary, street: int) -> Dictionary:
	var ms: Array = rc.get("mixes", [])
	if ms.is_empty():
		return {}
	return ms[absi(hash([street, 91])) % ms.size()]


## What home `i` is made of, with nothing built: { variant, mix, foot, door, dz,
## over, windows: [[name, z, y]], wall: [name, z], ground: [name, z], roof,
## lane, set: every chunk's name, in order }. `kind`: its box (block, stepped,
## long, round); `lz` its front's width, `hb` its wall's height, `dz` where its
## door stands, `lane`: the lane in front (0: a street that is driven).
## `bustle` (issue #1263; -1: not known): its signs' weights lean with it.
static func home_plan(i: int, kind: String, street: int, lz: float, hb: float, dz: float, lane := 0.0, bustle := -1.0) -> Dictionary:
	var rc := recipe("home")
	var mixd := mix_of(rc, street)
	var mix: Dictionary = mixd.get("x", {})
	if bustle >= 0.0:
		mix = sign_mix(mix, bustle, lane <= 0.0)
	var variant := pick((rc.get("variants", {}) as Dictionary).get(kind, [[kind, 1]]), mix, i, 1)
	if variant == "balcony" and float(chunk("balcony").get("need_h", 0.0)) > hb:
		variant = "flat"
	var own: Dictionary = rc.get(variant, {})
	var lists := func(slot: String) -> Array: return own.get(slot, rc.get(slot, []))
	var out := { "variant": variant, "mix": str(mixd.get("name", "")), "windows": [], "wall": [], "ground": [] }
	var half := lz * 0.5
	out["foot"] = pick(lists.call("foot"), mix, i, 2)
	var door := pick(lists.call("door"), mix, i, 3)
	var dh := float(chunk(door).get("half", 0.9))
	if dh + 0.3 > half:
		door = "panel"
		dh = float(chunk(door).get("half", 0.9))
	dz = clampf(dz, -half + dh + 0.25, half - dh - 0.25)
	out["door"] = door
	out["dz"] = dz
	out["over"] = pick(lists.call("over"), mix, i, 4, hb)
	# Windows: the first on the door's roomier side, a second on the other.
	var win_y := float(own.get("window_y", minf(hb * 0.58, hb - 1.0)))
	var taken: Array = [[dz, dh]]
	var first := -1.0 if dz > 0.0 else 1.0
	var w1 := pick(lists.call("window"), mix, i, 5)
	for k in 2:
		if k == 1 and _h(i, 6, 0) >= float(rc.get("window2_share", 0.0)):
			break
		var nm := w1 if k == 0 or _h(i, 7, 0) < 0.7 else pick(lists.call("window"), mix, i, 8)
		if nm == "none":
			continue
		var wh := float(chunk(nm).get("half", 0.8))
		var z := dz + (first if k == 0 else -first) * (dh + wh + 0.3)
		if absf(z) + wh > half - 0.25:
			continue
		(out.windows as Array).append([nm, z, win_y])
		taken.append([z, wh])
	# A wall chunk in the widest stretch of bare wall, if it fits.
	var wall := pick(lists.call("wall"), mix, i, 9, hb)
	if wall != "none":
		var wl := float(chunk(wall).get("half", 0.5))
		if wl <= 0.0:
			out["wall"] = [wall, 0.0]
		else:
			var gap := _gap(taken, -half + 0.2, half - 0.2)
			if gap.y - gap.x >= wl * 2.0 + 0.2:
				out["wall"] = [wall, (gap.x + gap.y) * 0.5 if wl > 0.4 else (gap.x + wl + 0.15 if absf(gap.x) > absf(gap.y) else gap.y - wl - 0.15)]
				taken.append([float(out.wall[1]), wl])
	# Something on the ground: a pot by the door, the rest under a window.
	var ground := pick(lists.call("ground"), mix, i, 10)
	if ground != "none":
		var gh := float(chunk(ground).get("half", 0.8))
		var gz := dz - first * (dh + gh + 0.1)
		var room := true
		for t in taken.slice(1):
			room = room and absf(float(t[0]) - gz) > float(t[1]) + gh - 0.5
		if gh > 0.5 or absf(gz) + gh > half - 0.1 or not room:
			gz = float(out.windows[0][1]) if not (out.windows as Array).is_empty() else 99.0
		if absf(gz) + gh <= half - 0.1 and absf(gz - dz) >= dh + gh:
			var clear := (out.wall as Array).is_empty() or absf(float(out.wall[1]) - gz) > gh + 0.4 or str(out.wall[0]) == "corner_stones"
			if clear:
				out["ground"] = [ground, gz]
	out["roof"] = "none" if variant == "round" else pick(lists.call("roof"), mix, i, 11)
	out["lane"] = pick(lists.call("lane"), mix, i, 12) if lane > 0.0 and hb >= float(rc.get("lane_h", 3.6)) else "none"
	var names: Array = [variant, out.foot, door, out.over, out.roof, out.lane]
	for wn in out.windows:
		names.append(wn[0])
	for e in [out.wall, out.ground]:
		if not (e as Array).is_empty():
			names.append(e[0])
	out["set"] = names.filter(func(nm): return str(nm) != "none")
	return out


## The widest free stretch [from, to] of a wall from `lo` to `hi` with `taken`
## ([middle, half]) on it.
static func _gap(taken: Array, lo: float, hi: float) -> Vector2:
	var cuts: Array = taken.duplicate()
	cuts.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	var best := Vector2(lo, lo)
	var at := lo
	for t in cuts:
		var a := float(t[0]) - float(t[1])
		if a - at > best.y - best.x:
			best = Vector2(at, a)
		at = maxf(at, float(t[0]) + float(t[1]))
	if hi - at > best.y - best.x:
		best = Vector2(at, hi)
	return best


## Dress a quarter home (HeightsCity.home, in its frame: +X its door side)
## from its plan: `lx` deep, `lz` wide, its wall `hb` high. `roof_at`: where
## its roof chunk stands (the roof's middle; a terrace house's is its terrace),
## `roof_w`, `roof_d` that roof's size; `upper`: the frame of an upper storey's
## front at window height (a terrace house), or null.
static func home(kit, c: Dictionary, plan: Dictionary, lx: float, lz: float, hb: float, lane: float,
		roof_at: Transform3D, roof_w: float, roof_d: float, upper = null) -> void:
	var front := Transform3D(Basis.IDENTITY, Vector3(lx * 0.5, 0, 0))
	var on := func(z: float, y := 0.0) -> Transform3D: return front * Transform3D(Basis.IDENTITY, Vector3(0, y, z))
	if str(plan.foot) != "none":
		hang(kit, c, plan.foot, front, lz, lx, hb)
	var dz: float = plan.dz
	hang(kit, c, plan.door, on.call(dz), lz, lx, hb)
	if str(plan.over) != "none":
		hang(kit, c, plan.over, on.call(dz), lz, lx, hb)
	for wn in plan.windows:
		hang(kit, c, wn[0], on.call(float(wn[1]), float(wn[2])), lz, lx, hb)
	if upper != null:
		hang(kit, c, pick(recipe("home").window, {}, int(c.i), 13), upper, lz, lx, hb)
	if not (plan.wall as Array).is_empty():
		hang(kit, c, plan.wall[0], on.call(float(plan.wall[1])), lz, lx, hb)
	if not (plan.ground as Array).is_empty():
		hang(kit, c, plan.ground[0], on.call(float(plan.ground[1])), lz, lx, hb)
	if str(plan.roof) != "none":
		hang(kit, c, plan.roof, roof_at, roof_w, roof_d, hb)
	if str(plan.lane) != "none":
		hang(kit, c, plan.lane, on.call(-dz * 0.6), lz, lx, hb, lane)


## A walled yard on a lot that stands empty (kit._xf: the lot's middle, +X its
## lane): a low wall round three sides, a post each side of its open front, a
## tree in a back corner.
static func yard(kit, c: Dictionary, w: float, dp: float) -> void:
	hang(kit, c, "yard", Transform3D.IDENTITY, w, dp, 0.0)
