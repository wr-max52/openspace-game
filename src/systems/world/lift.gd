class_name Lift
extends Node3D
## Issue #877: a glass lift up a mountain town's peak: the space station's
## elevator (src/systems/world/space_station.gd: its car, its stops, its "you are
## at its door, it waits for you" rule) with two stops, the sand by the peak's
## foot and the top, in a glass tube. It stands in its parent's frame (the peak's:
## y up), its shaft at `at` (x, z). The car is an AnimatableBody3D, so you stand on
## it and ride; the tube's panels are colliders, open at the bottom on its far side
## from the rock (+x) and at the top toward the bridge (-x). The Red Heights'
## city has more of them, from one shelf's street to the next one's up
## (Heights, HeightsCity.lift_spots): the same lift in a frame turned so +x is
## out from the rock.
##
## It waits at a stop until someone steps on (it goes to the other stop) or stands
## at a door on the other floor (it comes for them). While someone is near
## (Settlements wakes it inside the lift block's wake_m) and nobody waits at its
## door, it runs: up, wait, down, wait, so it reads as a working lift. Far off it
## sleeps: no tick at all. A door is closed (a gate in its gap) unless the car
## stands at that stop, so nobody walks off the bridge into an empty shaft.
##
## Each door is two glass leaves inside the tube (dress) that swing round the
## shaft, a panel's width each way, as the car arrives and before it leaves: the
## car waits DOOR_S at a stop with its doors shutting before it moves. No glass
## pane, post or ring of the tube stands across a doorway (tube_parts).

const CharBody := preload("res://src/systems/player/character_body.gd")
const CAR_H := 0.5
const DOOR_H := 3.2                ## a doorway's height over its stop
const DOOR_S := 0.6                ## the doors' swing, open or shut (s)
const LEAF_IN := 0.24              ## a leaf's plane this far inside the tube's (clear of the posts and the car)

var at := Vector2.ZERO             ## the shaft's middle, in the parent's frame
var stops: Array = []              ## [bottom y, top y]
var radius := 2.6
var speed := 5.0
var wait_s := 3.0
var panels := 10
var over := 3.0                    ## the tube stands this far over the top stop
var player_of: Callable            ## () -> Vector3 the player's world position, or INF
var car: AnimatableBody3D
var car_look: Node3D
var i := 0                         ## the stop it is at (or left)
var target := 0
var moving := false
var closing := false               ## at a stop, its doors shutting before it leaves
var wait := 0.0
var y := 0.0                       ## the car's top, parent frame
var prev := 0.0
var tick := 0
var rides := 0                     ## trips with someone on (tests)
var trips := 0                     ## every trip, empty or not (tests)
var awake := true                  ## ticking (Settlements: someone within wake_m)
var gates: Array = []              ## [bottom door's shapes, top door's shapes]
var leaves: Array = []             ## [bottom door's, top door's]: [Node3D, its panel's angle, which way it opens]
var door_open := [0.0, 0.0]        ## each door's swing, 0 shut .. 1 open (the look)

static var _boxes := {}


func setup(cfg: Dictionary, shaft: Vector2, bottom: float, top: float, who: Callable) -> void:
	name = "Lift"
	at = shaft
	stops = [bottom, top]
	radius = float(cfg.get("car_radius", 2.6))
	speed = float(cfg.get("speed", 5.0))
	wait_s = float(cfg.get("wait", 3.0))
	player_of = who
	y = bottom
	prev = bottom
	car = AnimatableBody3D.new()
	car.name = "Car"
	car.sync_to_physics = true
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = CAR_H
	cs.shape = shape
	cs.position = Vector3(0, -CAR_H * 0.5, 0)
	car.add_child(cs)
	car.position = Vector3(at.x, y, at.y)
	add_child(car)
	# It starts at the bottom with that door open.
	door_open[0] = 1.0


## The tube's radius (its panels' plane).
func tube_r() -> float:
	return radius + 0.35


## Which door a panel facing `dir` (the parent's frame) is part of: 0 the
## bottom's (+x), 1 the top's (-x), -1 none.
static func door_of(dir: Vector3) -> int:
	if dir.x > 0.75:
		return 0
	if dir.x < -0.75:
		return 1
	return -1


