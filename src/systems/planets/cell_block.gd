extends RefCounted
## The prison cells lining a bulb's wall (town_kit.json domes dug_barracks
## "cells"): tiers of cells all the way round the dome inside its wall, the gate
## left clear, each cell a cot and nothing else behind a front of metal bars with
## a barred door, many of the doors swung open. A catwalk with a rail runs along
## the front of every tier above the floor, ladders up to them here and there, and
## some cells have an inmate in them (TownGen lays those as ambient people).
##
## Everything is measured in the dome's own frame (a toward the gate, b across, y
## up) from the "cells" block and the dome's radius; angles go round from the gate
## (+a) toward +b. `cells` is the part every side agrees on (which cells, which
## doors are open), so the colliders (built in the greybox), the look and the
## people all line up. The look is one mesh per material (render rules 1 to 3).
##
##     var cb := CellBlock.new(cells_cfg, radius, center, gate)
##     cb.commit(parent, mats)              # the look
##     body_tris = cb.collider_tris()       # town frame
##     for s in cb.ladder_specs(): Ladders.add(anchor, s)

const Ladders := preload("res://src/systems/world/ladders.gd")

const BARS := Color("#9aa1a6")
const SLAB := Color("#5d6164")
const WALL := Color("#6e7173")
const COT := Color("#3d4245")
const MATTRESS := Color("#68705c")
const PILLOW := Color("#c8c3b4")
const RAIL := Color("#c9a227")
const RUNG := 0.3

var cfg: Dictionary
var r := 66.0                       ## the dome's radius
var frame: Transform3D              ## dome-local (a, y, b) to the town's frame
var list: Array = []                ## cells(cfg, r)

var _bars := PrimBatch.new()
var _slab := PrimBatch.new()
var _wall := PrimBatch.new()
var _cot := PrimBatch.new()
var _mattress := PrimBatch.new()
var _pillow := PrimBatch.new()
var _rail := PrimBatch.new()


func _init(cells_cfg: Dictionary, radius: float, center: Vector3, gate: Vector2) -> void:
	cfg = cells_cfg
	r = radius
	var ga := Vector3(gate.x, 0, gate.y).normalized()
	frame = Transform3D(Basis(ga, Vector3.UP, ga.cross(Vector3.UP)), center)
	list = cells(cfg, r)


# ------------------------------------------------------------------ the layout (pure numbers)

## The block's radii and heights: rb the back wall's inner face, rf the bars, rc
## the catwalks' edge, h a tier's height, n the tiers, top the roof.
static func dims(c: Dictionary, radius: float) -> Dictionary:
	var rb := radius - float(c.get("back_in", 2.0))
	var rf := rb - float(c.get("depth", 4.4))
	var h := float(c.get("tier_h", 3.0))
	var n := int(c.get("tiers", 3))
	return { "rb": rb, "rf": rf, "rc": rf - float(c.get("catwalk", 1.5)), "h": h, "n": n, "top": h * n,
		"slab": float(c.get("slab", 0.3)) }


## Every cell: { i (round the ring), tier, th0, th1, th (its middle, radians from
## the gate toward +b), open (its door swung out), swing (radians) }. The same
## for the same block every time (its seed).
static func cells(c: Dictionary, radius: float) -> Array:
	var d := dims(c, radius)
	var s := deg_to_rad(float(c.get("from_deg", 18.0)))
	var span := TAU - 2.0 * s
	var count := maxi(1, int(floor(span * float(d.rf) / float(c.get("width", 3.2)))))
	var step := span / count
	var rng := RandomNumberGenerator.new()
	rng.seed = int(c.get("seed", 1200))
	var share := float(c.get("open", 0.6))
	var out: Array = []
	for t in int(d.n):
		for i in count:
			var th0 := s + step * i
			var open := rng.randf() < share
			out.append({ "i": i, "tier": t, "th0": th0, "th1": th0 + step, "th": th0 + step * 0.5,
				"open": open, "swing": deg_to_rad(rng.randf_range(60.0, 105.0)) })
	return out


## How many cells round one tier.
static func per_tier(c: Dictionary, radius: float) -> int:
	return cells(c, radius).size() / maxi(1, int(dims(c, radius).n))


## The cell nearest `deg` (degrees from the gate toward +b) on `tier`'s middle,
## where someone in it stands: { at: Vector3 (a, y, b), face: Vector3 }.
static func spot(c: Dictionary, radius: float, deg: float, tier: int) -> Dictionary:
	var d := dims(c, radius)
	var want := fposmod(deg_to_rad(deg), TAU)
	var best: Dictionary = {}
	for cl in cells(c, radius):
		if int(cl.tier) != tier:
			continue
		if best.is_empty() or absf(float(cl.th) - want) < absf(float(best.th) - want):
			best = cl
	if best.is_empty():
		return {}
	var th := float(best.th)
	var y := float(d.h) * tier
	var at := _p(float(d.rf) + float(c.get("depth", 4.4)) * 0.4, th, y)
	return { "at": at, "face": _p(float(d.rf) - 2.0, th, y) }


