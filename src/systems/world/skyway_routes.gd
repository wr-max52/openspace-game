extends RefCounted
## The lines traffic drives on a planet's skyway (Heights.skyway_of's `sky`),
## from the deck's middle line, its merge ramps' lines and the planet's
## `skyway_traffic` numbers. Pure: no nodes, the same lines every time.
##
## Traffic keeps right on the deck: two halves, a direction each, with a cruise
## lane `lane_m` from its middle and a passing lane `pass_m` nearer it. A ramp is
## one lane both ways, `ramp_lane_m` each side of its middle, and on a ramp what
## goes up keeps to the deck's side: what comes off the deck then never has to
## cross what is coming on inside the ramp's own lane. A ramp's lane runs beside
## the deck one way only, so it is an exit for the traffic going that way and an
## entry for the traffic going the other; whichever of the two is on the deck's
## far half has to cross the near one. It waits for its gap in its own passing
## lane (going off) or in the ramp's lane (coming on), and coming on it lands in
## its passing lane and pulls over to cruise when that is clear.
##
## A circuit is a closed line, so what drives it drives for ever:
##   ring     once round the deck, `dir` 1 the way its points run, -1 against
##   course   round the ring and the skyways out to the boroughs (`legs`: the
##            decks it takes in turn; _course). `models`: the only models that
##            drive it (the racers')
##   shuttle  up one ramp, along the deck, down the other, round at its foot and
##            back (`ramps`: two ids; one must be an exit for the way the other
##            is an entry)
##
## A course's track also has joins: [[m along it, where]], each a place it
## comes onto the ring's lane from a skyway's mouth; TrafficSim holds a car
## back short of one while ring traffic is coming up to it.
##
## plan() gives a track a circuit: { id, count, n, step, len, pts (the ground
## under its line, a point every `step` m), tans, ups, rights (the right of the
## way it goes), turn (how it bends, radians a metre, + to the left), lim (the
## most it may do there, m/s, already eased down toward what is ahead), kind
## (DECK, RAMP, TURN or WEAVE a point), pass (1 where the passing lane may be
## used), du, dl, dd (on the deck: how far round the deck's own line, how far
## left of its middle, which way it goes; du NAN off it), zones: [{ enter,
## leave (m along it), group (the ramp), bands: [{ u, half_u, lat, half_w (a
## stretch of one half of the deck, in du and dl), x0, x1 (it is in that stretch
## from x0 to x1 m past enter), same (that half goes its way: a merge; else it
## is crossing oncoming) }], deck_len, at, r }] }.

const STEP_M := 1.5
const DECK := 0
const RAMP := 1
const TURN := 2
const WEAVE := 3


## A line through `pts` (Catmull-Rom), a point every `step` m or so.
static func smooth(pts: PackedVector3Array, closed: bool, step := 3.0) -> PackedVector3Array:
	var n := pts.size()
	var out := PackedVector3Array()
	if n < 2:
		return pts
	for i in (n if closed else n - 1):
		var p0 := pts[posmod(i - 1, n)] if closed else pts[maxi(i - 1, 0)]
		var p1 := pts[i]
		var p2 := pts[(i + 1) % n]
		var p3 := pts[(i + 2) % n] if closed else pts[mini(i + 2, n - 1)]
		var k := maxi(1, roundi(p1.distance_to(p2) / step))
		for j in k:
			out.append(p1.cubic_interpolate(p2, p0, p3, float(j) / float(k)))
	if not closed:
		out.append(pts[n - 1])
	return out


## `pts` as a line to measure along: { p, u (how far along each point is), len, closed }.
static func line(pts: PackedVector3Array, closed: bool) -> Dictionary:
	var u := PackedFloat32Array([0.0])
	for i in range(1, pts.size()):
		u.append(u[i - 1] + pts[i - 1].distance_to(pts[i]))
	var total := u[u.size() - 1] + (pts[pts.size() - 1].distance_to(pts[0]) if closed else 0.0)
	return { "p": pts, "u": u, "len": total, "closed": closed }


## Where `ln` is `u` m along, and which way it runs there: [point, tangent].
static func at(ln: Dictionary, u: float) -> Array:
	var p: PackedVector3Array = ln.p
	var us: PackedFloat32Array = ln.u
	var n := p.size()
	var total := float(ln.len)
	u = fposmod(u, total) if bool(ln.closed) else clampf(u, 0.0, total)
	var i := clampi(us.bsearch(u, false) - 1, 0, n - 1 if bool(ln.closed) else n - 2)
	var a := p[i]
	var b := p[(i + 1) % n]
	var seg := (total if i == n - 1 else us[i + 1]) - us[i]
	return [a.lerp(b, clampf((u - us[i]) / maxf(seg, 0.001), 0.0, 1.0)), (b - a).normalized()]


## How far along `ln` its point nearest `q` is.
static func nearest(ln: Dictionary, q: Vector3) -> float:
	var p: PackedVector3Array = ln.p
	var best := 0
	var d := INF
	for i in p.size():
		var e := p[i].distance_squared_to(q)
		if e < d:
			d = e
			best = i
	return float((ln.u as PackedFloat32Array)[best])


## The deck `u` m round: [point, tangent, up, left of the way its points run].
static func _frame(deck: Dictionary, sp: PlanetSphere, u: float) -> Array:
	var f := at(deck, u)
	var up := sp.up_at(f[0])
	return [f[0], f[1], up, up.cross(f[1]).normalized()]


