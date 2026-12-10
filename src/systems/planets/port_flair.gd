extends RefCounted
## A sealed port's dressing: what stands, hangs, lies and is painted in each of
## its rooms (the pit, the hallways, the town dome and each bulb) on top of what
## the rooms' own builders draw. AZ-406's is content/look/ports/field_port.json,
## named by its station block's "flair" (content/core/planets/types.json).
##
## All of it is data. A room is a frame and a list of pieces; a piece is a shape
## (box, cyl, ball, torus, text) in a finish, or a kit (a prop made of pieces,
## named once in "kits" and stood as often as you like), placed once, in a row
## ("repeat"), round the room ("ring"), strewn ("scatter") or in a prison cell
## ("cell"). The look file's note says what every key is.
##
## Render rules: boxes, cylinders, balls and rings only (3), merged into one mesh
## a finish a room (1), finishes from the file's short list, every one a material
## kind the game already has (2, 4), nothing read back (5: PrimBatch), each mesh
## and light with its own range (6), lights without shadows (7). The few things
## that turn ("spin") are a node each with a looping tween: no script of ours runs
## a frame. Solid pieces are boxes in the station's one body, built with its
## colliders, so the greybox has them too.
##
##     var f := PortFlair.new(PortFlair.read("field_port"), station_block)
##     f.build()
##     for s in f.solids(): ...                 # [Transform3D, size], town frame
##     f.commit(parent, mats, lamp_scale)       # the look

const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const BlockLetters := preload("res://src/systems/look/block_letters.gd")
const CellBlock := preload("res://src/systems/planets/cell_block.gd")
const DIR := "res://content/look/ports/%s.json"
const MAX_DEPTH := 5            ## kits inside kits, at most

var cfg: Dictionary
var st: Dictionary              ## the town's station block
var frames: Dictionary          ## frame name -> Transform3D (frames_of)
var eggs: Array = []            ## { room, note, at: Vector3 } (tests, the PR's list)
var placed := {}                ## room id -> pieces stood (kits and shapes, counted once each)
var leaves := 0                 ## shapes drawn in all

var _rooms := {}                ## room id -> { finish -> PrimBatch }
var _target: Dictionary         ## the batches being filled (a room's, or a mover's)
var _movers: Array = []         ## { room, xf, spin, batches }
var _solids: Array = []         ## [Transform3D, Vector3 size]
var _room := ""
var _built := false
var _mats := {}                 ## finish name -> Material (commit)

static var _meshes := {}        ## shape key -> Mesh, kept (PrimBatch keys its triangles by the mesh's numbers)


## The look file `id` (content/look/ports/<id>.json), {} when there is none.
static func read(id: String) -> Dictionary:
	return {} if id == "" else CoreContent.read_json(DIR % id)


func _init(look: Dictionary, station: Dictionary) -> void:
	cfg = look
	st = station
	frames = frames_of(station)


# ------------------------------------------------------------------ frames

## Every room's frame in the town's, from the station block: +x is a, +z is b.
##   "pit"          the pit's middle at rock level (its floor is 6 m down), a east
##   "town"         the town dome's middle, a toward its gate
##   "dome:<id>"    a bulb's middle, a toward its gate, b across (as its fill is laid)
##   "hall:<id>"    the pit's middle, a out along that bulb's tunnel ("hall:town": the town's)
static func frames_of(station: Dictionary) -> Dictionary:
	var out := {}
	if station.is_empty():
		return out
	var pit: Dictionary = station.get("pit", {})
	var pc := _v3(pit.get("center", [0, 0, 0]))
	out["pit"] = Transform3D(Basis.IDENTITY, pc)
	out["town"] = _frame(_v3(station.get("center", [0, 0, 0])), Vector2.RIGHT)
	if not (station.get("hall", {}) as Dictionary).is_empty():
		out["hall:town"] = _frame(pc, Vector2.LEFT)
	for w: Dictionary in station.get("domes", []):
		var g: Array = w.get("gate", [1, 0])
		out["dome:" + str(w.id)] = _frame(_v3(w.center), Vector2(float(g[0]), float(g[1])))
		var hb: Dictionary = w.get("hall", {})
		if hb.has("dir"):
			out["hall:" + str(w.id)] = _frame(pc, Vector2(float(hb.dir[0]), float(hb.dir[1])))
	return out