## Which cells have a ladder up to them: { "i|tier": true } for the catwalk's rail gap.
static func ladder_cells(c: Dictionary, radius: float) -> Dictionary:
	var out := {}
	var n := per_tier(c, radius)
	var s := deg_to_rad(float(c.get("from_deg", 18.0)))
	var step := (TAU - 2.0 * s) / n
	for deg in c.get("ladders_deg", []):
		var i := clampi(int(floor((fposmod(deg_to_rad(float(deg)), TAU) - s) / step)), 0, n - 1)
		for t in range(1, int(dims(c, radius).n)):
			out["%d|%d" % [i, t]] = true
	return out


## A point at radius `rho`, angle `th`, height `y` in the dome's frame.
static func _p(rho: float, th: float, y: float) -> Vector3:
	return Vector3(rho * cos(th), y, rho * sin(th))


## The frame of a box standing at angle `th`: x out along the radius, z round the ring.
static func _radial(th: float, at: Vector3) -> Transform3D:
	var x := Vector3(cos(th), 0, sin(th))
	return Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), at)


# ------------------------------------------------------------------ the pieces

## Each piece once, as [batch or null, kind, ...]: the look and the colliders read
## the same list. Kinds: "box" [size, xf] and "sector" [r0, r1, th0, th1, y0, y1].
func _pieces() -> Array:
	var d := dims(cfg, r)
	var out: Array = []
	var rb := float(d.rb)
	var rf := float(d.rf)
	var rc := float(d.rc)
	var h := float(d.h)
	var top := float(d.top)
	var slab := float(d.slab)
	var div := 0.2
	var bar := float(cfg.get("bar", 0.05))
	var gap := float(cfg.get("bar_gap", 0.24))
	var door_w := float(cfg.get("door_w", 1.0))
	var cot: Array = cfg.get("cot", [2.0, 0.8, 0.45])
	var ladders := ladder_cells(cfg, r)
	var n := per_tier(cfg, r)
	var s := deg_to_rad(float(cfg.get("from_deg", 18.0)))
	var step := (TAU - 2.0 * s) / n
	# The back wall behind every cell and the roof over the top tier out to the dome's wall.
	for i in n:
		var th0 := s + step * i
		out.append([_wall, "sector", rb, rb + 0.25, th0, th0 + step, 0.0, top - 0.05])
		out.append([_slab, "sector", rf - 0.3, r - 0.3, th0, th0 + step, top - slab, top])
		for t in range(1, int(d.n)):
			out.append([_slab, "sector", rc, rb + 0.1, th0, th0 + step, h * t - slab, h * t])
	# A divider between each pair of cells (and at both ends), all the tiers tall.
	for i in n + 1:
		var th := s + step * i
		# Into the back wall a little: no face of it level with the wall's.
		out.append([_wall, "box", Vector3(rb - rf + 0.12, top - 0.1, div), _radial(th, _p((rf + rb + 0.12) * 0.5, th, (top - 0.1) * 0.5))])
	for cl in list:
		var t := int(cl.tier)
		var th0 := float(cl.th0)
		var th1 := float(cl.th1)
		var y0 := h * t
		var y1 := h * (t + 1) - slab
		var tall := y1 - y0
		var e := (div * 0.5) / rf
		var p0 := _p(rf, th0 + e, y0)
		var p1 := _p(rf, th1 - e, y0)
		var u := (p1 - p0).normalized()
		var length := p0.distance_to(p1)
		var face := u.cross(Vector3.UP)           # out toward the wall
		var turn := Basis(u, Vector3.UP, u.cross(Vector3.UP))
		var fixed := length - door_w
		# The bars: the fixed run, its rails top and bottom; the door at the divider end.
		var k := 1
		while k * gap < fixed - 0.02:
			out.append([_bars, "look", Vector3(bar, tall, bar), Transform3D(turn, p0 + u * (k * gap) + Vector3(0, tall * 0.5, 0))])
			k += 1
		for ry in [0.08, tall - 0.08]:
			out.append([_bars, "look", Vector3(fixed, 0.08, 0.08), Transform3D(turn, p0 + u * (fixed * 0.5) + Vector3(0, ry, 0))])
		out.append([null, "box", Vector3(fixed, tall, 0.1), Transform3D(turn, p0 + u * (fixed * 0.5) + Vector3(0, tall * 0.5, 0))])
		var hinge := p1
		var leaf := -u if not bool(cl.open) else (-u * cos(float(cl.swing)) - face * sin(float(cl.swing))).normalized()
		var lturn := Basis(-leaf, Vector3.UP, (-leaf).cross(Vector3.UP))
		var dk := 1
		while dk * gap < door_w - 0.02:
			out.append([_bars, "look", Vector3(bar, tall - 0.1, bar), Transform3D(lturn, hinge + leaf * (dk * gap) + Vector3(0, tall * 0.5, 0))])
			dk += 1
		for ry in [0.1, tall * 0.5, tall - 0.12]:
			out.append([_bars, "look", Vector3(door_w, 0.07, 0.07), Transform3D(lturn, hinge + leaf * (door_w * 0.5) + Vector3(0, ry, 0))])
		out.append([_bars, "look", Vector3(0.09, tall, 0.09), Transform3D(turn, hinge + Vector3(0, tall * 0.5, 0))])
		out.append([null, "box", Vector3(door_w, tall, 0.1), Transform3D(lturn, hinge + leaf * (door_w * 0.5) + Vector3(0, tall * 0.5, 0))])
		# The cot, along the divider away from the door, its head at the back wall.
		var cl_len := float(cot[0])
		var cw := float(cot[1])
		var ch := float(cot[2])
		var cr := rb - 0.25 - cl_len * 0.5
		var cth := th0 + (div * 0.5 + 0.08 + cw * 0.5) / cr
		var cxf := _radial(cth, _p(cr, cth, y0))
		out.append([_cot, "look", Vector3(cl_len, 0.08, cw), cxf * Transform3D(Basis.IDENTITY, Vector3(0, ch - 0.04, 0))])
		for lx in [-1.0, 1.0]:
			for lz in [-1.0, 1.0]:
				out.append([_cot, "look", Vector3(0.05, ch - 0.06, 0.05),
					cxf * Transform3D(Basis.IDENTITY, Vector3(lx * (cl_len * 0.5 - 0.06), (ch - 0.06) * 0.5, lz * (cw * 0.5 - 0.05)))])
		out.append([_mattress, "look", Vector3(cl_len - 0.08, 0.13, cw - 0.06), cxf * Transform3D(Basis.IDENTITY, Vector3(0, ch + 0.035, 0))])
		out.append([_pillow, "look", Vector3(0.36, 0.1, cw - 0.16), cxf * Transform3D(Basis.IDENTITY, Vector3(cl_len * 0.5 - 0.26, ch + 0.13, 0))])
		# The catwalk's rail along the front of the tiers above the floor (a gap at a ladder).
		if t >= 1 and not ladders.has("%d|%d" % [int(cl.i), t]):
			var q0 := _p(rc + 0.06, th0, y0)
			var q1 := _p(rc + 0.06, th1, y0)
			var ru := (q1 - q0).normalized()
			var rturn := Basis(ru, Vector3.UP, ru.cross(Vector3.UP))
			var rl := q0.distance_to(q1)
			for ry in [0.55, 1.05]:
				out.append([_rail, "look", Vector3(rl + 0.02, 0.06, 0.06), Transform3D(rturn, (q0 + q1) * 0.5 + Vector3(0, ry, 0))])
			out.append([_rail, "look", Vector3(0.06, 1.08, 0.06), Transform3D(rturn, q0 + Vector3(0, 0.54, 0))])
			out.append([null, "box", Vector3(rl, 1.1, 0.1), Transform3D(rturn, (q0 + q1) * 0.5 + Vector3(0, 0.55, 0))])
	# The ladders: rails and rungs, outside the catwalk's edge.
	for lad in _ladders():
		var foot: Vector3 = lad.foot
		var fwd: Vector3 = lad.fwd
		var side := fwd.cross(Vector3.UP).normalized()
		var lh := float(lad.h) + 1.0
		var turn := Basis(fwd, Vector3.UP, side)
		for sz in [-0.25, 0.25]:
			out.append([_rail, "look", Vector3(0.06, lh, 0.06), Transform3D(turn, foot + side * sz + Vector3(0, lh * 0.5, 0))])
		var k := 1
		while k * RUNG < float(lad.h):
			out.append([_rail, "look", Vector3(0.05, 0.05, 0.5), Transform3D(turn, foot + Vector3(0, k * RUNG, 0))])
			k += 1
	return out