## A lateral place `x` m into a run: `from`, then each of `moves` ([x0, x1, to])
## eased in turn.
static func _lat(x: float, from: float, moves: Array) -> float:
	var v := from
	for m in moves:
		if x <= float(m[0]):
			break
		v = lerpf(v, float(m[2]), smoothstep(float(m[0]), float(m[1]), x))
	return v


## What a ramp is to the deck: { id, ln (its own line, from beside the deck down
## to the end of its run out), u0 (the deck beside its first point), d (the way
## along the deck its lane runs: the traffic it is an exit for), lane (how long
## it runs beside the deck), side (1 left of the deck's points, -1 right), rho
## (its middle from the deck's), mid (the middle of that lane, on the deck) }.
static func ramp_of(deck: Dictionary, sp: PlanetSphere, sky: Dictionary, r: Dictionary) -> Dictionary:
	var path: PackedVector3Array = r.path
	var reach := float(sky.width) * 0.5 + float(sky.ramp_width) * 0.5 + 1.5
	var beside := 0
	for p in path:
		if (at(deck, nearest(deck, p))[0] as Vector3).distance_to(p) > reach:
			break
		beside += 1
	beside = maxi(beside, 2)
	var ln := line(smooth(path, false), false)
	var u0 := nearest(deck, path[0])
	var u4 := nearest(deck, path[beside - 1])
	var total := float(deck.len)
	var run := fposmod(u4 - u0 + total * 0.5, total) - total * 0.5
	var f := _frame(deck, sp, u0)
	var off := (path[0] - (f[0] as Vector3)).dot(f[3])
	return { "id": str(r.id), "ln": ln, "u0": u0, "d": 1 if run >= 0.0 else -1, "lane": absf(run), "side": 1 if off >= 0.0 else -1,
		"rho": absf(off), "mid": _frame(deck, sp, u0 + run * 0.5)[0], "half": float(sky.get("ramp_width", 9.0)) * 0.5 }


## The tracks of `cfg.circuits` on `sky` ([] with no skyway or no numbers).
static func plan(sky: Dictionary, sp: PlanetSphere, cfg: Dictionary) -> Array:
	if sky.is_empty() or cfg.is_empty() or sp == null or (sky.get("path", PackedVector3Array()) as PackedVector3Array).size() < 3:
		return []
	var deck := line(smooth(sky.path, true), true)
	deck["half"] = float(sky.get("width", 16.0)) * 0.5
	var ramps := {}
	var grounds := {}                  # a zone's ground ramp: { ln, half }
	for r in sky.get("ramps", []):
		if str(r.get("kind", "")) == "ground":
			grounds[str(r.id)] = { "id": str(r.id), "ln": line(smooth(r.path, false), false), "half": float(r.get("half", 6.0)) }
			continue
		ramps[str(r.id)] = ramp_of(deck, sp, sky, r)
	var arcs := {}                     # "<zone>_<out|in>_<off|on>": arc_of's
	var lanes: Array = ramps.values()  # what the passing lane keeps clear of
	for a in sky.get("arcs", []):
		var e := arc_of(deck, a)
		arcs[str(a.id)] = e
		lanes.append({ "mid": e.mid, "lane": float(a.top_m), "only_d": int(a.way), "clear": 30.0 })
	var drop := float(sky.get("low_drop", 0.0))
	var out: Array = []
	for c in cfg.get("circuits", []):
		var raw: Array = []                # [point, kind, du, dl, dd, m (right of its road's middle), half its road's width]
		var zones: Array = []              # enter and leave as places in raw
		var turns: Array = []              # a course's corners
		match str(c.get("kind", "ring")):
			"ring":
				var d := 1 if int(c.get("dir", 1)) >= 0 else -1
				_deck_run(raw, deck, sp, 0.0, float(deck.len), d, -float(d) * float(cfg.get("lane_m", 5.4)), [], [])
			"shuttle":
				var ids: Array = c.get("ramps", [])
				if ids.size() != 2 or not ramps.has(str(ids[0])) or not ramps.has(str(ids[1])):
					continue
				var a: Dictionary = ramps[str(ids[0])]
				var b: Dictionary = ramps[str(ids[1])]
				if int(a.d) == int(b.d):
					continue               # both exits for the same way: nothing comes back
				_trip(raw, zones, deck, sp, cfg, a, b)
				_trip(raw, zones, deck, sp, cfg, b, a)
			"hop":
				# Round the outer half, and at each zone down to the valley road and back.
				var zs: Array = c.get("zones", [])
				var ok := zs.size() >= 2
				for z in zs:
					ok = ok and grounds.has(str(z)) and arcs.has("%s_out_off" % z) and arcs.has("%s_out_on" % z)
				if not ok:
					continue
				for k in zs.size():
					var z := str(zs[k])
					var nx := str(zs[(k + 1) % zs.size()])
					_ground_turn(raw, sp, cfg, arcs["%s_out_off" % z], grounds[z], arcs["%s_out_on" % z])
					_arc_trip(raw, zones, deck, sp, cfg, arcs["%s_out_on" % z], arcs["%s_out_off" % nx], HOP_ON_M, HOP_OFF_M)
			"weave":
				# Round the inner half, by turns on the skyway and on the Low Loop.
				var zs: Array = c.get("zones", [])
				var ok := zs.size() >= 2 and drop > 0.0
				for z in zs:
					ok = ok and arcs.has("%s_in_off" % z) and arcs.has("%s_in_on" % z)
				if not ok:
					continue
				var m := zs.size()
				for k in (m if m % 2 == 0 else m * 2):
					var z := str(zs[k % m])
					var nx := str(zs[(k + 1) % m])
					if k % 2 == 0:
						_arc_trip(raw, zones, deck, sp, cfg, arcs["%s_in_on" % z], arcs["%s_in_off" % nx], LOW_ON_M, float(arcs["%s_in_off" % nx].low))
					else:
						_low_run(raw, zones, deck, sp, cfg, arcs["%s_in_off" % z], arcs["%s_in_on" % nx], drop)
			"course":
				turns = _course(raw, sky, deck, sp, cfg, c.get("legs", []))
		if raw.size() < 8:
			continue
		var t := _track(raw, zones, sp, cfg, lanes)
		# A course turns from one deck onto the next: no passing on the way in or out.
		var clear := float(cfg.get("pass_clear_m", 150.0))
		var joins: Array = []              # [m along it, where]: it comes onto the ring's lane there, and gives way
		for e: Array in turns:
			var q: Vector3 = e[0]
			var near := 0
			for i in int(t.n):
				var d := (t.pts[i] as Vector3).distance_to(q)
				if d < clear:
					t.pass[i] = 0
				if d < (t.pts[near] as Vector3).distance_to(q):
					near = i
			if bool(e[1]):
				joins.append([float(near) * float(t.step), t.pts[near]])
		if not joins.is_empty():
			t["joins"] = joins
		t["id"] = str(c.get("id", "circuit_%d" % out.size()))
		t["count"] = int(c.get("count", 0))
		t["models"] = c.get("models", [])
		out.append(t)
	return out


