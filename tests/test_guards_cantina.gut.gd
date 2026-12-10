extends GutTest
## Issue #1016: AZ-406's dock, the guards' side. The main dome's cantina is dark,
## with a dancer on its stage and two working the room between the tables, off-duty
## guards round the tables, outside the guard bunks and in the barracks dome, and
## squid-cyborg patrons drinking with them.

const TownLayoutScript := preload("res://src/systems/world/town_layout.gd")
const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const CantinaPlanLook := preload("res://src/systems/world/cantina_plan_look.gd")
const Kit := preload("res://src/systems/world/town_buildings.gd")
const SameLevel := preload("res://tests/same_level.gd")
const PID := "scatter_field"

var _field: Dictionary
var _town


func before_all() -> void:
	_field = PlanetGen.build(PID)
	_town = TownLayoutScript.new()
	_town.load_from_dict(_field.town)


func _zone(id: String) -> Dictionary:
	for z in _field.town.zones:
		if str(z.id) == id:
			return z
	return {}


static func _in(z: Dictionary, p: Array, pad := 0.0) -> bool:
	return float(p[0]) >= float(z.min[0]) - pad and float(p[0]) <= float(z.max[0]) + pad \
		and float(p[2]) >= float(z.min[1]) - pad and float(p[2]) <= float(z.max[1]) + pad


func _markers(soldier: String) -> Array:
	return (_field.town.markers as Array).filter(func(m): return str(m.get("soldier", "")) == soldier)


func test_the_town_passes_its_layout_checks() -> void:
	assert_eq(_town.validate(), [], "the dock town builds (TownDemo never builds a town that fails these)")


func test_the_cantina_is_dark_and_its_homes_are_guard_bunks() -> void:
	var dim := float(_field.town.get("cantina", {}).get("dim", 1.0))
	assert_lt(dim, 1.0, "the cantina's house lights are turned down")
	assert_true((_field.town.get("club", {}) as Dictionary).is_empty(), "not a club: the main dome itself is not darkened, nor a band set up")
	assert_lt(CantinaDressing.house_dim(_town), 1.0, "and the cantina's dressing reads it")
	var bunks := (_field.town.boxes as Array).filter(func(b): return str(b.get("zone", "")) == "cantina_homes")
	assert_eq(bunks.size(), 4, "the four homes beside the cantina stay where they are")
	for b in bunks:
		assert_eq(str(b.get("look", "")), "bunkhouse", "%s is a guard bunk" % b.id)
	var numbers := bunks.map(func(b): return str(b.get("number", "")))
	assert_has(numbers, "21", "numbered as guard bunks, apart from the inmates' (the stencil draws digits)")


func test_a_dancer_on_the_stage_and_two_working_the_room() -> void:
	var stage: Dictionary = _town.get_box("cantina_stage")
	var on_stage := _markers("field_dancer_stage")
	assert_eq(on_stage.size(), 1, "one dancer on the stage")
	var p: Array = on_stage[0].pos
	assert_almost_eq(float(p[1]), float(stage.max[1]), 0.01, "standing on top of it")
	assert_true(float(p[0]) > float(stage.min[0]) and float(p[0]) < float(stage.max[0]) and float(p[2]) > float(stage.min[2]) and float(p[2]) < float(stage.max[2]),
		"in the middle of the stage")
	var cantina := _zone("cantina")
	var room := _markers("field_dancer_room")
	assert_eq(room.size(), 2, "two dancers working the room")
	var starts := {}
	for m in room:
		assert_true(m.has("patrol"), "%s walks a route" % m.id)
		var r: Dictionary = _town.get_route(str(m.patrol))
		var pts: Array = r.get("points", [])
		var faces: Array = r.get("faces", [])
		assert_gte(pts.size(), 3, "a loop of stops")
		assert_eq(faces.size(), pts.size(), "a spot to turn to at each stop")
		for i in pts.size():
			assert_true(_in(cantina, [pts[i][0], 0, pts[i][1]]), "stop %d is in the cantina" % i)
			assert_false((faces[i] as Array).is_empty(), "stop %d is beside someone to chat to" % i)
		starts[str(pts[0])] = true
	assert_eq(starts.size(), 2, "the two start at different stops")
	assert_eq(str(room[1].get("profile", {}).get("archetype", "")), "field_dancer_rose", "the second in another variation")


