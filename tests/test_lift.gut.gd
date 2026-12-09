extends GutTest
## The glass lift (src/systems/world/lift.gd): the car's disc is drawn level
## with the floor you stand on, nothing of the tube is drawn across a doorway
## and its doors swing open at a stop and shut before the car leaves. The Red
## Heights' city has them between its shelves (HeightsCity.lift_spots), each
## with room on both streets and the blocks and rails kept out of its way.

const City := preload("res://src/systems/world/heights_city.gd")
const Kit := preload("res://src/systems/world/town_buildings.gd")
const Landforms := preload("res://src/systems/look/desert_landforms.gd")


func _mats() -> LookMaterials:
	var m := LookMaterials.new()
	m.style = TownStyle.parse("red_rock")
	return m


func _lift(bottom := 0.0, top := 20.0) -> Lift:
	var l := Lift.new()
	l.setup({ "car_radius": 2.2, "speed": 5.0, "wait": 1.0 }, Vector2(3.0, -1.0), bottom, top, Callable())
	add_child_autofree(l)
	l.walls(10, 3.0)
	return l


func test_the_cars_disc_is_level_with_its_floor() -> void:
	var l := _lift()
	var m := StandardMaterial3D.new()
	l.dress(m, m, m, m)
	var disc := l.car_look.get_child(0) as MeshInstance3D
	var top := (l.car_look.position + disc.position).y + (disc.mesh as CylinderMesh).height * 0.5
	assert_almost_eq(top, l.y, 0.001, "the disc's top is the car's floor (the collider's top), not 25 cm over it")
	var rim := l.car_look.get_child(1) as MeshInstance3D
	var proud := rim.position.y + ((rim.mesh as TorusMesh).outer_radius - (rim.mesh as TorusMesh).inner_radius) * 0.5
	assert_lt(proud, 0.05, "the rim stands only a lip over the floor")


func test_no_pane_post_or_ring_is_drawn_across_a_doorway() -> void:
	var l := _lift(0.0, 20.0)
	var mats := _mats()
	var kit = Kit.new(mats, null)
	var glass := StandardMaterial3D.new()
	var frame := StandardMaterial3D.new()
	var glow := StandardMaterial3D.new()
	l.tube_parts(kit, Transform3D.IDENTITY, glass, frame, glow)
	var c := Vector3(l.at.x, 0, l.at.y)
	var checked := 0
	for key in kit._groups:
		var g: Array = kit._groups[key]
		if g[1] == glow:
			continue
		var aabb: AABB = (g[0] as Mesh).get_aabb()
		for xf: Transform3D in g[2]:
			var rel := xf.origin - c
			var flat := Vector3(rel.x, 0, rel.z)
			# A ring or the cap is round the shaft: it is across both doorways at its height.
			var round := flat.length() < 0.5
			var y0 := xf.origin.y + aabb.position.y
			var y1 := xf.origin.y + aabb.end.y
			for d in 2:
				var dir := Vector3(-1.0 if d == 1 else 1.0, 0, 0)
				if not round and flat.normalized().dot(dir) < 0.95:
					continue                # not in this door's middle (a post at its edge is its frame)
				var gy := float(l.stops[d])
				var across := y1 > gy + 0.3 and y0 < gy + Lift.DOOR_H - 0.05
				assert_false(across, "nothing at %s, y %.2f..%.2f, across door %d (%.1f..%.1f)" % [rel, y0, y1, d, gy, gy + Lift.DOOR_H])
				checked += 1
	assert_gt(checked, 4, "the doorways' posts and the rings were checked")


func test_the_doors_open_at_a_stop_and_shut_before_it_leaves() -> void:
	var l := _lift(0.0, 10.0)
	var m := StandardMaterial3D.new()
	l.dress(m, m, m, m)
	assert_true(l.is_open(0), "it starts at the bottom with that door open")
	assert_eq((l.leaves[0] as Array).size(), 2, "two leaves a door")
	# Nobody near: it waits, then shuts its doors, then goes.
	var t := 0.0
	while not l.closing and t < 5.0:
		l.step(1.0 / 60.0, Vector3.INF)
		t += 1.0 / 60.0
	assert_true(l.closing, "the doors shut first")
	assert_false(l.is_open(0))
	assert_false(l.moving, "it has not left yet")
	var s := 0.0
	while not l.moving and s < 5.0:
		l.step(1.0 / 60.0, Vector3.INF)
		s += 1.0 / 60.0
	assert_almost_eq(s, Lift.DOOR_S, 0.05, "and leaves when they are shut")
	while l.moving:
		l.step(1.0 / 60.0, Vector3.INF)
	assert_eq(l.i, 1)
	assert_true(l.is_open(1), "the top door opens when it arrives")
	for k in 60:
		l._process(1.0 / 60.0)
	assert_almost_eq(float(l.door_open[1]), 1.0, 0.001, "its leaves swung open")
	assert_almost_eq(float(l.door_open[0]), 0.0, 0.001, "the bottom's are shut")
	var lf: Array = l.leaves[1][0]
	var turned := absf(angle_difference(float(lf[1]), -(lf[0] as Node3D).transform.basis.get_euler().y))
	assert_almost_eq(turned, TAU / 10.0, 0.01, "a leaf turns a panel's width round the shaft")


func test_the_city_has_lifts_between_its_shelves_with_room_both_ends() -> void:
	var data := Landforms.load_data()
	var plan := {}
	for v in data.mountain_sets.heights.variants:
		if v.id == "terrace_city":
			plan = RockMountain.plan(v, data.mountain)
	var lifts := City.lift_spots(plan, 3, 0.0, [], [], true)
	var tiers: Array = plan.tiers
	assert_gt(lifts.size(), tiers.size() - 1, "more than one a step")
	var lc: Dictionary = City.data().lift
	var rt := float(lc.car_radius) + 0.35
	for l in lifts:
		var k := int(l.k)
		assert_almost_eq(float(l.top) - float(l.bottom), float(tiers[k + 1].top) - float(tiers[k].top), 0.2, "one shelf up")
		var p: Vector2 = l.p
		assert_almost_eq(City.rock_height(plan, p), float(tiers[k].top), 0.01, "the tube stands on the lower shelf")
		var out: Vector2 = p + Vector2.from_angle(float(l.a)) * (rt + float(lc.need_m) - 0.5)
		assert_almost_eq(City.rock_height(plan, out), float(tiers[k].top), 0.01, "street past its bottom door")
		var land: Vector2 = p + Vector2.from_angle(float(l.a)) * float(l.deck[0])
		assert_almost_eq(City.rock_height(plan, land), float(tiers[k + 1].top), 0.01, "its deck reaches the upper street")
	# The blocks keep out of a tube's way and a rail out of its deck's.
	var mats := _mats()
	var with: Dictionary = City.dress_centre([Kit.new(mats, null)], mats, plan, Transform3D.IDENTITY, "noir", 0.0, 3, false, -1, 0.0, [], null, -INF, Callable(), lifts)
	var without: Dictionary = City.dress_centre([Kit.new(mats, null)], mats, plan, Transform3D.IDENTITY, "noir", 0.0, 3)
	assert_lt(int(with.blocks), int(without.blocks), "a block gives way to each tube")
	assert_lt(int(with.rails), int(without.rails), "a rail piece gives way to each deck")
