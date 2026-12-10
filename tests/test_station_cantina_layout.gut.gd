extends GutTest
## Issue #1223: a station cantina's "layout" key (content/core/stations/<id>.json
## "cantina"). The ring station's is "long_pour": a stage against the glass, an
## island ring bar with the owner in it, a mezzanine, eight dancers and a band of
## three. Checked as data, with no scene: the hull's spots, the fill's solids
## under them, the bay town's markers, and that a station with no key is dressed
## exactly as it was (the numbers of the room before the key existed).
## Issue #1227: the dark station's is "undertow": a pit of two seat tiers round a
## stage with a pole, a zig-zag bar with the owner behind it, glass booths and
## two alcoves at the window, a crate loft with a DJ and a bassist in a cage.

const StationFill := preload("res://src/systems/world/station_fill.gd")
const TownBuildings := preload("res://src/systems/world/town_buildings.gd")
const SameLevel := preload("res://tests/same_level.gd")
const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const HOME := "orbital_station"
const DARK := "dark_station"
const HOST := "ringed_giant"
## The top floor's fill before the key (main, 6b9fda4a): parts queued, colliders,
## and the sum of every part's position in centimetres (x + 2y + 3z).
const BEFORE := { "parts": 7840, "solids": 1073, "sum": 85581204 }
const BEFORE_OWNER := Vector3(23.24792, 52.0, 25.29853)
const BEFORE_FRONT := Vector3(21.72764, 52.0, 26.81881)

var _mats := {}


