extends Node3D
## Issue #1157: one street scene (StreetScenes plans where), its props and its
## people. `dress` puts the props into a town building kit (boxes, cylinders and
## balls in the kit's woods, metal and a few flat colours from
## content/look/street_scenes.json), so a scene flushes as one mesh a material;
## it gives back where each person stands and what they do, the effects and the
## colliders. QuarterLife builds the node, flushes the kit under it, then adds
## the people one a tick (add_figure: the real look of a soldier profile on the
## one skeleton, posed, no brain) and the stray dog.
##
## The people move by StreetMoves at `fps` while you are within move_m
## (set_awake), and are hidden past people_m (set_seen). The water tap's queue
## turns over: the one at the tap fills their jar, carries it round to the back
## and the others step up (BodyAnimator's walk between the spots).
##
## The scene's own frame: its footprint's middle on the floor, +z the way it
## faces (to its street), +x along the street.

const Moves := preload("res://src/systems/anim/street_moves.gd")
const BA := preload("res://src/systems/anim/body_animator.gd")
const CoreData := preload("res://src/systems/dataload/core_content.gd")
const LOOK_PATH := "res://content/look/street_scenes.json"
const KINDS := ["chai_cart", "smokers", "trash_heap", "water_tap", "wall_shrine", "pocket_garden", "busker"]

static var _look: Dictionary = {}
static var _held_meshes: Dictionary = {}

var kind := ""
var spec: Dictionary = {}
var cfg: Dictionary = {}               ## the kind's numbers (street_scenes.json kinds)
var figures: Array = []                ## { holder, body, joints, skin, p, held, anim }
var fx: Array = []                     ## CPUParticles3D: steam, or a smoker's breath (by figure)
var stream: MeshInstance3D             ## the tea's or the tap's stream
var dog: Node3D                        ## the trash heap's stray (add_dog)
var slot: Dictionary = {}              ## its street's { a, b, w } (QuarterLife._reach)
var eye := Vector3.INF                 ## the camera in our own frame (QuarterLife sets it)
var _dog_home := Vector3.ZERO
var _dog_to := Vector3.ZERO
var _dog_off := false                  ## it has trotted off and waits for you to go
var mats: LookMaterials
var t := 0.0
var fps := 15.0
var awake := true
var _acc := 0.0
var _streams := 0                      ## frames the stream has shown (tests)
var music: AudioStreamPlayer3D         ## the busker's
var _flame_mat: StandardMaterial3D
var _flame_energy := 1.0
var _nod_until := -1.0


## A glow in colour `key`, one material a colour for every scene (LookMaterials
## makes a new one each call).
static var _glows := {}
static func glow(m: LookMaterials, key: String) -> Material:
	if not _glows.has(key):
		_glows[key] = m.glow(lc(key))
	return _glows[key]


static func look() -> Dictionary:
	if _look.is_empty():
		_look = CoreData.read_json(LOOK_PATH)
	return _look


static func lc(key: String, fallback := "#808080") -> Color:
	var v = look().get(key, fallback)
	return Color(str(v[0] if v is Array else v))


static func lcs(key: String, fallback := "#808080") -> Array:
	var v = look().get(key, [fallback])
	var out: Array = []
	for c in (v if v is Array else [v]):
		out.append(Color(str(c)))
	return out


func setup(p_kind: String, p_spec: Dictionary, p_cfg: Dictionary, p_mats: LookMaterials, p_fps := 15.0) -> void:
	kind = p_kind
	spec = p_spec
	cfg = p_cfg
	mats = p_mats
	fps = maxf(p_fps, 1.0)
	name = "Scene_%s" % kind


# ------------------------------------------------------------------ props

## Dress `kind` into `kit` in the frame `xf` (the scene's own), `size` its
## footprint ([along, deep]), `seed` its pick of colours and clutter. Gives
## { people: [{ at, yaw, move, hold, seed }], fx: [{ kind, at }], solids:
## [[Transform3D, Vector3 size]], dog: Vector3 or null, queue: {...} }.
static func dress(p_kind: String, kit, xf: Transform3D, size: Vector2, seed: int) -> Dictionary:
	kit._xf = xf
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	match p_kind:
		"chai_cart":
			return _chai(kit, size, rng)
		"smokers":
			return _smokers(kit, size, rng)
		"trash_heap":
			return _trash(kit, size, rng)
		"water_tap":
			return _tap(kit, size, rng)
		"wall_shrine":
			return _shrine(kit, size, rng)
		"pocket_garden":
			return _garden(kit, size, rng)
		"busker":
			return _busker(kit, size, rng)
		# Issue #1257: one of the shelf's folk in a works block's open bay
		# (HeightsWorks; the bay has the props): crouched at the forge's fire, or
		# standing at the bench. They face the bay's back wall.
		"bay_forge":
			return { "people": [_person(Vector3.ZERO, PI, "tend", "", rng.randi())], "fx": [], "solids": [] }
		"bay_bench":
			return { "people": [_person(Vector3.ZERO, PI, "queue", "", rng.randi())], "fx": [], "solids": [] }
	return { "people": [], "fx": [], "solids": [] }


static func _person(at: Vector3, yaw: float, move: String, hold := "", seed := 0) -> Dictionary:
	return { "at": at, "yaw": yaw, "move": move, "hold": hold, "seed": seed }


## A yaw that turns a person's front (+z) toward `dir` (x, z).
static func _yaw_to(dir: Vector2) -> float:
	return atan2(dir.x, dir.y)


