extends RefCounted
## Issue #1221: draws a cantina built to a plan (CantinaPlan): its boxes in the
## plan's finishes and the pieces that are only looks (a pitched roof's gables, a
## porch's lean-to, a silo's cone, lamps, the yard's dressing), all from one look
## file a plan (content/look/cantinas/<plan>.json; hayloft.json's note says what
## is in it). Everything goes through the building kit (TownBuildings.part), so a
## cantina lands in the town's own batches: boxes and cylinders, one mesh a
## material, no new shader, texture or model (render rules 1 to 4).
##
## The same call dresses a mountain town's cantina (Settlements._dress) and a
## port's (TownDecor._dress_cantina): both hand over their kit, their materials
## and the town's own wall material (the "stone" and "stucco" finishes).
##
## Finish kinds, every one a material the game already has:
##   the stalls' (StallTextures, through LookMaterials so the town's style paints
##   them)      planks, weave, tin, mottle, canvas, painted, glaze, rug
##   the club's (ClubTextures)   boards, checker, panels, plate, rust, leather,
##                               velvet, brushed
##   the town's                  stone, stucco (its wall), metal (its hull),
##                               paving, trim
##   plain                       flat, glow, window_glow, door_glow, haze (the
##                               club's light beam: glass with a lamp behind it)
## The station's room finishes are its own shader's, which a town has not
## compiled (render rule 4), so their names stand for the nearest of the above:
## tile is checker, woodfloor is boards, pavers is paving, marble is glaze.
##
## Door types (a plan door's "type", else the finish's "door"), each from parts
## the kit has: "arch" (today's: posts, an arch and a glowing lunette), "portal"
## (a stone surround), "barn" (a timber frame and two leaves swung open against
## the wall), "ring" (a round ring with a lit rim) and "mouth" (a furnace mouth:
## a dark arch over a lunette lit in the look's "door_glow" finish). Width and
## height are the plan door's `half` and `height`.

const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const Greybox := preload("res://src/systems/world/greybox.gd")
const RingWall := preload("res://src/systems/world/ring_wall.gd")
const TownLayout := preload("res://src/systems/world/town_layout.gd")
const TownVilla := preload("res://src/systems/world/town_villa.gd")
const TownPalaceLook := preload("res://src/systems/world/town_palace_look.gd")
const HeightsCity := preload("res://src/systems/world/heights_city.gd")
const HeightsFacade := preload("res://src/systems/world/heights_facade.gd")
const BuildingPlan := preload("res://src/systems/planets/building_plan.gd")
const PROUD := 0.04            ## the cantina's own floor slab over the collider's floor: 2 cm over the paving (RENDER_RULES 7b)
const ALIAS := { "tile": "checker", "woodfloor": "boards", "pavers": "paving", "marble": "glaze" }
const FACES := { "+x": 0.0, "-z": 90.0, "-x": 180.0, "+z": 270.0 }      ## a door's face: degrees about up from +x

var kit                         ## TownBuildings (or a subclass: Settlements.SettleKit)
var mats: LookMaterials
var town_wall: Material
var look: Dictionary = {}
var plan: Dictionary = {}
var finish: Dictionary = {}
var origin := Vector3.ZERO      ## the plan's frame in the layout's
var frame := Transform3D.IDENTITY   ## issue #1252: the layout's frame in the kit's (a plan in a Heights block: HeightsPlans)
var _made := {}                 ## finish name -> Material


## Is this layout's cantina built to a plan?
static func wanted(lay: Dictionary) -> bool:
	return str((lay.get("cantina", {}) as Dictionary).get("plan", "")) != ""


## Draws the plan cantina of layout `lay` into `p_kit`, in the layout's frame
## (the kit's `_xf` is left at identity). `wall`: the town's own wall material.
## Returns { "lights": [{ at: Vector3, colour: Color, energy, range }] } for the
## caller to make (its own way of lighting a room).
static func dress(p_kit, p_mats: LookMaterials, lay: Dictionary, wall: Material) -> Dictionary:
	var me := new()
	me.kit = p_kit
	me.mats = p_mats
	me.town_wall = wall
	return me._dress(lay)


## Issue #1252: draws plan `id` (any kind: BuildingPlan) standing in frame `at`
## of the kit's own space, from its boxes in the plan's frame (BuildingPlan.boxes).
## `wall`: what its "stone" finish is (the building it is carved out of). The
## lights it returns are in the plan's frame. The kit's `_xf` is left at `at`.
## `alone`: it stands on a lot of its own (TownPlans), not carved out of a
## building, so the look's "alone" pieces are drawn too (its own awning).
static func dress_at(p_kit, p_mats: LookMaterials, at: Transform3D, id: String, boxes: Array, wall: Material, p_finish := {}, alone := false) -> Dictionary:
	var me := new()
	me.kit = p_kit
	me.mats = p_mats
	me.town_wall = wall
	me.frame = at
	return me._dress({ "cantina": { "plan": id, "finish": p_finish, "at": [0.0, 0.0], "alone": alone }, "boxes": boxes })


