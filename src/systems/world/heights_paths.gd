extends RefCounted
## Issue #1260 (epic #1250): the stair paths up through a centre's shanty belt.
## A path is planned once a centre (`plan`), from the belt's own numbers and the
## boxes that stand at the rock's foot, and built into its wedge's shanty kit
## (`build`): no node, no material and no mesh of its own.
##
## A path, from the valley up:
##   - its foot at the belt's outer edge, under a string of bulbs;
##   - a flight across each row of shacks, rising one of their floors, and a
##     landing in the lane behind the row, where the path steps sideways (so it
##     is never one straight line). A flight goes through an empty lot or a gap
##     where the row has one, and takes a stack out where it has none;
##   - `foot_flights` more between two blocks of the foot row, up to the shelf;
##   - a top landing on the shelf's edge, at a gap in its rail.
## The shacks beside it are HeightsCity.shanty's: it reads `gone` (stacks the
## path took), `lots` (empty lots it took) and `beside` (what a shack next to a
## landing or a flight does about it: a door at the landing, a gallery over it,
## a plank bridge to its roof, a window on the path's side).
##
## Everything is in the rock's frame. A path has its own flat map: `o` metres
## out from the rock's foot, `z` metres round it from the path's own angle `a`
## (HeightsPaths.at). Numbers: heights_city.json `shanty.paths`; chunks:
## heights_chunks.json's `shack` recipe. Render rules 1, 3, 7b, 9: kit boxes
## in the belt's own materials, a ramp a flight and a box a landing to walk on,
## all in one body a wedge (Heights._shanty).

const City := preload("res://src/systems/world/heights_city.gd")
const Chunks := preload("res://src/systems/world/heights_chunks.gd")
const Facade := preload("res://src/systems/world/heights_facade.gd")

## Off: no path is planned (a probe's "before").
static var off := false

const FRONT := 1
const BACK := 2
const LEFT := 4       ## the shack's +Z side
const RIGHT := 8      ## its -Z side


static func cfg() -> Dictionary:
	return (City.data().shanty as Dictionary).get("paths", {})


## Every place the belt asks for a shack, as HeightsCity.shanty walks them:
## rows of { n (its number there), row, a (its angle), r, w, dp, lot }.
static func cells(plan: Dictionary, seed: int) -> Array:
	var sh: Dictionary = City.data().shanty
	var t0: Dictionary = plan.tiers[0]
	var rows := maxi(1, int((float(sh.out_m) - float(sh.in_m)) / float(sh.row_m)))
	var out: Array = []
	var n := seed * 7919
	for row in rows:
		var list: Array = []
		var off_m := float(sh.in_m) + float(row) * float(sh.row_m)
		var a := City._h(seed, row, 31) * TAU
		var end := a + TAU
		while a < end:
			n += 1
			var w := snappedf(lerpf(float(sh.width[0]), float(sh.width[1]), City._h(n, 0, 32)), 0.5)
			var dp := snappedf(lerpf(float(sh.depth[0]), float(sh.depth[1]), City._h(n, 1, 32)), 0.5)
			var r := RockMountain.wall(t0, a, 0.0) + off_m + dp * 0.5
			var ac := a + w * 0.5 / r
			a += (w + lerpf(float(sh.gap[0]), float(sh.gap[1]), City._h(n, 2, 32))) / r
			if a > end:
				continue
			list.append({ "n": n, "row": row, "a": ac, "r": r, "w": w, "dp": dp, "lot": City._h(n, 3, 32) < float(sh.alley_share) })
		out.append(list)
	return out


## A point of a path's map in the rock's frame: `o` m out from the rock's foot,
## `z` m round it from the path's angle (`R` m is a radian).
static func at(plan: Dictionary, a: float, big_r: float, o: float, z: float) -> Vector2:
	var t0: Dictionary = plan.tiers[0]
	var ang := a + z / big_r
	return (t0.centre as Vector2) + Vector2.from_angle(ang) * (RockMountain.wall(t0, ang, 0.0) + o)


static func _at3(plan: Dictionary, p: Dictionary, o: float, z: float, y: float) -> Vector3:
	var q := at(plan, float(p.a), float(p.R), o, z)
	return Vector3(q.x, y, q.y)


## A frame at a point of path `p`'s map: +X in toward the rock, +Z down the
## map's z, lying along the belt's row there (the rock's foot is not a circle).
static func frame_at(plan: Dictionary, p: Dictionary, o: float, z: float, y: float) -> Transform3D:
	var t := (_at3(plan, p, o, z + 1.0, y) - _at3(plan, p, o, z - 1.0, y)).normalized()
	return Transform3D(Basis(Vector3.UP.cross(-t), Vector3.UP, -t), _at3(plan, p, o, z, y))