static func _chai(kit, size: Vector2, rng: RandomNumberGenerator) -> Dictionary:
	var m: LookMaterials = kit.mats
	var wood: Material = m.wood(lc("cart"), 0.8)
	var trim: Material = m.wood(lc("cart_trim"), 0.7)
	var brass: Material = m.tin(lc("brass"), 0.4, 0.7)
	var tea: Material = m.glazed(lc("tea"), 0.4)
	var glass: Material = m.glazed(lc("glass"), 0.25)
	var coals: Material = glow(m, "coals")
	var cloths: Array = lcs("canopy")
	var canopy: Material = m.cloth(cloths[rng.randi() % cloths.size()])
	var valance: Material = m.cloth(cloths[(rng.randi() + 1) % cloths.size()])
	var stool: Material = m.wood(lc("stool"), 0.85)
	var hx := size.x * 0.5
	var c := Vector3(-hx + 1.25, 0.0, -0.35)          # the cart's middle on the floor
	# Two wheels, a pair of legs at the handle end, the box on them.
	for sz in [-0.45, 0.45]:
		kit.part(kit.cyl(0.32, 0.32, 0.07, 16), kit.metal, c + Vector3(0.25, 0.32, sz), Basis(Vector3.RIGHT, PI * 0.5))
		kit.part(kit.cyl(0.07, 0.07, 0.09, 8), trim, c + Vector3(0.25, 0.32, sz), Basis(Vector3.RIGHT, PI * 0.5))
		kit.part(kit.box(0.06, 0.56, 0.06), wood, c + Vector3(-0.68, 0.28, sz * 0.8))
	kit.part(kit.box(0.04, 0.04, 0.96), kit.metal, c + Vector3(0.25, 0.32, 0.0))     # the axle
	kit.part(kit.box(1.6, 0.55, 0.8), wood, c + Vector3(0.0, 0.835, 0.0))
	kit.part(kit.box(1.62, 0.06, 0.06), trim, c + Vector3(0.0, 0.76, 0.41))          # a painted rail on its front
	kit.part(kit.box(1.62, 0.06, 0.06), trim, c + Vector3(0.0, 0.94, 0.41))
	kit.part(kit.box(1.7, 0.04, 0.9), trim, c + Vector3(0.0, 1.13, 0.0))            # the counter
	for sz in [-0.33, 0.33]:                                                         # the handles
		kit.part(kit.box(0.5, 0.04, 0.04), wood, c + Vector3(-1.04, 0.86, sz))
	# The canopy on four posts, its valance along the front.
	for px in [-0.8, 0.8]:
		for pz in [-0.43, 0.43]:
			kit.part(kit.box(0.04, 1.0, 0.04), wood, c + Vector3(px, 1.65, pz))
	kit.part(kit.box(1.9, 0.03, 1.12), canopy, c + Vector3(0.0, 2.17, 0.02), Basis(Vector3.RIGHT, deg_to_rad(-7.0)))
	kit.part(kit.box(1.9, 0.16, 0.02), valance, c + Vector3(0.0, 2.15, 0.6))
	# The brazier, its coals, the grate and the boiler on it, a spout and a lid.
	var bz := c + Vector3(-0.42, 1.15, 0.0)
	kit.part(kit.cyl(0.2, 0.17, 0.18, 14), kit.metal, bz + Vector3(0, 0.09, 0))
	kit.part(kit.cyl(0.16, 0.16, 0.03, 12), coals, bz + Vector3(0, 0.155, 0))
	kit.part(kit.box(0.34, 0.02, 0.34), kit.metal, bz + Vector3(0, 0.19, 0))
	kit.part(kit.cyl(0.16, 0.18, 0.42, 14), brass, bz + Vector3(0, 0.41, 0))
	kit.part(kit.cyl(0.1, 0.16, 0.06, 14), brass, bz + Vector3(0, 0.65, 0))
	kit.part(kit.ball(0.035, 0.07, false, 8), trim, bz + Vector3(0, 0.7, 0))
	kit.part(kit.cyl(0.02, 0.025, 0.2, 6), brass, bz + Vector3(0.0, 0.32, 0.2), Basis(Vector3.RIGHT, deg_to_rad(60.0)))
	# A tray of glasses, a sugar jar and a stack of cups.
	var tr := c + Vector3(0.3, 1.16, 0.12)         # (on the counter, back to back: its top is 1.15)
	kit.part(kit.box(0.52, 0.02, 0.32), brass, tr)
	for i in 6:
		var g := tr + Vector3(-0.18 + 0.12 * float(i % 4), 0.01, -0.07 + 0.14 * float(i / 4))
		kit.part(kit.cyl(0.032, 0.028, 0.055, 8), tea, g + Vector3(0, 0.028, 0))
		kit.part(kit.cyl(0.034, 0.032, 0.025, 8), glass, g + Vector3(0, 0.068, 0))
	kit.part(kit.cyl(0.07, 0.07, 0.16, 10), m.glazed(lc("glass")), c + Vector3(0.65, 1.23, -0.22))
	kit.part(kit.cyl(0.075, 0.075, 0.02, 10), brass, c + Vector3(0.65, 1.32, -0.22))
	for i in 4:
		kit.part(kit.cyl(0.04, 0.033, 0.05, 8), glass, c + Vector3(0.25, 1.175 + 0.045 * float(i), -0.25))
	# A water can on the ground by the wheel, a sack of tea leaves.
	kit.part(kit.cyl(0.13, 0.15, 0.36, 10), kit.metal, c + Vector3(0.95, 0.18, -0.25))
	kit.part(kit.ball(0.2, 0.36, false, 10), m.flat(lc("sack"), 0.95), c + Vector3(-0.55, 0.17, -0.55))
	# The stools: one under each sitter's hips (the hips sit back from the feet).
	var sitters: Array = [[Vector3(0.45, 0, 0.4), Vector2(-1.0, -0.15)], [Vector3(1.05, 0, -0.75), Vector2(-0.7, 0.45)], [Vector3(1.15, 0, 0.95), Vector2(-0.6, -0.6)]]
	var people: Array = [_person(c + Vector3(0.0, 0.0, -0.78), 0.0, "pour", "kettle", rng.randi())]
	# (As StreetMoves sit_sip sets the hips: back over the thigh and the shin.)
	var back := BA.THIGH * sin(deg_to_rad(BA.SIT_HIP)) + BA.SHIN * sin(deg_to_rad(BA.SIT_HIP - BA.SIT_KNEE))
	for s in sitters:
		var at: Vector3 = s[0]
		var dir: Vector2 = (s[1] as Vector2).normalized()
		var hips := at - Vector3(dir.x, 0, dir.y) * back
		kit.part(kit.cyl(0.17, 0.15, 0.48, 10), stool, hips + Vector3(0, 0.24, 0))      # (the seat just under the sit pose's hips)
		people.append(_person(at, _yaw_to(dir), "sit_sip", "glass", rng.randi()))
	return { "people": people, "fx": [{ "kind": "steam", "at": bz + Vector3(0, 0.74, 0) }], "use": { "what": "buy", "at": c + Vector3(0.3, 1.0, 0.6) },
		"solids": [[Transform3D(Basis.IDENTITY, c + Vector3(0, 0.6, 0)), Vector3(1.7, 1.2, 0.9)]], "stream_from": "kettle" }


static func _smokers(kit, size: Vector2, rng: RandomNumberGenerator) -> Dictionary:
	var m: LookMaterials = kit.mats
	var hz := size.y * 0.5
	var wood: Material = kit.crate_woods[rng.randi() % kit.crate_woods.size()]
	var tin: Material = m.tin(lc("tin"))
	var butt: Material = m.flat(lc("butt"), 0.9)
	# An upturned crate to rest a drink on, a can on it; an ash tin on the floor.
	var cr := Vector3(size.x * 0.5 - 0.35, 0.0, -hz + 0.3)
	kit.part(kit.box(0.48, 0.42, 0.42), wood, cr + Vector3(0, 0.21, 0), Basis(Vector3.UP, rng.randf_range(-0.3, 0.3)))
	kit.part(kit.cyl(0.035, 0.035, 0.11, 8), tin, cr + Vector3(0.08, 0.475, 0.02))
	kit.part(kit.cyl(0.035, 0.035, 0.11, 8), m.glazed(lc("glass")), cr + Vector3(-0.1, 0.475, -0.05))
	var ash := Vector3(-size.x * 0.5 + 0.3, 0.0, -hz + 0.35)
	kit.part(kit.cyl(0.09, 0.08, 0.13, 10), tin, ash + Vector3(0, 0.065, 0))
	for i in 9:
		var p := Vector3(rng.randf_range(-size.x * 0.4, size.x * 0.4), 0.012, rng.randf_range(-hz + 0.1, hz - 0.15))
		kit.part(kit.cyl(0.008, 0.008, 0.045, 5), butt, p, Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, PI * 0.5))
	# A bit of chalk-mark and a crushed packet.
	kit.part(kit.box(0.09, 0.012, 0.05), m.flat(lc("debris"), 0.9), Vector3(0.15, 0.01, hz - 0.3), Basis(Vector3.UP, rng.randf() * TAU))
	var a := Vector3(-0.5, 0.0, -hz + 0.42)
	var b := Vector3(0.35, 0.0, -hz + 0.45)
	return { "people": [_person(a, 0.45, "smoke", "ember", 2 * rng.randi_range(0, 99)), _person(b, -0.55, "smoke", "ember", 2 * rng.randi_range(0, 99) + 1)],
		"fx": [{ "kind": "breath", "figure": 0 }, { "kind": "breath", "figure": 1 }], "solids": [] }