func _dress(lay: Dictionary) -> Dictionary:
	var block: Dictionary = lay.get("cantina", {})
	var id := str(block.get("plan", ""))
	look = BuildingPlan.look(id)
	plan = BuildingPlan.read(id)
	finish = (look.get("finish", {}) as Dictionary).duplicate()
	finish.merge(block.get("finish", {}), true)
	var at: Array = block.get("at", [0.0, 0.0])
	origin = Vector3(float(at[0]), 0.0, float(at[1]))
	kit._xf = frame
	for b: Dictionary in lay.get("boxes", []):
		if str(b.get("plan", "")) == id:          # (a town's shops are plans too: TownPlans)
			_box(b)
	_floors()
	for d: Dictionary in plan.get("doors", []):
		_door(d)
	kit._xf = frame
	for p: Dictionary in look.get("pieces", []):
		_piece(p, lay)
	if bool(block.get("alone", false)):
		for p: Dictionary in look.get("alone", []):
			_piece(p, lay)
	var lights: Array = []
	for l: Dictionary in look.get("lights", []):
		lights.append({ "at": origin + _v3(l.at), "colour": Color(str(l.get("colour", "#ffb46a"))),
			"energy": float(l.get("energy", 1.2)), "range": float(l.get("range", 8.0)) })
	return { "lights": lights, "beams": _beams() }


# ------------------------------------------------------------------ finishes

## The look file's finish `name` (or a bare kind) as a material.
func mat(name: String) -> Material:
	if _made.has(name):
		return _made[name]
	var f: Dictionary = look.get("finishes", {}).get(name, { "kind": name })
	var kind := str(f.get("kind", name))
	kind = str(ALIAS.get(kind, kind))
	var has_c := f.has("colour")
	var c := Color(str(f.get("colour", "#8a7350")))
	var rough := float(f.get("rough", 0.85))
	var metal := float(f.get("metal", 0.0))
	var m: Material
	match kind:
		"casa":                                # issue #1230: one of the palace's casa materials (_casa_mat)
			m = _casa_mat(f)
		"planks":
			m = mats.wood(c, rough)
		"weave":
			m = mats.woven(c)
		"tin":
			m = mats.tin(c)
		"mottle":
			m = mats.mottled(c)
		"canvas":
			m = mats.canvas(c)
		"painted":
			m = mats.painted(c, rough, metal)
		"glaze":
			m = mats.glazed(c if has_c else Color("#d9d2c4"))
		"rug":
			m = mats.rug(c)
		"boards":
			m = ClubTextures.wood(c) if has_c else ClubTextures.wood()
		"checker":
			m = ClubTextures.checker()
		"panels":
			m = ClubTextures.panels(c) if has_c else ClubTextures.panels()
		"plate":
			m = ClubTextures.plate(c) if has_c else ClubTextures.plate()
		"rust":
			m = ClubTextures.rust(c) if has_c else ClubTextures.rust()
		"leather":
			m = ClubTextures.leather(c) if has_c else ClubTextures.leather()
		"velvet":
			m = ClubTextures.velvet(c) if has_c else ClubTextures.velvet()
		"brushed":
			m = ClubTextures.brushed(c) if has_c else ClubTextures.brushed()
		"metal":
			m = mats.hull(0.0, 4.0)
		"paving":
			m = mats.paving(float(f.get("tile", 1.1)))
		"flat":
			m = mats.flat(c, rough, metal)
		"trim":
			m = kit.trim
		"window_glow":
			m = kit.window_glow
		"door_glow":
			m = kit.door_glow
		"haze":                                # issue #1224: lit glass, a lamp's beam (the club's beam material)
			m = ClubTextures.beam(c, float(f.get("alpha", 0.1)))
		"glass":                               # issue #1225: one see-through pane (a cockpit's canopy)
			m = _glass(c, float(f.get("alpha", 0.2)))
		"glow":
			m = mats.glow(c)
			(m as StandardMaterial3D).emission_energy_multiplier = float(f.get("energy", 2.0))
		_:                                     # "stone", "stucco" and anything unknown: the town's own wall
			if kind != "stone" and kind != "stucco":
				push_warning("CantinaPlanLook: no finish kind '%s' (%s): the town's wall instead" % [kind, name])
			m = town_wall
	_made[name] = m
	return m


