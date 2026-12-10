extends SceneTree
## Gives a Hyper3D animal (one rigid mesh) a skeleton and skin weights, so the
## game can walk it and drop it as a ragdoll (BeastRig). Offline: it reads the
## mesh back, which the game itself must never do (docs/RENDER_RULES.md 5).
##
##   godot --headless --path . -s res://tools/look/rig_beast.gd -- id=sand_pig [paint=1]
##
## Everything comes from content/look/beast_rigs.json <id>:
## - bones: a pivot (`at`) and a segment end (`to`) each, in the model's space. A
##   bone without children gets an end bone "<name>_tip" at `to`. Every rest is
##   unrotated (identity basis), so a pose is a plain rotation in model axes.
## - weights: 1 / d^power from each bone's segment, for the bones whose `region`
##   holds the vertex, smoothed `smooth` times over the mesh welded by position
##   (so the two copies of a vertex on a UV seam stay together), the 4 strongest
##   kept and normalised.
## - writes `out`: a PackedScene Model > Skeleton > Body (the skinned mesh), with
##   the source's material (its textures stay the imported files beside it).
## paint=1 also writes <out>_paint.scn, each vertex coloured by its strongest bone.

const CFG_PATH := "res://content/look/beast_rigs.json"
const PALETTE := [Color.RED, Color.GREEN, Color.BLUE, Color.YELLOW, Color.MAGENTA, Color.CYAN,
	Color.ORANGE, Color.PURPLE, Color.WHITE, Color.BROWN, Color.PINK, Color.LIME, Color.NAVY_BLUE, Color.GOLD]


func _init() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	var id := str(args.get("id", "sand_pig"))
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CFG_PATH))
	var cfg: Dictionary = all.get(id, {})
	if cfg.is_empty():
		push_error("rig_beast: no '%s' in %s" % [id, CFG_PATH])
		quit(1)
		return
	var err := rig(cfg, str(args.get("paint", "0")) == "1")
	quit(err)


