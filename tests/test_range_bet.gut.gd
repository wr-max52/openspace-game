extends GutTest
## Oda's range bet: all five targets down inside the record time (30 s), with a
## clock on screen while it runs. The first target down starts it; a fallen target
## stays down while it runs; running out stands them all back up. The targets
## stand in a line along the pit wall behind T-89, shot from across the pit.

const CoreContent := preload("res://src/systems/dataload/core_content.gd")

var r: TrainingRange
var texts: Array = []


func before_each() -> void:
	WorldState.reset()
	texts = []
	r = TrainingRange.new()
	add_child_autofree(r)
	r.clock_changed.connect(func(t): texts.append(t))


func after_each() -> void:
	WorldState.reset()


func _step(secs: float) -> void:
	for i in int(round(secs / 0.1)):
		r._physics_process(0.1)
		for t in r.targets:
			t._physics_process(0.1)


func test_thirty_seconds_with_a_clock_and_the_targets_stay_down() -> void:
	assert_eq(r.record_seconds(), 30.0)
	assert_eq(r.targets.size(), 5)
	r.targets[0].apply_damage(999.0)
	_step(0.1)
	assert_string_contains(str(texts[-1]), "0:30", "the clock shows the limit")
	_step(20.0)
	assert_true(r.targets[0].is_down, "a fallen target stays down while the clock runs")
	for i in range(1, 5):
		r.targets[i].apply_damage(999.0)
	assert_true(WorldState.has_flag("range_record"), "all five inside thirty: the bet is won")
	assert_string_contains(str(texts[-1]), "under")
	_step(4.0)
	assert_eq(str(texts[-1]), "", "the line goes after a moment")
	assert_false(r.targets[0].is_down, "and the targets stand back up")


func test_the_clock_running_out_stands_them_up() -> void:
	r.targets[0].apply_damage(999.0)
	_step(31.0)
	assert_string_contains(str(texts).to_lower(), "too slow")
	_step(1.2)
	assert_false(r.targets[0].is_down, "up again for the next try")
	assert_false(WorldState.has_flag("range_record"))


func test_the_targets_line_the_wall_behind_t89() -> void:
	var spec: Dictionary = CoreContent.read_json(TrainingRange.DATA)
	for layout in ["port_square", "port_round"]:
		var town: Dictionary = CoreContent.read_json("res://content/core/towns/%s.json" % layout)
		var t89: Array = town.markers.filter(func(m): return str(m.id) == "t89")[0].pos
		var bowl: Dictionary = town.boxes.filter(func(b): return str(b.id) == "pit_bowl")[0]
		var wall_r := (float(bowl.max[0]) - float(bowl.min[0])) * 0.5
		var targets: Array = spec.get("layouts", {}).get(layout, {}).get("targets", spec.targets)
		var z := float(targets[0].pos[2])
		for t in targets:
			assert_eq(float(t.pos[2]), z, "%s: in a line" % layout)
			var rr := Vector2(float(t.pos[0]), float(t.pos[2])).length()
			assert_between(rr, wall_r - 3.0, wall_r - 0.5, "%s: along the wall" % layout)
		assert_gt(z, float(t89[2]), "%s: behind T-89" % layout)