## Do two boxes on the map overlap? Each: [middle, half sizes, its X axis].
static func _obb_hit(c0: Vector2, h0: Vector2, x0: Vector2, c1: Vector2, h1: Vector2, x1: Vector2) -> bool:
	var d := c1 - c0
	var y0 := x0.orthogonal()
	var y1 := x1.orthogonal()
	for ax: Vector2 in [x0, y0, x1, y1]:
		var r0 := h0.x * absf(ax.dot(x0)) + h0.y * absf(ax.dot(y0))
		var r1 := h1.x * absf(ax.dot(x1)) + h1.y * absf(ax.dot(y1))
		if absf(d.dot(ax)) > r0 + r1:
			return false
	return true


## Does a stretch of path `p`'s map (`o0` to `o1` out, `z0` to `z1` round, from
## `y0` up to `y1`) run into one of `boxes` ([Transform3D, size], the rock's frame)?
static func _blocked(plan: Dictionary, p: Dictionary, boxes: Array, o0: float, o1: float, z0: float, z1: float, y0: float, y1: float) -> bool:
	var mid := at(plan, float(p.a), float(p.R), (o0 + o1) * 0.5, (z0 + z1) * 0.5)
	var ux := Vector2.from_angle(float(p.a) + (z0 + z1) * 0.5 / float(p.R))
	var half := Vector2(absf(o1 - o0) * 0.5, absf(z1 - z0) * 0.5)
	var reach := half.length()
	for b in boxes:
		var xf: Transform3D = b[0]
		var s: Vector3 = b[1]
		if xf.origin.y - s.y * 0.5 > y1 or xf.origin.y + s.y * 0.5 < y0:
			continue
		var c := Vector2(xf.origin.x, xf.origin.z)
		var hb := Vector2(s.x, s.z) * 0.5
		if c.distance_squared_to(mid) > (reach + hb.length()) * (reach + hb.length()):
			continue
		var bx := Vector2(xf.basis.x.x, xf.basis.x.z).normalized()
		if _obb_hit(mid, half, ux, c, hb, bx):
			return true
	return false


## Is a point of the map on something the belt keeps off (HeightsCity.shanty's
## circles: a road, a neighbouring rock), with `y` the path's height there? A
## road in the air may cross it clear_m over a head.
static func _kept(keep, q: Vector2, y: float, clear: float) -> bool:
	for list: Array in City.keep_lists(keep, q, 3.0):
		for kc in list:
			if (kc as Array).size() > 2 and float(kc[2]) > y + clear:
				continue
			if q.distance_squared_to(kc[0]) < (float(kc[1]) + 1.2) * (float(kc[1]) + 1.2):
				return true
	return false


## What spans a gap of the foot row (dress_centre's `spans`: a footbridge's or a
## pipe run's two ends), as boxes: its deck, its rail and a little under it. A
## path may pass clear_m under one, or over it.
static func span_boxes(spans: Array) -> Array:
	var out: Array = []
	var wide := float(City.data().walk.width)
	for sp in spans:
		var p0: Vector3 = sp[0]
		var p1: Vector3 = sp[1]
		var d := p1 - p0
		out.append([Transform3D(Basis(Vector3.UP, atan2(-d.z, d.x)), (p0 + p1) * 0.5 + Vector3(0, 0.4, 0)), Vector3(d.length(), 2.0, wide)])
	return out