## A course: a closed line over the ring and the skyways out to the boroughs
## (sky.branches), keeping right all the way. `legs`: the decks it takes in
## turn, by id ("ring+" the ring the way its points run, "ring-" against), each
## from where the one before meets it to where the next one does. Between the
## ring and a skyway it takes the link lane for that turn (sky.links) where
## there is one; anywhere else it turns in the mouth, square. On a banked bend
## its line lies on the deck's lean. Nothing into raw if two of its decks do not
## meet. Gives back its corners: [where it is on the next deck, is that the ring].
static func _course(raw: Array, sky: Dictionary, deck: Dictionary, sp: PlanetSphere, cfg: Dictionary, legs: Array) -> Array:
	var decks := {}
	for b in sky.get("branches", []):
		decks[str(b.id)] = b
	var ring: PackedVector3Array = sky.path
	var lane := float(cfg.get("lane_m", 5.4))
	var n := legs.size()
	var pts := PackedVector3Array()
	var halves := PackedFloat32Array()
	var dus := PackedFloat32Array()        # on the ring: where round it (it is ring traffic there, seen by what comes on)
	var dds := PackedFloat32Array()
	var corners: Array = []                # the first point of each leg
	var onto_ring: Array = []
	for k in n:
		var id := str(legs[k])
		var before := str(legs[posmod(k - 1, n)])
		var after := str(legs[(k + 1) % n])
		var a := _joint(sky, decks, id, before)
		var b := _joint(sky, decks, id, after)
		if a < 0 or b < 0 or a == b:
			return []
		var on_ring := id.begins_with("ring")
		var path: PackedVector3Array = ring if on_ring else decks[id].path
		var m := path.size()
		var d := (1 if id.ends_with("+") else -1) if on_ring else (1 if b > a else -1)
		var count := posmod((b - a) * d, m) if on_ring else absi(b - a)
		var bank: PackedFloat32Array = PackedFloat32Array() if on_ring else decks[id].get("bank", PackedFloat32Array())
		# Where it leaves the last deck's link lane and where it takes the next one's
		# (the links are the ring's outer half's: "ring-"); with no link, it turns in
		# the mouth: the deck that is crossed stops a piece short of it.
		var lk_in := _link_of(sky, id, before, true)
		var lk_out := _link_of(sky, id, after, false)
		var j0 := 0
		var j1 := count
		if not lk_in.is_empty():
			j0 = _along(path, a, d, count, on_ring, (lk_in.path as PackedVector3Array)[(lk_in.path as PackedVector3Array).size() - 1 - LINK_IN]) + 1
		elif on_ring or _crossed(decks[id], before):
			j0 = 1
		if not lk_out.is_empty():
			j1 = _along(path, a, d, count, on_ring, (lk_out.path as PackedVector3Array)[LINK_IN]) - 1
		elif on_ring or _crossed(decks[id], after):
			j1 = count - 1
		corners.append(pts.size())
		onto_ring.append(on_ring)
		for j in range(j0, j1 + 1):
			var i := posmod(a + j * d, m) if on_ring else a + j * d
			var i0 := posmod(i - d, m) if on_ring else clampi(i - d, 0, m - 1)
			var i1 := posmod(i + d, m) if on_ring else clampi(i + d, 0, m - 1)
			var up := sp.up_at(path[i])
			var right := (path[i1] - path[i0]).cross(up).normalized()
			var lean := 0.0
			if not bank.is_empty():
				lean = (bank[clampi(i - 1, 0, bank.size() - 1)] + bank[clampi(i, 0, bank.size() - 1)]) * 0.5
			pts.append(path[i] + right * lane - up * lane * float(d) * tan(lean))
			halves.append(float(sky.get("width", 16.0)) * 0.5 if on_ring else float(decks[id].half))
			dus.append(nearest(deck, path[i]) if on_ring else NAN)
			dds.append(float(d))
		# The link on to the next deck: its own middle line (its ends are beside
		# the two decks, where it pulls over, clear of the kerb across each end).
		if not lk_out.is_empty():
			var lp: PackedVector3Array = lk_out.path
			for j in range(LINK_IN, lp.size() - LINK_IN):
				pts.append(lp[j])
				halves.append(float(lk_out.half) + lane)
				# (Coming on to the ring it already counts as in the lane it is
				# about to take: what comes on at a ramp just ahead waits for it.)
				var to_ring := after.begins_with("ring")
				dus.append(nearest(deck, lp[j]) if to_ring else NAN)
				dds.append(-1.0 if to_ring else 1.0)
	if pts.size() < 8:
		return []
	var np := pts.size()
	var soft := smooth(pts, true)
	var per := float(soft.size()) / float(pts.size())
	for i in soft.size():
		var k := mini(int(float(i) / per), halves.size() - 1)
		raw.append([soft[i], DECK, dus[k], 0.0 if is_nan(dus[k]) else -dds[k] * lane, dds[k], lane, halves[k]])
	var turns: Array = []
	for k in corners.size():
		turns.append([pts[int(corners[k]) % np], bool(onto_ring[k])])
	return turns