## The finish a plan box wears: the look file's "boxes" by the start of its id
## (the longest wins), else by its kind.
func _finish_of(b: Dictionary) -> String:
	var id := str(b.id)
	var best := ""
	var by_id: Dictionary = look.get("boxes", {})
	for k: String in by_id:
		if id.begins_with(k) and k.length() > best.length():
			best = k
	if best != "":
		return str(by_id[best])
	match str(b.kind):
		"floor", "ramp":
			return str(finish.get("floor", "planks"))
		"roof":
			return str(finish.get("roof", finish.get("wall", "stone")))
	return str(finish.get("wall", "stone"))


# ------------------------------------------------------------------ boxes

func _box(b: Dictionary) -> void:
	var name := _finish_of(b)
	if name == "none":
		return
	var cs := Greybox.center_size(b)
	var c: Vector3 = cs[0]
	var size: Vector3 = cs[1]
	var kind := str(b.kind)
	var m := mat(name)
	var round := str(b.get("shape", "")) == "round"
	if kind == "ring":
		for p: Dictionary in RingWall.pieces(b):
			_upright(name, p.center, p.size, p.basis)
	elif kind == "ramp":
		_ramp(b, m)
	elif str(b.id) == "cantina_stage":
		_stage(c, size, m)
	elif str(b.id).begins_with("cantina_disc"):
		_disc(c, size, m)
	elif kind == "counter":
		kit.part(kit.box(size.x, size.y, size.z), m, c)
		kit.part(kit.box(size.x + 0.15, 0.08, size.z + 0.15), mat(str(look.get("counter_top", "trim"))), Vector3(c.x, float(b.max[1]) + 0.04, c.z))
	elif kind == "cover" and round:
		# A round table: a top on a leg.
		var r := minf(size.x, size.z) * 0.5
		kit.part(kit.cyl(r, r, 0.08, 16), m, Vector3(c.x, float(b.max[1]) - 0.04, c.z))
		kit.part(kit.cyl(0.08, 0.12, size.y - 0.08, 8), m, Vector3(c.x, float(b.min[1]) + (size.y - 0.08) * 0.5, c.z))
	elif round:
		var r := minf(size.x, size.z) * 0.5
		kit.part(kit.cyl(r, r, size.y, 20), m, c)
	elif kind == "wall" or kind == "overhead":
		_upright(name, c, size, Basis.IDENTITY)
	else:
		kit.part(kit.box(size.x, size.y, size.z), m, c)


## A wall piece in finish `name`: where the finish stands on a base (stone to
## waist height under timber), the part under `base_height` is the base's, a
## little prouder so the two never share a face (RENDER_RULES 7b).
func _upright(name: String, c: Vector3, size: Vector3, basis: Basis) -> void:
	var f: Dictionary = look.get("finishes", {}).get(name, {})
	var y0 := c.y - size.y * 0.5
	var y1 := c.y + size.y * 0.5
	var split := float(f.get("base_height", 0.0))
	if not f.has("base") or split <= y0 + 0.01:
		kit.part(kit.box(size.x, size.y, size.z), mat(name), c, basis)
		return
	var top := minf(split, y1)
	kit.part(kit.box(size.x + 0.06, top - y0, size.z + 0.06), mat(str(f.base)), Vector3(c.x, (y0 + top) * 0.5, c.z), basis)
	if y1 > top + 0.01:
		kit.part(kit.box(size.x, y1 - top, size.z), mat(name), Vector3(c.x, (top + y1) * 0.5, c.z), basis)


## A ramp as the slab it is. A roof's (the look file's "roof" finish) is a thin
## sheet that hangs over its eave and its ends; a floor's is the collider's slab.
func _ramp(b: Dictionary, m: Material) -> void:
	var roof: Dictionary = look.get("roof", {})
	var is_roof := _finish_of(b) == "roof"
	var thick := float(roof.get("thick", 0.14)) if is_roof else 0.14
	var rt: Dictionary = TownLayout.ramp_transform(b, thick)
	var size: Vector3 = rt.size
	var c: Vector3 = rt.center
	var basis: Basis = rt.basis
	if is_roof:
		var over := float(roof.get("overhang", 0.3))
		var ends := float(roof.get("ends", 0.3))
		var dir := str(b.get("rise_toward", "+x"))
		var down := (basis.x if dir.ends_with("x") else basis.z) * (-1.0 if dir.begins_with("+") else 1.0)
		c += down * over * 0.5
		if dir.ends_with("x"):
			size += Vector3(over, 0.0, 2.0 * ends)
		else:
			size += Vector3(2.0 * ends, 0.0, over)
	kit.part(kit.box(size.x, size.y, size.z), m, c, basis)