## The ladders up to the catwalks, dome-local: { foot, fwd (into the rungs, out
## toward the wall), h }, one per tier at each of the block's ladders_deg.
func _ladders() -> Array:
	var d := dims(cfg, r)
	var n := per_tier(cfg, r)
	var s := deg_to_rad(float(cfg.get("from_deg", 18.0)))
	var step := (TAU - 2.0 * s) / n
	var out: Array = []
	for deg in cfg.get("ladders_deg", []):
		var i := clampi(int(floor((fposmod(deg_to_rad(float(deg)), TAU) - s) / step)), 0, n - 1)
		var th := s + step * (i + 0.5)
		for t in range(1, int(d.n)):
			out.append({ "foot": _p(float(d.rc) - 0.3, th, float(d.h) * (t - 1)), "fwd": Vector3(cos(th), 0, sin(th)), "h": float(d.h) })
	return out


func ladder_specs() -> Array:
	var out: Array = []
	for l in _ladders():
		out.append(Ladders.spec(frame * (l.foot as Vector3), frame.basis * (l.fwd as Vector3), float(l.h)))
	return out


## An annular sector's triangles (dome frame) as [vertices, normals, uvs]: its top,
## bottom, inner and outer faces, and its two ends.
static func _sector(r0: float, r1: float, th0: float, th1: float, y0: float, y1: float) -> Array:
	var out := [[], [], []]
	var a0 := Vector3(cos(th0), 0, sin(th0))
	var a1 := Vector3(cos(th1), 0, sin(th1))
	var p := func(rr: float, a: Vector3, y: float) -> Vector3: return a * rr + Vector3(0, y, 0)
	var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	var up := Vector3.UP
	var dn := Vector3.DOWN
	PrimBatch._quad(out, p.call(r0, a0, y1), p.call(r1, a0, y1), p.call(r1, a1, y1), p.call(r0, a1, y1), [up, up, up, up], uv)
	PrimBatch._quad(out, p.call(r0, a0, y0), p.call(r0, a1, y0), p.call(r1, a1, y0), p.call(r1, a0, y0), [dn, dn, dn, dn], uv)
	PrimBatch._quad(out, p.call(r0, a0, y0), p.call(r0, a0, y1), p.call(r0, a1, y1), p.call(r0, a1, y0), [-a0, -a0, -a1, -a1], uv)
	PrimBatch._quad(out, p.call(r1, a0, y0), p.call(r1, a1, y0), p.call(r1, a1, y1), p.call(r1, a0, y1), [a0, a1, a1, a0], uv)
	var e0 := a0.cross(up)
	var e1 := up.cross(a1)
	PrimBatch._quad(out, p.call(r0, a0, y0), p.call(r1, a0, y0), p.call(r1, a0, y1), p.call(r0, a0, y1), [e0, e0, e0, e0], uv)
	PrimBatch._quad(out, p.call(r0, a1, y0), p.call(r0, a1, y1), p.call(r1, a1, y1), p.call(r1, a1, y0), [e1, e1, e1, e1], uv)
	return PrimBatch._packed(out)