## How many of a link's points from each end a course pulls over to it and back.
const LINK_IN := 3


## The link lane between the ring and a skyway for a course going from `from`
## on to the deck `id` (`coming`) or from `id` on to `to`: { } when there is
## none, or the ring is not driven its outer half's way.
static func _link_of(sky: Dictionary, id: String, other: String, coming: bool) -> Dictionary:
	var id_ring := id.begins_with("ring")
	var other_ring := other.begins_with("ring")
	if id_ring == other_ring or (id if id_ring else other) != "ring-":
		return {}
	# Coming on to the ring, or leaving a skyway for it: the entry link. The other way: the exit.
	var kind := "entry" if id_ring == coming else "exit"
	for l in sky.get("links", []):
		if str(l.deck) == (other if id_ring else id) and str(l.kind) == kind:
			return l
	return {}


## How many points along a leg (from `a`, going `d`, `count` of them) the one
## nearest `q` is.
static func _along(path: PackedVector3Array, a: int, d: int, count: int, closed: bool, q: Vector3) -> int:
	var m := path.size()
	var best := 0
	var best_d := INF
	for j in count + 1:
		var i := posmod(a + j * d, m) if closed else a + j * d
		var dd := path[i].distance_squared_to(q)
		if dd < best_d:
			best_d = dd
			best = j
	return best


## Is the skyway `b` the one crossed where it meets `other` (the other leaves
## its edge or ends on it)?
static func _crossed(b: Dictionary, other: String) -> bool:
	return str(b.get("from_deck", "")) != other and str(b.get("to_deck", "")) != other and not other.begins_with("ring")


## Where the deck `id` ("ring+", "ring-" or a branch's id) meets the deck
## `other`: its own point's place, or -1.
static func _joint(sky: Dictionary, decks: Dictionary, id: String, other: String) -> int:
	var id_ring := id.begins_with("ring")
	var other_ring := other.begins_with("ring")
	if id_ring:
		return int(decks[other].from) if decks.has(other) else -1
	if not decks.has(id):
		return -1
	var b: Dictionary = decks[id]
	var path: PackedVector3Array = b.path
	if other_ring:
		return 0 if int(b.from) >= 0 else -1
	if not decks.has(other):
		return -1
	var o: Dictionary = decks[other]
	if str(b.get("from_deck", "")) == other:
		return 0
	if str(b.get("to_deck", "")) == other:
		return path.size() - 1
	var q := Vector3.INF
	if str(o.get("from_deck", "")) == id:
		q = (o.path as PackedVector3Array)[0]
	elif str(o.get("to_deck", "")) == id:
		q = (o.path as PackedVector3Array)[(o.path as PackedVector3Array).size() - 1]
	else:
		return -1
	var best := 0
	for i in path.size():
		if path[i].distance_squared_to(q) < path[best].distance_squared_to(q):
			best = i
	return best


## `dist` m of deck from `u_from`, going `d`, into raw: `lat` m left of its
## middle, then `moves`; `kinds`: [x0, x1, kind] where it is not plain deck.
## Gives [where in raw it starts, how many points].
static func _deck_run(raw: Array, deck: Dictionary, sp: PlanetSphere, u_from: float, dist: float, d: int, lat: float,
		moves: Array, kinds: Array) -> Array:
	var k := maxi(1, ceili(dist / STEP_M))
	var first := raw.size()
	var total := float(deck.len)
	for i in k:
		var x := dist * float(i) / float(k)
		var u := fposmod(u_from + float(d) * x, total)
		var f := _frame(deck, sp, u)
		var l := _lat(x, lat, moves)
		var kind := DECK
		for kd in kinds:
			if x >= float(kd[0]) and x < float(kd[1]):
				kind = int(kd[2])
		raw.append([(f[0] as Vector3) + (f[3] as Vector3) * l, kind, u, l, d, -float(d) * l, float(deck.get("half", 8.0))])
	return [first, k]


