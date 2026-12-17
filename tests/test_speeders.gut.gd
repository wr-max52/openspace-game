extends GutTest
## Issue #42: speeders and Skrugs. The hover model (rides the ground, launches off
## a ramp, lands with no damage, only gunfire hurts it), Skrugs's card (sells, no
## jobs, knows Oda), and buying one at his stall by the back gate (issue #295: in
## the round port, his yard behind the cantina; more in test_skrugs_yard).

const TownDemo := preload("res://scenes/town_demo.gd")

var cfg: Dictionary


func before_each() -> void:
	WorldState.reset()
	cfg = HoverModel.load_config("speeder")


func after_each() -> void:
	WorldState.reset()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Flat sand at 0, a ramp rising toward -z (2.4 m at its far end) and a wall.
func _ground() -> WorldGround:
	var g := WorldGround.new()
	g.setup({ "terrain": { "extent": 2000.0 } })
	g.add_box("ramp", "solid", Vector3(-3, 0, -40), Vector3(3, 2.4, -30), "-z")
	g.add_box("wall", "solid", Vector3(40, 0, -5), Vector3(42, 4, 5))
	return g


func _model() -> HoverModel:
	var m := HoverModel.new(cfg, _ground())
	m.place(Vector3.ZERO, 0.0)
	return m


func _drive(m: HoverModel, seconds: float, throttle: float, steer: float = 0.0, boost: bool = false) -> Array:
	var ev: Array = []
	for i in int(seconds * 60.0):
		m.set_command(throttle, steer, boost)
		ev.append_array(m.step(1.0 / 60.0))
	return ev


# ---- the hover model ---------------------------------------------------------------

func test_it_hovers_at_its_height() -> void:
	var m := _model()
	_drive(m, 1.0, 0.0)
	assert_almost_eq(m.position.y, float(cfg.hover_height), 0.05)
	assert_false(m.airborne)


func test_it_speeds_up_and_boosts_faster() -> void:
	var m := _model()
	m.yaw = PI * 0.5                 # face -x, away from the ramp and the wall
	_drive(m, 4.0, 1.0)
	assert_almost_eq(m.speed, float(cfg.max_speed), 1.0, "full throttle: top speed")
	_drive(m, 2.0, 1.0, 0.0, true)
	assert_gt(m.speed, float(cfg.max_speed) + 5.0, "boost goes faster")


func test_boost_runs_out_while_held() -> void:
	var m := _model()
	m.yaw = PI * 0.5                 # face -x, away from the ramp and the wall
	_drive(m, float(cfg.get("boost_time", 3.5)) + 0.5, 1.0, 0.0, true)
	var lit := 0
	for i in 600:                    # still held on an empty meter
		m.set_command(1.0, 0.0, true)
		m.step(1.0 / 60.0)
		lit += int(m.boosting())
	assert_eq(lit, 0, "held on an empty meter, boost stays off (it used to flicker on every other step)")
	assert_almost_eq(m.speed, float(cfg.max_speed), 1.0, "back to top speed, not boost speed")
	_drive(m, 1.0, 1.0)
	m.set_command(1.0, 0.0, true)
	m.step(1.0 / 60.0)
	assert_true(m.boosting(), "let go and pressed again, what recharged boosts")


func test_it_launches_off_a_ramp_and_lands_unhurt() -> void:
	var m := _model()
	var ev := _drive(m, 6.0, 1.0)     # straight down -z: up the ramp and off its end
	var types := ev.map(func(e): return str(e.type))
	assert_has(types, "launch", "the ground fell away at the ramp's end")
	assert_has(types, "landed")
	var landed: Dictionary = ev.filter(func(e): return str(e.type) == "landed")[0]
	assert_gt(float(landed.top), 1.5, "real air under it")
	assert_gt(float(landed.air_time), 0.3)
	assert_lt(m.position.z, -42.0, "came down past the ramp")
	assert_eq(m.hp, m.max_hp, "no fall damage")


func test_it_is_light_and_has_no_jump_button() -> void:
	assert_lte(float(cfg.gravity), 10.0, "a light sled: low gravity")
	assert_false(cfg.has("hop_speed"), "no jump button: ramps do the jumping")
	var m := _model()
	var ev := _drive(m, 6.0, 1.0)
	var landed: Array = ev.filter(func(e): return str(e.type) == "landed")
	assert_false(landed.is_empty())
	assert_gt(float(landed[0].air_time), 0.8, "it floats off the ramp")


