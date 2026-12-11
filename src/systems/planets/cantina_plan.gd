extends RefCounted
## Issue #1221: a cantina's plan. A cantina that names one is not TownGen's box
## of five walls: its shape and rooms come from one data file
## (content/core/cantinas/<plan>.json, the pattern of barracks_interior.json),
## stamped here into ordinary town boxes and markers, so the validator, the
## colliders, the ship's ground and the navmesh take it as they take a house.
## CantinaPlanLook draws it from content/look/cantinas/<plan>.json.
##
## A place asks for one with a "cantina_build" block (a planet's own, or a
## settlement place's):
##
##   "cantina_build": { "plan": "hayloft", "finish": { "floor": "planks" } }
##
## `finish` is optional: it lays over the look file's own (floor, wall, door).
## `dancers` is optional too (issue #1226): soldier profiles a plan's dancer
## spots pick from by their "cast" (0, the first, when a spot has none).
## No "cantina_build" is today's box, unchanged.
##
## The plan's frame: [u, y, v] metres. u runs from the plot's back wall toward
## its door side (the layout's +x), v across from the plot's middle line (the
## layout's z), y up from the paving. The plan is drawn for a `plot` [length,
## width] and must fit the plot the town gives its cantina (the place's cantina
## size): its front edge stands on the plot's front edge, so the street, the
## yard and every other building stay where they are. Too big for the plot and
## the town builds the box instead, with an error.
##
## The file:
##   plot      [length, width] it was drawn for
##   boxes     town boxes in the plan's frame: { id, kind, min, max, ... }. Any
##             other key rides along (shape, standable, rise_toward, a ring's
##             thickness and gaps). Every one lands in zone "cantina" tagged
##             "plan": <id>. Keep the ids the rest of the game looks for:
##             bar_counter and cantina_stage; a plain rectangular main room may
##             keep cantina_wall_w / _n / _s / _e_s / _e_n, cantina_door_lintel
##             and cantina_roof so the bar's and the club's dressing find it.
##   floors    what the plan's own floor slab covers (the look only):
##             { "rect": [u0, v0, u1, v1] } or { "disc": [u, v, r] }
##   doors     { id, at: [u, y, v] (the middle of the opening, on the face the
##             door is dressed on), face: "+x" | "-x" | "+z" | "-z" (out of that
##             face), half, height, type? } - the look's door types: "arch",
##             "portal", "barn", "ring". The opening itself is the plan's boxes.
##   door      where "cantina_door" stands (outside, in front of the way in)
##   owner     where "cantina_owner" stands; bar_front: where you talk to them
##   patrons   [{ pos, face }]: "patron_1".. (only where the town has patrons)
##   dancers   [{ pos, face }]: "cantina_dancer" (the first: the stage's), then
##             "cantina_dancer_2".. - only when the place has a dancer. "cast":
##             which of the place's cantina_build.dancers this one is
##   band      [{ pos, face }]: the place's band players stand on these in turn
##             (opts "band": { players: [{ id, soldier, prop }] })
##   party     [{ pos, face }]: "cantina_party_1".., party-goers filling the room
##             (the place's cantina_build.party names their profile; _party)
##   markers   any other marker, as town data ("pos" and "face" in the plan's frame).
##             "bar_seat_1".. (issue #1224) are where the bar's regulars stand
##             (CommunityNpc.seats), for a bar that is not a straight counter on the ground

##
## Issue #1252: the format is any building's now (BuildingPlan reads it, and a
## shop or a garage is a plan of another "kind"). What is here is the cantina
## kind's own: its plot in a town, its zone, its three markers and its people.

const BuildingPlan := preload("res://src/systems/planets/building_plan.gd")


static func read(id: String) -> Dictionary:
	return BuildingPlan.read(id)


## Does the plan fit a plot `l` long and `w` wide?
static func fits(plan: Dictionary, l: float, w: float) -> bool:
	return BuildingPlan.fits(plan, l, w)