## The solid stretches [y0, y1] up a panel or post on a door's side (-1: no
## door): the tube from the bottom stop to `over` above the top, less the doorway.
func solid_spans(door: int) -> Array:
	var b := float(stops[0])
	var t := float(stops[1])
	if door == 0:
		return [[b + DOOR_H, t + over]]
	if door == 1:
		return [[b, t], [t + DOOR_H, t + over]]
	return [[b, t + over]]


## The tube's panels: `panels` round the shaft from the bottom stop to `over` m
## above the top, each a collider, with a door gap at each stop (bottom +x, top -x).
func walls(n_panels: int, over_m: float) -> StaticBody3D:
	panels = n_panels
	over = maxf(over_m, DOOR_H + 0.4)              # the tube stands over the top door, its band and its cap
	var body := StaticBody3D.new()
	body.name = "Tube"
	var r := tube_r()
	gates = [[], []]
	for k in panels:
		var a := TAU * (float(k) + 0.5) / float(panels)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var door := door_of(dir)
		var spans: Array = solid_spans(door)
		if door >= 0:
			var gy := float(stops[door])
			spans.append([gy, gy + DOOR_H, door])          # the door's gate, shut while the car is away
		for s in spans:
			if float(s[1]) - float(s[0]) < 0.2:
				continue
			var cs := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = Vector3(0.2, float(s[1]) - float(s[0]), TAU * r / float(panels) + 0.1)
			cs.shape = shape
			cs.transform = Transform3D(Basis(Vector3.UP, -a), Vector3(at.x, 0, at.y) + dir * r
				+ Vector3(0, (float(s[0]) + float(s[1])) * 0.5, 0))
			body.add_child(cs)
			if (s as Array).size() == 3:
				cs.name = "Gate%d_%d" % [int(s[2]), k]
				(gates[int(s[2])] as Array).append(cs)
	add_child(body)
	_shut_gates()
	return body


## Is door `k` open (its gate out of the way)? Only while the car stands at
## that stop and is not about to leave.
func is_open(k: int) -> bool:
	return not moving and not closing and i == k


## Each door open only while the car stands at its stop.
func _shut_gates() -> void:
	for k in gates.size():
		var open := is_open(k)
		for cs in gates[k]:
			if (cs as CollisionShape3D).disabled != open:
				(cs as CollisionShape3D).set_deferred("disabled", open)


## The tube's still parts on a building kit (render rules: merged with the rest
## of the place), `xf` from the lift's parent's frame to the kit's: a glass pane
## a panel and stretch (none in a doorway: the doors are dress's leaves), a post
## at every seam (none across a doorway), a ring every `ring_m`, the cap and a
## glowing band over each door.
func tube_parts(kit, xf: Transform3D, glass: Material, frame: Material, glow: Material, ring_m := 6.0) -> void:
	var r := tube_r()
	var b := float(stops[0])
	var t := float(stops[1]) + over
	var c := Vector3(at.x, 0, at.y)
	var chord := 2.0 * r * tan(PI / float(panels))
	for k in panels:
		var a := TAU * (float(k) + 0.5) / float(panels)
		var dir := Vector3(cos(a), 0.0, sin(a))
		for s in solid_spans(door_of(dir)):
			var h := float(s[1]) - float(s[0])
			if h < 0.2:
				continue
			kit.put(kit.box(0.04, h, chord), glass, xf * Transform3D(Basis(Vector3.UP, -a),
				c + dir * r + Vector3(0, (float(s[0]) + float(s[1])) * 0.5, 0)))
	var step := TAU / float(panels)
	for k in panels:
		var a := step * float(k)
		var dir := Vector3(cos(a), 0.0, sin(a))
		# A post between two panels of one door stands in its doorway: over it only.
		var d0 := door_of(Vector3(cos(a - step * 0.5), 0.0, sin(a - step * 0.5)))
		var d1 := door_of(Vector3(cos(a + step * 0.5), 0.0, sin(a + step * 0.5)))
		for s in solid_spans(d0 if d0 == d1 else -1):
			var h := float(s[1]) - float(s[0])
			if h < 0.2:
				continue
			kit.put(kit.box(0.14, h, 0.14), frame, xf * Transform3D(Basis.IDENTITY,
				c + dir * r + Vector3(0, (float(s[0]) + float(s[1])) * 0.5, 0)))
	var ry := b
	while ry <= t:
		var in_door := false
		for k in stops.size():
			in_door = in_door or (ry > float(stops[k]) + 0.2 and ry < float(stops[k]) + DOOR_H + 0.3)
		if not in_door:
			kit.put(kit.ring(r - 0.05, r + 0.12, -0.06, 0.12), frame, xf * Transform3D(Basis.IDENTITY, c + Vector3(0, ry, 0)))
		ry += ring_m
	kit.put(kit.cyl(r + 0.3, r + 0.3, 0.4, 24), frame, xf * Transform3D(Basis.IDENTITY, c + Vector3(0, t + 0.2, 0)))
	kit.put(kit.box(0.2, 0.2, 3.2), glow, xf * Transform3D(Basis.IDENTITY, c + Vector3(r + 0.1, b + DOOR_H + 0.1, 0)))
	kit.put(kit.box(0.2, 0.2, 3.2), glow, xf * Transform3D(Basis.IDENTITY, c + Vector3(-r - 0.1, float(stops[1]) + DOOR_H + 0.1, 0)))


