extends GutTest
## The Red Heights' design pass (src/systems/world/heights_facade.gd, numbers in
## content/look/heights_city.json `facade`): every look's centre dressed, with
## no two finishes on one plane (docs/RENDER_RULES.md 7b), a short palette and
## the same building the same every run.

const City := preload("res://src/systems/world/heights_city.gd")
const Facade := preload("res://src/systems/world/heights_facade.gd")
const Kit := preload("res://src/systems/world/town_buildings.gd")
const Landforms := preload("res://src/systems/look/desert_landforms.gd")


func _mats() -> LookMaterials:
	var m := LookMaterials.new()
	m.style = TownStyle.parse("red_rock")
	return m


func _plan(id: String) -> Dictionary:
	var data := Landforms.load_data()
	for v in data.mountain_sets.heights.variants:
		if v.id == id:
			return RockMountain.plan(v, data.mountain)
	return {}


func test_every_look_dresses_with_no_two_finishes_on_one_plane() -> void:
	var SameLevel = load("res://tests/same_level.gd")
	var mats := _mats()
	var plan := _plan("terrace_city")
	for style in ["stone", "noir", "works", "market"]:
		Kit.audit = []
		var kits: Array = [Kit.new(mats, null)]
		City.dress_centre(kits, mats, plan, Transform3D.IDENTITY, style, 0.0, 5, false, 0)
		var root := Node3D.new()
		add_child_autofree(root)
		kits[0].flush_merged(root, Transform3D.IDENTITY)
		var audit: Array = Kit.audit
		Kit.audit = null
		var shown: Array = []
		for e in audit:
			shown.append_array(SameLevel.seen(SameLevel.find(e.boxes)))
		assert_eq(shown.size(), 0, "%s: no two finishes on one plane show %s" % [style, str(shown.slice(0, 3))])
		assert_lt(root.get_child_count(), 40, "%s: a mesh a material (%d)" % [style, root.get_child_count()])


func test_a_scheme_is_the_same_every_run_and_neighbours_differ() -> void:
	var mats := _mats()
	var kit = Kit.new(mats, null)
	var pal := City.facade_pal(kit, mats, "stone")
	assert_eq(Facade.scheme(pal, 41), Facade.scheme(pal, 41), "the same building, the same design")
	var looks := {}
	for i in 40:
		var s := Facade.scheme(pal, i)
		looks["%s/%s/%s/%s/%s" % [s.trim, s.shutter, s.balcony, s.shop, s.cornice]] = true
	assert_gt(looks.size(), 12, "forty buildings, many designs (%d)" % looks.size())
	for style in ["stone", "noir", "works", "market"]:
		var p := City.facade_pal(kit, mats, style)
		assert_lte((p.cloth as Array).size() + (p.bulbs as Array).size() + (p.shutters as Array).size(), 12,
			"%s: a short palette" % style)
