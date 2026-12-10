extends SceneTree
## Issue #981 trace (headless, the real town scene on the tide world): the tide
## world's beast is a sea serpent (BUILT_*: kind serpent, the worm's body, no
## legs, out on the open sea). Swimming, its head rides swim_depth_m under the
## still sea (SWIM_*). A leap takes its head leap_height_m over the sea and back
## under, breaking the surface twice, and every segment follows through the same
## high point (LEAP_*). Over three minutes of wandering it never swims inside a
## pad's calm zone or near the town, and leaps on its own (ROAM_*). A speeder at a
## leap's landing point is dismounted and its rider dies with the tide's line, and
## wakes by the landing bay (KILL_*). Hurt, it chases and leaps soon (CHASE_*).
## Killed, it rolls belly up and floats at the surface, and the flag is set (DEAD_*).
## The locals and the AI characters know it by name (KNOWN_*).
## Writes test_results/serpent_trace.txt for tests/test_serpent_trace.gut.gd.
##
## Run: godot --headless --fixed-fps 60 --path . -s res://scenes/serpent_trace.gd

const OUT := "res://test_results/serpent_trace.txt"
const DT := 1.0 / 60.0

var demo
var player
var beast   ## PlanetBeast (untyped: the scene's classes need the autoloads)
var lines := PackedStringArray()


func _initialize() -> void:
	WorldState.reset()
	GameFlow.reset()
	GameFlow.dogfight_override = false
	GameFlow.change_scene = func(_p: String) -> void: pass
	_run()


func out(k: String, v) -> void:
	lines.append("%s=%s" % [k, str(v)])
	print("  ", k, "=", v)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func _put_player(at: Vector3) -> void:
	player.global_position = at
	player.velocity = Vector3.ZERO
	if "controller" in player and player.controller != null:
		player.controller.velocity = Vector3.ZERO
		player.controller.body_pos = at


func _alt(sp, p: Vector3) -> float:
	return (p - sp.center).length() - sp.radius - sp.sea_level()