## The small round stage: a drum with a dark top and a lit rim.
func _stage(c: Vector3, size: Vector3, m: Material) -> void:
	var r := minf(size.x, size.z) * 0.5
	var y0 := c.y - size.y * 0.5
	kit.part(kit.cyl(r, r, size.y - 0.06, 28), m, Vector3(c.x, y0 + (size.y - 0.06) * 0.5, c.z))
	kit.part(kit.cyl(r + 0.03, r + 0.03, 0.04, 28), kit.window_glow, Vector3(c.x, y0 + size.y - 0.08, c.z))
	kit.part(kit.cyl(r - 0.04, r - 0.04, 0.06, 28), mat(str(look.get("counter_top", "trim"))), Vector3(c.x, y0 + size.y - 0.03, c.z))


## Issue #1225: a float disc (a room dancer's stop): a thin disc at the box's
## top with a lit rim, on a tether to the floor. The look file's "disc":
## { thick, rim, tether } (finish names).
func _disc(c: Vector3, size: Vector3, m: Material) -> void:
	var d: Dictionary = look.get("disc", {})
	var r := minf(size.x, size.z) * 0.5
	var thick := minf(float(d.get("thick", 0.1)), size.y)
	var top := c.y + size.y * 0.5
	kit.part(kit.cyl(r, r, thick, 24), m, Vector3(c.x, top - thick * 0.5, c.z))
	kit.part(kit.cyl(r + 0.04, r + 0.04, thick * 0.4, 24), mat(str(d.get("rim", "door_glow"))), Vector3(c.x, top - thick * 0.5, c.z))
	if size.y - thick > 0.02:
		kit.part(kit.cyl(0.03, 0.03, size.y - thick, 6), mat(str(d.get("tether", "trim"))), Vector3(c.x, c.y - thick * 0.5, c.z))


## Issue #1225: the "glass" finish: a tinted pane seen from both sides.
func _glass(c: Color, alpha: float) -> StandardMaterial3D:
	var g := StandardMaterial3D.new()
	g.albedo_color = Color(c.r, c.g, c.b, alpha)
	g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g.cull_mode = BaseMaterial3D.CULL_DISABLED
	g.roughness = 0.1
	g.metallic = 0.2
	return g


## Issue #1225: an "arc" piece's mesh: a curved plate, a rib or a whole ring
## (size [inner radius, outer radius, depth], span [from, to] in degrees from
## straight up), standing across `axis`: "v" a hoop round a hull lying along v
## (positive degrees lean toward +u), "u" a ring in a wall facing u (toward +v).
func _arc(p: Dictionary) -> Mesh:
	var s: Array = p.get("size", [1, 1.2, 0.3])
	var span: Array = p.get("span", [-90, 90])
	var seg := int(p.get("seg", 16))
	var along_u := str(p.get("axis", "v")) == "u"
	var key := "arc%s_%.3f_%.3f_%.3f_%.2f_%.2f_%d" % ["u" if along_u else "v", float(s[0]), float(s[1]), float(s[2]), float(span[0]), float(span[1]), seg]
	if not kit._meshes.has(key):
		var turn := Basis(Vector3.UP, Vector3.LEFT, Vector3.BACK) if along_u else Basis(Vector3.UP, Vector3.BACK, Vector3.RIGHT)
		kit._meshes[key] = LookMeshKit.ring_segment(float(s[0]), float(s[1]), -float(s[2]) * 0.5, float(s[2]) * 0.5,
			deg_to_rad(float(span[0])), deg_to_rad(float(span[1])), seg, Transform3D(turn, Vector3.ZERO))
	return kit._meshes[key]


## The cantina's own floor: one slab a `floors` entry, PROUD over the collider's
## floor (2 cm over the paving), a lifted one 2 cm more so where two lap they do
## not share a plane.
func _floors() -> void:
	var m := mat(str(finish.get("floor", "planks")))
	for f: Dictionary in plan.get("floors", []):
		var top := PROUD + float(f.get("lift", 0.0))
		var h := top + 0.02
		if f.has("rect"):
			var r: Array = f.rect
			var lx := float(r[2]) - float(r[0])
			var lz := float(r[3]) - float(r[1])
			kit.part(kit.box(lx, h, lz), m, origin + Vector3(float(r[0]) + lx * 0.5, top - h * 0.5, float(r[1]) + lz * 0.5))
		elif f.has("disc"):
			var d: Array = f.disc
			kit.part(kit.cyl(float(d[2]), float(d[2]), h, 28), m, origin + Vector3(float(d[0]), top - h * 0.5, float(d[1])))


# ------------------------------------------------------------------ doors

