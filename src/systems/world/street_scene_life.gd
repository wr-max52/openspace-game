extends Node3D
## Issue #1157: the street scenes of every centre of the Heights (StreetScenes
## plans them: on the quarters' streets, before the shelves' blocks, in the
## shanty belt's empty lots), built near you and let go far off. One node under
## the Heights for them all, so `max` holds for the whole city and one thing is
## built a tick (render rules: build over ticks, draw and tick by distance,
## never build what you outrun).
##
## A plan's record says where a scene stands as `xf` (its frame in the rock's
## frame: +Y up, +Z to the street) and `hide` (the street it is on, in that
## frame: { a, b, w }; from another street it counts `hidden_x` times as far,
## from over the roofs as near as it is). `add` takes a centre's records with its
## rock's frame.

const Scenes := preload("res://src/systems/world/street_scenes.gd")
const Scene := preload("res://src/systems/world/street_scene.gd")
const Kit := preload("res://src/systems/world/town_buildings.gd")

var demo                                ## town_demo (its player, gear, look, content)
var heights                             ## the Heights node: the rocks' frames are in its space
var cfg: Dictionary = {}                ## StreetScenes.base(): in_m, out_m, max, fps...
var recs: Array = []                    ## every centre's records, each with `home` (its frame in our space)
var scenes: Dictionary = {}             ## record id -> its StreetScene, built
var builds := 0                         ## scenes and people built (tests, probes)
var frees := 0                          ## scenes let go
var _queue: Array = []
var _tick := 0
var _ck: CharacterKit
var _eye_was := Vector3.INF
var _ms_was := 0


func setup(town_demo, heights_node) -> void:
	demo = town_demo
	heights = heights_node
	cfg = Scenes.base()
	name = "StreetScenes"


## A centre's scenes (StreetScenes' records), its rock's frame `rock` (in the
## Heights' space).
func add(records: Array, rock: Transform3D) -> void:
	for s in records:
		s["home"] = rock * (s.xf as Transform3D)
		recs.append(s)


func _home(s: Dictionary) -> Transform3D:
	return heights.to_global_xf(s.home) if heights != null else (s.home as Transform3D)


## How far a scene at frame `xf` (on street `hide`) is for the eye: its
## distance, or hidden_x times it when the eye is on another street (or below
## its floor), where the walls hide it. From 8 m over its floor everything is seen.
func reach(eye: Vector3, xf: Transform3D, hide: Dictionary) -> float:
	var d := eye.distance_to(xf.origin)
	var hx := float(cfg.get("hidden_x", 1.8))
	if hx <= 1.0 or hide.is_empty():
		return d
	var loc := xf.affine_inverse() * eye
	if loc.y > 8.0:
		return d
	if loc.y < -3.0:
		return d * hx
	var a: Vector2 = hide.a
	var ab: Vector2 = (hide.b as Vector2) - a
	var p := Vector2(loc.x, loc.z)
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.01), 0.0, 1.0)
	return d if p.distance_to(a + ab * t) < float(hide.w) * 0.5 + 2.0 else d * hx


