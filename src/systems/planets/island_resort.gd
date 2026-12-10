class_name IslandResort
extends RefCounted
## Issue #1240: an island's resort (the `resort` block of one of a planet's
## `islands`, content/core/planets/port_tide.json: the far isle's tiki bar and its
## casa houses). This lays it out; IslandResorts builds it by sight.
##
## It changes no ground: the island is IslandProfile's, as it is without the
## block. The resort is a layout of ordinary town boxes and markers in a frame of
## its own on the island's beach, so what the mountain towns have a resort has:
## colliders, the ship's and the speeders' ground, people on markers, a bar that
## sells.
##
## The frame: its origin `shore_m` from the island's middle at `bearing_deg` (in
## the island's frame, 0 its +x), `deck_m` over the still sea. +x (u) points out
## to sea, z (v) runs along the shore, y is up; y 0 is the top of the bar's deck.
##
##   the bar      `cantina_build`: a cantina plan (CantinaPlan, docs/cantina/PLANS.md)
##                stamped with its plot's back edge at `cantina_at` [u, v], so the
##                plan's shape, markers, dancers and band are what any plan
##                cantina's are. Its owner's spot takes `barkeep` (a soldier
##                profile ending _barkeep: Settlements gives it the bar's trade).
##   party        `party`: { soldier, groove: [..] } on the plan's `party` spots
##                (cantina_party_1..)
##   guests       `guests`: { soldier, spots: [plan marker ids], beach: [[u, v,
##                face_u, face_v]] }: on the deck and standing on the sand
##   houses       `houses`: { id, at: [u, v], size: [along u, height, along v],
##                look, face }: a town house of the kit (a casa on a villa world)
##                on its own level, the ground's height under its middle, over a
##                plinth down to the lowest ground under it. Solid; nobody inside.
##   the dressing (lay.dress, only drawn) pavers lying on the ground along
##                `path`, `loungers` and `umbrellas` on the sand, `palms`.
##
## Pure (no nodes, no autoloads): a test and the map read the same layout.

const CantinaPlan := preload("res://src/systems/planets/cantina_plan.gd")
const PAVER := Vector3(1.5, 0.1, 0.72)     ## a paver: across the path, thick, along it
const PAVER_STEP := 0.95
const PLINTH_OUT := 0.5                    ## a house's plinth past its walls
const PLINTH_DOWN := 0.6                   ## and under the lowest ground beneath it
const FLOOR_UP := 0.12                     ## a house's floor over the ground under its middle


## What CantinaPlan.stamp needs of a TownGen: somewhere to put boxes and markers.
class Gen:
	var _boxes: Array = []
	var _markers: Array = []
	var _core: Array = []
	var _zones: Array = []
	var cantina_plan: Dictionary = {}

	func _layout_box(id: String, zone: String, kind: String, mn: Array, mx: Array, extra: Dictionary = {}) -> void:
		var b := { "id": id, "zone": zone, "kind": kind, "min": mn, "max": mx }
		for k in extra:
			b[k] = extra[k]
		_boxes.append(b)

	func _marker(id: String, pos: Array, role: String) -> void:
		_markers.append({ "id": id, "pos": pos, "role": role })


## Does `planet` (PlanetGen's dictionary) have an island with a resort?
static func on_planet(planet: Dictionary) -> bool:
	var list = planet.get("cfg", planet).get("islands", [])
	if not (list is Array):
		return false
	for e in list:
		if e is Dictionary and e.get("resort") is Dictionary and not (e.resort as Dictionary).is_empty():
			return true
	return false


## Every resort of `planet` on ball `sp`, laid out: { id, island, place (its
## block), lay, ball (its frame in the ball's own, the ball's centre at the
## origin), xf and rock (the same in the world), height, map }.
static func sites(planet: Dictionary, sp: PlanetSphere) -> Array:
	var out: Array = []
	if sp == null or not on_planet(planet):
		return out
	for isl in IslandProfile.islands_of(planet, sp):
		var r = (isl.cfg as Dictionary).get("resort")
		if r is Dictionary and not (r as Dictionary).is_empty():
			out.append(site(r, isl, sp))
	return out


## One resort (`resort`: its block) on island `isl` (an IslandProfile.islands_of entry).
static func site(resort: Dictionary, isl: Dictionary, sp: PlanetSphere) -> Dictionary:
	var ball := frame(resort, isl, sp)
	var lay := layout(resort, ball, sp)
	var xf := Transform3D(ball.basis, sp.center + ball.origin)
	return { "id": str(resort.get("id", str(isl.id) + "_resort")), "island": str(isl.id), "place": resort, "lay": lay,
		"ball": ball, "xf": xf, "rock": xf, "height": 10.0, "label": str(resort.get("name", "")),
		"map": sp.dir_map(ball.origin.normalized()) }


