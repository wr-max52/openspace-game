extends RefCounted
## Traffic lines on a quarter's streets (QuarterStreets.plan): the wall street
## and every avenue, for StreetTraffic (a SkywayTraffic on these tracks instead
## of the skyway's). Pure: no nodes, the same lines every time.
##
## A street's stretches are joined into chains: the wall street's round the
## town's corners (a chain that comes back to its start is a ring), each avenue
## on its own. A chain is driven keeping right:
##   ring    two tracks, once round each way
##   open    one track: out on the right, round at the end (a U-turn at the
##           street's end), back on the other side, round again at the start
## Each line runs on the paving (`ride_m` over it by kind, 0 by default), `lane_m`
## right of the street's middle line, so the two ways pass side by side and the
## street's walkers keep to the kerbs beside them (QuarterStreets `kerb_m`); a
## car stops for anyone on foot in its lane. An avenue's line starts
## `avenue_start_m` out from its gate (past the wall street, so its turn round
## there stays off the wall street's lanes) and ends `avenue_end_m` short of
## the rim (where the parked speeders stand: QuarterStreets `avenue_end_m`).
##
## Lines are in the rock's frame (Vector2(x, z) on the top) until tracks() puts
## them in the world and hands them to SkywayRoutes._track.

const Routes := preload("res://src/systems/world/skyway_routes.gd")

const KINDS := ["wall", "avenue"]


## The chains of a plan's streets: [{ id, kind, pts: [Vector2], closed, w }].
static func chains(plan: Dictionary, kinds: Array = KINDS, av_start := 0.0, av_end := 0.0) -> Array:
	var out: Array = []
	if "wall" in kinds:
		var walls: Array = (plan.get("stretches", []) as Array).filter(func(s): return str(s.kind) == "wall")
		out.append_array(_join(walls, "wall"))
	if "avenue" in kinds:
		for st in plan.get("stretches", []):
			if str(st.kind) == "avenue":
				var a: Vector2 = st.a
				var b: Vector2 = st.b
				var d := (b - a).normalized()
				if a.distance_to(b) - av_start - av_end < 20.0:
					continue
				out.append({ "id": str(st.id), "kind": "avenue", "pts": [a + d * av_start, b - d * av_end], "closed": false, "w": float(st.w) })
	return out


## Stretches of one ring (in the plan's order: round the wall, side by side, each
## side's runs along it) joined where one ends at a corner the next starts from.
static func _join(list: Array, kind: String) -> Array:
	var out: Array = []
	var cur: Array = []
	var w := 0.0
	for st in list:
		var a: Vector2 = st.a
		var b: Vector2 = st.b
		w = float(st.w)
		if not cur.is_empty():
			var e: Vector2 = cur[-1]
			var d1: Vector2 = (e - (cur[-2] as Vector2)).normalized()
			var d2 := (b - a).normalized()
			if e.distance_to(a) < 0.5:
				cur.append(b)               # (runs that touch)
				continue
			if e.distance_to(a) < w * 1.2 and absf(d1.dot(d2)) < 0.2:
				cur.append(e + d1 * (a - e).dot(d1))     # round the corner
				cur.append(b)
				continue
			out.append({ "id": "%s_%d" % [kind, out.size()], "kind": kind, "pts": cur, "closed": false, "w": w })
			cur = []
		cur = [a, b]
	if not cur.is_empty():
		out.append({ "id": "%s_%d" % [kind, out.size()], "kind": kind, "pts": cur, "closed": false, "w": w })
	# The last may come round to the first.
	if out.size() >= 1:
		var last: Dictionary = out[-1]
		var first: Dictionary = out[0]
		var lp: Array = last.pts
		var fp: Array = first.pts
		var e: Vector2 = lp[-1]
		var s: Vector2 = fp[0]
		var d1: Vector2 = (e - (lp[-2] as Vector2)).normalized()
		var d2: Vector2 = ((fp[1] as Vector2) - s).normalized()
		if e.distance_to(s) < w * 1.2 and absf(d1.dot(d2)) < 0.2:
			var corner: Vector2 = e + d1 * (s - e).dot(d1)
			if last == first:
				lp.append(corner)
				last.closed = true
			else:
				var joined: Array = lp.duplicate()
				joined.append(corner)
				joined.append_array(fp)
				first.pts = joined
				out.pop_back()
	return out


## The right of a way `d` on the top (x, z; y up).
static func _right(d: Vector2) -> Vector2:
	return Vector2(-d.y, d.x)