func test_buildings_stop_it_but_never_hurt_it() -> void:
	var m := _model()
	m.yaw = -PI * 0.5                # face +x, at the wall
	var ev := _drive(m, 3.0, 1.0)
	assert_has(ev.map(func(e): return str(e.type)), "bump")
	assert_lt(m.position.x, 40.0, "stopped short of the wall")
	assert_eq(m.hp, m.max_hp, "no crash damage")


## A road's kerb along z at x = 20, as the skyway's are named.
func _kerbed() -> HoverModel:
	var g := WorldGround.new()
	g.setup({ "terrain": { "extent": 2000.0 } })
	g.add_box("road_s000_kerb_r", "solid", Vector3(20, 0, -400), Vector3(20.4, 0.9, 400))
	var m := HoverModel.new(cfg, g)
	m.place(Vector3(10, 0, 0), 0.0)
	return m


func test_a_glancing_hit_on_a_road_kerb_bounces_off_and_keeps_going() -> void:
	var m := _kerbed()
	m.yaw = -deg_to_rad(15.0)         # down the road, drifting into the kerb
	var ev := _drive(m, 4.0, 1.0)
	var types: Array = ev.map(func(e): return str(e.type))
	assert_has(types, "bounce")
	assert_does_not_have(types, "bump", "never stopped dead")
	assert_gt(m.speed, float(cfg.max_speed) * 0.8, "kept its speed")
	assert_lt(m.position.x, 20.0, "stayed on the road")
	assert_lt(m.position.z, -80.0, "and went on down it")
	assert_eq(m.hp, m.max_hp)


func test_a_hard_hit_on_a_road_kerb_bounces_off_with_most_of_its_speed() -> void:
	var m := _kerbed()
	m.yaw = -deg_to_rad(40.0)
	var ev := _drive(m, 2.5, 1.0)
	var b: Array = ev.filter(func(e): return str(e.type) == "bounce")
	assert_eq(b.size(), 1, "one clean bounce")
	assert_does_not_have(ev.map(func(e): return str(e.type)), "bump")
	assert_gt(float(b[0].speed), 0.0, "still going forward")
	var before := float(b[0].speed) / sqrt(pow(cos(deg_to_rad(40.0)), 2) + pow(float(cfg.kerb_bounce) * sin(deg_to_rad(40.0)), 2))
	assert_gt(float(b[0].speed), before * 0.75, "kept most of its speed")
	assert_lt(m.velocity().x, 0.0, "heading away from the kerb")
	assert_lt(m.velocity().z, 0.0, "and on down the road")
	assert_lt(m.position.x, 20.0)
	assert_eq(m.hp, m.max_hp)


func test_a_square_hit_on_a_road_kerb_rebounds() -> void:
	var m := _kerbed()
	m.yaw = -PI * 0.5
	var ev := _drive(m, 1.5, 1.0)
	var b: Array = ev.filter(func(e): return str(e.type) == "bounce")
	assert_gt(b.size(), 0)
	assert_does_not_have(ev.map(func(e): return str(e.type)), "bump")
	assert_lt(float(b[0].speed), 0.0, "thrown back the way it came")
	assert_lt(m.position.x, 20.0)


## A kerb in its own frame (as the skyway's are), turned 30 degrees: the bounce
## follows its face, not the world's axes.
func test_a_turned_kerb_bounces_off_its_own_face() -> void:
	var g := WorldGround.new()
	g.setup({ "terrain": { "extent": 2000.0 } })
	var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(30.0)), Vector3(20, 0, 0))
	g.add_box("road_s001_kerb_l", "wall", Vector3(-0.2, 0, -400), Vector3(0.2, 0.9, 400), "", true, xf)
	var n := g.hit_normal(Vector3(19.0, 0.5, 0.0), 1.3)
	assert_almost_eq(n.dot(xf.basis * Vector3.LEFT), 1.0, 0.01, "out of its near face")
	var m := HoverModel.new(cfg, g)
	m.place(Vector3(10, 0, 0), 0.0)     # straight down -z: meets the turned kerb at 30 degrees
	var ev := _drive(m, 1.5, 1.0)
	assert_has(ev.map(func(e): return str(e.type)), "bounce")
	assert_does_not_have(ev.map(func(e): return str(e.type)), "bump")
	assert_eq(g.hit(m.position, 1.3), "", "clear of it")