## Issue #1225: the cantina is the Wreck Room (content/core/cantinas/wreck_room.json),
## a freighter hull on the plot the box had, and each of the room dancers' stops is
## a float disc 0.4 m up with a gangplank.
func test_the_cantina_is_the_wreck_room_on_the_same_plot() -> void:
	assert_eq(str(_field.town.get("cantina", {}).get("plan", "")), "wreck_room")
	for id in ["cantina_door", "bar_front", "cantina_owner"]:
		assert_false(_town.get_marker(id).is_empty(), "%s keeps its id" % id)
	assert_eq(str(_town.get_box("bar_counter").get("kind", "")), "counter")
	assert_true(bool(_town.get_box("cantina_stage").get("standable", false)), "the stage")
	assert_eq(_markers("local_patron").filter(func(m): return _in(_zone("cantina"), m.pos)).size(), 2, "the two at the bar")
	assert_true((_field.town.markers as Array).filter(func(m): return m.has("prop")).is_empty(), "no band, by design")
	# The town as it was with the box: nothing outside the cantina has moved.
	var cc = CoreContent.new()
	cc.load_from()
	var cfg: Dictionary = (cc.planets[PID] as Dictionary).duplicate(true)
	cfg.erase("cantina_build")
	var was: Dictionary = PlanetGen.make(cfg, cc).town
	var zone := func(t: Dictionary) -> Dictionary:
		for z in t.zones:
			if str(z.id) == "cantina":
				return z
		return {}
	assert_eq(zone.call(_field.town), zone.call(was), "the same cantina zone")
	var rest := func(t: Dictionary) -> Array:
		return (t.boxes as Array).filter(func(b): return str(b.zone) != "cantina") \
			+ (t.markers as Array).filter(func(m): return not _in(zone.call(t), m.pos, 2.0))
	assert_eq(JSON.stringify(rest.call(_field.town)), JSON.stringify(rest.call(was)), "no other building or marker moved")


func test_each_stop_on_the_dancers_loop_is_a_float_disc() -> void:
	var room := _markers("field_dancer_room")
	var r: Dictionary = _town.get_route(str(room[0].patrol))
	var pts: Array = r.get("points", [])
	var discs := (_field.town.boxes as Array).filter(func(b): return str(b.id).begins_with("cantina_disc") and str(b.kind) == "floor")
	assert_eq(discs.size(), pts.size(), "a disc a stop")
	for i in pts.size():
		var on := discs.filter(func(b): return float(pts[i][0]) > float(b.min[0]) and float(pts[i][0]) < float(b.max[0]) \
			and float(pts[i][1]) > float(b.min[2]) and float(pts[i][1]) < float(b.max[2]))
		assert_eq(on.size(), 1, "stop %d is on a disc" % i)
		if on.is_empty():
			continue
		var d: Dictionary = on[0]
		assert_almost_eq(float(d.max[1]), 0.4, 0.001, "0.4 m up")
		assert_true(bool(d.get("standable", false)), "a top she can stand on")
		var ramp: Dictionary = _town.get_box(str(d.id) + "_ramp")
		assert_eq(str(ramp.get("kind", "")), "ramp", "with a gangplank up to it (nobody steps up 0.4 m)")
		assert_almost_eq(float(ramp.max[1]), float(d.max[1]), 0.001, "that reaches its top")
	for m in room:
		assert_almost_eq(float(m.pos[1]), 0.4, 0.001, "%s starts on her disc" % m.id)


