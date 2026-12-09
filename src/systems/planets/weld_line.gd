extends RefCounted
## The droid works in the dug barracks' sunken yard (town_kit.json domes
## dug_barracks "lines"): rows of conveyor belts, each fed from a furnace at its
## gate end. Hot billets come out of the furnace's glowing mouth, go under a press,
## and down the line the inmates weld them into droids: bare frames first, then
## half-shelled bodies with their seams still glowing, then finished droids with a
## lit eye, which go into the crates at the far end. The welders themselves are
## ambient people with a plasma welder (TownGen: the bulb's "standing" with "cut").
##
## Everything is measured in the dome's own frame (a toward the gate, b across, y
## up) from the "lines" block; each belt is [a0, a1, b], its furnace past a1. The
## boxes you bump into are TownGen's (draw "conveyor", "furnace"); this is the look,
## one mesh per material (render rules 1 to 3), and a light at each furnace mouth.
##
##     var w := WeldLine.new(lines_cfg, center, gate)
##     w.commit(parent, mats, lamp_scale)

const FRAME := Color("#3b4043")
const BELT := Color("#1a1b1c")
const STEEL := Color("#8a8f91")
const HAZARD := Color("#c9a227")
const SHELL := Color("#a7adb0")
const DARK := Color("#2a2d2f")
const FURNACE := Color("#4a3b33")
const HOT := Color("#ff7a1a")
const EYE := Color("#ff3b2e")
const FIRE := Color("#ff8a3d")

var cfg: Dictionary
var frame: Transform3D              ## dome-local (a, y, b) to the town's frame
var droids := 0                     ## droids laid on the belts, any stage (tests, review)
var _mouths: Array = []             ## furnace mouths, dome-local

var _frame := PrimBatch.new()
var _belt := PrimBatch.new()
var _steel := PrimBatch.new()
var _hazard := PrimBatch.new()
var _shell := PrimBatch.new()
var _dark := PrimBatch.new()
var _furnace := PrimBatch.new()
var _hot := PrimBatch.new()
var _eye := PrimBatch.new()

static var _roller: CylinderMesh
static var _body: CylinderMesh
static var _dome: SphereMesh
static var _ring: TorusMesh
static var _seam: TorusMesh
static var _lens: SphereMesh
static var _pot: CylinderMesh
static var _melt: CylinderMesh
static var _stack: CylinderMesh


func _init(lines: Dictionary, center: Vector3, gate: Vector2) -> void:
	cfg = lines
	var ga := Vector3(gate.x, 0, gate.y).normalized()
	frame = Transform3D(Basis(ga, Vector3.UP, ga.cross(Vector3.UP)), center)
	if _roller == null:
		_roller = _cyl(0.12, 0.12, 1.0, 10)
		_body = _cyl(0.3, 0.28, 0.34, 14)
		_pot = _cyl(0.38, 0.3, 0.55, 12)
		_melt = _cyl(0.32, 0.32, 0.04, 12)
		_stack = _cyl(0.35, 0.35, 1.0, 10)
		_dome = SphereMesh.new()
		_dome.radius = 0.3
		_dome.height = 0.44
		_dome.is_hemisphere = true
		_dome.radial_segments = 14
		_dome.rings = 5
		_lens = SphereMesh.new()
		_lens.radius = 0.06
		_lens.height = 0.12
		_lens.radial_segments = 8
		_lens.rings = 4
		_ring = TorusMesh.new()
		_ring.inner_radius = 0.26
		_ring.outer_radius = 0.32
		_ring.rings = 14
		_ring.ring_segments = 4
		_seam = TorusMesh.new()
		_seam.inner_radius = 0.27
		_seam.outer_radius = 0.31
		_seam.rings = 14
		_seam.ring_segments = 4


static func _cyl(top: float, bottom: float, h: float, seg: int) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = seg
	return c