## A plan door, dressed in its own frame: the middle of the opening on its face
## at the floor, +x out of that face, z across it.
func _door(d: Dictionary) -> void:
	var yaw := deg_to_rad(float(FACES.get(str(d.get("face", "+x")), 0.0)))
	kit._xf = frame * Transform3D(Basis(Vector3.UP, yaw), origin + _v3(d.at))
	var half := float(d.get("half", 1.5))
	var h := float(d.get("height", 3.0))
	var trim := mat(str(look.get("door_trim", "trim")))
	match str(d.get("type", finish.get("door", "arch"))):
		"barn":
			# A timber frame, and the two leaves swung open flat against the wall.
			for s: float in [-1.0, 1.0]:
				kit.part(kit.box(0.24, h, 0.24), trim, Vector3(0.05, h * 0.5, s * (half + 0.07)))      # (5 cm into the opening: never the wall end's plane, nor its base's)
				var lz := half - 0.05
				var mid := Vector3(0.1, (h - 0.1) * 0.5 + 0.05, s * (half + 0.3 + lz * 0.5))
				kit.part(kit.box(0.08, h - 0.1, lz), mat(str(finish.get("floor", "planks"))), mid)
				var a := atan2(h - 0.3, lz - 0.2)
				kit.part(kit.box(0.04, 0.14, Vector2(h - 0.3, lz - 0.2).length()), trim, mid + Vector3(0.06, 0, 0), Basis(Vector3.RIGHT, -s * a))
				for y: float in [0.2, h - 0.25]:
					kit.part(kit.box(0.04, 0.14, lz), trim, Vector3(0.16, y, mid.z))
			kit.part(kit.box(0.3, 0.28, 2.0 * half + 0.6), trim, Vector3(0.05, h + 0.11, 0.0))
			kit.part(kit.box(0.2, 0.26, 0.2), kit.window_glow, Vector3(0.3, h + 0.5, 0.0))
		"portal":
			# A stone surround: two jambs, a header and a keystone.
			var stone := mat("stone")
			for s: float in [-1.0, 1.0]:
				kit.part(kit.box(0.34, h, 0.36), stone, Vector3(0.05, h * 0.5, s * (half + 0.13)))
			kit.part(kit.box(0.4, 0.4, 2.0 * half + 1.0), stone, Vector3(0.05, h + 0.17, 0.0))
			kit.part(kit.box(0.46, 0.5, 0.4), stone, Vector3(0.05, h + 0.2, 0.0))
		"mouth":
			# Issue #1226: a furnace mouth: a dark surround, and over the way in an
			# arch whose lunette glows in the look's "door_glow" finish (the embers).
			var glow := mat(str(look.get("door_glow", "door_glow")))
			for s: float in [-1.0, 1.0]:
				kit.part(kit.box(0.7, h, 0.7), trim, Vector3(0.3, h * 0.5, s * (half + 0.35)))
			kit.part(kit.box(0.7, 0.3, (half + 0.7) * 2.0), trim, Vector3(0.3, h + 0.15, 0.0))
			kit.part(kit.arch(half, half + 0.7, 0.7), trim, Vector3(0.3, h + 0.3, 0.0))
			kit.part(kit.arch(0.0, half - 0.15, 0.2), glow, Vector3(0.2, h + 0.3, 0.0))
		"round_arch":
			_round_arch(half, h)
		"ring":
			# A round ring, as wide as the gap, its inner rim lit.
			var cy := maxf(half, h - half)
			for flip: float in [0.0, PI]:
				kit.part(kit.arch(half, half + 0.4, 0.6), trim, Vector3(0.0, cy, 0.0), Basis(Vector3.RIGHT, flip))
				kit.part(kit.arch(half - 0.06, half, 0.2), kit.door_glow, Vector3(0.0, cy, 0.0), Basis(Vector3.RIGHT, flip))
		_:
			# "arch": today's portal: posts, an arch and a glowing lunette over the door.
			var gx := 0.35
			for s: float in [-1.0, 1.0]:
				kit.part(kit.box(0.8, h, 0.7), kit.trim, Vector3(gx, h * 0.5, s * (half + 0.35)))
				kit.part(kit.box(0.06, h * 0.8, 0.08), kit.door_glow, Vector3(gx + 0.42, h * 0.5, s * (half + 0.1)))
			kit.part(kit.box(0.8, 0.3, (half + 0.7) * 2.0), kit.trim, Vector3(gx, h + 0.15, 0.0))
			kit.part(kit.arch(half, half + 0.7, 0.8), kit.trim, Vector3(gx, h + 0.3, 0.0))
			kit.part(kit.arch(0.0, half - 0.15, 0.2), kit.door_glow, Vector3(gx - 0.1, h + 0.3, 0.0))
	kit._xf = frame


# ------------------------------------------------------------------ pieces