## A ramp's own line from `v_from` to `v_to` m along it into raw: `lat` m to the
## right of the way down, then `moves`.
static func _ramp_run(raw: Array, sp: PlanetSphere, r: Dictionary, v_from: float, v_to: float, lat: float, moves: Array) -> void:
	var dist := absf(v_to - v_from)
	var k := maxi(1, ceili(dist / STEP_M))
	for i in k:
		var x := dist * float(i) / float(k)
		var f := at(r.ln, lerpf(v_from, v_to, float(i) / float(k)))
		var right := (f[1] as Vector3).cross(sp.up_at(f[0])).normalized()
		var l := _lat(x, lat, moves)
		raw.append([(f[0] as Vector3) + right * l, RAMP, NAN, 0.0, 0, l if v_to >= v_from else -l, float(r.get("half", 4.5))])


## Up ramp `x` from its foot, onto the deck, along it to ramp `y`, down that and
## round at its foot: half a shuttle.
static func _trip(raw: Array, zones: Array, deck: Dictionary, sp: PlanetSphere, cfg: Dictionary, x: Dictionary, y: Dictionary) -> void:
	var c := float(cfg.get("lane_m", 5.4))
	var q := float(cfg.get("ramp_lane_m", 2.2))
	var p := float(cfg.get("pass_m", 2.0))
	var rt := float(cfg.get("turn_radius_m", 4.2))
	var total := float(deck.len)
	var d := -int(x.d)                     # the way it goes on the deck
	# Up x: from where its turn ended to just short of the deck's own frame.
	var xs := float(x.lane) - 3.0          # where the two frames change over, m from the lane's first point
	var x_turn := float((x.ln as Dictionary).len) - rt - 1.5
	var hx := -float(int(x.side) * int(x.d))   # 1: on this ramp the way down keeps right; -1: left
	_ramp_run(raw, sp, x, x_turn, xs, -hx * rt, [[0.0, 10.0, -hx * q]])
	# Onto the deck. Its own half is the near one (a merge) or the far one (a crossing).
	var u_start := float(x.u0) + float(x.d) * xs
	var from_lat := float(x.side) * (float(x.rho) - q)
	var near_x := -d == int(x.side)
	var in_end := minf(33.0 if near_x else 30.0, xs - 4.0)
	# Off it at y, changing over 34 m into y's lane.
	var ys := minf(34.0, float(y.lane) - 6.0)
	var dist := fposmod(float(d) * ((float(y.u0) + float(y.d) * ys) - u_start), total)
	var yw := dist - ys                    # x of y's lane's first point
	var to_lat := float(y.side) * (float(y.rho) + q)
	var near_y := -d == int(y.side)
	var own := -float(d) * c               # its cruise lane
	var inner := -float(d) * p             # its passing lane: where it waits to cross, and where it lands having crossed
	var moves: Array = []
	var kinds: Array = []
	if near_x:
		moves.append([3.0, in_end, own])
		kinds.append([0.0, in_end + 5.0, WEAVE])
	else:
		moves.append([3.0, in_end, inner])
		moves.append([in_end + 45.0, in_end + 85.0, own])
		kinds.append([0.0, in_end + 90.0, WEAVE])
	if near_y:
		moves.append([yw + 2.0, yw + ys - 3.0, to_lat])
		kinds.append([yw - 30.0, dist, WEAVE])
	else:
		moves.append([yw - 95.0, yw - 60.0, inner])
		moves.append([yw - 4.0, yw + 30.0, to_lat])
		kinds.append([yw - 100.0, dist, WEAVE])
	var run := _deck_run(raw, deck, sp, u_start, dist, d, from_lat, moves, kinds)
	var place := func(at_x: float) -> int:
		return int(run[0]) + clampi(roundi(at_x / dist * float(run[1])), 0, int(run[1]) - 1)
	# A stretch of the deck `half_w` each side of `lat` that it is in from x0 to
	# x1 m into this run (`from_x`: where its zone starts).
	var band := func(x0: float, x1: float, from_x: float, lat: float, half_w: float, same: bool) -> Dictionary:
		return { "u": fposmod(u_start + float(d) * (x0 + x1) * 0.5, total), "half_u": (x1 - x0) * 0.5 + 4.0, "lat": lat, "half_w": half_w,
			"x0": x0 - from_x, "x1": x1 - from_x, "same": same }
	var zone := func(x0: float, x1: float, group: String, bands: Array) -> void:
		zones.append({ "enter": place.call(x0), "leave": place.call(x1), "group": group, "bands": bands,
			"at": _frame(deck, sp, u_start + float(d) * (x0 + x1) * 0.5)[0], "r": (x1 - x0) * 0.5 + 6.0, "deck_len": total })
	var in_len := in_end - 3.0
	if near_x:
		# Coming on to its own half: it gives way to what comes up behind there.
		zone.call(1.0, in_end, str(x.id), [band.call(3.0, in_end, 1.0, -float(d) * 4.0, 4.0, true)])
	else:
		# Coming on across the other half: it gives way to that half's oncoming,
		# lands in its own passing lane, and pulls over to cruise when that is clear.
		zone.call(1.0, in_end, str(x.id), [band.call(3.0 + in_len * 0.1, 3.0 + in_len * 0.8, 1.0, float(x.side) * 4.0, 4.0, false),
			band.call(3.0 + in_len * 0.6, in_end, 1.0, inner, 1.5, true)])
		zone.call(in_end + 43.0, in_end + 85.0, "", [band.call(in_end + 45.0, in_end + 85.0, in_end + 43.0, own, 1.6, true)])
	if not near_y:
		# Going off across the other half: over to its passing lane first, where
		# it waits for a gap in the oncoming without holding up its own lane.
		zone.call(yw - 97.0, yw - 60.0, "", [band.call(yw - 95.0, yw - 60.0, yw - 97.0, inner, 1.5, true)])
		zone.call(yw - 6.0, yw + 26.0, str(y.id), [band.call(yw - 0.6, yw + 17.8, yw - 6.0, float(y.side) * 4.0, 4.0, false)])
	# Down y, widening for the turn, and round.
	var y_turn := float((y.ln as Dictionary).len) - rt - 1.5
	var hy := -float(int(y.side) * int(y.d))
	_ramp_run(raw, sp, y, ys, y_turn, hy * q, [[y_turn - ys - 10.0, y_turn - ys, hy * rt]])
	var f := at(y.ln, y_turn)
	var up := sp.up_at(f[0])
	var right := (f[1] as Vector3).cross(up).normalized()
	var steps := maxi(6, ceili(PI * rt / (STEP_M * 0.5)))
	for i in steps:
		var a := PI * float(i) / float(steps)
		raw.append([(f[0] as Vector3) + right * (hy * rt * cos(a)) + (f[1] as Vector3) * (rt * sin(a)), TURN, NAN, 0.0, 0, NAN, 0.0])


