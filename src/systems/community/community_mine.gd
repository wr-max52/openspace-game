class_name CommunityMine
extends RefCounted
## Issue #1179: what this player sent, kept on this computer.
##
##   files        the moment a send works, the files are copied to
##                user://community/mine/<kind>/ and the game loads them beside the
##                shipped ones (CommunityNpc.in_town), so what you sent is in your
##                game at once, every time you play, until a build ships it
##   submissions  user://community/submissions.json: every pull request you sent,
##                newest first, for Settings > Community > My submissions. The game
##                never fetches their status: each row opens the pull request.
##
## Per player, per computer: not in WorldState, so a new game, another world, a
## disconnect or an update keeps it. Other players never see these files until
## they are merged and in a build. Keyed by kind, so a planet (#1185) uses the
## same folder and the same list.
##
## Settings: content/core/flow/community.json "mine".

const CONFIG_PATH := "res://content/core/flow/community.json"

## Tests point these somewhere else.
static var root := ""
static var list_path := ""


static func cfg() -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH)) if FileAccess.file_exists(CONFIG_PATH) else null
	return d.get("mine", {}) if d is Dictionary and d.get("mine") is Dictionary else {}


## The folder of this player's own files of `kind` ("npcs", "planets").
static func dir(kind_folder: String) -> String:
	return (root if root != "" else str(cfg().get("folder", "user://community/mine"))).path_join(kind_folder)


static func _list_file() -> String:
	return list_path if list_path != "" else str(cfg().get("submissions", "user://community/submissions.json"))


## Keep a file of yours: `name` in the kind's folder.
static func keep(kind_folder: String, name: String, text: String) -> bool:
	DirAccess.make_dir_recursive_absolute(dir(kind_folder))
	var f := FileAccess.open(dir(kind_folder).path_join(name), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	return true


## Take a file of yours out of your game (its row in the list stays).
static func remove(kind_folder: String, name: String) -> void:
	var p := dir(kind_folder).path_join(name)
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(p)


## Every pull request you sent, newest first: [{ kind, id, name, where, url,
## number, sent_at }].
static func submissions() -> Array:
	var p := _list_file()
	if not FileAccess.file_exists(p):
		return []
	var d = JSON.parse_string(FileAccess.get_file_as_string(p))
	var a: Array = d.get("submissions", []) if d is Dictionary and d.get("submissions") is Array else []
	a.sort_custom(func(x, y): return int(x.get("sent_at", 0)) > int(y.get("sent_at", 0)))
	return a


## Note a pull request you sent. The same link again (an update) moves its row
## to the top with the new name and time; it never makes a second row.
static func record(kind: String, id: String, name: String, where: String, url: String, number: int = 0) -> void:
	var rows := submissions().filter(func(r): return str(r.get("url", "")) != url)
	rows.push_front({ "kind": kind, "id": id, "name": name, "where": where, "url": url, "number": number,
		"sent_at": int(Time.get_unix_time_from_system()) })
	DirAccess.make_dir_recursive_absolute(_list_file().get_base_dir())
	var f := FileAccess.open(_list_file(), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({ "submissions": rows }, "  "))
		f.close()


## When a row was sent, as "2026-12-09".
static func date_of(row: Dictionary) -> String:
	return Time.get_date_string_from_unix_time(int(row.get("sent_at", 0)))
