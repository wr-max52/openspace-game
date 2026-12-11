extends RefCounted
## The Red Heights' city pieces (docs/planets/red_heights/PLAN.md): what stands
## on the mountains of a city centre. Everything here is boxes and cylinders
## queued on the town building kit (town_buildings.gd: its windows, doors,
## parapets and antennas too), so a centre flushes as one mesh a material
## (kit.flush_merged) and no piece is a node of its own. Numbers and colours are
## in content/look/heights_city.json; nothing here makes a shader or a light.
##
##   dress_centre  blocks along every shelf of a centre's rock, backed onto the
##                 wall above (so a block's upper storeys look over the next
##                 street up, and a block one level tall has a roof plaza level
##                 with it), a lower row along the edge of a wide shelf,
##                 footbridges between neighbours, a rail round every shelf
##   shanty        the shanty belt round a centre's foot: rows of small shacks
##                 stacked a floor at a time, each floor shoved off the one
##                 under it and often its own colour, sheet roofs, tanks
##   tower         a tall tower (setbacks, a crown, a taper, a twin), lit window
##                 bays, a mast
##   deck          the skyway or a merge ramp: a slab along a line of points at
##                 their own heights, kerbs with a glow strip, piers to the ground
##
## Every piece has a plain `far` version (heights_city.json `far`): the same
## shapes with a lit strip a storey, no ledges, parapets, posts or doors. A
## centre is built as wedges (sector_of), a near and a far kit each, swapped by
## far_swap.
##
## Two looks: "stone" (the town's plaster, warm lamps) and "noir" (metal panel
## walls, neon signs and strips, pipes, tanks and vents). A noir centre can be
## a district, which is noir with its own numbers and pieces (look_of):
##   "works"   the city's works: stacks with a hot band, furnace mouths, ducts,
##             a pipe run round every shelf, pipe bridges between blocks
##   "market"  stalls under awnings at the doors and along every shelf's rail,
##             strings of lanterns, lit billboards, more footbridges

const DATA := "res://content/look/heights_city.json"
const TownBuildings := preload("res://src/systems/world/town_buildings.gd")
const Facade := preload("res://src/systems/world/heights_facade.gd")
const Chunks := preload("res://src/systems/world/heights_chunks.gd")
const Plans := preload("res://src/systems/world/heights_plans.gd")
const Works := preload("res://src/systems/world/heights_works.gd")
const Stone := preload("res://src/systems/world/heights_stone.gd")
const Signs := preload("res://src/systems/world/heights_signs.gd")
## How far in from a shelf's edge its rail stands.
const EDGE_M := 1.4