static func _trash(kit, size: Vector2, rng: RandomNumberGenerator) -> Dictionary:
	var m: LookMaterials = kit.mats
	var hx := size.x * 0.5
	var hz := size.y * 0.5
	var bin: Material = m.painted(lc("bin"), 0.7, 0.4)
	var sack: Material = m.flat(lc("sack"), 0.95)
	var sheets: Array = lcs("sheet")
	var debris: Array = lcs("debris")
	# The bin against the back, its lid thrown back, bags piled out of it.
	var bc := Vector3(-hx + 0.75, 0.0, -hz + 0.45)
	kit.part(kit.box(1.1, 0.85, 0.7), bin, bc + Vector3(0, 0.425, 0))
	kit.part(kit.box(1.14, 0.06, 0.74), kit.metal, bc + Vector3(0, 0.83, 0))
	kit.part(kit.box(1.1, 0.04, 0.7), bin, bc + Vector3(0, 1.12, -0.42), Basis(Vector3.RIGHT, deg_to_rad(-80.0)))
	for sx in [-0.4, 0.4]:
		kit.part(kit.cyl(0.06, 0.06, 0.05, 8), kit.metal, bc + Vector3(sx, 0.06, 0.3), Basis(Vector3.RIGHT, PI * 0.5))
	for i in 3:
		kit.part(kit.ball(0.24, 0.36, false, 10), sack, bc + Vector3(-0.3 + 0.3 * float(i), 0.95, rng.randf_range(-0.1, 0.1)))
	# Bags and sacks round it.
	for i in 5:
		var p := Vector3(rng.randf_range(-hx + 0.3, hx * 0.2), 0.0, rng.randf_range(-hz + 0.9, hz - 0.5))
		var r := rng.randf_range(0.18, 0.3)
		kit.part(kit.ball(r, r * 1.5, false, 10), sack, p + Vector3(0, r * 0.65, 0), Basis(Vector3.UP, rng.randf() * TAU))
	# Crates, tipped any way, one broken open.
	for i in 3:
		var w: Material = kit.crate_woods[rng.randi() % kit.crate_woods.size()]
		var s := rng.randf_range(0.38, 0.55)
		var p := Vector3(rng.randf_range(0.0, hx - 0.4), 0.0, rng.randf_range(-hz + 0.35, 0.1))
		var tilt := rng.randf_range(0.0, 0.5) if i > 0 else 0.0
		kit.part(kit.box(s, s * 0.8, s), w, p + Vector3(0, s * 0.4 + tilt * 0.12, 0), Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, tilt))
	# A barrel on its side, a tyre, sheets leaning on the back.
	kit.part(kit.cyl(0.28, 0.28, 0.8, 12), kit.crate_woods[0], Vector3(hx - 0.55, 0.28, hz - 0.55), Basis(Vector3.UP, rng.randf_range(-0.6, 0.6)) * Basis(Vector3.FORWARD, PI * 0.5))
	kit.part(kit.ring(0.16, 0.32, 0.0, 0.14, 16), m.flat(lc("tank_band"), 0.95), Vector3(hx - 0.45, 0.01, -0.15))
	for i in 2:
		var sm: Material = m.painted(sheets[(rng.randi() + i) % sheets.size()], 0.6, 0.5)
		kit.part(kit.box(1.1, 0.9, 0.03), sm, Vector3(0.1 + 0.55 * float(i), 0.44, -hz + 0.12), Basis(Vector3.UP, rng.randf_range(-0.2, 0.2)) * Basis(Vector3.RIGHT, deg_to_rad(-14.0)))
	# Bits on the ground.
	for i in 14:
		var d: Material = m.flat(debris[i % debris.size()], 0.9)
		var s := rng.randf_range(0.06, 0.2)
		var p := Vector3(rng.randf_range(-hx + 0.2, hx - 0.2), 0.0, rng.randf_range(-hz + 0.2, hz - 0.2))
		kit.part(kit.box(s, s * 0.35, s * 0.7), d, p + Vector3(0, s * 0.17 + 0.005, 0), Basis(Vector3.UP, rng.randf() * TAU))
	return { "people": [_person(Vector3(-0.35, 0.0, 0.25), PI, "rummage", "", rng.randi())], "fx": [],
		"solids": [[Transform3D(Basis.IDENTITY, bc + Vector3(0, 0.5, 0)), Vector3(1.1, 1.0, 0.7)]],
		"dog": Vector3(hx - 0.9, 0.0, hz - 0.2) }


static func _tap(kit, size: Vector2, rng: RandomNumberGenerator) -> Dictionary:
	var m: LookMaterials = kit.mats
	var hx := size.x * 0.5
	var hz := size.y * 0.5
	var tank: Material = m.painted(lc("tank"), 0.6, 0.5)
	var band: Material = m.painted(lc("tank_band"), 0.6, 0.5)
	var stone: Material = m.flat(lc("trough"), 0.95)
	var water: Material = m.glazed(lc("water"), 0.08)
	var tc := Vector3(-hx + 0.75, 0.0, -hz + 0.65)          # the tank's middle on the floor
	for lx in [-0.4, 0.4]:
		for lz in [-0.4, 0.4]:
			kit.part(kit.box(0.08, 1.3, 0.08), kit.metal, tc + Vector3(lx, 0.65, lz))
	kit.part(kit.box(0.9, 0.05, 0.05), kit.metal, tc + Vector3(0, 0.5, 0.4))         # cross braces
	kit.part(kit.box(0.9, 0.05, 0.05), kit.metal, tc + Vector3(0, 0.5, -0.4))
	kit.part(kit.box(0.94, 0.06, 0.94), kit.metal, tc + Vector3(0, 1.31, 0))
	kit.part(kit.cyl(0.55, 0.55, 1.1, 18), tank, tc + Vector3(0, 1.89, 0))
	for y in [1.55, 2.2]:
		kit.part(kit.cyl(0.565, 0.565, 0.06, 18), band, tc + Vector3(0, y, 0))
	kit.part(kit.cyl(0.18, 0.55, 0.14, 18), tank, tc + Vector3(0, 2.51, 0))
	kit.part(kit.cyl(0.1, 0.1, 0.08, 10), band, tc + Vector3(0, 2.62, 0))
	# The pipe down and out to the tap over the trough.
	var tap := tc + Vector3(0.0, 1.12, 0.78)
	kit.part(kit.cyl(0.04, 0.04, 0.24, 8), kit.metal, tc + Vector3(0, 1.22, 0.3))
	kit.part(kit.box(0.07, 0.07, 0.5), kit.metal, tc + Vector3(0, 1.12, 0.53))
	kit.part(kit.box(0.09, 0.09, 0.12), m.tin(lc("brass"), 0.4, 0.7), tap)
	kit.part(kit.cyl(0.025, 0.025, 0.1, 8), m.tin(lc("brass"), 0.4, 0.7), tap + Vector3(0, -0.09, 0))
	kit.part(kit.box(0.14, 0.03, 0.03), band, tap + Vector3(0, 0.08, 0))               # the handle
	# The trough, the water in it, a wet patch before it.
	var tr := Vector3(tc.x, 0.0, tap.z)
	kit.part(kit.box(1.0, 0.4, 0.5), stone, tr + Vector3(0.1, 0.2, 0))
	kit.part(kit.box(0.88, 0.02, 0.38), water, tr + Vector3(0.1, 0.36, 0))
	kit.part(kit.cyl(0.55, 0.6, 0.008, 18), water, tr + Vector3(0.75, 0.006, 0.45))
	# Spare jars by the tank.
	var jars: Array = lcs("jar")
	for i in 3:
		var j: Material = m.glazed(jars[i % jars.size()])
		kit.part(kit.cyl(0.13, 0.11, 0.34, 10), j, tc + Vector3(-0.15 + 0.3 * float(i % 2), 0.17, -0.25 + 0.25 * float(i / 2)))
		kit.part(kit.cyl(0.06, 0.08, 0.08, 10), j, tc + Vector3(-0.15 + 0.3 * float(i % 2), 0.38, -0.25 + 0.25 * float(i / 2)))
	# The queue: the one filling stands before the trough, facing the tap, their
	# jar held out under it; the other two wait in a line along the street,
	# turned to them. The one who has filled goes round the front (`loop`) to
	# the back.
	var s0 := Vector3(tap.x, 0.0, tap.z + 0.62)
	var slots := [s0, Vector3(tap.x + 0.95, 0.0, s0.z + 0.08), Vector3(tap.x + 1.8, 0.0, s0.z + 0.12)]
	var yaws := [PI, _yaw_to(Vector2(-1.0, -0.15)), _yaw_to(Vector2(-1.0, -0.1))]
	var lz := minf(s0.z + 0.75, hz)
	var loop := [slots[0], Vector3(slots[0].x + 0.25, 0.0, lz), Vector3(slots[2].x + 0.35, 0.0, lz), slots[2]]
	var people: Array = []
	for i in 3:
		people.append(_person(slots[i], yaws[i], "fill" if i == 0 else "queue", "jar", rng.randi()))
	return { "people": people, "fx": [], "solids": [[Transform3D(Basis.IDENTITY, tc + Vector3(0, 1.3, 0)), Vector3(1.1, 2.6, 1.1)]],
		"queue": { "slots": slots, "yaws": yaws, "loop": loop, "tap": tap + Vector3(0, -0.14, 0) }, "stream_from": "tap" }


