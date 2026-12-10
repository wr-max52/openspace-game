extends GutTest
## Issue #1224: the tide world's cantina is the Lamp Tower, a cantina plan
## (content/core/cantinas/lamp_tower.json): a lighthouse on the cantina's own
## plot, the bar in its lamp room. Its town validates rule for rule, the markers
## the rest of the game looks for keep their ids, the navmesh reaches the bar
## from the door up the ramp, the five dancers and the duo stand on walkable
## tops, nothing else in the town moved, and what the look draws shares no plane
## (render rule 7b).

const TownLayout := preload("res://src/systems/world/town_layout.gd")
const TownNav := preload("res://src/systems/world/town_nav.gd")
const CantinaPlanLook := preload("res://src/systems/world/cantina_plan_look.gd")
const Kit := preload("res://src/systems/world/town_buildings.gd")
const SameLevel := preload("res://tests/same_level.gd")
const CoreScript := preload("res://src/systems/dataload/core_content.gd")
const KEPT := ["cantina_door", "bar_front", "cantina_owner"]
const ASKS := ["cantina_build", "stage_dancer", "cantina_band"]

var lay: Dictionary
var was: Dictionary             ## the same town with no plan: the box it was
var town: TownLayout


func before_all() -> void:
	var plain = CoreScript.new()
	plain.load_from()
	for k in ASKS:
		(plain.planets.port_tide as Dictionary).erase(k)
	PlanetGen._cache.erase("port_tide")
	was = (PlanetGen.build("port_tide", plain).town as Dictionary).duplicate(true)
	PlanetGen._cache.erase("port_tide")
	var cc = CoreScript.new()
	cc.load_from()
	lay = (PlanetGen.build("port_tide", cc).town as Dictionary).duplicate(true)
	PlanetGen._cache.erase("port_tide")
	town = TownLayout.new()
	town.load_from_dict(lay)


func _marker(id: String) -> Dictionary:
	return town.get_marker(id)


## The box (a floor, a solid or a standable one) whose top the marker stands on.
func _stands_on(m: Dictionary) -> String:
	for b in lay.boxes:
		var ok: bool = str(b.kind) in ["floor", "solid"] or bool(b.get("standable", false))
		if ok and absf(float(b.max[1]) - float(m.pos[1])) < 0.05 \
				and float(m.pos[0]) >= float(b.min[0]) and float(m.pos[0]) <= float(b.max[0]) \
				and float(m.pos[2]) >= float(b.min[2]) and float(m.pos[2]) <= float(b.max[2]):
			return str(b.id)
	return ""


func _zone(l: Dictionary) -> Dictionary:
	for z in l.zones:
		if str(z.id) == "cantina":
			return z
	return {}


func _ours(m: Dictionary) -> bool:
	var id := str(m.id)
	return id in KEPT or id.begins_with("bar_seat_") or id.begins_with("patron_") or id.begins_with("cantina_dancer") or id.begins_with("cantina_party_") or m.has("prop")


func test_the_tide_town_s_cantina_is_the_lamp_tower_and_validates() -> void:
	assert_eq(str(lay.get("cantina", {}).get("plan", "")), "lamp_tower")
	var errs: Array = town.validate()
	assert_eq(errs.size(), 0, str(errs.slice(0, 6)))
	assert_gt(lay.boxes.filter(func(b): return b.has("plan")).size(), 25, "the tower, the ramp, the balcony, the lamp room and the terrace")
	assert_true(was.get("cantina", {}).get("plan", "") == "" and not town.get_box("bar_counter").is_empty())


func test_the_markers_the_game_looks_for_keep_their_ids() -> void:
	for id in KEPT:
		assert_false(_marker(id).is_empty(), id)
	assert_eq(str(town.get_box("bar_counter").get("kind", "")), "counter")
	assert_true(bool(town.get_box("cantina_stage").get("standable", false)), "the stage: a drum plinth")
	# The bar is the lamp room: the owner and the spot before her are up on the balcony's floor.
	var top := float(town.get_box("cantina_balcony").max[1])
	assert_gt(top, 9.5, "about 10 m to the balcony")
	for id in ["cantina_owner", "bar_front"]:
		assert_almost_eq(float(_marker(id).pos[1]), top, 0.01, id)
		assert_eq(_stands_on(_marker(id)), "cantina_balcony", id)
	# Who runs it is who ran it.
	for key in ["npc", "card", "look", "planet"]:
		assert_eq(str(_marker("cantina_owner").get(key, "")), str(TownLayoutOf(was).get_marker("cantina_owner").get(key, "")), key)
	var patrons: Array = lay.markers.filter(func(m): return str(m.id).begins_with("patron_"))
	assert_eq(patrons.size(), 2, "the two patrons, as before")
	for m in patrons:
		assert_eq(str(m.soldier), "tide_local_patron")
		assert_ne(_stands_on(m) if float(m.pos[1]) > 0.1 else "ground", "", str(m.id))