static var _data := {}
static var _glows := {}
static var _looks := {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		_data = d if d is Dictionary else {}
	return _data


## One glow a colour and energy, shared by every piece (the render rules' lamps).
static func glow(mats: LookMaterials, c: Color, energy: float) -> StandardMaterial3D:
	var key := "%s/%s" % [c.to_html(), energy]
	if not _glows.has(key) or not is_instance_valid(_glows[key]):
		var m := mats.glow(c)
		m.emission_energy_multiplier = energy
		_glows[key] = m
	return _glows[key]


## The first kit of a list (a material that hangs off the kit is the same on all).
static func kit_of(kits: Array):
	return kits[0]


## Whether `style` is noir or one of its districts.
static func is_noir(style: String) -> bool:
	return style != "stone"


## A noir style's numbers: heights_city.json `noir`, with its district's own
## (`districts.works`, `districts.market`) over them.
static func look_of(style: String) -> Dictionary:
	if not _looks.has(style):
		var d := data()
		var l: Dictionary = (d.noir as Dictionary).duplicate()
		l.merge((d.get("districts", {}) as Dictionary).get(style, {}), true)
		_looks[style] = l
	return _looks[style]


## 0 to 1, the same every run for the same three numbers.
static func _h(a: int, b: int, c: int) -> float:
	return float(absi(hash([a, b, c])) % 10007) / 10007.0


static func _noise(mats: LookMaterials) -> Texture2D:
	return mats.noise if "noise" in mats else null


# ---------------------------------------------------------------- paint

## Every kind of floor the city lays; each has a surface in heights_city.json
## `floors` (tests/test_heights_paint.gut.gd checks the table has them all).
const FLOORS := ["terrace", "wall_street", "avenue", "square", "shelf_stone", "shelf_noir", "shelf_works",
	"shelf_market", "plaza", "plaza_noir", "footbridge", "deck", "ramp", "way", "kerb", "pier", "pad", "pad_rim", "forecourt"]
## The surfaces a look can name besides the metal shader's finishes.
const PLASTERS := ["plaster", "paint", "stone", "flags", "slabs"]
const KINDS := ["plaster", "paint", "stone", "flags", "slabs", "paving", "wood", "enamel"]

static var _paints := {}
## The frame the pieces being queued stand in (a centre's rock): a wall's stone
## courses and its dirt band are laid in it, so they are level on a rock far
## round the ball. use_frame() sets it; every builder here does.
static var _frame := Transform3D.IDENTITY
static var _frame_key := ""


static func use_frame(frame: Transform3D) -> void:
	_frame = frame
	_frame_key = "%d" % hash([frame.origin.snappedf(0.01), frame.basis.get_euler().snappedf(0.0001)])


## Whether `spec` ([kind, colour, ...]) names a surface there is.
static func is_surface(spec) -> bool:
	if not (spec is Array) or (spec as Array).is_empty():
		return false
	var kind := str(spec[0])
	if kind not in KINDS and not SpaceStation.FINISHES.has(kind):
		return false
	return kind == "paving" or ((spec as Array).size() > 1 and Color.html_is_valid(str(spec[1])))


## A surface from the look, one material each, shared: [kind, colour, size].
##   plaster  the town's plaster, coloured through its style (the red rock)
##   paint    plaster in the colour as written
##   stone    dressed stone blocks in the colour as written (size: a block's length)
##   flags    flagstones in the colour as written (size: a slab)
##   slabs    plain square slabs in the colour as written (size: a slab)
##   paving   the town's own paving (size: a slab; no colour)
##   wood     the stalls' planks
##   enamel   painted metal (doors, shutters)
##   anything else: a finish of the metal shader we already compile
## `opt`: ground_y (where the wall meets its ground, in the frame: the dirt
## rises from there; none without it), band (a painted band's colour) and
## band_y (its height in the frame).
static func surface(mats: LookMaterials, spec: Array, opt := {}) -> Material:
	var kind := str(spec[0])
	var c := Color(str(spec[1])) if spec.size() > 1 and Color.html_is_valid(str(spec[1])) else Color("#c4a882")
	var size := float(spec[2]) if spec.size() > 2 else 0.0
	match kind:
		"paving":
			return mats.paving(size if size > 0.0 else 1.1)
		"wood":
			return mats.wood(c)
		"enamel":
			return StallTextures.painted(c, 0.6, 0.3)
	if kind in PLASTERS:
		return _plaster(mats, kind, c, size, opt)
	return _metal(mats, kind, c)


static func _plaster(mats: LookMaterials, kind: String, c: Color, size: float, opt: Dictionary) -> Material:
	var gy := float(opt.get("ground_y", -1.0e7))
	var band_y := float(opt.get("band_y", -1000.0))
	var band: Color = opt.get("band", LookMaterials.CLOTH_TEAL)
	var key := "%s/%s/%s/%s/%s/%s/%s/%d" % [kind, c.to_html(), size, gy, band_y, band.to_html(), _frame_key, mats.get_instance_id()]
	if _paints.has(key) and is_instance_valid(_paints[key]):
		return _paints[key]
	# The town's own plaster (its style's dirt, drift and finish), then ours over it.
	var base: Material = mats.plaster(gy, band_y, band, c)
	var m: Material = base
	if base is ShaderMaterial and (base as ShaderMaterial).shader == LookMaterials.PLASTER:
		var sm: ShaderMaterial = base.duplicate()
		sm.set_shader_parameter("local_from_world", Projection(_frame.affine_inverse()))
		if kind != "plaster":
			sm.set_shader_parameter("plaster", c)
			sm.set_shader_parameter("band_color", band)
		if gy < -1.0e6:
			sm.set_shader_parameter("dirt_height", 0.0)
		match kind:
			"stone":
				sm.set_shader_parameter("stone", 1.0)
				sm.set_shader_parameter("block_size", Vector2(size if size > 0.0 else 1.1, (size if size > 0.0 else 1.1) * 0.42))
				sm.set_shader_parameter("mortar_color", c.darkened(0.5))
			"flags", "slabs":
				sm.set_shader_parameter("stone", 1.0 if kind == "flags" else 0.0)
				sm.set_shader_parameter("tile_size", size if size > 0.0 else 1.1)
				sm.set_shader_parameter("dirt_height", 0.0)
				sm.set_shader_parameter("mortar_color", c.darkened(0.55))
				sm.set_shader_parameter("metallic_amount", 0.0)
		m = sm
	_paints[key] = m
	return m


## A finish of the metal shader in `c`. The room finishes (tile, plate, rubber,
## pavers...) take the colour as their tint; the ship's own (hull, wall, deck,
## trim) take it as their metal's colour, which RanchHouse.finish leaves grey.
static func _metal(mats: LookMaterials, name: String, c: Color) -> Material:
	var key := "metal/%s/%s" % [name, c.to_html()]
	if _paints.has(key) and is_instance_valid(_paints[key]):
		return _paints[key]
	var sm := ShaderMaterial.new()
	sm.shader = RanchHouse.SHADER
	sm.set_shader_parameter("finish", int(SpaceStation.FINISHES.get(name, 3)))
	sm.set_shader_parameter("tint", c)
	sm.set_shader_parameter("hull_color", c)
	sm.set_shader_parameter("wall_color", c)
	sm.set_shader_parameter("deck_color", c)
	sm.set_shader_parameter("trim_color", c if name == "trim" else c.darkened(0.35))
	sm.set_shader_parameter("room_n", 0.0)
	var noise := _noise(mats)
	if noise != null:
		sm.set_shader_parameter("noise_tex", noise)
	_paints[key] = sm
	return sm


## How many materials the city's paint has made (a cap in the test).
static func paint_count() -> int:
	return _paints.size()


## A kind of floor's surface (heights_city.json `floors`).
static func floor_mat(mats: LookMaterials, kind: String) -> Material:
	var fl: Dictionary = data().get("floors", {})
	var spec = fl.get(kind, ["paving", "", 1.1])
	var m := surface(mats, spec if spec is Array else ["paving", "", 1.1])
	_lies_flat[m.get_instance_id()] = true
	return m


## What lies flat on something bigger (a street's paving, a roof's finish, a
## ledge) throws no shadow of its own: the block or the rock under it does.
## Turns the shadow pass off for those meshes under `root`; how many.
static var _lies_flat := {}
static func flat_shadows_off(root: Node3D) -> int:
	var off := 0
	for ch in root.find_children("*", "GeometryInstance3D", true, false):
		var gi := ch as GeometryInstance3D
		var m: Material = gi.material_override
		if m != null and _lies_flat.has(m.get_instance_id()):
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			off += 1
	return off


## A shelf street's floor by the look of its centre.
static func shelf_floor(style: String) -> String:
	if not is_noir(style):
		return "shelf_stone"
	return "shelf_%s" % style if (data().get("floors", {}) as Dictionary).has("shelf_%s" % style) else "shelf_noir"


## The walls of a look: stone's, or a noir look's with its district's over them.
static func walls_of(style: String) -> Array:
	return look_of(style).walls if is_noir(style) else data().stone.walls


## A block's wall: one of its look's walls by turn.
static func wall_mat(mats: LookMaterials, style: String, i: int) -> Material:
	var ws := walls_of(style)
	return surface(mats, ws[absi(i) % ws.size()])


## A part of a block in its look's own finish (`base`: its ground floor,
## `roof`, `accent`: the band over the ground floor); null where the look has
## none.
static func part_mat(mats: LookMaterials, style: String, part: String) -> Material:
	var lk: Dictionary = look_of(style) if is_noir(style) else data().stone
	var spec = lk.get(part)
	if not (spec is Array):
		return null
	var m := surface(mats, spec)
	if part != "base":
		_lies_flat[m.get_instance_id()] = true
	return m


## A shack's wall: painted plaster or scrap metal, by turn (shanty.walls); the
## dirt rises from the valley floor it stands on.
static func shanty_mat(mats: LookMaterials, i: int) -> Material:
	var ws: Array = data().shanty.walls
	# (No dirt band: a shack stands on its own ground, anywhere from the rock's
	# foot down the slope, and one material is every shack's.)
	return surface(mats, ws[absi(i) % ws.size()])


## [plaster or a metal finish, colour] as a material (one each, shared).
static func _finish(mats: LookMaterials, w: Array) -> Material:
	return surface(mats, w)


static func trim_mat(kit, mats: LookMaterials, style: String) -> Material:
	if is_noir(style):
		return surface(mats, look_of(style).trim)
	return kit.trim


static func neon(mats: LookMaterials, i: int, style := "noir") -> StandardMaterial3D:
	var d := look_of(style)
	var ns: Array = d.neons
	return glow(mats, Color(str(ns[absi(i) % ns.size()])), float(d.neon_energy))


# ---------------------------------------------------------------- the facade palette

static var _pals := {}


static func _flat(m: Material) -> Material:
	_lies_flat[m.get_instance_id()] = true
	return m


## A look's facade palette (heights_city.json `facade`, HeightsFacade): its
## numbers and one shared material a colour, made once a session. Stone's
## trims, shutters and letters stand in where a noir look has none. Everything
## in it lies on a body bigger than itself, so none throws a shadow of its own.
static func facade_pal(kit, mats: LookMaterials, style: String) -> Dictionary:
	var key := "%s/%d/%d" % [style, mats.get_instance_id(), kit.metal.get_instance_id()]
	if _pals.has(key) and is_instance_valid((_pals[key] as Dictionary).glass):
		return _pals[key]
	var fd: Dictionary = data().get("facade", {})
	var noir := is_noir(style)
	var st: Dictionary = fd.get("stone", {})
	var f: Dictionary = (fd.get("noir", {}) as Dictionary).duplicate() if noir else st.duplicate()
	if noir:
		f.merge((fd.get("districts", {}) as Dictionary).get(style, {}), true)
	for k in ["trims", "shutters", "letters", "awnings", "cloth", "boards", "bulbs"]:
		if not f.has(k):
			f[k] = st.get(k)
	var trims: Array = []
	for t in f.trims:
		trims.append(_flat(surface(mats, t)))
	var shutters: Array = []
	for t in f.shutters:
		shutters.append(_flat(surface(mats, t)))
	var boards: Array = []
	for t in f.boards:
		boards.append(_flat(surface(mats, t)))
	# (A cloth is dyed cloth by its colour, or a surface: the market's banners
	# are its awnings' paint, one material for both.)
	var cloth: Array = []
	for c in f.cloth:
		cloth.append(_flat(surface(mats, c) if c is Array else mats.cloth(Color(str(c)))))
	var bulbs: Array = []
	for c in f.bulbs:
		bulbs.append(glow(mats, Color(str(c)), float(f.get("bulb_energy", 2.6))))
	var neons: Array = []
	if noir:
		for k in (look_of(style).neons as Array).size():
			neons.append(neon(mats, k, style))
	var p := {
		"f": f, "line": fd.get("line", {}), "tower": fd.get("tower", {}), "home": fd.get("home", {}), "shack": fd.get("shack", {}),
		"trims": trims if not noir else [trim_mat(kit, mats, style)], "shutters": shutters, "boards": boards, "cloth": cloth,
		"bulbs": bulbs, "neons": neons, "awnings": f.awnings,
		"letters": _flat(surface(mats, f.letters)),
		"glass": _flat(mats.flat(Color(str(f.get("glass", "#1d2428"))), 0.15, 0.6)),
		"plant": _flat(mats.flat(Color(str(f.get("plant", "#5f7a3c"))), 0.95)),
		"metal": kit.metal, "trim": trim_mat(kit, mats, style),
	}
	_pals[key] = p
	return p


## How high a rock stands at `p` (in its own frame): the top of the highest
## shelf over that spot, 0 off its foot.
static func rock_height(plan: Dictionary, p: Vector2) -> float:
	return RockMountain.height_at(plan, p)


## `keep`'s circles binned by where they are (a centre under a road in the air
## has hundreds, and every block and shack asks): { cell, bins: { Vector2i: [circle] },
## wide: [the big ones, asked every time], all }. in_keep and the shanty take
## this in place of the plain list.
static func keep_bins(keep: Array, cell := 24.0) -> Dictionary:
	var bins := {}
	var wide: Array = []
	for kc in keep:
		var r := float(kc[1])
		if r > cell * 2.0:
			wide.append(kc)
			continue
		var c: Vector2 = kc[0]
		for ix in range(floori((c.x - r) / cell), floori((c.x + r) / cell) + 1):
			for iz in range(floori((c.y - r) / cell), floori((c.y + r) / cell) + 1):
				var key := Vector2i(ix, iz)
				if not bins.has(key):
					bins[key] = []
				(bins[key] as Array).append(kc)
	return { "cell": cell, "bins": bins, "wide": wide, "all": keep }


## The lists of `keep`'s circles (a plain list, or keep_bins's) that can reach a
## thing within `reach` of `p`.
static func keep_lists(keep, p: Vector2, reach: float) -> Array:
	if keep is Array:
		return [keep]
	var cell := float(keep.cell)
	var bins: Dictionary = keep.bins
	var out: Array = [keep.wide]
	for ix in range(floori((p.x - reach) / cell), floori((p.x + reach) / cell) + 1):
		for iz in range(floori((p.y - reach) / cell), floori((p.y + reach) / cell) + 1):
			var list = bins.get(Vector2i(ix, iz))
			if list != null:
				out.append(list)
	return out


## Is a box (middle `p` in the rock's frame, turned `a` round, `half` its half
## sizes along and across that turn, its top at `top`) in one of `keep`'s
## circles (a plain list, or keep_bins's)? A circle is [Vector2, radius]
## (nothing stands there) or [Vector2, radius, y] (only what stays under y
## does). `ceiled`: only the second kind.
static func in_keep(keep, p: Vector2, a: float, half: Vector2, top: float, ceiled := false) -> bool:
	for list: Array in keep_lists(keep, p, half.length()):
		for kc in list:
			var has_y := (kc as Array).size() > 2
			if (ceiled and not has_y) or (has_y and top < float(kc[2])):
				continue
			var d := ((kc[0] as Vector2) - p).rotated(-a)
			if Vector2(maxf(absf(d.x) - half.x, 0.0), maxf(absf(d.y) - half.y, 0.0)).length_squared() < float(kc[1]) * float(kc[1]):
				return true
	return false


static func _in_ways(arcs: Array, a: float, margin: float) -> bool:
	for arc in arcs:
		if absf(angle_difference(float(arc[0]), a)) < float(arc[1]) + margin:
			return true
	return false


# ---------------------------------------------------------------- a block

## One city block in frame `at` (its base on the origin, +X its street side),
## `lx` deep and `lz` wide. `plaza`: its roof is a paved plaza with a rail, level
## with the street behind it (no parapet, nothing on the roof). `room` (issue
## #1252, HeightsPlans.room_for): a plan stands in a corner of its ground floor,
## so only its body over that floor is built and collided with here, and the
## caller builds the rest (HeightsPlans.build). `signs` (issue #1263,
## HeightsSigns: { way, b, open, across, lane, kind, walls }): its signs are
## its bustle's, near and far, in place of the scheme's own; it is given back
## `plan` (what it carries) and `n` (how many).
static func block(kit, mats: LookMaterials, at: Transform3D, lx: float, lz: float, h: float,
		style: String, i: int, plaza := false, far := false, room := {}, signs := {}) -> void:
	var d := data()
	var fl := float(d.floor_m)
	var noir := is_noir(style)
	var nr := look_of(style)
	var wall := wall_mat(mats, style, i)
	var trim := trim_mat(kit, mats, style)
	kit._xf = at
	var base := part_mat(mats, style, "base")
	# Issue #1257: a works block's own ground floor (HeightsWorks): {} for every other look.
	var wk: Dictionary = Works.plan(nr, lx, lz, h, fl, i, plaza) if noir and not far and room.is_empty() else {}
	# Issue #1256: a stone block's recipe (HeightsStone): its ground floor, its
	# uppers and its roof. {}: not a stone block, or one with a plan's room in it.
	var sp := {}
	if not far and not noir and room.is_empty():
		sp = Stone.block_plan(i, lx, lz, h, fl, plaza, base != null and h > fl * 2.0)
	if far:
		kit.part(kit.box(lx, h, lz), wall, Vector3(0, h * 0.5, 0))
	elif wk.has("bay"):
		Works.body(kit, at, wk, base if base != null else wall, wall, lx, lz, h, fl)
	elif not room.is_empty():
		kit.part(kit.box(lx, h - fl, lz), wall, Vector3(0, fl + (h - fl) * 0.5, 0))
		kit.add_collider(at * Transform3D(Basis.IDENTITY, Vector3(0, fl + (h - fl) * 0.5, 0)), Vector3(lx, h - fl, lz))
	elif Stone.opens(sp):
		# An arcade or a gateway: the upper block, and the ground floor in pieces.
		Stone.body(kit, sp, lx, lz, h, fl, base, wall, floor_mat(mats, shelf_floor(style)))
	elif base != null and h > fl * 2.0:
		# The ground floor in its own finish: the body in two boxes, one on the
		# other (the same faces as one box, so nothing new shares a plane), and
		# one collider for both.
		kit.part(kit.box(lx, fl, lz), base, Vector3(0, fl * 0.5, 0))
		kit.part(kit.box(lx, h - fl, lz), wall, Vector3(0, fl + (h - fl) * 0.5, 0))
		kit.add_collider(at * Transform3D(Basis.IDENTITY, Vector3(0, h * 0.5, 0)), Vector3(lx, h, lz))
	else:
		kit.solid_part(kit.box(lx, h, lz), wall, Vector3(0, h * 0.5, 0))
	if far:
		# The far version: the body, a lit strip a storey, a noir block's blade sign.
		var lit: Mesh = kit.box(0.06, 0.8, snappedf(lz * 0.72, 0.5))
		var st := 0
		while st * fl + 1.6 < h - 0.6:
			if _h(i, st, 12) > 0.2:
				kit.part(lit, kit.window_glow, Vector3(lx * 0.5 + 0.03, st * fl + 1.6, 0))
			st += 1
		if noir and signs.is_empty() and _h(i, 5, 0) < float(nr.sign_share):
			var fh := snappedf(clampf(3.0 + _h(i, 6, 0) * 6.0, 3.0, maxf(3.0, h - 5.0)), 0.5)
			var fz := lz * 0.5 - 0.7 if _h(i, 7, 0) < 0.5 else -lz * 0.5 + 0.7
			kit.part(kit.box(0.25, fh, 0.9), neon(mats, i, style), Vector3(lx * 0.5 + 0.6, 3.4 + fh * 0.5, fz))
		if noir:
			var fs := Facade.scheme(facade_pal(kit, mats, style), i)
			if fs.runner and h > 6.0 and not Facade.off:
				for e in [-1.0, 1.0]:
					kit.part(kit.box(0.1, h - 3.4, 0.1), fs.neon, Vector3(lx * 0.5 + 0.05, 3.4 + (h - 3.4) * 0.5, e * (lz * 0.5 + 0.05)))
			_district_block(kit, mats, nr, style, lx, lz, h, i, plaza, true, 0.0)
		if not signs.is_empty():
			_block_signs(kit, mats, style, i, lx, lz, h, clampf(-lz * 0.18, -lz * 0.5 + 1.0, 0.0), wall, signs,
				{ "noir": noir, "plaza": plaza, "stack": nr.has("stack_share") and not plaza and _h(i, 20, 0) < float(nr.stack_share) }, true)
		return
	var every := maxi(1, int(d.block.ledge_floors))
	var accent := part_mat(mats, style, "accent")
	var f := every
	while f * fl < h - 1.0:
		# (The ledge over the ground floor is the look's accent, where it has one.)
		kit.part(kit.box(lx + 0.4, 0.22, lz + 0.4), accent if f == every and accent != null else (trim if noir else wall), Vector3(0, f * fl, 0))
		f += every
	var roof := part_mat(mats, style, "roof")
	if plaza:
		kit.part(kit.box(lx + 2.4, 0.14, lz), floor_mat(mats, "plaza_noir" if noir else "plaza"), Vector3(-1.0, h + 0.07, 0))
		kit.part(kit.box(0.08, 0.08, lz), kit.metal, Vector3(lx * 0.5 - 0.1, h + 1.0, 0))
		for s in [-1.0, 0.0, 1.0]:
			kit.part(kit.box(0.08, 1.0, 0.08), kit.metal, Vector3(lx * 0.5 - 0.1, h + 0.5, s * (lz * 0.5 - 0.1)))
	else:
		kit.parapet(lx + 0.2, lz + 0.2, h, 0.6, wall)
		if roof != null:
			# The roof's own finish, inside the parapet, 5 cm over the body's top.
			kit.part(kit.box(lx - 0.5, 0.05, lz - 0.5), roof, Vector3(0, h + 0.025, 0))
		if str(sp.get("roof", "")) != "stair_hut":         # (a stair hut stands in the plant box's corner)
			kit.part(kit.box(1.8, 1.3, 1.5), trim, Vector3(-lx * 0.22, h + 0.65, lz * 0.22))
		if _h(i, 1, 0) < 0.4:
			kit.antennas(Vector3(-lx * 0.25, h, -lz * 0.2), 3.5 + _h(i, 2, 0) * 2.5, PI * 0.5)
	var dz := clampf(-lz * 0.18, -lz * 0.5 + 1.0, 0.0)
	if not room.is_empty():
		dz = -float(room.s) * float(room.len) * 0.5        # its own door: on the ground floor it has left
	var gx := lx * 0.5 - float(sp.get("set_back", 0.0))    # the ground floor's own face (an arcade's is set back)
	if not wk.is_empty():
		dz = float(wk.dz)                                  # its own doors (HeightsWorks.dress)
	elif sp.is_empty() or str(sp.ground) == "arcade" or str(sp.ground) == "shrine":
		kit.door(TownBuildings.on_wall(gx - 0.02, 0, dz), 1.15)
	# The design pass (HeightsFacade): cornice, pilasters, a shop and its sign,
	# runners, ribs, a fire escape, banners, the roof's piece. Then every window
	# slot: the lit pane, and round it sills, shutters, a balcony or a unit.
	var pal := facade_pal(kit, mats, style)
	var fs := Facade.scheme(pal, i)
	var signed := noir and _h(i, 5, 0) < float(nr.sign_share)
	var wc: Dictionary = works_paints(kit, mats, nr, style, i, base if base != null else wall, accent) if not wk.is_empty() else {}
	var blade_z := 0.0
	if signed:
		blade_z = lz * 0.5 - 0.7 if _h(i, 7, 0) < 0.5 else -lz * 0.5 + 0.7
	var busy := nr.has("billboard_share") and h >= float(nr.billboard_min_h) and _h(i, 25, 0) < float(nr.billboard_share)
	var stack := nr.has("stack_share") and not plaza and _h(i, 20, 0) < float(nr.stack_share)
	var pane: Mesh = kit.box(0.06, 0.8, 1.3)
	var pane_end: Mesh = kit.box(1.3, 0.8, 0.06)
	var mull_v: Mesh = kit.box(0.03, 0.8, 0.05)
	var n := maxi(1, int(lz / 3.6))
	var sc := {}
	if not sp.is_empty():
		sc = Chunks.paints(pal, i, wall, door_mat(kit, i))
		Stone.scheme(fs, sp)
		Stone.dress(kit, sc, sp, lx, lz, h)
	if not signs.is_empty():
		# Issue #1263: its signs are its bustle's chunks, not the scheme's shares.
		signed = false
		for sk in ["blade", "banner", "glyph", "roof_sign"]:
			fs[sk] = false
		fs["sign_off"] = true
		var vent := 0.0
		if noir and h > fl * 3.0 and _h(i, 11, 0) < float(nr.get("vent_share", 0.0)):
			vent = 1.0 if _h(i, 12, 0) < 0.5 else -1.0
		blade_z = Signs.blade_z(_block_signs(kit, mats, style, i, lx, lz, h, dz, wall, signs,
			{ "noir": noir, "plaza": plaza, "stack": stack, "rib": noir and bool(fs.rib), "vent": vent, "n": n }, false))
	var door_clear := float(sp.get("door_clear", 1.7))
	var escape_col := Facade.block_front(kit, pal, fs, lx, lz, h, fl, dz, n, noir, plaza, blade_z, busy, stack,
		noir and nr.has("awning_share"), 0.0 if room.is_empty() else float(room.s))
	var storey := 0
	while storey * fl + 1.6 < h - 0.6:
		var wy := storey * fl + 1.6
		for j in n:
			var z := (float(j) + 0.5) / float(n) * lz - lz * 0.5
			if storey == 0 and (absf(z - dz) < door_clear or not wk.is_empty() or absf(z - float(sp.get("keep_z", INF))) < float(sp.get("keep_half", 0.0))):
				continue                                   # the door (a shop front, a gate), a shrine beside it
			if not sp.is_empty() and Stone.upper(kit, sc, fs, sp, lx * 0.5, wy, z, storey, j):
				continue                                   # a bay window stands in this slot
			var wx := gx if storey == 0 else lx * 0.5
			var lit := _h(i, storey * 16 + j, 3) >= 0.28
			if lit:
				kit.part(pane, kit.window_glow, Vector3(wx + 0.03, wy, z))
				# (Its glazing bars stand on the pane, back to back with it.)
				if not noir and not Facade.off:
					kit.part(mull_v, fs.trim, Vector3(wx + 0.075, wy, z))
			Facade.window(kit, pal, fs, wx, wy, z, lit, storey, j, noir, escape_col)
			if storey > 0 and j != escape_col and not wk.is_empty():
				Works.window(kit, wc, wk, lx * 0.5, wy, z, storey, j)
		for s in [-1.0, 1.0]:
			if storey == 0 and not room.is_empty() and s == float(room.s):
				continue                                   # that end wall is the room's open front
			if _h(i, storey * 2 + int(s), 4) < 0.6:
				var ex := lx * (0.2 if storey % 2 == 0 and (storey > 0 or gx == lx * 0.5) else -0.2)   # (behind an arcade)
				kit.part(pane_end, kit.window_glow, Vector3(ex, wy, s * (lz * 0.5 + 0.03)))
				if not noir and not Facade.off:
					kit.part(kit.box(1.62, 0.08, 0.16), fs.trim, Vector3(ex, wy - 0.47, s * (lz * 0.5 + 0.08)))
		storey += 1
	if not noir:
		return
	if signed:
		# A blade sign off the front and a strip over the door.
		var sh := snappedf(clampf(3.0 + _h(i, 6, 0) * 6.0, 3.0, maxf(3.0, h - 5.0)), 0.5)
		var sz := blade_z
		kit.part(kit.box(0.25, sh, 0.9), neon(mats, i, style), Vector3(lx * 0.5 + 0.6, 3.4 + sh * 0.5, sz))
		for by in [3.6, 3.2 + sh]:
			kit.part(kit.box(0.6, 0.08, 0.08), kit.metal, Vector3(lx * 0.5 + 0.3, by, sz))
		if wk.is_empty():
			kit.part(kit.box(0.12, 0.45, minf(lz * 0.5, 4.0)), neon(mats, i + 1, style), Vector3(lx * 0.5 + 0.08, 2.95, dz))
	if _h(i, 8, 0) < float(nr.pipe_share):
		var side := 1.0 if _h(i, 9, 0) < 0.5 else -1.0
		kit.part(kit.cyl(0.22, 0.22, h - 0.6, 8), kit.metal, Vector3(-lx * 0.3, (h - 0.6) * 0.5, side * (lz * 0.5 + 0.26)))
		kit.part(kit.cyl(0.16, 0.16, h * 0.6, 8), kit.metal, Vector3(-lx * 0.3 + 0.6, h * 0.3, side * (lz * 0.5 + 0.2)))
	if not plaza and _h(i, 10, 0) < float(nr.tank_share):
		kit.part(kit.cyl(1.2, 1.2, 2.2, 10), trim, Vector3(lx * 0.2, h + 1.7, -lz * 0.2))
		kit.part(kit.box(2.0, 0.6, 2.0), kit.metal, Vector3(lx * 0.2, h + 0.3, -lz * 0.2))
	# A vent on an end wall, under a window line: a housing and its grille.
	if h > fl * 3.0 and _h(i, 11, 0) < float(nr.get("vent_share", 0.0)):
		var vs := 1.0 if _h(i, 12, 0) < 0.5 else -1.0
		var vy := fl * float(1 + int(_h(i, 13, 0) * 2.0)) + 0.75
		kit.part(kit.box(1.4, 1.0, 0.6), trim, Vector3(lx * 0.1, vy, vs * (lz * 0.5 + 0.3)))
		kit.part(kit.box(1.0, 0.6, 0.06), kit.metal, Vector3(lx * 0.1, vy, vs * (lz * 0.5 + 0.63)))
	_district_block(kit, mats, nr, style, lx, lz, h, i, plaza, false, dz)
	if not wk.is_empty():
		Works.dress(kit, wc, wk, lx, lz, h, fl, not (fs.roof_sign and not plaza and not stack and lz >= 7.0))


## Issue #1257: what a works block's chunks are painted with (HeightsWorks): the
## look's palette (Chunks.paints, its wall being the ground floor's plate) and
## four paints of the block's own by name, all materials the works has already:
## the ledge's hazard stripes, the base plate, the furnace's glow, the stack's
## lit band (and the footbridges' deck for a bay's floor).
static func works_paints(kit, mats: LookMaterials, nr: Dictionary, style: String, i: int, base: Material, accent: Material) -> Dictionary:
	var c := Chunks.paints(facade_pal(kit, mats, style), i, base, kit.metal)
	c["own"] = { "hazard": accent if accent != null else trim_mat(kit, mats, style), "base": base,
		"hot": glow(mats, Color(str(nr.get("furnace", "#ff5a1a"))), float(nr.get("furnace_energy", 3.0))),
		"band": neon(mats, i + 2, style), "deck": floor_mat(mats, "footbridge") }
	return c


## Issue #1263: a block's signs by its bustle (`signs`, as block takes it; `o`:
## what else HeightsSigns.block_plan asks of the block), planned and hung in
## the kit's frame in the look's own materials. `far`: only what reads far off.
## The plan, also left in `signs` (`plan`, `n`).
static func _block_signs(kit, mats: LookMaterials, style: String, i: int, lx: float, lz: float, h: float, dz: float,
		wall: Material, signs: Dictionary, o: Dictionary, far: bool) -> Array:
	var way := str(signs.get("way", style))
	for key in ["open", "across", "lane"]:
		o[key] = float(signs.get(key, 0.0))
	var plan := Signs.block_plan(way, i, lx, lz, h, dz, float(signs.get("b", 0.0)), o)
	signs["plan"] = plan
	signs["n"] = plan.size()
	if plan.is_empty():
		return plan
	var pal := facade_pal(kit, mats, style)
	var walls: Array = signs.get("walls", [])
	if walls.is_empty():
		walls = [wall_mat(mats, style, i + 3), wall_mat(mats, style, i + 5)]
	var c := Chunks.paints(pal, i, wall, pal.trim)
	c["x"] = Signs.paint_x(kit, pal, way, int(signs.get("kind", Signs.kind_of(i))), walls)
	Signs.hang(kit, c, plan, lx, lz, h, far)
	return plan


## What a district adds to a block (`nr`: look_of its style): see the top of
## this file. `far`: only what reads from far off (a stack, a furnace's glow, a
## billboard). No face of these lies in a window pane's or a wall's plane
## (docs/RENDER_RULES.md 7b): each stands a few cm prouder or is tilted.
static func _district_block(kit, mats: LookMaterials, nr: Dictionary, style: String, lx: float, lz: float, h: float,
		i: int, plaza: bool, far: bool, dz: float) -> void:
	var trim := trim_mat(kit, mats, style)
	# --- the works
	if nr.has("stack_share") and not plaza and _h(i, 20, 0) < float(nr.stack_share):
		var sw := snappedf(lerpf(float(nr.stack_w[0]), float(nr.stack_w[1]), _h(i, 21, 0)), 0.2)
		var sh := snappedf(lerpf(float(nr.stack_h[0]), float(nr.stack_h[1]), _h(i, 22, 0)), 0.5)
		var sp := Vector3(lx * 0.22, h, lz * 0.24)
		kit.part(kit.box(sw, sh, sw), trim, sp + Vector3(0, sh * 0.5, 0))
		kit.part(kit.box(sw + 0.12, 0.4, sw + 0.12), neon(mats, i + 2, style), sp + Vector3(0, snappedf(sh * 0.82, 0.1), 0))
		if not far:
			# (The lip stands 10 cm over the stack's top, never level with it.)
			kit.part(kit.box(sw + 0.4, 0.5, sw + 0.4), kit.metal, sp + Vector3(0, sh - 0.15, 0))
			kit.part(kit.box(sw + 0.3, 0.3, sw + 0.3), kit.metal, sp + Vector3(0, snappedf(sh * 0.45, 0.1), 0))
	if nr.has("furnace_share") and _h(i, 23, 0) < float(nr.furnace_share):
		# A furnace mouth at the street, on the far side of the door: a low hot slot under a hood.
		var fw := snappedf(minf(lz * 0.32, 3.4), 0.2)
		var fz := lz * 0.5 - fw * 0.5 - 0.6
		kit.part(kit.box(0.1, 1.1, fw), glow(mats, Color(str(nr.furnace)), float(nr.furnace_energy)), Vector3(lx * 0.5 + 0.05, 0.85, fz))
		if not far:
			kit.part(kit.box(0.5, 0.25, fw + 0.4), trim, Vector3(lx * 0.5 + 0.25, 1.55, fz))
	if not far and nr.has("duct_share") and not plaza and _h(i, 24, 0) < float(nr.duct_share):
		kit.part(kit.box(lx * 0.7, 0.5, 0.56), kit.metal, Vector3(-lx * 0.05, h + 0.25, 0))
	# --- the market
	if nr.has("billboard_share") and h >= float(nr.billboard_min_h) and _h(i, 25, 0) < float(nr.billboard_share):
		var bh := snappedf(3.0 + _h(i, 26, 0) * 2.4, 0.2)
		var bw := snappedf(minf(lz * 0.6, 4.0 + _h(i, 27, 0) * 3.0), 0.2)
		var by := snappedf(h * lerpf(0.55, 0.8, _h(i, 28, 0)), 0.1) + 0.13
		kit.part(kit.box(0.18, bh, bw), neon(mats, i + 3, style), Vector3(lx * 0.5 + 0.25, by, 0))
		if not far:
			kit.part(kit.box(0.12, bh + 0.5, bw + 0.5), trim, Vector3(lx * 0.5 + 0.1, by, 0))
	if far:
		return
	if nr.has("awning_share") and _h(i, 29, 0) < float(nr.awning_share):
		# An awning over the front, a stall under it beside the door, a lantern over the stall.
		var aw: Array = nr.awnings
		var al := snappedf(lz * 0.8, 0.2)
		kit.part(kit.box(1.9, 0.08, al), _finish(mats, aw[absi(i) % aw.size()]), Vector3(lx * 0.5 + 0.93, 3.02, 0), Basis(Vector3.BACK, -0.24))
		var sz := lz * 0.5 - 2.0
		kit.part(kit.box(0.9, 1.0, 2.2), trim, Vector3(lx * 0.5 + 1.0, 0.5, sz))
		kit.part(kit.box(0.6, 0.35, 0.6), kit.metal, Vector3(lx * 0.5 + 1.0, 1.18, sz + 0.5))
		kit.part(kit.box(0.5, 0.5, 0.5), kit.metal, Vector3(lx * 0.5 + 1.05, 0.25, sz - 1.6))
	if nr.has("lantern_share") and _h(i, 30, 0) < float(nr.lantern_share):
		# A string of lanterns along the front, off two brackets.
		var ls: Array = nr.lanterns
		var lsz: Array = nr.lantern_size
		var lm := float(nr.lantern_m)
		var ln := maxi(2, int(lz / lm))
		kit.part(kit.box(0.04, 0.04, lz), kit.metal, Vector3(lx * 0.5 + 2.0, 3.72, 0))
		for e in [-1.0, 1.0]:
			kit.part(kit.box(2.0, 0.06, 0.06), kit.metal, Vector3(lx * 0.5 + 1.0, 3.72, e * (lz * 0.5 - 0.05)))
		for j in ln:
			var z := (float(j) + 0.5) / float(ln) * lz - lz * 0.5
			kit.part(kit.box(float(lsz[0]), float(lsz[1]), float(lsz[0])), glow(mats, Color(str(ls[(absi(i) + j) % ls.size()])), float(nr.lantern_energy)),
				Vector3(lx * 0.5 + 2.0, 3.44, z))


# ---------------------------------------------------------------- a tower

## A tall tower in frame `at`, `h` tall and `w` across (the layout's width,
## widened by tower.widen): one of the profiles by turn (setbacks, a crown that
## overhangs, a taper, a twin with a bridge, a wide foot), lit window bays between
## ledge bands, a mast and a beacon. Noir: a neon ring at each step. `far`: no
## ledges, parapets or door.
static func tower(kit, mats: LookMaterials, at: Transform3D, h: float, w: float, style: String, i: int, far := false) -> Array:
	var boxes: Array = []           # [Transform3D in the tower's own frame, size] per section
	var tw: Dictionary = data().tower
	var profs: Array = tw.profiles
	var prof: Dictionary = profs[absi(i) % profs.size()]
	var ww := w * float(tw.widen)
	var top := _shaft(kit, mats, at, Transform3D.IDENTITY, h, ww, prof.sections, style, i, far, boxes)
	kit._xf = at
	var mast := snappedf(lerpf(float(tw.mast[0]), float(tw.mast[1]), _h(i, 11, 0)), 0.5)
	kit.part(kit.cyl(0.12, 0.32, mast, 6), kit.metal, Vector3(0, top + mast * 0.5, 0))
	kit.part(kit.box(0.5, 0.5, 0.5), kit.beacon_glow, Vector3(0, top + mast, 0))
	kit._xf = at
	if not far:
		kit.part(kit.box(1.6, 1.0, 1.6), trim_mat(kit, mats, style), Vector3(0, top + 0.5, 0))
		kit.door(TownBuildings.on_wall(ww * float(prof.sections[0][1]) * 0.5 - 0.02, 0, 0), 1.3)
	# A tall blade sign of glyphs off a noir tower's front, over its door.
	var tf: Dictionary = data().get("facade", {}).get("tower", {})
	if is_noir(style) and _h(i, 14, 0) < float(tf.get("sign_share", 0.0)) and not Facade.off:
		var sw0 := snappedf(maxf(4.0, ww * float(prof.sections[0][1])), 0.5)
		var sh0 := snappedf(h * float(prof.sections[0][0]), 0.1)
		var sgh: Array = tf.get("sign_h", [6.0, 12.0])
		var tall := snappedf(minf(lerpf(float(sgh[0]), float(sgh[1]), _h(i, 15, 0)), sh0 - 8.0), 0.5)
		if tall >= 4.0:
			var bays := maxi(1, int(sw0 / float(data().tower.bay_m)))
			var sz := 0.0 if bays % 2 == 0 else sw0 * 0.5 - 0.8
			kit._xf = at
			Facade.tower_sign(kit, facade_pal(kit, mats, style), Facade.scheme(facade_pal(kit, mats, style), i), sw0 * 0.5, 6.0, tall, sz)
	if not Facade.off:
		var fw := snappedf(maxf(4.0, ww * float(prof.sections[0][1])), 0.5)
		var cw := snappedf(maxf(4.0, ww * float(prof.sections[-1][1])), 0.5)
		_foot(kit, mats, at, fw, style, i, far)
		_crown(kit, mats, at, cw, top, style, i, far)
		if not far:
			_middle(kit, mats, at, fw, snappedf(h * float(prof.sections[0][0]), 0.1), style, i)
	if prof.has("twin"):
		# The lower shaft beside it, and a bridge between the two.
		var th := snappedf(h * float(prof.twin), 0.1)
		var tww := ww * 0.62
		var gap := ww * 0.3
		var off := ww * float(prof.sections[0][1]) * 0.5 + gap + tww * 0.5
		_shaft(kit, mats, at, Transform3D(Basis.IDENTITY, Vector3(0, 0, off)), th, tww, [[1.0, 1.0]], style, i + 3, far, boxes)
		kit._xf = at
		kit.part(kit.box(tww * 0.5, 3.2, gap + 1.0), trim_mat(kit, mats, style), Vector3(0, snappedf(th * 0.62, 0.1), off - tww * 0.5 - gap * 0.5))
	return boxes


## Issue #1255: a tower's foot on its first section (`sw` wide), by its look
## (heights_city.json `tower.foot`). Far: one box.
static func _foot(kit, mats: LookMaterials, at: Transform3D, sw: float, style: String, i: int, far: bool) -> void:
	var f: Dictionary = data().tower.get("foot", {})
	if f.is_empty():
		return
	var fh := float(f.h)
	var deep := float(f.deep)
	var pier := float(f.pier)
	var trim := trim_mat(kit, mats, style)
	var half := sw * 0.5
	kit._xf = at
	if style == "stone":
		# An arcade: piers off the shaft under a lintel you walk beneath.
		var span := sw + 2.0 * deep + pier
		if far:
			kit.part(kit.box(span, 0.6, span), trim, Vector3(0, fh + 0.3, 0))
			return
		var lw := deep + pier * 0.5
		for s in [-1.0, 1.0]:
			kit.part(kit.box(span, 0.6, lw), trim, Vector3(0, fh + 0.3, s * (half + lw * 0.5)))
			kit.part(kit.box(lw, 0.6, sw), trim, Vector3(s * (half + lw * 0.5), fh + 0.3, 0))
		var n := maxi(2, int(round(span / float(data().tower.bay_m))))
		var r := half + deep
		for k in n + 1:
			var t := -r + 2.0 * r * float(k) / float(n)
			for s in [-1.0, 1.0]:
				kit.solid_part(kit.box(pier, fh, pier), trim, Vector3(t, fh * 0.5, s * r))
				if k > 0 and k < n:
					kit.solid_part(kit.box(pier, fh, pier), trim, Vector3(s * r, fh * 0.5, t))
	elif style == "works":
		# A loading dock beside the door: a platform, a roller door, steps, a canopy.
		var dh := float(f.dock_h)
		var dd := float(f.dock_deep)
		var pw := maxf(2.5, half - 2.2)
		var pz := 2.2 + pw * 0.5
		var px := half + dd * 0.5
		if far:
			kit.part(kit.box(dd, dh, pw), trim, Vector3(px, dh * 0.5, pz))
			return
		kit.solid_part(kit.box(dd, dh, pw), trim, Vector3(px, dh * 0.5, pz))
		kit.part(kit.box(0.12, 3.4, minf(4.0, pw - 0.6)), kit.metal, Vector3(half + 0.06, dh + 1.7, pz))
		kit.part(kit.box(dd + 0.4, 0.15, pw + 0.4), kit.metal, Vector3(px, dh + 4.0, pz))
		for k in 3:
			var sh := dh * float(3 - k) / 4.0
			kit.solid_part(kit.box(dd, sh, 0.4), trim, Vector3(px, sh * 0.5, 2.2 - 0.4 * (float(k) + 0.5)))
	else:
		# Round stilts and a neon ring under the first ledge.
		var ring := neon(mats, i + 7, style)
		var r := half + deep * 0.6
		if far:
			kit.part(kit.box(r * 2.0 + 0.2, 0.2, r * 2.0 + 0.2), ring, Vector3(0, fh, 0))
			return
		for s in [-1.0, 1.0]:
			kit.part(kit.box(r * 2.0 + 0.2, 0.2, 0.14), ring, Vector3(0, fh, s * (r + 0.03)))
			kit.part(kit.box(0.14, 0.2, r * 2.0 - 0.08), ring, Vector3(s * (r + 0.03), fh, 0))
		for sx in [-1.0, 0.0, 1.0]:
			for sz in [-1.0, 0.0, 1.0]:
				if sx != 0.0 or sz != 0.0:
					kit.solid_part(kit.cyl(0.42, 0.5, fh - 0.1, 10), trim, Vector3(sx * r, (fh - 0.1) * 0.5, sz * r))


## A tower's crown on its top section (`sw` wide, its roof at `top`): one of
## four by the tower's hash. Far: one box.
static func _crown(kit, mats: LookMaterials, at: Transform3D, sw: float, top: float, style: String, i: int, far: bool) -> void:
	if not data().tower.has("crown"):
		return
	var trim := trim_mat(kit, mats, style)
	var glow: Material = neon(mats, i + 3, style) if is_noir(style) else kit.window_glow
	kit._xf = at
	match int(_h(i, 21, 0) * 4.0) % 4:
		0:                                      # a pergola terrace
			var r := sw * 0.5 - 0.7
			if far:
				kit.part(kit.box(r * 2.0, 0.16, r * 2.0), trim, Vector3(0, top + 2.7, 0))
				return
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					kit.part(kit.box(0.16, 2.6, 0.16), trim, Vector3(sx * r, top + 1.3, sz * r))
			var n := maxi(3, int(r * 2.0 / 0.8))
			for k in n + 1:
				kit.part(kit.box(r * 2.0 + 0.5, 0.1, 0.14), trim, Vector3(0, top + 2.65, -r + 2.0 * r * float(k) / float(n)))
		1:                                      # a lit sign box on legs
			var w := snappedf(sw * 0.62, 0.1)
			var z := sw * 0.24
			if far:
				kit.part(kit.box(w, 1.8, 0.5), glow, Vector3(0, top + 2.5, z))
				return
			kit.part(kit.box(w + 0.3, 2.2, 0.4), trim, Vector3(0, top + 2.5, z))
			for s in [-1.0, 1.0]:
				kit.part(kit.box(w, 1.8, 0.06), glow, Vector3(0, top + 2.5, z + s * 0.23))
				kit.part(kit.box(0.14, 1.4, 0.14), kit.metal, Vector3(s * w * 0.4, top + 0.7, z))
		2:                                      # a stack with a lit band
			var r := clampf(sw * 0.14, 0.6, 1.6)
			var c := Vector3(-sw * 0.22, 0, -sw * 0.2)
			if far:
				kit.part(kit.box(r * 2.0, 6.0, r * 2.0), trim, c + Vector3(0, top + 3.0, 0))
				return
			kit.part(kit.cyl(r * 0.8, r, 6.0, 12), trim, c + Vector3(0, top + 3.0, 0))
			kit.part(kit.cyl(r * 0.9, r * 0.92, 0.3, 12), glow, c + Vector3(0, top + 5.2, 0))
		_:                                      # a tank farm
			var r := clampf(sw * 0.1, 0.5, 1.0)
			var z := -sw * 0.24
			if far:
				kit.part(kit.box(r * 7.0, 2.0, r * 2.0), kit.metal, Vector3(0, top + 1.5, z))
				return
			for s in [-1.0, 0.0, 1.0]:
				kit.part(kit.cyl(r, r, 2.0, 10), kit.metal, Vector3(s * r * 2.5, top + 1.5, z))
				kit.part(kit.box(r * 1.4, 0.5, r * 1.4), trim, Vector3(s * r * 2.5, top + 0.25, z))


## A tower's middle, near only (heights_city.json `tower.middle`): a lit sky
## lobby band over a ledge half way up the first section (`sw` wide, `sh`
## tall), balconies on some floors of one face, and a works tower's pipes.
static func _middle(kit, mats: LookMaterials, at: Transform3D, sw: float, sh: float, style: String, i: int) -> void:
	var m: Dictionary = data().tower.get("middle", {})
	if m.is_empty():
		return
	var band := float(data().floor_m) * float(data().tower.band_floors)
	var nb := int(ceil(sh / band))
	var half := sw * 0.5
	var trim := trim_mat(kit, mats, style)
	kit._xf = at
	if nb >= 3 and _h(i, 22, 0) < float(m.lobby_share):
		# In the plain strip between a ledge and the bays over it.
		var y := float(nb / 2) * band + 0.55
		for s in [-1.0, 1.0]:
			kit.part(kit.box(sw - 0.6, 0.6, 0.06), kit.window_glow, Vector3(0, y, s * (half + 0.03)))
			kit.part(kit.box(0.06, 0.6, sw - 0.6), kit.window_glow, Vector3(s * (half + 0.03), y, 0))
	if style != "works" and _h(i, 23, 0) < float(m.balcony_share):
		for bi in range(1, nb):
			if _h(i, 24, bi) < 0.5:
				continue
			var y := float(bi) * band + 1.0
			if y + 1.2 > sh:
				break
			var z := (_h(i, 25, bi) - 0.5) * (sw - 4.0)
			kit.part(kit.box(1.0, 0.14, 2.6), trim, Vector3(-(half + 0.5), y - 0.07, z))
			kit.part(kit.box(0.06, 0.9, 2.6), kit.metal, Vector3(-(half + 1.0), y + 0.45, z))
	if style == "works":
		for s in [-1.0, 1.0]:
			kit.part(kit.cyl(0.2, 0.2, sh - 1.0, 8), kit.metal, Vector3(-(half + 0.24), (sh - 1.0) * 0.5, s * sw * 0.3))


## A tower's stack of sections in frame `at * off`; the height of its top. Each
## section's box joins `boxes` (in the tower's frame); near, it is solid.
static func _shaft(kit, mats: LookMaterials, at: Transform3D, off: Transform3D, h: float, w: float, secs: Array, style: String, i: int, far: bool, boxes: Array) -> float:
	var d := data()
	var tw: Dictionary = d.tower
	var band := float(d.floor_m) * float(tw.band_floors)
	var bay_w := float(tw.bay_w)
	var noir := is_noir(style)
	var wall := wall_mat(mats, style, i)
	var trim := trim_mat(kit, mats, style)
	var pal := facade_pal(kit, mats, style)
	var fs := Facade.scheme(pal, i)
	kit._xf = at * off
	var y0 := 0.0
	for si in secs.size():
		var sh := snappedf(h * float(secs[si][0]), 0.1)
		var sw := snappedf(maxf(4.0, w * float(secs[si][1])), 0.5)
		if far:
			kit.part(kit.box(sw, sh, sw), wall, Vector3(0, y0 + sh * 0.5, 0))
		else:
			kit.solid_part(kit.box(sw, sh, sw), wall, Vector3(0, y0 + sh * 0.5, 0))
		boxes.append([off * Transform3D(Basis.IDENTITY, Vector3(0, y0 + sh * 0.5, 0)), Vector3(sw, sh, sw)])
		var bays := maxi(1, int(sw / float(tw.bay_m)))
		var nb := int(ceil(sh / band))
		for bi in nb:
			if bi > 0 and not far:
				kit.part(kit.box(sw + 0.5, 0.3, sw + 0.5), trim, Vector3(0, y0 + bi * band, 0))
			var b0 := bi * band + 1.0
			var b1 := minf((bi + 1) * band - 1.0, sh - 0.8)
			var bay_h := snappedf(b1 - b0, 0.4)
			if bay_h < 2.0:
				continue
			var sy := y0 + b0 + bay_h * 0.5
			var across: Mesh = kit.box(0.06, bay_h, bay_w)
			var along: Mesh = kit.box(bay_w, bay_h, 0.06)
			for face in 4:
				for s in bays:
					if _h(i, si * 1000 + bi * 40 + face * 8 + s, 7) < 0.34:
						continue                          # a dark bay
					var side := ((float(s) + 0.5) / float(bays) - 0.5) * (sw - 1.0)
					var out := sw * 0.5 + 0.03
					match face:
						0: kit.part(across, kit.window_glow, Vector3(out, sy, side))
						1: kit.part(across, kit.window_glow, Vector3(-out, sy, side))
						2: kit.part(along, kit.window_glow, Vector3(side, sy, out))
						3: kit.part(along, kit.window_glow, Vector3(side, sy, -out))
		if not far:
			kit.parapet(sw + 0.2, sw + 0.2, y0 + sh, 0.8, wall)
		if noir:
			var ring := neon(mats, i + si, style)
			for s in [-1.0, 1.0]:
				kit.part(kit.box(sw + 0.7, 0.18, 0.12), ring, Vector3(0, y0 + sh + 0.35, s * (sw * 0.5 + 0.3)))
				kit.part(kit.box(0.12, 0.18, sw + 0.7), ring, Vector3(s * (sw * 0.5 + 0.3), y0 + sh + 0.35, 0))
		Facade.tower_section(kit, pal, fs, sw, y0, sh, si, noir, far)
		y0 += sh
	return y0


# ---------------------------------------------------------------- the shanty
## Where a shack's ground is asked: its middle and its four corners.
const SEAT := [[0.0, 0.0], [0.5, 0.5], [0.5, -0.5], [-0.5, 0.5], [-0.5, -0.5]]


## The shanty belt round a centre's foot (`plan` standing in `frame`): see
## heights_city.json `shanty`. `keep`: circles [Vector2 in the rock's frame,
## radius] no shack stands in (neighbouring rocks, roads), a plain list or
## keep_bins's; `gate`: the rock's +X side stays open for a lift and its road.
## `ground`: the land's height at a point of the rock's frame (none: the
## rock's foot level), what a shack stands on.
## `style` "noir" hangs a neon sign on a few. Near, a shack is solid (one box,
## its whole stack). `far`: one plain box a shack. `only`: one wedge of it.
## { shacks, boxes: [[Transform3D in the rock's frame, size]] } of what it built.
## `paths` (issue #1260, HeightsPaths.lay): the belt's stair paths. A stack one
## took is not built; a shack beside one stands square to it, has a door at the
## landing, a gallery on the floors over it, a window on the path's side, and
## where a bridge lands its roof is level with the landing. Near, every floor
## takes the chunk kit's `shack` recipe on its front (`shanty_paint`).
## Also { path_doors: [Vector3 in the rock's frame, a door's foot at a landing],
## path_solids: [[Transform3D, size] a plank bridge to walk on] }.
static func shanty(kits: Array, mats: LookMaterials, plan: Dictionary, frame: Transform3D, style: String, seed: int,
		far := false, only := -1, gate := false, keep = [], ground := Callable(), paths := {}) -> Dictionary:
	var d := data()
	var sh: Dictionary = d.shanty
	use_frame(frame)
	var ns := kits.size() if only < 0 else int(d.far.sectors)
	var t0: Dictionary = plan.tiers[0]
	var c0: Vector2 = t0.centre
	var fl := float(sh.floor_m)
	var shove := float(sh.shove_m)
	var out := { "shacks": 0, "boxes": [], "lots": [] }
	var boxes: Array = out.boxes
	# Issue #1157: the empty lots (no shack, level enough, off the gate's side and
	# the roads), for the street scenes (StreetScenes.plan_lots): { p, a (its
	# angle: +X out from the rock), w (along the row), dp (across it), y }.
	var lots: Array = out.lots
	var gone: Dictionary = paths.get("gone", {})
	var beside: Dictionary = paths.get("beside", {})
	var path_lots: Dictionary = paths.get("lots", {})
	var rc: Dictionary = Chunks.recipe("shack") if shanty_paint else {}
	var mix: Dictionary = ((rc.get("looks", {}) as Dictionary).get(style, {}) as Dictionary).get("x", {})
	out["path_doors"] = []
	out["path_solids"] = []
	var lot_seat := float(sh.get("lot_seat_m", 0.3))
	var roof: Material = _finish(mats, sh.roof)
	var tank: Material = _finish(mats, sh.tank)
	var rows := maxi(1, int((float(sh.out_m) - float(sh.in_m)) / float(sh.row_m)))
	var roof_max := (float(sh.storeys_in) + 1.0) * fl + 2.0
	var noir := is_noir(style)
	var sign_share := float(look_of(style).get("shanty_sign_share", sh.sign_share))
	var tank_share := float(look_of(style).get("shanty_tank_share", sh.tank_share)) if noir else float(sh.tank_share)
	var n := seed * 7919
	for row in rows:
		var off := float(sh.in_m) + float(row) * float(sh.row_m)
		var tall := lerpf(float(sh.storeys_in), float(sh.storeys_out), float(row) / maxf(1.0, float(rows - 1)))
		var a := _h(seed, row, 31) * TAU
		var end := a + TAU
		while a < end:
			n += 1
			var w := snappedf(lerpf(float(sh.width[0]), float(sh.width[1]), _h(n, 0, 32)), 0.5)
			var dp := snappedf(lerpf(float(sh.depth[0]), float(sh.depth[1]), _h(n, 1, 32)), 0.5)
			var r := RockMountain.wall(t0, a, 0.0) + off + dp * 0.5
			var ac := a + w * 0.5 / r
			a += (w + lerpf(float(sh.gap[0]), float(sh.gap[1]), _h(n, 2, 32))) / r
			if a > end:
				continue
			var lot := _h(n, 3, 32) < float(sh.alley_share)    # an alley, an empty lot
			if gone.has(n) or (lot and path_lots.has(n)):
				continue                              # a stair path goes through here
			var by: Dictionary = beside.get(n, {})
			if int(by.get("sides", 0)) & 1 and dp < float(sh.depth[1]):
				# Its front is on a path's landing: as deep as the belt's deepest, so
				# its door is at the landing's edge (its back wall stays where it was).
				r += (float(sh.depth[1]) - dp) * 0.5
				dp = float(sh.depth[1])
			var p: Vector2 = c0 + Vector2.from_angle(ac) * r
			if gate and p.x > 0.0 and absf(p.y) < float(sh.gate_half_m) + w * 0.5:
				continue
			var sec := sector_of(p, ns)
			if only >= 0 and sec != only:
				continue                              # another wedge's (its own step asks the circles)
			var blocked := false
			for list: Array in keep_lists(keep, p, w * 0.6):
				for kc in list:
					# (under a road in the air a shack may stand, if the deck clears its roof)
					if (kc as Array).size() > 2 and float(kc[2]) > roof_max:
						continue
					if p.distance_squared_to(kc[0]) < (float(kc[1]) + w * 0.6) * (float(kc[1]) + w * 0.6):
						blocked = true
						break
				if blocked:
					break
			if blocked:
				continue
			# It stands on the ground under it (issue #1111): `ground` is the land's
			# height at a point, in the rock's frame (the ball curves away from the
			# rock's foot, and the sand rolls). Its floor is its lowest corner's
			# ground, so no corner hangs in the air; where the ground falls more
			# than seat_m across it, there is no shack.
			var gy := 0.0
			if ground.is_valid():
				var ux := Vector2.from_angle(ac)
				var uz := ux.orthogonal()
				var lo := INF
				var hi := -INF
				for cs in SEAT:
					var g := float(ground.call(p + ux * dp * float(cs[0]) + uz * w * float(cs[1])))
					lo = minf(lo, g)
					hi = maxf(hi, g)
				if lot:
					if hi - lo <= lot_seat:
						lots.append({ "p": p, "a": ac, "w": w, "dp": dp, "y": (lo + hi) * 0.5 })
					continue
				if hi - lo > float(sh.get("seat_m", 1.5)):
					out["unseated"] = int(out.get("unseated", 0)) + 1
					continue
				gy = lo
			if lot:
				lots.append({ "p": p, "a": ac, "w": w, "dp": dp, "y": 0.0 })
				continue
			out.shacks += 1
			var kit = kits[sec if only < 0 else 0]
			var st := 1 + int(_h(n, 4, 32) * _h(n, 5, 32) * tall * 1.6)
			var yaw := deg_to_rad((_h(n, 6, 32) - 0.5) * float(sh.yaw_jitter_deg))
			if not by.is_empty():
				st = _beside_floors(by, st, gy, fl, int(sh.storeys_in))
				yaw = 0.0
			var bx := Transform3D(Basis(Vector3.UP, -ac + yaw), Vector3(p.x, gy, p.y))
			var total := float(st) * fl
			boxes.append([bx * Transform3D(Basis.IDENTITY, Vector3(0, total * 0.5, 0)), Vector3(dp, total, w)])
			var wall := shanty_mat(mats, n)
			kit._xf = frame * bx
			if far:
				# Four of the colours do from far off (a draw a colour a wedge). A
				# far shack has no roof sheet, so each colour stands 4 cm taller
				# than the last: two colours that lap never share a top
				# (RENDER_RULES 7b), and none is level with a block's storey.
				var th := total + 0.02 + 0.04 * float(n % 4)
				kit.part(kit.box(dp, th, w), shanty_mat(mats, n % 4), Vector3(0, th * 0.5, 0))
				continue
			kit.add_collider(frame * bx * Transform3D(Basis.IDENTITY, Vector3(0, total * 0.5, 0)), Vector3(dp, total, w))
			var jx := 0.0
			var jz := 0.0
			var fpal := facade_pal(kit, mats, style)
			var has_tank := _h(n, 8, 32) < tank_share and not by.has("bridge_z")
			var signed := noir and _h(n, 10, 32) < sign_share
			var door_z := (_h(n, 7, 32) - 0.5) * (w - 1.4)
			var cp := {} if rc.is_empty() else shack_paints(kit, mats, fpal, n, wall)
			for s in st:
				if s > 0 and by.is_empty():
					jx = snappedf((_h(n, 20 + s, 33) - 0.5) * shove, 0.3)
					jz = snappedf((_h(n, 30 + s, 33) - 0.5) * shove, 0.3)
				var wm := shanty_mat(mats, n + s * 3) if s > 0 and _h(n, 40 + s, 33) < float(sh.own_colour_share) else wall
				var y := float(s) * fl
				# (A stack beside a path is one sheer wall under its roof: a door may sit
				# across a floor's line, so its floors have no sheet between them.)
				var sheet := s == st - 1 or by.is_empty()
				var wh := fl - 0.1 if sheet else fl
				kit.part(kit.box(dp, wh, w), wm, Vector3(jx, y + wh * 0.5, jz))
				if sheet:
					kit.part(kit.box(dp + 0.6, 0.1, w + 0.6), roof, Vector3(jx + 0.15, y + fl - 0.05, jz))
				if rc.is_empty():
					if _h(n, 50 + s, 33) < float(sh.window_share):
						kit.part(kit.box(0.06, 0.8, 0.9), kit.window_glow,
							Vector3(jx + dp * 0.5 + 0.03, y + 1.5, jz + (_h(n, 60 + s, 33) - 0.5) * (w - 1.6)))
				else:
					_shack_paint(kit, cp, rc, mix, n, s, st, y, fl, dp, w, jx, jz, door_z, signed and s == st - 1, by, gy, bx, out)
				if _h(n, 70 + s, 33) < float(sh.window_share) * 0.5 and int(by.get("sides", 0)) & 4 == 0:
					kit.part(kit.box(0.8, 0.8, 0.06), kit.window_glow,
						Vector3(jx + (_h(n, 80 + s, 33) - 0.5) * (dp - 1.4), y + 1.5, jz + w * 0.5 + 0.03))
				Facade.shack_floor(kit, fpal, n, s, y, dp, w, jx, jz, s == st - 1, total, has_tank, (_h(n, 7, 32) - 0.5) * (w - 1.4))
			# The door: 2 cm prouder, deeper and taller than a window's pane, which
			# may lie behind it (never in its plane: RENDER_RULES 7b).
			kit.part(kit.box(0.1, 1.96, 0.9), roof, Vector3(dp * 0.5 + 0.03, 0.98, door_z))
			if has_tank:
				kit.part(kit.box(1.0, 0.9, 1.0), tank, Vector3(jx - dp * 0.2, total + 0.45, jz + (_h(n, 9, 32) - 0.5) * (w - 1.4)))
			if signed:
				kit.part(kit.box(0.1, 0.5, 1.6), neon(mats, n, style), Vector3(jx + dp * 0.5 + 0.12, total - 0.6, jz))
	return out


## Off: a shack's floors as they were before issue #1260 (a probe's "before").
static var shanty_paint := true


## How many floors a shack beside a stair path has (`by`: HeightsPaths' note on
## it; `st`: what it had; `gy`: its ground): enough for its door at the landing,
## and where a plank bridge lands on it, a roof level with that landing.
static func _beside_floors(by: Dictionary, st: int, gy: float, fl: float, most: int) -> int:
	if by.has("door_y"):
		st = maxi(st, mini(most, int(ceil((float(by.door_y) - gy + 2.1) / fl))))
	if by.has("roof_y"):
		st = clampi(int(round((float(by.roof_y) - gy) / fl)), 1, maxi(most, st))
	return st


## What a shack's chunks are painted with (HeightsChunks.hang's `c`): only what
## the belt has already (its walls, its roof sheet, its tank's finish, the
## facade's cloths, bulbs and metal), so a chunk adds no material to a wedge.
static func shack_paints(kit, mats: LookMaterials, pal: Dictionary, n: int, wall: Material) -> Dictionary:
	var sh: Dictionary = data().shanty
	var roof: Material = _finish(mats, sh.roof)
	return { "pal": pal, "wall": wall, "door": roof, "i": n, "s": {
		"trim": roof, "trim2": _finish(mats, sh.tank), "shutter_m": shanty_mat(mats, n + 1), "board": roof,
		"cloth": Facade.pick(pal.cloth, n), "cloth2": Facade.pick(pal.cloth, n + 1), "bulb": Facade.pick(pal.bulbs, n) } }


## Issue #1260: floor `s` of shack `n` dressed from the `shack` recipe (`rc`,
## leaning by `mix`), in the shack's frame (`at`, the rock's): a window on its
## front (beside the door on the ground floor, none under a neon sign), a patch
## and a pipe or a cooling unit on some. Beside a stair path (`by`): a door at
## the landing, a gallery on the floors over it, a window on every side the
## path passes, a plank bridge from its roof to the landing behind it.
static func _shack_paint(kit, c: Dictionary, rc: Dictionary, mix: Dictionary, n: int, s: int, st: int, y: float, fl: float, dp: float, w: float,
		jx: float, jz: float, door_z: float, signed: bool, by: Dictionary, gy: float, at: Transform3D, out: Dictionary) -> void:
	var wy := y + float(rc.get("window_y", 1.4))
	var front := jx + dp * 0.5
	var sides := int(by.get("sides", 0))
	var zc := jz + (_h(n, 60 + s, 33) - 0.5) * (w - 1.8)
	var win := Chunks.pick(rc.window, mix, n, 100 + s)
	var door_y := float(by.door_y) - gy if by.has("door_y") else -INF
	if door_y >= y - 0.05 and door_y < y + fl - 0.05 and door_y + 2.1 <= float(st) * fl:
		# Its door at the landing, and a window beside it where the wall has room.
		var dz := float(by.door_z)
		Chunks.hang(kit, c, str(rc.door), Transform3D(Basis.IDENTITY, Vector3(front, door_y, dz)))
		(out.path_doors as Array).append(at * Vector3(front, door_y, dz))
		zc = dz + (1.5 if dz < 0.0 else -1.5)
		if absf(zc) <= w * 0.5 - 0.85:
			Chunks.hang(kit, c, win, Transform3D(Basis.IDENTITY, Vector3(front, wy, zc)))
	elif s == 0:
		zc = (w * 0.5 - 0.85) * (-1.0 if door_z >= 0.0 else 1.0)
		if absf(zc - door_z) >= 1.3:
			Chunks.hang(kit, c, win, Transform3D(Basis.IDENTITY, Vector3(front, wy, zc)))
		elif absf(zc - door_z) >= 0.95:
			Chunks.hang(kit, c, "shack_slot", Transform3D(Basis.IDENTITY, Vector3(front, wy, zc)))
	elif not signed:
		Chunks.hang(kit, c, win, Transform3D(Basis.IDENTITY, Vector3(front, wy, zc)))
		if sides & 1 and y >= float(by.get("front_y", INF)) - gy + 2.3:
			Chunks.hang(kit, c, str(rc.gallery), Transform3D(Basis.IDENTITY, Vector3(front, y, jz)), w)
		var pz := zc + (1.7 if zc <= jz else -1.7)
		if _h(n, 110 + s, 33) < float(rc.patch_share) and absf(pz - jz) <= w * 0.5 - 0.85:
			Chunks.hang(kit, c, Chunks.pick(rc.patch, mix, n, 120 + s), Transform3D(Basis.IDENTITY, Vector3(front, wy, pz)))
		var ez := jz + (w * 0.5 - 0.4) * (1.0 if zc > jz else -1.0)
		if _h(n, 130 + s, 33) < float(rc.extra_share) and absf(ez - zc) >= 1.3:
			var extra := Chunks.pick(rc.extra, mix, n, 140 + s)
			Chunks.hang(kit, c, extra, Transform3D(Basis.IDENTITY, Vector3(front, y + (fl - 0.1) * 0.5 if extra == "shack_pipe" else wy, ez)), 0.0, 0.0, fl - 0.1)
	if sides == 0:
		return
	# The sides a path passes: the back (a landing in the lane behind it), from
	# the landing's floor up; its ends (a flight beside it), every floor.
	if sides & 2 and y + fl > float(by.get("back_y", INF)) - gy + 0.5:
		Chunks.hang(kit, c, Chunks.pick(rc.window, mix, n, 150 + s), Transform3D(Basis(Vector3.UP, PI), Vector3(jx - dp * 0.5, wy, jz + (_h(n, 160 + s, 33) - 0.5) * (w - 1.8))))
	var xo := jx + (_h(n, 170 + s, 33) - 0.5) * (dp - 2.0)
	if sides & 4:
		Chunks.hang(kit, c, Chunks.pick(rc.window, mix, n, 180 + s), Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(xo, wy, jz + w * 0.5)))
	if sides & 8:
		Chunks.hang(kit, c, Chunks.pick(rc.window, mix, n, 190 + s), Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(xo, wy, jz - w * 0.5)))
	if s == st - 1 and by.has("bridge_z") and absf(float(st) * fl - (float(by.roof_y) - gy)) <= 0.25:
		var l := float(by.bridge_m) + 1.0
		var face := Transform3D(Basis(Vector3.UP, PI), Vector3(-dp * 0.5 + 1.0, float(st) * fl + 0.02, float(by.bridge_z)))
		Chunks.hang(kit, c, str(rc.bridge), face, 0.0, 0.0, 0.0, l)
		(out.path_solids as Array).append([kit._xf * face * Transform3D(Basis.IDENTITY, Vector3(l * 0.5, -0.02, 0)), Vector3(l, 0.14, 0.9)])
		out["bridges"] = int(out.get("bridges", 0)) + 1