static func _frame(c: Vector3, toward: Vector2) -> Transform3D:
	var x := Vector3(toward.x, 0, toward.y).normalized()
	return Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), c)


static func _v3(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


# ------------------------------------------------------------------ building

## Lays every room's pieces into batches (nothing is drawn yet). Safe to call twice.
func build() -> void:
	if _built:
		return
	_built = true
	for room: Dictionary in cfg.get("rooms", []):
		var fname := str(room.get("frame", ""))
		if not frames.has(fname):
			continue
		_room = str(room.id)
		_target = _rooms.get_or_add(_room, {})
		for p: Dictionary in room.get("pieces", []):
			_place(p, frames[fname], [], 0, str(room.get("frame", "")))
	# What turns is built last, each in its own frame.
	for mv: Dictionary in _movers:
		_room = str(mv.room)
		_target = mv.batches
		_emit(mv.p, Transform3D.IDENTITY, mv.chain, 0, "")
	_target = {}


## The solid pieces as boxes: [[Transform3D (its middle, town frame), size], ...].
func solids() -> Array:
	build()
	return _solids


func _place(p: Dictionary, parent: Transform3D, chain: Array, depth: int, frame_name: String) -> void:
	if p.has("skip"):
		return
	var spots := _spots(p, parent, frame_name)
	var pick: Array = p.get("pick", [])
	for i in spots.size():
		var xf: Transform3D = spots[i]
		var q := p
		if not pick.is_empty():
			q = p.duplicate()
			q["kit"] = str(pick[(i * 7 + int(p.get("scatter", {}).get("seed", 0))) % pick.size()])
		if depth == 0:
			placed[_room] = int(placed.get(_room, 0)) + 1
			if p.has("egg"):
				eggs.append({ "room": _room, "note": str(p.egg), "at": xf.origin })
		if q.has("spin") and depth == 0:
			_movers.append({ "room": _room, "xf": xf, "p": q, "chain": chain, "spin": q.spin, "batches": {} })
			continue
		_emit(q, xf, chain, depth, frame_name)


## Where piece `p` stands under `parent`: one transform a copy.
func _spots(p: Dictionary, parent: Transform3D, frame_name: String) -> Array:
	var at := _v3(p.get("at", [0, 0, 0]))
	var basis := Basis.IDENTITY
	if p.has("rot"):
		var r: Array = p.rot
		basis = Basis.from_euler(Vector3(deg_to_rad(float(r[0])), deg_to_rad(float(r[1])), deg_to_rad(float(r[2]))))
	elif p.has("yaw"):
		basis = Basis(Vector3.UP, deg_to_rad(float(p.yaw)))
	if p.has("scale"):
		var s = p.scale
		basis = basis * (Basis.from_scale(_v3(s)) if s is Array else Basis.from_scale(Vector3.ONE * float(s)))
	var base := Transform3D(basis, at)
	if p.has("cell"):
		var cx := _cell_xf(frame_name, p.cell)
		if cx == Transform3D():
			return []
		base = cx * base
	var out: Array = []
	if p.has("ring"):
		var ring: Dictionary = p.ring
		var r := float(ring.get("r", 10.0))
		var n := maxi(1, int(ring.get("count", 8)))
		var from := float(ring.get("from", 0.0))
		var to := float(ring.get("to", 360.0))
		for i in n:
			var deg := from + (to - from) * (float(i) + 0.5) / float(n)
			var skipped := false
			for sk: Array in ring.get("skip", []):
				var d := fposmod(deg, 360.0)
				var a0 := fposmod(float(sk[0]), 360.0)
				var a1 := fposmod(float(sk[1]), 360.0)
				if (a0 <= a1 and d >= a0 and d <= a1) or (a0 > a1 and (d >= a0 or d <= a1)):
					skipped = true
			if skipped:
				continue
			var th := deg_to_rad(deg)
			var inward := -Vector3(cos(th), 0, sin(th))
			out.append(parent * Transform3D(Basis(inward, Vector3.UP, inward.cross(Vector3.UP)), Vector3(cos(th) * r, 0, sin(th) * r)) * base)
	elif p.has("scatter"):
		var sc: Dictionary = p.scatter
		var rng := RandomNumberGenerator.new()
		rng.seed = int(sc.get("seed", 1))
		var area: Array = sc.get("area", [4, 4])
		var sr: Array = sc.get("scale", [1, 1])
		for i in int(sc.get("count", 4)):
			var off := Vector3(rng.randf_range(-0.5, 0.5) * float(area[0]), 0, rng.randf_range(-0.5, 0.5) * float(area[1]))
			var turn := Basis(Vector3.UP, rng.randf() * TAU) if bool(sc.get("turn", true)) else Basis.IDENTITY
			var k := rng.randf_range(float(sr[0]), float(sr[1]))
			out.append(parent * Transform3D(turn * basis * Basis.from_scale(Vector3.ONE * k), at + off))
	else:
		var rep: Dictionary = p.get("repeat", {})
		var step := _v3(rep.get("step", [0, 0, 0]))
		var step2 := _v3(rep.get("step2", [0, 0, 0]))
		for j in int(rep.get("count2", 1)):
			for i in int(rep.get("count", 1)):
				out.append(parent * Transform3D(basis, at + step * float(i) + step2 * float(j)))
	return out


## The frame of the prison cell nearest [degrees from the gate, tier] in the
## bulb `frame_name` ("dome:<id>"): its middle on its floor, +x out through its
## door, +z along the wall. Identity-zero when that bulb has no cells.
func _cell_xf(frame_name: String, cell: Array) -> Transform3D:
	for w: Dictionary in st.get("domes", []):
		if "dome:" + str(w.id) != frame_name or not w.has("cells"):
			continue
		var c: Dictionary = w.cells
		var radius := float(w.radius)
		var d := CellBlock.dims(c, radius)
		var want := fposmod(deg_to_rad(float(cell[0])), TAU)
		var tier := int(cell[1])
		var best: Dictionary = {}
		for cl: Dictionary in CellBlock.cells(c, radius):
			if int(cl.tier) == tier and (best.is_empty() or absf(float(cl.th) - want) < absf(float(best.th) - want)):
				best = cl
		if best.is_empty():
			return Transform3D()
		var th := float(best.th)
		var rho := float(d.rf) + float(c.get("depth", 4.4)) * 0.5
		var inward := -Vector3(cos(th), 0, sin(th))
		return Transform3D(Basis(inward, Vector3.UP, inward.cross(Vector3.UP)), Vector3(cos(th) * rho, float(d.h) * tier, sin(th) * rho))
	return Transform3D()


func _emit(p: Dictionary, xf: Transform3D, chain: Array, depth: int, frame_name: String) -> void:
	if p.has("kit"):
		var kit: Dictionary = cfg.get("kits", {}).get(str(p.kit), {})
		if kit.is_empty() or depth >= MAX_DEPTH:
			push_warning("PortFlair: no kit '%s' (room %s)" % [p.kit, _room])
			return
		var so = p.get("solid", kit.get("solid", null))
		if so is Array:
			var size := _v3(so)
			_solids.append([xf * Transform3D(Basis.IDENTITY, Vector3(0, size.y * 0.5, 0)), size])
		var inner := chain
		if p.has("swap"):
			inner = [p.swap] + chain
		for q: Dictionary in kit.get("pieces", []):
			_place(q, xf, inner, depth + 1, frame_name)
		return
	var fin := str(p.get("finish", "steel"))
	for sw: Dictionary in chain:
		fin = str(sw.get(fin, fin))
	if not _target.has(fin):
		_target[fin] = PrimBatch.new()
	var pb: PrimBatch = _target[fin]
	var s: Array = p.get("size", [1, 1, 1])
	leaves += 1
	match str(p.get("shape", "box")):
		"cyl":
			pb.add(_cyl(float(s[0]), float(s[1]), float(s[2]), int(p.get("seg", 10))), xf)
		"ball":
			pb.add(_ball(float(s[0]), float(s[1]) if s.size() > 1 else float(s[0]) * 2.0, bool(p.get("hemi", false)), int(p.get("seg", 10))), xf)
		"torus":
			pb.add(_torus(float(s[0]), float(s[1]), int(p.get("seg", 16))), xf)
		"text":
			for b: Array in BlockLetters.boxes(str(p.get("text", "")), float(p.get("h", 0.5)), float(p.get("depth", 0.03))):
				pb.add_box(b[0], xf * (b[1] as Transform3D))
		"rod":
			# A round bar from the piece's `at` to "to" (both in the frame it stands in).
			var d := _v3(p.get("to", [0, 1, 0])) - _v3(p.get("at", [0, 0, 0]))
			if d.length() > 0.001:
				var up := d.normalized()
				var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.BACK).normalized()
				var turn := Basis(side, up, side.cross(up))
				pb.add(_cyl(float(s[0]), float(s[0]), 1.0, int(p.get("seg", 6))),
					xf * Transform3D(turn * Basis.from_scale(Vector3(1, d.length(), 1)), d * 0.5))
		"string":
			# A string of lamps from `at` to "to", "count" of them, hanging "sag" in
			# the middle, on a cord in the "wire" finish.
			var d := _v3(p.get("to", [1, 0, 0])) - _v3(p.get("at", [0, 0, 0]))
			var n := maxi(2, int(p.get("count", 10)))
			var sag := float(p.get("sag", 0.6))
			var wire := str(p.get("wire", "black"))
			if not _target.has(wire):
				_target[wire] = PrimBatch.new()
			var bulb := float(p.get("bulb", 0.14))
			var was := Vector3.ZERO
			for i in n + 1:
				var t := float(i) / float(n)
				var q := d * t - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
				if i > 0:
					var seg := q - was
					(_target[wire] as PrimBatch).add_box(Vector3(0.025, 0.025, seg.length()),
						xf * Transform3D(Basis.looking_at(seg, Vector3.UP if absf(seg.normalized().y) < 0.99 else Vector3.RIGHT), (q + was) * 0.5))
				if i > 0 and i < n:
					pb.add_box(Vector3(bulb, bulb * 1.3, bulb), xf * Transform3D(Basis.IDENTITY, q - Vector3(0, bulb * 0.8, 0)))
				was = q
		_:
			pb.add_box(Vector3(float(s[0]), float(s[1]), float(s[2])), xf)
	if p.get("solid") is Array:
		_solids.append([xf, _v3(p.solid)])


