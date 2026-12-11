extends RefCounted
## The landing pit's dressing: what makes the first place a player stands look
## built. The ramps' girders, the wall's ribs, conduits and skirt, the hatch and
## lanes on the floor, and the detail on every prop (bay posts, fuel pods,
## barrels, cans, the tool cart, hose coils).
##
## Visual only. Nothing here is solid: every prop's collider is the one part
## TownDecor puts while `kit.solid` is on, and those parts are not touched.
## Everything is the kit's fine detail (`extra_put`: merged to one mesh a
## material, so a hundred piece sizes cost a draw a material) in materials the
## town already has (docs/RENDER_RULES.md 1 to 3), and anything lying on a
## surface is 2 cm proud of it (7b).

const PitBowl := preload("res://src/systems/world/pit_bowl.gd")
const TownLayout := preload("res://src/systems/world/town_layout.gd")
const AXIS_X := Basis(Vector3(0, 1, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1))   ## cylinder axis along X
const PAINT := Color("#d9a441")           ## the bays' hazard yellow
const RIBS := 24                          ## wall ribs round a pit, one every 15 degrees
const BARRELS := [Color("#3f6f6c"), Color("#8a4a32"), Color("#6f6a48")]   ## teal, rust, drab
const TANK := Color("#b9b3a4")
const CAN := Color("#5b6f78")

var kit                    ## TownBuildings
var mats: LookMaterials
var steel: Material        ## panelled plate, no sand drifted up it
var paint: Material


func _init(k, m: LookMaterials) -> void:
	kit = k
	mats = m
	steel = mats.hull(-50.0, 1.2)          # the rooftop bridges' plate
	paint = mats.flat(PAINT, 0.8)


## The tread plate a pit ramp is decked with.
func ramp_mat(dust: float) -> Material:
	return mats.pad_metal(0.01, dust)


## A ramp as a steel bridge: a plate girder down each side (its top a kerb over
## the deck), stiffeners along it, cross beams under the deck, hazard bars at
## the foot and the head, and a stud light every 2 m along both edges.
func ramp(b: Dictionary) -> void:
	var rt: Dictionary = TownLayout.ramp_transform(b)
	var size: Vector3 = rt.size
	var along_x := str(b.get("rise_toward", "+x")).ends_with("x")
	var f := Transform3D(rt.basis, rt.center)
	if not along_x:
		f = f * Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3.ZERO)      # local x down the slope
	var length := size.x if along_x else size.z
	var width := size.z if along_x else size.x
	var top := size.y * 0.5
	var side := width * 0.5 + 0.09
	for s in [-1.0, 1.0]:
		kit.extra_put(kit.box(length, 0.95, 0.16), steel, f * Transform3D(Basis.IDENTITY, Vector3(0, top - 0.355, s * side)))
		kit.extra_put(kit.box(length, 0.05, 0.26), kit.metal, f * Transform3D(Basis.IDENTITY, Vector3(0, top + 0.145, s * side)))
		kit.extra_put(kit.box(length, 0.08, 0.3), kit.metal, f * Transform3D(Basis.IDENTITY, Vector3(0, top - 0.87, s * side)))
	var n := int(length / 2.0)
	for i in n:
		var x := (float(i) + 0.5 - n * 0.5) * 2.0
		kit.extra_put(kit.box(0.18, 0.3, width), kit.metal, f * Transform3D(Basis.IDENTITY, Vector3(x, -top - 0.16, 0)))
		for s in [-1.0, 1.0]:
			kit.extra_put(kit.box(0.08, 0.82, 0.06), kit.metal, f * Transform3D(Basis.IDENTITY, Vector3(x + 1.0, top - 0.42, s * (side + 0.11))))
			kit.extra_put(kit.box(0.3, 0.04, 0.08), kit.door_glow, f * Transform3D(Basis.IDENTITY, Vector3(x, top + 0.02, s * (width * 0.5 - 0.14))))
	for e in [-1.0, 1.0]:
		for k in 3:
			kit.extra_put(kit.box(0.3, 0.024, width - 0.6), paint, f * Transform3D(Basis.IDENTITY, Vector3(e * (length * 0.5 - 0.6 - k * 0.7), top + 0.012, 0)))