static func _shrine(kit, size: Vector2, rng: RandomNumberGenerator) -> Dictionary:
	var m: LookMaterials = kit.mats
	var hz := size.y * 0.5
	var stone: Material = m.flat(lc("shrine_stone"), 0.95)
	var paint: Material = m.painted(lc("shrine_paint"), 0.6, 0.5)
	var trim: Material = m.painted(lc("shrine_trim"), 0.5, 0.5)
	var brass: Material = m.tin(lc("brass"), 0.4, 0.7)
	var wax: Material = m.flat(lc("wax"), 0.8)
	var b := -hz                                    # its back: the wall
	# A stepped plinth, the niche on it: two posts, a lintel, a little gabled
	# roof, a painted back.
	kit.part(kit.box(1.4, 0.5, 0.62), stone, Vector3(0, 0.25, b + 0.32))
	kit.part(kit.box(1.1, 0.12, 0.42), stone, Vector3(0, 0.56, b + 0.23))
	for sx in [-0.5, 0.5]:
		kit.part(kit.box(0.1, 1.1, 0.12), trim, Vector3(sx, 1.17, b + 0.1))
	kit.part(kit.box(1.24, 0.12, 0.3), trim, Vector3(0, 1.78, b + 0.17))
	for sx in [-1.0, 1.0]:
		kit.part(kit.box(0.76, 0.04, 0.42), paint, Vector3(sx * 0.33, 1.98, b + 0.2), Basis(Vector3.BACK, sx * deg_to_rad(-24.0)))
	kit.part(kit.box(0.9, 1.1, 0.04), paint, Vector3(0, 1.17, b + 0.03))
	# The figure in it: a base, a robed body, a head and a halo behind it.
	var fz := b + 0.22
	kit.part(kit.cyl(0.13, 0.14, 0.08, 12), brass, Vector3(0, 0.66, fz))
	kit.part(kit.cyl(0.07, 0.14, 0.44, 12), brass, Vector3(0, 0.92, fz))
	kit.part(kit.ball(0.075, 0.15, false, 10), brass, Vector3(0, 1.2, fz))
	kit.part(kit.ring(0.13, 0.155, 0.0, 0.02, 20), glow(m, "halo"), Vector3(0, 1.2, fz - 0.08), Basis(Vector3.RIGHT, PI * 0.5))
	# Offerings on the plinth: bowls of fruit, a garland along its edge, a pot
	# of incense sticks.
	var fruit: Array = lcs("fruit")
	for i in 3:
		var bx := -0.48 + 0.48 * float(i)
		kit.part(kit.cyl(0.075, 0.05, 0.05, 10), brass, Vector3(bx, 0.525, b + 0.52))
		for k in 3:
			kit.part(kit.ball(0.03, 0.06, false, 8), m.flat(fruit[(i + k) % fruit.size()], 0.7), Vector3(bx - 0.03 + 0.03 * float(k), 0.57 + 0.01 * float(k % 2), b + 0.52 + 0.01 * float(k - 1)))
	var flowers: Array = lcs("flowers")
	for i in 15:
		var u := float(i) / 14.0
		var x := lerpf(-0.66, 0.66, u)
		kit.part(kit.ball(0.026, 0.05, false, 6), m.flat(flowers[i % flowers.size()], 0.8), Vector3(x, 0.47 - 0.07 * sin(PI * u), b + 0.635))
	kit.part(kit.cyl(0.04, 0.035, 0.06, 8), m.flat(lc("pot"), 0.9), Vector3(0.36, 0.65, b + 0.22))
	for i in 3:
		kit.part(kit.cyl(0.003, 0.003, 0.18, 4), m.flat(lc("incense_stick"), 0.9), Vector3(0.35 + 0.01 * float(i), 0.77, b + 0.22), Basis(Vector3.BACK, 0.08 * float(i - 1)))
	# Candles on the plinth and the step; their flames are their own mesh (they flicker).
	var flames: Array = []
	var spots := [Vector3(-0.62, 0.5, b + 0.34), Vector3(-0.54, 0.5, b + 0.4), Vector3(0.6, 0.5, b + 0.36), Vector3(0.52, 0.5, b + 0.44),
		Vector3(-0.38, 0.62, b + 0.3), Vector3(-0.3, 0.62, b + 0.36), Vector3(0.24, 0.62, b + 0.34)]
	for sp in spots:
		var h := rng.randf_range(0.06, 0.16)
		kit.part(kit.cyl(0.018, 0.018, h, 8), wax, sp + Vector3(0, h * 0.5, 0))
		flames.append(sp + Vector3(0, h + 0.02, 0))
	# Pennants on a cord across the wall over it.
	var pen: Array = lcs("pennants")
	var cord: Material = m.flat(lc("cord"), 0.9)
	var n := 11
	for i in n:
		var u := float(i) / float(n - 1)
		var x := lerpf(-1.0, 1.0, u)
		var y := 2.32 - 0.14 * (1.0 - pow(2.0 * u - 1.0, 2.0))
		if i < n - 1:
			var x2 := lerpf(-1.0, 1.0, float(i + 1) / float(n - 1))
			var y2 := 2.32 - 0.14 * (1.0 - pow(2.0 * float(i + 1) / float(n - 1) - 1.0, 2.0))
			var d := Vector2(x2 - x, y2 - y)
			kit.part(kit.box(d.length(), 0.01, 0.01), cord, Vector3((x + x2) * 0.5, (y + y2) * 0.5, b + 0.12), Basis(Vector3.BACK, atan2(d.y, d.x)))
			kit.part(kit.box(0.09, 0.09, 0.006), m.cloth(pen[i % pen.size()]), Vector3((x + x2) * 0.5, (y + y2) * 0.5 - 0.07, b + 0.12), Basis(Vector3.BACK, PI * 0.25))
	# A mat before it for the one kneeling.
	kit.part(kit.box(0.62, 0.01, 0.9), m.cloth(lc("mat")), Vector3(0, 0.005, b + 1.05))
	return { "people": [_person(Vector3(0, 0, b + 1.0), PI, "kneel", "", rng.randi())],
		"fx": [{ "kind": "incense", "at": Vector3(0.35, 0.86, b + 0.22) }], "flames": flames,
		"solids": [[Transform3D(Basis.IDENTITY, Vector3(0, 0.3, b + 0.32)), Vector3(1.4, 0.6, 0.62)]] }


