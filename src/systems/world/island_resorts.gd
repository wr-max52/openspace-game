class_name IslandResorts
extends Settlements
## Issue #1240: the resorts on a planet's islands (an island's `resort` block,
## content/core/planets/port_tide.json: the far isle's tiki bar and casa houses).
## IslandResort lays each one out as ordinary town boxes and markers in a frame
## on the island's beach; this is the mountain towns' node (Settlements) with a
## beach for a peak, so everything a mountain town does a resort does the same
## way and nothing is written twice:
##   - the ground: every box in the ship's and the speeders' ground from the start;
##   - by sight, and only once the player is within the block's `build_m`: its
##     colliders (one body), its look, its people (the barkeep sells the block's
##     `trade.bar` at the counter; the folk carry the "ranch" meta and have their
##     own Townsfolk, so the town's director and the outpost's alarm leave them be);
##   - drawn within `draw_m`, people asleep past `wake_m`.
## What is its own: where it stands (_start), how near you must be (_take_in_sight)
## and its look (_dress): the bar through CantinaPlanLook, the houses through the
## building kit (casas on a villa world), stucco plinths, pavers, loungers,
## umbrellas, and the island's own palm (VolcanicIsland's mesh, one MultiMesh).
##
## Render rules: one merged mesh a material for the whole resort (the kit), one
## MultiMesh of palms, one light (the plan's), nothing ticked but the people.

## The building kit on an island: its plaster's dirt and bands go by world
## height, which means nothing half round the ball from the town, so every
## plaster material queued is swapped, when the kit is flushed, for a copy laid
## in the resort's own frame (as Settlements.SettleKit, without its stone).
class ResortKit extends "res://src/systems/world/town_buildings.gd":
	var _local := {}

	func _init(m: LookMaterials, l: LookEnvironment) -> void:
		super(m, l)

	func flush_merged(parent: Node3D, frame: Transform3D) -> int:
		var inv := parent.global_transform.affine_inverse()
		for key in _groups:
			var g: Array = _groups[key]
			g[1] = _here(g[1], inv)
		return super(parent, frame)

	func _here(m: Material, inv: Transform3D) -> Material:
		if not (m is ShaderMaterial and (m as ShaderMaterial).shader == LookMaterials.PLASTER):
			return m
		if not _local.has(m):
			var c := (m as ShaderMaterial).duplicate() as ShaderMaterial
			c.set_shader_parameter("local_from_world", Projection(inv))
			_local[m] = c
		return _local[m]


var _own_step := false          ## a direct boot: this node steps its own late build
var _palm_wait: Array = []         ## places dressed before the island's look was built


func setup(town_demo, world_ground: WorldGround, planet_cfg: Dictionary) -> void:
	super(town_demo, world_ground, planet_cfg)
	name = "IslandResorts"
	cfg = {}


## Lay every resort out on its beach and put it in the ship's ground.
func _start() -> void:
	_started = true
	_cc = CoreContent.shared()
	var sp := ground.sphere()
	if sp == null:
		return
	_wake = 0.0
	_draw = 0.0
	for s in IslandResort.sites(planet, sp):
		s["label"] = place_name(s.place, str(s.id))
		s["pieces"] = []                       # no way up: Settlements.way_up is this
		_wake = maxf(_wake, float(s.place.get("wake_m", 220.0)))
		_draw = maxf(_draw, float(s.place.get("draw_m", 700.0)))
		_ground_boxes(s)
		places.append(s)
		_pending.append(s)


## A resort's name: its block's own `name`, else the name engine's (the block's
## `name_kind`), the same in every game and on the map (key "resort:<id>").
static func place_name(resort: Dictionary, id: String) -> String:
	if str(resort.get("name", "")) != "":
		return str(resort.name)
	return WorldState.names.name_for(str(resort.get("name_kind", "town")), "resort:" + id)


## A direct boot builds what is in sight and near, no more: the rest waits for
## the late step, as on a staged handoff (the town's own build takes every place).
func build() -> void:
	_own_step = true
	while not build_step():
		pass


## Built by sight, and only once someone is within its `build_m`.
func _take_in_sight() -> void:
	for s in _pending.duplicate():
		var at: Vector3 = (s.xf as Transform3D).origin
		if _whole or demo == null or not demo.has_method("could_see") \
				or (demo.could_see(at, float(s.height) + 15.0) and _within(at, float(s.place.get("build_m", 900.0)))):
			_pending.erase(s)
			_queue.append(_place.bind(s))
			if late:
				_late_ids.append(str(s.id))


func _within(at: Vector3, m: float) -> bool:
	if demo.sight_eye().distance_to(at) <= m:
		return true
	if NetSession.is_host():
		for o in NetSession.others():
			if (o.pos as Vector3).distance_to(at) <= m:
				return true
	return false


## The bar sells what its own block says (`trade.bar`).
func _trade_for(s: Dictionary, m: Dictionary, post: String) -> void:
	cfg = s.place
	super(s, m, post)
	cfg = {}


func _physics_process(dt: float) -> void:
	super(dt)
	# A direct boot has no trickle running: one piece a frame from here instead.
	if _own_step and not (_pending.is_empty() and _queue.is_empty()):
		late_step()
	if not _palm_wait.is_empty() and demo != null and demo.get("islands") != null:
		var wait := _palm_wait.duplicate()
		_palm_wait.clear()
		for s in wait:
			_palms(s)


# ------------------------------------------------------------------ the look