## The resort's frame in the ball's own (see the top of the file).
static func frame(resort: Dictionary, isl: Dictionary, sp: PlanetSphere) -> Transform3D:
	var p: Dictionary = isl.island
	var fr: Transform3D = isl.frame
	var a := deg_to_rad(float(resort.get("bearing_deg", 180.0)))
	var g := float(resort.get("shore_m", float(p.beach_r)))
	var up := (fr * Vector3(cos(a) * g, 0.0, sin(a) * g)).normalized()
	var sea := (up - (p.c as Vector3))
	sea = (sea - up * sea.dot(up)).normalized()
	return Transform3D(Basis(sea, up, sea.cross(up)),
		up * (sp.radius + float(p.sea) + float(resort.get("deck_m", 1.7))))


## The ground's height at [u, v] of frame `ball`, in that frame (y 0 is the deck).
static func ground_y(ball: Transform3D, sp: PlanetSphere, u: float, v: float) -> float:
	var dir := (ball * Vector3(u, 0.0, v)).normalized()
	return (ball.affine_inverse() * (dir * (sp.radius + sp.elevation(dir)))).y


## The layout: { id, kind, boxes, markers, routes, bounds, cantina?, dress }.
static func layout(resort: Dictionary, ball: Transform3D, sp: PlanetSphere) -> Dictionary:
	var gen := Gen.new()
	var gy := func(u: float, v: float) -> float: return ground_y(ball, sp, u, v)
	_bar(gen, resort)
	_people(gen, resort, gy)
	for h in resort.get("houses", []):
		_house(gen, h, gy)
	var out := { "id": str(resort.get("id", "resort")), "kind": "resort", "boxes": gen._boxes, "markers": gen._markers,
		"routes": [], "zones": gen._zones, "dress": _dressing(resort, gy) }
	if not gen.cantina_plan.is_empty():
		out["cantina"] = gen.cantina_plan
	var lo := Vector2(INF, INF)
	var hi := -lo
	for b in gen._boxes:
		lo = Vector2(minf(lo.x, float(b.min[0])), minf(lo.y, float(b.min[2])))
		hi = Vector2(maxf(hi.x, float(b.max[0])), maxf(hi.y, float(b.max[2])))
	out["bounds"] = { "min": [lo.x, lo.y], "max": [hi.x, hi.y] } if lo.x < hi.x else { "min": [0, 0], "max": [0, 0] }
	return out


## The bar: the block's cantina plan, its plot's back edge at `cantina_at`.
static func _bar(gen: Gen, resort: Dictionary) -> void:
	var build: Dictionary = resort.get("cantina_build", {})
	var plan := CantinaPlan.read(str(build.get("plan", "")))
	if plan.is_empty():
		return
	var at: Array = resort.get("cantina_at", [0.0, 0.0])
	var opts := {}
	if resort.has("dancer") and not (resort.dancer is bool and not resort.dancer):
		opts["stage_dancer"] = true
		if resort.dancer is String:
			opts["dancer_soldier"] = str(resort.dancer)
	if resort.get("band") is Dictionary:
		opts["band"] = resort.band
	var plot: Array = plan.get("plot", [0, 0])
	if CantinaPlan.stamp(gen, build, float(at[0]), float(at[1]), float(plot[0]), float(plot[1]), opts, false).is_empty():
		return
	var origin := Vector3(float(gen.cantina_plan.at[0]), 0.0, float(gen.cantina_plan.at[1]))
	var front := Vector3.ZERO
	for m in gen._markers:
		if str(m.id) == "bar_front":
			front = WorldGround._v3(m.pos)
	for m in gen._markers:
		if str(m.id) == "cantina_owner":
			# A plain barkeep, as a mountain cantina's (SettlementGen._folk).
			m["role"] = "ambient"
			m["soldier"] = str(resort.get("barkeep", "local_merchant"))
			m["face"] = [front.x, front.y, front.z]
			m.erase("npc")
	# Party-goers on the plan's party spots, each with their own groove.
	var party: Dictionary = resort.get("party", {})
	var grooves: Array = party.get("groove", [])
	var n := 0
	for spot in plan.get("party", []) if not party.is_empty() else []:
		n += 1
		var id := "cantina_party_%d" % n
		if gen._markers.any(func(m): return str(m.id) == id):
			continue
		var mk := { "id": id, "role": "ambient", "soldier": str(party.get("soldier", "local_patron")),
			"pos": _a(origin + WorldGround._v3(spot.pos)) }
		if spot.has("face"):
			mk["face"] = _a(origin + WorldGround._v3(spot.face))
		if n <= grooves.size():
			mk["profile"] = { "groove": float(grooves[n - 1]) }
		gen._markers.append(mk)