## One look piece, with its copies ("repeat", "around").
func _piece(p: Dictionary, lay: Dictionary) -> void:
	var base := origin
	if p.has("marker"):
		base = Vector3.INF
		for mk: Dictionary in lay.get("markers", []):
			if str(mk.get("id", "")) == str(p.marker):
				base = _v3(mk.pos)
		if base == Vector3.INF:
			return                             # a town without that marker has no such piece
	var at := base + _v3(p.get("at", [0, 0, 0]))
	var r: Array = p.get("rot", [0, 0, 0])
	var basis := Basis.from_euler(Vector3(deg_to_rad(float(r[0])), deg_to_rad(float(r[1])), deg_to_rad(float(r[2]))))
	var m := mat(str(p.get("finish", "trim")))
	var solid := bool(p.get("solid", false))
	if p.has("around"):
		var ar: Dictionary = p.around
		var axis := _v3(ar.get("axis", [0, 1, 0])).normalized()
		var arm := _v3(ar.get("arm", [0, 0, 0]))
		for i in int(ar.get("count", 1)):
			var turn := Basis(axis, deg_to_rad(float(ar.get("start", 0.0)) + float(ar.get("step", 360.0 / maxf(float(ar.get("count", 1)), 1.0))) * i))
			_shape(p, m, at + turn * arm, turn * basis, solid)
		return
	var rep: Dictionary = p.get("repeat", {})
	var step := _v3(rep.get("step", [0, 0, 0]))
	for i in int(rep.get("count", 1)):
		_shape(p, m, at + step * float(i), basis, solid)


func _shape(p: Dictionary, m: Material, at: Vector3, basis: Basis, solid: bool) -> void:
	var s: Array = p.get("size", [1, 1, 1])
	var mesh: Mesh
	match str(p.get("shape", "box")):
		"casa":                                # issue #1230: a part the casa already has (_casa)
			_casa(p, m, at, basis)
			return
		"heights":                             # issue #1231: a piece a Red Heights block already has (_heights)
			_heights(p, at, basis)
			return
		"cyl":
			mesh = kit.cyl(float(s[0]), float(s[1]), float(s[2]), int(p.get("seg", 16)))
		"gable":
			_gable(p, m, at)
			return
		"dome":
			_dome(s, m, at, int(p.get("seg", 20)), solid)
			return
		"arc":                                 # issue #1225: a curved plate, a rib, a ring
			mesh = _arc(p)
		"ball":                                # issue #1225: a ball or a half one, squashed by "scale"
			mesh = kit.ball(float(s[0]), float(s[1]), bool(p.get("hemi", false)), int(p.get("seg", 16)))
			var sc: Array = p.get("scale", [1, 1, 1])
			basis = basis * Basis.from_scale(Vector3(float(sc[0]), float(sc[1]), float(sc[2])))
		_:
			mesh = kit.box(float(s[0]), float(s[1]), float(s[2]))
	if solid:
		kit.solid_part(mesh, m, at, basis)
	else:
		kit.part(mesh, m, at, basis)


## The triangle of wall under a pitched roof, as two boxes: each lies along one
## slope from the eave to the ridge and reaches down to the triangle's foot, so
## together they fill it; what hangs below the eave line is inside the wall under
## it (make `thick` less than that wall's, so no face is shared). `at`: the foot
## of the ridge at eave height, in the wall's middle; `along`: the axis its base
## runs on ("v": an end wall facing along u; "u": one facing along v).
func _gable(p: Dictionary, m: Material, at: Vector3) -> void:
	var half := float(p.get("half", 4.0))
	var rise := float(p.get("rise", 2.0))
	var thick := float(p.get("thick", 0.3))
	var run := Vector3(0, 0, 1) if str(p.get("along", "v")) == "v" else Vector3(1, 0, 0)
	var slope := Vector2(half, rise).length()
	var deep := half * rise / slope                  # from a slope down to the triangle's foot
	var under := float(p.get("under", 0.16))         # its top this far under the slope: under the roof's sheet, not in its plane
	for s: float in [-1.0, 1.0]:
		var eave := run * (s * half)
		var ridge := Vector3(0, rise, 0)
		var x := (ridge - eave).normalized()                              # up the slope
		var inward := (run * (-s * rise) + Vector3(0, -half, 0)) / slope   # square off it, toward the foot
		var y := -inward
		var basis := Basis(x, y, x.cross(y))
		kit.part(kit.box(slope, deep, thick), m, at + (eave + ridge) * 0.5 + inward * (deep * 0.5 + under), basis)


## Issue #1229: an open round arch in a square opening (door type "round_arch"),
## plain stone: an arch ring inside the wall's thickness, springing from the
## jambs `half` under the opening's top and wide enough to fill the corners over
## it (what reaches past the opening is inside the wall). Called in the door's
## frame: +x out of the wall's face, the wall behind it.
func _round_arch(half: float, h: float) -> void:
	kit.part(kit.arch(half, half * 1.45, 0.3), mat("stone"), Vector3(-0.2, h - half, 0.0))