## A pit's wall: a steel rib every 15 degrees with a hooded lamp near its top,
## two conduits running round between them, and a kick plate along the foot.
## Left off where a ramp comes through.
func wall(t: Dictionary) -> void:
	var c: Vector3 = t.c
	var r: float = t.r
	var y0: float = t.y0
	var h: float = float(t.y1) - y0
	var da := TAU / RIBS
	var pipe := LookMeshKit.ring_segment(r - 0.14, r - 0.04, 0.0, 0.09, -da * 0.5, da * 0.5, 4)
	var skirt := LookMeshKit.ring_segment(r - 0.3, r, 0.0, 0.4, -da * 0.5, da * 0.5, 4)
	for k in RIBS:
		var a := da * k
		var turn := Basis(Vector3.UP, -a)
		var out := Vector3(cos(a), 0, sin(a))
		if not (PitBowl.in_gap(t, a) or PitBowl.in_gap(t, a - 0.03) or PitBowl.in_gap(t, a + 0.03)):
			var foot := c + out * (r - 0.09) + Vector3(0, y0, 0)
			kit.extra_put(kit.box(0.22, h - 0.02, 0.4), steel, Transform3D(turn, foot + Vector3(0, (h - 0.02) * 0.5, 0)))
			kit.extra_put(kit.box(0.34, 0.5, 0.56), kit.metal, Transform3D(turn, foot + Vector3(0, 0.25, 0)))
			var lamp := c + out * (r - 0.3) + Vector3(0, float(t.y1) - 0.6, 0)
			kit.extra_put(kit.box(0.26, 0.1, 0.36), kit.metal, Transform3D(turn, lamp))
			kit.extra_put(kit.box(0.16, 0.03, 0.26), kit.window_glow, Transform3D(turn, lamp + Vector3(0, -0.065, 0)))
		var m := a + da * 0.5
		if PitBowl.in_gap(t, m) or PitBowl.in_gap(t, a) or PitBowl.in_gap(t, a + da):
			continue
		var span := Basis(Vector3.UP, -m)
		kit.extra_put(skirt, steel, Transform3D(span, c + Vector3(0, y0, 0)))
		for py in [2.3, 2.56]:
			kit.extra_put(pipe, kit.metal, Transform3D(span, c + Vector3(0, y0 + py, 0)))


## The middle of a pit's floor: a hazard ring and eight stud lights round the
## hatch plate (TownDecor lays the plate), and a pair of painted lane lines from
## it to the foot of each ramp. `feet`: [angle, metres out to the ramp's foot,
## half the ramp's width] for each ramp.
func centre(t: Dictionary, hatch_r: float, feet: Array) -> void:
	var c: Vector3 = t.c
	var y: float = float(t.y0) + 0.012
	kit.extra_put(kit.ring(hatch_r, hatch_r + 0.22, 0.0, 0.024, 48), paint, Transform3D(Basis.IDENTITY, c + Vector3(0, float(t.y0), 0)))
	for k in 8:
		var a := TAU * (k + 0.5) / 8.0
		kit.extra_put(kit.cyl(0.09, 0.11, 0.05, 10), kit.door_glow, Transform3D(Basis.IDENTITY, c + Vector3(cos(a), 0, sin(a)) * (hatch_r + 0.6) + Vector3(0, float(t.y0) + 0.025, 0)))
	for ft: Array in feet:
		var a: float = ft[0]
		var r1: float = float(ft[1]) - 0.3
		var r0 := hatch_r + 1.1
		if r1 - r0 < 1.0:
			continue
		var out := Vector3(cos(a), 0, sin(a))
		var across := Vector3(-sin(a), 0, cos(a))
		for s in [-1.0, 1.0]:
			kit.extra_put(kit.box(r1 - r0, 0.024, 0.12), paint, Transform3D(Basis(Vector3.UP, -a), c + out * (r0 + r1) * 0.5 + across * s * (float(ft[2]) - 0.4) + Vector3(0, y, 0)))


## A bay's floor marks: twelve ticks outside its painted ring, and its number
## stencilled where you read it walking in from the middle of the pit (`from`).
func bay(at: Vector3, fy: float, number: int, from: Vector3) -> void:
	for k in 12:
		var a := TAU * k / 12.0
		kit.extra_put(kit.box(0.6, 0.024, 0.14), paint, Transform3D(Basis(Vector3.UP, -a), Vector3(at.x + cos(a) * 6.8, fy + 0.012, at.z + sin(a) * 6.8)))
	var d := Vector3(at.x - from.x, 0, at.z - from.z)
	if number > 0 and d.length() > 9.0:
		d = d.normalized()
		_digit(number % 10, Vector3(at.x, fy + 0.012, at.z) - d * 8.3, d)