## The paths of a centre (`plan`'s rock, its shanty by `seed`): { paths: [path],
## gone: { shack n: true }, lots: { n: true }, beside: { n: what }, gaps:
## [[Vector2 on the shelf's rail line, half width]] (HeightsCity.rail), cells
## (how many stacks the belt asks for), why: { "wedge and what stopped a try": how often } }. `gate`, `keep`, `ground`: as the
## shanty's. `boxes`: what stands on the rock and at its foot ([Transform3D,
## size]: dress_centre's blocks, the towers, the lifts). `lifts`: lift_spots'.
## `spans`: dress_centre's (the footbridges and pipe runs between its foot
## row's blocks).
static func lay(plan: Dictionary, seed: int, gate: bool, keep, ground: Callable, boxes: Array, lifts: Array = [], spans: Array = []) -> Dictionary:
	var out := { "paths": [], "gone": {}, "lots": {}, "beside": {}, "gaps": [], "cells": 0, "why": {} }
	var pc := cfg()
	if off or pc.is_empty() or not bool(pc.get("on", true)):
		return out
	var d := City.data()
	var sh: Dictionary = d.shanty
	var ns := int(d.far.sectors)
	var t0: Dictionary = plan.tiers[0]
	var rows_of := cells(plan, seed)
	for list: Array in rows_of:
		out.cells += list.size()
	var want: Array = []
	if float(plan.radius) >= float(pc.big_radius_m):
		want = range(ns)
	else:
		for k in int(pc.village):
			want.append((k * ns / maxi(1, int(pc.village)) + seed) % ns)
	# Only what stands at the rock's foot can be in a path's way: the foot row's
	# blocks, a tower's foot, a lift, a footbridge between two blocks.
	var top := float(t0.top)
	var near: Array = []
	for b in boxes:
		var o: Vector3 = (b[0] as Transform3D).origin
		var size: Vector3 = b[1]
		if o.y - size.y * 0.5 > top + float(pc.clear_m):
			continue
		var rel: Vector2 = Vector2(o.x, o.z) - (t0.centre as Vector2)
		var past := rel.length() - RockMountain.wall(t0, rel.angle(), 0.0)
		var reach := Vector2(size.x, size.z).length() * 0.5
		if past + reach > -4.0 and past - reach < float(sh.in_m) + 2.0:
			near.append(b)
	var over := span_boxes(spans)
	var foot_r := maxf(RockMountain.wall(t0, 0.0, 0.0), 40.0)
	var tries := mini(int(pc.tries), int(0.45 * TAU / float(ns) * foot_r / float(pc.try_m)))
	var missed: Array = []
	for j: int in want:
		out["wedge"] = j
		var found := false
		for t in tries * 2 + 1:
			# The wedge's middle first, then each side of it in turn.
			var side := 0 if t == 0 else (1 if t % 2 == 1 else -1) * ((t + 1) / 2)
			var a := (float(j) + 0.5) * TAU / float(ns) + float(side) * float(pc.try_m) / foot_r
			var p := _try(plan, seed, a, j, gate, keep, ground, near, lifts, rows_of, out, over)
			if not p.is_empty():
				p["tries"] = t + 1
				(out.paths as Array).append(p)
				found = true
				break
		if not found:
			missed.append(j)
	# A wedge with no way up (a road climbs round its foot, the rock's foot
	# slants all along it) gives its path to the nearest wedge that has room: as
	# many paths a centre, never two within apart_m.
	var apart := float(pc.apart_m) / foot_r
	var steps := int(PI * foot_r / float(pc.try_m))
	for j: int in missed:
		for t in range(1, steps * 2 + 1):
			var a := (float(j) + 0.5) * TAU / float(ns) + float((t + 1) / 2) * (1.0 if t % 2 == 1 else -1.0) * float(pc.try_m) / foot_r
			if (out.paths as Array).any(func(q): return absf(angle_difference(float(q.a), a)) < apart):
				continue
			var q := at(plan, a, foot_r + float(sh.in_m) + 12.0, float(sh.in_m) + 12.0, 0.0)
			out["wedge"] = City.sector_of(q, ns)
			var p := _try(plan, seed, a, int(out.wedge), gate, keep, ground, near, lifts, rows_of, out, over)
			if not p.is_empty():
				p["tries"] = t + 1
				p["for"] = j
				(out.paths as Array).append(p)
				break
	return out


