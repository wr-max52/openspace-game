extends Node3D
## Who and what is on the streets of a centre's quarter (the Crown's top outside
## the port's wall): the planet's `city_life` block for that centre, on the
## streets QuarterStreets plans from the quarter's own geometry.
##
##   - Walkers: locals strolling the wall street, the lanes and the avenues.
##     Each is a slot on a street; a slot's walker is built when you come within
##     in_m of it (never nearer than pop_m, so nobody appears in front of you)
##     and let go past out_m, at most `max` at once. The same slot is the same
##     person every time (its name key). They are NpcBodies run by one Townsfolk
##     of their own, walking straight between their points (no navmesh up
##     here: NpcBody.free_walk), so hurt one and the street fights back.
##     Issue #1172, a LAN game: the host's game builds them by the nearest
##     player there (its eye or a guest's feet) and they ride NetWorld with the
##     town's locals; a guest in the host's town builds none of its own.
##   - Parked speeders: the three models in their paints, stock, left along the
##     wall street and up the avenues (with traffic: only at the avenues' far
##     ends, the streets kept clear for it). Scenery (SpeederNode, not rideable,
##     not ticked), built and let go by distance like the walkers.
##   - Traffic (`traffic`): speeders driving the wall street and the avenues on
##     the paving, keeping right (StreetRoutes); they stop for the walkers and
##     you on foot in their lane, the walkers keeping to the kerbs.
##   - Squares: small squares where a pair of rows of homes would stand
##     (Heights.quarter_of keeps the homes off them). A market is TownMarket's
##     stalls with a keeper each (a `vendor` trades at it, through the port's
##     GearController like a mountain town's) and a few patrons; a speeder
##     seller's lot and a tuner's bench are the race crews' mechanic's stall
##     (SpeederStall) with their own shop. A square is built once, when you
##     first come within square_in_m, a piece a tick; its people sleep far off.
##   - Street scenes (issue #1157) are not ours: StreetSceneLife runs them for
##     every centre (Heights._scenes_plan); their plan moves our walkers round
##     the ones on a street's edge before we are made.
##
## One thing is built a tick, never a street at once (docs/RENDER_RULES.md 8,
## 9b, 11). Heights makes this node once the top's paving stands (_terrace).

const Streets := preload("res://src/systems/world/quarter_streets.gd")
const Kit := preload("res://src/systems/world/town_buildings.gd")
const Market := preload("res://src/systems/world/town_market.gd")
const City := preload("res://src/systems/world/heights_city.gd")
const Decor := preload("res://src/systems/world/town_decor.gd")
const StreetRoutes := preload("res://src/systems/world/street_routes.gd")
const Traffic := preload("res://src/systems/world/skyway_traffic.gd")
const Plans := preload("res://src/systems/world/heights_plans.gd")
const BuildingPlan := preload("res://src/systems/planets/building_plan.gd")
const Rings := preload("res://src/systems/npc/npc_rings.gd")

var demo                               ## town_demo.gd
var ground: WorldGround
var heights                            ## the Heights node
var e: Dictionary = {}                 ## the centre (Heights.centres)
var cfg: Dictionary = {}               ## its `city_life` block
var plan: Dictionary = {}              ## QuarterStreets.plan
var place := ""                        ## "<centre>_quarter": the first half of every post here
var walkers: Dictionary = {}           ## slot id -> NpcBody
var gone: Dictionary = {}              ## slot id -> true: died this visit, not built again
var parked: Dictionary = {}            ## slot id -> SpeederNode
var built: Dictionary = {}             ## square id -> its root
var people: Array = []                 ## the squares' keepers and patrons (asleep far off)
var vendors: Array = []                ## { cfg, pos } as GearController.vendors; handed over as they come
var folk                               ## the Townsfolk that runs everyone here
var builds := 0                        ## bodies and speeders built (tests, probes)
var frees := 0                         ## bodies and speeders let go
var _stalls: Array = []
var _queue: Array = []
var _vendors_given := 0
var _wrapped := false
var _tick := 0
var traffic                            ## speeders driving the wall street and the avenues (a SkywayTraffic on StreetRoutes' tracks), null with none
var shut_left := 0.0                    ## issue #1104: seconds the market's keepers will not deal with you
var shut_line := ""                     ## what they say meanwhile


