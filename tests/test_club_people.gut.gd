extends GutTest
## Issue #261: the clubs' people. The band's loops keep their hands on their
## instruments and loop cleanly, the port's band and crowd are in the town data,
## the crowd shares the locals' brain, and Oda changes the vibe for free (only
## to a mood the band plays).

const TownLayout := preload("res://src/systems/world/town_layout.gd")
const CoreContent := preload("res://src/systems/dataload/core_content.gd")


func test_every_loop_poses_every_joint_and_loops_cleanly() -> void:
	for kind in ClubMoves.KINDS:
		var a := ClubMoves.pose(kind, 0.0, 100.0)
		var b := ClubMoves.pose(kind, ClubMoves.LOOP_S * 3.0, 100.0)
		for n in BodyAnimator.JOINTS:
			assert_true(a.joints.has(n), "%s poses %s" % [kind, n])
			assert_almost_eq((a.joints[n] as Vector3).distance_to(b.joints[n]), 0.0, 0.5, "%s loops at %s" % [kind, n])


func test_hands_stay_on_the_instruments() -> void:
	# Through a whole set: wherever a hand reaches, it is near the desk, the kit
	# or the bass neck / body (within a stroke's lift), never off in the room.
	for kind in ClubMoves.KINDS:
		var t := 0.0
		while t < ClubMoves.LOOP_S:
			var p := ClubMoves.pose(kind, t, 100.0)
			for side in ["l", "r"]:
				if float(p.reach[side]) < 0.99 or p.hands[side] == null:
					continue
				var h: Vector3 = p.hands[side]
				assert_between(h.z, -0.2, 0.75, "%s %s hand in front at %.1fs" % [kind, side, t])
				assert_between(h.y, 0.8, 1.75, "%s %s hand at playing height at %.1fs" % [kind, side, t])
			t += 0.25


func test_the_sip_comes_back_to_the_hold() -> void:
	var start := ClubMoves.sip_pose(0.0)
	var end := ClubMoves.sip_pose(1.0)
	assert_almost_eq((start.r_elbow as Vector3).distance_to(ClubMoves.HOLD.r_elbow), 0.0, 0.01)
	assert_almost_eq((end.r_elbow as Vector3).distance_to(ClubMoves.HOLD.r_elbow), 0.0, 0.01)
	assert_lt(float((ClubMoves.sip_pose(0.5).r_elbow as Vector3).x), -120.0, "the bottle is up at the mouth halfway")


func test_the_port_has_a_band_of_three_and_a_crowd() -> void:
	# c58aad0 turned the port's location file into town layouts: load the town the
	# port builds (issue #545).
	var t = TownLayout.new()
	assert_true(t.load_town("port_town"))
	assert_eq(t.validate(), [], "the port's layout still validates")
	var cc = CoreContent.new()
	cc.load_from()
	var band := []
	var crowd := []
	for m in t.markers():
		var s: Dictionary = cc.get_soldier(str(m.get("soldier", "")))
		if bool(s.get("band", false)):
			band.append(str(s.get("perform", "")))
			assert_true(m.has("prop"), "%s has an instrument" % m.id)
		elif bool(s.get("drinks", false)):
			crowd.append(m)
			assert_eq(str(s.faction), "locals", "the crowd shares the town's brain")
			assert_false(bool(s.get("ambient", false)), "the crowd fights back")
	band.sort()
	assert_eq(band, ["bass", "dj", "drum"])
	assert_gte(crowd.size(), 6)
	assert_gte(crowd.filter(func(m): return m.has("patrol")).size(), 2, "some walk, some stand")
	assert_eq(str(t.data.get("club", {}).get("style", "")), "jazz")


## Issue #1228: four club dancers in the band's black and brass, each on the top
## of her own podium, in both of the port's layouts; nobody new in the band; and
## the walk to the bar is the one it was.
func test_four_dancers_stand_on_the_podiums() -> void:
	var cc = CoreContent.new()
	cc.load_from()
	for layout in ["port_round", "port_square"]:
		var t = TownLayout.new()
		assert_true(t.load_town("port_town", layout))
		assert_eq(t.validate(), [], "%s still validates" % layout)
		var podiums := []
		for b in t.boxes():
			if bool(b.get("podium", false)):
				podiums.append(b)
				assert_true(bool(b.get("standable", false)), "%s holds a dancer up" % b.id)
		assert_eq(podiums.size(), 4, "%s has four podiums" % layout)
		var stage: Dictionary = t.get_box("cantina_stage")
		var sc := Vector2((float(stage.min[0]) + float(stage.max[0])) * 0.5, (float(stage.min[2]) + float(stage.max[2])) * 0.5)
		var taken := {}
		var dancers := 0
		for m in t.markers():
			if str(m.get("soldier", "")) != "dancer_home":
				continue
			dancers += 1
			var s: Dictionary = cc.get_soldier("dancer_home")
			assert_true(bool(s.get("ambient", false)), "a dancer, not a fighter")
			assert_false(bool(s.get("band", false)), "nobody is added to the band")
			var p: Vector3 = t.marker_pos(str(m.id))
			var on := ""
			for b in podiums:
				var c := Vector2((float(b.min[0]) + float(b.max[0])) * 0.5, (float(b.min[2]) + float(b.max[2])) * 0.5)
				var r := (float(b.max[0]) - float(b.min[0])) * 0.5
				if Vector2(p.x, p.z).distance_to(c) < r * 0.5 and is_equal_approx(p.y, float(b.max[1])):
					on = str(b.id)
					assert_gt(c.distance_to(sc), (float(stage.max[0]) - float(stage.min[0])) * 0.5 + r + 1.0, "%s stands clear of the stage" % b.id)
			assert_ne(on, "", "%s stands on a podium's top" % m.id)
			assert_false(taken.has(on), "%s has %s to herself" % [m.id, on])
			taken[on] = true
		assert_eq(dancers, 4, "%s has four dancers" % layout)
	var round = TownLayout.new()
	round.load_town("port_town", "port_round")
	for r in round.routes():
		if str(r.id) == "spawn_to_cantina":
			var pts: Array = r.points
			assert_eq(pts.slice(pts.size() - 5), [[-83.0, 0.0], [-88.0, 0.0], [-88.0, -6.0], [-102.0, -6.0], [-103.5, 0.0]], "the way in to the bar is unchanged")