## One path at angle `a` in wedge `j`, or {} where it can not go. What it does
## to the belt goes into `out` (lay's).
static func _try(plan: Dictionary, seed: int, a: float, j: int, gate: bool, keep, ground: Callable, boxes: Array, lifts: Array,
		rows_of: Array, out: Dictionary, over: Array = []) -> Dictionary:
	var pc := cfg()
	var d := City.data()
	var sh: Dictionary = d.shanty
	var t0: Dictionary = plan.tiers[0]
	var rows := rows_of.size()
	var fl := float(sh.floor_m)
	var row_m := float(sh.row_m)
	var in_m := float(sh.in_m)
	var deep := float(sh.depth[1])
	var w := float(pc.width_m)
	var clear := float(pc.clear_m)
	var margin := float(pc.margin_m)
	var top := float(t0.top)
	var big_r := RockMountain.wall(t0, a, 0.0) + in_m + float(rows) * row_m * 0.5
	var p := { "a": a, "R": big_r, "sector": j, "w": w }
	# Where it meets the shelf: an ordinary stretch of its edge, with a rail.
	var foot := at(plan, a, big_r, 0.0, 0.0)
	if City.sector_of(at(plan, a, big_r, in_m + float(rows) * row_m * 0.5, 0.0), int(d.far.sectors)) != j:
		return _no(out, "wedge")
	if gate and foot.x > 0.0 and absf(foot.y) < float(sh.gate_half_m) + 10.0:
		return _no(out, "gate")
	if City._in_ways(t0.smooth, a, 0.1):
		return _no(out, "way")
	for ca in plan.get("caves", []):
		if absf(angle_difference(float(ca), a)) < 0.16:
			return _no(out, "cave")
	for l in lifts:
		if int(l.k) <= 0 and absf(angle_difference(float(l.a), a)) < maxf(float(l.half), float(l.land_half)) + 0.04:
			return _no(out, "lift")
	# The rock's foot runs square to the path here: where it slants, the rows of
	# shacks step back one from the next and no straight landing fits the lane.
	var reach_a := (float(pc.reach_m) + w) / big_r
	for da: float in [reach_a, reach_a * 0.5]:
		if absf(RockMountain.wall(t0, a + da, 0.0) - RockMountain.wall(t0, a - da, 0.0)) > float(pc.slant) * 2.0 * da * big_r:
			return _no(out, "slant")
	var edge := RockMountain.wall(t0, a, top) - RockMountain.wall(t0, a, 0.0)     # the shelf's edge on the map (the wall leans in)
	var rail_o := edge - City.EDGE_M
	var rail_at := at(plan, a, big_r, rail_o, 0.0)
	var tang := Vector2.from_angle(a).orthogonal()
	if City.rail_open(keep, rail_at - tang * 2.0, rail_at + tang * 2.0, top, float(d.rail.height), float(d.rail.get("gate_half_m", 4.0)) if gate else 0.0):
		return _no(out, "rail")
	# The landings, from the valley up: 0 is the ground at the belt's edge, one
	# in the lane behind each row, one between the foot row's flights, the top.
	var lane := deep + (row_m - deep) * 0.5
	var ff := maxi(1, int(pc.foot_flights))
	var n := rows + ff
	var lo: Array = []                 # each landing's inner edge on the map
	var hi: Array = []                 # and its outer edge
	for i in rows + 1:
		var c := in_m + float(rows - 1 - i) * row_m + lane
		# (A landing reaches in to the fronts that open onto it: a shack beside a
		# path is as deep as the belt's deepest.)
		lo.append(c - w * 0.5 - (float(pc.front_gap_m) if i > 0 and i < rows else 0.0))
		hi.append(c + w * 0.5 if i > 0 else c - w * 0.5)
	var end_o := edge + float(pc.top_out_m)
	var run := (float(lo[rows]) - end_o - float(ff - 1) * w) / float(ff)
	for k in range(1, ff):
		hi.append(float(lo[rows]) - float(k) * run - float(k - 1) * w)
		lo.append(float(hi[rows + k]) - w)
	hi.append(end_o)
	lo.append(rail_o + 0.1)
	# Nothing stands in the way between the foot row's blocks (nor over it).
	if _blocked(plan, p, boxes, float(lo[n]), float(lo[rows]), -w * 0.5 - float(pc.side_clear_m), w * 0.5 + float(pc.side_clear_m), -4.0, top + clear):
		return _no(out, "block")
	# Its heights: a floor a row where that leaves the foot's flights a climb
	# they can make, an even share each otherwise.
	var g0 := float(ground.call(at(plan, a, big_r, float(lo[0]), 0.0))) if ground.is_valid() else 0.0
	var total := top + float(pc.top_proud_m) - g0
	if total < 2.0:
		return _no(out, "low")
	var ys: Array = [g0]
	var rest := total - float(rows) * fl
	var max_rise := run / float(pc.tread_min_m) * float(pc.riser_m)
	var by_floor := rest >= float(ff) * 0.4 and rest <= float(ff) * max_rise
	for i in range(1, n):
		if by_floor:
			# (3 cm over a floor's level: a landing never shares a roof sheet's plane, RENDER_RULES 7b.)
			ys.append(g0 + float(i) * fl + 0.03 if i <= rows else g0 + float(rows) * fl + rest * float(i - rows) / float(ff))
		else:
			ys.append(g0 + total * float(i) / float(n))
	ys.append(top + float(pc.top_proud_m))
	# Nothing the belt keeps off is on its line (asked again once it has its
	# sideways steps), nor does a footbridge cross the foot's flights at their height.
	for i in n + 1:
		if _kept(keep, at(plan, a, big_r, (float(lo[i]) + float(hi[i])) * 0.5, 0.0), float(ys[i]), clear):
			return _no(out, "road")
	for i in range(rows, n):
		if _blocked(plan, p, over, float(lo[i + 1]), float(lo[i]), -w * 0.5 - 0.1, w * 0.5 + 0.1, float(ys[i]) - 0.4, float(ys[i + 1]) + clear):
			return _no(out, "span")
	var close: Array = []
	for list: Array in rows_of:
		close.append(list.filter(func(cell): return absf(_z_of(p, cell)) < float(pc.reach_m) + 12.0))
	# Where each flight crosses its row: from the foot's flights out, a step
	# sideways a row, through a lot or a gap where there is one.
	var zf: Array = []
	zf.resize(n)
	for i in range(rows, n):
		zf[i] = 0.0
	var gone: Array = []
	var lots: Array = []
	var smin := float(pc.side_m[0])
	var smax := float(pc.side_m[1])
	var prev := 0.0
	for i in range(rows - 1, -1, -1):
		var row: Array = close[rows - 1 - i]
		var best := INF
		var best_z := prev + smin
		var s := smin
		while s <= smax + 0.001:
			for sg: float in ([1.0, -1.0] if City._h(seed, j * 16 + i, 71) < 0.5 else [-1.0, 1.0]):
				var c := prev + sg * s
				if absf(c) > float(pc.reach_m):
					continue
				var cost := 0.02 * absf(c) + 0.002 * s
				for cell: Dictionary in row:
					if not cell.lot and _lap(p, cell, c - w * 0.5 - margin, c + w * 0.5 + margin) > 0.0:
						cost += 1.0
				if cost < best:
					best = cost
					best_z = c
			s += 0.25
		zf[i] = best_z
		prev = best_z
		for cell: Dictionary in row:
			if _lap(p, cell, best_z - w * 0.5 - margin, best_z + w * 0.5 + margin) > 0.0:
				(lots if cell.lot else gone).append(int(cell.n))
	# The ground under every landing is under it, and nothing the belt keeps off
	# is in the way.
	var lands: Array = []
	for i in n + 1:
		var z0 := float(zf[0]) if i == 0 else (float(zf[n - 1]) if i == n else minf(float(zf[i - 1]), float(zf[i])))
		var z1 := float(zf[0]) if i == 0 else (float(zf[n - 1]) if i == n else maxf(float(zf[i - 1]), float(zf[i])))
		var oc := (float(lo[i]) + float(hi[i])) * 0.5
		var g := g0
		if ground.is_valid():
			g = maxf(float(ground.call(at(plan, a, big_r, oc, z0))), float(ground.call(at(plan, a, big_r, oc, z1))))
		if i == 0:
			ys[0] = g                   # its foot is on the ground where it is
		elif i < n and float(ys[i]) < g + 0.2:
			return _no(out, "ground")
		for z: float in [z0, (z0 + z1) * 0.5, z1]:
			if _kept(keep, at(plan, a, big_r, oc, z), float(ys[i]), clear):
				return _no(out, "road")
		if i == rows and _blocked(plan, p, boxes, float(lo[i]), float(hi[i]), z0 - w * 0.5, z1 + w * 0.5, float(ys[i]) - 0.5, float(ys[i]) + clear):
			return _no(out, "alley")
		lands.append({ "i": i, "lo": float(lo[i]), "hi": float(hi[i]), "z0": z0 - w * 0.5, "z1": z1 + w * 0.5, "y": float(ys[i]),
			"ground": g if i < n else float(ys[i]), "open_out": [], "open_in": [] })
	var flights: Array = []
	for i in n:
		var rise := float(ys[i + 1]) - float(ys[i])
		var length := float(lo[i]) - float(hi[i + 1])
		var steps := maxi(1, int(ceil(rise / float(pc.riser_m) - 0.001)))
		if length / float(steps) < float(pc.tread_min_m) - 0.001:
			return _no(out, "steep")
		if _kept(keep, at(plan, a, big_r, (float(lo[i]) + float(hi[i + 1])) * 0.5, float(zf[i])), float(ys[i]), clear):
			return _no(out, "road")
		flights.append({ "i": i, "z": float(zf[i]), "from": float(lo[i]), "to": float(hi[i + 1]), "y0": float(ys[i]), "y1": float(ys[i + 1]),
			"steps": steps, "rail": [true, true] })
		(lands[i].open_in as Array).append([float(zf[i]) - w * 0.5, float(zf[i]) + w * 0.5])
		(lands[i + 1].open_out as Array).append([float(zf[i]) - w * 0.5, float(zf[i]) + w * 0.5])
	# It can go here. What it does to the belt: the stacks it took, and what the
	# shacks beside it do about it.
	for id in gone:
		out.gone[id] = true
	for id in lots:
		out.lots[id] = true
	var beside: Dictionary = out.beside
	var bridges := 0
	var every := maxi(1, int(pc.bridge_every))
	for i in range(1, rows + 1):
		var ld: Dictionary = lands[i]
		var kf := rows - 1 - i             # the row whose fronts look onto it
		var kb := rows - i                 # the row whose backs do
		# A plank bridge from every bridge_every-th landing to a roof behind it:
		# as far from the flight that comes up as a roof is found, the landing
		# reaching on past the flight that leaves where it has to.
		var dirn := 1.0 if float(zf[i]) >= float(zf[i - 1]) else -1.0
		if i % every == 1 % every:
			var tries: Array = []
			var m := float(zf[i]) + dirn * (w * 0.5 + float(pc.stub_m))
			while (m - float(zf[i - 1])) * dirn >= w * 0.5 + 1.05:
				tries.append(m)
				m -= dirn * 0.25
			m = float(zf[i - 1]) - dirn * (w * 0.5 + 1.05)
			while (float(zf[i - 1]) - m) * dirn <= w * 0.5 + float(pc.stub_m):
				tries.append(m)
				m -= dirn * 0.25
			for bm: float in tries:
				var hit := {}
				for cell: Dictionary in close[kb]:
					if cell.lot or out.gone.has(int(cell.n)):
						continue
					var zs := _z_of(p, cell)
					var hz := float(cell.w) * 0.5 - 0.2
					if bm - 0.5 >= zs - hz and bm + 0.5 <= zs + hz:
						hit = cell
						break
				if hit.is_empty():
					continue
				ld.z0 = minf(float(ld.z0), bm - w * 0.5)
				ld.z1 = maxf(float(ld.z1), bm + w * 0.5)
				var bs: Dictionary = _beside(beside, int(hit.n))
				bs["roof_y"] = float(ld.y)
				bs["bridge_z"] = bm - _z_of(p, hit)
				bs["bridge_m"] = in_m + float(kb) * row_m - float(ld.hi) + 0.3     # from its back wall to the landing's edge, and 0.3 m onto it
				(ld.open_out as Array).append([bm - 0.5, bm + 0.5])
				bridges += 1
				break
		if kf >= 0:
			for cell: Dictionary in close[kf]:
				if cell.lot or out.gone.has(int(cell.n)):
					continue
				var lap := _lap(p, cell, float(ld.z0), float(ld.z1))
				if lap <= 0.0:
					continue
				var bs: Dictionary = _beside(beside, int(cell.n))
				bs.sides = int(bs.sides) | FRONT
				bs["front_y"] = float(ld.y)
				if lap < 1.2:
					continue
				# Its door onto the landing, in the middle of what of it the landing passes.
				var zs := _z_of(p, cell)
				var hz := float(cell.w) * 0.5
				var dz := (maxf(float(ld.z0), zs - hz) + minf(float(ld.z1), zs + hz)) * 0.5 - zs
				bs["door_y"] = float(ld.y)
				bs["door_z"] = dz
				(ld.open_in as Array).append([zs + dz - 0.6, zs + dz + 0.6])
		for cell: Dictionary in close[kb]:
			if cell.lot or out.gone.has(int(cell.n)) or _lap(p, cell, float(ld.z0), float(ld.z1)) <= 0.0:
				continue
			var bs: Dictionary = _beside(beside, int(cell.n))
			bs.sides = int(bs.sides) | BACK
			bs["back_y"] = float(ld.y)
	for i in rows:
		var fd: Dictionary = flights[i]
		for cell: Dictionary in close[rows - 1 - i]:
			if cell.lot or out.gone.has(int(cell.n)):
				continue
			var zs := _z_of(p, cell)
			var gap := absf(zs - float(fd.z)) - float(cell.w) * 0.5 - w * 0.5
			if gap > float(pc.flank_m):
				continue
			var bs: Dictionary = _beside(beside, int(cell.n))
			bs.sides = int(bs.sides) | (RIGHT if zs > float(fd.z) else LEFT)
			if gap < 0.6:
				(fd.rail as Array)[1 if zs > float(fd.z) else 0] = false
	# A landing is a straight slab; the belt bends round the rock. So each flight
	# runs from the lower landing's inner edge to the upper one's outer edge as
	# those slabs lie, and nothing gapes between them.
	for ld: Dictionary in lands:
		ld["xf"] = frame_at(plan, p, (float(ld.lo) + float(ld.hi)) * 0.5, (float(ld.z0) + float(ld.z1)) * 0.5, float(ld.y))
	var pts := PackedVector3Array()
	for i in n:
		var fd: Dictionary = flights[i]
		fd["p0"] = _edge(lands[i], float(fd.z), 1.0) if i > 0 else _at3(plan, p, float(fd.from), float(fd.z), float(ys[0]))
		fd["p1"] = _edge(lands[i + 1], float(fd.z), -1.0)
		if i == 0:
			pts.append((fd.p0 as Vector3) + ((fd.p0 as Vector3) - (fd.p1 as Vector3)).slide(Vector3.UP).normalized() * 1.5)
		pts.append(fd.p0)
		pts.append(fd.p1)
	pts.append((lands[n].xf as Transform3D) * Vector3((float(lands[n].hi) - float(lands[n].lo)) * 0.5 - 0.4, 0, 0))
	p["lands"] = lands
	p["flights"] = flights
	p["pts"] = pts
	p["gone"] = gone
	p["lots"] = lots
	p["bridges"] = bridges
	p["rows"] = rows
	(out.gaps as Array).append([rail_at, w * 0.5 + 0.1])
	return p