# ---------------------------------------------------------------- the quarter on a top

## The quarter round a walled town on a centre's top (the Crown: the port's
## small homes, outside its wall): see heights_city.json `quarter`. Rows of
## homes round the town's wall, each row a set distance from it (straight along
## a side, an arc round a corner), back to back in pairs with a lane between
## pairs, their doors on the lanes; a street along the wall, a walk along the
## rim, an avenue from each of the wall's gates straight out to the rim.
## `q` (Heights.quarter_of, all in the rock's frame): { y (the top's floor),
## centre, rect (the town's wall, its outer faces), gates: [[Vector2 at,
## Vector2 out]], clear: [Rect2 nothing stands in], tier (the rock's top tier:
## the rim) }. `keep`: as the shanty's. Near, a home is solid (a box, two with
## an upper storey). `far`: one plain box a home. `only`: one wedge of it.
## { homes, boxes: [[Transform3D in the rock's frame, size]], shops: the rooms
## its blocks gave to a plan (HeightsPlans.record), signs: [{ row, b, n, block }]
## a building it built near (issue #1263: its bustle and how many signs it
## carries), walkins: [{ plan, over, blade, beside }] } of what it built.
static func quarter(kits: Array, mats: LookMaterials, frame: Transform3D, q: Dictionary, seed: int,
		far := false, only := -1, keep = [], scout := false) -> Dictionary:
	var d := data()
	var qd: Dictionary = d.quarter
	use_frame(frame)
	var ns := kits.size() if only < 0 else int(d.far.sectors)
	var out := { "homes": 0, "boxes": [], "yards": [], "shops": [], "signs": [], "walkins": [] }
	if scout:
		out["scout"] = {}
	else:
		# Issue #1253: which lot each stall's shop takes, from a walk of the lots
		# with nothing built (once a quarter and a pass: the wedges share it).
		var memo: Dictionary = q.get_or_add("_shop_lots", {})
		if not memo.has(far) or Plans.off:
			memo[far] = Plans.picked(quarter(kits, mats, frame, q, seed, far, only, keep, true).scout, q)
		out["shop_lots"] = memo[far]
		var ns_of := {}
		for key: String in memo[far]:
			ns_of[int(memo[far][key])] = key
		out["shop_ns"] = ns_of
	var rect: Rect2 = q.rect
	var c: Vector2 = q.centre
	var tier: Dictionary = q.tier
	var top := float(tier.top)
	var dmax := float(qd.depth[1])
	var back := float(qd.back_m)
	# How far a row can stand from the wall: the rim's farthest reach from it.
	var far_off := 0.0
	for i in 96:
		var a := TAU * float(i) / 96.0
		var pr: Vector2 = c + Vector2.from_angle(a) * RockMountain.wall(tier, a, top)
		far_off = maxf(far_off, _rect_dist(rect, pr))
	# The wall's sides and corners, going round: [from, along, length, out].
	var x0 := rect.position.x
	var x1 := rect.end.x
	var z0 := rect.position.y
	var z1 := rect.end.y
	var sides := [
		[Vector2(x0, z0), Vector2.RIGHT, x1 - x0, Vector2.UP],
		[Vector2(x1, z0), Vector2.DOWN, z1 - z0, Vector2.RIGHT],
		[Vector2(x1, z1), Vector2.LEFT, x1 - x0, Vector2.DOWN],
		[Vector2(x0, z1), Vector2.UP, z1 - z0, Vector2.LEFT]]
	var off := float(qd.wall_street_m)
	var row := 0
	var st := { "n": seed * 9973 }
	# The first rows are city blocks, not homes (`tall_rows`: [storeys from, to]
	# a row, counting out from the town; `tall_width`: how much wider their lots).
	var tall: Array = q.get("tall_rows", qd.get("tall_rows", []))
	var tall_w := float(qd.get("tall_width", 1.5))
	while off + float(qd.depth[0]) < far_off:
		var facing_in := row % 2 == 0
		# A block's ledges and parapet stand out from its body: a tall row keeps
		# that much more between two of them, so none cross at a corner.
		var pad := float(qd.get("tall_pad", 0.6)) if row < tall.size() else 0.0
		# The lane a row's doors open on (0: the wall street, which is driven): a
		# row facing out has it after itself, the next row faces in across it.
		var lane_w := 0.0
		if row > 0:
			lane_w = lerpf(float(qd.lane_m[0]), float(qd.lane_m[1]), _h(seed, row if not facing_in else row - 1, 73))
		for k in 4:
			var sd: Array = sides[k]
			var from: Vector2 = sd[0]
			var along: Vector2 = sd[1]
			var outw: Vector2 = sd[3]
			# Along the side.
			var s := _h(seed, row * 8 + k, 71) * float(qd.gap[1]) + pad * 0.5
			while s < float(sd[2]):
				var lot := _lot(qd, st)
				if row < tall.size():
					_tall_lot(lot, tall[row], tall_w, dmax)
				var w: float = lot.w
				var dp: float = lot.dp
				var at := s + w * 0.5
				s += w + float(lot.gap)
				if s - float(lot.gap) + pad * 0.5 > float(sd[2]):
					continue
				# A row's fronts stand in line on its lane; its backs wander.
				var oc := off + dp * 0.5 if facing_in else off + dmax - dp * 0.5
				if lot.yard:
					# Issue #1157: an empty lot, open to its lane (StreetScenes puts a scene in some).
					if not scout and _lot_fits(q, from + along * at + outw * oc, outw, dp, w, keep, 1.0):
						(out.yards as Array).append({ "at": from + along * at + outw * oc, "u": outw, "front": -outw if facing_in else outw,
							"w": w, "dp": dp, "row": row })
						_quarter_yard(kits, mats, frame, q, from + along * at + outw * oc, outw, lot, facing_in, far, only, ns, row)
					continue
				lot["row"] = row
				lot["lane"] = lane_w
				_quarter_home(kits, mats, frame, q, out, from + along * at + outw * oc, outw, lot, facing_in, far, only, ns, keep)
			# Round the corner at the side's end: the next side's first corner.
			var corner: Vector2 = (sides[(k + 1) % 4] as Array)[0]
			var a0 := outw.angle()
			var a := 0.0
			while a < PI * 0.5:
				var lot := _lot(qd, st)
				if row < tall.size():
					# Round a corner a block is a home's width and a little shallower:
					# a wide box's back corners would reach into the row behind.
					_tall_lot(lot, tall[row], 1.0, dmax - float(qd.get("tall_corner_cut", 1.5)))
				var w: float = lot.w
				var dp: float = lot.dp
				var oc := off + dp * 0.5 if facing_in else off + dmax - dp * 0.5
				# The angle a home takes is by its inner face (its corners must not cross).
				var inner := oc - dp * 0.5
				if inner < (w + pad) * 0.5 + 0.5:
					break
				var half := asin(minf(1.0, (w + pad) * 0.5 / inner))
				var ac := a + half
				a += 2.0 * half + float(lot.gap) / inner
				if a - float(lot.gap) / inner > PI * 0.5 or lot.yard:
					continue
				var u := Vector2.from_angle(a0 + ac)
				if row == 0:
					# The wall street turns a square corner: nothing stands in it.
					var nx: Vector2 = (sides[(k + 1) % 4] as Array)[3]
					var in_corner := false
					for sgn in [-0.5, 0.5]:
						var v: Vector2 = u * inner + u.orthogonal() * w * float(sgn)
						if v.dot(outw) < off and v.dot(nx) < off:
							in_corner = true
					if in_corner:
						continue
				lot["row"] = row
				lot["lane"] = lane_w
				_quarter_home(kits, mats, frame, q, out, corner + u * oc, u, lot, facing_in, far, only, ns, keep)
		# Back to back, then a lane.
		off += dmax + (back if facing_in else lerpf(float(qd.lane_m[0]), float(qd.lane_m[1]), _h(seed, row, 73)))
		row += 1
	return out