func test_what_the_wreck_room_draws_shares_no_plane() -> void:
	var mats := LookMaterials.new()
	var kit = Kit.new(mats, null)
	var res: Dictionary = CantinaPlanLook.dress(kit, mats, _field.town, mats.plaster(0.0, -1000.0))
	assert_eq((res.lights as Array).size(), 1, "one real light: the rest are glows")
	var root := Node3D.new()
	Kit.audit = []
	kit.flush_merged(root, Transform3D.IDENTITY)
	var audit: Array = Kit.audit
	Kit.audit = null
	root.free()
	var boxes: Array = []
	for e in audit:
		boxes.append_array(e.boxes)
	assert_gt(boxes.size(), 40, "the cargo boxes, the deck, the rails, the stripes")
	var hits: Array = SameLevel.seen(SameLevel.find(boxes))
	assert_eq(hits.size(), 0, str(hits.map(func(h): return "%s on %s at %s" % [h.a, h.b, h.at]).slice(0, 8)))


func test_dancers_are_variations_of_the_rave_dancers() -> void:
	var looks: Dictionary = CoreContent.read_json("res://content/look/characters.json").archetypes
	var seen := {}
	for id in ["field_dancer_violet", "field_dancer_jade", "field_dancer_rose"]:
		var a: Dictionary = looks.get(id, {})
		assert_eq(str(a.get("base", "")), "player_smuggler", "%s is written out on the player like the Rave Dancer" % id)
		assert_eq(a.model.parts.torso, [], "her body worn whole")
		assert_true(a.get("model", {}).has("tint"), "%s in another colour" % id)
		var pair := "%s/%s" % [a.model.parts.head[0], a.model.parts.body[0]]
		assert_false(seen.has(pair), "%s mixes the heads and bodies differently" % id)
		seen[pair] = true
	var cc = CoreContent.shared()
	assert_true(bool(cc.get_soldier("field_dancer_stage").get("ambient", false)), "the stage dancer dances where she stands")
	var walker: Dictionary = cc.get_soldier("field_dancer_room")
	assert_false(bool(walker.get("ambient", true)), "a room dancer is one of the town's locals, so her loop is walked")
	assert_gt(float(walker.walk_speed), 0.0, "and walks")
	assert_eq(str(walker.get("dance_style", "")), "", "rather than dancing on the spot")


func test_a_paused_walker_turns_to_the_one_she_chats_to() -> void:
	var b := GuardBrain.new(CoreContent.shared().get_soldier("field_dancer_room"), 7)
	var a := Vector3(0, 0, 0)
	var stop := Vector3(4, 0, 0)
	var patron := Vector3(4, 0, 2)
	b.patrol_points = [a, stop]
	b.patrol_faces = [Vector3.INF, patron]
	b.pos = stop
	b._patrol_i = 1
	b._patrol(0.016)
	assert_gt(b._pause_left, 0.0, "she stops there")
	b._patrol(0.016)
	var to_face: Vector3 = (b.face - stop).normalized()
	assert_gt(to_face.dot((patron - stop).normalized()), 0.95, "turned to the patron beside the stop")


func test_off_duty_guards_hang_out_between_the_main_dome_and_the_barracks() -> void:
	var guards := _markers("field_off_duty")
	var posts: Array = Territory.barracks_posts("field")
	var cantina := _zone("cantina")
	var barracks := _zone("dome_barracks")
	var main_r := float((_field.town.bounds.max[0] - _field.town.bounds.min[0]) * 0.5)
	var where := { "cantina": 0, "main": 0, "barracks": 0 }
	for m in guards:
		assert_eq(str(m.role), "trooper_post", "%s holds a post" % m.id)
		assert_true(posts.has(str(m.id)), "%s changes hands with the field's barracks" % m.id)
		assert_ne(Territory.barracks_local(str(m.id), "field"), "", "the locals' guards take %s after the takeover" % m.id)
		if _in(cantina, m.pos):
			where.cantina += 1
		elif _in(barracks, m.pos):
			where.barracks += 1
		elif Vector2(float(m.pos[0]), float(m.pos[2])).length() < main_r:
			where.main += 1
	assert_gte(guards.size(), 8, "lots of off-duty guards")
	assert_gte(where.cantina, 4, "round the cantina's tables")
	assert_gte(where.main, 2, "outside in the main dome")
	assert_gte(where.barracks, 2, "in the barracks dome")