## The colliders' triangles in the town's frame: the slabs, roof, back wall and
## dividers, each cell's bars (the fixed run and the door leaf, open or shut) and
## the catwalks' rails. Built in the greybox (the station's colliders).
func collider_tris() -> PackedVector3Array:
	var tris := PackedVector3Array()
	for pc in _pieces():
		match str(pc[1]):
			"box":
				tris.append_array(frame * (pc[3] as Transform3D) * (PrimBatch._box_flat(pc[2])[0] as PackedVector3Array))
			"sector":
				tris.append_array(frame * (_sector(pc[2], pc[3], pc[4], pc[5], pc[6], pc[7])[0] as PackedVector3Array))
	return tris


## The look: one mesh per material, under `parent` (placed in the town's frame).
func commit(parent: Node3D, mats: LookMaterials) -> int:
	for pc in _pieces():
		var pb = pc[0]
		if pb == null:
			continue
		match str(pc[1]):
			"box", "look":
				(pb as PrimBatch).add_box(pc[2], frame * (pc[3] as Transform3D))
			"sector":
				(pb as PrimBatch)._put(_sector(pc[2], pc[3], pc[4], pc[5], pc[6], pc[7]), frame)
	var made := 0
	for pair in [[_bars, mats.flat(BARS, 0.32, 0.9)], [_slab, mats.flat(SLAB, 0.85, 0.3)], [_wall, mats.flat(WALL, 0.8, 0.35)],
			[_cot, mats.flat(COT, 0.6, 0.6)], [_mattress, mats.flat(MATTRESS, 0.95, 0.0)], [_pillow, mats.flat(PILLOW, 0.95, 0.0)],
			[_rail, mats.flat(RAIL, 0.6, 0.4)]]:
		var b: PrimBatch = pair[0]
		if b.is_empty():
			continue
		var mi := MeshInstance3D.new()
		mi.name = "Cells%d" % made
		mi.mesh = b.commit()
		mi.material_override = pair[1]
		parent.add_child(mi)
		made += 1
	return made
