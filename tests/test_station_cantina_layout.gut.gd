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
		assert_eq((h.cantina_people().dancers as Array).size() + (h.cantina_people().band as Array).size(), 0, "nobody new")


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


func test_the_dark_station_builds_with_the_undertow_in_both_cantinas() -> void:
	var made := _top_fill(StationHull.for_id(DARK))
	var fill = made[0]
	assert_eq(int(fill.counts.get("cantina", 0)), 2, "two cantina rooms on the top floor")
	assert_eq(int(fill.counts.get(StationHull.LAYOUT_UNDERTOW, 0)), 2, "both the Undertow")
	var sig := _signature(made[1])
	assert_lt(int(sig.parts), int(BEFORE.parts), "no more parts than the room it replaces")
	assert_lt(int(sig.solids), int(BEFORE.solids), "nor colliders")
	var turning: Array = (fill._parent as Node3D).get_children().filter(func(n): return str(n.name).begins_with("Fill_turn_"))
	assert_eq(turning.size(), 2, "a turning stage top in each, one mesh of its own")


func test_the_second_undertow_is_the_first_mirrored() -> void:
	var h := StationHull.for_id(DARK)
	var a := _undertow(h, 1.0)
	var b := _undertow(h, -1.0)
	assert_eq(a.pit, b.pit, "the pit on the room's middle line")
	assert_eq(float(a.bar_side), -float(b.bar_side), "the bar on the other wall")
	assert_eq(float(a.loft_side), -float(b.loft_side), "and the loft")
	assert_ne(float(a.bar_side), float(a.loft_side), "never on one wall")
	for key in ["owner", "front"]:
		var p: Vector3 = a[key]
		assert_almost_eq((b[key] as Vector3).distance_to(Vector3(p.x, p.y, -p.z)), 0.0, 0.001, key)
	assert_eq((a.booths as Array).size(), 4, "four booths at the window")
	assert_eq((a.alcoves as Array).size(), 2, "two alcoves between them")
	var bs: Array = a.booths.duplicate()
	bs.sort()
	for q: float in a.alcoves:
		assert_eq(bs.filter(func(x): return x < q).size() % 2, 1, "an alcove between a pair of booths")


func test_oda_stands_behind_the_zig_zag_bar_and_you_talk_across_it() -> void:
	var h := StationHull.for_id(DARK)
	var bar := h.cantina_bar()
	var got := _room(h)
	var room: Dictionary = got[0]
	var inv: Transform3D = (got[1] as Transform3D).affine_inverse()
	var ut := _undertow(h)
	var owner: Vector3 = inv * (bar.owner as Vector3)
	var front: Vector3 = inv * (bar.front as Vector3)
	assert_almost_eq(owner.y, 0.0, 0.001, "on the floor")
	assert_almost_eq(front.y, 0.0, 0.001)
	var w := float(ut.bar_side)
	var off := func(p: Vector3) -> float:           # metres off the bar's wall
		return (StationFill._wall_z(p.x, float(room.half)) - w * p.z) * cos(float(room.half))
	assert_between(off.call(owner), 0.62 + 0.4, float(ut.bar_near) - 0.35 - 0.2, "between the back bar and the counter")
	assert_gt(off.call(front), float(ut.bar_far), "past the counter")
	assert_between(owner.distance_to(front), 1.5, 3.0, "close enough to talk across it")
	var kit: TownBuildings = _top_fill(h)[1]
	for s in kit._solids:                          # nothing solid where either stands
		for at: Vector3 in [bar.owner, bar.front]:
			var l: Vector3 = (s[0] as Transform3D).affine_inverse() * (at + Vector3(0, 0.9, 0))
			var half: Vector3 = (s[1] as Vector3) * 0.5
			assert_false(absf(l.x) < half.x + 0.25 and absf(l.y) < half.y and absf(l.z) < half.z + 0.25, "a body clear of %s" % str(s[1]))