## Two rocks with a 2 m slot between them, narrower than the speeder (its body is
## 2.6 m across), the speeder sitting in it: how it ends up after a Grav Lifter
## hop down between two crag pillars on the Crooked Mile.
func _slot() -> HoverModel:
	var g := WorldGround.new()
	g.setup({ "terrain": { "extent": 2000.0 } })
	g.add_box("rock_l", "solid", Vector3(-6, 0, -10), Vector3(-1, 12, 10))
	g.add_box("rock_r", "solid", Vector3(1, 0, -10), Vector3(6, 12, 10))
	var m := HoverModel.new(cfg, g)
	m.place(Vector3.ZERO, 0.0)
	return m


func test_wedged_in_a_slot_it_hops_out_when_you_drive() -> void:
	var m := _slot()
	var r := float(cfg.body_radius)
	assert_ne(m.ground.hit(m.position, r), "", "the slot is narrower than the speeder: it starts wedged")
	var ev := _drive(m, 0.3, 1.0)
	assert_false(ev.map(func(e): return str(e.type)).has("unwedged"), "not on the first bump")
	ev = _drive(m, 1.0, 1.0)
	var out: Array = ev.filter(func(e): return str(e.type) == "unwedged")
	assert_eq(out.size(), 1, "pushed at for unwedge_s, it hops out")
	assert_eq(m.ground.hit(m.position, r), "", "clear of both rocks")
	assert_almost_eq(m.position.y, float(cfg.hover_height), 0.05, "on the sand at its hover height, not on a rock")
	assert_lt(m.position.distance_to(Vector3(0, float(cfg.hover_height), 0)), float(cfg.unwedge_m), "near where it was")
	m.yaw = PI * 0.5 if m.position.x < 0.0 else -PI * 0.5       # face away from the rocks
	var x0 := m.position.x
	_drive(m, 1.0, 1.0)
	assert_gt(absf(m.position.x - x0), 5.0, "and drives off")


func test_parked_in_a_slot_it_stays_put() -> void:
	var m := _slot()
	var ev := _drive(m, 2.0, 0.0)
	assert_false(ev.map(func(e): return str(e.type)).has("unwedged"), "nobody driving: it does not move itself")
	assert_almost_eq(m.position.x, 0.0, 0.01)


func test_a_wall_ahead_is_only_a_bump() -> void:
	var m := _model()
	m.yaw = -PI * 0.5                # face +x, at the wall
	var ev := _drive(m, 4.0, 1.0)
	var types := ev.map(func(e): return str(e.type))
	assert_has(types, "bump")
	assert_false(types.has("unwedged"), "clear where it sits: no hop through the wall")
	assert_lt(m.position.x, 40.0)


func test_gunfire_hurts_it_and_can_destroy_it() -> void:
	var m := _model()
	assert_false(m.apply_damage(30.0))
	assert_eq(m.hp, m.max_hp - 30)
	while m.alive():
		m.apply_damage(25.0)
	assert_has(m.events.map(func(e): return str(e.type)), "destroyed")


# ---- Skrugs's card -------------------------------------------------------------------

func _skrugs() -> NpcBrain:
	return NpcBrain.new(null, SpeederPost.CARD_PATH)


func test_skrugs_sells_and_offers_odas_jobs() -> void:
	var b := _skrugs()
	assert_eq(b.id(), "skrugs")
	var rules := str(b.builder.rules_message().content)
	assert_string_contains(rules, "offer_speeder")
	assert_string_contains(rules, "offer_job", "Skrugs offers jobs (#188: the same runs as Oda)")
	assert_false(rules.contains("pour_drink"), "no drinks")
	var persona := str(b.builder.persona_message().content)
	assert_string_contains(persona, "100 credits")
	assert_string_contains(persona, "Oda", "he knows the Cantina Owner")
	assert_string_contains(persona, "back gate")


func test_skrugs_offline_still_sells_and_with_no_briefing_sends_you_to_the_board() -> void:
	var b := _skrugs()
	var buy := b.canned_reply("How much for the speeder?")
	assert_eq(str(buy.actions[0].type), "offer_speeder")
	var job := b.canned_reply("Got any jobs for me?")
	assert_true((job.actions as Array).filter(func(a): return str(a.type) == "offer_job").is_empty(),
		"no job in his briefing, so none is offered")


# ---- buying at the stall -----------------------------------------------------------------

func _town() -> Node:
	var t = TownDemo.new()
	t.use_look = false
	t.npc_brains = false
	add_child_autofree(t)
	t._build_bar([ScriptedProvider.new("scripted_test")], "")
	t.speeder_post.attach_host(t.bar)
	return t


