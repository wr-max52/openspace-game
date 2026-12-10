extends GutTest
## Issue #1179: what you sent is in your own game at once (CommunityMine and
## CommunityNpc.in_town), and its link is kept in My submissions. Shipped keepers
## settle first and a shipped file with the same id wins.

const ROOT := "user://test_community_mine"
const STALLS := ["vendor_5", "vendor_6", "vendor_7", "vendor_8"]


func before_each() -> void:
	CommunityMine.root = ROOT + "/mine"
	CommunityMine.list_path = ROOT + "/submissions.json"


func after_each() -> void:
	_wipe(ProjectSettings.globalize_path(ROOT))
	CommunityMine.root = ""
	CommunityMine.list_path = ""


func _wipe(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for d in DirAccess.get_directories_at(dir):
		_wipe(dir.path_join(d))
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)


func _mine(id: String, stall: String) -> Dictionary:
	var n := CommunityNpc.blank("port_town", stall, "sandy-dev")
	n["id"] = id
	n["name"] = id.capitalize()
	n["label"] = "Tinker"
	n["speech"] = ["Talks to machines like old friends."]
	n["identity"] = "A tinker who fixes anything with a motor and talks to it while she works."
	n["greetings"] = { "stranger": ["Need something fixed?"], "regular": [] }
	n["lines"] = { "small_talk": ["Motors like a kind word.", "Sand gets in every bearing."], "bye": ["Mind the step."] }
	return n


func _ids(list: Array) -> Array:
	return list.map(func(d): return str(d.get("id", "")))


func test_a_sent_keeper_is_in_your_town_and_the_list_has_its_link() -> void:
	var n := _mine("pell_rusk", "vendor_5")
	assert_eq(CommunityNpc.validate(n, CommunityNpc.in_town("port_town")), [])
	CommunityNpc.keep_mine(n, "https://github.com/wr-max52/openspace-game/pull/901", 901)
	var town := CommunityNpc.in_town("port_town")
	assert_true(_ids(town).has("pell_rusk"), "there at once")
	var me: Dictionary = town.filter(func(d): return d.id == "pell_rusk")[0]
	assert_true(bool(me.get("_mine", false)))
	assert_false(CommunityNpc.to_json(me).contains("_mine"), "the mark is never written")
	var rows := CommunityMine.submissions()
	assert_eq(rows.size(), 1)
	assert_eq(str(rows[0].url), "https://github.com/wr-max52/openspace-game/pull/901")
	assert_eq(str(rows[0].kind), "npc")
	assert_string_contains(str(rows[0].where), "stall 5")


func test_sending_again_keeps_one_row_and_moves_it_up() -> void:
	CommunityNpc.keep_mine(_mine("pell_rusk", "vendor_5"), "https://x/pull/1")
	CommunityNpc.keep_mine(_mine("ora_venn", "vendor_6"), "https://x/pull/2")
	CommunityNpc.keep_mine(_mine("pell_rusk", "vendor_5"), "https://x/pull/1")
	var rows := CommunityMine.submissions()
	assert_eq(rows.size(), 2)
	assert_eq(str(rows[0].url), "https://x/pull/1")


func test_a_shipped_file_with_the_same_id_wins() -> void:
	var copy: Dictionary = CommunityNpc.in_town("port_town").filter(func(d): return d.id == "marla_teague")[0].duplicate(true)
	copy["label"] = "Changed in my game"
	CommunityMine.keep("npcs", "marla_teague.json", CommunityNpc.to_json(copy))
	var marlas := CommunityNpc.in_town("port_town").filter(func(d): return d.id == "marla_teague")
	assert_eq(marlas.size(), 1, "no double")
	assert_eq(str(marlas[0].label), "Potter")
	assert_false(bool(marlas[0].get("_mine", false)))
	assert_false(CommunityNpc.mine_problems().has("marla_teague.json"), "stepping aside is not a problem")


func test_a_shipped_keeper_keeps_the_stall_yours_moves_to_the_next() -> void:
	CommunityNpc.keep_mine(_mine("aaron_cole", "vendor_7"), "https://x/pull/3")     # sorts before marla by id
	var keep := CommunityNpc.assign(CommunityNpc.in_town("port_town"), STALLS)
	assert_eq(str(keep["vendor_7"].id), "marla_teague", "the shipped one has her stall")
	var mine_at := keep.keys().filter(func(k): return keep[k].id == "aaron_cole")
	assert_eq(mine_at, ["vendor_5"], "yours takes the first stall left")


func test_a_broken_file_of_yours_is_skipped_and_named() -> void:
	var n := _mine("kel_dray", "vendor_6")
	n["identity"] = "Too short."
	CommunityMine.keep("npcs", "kel_dray.json", CommunityNpc.to_json(n))
	assert_false(_ids(CommunityNpc.in_town("port_town")).has("kel_dray"))
	assert_true(CommunityNpc.mine_problems().has("kel_dray.json"))


func test_a_named_folder_reads_only_that_folder() -> void:
	CommunityNpc.keep_mine(_mine("pell_rusk", "vendor_5"), "https://x/pull/1")
	var only := CommunityNpc.in_town("port_town", "res://content/community/npcs")
	assert_false(_ids(only).has("pell_rusk"))