func test_four_dancers_and_a_band_of_two_stand_on_the_floor_or_a_platform() -> void:
	var h := StationHull.for_id(DARK)
	var people := h.cantina_people()
	var dancers: Array = people.dancers
	var band: Array = people.band
	assert_eq(dancers.map(func(d): return str(d.id)), ["dancer_stage_1", "dancer_stage_2", "dancer_alcove_1", "dancer_alcove_2"],
		"two on the stage, one in each alcove")
	assert_true(dancers.all(func(d): return str(d.soldier) == "dancer_dark"))
	assert_eq(band.map(func(b): return str(b.prop)), ["dj_desk", "upright_bass"], "ClubProps' own instruments, no drums")
	assert_eq(band.map(func(b): return str(b.soldier)), ["band_dark_dj", "band_dark_bassist"])
	var cc = CoreContent.shared()
	for p in dancers + band:
		assert_false(cc.get_soldier(str(p.soldier)).is_empty(), "%s: a profile that exists" % p.soldier)
	var got := _room(h)
	var room: Dictionary = got[0]
	var inv: Transform3D = (got[1] as Transform3D).affine_inverse()
	var kit: TownBuildings = _top_fill(h)[1]
	var ut := _undertow(h)
	var seen := {}
	for p in dancers + band:
		var l: Vector3 = inv * (p.at as Vector3)
		assert_between(l.x, float(room.r0) + 1.0, float(room.r1) - 1.0, "%s: between the door and the glass" % p.id)
		assert_lt(absf(l.z), StationFill._wall_z(l.x, float(room.half)) - 1.0, "%s: inside the side walls" % p.id)
		assert_lt(Vector2(l.x, l.z).length(), float(room.r1) - 1.0, "%s: inside the glass's arc" % p.id)
		assert_gt(l.y, 0.05, "%s: up on something" % p.id)
		assert_true(_on_a_solid(kit, p.at), "%s: on a platform's top (%.2f m up)" % [p.id, l.y])
		for q in seen:
			assert_gt((seen[q] as Vector3).distance_to(p.at), 1.2, "%s and %s do not share a spot" % [p.id, q])
		seen[str(p.id)] = p.at
	var pit: Vector3 = ut.pit
	for p in dancers.slice(0, 2):
		var l: Vector3 = inv * (p.at as Vector3)
		assert_almost_eq(l.y, float(ut.stage_h), 0.001, "%s: on the stage" % p.id)
		assert_between(Vector2(l.x - pit.x, l.z - pit.z).length(), 0.5, float(ut.stage_r) - 0.6, "%s: off the pole, on the stage" % p.id)
	for p in band:
		var l: Vector3 = inv * (p.at as Vector3)
		assert_almost_eq(l.y, float(ut.loft_top), 0.001, "%s: on the loft's deck" % p.id)
		var c := StationHull.wall_point(float(ut.loft_x), float(room.half), float(ut.loft_side), (ut.cage as Vector2).x, (ut.cage as Vector2).y)
		assert_lt(Vector2(l.x - c.x, l.z - c.z).length(), float(ut.cage_r) - 0.8, "%s: inside the glass cage" % p.id)


func test_the_undertows_pieces_keep_clear_of_each_other() -> void:
	var h := StationHull.for_id(DARK)
	var room: Dictionary = _room(h)[0]
	var half := float(room.half)
	var ut := _undertow(h)
	var pit: Vector3 = ut.pit
	var rim := float((ut.tiers as Array)[-1][1])
	assert_lt(pit.x + rim, float(ut.booth_r) - 2.2 - 1.5, "a way round between the pit and the booths")
	assert_lt(rim, StationFill._wall_z(pit.x, half) - 6.0, "and past it on both sides")
	for w: float in [float(ut.bar_side), float(ut.loft_side)]:
		var reach := float(ut.bar_far) + 2.0 if w == float(ut.bar_side) else 0.3 + float(ut.loft_deep)
		var x0 := float(ut.bar_x) if w == float(ut.bar_side) else float(ut.loft_x)
		var u := 0.0
		while u < 26.0:
			var q := StationHull.wall_point(x0, half, w, u if w == float(ut.bar_side) else u - 13.0, reach)
			if w == float(ut.bar_side) or u - 13.0 < float(ut.loft_len) * 0.5:
				assert_gt(Vector2(q.x - pit.x, q.z - pit.z).length(), rim + 1.0, "the pit clear of the wall's furniture at %.1f" % u)
			u += 2.0
