class_name DroidMerchantOutposts
extends Node3D
## Issue #93: three small, independent droid-trading relays scattered over the
## home planet. Their footprints and map coordinates come from core location and
## world data; this node adds the compact huts, conspicuous antenna arrays, and
## their keepers. It does not join or alter the Remnant's story outposts.
## Issue #355: painted, chipped metal (StallTextures), and droid parts and the
## items in content/look/items.json "stalls" > "droid_posts" on the merchant table.

const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const MerchantNPC := preload("res://src/systems/npc/merchant_npc.gd")
const POST_IDS := ["droid_post_wash", "droid_post_ridge", "droid_post_basin"]
const OUTFIT := { "head": "local", "torso": "local:blue", "legs": "local:darker" }

var demo
var ground: WorldGround
var sites: Array = []       ## { id, label, pos, face, xf }


func setup(town_demo, world_ground: WorldGround) -> void:
	demo = town_demo
	ground = world_ground
	name = "DroidMerchantOutposts"


## Issue #1191: a generated planet's droid posts (its `places` block, PlanetPlaces):
## landmarks of a droid_post_* location with a "place". Those not in sight yet wait
## here ({ lm, loc, at }); the town's trickle builds each as it comes into view.
var _pending: Array = []


## Whether world `w` (a generated planet's) has droid posts of its own (issue #1191).
static func on_world(w: Dictionary) -> bool:
	for lm in w.get("landmarks", []):
		if lm.has("place") and str(lm.get("location", "")).begins_with("droid_post_"):
			return true
	return false


func _ready() -> void:
	if demo != null and ground != null and str(demo.planet.get("id", "")) != PlanetGen.home_id() and on_world(demo.world):
		_ready_places()
		return
	if demo == null or ground == null or str(demo.planet.get("id", "")) != PlanetGen.home_id():
		return
	var cc: CoreContent = CoreContent.shared()
	var world: Dictionary = demo.world if not demo.world.is_empty() else cc.world_for_town("port_town")
	for id in POST_IDS:
		for lm in world.get("landmarks", []):
			if str(lm.get("location", "")) != id:
				continue
			var loc := cc.get_location(id)
			if loc.is_empty():
				push_error("DroidMerchantOutposts: missing location " + id)
				continue
			_build_site(lm, loc)


## Issue #1191: a generated planet's posts: those the player could see now are
## built, the rest wait for late_step (build by sight, as the ranches).
func _ready_places() -> void:
	var cc: CoreContent = CoreContent.shared()
	for lm in demo.world.get("landmarks", []):
		if not (lm.has("place") and str(lm.get("location", "")).begins_with("droid_post_")):
			continue
		var loc := cc.get_location(str(lm.location))
		if loc.is_empty():
			push_error("DroidMerchantOutposts: missing location " + str(lm.location))
			continue
		var at := WorldGround._v3(lm.get("at", [0, 0, 0]))
		var sp := ground.sphere()
		var origin := sp.surface_at(at.x, at.z) if sp != null else Vector3(at.x, ground.terrain.height_at(at.x, at.z), at.z)
		_pending.append({ "lm": lm, "loc": loc, "at": origin })
	_take_in_sight(false)


## Issue #1191: the town's trickle (town_demo._build_by_sight): the next post that
## has come into sight, built and handed to the droid merchants. True when one was.
func late_step() -> bool:
	return _take_in_sight(true, 1) > 0


## Builds up to `most` waiting posts the player could see (all with -1).
## `late`: hand each to DroidController's vendor sites (it read them at its start).
func _take_in_sight(late: bool, most := -1) -> int:
	var made := 0
	for p in _pending.duplicate():
		if most >= 0 and made >= most:
			break
		if not demo.has_method("could_see") or demo.could_see(p.at):
			_pending.erase(p)
			_build_site(p.lm, p.loc)
			made += 1
			var droids = demo.get("droids") if late else null
			if droids != null and is_instance_valid(droids) and "vendor_sites" in droids and not droids.vendor_sites.has(sites[-1]):
				droids.vendor_sites.append(sites[-1])
	return made


func _build_site(lm: Dictionary, loc: Dictionary) -> void:
	var map_at := WorldGround._v3(lm.get("at", [0, 0, 0]))
	var origin := Vector3(map_at.x, ground.terrain.height_at(map_at.x, map_at.z), map_at.z)
	var yaw := deg_to_rad(float(lm.get("yaw_deg", 0.0)))
	var sp := ground.sphere()
	var basis := Basis(Vector3.UP, yaw)
	if sp != null:
		origin = sp.surface_at(map_at.x, map_at.z)
		basis = PlanetSphere.tilt_to(ground.up_at(origin)) * basis
	var xf := Transform3D(basis, origin)
	var root := Node3D.new()
	root.name = str(lm.get("id", loc.get("id", "DroidRelay"))).to_pascal_case()
	add_child(root)
	root.global_transform = xf
	if demo.use_look:
		_dress(root, loc)
	_build_keeper(root, loc)
	var pts: Dictionary = loc.get("points", {})
	var vendor := _world_point(xf, WorldGround._v3(pts.get("merchant", [0, 0, 0])))
	var customer := _world_point(xf, WorldGround._v3(pts.get("customer", [0, 0, 2])))
	var up := ground.up_at(vendor)
	var face := customer - vendor
	face = (face - up * face.dot(up)).normalized()
	sites.append({ "id": str(loc.get("id", "")), "label": str(loc.get("label", "Droid Merchant")),
		"pos": vendor, "face": face, "xf": xf })


