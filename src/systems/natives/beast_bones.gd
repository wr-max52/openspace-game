class_name BeastBones
extends RefCounted
## What is left of a butchered animal (the sand pig's carcass once the food is
## cut from it): a pile of bones in the shape of the animal lying on its side.
## The skull, tipped onto one of its two big tusks with its jaw open, the spine
## with its blades, the rib cage arching up off the sand, the hips, the four
## legs fallen apart at the joints with the hooves still on, the long tail and
## its tassel, and a few scraps of dried hide with bristles (the spiked mane
## along the back, a piece draped over the ribs). No meat.
##
## All of it is drawn here from numbers: one mesh, one material (the colours
## are vertex colours), one draw call, about 15,000 triangles (what the animal's
## own model was, which it replaces). The mesh is made once a size and variant
## on a worker (prepare(), when the first animal of a kind is set up; about 7 ms
## each) and shared by every carcass after that; nothing is read back from the
## renderer.
##
## The drawing frame: x along the body (snout +), y the standing animal's height
## (back up), z up off the ground. So the skeleton is drawn in side view on the
## ground, and _finish() turns it into the animal's own space (snout down -Z,
## back toward -X, the way the carcass rolls over).
##
## Colours and how many variants: the fauna file's "bones" block and its "look"
## (hide, dark).

const REF_H := 1.1                      ## the numbers below are for an animal this tall
const REF_L := 1.5                      ## and this long
const UP := Vector3(0, 0, 1)            ## off the ground, in the drawing frame

static var _meshes := {}                ## key -> ArrayMesh
static var _jobs := {}                  ## key -> [task id, [arrays]]
static var _polling := false            ## the frame is being asked whether the workers are done
static var _mat: StandardMaterial3D

var _v := PackedVector3Array()
var _c := PackedColorArray()
var _i := PackedInt32Array()
var _xf := Transform3D.IDENTITY         ## every vertex added goes through this
var _rng := RandomNumberGenerator.new()
var _k := 1.0                           ## metres per reference metre
var _bone := Color("#e2d6ba")
var _stain := Color("#b39a74")
var _tusk := Color("#efe6cc")
var _socket := Color("#2b2019")
var _dust := Color("#c8a878")
var _hide := Color("#b08a62")
var _under := Color("#d2b48c")
var _dark := Color("#3a2a20")
var _d := PackedFloat32Array()         ## how much of the sand's dust and shade each vertex takes
var _fx := 1.0                          ## that, for what is being added now
var _square := 1.0                      ## under 1 a skin's rings are squarer than round
var _ribs: Array = []                   ## [x, spine y, length, arch, sweep] of each rib pair (the hide drapes over them)


# ------------------------------------------------------------------ what the game calls

## How many different piles an animal's data asks for.
static func variants(cfg: Dictionary) -> int:
	return maxi(1, int((cfg.get("bones", {}) as Dictionary).get("variants", 3)))


## Start making every variant's mesh on a worker, so the first butchering does
## not wait for it. Call it when an animal is set up; once a kind is enough.
static func prepare(cfg: Dictionary, size: Vector3) -> void:
	for variant in variants(cfg):
		var key := _key(cfg, size, variant)
		if _meshes.has(key) or _jobs.has(key):
			continue
		var out := [null]
		var job := func(): out[0] = arrays(cfg, size, variant)
		_jobs[key] = [WorkerThreadPool.add_task(job, false, "beast bones"), out]
	# Take each worker's arrays the frame after it finishes: a task nobody waits
	# for is still alive when the game quits, and takes the engine down with it.
	var tree := Engine.get_main_loop() as SceneTree
	if not _polling and not _jobs.is_empty() and tree != null:
		_polling = true
		tree.process_frame.connect(BeastBones._poll)


static func _poll() -> void:
	for key: String in _jobs.keys():
		if WorkerThreadPool.is_task_completed(int((_jobs[key] as Array)[0])):
			_take(key)
	if _jobs.is_empty():
		_polling = false
		(Engine.get_main_loop() as SceneTree).process_frame.disconnect(BeastBones._poll)


## A finished (or waited-for) worker's arrays as the mesh of `key`.
static func _take(key: String) -> void:
	var job: Array = _jobs[key]
	WorkerThreadPool.wait_for_task_completion(int(job[0]))
	_jobs.erase(key)
	_store(key, (job[1] as Array)[0])


static func _store(key: String, arr: Array) -> void:
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_meshes[key] = m