func setup(town_demo, world_ground: WorldGround, heights_node, centre: Dictionary) -> void:
	demo = town_demo
	ground = world_ground
	heights = heights_node
	e = centre
	cfg = e.quarter.get("life", {})
	place = "%s_quarter" % str(e.id)
	name = "%sLife" % str(e.id).to_pascal_case()
	plan = e.streets if e.has("streets") else Streets.plan(e.quarter, int(e.seed), cfg, e.get("bins", e.get("keep", [])))


## The speeder mechanics' stalls built so far.
func stalls() -> Array:
	return _stalls.filter(func(s): return is_instance_valid(s))


## A point of the top in the world, `lift` over its paving.
func world(p: Vector2, lift := 0.05) -> Vector3:
	return _rock() * Vector3(p.x, float(e.quarter.y) + lift, p.y)


func _rock() -> Transform3D:
	return heights.to_global_xf(e.rock) if heights != null else (e.rock as Transform3D)


func _dir(d: Vector2) -> Vector3:
	return (_rock().basis * Vector3(d.x, 0.0, d.y)).normalized()


## How far `at` is for the eye, for building and letting go: its distance, or
## `hidden_x` times it when it is on another street than the one the eye stands
## in (a, b, w: its street's middle line and width), where the homes hide it.
## From over the roofs everything is seen.
func _reach(eye: Vector3, at: Vector3, slot: Dictionary, hidden_x: float) -> float:
	var d := eye.distance_to(at)
	var loc := _rock().affine_inverse() * eye
	if hidden_x <= 1.0 or loc.y - float(e.quarter.y) > 8.0:
		return d
	var a: Vector2 = slot.a
	var ab: Vector2 = (slot.b as Vector2) - a
	var p := Vector2(loc.x, loc.z)
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.01), 0.0, 1.0)
	return d if p.distance_to(a + ab * t) < float(slot.w) * 0.5 + 2.0 else d * hidden_x


## Issue #1172: _reach from the nearest of your eye and a LAN host's guests here.
func _reach_any(eye: Vector3, spots: Array, at: Vector3, slot: Dictionary, hidden_x: float) -> float:
	var d := _reach(eye, at, slot, hidden_x)
	for s in spots:
		d = minf(d, (s as Vector3).distance_to(at))     # a guest: plain distance (their roofs are not ours to judge)
	return d