## Issue #1229: a dome (piece shape "dome"; `size`: its radius and its height),
## standing on `at`: six slices of cone, each a cylinder of the kit's (a sphere
## mesh comes out of the merged batch at half its height, which the round huts'
## low caps are drawn for). `solid` gives it the huts' collider too, a cylinder a
## little inside it.
func _dome(s: Array, m: Material, at: Vector3, seg: int, solid: bool) -> void:
	var r := float(s[0])
	var h := float(s[1])
	var n := 6
	for k in n:
		var a0 := PI * 0.5 * k / n
		var a1 := PI * 0.5 * (k + 1) / n
		var y0 := h * sin(a0)
		var y1 := h * sin(a1)
		kit.part(kit.cyl(maxf(r * cos(a1), 0.02), r * cos(a0), y1 - y0, seg), m, at + Vector3(0.0, (y0 + y1) * 0.5, 0.0))
	if solid:
		kit.solid_dome(r * 0.8, h * 0.8, at)


# ------------------------------------------------------------------ the beam

## Issue #1224: the look file's "beam" (a lighthouse lamp's), for the caller to
## stand with beam_node: { at (the lamp, in the layout's frame), length, radius
## [at the lamp, at the far end], colour, alpha, turn_s }. None: [].
func _beams() -> Array:
	var out: Array = []
	if look.has("beam"):
		var b: Dictionary = (look.beam as Dictionary).duplicate()
		b["at"] = origin + _v3(b.at)
		out.append(b)
	return out


## One beam of `_beams()`: a cone of haze (ClubTextures.beam) lying level from the
## lamp, turned slowly about it by a looping tween (no script, nothing per frame
## of ours). One node and one draw: it moves, so it is not in the kit's batches.
static func beam_node(b: Dictionary) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = "LampBeam"
	pivot.position = b.at
	var r: Array = b.get("radius", [0.4, 1.6])
	var length := float(b.get("length", 24.0))
	var cone := CylinderMesh.new()
	cone.top_radius = float(r[1])
	cone.bottom_radius = float(r[0])
	cone.height = length
	cone.radial_segments = 16
	cone.rings = 1
	cone.cap_top = false
	cone.cap_bottom = false
	var mi := MeshInstance3D.new()
	mi.mesh = cone
	mi.material_override = ClubTextures.beam(Color(str(b.get("colour", "#fff0c0"))), float(b.get("alpha", 0.07)))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.transform = Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(length * 0.5, 0.0, 0.0))     # its axis along +x, the narrow end at the lamp
	pivot.add_child(mi)
	var turn := float(b.get("turn_s", 0.0))
	if turn > 0.0:
		pivot.ready.connect(func() -> void:
			pivot.create_tween().set_loops().tween_property(pivot, "rotation:y", TAU, turn).as_relative())
	return pivot


