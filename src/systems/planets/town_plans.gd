extends RefCounted
## Issue #1252: a building plan on a lot of a town layout (BuildingPlan's other
## way in: HeightsPlans carves one out of a block of the Heights). A place asks
## for shops with a "shops" block (a planet's own, or a settlement place's):
##
##   "shops": [{ "plan": "corner_shop", "vendor": "vendor_1" }]
##
## `vendor`: the marker of the market stall whose keeper moves in (the trader
## bound to that marker, content/core/vendors, trades where the marker is, so
## the [E] goes with it). The shop takes the house lot nearest that stall: the
## house TownGen would have built there is not built, the plan's boxes are
## stamped in its place as ordinary town boxes (so the validator, the colliders,
## the ship's ground and the navmesh take them as they take a house), its open
## front on the lot's street edge, a roof slab over it, and the stall's counter
## and back panel leave the square. Every other lot gets the house it had.
##
## A plan that is no shop, garage or atrium, has a ramp or a ring in it, or is
## bigger than every free lot is refused with an error: the stall and the houses
## stand as before.
##
## Preload-only (no class_name), as BuildingPlan.

const BuildingPlan := preload("res://src/systems/planets/building_plan.gd")
const DIRS := { "+x": Vector3(1, 0, 0), "-x": Vector3(-1, 0, 0), "+z": Vector3(0, 0, 1), "-z": Vector3(0, 0, -1) }
const ROOF_M := 0.3             ## the slab over a plan standing on its own
const STALL_REACH_M := 3.0      ## a stall's counter is this near its keeper's marker

static var off := false         ## probes: the town with no shops in it (every stall in its square), for a before and after


## The plan's frame in the layout's: its front (+u) out of `face`, on the lot's
## edge on that side, the plan centred across the lot.
static func frame(lot: Rect2, face: String, plan: Dictionary) -> Transform3D:
	var f: Vector3 = DIRS.get(face, DIRS["+x"])
	var c := lot.get_center()
	var half := (lot.size.x if face.ends_with("x") else lot.size.y) * 0.5
	var o := Vector3(c.x, 0.0, c.y) + f * (half - float((plan.get("plot", [0, 0]) as Array)[0]))
	return Transform3D(Basis(f, Vector3.UP, f.cross(Vector3.UP)), Vector3(snappedf(o.x, 0.01), 0.0, snappedf(o.z, 0.01)))


## The frame of a shop of the town data's "shops" ({ at: [x, z], face }).
static func frame_of(shop: Dictionary) -> Transform3D:
	var f: Vector3 = DIRS.get(str(shop.get("face", "+x")), DIRS["+x"])
	var at: Array = shop.get("at", [0.0, 0.0])
	return Transform3D(Basis(f, Vector3.UP, f.cross(Vector3.UP)), Vector3(float(at[0]), 0.0, float(at[1])))


## The plan's boxes and the roof slab a plan standing on its own gets, in the
## plan's frame (what stamp() lays into the town, and what the look draws).
static func roofed(plan: Dictionary, id: String) -> Array:
	var out := BuildingPlan.boxes(plan, id)
	var plot: Array = plan.get("plot", [0, 0])
	var h := BuildingPlan.height(plan)
	out.append({ "id": "roof", "kind": "roof", "plan": id,
		"min": [0.0, h, -float(plot[1]) * 0.5], "max": [float(plot[0]), h + ROOF_M, float(plot[1]) * 0.5] })
	return out


## Why plan `id` can not stand on a lot of a town at all ("" when it can).
static func unfit(plan: Dictionary, id: String) -> String:
	if plan.is_empty():
		return "no plan '%s' in content/core/buildings/" % id
	if BuildingPlan.kind_of(plan) == "cantina":
		return "plan '%s' is a cantina (a town's cantina takes one with \"cantina_build\")" % id
	for b: Dictionary in plan.get("boxes", []):
		if str(b.kind) in ["ramp", "ring"]:
			return "plan '%s' has a %s in it (%s)" % [id, str(b.kind), str(b.id)]
	var out := BuildingPlan.outside(plan)
	if out != "":
		return "plan '%s': %s reaches outside its own plot" % [id, out]
	return ""