func test_the_bar_s_regulars_stand_in_the_lamp_room() -> void:
	var seats: Array = CommunityNpc.seats(town, "port_tide_town")
	assert_eq(seats.map(func(s): return str(s.id)), ["bar_1", "bar_2", "bar_3"])
	for s in seats:
		assert_almost_eq((s.pos as Vector3).y, float(town.get_box("cantina_balcony").max[1]), 0.01, "%s is up at the bar" % s.id)
		assert_lt(Vector2(s.pos.x, s.pos.z).distance_to(Vector2(town.marker_pos("cantina_owner").x, town.marker_pos("cantina_owner").z)), 3.2, "inside the glass")


func TownLayoutOf(l: Dictionary) -> TownLayout:
	var t := TownLayout.new()
	t.load_from_dict(l)
	return t


func test_five_dancers_and_a_duo_stand_on_walkable_tops() -> void:
	var dancers: Array = lay.markers.filter(func(m): return str(m.id).begins_with("cantina_dancer"))
	assert_eq(dancers.size(), 5)
	var on := {}
	for m in dancers:
		assert_eq(str(m.soldier), "dancer_tide", str(m.id))
		var top := _stands_on(m)
		assert_ne(top, "", str(m.id))
		on[top] = int(on.get(top, 0)) + 1
	assert_eq(_stands_on(_marker("cantina_dancer")), "cantina_stage", "the first on the stage's plinth")
	assert_eq(int(on.get("cantina_balcony", 0)), 3, "three on the balcony")
	assert_eq(int(on.get("cantina_plinth", 0)), 1, "and one on the second plinth")
	var band: Array = lay.markers.filter(func(m): return m.has("prop"))
	assert_eq(band.map(func(m): return [str(m.soldier), str(m.prop)]),
		[["band_tide_drummer", "drum_kit"], ["band_tide_bassist", "upright_bass"]])
	for m in band:
		assert_almost_eq(float(m.pos[1]), 0.0, 0.001, "%s plays on the terrace" % m.id)
		var z := _zone(lay)
		assert_true(float(m.pos[0]) > float(z.min[0]) and float(m.pos[0]) < float(z.max[0])
			and float(m.pos[2]) > float(z.min[1]) and float(m.pos[2]) < float(z.max[1]), "%s on the cantina's plot" % m.id)


## The user's ask on the PR: three to five people dancing in the gaps, in looks the
## tide world already has, away from the dancers, the band and the seated patrons.
func test_party_goers_dance_in_the_empty_corners() -> void:
	var party: Array = lay.markers.filter(func(m): return str(m.id).begins_with("cantina_party_"))
	assert_between(party.size(), 3, 5)
	var cc = CoreScript.new()
	cc.load_from()
	var prof: Dictionary = cc.get_soldier("tide_local_partygoer")
	assert_eq(str(prof.get("archetype", "")), "tide_local", "the tide locals' look, no new one")
	assert_true(FloatDances.is_dance(str(prof.get("dance_style", ""))) or str(prof.get("dance_style", "")) == "any", "a dance we have")
	var others: Array = lay.markers.filter(func(m):
		return str(m.id).begins_with("cantina_dancer") or str(m.id).begins_with("patron_") or m.has("prop"))
	var z := _zone(lay)
	var up := 0
	for m in party:
		assert_eq(str(m.soldier), "tide_local_partygoer", str(m.id))
		assert_eq(str(m.role), "ambient", str(m.id))
		var p := Vector3(float(m.pos[0]), float(m.pos[1]), float(m.pos[2]))
		assert_true(p.x > float(z.min[0]) and p.x < float(z.max[0]) and p.z > float(z.min[1]) and p.z < float(z.max[1]), "%s on the cantina's plot" % m.id)
		if p.y > 1.0:
			up += 1
			assert_eq(_stands_on(m), "cantina_balcony", str(m.id))
		for o in others:
			assert_gt(p.distance_to(Vector3(float(o.pos[0]), float(o.pos[1]), float(o.pos[2]))), 2.5, "%s clear of %s" % [m.id, o.id])
	assert_eq(up, 1, "one up on the balcony, the rest on the terrace")


## The baked polygon nearest `p` (within 0.6 m level and 0.6 m up or down), or -1.
func _poly_at(nm: NavigationMesh, p: Vector3) -> int:
	var best := -1
	var best_d := 0.6
	for i in nm.get_polygon_count():
		var poly := nm.get_polygon(i)
		var pts := PackedVector2Array()
		var y := 0.0
		for k in poly:
			pts.append(Vector2(nm.vertices[k].x, nm.vertices[k].z))
			y += nm.vertices[k].y / poly.size()
		if absf(y - p.y) > 0.6:
			continue
		var q := Vector2(p.x, p.z)
		var d := 0.0
		if not Geometry2D.is_point_in_polygon(q, pts):
			d = INF
			for k in pts.size():
				d = minf(d, q.distance_to(Geometry2D.get_closest_point_to_segment(q, pts[k], pts[(k + 1) % pts.size()])))
		if d < best_d:
			best_d = d
			best = i
	return best