func _json(id: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://content/core/stations/%s.json" % id))


func _hull(d: Dictionary) -> StationHull:
	var h := StationHull.new()
	h.setup(d)
	return h


## A finish by name, one material each (a ShaderMaterial, so StationFill._t makes
## one a tint as it does aboard).
func _mat(finish: String) -> Material:
	if not _mats.has(finish):
		_mats[finish] = ShaderMaterial.new()
	return _mats[finish]


## The top floor's fill of `h`, every part queued and none merged: [fill, kit].
func _top_fill(h: StationHull) -> Array:
	var kit := TownBuildings.new(LookMaterials.new(), null)
	var fill = StationFill.new(kit, h, _mat)
	var t: Dictionary = h.tower("main")
	var parent := Node3D.new()
	add_child_autofree(parent)
	fill.begin(parent, t, (t.floors as Array).size() - 1)
	while fill._q.size() > 1:                    # all but the last job, which merges and clears them
		(fill._q.pop_front() as Callable).call()
	return [fill, kit]


func _signature(kit: TownBuildings) -> Dictionary:
	var n := 0
	var sum := 0
	for key in kit._groups:
		for xf: Transform3D in kit._groups[key][2]:
			n += 1
			sum += roundi(xf.origin.x * 100.0) + 2 * roundi(xf.origin.y * 100.0) + 3 * roundi(xf.origin.z * 100.0)
	return { "parts": n, "solids": kit._solids.size() + kit._cyls.size(), "sum": sum }


## The first cantina room of `h`'s top floor and its frame: [room, Transform3D, floor].
func _room(h: StationHull) -> Array:
	var t: Dictionary = h.tower("main")
	var i := (t.floors as Array).size() - 1
	var f: Dictionary = t.floors[i]
	for room in h.floor_rooms(t, i):
		if bool(room.open) and str(room.use) == "cantina":
			return [room, StationFill.radial(t, float(f.y), float(room.a)), f]
	return []


## Whether `at` (the station's frame) stands on the top of one of the kit's solid
## boxes (a stage, a plinth, a cage's floor).
func _on_a_solid(kit: TownBuildings, at: Vector3) -> bool:
	for s in kit._solids:
		var l: Vector3 = (s[0] as Transform3D).affine_inverse() * at
		var half: Vector3 = (s[1] as Vector3) * 0.5
		if absf(l.x) <= half.x and absf(l.z) <= half.z and absf(l.y - half.y) < 0.03:
			return true
	return false


# ------------------------------------------------------------------ the key

func test_each_station_names_its_own_layout() -> void:
	assert_eq(StationHull.for_id(HOME).cantina_layout(), StationHull.LAYOUT_LONG_POUR)
	assert_eq(StationHull.for_id(DARK).cantina_layout(), StationHull.LAYOUT_UNDERTOW, "issue #1227")
	for id in [HOME, DARK]:
		var cc: Dictionary = _json(id).cantina
		assert_eq(str(cc.floor), "top", "%s: the same floor, the same owner" % id)
		assert_eq(str(cc.look), "cantina_owner_station")


func test_a_station_with_no_layout_key_is_dressed_as_before() -> void:
	for id in [HOME, DARK]:
		var d := _json(id)
		(d.cantina as Dictionary).erase("layout")
		var h := _hull(d)
		var made := _top_fill(h)
		assert_eq(_signature(made[1]), BEFORE, "%s: the same parts in the same places" % id)
		assert_false((made[0].counts as Dictionary).has(StationHull.LAYOUT_LONG_POUR))
		assert_false((made[0].counts as Dictionary).has(StationHull.LAYOUT_UNDERTOW))
		var bar := h.cantina_bar()
		assert_almost_eq((bar.owner as Vector3).distance_to(BEFORE_OWNER), 0.0, 0.001, "the owner behind the long bar")
		assert_almost_eq((bar.front as Vector3).distance_to(BEFORE_FRONT), 0.0, 0.001)
		var cp := h.cantina_people()
		assert_eq((cp.dancers as Array).size() + (cp.band as Array).size() + (cp.crowd as Array).size(), 0, "nobody new")


# ------------------------------------------------------------------ the Long Pour

func test_the_station_builds_with_the_layout_in_both_cantinas() -> void:
	var made := _top_fill(StationHull.for_id(HOME))
	var fill = made[0]
	assert_eq(int(fill.counts.get("cantina", 0)), 2, "two cantina rooms on the top floor")
	assert_eq(int(fill.counts.get(StationHull.LAYOUT_LONG_POUR, 0)), 2, "both the Long Pour")
	var sig := _signature(made[1])
	assert_lt(int(sig.parts), int(BEFORE.parts), "no more parts than the room it replaces")
	assert_lt(int(sig.solids), int(BEFORE.solids), "nor colliders")


func test_the_second_room_is_the_first_mirrored() -> void:
	var a := StationHull.long_pour(19.4, 69.4, 1.0)
	var b := StationHull.long_pour(19.4, 69.4, -1.0)
	assert_eq(a.stage, b.stage, "the stage and the bar on the room's middle line")
	assert_eq(a.bar, b.bar)
	for k in (a.cages as Array).size():
		var p: Vector3 = a.cages[k]
		assert_eq(b.cages[k], Vector3(p.x, p.y, -p.z), "the cages on the other side")


func test_oda_stands_inside_the_island_bar_and_you_talk_from_its_door_side() -> void:
	var h := StationHull.for_id(HOME)
	var bar := h.cantina_bar()
	var got := _room(h)
	var inv: Transform3D = (got[1] as Transform3D).affine_inverse()
	var lp := StationHull.long_pour(float(got[0].r0), float(got[0].r1))
	var owner: Vector3 = inv * (bar.owner as Vector3)
	var front: Vector3 = inv * (bar.front as Vector3)
	assert_almost_eq(owner.y, 0.0, 0.001, "on the floor")
	assert_almost_eq(front.y, 0.0, 0.001)
	var c: Vector3 = lp.bar
	assert_between(owner.distance_to(c), float(lp.bar_core) + 0.6, float(lp.bar_r) - 0.9, "between the back bar and the counter")
	assert_gt(front.distance_to(c), float(lp.bar_r) + 0.9, "outside the counter")
	assert_lt(front.x, owner.x, "on the door's side of her")
	assert_between(owner.distance_to(front), 1.5, 3.0, "close enough to talk across the counter")
	var kit: TownBuildings = _top_fill(h)[1]
	for s in kit._solids:                          # nothing solid where either stands
		for at: Vector3 in [bar.owner, bar.front]:
			var l: Vector3 = (s[0] as Transform3D).affine_inverse() * (at + Vector3(0, 0.9, 0))
			var half: Vector3 = (s[1] as Vector3) * 0.5
			assert_false(absf(l.x) < half.x and absf(l.y) < half.y and absf(l.z) < half.z, "clear of %s" % str(s[1]))


func test_eight_dancers_and_a_band_of_three_stand_on_the_floor_or_a_platform() -> void:
	var h := StationHull.for_id(HOME)
	var people := h.cantina_people()
	var dancers: Array = people.dancers
	var band: Array = people.band
	assert_eq(dancers.size(), 8, "one on the stage front, two on plinths, two in cages, three on the dance floor")
	assert_eq(band.size(), 3)
	assert_eq(band.map(func(b): return str(b.prop)), ["dj_desk", "drum_kit", "upright_bass"], "ClubProps' own instruments")
	assert_eq(band.map(func(b): return str(b.soldier)), ["band_ring_dj", "band_ring_drummer", "band_ring_bassist"], "its own band (issue #1227)")
	assert_true(dancers.all(func(d): return str(d.soldier) == "dancer_ring"), "and its own dancers")
	var cc = CoreContent.shared()
	for p in dancers + band:
		assert_false(cc.get_soldier(str(p.soldier)).is_empty(), "%s: a profile that exists" % p.soldier)
	var got := _room(h)
	var room: Dictionary = got[0]
	var inv: Transform3D = (got[1] as Transform3D).affine_inverse()
	var kit: TownBuildings = _top_fill(h)[1]
	var by_kind := {}
	var seen := {}
	for p in dancers + band:
		var l: Vector3 = inv * (p.at as Vector3)
		assert_between(l.x, float(room.r0) + 1.0, float(room.r1) - 1.0, "%s: between the door and the glass" % p.id)
		assert_lt(absf(l.z), StationFill._wall_z(l.x, float(room.half)) - 1.0, "%s: inside the side walls" % p.id)
		assert_lt(Vector2(l.x, l.z).length(), float(room.r1) - 1.0, "%s: inside the glass's arc" % p.id)
		if l.y < 0.05:
			assert_between(l.y, 0.0, 0.05, "%s: on the floor" % p.id)
		else:
			assert_true(_on_a_solid(kit, p.at), "%s: on a platform's top (%.2f m up)" % [p.id, l.y])
		var kind := str(p.id).rstrip("0123456789").trim_suffix("_")
		by_kind[kind] = int(by_kind.get(kind, 0)) + 1
		for q in seen:
			assert_gt((seen[q] as Vector3).distance_to(p.at), 1.2, "%s and %s do not share a spot" % [p.id, q])
		seen[str(p.id)] = p.at
	assert_eq(int(by_kind.get("dancer_stage", 0)), 1)
	assert_eq(int(by_kind.get("dancer_plinth", 0)), 2)
	assert_eq(int(by_kind.get("dancer_cage", 0)), 2)
	assert_eq(int(by_kind.get("dancer_floor", 0)), 3)
	# The band and the stage dancer are up on the stage, facing the room.
	var lp := StationHull.long_pour(float(room.r0), float(room.r1))
	for p in band:
		var l: Vector3 = inv * (p.at as Vector3)
		assert_almost_eq(l.y, float((lp.stage_size as Vector3).y), 0.001, "%s: on the stage" % p.id)
		assert_lt((inv * (p.face as Vector3)).x, l.x, "%s: facing the door" % p.id)


func test_the_bay_town_has_their_markers_and_still_validates() -> void:
	var town: Dictionary = PlanetGen.build(HOST).town
	var marks: Array = town.markers
	var dancers: Array = marks.filter(func(m): return str(m.get("soldier", "")) == "dancer_ring")
	assert_eq(dancers.size(), 8, "eight dancers")
	var band: Array = marks.filter(func(m): return m.has("prop"))
	assert_eq(band.size(), 3, "a DJ, a drummer and a bassist")
	for m in dancers + band:
		assert_eq(str(m.role), "ambient", "%s: one of the town's ambient people" % m.id)
		assert_true(m.has("face"))
	assert_eq(marks.filter(func(m): return str(m.id) == "cantina_owner").size(), 1, "and Oda")
	assert_eq(TownCheck.errors(HOST, town), [], "the bay town validates")


func test_the_room_has_no_two_finishes_on_one_plane() -> void:
	for id in [HOME, DARK]:
		_no_two_finishes_on_one_plane(StationHull.for_id(id))


func _no_two_finishes_on_one_plane(h: StationHull) -> void:
	var kit: TownBuildings = _top_fill(h)[1]
	var got := _room(h)
	var room: Dictionary = got[0]
	var inv: Transform3D = (got[1] as Transform3D).affine_inverse()
	var boxes: Array = []
	for key in kit._groups:
		var g: Array = kit._groups[key]
		if not (g[0] is BoxMesh):
			continue
		for xf: Transform3D in g[2]:
			var l: Vector3 = inv * xf.origin           # this room's parts only
			if l.x > float(room.r0) - 1.0 and absf(l.z) < StationFill._wall_z(maxf(l.x, 1.0), float(room.half)) + 0.5:
				boxes.append([inv * xf, (g[0] as BoxMesh).size, str((g[0] as BoxMesh).size), (g[1] as Material).get_instance_id()])
	assert_gt(boxes.size(), 300, "%s: the room's boxes" % h.id)
	var shows := SameLevel.seen(SameLevel.find(boxes))
	assert_eq(shows.size(), 0, "%s, render rule 7b: %s" % [h.id, str(shows.slice(0, 4))])


# ------------------------------------------------------------------ the Undertow (issue #1227)

func _undertow(h: StationHull, s := 1.0) -> Dictionary:
	var room: Dictionary = _room(h)[0]
	return StationHull.undertow(float(room.r0), float(room.r1), float(room.half), s)


## Whether a body stood at `at` (the station's frame) is inside one of the kit's solids.
func _in_a_solid(kit: TownBuildings, at: Vector3) -> String:
	for s in kit._solids:
		var l: Vector3 = (s[0] as Transform3D).affine_inverse() * (at + Vector3(0, 0.9, 0))
		var half: Vector3 = (s[1] as Vector3) * 0.5
		if absf(l.x) < half.x + 0.2 and absf(l.y) < half.y and absf(l.z) < half.z + 0.2:
			return str(s[1])
	return ""


func test_the_dark_station_builds_with_the_undertow_in_both_cantinas() -> void:
	var made := _top_fill(StationHull.for_id(DARK))
	var fill = made[0]
	assert_eq(int(fill.counts.get("cantina", 0)), 2, "two cantina rooms on the top floor")
	assert_eq(int(fill.counts.get(StationHull.LAYOUT_UNDERTOW, 0)), 2, "both the Undertow")
	var sig := _signature(made[1])
	assert_lt(int(sig.parts), int(BEFORE.parts), "no more parts than the room it replaces")
	assert_lt(int(sig.solids), int(BEFORE.solids * 1.1), "colliders within a tenth of it (the rooms' walls)")
	gut.p("the Undertow's floor: %d parts, %d colliders (%d and %d before)" % [int(sig.parts), int(sig.solids), int(BEFORE.parts), int(BEFORE.solids)])
	var turning: Array = (fill._parent as Node3D).get_children().filter(func(n): return str(n.name).begins_with("Fill_turn_"))
	assert_eq(turning.size(), 2, "a turning stage top in each, one mesh of its own")


func test_the_second_undertow_is_the_first_mirrored() -> void:
	var h := StationHull.for_id(DARK)
	var a := _undertow(h, 1.0)
	var b := _undertow(h, -1.0)
	assert_eq(a.pit, b.pit, "the pit on the room's middle line")
	assert_eq(float(a.bar_side), -float(b.bar_side), "the bar and the way in on the other side")
	assert_eq(float(a.ramp_side), -float(b.ramp_side), "and the ramp")
	assert_ne(float(a.bar_side), float(a.ramp_side), "the ramp across the room from the way in")
	for key in ["owner", "front"]:
		var p: Vector3 = a[key]
		assert_almost_eq((b[key] as Vector3).distance_to(Vector3(p.x, p.y, -p.z)), 0.0, 0.001, key)
	for list in ["dancers", "band", "crowd"]:
		for k in (a[list] as Array).size():
			var p: Vector3 = a[list][k].at
			if str(a[list][k].id).begins_with("dancer_stage"):
				continue                                  # the stage is on the middle line: its two keep their spots
			assert_almost_eq((b[list][k].at as Vector3).distance_to(Vector3(p.x, p.y, -p.z)), 0.0, 0.001, str(a[list][k].id))
	for k in (a.rows as Array).size():
		assert_eq(float(a.rows[k].side), -float(b.rows[k].side), "the rows of rooms change walls")


func test_you_can_not_see_the_stage_from_the_waiting_room() -> void:
	var h := StationHull.for_id(DARK)
	var room: Dictionary = _room(h)[0]
	var half := float(room.half)
	for s: float in [1.0, -1.0]:
		var ut := _undertow(h, s)
		var wx := float(ut.wait_x)
		var bx := float(ut.baffle_x)
		var g: Vector2 = ut.gap
		assert_gt(float(ut.wall_t), 0.2, "a wall, not a screen")
		assert_between(g.y - g.x, 1.6, 3.0, "one doorway")
		assert_lt(g.y, StationFill._wall_z(wx, half) - 0.5, "in the wall, not past it")
		assert_between(bx - wx, 2.4, 4.5, "a passage between the two walls")
		assert_gt(float(ut.baffle_to) + g.x, 4.0, "the second wall runs well past the opening")
		# Every line from where you can stand in the waiting room to the pit (the
		# stage, the tiers, the rings of light over them) meets one of the two walls.
		var pit: Vector3 = ut.pit
		var rim := float((ut.tiers as Array)[-1][1])
		var open := 0
		var lines := 0
		var x := float(room.r0) + 0.4
		while x < wx - 0.3:
			var z := -StationFill._wall_z(x, half) + 0.3
			while z < StationFill._wall_z(x, half) - 0.3:
				for k in 24:
					var a := TAU * k / 24.0
					for r: float in [0.0, float(ut.stage_r), rim]:
						var to := Vector2(pit.x + cos(a) * r, pit.z + sin(a) * r)
						lines += 1
						var z1 := z + (to.y - z) * (wx - x) / (to.x - x)          # where it crosses the first wall
						var z2 := z + (to.y - z) * (bx - x) / (to.x - x)          # and the second
						var through := -s * z1 > g.x and -s * z1 < g.y
						var past := s * z2 > float(ut.baffle_to)
						if through and past:
							open += 1
				z += 0.5
			x += 0.5
		assert_gt(lines, 5000)
		assert_eq(open, 0, "side %d: no line of sight from the waiting room to the pit" % int(s))


func test_oda_stands_behind_the_zig_zag_bar_and_you_talk_across_it() -> void:
	var h := StationHull.for_id(DARK)
	var bar := h.cantina_bar()
	var got := _room(h)
	var inv: Transform3D = (got[1] as Transform3D).affine_inverse()
	var ut := _undertow(h)
	var owner: Vector3 = inv * (bar.owner as Vector3)
	var front: Vector3 = inv * (bar.front as Vector3)
	assert_almost_eq(owner.y, 0.0, 0.001, "on the floor")
	assert_almost_eq(front.y, 0.0, 0.001)
	var frame: Transform3D = (ut.bar_xf as Transform3D).affine_inverse()
	var off := func(p: Vector3) -> float:           # metres off the bar's wall
		return -float(ut.bar_side) * (frame * p).z
	assert_between(off.call(owner), 0.62 + 0.4, float(ut.bar_near) - 0.35 - 0.2, "between the back bar and the counter")
	assert_gt(off.call(front), float(ut.bar_far), "past the counter")
	assert_between((frame * owner).x, 0.5, int(ut.bar_n) * float(ut.bar_step) - 0.5, "along the bar")
	assert_gt(owner.x, float(ut.baffle_x), "in the room, past the way in")
	assert_lt(front.x + 1.0, (ut.pit as Vector3).x - float((ut.tiers as Array)[-1][1]), "and short of the pit")
	assert_between(owner.distance_to(front), 1.5, 3.0, "close enough to talk across it")
	var kit: TownBuildings = _top_fill(h)[1]
	for at: Vector3 in [bar.owner, bar.front]:
		assert_eq(_in_a_solid(kit, at), "", "a body clear of everything solid")


func test_the_undertows_people_stand_on_the_floor_or_a_platform() -> void:
	var h := StationHull.for_id(DARK)
	var people := h.cantina_people()
	var dancers: Array = people.dancers
	var band: Array = people.band
	var crowd: Array = people.crowd
	assert_eq(dancers.map(func(d): return str(d.id)),
		["dancer_stage_1", "dancer_stage_2", "dancer_room_1", "dancer_room_2", "dancer_room_3", "dancer_room_4"], "two on the stage, one in each taken room")
	assert_true(dancers.all(func(d): return str(d.soldier) == "dancer_dark"))
	assert_eq(band.map(func(b): return str(b.prop)), ["dj_desk", "upright_bass"], "ClubProps' own instruments, no drums")
	assert_eq(band.map(func(b): return str(b.soldier)), ["band_dark_dj", "band_dark_bassist"])
	var by_role := {}
	for c in crowd:
		by_role[str(c.role)] = (by_role.get(str(c.role), []) as Array) + [c]
	assert_eq((by_role.bouncer as Array).size(), 1, "one bouncer")
	assert_eq((by_role.patron as Array).size(), 4, "someone sat in each taken room")
	assert_between((by_role.party as Array).size(), 3, 5, "three to five dancing in the gaps")
	assert_eq(str(by_role.bouncer[0].soldier), "bouncer_dark")
	assert_true((by_role.patron as Array).all(func(c): return str(c.soldier) == "patron_dark_seated"))
	assert_true((by_role.party as Array).all(func(c): return str(c.soldier) == "partygoer_dark"))
	var cc = CoreContent.shared()
	for p in dancers + band + crowd:
		var prof: Dictionary = cc.get_soldier(str(p.soldier))
		assert_false(prof.is_empty(), "%s: a profile that exists" % p.soldier)
		assert_true(bool(prof.get("ambient", false)), "%s: stands where put, no town brain needed" % p.soldier)
		assert_eq(float(prof.get("walk_speed", 1.0)), 0.0, "%s: never walks off its spot" % p.soldier)
	assert_eq(str(cc.get_soldier("patron_dark_seated").perform), "sit")
	assert_eq(str(cc.get_soldier("bouncer_dark").dance_style), "", "the bouncer does not dance")
	assert_ne(str(cc.get_soldier("partygoer_dark").dance_style), "")
	var got := _room(h)
	var room: Dictionary = got[0]
	var half := float(room.half)
	var inv: Transform3D = (got[1] as Transform3D).affine_inverse()
	var kit: TownBuildings = _top_fill(h)[1]
	var ut := _undertow(h)
	var seen := {}
	for p in dancers + band + crowd:
		var l: Vector3 = inv * (p.at as Vector3)
		assert_between(l.x, float(room.r0) + 1.0, float(room.r1) - 1.0, "%s: between the door and the glass" % p.id)
		assert_lt(absf(l.z), StationFill._wall_z(l.x, half) - 1.0, "%s: inside the side walls" % p.id)
		assert_lt(Vector2(l.x, l.z).length(), float(room.r1) - 1.0, "%s: inside the glass's arc" % p.id)
		if l.y < 0.05:
			assert_between(l.y, 0.0, 0.05, "%s: on the floor" % p.id)
		else:
			assert_true(_on_a_solid(kit, p.at), "%s: on a platform's top (%.2f m up)" % [p.id, l.y])
		if str(p.get("role", "")) != "patron":
			assert_eq(_in_a_solid(kit, p.at), "", "%s: a body clear of everything solid" % p.id)
		for q in seen:
			assert_gt((seen[q] as Vector3).distance_to(p.at), 1.2, "%s and %s do not share a spot" % [p.id, q])
		seen[str(p.id)] = p.at
	var pit: Vector3 = ut.pit
	for p in dancers.slice(0, 2):
		var l: Vector3 = inv * (p.at as Vector3)
		assert_almost_eq(l.y, float(ut.stage_h), 0.001, "%s: on the stage" % p.id)
		assert_between(Vector2(l.x - pit.x, l.z - pit.z).length(), 0.5, float(ut.stage_r) - 0.6, "%s: off the pole, on the stage" % p.id)
	# The bouncer in the waiting room, by the opening.
	var bl: Vector3 = inv * (by_role.bouncer[0].at as Vector3)
	assert_between(bl.x, float(room.r0) + 1.0, float(ut.wait_x) - 0.8, "the bouncer in the waiting room")
	assert_between(-float(ut.bar_side) * -bl.z, (ut.gap as Vector2).x - 2.5, (ut.gap as Vector2).x - 0.4, "beside the opening, not in it")
	# Each taken room: its dancer on the floor inside it, its patron at the bed's edge.
	var taken: Array = ut.taken
	var rw := float(ut.room_w)
	var bed: Vector3 = ut.bed
	var a0 := StationHull.wall_along(float(ut.row_x), half)
	for k in taken.size():
		var row: Dictionary = (ut.rows as Array)[int(taken[k][0])]
		var w := float(row.side)
		var u_from := a0 + float(row.u0) + int(taken[k][1]) * rw
		for p in [dancers[2 + k], by_role.patron[k]]:
			var l: Vector3 = inv * (p.at as Vector3)
			var along := l.x * cos(half) + w * l.z * sin(half)
			var off := (StationFill._wall_z(l.x, half) - w * l.z) * cos(half)
			assert_between(along, u_from + 0.4, u_from + rw - 0.4, "%s: between its room's partitions" % p.id)
			assert_lt(off, float(ut.room_deep) - 0.4, "%s: behind its front wall" % p.id)
			if str(p.get("role", "")) == "patron":
				assert_between(off, 0.15 + bed.y + 0.05, 0.15 + bed.y + 0.4, "%s: feet just off the bed, hips over it" % p.id)
			else:
				assert_gt(off, 0.15 + bed.y + 0.9, "%s: clear of the bed" % p.id)
	# The band and two of the party up on the balcony.
	for p in band:
		assert_almost_eq((inv * (p.at as Vector3)).y, float(ut.deck_top), 0.001, "%s: on the balcony" % p.id)
	var up: Array = (by_role.party as Array).filter(func(c): return (inv * (c.at as Vector3)).y > 1.0)
	assert_gt(up.size(), 0, "some of the party on the balcony")
	assert_lt(up.size(), (by_role.party as Array).size(), "and some on the floor")
	for c in up:
		assert_almost_eq((inv * (c.at as Vector3)).y, float(ut.deck_top), 0.001)


func test_the_undertow_has_rows_of_rooms_under_a_balcony_you_can_walk() -> void:
	var h := StationHull.for_id(DARK)
	var got := _room(h)
	var room: Dictionary = got[0]
	var half := float(room.half)
	var at: Transform3D = got[1]
	var ut := _undertow(h)
	var kit: TownBuildings = _top_fill(h)[1]
	var rows: Array = ut.rows
	var total := 0
	var pit: Vector3 = ut.pit
	var rim := float((ut.tiers as Array)[-1][1])
	var top := float(ut.deck_top)
	assert_gt(top, float(ut.room_h), "the deck over the rooms")
	for row: Dictionary in rows:
		total += int(row.n)
		var w := float(row.side)
		for k in int(row.n):
			var uc := float(row.u0) + (k + 0.5) * float(ut.room_w)
			var bed := StationHull.wall_point(float(ut.row_x), half, w, uc, 0.15 + (ut.bed as Vector3).y * 0.5)
			assert_true(_on_a_solid(kit, at * (bed + Vector3(0, 0.3, 0))), "a bed in room %d" % k)
			var door := StationHull.wall_point(float(ut.row_x), half, w, uc, float(ut.room_deep))
			assert_eq(_in_a_solid(kit, at * door), "", "room %d: its doorway open" % k)
			assert_gt(Vector2(door.x - pit.x, door.z - pit.z).length(), rim + 2.5, "room %d: a way past between it and the pit" % k)
			assert_lt(Vector2(door.x, door.z).length(), float(room.r1) - 0.5, "room %d: inside the glass" % k)
			# The deck over it, out past the front wall.
			for v: float in [1.0, float(ut.room_deep) + 0.5]:
				var deck := StationHull.wall_point(float(ut.row_x), half, w, uc, v) + Vector3(0, top, 0)
				assert_true(_on_a_solid(kit, at * deck), "room %d: the balcony over it %.1f m off the wall" % [k, v])
	assert_gt(total, 11, "many rooms")
	assert_eq((ut.taken as Array).size(), 4, "four of them taken")
	# The ramp: every step of it from the floor to its deck's door end is on a solid.
	var ramp_row: Dictionary = rows.filter(func(r): return float(r.side) == float(ut.ramp_side))[0]
	var run := float(ut.ramp_run)
	var ramp_top := false
	for i in 9:
		var f := (i + 0.5) / 9.0
		var p := StationHull.wall_point(float(ut.row_x), half, float(ut.ramp_side), float(ramp_row.u0) - run * (1.0 - f), 0.3 + float(ut.ramp_w) * 0.5)
		var l: Vector3 = at * (p + Vector3(0, top * f, 0))
		var on := false
		for s in kit._solids:
			var q: Vector3 = (s[0] as Transform3D).affine_inverse() * l
			var hs: Vector3 = (s[1] as Vector3) * 0.5
			if absf(q.x) <= hs.x and absf(q.z) <= hs.z and absf(q.y - hs.y) < 0.05:
				on = true
		assert_true(on, "the ramp under you %.0f%% of the way up" % (f * 100.0))
		ramp_top = on
	assert_true(ramp_top)
	# The walk along the glass joins the two decks, the band's stand in its middle.
	var rc := float(room.r1) - 0.25 - float(ut.walk_w) * 0.5
	var a := -(half - 0.1)
	while a < half - 0.1:
		assert_true(_on_a_solid(kit, at * Vector3(cos(a) * rc, top, sin(a) * rc)), "the walk under you at %.2f rad" % a)
		a += 0.04
	assert_lt(pit.x + rim + 3.0, float(room.r1) - 0.4 - (ut.stand as Vector2).x, "the floor clear between the pit and the stand")


# ------------------------------------------------------------------ the party (both rooms)

func test_a_few_party_goers_dance_in_the_long_pours_gaps() -> void:
	var h := StationHull.for_id(HOME)
	var people := h.cantina_people()
	var crowd: Array = people.crowd
	assert_between(crowd.size(), 3, 5, "three to five")
	assert_true(crowd.all(func(c): return str(c.soldier) == "partygoer_ring" and str(c.role) == "party"))
	var prof: Dictionary = CoreContent.shared().get_soldier("partygoer_ring")
	assert_true(bool(prof.get("ambient", false)))
	assert_ne(str(prof.get("dance_style", "")), "", "they dance")
	var got := _room(h)
	var room: Dictionary = got[0]
	var inv: Transform3D = (got[1] as Transform3D).affine_inverse()
	var kit: TownBuildings = _top_fill(h)[1]
	var others: Array = (people.dancers as Array) + (people.band as Array)
	var up := 0
	for k in crowd.size():
		var p: Dictionary = crowd[k]
		var l: Vector3 = inv * (p.at as Vector3)
		assert_lt(absf(l.z), StationFill._wall_z(l.x, float(room.half)) - 1.0, "%s: inside the side walls" % p.id)
		assert_between(l.x, float(room.r0) + 1.0, float(room.r1) - 1.0)
		if l.y < 0.05:
			assert_between(l.y, 0.0, 0.05, "%s: on the floor" % p.id)
		else:
			up += 1
			assert_true(_on_a_solid(kit, p.at), "%s: on the mezzanine (%.2f m up)" % [p.id, l.y])
		assert_eq(_in_a_solid(kit, p.at), "", "%s: a body clear of everything solid" % p.id)
		for q in others + crowd.slice(0, k):
			assert_gt((q.at as Vector3).distance_to(p.at), 1.5, "%s: in a gap, not on %s" % [p.id, q.id])
	assert_between(up, 1, crowd.size() - 1, "some by the bar, some on the mezzanine")
	var marks: Array = PlanetGen.build(HOST).town.markers
	var party: Array = marks.filter(func(m): return str(m.get("soldier", "")) == "partygoer_ring")
	assert_eq(party.size(), crowd.size(), "the bay town stands them")
	assert_true(party.all(func(m): return str(m.role) == "ambient"))