## The moving parts' look: the car's disc (its top level with the car's floor,
## a glowing rim round it) and each door's two glass leaves with a frame edge.
## `draw`: how far they are drawn (0: the town's default).
func dress(car_mat: Material, rim_mat: Material, glass: Material, frame: Material, draw := 0.0, fade := 0.0) -> void:
	var looks: Array = []
	car_look = Node3D.new()
	car_look.name = "CarLook"
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = CAR_H
	disc.mesh = cm
	disc.material_override = car_mat
	disc.position = Vector3(0, -CAR_H * 0.5, 0)         # the collider's: its top is the floor
	car_look.add_child(disc)
	var rim := MeshInstance3D.new()
	var rm := TorusMesh.new()
	rm.inner_radius = radius - 0.08
	rm.outer_radius = radius + 0.04
	rim.mesh = rm
	rim.material_override = rim_mat
	rim.position = Vector3(0, -0.03, 0)                  # 3 cm proud of the floor at the edge
	car_look.add_child(rim)
	car_look.position = Vector3(at.x, y, at.y)
	add_child(car_look)
	looks.append_array([disc, rim])
	# The leaves: a flat pane a panel wide, its plane LEAF_IN inside the tube's.
	var ap := tube_r() - LEAF_IN
	var w := 2.0 * ap * tan(PI / float(panels))
	var pane := _box(Vector3(0.04, DOOR_H - 0.05, w))
	var edge := _box(Vector3(0.07, DOOR_H - 0.05, 0.07))
	leaves = [[], []]
	for k in panels:
		var a := TAU * (float(k) + 0.5) / float(panels)
		var d := door_of(Vector3(cos(a), 0.0, sin(a)))
		if d < 0:
			continue
		var axis := 0.0 if d == 0 else PI
		var away := signf(angle_difference(axis, a))
		var leaf := Node3D.new()
		leaf.name = "Door%d_%d" % [d, k]
		add_child(leaf)
		var gl := MeshInstance3D.new()
		gl.mesh = pane
		gl.material_override = glass
		gl.position = Vector3(ap, (DOOR_H - 0.05) * 0.5, 0)
		leaf.add_child(gl)
		var ed := MeshInstance3D.new()
		ed.mesh = edge
		ed.material_override = frame
		# On the edge that meets the other leaf (toward the door's middle).
		ed.position = Vector3(ap, (DOOR_H - 0.05) * 0.5, -away * (w * 0.5 - 0.035))
		leaf.add_child(ed)
		(leaves[d] as Array).append([leaf, a, away])
		looks.append_array([gl, ed])
	for mi in looks:
		var g := mi as GeometryInstance3D
		if g != disc:
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF     # a glow and glass: the sun's only caster is the disc
		if draw > 0.0:
			g.visibility_range_end = draw
			g.visibility_range_end_margin = fade
			g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	for d in 2:
		door_open[d] = 1.0 if is_open(d) else 0.0
		_place_leaves(d)