## What an arc ramp is to the deck (Heights' sky.arcs): { id, ln (its line, the
## way it is driven), d (the way round it is driven), side (1 left of the deck's
## points), rho (its middle from the deck's), top (how long its lane beside the
## skyway is), low (the one beside the Low Loop), off (it comes down), u_top (the
## deck beside the start of its top lane, the way it is driven), u_low (the deck
## over its low end), mid (the deck beside the middle of its top lane) }.
static func arc_of(deck: Dictionary, a: Dictionary) -> Dictionary:
	var path: PackedVector3Array = a.path
	var ln := line(smooth(path, false), false)
	var off := not bool(a.low_first)
	var total := float(ln.len)
	var top := float(a.top_m)
	var v_top := 0.0 if off else total - top
	return { "id": str(a.id), "ln": ln, "d": int(a.way), "side": int(a.side), "rho": float(deck.half) + float(a.half), "half": float(a.half),
		"top": top, "low": float(a.low_m), "off": off, "u_top": nearest(deck, at(ln, v_top)[0]),
		"u_low": nearest(deck, path[path.size() - 1] if off else path[0]), "u_low_in": nearest(deck, at(ln, total - float(a.low_m))[0]), "mid": at(deck, nearest(deck, at(ln, v_top + top * 0.5)[0]))[0] }


## Where a valley run leaves an off ramp's line for its ground ramp (m short of
## its end) and where it takes an on ramp's (m along it): the sweeps across a
## zone's apron.
const HOP_OFF_M := 22.0
const HOP_ON_M := 34.0


## A bend from where raw ends (going `from_dir`) to `to` (going `to_dir`), slow.
static func _bend(raw: Array, from_dir: Vector3, to: Vector3, to_dir: Vector3) -> void:
	var a: Vector3 = raw[raw.size() - 1][0]
	var h := a.distance_to(to) * 0.55
	var k := maxi(4, ceili(a.distance_to(to) * 1.3 / STEP_M))
	for i in range(1, k):
		raw.append([a.bezier_interpolate(a + from_dir * h, to - to_dir * h, to, float(i) / float(k)), TURN, NAN, 0.0, 0, NAN, 0.0])


## Off the end of arc ramp `down`, right onto ground ramp `g`, down it keeping
## right, round at its foot, back up and right onto arc ramp `up`'s low lane.
## Leaves raw `HOP_ON_M` m along `up`.
static func _ground_turn(raw: Array, sp: PlanetSphere, cfg: Dictionary, down: Dictionary, g: Dictionary, up: Dictionary) -> void:
	var q := float(g.half) * 0.5
	var rt := float(cfg.get("turn_radius_m", 4.2))
	var dl: Dictionary = down.ln
	# The last of the way down the arc (the trip before left it HOP_OFF_M short).
	var e := at(dl, float(dl.len) - HOP_OFF_M)
	if raw.is_empty():
		raw.append([e[0], RAMP, NAN, 0.0, 0, 0.0, float(down.half)])
	var g0 := at(g.ln, 3.0)
	var gr := (g0[1] as Vector3).cross(sp.up_at(g0[0])).normalized()
	_bend(raw, e[1], (g0[0] as Vector3) + gr * q, g0[1])
	var turn := float((g.ln as Dictionary).len) - rt - 1.5
	_ramp_run(raw, sp, g, 3.0, turn, q, [[turn - 13.0, turn - 3.0, rt]])
	var f := at(g.ln, turn)
	var right := (f[1] as Vector3).cross(sp.up_at(f[0])).normalized()
	var steps := maxi(6, ceili(PI * rt / (STEP_M * 0.5)))
	for i in steps:
		var a := PI * float(i) / float(steps)
		raw.append([(f[0] as Vector3) + right * (rt * cos(a)) + (f[1] as Vector3) * (rt * sin(a)), TURN, NAN, 0.0, 0, NAN, 0.0])
	_ramp_run(raw, sp, g, turn, 2.0, -rt, [[0.0, 10.0, -q]])
	var u0 := at(up.ln, HOP_ON_M)
	_bend(raw, -(at(g.ln, 2.0)[1] as Vector3), u0[0], u0[1])