## Every belt, its furnace, its press and what is on it.
func build() -> void:
	var y := float(cfg.get("y", 0.0))
	var bs: Array = cfg.get("belt", [1.3, 0.95])
	var w := float(bs[0])
	var h := float(bs[1])
	var fs: Array = cfg.get("furnace", [3.0, 2.6, 3.4])
	for bt in cfg.get("belts", []):
		_line(float(bt[0]), float(bt[1]), float(bt[2]), y, w, h, fs)


func _line(a0: float, a1: float, b: float, y: float, w: float, h: float, fs: Array) -> void:
	var length := a1 - a0
	var mid := (a0 + a1) * 0.5
	var top := y + h - 0.035                 # the belt's top
	# The frame: rails either side, legs, a tray underneath, a roller at each end.
	for side: float in [-1.0, 1.0]:
		_box(_frame, Vector3(length, 0.16, 0.1), Vector3(mid, y + h - 0.08, b + side * w * 0.5))
		var a := a0 + 0.3
		while a < a1 - 0.2:
			_box(_frame, Vector3(0.1, h - 0.16, 0.1), Vector3(a, y + (h - 0.16) * 0.5, b + side * (w * 0.5 - 0.05)))
			a += float(cfg.get("leg_m", 2.0))
	_box(_belt, Vector3(length - 0.1, 0.05, w - 0.14), Vector3(mid, top - 0.025, b))
	_box(_steel, Vector3(length - 0.4, 0.04, w - 0.24), Vector3(mid, y + 0.25, b))
	for ea in [a0 + 0.12, a1 - 0.12]:
		_steel.add(_roller, frame * Transform3D(Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3(1, w - 0.16, 1)), Vector3(ea, top - 0.12, b)))
	# The furnace past the gate end: its body, a glowing mouth toward the belt, a
	# hood over the mouth, a stack up out of the yard, a crucible of melt beside it.
	var fl := float(fs[0])
	var fw := float(fs[1])
	var fh := float(fs[2])
	var fa := a1 + 0.2
	_box(_furnace, Vector3(fl, fh, fw), Vector3(fa + fl * 0.5, y + fh * 0.5, b))
	_box(_dark, Vector3(0.3, 1.3, 1.6), Vector3(fa - 0.1, y + 1.25, b))
	_box(_hot, Vector3(0.06, 0.95, 1.25), Vector3(fa - 0.27, y + 1.25, b))
	_box(_frame, Vector3(0.9, 0.18, fw + 0.2), Vector3(fa - 0.25, y + 2.05, b))
	_box(_hazard, Vector3(0.05, 0.12, fw + 0.24), Vector3(fa - 0.72, y + 2.05, b))
	_steel.add(_stack, frame * Transform3D(Basis.IDENTITY.scaled(Vector3(1, 6.5, 1)), Vector3(fa + fl * 0.6, y + fh + 3.2, b)))
	_mouths.append(Vector3(fa - 0.7, y + 1.3, b))
	var pot := Vector3(a1 - 0.7, y, b + w * 0.5 + 0.75)
	_box(_frame, Vector3(0.7, 0.5, 0.7), pot + Vector3(0, 0.25, 0))
	_dark.add(_pot, frame * Transform3D(Basis.IDENTITY, pot + Vector3(0, 0.5 + 0.265, 0)))
	_hot.add(_melt, frame * Transform3D(Basis.IDENTITY, pot + Vector3(0, 0.5 + 0.55 - 0.01 + 0.03, 0)))
	# The press over the belt a little way down from the furnace.
	var pa := a1 - length * float(cfg.get("press_at", 0.12))
	for side: float in [-1.0, 1.0]:
		_box(_hazard, Vector3(0.22, h + 1.8, 0.22), Vector3(pa, y + (h + 1.8) * 0.5, b + side * (w * 0.5 + 0.22)))
	_box(_frame, Vector3(0.6, 0.4, w + 0.7), Vector3(pa, y + h + 1.7, b))
	_box(_steel, Vector3(0.16, 0.7, 0.16), Vector3(pa, y + h + 1.15, b))
	_box(_dark, Vector3(0.55, 0.3, 0.7), Vector3(pa, y + h + 0.68, b))
	# What rides the belt, from the furnace end: hot billets, frames, half shells, droids.
	var hot := float(cfg.get("hot", 0.22))
	var frames := float(cfg.get("frames", 0.5))
	var half := float(cfg.get("half", 0.75))
	var step := float(cfg.get("droid_m", 2.4))
	var a := a1 - 0.9
	while a > a0 + 0.5:
		var t := (a1 - a) / length
		var at := Vector3(a, top, b)
		if t < hot:
			_box(_hot, Vector3(0.8, 0.12, 0.5), at + Vector3(0, 0.05, 0))
		else:
			_box(_dark, Vector3(0.55, 0.08, 0.55), at + Vector3(0, 0.03, 0))
			droids += 1
			if t < frames:
				_frame_droid(at + Vector3(0, 0.07, 0))
			else:
				_body_droid(at + Vector3(0, 0.07, 0), t >= half)
		a -= step