## A point on a landing's inner (`side` 1) or outer (-1) edge, at `z` of the map.
static func _edge(ld: Dictionary, z: float, side: float) -> Vector3:
	return (ld.xf as Transform3D) * Vector3((float(ld.hi) - float(ld.lo)) * 0.5 * side, 0.0, (float(ld.z0) + float(ld.z1)) * 0.5 - z)


static func _no(out: Dictionary, why: String) -> Dictionary:
	var key := "%d %s" % [int(out.get("wedge", 0)), why]
	out.why[key] = int((out.why as Dictionary).get(key, 0)) + 1
	return {}


static func _beside(beside: Dictionary, n: int) -> Dictionary:
	if not beside.has(n):
		beside[n] = { "sides": 0 }
	return beside[n]


## Where a shack's middle is on path `p`'s map, round the rock.
static func _z_of(p: Dictionary, cell: Dictionary) -> float:
	return angle_difference(float(p.a), float(cell.a)) * float(p.R)


## How much of the map's `z0` to `z1` a shack's width covers (metres; under 0: none).
static func _lap(p: Dictionary, cell: Dictionary, z0: float, z1: float) -> float:
	var zs := _z_of(p, cell)
	if absf(zs) > 40.0:
		return -1.0
	var hz := float(cell.w) * 0.5
	return minf(z1, zs + hz) - maxf(z0, zs - hz)