func test_the_post_is_by_the_back_gate() -> void:
	var t = _town()
	var post: SpeederPost = t.speeder_post
	var gap: Vector3 = t.town.marker_pos("back_gap")
	var stall := post.world_point("customer")
	assert_lt(Vector2(stall.x, stall.z).length(), 140.0, "issue #295: inside the round port's wall")
	assert_lt(Vector2(stall.x - gap.x, stall.z - gap.z).length(), 45.0, "a short walk from the back gate")
	assert_not_null(post.spot, "Skrugs is someone to talk to")
	assert_true(t.bar.spots.has(post.spot))
	assert_true(post.display.rideable, "his own: ride it and you have stolen it (test_skrugs_wrath)")


func test_buying_a_speeder_at_the_stall() -> void:
	var t = _town()
	var post: SpeederPost = t.speeder_post
	WorldState.credits = 150
	t.bar.start_talk(post.spot)
	post.spot.brain.sale_offered.emit({ "id": "speeder", "name": "speeder", "price": 100 })
	assert_true(t.bar.panel.job_open(), "the price card is up")
	t.bar.panel.answer_card(true)
	assert_eq(WorldState.credits, 50, "100 credits")
	assert_eq(post.speeders.size(), 1, "one speeder")
	assert_eq(WorldState.count("speeders_owned"), 1, "saved as owned")
	var s: SpeederNode = post.speeders[0]
	assert_lt(s.model.position.distance_to(post.line_spot(0)[0]), 1.5, "parked in the row outside the back gate")
	assert_eq(post.spot.brain.rel.mood, "warm", "Skrugs is happy")
	assert_true(WorldState.has_flag("bought_speeder"))
	t.bar.end_talk()


func test_no_money_no_speeder() -> void:
	var t = _town()
	var post: SpeederPost = t.speeder_post
	WorldState.credits = 40
	t.bar.start_talk(post.spot)
	post.spot.brain.sale_offered.emit({ "id": "speeder", "name": "speeder", "price": 100 })
	t.bar.panel.answer_card(true)
	assert_eq(WorldState.credits, 40, "nothing charged")
	assert_eq(post.speeders.size(), 0)
	t.bar.panel.answer_card(false)
	t.bar.end_talk()


# ---- issue #82: the Atlantium Sand-boxer and its paint jobs ---------------------------------

func test_every_paint_job_is_a_model() -> void:
	var look: Dictionary = cfg.look
	assert_eq(str(cfg.label), "Atlantium Sand-boxer")
	for id in ["steel", "remnant", "tide", "crimson"]:
		assert_true(look.paints.has(id), id)
		assert_true(ResourceLoader.exists(str(look.paints[id])), "the %s model is prepped" % id)
	for id in look.sold_paints:
		assert_true(look.paints.has(id), "Skrugs sells a paint that exists: " + str(id))


func test_one_speeder_to_a_customer() -> void:
	var t = _town()
	var post: SpeederPost = t.speeder_post
	WorldState.credits = 1000
	assert_true(post.buy())
	assert_false(post.buy(), "a second is not for sale")
	assert_false(post.buy())
	assert_eq(post.speeders.size(), 1)
	assert_eq(WorldState.count("speeders_owned"), 1)
	assert_eq(WorldState.credits, 900, "charged once")
	assert_eq(post.speeders[0].paint, str(cfg.look.sold_paints[0]))
	assert_eq(post.display.paint, str(cfg.look.display_paint))
	assert_not_null(post.speeders[0].visual.get_node_or_null("Model"), "the Sand-boxer, not the stand-in")


## Issue #627: one of each model; once they own all three he offers none.
func test_he_does_not_offer_a_second() -> void:
	var t = _town()
	var post: SpeederPost = t.speeder_post
	var brain: NpcBrain = post.spot.brain
	var open_ids: Dictionary = brain.builder.briefing({ "sale_open": brain._sale_open() }, brain.rel, [], []).ids
	assert_eq(str(open_ids.sale.get("id", "")), "speeder", "none owned: on sale")
	WorldState.credits = 1800
	post.buy("speeder")
	post.buy("racer")
	post.buy("hauler")
	assert_false(brain._sale_open())
	var b: Dictionary = brain.builder.briefing({ "sale_open": brain._sale_open() }, brain.rel, [], [])
	assert_true(b.ids.sale.is_empty(), "an offer_speeder is dropped")
	assert_string_contains(str(b.message.content), "ALREADY OWN ONE OF EACH")
	var said := brain.canned_reply("How much for the speeder?")
	assert_true((said.actions as Array).is_empty(), "no AI: no offer either")
	assert_eq(str(said.say), str(brain.card.canned.one_only[0]))
	# Even an offer that gets through sells nothing.
	t.bar.start_talk(post.spot)
	brain.sale_offered.emit({ "id": "speeder", "name": "speeder", "price": 100 })
	t.bar.panel.answer_card(true)
	assert_eq(WorldState.credits, 1000)
	assert_eq(post.speeders.size(), 3)
	t.bar.end_talk()