## An empty lot's yard (issue #1251): a low wall round three sides in the
## street's own wall, open to its lane, a tree in a back corner. Near only.
static func _quarter_yard(kits: Array, mats: LookMaterials, frame: Transform3D, q: Dictionary, p: Vector2, u: Vector2,
		lot: Dictionary, facing_in: bool, far: bool, only: int, ns: int, row: int) -> void:
	if far or Facade.off:
		return
	var sec := sector_of(p - (q.centre as Vector2), ns)
	if only >= 0 and sec != only:
		return
	var kit = kits[sec if only < 0 else 0]
	var n: int = lot.n
	kit._xf = frame * Transform3D(Basis(Vector3.UP, -u.angle() + (PI if facing_in else 0.0)), Vector3(p.x, float(q.y), p.y))
	Chunks.yard(kit, Chunks.paints(facade_pal(kit, mats, "stone"), n, home_mat(mats, n, (row + 1) / 2, float(q.y)), door_mat(kit, n)),
		float(lot.w), float(lot.dp))


## The next lot of a row: { w, dp, gap, yard, n }.
static func _lot(qd: Dictionary, st: Dictionary) -> Dictionary:
	st.n = int(st.n) + 1
	var n: int = st.n
	return { "n": n,
		"w": snappedf(lerpf(float(qd.width[0]), float(qd.width[1]), _h(n, 0, 72)), 0.5),
		"dp": snappedf(lerpf(float(qd.depth[0]), float(qd.depth[1]), _h(n, 1, 72)), 0.5),
		"gap": lerpf(float(qd.gap[0]), float(qd.gap[1]), _h(n, 2, 72)),
		"yard": _h(n, 3, 72) < float(qd.yard_share) }


