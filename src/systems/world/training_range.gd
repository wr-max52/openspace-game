class_name TrainingRange
extends Node3D
## The practice range in the landing pit (M11). Data: content/core/locations/
## training_range.json.
##
## - Targets: a plate on a post. Shoot or cut them; at 0 hp they tip over and
##   stand back up a few seconds later. Knock all of them down inside the record
##   time and WorldState hears about it (the bar has a standing bet on that). The
##   first one down starts the bet's clock (clock_changed, on the HUD); while it
##   runs a fallen target stays down, and when it runs out they all stand up.
## - Sparring remote: a hovering drone that fires slow stun bolts at you while
##   your blade is out (and only then), so deflection can be practiced. Bolts
##   you send back knock it around and count.
## - Issue #51: block or deflect its bolts taming.streak times in a row (one that
##   hits you resets the count) and it wants to follow you: remote_tamed fires and
##   DroidController takes it on (release_remote). A tamed remote is gone for good.

const BoltScene := preload("res://scenes/entities/bolt.tscn")
const CoreContent := preload("res://src/systems/dataload/core_content.gd")
const DATA := "res://content/core/locations/training_range.json"

signal target_down(id: String)
signal record_set(seconds: float)
signal clock_changed(text: String)       ## the bet's clock for the HUD; "" hides it
signal remote_tamed

var spec: Dictionary = {}
var layout := ""                           ## the town's saved layout: its "layouts" block wins (issue #545)
var player: Node3D
var blade_out: Callable = Callable()      ## () -> bool
var targets: Array = []                   ## RangeTarget nodes
var remote: Node3D
var remote_shots := 0
var remote_hits := 0
var _remote_cd := 2.0
var _chirp_cd := 3.0                      ## issue #16: seconds to the remote's next idle chirp
var _first_down_at := -1.0               ## the bet's clock started here (-1: not running)
var _clock_text := ""
var _clock_hide_at := -1.0               ## a won/lost line stays up till then
var _time := 0.0
var _mats: LookMaterials


func _ready() -> void:
	name = "TrainingRange"
	spec = CoreContent.read_json(DATA)
	# Issue #545: a layout's own spots (the round port parks a ship where the square
	# port's targets stood), laid over the file like a pickup's "layouts" block.
	var over: Dictionary = spec.get("layouts", {}).get(layout, {})
	if not over.is_empty():
		spec = spec.duplicate(true)
		spec.merge(over, true)
	_mats = LookMaterials.new()
	for t in spec.get("targets", []):
		var n := RangeTarget.new()
		n.setup(str(t.id), float(t.get("hp", 30)), float(spec.get("reset_seconds", 4.0)), _mats)
		add_child(n)
		n.global_position = _v3(t.pos)
		n.knocked_down.connect(_on_down.bind(str(t.id)))
		targets.append(n)
	if spec.has("remote") and not WorldState.has_flag("range_remote_tamed"):
		remote = _build_remote()
		add_child(remote)
		remote.global_position = _v3(spec.remote.pos)
		var hum = Sound.loop("droid_hum", remote)   # issue #16: droids sound like droids
		if hum != null:
			hum.autoplay = true


## Is a world position inside the sanctioned range (the pit)?
func contains(p: Vector3) -> bool:
	var z: Dictionary = spec.get("zone", {})
	if z.is_empty():
		return false
	var mn := _v3(z.min)
	var mx := _v3(z.max)
	return p.x >= mn.x and p.x <= mx.x and p.y >= mn.y and p.y <= mx.y and p.z >= mn.z and p.z <= mx.z


func record_seconds() -> float:
	return float(spec.get("record_seconds", 30.0))


func _on_down(id: String) -> void:
	target_down.emit(id)
	if _first_down_at < 0.0:
		_first_down_at = _time             # the clock starts with the first one down
		_hold(true)
	var all_down := true
	for t in targets:
		if not t.is_down:
			all_down = false
	if all_down:
		WorldState.on_range_cleared()      # issue #64: the story's target practice
		var secs := _time - _first_down_at
		if secs <= record_seconds():
			_end_run(str(spec.get("clock_won", "%s")) % [RaceCrew.clock(secs), RaceCrew.clock(record_seconds())])
			record_set.emit(secs)
			WorldState.on_range_record(secs)


## While the clock runs a fallen target stays down; let go, each stands back up on
## its own reset time (at once if it has been down longer).
func _hold(on: bool) -> void:
	for t in targets:
		t.hold = on
		if not on:
			t._down_left = minf(t._down_left, 1.0)     # up a moment after the clock ends


