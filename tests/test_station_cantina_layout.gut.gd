extends GutTest
## Issue #1223: a station cantina's "layout" key (content/core/stations/<id>.json
## "cantina"). The ring station's is "long_pour": a stage against the glass, an
## island ring bar with the owner in it, a mezzanine, eight dancers and a band of
## three. Checked as data, with no scene: the hull's spots, the fill's solids
## under them, the bay town's markers, and that a station with no key is dressed
## exactly as it was (the numbers of the room before the key existed).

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

func test_the_ring_station_names_the_long_pour_and_the_dark_station_no_layout() -> void:
	assert_eq(StationHull.for_id(HOME).cantina_layout(), StationHull.LAYOUT_LONG_POUR)
	assert_eq(StationHull.for_id(DARK).cantina_layout(), "", "issue #1227 gives it its own")
	var a: Dictionary = (_json(HOME).cantina as Dictionary).duplicate()
	a.erase("layout")
	assert_eq(JSON.stringify(a), JSON.stringify(_json(DARK).cantina), "the layout is all that differs")


func test_a_station_with_no_layout_key_is_dressed_as_before() -> void:
	var d := _json(HOME)
	(d.cantina as Dictionary).erase("layout")
	for h: StationHull in [_hull(d), StationHull.for_id(DARK)]:
		var made := _top_fill(h)
		assert_eq(_signature(made[1]), BEFORE, "%s: the same parts in the same places" % h.id)
		assert_false((made[0].counts as Dictionary).has(StationHull.LAYOUT_LONG_POUR))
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
	assert_eq(band.map(func(b): return str(b.soldier)), ["club_dj", "club_drummer", "club_bassist"])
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
	var dancers: Array = marks.filter(func(m): return str(m.get("soldier", "")) == "cantina_dancer")
	assert_eq(dancers.size(), 8, "eight dancers")
	var band: Array = marks.filter(func(m): return m.has("prop"))
	assert_eq(band.size(), 3, "a DJ, a drummer and a bassist")
	for m in dancers + band:
		assert_eq(str(m.role), "ambient", "%s: one of the town's ambient people" % m.id)
		assert_true(m.has("face"))
	assert_eq(marks.filter(func(m): return str(m.id) == "cantina_owner").size(), 1, "and Oda")
	assert_eq(TownCheck.errors(HOST, town), [], "the bay town validates")


func test_the_room_has_no_two_finishes_on_one_plane() -> void:
	var kit: TownBuildings = _top_fill(StationHull.for_id(HOME))[1]
	var got := _room(StationHull.for_id(HOME))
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
	assert_gt(boxes.size(), 300, "the room's boxes")
	var shows := SameLevel.seen(SameLevel.find(boxes))
	assert_eq(shows.size(), 0, "render rule 7b: %s" % str(shows.slice(0, 4)))