## A lot of a tall row: wider, the row's full depth, never a yard, and its
## storeys ([from, to]).
static func _tall_lot(lot: Dictionary, storeys: Array, wider: float, depth: float) -> void:
	lot["w"] = snappedf(float(lot.w) * wider, 0.5)
	lot["dp"] = depth
	lot["yard"] = false
	lot["storeys"] = storeys


## How far `p` is outside `r` (0 inside it).
static func _rect_dist(r: Rect2, p: Vector2) -> float:
	return Vector2(maxf(maxf(r.position.x - p.x, p.x - r.end.x), 0.0), maxf(maxf(r.position.y - p.y, p.y - r.end.y), 0.0)).length()


## Whether a lot `dp` x `w` at `p` (its depth along `u`) is whole inside the
## rim's walk, off the gates' avenues and off `q.clear` (and, `h` tall, `keep`).
static func _lot_fits(q: Dictionary, p: Vector2, u: Vector2, dp: float, w: float, keep, h: float) -> bool:
	var qd: Dictionary = data().quarter
	var c: Vector2 = q.centre
	var tier: Dictionary = q.tier
	var top := float(tier.top)
	var t := u.orthogonal()
	# Inside the rim's walk: every corner of it.
	var edge := float(qd.edge_m) + float(qd.terrace.inset_m)
	for sx in [-0.5, 0.5]:
		for sz in [-0.5, 0.5]:
			var pc: Vector2 = p + u * dp * sx + t * w * sz - c
			if pc.length() + edge > RockMountain.wall(tier, pc.angle(), top):
				return false
	# Off the avenues out from the gates.
	var street := float(qd.wall_street_m)
	var ave := float(qd.avenue_m) * 0.5
	for g in q.gates:
		var v: Vector2 = p - (g[0] as Vector2)
		var gd: Vector2 = g[1]
		var perp := gd.orthogonal()
		var reach := absf(perp.dot(u)) * dp * 0.5 + absf(perp.dot(t)) * w * 0.5
		if v.dot(gd) > -street and absf(v.dot(perp)) < ave + reach:
			return false
	for cr in q.clear:
		if (cr as Rect2).grow(Vector2(dp, w).length() * 0.5).has_point(p):
			return false
	return h <= 0.0 or not in_keep(keep, p, u.angle(), Vector2(dp, w) * 0.5, float(q.y) + h)


## One home of the quarter at `p`, its back or its door (`facing_in`) to the
## town along `u` (out from the wall): built if it is whole inside the rim's
## walk, off the gates' avenues, off `q.clear` and `keep`.
static func _quarter_home(kits: Array, mats: LookMaterials, frame: Transform3D, q: Dictionary, out: Dictionary,
		p: Vector2, u: Vector2, lot: Dictionary, facing_in: bool, far: bool, only: int, ns: int, keep) -> void:
	var qd: Dictionary = data().quarter
	var c: Vector2 = q.centre
	var y := float(q.y)
	var w: float = lot.w
	var dp: float = lot.dp
	var n: int = lot.n
	if not _lot_fits(q, p, u, dp, w, keep, 0.0):
		return
	var heights: Array = qd.heights
	var kinds: Array = qd.looks
	var kind_sum := 0.0
	for k in kinds:
		kind_sum += float(k[1])
	var level := int(_h(n, 4, 72) * float(heights.size())) % heights.size()
	var h := float(heights[level])
	var pick := _h(n, 5, 72) * kind_sum
	var kind := str(kinds[0][0])
	for k in kinds:
		pick -= float(k[1])
		if pick < 0.0:
			kind = str(k[0])
			break
	# A tall row's lot is a city block in the stone look, so many storeys.
	var storeys: Array = lot.get("storeys", [])
	var is_block := storeys.size() >= 2
	if is_block:
		var span := maxi(1, int(storeys[1]) - int(storeys[0]) + 1)
		h = float(data().floor_m) * float(int(storeys[0]) + int(_h(n, 4, 72) * float(span)) % span)
		kind = "block"
	var ac := u.angle()
	if out.has("scout"):
		# (A home's lot is offered as the shop house it would become.)
		var hh := h if is_block else float(data().floor_m) * 3.0
		if not in_keep(keep, p, ac, Vector2(dp, w) * 0.5, y + hh):
			Plans.scout(out.scout, q, p, u, dp, w, hh, int(lot.get("row", 0)), float(data().floor_m), n)
		return
	if not is_block and (out.get("shop_ns", {}) as Dictionary).has(n):
		# Issue #1253: a home's lot beside a market that a stall's shop takes is a
		# shop house: a block of three storeys on the home's own footprint.
		is_block = true
		h = float(data().floor_m) * 3.0
		kind = "block"
	if in_keep(keep, p, ac, Vector2(dp, w) * 0.5, y + h + (float(qd.upper_m) if kind == "stepped" else 0.0)):
		return
	var sec := sector_of(p - c, ns)
	out.homes += 1
	if is_block:
		out["blocks"] = int(out.get("blocks", 0)) + 1
	if only >= 0 and sec != only:
		return
	var kit = kits[sec if only < 0 else 0]
	var bx := Transform3D(Basis(Vector3.UP, -ac + (PI if facing_in else 0.0)), Vector3(p.x, y, p.y))
	kit._xf = frame * bx
	if is_block:
		# Its wall is one of a few of the stone look's (`tall_walls`: which), so
		# the far quarter stays a handful of meshes a wedge.
		var ws := walls_of("stone")
		var picks: Array = qd.get("tall_walls", [0])
		var bi := n * ws.size() + int(picks[n % picks.size()]) % ws.size()
		var wm := wall_mat(mats, "stone", bi)
		_bodies[wm.get_instance_id()] = true           # a block's body throws a shadow, as a home's
		var bm := part_mat(mats, "stone", "base")
		if bm != null:
			_bodies[bm.get_instance_id()] = true
		# Issue #1252: a block beside a market may give a corner of its ground
		# floor to a shop (a stall's "shop": HeightsPlans).
		var fl := float(data().floor_m)
		var room := Plans.room_for(q, p, u, dp, w, h, int(lot.get("row", 0)), bx, fl, n, out.get("shop_lots"))
		# Issue #1263: its bustle, and two more of the row's walls for a gable
		# advert (painted in the street's own paints, near and far).
		var sg := _quarter_signs(q, p, u, dp, w, lot, bx, not room.is_empty())
		if not sg.is_empty():
			sg["walls"] = [wall_mat(mats, "stone", int(picks[(n + 1) % picks.size()]) % ws.size()),
				wall_mat(mats, "stone", int(picks[(n + 2) % picks.size()]) % ws.size())]
			if not room.is_empty():
				sg["kind"] = Signs.kind_of_room(q, room, bi)
		if far:
			kit.part(kit.box(dp, h, w), wm, Vector3(0, h * 0.5, 0))
			if not sg.is_empty():
				_block_signs(kit, mats, "stone", bi, dp, w, h, 0.0, wm, sg, {}, true)
		else:
			# One collider a block: its body. (The parapet's four are on a roof
			# nobody walks; render rules, few colliders.)
			var s0: int = (kit._solids as Array).size()
			block(kit, mats, frame * bx, dp, w, h, "stone", bi, false, false, room, sg)
			(kit._solids as Array).resize(s0 + 1)
			var marks := 0
			if not room.is_empty():
				var paints := Chunks.paints(facade_pal(kit, mats, "stone"), n, wm, door_mat(kit, n))
				if not sg.is_empty():
					paints["x"] = Signs.paint_x(kit, facade_pal(kit, mats, "stone"), str(sg.way), int(sg.kind), sg.walls)
				Plans.build(kit, mats, frame * bx, room, dp, w, h, fl, bm if bm != null else wm, paints)
				if not sg.is_empty():
					# A walk-in is marked: the sign over its door (the plan's front), a
					# blade and an arrow or a banner beside it.
					var mark := Signs.walk_in(kit, paints, Chunks.face_of(2 if float(room.s) > 0.0 else 3, dp, w)[0], dp,
						Plans.opening(room), h)
					mark["plan"] = str(room.id)
					(out.walkins as Array).append(mark)
					for mk in ["over", "blade", "beside"]:
						marks += 1 if str(mark[mk]) != "" else 0
			if not sg.is_empty():
				(out.signs as Array).append({ "row": int(lot.get("row", 0)), "b": float(sg.b), "n": int(sg.get("n", 0)) + marks, "block": true })
		if room.is_empty():
			(out.boxes as Array).append([bx * Transform3D(Basis.IDENTITY, Vector3(0, h * 0.5, 0)), Vector3(dp, h, w)])
		else:
			# The room is hollow to the ship's ground too: its body, what is left
			# of its ground floor and the plan's own walls.
			for b in Plans.solids(room, dp, w, h, fl).boxes:
				(out.boxes as Array).append([bx * (b[0] as Transform3D), b[1]])
			(out.shops as Array).append(Plans.record(room, bx))
		return
	# Its street: the pair of rows it stands in (they face the same lane).
	var sgh := {} if far else _quarter_signs(q, p, u, dp, w, lot, bx, false)
	for b in home(kit, mats, dp, w, h, n, (int(lot.get("row", 0)) + 1) / 2, kind, y, far, float(lot.get("lane", 0.0)),
			float(sgh.get("b", -1.0)), str(sgh.get("way", ""))):
		(out.boxes as Array).append([bx * (b[0] as Transform3D), b[1]])
	if not sgh.is_empty():
		(out.signs as Array).append({ "row": int(lot.get("row", 0)), "b": float(sgh.b), "n": home_signs, "block": false })


## Issue #1263: a quarter building's bustle and what its signs need to know of
## its street (HeightsSigns.quarter): { b, open, way, across (the wall street
## before a first-row block, to a pole by the town's wall; none round a
## corner, where the street turns), lane }. {} with the signs off.
static func _quarter_signs(q: Dictionary, p: Vector2, u: Vector2, dp: float, w: float, lot: Dictionary, bx: Transform3D, walk_in: bool) -> Dictionary:
	if Signs.off or Facade.off:
		return {}
	var qd: Dictionary = data().quarter
	var row := int(lot.get("row", 0))
	var sg := Signs.quarter(q, p, u, dp, w, row, bx, float(qd.wall_street_m), float(qd.avenue_m) * 0.5, walk_in)
	sg["way"] = Signs.quarter_way(q)
	if row == 0 and absf(absf(u.x) - absf(u.y)) > 0.999:
		sg["across"] = float(qd.wall_street_m) - 0.5
	elif row > 0:
		sg["lane"] = float(lot.get("lane", 0.0))
	return sg


## Which of the quarter's walls home `i` on street `street` wears: a street
## picks from `per_street` of them in a row, and the next street starts
## `street_step` further down the list, so a street has its own colours and
## the next one is a little different. The same home, the same wall.
static func home_spec(i: int, street: int) -> Array:
	var qd: Dictionary = data().quarter
	var ws: Array = qd.walls
	var span := clampi(int(qd.get("per_street", ws.size())), 1, ws.size())
	return ws[(maxi(street, 0) * int(qd.get("street_step", 1)) + absi(hash([i, 77])) % span) % ws.size()]


## A home's wall ([kind, colour, band colour, band height]): the dirt rises
## from `ground_y` (the top's floor, in the frame) and its painted band is that
## high over it.
static func home_mat(mats: LookMaterials, i: int, street: int, ground_y: float) -> Material:
	var w := home_spec(i, street)
	var opt := { "ground_y": ground_y }
	if w.size() > 3 and Color.html_is_valid(str(w[2])):
		opt["band"] = Color(str(w[2]))
		opt["band_y"] = ground_y + float(w[3])
	var m := surface(mats, [w[0], w[1]], opt)
	_bodies[m.get_instance_id()] = true
	return m


## A home's plain door and the visor over it: one of the quarter's `doors`.
static func door_mat(kit, i: int) -> Material:
	var ds: Array = data().quarter.get("doors", [])
	return surface(kit.mats, ds[absi(hash([i, 78])) % ds.size()]) if not ds.is_empty() else kit.panel


## Only a home's body throws a shadow: its door, visor, windows and parapet sit
## on that body, and a shadow pass a home for each of them is what a top of a
## thousand homes can not pay (render rules: budget what is drawn).
static var _bodies := {}
static func body_shadows_only(root: Node3D) -> int:
	var off := 0
	for ch in root.find_children("*", "GeometryInstance3D", true, false):
		var gi := ch as GeometryInstance3D
		var m: Material = gi.material_override
		if m == null or not _bodies.has(m.get_instance_id()):
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			off += 1
	return off


## One small home in the kit's frame (its base on the origin, +X its door
## side), `lx` deep and `lz` wide: the town's huts in a few boxes, with the
## town's own door and window. `kind`: block (a flat roof behind a parapet),
## stepped (an upper storey at the back, a terrace in front of it), long (a
## barrel roof), round (a drum under a dome). `street`: which of the quarter's
## streets it is on (home_spec: its wall); `ground_y`: the floor it stands on,
## in the frame. `far`: one plain box in the same wall. What stands in the
## ship's ground: [[Transform3D in the home's frame, size]]. `bustle` (issue
## #1263; -1: not known) leans its signs' weights, `way` paints them
## (HeightsSigns); `home_signs` is how many the last home built carries.
static var home_signs := 0
static func home(kit, mats: LookMaterials, lx: float, lz: float, h: float, i: int, street: int, kind: String,
		ground_y: float, far := false, lane := 0.0, bustle := -1.0, way := "") -> Array:
	home_signs = 0
	var qd: Dictionary = data().quarter
	var out: Array = [[Transform3D(Basis.IDENTITY, Vector3(0, h * 0.5, 0)), Vector3(lx, h, lz)]]
	var mat := home_mat(mats, i, street, ground_y)
	if far:
		kit.part(kit.box(lx, h, lz), mat, Vector3(0, h * 0.5, 0))
		return out
	var at: Transform3D = kit._xf
	var front := lx * 0.5
	var dz := clampf((_h(i, 6, 74) - 0.5) * (lz - 2.4), -lz * 0.5 + 1.2, lz * 0.5 - 1.2)
	if kind == "round":
		var win_y := minf(h * 0.58, h - 1.0)
		var r := minf(lx, lz) * 0.5
		kit.part(kit.cyl(r * 0.97, r, h, 14), mat, Vector3(0, h * 0.5, 0))
		kit.part(kit.ball(snappedf(r * 0.86, 0.25), snappedf(r * 0.5, 0.25), true, 12), mat, Vector3(0, h, 0))
		kit.part(kit.cyl(0.22, 0.32, 0.35, 8), kit.trim, Vector3(0, h + snappedf(r * 0.5, 0.25) + 0.1, 0))
		_home_door(kit, TownBuildings.on_round(r - 0.04, 0, 0.0), i)
		if _h(i, 7, 74) < float(qd.window_share):
			kit.window(TownBuildings.on_round(r - 0.02, win_y, 0.9), 0.9, 0.55)
		out[0] = [Transform3D(Basis.IDENTITY, Vector3(0, h * 0.5, 0)), Vector3(r * 1.7, h, r * 1.7)]
		out.append([Transform3D(Basis.IDENTITY, Vector3(0, h + r * 0.2, 0)), Vector3(r * 1.2, r * 0.4, r * 1.2)])
	else:
		# Its box, then its chunks (issue #1251): the recipe picks them by a hash
		# of the home, the street leans the pick (Chunks.home_plan).
		var hb := h - 0.6 if kind == "long" else h
		kit.part(kit.box(lx, hb, lz), mat, Vector3(0, hb * 0.5, 0))
		out[0] = [Transform3D(Basis.IDENTITY, Vector3(0, hb * 0.5, 0)), Vector3(lx, hb, lz)]
		var plan := Chunks.home_plan(i, kind, street, lz, hb, dz, lane, bustle)
		home_signs = Signs.count_home(plan)
		var roof_at := Transform3D(Basis.IDENTITY, Vector3(0, hb, 0))
		var roof_w := lz
		var roof_d := lx
		var upper = null
		match kind:
			"stepped":
				# The upper storey at the back, a terrace in front of it.
				var up := float(qd.upper_m)
				var ux := snappedf(lx * 0.5, 0.5)
				var uz := snappedf(lz * 0.64, 0.5)
				var cx := -lx * 0.5 + ux * 0.5 + 0.2
				kit.part(kit.box(ux, up, uz), mat, Vector3(cx, hb + up * 0.5, 0))
				kit.part(kit.box(ux + 0.3, 0.18, uz + 0.3), kit.trim, Vector3(cx, hb + up + 0.09, 0))
				kit.part(kit.box(0.22, 0.45, lz - 0.1), mat, Vector3(front - 0.16, hb + 0.225, 0))
				upper = TownBuildings.on_wall(cx + ux * 0.5, hb + up * 0.55, 0)
				# (The terrace: from the upper storey's front to the home's.)
				roof_d = lx - ux - 0.2
				roof_at = Transform3D(Basis.IDENTITY, Vector3(front - roof_d * 0.5, hb, 0))
				out.append([Transform3D(Basis.IDENTITY, Vector3(cx, hb + up * 0.5, 0)), Vector3(ux, up, uz)])
			"long":
				# A roof along the long side: a barrel, or a tiled gable.
				var long_z := lz >= lx
				var vr := snappedf(minf(lx, lz) * 0.46, 0.25)
				var length := maxf(lx, lz) - 0.3
				if not long_z:
					roof_at = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, hb, 0))
					roof_w = lx
					roof_d = lz
				out.append([Transform3D(Basis.IDENTITY, Vector3(0, hb + vr * 0.35, 0)),
					Vector3(vr * 1.4, vr * 0.7, length) if long_z else Vector3(length, vr * 0.7, vr * 1.4)])
			_:
				# A flat roof behind a parapet, something standing on it.
				var pt := 0.22
				var ph := 0.45
				kit.part(kit.box(lx, ph, pt), mat, Vector3(0, hb + ph * 0.5, lz * 0.5 - pt * 0.5))
				kit.part(kit.box(lx, ph, pt), mat, Vector3(0, hb + ph * 0.5, -lz * 0.5 + pt * 0.5))
				kit.part(kit.box(pt, ph, lz - 2.0 * pt), mat, Vector3(front - pt * 0.5, hb + ph * 0.5, 0))
				kit.part(kit.box(pt, ph, lz - 2.0 * pt), mat, Vector3(-front + pt * 0.5, hb + ph * 0.5, 0))
		var paints := Chunks.paints(facade_pal(kit, mats, "stone"), i, mat, door_mat(kit, i))
		if way != "":
			paints["x"] = Signs.paint_x(kit, facade_pal(kit, mats, "stone"), way, Signs.kind_of(i))
		if Facade.off:
			Chunks.hang(kit, paints, "panel", TownBuildings.on_wall(front, 0, dz))
			if kind == "long":
				Chunks.hang(kit, paints, "barrel", roof_at, roof_w, roof_d, hb)
		else:
			Chunks.home(kit, paints, plan, lx, lz, hb, lane, roof_at, roof_w, roof_d, upper)
	for b in out:
		kit.add_collider(at * (b[0] as Transform3D), b[1])
	return out


## A home's door on the wall frame `on` (+X out of the wall, its foot on the
## origin): the town's arched door on `door_share` of them, a plain one on the
## rest (a frame, a panel 2 cm prouder, the same light bar), a sixth the
## triangles.
static func _home_door(kit, on: Transform3D, i: int) -> void:
	if _h(i, 9, 74) < float(data().quarter.door_share):
		kit.door(on)
		return
	kit._at(on, kit.box(0.12, 2.3, 1.7), kit.trim, Vector3(0.02, 1.15, 0))
	kit._at(on, kit.box(0.1, 2.1, 1.3), door_mat(kit, i), Vector3(0.05, 1.05, 0))
	kit._at(on, kit.box(0.04, 0.08, 0.9), kit.door_glow, Vector3(0.12, 1.85, 0))