static func _garden(kit, size: Vector2, rng: RandomNumberGenerator) -> Dictionary:
	var m: LookMaterials = kit.mats
	var hx := size.x * 0.5
	var hz := size.y * 0.5
	var edge: Material = m.flat(lc("bed_edge"), 0.95)
	var soil: Material = m.flat(lc("soil"), 1.0)
	var greens: Array = lcs("greens")
	var flowers: Array = lcs("flowers")
	var solids: Array = []
	# Three raised beds: one along the back, one down each side, the middle open.
	var beds := [[Vector3(0, 0, -hz + 0.65), Vector2(size.x - 0.4, 1.1)], [Vector3(-hx + 0.8, 0, 0.35), Vector2(1.2, 2.0)], [Vector3(hx - 0.8, 0, 0.5), Vector2(1.2, 1.7)]]
	for bd in beds:
		var c: Vector3 = bd[0]
		var sz: Vector2 = bd[1]
		for sg in [-1.0, 1.0]:
			kit.part(kit.box(sz.x, 0.36, 0.12), edge, c + Vector3(0, 0.18, sg * (sz.y * 0.5 - 0.06)))
			kit.part(kit.box(0.12, 0.36, sz.y - 0.24), edge, c + Vector3(sg * (sz.x * 0.5 - 0.06), 0.18, 0))
		kit.part(kit.box(sz.x - 0.24, 0.3, sz.y - 0.24), soil, c + Vector3(0, 0.15, 0))   # (its top 6 cm under the edge's)
		solids.append([Transform3D(Basis.IDENTITY, c + Vector3(0, 0.2, 0)), Vector3(sz.x, 0.4, sz.y)])
		# What grows in it: leafy clumps, spiky ones, flowers on stems.
		var count := int(sz.x * sz.y * 5.0)
		for i in count:
			var p := c + Vector3(rng.randf_range(-sz.x * 0.5 + 0.22, sz.x * 0.5 - 0.22), 0.3, rng.randf_range(-sz.y * 0.5 + 0.22, sz.y * 0.5 - 0.22))
			var kind := rng.randi() % 3
			var g: Material = m.flat(greens[rng.randi() % greens.size()], 0.85)
			if kind == 0:
				var r := rng.randf_range(0.12, 0.25)
				kit.part(kit.ball(r, r * 1.4, false, 8), g, p + Vector3(0, r * 0.6, 0))
			elif kind == 1:
				for k in 3:
					kit.part(kit.cyl(0.0, 0.035, rng.randf_range(0.25, 0.45), 5), g, p + Vector3(0.04 * float(k - 1), 0.15, 0.03 * float(k % 2)), Basis(Vector3.BACK, 0.2 * float(k - 1)))
			else:
				kit.part(kit.cyl(0.006, 0.006, 0.3, 4), g, p + Vector3(0, 0.15, 0))
				kit.part(kit.ball(0.04, 0.06, false, 6), m.flat(flowers[rng.randi() % flowers.size()], 0.8), p + Vector3(0, 0.32, 0))
	# A small tree in the back corner.
	var tc := Vector3(hx - 0.55, 0.3, -hz + 0.6)
	kit.part(kit.cyl(0.06, 0.08, 1.7, 8), m.wood(lc("trunk"), 0.9), tc + Vector3(0, 0.85, 0))
	kit.part(kit.ball(0.62, 0.9, false, 12), m.flat(greens[0], 0.85), tc + Vector3(0, 1.95, 0))
	kit.part(kit.ball(0.45, 0.6, false, 10), m.flat(greens[1 % greens.size()], 0.85), tc + Vector3(-0.3, 2.3, 0.15))
	# The water channel along the front, a spout at its end into the side bed.
	var stone: Material = m.flat(lc("trough"), 0.95)
	var cz := hz - 0.3
	kit.part(kit.box(2.6, 0.14, 0.08), stone, Vector3(0, 0.07, cz - 0.12))
	kit.part(kit.box(2.6, 0.14, 0.08), stone, Vector3(0, 0.07, cz + 0.12))
	kit.part(kit.box(2.6, 0.04, 0.16), stone, Vector3(0, 0.02, cz))
	kit.part(kit.box(2.58, 0.02, 0.16), m.glazed(lc("water"), 0.08), Vector3(0, 0.1, cz))    # (under the sides' tops)
	for sx in [-1.0, 1.0]:
		kit.part(kit.box(0.08, 0.14, 0.32), stone, Vector3(sx * 1.34, 0.07, cz))
	# A bench in the middle, its back to the back bed.
	var wood: Material = m.wood(lc("bench"), 0.8)
	var bz := -hz + 1.55
	kit.part(kit.box(1.4, 0.06, 0.4), wood, Vector3(0.1, 0.45, bz))
	kit.part(kit.box(1.4, 0.3, 0.05), wood, Vector3(0.1, 0.7, bz - 0.2), Basis(Vector3.RIGHT, deg_to_rad(-10.0)))
	for sx in [-0.6, 0.6]:
		kit.part(kit.box(0.06, 0.42, 0.36), wood, Vector3(0.1 + sx, 0.21, bz))
	solids.append([Transform3D(Basis.IDENTITY, Vector3(0.1, 0.4, bz)), Vector3(1.4, 0.8, 0.45)])
	# A watering can and pots by the gardener.
	kit.part(kit.cyl(0.09, 0.11, 0.22, 10), m.tin(lc("tin")), Vector3(-hx + 1.75, 0.11, 1.05))
	kit.part(kit.cyl(0.012, 0.016, 0.22, 6), m.tin(lc("tin")), Vector3(-hx + 1.87, 0.18, 1.05), Basis(Vector3.BACK, deg_to_rad(-55.0)))
	for i in 3:
		kit.part(kit.cyl(0.11, 0.08, 0.16, 10), m.flat(lc("pot"), 0.9), Vector3(0.9 + 0.26 * float(i), 0.08 + 0.16 * float(i / 2), bz - 0.05 + 0.02 * float(i)))
	var back := BA.THIGH * sin(deg_to_rad(BA.SIT_HIP)) + BA.SHIN * sin(deg_to_rad(BA.SIT_HIP - BA.SIT_KNEE))
	return { "people": [_person(Vector3(0.25, 0, bz + back), 0.0, "sit_rest", "", rng.randi()),
			_person(Vector3(-hx + 1.85, 0, 0.35), _yaw_to(Vector2(-1.0, 0.0)), "tend", "", rng.randi())],
		"fx": [], "solids": solids }