## `pts` moved `lat` to the right of the way they run (mitred at the corners).
static func _offset(pts: Array, lat: float, closed: bool) -> Array:
	var n := pts.size()
	var out: Array = []
	for i in n:
		var p: Vector2 = pts[i]
		var has_in := closed or i > 0
		var has_out := closed or i < n - 1
		var d_in: Vector2 = (p - (pts[posmod(i - 1, n)] as Vector2)).normalized() if has_in else Vector2.ZERO
		var d_out: Vector2 = ((pts[(i + 1) % n] as Vector2) - p).normalized() if has_out else Vector2.ZERO
		if not has_in:
			d_in = d_out
		if not has_out:
			d_out = d_in
		var r1 := _right(d_in)
		var r2 := _right(d_out)
		out.append(p + (r1 + r2) / maxf(1.0 + r1.dot(r2), 0.2) * lat)
	return out


## Round from `from` (the end of a lane, `lat` right of `end`) to the other lane,
## at the street's end: a half circle about a point `lat` + 0.5 m short of it.
static func _u_turn(end: Vector2, d: Vector2, lat: float) -> Array:
	var c := end - d * (lat + 0.5)
	var r := _right(d)
	var out: Array = []
	var k := maxi(6, int(PI * lat / 0.8))
	for i in range(1, k):
		var t := PI * float(i) / float(k)
		out.append(c + (r * cos(t) + d * sin(t)) * lat)
	return out


## A chain as closed 2D loops, a loop a track: a ring gives two (each way round),
## an open chain one (out, round, back, round).
static func loops(ch: Dictionary, lat: float) -> Array:
	var pts: Array = ch.pts
	if pts.size() < 2:
		return []
	if bool(ch.closed):
		var back: Array = pts.duplicate()
		back.reverse()
		return [_offset(pts, lat, true), _offset(back, lat, true)]
	var back: Array = pts.duplicate()
	back.reverse()
	# Pulled in from the ends so the turns stay over the street.
	var go: Array = _offset(pts, lat, false)
	var ret: Array = _offset(back, lat, false)
	var d_end: Vector2 = ((pts[-1] as Vector2) - (pts[-2] as Vector2)).normalized()
	var d_start: Vector2 = ((pts[0] as Vector2) - (pts[1] as Vector2)).normalized()
	go[-1] = (go[-1] as Vector2) - d_end * (lat + 0.5)
	ret[0] = (ret[0] as Vector2) - d_end * (lat + 0.5)
	ret[-1] = (ret[-1] as Vector2) - d_start * (lat + 0.5)
	go[0] = (go[0] as Vector2) - d_start * (lat + 0.5)
	var loop: Array = go.duplicate()
	loop.append_array(_u_turn(pts[-1], d_end, lat))
	loop.append_array(ret)
	loop.append_array(_u_turn(pts[0], d_start, lat))
	return [loop]


## The tracks (SkywayRoutes._track's, so TrafficSim drives them) for a plan's
## streets, by the planet's `traffic` block of the quarter: `ride_m` and
## `every_m` (track metres a car) by kind, `lane_m`, `avenue_start_m`,
## `avenue_end_m`. `rock`: the rock's frame in
## the world; `y`: the top's paving.
static func tracks(plan: Dictionary, rock: Transform3D, y: float, sp: PlanetSphere, cfg: Dictionary) -> Array:
	var out: Array = []
	var ride: Dictionary = cfg.get("ride_m", {})
	var every: Dictionary = cfg.get("every_m", { "wall": 45.0, "avenue": 50.0 })
	var lat := float(cfg.get("lane_m", 1.75))
	var kinds: Array = cfg.get("streets", KINDS)
	for ch in chains(plan, kinds, float(cfg.get("avenue_start_m", 9.5)), float(cfg.get("avenue_end_m", 0.0))):
		var kind := str(ch.kind)
		var h := float(ride.get(kind, 0.0))
		var k := 0
		for loop in loops(ch, lat):
			# Points every few metres down the straights, so the smoothing only
			# rounds the corners (between two corners far apart it bows the line).
			var p3 := PackedVector3Array()
			for i in loop.size():
				var p: Vector2 = loop[i]
				var nx: Vector2 = loop[(i + 1) % loop.size()]
				var parts := maxi(1, ceili(p.distance_to(nx) / 4.0))
				for j in parts:
					var pj := p.lerp(nx, float(j) / float(parts))
					p3.append(rock * Vector3(pj.x, y + h, pj.y))
			var line := Routes.smooth(p3, true, 2.0)
			var raw: Array = []
			for q in line:
				raw.append([q, Routes.RAMP, NAN, 0.0, 0.0])    # one lane each way, no passing
			var tr := Routes._track(raw, [], sp, cfg, [])
			tr["id"] = "%s_%d" % [ch.id, k]
			tr["kind"] = kind
			tr["count"] = maxi(1, int(float(tr.len) / maxf(float(every.get(kind, 45.0)), 10.0)))
			out.append(tr)
			k += 1
	return out