static func _v3(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


# ------------------------------------------------------------------ the casa's parts

## Issue #1230 (the Crown's Courtyard Club): the casa's own builder (TownVilla.V),
## in the style the town's palace wears (TownVilla.cantina_cfg; the casa's own
## colours where a town has neither).
var _villa: TownVilla.V


func _v() -> TownVilla.V:
	if _villa == null:
		_villa = TownVilla.V.new(kit, TownVilla.cantina_cfg(kit), { "id": "cantina" })
		_villa.wall = _villa.stucco_wall()
	return _villa


## The "casa" finish kind: { "kind": "casa", "of": ... } is one of the materials
## the palace and the casa cantina are drawn in: "stucco" (the wall's plaster),
## "stone" (the trim), "lantern" (its glow), "checker" (two of its colours as
## floor tiles `size` m across: "a" and "b" name them) or any colour of the
## casa's (content/look/ranch_homes.json: beam, wood, iron, terracotta_dark...).
func _casa_mat(f: Dictionary) -> Material:
	var v := _v()
	var of := str(f.get("of", "stucco"))
	match of:
		"stucco":
			return v.stucco_wall()
		"stone":
			return v.stone_trim()
		"lantern":
			return v.lantern
		"checker":
			return ClubTextures.checker(v.col(str(f.get("a", "terracotta_dark"))), v.col(str(f.get("b", "patio"))), float(f.get("size", 1.2)))
	return v._flat(of, float(f.get("rough", 0.85)))


## A "casa" piece: a part the palace or a villa already has, by its "part":
##   roof        a tiled gable roof over a block `size` [along u, along v] whose
##               wall tops' middle is `at` (TownVilla._roof, with its colliders)
##   coping      a tile cap `size` [length, wall thickness] along a wall's top
##   arch        an arch panel hung from `at`: `size` [width, drop, depth];
##               "along": "v" for an opening that runs along v (TownPalaceLook._panel)
##   balustrade  a rail with balusters along the longer side of the box `size`
##               about `at` (TownPalaceLook._balustrade)
##   lantern     an iron lantern on a chain "drop" long hung from `at`
##   ring        a flat ring about `at`: `size` [inner radius, outer radius, height]
##   string      a string of lamps from `at` to "to", "count" of them, hanging
##               "sag" in the middle, in the piece's finish, on a dark cord
func _casa(p: Dictionary, m: Material, at: Vector3, basis: Basis) -> void:
	var v := _v()
	var s: Array = p.get("size", [1, 1, 1])
	match str(p.get("part", "")):
		"roof":
			TownVilla._roof(v, at, float(s[0]), float(s[1]))
		"coping":
			TownVilla._coping(v, Transform3D(basis, at), float(s[0]), float(s[1]), false)
		"arch":
			TownPalaceLook._panel(v, float(s[0]), float(s[1]), float(s[2]), m, at, str(p.get("along", "u")) == "v")
		"balustrade":
			var half := Vector3(float(s[0]), float(s[1]), float(s[2])) * 0.5
			TownPalaceLook._balustrade(v, at - half, at + half)
		"lantern":
			TownPalaceLook._lantern(v, at, float(p.get("drop", 0.9)))
		"ring":
			kit.part(kit.ring(float(s[0]), float(s[1]), 0.0, float(s[2]), int(p.get("seg", 40))), m, at)
		"string":
			var to := at + _v3(p.to) - _v3(p.get("at", [0, 0, 0]))
			var n := maxi(2, int(p.get("count", 12)))
			var sag := float(p.get("sag", 1.2))
			var was := at
			for i in n + 1:
				var t := float(i) / float(n)
				var q := at.lerp(to, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
				if i > 0:
					var d := q - was
					v.box(Vector3(0.025, 0.025, d.length()), v.iron, (q + was) * 0.5, Basis.looking_at(d, Vector3.UP))
				if i > 0 and i < n:
					kit.part(kit.box(0.16, 0.2, 0.16), m, q - Vector3(0, 0.12, 0))
				was = q


# ------------------------------------------------------------------ the Heights' parts

## Issue #1231 (the Paper Moon, Lantern Market): a "heights" piece is a part a
## Red Heights block already wears (HeightsFacade), in the palette of the look
## file's "heights_style" (a look of content/look/heights_city.json: "market",
## "noir", "works"), so a cantina in the city is dressed in the city's own
## materials. `at` is the piece's frame on the wall's face, +x out of it ("rot"
## turns it for another face). By its "part":
##   balcony      a slab and a rail under a window whose middle is `at`; "pot"
##   fire_escape  landings and stairs up a wall: `at` one storey under the first
##                landing's floor, `size` [height above `at`, a storey's height]
##   tower_sign   a tall blade sign of glyphs from `at` up `size`[0]
##   awning       a cloth awning over a door `size`[0] wide, `at` on the paving
##                under its middle; "pair": the two cloths of its stripes (the
##                style's `cloth` list)
##   glyphs       a row of `count` neon glyphs `size`[0] tall on the face at `at`
## "seed": the scheme (which trim, board and neons); "neon": [i, j] names the
## two neons instead (the style's `neons` list).
func _heights(p: Dictionary, at: Vector3, basis: Basis) -> void:
	var pal: Dictionary = HeightsCity.facade_pal(kit, mats, str(look.get("heights_style", "noir")))
	var seed := int(p.get("seed", look.get("heights_seed", 1)))
	var s: Dictionary = HeightsFacade.scheme(pal, seed)
	var neons: Array = pal.neons
	if p.has("neon") and not neons.is_empty():
		s["neon"] = neons[int(p.neon[0]) % neons.size()]
		s["neon2"] = neons[int(p.neon[1]) % neons.size()]
	if p.has("pair"):
		s["awning_pair"] = p.pair
	s["pot"] = bool(p.get("pot", false))
	var sz: Array = p.get("size", [1, 1, 1])
	kit._xf = frame * Transform3D(basis, at)
	match str(p.get("part", "")):
		"balcony":
			HeightsFacade.balcony(kit, pal, s, 0.0, 0.0, 0.0)
		"fire_escape":
			HeightsFacade.fire_escape(kit, pal, 0.0, float(sz[0]), float(sz[1]), 0.0)
		"tower_sign":
			HeightsFacade.tower_sign(kit, pal, s, 0.0, 0.0, float(sz[0]), 0.0)
		"awning":
			HeightsFacade.awning(kit, pal, s, 0.0, float(sz[0]) + 1.4, 0.0)
		"glyphs":
			HeightsFacade.glyphs(kit, s.neon, 0.0, 0.0, 0.0, int(p.get("count", 3)), float(sz[0]), seed)
	kit._xf = frame
