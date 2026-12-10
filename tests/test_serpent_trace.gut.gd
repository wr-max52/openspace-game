extends GutTest
## Issue #981: the tide world's sea serpent, from the headless trace
## (scenes/serpent_trace.gd, the real town scene on the tide world): the beast is
## built as kind serpent out on the open sea; swimming, its head is swim_depth_m
## under the still sea; a leap takes it leap_height_m over the sea and back under
## with every segment through the same high point; it never swims inside a pad's
## calm zone or near the town; a speeder at a leap's landing point is dismounted
## and its rider dies with the tide's line and wakes by the landing bay; hurt, it
## leaps soon; killed, it floats belly up and the slain flag is set.

const Reader := preload("res://tests/trace_reader.gd")
var t: Dictionary


func before_all() -> void:
	t = Reader.read("res://test_results/serpent_trace.txt")


func _n(k: String) -> float:
	return float(t.get(k, "-1"))


func _true(k: String, msg := "") -> void:
	assert_eq(t.get(k, "missing"), "true", k + (": " + msg if msg != "" else ""))


func test_trace_exists() -> void:
	assert_false(t.is_empty(), "run scenes/serpent_trace.gd first (test_all.sh does)")


func test_the_tide_world_builds_a_serpent() -> void:
	assert_eq(t.get("PLACE"), "port_tide")
	_true("BUILT")
	assert_eq(t.get("BUILT_KIND"), "serpent")
	_true("BUILT_IS_SERPENT")
	assert_ne(t.get("BUILT_NAME", ""), "", "it has a name")
	assert_gte(int(_n("BUILT_SEGMENTS")), 28, "longer than the worm")
	assert_eq(int(_n("BUILT_LEGS")), 0, "no legs")
	assert_gt(int(_n("BUILT_TEETH")), 10, "the worm's rings of teeth")
	_true("BUILT_HOME_OPEN_SEA", "its home is clear of every pad")
	assert_gt(_n("BUILT_HOME_FROM_TOWN_M"), 600.0, "well clear of the town")


func test_swims_under_the_still_sea() -> void:
	_true("SWIM_AT_DEPTH", "head at swim_depth_m under the still sea")
	assert_almost_eq(_n("SWIM_HEAD_ALT_M"), -_n("SWIM_DEPTH_M"), 0.05)
	_true("SWIM_MOVED")
	_true("SWIM_BODY_UNDER")
	_true("SWIM_NO_SPLASH")


func test_leaps_out_and_back_in() -> void:
	_true("LEAP_STARTED")
	assert_almost_eq(_n("LEAP_PEAK_M"), _n("LEAP_HEIGHT_M"), 0.5, "its head about leap_height_m over the sea")
	_true("LEAP_BACK_UNDER", "and back under within the leap")
	assert_eq(int(_n("LEAP_SPLASHES")), 2, "it breaks the surface going up and coming down")
	assert_lt(_n("LEAP_SEG_MISS_M"), 2.0, "every segment passes through the head's high point")
	assert_gt(_n("LEAP_SEG_LOWEST_PEAK_M"), _n("LEAP_HEIGHT_M") - 2.0, "the tail arches as high as the head")
	_true("LEAP_TAIL_BACK_UNDER", "tail last")


func test_never_near_a_pad() -> void:
	assert_eq(int(_n("ROAM_TICKS_IN_CALM")), 0, "never inside a pad's calm zone")
	assert_gte(_n("ROAM_MIN_PAD_GAP_M"), _n("ROAM_CALM_ZONE_M"))
	assert_gt(_n("ROAM_MIN_TOWN_M"), 200.0, "never near the town")
	assert_gt(int(_n("ROAM_LEAPS")), 0, "it leaps of its own accord")


func test_a_leap_onto_a_speeder_kills() -> void:
	_true("KILL_MOUNTED")
	_true("KILL_LEAP_STARTED")
	_true("KILL_DIED")
	assert_eq(int(_n("KILL_COUNT")), 1)
	_true("KILL_DISMOUNTED")
	_true("KILL_LINE_IS_TIDES")
	_true("KILL_WOKE")
	assert_lt(_n("KILL_WOKE_FROM_BAY_M"), 5.0, "you wake by the landing bay, as when you drown")


func test_hurt_it_leaps_at_you_soon() -> void:
	_true("CHASE_STARTED")
	assert_lt(_n("CHASE_LEAP_WITHIN_S"), 10.0)


func test_dead_it_floats() -> void:
	_true("DEAD")
	_true("DEAD_HEAD_AFLOAT")
	_true("DEAD_BODY_AFLOAT")
	_true("DEAD_BELLY_UP")
	_true("DEAD_SLAIN_FLAG")
	_true("DEAD_NOT_REBUILT")
	_true("DEAD_LORE_CHANGED")


func test_data() -> void:
	var d := JSON.parse_string(FileAccess.get_file_as_string("res://content/core/hazards/beast.json")) as Dictionary
	for k in ["swim_depth_m", "leap_every_s", "chase_leap_every_s", "leap_height_m", "leap_len_m"]:
		assert_true(d.has(k), "beast.json has a default for " + k)
	var p := JSON.parse_string(FileAccess.get_file_as_string("res://content/core/planets/port_tide.json")) as Dictionary
	var b: Dictionary = p.get("beast", {})
	assert_eq(str(b.get("kind", "")), "serpent")
	for k in ["killed", "woke", "provoked", "gave_up", "slain"]:
		assert_ne(str(b.get("lines", {}).get(k, "")), "", "the tide's own line: " + k)
	assert_gt((b.get("lore", []) as Array).size(), 2)
	assert_gt((b.get("locals_say", {}).get("port", []) as Array).size(), 0)