static func _cyl(top: float, bottom: float, h: float, seg: int) -> Mesh:
	var key := "c%s_%s_%s_%d" % [top, bottom, h, seg]
	if not _meshes.has(key):
		var m := CylinderMesh.new()
		m.top_radius = top
		m.bottom_radius = bottom
		m.height = h
		m.radial_segments = seg
		m.rings = 1
		_meshes[key] = m
	return _meshes[key]


static func _ball(r: float, h: float, hemi: bool, seg: int) -> Mesh:
	var key := "s%s_%s_%s_%d" % [r, h, hemi, seg]
	if not _meshes.has(key):
		var m := SphereMesh.new()
		m.radius = r
		m.height = h
		m.is_hemisphere = hemi
		m.radial_segments = seg
		m.rings = maxi(3, seg / 2)
		_meshes[key] = m
	return _meshes[key]


static func _torus(r_in: float, r_out: float, seg: int) -> Mesh:
	var key := "t%s_%s_%d" % [r_in, r_out, seg]
	if not _meshes.has(key):
		var m := TorusMesh.new()
		m.inner_radius = r_in
		m.outer_radius = r_out
		m.rings = seg
		m.ring_segments = 8
		_meshes[key] = m
	return _meshes[key]


# ------------------------------------------------------------------ finishes