func _end_run(line: String) -> void:
	_first_down_at = -1.0
	_hold(false)
	_clock_hide_at = _time + float(spec.get("clock_end_s", 3.0))
	_set_clock(line)


func _set_clock(text: String) -> void:
	if text != _clock_text:
		_clock_text = text
		clock_changed.emit(text)


func _tick_clock() -> void:
	if _first_down_at >= 0.0:
		var t := _time - _first_down_at
		if t > record_seconds():
			_end_run(str(spec.get("clock_lost", "%s")) % RaceCrew.clock(record_seconds()))
		else:
			_set_clock(str(spec.get("clock", "%s / %s")) % [RaceCrew.clock(t), RaceCrew.clock(record_seconds())])
	elif _clock_hide_at >= 0.0 and _time >= _clock_hide_at:
		_clock_hide_at = -1.0
		_set_clock("")


func _physics_process(dt: float) -> void:
	_time += dt
	_tick_clock()
	if player != null and contains(player.global_position):
		WorldState.on_range_visited()      # issue #64: Oda's practice, on your honour
	if remote == null or player == null:
		return
	var r: Dictionary = spec.remote
	var home := _v3(r.pos)
	# Bob and face the player.
	remote.global_position = home + Vector3(sin(_time * 1.3) * 0.6, sin(_time * 2.1) * 0.25, cos(_time * 0.9) * 0.4)
	var to_p := player.global_position + Vector3(0, 1.2, 0) - remote.global_position
	if to_p.length() > 0.1:
		remote.look_at(remote.global_position + to_p, Vector3.UP)
	var active := to_p.length() <= float(r.get("range", 14.0))
	_chirp_cd -= dt
	if _chirp_cd <= 0.0:
		_chirp_cd = randf_range(4.0, 9.0)
		if to_p.length() <= 20.0:
			Sound.play("droid_beep", remote.global_position)
	if bool(r.get("only_when_blade_out", true)):
		active = active and blade_out.is_valid() and bool(blade_out.call())
	for e in DroidKit.eyes(remote):
		var em := (e as MeshInstance3D).material_override as StandardMaterial3D
		if em != null:
			em.emission_energy_multiplier = 4.0 if active else 0.6
	if not active:
		_remote_cd = maxf(_remote_cd, 1.0)
		return
	_remote_cd -= dt
	if _remote_cd <= 0.0:
		_remote_cd = float(r.get("interval", 1.7))
		fire_remote()


func fire_remote() -> Node:
	var r: Dictionary = spec.remote
	var b = BoltScene.instantiate()
	var origin := remote.global_position + (-remote.global_basis.z) * 0.35
	var aim := player.global_position + Vector3(0, 1.25, 0)
	b.direction = (aim - origin).normalized()
	b.speed = float(r.get("bolt_speed", 13.0))
	b.damage = 0.0
	b.range_m = 30.0
	b.shooter = remote.get_node("Hull")
	b.stylize = true
	b.sweep = true
	b.color = Color.html(str(r.get("bolt_color", "#4ad0ff")))
	b.streak_length = 0.5
	b.on_hit.connect(_on_remote_bolt_hit)
	b.tree_exiting.connect(_on_remote_bolt_gone.bind(b))
	add_child(b)
	b.global_position = origin
	remote_shots += 1
	if randf() < 0.35:
		Sound.play("droid_beep", origin)
	return b


## Issue #51: a remote bolt that reached the player breaks the taming streak.
func _on_remote_bolt_hit(target) -> void:
	if target != null and target == player:
		WorldState.droids.on_remote_hit_player()


## A bolt the blade caught (PlayerWeapons marks it "intercepted") counts toward
## the streak, whether it was blocked dead or sent back.
func _on_remote_bolt_gone(b: Node) -> void:
	if remote == null or not b.has_meta("intercepted"):
		return
	if WorldState.droids.on_remote_blocked():
		remote_tamed.emit()


## The remote leaves the range (it follows its new owner now). Returns where it was.
## Issue #80: where the remote is and which way it faces, for the companion that
## takes its place exactly there.
func release_remote_transform() -> Transform3D:
	if remote == null:
		return Transform3D(Basis.IDENTITY, Vector3.INF)
	var xf := remote.global_transform
	release_remote()
	return xf


func release_remote() -> Vector3:
	if remote == null:
		return Vector3.INF
	var at := remote.global_position
	remote.queue_free()
	remote = null
	WorldState.droids.streak = 0
	WorldState.set_flag("range_remote_tamed")
	WorldState.log_event("Someone walked off with the sparring drone from the pit.")
	return at