## Which lot each shop takes: { index into `lots`: shop }. The free lot nearest
## the shop's stall that the plan fits (its length along the lot's depth).
static func claim(gen, shops: Array, lots: Array) -> Dictionary:
	var out := {}
	if off:
		return out
	for shop: Dictionary in shops:
		var id := str(shop.get("plan", ""))
		var plan := BuildingPlan.read(id)
		var why := unfit(plan, id)
		var at := Vector2.ZERO
		if why == "":
			var found := false
			for m: Dictionary in gen._markers:
				if str(m.id) == str(shop.get("vendor", "")):
					at = Vector2(float(m.pos[0]), float(m.pos[2]))
					found = true
			if not found:
				why = "no stall keeper '%s' in this town for plan '%s'" % [str(shop.get("vendor", "")), id]
		if why != "":
			push_error("TownPlans: " + why)
			continue
		var best := -1
		var best_d := INF
		for i in lots.size():
			var r: Rect2 = lots[i]
			if out.has(i) or not BuildingPlan.fits(plan, r.size.y, r.size.x):
				continue
			var d := r.get_center().distance_to(at)
			if d < best_d:
				best_d = d
				best = i
		if best < 0:
			push_error("TownPlans: plan '%s' (plot %s) fits no free lot of this town" % [id, str(plan.get("plot", []))])
			continue
		out[best] = shop
	return out


## Stamps `shop`'s plan onto `lot` as the town's `n`th shop (1 and up), its
## front toward the street. Returns the town data's record of it:
## { plan, vendor, at: [x, z], face, n }.
static func stamp(gen, shop: Dictionary, lot: Rect2, north: bool, n: int) -> Dictionary:
	var id := str(shop.plan)
	var plan := BuildingPlan.read(id)
	var face := "-z" if north else "+z"
	var xf := frame(lot, face, plan)
	var at := func(p: Array) -> Array:
		var v := xf * Vector3(float(p[0]), float(p[1]), float(p[2]))
		return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]
	var zone := "residential_e" if north else "residential_w"
	for b: Dictionary in roofed(plan, id):
		var p: Array = at.call(b.min)
		var q: Array = at.call(b.max)
		var extra := b.duplicate()
		for k in ["id", "kind", "min", "max"]:
			extra.erase(k)
		extra["shop"] = n
		gen._layout_box("shop%d_%s" % [n, str(b.id)], zone, str(b.kind),
			[minf(p[0], q[0]), minf(p[1], q[1]), minf(p[2], q[2])], [maxf(p[0], q[0]), maxf(p[1], q[1]), maxf(p[2], q[2])], extra)
	# The stall's keeper moves behind the counter; its counter and back panel go.
	for m: Dictionary in gen._markers:
		if str(m.id) != str(shop.vendor):
			continue
		var old := Vector2(float(m.pos[0]), float(m.pos[2]))
		for i in range(gen._boxes.size() - 1, -1, -1):
			var b: Dictionary = gen._boxes[i]
			if not str(b.get("look", "")) in ["stall", "stall_back"]:
				continue
			var mid := Vector2((float(b.min[0]) + float(b.max[0])) * 0.5, (float(b.min[2]) + float(b.max[2])) * 0.5)
			if mid.distance_to(old) <= STALL_REACH_M:
				gen._boxes.remove_at(i)
		m["pos"] = at.call(plan.get("keeper", [0, 0, 0]))
		m["face"] = at.call(plan.get("counter_front", plan.get("keeper_face", [1, 0, 0])))
		m["shop"] = n
	var k := 1
	for spot: Dictionary in plan.get("patrons", []):
		var pm := { "id": "shop%d_patron_%d" % [n, k], "pos": at.call(spot.pos), "role": "ambient", "soldier": str(shop.get("patron", "local_patron")) }
		if spot.has("face"):
			pm["face"] = at.call(spot.face)
		gen._markers.append(pm)
		k += 1
	return { "plan": id, "vendor": str(shop.vendor), "at": [xf.origin.x, xf.origin.z], "face": face, "n": n }