func _dress(s: Dictionary) -> void:
	var mats := _mats()
	var kit := ResortKit.new(mats, demo.look)
	var root: Node3D = s.root
	for l: Dictionary in draw(kit, mats, s):
		_light(root, l.at, l.colour, l.energy, l.range)
	_band_props(s)
	kit.flush_merged(root, Transform3D.IDENTITY)
	_palms(s)
	_draw_range(root)


## Everything the resort draws, queued in `kit` in the resort's frame: the houses
## (the kit's own looks) on their stucco plinths, the beach's dressing and the
## bar (CantinaPlanLook). Returns the bar's lights for the caller to make.
## Static, so a test can audit the very boxes that are drawn.
static func draw(kit, mats: LookMaterials, s: Dictionary) -> Array:
	var stucco := mats.plaster(0.0, -1000.0, LookMaterials.CLOTH_SAND, Color(str(s.place.get("look", {}).get("plinth", "#ead9bf"))))
	for b in s.lay.boxes:
		if b.has("plan"):
			continue                                # the bar: CantinaPlanLook's
		kit._xf = Transform3D.IDENTITY
		if str(b.get("look", "")) != "" and kit.build(b):
			continue
		var cs := Greybox.center_size(b)
		kit._xf = Transform3D.IDENTITY
		kit.part(kit.box((cs[1] as Vector3).x, (cs[1] as Vector3).y, (cs[1] as Vector3).z), stucco, cs[0])
	kit._xf = Transform3D.IDENTITY
	_beach(s, kit, mats)
	if CantinaPlanLook.wanted(s.lay):
		return CantinaPlanLook.dress(kit, mats, s.lay, stucco).lights
	return []


## Pavers on the path, loungers and umbrellas on the sand (IslandResort's `dress`).
static func _beach(s: Dictionary, kit, mats: LookMaterials) -> void:
	var d: Dictionary = s.lay.get("dress", {})
	var lk: Dictionary = s.place.get("look", {})
	var stone := mats.mottled(Color(str(lk.get("paver", "#d6c29c"))), 1.0)
	var wood := mats.wood(Color(str(lk.get("lounger", "#8a5f3a"))), 0.85)
	var thatch := mats.woven(Color(str(lk.get("thatch", "#c9a860"))))
	var towels: Array = [mats.rug(Color(str(lk.get("towel_a", "#2f8a7a")))), mats.rug(Color(str(lk.get("towel_b", "#b85a3a"))))]
	var size: Vector3 = IslandResort.PAVER
	for xf: Transform3D in d.get("pavers", []):
		kit.part(kit.box(size.x, size.y, size.z), stone, xf.origin, xf.basis)
	var k := 0
	for xf: Transform3D in d.get("loungers", []):
		var tilt := Basis(Vector3.BACK, deg_to_rad(35.0))
		kit.part(kit.box(1.25, 0.08, 0.62), wood, xf * Vector3(0.625, 0.3, 0), xf.basis)
		kit.part(kit.box(0.75, 0.08, 0.62), wood, xf * (Vector3(1.25, 0.3, 0) + tilt * Vector3(0.375, 0, 0)), xf.basis * tilt)
		for lx: float in [0.12, 1.15]:
			kit.part(kit.box(0.06, 0.3, 0.56), wood, xf * Vector3(lx, 0.11, 0), xf.basis)
		kit.part(kit.box(1.15, 0.02, 0.5), towels[k % towels.size()], xf * Vector3(0.625, 0.35, 0), xf.basis)
		k += 1
	for at: Vector3 in d.get("umbrellas", []):
		kit.part(kit.cyl(0.05, 0.05, 2.7, 8), wood, at + Vector3(0, 1.3, 0))
		kit.part(kit.cyl(0.08, 1.7, 0.8, 12), thatch, at + Vector3(0, 2.85, 0))


## The island's palm at the resort's spots: one MultiMesh of the mesh the island
## already made (VolcanicIsland.palm_mesh), a thin collider up each trunk. An
## island still on its worker when the resort is dressed gets them when it lands.
func _palms(s: Dictionary) -> void:
	var palms: Array = s.lay.get("dress", {}).get("palms", [])
	var isl = demo.get("islands") if demo != null else null
	if palms.is_empty():
		return
	if isl == null or not is_instance_valid(isl):
		_palm_wait.append(s)                   # the island's look is a later build step
		return
	if isl.get("palm_mesh") == null:
		if not bool(isl.built):
			isl.finished.connect(_palms.bind(s), CONNECT_ONE_SHOT)
		return
	var root: Node3D = s.root
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = isl.palm_mesh
	mm.instance_count = palms.size()
	var body := StaticBody3D.new()
	body.name = "PalmTrunks"
	for i in palms.size():
		var xf: Transform3D = palms[i]
		mm.set_instance_transform(i, xf)
		var sc := xf.basis.get_scale().x
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.3 * sc
		cyl.height = 3.0 * sc
		var cs := CollisionShape3D.new()
		cs.shape = cyl
		cs.transform = Transform3D(xf.basis.orthonormalized(), xf.origin) * Transform3D(Basis.IDENTITY, Vector3(0, 1.5 * sc, 0))
		body.add_child(cs)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Palms"
	mmi.multimesh = mm
	root.add_child(mmi)
	root.add_child(body)
	_draw_range(mmi)
	mmi.visibility_range_end = _draw
	mmi.visibility_range_end_margin = DRAW_FADE