## The look file's finish `name` as a material: every kind is one the game has.
func mat(name: String, mats: LookMaterials) -> Material:
	if _mats.has(name):
		return _mats[name]
	var f: Dictionary = cfg.get("finishes", {}).get(name, {})
	if f.is_empty():
		push_warning("PortFlair: no finish '%s'" % name)
	var kind := str(f.get("kind", "flat"))
	var has_c := f.has("colour")
	var c := Color(str(f.get("colour", "#7a7c80")))
	var rough := float(f.get("rough", 0.8))
	var metal := float(f.get("metal", 0.0))
	var m: Material
	match kind:
		"painted":
			m = mats.painted(c, rough, metal)
		"planks":
			m = mats.wood(c, rough)
		"tin":
			m = mats.tin(c)
		"canvas":
			m = mats.canvas(c)
		"weave":
			m = mats.woven(c)
		"mottle":
			m = mats.mottled(c)
		"cloth":
			m = mats.cloth(c)
		"metal":
			m = mats.hull(-50.0, float(f.get("panel", 2.0)))
		"plate":
			m = ClubTextures.plate(c) if has_c else ClubTextures.plate()
		"rust":
			m = ClubTextures.rust(c, float(f.get("plate", 3.2))) if has_c else ClubTextures.rust()
		"brushed":
			m = ClubTextures.brushed(c) if has_c else ClubTextures.brushed()
		"panels":
			m = ClubTextures.panels(c, float(f.get("panel", 1.2))) if has_c else ClubTextures.panels()
		"grille":
			m = ClubTextures.grille(c) if has_c else ClubTextures.grille()
		"leather":
			m = ClubTextures.leather(c) if has_c else ClubTextures.leather()
		"velvet":
			m = ClubTextures.velvet(c) if has_c else ClubTextures.velvet()
		"boards":
			m = ClubTextures.wood(c) if has_c else ClubTextures.wood()
		"checker":
			m = ClubTextures.checker(c, Color(str(f.get("colour2", "#d8cbb0"))), float(f.get("size", 0.6)))
		"shopfloor":
			m = ClubTextures.shopfloor(c, float(f.get("plate", 2.0))) if has_c else ClubTextures.shopfloor()
		"concrete":
			m = ClubTextures.concrete(c, float(f.get("slab", 3.0))) if has_c else ClubTextures.concrete()
		"hazard":
			m = ClubTextures.hazard(c if has_c else Color("#e0b020"), Color(str(f.get("colour2", "#1c1a18"))), float(f.get("stripe", 0.25)))
		"grate":
			m = ClubTextures.grate(c) if has_c else ClubTextures.grate()
		"glow":
			m = ClubTextures.glow(c, float(f.get("energy", 2.0)))
		"haze":
			m = ClubTextures.beam(c, float(f.get("alpha", 0.1)))
		"glass":
			var g := StandardMaterial3D.new()
			g.albedo_color = Color(c.r, c.g, c.b, float(f.get("alpha", 0.25)))
			g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			g.cull_mode = BaseMaterial3D.CULL_DISABLED
			g.roughness = 0.1
			g.metallic = 0.2
			m = g
		"plain":                               # the colour as written, past the town's style
			var pm := StandardMaterial3D.new()
			pm.albedo_color = c
			pm.roughness = rough
			pm.metallic = metal
			m = pm
		_:
			m = mats.flat(c, rough, metal)
	_mats[name] = m
	return m


