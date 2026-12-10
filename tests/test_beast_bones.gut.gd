extends GutTest
## What a butchered animal leaves (BeastBones): a pile of bones drawn in code,
## one mesh and one material, lying where the carcass lay.

const PIG := "res://content/core/fauna/sand_pig.json"

var _cfg: Dictionary
var _size: Vector3


func before_all() -> void:
	_cfg = JSON.parse_string(FileAccess.get_file_as_string(PIG))
	var sz: Array = _cfg.size
	_size = Vector3(float(sz[0]), float(sz[1]), float(sz[2]))


func test_the_pile_is_one_mesh_of_bones_on_the_ground() -> void:
	var arr := BeastBones.arrays(_cfg, _size, 0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	assert_gt(v.size(), 2000, "skull, spine, ribs, legs and hide")
	assert_lt(idx.size() / 3, 20000, "and within a model's triangles")
	assert_eq(idx.size() % 3, 0)
	assert_eq((arr[Mesh.ARRAY_COLOR] as PackedColorArray).size(), v.size(), "a colour a vertex")
	assert_eq((arr[Mesh.ARRAY_NORMAL] as PackedVector3Array).size(), v.size())
	var box := AABB(v[0], Vector3.ZERO)
	for p in v:
		box = box.expand(p)
	assert_gt(box.position.y, -0.05, "nothing under the sand")
	assert_lt(box.end.y, _size.x * 0.6, "it lies down: lower than the animal was wide")
	assert_almost_eq(box.size.z, _size.z, 0.3, "as long as the animal")
	assert_lt(box.end.x, 0.15, "on the side the carcass rolls to")
	assert_gt(box.position.x, -_size.y - 0.15)


func test_every_pile_shares_one_material_and_a_variant_its_mesh() -> void:
	var a := BeastBones.node(_cfg, _size, 0)
	var b := BeastBones.node(_cfg, _size, BeastBones.variants(_cfg))
	var c := BeastBones.node(_cfg, _size, 1)
	assert_eq(a.mesh.get_surface_count(), 1, "one draw")
	assert_same(a.material_override, c.material_override)
	assert_same(a.mesh, b.mesh, "the same variant is the same mesh")
	assert_ne(a.mesh, c.mesh, "another variant is another pile")
	a.free()
	b.free()
	c.free()


func test_a_butchered_pig_leaves_its_bones() -> void:
	var pig := SandPig.new()
	pig.setup(_cfg, null, Vector3.ZERO, 7)
	add_child_autofree(pig)
	assert_eq(pig.butcher(), {}, "alive: nothing to cut")
	pig.apply_damage(999)
	assert_null(pig.get_node_or_null("Bones"), "dead, it is still a carcass")
	assert_false(pig.butcher().is_empty())
	assert_not_null(pig.get_node_or_null("Bones"), "the bones are left")
	assert_false((pig.get_node("Look") as Node3D).visible, "and the body is gone")
	assert_eq(pig.butcher(), {}, "once")
	assert_eq(pig.find_children("Bones", "MeshInstance3D", false, false).size(), 1)