func _world_point(xf: Transform3D, local: Vector3) -> Vector3:
	var p := xf * Vector3(local.x, 0.0, local.z)
	var sp := ground.sphere()
	if sp != null:
		var dir := (p - sp.center).normalized()
		return sp.center + dir * (sp.radius + sp.elevation(dir))
	p.y = ground.terrain.height_at(p.x, p.z)
	return p


func _build_keeper(root: Node3D, loc: Dictionary) -> void:
	var pts: Dictionary = loc.get("points", {})
	var at: Vector3 = _world_point(root.global_transform, WorldGround._v3(pts.get("merchant", [0, 0, 0])))
	var face_at: Vector3 = _world_point(root.global_transform, WorldGround._v3(pts.get("customer", [0, 0, 2])))
	var keeper: Node3D
	if demo.use_look:
		keeper = MerchantNPC.new(CharacterKit.new(demo._flat_mats(), 0.0), "local", OUTFIT)
	else:
		keeper = MerchantNPC.new()
	keeper.name = "Keeper"
	add_child(keeper)
	keeper.global_position = at
	var up := ground.up_at(at)
	var facing := face_at - at
	facing = (facing - up * facing.dot(up)).normalized()
	keeper.global_basis = PlanetSphere.tilt_to(up) * Basis(Vector3.UP, atan2(facing.x, facing.z))
	keeper.look_at_target = demo._player


func _dress(root: Node3D, loc: Dictionary) -> void:
	var mats: LookMaterials = demo._flat_mats()
	var look: Dictionary = loc.get("look", {})
	var accent := Color(str(look.get("accent", "#b68a42")))
	var wall := mats.plaster(0.0, 3.4, accent, Color("#49494a"))
	var dark := mats.painted(Color("#202225"), 0.7, 0.35)
	var steel := mats.painted(Color("#71777a"), 0.5, 0.65)
	var trim := mats.painted(accent, 0.65, 0.25)
	var glow := mats.glow(Color("#69e4d6"))
	glow.emission_energy_multiplier = 2.4
	var beacon := mats.glow(Color("#ffad48"))
	beacon.emission_energy_multiplier = 3.2
	for b in loc.get("buildings", []):
		var size := WorldGround._v3(b.get("size", [1, 1, 1]))
		var pos := WorldGround._v3(b.get("position", [0, 0, 0]))
		if str(b.get("id", "")) == "relay_hut":
			_part(root, LookMeshKit.box(size + Vector3(0.25, 0.12, 0.25)), wall, pos + Vector3(0, size.y * 0.5, 0))
			_part(root, LookMeshKit.box(Vector3(size.x + 0.55, 0.24, size.z + 0.55)), dark,
				pos + Vector3(0, size.y + 0.12, 0))
			_part(root, LookMeshKit.box(Vector3(size.x + 0.32, 0.28, size.z + 0.32)), trim,
				pos + Vector3(0, size.y - 0.42, 0))
			_part(root, LookMeshKit.box(Vector3(0.12, 2.25, 1.15)), dark,
				pos + Vector3(size.x * 0.5 + 0.04, 1.12, 0.5))
			_part(root, LookMeshKit.box(Vector3(0.18, 0.12, 1.35)), glow,
				pos + Vector3(size.x * 0.5 + 0.14, 2.45, 0.5))
			_part(root, LookMeshKit.box(Vector3(2.8, 0.12, 1.7)), dark,
				pos + Vector3(size.x * 0.5 + 0.9, 2.5, 1.5))
			# Small roof service panels, visible but subordinate to the tall relay.
			for i in 2:
				_part(root, LookMeshKit.box(Vector3(1.35, 0.08, 0.8)), steel,
					pos + Vector3(-1.5 + i * 1.7, size.y + 0.3, 1.15))
		elif str(b.get("id", "")) == "trade_counter":
			_part(root, LookMeshKit.box(size), dark, pos + Vector3(0, size.y * 0.5, 0))
			_part(root, LookMeshKit.box(Vector3(size.x + 0.2, 0.14, size.z + 0.18)), trim,
				pos + Vector3(0, size.y + 0.07, 0))
		elif str(b.get("id", "")) == "merchant_table":
			var top := Vector3(size.x, 0.12, size.z)
			_part(root, LookMeshKit.box(top), steel, pos + Vector3(0, size.y - top.y * 0.5, 0))
			for x_sign in [-1.0, 1.0]:
				for z_sign in [-1.0, 1.0]:
					_part(root, LookMeshKit.box(Vector3(0.1, size.y - top.y, 0.1)),
						dark, pos + Vector3(x_sign * (size.x * 0.5 - 0.08), (size.y - top.y) * 0.5,
							z_sign * (size.z * 0.5 - 0.08)))
			_part(root, LookMeshKit.box(Vector3(size.x * 0.7, 0.06, size.z * 0.58)), trim,
				pos + Vector3(0, size.y - top.y - 0.04, 0))
			_table_wares(root, pos + Vector3(0, size.y, 0), size, mats, dark)
	# Chocked cargo cases and a small repair trolley keep the yard detailed,
	# without expanding its building footprint.
	_part(root, LookMeshKit.box(Vector3(0.85, 0.8, 0.85)), steel, Vector3(-3.2, 0.4, -2.7))
	_part(root, LookMeshKit.box(Vector3(0.9, 0.7, 0.75)), dark, Vector3(-2.25, 0.35, -2.7))
	_part(root, LookMeshKit.box(Vector3(1.3, 0.12, 0.55)), trim, Vector3(2.0, 0.55, -2.4))
	_antenna_array(root, float(look.get("antenna_height", 8.5)), str(look.get("array_style", "wide")),
		steel, dark, trim, glow, beacon)