static func _box(size: Vector3) -> BoxMesh:
	var key := "%s" % size
	if not _boxes.has(key) or not is_instance_valid(_boxes[key]):
		var m := BoxMesh.new()
		m.size = size
		_boxes[key] = m
	return _boxes[key]


## Door `d`'s leaves where its swing puts them: each turned round the shaft from
## its panel, away from the door's middle, by up to a panel's width.
func _place_leaves(d: int) -> void:
	if leaves.is_empty():
		return
	var f := smoothstep(0.0, 1.0, float(door_open[d]))
	var step := TAU / float(panels)
	for lf in leaves[d]:
		var a := float(lf[1]) + float(lf[2]) * step * f
		(lf[0] as Node3D).transform = Transform3D(Basis(Vector3.UP, -a), Vector3(at.x, float(stops[d]), at.y))


## Settlements: someone came within wake_m (true) or left it (false). Asleep it
## does not tick; the car stays where it is and carries on when woken.
func set_awake(on: bool) -> void:
	if on == awake:
		return
	awake = on
	set_physics_process(on)
	set_process(on)
	if on:
		wait = minf(wait, 1.0)


func _physics_process(dt: float) -> void:
	var pw: Vector3 = player_of.call() if player_of.is_valid() else Vector3.INF
	var p := Vector3.INF if pw == Vector3.INF else global_transform.affine_inverse() * pw
	step(dt, p)


## One tick: `p` the player in the parent's frame (INF: nobody).
func step(dt: float, p: Vector3) -> void:
	var on_car := p != Vector3.INF and Vector2(p.x - at.x, p.z - at.y).length() <= radius + 0.3 and absf(p.y - y) < 2.5
	prev = y
	tick = Engine.get_physics_frames()
	if moving:
		if not on_car:
			var c := called_stop(p)
			if c >= 0 and c != target:
				target = c         # empty and someone waits at the door it left: back for them
		var ty := float(stops[target])
		y = move_toward(y, ty, speed * dt)
		car.position = Vector3(at.x, y, at.y)
		if absf(y - ty) < 0.001:
			moving = false
			i = target
			wait = wait_s
			trips += 1
			if on_car:
				rides += 1
			_shut_gates()
		return
	wait -= dt
	if wait > 0.0:
		return
	if closing:
		# Its doors are shut: away.
		closing = false
		moving = true
		return
	var next := -1
	if on_car:
		next = 1 - i
	else:
		var called := called_stop(p)
		if called == i:
			wait = 0.5             # someone at its door: it waits for them
			return
		next = called if called >= 0 else 1 - i    # called to the other floor, or just running
	target = next
	closing = true
	wait = DOOR_S
	_shut_gates()


## The stop whose door the player stands at (within a few metres of the shaft,
## level with it), or -1.
func called_stop(p: Vector3) -> int:
	if p == Vector3.INF or Vector2(p.x - at.x, p.z - at.y).length() > radius + 4.0:
		return -1
	for k in stops.size():
		if p.y >= float(stops[k]) - 0.5 and p.y <= float(stops[k]) + 3.0:
			return k
	return -1


## The car's look follows it between ticks, like the station's (draw_y); the
## doors swing toward open or shut.
func _process(dt: float) -> void:
	for d in leaves.size():
		var want := 1.0 if is_open(d) else 0.0
		if not is_equal_approx(float(door_open[d]), want):
			door_open[d] = move_toward(float(door_open[d]), want, dt / DOOR_S)
			_place_leaves(d)
	if car_look == null:
		return
	var dy := y
	if CharBody.smoothing_active() and Engine.get_physics_frames() - tick <= 1:
		dy = lerpf(prev, y, Engine.get_physics_interpolation_fraction())
	car_look.position = Vector3(at.x, dy, at.y)