## One seven-segment digit lying on the floor, its top toward `up_dir`.
const _SEGS := { 0: "abcdef", 1: "bc", 2: "abged", 3: "abgcd", 4: "fgbc", 5: "afgcd", 6: "afgedc", 7: "abc", 8: "abcdefg", 9: "abcdfg" }
func _digit(d: int, at: Vector3, up_dir: Vector3) -> void:
	const W := 0.6
	const H := 1.2
	const T := 0.14
	var right := up_dir.cross(Vector3.UP)
	var turn := Basis(right, Vector3.UP, right.cross(Vector3.UP))
	var spots := { "a": [0.0, H * 0.5, true], "g": [0.0, 0.0, true], "d": [0.0, -H * 0.5, true],
		"f": [-W * 0.5, H * 0.25, false], "b": [W * 0.5, H * 0.25, false],
		"e": [-W * 0.5, -H * 0.25, false], "c": [W * 0.5, -H * 0.25, false] }
	for s in str(_SEGS.get(d, "")):
		var sp: Array = spots[s]
		var m: Mesh = kit.box(W - T, 0.024, T) if bool(sp[2]) else kit.box(T, 0.024, H * 0.5 - T)
		kit.extra_put(m, paint, Transform3D(turn, at + right * float(sp[0]) + up_dir * float(sp[1])))


## A bay's light post (`p`: its foot): a flanged base, a hazard band and a collar
## under the lamp.
func post(p: Vector3) -> void:
	kit.extra_put(kit.cyl(0.15, 0.2, 0.1, 10), kit.metal, Transform3D(Basis.IDENTITY, p + Vector3(0, 0.05, 0)))
	kit.extra_put(kit.cyl(0.095, 0.1, 0.24, 8), paint, Transform3D(Basis.IDENTITY, p + Vector3(0, 0.62, 0)))
	kit.extra_put(kit.cyl(0.15, 0.09, 0.07, 10), kit.metal, Transform3D(Basis.IDENTITY, p + Vector3(0, 1.545, 0)))


func tank_mat() -> Material:
	return mats.painted(TANK, 0.5, 0.45)


## A fuel pod (`fp`: the floor under its middle; the tank is a 0.55 m cylinder
## 2.6 m long lying along `yaw`): dished ends, two straps, a hazard band, a valve
## box with a status light and a filler pipe.
func fuel_pod(fp: Vector3, yaw: float) -> void:
	var lie := Basis(Vector3.UP, yaw) * AXIS_X
	var axis := lie.y
	var mid := fp + Vector3(0, 0.75, 0)
	kit.extra_put(kit.cyl(0.3, 0.55, 0.3, 16), tank_mat(), Transform3D(lie, mid + axis * 1.45))
	kit.extra_put(kit.cyl(0.55, 0.3, 0.3, 16), tank_mat(), Transform3D(lie, mid - axis * 1.45))
	for s in [-0.85, 0.85]:
		kit.extra_put(kit.cyl(0.575, 0.575, 0.12, 16), kit.metal, Transform3D(lie, mid + axis * s))
	kit.extra_put(kit.cyl(0.565, 0.565, 0.32, 16), paint, Transform3D(lie, mid))
	var turn := Basis(Vector3.UP, yaw)
	kit.extra_put(kit.box(0.34, 0.16, 0.3), kit.metal, Transform3D(turn, mid + axis * 0.45 + Vector3(0, 0.6, 0)))
	kit.extra_put(kit.box(0.1, 0.05, 0.1), kit.door_glow, Transform3D(turn, mid + axis * 0.45 + Vector3(0, 0.7, 0)))
	kit.extra_put(kit.cyl(0.06, 0.06, 0.5, 8), kit.metal, Transform3D(Basis.IDENTITY, mid - axis * 0.45 + Vector3(0, 0.72, 0)))
	kit.extra_put(kit.cyl(0.09, 0.09, 0.05, 8), kit.seam, Transform3D(Basis.IDENTITY, mid - axis * 0.45 + Vector3(0, 0.99, 0)))