## Up arc ramp `x` from `x_from` m along it, onto the deck's half that goes its
## way, round to arc ramp `y` and down it to `y_short` m short of its end.
static func _arc_trip(raw: Array, zones: Array, deck: Dictionary, sp: PlanetSphere, cfg: Dictionary, x: Dictionary, y: Dictionary,
		x_from: float, y_short: float) -> void:
	var c := float(cfg.get("lane_m", 5.4))
	var total := float(deck.len)
	var d := int(x.d)
	var xl: Dictionary = x.ln
	var yl: Dictionary = y.ln
	var x_top := float(xl.len) - float(x.top)
	_ramp_run(raw, sp, x, x_from, x_top + 3.0, 0.0, [])
	var u_start := float(x.u_top) + float(d) * 3.0
	var in_end := minf(40.0, float(x.top) - 8.0)
	var ys := minf(40.0, float(y.top) - 8.0)       # where it changes to y's own line, m into y's lane
	var dist := fposmod(float(d) * (float(y.u_top) + float(d) * ys - u_start), total)
	var yw := dist - ys
	var own := -float(d) * c
	var from_lat := float(x.side) * float(x.rho)
	var to_lat := float(y.side) * float(y.rho)
	var run := _deck_run(raw, deck, sp, u_start, dist, d, from_lat, [[3.0, in_end, own], [yw + 2.0, yw + ys - 3.0, to_lat]],
		[[0.0, in_end + 5.0, WEAVE], [yw - 30.0, dist, WEAVE]])
	# Coming on to its own half: it gives way to what comes up behind there.
	var x1 := in_end
	zones.append({ "enter": int(run[0]) + clampi(roundi(1.0 / dist * float(run[1])), 0, int(run[1]) - 1),
		"leave": int(run[0]) + clampi(roundi(x1 / dist * float(run[1])), 0, int(run[1]) - 1), "group": str(x.id),
		"bands": [{ "u": fposmod(u_start + float(d) * (3.0 + x1) * 0.5, total), "half_u": (x1 - 3.0) * 0.5 + 4.0, "lat": -float(d) * 4.0, "half_w": 4.0,
			"x0": 2.0, "x1": x1 - 1.0, "same": true }],
		"at": _frame(deck, sp, u_start + float(d) * (1.0 + x1) * 0.5)[0], "r": (x1 - 1.0) * 0.5 + 6.0, "deck_len": total })
	_ramp_run(raw, sp, y, ys, float(yl.len) - y_short, 0.0, [])


## The Low Loop's place in a track's dl: its own, far to the side of the deck's,
## so a zone's stretch of one is never taken for a stretch of the other.
const LOW_DL := 1000.0
## How far up an on ramp a car from the Low Loop takes its line.
const LOW_ON_M := 30.0


## Off arc ramp `x` where its low lane starts, onto the Low Loop's half that
## goes its way (giving way to what comes up behind there), along it to the next
## zone and over into its on ramp `y`'s low lane, LOW_ON_M up it. It joins the
## Low Loop before the zone's node and leaves it after, so what comes down and
## what goes up share only the cruise lane, one behind the other.
static func _low_run(raw: Array, zones: Array, deck: Dictionary, sp: PlanetSphere, cfg: Dictionary, x: Dictionary, y: Dictionary, drop: float) -> void:
	var total := float(deck.len)
	var d := int(x.d)
	var u_from := float(x.u_low_in)
	var to_node := fposmod(float(d) * (float(y.u_low) - u_from), total)
	var dist := to_node + LOW_ON_M
	var own := -float(d) * float(cfg.get("lane_m", 5.4))
	var lane_x := float(x.side) * float(x.rho)
	var lane_y := float(y.side) * float(y.rho)
	var in_end := maxf(12.0, float(x.low) - 6.0)
	var first := raw.size()
	var k := maxi(1, ceili(dist / STEP_M))
	for i in k:
		var s := dist * float(i) / float(k)
		var u := fposmod(u_from + float(d) * s, total)
		var f := _frame(deck, sp, u)
		var l := _lat(s, lane_x, [[3.0, in_end, own], [to_node + 2.0, dist - 2.0, lane_y]])
		raw.append([(f[0] as Vector3) - (f[2] as Vector3) * drop + (f[3] as Vector3) * l, DECK if s > in_end + 5.0 and s < to_node - 30.0 else WEAVE,
			u, l + LOW_DL, d, NAN, float(deck.get("half", 8.0))])
	zones.append({ "enter": first + clampi(roundi(1.0 / dist * float(k)), 0, k - 1), "leave": first + clampi(roundi(in_end / dist * float(k)), 0, k - 1),
		"group": "low_" + str(x.id),
		"bands": [{ "u": fposmod(u_from + float(d) * (3.0 + in_end) * 0.5, total), "half_u": (in_end - 3.0) * 0.5 + 4.0, "lat": -float(d) * 4.0 + LOW_DL,
			"half_w": 4.0, "x0": 2.0, "x1": in_end - 1.0, "same": true }],
		"at": (_frame(deck, sp, u_from + float(d) * (1.0 + in_end) * 0.5)[0] as Vector3) - sp.up_at(_frame(deck, sp, u_from)[0]) * drop,
		"r": (in_end - 1.0) * 0.5 + 6.0, "deck_len": total })