## Whether the camera is looking at `at` (so a thing built there would be seen to appear).
func _in_view(at: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam != null and cam.is_position_in_frustum(at)


func _eye() -> Vector3:
	return demo.sight_eye() if demo != null and demo.is_inside_tree() and demo.has_method("sight_eye") else Vector3.INF


func _physics_process(dt: float) -> void:
	shut_left = maxf(shut_left - dt, 0.0)
	if demo == null or plan.is_empty():
		return
	_give_vendors()
	if traffic == null and not cfg.get("traffic", {}).is_empty() and ground != null:
		_traffic()
	if not _queue.is_empty():
		(_queue.pop_front() as Callable).call()
		return
	var eye := _eye()
	if eye == Vector3.INF:
		return
	_tick += 1
	match _tick % 4:
		0:
			_squares_step(eye)
		1:
			_walkers_step(eye)
		2:
			_parked_step(eye)
		3:
			_sleep_step(eye)


# ------------------------------------------------------------------ walkers

func _walkers_step(eye: Vector3) -> void:
	var wc: Dictionary = cfg.get("walkers", {})
	if wc.is_empty() or (NetSession.is_guest() and (bool(demo.get("lan_shared")) or not bool(demo.get("_lan_decided")))):
		return                        # a LAN guest in the host's town: the host's game runs them (NetWorld)
	var spots := Traffic.guest_spots()
	var out_m := float(wc.get("out_m", 130.0))
	var hidden_x := float(wc.get("hidden_x", 2.0))
	var let_go := 0
	for id in walkers.keys():
		var g = walkers[id]
		if not is_instance_valid(g):
			walkers.erase(id)
		elif g.dead:
			gone[id] = true           # it lies where it fell; nobody new takes the slot
			walkers.erase(id)
			_forget(g)
		elif let_go < 2 and not g.has_meta("street_event") and _reach_any(eye, spots, g.global_position, g.get_meta("slot"), hidden_x) > out_m:   # (issue #1105: one in a street event waits)
			walkers.erase(id)
			_forget(g)
			g.queue_free()
			frees += 1
			let_go += 1
	if walkers.size() >= int(wc.get("max", 20)):
		return
	var in_m := float(wc.get("in_m", 85.0))
	var pop_m := float(wc.get("pop_m", 10.0))
	var pop_seen_m := float(wc.get("pop_seen_m", 50.0))
	var best := {}
	var best_d := in_m
	for slot in plan.walkers:
		if walkers.has(slot.id) or gone.has(slot.id):
			continue
		var at := world(slot.pts[0])
		var d := _reach_any(eye, spots, at, slot, hidden_x)
		if d >= best_d or d < pop_m or Traffic.nearest(at, eye, spots) < pop_m:
			continue
		# In front of the camera, only far off: nobody appears before your eyes.
		if eye.distance_to(at) < pop_seen_m and _in_view(at + Vector3.UP):
			continue
		best = slot
		best_d = d
	if not best.is_empty():
		_walker(best)


func _walker(slot: Dictionary) -> void:
	var pts: Array = (slot.pts as Array).map(func(p): return world(p))
	var d: Vector3 = pts[1] - pts[0]
	var post := "%s/%s" % [place, slot.id]
	var g: NpcBody = demo.make_soldier(str(slot.soldier), pts[0], atan2(d.x, d.z), post, "npc:" + post)
	builds += 1
	if g == null:
		gone[slot.id] = true
		return
	walkers[slot.id] = g
	g.set_meta("slot", slot)
	g.set_meta("name_key", "npc:" + post)       # issue #1172: a LAN guest's copy is made with the same name and look
	_join(g, pts)


## One of ours: the port's own Townsfolk leaves it be (the "ranch" mark, as a
## mountain town's people), ours runs it, and it walks straight (no navmesh).
func _join(g: NpcBody, pts: Array = []) -> void:
	g.set_meta("ranch", place)
	g.nav = null
	g.free_walk = true
	if not demo.npc_brains:
		return
	if folk == null or not is_instance_valid(folk):
		folk = demo.make_townsfolk("QuarterFolk_" + str(e.id), [], str(cfg.get("label", e.get("name", ""))))
	folk.add_member(g)
	if pts.size() >= 2 and folk.brains.has(g):
		folk.brains[g].patrol_points = pts


func _forget(g: NpcBody) -> void:
	if folk != null and is_instance_valid(folk):
		folk.remove_member(g)
	demo.locals.erase(g)


# ------------------------------------------------------------------ street traffic

## Speeders driving every wall street and avenue on the paving (the
## life block's `traffic`: StreetRoutes for the lines, SkywayTraffic for the
## driving and the speeders built by distance). Made once.
func _traffic() -> void:
	var tc: Dictionary = (cfg.traffic as Dictionary).duplicate(true)
	# Its avenues end where the parked speeders start.
	if not tc.has("avenue_end_m"):
		tc["avenue_end_m"] = float(cfg.get("parked", {}).get("avenue_end_m", 0.0))
	if not tc.has("seed"):
		tc["seed"] = int(e.seed)
	if not tc.has("models"):
		tc["models"] = cfg.get("parked", {}).get("models", [])
	var tracks := StreetRoutes.tracks(plan, _rock(), float(e.quarter.y), ground.sphere(), tc)
	traffic = Traffic.new()
	traffic.setup_tracks(demo, ground, tracks, tc, "%sTraffic" % str(e.id).to_pascal_case())
	traffic.people = _people
	add_child(traffic)


## The walkers up and about near `eye`, for the street traffic to stop for:
## [where, velocity, a person] each.
func _people(eye: Vector3) -> Array:
	var out: Array = []
	var reach := float((cfg.traffic as Dictionary).get("awake_m", 220.0))
	for id in walkers:
		var b = walkers[id]
		if is_instance_valid(b) and b is CharacterBody3D and not bool(b.get("dead")) and (b as CharacterBody3D).global_position.distance_squared_to(eye) < reach * reach:
			out.append([(b as CharacterBody3D).global_position, (b as CharacterBody3D).velocity, 1])
	return out


# ------------------------------------------------------------------ parked speeders

func _parked_step(eye: Vector3) -> void:
	var pc: Dictionary = cfg.get("parked", {})
	if pc.is_empty():
		return
	var out_m := float(pc.get("out_m", 210.0))
	var hidden_x := float(pc.get("hidden_x", 2.0))
	for id in parked.keys():
		var s = parked[id]
		if not is_instance_valid(s):
			parked.erase(id)
		elif _reach(eye, s.global_position, s.get_meta("slot"), hidden_x) > out_m:
			parked.erase(id)
			s.queue_free()
			frees += 1
			break
	if parked.size() >= int(pc.get("max", 12)):
		return
	var best := {}
	var best_d := float(pc.get("in_m", 150.0))
	for slot in plan.parked:
		if parked.has(slot.id) or gone.has(slot.id):
			continue
		var at := world(slot.at)
		var d := _reach(eye, at, slot, hidden_x)
		if d < best_d and not (eye.distance_to(at) < float(pc.get("pop_seen_m", 60.0)) and _in_view(at + Vector3.UP)):
			best = slot
			best_d = d
	if not best.is_empty():
		var s := _speeder(str(best.model), str(best.paint), world(best.at, 0.0), _dir(best.dir), "Parked_" + str(best.id))
		if s == null:
			gone[best.id] = true
		else:
			s.set_meta("slot", best)
			parked[best.id] = s


## Issue #1101: parked speeder `s` was hijacked (Hijack): its slot stays empty
## this visit. Gives where its owner comes out: the nearest door a walker's
## route starts from (or beside it, with no route near).
func take(s: SpeederNode) -> Vector3:
	var at := s.global_position
	for id in parked.keys():
		if parked[id] == s:
			gone[id] = true
			parked.erase(id)
			break
	var door := at
	var best := 45.0
	for slot in plan.get("walkers", []):
		var p := world((slot.pts as Array)[0])
		var d := p.distance_to(at)
		if d < best:
			best = d
			door = p
	s.queue_free()
	return door


## A speeder left standing: stock, in one of its paints, nobody's to ride. It
## never moves, so it is not ticked.
func _speeder(model: String, paint: String, at: Vector3, nose: Vector3, node_name: String, parent: Node = null) -> SpeederNode:
	var c := HoverModel.load_config(model)
	if c.is_empty():
		return null
	var s := SpeederNode.new()
	s.setup(demo, ground, c, false, paint)
	(parent if parent != null else self).add_child(s)
	s.name = node_name
	s.place(at, atan2(-nose.x, -nose.z))
	s.set_physics_process(false)
	builds += 1
	return s


# ------------------------------------------------------------------ squares

func _squares_step(eye: Vector3) -> void:
	var in_m := float(cfg.get("square_in_m", 170.0))
	for sq in plan.squares:
		if built.has(sq.id):
			continue
		# (A square can say its own `in_m`: a landing field is seen from the air.)
		if eye.distance_to(world((sq.at as Vector2) + (sq.out as Vector2) * float(sq.depth) * 0.5)) > float(sq.cfg.get("in_m", in_m)):
			continue
		var root := Node3D.new()
		root.name = "Square_" + str(sq.id)
		add_child(root)
		built[sq.id] = root
		if str(sq.kind) == "market":
			_market(sq, root)
		elif str(sq.kind) == "landing":
			_landing(sq, root)
		else:
			_queue.append(_stall.bind(sq, root))
		return


## A market's stalls down the two sides of its square, their counters to the
## middle, the way through it left open from the street to the lane behind.
func _market(sq: Dictionary, root: Node3D) -> void:
	var mk: Dictionary = cfg.get("market", {})
	var sz := _stall_size()
	var list: Array = sq.cfg.get("stalls", [])
	var stalls := market_stalls(sq)
	var trades := {}
	for i in list.size():
		if (list[i] as Dictionary).has("wares"):
			trades[stalls[i].id] = { "wares": str(list[i].wares) }
	# What you bump into, with the look off too: the counters.
	var body := Kit._props_body()
	for st in stalls:
		if st.has("shop"):
			continue                                 # issue #1252: its counter is the shop's, in the block's own body
		body.add_child(Kit._box_shape([(st.xf as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(0, sz.y * 0.5, 0)), sz]))
	root.add_child(body)
	_queue.append(_market_look.bind(root, stalls, trades))
	for i in stalls.size():
		_queue.append(_keeper.bind(sq, stalls[i], list[i], sz, str(mk.get("keeper", "red_local_merchant"))))
	for i in int(sq.cfg.get("patrons", 0)):
		# Standing in the open middle, turned to a stall.
		var st: Dictionary = stalls[i % stalls.size()]
		var at: Vector3 = (st.xf as Transform3D) * Vector3(sz.x * 0.5 + 1.3, 0.05, (-0.8 if i % 2 == 0 else 0.9))
		var face: Vector3 = (st.xf as Transform3D).origin
		var spots: Array = ((st.get("shop", {}) as Dictionary).get("plan", {}) as Dictionary).get("patrons", [])
		if not spots.is_empty():
			# In the shop the stall moved into: at its plan's own spot.
			var spot: Dictionary = spots[(i / stalls.size()) % spots.size()]
			at = Plans.spot(st.shop.xf, spot.pos, 0.05)
			face = Plans.spot(st.shop.xf, spot.get("face", spot.pos))
		_queue.append(_person.bind(str(mk.get("patron", "red_local_patron")), at, face, "%s/%s_patron_%d" % [place, sq.id, i + 1]))


func _stall_size() -> Vector3:
	var size: Array = (cfg.get("market", {}) as Dictionary).get("stall_size", [1.0, 1.1, 3.6])
	return Vector3(float(size[0]), float(size[1]), float(size[2]))


## Market square `sq`'s stalls down its two sides, counters to the middle:
## [{ id ("<square>_<n>"), xf, size }].
func market_stalls(sq: Dictionary) -> Array:
	var sz := _stall_size()
	var out := _dir(sq.out)
	var along := _dir(sq.along)
	var o := world(sq.at, 0.0)
	var depth := float(sq.depth)
	var half := float(sq.width) * 0.5
	# The rock's own up: a borough's top is tilted on the ball (only the Crown's
	# is level with the world), so the world's up would shear the stalls.
	var up := _rock().basis.y.normalized()
	var list: Array = sq.cfg.get("stalls", [])
	var stalls: Array = []
	for i in list.size():
		var sgn := -1.0 if i % 2 == 0 else 1.0
		var u := depth * (0.3 if i < 2 else 0.72)
		var cust := along * -sgn                     # the counter's customer side: the square's middle
		var xf := Transform3D(Basis(cust, up, cust.cross(up)).orthonormalized(), o + out * u + along * sgn * (half - 3.2))
		var st := { "id": "%s_%d" % [sq.id, i + 1], "xf": xf, "size": sz }
		var room := shop_of(str(sq.id), i)
		if not room.is_empty():
			st["shop"] = { "id": str(room.plan), "plan": BuildingPlan.read(str(room.plan)), "xf": _rock() * (room.xf as Transform3D) }
		stalls.append(st)
	return stalls


## Issue #1252: the room stall `i` of square `sq_id` moved into ({} for a stall
## that stands in its square): a block beside the square gave it the corner of
## its ground floor (HeightsPlans; the centre's `shops`, in the top's frame).
func shop_of(sq_id: String, i: int) -> Dictionary:
	for s: Dictionary in e.get("shops", []):
		if str(s.square) == sq_id and int(s.stall) == i:
			return s
	return {}


## Issue #1171: the keeper at post `post` ("<centre>_quarter/<square>_<n>"): their
## body once built (null before, or gone).
func keeper_body(post: String) -> NpcBody:
	for g in people:
		if is_instance_valid(g) and not g.dead and g.post_id == post:
			return g
	return null


## Where that keeper stands: their body, else the spot behind their stall they
## will be put on (INF: no such stall here).
func keeper_pos(post: String) -> Vector3:
	var g := keeper_body(post)
	if g != null:
		return g.global_position
	if not post.begins_with(place + "/"):
		return Vector3.INF
	var stall := post.substr(place.length() + 1)
	for sq in plan.get("squares", []):
		if str(sq.kind) != "market" or not stall.begins_with(str(sq.id) + "_"):
			continue
		for st in market_stalls(sq):
			if str(st.id) == stall:
				if st.has("shop"):
					return Plans.spot(st.shop.xf, st.shop.plan.keeper, 0.05)
				return (st.xf as Transform3D) * Vector3(-_stall_size().x * 0.5 - 0.7, 0.05, 0.0)
	return Vector3.INF


func _market_look(root: Node3D, stalls: Array, trades: Dictionary) -> void:
	if not demo.use_look or not is_instance_valid(root):
		return
	var kit := Kit.new(heights._mats(), heights._look())
	var market = Market.new(kit)
	for i in stalls.size():
		var st: Dictionary = stalls[i]
		if not st.has("shop"):
			market.dress_at(root, [st], builds + i, trades)
			continue
		# Issue #1252: a stall that moved into a shop: the block drew the room,
		# here only its wares on the plan's tops, and the room's light.
		var ware := str((trades.get(st.id, {}) as Dictionary).get("wares", ""))
		if ware != "":
			for top: Dictionary in Plans.ware_tops(st.shop.plan, st.shop.xf, str(st.id)):
				market.wares_on(top, ware)
		for l: Dictionary in BuildingPlan.look(str(st.shop.id)).get("lights", []):
			var lamp := OmniLight3D.new()
			lamp.light_color = Color(str(l.get("colour", "#ffb46a")))
			lamp.light_energy = float(l.get("energy", 1.2))
			lamp.omni_range = float(l.get("range", 8.0))
			lamp.shadow_enabled = false
			root.add_child(lamp)
			lamp.global_position = Plans.spot(st.shop.xf, l.at)
	kit.flush_merged(root, Transform3D(Basis.IDENTITY, (stalls[0].xf as Transform3D).origin))
	_watch(root)


func _keeper(sq: Dictionary, st: Dictionary, entry: Dictionary, sz: Vector3, soldier: String) -> void:
	var xf: Transform3D = st.xf
	var post := "%s/%s" % [place, st.id]
	var at := xf * Vector3(-sz.x * 0.5 - 0.7, 0.05, 0.0)
	var face := xf * Vector3(3.0, 0.0, 0.0)
	var till := xf * Vector3(0.0, sz.y, 0.0)
	if st.has("shop"):
		# Issue #1252: the same keeper, post and vendor, behind the shop's counter.
		var sp: Dictionary = st.shop.plan
		at = Plans.spot(st.shop.xf, sp.keeper, 0.05)
		face = Plans.spot(st.shop.xf, sp.get("keeper_face", sp.get("counter_front", sp.keeper)))
		var tops := Plans.ware_tops(sp, st.shop.xf, str(st.id))
		till = Plans.spot(st.shop.xf, sp.get("counter_front", sp.keeper), 1.0)
		if not tops.is_empty():
			till = (tops[0].xf as Transform3D) * Vector3(0.0, (tops[0].size as Vector3).y, 0.0)
	var g := _person(soldier, at, face, post)
	var vid := str(entry.get("vendor", ""))
	if g == null or vid == "":
		return
	var v: Dictionary = demo._content().get_vendor(vid)
	if v.is_empty():
		return
	v = v.duplicate(true)
	v["marker"] = post
	vendors.append({ "cfg": v, "pos": till })


## Someone who stands where they are put, turned to `face`.
func _person(soldier: String, at: Vector3, face: Vector3, post: String) -> NpcBody:
	var d := face - at
	var g: NpcBody = demo.make_soldier(soldier, at, atan2(d.x, d.z), post, "npc:" + post)
	builds += 1
	if g == null:
		return null
	people.append(g)
	_join(g)
	return g


## Issue #1111, a landing field: `pads` round pads along the square (the life
## block's `landing`: pad_radius_m, the rim's width, the lamps), open for
## whoever flies in, and the square's `ship` standing on pad `ship_pad` (a
## ShipKit look, scenery: it is not a berth; a box to bump into and a box in the
## ship's ground, so nobody sets down through it). Where the pads are:
## landing_spots.
func _landing(sq: Dictionary, root: Node3D) -> void:
	var lc: Dictionary = cfg.get("landing", {})
	var spots := landing_spots(sq)
	var r := float(lc.get("pad_radius_m", 7.5))
	_queue.append(_landing_look.bind(root, spots, r, lc))
	var ship_id := str(sq.cfg.get("ship", ""))
	var k := int(sq.cfg.get("ship_pad", 0))
	if ship_id != "" and k >= 0 and k < spots.size():
		_queue.append(_landing_ship.bind(sq, root, ship_id, spots[k], r))


## A landing field's pads' middles in the world, on the square's paving.
func landing_spots(sq: Dictionary) -> Array:
	return Streets.pads(sq).map(func(p): return world(p, 0.0))


## The pads: a rim disc and the pad's own on it (each 2 cm over the last: no
## two faces on one plane), and low lamps round each. One merged mesh.
func _landing_look(root: Node3D, spots: Array, r: float, lc: Dictionary) -> void:
	if not demo.use_look or not is_instance_valid(root) or spots.is_empty():
		return
	var mats: LookMaterials = heights._mats()
	var kit := Kit.new(mats, heights._look())
	var pad := City.floor_mat(mats, "pad")
	var rim := City.floor_mat(mats, "pad_rim")
	var head := mats.glow(Color(str(lc.get("lamp", "#ffd9a0"))))
	var up := _rock().basis.y.normalized()
	var b := _rock().basis.orthonormalized()
	var rw := float(lc.get("rim_m", 0.6))
	var lamps := maxi(int(lc.get("lamps", 6)), 0)
	var lh := float(lc.get("lamp_h_m", 0.7))
	var o: Vector3 = spots[0]
	for sp in spots:
		var c: Vector3 = sp                    # (parts in the world; the mesh's own origin is the first pad)
		kit.part(kit.cyl(r + rw, r + rw, 0.06, 40), rim, c + up * 0.05, b)    # the square's pavers top out at 0.05
		kit.part(kit.cyl(r, r, 0.06, 40), pad, c + up * 0.07, b)
		for i in lamps:
			var a := TAU * (float(i) + 0.5) / float(lamps)
			var at := c + b * Vector3(cos(a) * (r + rw + 0.5), 0.0, sin(a) * (r + rw + 0.5))
			kit.part(kit.box(0.22, lh, 0.22), rim, at + up * (lh * 0.5), b)
			kit.part(kit.box(0.34, 0.12, 0.34), head, at + up * (lh + 0.06), b)
	kit.flush_merged(root, Transform3D(Basis.IDENTITY, o))
	City.flat_shadows_off(root)
	_watch(root)


## The ship on its pad, nose to the street.
func _landing_ship(sq: Dictionary, root: Node3D, ship_id: String, at: Vector3, r: float) -> void:
	if not is_instance_valid(root):
		return
	var b := Basis(-_dir(sq.along), _rock().basis.y.normalized(), -_dir(sq.out)).orthonormalized()
	var half := Vector3(r * 0.7, 1.6, r * 0.7)
	if demo.use_look:
		var look_id := str(demo._content().get_ship(ship_id).get("look", ""))
		if look_id == "":
			return
		var ship: Node3D = ShipKit.new().build(look_id)
		ship.name = "Parked_" + str(sq.id)
		ship.add_to_group(Minimap.SCENERY_SHIPS)   # a ship icon on the minimap
		root.add_child(ship)
		# Measured upright at the origin, then stood on the pad.
		var a := Decor.visual_aabb(ship)
		ship.global_transform = Transform3D(b, at + b * Vector3(-a.get_center().x, 0.1 - a.position.y, -a.get_center().z))
		half = a.size * 0.5
		_watch(ship)
	builds += 1
	var body := Kit._props_body()
	var xf := Transform3D(b, at + b.y * (half.y + 0.1))
	body.add_child(Kit._box_shape([xf, half * 2.0 * Vector3(0.8, 1.0, 0.8)]))
	root.add_child(body)
	if ground != null:
		ground.add_box("%s/%s_ship" % [place, sq.id], "ship", -half, half, "", false, xf)
		ground.invalidate_index()


## Issue #1254: where the garage of speeder square `sq` stands (its plan's
## frame in the world: the origin at the middle of the back wall, +x out of the
## bays toward the street): its back wall just inside the square's back edge or
## its bays 2 m on the street side of where the stall's counter was, whichever
## is nearer the street; a seller's stands clear of its line of speeders.
func garage_frame(sq: Dictionary) -> Transform3D:
	var out := _dir(sq.out)
	var cust := -out
	var up := _rock().basis.y.normalized()
	var side := cust.cross(up)
	var depth := float(sq.depth)
	var plan := BuildingPlan.read(str(sq.cfg.get("garage", "")))
	var back := minf(depth - 0.4, depth * 0.62 + float(plan.plot[0]) - 2.0)
	var across := 0.75 if not (sq.cfg.get("display", []) as Array).is_empty() else 0.0
	return Transform3D(Basis(cust, up, side).orthonormalized(), world(sq.at, 0.0) + out * back + side * across)


## Where the speeders for show of seller's square `sq` stand: [{ at, nose, model, paint }].
func display_spots(sq: Dictionary) -> Array:
	var out := _dir(sq.out)
	var cust := -out
	var side := cust.cross(_rock().basis.y.normalized())
	var mid := world(sq.at, 0.0) + out * float(sq.depth) * 0.62
	var spots := [-9.0, -12.2, 10.6]
	var show: Array = sq.cfg.get("display", [])
	var got: Array = []
	for i in mini(show.size(), spots.size()):
		got.append({ "at": mid + side * float(spots[i]) + cust * 1.5, "nose": cust, "model": str(show[i][0]), "paint": str(show[i][1]) })
	return got


## A speeder mechanic's stall on its square, its counter to the street, the lift
## pad beside it; a seller's lot has its speeders for show either side.
func _stall(sq: Dictionary, root: Node3D) -> void:
	var out := _dir(sq.out)
	var cust := -out
	var up := _rock().basis.y.normalized()           # the rock's up, not the world's (see _market)
	var side := cust.cross(up)                        # the stall's own +z: its pad is that way
	var o := world(sq.at, 0.0)
	var y := o.y
	var depth := float(sq.depth)
	var mid := o + out * depth * 0.62
	var st := SpeederStall.new()
	var garage := str(sq.cfg.get("garage", ""))
	var frame := Transform3D(Basis(cust, up, side).orthonormalized(), mid - side * 3.5)
	if SpeederStall.garages_off:
		garage = ""
	if garage != "":
		frame = garage_frame(sq)
		st.plan_id = garage
	st.setup(demo, ground, frame, str(sq.cfg.get("shop", "")),
		func(p: Vector3) -> Vector3: return Vector3(p.x, y, p.z))
	root.add_child(st)
	var lift: Array = sq.cfg.get("lift", [])
	if garage != "" and lift.size() == 2:
		# A speeder up on the garage's lift, nose to the street.
		_queue.append(_show.bind(root, str(lift[0]), str(lift[1]), frame * WorldGround._v3(BuildingPlan.read(garage).lift), cust, "%s_lift" % sq.id))
	_stalls.append(st)
	if demo.has_method("_register_detail"):
		demo._register_detail()                   # its mechanic and its look, by distance like the race crews'
	var show := display_spots(sq)
	for i in show.size():
		_queue.append(_show.bind(root, str(show[i].model), str(show[i].paint), show[i].at, cust, "%s_%d" % [sq.id, i + 1]))


func _show(root: Node3D, model: String, paint: String, at: Vector3, nose: Vector3, id: String) -> void:
	if is_instance_valid(root):
		_speeder(model, paint, at, nose, "Display_" + id, root)


func _watch(root: Node3D) -> void:
	var dd = demo.get("draw_distance")
	if dd != null and is_instance_valid(dd):
		dd.watch("outdoor", [root])


## The squares' people far off: asleep and not drawn.
func _sleep_step(eye: Vector3) -> void:
	var wake := float(cfg.get("wake_m", 200.0))
	var up: bool = folk != null and is_instance_valid(folk) and folk.alarm != null and folk.alarm.active()
	for g in people:
		if is_instance_valid(g) and not g.dead:
			var d := eye.distance_to(g.global_position)
			var far: bool = d > wake
			g.process_mode = Node.PROCESS_MODE_DISABLED if far else Node.PROCESS_MODE_INHERIT
			g.visible = not far
			g.think_stride = _stride(g, d, up)
	for id in walkers:
		var w = walkers[id]
		if is_instance_valid(w) and not w.dead:
			w.think_stride = _stride(w, eye.distance_to(w.global_position), up)
	people = people.filter(func(g): return is_instance_valid(g))


## How often someone here senses and thinks (NpcBody.think_stride): every tick
## within the rings' near_m (content/core/npcs/wake_rings.json), every
## think_every ticks further out, as the town's own people (NpcRings). Every
## tick while the quarter is up in arms or they are onto you.
static var _rings := {}


func _stride(g: NpcBody, d: float, up: bool) -> int:
	if _rings.is_empty():
		_rings = Rings.config()
	if up or g.hostile or g.perception.noticed or d <= float(_rings.get("near_m", 60.0)):
		return 1
	return maxi(1, int(_rings.get("think_every", 4)))


# ------------------------------------------------------------------ trade

## Issue #1104: the market's keepers will not deal with you for `secs` (you
## kept what a thief took from one of theirs).
func shut(secs: float, line: String) -> void:
	shut_left = maxf(shut_left, secs)
	shut_line = line


## The stalls' vendors to the port's GearController as they are built, and its
## "is this stall open" asked of our own Townsfolk for our posts.
func _give_vendors() -> void:
	var gear = demo.get("gear")
	if gear == null or _vendors_given >= vendors.size():
		return
	for i in range(_vendors_given, vendors.size()):
		gear.vendors.append(vendors[i])
	_vendors_given = vendors.size()
	if _wrapped:
		return
	_wrapped = true
	var mine := place + "/"
	var was_open: Callable = gear.vendor_open
	var was_line: Callable = gear.closed_line
	gear.vendor_open = func(marker: String) -> bool:
		if marker.begins_with(mine):
			if shut_left > 0.0:
				return false
			return folk == null or not is_instance_valid(folk) or bool(folk.vendor_open(marker))
		return not was_open.is_valid() or bool(was_open.call(marker))
	gear.closed_line = func(marker: String) -> String:
		if marker.begins_with(mine):
			if shut_left > 0.0:
				return shut_line
			return str(folk.closed_line(marker)) if folk != null and is_instance_valid(folk) else ""
		return str(was_line.call(marker)) if was_line.is_valid() else ""
