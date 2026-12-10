extends RefCounted
## The Red Heights' buildings dressed: every block, tower, home and shack of
## HeightsCity gets a design pass, a variation picked by a hash of the building
## (scheme), so neighbours differ and the same building is the same every run.
## Numbers in content/look/heights_city.json `facade`; the materials are a
## short palette a look (HeightsCity.facade_pal), so a wedge stays a mesh a
## material. Everything is boxes, cylinders and balls queued on the town
## building kit in the building's frame (kit._xf: its base on the origin, +X
## its street side), never a node, a light or a shader.
##
##   stone  a cornice and pilasters or quoins in a trim paint, sills and lintels
##          round every window, shutters (open by a lit window, shut on a dark
##          one), balconies with a rail and a pot, a shop at the ground floor (a
##          sign board with lettering, a striped awning or a festoon of bulbs,
##          planters, a hanging sign), banners, a tank, a garden, solar panels or
##          washing on the roof
##   noir   neon runners up the front corners and under the roof, ribs between
##          the window columns, a fire escape up one column, wall units, a glyph
##          sign over the shop and one on the roof, banners with a neon edge
##   tower  neon runners up every section's corners (noir), pilasters and a
##          cornice a section (stone), a tall blade sign of glyphs (noir)
##   home   shutters, planters at the door, a festoon along the front, something
##          on the roof
##   shack  washing, a tarp on the roof, a festoon, a pot at the door
##
## No face here lies in another's plane (docs/RENDER_RULES.md 7b): each piece
## stands 2 cm or more proud of what it is on, or meets it back to back.

## Off: the city as it was before the design pass (a probe's A/B, the tests'
## budget over plain).
static var off := false

## Strokes of a glyph in a cell 1 wide and 1 tall (centre origin): [y, z, tall].
## A glyph is three to five of them, picked by a hash (an alien script, so no
## real word ever shows).
const STROKES := [
	[0.5, 0.0, false], [0.0, 0.0, false], [-0.5, 0.0, false],
	[0.25, 0.5, true], [-0.25, 0.5, true], [0.25, -0.5, true], [-0.25, -0.5, true], [0.0, 0.0, true]]


## 0 to 1, the same every run for the same three numbers.
static func _h(a: int, b: int, c: int) -> float:
	return float(absi(hash([a, b, c, 211])) % 10007) / 10007.0


static func pick(list: Array, i: int):
	return list[absi(i) % list.size()]


## A building's design: which pieces it has and in which of its look's colours.
static func scheme(pal: Dictionary, i: int) -> Dictionary:
	var f: Dictionary = pal.f
	var r := func(salt: int) -> int: return absi(hash([i, salt, 17]))
	var trim_k: int = r.call(1)
	var cloth_k: int = r.call(3)
	var neon_k: int = r.call(9)
	var s := {
		"i": i,
		"trim_i": trim_k % (pal.trims as Array).size(),
		"trim": pick(pal.trims, trim_k),
		"trim2": pick(pal.trims, trim_k + 1),
		"shutter_m": pick(pal.shutters, r.call(2)),
		"cloth": pick(pal.cloth, cloth_k),
		"cloth2": pick(pal.cloth, cloth_k + 1 + r.call(4) % maxi(1, (pal.cloth as Array).size() - 1)),
		"board": pick(pal.boards, r.call(5)),
		"bulb": pick(pal.bulbs, r.call(6)),
		"awning_pair": pick(pal.awnings, r.call(7)),
		"neon": pick(pal.neons, neon_k) if not (pal.neons as Array).is_empty() else pal.trim,
		"neon2": pick(pal.neons, neon_k + 1) if not (pal.neons as Array).is_empty() else pal.trim,
	}
	for k in ["pilaster", "quoin", "cornice", "shutter", "closed", "balcony", "pot", "shop", "awning", "planter",
			"blade", "banner", "festoon", "roof", "runner", "cap", "rib", "escape", "unit", "glyph", "roof_sign", "lintel"]:
		s[k] = _h(i, k.hash(), 1) < float(f.get(k + "_share", 0.0))
	if s.quoin:
		s.pilaster = false
	s["bal_par"] = int(_h(i, 2, 2) * 2.0)
	return s


# ---------------------------------------------------------------- pieces