## The finish the port's floors wear: "floors" { "<bulb id>": finish } is a bulb's
## round floor, "boxes" { "<town box id, or its start>": finish } a floor the town
## laid as a box (the dug barracks' yard). "" when the file names none.
func floor_finish(dome_id: String) -> String:
	return str(cfg.get("floors", {}).get(dome_id, ""))


func box_finishes() -> Dictionary:
	return cfg.get("boxes", {})


static func _casts(kind: String) -> bool:
	return not (kind in ["glow", "haze", "glass"])


# ------------------------------------------------------------------ drawing

## Draws what build() laid: under `parent`, a node a room with one mesh a finish,
## the room's lights, and a node for each thing that turns. Returns the meshes made.
func commit(parent: Node3D, mats: LookMaterials, lamp_scale := 1.0) -> int:
	build()
	var made := 0
	var fade := float(cfg.get("fade_m", 30.0))
	var roots := {}
	for room: Dictionary in cfg.get("rooms", []):
		var id := str(room.id)
		if not _rooms.has(id) or roots.has(id):
			continue
		var root := Node3D.new()
		root.name = "Flair_" + id
		parent.add_child(root)
		roots[id] = root
		var see := float(room.get("see_m", cfg.get("see_m", 260.0)))
		made += _draw(root, _rooms[id], mats, see, fade)
		for l: Dictionary in room.get("lights", []):
			var lamp := OmniLight3D.new()
			lamp.light_color = Color(str(l.get("colour", "#ffcf8a")))
			lamp.light_energy = float(l.get("energy", 1.2)) * lamp_scale
			lamp.omni_range = float(l.get("range", 8.0))
			lamp.omni_attenuation = float(l.get("falloff", 0.8))
			lamp.shadow_enabled = false
			lamp.distance_fade_enabled = true
			lamp.distance_fade_begin = float(l.get("see_m", 110.0))
			lamp.distance_fade_length = 20.0
			lamp.position = (frames[str(room.frame)] as Transform3D) * _v3(l.at)
			root.add_child(lamp)
	for mv: Dictionary in _movers:
		var root: Node3D = roots.get(str(mv.room))
		if root == null:
			continue
		var node := Node3D.new()
		node.name = "Turns"
		node.transform = mv.xf
		root.add_child(node)
		made += _draw(node, mv.batches, mats, 160.0, fade)
		var sp: Dictionary = mv.spin
		var axis := _v3(sp.get("axis", [0, 1, 0])).normalized()
		var secs := maxf(float(sp.get("s", 6.0)), 0.2)
		var prop := "rotation:y" if absf(axis.y) > 0.9 else ("rotation:x" if absf(axis.x) > 0.9 else "rotation:z")
		var start := node.rotation
		var tw := node.create_tween().set_loops()
		tw.tween_property(node, prop, TAU, secs).as_relative()
		node.set_meta("flair_spin_from", start)
	return made