func test_an_old_save_keeps_its_first_speeder() -> void:
	WorldState.counters["speeders_owned"] = 3
	WorldState.speeder_fits = [SpeederUpgrades.new_fit("tide"), SpeederUpgrades.new_fit("steel"), SpeederUpgrades.new_fit("crimson")]
	WorldState.speeder_fits[0].parts = ["engine_1"]
	var t = _town()
	var post: SpeederPost = t.speeder_post
	assert_eq(post.speeders.size(), 1, "the rest are gone")
	assert_eq(WorldState.count("speeders_owned"), 1)
	assert_eq(WorldState.speeder_fits.size(), 1)
	assert_eq(post.speeders[0].paint, "tide", "the first one, as it was")
	assert_eq(WorldState.speeder_fits[0].parts, ["engine_1"])


## Issue #617: speeders won on pink slips (or kept after a chase) are not his to
## limit: a save keeps them as well as one bought of each model, up to owned_cap.
func test_won_speeders_are_kept_past_the_one_of_each_rule() -> void:
	var fits: Array = [SpeederUpgrades.new_fit("tide"), SpeederUpgrades.new_fit("steel")]
	for p in ["crimson", "remnant", "tide", "steel", "crimson"]:
		var f := SpeederUpgrades.new_fit(p)
		f["won"] = true
		fits.append(f)
	WorldState.counters["speeders_owned"] = fits.size()
	WorldState.speeder_fits = fits
	var t = _town()
	var post: SpeederPost = t.speeder_post
	var cap := post.owned_cap()
	assert_eq(post.speeders.size(), cap, "one bought, the won ones, up to the cap")
	assert_eq(str(WorldState.speeder_fits[0].paint), "tide", "the first bought one")
	assert_eq(WorldState.speeder_fits.filter(func(f): return not bool(f.get("won", false))).size(), 1, "only one bought Sand-boxer")


func test_the_remnant_parks_a_black_and_red_one_outside_the_front_gate() -> void:
	var t = _town()
	assert_eq(t.gate_speeders.size(), 1)
	var s: SpeederNode = t.gate_speeders[0]
	assert_eq(s.paint, "remnant")
	assert_true(s.rideable, "issue #613: the Remnant's, and yours if you steal it")
	var gate: Vector3 = t.town.marker_pos("gate")
	assert_gt(s.model.position.x, gate.x + 2.0, "outside the wall")
	assert_gt(absf(s.model.position.z), 7.0, "off the gate lane")
	assert_lt(s.model.position.distance_to(gate), 16.0, "right by the gate")


func test_its_hitbox_is_the_shape_of_the_sand_boxer() -> void:
	var t = _town()
	var s: SpeederNode = t.gate_speeders[0]
	var shape: Shape3D = (s.hull.get_node("Shape") as CollisionShape3D).shape
	assert_true(shape is ConvexPolygonShape3D, "the model's own shape, not a box")
	var box := AABB(shape.points[0], Vector3.ZERO)
	for p in shape.points:
		box = box.expand(p)
	assert_almost_eq(box.size.x, 2.7, 0.25, "as wide as the model")
	assert_lt(box.position.z, -2.7, "reaches the blaster tips")
	await wait_physics_frames(2)
	var space: PhysicsDirectSpaceState3D = s.get_world_3d().direct_space_state
	var at: Vector3 = s.model.position
	var fwd: Vector3 = s.model.forward()
	var right: Vector3 = fwd.cross(Vector3.UP)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + right * 8.0, at - right * 8.0))
	assert_eq(hit.get("collider"), s.hull, "a bolt across the middle hits the hull")
	var cabin := at + Vector3(0, 0.9, 0)      # the cabin: above the old 1 m box, inside the model
	hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(cabin + right * 8.0, cabin - right * 8.0))
	assert_eq(hit.get("collider"), s.hull, "a bolt through the cabin hits")
	var over := at + Vector3(0, 1.6, 0)       # just over the roof
	hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(over + right * 8.0, over - right * 8.0))
	assert_ne(hit.get("collider"), s.hull, "a bolt over the roof misses")