## Party-goers fill the Wreck Room's quiet corners (the plan's "party" spots, the
## place's guards_side.party): three to five, each on a floor it can stand on, off
## the stage, off the dancers' discs and away from the tables.
func test_party_goers_fill_the_quiet_corners() -> void:
	var party: Array = (_town.data.markers as Array).filter(func(m): return str(m.id).begins_with("cantina_party_"))
	assert_between(party.size(), 3, 5, "three to five party-goers")
	var cantina := _zone("cantina")
	var cc = CoreContent.shared()
	var stage: Dictionary = _town.get_box("cantina_stage")
	var mid := Vector2(float(stage.min[0]) + float(stage.max[0]), float(stage.min[2]) + float(stage.max[2])) * 0.5
	for m in party:
		var q := Vector2(float(m.pos[0]), float(m.pos[2]))
		assert_true(_in(cantina, m.pos), "%s is in the cantina" % m.id)
		assert_false(cc.get_soldier(str(m.soldier)).is_empty(), "%s is a profile the game has (%s)" % [m.id, m.soldier])
		assert_gt(q.distance_to(mid), (float(stage.max[0]) - float(stage.min[0])) * 0.5 + 0.5, "%s is off the stage" % m.id)
		for b in _town.data.boxes:
			var id := str(b.id)
			if not (id.begins_with("cantina_disc") or id.begins_with("cantina_table_")):
				continue
			var c := Vector2(float(b.min[0]) + float(b.max[0]), float(b.min[2]) + float(b.max[2])) * 0.5
			assert_gt(q.distance_to(c), 2.5, "%s keeps clear of %s" % [m.id, id])
	assert_gte(party.filter(func(m): return float(m.pos[1]) > 0.5).size(), 1, "one of them up on the mess deck")


func test_squid_cyborg_patrons_drink_with_them() -> void:
	var squids := _markers("squid_patron")
	var cantina := _zone("cantina")
	var barracks := _zone("dome_barracks")
	var inside := squids.filter(func(m): return _in(cantina, m.pos))
	assert_gte(inside.size(), 2, "squid-cyborg patrons in the cantina")
	assert_gte(squids.filter(func(m): return _in(barracks, m.pos)).size(), 1, "and in the guards' quarters")
	var kinds := {}
	for m in inside:
		kinds[str(m.get("profile", {}).get("archetype", ""))] = true
	assert_gte(kinds.size(), 2, "in the barge bosses' different casts")
	var cc = CoreContent.shared()
	assert_eq(str(cc.get_soldier("squid_patron").archetype).substr(0, 10), "suite_boss", "the barge duke's model")
	assert_false(bool(cc.get_soldier("squid_patron").get("drinks", true)), "no bottle in those small hands")
	# One as TownDemo makes it: the marker's cast over the profile.
	var soldier: Dictionary = cc.get_soldier("squid_patron").duplicate(true)
	soldier.merge(inside[1].profile, true)
	var n := NpcBody.new()
	n.setup(soldier, Vector3.ZERO, 0.0, LookMaterials.new())
	add_child_autofree(n)
	assert_eq(str(n.profile.archetype), str(inside[1].profile.archetype), "dressed in the marker's cast")


func test_inside_the_dark_cantina_the_ambient_goes_down_too() -> void:
	var env := LookEnvironment.new()
	add_child_autofree(env)
	var lit := env.ambient_now()
	env.set_room_dim(0.3)
	assert_almost_eq(env.ambient_now(), lit * 0.3, 0.0001, "standing in the dark room turns the ambient fill down")
	env.set_room_dim(1.0)
	assert_almost_eq(env.ambient_now(), lit, 0.0001, "and back up outside")
	var room := Rect2(-64.5, -26.0, 56.0, 52.0)
	assert_eq(AsteroidWorld._out_of(room, Vector2(-15.0, 0.0)), Vector2(-8.5, 0.0),
		"the dome's flood lamp over the dark cantina's door moves out to the square, not through its roof")