func _draw(root: Node3D, batches: Dictionary, mats: LookMaterials, see: float, fade: float) -> int:
	var made := 0
	for fin: String in batches:
		var pb: PrimBatch = batches[fin]
		if pb.is_empty():
			continue
		var mi := MeshInstance3D.new()
		mi.name = fin
		mi.mesh = pb.commit()
		mi.material_override = mat(fin, mats)
		var f: Dictionary = cfg.get("finishes", {}).get(fin, {})
		var casts := _casts(str(f.get("kind", "flat"))) and bool(f.get("shadow", true))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if casts else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = see
		mi.visibility_range_end_margin = fade
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		root.add_child(mi)
		made += 1
	return made


## Vertices laid in every batch (review: what the dressing costs).
func vertex_count() -> int:
	var n := 0
	for id: String in _rooms:
		for fin: String in _rooms[id]:
			n += (_rooms[id][fin] as PrimBatch).vertex_count()
	for mv: Dictionary in _movers:
		for fin: String in mv.batches:
			n += (mv.batches[fin] as PrimBatch).vertex_count()
	return n


## How many meshes commit() will make.
func mesh_count() -> int:
	build()
	var n := 0
	for id: String in _rooms:
		n += (_rooms[id] as Dictionary).size()
	for mv: Dictionary in _movers:
		n += (mv.batches as Dictionary).size()
	return n