# ---------------------------------------------------------------- building

## `span` ([z0, z1]) less every one of `cuts` ([[z0, z1]]): what is left, as spans.
static func minus(span: Array, cuts: Array) -> Array:
	var out: Array = [[float(span[0]), float(span[1])]]
	for c in cuts:
		var next: Array = []
		for s in out:
			if float(c[1]) <= float(s[0]) or float(c[0]) >= float(s[1]):
				next.append(s)
				continue
			if float(c[0]) > float(s[0]):
				next.append([float(s[0]), float(c[0])])
			if float(c[1]) < float(s[1]):
				next.append([float(c[1]), float(s[1])])
		out = next
	return out


## A rail along the kit's Z from `z0` to `z1` at x `x`, on a floor at `y`: a bar
## and a post at each end.
static func _rail(kit, mat: Material, x: float, y: float, z0: float, z1: float, h: float) -> void:
	var length := snappedf(z1 - z0, 0.05)
	if length < 0.35:
		return
	kit.part(kit.box(0.05, 0.05, length), mat, Vector3(x, y + h, (z0 + z1) * 0.5))
	for z: float in [z0 + 0.03, z1 - 0.03]:
		kit.part(kit.box(0.05, h, 0.05), mat, Vector3(x, y + h * 0.5, z))