func test_ride_it_and_get_off() -> void:
	var t = _town()
	var post: SpeederPost = t.speeder_post
	WorldState.credits = 100
	post.buy()
	var s: SpeederNode = post.speeders[0]
	# It waits in the row outside the back gate; ride it on open sand,
	# out past the back gate, nose to the desert.
	var gap: Vector3 = t.town.marker_pos("back_gap")
	var out := Vector3(gap.x, 0, gap.z).normalized()
	s.place(gap + out * 20.0, atan2(-out.x, -out.z))
	var p = t._player
	p.global_position = s.model.position + Vector3(1.5, -1.0, 0)
	assert_true(s.can_mount(), "close enough to climb on")
	assert_true(s.mount())
	assert_true(p.piloting, "the player is aboard")
	var start := s.model.position
	s.set_external_command({ "throttle": 1.0 })
	for i in 150:
		s._physics_process(1.0 / 60.0)
	assert_gt(s.model.position.distance_to(start), 35.0, "it goes (2.5 s from a standstill)")
	s.set_external_command({ "throttle": 0.0 })
	for i in 120:
		s._physics_process(1.0 / 60.0)
	assert_true(s.dismount())
	assert_false(p.piloting)
	assert_true(p.visible)
	assert_lt(p.global_position.distance_to(s.model.position), 5.0, "stepped off beside it")


func test_space_fires_both_lasers_at_once() -> void:
	var t = _town()
	var post: SpeederPost = t.speeder_post
	WorldState.credits = 100
	post.buy()
	var s: SpeederNode = post.speeders[0]
	await wait_frames(1)
	var p = t._player
	p.global_position = s.model.position + Vector3(1.5, -1.0, 0)
	assert_true(s.mount())
	var bolts_before := t.get_tree().get_nodes_in_group("bolts").size()
	s.set_external_command({ "fire": true })
	s._physics_process(1.0 / 60.0)
	assert_eq(s.gun.shots_fired, 2, "one pull, two bolts")
	assert_eq(t.get_tree().get_nodes_in_group("bolts").size() - bolts_before, 2, "left and right")
	s.dismount()


func test_a_bolt_on_the_hull_damages_it() -> void:
	var t = _town()
	var post: SpeederPost = t.speeder_post
	WorldState.credits = 100
	post.buy()
	var s: SpeederNode = post.speeders[0]
	await wait_frames(1)
	# What bolt.gd does with whatever it hit: the hull's parent takes the damage.
	var target: Object = s.hull
	if target.has_method("apply_damage"):
		target.apply_damage(40.0)
	elif target.get_parent().has_method("apply_damage"):
		target.get_parent().apply_damage(40.0)
	assert_eq(s.model.hp, s.model.max_hp - 40)
	s.apply_damage(9999.0)
	await wait_frames(2)
	assert_eq(post.speeders.size(), 0, "burned out")
	assert_eq(WorldState.count("speeders_owned"), 0, "and no longer owned")


## Issue #64: the speeder's lasers kill what they hit (a trooper standing in front of it).
func test_lasers_kill_an_enemy() -> void:
	var t = _town()
	var post: SpeederPost = t.speeder_post
	WorldState.credits = 100
	post.buy()
	var s: SpeederNode = post.speeders[0]
	await wait_frames(1)
	var p = t._player
	p.global_position = s.model.position + Vector3(1.5, -1.0, 0)
	assert_true(s.mount())
	var ahead: Vector3 = s.model.position + s.model.forward() * 14.0
	ahead.y = t.terrain.height_at(ahead.x, ahead.z) if t.terrain != null else s.model.position.y
	var g: NpcBody = t.make_soldier("gate_guard", ahead, 0.0, "probe", "npc:test/probe")
	g.nav = null
	await wait_physics_frames(3)
	s.set_external_command({ "fire": true })
	for i in 240:
		await wait_physics_frames(1)
		if g.dead:
			break
	assert_gt(g.hits_taken, 0, "the bolts hit them")
	assert_true(g.dead, "and kill them")
	s.set_external_command({})
	s.dismount()