## The quarter's streets painted on its paving (`plan`: QuarterStreets.plan):
## a thin slab a stretch of the wall street and of every avenue, and one a
## square, each in its own surface (floors: wall_street, avenue, square). The
## lanes are the paving itself. Each kind lies at its own height over the
## paving, so where an avenue crosses the wall street no two share a plane
## (RENDER_RULES 7b); what walks there stands on the paving under it. A
## forecourt (`q.forecourts`: the ground out front of the town's gate, which
## the town leaves as sand) is paved the same way, over them all. `only`:
## one wedge's. How many slabs.
const STREET_LIFT := { "wall": 0.02, "avenue": 0.035, "square": 0.05, "forecourt": 0.065 }
static func street_paint(kit, mats: LookMaterials, frame: Transform3D, q: Dictionary, plan: Dictionary, only := -1) -> int:
	var ns := int(data().far.sectors)
	var c: Vector2 = q.centre
	var y := float(q.y)
	var made := 0
	use_frame(frame)
	for st in plan.get("stretches", []):
		var kind := str(st.kind)
		if not STREET_LIFT.has(kind):
			continue
		var a: Vector2 = st.a
		var b: Vector2 = st.b
		var length := a.distance_to(b)
		if length < 1.0:
			continue
		var mat := floor_mat(mats, "wall_street" if kind == "wall" else kind)
		var lift := float(STREET_LIFT[kind])
		var dir := (b - a) / length
		# In pieces of 24 m or so, each in the wedge its middle is in.
		var n := maxi(1, int(ceil(length / 24.0)))
		var piece := snappedf(length / float(n), 0.01)
		for i in n:
			var m := a + dir * (float(i) + 0.5) * length / float(n)
			if only >= 0 and sector_of(m - c, ns) != only:
				continue
			kit._xf = frame * Transform3D(Basis(Vector3.UP, atan2(-dir.y, dir.x)), Vector3(m.x, y, m.y))
			kit.part(kit.box(piece, 0.1, float(st.w)), mat, Vector3(0, lift - 0.05, 0))
			made += 1
	for sq in plan.get("squares", []):
		var r: Rect2 = sq.rect
		var m := r.get_center()
		if only >= 0 and sector_of(m - c, ns) != only:
			continue
		kit._xf = frame * Transform3D(Basis.IDENTITY, Vector3(m.x, y, m.y))
		kit.part(kit.box(snappedf(r.size.x, 0.01), 0.1, snappedf(r.size.y, 0.01)), floor_mat(mats, "square"), Vector3(0, float(STREET_LIFT.square) - 0.05, 0))
		made += 1
	for fc in q.get("forecourts", []):
		# In pieces of 24 m or so along its length, each in the wedge its middle is in.
		var r: Rect2 = fc
		var long_z := r.size.y >= r.size.x
		var length := r.size.y if long_z else r.size.x
		var n := maxi(1, int(ceil(length / 24.0)))
		var piece := snappedf(length / float(n), 0.01)
		for i in n:
			var t := (float(i) + 0.5) * length / float(n)
			var m := r.position + (Vector2(r.size.x * 0.5, t) if long_z else Vector2(t, r.size.y * 0.5))
			if only >= 0 and sector_of(m - c, ns) != only:
				continue
			kit._xf = frame * Transform3D(Basis.IDENTITY, Vector3(m.x, y, m.y))
			kit.part(kit.box(snappedf(r.size.x, 0.01) if long_z else piece, 0.1, piece if long_z else snappedf(r.size.y, 0.01)),
				floor_mat(mats, "forecourt"), Vector3(0, float(STREET_LIFT.forecourt) - 0.05, 0))
			made += 1
	return made


## How far the top's paving reaches at angle `a` from its middle: `inset`
## inside the rock's rim.
static func terrace_edge(q: Dictionary, a: float) -> float:
	var tier: Dictionary = q.tier
	return RockMountain.wall(tier, a, float(tier.top)) - float(data().quarter.terrace.inset_m)


## The top's paving round the town's wall, one piece, out to the rim: the
## streets the quarter stands on, level with the town's own floor (the sand
## lies under it: PlanetSphere.crown_under), butted to the wall and the gate's
## apron (`q.hole`), with a skirt down to the rock's own top. In the rock's frame.
static func terrace_mesh(q: Dictionary) -> ArrayMesh:
	var td: Dictionary = data().quarter.terrace
	var rect: Rect2 = q.get("hole", q.rect)
	var c: Vector2 = q.centre
	var y := float(q.y)
	var y0 := y - float(td.thick_m)
	var n := int(td.segments)
	var angles: Array = []
	for i in n:
		angles.append(TAU * float(i) / float(n) - PI)
	for corner in [rect.position, rect.end, Vector2(rect.position.x, rect.end.y), Vector2(rect.end.x, rect.position.y)]:
		angles.append((corner - c).angle())
	angles.sort()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var ring: Array = []                  # [inner, outer] at each angle
	for a: float in angles:
		var dir := Vector2.from_angle(a)
		var tx := ((rect.end.x if dir.x > 0.0 else rect.position.x) - c.x) / dir.x if absf(dir.x) > 1e-6 else INF
		var tz := ((rect.end.y if dir.y > 0.0 else rect.position.y) - c.y) / dir.y if absf(dir.y) > 1e-6 else INF
		# (A hole that reaches the rim, an outpost's yard on a village's top:
		# nothing is paved past the edge.)
		var edge := terrace_edge(q, a)
		var pi: Vector2 = c + dir * minf(minf(tx, tz), edge)
		var po: Vector2 = c + dir * edge
		ring.append([Vector3(pi.x, y, pi.y), Vector3(po.x, y, po.y)])
	for i in ring.size():
		var p: Array = ring[i]
		var p2: Array = ring[(i + 1) % ring.size()]
		if (p[0] as Vector3).distance_squared_to(p2[0]) < 1e-8 and (p[1] as Vector3).distance_squared_to(p2[1]) < 1e-8:
			continue                              # a corner's angle that was on the round too
		LookMeshKit.add_quad(st, p[0], p2[0], p2[1], p[1], Vector3.UP)
		var o: Vector3 = p[1]
		var o2: Vector3 = p2[1]
		var outw := Vector3(o.x + o2.x - 2.0 * c.x, 0.0, o.z + o2.z - 2.0 * c.y).normalized()
		LookMeshKit.add_quad(st, o, o2, Vector3(o2.x, y0, o2.z), Vector3(o.x, y0, o.z), outw)
	st.generate_normals()
	return st.commit()


## The paving as boxes for the ship's ground (what walks on it stands on the
## mesh itself; these are not drawn, so they lap): [[Transform3D in the rock's
## frame, size]]. Rows `row_m` deep across the top, clear of the town and its
## apron (`q.hole`), as far as fits inside the paving's edge, then a box a
## sector from inside what the rows cover out to that edge (the middle of the
## edge's reach across the sector: the rock's rim is ragged).
static func terrace_boxes(q: Dictionary) -> Array:
	var td: Dictionary = data().quarter.terrace
	var c: Vector2 = q.centre
	var hole: Rect2 = q.get("hole", q.rect)
	var n := int(td.solid_sectors)
	var thick := float(td.thick_m)
	var y := float(q.y) - thick * 0.5
	var g := maxf(float(td.get("row_m", 20.0)), 2.0)
	var reach := INF                              # the paving's nearest edge
	for i in n * 4:
		reach = minf(reach, terrace_edge(q, TAU * float(i) / float(n * 4)))
	reach -= 1.0
	var out: Array = []
	# A row from z0 to z1 (from the middle) holds x out to where its far side
	# meets `reach`; the rows beside the hole stop at it.
	var row := func(z0: float, z1: float, beside: bool) -> void:
		var far := maxf(absf(z0), absf(z1))
		if far >= reach or z1 - z0 < 0.01:
			return
		var x := sqrt(reach * reach - far * far)
		var runs: Array = [[-x, x]]
		if beside:
			runs = [[-x, hole.position.x - c.x], [hole.end.x - c.x, x]]
		for r in runs:
			if float(r[1]) - float(r[0]) < 0.5:
				continue
			out.append([Transform3D(Basis.IDENTITY, Vector3(c.x + (float(r[0]) + float(r[1])) * 0.5, y, c.y + (z0 + z1) * 0.5)),
				Vector3(float(r[1]) - float(r[0]), thick, z1 - z0)])
	var h0 := hole.position.y - c.y
	var h1 := hole.end.y - c.y
	row.call(h0, h1, true)
	var z := h1
	while z < reach:
		row.call(z, minf(z + g, reach - 0.01), false)
		z += g
	z = h0
	while z > -reach:
		row.call(maxf(z - g, -reach + 0.01), z, false)
		z -= g
	# What the rows cover for sure: every point this far from the middle.
	var covered := sqrt(maxf(reach * reach - 2.0 * g * reach, 1.0))
	var r0 := minf(float(q.rim), covered) - float(td.lap_m)
	for i in n:
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(i + 1) / float(n)
		var lo := INF
		var hi := 0.0
		for k in 5:
			var te := terrace_edge(q, lerpf(a0, a1, float(k) / 4.0))
			lo = minf(lo, te)
			hi = maxf(hi, te)
		var r1 := (lo + hi) * 0.5
		if r1 < r0 + 1.0:
			continue
		var am := (a0 + a1) * 0.5
		var mid: Vector2 = c + Vector2.from_angle(am) * (r0 + r1) * 0.5
		out.append([Transform3D(Basis(Vector3.UP, -am), Vector3(mid.x, y, mid.y)),
			Vector3(r1 - r0, thick, 2.0 * r1 * tan(PI / float(n)) + 0.2)])
	return out


# ---------------------------------------------------------------- sectors

## A centre is built as wedges round its middle (far.sectors of them), a kit a
## wedge, so only the wedges near the camera draw in full: the wedge that `p`
## (in the centre's frame) falls in.
static func sector_of(p: Vector2, n: int) -> int:
	if n <= 1:
		return 0
	return int(fposmod(p.angle(), TAU) / TAU * float(n)) % n


## Shows `near` up to far.far_m and `far` past it. The two are measured from
## one box (the union of everything under both), so every mesh of a wedge swaps
## at the same step. How many things it set.
static func far_swap(near: Node3D, far: Node3D) -> int:
	var box := wedge_box(far)
	return set_range(near, box, false) + set_range(far, box, true)