static func _busker(kit, size: Vector2, rng: RandomNumberGenerator) -> Dictionary:
	var m: LookMaterials = kit.mats
	var hz := size.y * 0.5
	var back := BA.THIGH * sin(deg_to_rad(BA.SIT_HIP)) + BA.SHIN * sin(deg_to_rad(BA.SIT_HIP - BA.SIT_KNEE))
	var at := Vector3(0.0, 0.0, -hz + 0.35 + back)            # the busker's feet; the hips on the crate behind
	var hips := at - Vector3(0, 0, back)
	var wood: Material = kit.crate_woods[rng.randi() % kit.crate_woods.size()]
	kit.part(kit.box(0.52, 0.48, 0.42), wood, hips + Vector3(0, 0.24, 0))
	# The hand drum between the knees: a goblet of wood with a skin head.
	var dz := at + Vector3(0, 0, -0.22)
	var shell: Material = m.wood(lc("drum"), 0.7)
	kit.part(kit.cyl(0.13, 0.1, 0.24, 12), shell, dz + Vector3(0, 0.12, 0))
	kit.part(kit.cyl(0.175, 0.12, 0.3, 14), shell, dz + Vector3(0, 0.39, 0))
	kit.part(kit.cyl(0.18, 0.18, 0.012, 14), m.flat(lc("skin"), 0.8), dz + Vector3(0, 0.546, 0))
	for k in 6:
		var a := TAU * float(k) / 6.0
		kit.part(kit.box(0.008, 0.3, 0.008), m.flat(lc("cord"), 0.9), dz + Vector3(cos(a) * 0.15, 0.39, sin(a) * 0.15), Basis(Vector3(-sin(a), 0, cos(a)), 0.18))
	# The tin for coins in front, a few in it and one by it; the case behind.
	var tin := at + Vector3(0.62, 0, 0.3)
	kit.part(kit.ring(0.08, 0.09, 0.0, 0.1, 14), m.tin(lc("tin")), tin)
	kit.part(kit.cyl(0.08, 0.08, 0.01, 14), m.tin(lc("tin")), tin + Vector3(0, 0.005, 0))
	var coin: Material = m.tin(lc("coin"), 0.3, 0.9)
	for k in 4:
		kit.part(kit.cyl(0.014, 0.014, 0.004, 8), coin, tin + Vector3(-0.03 + 0.02 * float(k), 0.013 + 0.004 * float(k), 0.01 * float(k % 2)))
	kit.part(kit.cyl(0.014, 0.014, 0.004, 8), coin, tin + Vector3(0.14, 0.002, 0.06))
	kit.part(kit.box(0.8, 0.13, 0.32), m.painted(lc("case"), 0.6, 0.4), hips + Vector3(-0.85, 0.065, 0.0), Basis(Vector3.UP, 0.25))
	# Three listening, one of them dancing, turned to the busker.
	var people: Array = [_person(at, 0.0, "drum", "", rng.randi())]
	var spots := [Vector3(-0.95, 0, hz - 0.3), Vector3(0.15, 0, hz - 0.15), Vector3(1.05, 0, hz - 0.4)]
	var moves := ["listen", "dance", "listen"]
	for i in 3:
		var d: Vector3 = at - (spots[i] as Vector3)
		people.append(_person(spots[i], _yaw_to(Vector2(d.x, d.z)), moves[i], "", rng.randi()))
	return { "people": people, "fx": [], "music": hips + Vector3(0, 0.8, 0), "use": { "what": "tip", "at": tin },
		"solids": [[Transform3D(Basis.IDENTITY, hips + Vector3(0, 0.24, 0)), Vector3(0.52, 0.48, 0.42)]] }


# ------------------------------------------------------------------ people

## Person `i` of the scene: soldier profile `prof`'s look built by `ck`, posed.
func add_figure(i: int, ck: CharacterKit, prof: Dictionary) -> Node3D:
	var p: Dictionary = spec.people[i]
	var body := ck.build(str(prof.get("archetype", "local")), "", prof.get("outfit", {}))
	if prof.has("look_scale"):
		body.scale *= float(prof.look_scale)
	body.name = "Look"
	var holder := Node3D.new()
	holder.name = "Person%d" % i
	add_child(holder)
	holder.add_child(body)
	holder.position = p.at
	holder.rotation.y = float(p.yaw)
	var f := { "holder": holder, "body": body, "joints": body.get_meta("joints", {}), "skin": body.get_meta("skin") if body.has_meta("skin") else null,
		"p": p, "held": null, "anim": null, "i": i }
	f.held = _held(f, str(p.get("hold", "")))
	f["meshes"] = body.find_children("*", "GeometryInstance3D", true, false)
	if not awake:
		for gi: GeometryInstance3D in f.meshes:
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	figures.append(f)
	for e in spec.get("fx", []):
		if str(e.kind) == "breath" and int(e.figure) == i:
			_breath(f)
	_pose_all(0.0)
	return holder


## What a person holds: a tea glass or the kettle in the right hand (the keeper
## a glass in the left too), an ember between two fingers, a jar at their feet.
func _held(f: Dictionary, what: String) -> Node3D:
	if what == "":
		return null
	var j: Dictionary = f.joints
	var n := _held_mesh(what)
	if n == null:
		return null
	if what == "jar":
		f.holder.add_child(n)
		n.position = Vector3(0.28, 0.0, 0.22)
		return n
	var wrist := j.get("r_wrist") as Node3D
	if wrist == null:
		n.free()
		return null
	wrist.add_child(n)
	n.position = Vector3(0.0, -0.08, -0.06)
	n.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	if what == "kettle":
		var lw := j.get("l_wrist") as Node3D
		if lw != null:
			var g := _held_mesh("glass")
			lw.add_child(g)
			g.position = Vector3(0.0, -0.08, -0.06)
			g.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			f["glass_l"] = g
	return n