func test_the_nav_reaches_the_bar_from_the_door_up_the_ramp() -> void:
	var tn := TownNav.new()
	var nm := tn.make_navmesh(town)
	tn.free()
	# Only the cantina's plot and its door: the rest of the town is not this test's.
	var z := _zone(lay)
	nm.filter_baking_aabb = AABB(Vector3(float(z.min[0]) - 1.0, -1.0, float(z.min[1]) - 1.0),
		Vector3(float(z.max[0]) - float(z.min[0]) + 6.0, 22.0, float(z.max[1]) - float(z.min[1]) + 2.0))
	NavigationServer3D.bake_from_source_geometry_data(nm, TownNav.source_geometry(town))
	assert_gt(nm.get_polygon_count(), 20, "the plot baked")
	# The mesh itself, polygon to polygon across shared edges (no map to sync: the
	# server's is updated between frames, and this is one call).
	var by_edge := {}
	for i in nm.get_polygon_count():
		var poly := nm.get_polygon(i)
		for k in poly.size():
			var a := poly[k]
			var b := poly[(k + 1) % poly.size()]
			var key := Vector2i(mini(a, b), maxi(a, b))
			if not by_edge.has(key):
				by_edge[key] = []
			by_edge[key].append(i)
	var next := {}
	for key in by_edge:
		for i in by_edge[key]:
			for j in by_edge[key]:
				if i != j:
					if not next.has(i):
						next[i] = []
					next[i].append(j)
	var from := _poly_at(nm, town.marker_pos("cantina_door"))
	var to := _poly_at(nm, town.marker_pos("bar_front"))
	assert_ne(from, -1, "the door is on the mesh")
	assert_ne(to, -1, "the spot at the bar is on the mesh")
	var came := { from: -1 }
	var queue := [from]
	while not queue.is_empty() and not came.has(to):
		var i: int = queue.pop_front()
		for j in next.get(i, []):
			if not came.has(j):
				came[j] = i
				queue.append(j)
	assert_true(came.has(to), "the bar is reached from the door")
	if not came.has(to) or from == -1:
		return
	# The way there climbs the four flights, in order.
	var way: Array = []
	var at := to
	while at != -1:
		var c := Vector3.ZERO
		for k in nm.get_polygon(at):
			c += nm.vertices[k] / nm.get_polygon(at).size()
		way.push_front(c)
		at = came[at]
	var step := 0
	for id in ["cantina_ramp_1", "cantina_ramp_2", "cantina_ramp_3", "cantina_ramp_4"]:
		var b: Dictionary = town.get_box(id)
		var found := false
		while step < way.size() and not found:
			var p: Vector3 = way[step]
			found = p.x >= float(b.min[0]) - 0.3 and p.x <= float(b.max[0]) + 0.3 and p.z >= float(b.min[2]) - 0.3 and p.z <= float(b.max[2]) + 0.3 \
				and p.y >= float(b.min[1]) - 0.4 and p.y <= float(b.max[1]) + 0.4
			step += 1
		assert_true(found, "the way takes %s" % id)


func test_the_building_stays_on_the_plot_the_box_had() -> void:
	assert_eq(_zone(lay), _zone(was), "the same cantina zone")
	var z := _zone(lay)
	for b in lay.boxes:
		if b.has("plan"):
			assert_true(float(b.min[0]) >= float(z.min[0]) and float(b.max[0]) <= float(z.max[0])
				and float(b.min[2]) >= float(z.min[1]) and float(b.max[2]) <= float(z.max[1]), "%s on the plot" % b.id)
	# Nothing else in the town moved: every box, marker and route that is not the cantina's.
	var rest := func(l: Dictionary) -> Array:
		var out: Array = []
		for b in l.boxes:
			if str(b.zone) != "cantina":
				out.append(b)
		for m in l.markers:
			if not _ours(m):
				out.append(m)
		return out + (l.routes as Array)
	assert_eq(JSON.stringify(rest.call(lay)), JSON.stringify(rest.call(was)))
	assert_eq(town.marker_pos("cantina_door"), TownLayoutOf(was).marker_pos("cantina_door"), "the door's waypoint where it was")


func test_what_the_look_draws_shares_no_plane() -> void:
	var mats := LookMaterials.new()
	var kit = Kit.new(mats, null)
	var res: Dictionary = CantinaPlanLook.dress(kit, mats, lay, mats.plaster(0.0, -1000.0))
	assert_eq((res.lights as Array).size(), 1, "one real light: the rest are glows")
	assert_eq((res.beams as Array).size(), 1, "the lamp's beam")
	var root := Node3D.new()
	Kit.audit = []
	kit.flush_merged(root, Transform3D.IDENTITY)
	var audit: Array = Kit.audit
	Kit.audit = null
	root.free()
	var boxes: Array = []
	for e in audit:
		boxes.append_array(e.boxes)
	assert_gt(boxes.size(), 100)
	var hits: Array = SameLevel.seen(SameLevel.find(boxes))
	assert_eq(hits.size(), 0, str(hits.map(func(h): return "%s on %s at %s" % [h.a, h.b, h.at]).slice(0, 8)))