func _in_view(at: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam != null and cam.is_position_in_frustum(at)


func _eye() -> Vector3:
	return demo.sight_eye() if demo != null and demo.is_inside_tree() and demo.has_method("sight_eye") else Vector3.INF


func _physics_process(_dt: float) -> void:
	if demo == null or recs.is_empty():
		return
	_use()
	if not _queue.is_empty():
		(_queue.pop_front() as Callable).call()
		return
	_tick += 1
	if _tick % 3 != 0:
		return
	var eye := _eye()
	if eye != Vector3.INF:
		step(eye)


## Wake, see and let go of what is built; then build the nearest one not yet built.
func step(eye: Vector3) -> void:
	if not demo.use_look:
		return
	var out_m := float(cfg.get("out_m", 120.0))
	var move_m := float(cfg.get("move_m", 45.0))
	var people_m := float(cfg.get("people_m", 55.0))
	var let_go := ""
	for id in scenes.keys():
		var sc = scenes[id]
		if not is_instance_valid(sc):
			scenes.erase(id)
			continue
		var xf: Transform3D = (sc as Node3D).global_transform
		if let_go == "" and reach(eye, xf, sc.slot) > out_m:
			let_go = id
			continue
		var d := eye.distance_to(xf.origin)
		if (d < move_m) != bool(sc.awake):
			sc.set_awake(d < move_m)
		sc.set_seen(d < people_m)
		sc.eye = (sc as Node3D).to_local(eye)
	if let_go != "":
		(scenes[let_go] as Node3D).queue_free()
		scenes.erase(let_go)
		frees += 1
	# Never build what you outrun (render rules 11): at a speeder's speed, wait.
	var ms := Time.get_ticks_msec()
	var fast := _eye_was != Vector3.INF and ms > _ms_was and eye.distance_to(_eye_was) / (float(ms - _ms_was) / 1000.0) > float(GameFlow.setting("speeder_prefetch_speed", 20.0))
	_eye_was = eye
	_ms_was = ms
	if fast or scenes.size() >= int(cfg.get("max", 10)):
		return
	var best := {}
	var best_d := float(cfg.get("in_m", 85.0))
	var pop_seen := float(cfg.get("pop_seen_m", 30.0))
	for s in recs:
		if scenes.has(s.id):
			continue
		var xf := _home(s)
		if absf(xf.origin.x - eye.x) > best_d or absf(xf.origin.z - eye.z) > best_d:
			continue                  # (most are far off: a cheap look first)
		var d := reach(eye, xf, s.hide)
		if d >= best_d or (eye.distance_to(xf.origin) < pop_seen and _in_view(xf.origin + xf.basis.y.normalized())):
			continue
		best = s
		best_d = d
	if not best.is_empty():
		build(best)


## A scene's props (one kit, one mesh a material) and what you bump into, now;
## its people one a tick after.
func build(s: Dictionary):
	var sc = Scene.new()
	sc.setup(str(s.kind), {}, s.cfg, heights._mats(), float(cfg.get("fps", 15.0)))
	sc.slot = s.hide
	sc.awake = false                  # (woken by the next step when near)
	add_child(sc)
	sc.global_transform = _home(s)
	var kit := Kit.new(heights._mats(), heights._look())
	sc.spec = Scene.dress(str(s.kind), kit, Transform3D.IDENTITY, Vector2(float(s.w), float(s.d)), int(s.seed))
	kit.flush_merged(sc, Transform3D.IDENTITY)
	var solids: Array = sc.spec.get("solids", [])
	if not solids.is_empty():
		var body := Kit._props_body()
		for b in solids:
			body.add_child(Kit._box_shape(b))
		sc.add_child(body)
	sc.start_fx()
	scenes[s.id] = sc
	builds += 1
	var dd = demo.get("draw_distance")
	if dd != null and is_instance_valid(dd):
		dd.watch("outdoor", [sc])
	var who: Array = s.people
	for i in mini(who.size(), (sc.spec.get("people", []) as Array).size()):
		_queue.append(_person.bind(sc, i, str(who[i])))
	if sc.spec.get("dog") != null:
		_queue.append(_dog.bind(sc))
	return sc


func _person(sc, i: int, soldier: String) -> void:
	if not is_instance_valid(sc):
		return
	if _ck == null:
		_ck = CharacterKit.new(demo._flat_mats(), 0.0)
	sc.add_figure(i, _ck, demo._content().get_soldier(soldier))
	builds += 1


func _dog(sc) -> void:
	if is_instance_valid(sc):
		sc.add_dog()


## The could-haves: by a chai cart, [E] buys a glass of tea (credits for a
## little stamina); by a busker's tin, [E] drops a coin in it. The prompt and
## the price are the kind's `buy` / `tip` numbers.
func _use() -> void:
	if scenes.is_empty():
		return
	var p = demo.get("_player")
	var gear = demo.get("gear")
	if p == null or not is_instance_valid(p) or gear == null or gear.hud == null or bool(p.get("piloting")) or not (gear.focus as Dictionary).is_empty():
		return
	var pos: Vector3 = p.global_position
	for id in scenes:
		var sc = scenes[id]
		if not is_instance_valid(sc) or not sc.awake:
			continue
		var u: Dictionary = sc.use_spot()
		if u.is_empty():
			continue
		var uc: Dictionary = (sc.cfg as Dictionary).get(str(u.what), {})
		var at: Vector3 = (sc as Node3D).to_global(u.at)
		if uc.is_empty() or pos.distance_to(at) > float(uc.get("reach_m", 2.2)) + 1.0 \
				or Vector2(pos.x - at.x, pos.z - at.z).length() > float(uc.get("reach_m", 2.2)):
			continue
		var price := int(uc.get("price", 1))
		gear.hud.set_prompt(str(uc.get("prompt", "[E] %d cr")) % price)
		if not p.locked and InputMap.has_action("interact") and Input.is_action_just_pressed("interact"):
			gear.hud.toast(use_scene(sc, str(u.what)))
		return


## Pay for what `what` is at scene `sc` and get it. What to tell the player.
func use_scene(sc, what: String) -> String:
	var uc: Dictionary = (sc.cfg as Dictionary).get(what, {})
	var price := int(uc.get("price", 1))
	if WorldState.credits < price:
		return str(uc.get("broke", "Not enough credits."))
	WorldState.credits -= price
	if what == "buy" and demo != null:
		var kit = demo.get("player_kit")
		var w = kit.weapons if kit != null and is_instance_valid(kit) else null
		var b = w.combo.blade if w != null and w.combo != null else null
		if b != null:
			b.stamina = minf(float(b.max_stamina), float(b.stamina) + float(uc.get("stamina", 25.0)))
	sc.used(what)
	return str(uc.get("done", ""))