## The paths of wedge `j` built into its shanty's `kit` (`paths`: lay's;
## `frame`: the rock's). What to walk on comes back as [[Transform3D in the
## world's frame, size]]: a ramp a flight, a box a landing (one body a wedge).
static func build(kit, mats: LookMaterials, plan: Dictionary, frame: Transform3D, style: String, paths: Dictionary, j: int) -> Array:
	var solids: Array = []
	if paths.is_empty():
		return solids
	var pc := cfg()
	var sh: Dictionary = City.data().shanty
	var rc: Dictionary = Chunks.recipe("shack")
	City.use_frame(frame)
	var pal := City.facade_pal(kit, mats, style)
	var tread: Material = City.shanty_mat(mats, int(pc.tread))
	var plank: Material = City._finish(mats, sh.roof)
	var rail_h := float(pc.rail_h)
	for p: Dictionary in paths.paths:
		if int(p.sector) != j:
			continue
		var w := float(p.w)
		var n := (p.flights as Array).size()
		var seed := int(float(p.a) * 1000.0)
		var c := City.shack_paints(kit, mats, pal, seed, tread)
		for fd: Dictionary in p.flights:
			var p0: Vector3 = fd.p0
			var p1: Vector3 = fd.p1
			var ahead := Vector3(p1.x - p0.x, 0.0, p1.z - p0.z)
			var length := ahead.length()
			var rise := p1.y - p0.y
			var steps := int(fd.steps)
			var t := length / float(steps)
			var r := rise / float(steps)
			var ux := ahead / length
			var xf := Transform3D(Basis(ux, Vector3.UP, ux.cross(Vector3.UP)), p0)
			kit._xf = frame * xf
			var step: Mesh = kit.box(snappedf(t, 0.001), snappedf(r + 0.14, 0.001), w)
			for s in steps:
				kit.part(step, tread, Vector3(t * (float(s) + 0.5), r * float(s + 1) - (r + 0.14) * 0.5, 0))
			var slope := atan2(rise, length)
			var along := Basis(Vector3.BACK, slope)
			var run := Vector2(length, rise).length()
			# (A rail on each open side: none where a shack's wall is the side.)
			for side in 2:
				if not bool(fd.rail[side]):
					continue
				var z := (w * 0.5 - 0.04) * (1.0 if side == 0 else -1.0)
				kit.part(kit.box(snappedf(run, 0.05), 0.05, 0.05), pal.metal, Vector3(length * 0.5, rise * 0.5 + r * 0.5 + rail_h, z), along)
				for x: float in [0.1, length - 0.1]:
					var py := rise * x / length + r * 0.5
					kit.part(kit.box(0.05, rail_h, 0.05), pal.metal, Vector3(x, py + rail_h * 0.5, z))
			# To walk on: one ramp, its top half a step over the line from foot to head.
			solids.append([frame * xf * Transform3D(along, Vector3(length * 0.5, rise * 0.5 + r * 0.5, 0)) * Transform3D(Basis.IDENTITY, Vector3(0, -0.15, 0)),
				Vector3(run + 0.1, 0.3, w)])
		for ld: Dictionary in p.lands:
			var i := int(ld.i)
			if i == 0:
				_mouth(kit, pal, plan, p, frame, ld, c)
				continue
			var depth := float(ld.hi) - float(ld.lo)
			var span := float(ld.z1) - float(ld.z0)
			var zc := (float(ld.z0) + float(ld.z1)) * 0.5
			var y := float(ld.y)
			var xf: Transform3D = ld.xf
			kit._xf = frame * xf
			kit.part(kit.box(snappedf(depth, 0.01), 0.12, snappedf(span, 0.01)), tread, Vector3(0, -0.06, 0))
			solids.append([frame * xf * Transform3D(Basis.IDENTITY, Vector3(0, -0.15, 0)), Vector3(depth, 0.3, span)])
			# Posts down to the ground under it.
			var drop := y - 0.12 - float(ld.ground)
			if i <= int(p.rows) and drop > 0.5:
				for z: float in [-span * 0.5 + 0.12, span * 0.5 - 0.12]:
					kit.part(kit.box(0.16, snappedf(drop + 0.3, 0.05), 0.16), pal.metal, Vector3(0, -0.12 - (drop + 0.3) * 0.5, z))
			# Rails: along its outer edge and its inner one but where a flight, a
			# door or a bridge opens it, and across its ends. (The frame's +Z is the
			# map's -z; its +X is in toward the rock.)
			if i < n:
				for s in minus([float(ld.z0), float(ld.z1)], ld.open_out):
					_rail(kit, pal.metal, -depth * 0.5 + 0.04, 0.0, zc - float(s[1]), zc - float(s[0]), rail_h)
				for s in minus([float(ld.z0), float(ld.z1)], ld.open_in):
					_rail(kit, pal.metal, depth * 0.5 - 0.04, 0.0, zc - float(s[1]), zc - float(s[0]), rail_h)
				if span > w + 0.6:
					for z: float in [-span * 0.5 + 0.04, span * 0.5 - 0.04]:
						kit.part(kit.box(snappedf(depth - 0.2, 0.05), 0.05, 0.05), pal.metal, Vector3(0, rail_h, z))
			else:
				# The top: a rail each side from the shelf's edge out.
				var out_m := float(pc.top_out_m) + 0.3
				for z: float in [-span * 0.5 + 0.04, span * 0.5 - 0.04]:
					kit.part(kit.box(snappedf(out_m, 0.05), 0.05, 0.05), pal.metal, Vector3(-depth * 0.5 + out_m * 0.5, rail_h, z))
					kit.part(kit.box(0.05, rail_h, 0.05), pal.metal, Vector3(-depth * 0.5 + out_m - 0.03, rail_h * 0.5, z))
			# A lamp at every lamp_every-th landing; washing across the others.
			if i < n and i % maxi(1, int(pc.lamp_every)) == 0:
				Chunks.hang(kit, c, str(rc.get("lamp", "path_lamp")), Transform3D(Basis.IDENTITY, Vector3(-depth * 0.5 + 0.12, 0, span * 0.5 - 0.12)))
			elif i < n and span > 2.6:
				Chunks.hang(kit, c, str(rc.get("line", "lane_line")), Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-depth * 0.5 + 0.25, 0, -span * 0.5 + 0.1)),
					0.0, 0.0, float(pc.line_h), span - 0.2)
	return solids


## The path's foot: a post each side of it and a string of bulbs between them,
## along the belt's front.
static func _mouth(kit, pal: Dictionary, plan: Dictionary, p: Dictionary, frame: Transform3D, ld: Dictionary, c: Dictionary) -> void:
	var half := float(cfg().mouth_m)
	var zc := (float(ld.z0) + float(ld.z1)) * 0.5
	kit._xf = frame * frame_at(plan, p, float(ld.lo) + 0.5, zc, float(ld.y))
	for z: float in [-half, half]:
		kit.part(kit.box(0.1, 3.2, 0.1), pal.metal, Vector3(0, 1.4, z))
	Facade.festoon(kit, pal, c.s.bulb, Vector3(0, 2.95, -half), Vector3(0, 2.95, half), 0.35, 0.7, 0.12)