## PR 1235: three to five party-goers fill the club's empty floor in both layouts:
## the club's own patrons moving to the band's beat where they stand, off the
## stage and the podiums, out of the seats the other patrons use and clear of
## the walks to the bar.
func test_party_goers_fill_the_empty_floor() -> void:
	var cc = CoreContent.new()
	cc.load_from()
	for layout in ["port_round", "port_square"]:
		var t = TownLayout.new()
		assert_true(t.load_town("port_town", layout))
		var party := []
		var others := []
		for m in t.markers():
			if str(m.id).begins_with("club_party_"):
				party.append(m)
			elif m.has("soldier") and not m.has("patrol"):
				others.append(m)
		assert_between(party.size(), 3, 5, "%s has three to five party-goers" % layout)
		var blocks := []
		for b in t.boxes():
			if bool(b.get("podium", false)) or str(b.id) in ["cantina_stage", "bar_counter", "fixer_table"] or str(b.id).begins_with("cantina_table_"):
				blocks.append(b)
		for m in party:
			assert_eq(str(m.soldier), "local_patron", "%s is one of the club's own patrons" % m.id)
			assert_gt(float(m.get("profile", {}).get("groove", 0.0)), 0.0, "%s dances" % m.id)
			assert_false(m.has("patrol"), "%s dances on the spot" % m.id)
			var p3: Vector3 = t.marker_pos(str(m.id))
			var p := Vector2(p3.x, p3.z)
			assert_eq(p3.y, 0.0, "%s is on the floor" % m.id)
			for b in blocks:
				var near := Vector2(clampf(p.x, float(b.min[0]), float(b.max[0])), clampf(p.y, float(b.min[2]), float(b.max[2])))
				assert_gt(p.distance_to(near), 1.0, "%s is clear of %s" % [m.id, b.id])
			for o in others:
				var q: Vector3 = t.marker_pos(str(o.id))
				assert_gt(p.distance_to(Vector2(q.x, q.z)), 1.2, "%s is not in %s's spot" % [m.id, o.id])
			for o in party:
				if o != m:
					var q2: Vector3 = t.marker_pos(str(o.id))
					assert_gt(p.distance_to(Vector2(q2.x, q2.z)), 1.0, "%s and %s have room" % [m.id, o.id])
			for r in t.routes():
				if not (str(r.id).ends_with("_to_cantina") or str(r.id).begins_with("cantina_to_") or str(r.id).begins_with("club_stroll_")):
					continue
				var pts: Array = r.points
				for i in pts.size() - 1:
					var a := Vector2(float(pts[i][0]), float(pts[i][1]))
					var c := Vector2(float(pts[i + 1][0]), float(pts[i + 1][1]))
					assert_gt(p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, c)), 1.5, "%s leaves %s clear" % [m.id, r.id])


func test_oda_changes_the_vibe_for_free_only_to_a_real_mood() -> void:
	var briefing := { "allowed": ["club_vibe"], "moods": ["chill", "hard"] }
	var v := ActionValidator.validate([{ "type": "club_vibe", "mood": "Hard" }], briefing, {})
	assert_eq(v.kept.size(), 1)
	assert_eq(str(v.kept[0].mood), "hard")
	assert_false(v.kept[0].has("price"), "no charge")
	v = ActionValidator.validate([{ "type": "club_vibe", "mood": "polka" }], briefing, {})
	assert_eq(v.kept.size(), 0, "not a mood the band plays")


func test_her_card_has_the_action_and_offline_she_reads_the_request() -> void:
	var card: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/core/npcs/cantina_owner_card.json"))
	assert_true((card.actions as Array).has("club_vibe"))
	var moods: Array = JSON.parse_string(FileAccess.get_file_as_string("res://content/look/sound.json")).club.moods
	for mood in card.vibe_words:
		assert_true(moods.has(mood), "%s is a club mood" % mood)
	var brain := NpcBrain.new()
	brain.card = card
	assert_eq(brain.vibe_mood("play something harder"), "hard")
	assert_eq(brain.vibe_mood("slow it down a bit"), "chill")