## A barrel's paint: one of three, from a 0..1 roll.
func barrel_mat(roll: float) -> Material:
	return mats.painted(BARRELS[clampi(int(roll * BARRELS.size()), 0, BARRELS.size() - 1)], 0.6, 0.35)


## A barrel (0.9 m, `xf`: its middle, y its axis): two hoops, a sunk lid and a bung.
func barrel(xf: Transform3D) -> void:
	for s in [-0.2, 0.2]:
		kit.extra_put(kit.cyl(0.335, 0.335, 0.05, 12), kit.metal, xf * Transform3D(Basis.IDENTITY, Vector3(0, s, 0)))
	kit.extra_put(kit.cyl(0.26, 0.26, 0.04, 12), kit.seam, xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.45, 0)))
	kit.extra_put(kit.cyl(0.04, 0.04, 0.05, 6), kit.metal, xf * Transform3D(Basis.IDENTITY, Vector3(0.15, 0.475, 0)))


func can_mat() -> Material:
	return mats.painted(CAN, 0.45, 0.55)


## A can (0.36 m, `p`: its foot): a shoulder and a cap.
func can(p: Vector3) -> void:
	kit.extra_put(kit.cyl(0.05, 0.1, 0.05, 8), kit.metal, Transform3D(Basis.IDENTITY, p + Vector3(0, 0.385, 0)))
	kit.extra_put(kit.cyl(0.035, 0.035, 0.05, 6), paint, Transform3D(Basis.IDENTITY, p + Vector3(0, 0.435, 0)))


## The tool cart (`p`: the floor under it; the body is 1.3 x 0.7 x 0.7 m, 0.2 m
## off the floor): a tray lip, a push handle, drawer fronts, a toolbox and a
## gas bottle on top.
func cart(p: Vector3, yaw: float) -> void:
	var f := Transform3D(Basis(Vector3.UP, yaw), p)
	kit.extra_put(kit.box(1.36, 0.06, 0.76), kit.metal, f * Transform3D(Basis.IDENTITY, Vector3(0, 0.93, 0)))
	for s in [-0.3, 0.3]:
		kit.extra_put(kit.box(0.04, 0.36, 0.04), kit.metal, f * Transform3D(Basis.IDENTITY, Vector3(0.69, 1.08, s)))
	kit.extra_put(kit.box(0.04, 0.04, 0.64), kit.metal, f * Transform3D(Basis.IDENTITY, Vector3(0.69, 1.28, 0)))
	for dy in [0.42, 0.72]:
		kit.extra_put(kit.box(1.1, 0.22, 0.02), kit.panel, f * Transform3D(Basis.IDENTITY, Vector3(0, dy, 0.37)))
		kit.extra_put(kit.box(0.3, 0.03, 0.02), kit.seam, f * Transform3D(Basis.IDENTITY, Vector3(0, dy + 0.04, 0.39)))
	kit.extra_put(kit.box(0.5, 0.22, 0.3), barrel_mat(0.5), f * Transform3D(Basis.IDENTITY, Vector3(-0.25, 1.07, 0.08)))
	kit.extra_put(kit.box(0.2, 0.03, 0.04), kit.metal, f * Transform3D(Basis.IDENTITY, Vector3(-0.25, 1.195, 0.08)))
	kit.extra_put(kit.cyl(0.1, 0.1, 0.5, 10), barrel_mat(0.0), f * Transform3D(Basis.IDENTITY, Vector3(0.36, 1.21, -0.12)))
	kit.extra_put(kit.cyl(0.03, 0.05, 0.08, 6), kit.metal, f * Transform3D(Basis.IDENTITY, Vector3(0.36, 1.5, -0.12)))


## A coil of hose (`xf`: the floor under it; TownDecor lays the bottom turn): a
## second, tighter turn on top and the nozzle lying across it.
func coil(xf: Transform3D) -> void:
	kit.extra_put(kit.ring(0.27, 0.4, 0.12, 0.22, 14), kit.seam, xf)
	kit.extra_put(kit.box(0.34, 0.06, 0.07), kit.metal, xf * Transform3D(Basis.IDENTITY, Vector3(0.3, 0.25, 0.05)))
	kit.extra_put(kit.box(0.08, 0.07, 0.09), paint, xf * Transform3D(Basis.IDENTITY, Vector3(0.5, 0.25, 0.05)))