## Resort guests: on the plan's guest spots, and standing on the sand.
static func _people(gen: Gen, resort: Dictionary, gy: Callable) -> void:
	var guests: Dictionary = resort.get("guests", {})
	if guests.is_empty():
		return
	var who := str(guests.get("soldier", "local_resident"))
	for m in gen._markers:
		if (guests.get("spots", []) as Array).has(str(m.id)):
			m["role"] = "ambient"
			m["soldier"] = who
	var n := 0
	for s in guests.get("beach", []):
		n += 1
		var u := float(s[0])
		var v := float(s[1])
		var fu := float(s[2]) if s.size() > 3 else u + 5.0
		var fv := float(s[3]) if s.size() > 3 else v
		gen._markers.append({ "id": "guest_beach_%d" % n, "role": "ambient", "soldier": who,
			"pos": [u, snappedf(float(gy.call(u, v)), 0.01), v], "face": [fu, snappedf(float(gy.call(fu, fv)), 0.01), fv] })


## A house on its own level over a plinth: two solid boxes.
static func _house(gen: Gen, h: Dictionary, gy: Callable) -> void:
	var u := float(h.at[0])
	var v := float(h.at[1])
	var hx := float(h.size[0]) * 0.5
	var hz := float(h.size[2]) * 0.5
	var low := INF
	for sx: float in [-1.0, 0.0, 1.0]:
		for sz: float in [-1.0, 0.0, 1.0]:
			low = minf(low, float(gy.call(u + sx * (hx + PLINTH_OUT), v + sz * (hz + PLINTH_OUT))))
	var y0 := snappedf(float(gy.call(u, v)) + FLOOR_UP, 0.01)
	var id := str(h.get("id", "casa"))
	gen._layout_box(id + "_plinth", "resort", "solid",
		[u - hx - PLINTH_OUT, snappedf(low - PLINTH_DOWN, 0.01), v - hz - PLINTH_OUT], [u + hx + PLINTH_OUT, y0, v + hz + PLINTH_OUT])
	var extra := { "look": str(h.get("look", "hut_block")), "face": str(h.get("face", "+x")) }
	if h.has("villa"):
		extra["villa"] = str(h.villa)
	gen._layout_box(id, "resort", "building", [u - hx, y0, v - hz], [u + hx, y0 + float(h.size[1]), v + hz], extra)


## What is only drawn, in the resort's frame:
##   pavers     [Transform3D]: a paver's middle, lying on the ground along `path`
##   loungers   [Transform3D]: its foot end's middle on the sand, +x toward its head
##   umbrellas  [Vector3]: its foot
##   palms      [Transform3D]: as VolcanicIsland's (scale, lean and yaw in the basis)
static func _dressing(resort: Dictionary, gy: Callable) -> Dictionary:
	var lying := func(u: float, v: float, along: Vector2, lift: float) -> Transform3D:
		var y := float(gy.call(u, v))
		var n := Vector3(-(float(gy.call(u + 0.5, v)) - float(gy.call(u - 0.5, v))), 1.0,
			-(float(gy.call(u, v + 0.5)) - float(gy.call(u, v - 0.5)))).normalized()
		var z := Vector3(along.x, 0.0, along.y)
		z = (z - n * z.dot(n)).normalized()
		return Transform3D(Basis(n.cross(z), n, z), Vector3(u, y, v) + n * lift)
	var pavers: Array = []
	var path: Array = resort.get("path", [])
	var carry := 0.0
	for i in range(1, path.size()):
		var a := Vector2(float(path[i - 1][0]), float(path[i - 1][1]))
		var b := Vector2(float(path[i][0]), float(path[i][1]))
		var len := a.distance_to(b)
		var d := carry
		while d < len:
			var q := a.lerp(b, d / len)
			# (its low edge a little in the ground on a slope, its top just proud of it)
			pavers.append(lying.call(q.x, q.y, (b - a).normalized(), 0.0))
			d += PAVER_STEP
		carry = d - len
	var loungers: Array = []
	for l in resort.get("loungers", []):
		var yaw := deg_to_rad(float(l[2]) if l.size() > 2 else 0.0)
		loungers.append(Transform3D(Basis(Vector3.UP, yaw), Vector3(float(l[0]), float(gy.call(float(l[0]), float(l[1]))), float(l[1]))))
	var umbrellas: Array = []
	for s in resort.get("umbrellas", []):
		umbrellas.append(Vector3(float(s[0]), float(gy.call(float(s[0]), float(s[1]))), float(s[1])))
	var palms: Array = []
	for s in resort.get("palms", []):
		var sc: float = float(s[2]) if s.size() > 2 else 1.0
		var bs := Basis(Vector3.UP, deg_to_rad(float(s[4]) if s.size() > 4 else 0.0)) \
			* Basis(Vector3.BACK, -deg_to_rad(float(s[3]) if s.size() > 3 else 0.0))
		palms.append(Transform3D(bs.scaled(Vector3.ONE * sc), Vector3(float(s[0]), float(gy.call(float(s[0]), float(s[1]))) - 0.15, float(s[1]))))
	return { "pavers": pavers, "loungers": loungers, "umbrellas": umbrellas, "palms": palms }


static func _a(p: Vector3) -> Array:
	return [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)]
