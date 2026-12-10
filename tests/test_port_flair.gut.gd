extends GutTest
## AZ-406's port dressing (content/look/ports/field_port.json, drawn by
## src/systems/planets/port_flair.gd): every room has its frame and draws, every
## finish a piece ends up in is named in the file, there are easter eggs all
## round the port, it stays inside its budget, and nothing solid stands on a walk
## or on top of anyone.

const PortFlair := preload("res://src/systems/planets/port_flair.gd")
const BlockLetters := preload("res://src/systems/look/block_letters.gd")
const PID := "scatter_field"

var _st: Dictionary
var _town: Dictionary
var _fl: PortFlair


func before_all() -> void:
	var f := PlanetGen.build(PID)
	_town = f.town
	_st = f.town.get("station", {})
	_fl = PortFlair.new(PortFlair.read(str(_st.get("flair", ""))), _st)
	_fl.build()


func test_the_field_port_names_its_dressing_and_its_look() -> void:
	assert_eq(str(_st.get("flair", "")), "field_port", "the station block carries types.json's flair")
	assert_false((_st.get("look", {}) as Dictionary).is_empty(), "and its look (lamp scale, colours) now reaches the station")
	assert_false(_fl.cfg.is_empty(), "content/look/ports/field_port.json reads")


func test_every_room_has_its_frame_and_draws() -> void:
	var rooms: Array = _fl.cfg.get("rooms", [])
	assert_gte(rooms.size(), 10, "the pit, its deck, four halls, the town, three bulbs and the cells")
	for room: Dictionary in rooms:
		assert_true(_fl.frames.has(str(room.frame)), "room %s's frame %s exists" % [room.id, room.frame])
		assert_gt(int(_fl.placed.get(str(room.id), 0)), 0, "room %s stands something" % room.id)


func test_every_finish_drawn_is_named_in_the_file() -> void:
	var fins: Dictionary = _fl.cfg.get("finishes", {})
	for id: String in _fl._rooms:
		for fin: String in _fl._rooms[id]:
			assert_true(fins.has(fin), "room %s draws finish '%s', which the file names" % [id, fin])
	for mv: Dictionary in _fl._movers:
		for fin: String in mv.batches:
			assert_true(fins.has(fin), "a turning piece in %s draws '%s'" % [mv.room, fin])


func test_easter_eggs_are_all_round_the_port() -> void:
	assert_gte(_fl.eggs.size(), 25, "plenty of odd things lying about")
	var rooms := {}
	for e: Dictionary in _fl.eggs:
		rooms[e.room] = true
		assert_ne(str(e.note), "", "every egg says what it is")
	assert_gte(rooms.size(), 7, "in most rooms, not one")


func test_it_stays_inside_its_budget() -> void:
	assert_lte(_fl.mesh_count(), 300, "one mesh a finish a room (render rule 1)")
	assert_lte(_fl.vertex_count(), 900000, "the whole port's dressing, every room together")
	assert_lte(_fl._movers.size(), 12, "only a few things turn, each a tween")
	assert_lte(_fl.solids().size(), 160, "few colliders: only the big props are solid")
	var lights := 0
	for room: Dictionary in _fl.cfg.get("rooms", []):
		lights += (room.get("lights", []) as Array).size()
	assert_lte(lights, 30, "a handful of shadowless lamps")


func test_nothing_solid_stands_on_a_walk_or_on_anyone() -> void:
	for s: Array in _fl.solids():
		var xf: Transform3D = s[0]
		var size: Vector3 = s[1]
		var foot := Vector2(xf.origin.x, xf.origin.z)
		var reach := Vector2(size.x, size.z).length() * 0.5
		var floor_y := xf.origin.y - size.y * 0.5
		for m: Dictionary in _town.get("markers", []):
			if not (str(m.get("role", "")) in ["npc", "ambient", "trooper_post", "spawn", "interact"]):
				continue
			var p: Array = m.pos
			if absf(float(p[1]) - floor_y) > 1.5:
				continue
			assert_gt(foot.distance_to(Vector2(float(p[0]), float(p[2]))), reach * 0.7 + 0.4,
				"a solid at %s keeps off %s" % [xf.origin, m.id])
		for r: Dictionary in _town.get("routes", []):
			var pts: Array = r.get("points", [])
			for i in pts.size() - 1:
				var a := Vector2(float(pts[i][0]), float(pts[i][1]))
				var b := Vector2(float(pts[i + 1][0]), float(pts[i + 1][1]))
				var q := Geometry2D.get_closest_point_to_segment(foot, a, b)
				assert_gt(foot.distance_to(q), reach * 0.7, "a solid at %s keeps off walk %s" % [xf.origin, r.id])


func test_block_letters() -> void:
	assert_almost_eq(BlockLetters.width("A", 0.7), 0.5, 0.001, "one letter is five dots wide")
	assert_almost_eq(BlockLetters.width("AB", 0.7), 1.1, 0.001, "and one dot between letters")
	assert_eq(BlockLetters.boxes("I", 0.7, 0.02).size(), 7, "an I is a box a row")
	assert_eq(BlockLetters.boxes("~", 0.7, 0.02).size(), 0, "a letter it has no glyph for is a space")
	for b: Array in BlockLetters.boxes("406", 1.0, 0.03):
		var at: Vector3 = (b[1] as Transform3D).origin
		assert_true(absf(at.y) <= 0.5 and absf(at.z) < 0.001, "the line is centred on its own frame")