## A bare frame: a ring held up on three struts over a glowing core.
func _frame_droid(at: Vector3) -> void:
	_steel.add(_ring, frame * Transform3D(Basis.IDENTITY, at + Vector3(0, 0.42, 0)))
	for k in 3:
		var ang := TAU * k / 3.0
		_box(_steel, Vector3(0.04, 0.43, 0.04), at + Vector3(cos(ang) * 0.29, 0.205, sin(ang) * 0.29))
	_box(_hot, Vector3(0.16, 0.16, 0.16), at + Vector3(0, 0.2, 0))


## A body: its shell, then either the seam still glowing round its open top or,
## finished, its dome, a band and a lit eye toward the next welder.
func _body_droid(at: Vector3, done: bool) -> void:
	_shell.add(_body, frame * Transform3D(Basis.IDENTITY, at + Vector3(0, 0.16, 0)))
	if not done:
		_hot.add(_seam, frame * Transform3D(Basis.IDENTITY, at + Vector3(0, 0.34, 0)))
		return
	_dark.add(_dome, frame * Transform3D(Basis.IDENTITY, at + Vector3(0, 0.32, 0)))
	_hazard.add(_seam, frame * Transform3D(Basis.IDENTITY, at + Vector3(0, 0.22, 0)))
	_eye.add(_lens, frame * Transform3D(Basis.IDENTITY, at + Vector3(0.27, 0.25, 0)))


func _box(pb: PrimBatch, size: Vector3, at: Vector3) -> void:
	pb.add_box(size, frame * Transform3D(Basis.IDENTITY, at))


## The look, one mesh per material, and the furnaces' light, `lamp_scale` bright.
func commit(parent: Node3D, mats: LookMaterials, lamp_scale := 1.0) -> int:
	var hot := mats.glow(HOT)
	hot.emission_energy_multiplier = 3.2
	var eye := mats.glow(EYE)
	eye.emission_energy_multiplier = 2.5
	var made := 0
	for pair in [[_frame, mats.flat(FRAME, 0.55, 0.7)], [_belt, mats.flat(BELT, 0.95, 0.0)], [_steel, mats.flat(STEEL, 0.4, 0.8)],
			[_hazard, mats.flat(HAZARD, 0.7, 0.1)], [_shell, mats.flat(SHELL, 0.45, 0.6)], [_dark, mats.flat(DARK, 0.6, 0.5)],
			[_furnace, mats.flat(FURNACE, 0.9, 0.2)], [_hot, hot], [_eye, eye]]:
		var pb: PrimBatch = pair[0]
		if pb.is_empty():
			continue
		var mi := MeshInstance3D.new()
		mi.name = "WeldLine%d" % made
		mi.mesh = pb.commit()
		mi.material_override = pair[1]
		parent.add_child(mi)
		made += 1
	for m in _mouths:
		var l := OmniLight3D.new()
		l.light_color = FIRE
		l.light_energy = 2.4 * lamp_scale
		l.omni_range = 8.0
		l.omni_attenuation = 1.1
		l.shadow_enabled = false
		l.position = frame * (m as Vector3)
		parent.add_child(l)
	return made