## A box between two points, `t` thick: a wire, a cable, a stair's string.
static func _bar(kit, mat: Material, p0: Vector3, p1: Vector3, t: float) -> void:
	var d := p1 - p0
	var length := snappedf(d.length(), 0.05)
	if length < 0.05:
		return
	var x := d.normalized()
	var z := x.cross(Vector3.UP)
	z = Vector3.BACK if z.length_squared() < 0.0001 else z.normalized()
	var y := z.cross(x)
	kit.part(kit.box(length, t, t), mat, (p0 + p1) * 0.5, Basis(x, y, z))


## A festoon of bulbs from `p0` to `p1` (the kit's frame), sagging `sag` m in
## the middle: a wire in a few straight runs and a bulb every `step` m under it.
static func festoon(kit, pal: Dictionary, bulb: Material, p0: Vector3, p1: Vector3, sag: float, step: float, size: float) -> void:
	var length := p0.distance_to(p1)
	var runs := clampi(int(length / 2.5) + 1, 2, 6)
	var prev := p0
	for k in range(1, runs + 1):
		var t := float(k) / float(runs)
		var q := p0.lerp(p1, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
		_bar(kit, pal.metal, prev, q, 0.025)
		prev = q
	var n := maxi(2, int(length / step))
	var bm: Mesh = kit.box(size, size * 1.2, size)
	for k in n:
		var t := (float(k) + 0.5) / float(n)
		kit.part(bm, bulb, p0.lerp(p1, t) - Vector3(0, sag * 4.0 * t * (1.0 - t) + size * 0.75, 0))


## A row of glyphs `n` long on a board's face at x `x` (the face's plane; the
## strokes stand out from it), centred on (y, z), each `cell` m tall.
static func glyphs(kit, mat: Material, x: float, y: float, z: float, n: int, cell: float, seed: int, most := 3) -> void:
	var w := cell * 0.7
	var gap := cell * 0.32
	var t := maxf(0.04, cell * 0.11)
	var hz: Mesh = kit.box(0.03, t, w)
	var vt: Mesh = kit.box(0.03, cell * 0.5, t)
	var z0 := z - (float(n) * (w + gap) - gap) * 0.5 + w * 0.5
	for c in n:
		var code := absi(hash([seed, c, 5])) % 255
		var used := 0
		for k in STROKES.size():
			if (code >> k) & 1 == 0 or used >= most:
				continue
			used += 1
			var sk: Array = STROKES[k]
			var p := Vector3(x + 0.015, y + float(sk[0]) * cell, z0 + float(c) * (w + gap) + float(sk[1]) * w)
			kit.part(vt if sk[2] else hz, mat, p)
		if used < 2:
			kit.part(vt, mat, Vector3(x + 0.015, y + 0.25 * cell, z0 + float(c) * (w + gap)))
			kit.part(hz, mat, Vector3(x + 0.015, y - 0.5 * cell, z0 + float(c) * (w + gap)))


## A pot with a plant in it, standing on y.
static func pot(kit, pal: Dictionary, pot_mat: Material, at: Vector3, s: float) -> void:
	kit.part(kit.box(0.4 * s, 0.36 * s, 0.4 * s), pot_mat, at + Vector3(0, 0.18 * s, 0))
	kit.part(kit.box(0.34 * s, 0.3 * s, 0.34 * s), pal.plant, at + Vector3(0, 0.48 * s, 0), Basis(Vector3.UP, PI * 0.25))


## A cloth banner hung off the wall on a bar at the top (x `x` the wall's face):
## `length` m down from `top`, an emblem and a hem in the second colour; a neon
## edge on a noir one.
static func banner(kit, pal: Dictionary, s: Dictionary, x: float, top: float, z: float, length: float, noir: bool) -> void:
	kit.part(kit.box(1.15, 0.06, 0.06), pal.metal, Vector3(x + 0.575, top, z))
	kit.part(kit.box(0.9, length, 0.04), s.cloth, Vector3(x + 0.62, top - 0.03 - length * 0.5, z))
	kit.part(kit.box(0.5, 0.5, 0.08), s.cloth2, Vector3(x + 0.62, top - 0.75, z))
	kit.part(kit.box(0.9, 0.22, 0.08), s.cloth2, Vector3(x + 0.62, top - length + 0.11, z))
	if noir:
		kit.part(kit.box(0.04, length, 0.06), s.neon, Vector3(x + 1.09, top - 0.03 - length * 0.5, z))


# ---------------------------------------------------------------- a block

## One window slot on a block's street face (x: the face), lit or dark: its
## sill and lintel, shutters, a balcony or a wall unit (`col`: the window's
## column, `storey` its storey).
static func window(kit, pal: Dictionary, s: Dictionary, x: float, wy: float, z: float, lit: bool, storey: int, col: int,
		noir: bool, escape_col: int) -> void:
	if off:
		return
	var i: int = s.i
	if noir:
		if not lit:
			kit.part(kit.box(0.04, 0.8, 1.3), pal.glass, Vector3(x + 0.02, wy, z))
		if s.unit and storey >= 1 and col != escape_col and _h(i, storey * 37 + col, 3) < 0.4:
			var side := 1.0 if _h(i, storey * 37 + col, 4) < 0.5 else -1.0
			kit.part(kit.box(0.55, 0.5, 0.8), pal.metal, Vector3(x + 0.275, wy - 0.12, z + side * 1.15))
			kit.part(kit.box(0.02, 0.38, 0.62), pal.trim, Vector3(x + 0.56, wy - 0.12, z + side * 1.15))
		return
	kit.part(kit.box(0.16, 0.08, 1.62), s.trim, Vector3(x + 0.08, wy - 0.47, z))
	if s.lintel:
		kit.part(kit.box(0.12, 0.16, 1.62), s.trim, Vector3(x + 0.06, wy + 0.5, z))
	if lit:
		if s.shutter:
			for e: float in [-1.0, 1.0]:
				kit.part(kit.box(0.05, 0.8, 0.6), s.shutter_m, Vector3(x + 0.025, wy, z + e * 0.97))
	elif s.shutter and _h(i, storey * 41 + col, 5) < float(pal.f.closed_share):
		kit.part(kit.box(0.06, 0.8, 1.32), s.shutter_m, Vector3(x + 0.03, wy, z))
	else:
		kit.part(kit.box(0.04, 0.8, 1.3), pal.glass, Vector3(x + 0.02, wy, z))
	if s.balcony and storey >= 1 and col % 2 == int(s.bal_par) and _h(i, storey * 31 + col, 6) < 0.85:
		balcony(kit, pal, s, x, wy, z)


## A balcony under a window: a slab, a rail round it, a pot on some.
static func balcony(kit, pal: Dictionary, s: Dictionary, x: float, wy: float, z: float) -> void:
	# A slab and a balustrade round it, in the scheme's trim (the balustrade
	# stands on the slab, back to back with it).
	var half := 1.35
	kit.part(kit.box(1.0, 0.12, half * 2.0), s.trim, Vector3(x + 0.5, wy - 0.66, z))
	kit.part(kit.box(0.05, 0.75, half * 2.0), s.trim, Vector3(x + 0.95, wy - 0.225, z))
	for e: float in [-1.0, 1.0]:
		kit.part(kit.box(0.9, 0.75, 0.05), s.trim, Vector3(x + 0.47, wy - 0.225, z + e * (half - 0.025)))
	if s.pot:
		pot(kit, pal, s.trim2, Vector3(x + 0.7, wy - 0.6, z + (half - 0.4) * (1.0 if _h(s.i, int(wy * 10.0), 7) < 0.5 else -1.0)), 0.8)


## What a block gets after its body, ledges and lit windows (HeightsCity.block,
## the near version): `x` its street face (lx / 2), `dz` its door, `n` its
## window columns, `blade_z` where its noir blade sign hangs (0: none),
## `busy`: a district piece covers its front (a billboard), `stack`: a stack
## on its roof. Returns the escape's column (-1: none) for window().
static func block_front(kit, pal: Dictionary, s: Dictionary, lx: float, lz: float, h: float, fl: float, dz: float, n: int,
		noir: bool, plaza: bool, blade_z: float, busy: bool, stack: bool, market: bool) -> int:
	if off:
		return -1
	var x := lx * 0.5
	var i: int = s.i
	var col_w := lz / float(n)
	if busy:
		s.unit = false
	var escape_col := -1
	if noir:
		if s.runner and h > 6.0:
			var rh := h - 3.4
			for e: float in [-1.0, 1.0]:
				kit.part(kit.box(0.1, rh, 0.1), s.neon, Vector3(x + 0.05, 3.4 + rh * 0.5, e * (lz * 0.5 + 0.05)))
		if s.cap:
			kit.part(kit.box(0.08, 0.1, lz + 0.2), s.neon2, Vector3(x + 0.1, h - 0.45, 0))
		if s.rib and n >= 2 and h > fl * 2.0:
			var rh2 := h - fl - 0.6
			for j in range(1, n):
				# (8 cm proud: the shop sign's face is at 10, its frame at 6.)
				kit.part(kit.box(0.08, rh2, 0.18), pal.trim, Vector3(x + 0.04, fl + rh2 * 0.5, float(j) * col_w - lz * 0.5))
		if s.escape and n >= 2 and h > fl * 3.0 and not busy:
			escape_col = 0 if blade_z > 0.0 else n - 1
			var ze := (float(escape_col) + 0.5) * col_w - lz * 0.5
			if absf(ze - dz) > 1.7:
				fire_escape(kit, pal, x, h, fl, ze)
			else:
				escape_col = -1
		if s.glyph:
			_shop_sign(kit, pal, s, x, lz, dz, blade_z, true)
		if s.roof_sign and not plaza and not stack and lz >= 7.0:
			var bw := snappedf(minf(lz * 0.7, 6.0), 0.2)
			var sx := x - 0.6
			for e: float in [-1.0, 1.0]:
				kit.part(kit.box(0.12, 2.6, 0.12), pal.metal, Vector3(sx - 0.15, h + 1.3, e * bw * 0.4))
			kit.part(kit.box(0.15, 1.5, bw), s.board, Vector3(sx, h + 1.85, 0))
			glyphs(kit, s.neon2, sx + 0.075, h + 1.85, 0.0, maxi(2, int(bw / 0.95)), 0.9, i + 9)
		if s.banner and not s.rib and n >= 2 and h > 9.0:
			var top := minf(h - 1.2, 4.6 + fl * 2.5)
			banner(kit, pal, s, x, top, col_w - lz * 0.5, top - 4.6, true)
		return escape_col
	# --- stone
	if s.cornice:
		# (18 cm proud, so neighbours a tall row's pad apart never meet; a few cm
		# lower a trim, so two trims at one height never share a top.)
		var cy := h - 0.3 - 0.03 * float(s.trim_i)
		kit.part(kit.box(lx + 0.36, 0.3, lz + 0.36), s.trim, Vector3(0, cy, 0))
		kit.part(kit.box(lx + 0.2, 0.12, lz + 0.2), s.trim, Vector3(0, cy - 0.23, 0))
	if s.pilaster:
		for e: float in [-1.0, 1.0]:
			kit.part(kit.box(0.12, h - 0.6, 0.45), s.trim2, Vector3(x + 0.02, (h - 0.6) * 0.5, e * (lz * 0.5 - 0.185)))
	elif s.quoin:
		for e: float in [-1.0, 1.0]:
			for q in 5:
				var lng := q % 2 == 0
				var sxq := 0.62 if lng else 0.36
				var szq := 0.36 if lng else 0.62
				kit.part(kit.box(sxq, 0.26, szq), s.trim2,
					Vector3(x + 0.04 - sxq * 0.5, 0.3 + float(q) * 0.56, e * (lz * 0.5 + 0.04 - szq * 0.5)))
	if s.shop:
		var span := _shop_sign(kit, pal, s, x, lz, dz, 0.0, false)
		if s.awning and not market:
			awning(kit, pal, s, x, lz, dz)
		elif s.festoon:
			festoon(kit, pal, s.bulb, Vector3(x + 0.45, 3.02, -lz * 0.5 + 0.5), Vector3(x + 0.45, 3.02, lz * 0.5 - 0.5),
				0.3, 0.55, 0.12)
		if s.planter:
			for e: float in [-1.0, 1.0]:
				var pz := dz + e * 1.35
				if absf(pz) + 0.3 < lz * 0.5 - 0.5:
					pot(kit, pal, s.trim2, Vector3(x + 0.35, 0.0, pz), 1.25)
		if s.blade:
			var zb := (lz * 0.5 - 0.8) * (-1.0 if dz > 0.0 else 1.0)
			if absf(zb - span.x) > span.y + 0.6:
				kit.part(kit.box(0.9, 0.05, 0.05), pal.metal, Vector3(x + 0.45, 3.75, zb))
				kit.part(kit.box(0.7, 0.55, 0.05), s.board, Vector3(x + 0.55, 3.42, zb))
				kit.part(kit.box(0.36, 0.26, 0.09), pal.letters, Vector3(x + 0.55, 3.42, zb))
	if s.banner and n >= 2 and h > 9.0:
		var top := minf(h - 1.2, 4.6 + fl * 2.5)
		banner(kit, pal, s, x, top, col_w - lz * 0.5, top - 4.6, false)
	if s.roof and not plaza:
		roof_piece(kit, pal, s, lx, lz, h)
	return escape_col


## The shop's sign over the ground floor: a board, its frame, a row of glyphs
## (painted letters on stone, neon on noir), a bulb at each end on stone.
## Kept clear of the blade sign at `blade_z`. Its [middle, half width] along Z.
static func _shop_sign(kit, pal: Dictionary, s: Dictionary, x: float, lz: float, dz: float, blade_z: float, noir: bool) -> Vector2:
	var sw := snappedf(minf(lz * 0.62, 5.2), 0.2)
	var lim := lz * 0.5 - sw * 0.5 - 0.6
	var zc := clampf(dz, -lim, lim) if lim > 0.0 else 0.0
	if blade_z != 0.0 and absf(zc - blade_z) < sw * 0.5 + 1.0:
		sw = snappedf(maxf(1.6, absf(zc - blade_z) * 2.0 - 2.0), 0.2)
		if absf(zc - blade_z) < sw * 0.5 + 1.0:
			zc = clampf(-blade_z * 0.4, -lim, lim)
	if sw < 1.6:
		return Vector2(zc, 0.0)
	kit.part(kit.box(0.06, 0.9, sw + 0.12), s.trim if not noir else pal.metal, Vector3(x + 0.03, 3.78, zc))
	kit.part(kit.box(0.1, 0.8, sw), s.board, Vector3(x + 0.05, 3.78, zc))
	glyphs(kit, s.neon if noir else pal.letters, x + 0.1, 3.78, zc, maxi(2, int(sw / 0.8) - 1), 0.5, s.i, 3 if noir else 2)
	if not noir:
		for e: float in [-1.0, 1.0]:
			kit.part(kit.box(0.14, 0.1, 0.18), s.bulb, Vector3(x + 0.3, 4.12, zc + e * (sw * 0.5 - 0.3)))
			kit.part(kit.box(0.32, 0.04, 0.04), pal.metal, Vector3(x + 0.16, 4.2, zc + e * (sw * 0.5 - 0.3)))
	return Vector2(zc, sw * 0.5)


## A striped awning over the shop: stripes in the scheme's pair of cloths,
## leaning out and down, a hanging valance at the front edge.
static func awning(kit, pal: Dictionary, s: Dictionary, x: float, lz: float, dz: float) -> void:
	var aw := snappedf(minf(lz - 1.4, 6.0), 0.2)
	if aw < 2.0:
		return
	var lim := lz * 0.5 - aw * 0.5 - 0.6
	var zc := clampf(dz, -lim, lim) if lim > 0.0 else 0.0
	var k := maxi(3, int(aw / 0.75))
	var sw := aw / float(k)
	var pair: Array = s.awning_pair
	var tilt := Basis(Vector3.BACK, -0.32)
	for j in k:
		var m: Material = pal.cloth[int(pair[j % 2]) % (pal.cloth as Array).size()]
		var z := zc - aw * 0.5 + (float(j) + 0.5) * sw
		kit.part(kit.box(1.5, 0.05, sw), m, Vector3(x + 0.72, 2.92, z), tilt)
		kit.part(kit.box(0.04, 0.22, sw), m, Vector3(x + 1.44, 2.56, z))


## A fire escape up the front of a noir block, at column z `ze`: a landing at
## every storey from the first, a rail round it and a stair to the next.
static func fire_escape(kit, pal: Dictionary, x: float, h: float, fl: float, ze: float) -> void:
	var half := 1.4
	var st := 1
	var flip := 1.0
	while float(st) * fl + 1.4 < h - 0.6:
		var y := float(st) * fl + 0.3
		kit.part(kit.box(0.95, 0.08, half * 2.0), pal.metal, Vector3(x + 0.475, y, ze))
		kit.part(kit.box(0.04, 0.04, half * 2.0), pal.metal, Vector3(x + 0.93, y + 0.9, ze))
		for e: float in [-1.0, 1.0]:
			kit.part(kit.box(0.9, 0.04, 0.04), pal.metal, Vector3(x + 0.475, y + 0.9, ze + e * (half - 0.02)))
			kit.part(kit.box(0.04, 0.9, 0.04), pal.metal, Vector3(x + 0.93, y + 0.47, ze + e * (half - 0.02)))
		if float(st + 1) * fl + 1.4 < h - 0.6:
			_bar(kit, pal.trim, Vector3(x + 0.55, y + 0.06, ze - flip * (half - 0.35)),
				Vector3(x + 0.55, y + fl - 0.02, ze + flip * (half - 0.35)), 0.05)
			_bar(kit, pal.trim, Vector3(x + 0.31, y + 0.06, ze - flip * (half - 0.35)),
				Vector3(x + 0.31, y + fl - 0.02, ze + flip * (half - 0.35)), 0.05)
		flip = -flip
		st += 1


## One thing on a stone block's flat roof, clear of its plant box and its
## antennas (HeightsCity.block): a tank on legs, washing on a line, a garden of
## planters, or solar panels.
static func roof_piece(kit, pal: Dictionary, s: Dictionary, lx: float, lz: float, h: float) -> void:
	var c := Vector3(lx * 0.18, h, -lz * 0.18)
	match absi(hash([s.i, 9])) % 4:
		0:
			for ex: float in [-1.0, 1.0]:
				for ez: float in [-1.0, 1.0]:
					kit.part(kit.box(0.1, 1.2, 0.1), pal.metal, c + Vector3(ex * 0.55, 0.6, ez * 0.55))
			kit.part(kit.cyl(0.8, 0.8, 1.5, 8), s.trim2, c + Vector3(0, 1.95, 0))
			kit.part(kit.cyl(0.84, 0.6, 0.25, 8), pal.metal, c + Vector3(0, 2.825, 0))
		1:
			for ez: float in [-1.0, 1.0]:
				kit.part(kit.box(0.06, 1.8, 0.06), pal.metal, c + Vector3(0, 0.9, ez * 1.6))
			kit.part(kit.box(0.02, 0.02, 3.2), pal.metal, c + Vector3(0, 1.75, 0))
			for j in 4:
				var cl: Material = pick(pal.cloth, s.i + j)
				var ch := 0.6 + 0.25 * _h(s.i, j, 8)
				kit.part(kit.box(0.04, ch, 0.55), cl, c + Vector3(0, 1.73 - ch * 0.5, -1.15 + float(j) * 0.76))
		2:
			for j in 3:
				var pz := -1.0 + float(j) * 1.0
				kit.part(kit.box(1.4, 0.4, 0.55), s.trim2, c + Vector3(0, 0.2, pz))
				for e: float in [-1.0, 1.0]:
					kit.part(kit.box(0.4, 0.34, 0.4), pal.plant, c + Vector3(e * 0.35, 0.57, pz), Basis(Vector3.UP, PI * 0.25))
		3:
			for j in 2:
				var pz := -0.7 + float(j) * 1.4
				kit.part(kit.box(1.3, 0.35, 0.08), pal.metal, c + Vector3(0, 0.175, pz))
				kit.part(kit.box(1.7, 0.05, 1.1), pal.glass, c + Vector3(0, 0.55, pz), Basis(Vector3.BACK, 0.35))


## A festoon across a street from a block's front (frame `at`, the wall at x
## `x0`) out `span` m to a pole just inside the rail.
static func street_line(kit, pal: Dictionary, at: Transform3D, x0: float, span: float, z: float, i: int) -> void:
	if off:
		return
	var ln: Dictionary = pal.line
	var hy := float(ln.h)
	kit._xf = at
	kit.part(kit.box(0.1, hy + 0.3, 0.1), pal.metal, Vector3(x0 + span, (hy + 0.3) * 0.5 + 0.09, z))
	kit.part(kit.box(0.4, 0.05, 0.05), pal.metal, Vector3(x0 + 0.2, hy, z))
	festoon(kit, pal, pick(pal.bulbs, i), Vector3(x0 + 0.4, hy, z), Vector3(x0 + span, hy, z), float(ln.sag), float(ln.bulb_m), float(ln.bulb))


# ---------------------------------------------------------------- a tower

## What a tower's section gets (HeightsCity._shaft, in the shaft's frame): a
## section `sw` across from y0 to y0 + sh. Noir: a neon runner up each corner.
## Stone: a pilaster at each corner and a cornice under its parapet.
static func tower_section(kit, pal: Dictionary, s: Dictionary, sw: float, y0: float, sh: float, si: int, noir: bool, far: bool) -> void:
	if off:
		return
	var tf: Dictionary = pal.tower
	if noir:
		if _h(s.i, 30, si) < float(tf.runner_share):
			var m: Material = pick(pal.neons, s.i + si + 1)
			var o := sw * 0.5 + 0.03
			for ex: float in [-1.0, 1.0]:
				for ez: float in [-1.0, 1.0]:
					kit.part(kit.box(0.14, sh - 0.4, 0.14), m, Vector3(ex * o, y0 + sh * 0.5 - 0.2, ez * o))
		return
	if far:
		return
	if _h(s.i, 31, 0) < float(tf.pilaster_share):
		var o2 := sw * 0.5 - 0.19
		for ex: float in [-1.0, 1.0]:
			for ez: float in [-1.0, 1.0]:
				kit.part(kit.box(0.5, sh, 0.5), s.trim2, Vector3(ex * o2, y0 + sh * 0.5, ez * o2))
	kit.part(kit.box(sw + 0.6, 0.35, sw + 0.6), s.trim, Vector3(0, y0 + sh - 0.3, 0))


## A tall blade sign of glyphs off a noir tower's front (+X face at x `x`),
## from y `y0` up `sh2`, at z `z`.
static func tower_sign(kit, pal: Dictionary, s: Dictionary, x: float, y0: float, sh2: float, z: float) -> void:
	if off:
		return
	var tall := sh2
	var cy := y0 + tall * 0.5
	for e: float in [0.0, 1.0]:
		kit.part(kit.box(0.8, 0.1, 0.1), pal.metal, Vector3(x + 0.4, y0 + 0.6 + e * (tall - 1.2), z))
	kit.part(kit.box(1.2, tall, 0.3), s.board, Vector3(x + 0.95, cy, z))
	for e: float in [-1.0, 1.0]:
		kit.part(kit.box(0.06, tall + 0.12, 0.06), s.neon, Vector3(x + 1.58, cy, z + e * 0.15))
	var n := maxi(2, int((tall - 0.6) / 1.05))
	var mat: Material = s.neon2
	var t := 0.09
	var hz: Mesh = kit.box(0.6, t, 0.03)
	var vt: Mesh = kit.box(t, 0.45, 0.03)
	for c in n:
		var gy := y0 + 0.3 + (float(c) + 0.5) * (tall - 0.6) / float(n)
		var code := absi(hash([s.i, c, 6])) % 255
		var used := 0
		for k in STROKES.size():
			if (code >> k) & 1 == 0 or used >= 3:
				continue
			used += 1
			var sk: Array = STROKES[k]
			for side: float in [-1.0, 1.0]:
				kit.part(vt if sk[2] else hz, mat, Vector3(x + 0.95 + float(sk[1]) * 0.6, gy + float(sk[0]) * 0.9, z + side * 0.165))
		if used < 2:
			for side: float in [-1.0, 1.0]:
				kit.part(vt, mat, Vector3(x + 0.95, gy, z + side * 0.165))


# ---------------------------------------------------------------- a home

## What a quarter home gets (HeightsCity.home, its frame): shutters by its
## window (at z `win_z`, y `win_y`, `window` whether it has one), a pot or two at
## its door (z `dz`), a festoon along its front under the roof, something on a
## flat roof. `hb`: its body's height; `kind` its look.
static func home(kit, pal: Dictionary, lx: float, lz: float, hb: float, i: int, kind: String, dz: float,
		window: bool, win_y: float, win_z: float) -> void:
	if off:
		return
	var hf: Dictionary = pal.home
	var s := scheme(pal, i)
	var front := lx * 0.5
	if kind == "round":
		return
	if window and _h(i, 40, 0) < float(hf.shutter_share) and absf(win_z) + 1.3 < lz * 0.5:
		for e: float in [-1.0, 1.0]:
			kit.part(kit.box(0.05, 0.8, 0.58), s.shutter_m, Vector3(front + 0.025, win_y, win_z + e * 0.94))
	if _h(i, 41, 0) < float(hf.planter_share):
		var away := -1.0 if win_z > dz else 1.0
		var pz := dz + away * 1.2
		if absf(pz) + 0.3 < lz * 0.5:
			pot(kit, pal, s.trim2, Vector3(front + 0.3, 0.0, pz), 1.1)
	if _h(i, 42, 0) < float(hf.festoon_share) and lz > 4.0:
		festoon(kit, pal, s.bulb, Vector3(front + 0.4, hb - 0.3, -lz * 0.5 + 0.3), Vector3(front + 0.4, hb - 0.3, lz * 0.5 - 0.3),
			0.25, 0.8, 0.11)
	if kind == "block" and _h(i, 43, 0) < float(hf.roof_share):
		var c := Vector3(lx * 0.15, hb, -lz * 0.2)
		if absi(hash([i, 44])) % 2 == 0:
			kit.part(kit.box(0.9, 0.3, 0.9), pal.metal, c + Vector3(0, 0.15, 0))
			kit.part(kit.cyl(0.42, 0.42, 0.9, 8), s.trim2, c + Vector3(0, 0.75, 0))
		else:
			for ez: float in [-1.0, 1.0]:
				kit.part(kit.box(0.05, 1.4, 0.05), pal.metal, c + Vector3(0, 0.7, ez * 1.1))
			kit.part(kit.box(0.02, 0.02, 2.2), pal.metal, c + Vector3(0, 1.35, 0))
			for j in 3:
				kit.part(kit.box(0.04, 0.55, 0.5), pick(pal.cloth, i + j), c + Vector3(0, 1.06, -0.65 + float(j) * 0.65))


# ---------------------------------------------------------------- a shack

## What one floor of a shack gets (HeightsCity.shanty, the shack's frame):
## floor `s` at y, `dp` deep and `w` wide, shoved (jx, jz); `top`: its last
## floor (where a tarp may lie, `total` its roof); `tank`: it has a tank there;
## `door_z`: where its door is on the ground floor (a pot stands beside it).
static func shack_floor(kit, pal: Dictionary, n: int, st: int, y: float, dp: float, w: float, jx: float, jz: float,
		top: bool, total: float, tank: bool, door_z: float) -> void:
	if off:
		return
	var sf: Dictionary = pal.shack
	var front := jx + dp * 0.5
	var washing := w > 3.0 and _h(n, 50 + st, 0) < float(sf.laundry_share)
	if washing:
		var lz0 := jz - minf(1.2, w * 0.5 - 0.6)
		var lz1 := jz + minf(1.2, w * 0.5 - 0.6)
		for e: float in [lz0, lz1]:
			kit.part(kit.box(0.55, 0.04, 0.04), pal.metal, Vector3(front + 0.275, y + 2.05, e))
		kit.part(kit.box(0.02, 0.02, lz1 - lz0), pal.metal, Vector3(front + 0.52, y + 2.05, (lz0 + lz1) * 0.5))
		var k := maxi(2, int((lz1 - lz0) / 0.6))
		for j in k:
			var ch := 0.45 + 0.3 * _h(n, st * 7 + j, 1)
			kit.part(kit.box(0.04, ch, 0.42), pick(pal.cloth, n + j * 3 + st),
				Vector3(front + 0.52, y + 2.03 - ch * 0.5, lz0 + (float(j) + 0.5) / float(k) * (lz1 - lz0)))
	if st == 0:
		if not washing and _h(n, 60, 0) < float(sf.festoon_share):
			festoon(kit, pal, pick(pal.bulbs, n), Vector3(front + 0.35, y + 2.3, jz - w * 0.5 + 0.3), Vector3(front + 0.35, y + 2.3, jz + w * 0.5 - 0.3),
				0.2, 0.5, 0.11)
		var pz := door_z + (0.95 if door_z < 0.0 else -0.95)
		if _h(n, 61, 0) < float(sf.pot_share) and absf(pz) < w * 0.5 - 0.35:
			pot(kit, pal, pick(pal.trims, n), Vector3(dp * 0.5 + 0.3, y, pz), 0.9)
	if top and not tank and _h(n, 62, 0) < float(sf.tarp_share):
		kit.part(kit.box(dp * 0.6, 0.04, w * 0.55), pick(pal.cloth, n * 5), Vector3(jx + dp * 0.1, total + 0.16, jz), Basis(Vector3.BACK, 0.06))