func _build_remote() -> Node3D:
	var root := Node3D.new()
	root.name = "SparringRemote"
	var hull := RemoteHull.new()
	hull.name = "Hull"
	hull.range_node = self
	var col := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = float(DroidRoster.kind_cfg("floating").get("hit_radius", 0.55))
	col.shape = sh
	hull.add_child(col)
	root.add_child(hull)
	# Issue #80: the same floating droid you can own (model, colours, eyes), so taming
	# it changes nothing on screen. Its body faces -Z, like the companion's.
	var look := DroidKit.build("floating", DroidRoster.variant_cfg("floating", "range"), _mats,
		DroidRoster.kind_cfg("floating").get("look", {}))
	look.name = "Look"
	root.add_child(look)
	DroidKit.set_awake(look, true)
	return root


func _on_remote_hit() -> void:
	remote_hits += 1
	Sound.play("droid_beep", remote.global_position)
	var tw := remote.create_tween()
	tw.tween_property(remote, "rotation:z", remote.rotation.z + TAU, 0.5)


static func _v3(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


## The remote's shootable hull: a reflected bolt hitting it counts.
class RemoteHull extends StaticBody3D:
	var range_node
	func apply_damage(_amount: float) -> void:
		if range_node != null:
			range_node._on_remote_hit()


## A plate on a post. apply_damage() from bolts and blades.
class RangeTarget extends StaticBody3D:
	signal knocked_down
	var id := ""
	var max_hp := 30.0
	var hp := 30.0
	var is_down := false
	var hold := false                   ## the bet's clock is running: stay down
	var reset_after := 4.0
	var hits := 0
	var damage_usec := -1000000000      ## Time.get_ticks_usec() of the last accepted hit (hit markers read it)
	var _down_left := 0.0
	var _pivot: Node3D
	var _plate: MeshInstance3D
	var _wobble := 0.0

	func setup(tid: String, hp_max: float, reset_s: float, mats: LookMaterials) -> void:
		id = tid
		name = "Target_" + tid
		max_hp = hp_max
		hp = hp_max
		reset_after = reset_s
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.8, 1.9, 0.3)
		col.shape = box
		col.position = Vector3(0, 0.95, 0)
		add_child(col)
		_pivot = Node3D.new()
		add_child(_pivot)
		var post := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.04
		pm.bottom_radius = 0.05
		pm.height = 1.2
		post.mesh = pm
		post.position = Vector3(0, 0.6, 0)
		post.material_override = mats.flat(Color("#4a3a2c"), 0.8)
		_pivot.add_child(post)
		_plate = MeshInstance3D.new()
		var plate := CylinderMesh.new()
		plate.top_radius = 0.38
		plate.bottom_radius = 0.38
		plate.height = 0.05
		_plate.mesh = plate
		_plate.rotation_degrees = Vector3(90, 0, 0)
		_plate.position = Vector3(0, 1.45, 0)
		_plate.material_override = mats.flat(Color("#c9b896"), 0.85)
		_pivot.add_child(_plate)
		var ring := MeshInstance3D.new()
		var rm := CylinderMesh.new()
		rm.top_radius = 0.17
		rm.bottom_radius = 0.17
		rm.height = 0.06
		ring.mesh = rm
		ring.rotation_degrees = Vector3(90, 0, 0)
		ring.position = Vector3(0, 1.45, 0)
		ring.material_override = mats.flat(Color("#a8322a"), 0.8)
		_pivot.add_child(ring)
		var base := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.5, 0.1, 0.5)
		base.mesh = bm
		base.position = Vector3(0, 0.05, 0)
		base.material_override = mats.flat(Color("#3a3634"), 0.7, 0.4)
		add_child(base)

	func apply_damage(amount: float) -> void:
		if is_down:
			return
		hits += 1
		damage_usec = Time.get_ticks_usec()
		hp -= amount
		_wobble = 1.0
		if hp <= 0.0:
			is_down = true
			_down_left = reset_after
			knocked_down.emit()

	func _physics_process(dt: float) -> void:
		if is_down:
			_pivot.rotation.x = move_toward(_pivot.rotation.x, -PI * 0.47, dt * 6.0)
			if not hold:
				_down_left -= dt
			if _down_left <= 0.0 and not hold:
				is_down = false
				hp = max_hp
		else:
			_pivot.rotation.x = move_toward(_pivot.rotation.x, 0.0, dt * 3.0)
			_wobble = maxf(0.0, _wobble - dt * 3.0)
			_pivot.rotation.z = sin(_wobble * 30.0) * 0.12 * _wobble