func _run() -> void:
	await frames(2)
	WorldState.system = "red_reach"
	GameFlow.planet_id = "port_tide"
	GameFlow.arrival = {}
	demo = load("res://scenes/town_demo.gd").new()
	demo.use_look = false
	demo.npc_brains = false
	get_root().add_child(demo)
	for i in 4000:
		if demo.terrain != null and demo.platform != null and demo.sea_loaner != null and demo.beast != null:
			break
		await physics_frame
	player = demo._player
	beast = demo.beast
	await frames(10)
	out("PLACE", str(demo.planet.get("id", "")))
	out("BUILT", beast != null)
	if beast == null:
		_write()
		return
	var sp = demo.terrain.sphere
	var cfg: Dictionary = beast.cfg
	out("BUILT_KIND", str(cfg.get("kind", "")))
	out("BUILT_IS_SERPENT", beast.is_serpent())
	out("BUILT_NAME", beast.beast_name)
	out("BUILT_SEGMENTS", beast.segments.size())
	out("BUILT_LEGS", beast.leg_count())
	out("BUILT_TEETH", beast.tooth_count())
	var town: Vector3 = demo.town.spawn_pos()
	out("BUILT_HOME_FROM_TOWN_M", int(beast.home.distance_to(town)))
	out("BUILT_HOME_OPEN_SEA", sp.open_water(beast.home))
	out("BUILT_HOME_PAD_GAP_M", int(sp.pad_gap(beast.home)))

	# ---------------------------------------------------------------- known of
	var lore: Array = PlanetBeast.lore(demo.planet, "port")
	out("KNOWN_LORE_LINES", lore.size())
	out("KNOWN_LORE_NAMES_IT", lore.any(func(l): return str(l).contains(beast.beast_name)))
	out("KNOWN_BRIEF_NAMES_IT", PlanetBeast.brief(demo.planet).contains(beast.beast_name))

	# ---------------------------------------------------------------- it swims
	beast._leap_left = 999.0
	var p0: Vector3 = beast.global_position
	await frames(60 * 4)
	var deep := float(cfg.get("swim_depth_m", 3.0))
	out("SWIM_DEPTH_M", deep)
	out("SWIM_HEAD_ALT_M", snappedf(_alt(sp, beast.global_position), 0.01))
	out("SWIM_AT_DEPTH", absf(_alt(sp, beast.global_position) + deep) < 0.05)
	out("SWIM_MOVED", beast.global_position.distance_to(p0) > 2.0)
	var under := true
	for s in beast.segments:
		if _alt(sp, s.node.global_position) > 0.0:
			under = false
	out("SWIM_BODY_UNDER", under)
	out("SWIM_NO_SPLASH", beast.splashes == 0)

	# ---------------------------------------------------------------- it leaps
	var high := float(cfg.get("leap_height_m", 12.0))
	out("LEAP_STARTED", beast.leap_now())
	var peak := -INF
	var apex := Vector3.ZERO
	var n: int = beast.segments.size()
	var near := []
	near.resize(n)
	near.fill(INF)
	var seg_peak := []
	seg_peak.resize(n)
	seg_peak.fill(-INF)
	var back_under := false
	var leap_frames := 0
	for i in 60 * 90:
		await physics_frame
		var a := _alt(sp, beast.global_position)
		if beast.leaping():
			leap_frames += 1
			if a > peak:
				peak = a
				apex = beast.global_position
		elif not back_under:
			back_under = absf(a + deep) < 0.05
			beast._leap_left = 999.0           # one leap: now watch the body follow
		if back_under:
			for j in n:
				var sp_j: Vector3 = beast.segments[j].node.global_position
				near[j] = minf(near[j], sp_j.distance_to(apex))
				seg_peak[j] = maxf(seg_peak[j], _alt(sp, sp_j))
			if _alt(sp, beast.segments[n - 1].node.global_position) < -deep * 0.5 and float(seg_peak[n - 1]) > 0.0:
				break
		else:
			for j in n:
				var sp_j: Vector3 = beast.segments[j].node.global_position
				near[j] = minf(near[j], sp_j.distance_to(apex)) if peak > high * 0.99 else near[j]
				seg_peak[j] = maxf(seg_peak[j], _alt(sp, sp_j))
	out("LEAP_HEIGHT_M", high)
	out("LEAP_PEAK_M", snappedf(peak, 0.01))
	out("LEAP_SECONDS", snappedf(leap_frames * DT, 0.1))
	out("LEAP_BACK_UNDER", back_under)
	out("LEAP_SPLASHES", beast.splashes)
	var worst := 0.0
	var low := INF
	for j in n:
		worst = maxf(worst, float(near[j]))
		low = minf(low, float(seg_peak[j]))
	out("LEAP_SEG_MISS_M", snappedf(worst, 0.01))
	out("LEAP_SEG_LOWEST_PEAK_M", snappedf(low, 0.01))
	out("LEAP_TAIL_BACK_UNDER", _alt(sp, beast.segments[n - 1].node.global_position) < 0.0)

	# ---------------------------------------------------------------- it keeps to the open sea
	# Three minutes of its own wandering, a step at a time (no posing): never in a
	# pad's calm zone, never by the town, and it leaps of its own accord.
	beast.set_physics_process(false)
	beast._leap_left = 3.0
	var l0: int = beast.leaps
	var min_gap := INF
	var min_town := INF
	var in_calm := 0
	var zone: float = sp.wave_calm_near + sp.wave_calm
	for i in 60 * 180:
		beast._wander(DT)
		var g: Vector3 = beast._ground_at(beast.global_position)
		var gap: float = sp.pad_gap(g)
		min_gap = minf(min_gap, gap)
		min_town = minf(min_town, g.distance_to(town))
		if gap < zone:
			in_calm += 1
	out("ROAM_CALM_ZONE_M", zone)
	out("ROAM_MIN_PAD_GAP_M", int(min_gap))
	out("ROAM_MIN_TOWN_M", int(min_town))
	out("ROAM_TICKS_IN_CALM", in_calm)
	out("ROAM_LEAPS", beast.leaps - l0)
	out("ROAM_FROM_HOME_M", int(beast._ground_at(beast.global_position).distance_to(beast.home)))
	# Let any leap it is in finish, then hold it swimming.
	for i in 60 * 20:
		if not beast.leaping():
			break
		beast._wander(DT)
	beast._leap_left = 999.0
	beast._pose()
	beast.set_physics_process(true)
	await frames(5)

	# ---------------------------------------------------------------- a speeder under a leap
	var loaner = demo.sea_loaner
	var lp: Vector3 = loaner.model.position
	_put_player(lp + Vector3(-2.0, 0.6, 1.5))
	await frames(5)
	out("KILL_MOUNTED", loaner.mount())
	var length := float(cfg.get("leap_len_m", 55.0))
	var head: Vector3 = beast._ground_at(beast.global_position)
	var land: Vector3 = beast._ground_at(head + beast.heading * length)
	out("KILL_LEAP_STARTED", beast.leap_now())
	var k0: int = beast.kills
	var died := false
	for i in 60 * 15:
		loaner.model.position = land + beast._up(land) * 1.0      # held on the water where it comes down
		loaner.model.speed = 0.0
		loaner.model.vy = 0.0
		await physics_frame
		if player.is_downed:
			died = true
			break
	out("KILL_DIED", died)
	out("KILL_COUNT", beast.kills - k0)
	out("KILL_DISMOUNTED", not bool(player.get("piloting")))
	out("KILL_LINE", beast.line("killed"))
	out("KILL_LINE_IS_TIDES", beast.line("killed") == str(demo.planet.beast.lines.killed).replace("{name}", beast.beast_name))
	var woke := false
	for i in 60 * 12:
		await physics_frame
		if not player.is_downed:
			woke = true
			break
	out("KILL_WOKE", woke)
	out("KILL_WOKE_FROM_BAY_M", int(player.global_position.distance_to(town)))
	out("KILL_WOKE_LINE", beast.line("woke"))
	await frames(60 * 4)      # out of the revive grace

	# ---------------------------------------------------------------- hurt: it chases, and leaps soon
	beast._leap_left = 999.0
	beast.apply_damage_from(12.0, player)
	out("CHASE_STARTED", beast.chasing)
	out("CHASE_LEAP_WITHIN_S", snappedf(beast._leap_left, 0.1))
	beast._calm()

	# ---------------------------------------------------------------- dead, it floats
	var hits := 0
	while not beast.dead and hits < 200:
		beast.apply_damage_from(24.0, player)
		hits += 1
	out("DEAD", beast.dead)
	await frames(60 * 4)
	var u: Vector3 = beast._up(beast.global_position)
	var dir: Vector3 = (beast.global_position - sp.center).normalized()
	var surf: float = sp.swell(dir)
	out("DEAD_HEAD_OVER_WATER_M", snappedf(_alt(sp, beast.global_position) - surf, 0.01))
	out("DEAD_HEAD_AFLOAT", absf(_alt(sp, beast.global_position) - surf) < beast.radius)
	var afloat := true
	for s in beast.segments:
		var sd: Vector3 = (s.node.global_position - sp.center).normalized()
		if absf(_alt(sp, s.node.global_position) - sp.swell(sd)) > float(s.r):
			afloat = false
	out("DEAD_BODY_AFLOAT", afloat)
	out("DEAD_BELLY_UP", beast._ball.global_basis.y.dot(u) < -0.9)
	out("DEAD_SLAIN_FLAG", PlanetBeast.is_slain(str(demo.planet.id)))
	out("DEAD_NOT_REBUILT", not PlanetBeast.lives_on(demo.planet))
	out("DEAD_LORE_CHANGED", PlanetBeast.lore(demo.planet, "port") != lore and not PlanetBeast.lore(demo.planet).is_empty())
	_write()


func _write() -> void:
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	if f == null:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://test_results"))
		f = FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	f.close()
	print("SERPENTTRACE wrote ", OUT, " (", lines.size(), " lines)")
	quit()