## raw as a track: a point every STEP_M, which way it runs and bends, what it
## may do where, where it may pass.
static func _track(raw: Array, zones: Array, sp: PlanetSphere, cfg: Dictionary, ramps: Array) -> Dictionary:
	var m := raw.size()
	var cum := PackedFloat32Array([0.0])
	for i in range(1, m):
		cum.append(cum[i - 1] + (raw[i - 1][0] as Vector3).distance_to(raw[i][0]))
	var total := cum[m - 1] + (raw[m - 1][0] as Vector3).distance_to(raw[0][0])
	var n := maxi(8, roundi(total / STEP_M))
	var step := total / float(n)
	var pts := PackedVector3Array()
	var kind := PackedByteArray()
	var du := PackedFloat32Array()
	var dl := PackedFloat32Array()
	var dd := PackedFloat32Array()
	# How far it may move off its line to go round someone (issue #1100): - left,
	# + right. On plain deck inside its own half, on a ramp up to the middle line;
	# where it weaves or turns, nowhere.
	var rlo := PackedFloat32Array()
	var rhi := PackedFloat32Array()
	var wm := float(cfg.get("car_wide_m", 2.7)) * 0.5 + 0.3
	var j := 0
	for i in n:
		var s := step * float(i)
		while j < m - 1 and cum[j + 1] <= s:
			j += 1
		var a: Array = raw[j]
		var b: Array = raw[(j + 1) % m]
		var seg := (total if j == m - 1 else cum[j + 1]) - cum[j]
		pts.append((a[0] as Vector3).lerp(b[0], clampf((s - cum[j]) / maxf(seg, 0.001), 0.0, 1.0)))
		kind.append(int(a[1]))
		du.append(float(a[2]))
		dl.append(float(a[3]))
		dd.append(float(a[4]))
		var mm := float(a[5]) if a.size() > 5 else NAN
		var lo := 0.0
		var hi := 0.0
		if not is_nan(mm) and (int(a[1]) == DECK or int(a[1]) == RAMP):
			var near := wm if int(a[1]) == DECK else 0.0
			var far := float(a[6]) - wm
			var r0 := near if mm >= 0.0 else -far
			var r1 := far if mm >= 0.0 else -near
			lo = minf(0.0, r0 - mm)
			hi = maxf(0.0, r1 - mm)
		rlo.append(lo)
		rhi.append(hi)
	# The parts meet a hand's width out: one pass of a soft filter takes the kink out.
	var soft := PackedVector3Array()
	for i in n:
		soft.append((pts[posmod(i - 1, n)] + pts[i] * 2.0 + pts[(i + 1) % n]) * 0.25)
	pts = soft
	var tans := PackedVector3Array()
	var ups := PackedVector3Array()
	var rights := PackedVector3Array()
	for i in n:
		var t := (pts[(i + 1) % n] - pts[posmod(i - 1, n)]).normalized()
		var right := t.cross(sp.up_at(pts[i])).normalized()
		tans.append(t)
		rights.append(right)
		ups.append(right.cross(t).normalized())
	var sp_cfg: Dictionary = cfg.get("speed", {})
	var of_kind := [float((sp_cfg.get("deck", [15.0, 23.0]) as Array)[1]) * 1.3, float(sp_cfg.get("ramp", 10.0)),
		float(sp_cfg.get("turn", 4.0)), float(sp_cfg.get("weave", 9.0))]
	var side_g := float(cfg.get("side_accel", 6.0))
	var turn := PackedFloat32Array()
	var lim := PackedFloat32Array()
	for i in n:
		var a := tans[posmod(i - 1, n)]
		var b := tans[(i + 1) % n]
		var k := a.angle_to(b) / (2.0 * step) * signf(a.cross(b).dot(ups[i]))
		turn.append(k)
		lim.append(minf(float(of_kind[kind[i]]), sqrt(side_g / maxf(absf(k), 0.0005))))
	# It slows in time for what is ahead: twice round, so the end sees the start.
	var brake := float(cfg.get("brake", 5.0))
	for _lap in 2:
		for i in range(n - 1, -1, -1):
			lim[i] = minf(lim[i], sqrt(lim[(i + 1) % n] * lim[(i + 1) % n] + 2.0 * brake * step))
	# The passing lane: plain deck, well clear of every ramp's lane.
	var clear := float(cfg.get("pass_clear_m", 150.0))
	var pass_ok := PackedByteArray()
	for i in n:
		var ok := kind[i] == DECK and dl[i] < LOW_DL * 0.5     # (the Low Loop has piers down its middle)
		if ok:
			for r in ramps:
				if r.has("only_d") and int(r.only_d) != int(dd[i]):
					continue               # an arc ramp's lane is on the deck's other half
				if pts[i].distance_to(r.mid) < float(r.get("clear", clear)) + float(r.lane) * 0.5:
					ok = false
					break
		pass_ok.append(1 if ok else 0)
	var zs: Array = []
	for z in zones:
		var e: Dictionary = (z as Dictionary).duplicate()
		e.enter = cum[int(z.enter)]
		e.leave = cum[int(z.leave)]
		zs.append(e)
	zs.sort_custom(func(a, b): return float(a.enter) < float(b.enter))
	return { "n": n, "step": step, "len": total, "pts": pts, "tans": tans, "ups": ups, "rights": rights, "turn": turn, "lim": lim,
		"kind": kind, "pass": pass_ok, "du": du, "dl": dl, "dd": dd, "zones": zs, "rlo": rlo, "rhi": rhi }
