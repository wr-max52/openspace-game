extends GutTest
## Issue #87: raising a gun to aim, holding it up, lowering it to rest.


func _run(c: WeaponCarry, seconds: float, want: bool) -> void:
	for i in int(seconds * 60.0):
		c.step(1.0 / 60.0, want)


func test_comes_up_fast_before_a_shot() -> void:
	var c := WeaponCarry.new()
	assert_false(c.on_target(), "starts at rest")
	_run(c, 0.25, true)
	assert_true(c.on_target(), "up inside a quarter second")
	assert_almost_eq(c.eased(), 1.0, 0.001)


func test_stays_up_for_a_moment_then_rests() -> void:
	var c := WeaponCarry.new()
	_run(c, 0.5, true)
	_run(c, WeaponCarry.HOLD_S - 0.2, false)
	assert_true(c.on_target(), "held up after the last shot")
	_run(c, 0.2 + WeaponCarry.LOWER_S + 0.1, false)
	assert_almost_eq(c.ready, 0.0, 0.001, "back at rest")


func test_rest_puts_the_grip_in_the_hand() -> void:
	var grip := Vector3(0.0, -0.06, 0.1)
	for kind in ["rifle", "pistol"]:
		var xf := WeaponCarry.rest_xf(kind, grip)
		assert_almost_eq((xf * grip - WeaponCarry.REST[kind][0]).length(), 0.0, 0.0001, kind)


func test_rest_points_the_muzzle_down() -> void:
	for kind in ["rifle", "pistol"]:
		var fwd := WeaponCarry.rest_xf(kind, Vector3.ZERO).basis * Vector3(0, 0, 1)
		assert_lt(fwd.y, -0.3, kind + " muzzle low")
	var rifle := WeaponCarry.rest_xf("rifle", Vector3.ZERO).basis * Vector3(0, 0, 1)
	assert_gt(rifle.x, 0.3, "the rifle lies across the body, muzzle to the left")
	var pistol := WeaponCarry.rest_xf("pistol", Vector3.ZERO).origin
	assert_lt(pistol.x, -0.2, "the pistol hangs by the right side")


func test_rest_grips_are_within_the_arms_reach() -> void:
	# The right shoulder in chest space; the hand only closes on a grip it can reach
	# (PlayerAvatar._seat_hand), and the skin's arm is shorter than the kit's.
	var shoulder := Vector3(-0.22, 0.18, 0.0)
	var reach := CharacterKit.UPPER_ARM + CharacterKit.FOREARM + CharacterKit.HAND_REACH
	for kind in ["rifle", "pistol"]:
		var d := ((WeaponCarry.REST[kind][0] as Vector3) - shoulder).length()
		assert_lt(d, reach - 0.04, kind + " rest grip within the arm's reach")


func test_blend_ends_at_each_pose() -> void:
	var rest := WeaponCarry.rest_xf("rifle", Vector3.ZERO)
	var aim := Transform3D(Basis(), Vector3(0, 0, 0.4))
	assert_true(WeaponCarry.blend(rest, aim, 0.0).is_equal_approx(rest))
	assert_almost_eq((WeaponCarry.blend(rest, aim, 1.0).origin - aim.origin).length(), 0.0, 0.0001)


func test_sprinting_drops_the_gun_at_once() -> void:
	# Issue #133: no hold-up time while sprinting, even with the trigger down.
	var c := WeaponCarry.new()
	_run(c, 0.5, true)
	for i in int((WeaponCarry.LOWER_S + 0.05) * 60.0):
		c.step(1.0 / 60.0, true, true)
	assert_almost_eq(c.ready, 0.0, 0.001, "down within the lower time")
	assert_false(c.on_target())


func test_sprinting_rifle_is_at_port_arms_clear_of_the_legs() -> void:
	# Issue #229: at REST the rifle hung across the thighs and a running leg swung
	# through it. Sprinting, it is up across the chest: muzzle up, the whole gun
	# (stock -0.47 m to muzzle +0.48 m along it) in front of the chest and above the hips.
	var grip := Vector3(0.0, -0.08, -0.11)
	var xf := WeaponCarry.rest_xf("rifle", grip, true)
	assert_almost_eq((xf * grip - WeaponCarry.SPRINT.rifle[0]).length(), 0.0, 0.0001, "grip on target")
	assert_gt((xf.basis * Vector3(0, 0, 1)).y, 0.4, "muzzle up")
	for z in [-0.47, 0.0, 0.48]:
		var p := xf * Vector3(0, 0, z)
		assert_gt(p.y, -0.42, "above the hips at %.2f" % z)
		assert_gt(p.z, 0.08, "in front of the chest at %.2f" % z)
	assert_eq(WeaponCarry.rest_xf("pistol", Vector3.ZERO, true), WeaponCarry.rest_xf("pistol", Vector3.ZERO), "a pistol keeps its rest")


func test_aim_at_points_the_bore_at_the_target_about_the_stock() -> void:
	# Third person: the camera sits off the right shoulder, so the gun turns about its
	# stock (the pivot stays put) until the bore line through the muzzle hits the target.
	var pivot := Vector3(0.0, -0.02, -0.475)
	var muzzle := Vector3(0.0, 0.11, 0.48)
	var xf := Transform3D(Basis(), Vector3(-0.13, 0.17, 0.5))
	var target := Vector3(0.6, 0.9, 12.0)
	var aimed := WeaponCarry.aim_at(xf, pivot, muzzle, target)
	assert_almost_eq((aimed * pivot - xf * pivot).length(), 0.0, 0.0001, "stock stays on the shoulder")
	var m := aimed * muzzle
	assert_lt(aimed.basis.z.angle_to((target - m).normalized()), 0.002, "bore on the target")
	assert_almost_eq(aimed.basis.x.y, 0.0, 0.0001, "no cant")


func test_aim_at_leaves_a_target_behind_or_too_far_off_alone_or_capped() -> void:
	var pivot := Vector3(0, 0, -0.4)
	var muzzle := Vector3(0, 0.1, 0.5)
	var xf := Transform3D(Basis(), Vector3(0, 0, 0.4))
	assert_true(WeaponCarry.aim_at(xf, pivot, muzzle, Vector3(0, 0, -5)).is_equal_approx(xf), "behind: as posed")
	var wide := WeaponCarry.aim_at(xf, pivot, muzzle, Vector3(10, 0, 0.5))
	assert_almost_eq(wide.basis.z.angle_to(Vector3(0, 0, 1)), WeaponCarry.AIM_TURN_MAX, 0.001, "turn capped")
