extends GutTest
## Issue #1245: request a song at the Long Pour. Its data checks; a tip takes the
## credits and switches the club's song to the request's mood (and its playlist
## when it names one), as the owner's club_vibe does; too poor, or No, does
## nothing.

const SongKind := preload("res://src/systems/world/cantina_kinds/song.gd")


## The real director, with the subtitles caught instead of drawn.
class Dir extends CantinaInteractions:
	var said: Array = []
	func say(_who: String, text: String, _secs := 4.0) -> void:
		said.append(text)


## The regular stand-in: an NpcBody has a display_name.
class Reg extends Node3D:
	var display_name := "The DJ"


var _credits := 0
var _music_on := false
var _mood := ""


func before_each() -> void:
	_credits = WorldState.credits
	_music_on = Sound.lib().music_on
	_mood = Sound.lib().club_mood


func after_each() -> void:
	WorldState.credits = _credits
	Sound.lib().music_on = _music_on
	Sound.lib().club_mood = _mood
	Sound.set_club("", 0.0, false)


func _long_pour() -> Dictionary:
	for e in CantinaIndex.all():
		if str(e.get("where", "")) == "station" and str((e.block as Dictionary).get("layout", "")) == "long_pour":
			return e
	return {}


## The Long Pour's song kind, its director, a regular stood in a club room the
## player is inside of: { kind, dir, club }.
func _rig() -> Dictionary:
	var lib := Sound.lib()
	if not lib.is_inside_tree():
		await get_tree().process_frame               # lib() adds itself deferred
	lib.music_on = true
	var e := _long_pour()
	var data: Dictionary = e.block.interaction
	var reg: Node3D = add_child_autofree(Reg.new())
	var who: Node3D = add_child_autofree(Node3D.new())
	who.position = Vector3(2, 0, 0)
	var club: ClubMusic = ClubMusic.new().setup_room("dust_lounge", "test_pour", Transform3D.IDENTITY,
		AABB(Vector3(-10, -1, -10), Vector3(20, 6, 20)), who)
	add_child_autofree(club)
	club.measure()
	var dir: Dir = autofree(Dir.new())
	dir._cur = { "cantina": e, "data": data, "regular": reg, "near_m": 22.0 }
	var kind = SongKind.new()
	kind.setup(dir, e, data)
	return { "kind": kind, "dir": dir, "club": club, "data": data }


func test_the_long_pour_requests_songs_and_its_data_checks() -> void:
	var e := _long_pour()
	assert_false(e.is_empty(), "the Long Pour is listed")
	var data: Dictionary = e.block.get("interaction", {})
	assert_eq(str(data.get("kind", "")), "song")
	assert_eq(CantinaInteractions.check(e), "", "its interaction checks")
	assert_eq(SongKind.check(data, e), "")
	var bad := data.duplicate(true)
	bad.requests[0].mood = "polka"
	assert_ne(SongKind.check(bad, e), "", "a mood the club does not have is caught")
	bad = data.duplicate(true)
	bad.requests[0]["playlist"] = "no_such_mix"
	assert_ne(SongKind.check(bad, e), "", "a playlist that does not exist is caught")
	bad = data.duplicate(true)
	bad.erase("price")
	assert_ne(SongKind.check(bad, e), "", "a tip needs a price")


func test_the_offer_lists_the_requests_with_the_tip() -> void:
	var r: Dictionary = await _rig()
	var o: Dictionary = r.kind.offer()
	assert_eq(int(o.price), int(r.data.price))
	assert_eq((o.choices as Array).size(), (r.data.requests as Array).size() + 1, "every request and a No")
	assert_eq(str(o.choices.back().id), "no")


func test_a_tip_takes_the_credits_and_changes_the_mix() -> void:
	var r: Dictionary = await _rig()
	var lib := Sound.lib()
	var price := int(r.data.price)
	WorldState.credits = 100
	assert_true(r.kind.start("slow"), "the band takes the request")
	assert_eq(WorldState.credits, 100 - price, "the tip is taken")
	assert_eq(lib.club_mood, "chill")
	assert_true(lib.club_tracks("dust_lounge", "chill").has(lib.club_track), "a chill song is on")
	assert_false(r.kind.running(), "one go: the director's cooldown starts")
	# A request that names a playlist puts that mix on this room's club.
	assert_true(r.kind.start("rave"))
	assert_eq(WorldState.credits, 100 - price * 2)
	assert_eq(r.club.playlist, "salvage_rave", "the room plays the rave mix now")
	assert_eq(lib.club, "salvage_rave", "and Sound hears it")
	assert_true(lib.club_tracks("salvage_rave", "hard").has(lib.club_track), "a hard song of the rave mix")
	assert_eq(str(r.dir.said.back()), str(r.data.lines.yes) % "Put the rave mix on")


func test_too_poor_or_no_does_nothing() -> void:
	var r: Dictionary = await _rig()
	var lib := Sound.lib()
	lib.club_mood = "warm"
	var track := str(lib.club_track)
	WorldState.credits = int(r.data.price) - 1
	assert_false(r.kind.start("rave"), "too poor")
	assert_eq(WorldState.credits, int(r.data.price) - 1, "nothing taken")
	assert_eq(lib.club_mood, "warm", "the mood stays")
	assert_eq(str(lib.club_track), track, "the song stays")
	assert_eq(r.club.playlist, "dust_lounge", "the mix stays")
	assert_eq(str(r.dir.said.back()), str(r.data.lines.poor))
	WorldState.credits = 100
	assert_false(r.kind.start("no"), "No")
	assert_eq(WorldState.credits, 100, "nothing taken")
	assert_eq(str(r.dir.said.back()), str(r.data.lines.no))