## The pile for this animal as a node to hang under it (at its feet, in its own
## space). `pick` chooses the variant (the animal's seed).
static func node(cfg: Dictionary, size: Vector3, pick: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Bones"
	mi.mesh = mesh(cfg, size, absi(pick) % variants(cfg))
	mi.material_override = material()
	return mi


## One variant's mesh (made now if prepare() was not asked, waited for if it is
## still being made).
static func mesh(cfg: Dictionary, size: Vector3, variant: int) -> ArrayMesh:
	var key := _key(cfg, size, variant)
	if _jobs.has(key):
		_take(key)
	if not _meshes.has(key):
		_store(key, arrays(cfg, size, variant))
	return _meshes[key]


## The one material every pile shares: the colours are in the vertices.
static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 0.92
	return _mat


## The mesh arrays of one variant (pure numbers: safe on a worker).
static func arrays(cfg: Dictionary, size: Vector3, variant: int) -> Array:
	var b := BeastBones.new()
	return b._build(cfg, size, variant)


static func _key(cfg: Dictionary, size: Vector3, variant: int) -> String:
	return "%s|%s|%d" % [str(cfg.get("id", "animal")), size, variant]


# ------------------------------------------------------------------ the pile

func _build(cfg: Dictionary, size: Vector3, variant: int) -> Array:
	var lk: Dictionary = cfg.get("look", {})
	var bc: Dictionary = cfg.get("bones", {})
	_bone = Color(str(bc.get("bone", "#e2d6ba")))
	_stain = Color(str(bc.get("stain", "#b39a74")))
	_tusk = Color(str(bc.get("tusk", "#efe6cc")))
	_socket = Color(str(bc.get("socket", "#2b2019")))
	_dust = Color(str(bc.get("dust", "#c8a878")))
	_hide = Color(str(lk.get("hide", "#b08a62")))
	_under = Color(str(lk.get("belly", "#d2b48c")))
	_dark = Color(str(lk.get("dark", "#3a2a20")))
	_k = size.y / REF_H
	_rng.seed = 7919 * (variant + 1) + 13
	var stretch := (size.z / REF_L) / _k        # a longer or shorter animal than the reference
	_spine_and_ribs()
	_hips_and_tail()
	_legs()
	_skull()
	_scraps()
	return _finish(stretch)


## The back: neck, chest (each chest vertebra carries a pair of ribs), loins.
## The neck and the loins have come away a little from the chest.
func _spine_and_ribs() -> void:
	var line := _curve([Vector3(0.30, 0.70, 0), Vector3(0.20, 0.765, 0), Vector3(0.05, 0.80, 0),
			Vector3(-0.15, 0.80, 0), Vector3(-0.40, 0.76, 0), Vector3(-0.58, 0.69, 0)], 12)
	var steps: Array = []
	for n in 4:
		steps.append(0.031)                 # neck
	for n in 13:
		steps.append(0.031)                 # chest
	for n in 6:
		steps.append(0.045)                 # loins
	var at := _walk(line, steps)            # [point, forward] each
	var neck_xf := _about(at[4][0], deg_to_rad(_rng.randf_range(5.0, 12.0)))
	var loin_xf := _about(at[17][0], deg_to_rad(_rng.randf_range(-11.0, -5.0))) * Transform3D(Basis.IDENTITY, Vector3(-0.018, -0.012, 0))
	var broken := [_rng.randi_range(2, 5), _rng.randi_range(7, 10)]
	for i in at.size():
		var p: Vector3 = at[i][0]
		var fwd: Vector3 = at[i][1]
		var section := Transform3D.IDENTITY
		if i < 4:
			section = neck_xf
		elif i >= 17:
			section = loin_xf
		_xf = section * _about(p, deg_to_rad(_rng.randf_range(-7.0, 7.0))) \
				* Transform3D(Basis.IDENTITY, Vector3(_rng.randf_range(-0.004, 0.004), _rng.randf_range(-0.004, 0.004), 0))
		var chest := i - 4
		var blade := 0.035
		var r := 0.024
		if i < 4:
			r = 0.028
			blade = 0.035 + 0.01 * i
		elif chest < 13:
			blade = lerpf(0.115, 0.055, absf(chest - 2.0) / 11.0)      # the tall blades over the shoulders
		else:
			blade = 0.05
			r = 0.027
		_vertebra(p, fwd, r, blade, i >= 17)
		if chest >= 0 and chest < 13:
			_rib_pair(p, fwd, chest, broken.has(chest))
	_xf = Transform3D.IDENTITY
	# The breastbone: a row of knuckles where the ribs came down to.
	for n in 6:
		var x := 0.13 - 0.05 * n + _rng.randf_range(-0.006, 0.006)
		var y := 0.315 - 0.006 * n + _rng.randf_range(-0.008, 0.008)
		_blob(Vector3(x, y, 0.018), Vector3(0.024, 0, 0), Vector3(0, 0.017, 0), 0.015, _bc(0.25), 3, 5)


## One bone of the back: the body, the blade on top (leaning back), and the wing
## that sticks out sideways (up, lying down).
func _vertebra(p: Vector3, fwd: Vector3, r: float, blade: float, wide: bool) -> void:
	var dorsal := Vector3(-fwd.y, fwd.x, 0)
	var c := p + UP * (r + 0.004)
	_blob(c, dorsal * r, fwd * r * 0.8, r, _bc(0.1), 4, 6)
	var lean := dorsal * blade - fwd * blade * 0.38
	var base := c + dorsal * r * 0.55
	_tube(PackedVector3Array([base, base + lean * 0.55, base + lean]),
			PackedFloat32Array([r * 0.62, r * 0.5, r * 0.26]), [_bc(0.3), _bc(0.05), _bc(0.0)], 5, UP, 0.42, 1.0)
	var wing := r * (2.7 if wide else 1.5)
	_tube(PackedVector3Array([c + UP * r * 0.5, c + UP * wing]),
			PackedFloat32Array([r * 0.42, r * 0.2]), [_bc(0.25), _bc(0.0)], 4, fwd, 1.0, 0.6)


## A pair of ribs off one chest vertebra. The one underneath lies flat on the
## sand; the one on top stands as a hoop. The last three stop short (they never
## reached the breastbone); a broken one stops half way and its end lies by it.
func _rib_pair(p: Vector3, fwd: Vector3, n: int, broken: bool) -> void:
	var dorsal := Vector3(-fwd.y, fwd.x, 0)
	var lens := [0.30, 0.36, 0.41, 0.45, 0.475, 0.49, 0.495, 0.49, 0.47, 0.44, 0.39, 0.33, 0.26]
	var length: float = lens[n]
	var sweep := 0.03 + 0.02 * n
	var arch := 0.31 * (0.6 + 0.4 * sin(PI * (n + 1.5) / 14.0))
	var from := p + UP * 0.03 - dorsal * 0.012
	_ribs.append([p.x, p.y, length, arch, sweep])
	# Underneath: flat, bowed backward.
	var under := PackedVector3Array()
	var turn := deg_to_rad(_rng.randf_range(-5.0, 5.0))
	for s in 8:
		var t := s / 7.0
		var q := -dorsal * (length * t) - fwd * (sweep * length * t + 0.09 * length * sin(PI * t))
		under.append(Vector3(p.x, p.y, 0.013) + q.rotated(UP, turn))
	_rib(under, 0.0115)
	# On top: the hoop.
	var stop := 1.0
	if n >= 10:
		stop = 0.74
	if broken:
		stop = _rng.randf_range(0.42, 0.58)
	var top := PackedVector3Array()
	var count := 12
	for s in count:
		var t := stop * s / float(count - 1)
		top.append(from - dorsal * (length * t) - fwd * (sweep * length * pow(t, 1.4)) + UP * _hoop(t, arch))
	_rib(top, 0.013)
	if broken:
		# The far half, fallen inside the cage.
		var piece := PackedVector3Array()
		var o := Vector3(p.x - 0.03 - sweep * length, p.y - length * 0.6, 0.015)
		var yaw := _rng.randf_range(-0.9, 0.9)
		for s in 6:
			var t := s / 5.0
			piece.append(o + Vector3(0.025 * sin(PI * t), -length * 0.36 * t, 0).rotated(UP, yaw))
		_rib(piece, 0.0115)


## How high a hoop rib stands at `t` along it (0 the spine, 1 the breastbone).
static func _hoop(t: float, arch: float) -> float:
	return arch * sin(PI * pow(clampf(t, 0.0, 1.0), 0.72))


func _rib(pts: PackedVector3Array, r: float) -> void:
	var radii := PackedFloat32Array()
	var cols := []
	var n := pts.size()
	for s in n:
		var t := s / float(n - 1)
		radii.append(r * lerpf(1.12, 0.7, t))
		cols.append(_bc(0.3 * (1.0 - t)))
	_tube(pts, radii, cols, 5, Vector3(1, 0, 0), 1.0, 0.62)


## The hips: two blades with the socket between them, the fused back bones
## joining them on top and the bar across below. Then the long tail and the
## tassel on its end.
func _hips_and_tail() -> void:
	_xf = _about(Vector3(-0.47, 0.70, 0), deg_to_rad(_rng.randf_range(-9.0, -3.0))) \
			* Transform3D(Basis.IDENTITY, Vector3(-0.02, -0.014, 0))
	for side in 2:
		var z := 0.02 if side == 0 else 0.125
		var tilt := 0.0 if side == 0 else 0.03
		var pts := _curve([Vector3(-0.415, 0.775, z + tilt), Vector3(-0.455, 0.715, z + tilt * 0.6),
				Vector3(-0.50, 0.63, z), Vector3(-0.555, 0.595, z), Vector3(-0.60, 0.59, z)], 3)
		var radii := PackedFloat32Array()
		var cols := []
		for s in pts.size():
			var t := s / float(pts.size() - 1)
			radii.append(lerpf(0.044, 0.021, t) * (1.0 - 0.38 * sin(PI * clampf(t * 1.7, 0.0, 1.0))))
			cols.append(_bc(0.12 + 0.2 * t))
		_tube(pts, radii, cols, 6, UP, 0.36, 1.0)
		_blob(Vector3(-0.50, 0.625, z + (0.012 if side == 1 else 0.008)), Vector3(0.026, 0, 0), Vector3(0, 0, 0.012), 0.026, _bc(0.5), 3, 6)
	_blob(Vector3(-0.47, 0.745, 0.075), Vector3(0.045, 0, 0), Vector3(0, 0, 0.062), 0.022, _bc(0.2), 4, 6)
	_tube(PackedVector3Array([Vector3(-0.565, 0.582, 0.02), Vector3(-0.57, 0.575, 0.075), Vector3(-0.565, 0.582, 0.128)]),
			PackedFloat32Array([0.016, 0.013, 0.016]), [_bc(0.3), _bc(0.1), _bc(0.3)], 5, Vector3(1, 0, 0), 1.0, 0.8)
	_xf = Transform3D.IDENTITY
	var sway := _rng.randf_range(-0.05, 0.05)
	var tail := _curve([Vector3(-0.615, 0.665, 0), Vector3(-0.67, 0.60, 0), Vector3(-0.70 + sway, 0.47, 0),
			Vector3(-0.685 - sway, 0.33, 0), Vector3(-0.72, 0.21, 0)], 8)
	var steps: Array = []
	for n in 17:
		steps.append(0.034 - 0.001 * n)
	var at := _walk(tail, steps)
	for n in at.size():
		var r := lerpf(0.013, 0.0055, n / float(at.size() - 1))
		var f: Vector3 = at[n][1]
		var p: Vector3 = at[n][0] + Vector3(_rng.randf_range(-0.004, 0.004), _rng.randf_range(-0.004, 0.004), r)
		_blob(p, Vector3(-f.y, f.x, 0) * r, f * r * 1.3, r, _bc(0.15), 3, 5)
	var tip: Vector3 = at[at.size() - 1][0]
	_tuft(tip + Vector3(0, -0.01, 0.006), Vector3(-0.15, -1.0, 0.12), 0.15, 14, 0.3, 0.0045)


## Four legs, fallen apart at the joints: shoulder blade, three long bones and
## the hoof (still on, with a tuft at the fetlock). The pair underneath lies
## where it was; the pair from the top side has slid off beside it.
func _legs() -> void:
	for side in 2:
		var off := Vector3.ZERO if side == 0 else Vector3(0.095, -0.03, 0)
		var wild := 9.0 if side == 0 else 20.0
		# Shoulder blade: a flat paddle.
		var top := Vector3(0.165, 0.755, 0) + off * 1.5
		var low := Vector3(0.21, 0.535, 0) + off
		_xf = _about(low, deg_to_rad(_rng.randf_range(-wild, wild)))
		var pts := PackedVector3Array()
		var radii := PackedFloat32Array()
		var cols := []
		for s in 6:
			var t := s / 5.0
			pts.append(top.lerp(low, t) + UP * (0.014 + 0.005 * side))
			radii.append(lerpf(0.066, 0.023, pow(t, 0.8)))
			cols.append(_bc(0.05 + 0.3 * t))
		_tube(pts, radii, cols, 6, UP, 0.2, 1.0)
		_tube(PackedVector3Array([top.lerp(low, 0.08) + UP * 0.024, low + UP * 0.028]),
				PackedFloat32Array([0.007, 0.012]), [_bc(0.0), _bc(0.2)], 4, Vector3(1, 0, 0), 1.0, 1.0)
		_xf = Transform3D.IDENTITY
		_limb([Vector2(0.215, 0.51) + _v2(off), Vector2(0.125, 0.365) + _v2(off), Vector2(0.155, 0.175) + _v2(off),
				Vector2(0.168, 0.068) + _v2(off)], [0.026, 0.021, 0.0175], wild)
		var back := Vector3.ZERO if side == 0 else Vector3(0.08, -0.045, 0)
		_limb([Vector2(-0.495, 0.60) + _v2(back), Vector2(-0.375, 0.415) + _v2(back), Vector2(-0.475, 0.225) + _v2(back),
				Vector2(-0.445, 0.075) + _v2(back)], [0.028, 0.022, 0.018], wild)


static func _v2(v: Vector3) -> Vector2:
	return Vector2(v.x, v.y)


## A leg's long bones from joint to joint, each knocked a little off line, then
## the hoof past the last.
func _limb(joints: Array, radii: Array, wild: float) -> void:
	var from: Vector2 = joints[0]
	var end := from
	var dir := Vector2.DOWN
	for s in joints.size() - 1:
		var seg: Vector2 = (joints[s + 1] as Vector2) - (joints[s] as Vector2)
		seg = seg.rotated(deg_to_rad(_rng.randf_range(-wild, wild)))
		dir = seg.normalized()
		var r: float = radii[s]
		var a := from + dir * r * 0.9
		end = from + seg
		var b := end - dir * r * 0.9
		_long_bone(Vector3(a.x, a.y, r * 1.25), Vector3(b.x, b.y, r * 1.25), r)
		from = end + Vector2(_rng.randf_range(-0.012, 0.012), _rng.randf_range(-0.012, 0.012))
	# The two toes of the hoof, dark horn, and the hair above them.
	var side := Vector2(-dir.y, dir.x)
	var horn := _dark.darkened(0.45)
	for toe: float in [-1.0, 1.0]:
		var c := end + dir * 0.038 + side * 0.019 * toe
		_fx = 0.4
		_blob(Vector3(c.x, c.y, 0.021), Vector3(side.x, side.y, 0) * 0.017, Vector3(dir.x, dir.y, 0) * 0.04, 0.02, horn, 4, 6)
		_fx = 1.0
	_tuft(Vector3(end.x, end.y, 0.026), Vector3(dir.x, dir.y, 0.35), 0.05, 7, 0.9, 0.0036)


## A long bone: a shaft with a knuckle at each end.
func _long_bone(a: Vector3, b: Vector3, r: float) -> void:
	var pts := PackedVector3Array()
	var radii := PackedFloat32Array()
	var cols := []
	var bend := Vector3(-(b - a).y, (b - a).x, 0) * _rng.randf_range(-0.04, 0.04)
	for s in 9:
		var t := s / 8.0
		var knob := exp(-pow(t / 0.13, 2.0)) + exp(-pow((1.0 - t) / 0.13, 2.0))
		pts.append(a.lerp(b, t) + bend * sin(PI * t))
		radii.append(r * (0.64 + 0.62 * knob))
		cols.append(_bc(0.05 + 0.4 * knob))
	_tube(pts, radii, cols, 6, UP, 1.0, 1.0)


## The skull, drawn in its own space (x to the snout, y its top, z its side),
## then set down at the end of the neck: nearly upright, tipped over onto one
## of its big tusks, the top jaw gaping off the lower.
func _skull() -> void:
	var start := _v.size()
	var pitch := deg_to_rad(_rng.randf_range(-40.0, -20.0))
	var roll := deg_to_rad(_rng.randf_range(54.0, 72.0))
	var at := Vector3(0.325 + _rng.randf_range(0.0, 0.02), 0.735 + _rng.randf_range(-0.02, 0.02), 0.2)
	var head := Transform3D((Basis(UP, pitch) * Basis(Vector3(1, 0, 0), roll)).scaled_local(Vector3(0.94, 1.25, 1.25)), at)
	var gape := deg_to_rad(_rng.randf_range(7.0, 12.0))
	_xf = head * _about(Vector3(0.045, 0.06, 0), gape)
	var bone := _bone.lightened(0.04)
	# Braincase and snout: one skin over nine rings, high at the back, sloping to the nose.
	var prof := [[0.0, 0.125, 0.045, 0.038], [0.018, 0.128, 0.082, 0.064], [0.065, 0.115, 0.088, 0.080],
			[0.125, 0.098, 0.078, 0.080], [0.185, 0.080, 0.060, 0.064], [0.25, 0.068, 0.047, 0.050],
			[0.32, 0.061, 0.040, 0.044], [0.375, 0.058, 0.038, 0.043], [0.40, 0.056, 0.028, 0.033]]
	var rings := []
	var cols := []
	for s in prof.size():
		var q: Array = prof[s]
		rings.append([Vector3(q[0], q[1], 0), Vector3(0, q[2], 0), Vector3(0, 0, q[3])])
		cols.append(bone.lerp(_stain, 0.12 + 0.1 * sin(s * 2.1)))
	_square = 0.82
	_loft(rings, cols, 12)
	_square = 1.0
	# The crest across the back of the head.
	_blob(Vector3(0.016, 0.2, 0), Vector3(0.02, 0, 0), Vector3(0, 0, 0.058), 0.02, _bc(0.2), 4, 6)
	# The hole of the nose.
	_fx = 0.0
	_blob(Vector3(0.39, 0.068, 0), Vector3(0.024, 0, 0), Vector3(0, 0.017, 0), 0.024, _socket, 3, 6)
	_fx = 1.0
	for s: float in [-1.0, 1.0]:
		# Eye socket, the brow over it and the cheek bar under it.
		_fx = 0.0
		_blob(Vector3(0.152, 0.118, s * 0.066), Vector3(0.031, 0, 0), Vector3(0, 0.027, 0), 0.016, _socket, 4, 8)
		_fx = 1.0
		_tube(_curve([Vector3(0.108, 0.124, s * 0.079), Vector3(0.15, 0.156, s * 0.083), Vector3(0.192, 0.128, s * 0.071)], 3),
				_same(7, 0.0085), [_bc(0.15)], 5, Vector3(0, 0, 1), 1.0, 1.0)
		_tube(_curve([Vector3(0.065, 0.088, s * 0.078), Vector3(0.115, 0.072, s * 0.104),
				Vector3(0.17, 0.068, s * 0.102), Vector3(0.222, 0.068, s * 0.062)], 3),
				_same(10, 0.0095), [_bc(0.2)], 5, Vector3(0, 1, 0), 1.25, 0.75)
		# Upper teeth and the small upper tusk, curling out and up.
		for n in 6:
			var t := n / 5.0
			_blob(Vector3(0.118 + 0.028 * n, 0.017, s * lerpf(0.042, 0.032, t)), Vector3(0.013, 0, 0), Vector3(0, 0.013, 0), 0.009, _tusk.lerp(_stain, 0.25), 3, 5)
		_blob(Vector3(0.385, 0.022, s * 0.013), Vector3(0.008, 0, 0), Vector3(0, 0.012, 0), 0.007, _tusk, 3, 4)
		_horn(_curve([Vector3(0.325, 0.038, s * 0.038), Vector3(0.345, 0.03, s * 0.07),
				Vector3(0.352, 0.05, s * 0.088), Vector3(0.345, 0.075, s * 0.09)], 3), 0.012)
	# The jaw, flat on the sand, and its two big tusks: out of the corners of
	# the mouth, then forward and up in a crescent.
	_xf = head
	for s: float in [-1.0, 1.0]:
		var pts := _curve([Vector3(0.045, 0.062, s * 0.066), Vector3(0.056, -0.012, s * 0.068), Vector3(0.15, -0.026, s * 0.058),
				Vector3(0.26, -0.022, s * 0.04), Vector3(0.34, -0.016, s * 0.022), Vector3(0.39, -0.008, s * 0.009)], 3)
		var radii := PackedFloat32Array()
		for n in pts.size():
			var t := n / float(pts.size() - 1)
			radii.append(lerpf(0.03, 0.014, pow(t, 0.6)) * (0.62 if t < 0.08 else 1.0))
		_tube(pts, radii, [_bc(0.18)], 6, Vector3(0, 0, 1), 0.42, 1.0)
		for n in 5:
			var t := n / 4.0
			_blob(Vector3(0.13 + 0.03 * n, 0.0, s * lerpf(0.058, 0.04, t)), Vector3(0.013, 0, 0), Vector3(0, 0.012, 0), 0.008, _tusk.lerp(_stain, 0.25), 3, 5)
		_horn(_curve([Vector3(0.30, -0.012, s * 0.03), Vector3(0.325, -0.012, s * 0.10), Vector3(0.39, 0.015, s * 0.155),
				Vector3(0.455, 0.062, s * 0.156), Vector3(0.50, 0.12, s * 0.125)], 4), 0.027)
	_xf = Transform3D.IDENTITY
	_settle(start, 0.014)


## A tusk: a curve that tapers to a point, ivory, darker where it left the jaw.
func _horn(pts: PackedVector3Array, r: float) -> void:
	var radii := PackedFloat32Array()
	var cols := []
	var n := pts.size()
	for s in n:
		var t := s / float(n - 1)
		radii.append(r * maxf(0.05, pow(1.0 - t, 0.55)) * (0.8 if s == 0 else 1.0))
		cols.append(_tusk.lerp(_stain, 0.6 * pow(1.0 - t, 2.5)))
	_tube(pts, radii, cols, 7, Vector3(1, 0, 0), 1.0, 0.92)


## The dried hide that is left: the strip of mane along the back with its
## spikes, a piece draped over the back of the rib cage, and scraps round it.
func _scraps() -> void:
	_fx = 0.35
	# The mane: a long ragged strip beyond the tips of the back's blades.
	var mane_c := Vector2(0.14 + _rng.randf_range(-0.03, 0.03), 0.975)
	var mane_rot := deg_to_rad(_rng.randf_range(-7.0, 1.0))
	_sheet(mane_c, 0.29, 0.06, mane_rot, false, 0.025, 18, 3)
	for n in 34:
		var q := mane_c + Vector2(_rng.randf_range(-0.25, 0.25), _rng.randf_range(-0.03, 0.035)).rotated(mane_rot)
		_tuft(Vector3(q.x, q.y, 0.03), Vector3(_rng.randf_range(-0.6, 0.0), 1.0, _rng.randf_range(0.3, 0.8)), _rng.randf_range(0.09, 0.17), 2, 0.3, 0.0075)
	# Over the back ribs, hanging down to the sand behind them.
	var drape := Vector2(-0.2 + _rng.randf_range(-0.03, 0.03), 0.56 + _rng.randf_range(-0.03, 0.03))
	_sheet(drape, 0.2, 0.19, _rng.randf_range(-0.5, 0.5), true, 0.02, 16, 6)
	for n in 5:
		var q := drape + Vector2(_rng.randf_range(-0.1, 0.06), _rng.randf_range(-0.08, 0.1))
		_tuft(_on_cage(q) + UP * 0.02, Vector3(-0.7, 0.3, 0.7), _rng.randf_range(0.07, 0.11), 4, 0.5, 0.006)
	# On the sand: by the belly, by the head, behind the hind legs.
	var spots := [[Vector2(-0.02, 0.16), 0.13, 0.08], [Vector2(0.47, 0.99), 0.085, 0.055], [Vector2(-0.64, 0.37), 0.1, 0.065]]
	for s in spots:
		var c: Vector2 = (s[0] as Vector2) + Vector2(_rng.randf_range(-0.04, 0.04), _rng.randf_range(-0.04, 0.04))
		_sheet(c, float(s[1]), float(s[2]), _rng.randf() * TAU, false, 0.05, 12, 3)
		_tuft(Vector3(c.x, c.y, 0.03), Vector3(_rng.randf_range(-0.5, 0.5), _rng.randf_range(-0.5, 0.5), 1.0), 0.05, 7, 1.0, 0.0036)
	_fx = 1.0


## A ragged piece of hide round `c`, `rx` by `ry`, turned by `rot`. Lying on the
## sand its edge curls up (`curl`); `draped`, it follows the rib cage under it.
## Two faces: hide on top, the pale inside underneath.
func _sheet(c: Vector2, rx: float, ry: float, rot: float, draped: bool, curl: float, spokes: int, rings: int) -> void:
	var edge := PackedFloat32Array()
	var lift := PackedFloat32Array()
	for j in spokes:
		var notch := 0.5 if _rng.randf() < 0.25 else 1.0
		edge.append(_rng.randf_range(0.66, 1.0) * notch)
		lift.append(_rng.randf_range(0.15, 1.0))
	var top := _hide.darkened(0.3).lerp(Color(0.34, 0.29, 0.25), 0.3)       # dried: darker and greyer than the living hide
	var pale := _under.lerp(_stain, 0.4).darkened(0.12)
	for face in 2:
		var base := _v.size()
		var col := top if face == 0 else pale
		var drop := 0.0 if face == 0 else -0.006
		_put(_sheet_at(c, draped) + UP * drop, col.lightened(0.06))
		for r in range(1, rings + 1):
			var f := r / float(rings)
			for j in spokes:
				var a := TAU * j / spokes
				var q := c + Vector2(cos(a) * rx, sin(a) * ry).rotated(rot) * (edge[j] * f)
				var p := _sheet_at(q, draped) + UP * (drop + curl * lift[j] * pow(f, 3.0))
				var mottle := 0.5 + 0.5 * sin(q.x * 61.0 + q.y * 47.0 + j)
				_put(p, col.lerp(_dark, (0.12 + 0.3 * pow(f, 2.0)) * mottle) if face == 0 else col)
		for j in spokes:
			var j2 := (j + 1) % spokes
			_tri(base, base + 1 + j, base + 1 + j2, face == 0)
			for r in rings - 1:
				var p0 := base + 1 + r * spokes + j
				var p1 := base + 1 + r * spokes + j2
				_tri(p0, p0 + spokes, p1, face == 0)
				_tri(p1, p0 + spokes, p1 + spokes, face == 0)


func _sheet_at(q: Vector2, draped: bool) -> Vector3:
	if draped:
		return _on_cage(q) + UP * 0.026
	return Vector3(q.x, q.y, 0.022)


## The point over (x, y) on top of the rib cage (on the sand outside it).
func _on_cage(q: Vector2) -> Vector3:
	var h := 0.012
	if not _ribs.is_empty():
		# The cage's height here: between the two hoops it lies between (each
		# sweeps back as it goes down, so look where a hoop is at this y).
		var first: Array = _ribs[0]
		var last: Array = _ribs[_ribs.size() - 1]
		var front := 0.0
		var rear := 0.0
		var hits := 0
		var best_h := 0.0
		var best_d := INF
		for rb: Array in _ribs:
			var t := (float(rb[1]) - q.y) / float(rb[2])
			if t <= 0.0 or t >= 1.0:
				continue
			var x := float(rb[0]) - float(rb[4]) * float(rb[2]) * pow(t, 1.4)
			front = x if hits == 0 else maxf(front, x)
			rear = x if hits == 0 else minf(rear, x)
			hits += 1
			if absf(x - q.x) < best_d:
				best_d = absf(x - q.x)
				best_h = _hoop(t, float(rb[3]))
		if hits > 0 and q.x < front + 0.02:
			# Past the last hoop it hangs down to the sand over a hand's width.
			var hang := clampf(1.0 - (rear - q.x) / 0.09, 0.0, 1.0) if q.x < rear else 1.0
			h = maxf(h, best_h * hang * hang * (3.0 - 2.0 * hang))
	return Vector3(q.x, q.y, h)


## A tuft of `count` bristles at `at`, leaning along `dir`, each `r` thick at
## the root.
func _tuft(at: Vector3, dir: Vector3, length: float, count: int, spread: float, r: float) -> void:
	var d := dir.normalized()
	var was := _fx
	_fx = 0.2
	for n in count:
		var lean := (d + Vector3(_rng.randf_range(-spread, spread), _rng.randf_range(-spread, spread), _rng.randf_range(-spread, spread) * 0.5)).normalized()
		if lean.z < 0.08:
			lean.z = 0.08
		var root := at + Vector3(_rng.randf_range(-0.012, 0.012), _rng.randf_range(-0.012, 0.012), 0)
		var len2 := length * _rng.randf_range(0.6, 1.15)
		var col := _dark.darkened(0.45).lerp(_hide, _rng.randf_range(0.0, 0.18))
		_tube(PackedVector3Array([root, root + lean * len2 * 0.5 + UP * 0.006, root + lean * len2]),
				PackedFloat32Array([r, r * 0.7, r * 0.08]), [col.darkened(0.2), col, col.lightened(0.12)], 4, Vector3(0.3, 0.2, 1).normalized(), 1.0, 1.0)
	_fx = was


# ------------------------------------------------------------------ shapes

## Bone colour: `t` 0 is clean bone, 1 the yellowed ends and joints.
func _bc(t: float) -> Color:
	return _bone.lerp(_stain, clampf(t + _rng.randf_range(-0.06, 0.1), 0.0, 1.0))


static func _same(n: int, r: float) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(n)
	a.fill(r)
	return a


## A turn by `angle` on the ground about `p`.
static func _about(p: Vector3, angle: float) -> Transform3D:
	var b := Basis(UP, angle)
	return Transform3D(b, p - b * p)


## A smooth line through `ctrl`, `per` points a span.
static func _curve(ctrl: Array, per: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var n := ctrl.size()
	for s in n - 1:
		var p0: Vector3 = ctrl[maxi(s - 1, 0)]
		var p1: Vector3 = ctrl[s]
		var p2: Vector3 = ctrl[s + 1]
		var p3: Vector3 = ctrl[mini(s + 2, n - 1)]
		for j in per:
			var t := j / float(per)
			out.append(0.5 * ((2.0 * p1) + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t
					+ (3.0 * p1 - p0 - 3.0 * p2 + p3) * t * t * t))
	out.append(ctrl[n - 1])
	return out


## Points along `line`, one after each of `steps` metres: [point, forward] each
## (forward points back toward the line's start: the head end).
static func _walk(line: PackedVector3Array, steps: Array) -> Array:
	var out := []
	var seg := 0
	var along := 0.0
	var want := 0.0
	for st in steps:
		want += float(st)
		while seg < line.size() - 2 and along + line[seg].distance_to(line[seg + 1]) < want:
			along += line[seg].distance_to(line[seg + 1])
			seg += 1
		var a := line[seg]
		var b := line[seg + 1]
		var d := a.distance_to(b)
		var p := a.lerp(b, clampf((want - along) / maxf(d, 0.0001), 0.0, 1.0))
		out.append([p, (a - b).normalized()])
	return out


func _put(p: Vector3, col: Color) -> void:
	_v.append(_xf * p)
	_c.append(col)
	_d.append(_fx)


## A triangle whose face is seen with a, b, c running clockwise.
func _tri(a: int, b: int, c: int, flip := false) -> void:
	_i.append(a)
	_i.append(c if flip else b)
	_i.append(b if flip else c)


## A skin over `rings` ([centre, axis a, axis b] each; the axes carry the radii
## and a x b points along the rings), `sides` round, capped at both ends.
## `cols`: one colour a ring, or one for all.
func _loft(rings: Array, cols: Array, sides: int) -> void:
	var base := _v.size()
	var n := rings.size()
	for k in n:
		var ring: Array = rings[k]
		var c: Vector3 = ring[0]
		var a: Vector3 = ring[1]
		var b: Vector3 = ring[2]
		var col: Color = cols[mini(k, cols.size() - 1)]
		for j in sides:
			var t := TAU * j / sides
			var ct := cos(t)
			var st := sin(t)
			if _square != 1.0:
				ct = signf(ct) * pow(absf(ct), _square)
				st = signf(st) * pow(absf(st), _square)
			_put(c + a * ct + b * st, col)
	for k in n - 1:
		for j in sides:
			var p0 := base + k * sides + j
			var p1 := base + k * sides + (j + 1) % sides
			_tri(p0, p0 + sides, p1)
			_tri(p1, p0 + sides, p1 + sides)
	# Rounded ends.
	var first: Array = rings[0]
	var last: Array = rings[n - 1]
	var d0 := (first[1] as Vector3).cross(first[2] as Vector3)
	var d1 := (last[1] as Vector3).cross(last[2] as Vector3)
	var r0 := minf((first[1] as Vector3).length(), (first[2] as Vector3).length())
	var r1 := minf((last[1] as Vector3).length(), (last[2] as Vector3).length())
	var c0 := _v.size()
	_put((first[0] as Vector3) - d0.normalized() * r0 * 0.45 if d0.length() > 0.0 else first[0], cols[0])
	var c1 := _v.size()
	_put((last[0] as Vector3) + d1.normalized() * r1 * 0.45 if d1.length() > 0.0 else last[0], cols[cols.size() - 1])
	for j in sides:
		var j2 := (j + 1) % sides
		_tri(c0, base + j, base + j2)
		_tri(c1, base + (n - 1) * sides + j2, base + (n - 1) * sides + j)


## A tube along `pts` with `radii`. Its section is `wa` wide along `ref` (as far
## as the tube lets it) and `wb` across.
func _tube(pts: PackedVector3Array, radii: PackedFloat32Array, cols: Array, sides: int, ref: Vector3, wa: float, wb: float) -> void:
	var rings := []
	var n := pts.size()
	var prev := Vector3.ZERO
	for k in n:
		var d := (pts[mini(k + 1, n - 1)] - pts[maxi(k - 1, 0)]).normalized()
		var a := ref - d * ref.dot(d)
		if a.length() < 0.08:
			a = prev if prev != Vector3.ZERO else d.cross(Vector3(0.31, 0.77, 0.55)).normalized()
			a -= d * a.dot(d)
		a = a.normalized()
		prev = a
		var r := radii[mini(k, radii.size() - 1)]
		rings.append([pts[k], a * r * wa, d.cross(a) * r * wb])
	_loft(rings, cols, sides)


## An egg round `c`: half-axes `ax`, `pole` (the rings run along it) and `rz`
## across both.
func _blob(c: Vector3, ax: Vector3, pole: Vector3, rz: float, col: Color, rings: int, sides: int) -> void:
	var az := ax.cross(pole).normalized() * rz
	var base := _v.size()
	for k in rings + 1:
		var phi := PI * k / rings
		var s := sin(phi)
		var cc := c + pole * cos(phi)
		for j in sides:
			var t := TAU * j / sides
			_put(cc + ax * (s * cos(t)) + az * (s * sin(t)), col)
	for k in rings:
		for j in sides:
			var p0 := base + k * sides + j
			var p1 := base + k * sides + (j + 1) % sides
			_tri(p0, p0 + sides, p1)
			_tri(p1, p0 + sides, p1 + sides)


## Drop everything added since `start` so its lowest point is `sink` into the sand.
func _settle(start: int, sink: float) -> void:
	var low := INF
	for n in range(start, _v.size()):
		low = minf(low, _v[n].z)
	if low == INF:
		return
	var by := -sink - low
	for n in range(start, _v.size()):
		_v[n] = _v[n] + Vector3(0, 0, by)


## Scale to the animal, dust what touches the sand, turn the drawing into the
## animal's space, work out the normals. Returns the mesh arrays.
func _finish(stretch: float) -> Array:
	# Drawing frame to the animal's: x -> -Z (snout), y -> -X (back), z -> +Y (up).
	var turn := Basis(Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0))
	var count := _v.size()
	for n in count:
		var p := _v[n]
		var g := 1.0 - (1.0 - smoothstep(0.0, 0.075, p.z)) * _d[n]
		var col := _c[n]
		col = col.lerp(_dust, (1.0 - g) * 0.3)
		_c[n] = Color(col.r * lerpf(0.7, 1.0, g), col.g * lerpf(0.7, 1.0, g), col.b * lerpf(0.7, 1.0, g))
		_v[n] = turn * Vector3(p.x * stretch * _k, p.y * _k, p.z * _k)
	var normals := PackedVector3Array()
	normals.resize(count)
	for t in range(0, _i.size(), 3):
		var a := _i[t]
		var b := _i[t + 1]
		var c := _i[t + 2]
		var fn := (_v[c] - _v[a]).cross(_v[b] - _v[a])
		normals[a] += fn
		normals[b] += fn
		normals[c] += fn
	for n in count:
		var nn := normals[n]
		normals[n] = nn.normalized() if nn.length_squared() > 1e-20 else Vector3.UP
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _v
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_COLOR] = _c
	arr[Mesh.ARRAY_INDEX] = _i
	return arr