## Stamps the plan `build` names into `gen` (a TownGen) on the plot whose back
## wall is at x `x0`, `l` long and `w` wide about z `cz`. Returns what
## TownGen._cantina returns ({ x0, end, z0, z1, cz }), or {} when there is no
## such plan or it does not fit (the caller builds the box).
static func stamp(gen, build: Dictionary, x0: float, cz: float, l: float, w: float, opts: Dictionary, patrons: bool) -> Dictionary:
	var id := str(build.get("plan", ""))
	var plan := read(id)
	if plan.is_empty():
		push_error("CantinaPlan: no plan '%s' in content/core/cantinas/" % id)
		return {}
	if BuildingPlan.kind_of(plan) != "cantina":
		push_error("CantinaPlan: plan '%s' is a %s, not a cantina" % [id, BuildingPlan.kind_of(plan)])
		return {}
	if not fits(plan, l, w):
		push_error("CantinaPlan: plan '%s' (plot %s) does not fit a cantina %s by %s" % [id, str(plan.get("plot", [])), l, w])
		return {}
	var ox := x0 + l - float(plan.plot[0])           # the plan's front on the plot's front
	var at := func(p: Array) -> Array:
		return [snappedf(ox + float(p[0]), 0.01), snappedf(float(p[1]), 0.01), snappedf(cz + float(p[2]), 0.01)]
	for b: Dictionary in plan.get("boxes", []):
		var extra := BuildingPlan.extras(b, id)
		if extra.has("room_v"):                  # issue #1225: a bar off the plot's middle line (CantinaDressing.bar_frame's room_z)
			extra["room_z"] = snappedf(cz + float(extra.room_v), 0.01)
			extra.erase("room_v")
		gen._layout_box(str(b.id), "cantina", str(b.kind), at.call(b.min), at.call(b.max), extra)
	# The three every cantina has: the way in, the owner and the spot at the bar.
	gen._marker("cantina_door", at.call(plan.door), "waypoint")
	var owner := { "id": "cantina_owner", "pos": at.call(plan.owner), "role": "npc", "npc": "cantina_owner" }
	for key in ["card", "look", "planet"]:
		if opts.has("cantina_" + key):
			owner[key] = str(opts["cantina_" + key])
	gen._markers.append(owner)
	gen._marker("bar_front", at.call(plan.bar_front), "interact")
	var who := func(mid: String, spot: Dictionary, soldier: String, more: Dictionary = {}) -> void:
		var m := { "id": mid, "pos": at.call(spot.pos), "role": "ambient", "soldier": soldier }
		if spot.has("face"):
			m["face"] = at.call(spot.face)
		m.merge(more)
		gen._markers.append(m)
	if patrons:
		var n := 1
		for spot: Dictionary in plan.get("patrons", []):
			who.call("patron_%d" % n, spot, "local_patron")
			n += 1
	var gs: Dictionary = opts.get("guards_side", {})
	if bool(opts.get("stage_dancer", false)) or gs.has("stage_dancer"):
		var soldier := str(opts.get("dancer_soldier", gs.get("stage_dancer", "cantina_dancer")))
		var cast: Array = build.get("dancers", [])      # issue #1226: a spot's "cast" picks one of the place's profiles
		var n := 1
		for spot: Dictionary in plan.get("dancers", []):
			var k := int(spot.get("cast", 0))
			who.call("cantina_dancer" if n == 1 else "cantina_dancer_%d" % n, spot, str(cast[k]) if k < cast.size() else soldier)
			n += 1
	var spots: Array = plan.get("band", [])
	var k := 0
	for p: Dictionary in (opts.get("band", {}) as Dictionary).get("players", []):
		if k >= spots.size():
			break
		who.call(str(p.id), spots[k], str(p.soldier), { "prop": str(p.prop) } if p.has("prop") else {})
		k += 1
	_party(plan, build, opts, who)
	for m: Dictionary in plan.get("markers", []):
		var mk := m.duplicate(true)
		mk["pos"] = at.call(m.pos)
		if m.has("face"):
			mk["face"] = at.call(m.face)
		gen._markers.append(mk)
	var z0 := cz - w * 0.5
	gen._core.append(Rect2(x0, z0, l, w))
	gen._zones.append({ "id": "cantina", "min": [x0, z0], "max": [x0 + l, z0 + w] })
	gen.cantina_plan = { "plan": id, "at": [snappedf(ox, 0.01), snappedf(cz, 0.01)], "finish": (build.get("finish", {}) as Dictionary).duplicate(true) }
	if bool(plan.get("box_bar", false)):       # issue #1225: a straight bar on the ground keeps the box's back bar, lamps and stage light (CantinaDressing)
		gen.cantina_plan["box_bar"] = true
	return { "x0": x0, "end": x0 + l, "z0": z0, "z1": z0 + w, "cz": cz }


## Issue #1220: party-goers in the parts of the cantina with nobody else in them
## (the plan's "party": [{ pos, face }]), as "cantina_party_1" and up. Their
## soldier profile is the place's ("cantina_build": { "party": "<profile>" }, or
## opts "party"), else local_raver: a patron who dances where they stand.
static func _party(plan: Dictionary, build: Dictionary, opts: Dictionary, who: Callable) -> void:
	var soldier := str(build.get("party", opts.get("party", "local_raver")))
	var n := 1
	for spot: Dictionary in plan.get("party", []):
		# Issue #1225: a spot may name its own soldier and what it changes in the profile (TownDemo lays "profile" over it).
		who.call("cantina_party_%d" % n, spot, str(spot.get("soldier", soldier)), { "profile": (spot.profile as Dictionary).duplicate(true) } if spot.has("profile") else {})
		n += 1