static func _v(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


static func rig(cfg: Dictionary, paint: bool) -> int:
	var src = load(str(cfg.source))
	if not (src is PackedScene):
		push_error("rig_beast: cannot load " + str(cfg.source))
		return 1
	var inst: Node3D = (src as PackedScene).instantiate()
	var mis := inst.find_children("*", "MeshInstance3D", true, false)
	if mis.size() != 1:
		push_error("rig_beast: want one mesh, found %d" % mis.size())
		return 1
	var smi := mis[0] as MeshInstance3D
	var xf := smi.global_transform if smi.is_inside_tree() else _chain(smi)
	var arrays := smi.mesh.surface_get_arrays(0)
	var material := smi.mesh.surface_get_material(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if xf != Transform3D.IDENTITY:
		for i in verts.size():
			verts[i] = xf * verts[i]
		arrays[Mesh.ARRAY_VERTEX] = verts
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]

	# Bones, then the end bones of the leaves.
	var bones: Array = cfg.bones
	var names: Array[String] = []
	var parents: Array[int] = []
	var at: Array[Vector3] = []
	var seg_a: Array[Vector3] = []
	var seg_b: Array[Vector3] = []
	var regions: Array = []
	for b: Dictionary in bones:
		names.append(str(b.name))
		parents.append(names.find(str(b.parent)) if str(b.parent) != "" else -1)
		at.append(_v(b.at))
		seg_a.append(_v(b.at))
		seg_b.append(_v(b.to))
		regions.append(b.get("region", {}))
	var weighted := names.size()
	for i in weighted:
		if not parents.has(i):
			names.append(names[i] + "_tip")
			parents.append(i)
			at.append(seg_b[i])

	# Raw weights.
	var mid_x := float(cfg.get("mid_x", 0.0))
	var power := float(cfg.get("power", 6.0))
	var n := verts.size()
	var w := PackedFloat32Array()
	w.resize(n * weighted)
	for v in n:
		var p := verts[v]
		var tot := 0.0
		for b in weighted:
			if not _in_region(p, regions[b], mid_x):
				continue
			var d := maxf(0.01, _seg_dist(p, seg_a[b], seg_b[b]))
			var x := 1.0 / pow(d, power)
			w[v * weighted + b] = x
			tot += x
		if tot <= 0.0:
			w[v * weighted + 0] = 1.0
			tot = 1.0
		for b in weighted:
			w[v * weighted + b] /= tot

	# Weld by position, then smooth over the welded edges.
	var key_of := {}
	var weld := PackedInt32Array()
	weld.resize(n)
	var reps := 0
	for v in n:
		var k := Vector3i((verts[v] * 2000.0).round())
		if not key_of.has(k):
			key_of[k] = reps
			reps += 1
		weld[v] = key_of[k]
	var nbr: Array = []
	nbr.resize(reps)
	for r in reps:
		nbr[r] = {}
	for t in range(0, idx.size(), 3):
		for e in 3:
			var a := weld[idx[t + e]]
			var c := weld[idx[t + (e + 1) % 3]]
			if a != c:
				(nbr[a] as Dictionary)[c] = true
				(nbr[c] as Dictionary)[a] = true
	var rw := PackedFloat32Array()
	rw.resize(reps * weighted)
	var cnt := PackedInt32Array()
	cnt.resize(reps)
	for v in n:
		var r := weld[v]
		cnt[r] += 1
		for b in weighted:
			rw[r * weighted + b] += w[v * weighted + b]
	for r in reps:
		for b in weighted:
			rw[r * weighted + b] /= float(cnt[r])
	for pass_i in int(cfg.get("smooth", 4)):
		var nx := rw.duplicate()
		for r in reps:
			var nb: Dictionary = nbr[r]
			if nb.is_empty():
				continue
			for b in weighted:
				var s := 0.0
				for o: int in nb:
					s += rw[o * weighted + b]
				nx[r * weighted + b] = rw[r * weighted + b] * 0.5 + 0.5 * s / float(nb.size())
		rw = nx

	# The 4 strongest per vertex.
	var bone_arr := PackedInt32Array()
	var weight_arr := PackedFloat32Array()
	bone_arr.resize(n * 4)
	weight_arr.resize(n * 4)
	var colors := PackedColorArray()
	colors.resize(n)
	for v in n:
		var r := weld[v]
		var order: Array = []
		for b in weighted:
			order.append([rw[r * weighted + b], b])
		order.sort_custom(func(x, y): return x[0] > y[0])
		var tot := 0.0
		for k in 4:
			tot += float(order[k][0])
		for k in 4:
			bone_arr[v * 4 + k] = int(order[k][1])
			weight_arr[v * 4 + k] = float(order[k][0]) / maxf(tot, 1e-6)
		colors[v] = PALETTE[int(order[0][1]) % PALETTE.size()]
	arrays[Mesh.ARRAY_BONES] = bone_arr
	arrays[Mesh.ARRAY_WEIGHTS] = weight_arr

	var err := _save(cfg, str(cfg.out), arrays, material, names, parents, at)
	if err == OK and paint:
		var pa := arrays.duplicate()
		pa[Mesh.ARRAY_COLOR] = colors
		var pm := StandardMaterial3D.new()
		pm.vertex_color_use_as_albedo = true
		err = _save(cfg, str(cfg.out).replace(".scn", "_paint.scn"), pa, pm, names, parents, at)
	inst.free()
	print("rig_beast: %s  %d verts  %d bones -> %s" % [str(cfg.source), n, names.size(), str(cfg.out)])
	return err


static func _save(cfg: Dictionary, path: String, arrays: Array, material: Material, names: Array[String],
		parents: Array[int], at: Array[Vector3]) -> int:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	var root := Node3D.new()
	root.name = "Model"
	var sk := Skeleton3D.new()
	sk.name = "Skeleton"
	root.add_child(sk)
	sk.owner = root
	var skin := Skin.new()
	for i in names.size():
		sk.add_bone(names[i])
		var local := at[i] - (at[parents[i]] if parents[i] >= 0 else Vector3.ZERO)
		if parents[i] >= 0:
			sk.set_bone_parent(i, parents[i])
		sk.set_bone_rest(i, Transform3D(Basis.IDENTITY, local))
		sk.set_bone_pose(i, Transform3D(Basis.IDENTITY, local))
		skin.add_named_bind(names[i], Transform3D(Basis.IDENTITY, -at[i]))
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = mesh
	body.skin = skin
	sk.add_child(body)
	body.owner = root
	body.skeleton = NodePath("..")
	root.set_meta("roles", cfg.get("roles", {}))
	var ps := PackedScene.new()
	ps.pack(root)
	var err := ResourceSaver.save(ps, path, ResourceSaver.FLAG_COMPRESS)
	root.free()
	return err


static func _chain(n: Node3D) -> Transform3D:
	var t := n.transform
	var p := n.get_parent()
	while p is Node3D:
		t = (p as Node3D).transform * t
		p = p.get_parent()
	return t


static func _in_region(p: Vector3, reg: Dictionary, mid_x: float) -> bool:
	if reg.has("y") and (p.y < float(reg.y[0]) or p.y > float(reg.y[1])):
		return false
	if reg.has("z") and (p.z < float(reg.z[0]) or p.z > float(reg.z[1])):
		return false
	var ax := absf(p.x - mid_x)
	if reg.has("ax") and (ax < float(reg.ax[0]) or ax > float(reg.ax[1])):
		return false
	if reg.has("side") and signf(p.x - mid_x) != signf(float(reg.side)):
		return false
	return true


static func _seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-8), 0.0, 1.0)
	return p.distance_to(a + ab * t)