## The small things that move with a hand: a few shared meshes, flat colours.
func _held_mesh(what: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Held_" + what
	match what:
		"glass":
			_mi(root, _cyl(0.03, 0.026, 0.05), mats.glazed(lc("tea"), 0.4), Vector3(0, 0.025, 0))
			_mi(root, _cyl(0.032, 0.03, 0.025), mats.glazed(lc("glass"), 0.25), Vector3(0, 0.062, 0))
		"kettle":
			_mi(root, _cyl(0.07, 0.085, 0.14), mats.tin(lc("brass"), 0.4, 0.7), Vector3(0, 0.07, 0))
			_mi(root, _cyl(0.012, 0.016, 0.14), mats.tin(lc("brass"), 0.4, 0.7), Vector3(0, 0.1, 0.1), Vector3(60, 0, 0))
			var sp := Node3D.new()
			sp.name = "Spout"
			root.add_child(sp)
			sp.position = Vector3(0, 0.15, 0.16)
		"ember":
			_mi(root, _cyl(0.006, 0.006, 0.06), mats.flat(lc("butt"), 0.9), Vector3(0, 0.0, 0.0))
			_mi(root, _cyl(0.0065, 0.0065, 0.01), glow(mats, "ember"), Vector3(0, 0.032, 0))
		"jar":
			var jars: Array = lcs("jar")
			var c: Color = jars[absi(get_instance_id()) % jars.size()]
			_mi(root, _cyl(0.12, 0.1, 0.32), mats.glazed(c), Vector3(0, 0.16, 0))
			_mi(root, _cyl(0.055, 0.075, 0.08), mats.glazed(c), Vector3(0, 0.36, 0))
		_:
			root.free()
			return null
	return root


static func _cyl(top: float, bottom: float, h: float) -> CylinderMesh:
	var k := "%.3f_%.3f_%.3f" % [top, bottom, h]
	if not _held_meshes.has(k):
		var c := CylinderMesh.new()
		c.top_radius = top
		c.bottom_radius = bottom
		c.height = h
		c.radial_segments = 10
		c.rings = 1
		_held_meshes[k] = c
	return _held_meshes[k]


static func _mi(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## A smoker's breath: a few small puffs from the face after a drag.
func _breath(f: Dictionary) -> void:
	var sm: Array = look().get("smoke", [0.1, 5, 2.2, 0.5])
	var p := ExplosionFx.smoke_trail(f.holder, Vector3(0.0, 1.62, 0.2), float(sm[0]), int(sm[1]), float(sm[2]))
	if p == null:
		return
	p.name = "Breath"
	p.color = Color(1, 1, 1, float(sm[3]))
	p.emitting = false
	f["breath"] = p
	fx.append(p)


## The scene's steam (the chai's boiler), made once the props stand.
func start_fx() -> void:
	for e in spec.get("fx", []):
		if str(e.kind) != "steam" and str(e.kind) != "incense":
			continue
		var st: Array = look().get(str(e.kind), [0.16, 6, 2.6, 0.55])
		var p := ExplosionFx.smoke_trail(self, e.at, float(st[0]), int(st[1]), float(st[2]))
		if p != null:
			p.name = "Steam"
			p.color = Color(1, 1, 1, float(st[3]))
			p.emitting = awake
			fx.append(p)
	if spec.has("flames"):
		_flames()
	if spec.has("music"):
		_music(spec.music)
	if spec.has("stream_from"):
		stream = MeshInstance3D.new()
		stream.name = "Stream"
		var b := BoxMesh.new()
		b.size = Vector3(1, 1, 1)
		stream.mesh = b
		stream.material_override = mats.glazed(lc("stream") if str(spec.stream_from) == "tap" else lc("tea"), 0.1)
		stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stream.visible = false
		add_child(stream)


## The candles' flames: one mesh in a material of the scene's own, whose glow
## flickers (step).
func _flames() -> void:
	var kit = load("res://src/systems/world/town_buildings.gd").new(mats, null)
	for p in spec.flames:
		kit.part(kit.ball(0.014, 0.04, false, 6), glow(mats, "flame"), p)
	var node := Node3D.new()
	node.name = "Flames"
	add_child(node)
	kit.flush_merged(node, Transform3D.IDENTITY)
	var base := glow(mats, "flame")
	_flame_mat = base.duplicate() as StandardMaterial3D
	_flame_energy = _flame_mat.emission_energy_multiplier if _flame_mat != null else 1.0
	for gi: GeometryInstance3D in node.find_children("*", "GeometryInstance3D", true, false):
		gi.material_override = _flame_mat
		gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The busker's music: a club track of the planet's, faint, from the busker,
## heard only close by.
func _music(at: Vector3) -> void:
	var mc: Dictionary = cfg.get("music", {})
	if mc.is_empty():
		return
	var snd := Sound.lib()
	var list: String = str(snd.club) if str(snd.club) != "" else str(snd._club_cfg().get("default", ""))
	var tracks: Array = snd.club_tracks(list)
	if tracks.is_empty():
		return
	var stream = load(str(tracks[absi(int(spec.get("seed", get_instance_id()))) % tracks.size()]))
	if stream == null:
		return
	if "loop" in stream:
		stream.loop = true
	music = AudioStreamPlayer3D.new()
	music.name = "Music"
	music.stream = stream
	music.bus = "Music"
	music.volume_db = float(mc.get("volume_db", -12.0))
	music.unit_size = float(mc.get("unit_m", 3.0))
	music.max_distance = float(mc.get("max_m", 24.0))
	music.position = at
	add_child(music)
	if awake:
		music.play(fposmod(float(absi(get_instance_id()) % 997), maxf(stream.get_length() - 10.0, 1.0)))


## Within move_m: the people move and the steam rises; farther they hold still.
func set_awake(on: bool) -> void:
	awake = on
	process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	if music != null and is_instance_valid(music):
		if on and not music.playing:
			music.play(fposmod(t * 7.0, maxf(music.stream.get_length() - 10.0, 1.0)))
		elif not on:
			music.stop()
	# Their shadows too: past move_m a person's shadow is a few pixels and a
	# draw a mesh piece.
	var cast := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for f in figures:
		if is_instance_valid(f.body):
			for gi: GeometryInstance3D in (f.get("meshes", []) as Array):
				if is_instance_valid(gi):
					gi.cast_shadow = cast
	for p in fx:
		if is_instance_valid(p) and str(p.name) == "Steam":
			(p as CPUParticles3D).emitting = on
		elif is_instance_valid(p) and not on:
			(p as CPUParticles3D).emitting = false


## Within people_m the people are drawn; past it they are not.
func set_seen(on: bool) -> void:
	for f in figures:
		if is_instance_valid(f.holder):
			(f.holder as Node3D).visible = on


func _process(dt: float) -> void:
	_acc += dt
	if _acc < 1.0 / fps:
		return
	step(_acc)
	_acc = 0.0


## Move everyone on by `dt` seconds.
func step(dt: float) -> void:
	t += dt
	if kind == "water_tap":
		_queue_step(dt)
	else:
		_pose_all(dt)
	_dog_step(dt)
	if _flame_mat != null:
		# A candle's flicker: a quick wobble over a slow one.
		_flame_mat.emission_energy_multiplier = _flame_energy * (0.8 + 0.12 * sin(t * 13.0) + 0.08 * sin(t * 31.0 + 1.3))


func _pose_all(_dt: float) -> void:
	var pouring := false
	for f in figures:
		var out := Moves.pose(str(f.p.move), t, int(f.p.seed))
		if t < _nod_until and int(f.i) == 0:
			var nod := sin(PI * clampf((_nod_until - t) / 2.4, 0.0, 1.0))
			(out.joints as Dictionary)["head"] = (out.joints.head as Vector3) + Vector3(22.0 * nod * absf(sin(t * 5.0)), -25.0 * nod, 0.0)
		apply(f, out)
		if f.has("breath") and is_instance_valid(f.breath):
			(f.breath as CPUParticles3D).emitting = bool(out.get("puff", false)) and awake
		pouring = pouring or bool(out.get("pouring", false))
	if stream != null and kind == "chai_cart":
		_pour_stream(pouring)


## Issue #1157 could-haves: where [E] does something here ({ what, at } in our
## frame, what is a key of the kind's numbers: `buy`, `tip`), or {}.
func use_spot() -> Dictionary:
	return spec.get("use", {})


## [E] was done here: the busker nods their thanks for a few seconds.
func used(what: String) -> void:
	if what == "tip":
		_nod_until = t + 2.4


## A pose onto a figure: every joint it names, the hips, the skin after them.
static func apply(f: Dictionary, out: Dictionary) -> void:
	var joints: Dictionary = f.joints
	var oj: Dictionary = out.joints
	for jn in oj:
		var n = joints.get(jn)
		if n != null:
			(n as Node3D).rotation_degrees = oj[jn]
	var pel = joints.get("pelvis")
	if pel != null:
		(pel as Node3D).position = Vector3(float(out.get("pelvis_x", 0.0)), float(out.get("pelvis_y", Moves.STAND_Y)), float(out.get("pelvis_z", 0.0)))
	if f.skin != null and is_instance_valid(f.skin):
		f.skin.sync(f.body)


## The tea poured from the kettle's spout down into the glass in the other hand.
func _pour_stream(on: bool) -> void:
	var f: Dictionary = figures[0] if not figures.is_empty() else {}
	if not on or f.is_empty() or f.held == null or not f.has("glass_l"):
		stream.visible = false
		return
	var sp := (f.held as Node3D).get_node_or_null("Spout") as Node3D
	var a := to_local(sp.global_position if sp != null else (f.held as Node3D).global_position)
	var b := to_local((f.glass_l as Node3D).global_position + Vector3.UP * 0.07)
	_stream_between(a, b, 0.012)


func _stream_between(a: Vector3, b: Vector3, r: float) -> void:
	var d := a - b
	if d.length() < 0.05:
		stream.visible = false
		return
	var y := d.normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	stream.transform = Transform3D(Basis(x * r, y * d.length(), z * r), (a + b) * 0.5)
	stream.visible = true
	_streams += 1


# ------------------------------------------------------------------ the queue

# ------------------------------------------------------------------ the stray

## The trash heap's stray dog: the sand dog's model, small, nosing at the heap.
## Come within shy_m and it trots off along the street, away from you, and back
## once you are past back_m. It never comes at you.
func add_dog() -> void:
	if spec.get("dog") == null or dog != null:
		return
	var lk: Dictionary = look().get("dog", {})
	var sz: Array = lk.get("size", [0.4, 0.55, 0.8])
	dog = Node3D.new()
	dog.name = "Stray"
	add_child(dog)
	if not SandPig._build_model(dog, str(lk.get("scene", "")), float(lk.get("yaw_deg", 180.0)), Vector3(float(sz[0]), float(sz[1]), float(sz[2]))):
		dog.queue_free()
		dog = null
		return
	for gi: GeometryInstance3D in dog.find_children("*", "GeometryInstance3D", true, false):
		gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dog_home = spec.dog
	_dog_to = _dog_home
	dog.position = _dog_home
	dog.rotation.y = PI * 0.75          # nose to the heap


func _dog_step(dt: float) -> void:
	if dog == null or not is_instance_valid(dog):
		return
	var dc: Dictionary = cfg.get("dog", {})
	var flat := Vector3(eye.x, 0.0, eye.z) if eye != Vector3.INF else Vector3.INF
	var near := flat != Vector3.INF and flat.distance_to(dog.position) < float(dc.get("shy_m", 4.0))
	if near and not _dog_off:
		# Off along the street (our x), the way away from you.
		var away := signf(dog.position.x - flat.x)
		if away == 0.0:
			away = 1.0
		_dog_to = Vector3(_dog_home.x + away * float(dc.get("run_m", 6.0)), 0.0, _dog_home.z + 0.4)
		_dog_off = true
	elif _dog_off and (flat == Vector3.INF or flat.distance_to(_dog_home) > float(dc.get("back_m", 9.0))):
		_dog_to = _dog_home
		_dog_off = false
	var to := _dog_to - dog.position
	to.y = 0.0
	var mps := float(dc.get("trot_mps", 2.4))
	if to.length() > 0.05:
		var stepv := to.normalized() * minf(mps * dt, to.length())
		dog.position += stepv
		dog.rotation.y = lerp_angle(dog.rotation.y, atan2(to.x, to.z), minf(1.0, dt * 8.0))
		dog.position.y = 0.03 * absf(sin(t * 11.0))
	else:
		dog.position.y = 0.0
		# Nosing about: a slow nod.
		dog.rotation.x = 0.12 * maxf(0.0, sin(t * 1.7))


## The water tap's queue at time t: each period the one at the tap fills their
## jar (fill_s), then carries it round the front to the back of the line while
## the other two step up one spot each.
func _queue_step(dt: float) -> void:
	var q: Dictionary = spec.get("queue", {})
	var n := figures.size()
	if q.is_empty() or n == 0:
		return
	var slots: Array = q.slots
	var loop: Array = q.loop
	var fill_s := float(cfg.get("fill_s", 6.0))
	var mps := maxf(float(cfg.get("walk_mps", 1.1)), 0.3)
	var length := 0.0
	for i in range(1, loop.size()):
		length += (loop[i] as Vector3).distance_to(loop[i - 1])
	var walk_s := length / mps
	var step_s := (slots[0] as Vector3).distance_to(slots[1]) / mps
	var period := fill_s + walk_s + 0.8
	var k := floori(t / period)
	var u := t - float(k) * period
	var filling := false
	for f in figures:
		var r := posmod(int(f.i) - k, n)
		var at: Vector3 = slots[mini(r, slots.size() - 1)]
		var yaw := float(q.yaws[mini(r, slots.size() - 1)])
		var move := "queue"
		var walking := false
		var carry := false
		if r == 0:
			if u < fill_s:
				move = "fill"
				filling = true
			elif u < fill_s + walk_s:
				var w := _along(loop, (u - fill_s) / walk_s)
				at = w[0]
				yaw = float(w[1])
				walking = true
				carry = true
			else:
				at = slots[mini(n - 1, slots.size() - 1)]
				yaw = float(q.yaws[mini(n - 1, slots.size() - 1)])
		elif u >= fill_s:
			var from: Vector3 = slots[mini(r, slots.size() - 1)]
			var to: Vector3 = slots[mini(r - 1, slots.size() - 1)]
			var k2 := clampf((u - fill_s) / step_s, 0.0, 1.0)
			at = from.lerp(to, k2)
			walking = k2 > 0.0 and k2 < 1.0
			if walking:
				var d := to - from
				yaw = atan2(d.x, d.z)
		(f.holder as Node3D).position = at
		(f.holder as Node3D).rotation.y = yaw
		var out: Dictionary
		if walking:
			if f.anim == null:
				f.anim = BA.new()
			out = (f.anim as BA).step(dt, { "speed": mps, "move_local": Vector2(0, 1), "grounded": true, "upper": BA.UPPER_FREE })
			if carry:
				var oj: Dictionary = (out.joints as Dictionary).duplicate()
				oj["r_shoulder"] = Vector3(-6.0, 0.0, -10.0)
				oj["r_elbow"] = Vector3(-18.0, 0.0, 0.0)
				out = out.duplicate()
				out["joints"] = oj
		else:
			out = Moves.pose(move, t, int(f.p.seed))
		apply(f, out)
		_jar_to(f, "carry" if carry else ("fill" if move == "fill" else "feet"))
	if stream != null:
		if filling:
			var tap: Vector3 = q.tap
			_stream_between(tap, Vector3(tap.x, 0.84, tap.z + 0.1), 0.014)
		else:
			stream.visible = false


## Where along `loop` (points) a walker is at `k` (0..1): [position, yaw].
static func _along(loop: Array, k: float) -> Array:
	var total := 0.0
	for i in range(1, loop.size()):
		total += (loop[i] as Vector3).distance_to(loop[i - 1])
	var want := clampf(k, 0.0, 1.0) * total
	for i in range(1, loop.size()):
		var a: Vector3 = loop[i - 1]
		var b: Vector3 = loop[i]
		var seg := a.distance_to(b)
		if want <= seg or i == loop.size() - 1:
			var d := b - a
			return [a.lerp(b, clampf(want / maxf(seg, 0.001), 0.0, 1.0)), atan2(d.x, d.z)]
		want -= seg
	return [loop[loop.size() - 1], 0.0]


## The jar at the feet, held under the tap, or carried in the right hand.
func _jar_to(f: Dictionary, where: String) -> void:
	var jar: Node3D = f.held
	if jar == null or not is_instance_valid(jar):
		return
	var want: Node3D = f.holder
	if where == "carry":
		want = (f.joints as Dictionary).get("r_wrist", f.holder)
	if jar.get_parent() != want:
		jar.reparent(want, false)
	match where:
		"carry":
			jar.position = Vector3(0.0, -0.36, 0.02)
			jar.rotation = Vector3.ZERO
		"fill":
			jar.position = Vector3(0.0, 0.42, 0.5)
			jar.rotation = Vector3.ZERO
		_:
			jar.position = Vector3(0.28, 0.0, 0.22)
			jar.rotation = Vector3.ZERO