## Issue #355: what the keeper sells, on the merchant table (`top`: the middle of
## its top, root frame): a droid head with a lit eye on a stand, a loose arm, a
## servo ring and a few lit cells, and the post's items on the end nearest the
## counter.
func _table_wares(root: Node3D, top: Vector3, size: Vector3, mats: LookMaterials, dark: Material) -> void:
	var shell := mats.painted(Color("#8a8278"), 0.5, 0.55)
	var eye := mats.glow(Color("#ff5a3a"))
	eye.emission_energy_multiplier = 1.2
	var cell := mats.glow(Color("#69e4d6"))
	cell.emission_energy_multiplier = 1.4
	var head := top + Vector3(size.x * 0.22, 0, -size.z * 0.15)
	_part(root, LookMeshKit.cyl(0.07, 0.09, 0.08, 10), dark, head + Vector3(0, 0.04, 0))
	_part(root, LookMeshKit.ball(0.16, 12, 6, 0.28), shell, head + Vector3(0, 0.22, 0))
	_part(root, LookMeshKit.ball(0.045, 12, 6, 0.045), eye, head + Vector3(0, 0.26, 0.14))
	var arm := top + Vector3(size.x * 0.25, 0.04, size.z * 0.25)
	_rod(root, 0.035, 0.5, shell, arm, Vector3.RIGHT)
	_part(root, LookMeshKit.ball(0.055, 12, 6, 0.11), dark, arm + Vector3(-0.25, 0, 0))
	for k in 3:
		_part(root, LookMeshKit.cyl(0.035, 0.035, 0.16, 10), cell, top + Vector3(-size.x * 0.05 + k * 0.1, 0.08, size.z * 0.3))
	var looks: Array = CoreContent.read_json(ItemKit.LOOKS_PATH).get("stalls", {}).get("droid_posts", {}).get("items", [])
	var kit := ItemKit.new(mats)
	var x := -size.x * 0.5 + 0.1
	for l in looks:
		if not kit.has_look(str(l)):
			continue
		var item := kit.build(str(l))
		var turn := Basis(Vector3.UP, PI)          # a case's latch (-Z) to the customer
		var b := ItemKit.bounds(item, Transform3D(turn, Vector3.ZERO))
		if x + b.size.x > size.x * 0.05:
			item.free()
			break
		item.transform = Transform3D(turn, top + Vector3(x - b.position.x, -b.position.y, -b.get_center().z))
		item.set_meta("decor", "stall_item")
		root.add_child(item)
		x += b.size.x + 0.08


## A layered roof relay, deliberately much taller and broader than the little
## house: a mast, three cross-arm tiers, two auxiliary whips, bracing and beacons.
func _antenna_array(root: Node3D, height: float, style: String, steel: Material,
		dark: Material, trim: Material, glow: Material, beacon: Material) -> void:
	# Issue #610: the array is RelayAntenna now, shared with the race gates.
	RelayAntenna.build(root, height, style,
		{ "steel": steel, "dark": dark, "trim": trim, "glow": glow, "beacon": beacon }, Vector3(-1.2, 3.55, -0.7))


func _rod(root: Node3D, radius: float, length: float, mat: Material, at: Vector3,
		direction: Vector3) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 6
	_part(root, mesh, mat, at, Basis(Quaternion(Vector3.UP, direction.normalized())))


func _part(root: Node3D, mesh: Mesh, mat: Material, at: Vector3,
		basis: Basis = Basis.IDENTITY) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)
	mi.position = at
	mi.basis = basis