## The box round everything drawn under `root` (in its parent's space): what a
## wedge's two versions are measured from. The far version has every body the
## near one has, so its box does for both.
static func wedge_box(root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for ch in root.find_children("*", "GeometryInstance3D", true, false):
		var gi := ch as GeometryInstance3D
		var b: AABB = gi.transform * gi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


## Everything drawn under `root` measured from `box`: shown past far.far_m (`far`)
## or up to it. How many things it set.
static func set_range(root: Node3D, box: AABB, far: bool) -> int:
	var fr: Dictionary = data().far
	var n := 0
	for ch in root.find_children("*", "GeometryInstance3D", true, false):
		var gi := ch as GeometryInstance3D
		gi.custom_aabb = gi.transform.affine_inverse() * box
		if far:
			gi.visibility_range_begin = float(fr.far_m)
			gi.visibility_range_begin_margin = float(fr.margin_m)
		else:
			gi.visibility_range_end = float(fr.far_m)
			gi.visibility_range_end_margin = float(fr.margin_m)
		n += 1
	return n


# ---------------------------------------------------------------- a centre

## Dress a centre's rock (`plan`, a RockMountain plan standing in `frame`) with
## the city: see the top of this file. `style` is the centre's look; shelves
## under `noir_below_y` m are noir whatever it is (the Crown's Underways). The
## top shelf is left clear (the port on the Crown, a square elsewhere) but for
## its rail. `low_kit`: what stands with its top under `low_y` goes to that kit
## instead (the Crown: its plateau hides those from the port's streets, so they
## are a node of their own that is not drawn from up there). { blocks, walks, rails }.
static func dress_centre(kits: Array, mats: LookMaterials, plan: Dictionary, frame: Transform3D, style: String,
		noir_below_y: float, seed: int, far := false, only := -1, gate_keep := 0.0, keep = [],
		low_kit = null, low_y := -INF, ground := Callable(), lifts := [], rail_gaps := [], towers: Array = []) -> Dictionary:
	var d := data()
	var bk: Dictionary = d.block
	# The lifts between shelves (lift_spots): no block where a tube stands, nor
	# along the edge where its door or deck meets a street; no rail across a deck.
	var tube_arcs := {}
	var land_arcs := {}
	# Issue #1256: a stair street (stair_spots, in `lifts` with `stair` set) takes
	# the plots it stands on: a block there is left out, the others keep theirs.
	var stair_arcs := {}
	for l in lifts:
		var arcs: Dictionary = stair_arcs if (l as Dictionary).has("stair") else tube_arcs
		if not arcs.has(int(l.k)):
			arcs[int(l.k)] = []
		if not land_arcs.has(int(l.k) + 1):
			land_arcs[int(l.k) + 1] = []
		(arcs[int(l.k)] as Array).append([float(l.a), float(l.half)])
		(land_arcs[int(l.k) + 1] as Array).append([float((l as Dictionary).get("land_a", l.a)), float(l.land_half)])
	var wk: Dictionary = d.walk
	use_frame(frame)
	var level := float(d.level_m)
	var fl := float(d.floor_m)
	var tiers: Array = plan.tiers
	var out := { "blocks": 0, "walks": 0, "pipes": 0, "rails": 0, "boxes": [], "fronts": [], "spans": [] }
	var boxes: Array = out.boxes
	# Issue #1157: each shelf block's street front, for the street scenes
	# (StreetScenes.plan_shelves): { k, xf (the block's frame, +X out to the
	# street), lx, lz, door_z, stall (an awning's stall at +Z's end), free (m of
	# street before it), land (a lift's landing before it) }.
	var fronts: Array = out.fronts
	var street_w := float(d.street.width_m)
	var ns := kits.size() if only < 0 else int(d.far.sectors)
	var heights: Array = bk.heights
	var edge_h: Array = bk.edge_heights
	var n_id := seed * 1000
	for k in range(-1 if bool(bk.foot_row) else 0, tiers.size() - 1):
		var y := 0.0 if k < 0 else float(tiers[k].top)
		var st := "noir" if y < noir_below_y - 0.5 else style
		var inner: Dictionary = tiers[k + 1]
		var ic: Vector2 = inner.centre
		var ways: Array = inner.smooth
		var a := _h(seed, k, 20) * TAU
		var end := a + TAU
		var prev := {}
		while a < end:
			n_id += 1
			var wz := snappedf(lerpf(float(bk.width[0]), float(bk.width[1]), _h(n_id, 0, 21)), 1.0)
			var r_in := RockMountain.wall(inner, a, y) + 0.3
			var half := wz * 0.5 / maxf(r_in, 20.0)
			var ac := a + half
			r_in = RockMountain.wall(inner, ac, y) + 0.3
			var r_out := RockMountain.wall(tiers[k], ac, y) if k >= 0 else r_in + float(bk.min_shelf) + 3.0
			var room := r_out - r_in
			var gap := lerpf(float(bk.gap[0]), float(bk.gap[1]), _h(n_id, 1, 21))
			var cave := k < 0 and (plan.get("caves", []) as Array).any(func(ca): return absf(angle_difference(float(ca), ac)) < half + 0.12)
			if room < float(bk.min_shelf) or cave or _in_ways(ways, ac, half + 0.05) or a + 2.0 * half > end \
					or _in_ways(tube_arcs.get(k, []), ac, half + 0.02):
				a += half
				prev = {}
				continue
			var depth := snappedf(clampf(room - float(bk.street_m), float(bk.depth[0]), float(bk.depth[1])), 1.0)
			var hgt := float(heights[absi(hash([n_id, 2])) % heights.size()])
			if k < 0:
				hgt = float(edge_h[absi(hash([n_id, 2])) % edge_h.size()]) + fl * 2.0
			var plaza := is_equal_approx(hgt, level) and k >= 0
			var rm := r_in + depth * 0.5
			var p: Vector2 = ic + Vector2.from_angle(ac) * rm
			# The foot row keeps off the valley's roads and the next rock (a
			# shallower block where that is enough); every row keeps out from under a
			# road in the air that is lower than its roof.
			var kept := in_keep(keep, p, ac, Vector2(depth, wz) * 0.5, y + hgt, k >= 0)
			if kept and k < 0 and depth > float(bk.depth[0]):
				depth = float(bk.depth[0])
				rm = r_in + depth * 0.5
				p = ic + Vector2.from_angle(ac) * rm
				kept = in_keep(keep, p, ac, Vector2(depth, wz) * 0.5, y + hgt)
			# The gate's side (the rock's +X) stays open: a place's lift and its bridge.
			if kept or (gate_keep > 0.0 and p.x > 0.0 and absf(p.y) < gate_keep + wz * 0.5) \
					or _in_ways(stair_arcs.get(k, []), ac, half + 0.3 / maxf(r_in, 20.0)):
				a += 2.0 * half + gap / maxf(r_in, 20.0)
				prev = {}
				continue
			var sec := sector_of(p, ns)
			var mine := only < 0 or sec == only
			var high = kits[sec if only < 0 else 0]
			var kit = low_kit if low_kit != null and y + hgt < low_y else high
			# A foot-row block stands on the ground under it (`ground`: the land's
			# height in the rock's frame, as the shanty's): its base goes down to
			# its lowest corner's ground and its roof stays where it was.
			var base_y := y
			var hb := hgt
			if mine and k < 0 and ground.is_valid():
				var ux := Vector2.from_angle(ac)
				var lo := 0.0
				for cs in SEAT:
					lo = minf(lo, float(ground.call(p + ux * depth * float(cs[0]) + ux.orthogonal() * wz * float(cs[1]))))
				base_y = floorf(lo * 10.0) / 10.0
				hb = hgt - base_y
			var bx := Transform3D(Basis(Vector3.UP, -ac), Vector3(p.x, base_y, p.y))
			# Issue #1257: a works block's ground floor (HeightsWorks.plan: {} for
			# every other look). `site`: its shelf and the street before it (the
			# alley, where a lower row may stand along the edge).
			var free0 := 99.0
			if k >= 0:
				free0 = RockMountain.wall(tiers[k], ac, y) - EDGE_M - rm - depth * 0.5
				if room >= float(bk.second_row_shelf) and _h(n_id, 5, 21) < 0.62:
					free0 = minf(free0, room - EDGE_M - street_w - 0.6 - 6.0 - depth)
			Works.site = { "k": k, "free": free0 }
			var wks: Dictionary = Works.plan(look_of(st), depth, wz, hb, fl, n_id, plaza) if is_noir(st) else {}
			# Issue #1263: its bustle (a ramp's foot or a lift's landing near it on
			# its shelf) and the street before it, for its signs.
			var sg := {}
			if mine and not Signs.off and not Facade.off and (Signs.cfg().get("ways", {}) as Dictionary).has(st):
				var on_street := k < 0 or room < float(bk.second_row_shelf) or _h(n_id, 5, 21) >= 0.62
				sg = Signs.shelf(st, ac, half, rm, ways + ((tiers[k].smooth as Array) if k >= 0 else []), land_arcs.get(k, []), on_street)
				sg["way"] = st
				if k >= 0 and on_street and not _in_ways(land_arcs.get(k, []), ac, half + 0.02):
					var rail_p: Vector2 = (tiers[k].centre as Vector2) + Vector2.from_angle(ac) * (RockMountain.wall(tiers[k], ac, y) - EDGE_M)
					sg["across"] = snappedf((rail_p - p).length() - depth * 0.5 - 0.4, 0.2)
			if mine:
				# (A stone block at the end of its row wears corner stones: issue #1256.)
				Stone.shelf = k >= 0
				Stone.end_block = prev.is_empty() or gap >= float(Stone.recipe().get("end_gap_m", 99.0))
				block(kit, mats, frame * bx, depth, wz, hb, st, n_id, plaza, far, {}, sg)
				Stone.end_block = false
				Stone.shelf = false
				boxes.append([bx * Transform3D(Basis.IDENTITY, Vector3(0, hb * 0.5, 0)), Vector3(depth, hb, wz)])
				Works.hollow(boxes, wks, bx, depth, wz, hb, fl)        # (an open bay is hollow to the ship's ground too)
			out.blocks += 1
			var front_i := -1
			if k >= 0:
				front_i = fronts.size()
				var rail_r: float = RockMountain.wall(tiers[k], ac, y) - EDGE_M
				fronts.append(_front(k, bx, depth, wz, st, n_id, rail_r - rm - depth * 0.5, _in_ways(land_arcs.get(k, []), ac, half + 0.02)))
				Works.note_front(fronts[front_i], wks, { "row": 0, "a": ac, "half": half, "room": room, "h": hgt, "style": st, "i": n_id,
					"joined": not prev.is_empty(), "gap": _in_ways(tiers[k].smooth, ac, half + 0.05) })
			# The market: lines of lanterns from the block across its street to the rail.
			# Lines across its street, to a pole inside the rail: lanterns in the
			# market, a festoon of bulbs elsewhere (facade.line). Never over a
			# shelf wide enough for a lower row along its edge: they would run
			# through it.
			var blk: Dictionary = look_of(st) if is_noir(st) else {}
			var open_street := k >= 0 and (room < float(bk.second_row_shelf) or _h(n_id, 5, 21) >= 0.62)
			if mine and not far and open_street and not Signs.has(sg.get("plan", []), "street"):
				var rail_at: Vector2 = (tiers[k].centre as Vector2) + Vector2.from_angle(ac) * (RockMountain.wall(tiers[k], ac, y) - EDGE_M)
				var across := snappedf((rail_at - p).length() - depth * 0.5 - 0.4, 0.2)
				var fpal := facade_pal(kit, mats, st)
				if _h(n_id, 8, 21) < float(blk.get("line_share", 0.0)):
					if across > 3.0 and across <= float(blk.line_max_m):
						for lz2 in ([-0.3, 0.3] if _h(n_id, 9, 21) < 0.5 else [0.12]):
							lantern_line(kit, mats, frame * bx, depth * 0.5, across, wz * float(lz2), blk, n_id)
				elif _h(n_id, 10, 21) < float(fpal.f.get("line_share", 0.0)) and across > 3.0 and across <= float(fpal.line.max_m) \
						and _clear_front(Facade.scheme(fpal, n_id)):
					Facade.street_line(kit, fpal, frame * bx, depth * 0.5, across, wz * (0.32 if _h(n_id, 11, 21) < 0.5 else -0.32), n_id)
			# A footbridge to the neighbour before it, at the lower roof.
			if not prev.is_empty():
				var p0: Vector2 = ic + Vector2.from_angle(float(prev.a1)) * float(prev.rm)
				var p1: Vector2 = ic + Vector2.from_angle(a) * rm
				var span := p0.distance_to(p1)
				# (A district has its own share of footbridges; the works runs
				# pipes across where there is none.)
				var lk: Dictionary = look_of(st) if is_noir(st) else {}
				var wy := y + minf(hgt, float(prev.h))
				var wkit = low_kit if low_kit != null and wy + 2.0 < low_y else high
				if span > 1.0 and span <= float(wk.max_span) and _h(n_id, 3, 21) < float(lk.get("walk_share", wk.share)):
					if mine:
						walk(wkit, mats, frame, Vector3(p0.x, wy, p0.y), Vector3(p1.x, wy, p1.y), float(wk.width), st, n_id, far)
					out.walks += 1
					if k < 0:                  # (issue #1260: what spans a gap of the foot row, so no stair path climbs through it)
						(out.spans as Array).append([Vector3(p0.x, wy, p0.y), Vector3(p1.x, wy, p1.y)])
					var low := wy - fl * float(wk.drop_floors)
					if low > y + fl * 1.5 and _h(n_id, 4, 21) < float(lk.get("walk_low_share", wk.low_share)):
						if mine:
							walk(wkit, mats, frame, Vector3(p0.x, low, p0.y), Vector3(p1.x, low, p1.y), float(wk.width), st, n_id + 1, far)
						out.walks += 1
				elif span > 1.0 and span <= float(wk.max_span) and _h(n_id, 7, 21) < float(lk.get("pipe_bridge_share", 0.0)):
					if mine:
						pipes(wkit, mats, frame, Vector3(p0.x, wy, p0.y), Vector3(p1.x, wy, p1.y), st, far)
						# Issue #1257: each block's header comes down its end wall to the bridge.
						if not far and not wks.is_empty() and minf(hb, float(prev.hb)) >= fl * 2.0 - 0.01:
							Works.drop(wkit, frame * bx, wz, hb, wy - 0.5 - base_y, -1.0)
							Works.drop(wkit, frame * (prev.bx as Transform3D), float(prev.wz), float(prev.hb), wy - 0.5 - float(prev.by), 1.0)
					out.pipes += 1
					if k < 0:
						(out.spans as Array).append([Vector3(p0.x, wy, p0.y), Vector3(p1.x, wy, p1.y)])
			prev = { "a1": a + 2.0 * half, "rm": rm, "h": hgt, "bx": bx, "wz": wz, "hb": hb, "by": base_y }
			# The lower row on a wide shelf, an alley behind it and its doors on the
			# paved street along the edge.
			if k >= 0 and room >= float(bk.second_row_shelf) and _h(n_id, 5, 21) < 0.62 \
					and not _in_ways(tiers[k].smooth, ac, half + 0.12) and not _in_ways(tube_arcs.get(k, []), ac, half + 0.02) \
					and not _in_ways(land_arcs.get(k, []), ac, half + 0.02):
				var d2 := 6.0
				var oc: Vector2 = tiers[k].centre
				var q: Vector2 = oc + Vector2.from_angle(ac) * (RockMountain.wall(tiers[k], ac, y) - EDGE_M - float(d.street.width_m) - 0.6 - d2 * 0.5)
				var h2 := float(edge_h[absi(hash([n_id, 6])) % edge_h.size()])
				var bx2 := Transform3D(Basis(Vector3.UP, -ac), Vector3(q.x, y, q.y))
				var kept2 := in_keep(keep, q, ac, Vector2(d2, wz) * 0.5, y + h2, true)
				Works.site = { "k": k, "free": street_w + 0.6 }
				var wk2: Dictionary = Works.plan(look_of(st), d2, wz, h2, fl, n_id + 500) if is_noir(st) else {}
				if mine and not kept2:
					# (The lower row's doors are on the street along the edge.)
					var sg2 := {}
					if not sg.is_empty():
						sg2 = Signs.shelf(st, ac, half, (q - oc).length(), tiers[k].smooth, land_arcs.get(k, []), true)
						sg2["way"] = st
						sg2["across"] = snappedf(street_w + 0.2, 0.2)
					Stone.shelf = true
					block(low_kit if low_kit != null and y + h2 < low_y else high, mats, frame * bx2, d2, wz, h2, st, n_id + 500, false, far, {}, sg2)
					Stone.shelf = false
					boxes.append([bx2 * Transform3D(Basis.IDENTITY, Vector3(0, h2 * 0.5, 0)), Vector3(d2, h2, wz)])
					Works.hollow(boxes, wk2, bx2, d2, wz, h2, fl)
				if not kept2:
					# (The row behind now looks onto an alley: its street is to this one's back.)
					if front_i >= 0:
						fronts[front_i]["free"] = (q - p).length() - d2 * 0.5 - depth * 0.5
					fronts.append(_front(k, bx2, d2, wz, st, n_id + 500, street_w + 0.6, false))
					Works.note_front(fronts[fronts.size() - 1], wk2, { "row": 1, "h": h2, "style": st, "i": n_id + 500 })
				out.blocks += 1
			a += 2.0 * half + gap / maxf(r_in, 20.0)
	# Issue #1257: the works' gantry walk (HeightsWorks), one a centre, and its
	# open bays (for the tests: a front with a `bay`).
	var kit_at := func(p2: Vector2):
		var sec := sector_of(p2, ns)
		return kits[sec if only < 0 else 0] if only < 0 or sec == only else null
	out["gantries"] = Works.gantry_plan(tiers, fronts, keep, towers, fl)
	for g: Dictionary in out.gantries:
		Works.gantry_build(kit_at, mats, frame, g, far)
	out["bays"] = fronts.filter(func(f): return (f as Dictionary).has("bay"))
	for k in tiers.size():
		var y := float(tiers[k].top)
		out.rails += rail([low_kit] if low_kit != null and y + 8.0 < low_y else kits, mats, tiers[k], frame,
			"noir" if y < noir_below_y - 0.5 else style, k, far, only, keep, minf(gate_keep, float(d.rail.get("gate_half_m", 4.0))),
			land_arcs.get(k, []), rail_gaps if k == 0 else [])
	return out


## Issue #1157: a shelf block's street front (dress_centre's `fronts`): where
## its door is (as block puts it) and whether an awning's stall stands at its
## +Z end (block's market look).
static func _front(k: int, bx: Transform3D, lx: float, lz: float, style: String, i: int, free: float, land: bool) -> Dictionary:
	var nr := look_of(style)
	return { "k": k, "i": i, "xf": bx, "lx": lx, "lz": lz, "door_z": clampf(-lz * 0.18, -lz * 0.5 + 1.0, 0.0),
		"stall": nr.has("awning_share") and _h(i, 29, 0) < float(nr.awning_share), "free": free, "land": land }


## Whether a block's front is clear at the first floor for a line to hang
## off (no balcony, fire escape or wall unit there).
static func _clear_front(fs: Dictionary) -> bool:
	return not (fs.balcony or fs.escape or fs.unit)


## Where a centre's glass lifts stand (heights_city.json `lift`): on each step
## between two shelves, `per_step` spread round the rock, each the first spot
## with room within `search_rad` of its own angle. A spot is { k (the lower
## shelf's tier), a (its angle round tier k+1's middle), p (the shaft's middle,
## the rock's frame), xf (the lift's frame there: +X out from the rock), bottom
## and top (the car's floor at each stop), deck [x0, x1] (the top deck along the
## frame's X, from the upper street to the tube), half and land_half (the
## angles kept clear for the tube and for the landing, dress_centre), sector }.
## `towers`: Heights' (xf, w in the rock's frame); `allow_top`: may the last
## step land on the rock's top (nothing stands there).
static func lift_spots(plan: Dictionary, seed: int, gate_keep := 0.0, keep = [], towers: Array = [], allow_top := false) -> Array:
	var lc: Dictionary = data().get("lift", {})
	var per := int(lc.get("per_step", 0))
	var out: Array = []
	if per <= 0:
		return out
	var tiers: Array = plan.tiers
	var rt := float(lc.get("car_radius", 2.2)) + 0.35
	var off := float(lc.get("off_wall_m", 1.8))
	var need := float(lc.get("need_m", 4.0))
	var up_need := float(lc.get("upper_street_m", 7.0))
	var dw := float(lc.get("deck_w", 3.6))
	var search := float(lc.get("search_rad", 0.8))
	var over := float(lc.get("tube_height_extra_m", 3.0))
	var ns := int(data().far.sectors)
	var rugs: Array = []
	for pc in plan.get("pieces", []):
		if (pc as Dictionary).has("rug") and not (pc.rug as Dictionary).has("tier"):       # a column or a loose block, not a tier
			rugs.append(pc.rug)
	for k in range(0, tiers.size() - 1):
		var top_step := k + 1 == tiers.size() - 1
		if top_step and not allow_top:
			continue
		var yb := float(tiers[k].top)
		var yt := float(tiers[k + 1].top)
		var inner: Dictionary = tiers[k + 1]
		var ic: Vector2 = inner.centre
		var ways: Array = (inner.smooth as Array) + (tiers[k].smooth as Array) \
			+ ((tiers[k + 2].smooth as Array) if k + 2 < tiers.size() else [])
		var a0 := _h(seed, k, 30) * TAU
		for n in per:
			var want := a0 + TAU * float(n) / float(per)
			var tries := int(search / 0.05)
			for tr in tries * 2 + 1:
				var a := want + 0.05 * float((tr + 1) / 2) * (1.0 if tr % 2 == 1 else -1.0)
				var dir := Vector2.from_angle(a)
				var r_in := RockMountain.wall(inner, a, yb)
				var rs := r_in + off + rt
				var r_out := _ray_wall(tiers[k], ic, dir, rs, yb)
				var r_e := RockMountain.wall(inner, a, yt)
				var r_up := _ray_wall(tiers[k + 2], ic, dir, r_e, yt) if k + 2 < tiers.size() else 0.0
				var half := (rt + 1.2) / maxf(r_in, 20.0)
				var land_half := (dw * 0.5 + 1.5) / maxf(r_e, 20.0)
				var p := ic + dir * rs
				var land := ic + dir * (r_e - EDGE_M)
				if r_out - rs - rt < need or r_e - r_up < up_need:
					continue
				if _in_ways(ways, a, half + 0.04):
					continue
				if out.any(func(o): return int(o.k) == k and absf(angle_difference(float(o.a), a)) < half * 4.0):
					continue
				if gate_keep > 0.0 and (p.x > -rt or land.x > 0.0) and (absf(p.y) < gate_keep + rt + 3.0 or absf(land.y) < gate_keep + dw):
					continue
				var top := yt + over + 0.5
				if in_keep(keep, p, a, Vector2.ONE * (rt + 1.0), top, true) or in_keep(keep, land, a, Vector2(2.0, dw * 0.5 + 0.5), yt + 4.0, true):
					continue
				if towers.any(func(t): return Vector2((t.xf as Transform3D).origin.x, (t.xf as Transform3D).origin.z).distance_to(p) < float(t.w) * 0.75 + rt + 2.0 \
						or Vector2((t.xf as Transform3D).origin.x, (t.xf as Transform3D).origin.z).distance_to(land) < float(t.w) * 0.75 + 3.0):
					continue
				if rugs.any(func(rg): return (rg.c as Vector2).distance_to(p) < float((rg as Dictionary).get("size", 3.0)) + rt + 0.6 \
						or (rg.c as Vector2).distance_to(land) < float((rg as Dictionary).get("size", 3.0)) + dw * 0.5 + 0.6):
					continue
				var bottom := yb + 0.05
				var stop_top := yt + 0.12
				out.append({ "k": k, "a": a, "p": p, "xf": Transform3D(Basis(Vector3.UP, -a), Vector3(p.x, 0.0, p.y)),
					"bottom": bottom, "top": stop_top, "deck": [r_e - EDGE_M - 0.6 - rs, -rt],
					"half": half, "land_half": land_half, "sector": sector_of(p, ns) })
				break
	return out


## Along the ray from `c` the way `dir` points, how far out tier `t`'s wall is
## at height `h` (its own middle may be off `c`): from a guess `r0`, a few steps.
static func _ray_wall(t: Dictionary, c: Vector2, dir: Vector2, r0: float, h: float) -> float:
	var r := r0
	var tc: Vector2 = t.centre
	for it in 5:
		var rel := c + dir * r - tc
		r += RockMountain.wall(t, rel.angle(), h) - rel.length()
	return r


## The materials of the city's lifts, one set for every lift (heights_city.json
## `lift`): { glass, frame, glow, car }.
static var _lift_mats := {}
static func lift_mats(mats: LookMaterials) -> Dictionary:
	if _lift_mats.is_empty() or not is_instance_valid(_lift_mats.glass):
		var lc: Dictionary = data().get("lift", {})
		var gc := Color(str(lc.get("glass", "#9fd6e8")))
		gc.a = float(lc.get("glass_alpha", 0.28))
		var glass := StandardMaterial3D.new()
		glass.albedo_color = gc
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass.metallic = 0.6
		glass.roughness = 0.05
		glass.cull_mode = BaseMaterial3D.CULL_DISABLED
		_lift_mats = { "glass": glass, "frame": mats.flat(Color(str(lc.get("frame", "#3b3f44"))), 0.5, 0.6),
			"glow": glow(mats, Color(str(lc.get("glow", "#9fe3ff"))), 2.5),
			"car": mats.flat(Color(str(lc.get("car", "#c9c2b4"))), 0.6, 0.3) }
	return _lift_mats


## A lift's deck from the upper shelf's street to its top door, solid, with a
## rail each side (`kit` in the rock's frame `frame`; null: none), and as boxes
## for the ship's ground ([xf, size] in the rock's frame).
static func lift_deck(kit, mats: LookMaterials, frame: Transform3D, l: Dictionary) -> Array:
	var dw := float(data().get("lift", {}).get("deck_w", 3.6))
	var x0 := float(l.deck[0])
	var x1 := float(l.deck[1])
	var len := x1 - x0
	var y := float(l.top)
	var xf: Transform3D = l.xf
	var boxes: Array = [[xf * Transform3D(Basis.IDENTITY, Vector3((x0 + x1) * 0.5, y - 0.125, 0)), Vector3(len, 0.25, dw)]]
	if kit == null:
		return boxes
	kit._xf = frame * xf
	kit.solid_part(kit.box(len, 0.25, dw), floor_mat(mats, "footbridge"), Vector3((x0 + x1) * 0.5, y - 0.125, 0))
	for sz in [-1.0, 1.0]:
		kit.solid_part(kit.box(len, 1.0, 0.08), kit.metal, Vector3((x0 + x1) * 0.5, y + 0.5, sz * (dw * 0.5 - 0.04)))
	return boxes


## A footbridge from `p0` to `p1` (in `frame`): a deck, two rails and a glow
## strip along each edge.
static func walk(kit, mats: LookMaterials, frame: Transform3D, p0: Vector3, p1: Vector3, width: float, style: String, i: int, far := false) -> void:
	var dlt := p1 - p0
	var length := snappedf(Vector2(dlt.x, dlt.z).length() + 0.6, 0.2)
	# (3 cm over the roofs its ends lie on: never level with them, RENDER_RULES 7b.)
	kit._xf = frame * Transform3D(Basis(Vector3.UP, atan2(-dlt.z, dlt.x)), (p0 + p1) * 0.5 + Vector3(0, 0.03, 0))
	var edge: Material = neon(mats, i, style) if is_noir(style) else kit.door_glow
	if far:
		kit.part(kit.box(length, 0.25, width), floor_mat(mats, "footbridge"), Vector3(0, -0.125, 0))
		return
	kit.solid_part(kit.box(length, 0.25, width), floor_mat(mats, "footbridge"), Vector3(0, -0.125, 0))
	kit.part(kit.box(length, 0.35, 0.4), kit.trim, Vector3(0, -0.4, 0))
	for s in [-1.0, 1.0]:
		var z: float = s * (width * 0.5 - 0.06)
		kit.part(kit.box(length, 0.06, 0.06), kit.metal, Vector3(0, 1.0, z))
		kit.part(kit.box(length, 0.05, 0.05), edge, Vector3(0, 0.03, z + s * 0.04))
		for e in [-1.0, 0.0, 1.0]:
			# (The end posts stand clear of the blocks the ends run into: a post
			# inside a wall is flush with its face now and then. RENDER_RULES 7b.)
			kit.part(kit.box(0.06, 1.0, 0.06), kit.metal, Vector3(e * (length * 0.5 - 0.6), 0.5, z))


## A pipe bridge from `p0` to `p1` (the works, where two blocks have no
## footbridge): three pipes half a metre under the lower roof, a hoop near each
## end. `far`: one box.
static func pipes(kit, mats: LookMaterials, frame: Transform3D, p0: Vector3, p1: Vector3, style: String, far := false) -> void:
	var dlt := p1 - p0
	var length := snappedf(Vector2(dlt.x, dlt.z).length() + 0.6, 0.2)
	kit._xf = frame * Transform3D(Basis(Vector3.UP, atan2(-dlt.z, dlt.x)), (p0 + p1) * 0.5)
	if far:
		kit.part(kit.box(length, 0.4, 1.3), kit.metal, Vector3(0, -0.6, 0))
		return
	var trim := trim_mat(kit, mats, style)
	kit.part(kit.box(length, 0.36, 0.36), kit.metal, Vector3(0, -0.5, -0.45))
	kit.part(kit.box(length, 0.26, 0.26), trim, Vector3(0, -0.42, 0.05))
	kit.part(kit.box(length, 0.44, 0.44), kit.metal, Vector3(0, -0.62, 0.5))
	for e in [-1.0, 1.0]:
		kit.part(kit.box(0.14, 0.9, 1.6), trim, Vector3(e * (length * 0.5 - 0.7), -0.55, 0))


## The rail round a shelf's edge (tier `t`, standing in `frame`): posts and a
## top bar, off the ways up; lamps along a stone street, a neon strip under the
## lip of a noir one (shelf `k` picks its colour). How many pieces.
static func rail(kits: Array, mats: LookMaterials, t: Dictionary, frame: Transform3D, style: String, k: int, far := false, only := -1,
		keep = [], gate_half := 0.0, open_arcs := [], gaps := []) -> int:
	var d := data()
	var rl: Dictionary = d.rail
	var step := deg_to_rad(float(rl.step_deg))
	var rh := float(rl.height)
	var y := float(t.top)
	var c: Vector2 = t.centre
	var noir := is_noir(style)
	var lk := look_of(style)
	var lamp := glow(mats, Color(str(d.stone.lamp)), float(d.stone.lamp_energy))
	var strip := neon(mats, k, style)
	var trim := trim_mat(kit_of(kits), mats, style)
	var stall_m := float(lk.get("stall_m", 0.0)) if noir else 0.0
	var street_w := float(d.street.width_m)
	var pave: Material = floor_mat(mats, shelf_floor(style))
	var n := int(round(TAU / step))
	var ns := kits.size() if only < 0 else int(d.far.sectors)
	var made := 0
	for i in n:
		var a0 := float(i) * step
		var a1 := a0 + step
		if _in_ways(t.smooth, a0, 0.06) or _in_ways(t.smooth, a1, 0.06):
			continue
		# (Nor across a lift's deck: `open_arcs`, lift_spots' landings on this shelf.)
		if _in_ways(open_arcs, a0, 0.0) or _in_ways(open_arcs, a1, 0.0) or _in_ways(open_arcs, (a0 + a1) * 0.5, 0.0):
			continue
		var q0: Vector2 = c + Vector2.from_angle(a0) * (RockMountain.wall(t, a0, y) - EDGE_M)
		var q1: Vector2 = c + Vector2.from_angle(a1) * (RockMountain.wall(t, a1, y) - EDGE_M)
		# No rail (or lamp post) across a way through (issue #1111): a road or a
		# bridge that meets this edge, the gate side's lift and its bridge.
		if rail_open(keep, q0, q1, y, rh, gate_half):
			continue
		var dlt := q1 - q0
		var length := snappedf(dlt.length(), 0.2)
		var sec := sector_of(q0, ns)
		made += 1
		if only >= 0 and sec != only:
			continue
		var kit = kits[sec if only < 0 else 0]
		kit._xf = frame * Transform3D(Basis(Vector3.UP, atan2(-dlt.y, dlt.x)), Vector3((q0.x + q1.x) * 0.5, y, (q0.y + q1.y) * 0.5))
		# Local +Z is in toward the rock: the street's paving inside the rail.
		# (Issue #1260: a stair path comes up through a gap in it, `gaps`.)
		var runs := _rail_runs(length, gaps, q0, q1)
		if not far:
			for run in runs:
				kit.part(kit.box(float(run[1]), 0.1, 0.1), kit.metal, Vector3(float(run[0]), rh, 0))
				if runs.size() > 1:
					kit.part(kit.box(0.1, rh, 0.1), kit.metal, Vector3(float(run[0]) + (float(run[1]) * 0.5 - 0.05) * float(run[2]), rh * 0.5, 0))
			kit.part(kit.box(0.1, rh, 0.1), kit.metal, Vector3(-length * 0.5, rh * 0.5, 0))
			kit.part(kit.box(length + 0.4, 0.08, street_w), pave, Vector3(0, 0.04, street_w * 0.5 + 0.2))
		if noir:
			for run in runs:
				kit.part(kit.box(float(run[1]), 0.14, 0.14), strip, Vector3(float(run[0]), 0.2, -0.3))
				if not far and bool(lk.get("rail_pipes", false)):
					# The works: a pipe run round the shelf, outside the rail.
					var more := 0.1 if runs.size() == 1 else 0.0
					kit.part(kit.box(float(run[1]) + more, 0.34, 0.34), kit.metal, Vector3(float(run[0]), 0.47, -0.8))
					kit.part(kit.box(float(run[1]) + more, 0.18, 0.18), trim, Vector3(float(run[0]), 0.84, -0.8))
			if not far and stall_m > 0.0:
				# The market: stalls along the rail, one every stall_m.
				var stalls := int(length / stall_m)
				for j in stalls:
					var sx := ((float(j) + 0.5) / float(stalls) - 0.5) * length
					if runs.size() > 1 and not runs.any(func(run): return absf(sx - float(run[0])) < float(run[1]) * 0.5 - 1.6):
						continue                       # no stall across a stair path's gap
					if _h(i, j, 40 + k) < float(lk.stall_share):
						_rail_stall(kit, mats, lk, trim, i * 7 + j + k * 100, ((float(j) + 0.5) / float(stalls) - 0.5) * length)
		elif i % int(rl.lamp_every) == 0:
			if not far:
				kit.part(kit.box(0.14, 3.2, 0.14), kit.metal, Vector3(-length * 0.5, 1.6, 0.3))
			kit.part(kit.box(0.45, 0.25, 0.45), lamp, Vector3(-length * 0.5, 3.3, 0.3))
	return made


## A rail piece `length` long from `q0` to `q1`, less the gaps a stair path
## comes up through (`gaps`: [[Vector2 on the rail's line, half width]], issue
## #1260): [[middle along the piece, length, which end the gap is at (1 or -1)]].
static func _rail_runs(length: float, gaps: Array, q0: Vector2, q1: Vector2) -> Array:
	for g in gaps:
		var dir := (q1 - q0).normalized()
		var rel: Vector2 = (g[0] as Vector2) - (q0 + q1) * 0.5
		var s := rel.dot(dir)
		var half := float(g[1])
		if absf(s) > length * 0.5 + half or absf(rel.dot(dir.orthogonal())) > 3.0:
			continue
		var out: Array = []
		var l0 := snappedf(s - half + length * 0.5, 0.05)
		var l1 := snappedf(length * 0.5 - s - half, 0.05)
		if l0 > 0.2:
			out.append([-length * 0.5 + l0 * 0.5, l0, 1.0])
		if l1 > 0.2:
			out.append([length * 0.5 - l1 * 0.5, l1, -1.0])
		return out
	return [[0.0, length, 0.0]]


## Does a way through cross the rail piece from `q0` to `q1` (the rock's frame)
## on a shelf at `y`? A road in `keep` (a circle with a height: way_keep's and
## the skyway's, a road's half width and 4 m) whose deck is at this shelf's
## level, within its own width and a metre; or, with `gate_half`, the strip
## that wide each side of the rock's +X line (a place's lift and its bridge).
static func rail_open(keep, q0: Vector2, q1: Vector2, y: float, rail_h: float, gate_half := 0.0) -> bool:
	if gate_half > 0.0 and maxf(q0.x, q1.x) > 0.0 and minf(q0.y, q1.y) < gate_half and maxf(q0.y, q1.y) > -gate_half:
		return true
	var mid := (q0 + q1) * 0.5
	var along := q1 - q0
	var len2 := maxf(along.length_squared(), 0.0001)
	for list: Array in keep_lists(keep, mid, along.length()):
		for kc in list:
			if (kc as Array).size() < 3:
				continue
			# (A road's circle is cut 2.5 m and a slab under its deck: way_keep.)
			var ky := float(kc[2])
			if ky > y + rail_h or ky < y - 6.0:
				continue
			var cp: Vector2 = kc[0]
			var near := q0 + along * clampf((cp - q0).dot(along) / len2, 0.0, 1.0)
			var reach := maxf(float(kc[1]) - 3.0, 1.0)
			if near.distance_squared_to(cp) < reach * reach:
				return true
	return false


## A line of lanterns from a block's front (frame `at`, the wall at x `x0`) out
## `span` m across its street, to a pole just inside the rail. The lanterns
## hang lower toward the middle.
static func lantern_line(kit, mats: LookMaterials, at: Transform3D, x0: float, span: float, z: float, lk: Dictionary, i: int) -> void:
	var ls: Array = lk.lanterns
	var lsz: Array = lk.lantern_size
	var hy := float(lk.line_h)
	kit._xf = at
	kit.part(kit.box(span, 0.04, 0.04), kit.metal, Vector3(x0 + span * 0.5, hy, z))
	kit.part(kit.box(0.1, hy, 0.1), kit.metal, Vector3(x0 + span, hy * 0.5 + 0.09, z))
	var n := maxi(2, int(span / float(lk.line_lantern_m)))
	for j in n:
		var t := (float(j) + 0.5) / float(n)
		kit.part(kit.box(float(lsz[0]), float(lsz[1]), float(lsz[0])), glow(mats, Color(str(ls[(absi(i) + j) % ls.size()])), float(lk.lantern_energy)),
			Vector3(x0 + span * t, hy - 0.34 - 0.4 * sin(PI * t), z))


## A market stall inside a shelf's rail, in the rail piece's frame (+Z toward
## the rock, the paving's top at 0.08): a counter, a canopy on two posts, a
## lantern, a crate of wares. Not solid.
static func _rail_stall(kit, mats: LookMaterials, lk: Dictionary, trim: Material, i: int, x: float) -> void:
	var aw: Array = lk.awnings
	var ls: Array = lk.lanterns
	var lsz: Array = lk.lantern_size
	kit.part(kit.box(2.0, 0.92, 0.8), trim, Vector3(x, 0.54, 1.0))
	kit.part(kit.box(0.5, 0.3, 0.4), kit.metal, Vector3(x - 0.45, 1.15, 1.0))
	for e in [-1.0, 1.0]:
		kit.part(kit.box(0.08, 2.36, 0.08), kit.metal, Vector3(x + e * 1.05, 1.26, 0.42))
	kit.part(kit.box(2.5, 0.07, 1.7), _finish(mats, aw[absi(i) % aw.size()]), Vector3(x, 2.42, 1.05), Basis(Vector3.RIGHT, 0.2))
	kit.part(kit.box(float(lsz[0]), float(lsz[1]), float(lsz[0])), glow(mats, Color(str(ls[absi(i) % ls.size()])), float(lk.lantern_energy)), Vector3(x + 0.7, 1.9, 1.5))


# ---------------------------------------------------------------- the skyway

## A merge ramp's heights: level with the skyway (`y_from`) for its first
## `level_run` m (the lane pulling out beside the deck), then an even grade to
## `y_to` at its end.
static func ramp_points(pts: Array, y_from: float, y_to: float, level_run: float) -> PackedVector3Array:
	var lens := PackedFloat32Array([0.0])
	for i in range(1, pts.size()):
		lens.append(lens[i - 1] + Vector2(float(pts[i][0]) - float(pts[i - 1][0]), float(pts[i][1]) - float(pts[i - 1][1])).length())
	var total := lens[lens.size() - 1]
	var out := PackedVector3Array()
	for i in pts.size():
		var t := clampf((lens[i] - level_run) / maxf(1.0, total - level_run), 0.0, 1.0)
		out.append(Vector3(float(pts[i][0]), lerpf(y_from, y_to, t), float(pts[i][1])))
	return out


## A road deck along `pts` (world, each at its own height), `width` wide: a slab
## a stretch, a kerb each side with a glow strip in `strip`, lane dashes, and a
## pier every pillar_every m down to `ground` (a Callable: the ground's height
## under a world (x, z)). A stretch buried deeper than bury_m is left out.
## { slabs, piers }.
static func deck(kit, mats: LookMaterials, pts: PackedVector3Array, width: float, strip: Color, ground: Callable) -> Dictionary:
	var sk: Dictionary = data().skyway
	var thick := float(sk.thick)
	var kerb := float(sk.kerb)
	var every := float(sk.pillar_every)
	var bury := float(sk.bury_m)
	var slab := floor_mat(mats, "deck")
	var edge := glow(mats, strip, float(sk.glow_energy))
	var dash := mats.flat(Color(str(sk.dash)), 0.8)
	var out := { "slabs": 0, "piers": 0 }
	var run := every * 0.5
	for i in pts.size() - 1:
		var p0 := pts[i]
		var p1 := pts[i + 1]
		var dlt := p1 - p0
		var flat := Vector2(dlt.x, dlt.z).length()
		if flat < 0.5:
			continue
		var mid := (p0 + p1) * 0.5
		var g := float(ground.call(Vector2(mid.x, mid.z)))
		run += flat
		if g > mid.y + bury:
			continue
		var length := snappedf(dlt.length() + 0.5, 0.1)
		var basis := Basis(Vector3.UP, atan2(-dlt.z, dlt.x)) * Basis(Vector3(0, 0, 1), atan2(dlt.y, flat))
		kit._xf = Transform3D(basis, mid)
		kit.part(kit.box(length, thick, width), slab, Vector3(0, -thick * 0.5, 0))
		kit.part(kit.box(length * 0.45, 0.04, 0.3), dash, Vector3(0, 0.02, 0))
		for s in [-1.0, 1.0]:
			var z: float = s * (width * 0.5 - 0.2)
			kit.part(kit.box(length, kerb, 0.4), kit.trim, Vector3(0, kerb * 0.5, z))
			kit.part(kit.box(length, 0.12, 0.14), edge, Vector3(0, kerb + 0.06, z))
		out.slabs += 1
		if run >= every and mid.y - thick - g > 3.0:
			run = 0.0
			var ph := snappedf(mid.y - thick - g + 1.0, 0.5)
			var yaw := Basis(Vector3.UP, atan2(-dlt.z, dlt.x))
			kit._xf = Transform3D(yaw, Vector3(mid.x, g - 1.0, mid.z))
			kit.part(kit.box(float(sk.pillar[0]), ph, float(sk.pillar[1])), kit.trim, Vector3(0, ph * 0.5, 0))
			kit.part(kit.box(float(sk.pillar[0]) + 0.8, 1.4, width * 0.8), kit.trim, Vector3(0, ph - 0.7, 0))
			out.piers += 1
	return out


# ---------------------------------------------------------------- stair streets

## Issue #1256: where a centre's stair streets stand (heights_city.json
## `stair`, HeightsStone.stair): on each step between two shelves one of
## which wears one of the stair's `styles`, `per_step` of them half way round
## from the lifts, each the first spot with room within `search_rad` of its own
## angle. A spot is a lift's (lift_spots) with `stair` set, so dress_centre
## keeps its blocks and rails off it: { stair, k, a, half, land_a and land_half
## (where its deck crosses the upper shelf's rail), p and xf (its frame: +X out
## from the rock, +Z along the wall, the wall side of its inner flight on the
## origin), bottom and top (the street it leaves and the deck it reaches), n,
## rise, run, len (its flights), x_end (where the deck ends, along -X), pc (its
## middle), style, i, sector }. It keeps off the rock's ramps and jump stairs,
## the lifts and their decks, the towers, the roads in the air, a place's gate
## side and the rock's columns. `allow_top`: as lift_spots.
static func stair_spots(plan: Dictionary, seed: int, style: String, noir_below_y := 0.0, lifts: Array = [], gate_keep := 0.0, keep = [],
		towers: Array = [], allow_top := false) -> Array:
	var sc: Dictionary = data().get("stair", {})
	var per := int(sc.get("per_step", 0))
	var out: Array = []
	if per <= 0 or Stone.off:
		return out
	var styles: Array = sc.get("styles", [])
	var tiers: Array = plan.tiers
	var x_out := float(sc.lane_w) * 2.0 + float(sc.spine_m)
	var off := float(sc.off_wall_m)
	var search := float(sc.search_rad)
	var ns := int(data().far.sectors)
	var rugs: Array = []
	for pc in plan.get("pieces", []):
		if (pc as Dictionary).has("rug") and not (pc.rug as Dictionary).has("tier"):
			rugs.append(pc.rug)
	for k in range(0, tiers.size() - 1):
		if k + 1 == tiers.size() - 1 and not allow_top:
			continue
		var yb := float(tiers[k].top)
		var yt := float(tiers[k + 1].top)
		# (A stair is its upper shelf's: the Crown's first climbs from its last
		# noir shelf to its stone one.)
		var st := "noir" if yt < noir_below_y - 0.5 else style
		if not styles.has(st):
			st = "noir" if yb < noir_below_y - 0.5 else style
		if not styles.has(st):
			continue
		var top := yt + float(sc.top_over_m)
		var g := Stone.stair_size(sc, top - yb)
		var reach := float(g.half) + 0.3
		var zt := -float(g.len) * 0.5 - float(sc.landing_m) * 0.5
		var inner: Dictionary = tiers[k + 1]
		var ic: Vector2 = inner.centre
		var ways: Array = (inner.smooth as Array) + (tiers[k].smooth as Array) \
			+ ((tiers[k + 2].smooth as Array) if k + 2 < tiers.size() else [])
		var a0 := _h(seed, k, 30) * TAU + PI / float(per)
		for n in per:
			var want := a0 + TAU * float(n) / float(per)
			var tries := int(search / 0.05)
			for tr in tries * 2 + 1:
				var a := want + 0.05 * float((tr + 1) / 2) * (1.0 if tr % 2 == 1 else -1.0)
				var dir := Vector2.from_angle(a)
				var tang := Vector2(-dir.y, dir.x)
				# Out from the wall above so that no part of its run is nearer than off_wall_m.
				var rs := RockMountain.wall(inner, a, yb) + off
				var far_off := 0.0
				for it in 2:
					var need_r := 0.0
					far_off = 0.0
					for j in 9:
						var z := lerpf(-reach, reach, float(j) / 8.0)
						var q := dir * rs + tang * z
						var w := RockMountain.wall(inner, q.angle(), yb) + off
						need_r = maxf(need_r, sqrt(maxf(w * w - z * z, 0.0)))
						far_off = maxf(far_off, q.length() - w)
					rs = need_r
				if far_off > float(sc.max_gap_m):
					continue
				var half := (reach + 0.7) / maxf(rs, 20.0)
				if _ray_wall(tiers[k], ic, dir, rs, yb) - rs - x_out < float(sc.need_m):
					continue
				# The deck: in from the inner flight's head to just inside the upper shelf's rail.
				var lq := dir * rs + tang * zt
				var la := lq.angle()
				var r_e := RockMountain.wall(inner, la, yt)
				var r_land := r_e - EDGE_M - 0.6
				if r_land <= absf(zt):
					continue
				var x_end := sqrt(r_land * r_land - zt * zt) - rs
				if x_end > -0.3 or float(sc.lane_w) - x_end > float(sc.max_deck_m):
					continue
				var r_up := _ray_wall(tiers[k + 2], ic, Vector2.from_angle(la), r_e, yt) if k + 2 < tiers.size() else 0.0
				if r_e - r_up < float(sc.upper_street_m):
					continue
				var land_half := (float(sc.landing_m) * 0.5 + 1.5) / maxf(r_e, 20.0)
				if _in_ways(ways, a, half + 0.04) or _in_ways(ways, la, land_half + 0.04):
					continue
				if lifts.any(func(l): return int(l.k) == k and (absf(angle_difference(float(l.a), a)) < half + float(l.half) + 0.05 \
						or absf(angle_difference(float(l.a), la)) < land_half + float(l.land_half) + 0.02)):
					continue
				if out.any(func(o): return int(o.k) == k and absf(angle_difference(float(o.a), a)) < half * 3.0):
					continue
				var p := ic + dir * rs
				var mid := ic + dir * (rs + x_out * 0.5)
				var land := ic + Vector2.from_angle(la) * r_land
				if gate_keep > 0.0 and (mid.x > -reach or land.x > 0.0) and (absf(mid.y) < gate_keep + reach + 3.0 or absf(land.y) < gate_keep + 3.0):
					continue
				if in_keep(keep, mid, a, Vector2(x_out * 0.5 + 1.0, reach + 1.0), top + 3.0, true) \
						or in_keep(keep, land, la, Vector2(2.0, 2.0), top + 4.0, true):
					continue
				if towers.any(func(t): return Vector2((t.xf as Transform3D).origin.x, (t.xf as Transform3D).origin.z).distance_to(mid) < float(t.w) * 0.75 + reach + 2.0 \
						or Vector2((t.xf as Transform3D).origin.x, (t.xf as Transform3D).origin.z).distance_to(land) < float(t.w) * 0.75 + 3.0):
					continue
				if rugs.any(func(rg): return (rg.c as Vector2).distance_to(mid) < float((rg as Dictionary).get("size", 3.0)) + reach + 0.6 \
						or (rg.c as Vector2).distance_to(land) < float((rg as Dictionary).get("size", 3.0)) + 2.0):
					continue
				out.append({ "stair": true, "k": k, "a": a, "half": half, "land_a": la, "land_half": land_half, "p": p, "pc": mid,
					"xf": Transform3D(Basis(Vector3.UP, -a), Vector3(p.x, 0.0, p.y)), "bottom": yb, "top": top,
					"n": int(g.n), "rise": float(g.rise), "run": float(g.run), "len": float(g.len), "x_end": x_end,
					"style": st, "i": seed * 1000 + k * 10 + n, "sector": sector_of(mid, ns) })
				break
	return out


## Stair street `s` (stair_spots) on `kit`, in the rock's frame `frame`: built
## of its shelf's ground-floor stone, its steps and landings the shelf's
## paving, the stone street lamps' glow on its landing. `far`: its plain
## version (slopes, no steps, rails or shrine; nothing solid).
static func stair(kit, mats: LookMaterials, frame: Transform3D, s: Dictionary, far := false) -> void:
	var st := str(s.style)
	var built := part_mat(mats, st, "base")
	if built == null:
		built = wall_mat(mats, st, 0)
	var m := { "struct": built, "tread": floor_mat(mats, shelf_floor(st)), "metal": kit.metal,
		"lamp": glow(mats, Color(str(data().stone.lamp)), float(data().stone.lamp_energy)) }
	kit._xf = frame * (s.xf as Transform3D)
	var c = null if far else Chunks.paints(facade_pal(kit, mats, st), int(s.i), built, door_mat(kit, int(s.i)))
	Stone.stair(kit, s, data().stair, m, c, far)


## A stair street's masses for the ship's ground, [frame in the rock's, size].
static func stair_boxes(s: Dictionary) -> Array:
	var out: Array = []
	for b in Stone.stair_boxes(s, data().stair):
		out.append([(s.xf as Transform3D) * (b[0] as Transform3D), b[1]])
	return out
