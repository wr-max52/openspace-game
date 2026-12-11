extends GutTest
## Issue #1006: SpaceTravel checks a neighbour's town on a worker thread
## (TownCheck.precheck). Reading the barracks hall's template file there crashed
## the game (signal 11), so precheck stamps the halls on the main thread first and
## the worker only reads the town. A precheck of a town with a walk-in barracks
## next door finishes, and gives the same answer as a check on the main thread.

const PLACES := ["scatter_field", "grit_station"]


func before_each() -> void:
	TownCheck.clear()


func after_each() -> void:
	TownCheck.clear()


func test_precheck_on_a_worker_matches_the_main_thread() -> void:
	for id: String in PLACES:
		var town: Dictionary = PlanetGen.build(id).get("town", {})
		assert_false(town.is_empty(), id + " has a town")
		if town.is_empty():
			continue
		var task := TownCheck.precheck(id, town)
		assert_gte(task, 0, id + ": the check went to a worker")
		if task >= 0:
			WorkerThreadPool.wait_for_task_completion(task)
		assert_true(TownCheck.is_known(id, town), id + ": the worker's answer is kept")
		var worker := TownCheck.errors(id, town)
		TownCheck.clear()
		var main := TownCheck.errors(id, town.duplicate(true))
		assert_eq(worker, main, id + ": the same answer as on the main thread")
		assert_eq(worker, [], id + ": the town validates")
