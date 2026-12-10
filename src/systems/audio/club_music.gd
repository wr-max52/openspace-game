class_name ClubMusic
extends Node
## Issue #104: tells Sound where the player is from this town's cantina, every
## frame: the club's playlist, how near they are (0 at `hear` metres from the
## walls .. 1 against them) and whether they are inside. The scene changes and
## this node goes: no club.
##
## A new band plays every visit, so the music is back on when the town is built
## again after the last band was killed.
##
## Issue #392: on a station whose dome is the club (club_dome), the hallway and
## the landing pit count as inside too (also_inside), so the rave's mix is the
## only music anywhere on the station, even in a gunfight.
##
## Issue #269: a club can also follow a node (the party barge): heard by distance
## from it, inside within `follow_r` metres. With more than one club in a scene,
## the loudest one is what Sound plays.
##
## Issue #1242: every cantina plays, not just a planet's main town's. A cantina
## that is not in the scene's own space (a mountain town on its peak, a station's
## cantina room, an island resort) is a `room`: a box in its own frame, measured
## there (setup_room; for_place makes one from a place's data and its cantina
## zone). A place picks its playlist with a "club" key and its level with
## "club_volume" (playlist_for, volume_for); with none it is the planet's, then
## the default. Each club has its own band (`live`): band_died stops the music of
## the club the band member stood in and no other. A room far from the player
## naps (`nap_m`, `nap_s` in sound.json's club block) and keeps `wake`'s nodes
## (its band's instruments) from ticking until it is heard.

var playlist := ""
var rect := Rect2()     ## the cantina's floor (x, z), in the scene's space
var target: Node3D      ## the player
var hear := 40.0
var follow: Node3D       ## issue #269: a moving club (the barge); rect unused
var follow_r := 0.0
var inside_fn := Callable()   ## optional: (pos) -> bool, overrides "within follow_r"
var also: Array = []          ## issue #392: more floors (Rect2s) that count as inside (the station's hall and pit)
var place := ""         ## issue #1242: whose cantina this is (a place's id; "" the main town's)
var volume := 1.0       ## its level at full (a place's "club_volume")
var live := true        ## false once one of its band is killed
var room := false       ## a box in a frame of its own (setup_room)
var room_inv := Transform3D.IDENTITY   ## the scene's space -> the room's frame
var room_box := AABB()
var shape_fn := Callable()    ## optional: (point in the room's frame) -> bool, a room that is not its whole box (a station's wedge)
var host                      ## optional: whoever has the player in `_player` when `target` was not there yet
var wake: Array = []          ## nodes that tick only while this club is heard (its band's instruments)
var nap_m := 80.0
var nap_s := 0.5
var _nap := 0.0
var _heard := false
static var _levels: Dictionary = {}   ## instance id -> [playlist, near, inside, volume, live, place]
static var _all: Array = []           ## every ClubMusic in the tree
static var _best: Array = []          ## the level Sound was last given ([] none)


func setup(id: String, zone: Dictionary, who: Node3D) -> ClubMusic:
	name = "ClubMusic"
	playlist = id
	target = who
	var a: Array = zone.get("min", [0, 0])
	var b: Array = zone.get("max", [0, 0])
	rect = Rect2(float(a[0]), float(a[1]), float(b[0]) - float(a[0]), float(b[1]) - float(a[1]))
	hear = float(Sound.lib().cfg.get("club", {}).get("hear", 40.0))
	Sound.set_club_live(true)
	return self


## Issue #392: the moon rave's mix fills the whole station: these zones (the
## town's zone dicts) count as inside too, on foot (in a ship you have taken off).
func also_inside(zones: Array) -> ClubMusic:
	for z in zones:
		var a: Array = z.get("min", [0, 0])
		var b: Array = z.get("max", [0, 0])
		also.append(Rect2(float(a[0]), float(a[1]), float(b[0]) - float(a[0]), float(b[1]) - float(a[1])))
	return self


## Issue #269: the same club music, heard from a node that moves.
func setup_follow(id: String, node: Node3D, radius: float, who: Node3D) -> ClubMusic:
	name = "ClubMusic_" + node.name
	playlist = id
	target = who
	follow = node
	follow_r = radius
	hear = float(Sound.lib().cfg.get("club", {}).get("hear", 40.0)) * 1.5
	Sound.set_club_live(true)
	return self


## Issue #1242: a cantina in a frame of its own: `box` is its room in `xf`'s
## space (a peak's, a station's room's), heard by distance from the box in all
## three axes, inside within it. `id` its place, `vol` its level at full.
func setup_room(list: String, id: String, xf: Transform3D, box: AABB, who: Node3D, vol := 1.0) -> ClubMusic:
	name = "ClubMusic_" + id.to_pascal_case()
	playlist = list
	place = id
	target = who
	room = true
	room_inv = xf.affine_inverse()
	room_box = box
	volume = clampf(vol, 0.0, 1.0)
	var c: Dictionary = Sound.lib().cfg.get("club", {})
	hear = float(c.get("hear", 40.0))
	nap_m = float(c.get("nap_m", 80.0))
	nap_s = float(c.get("nap_s", 0.5))
	Sound.set_club_live(true)
	return self


## Issue #1242: the club of a place with a cantina (a mountain town, an island
## resort, any layout with a "cantina" zone), in the place's frame `xf`: its
## playlist and level from the place's own "club" and "club_volume". Null with
## no cantina zone. This is the one line a new place needs.
static func for_place(place_cfg: Dictionary, planet_cfg: Dictionary, id: String, zones: Array, xf: Transform3D, who: Node3D) -> ClubMusic:
	var c: Dictionary = Sound.lib().cfg.get("club", {})
	for z in zones:
		if str(z.get("id", "")) != "cantina":
			continue
		var a: Array = z.get("min", [0, 0])
		var b: Array = z.get("max", [0, 0])
		var down := float(c.get("room_down", 3.0))
		var box := AABB(Vector3(float(a[0]), -down, float(a[1])),
			Vector3(float(b[0]) - float(a[0]), down + float(c.get("room_up", 16.0)), float(b[1]) - float(a[1])))
		return ClubMusic.new().setup_room(playlist_for(place_cfg, planet_cfg), id, xf, box, who, volume_for(place_cfg))
	return null


## A place's playlist: its own "club", else the planet's, else the default.
static func playlist_for(place_cfg: Dictionary, planet_cfg: Dictionary) -> String:
	var own = place_cfg.get("club", "")
	if own is String and own != "":
		return own
	var planets = planet_cfg.get("club", "")
	if planets is String and planets != "":
		return planets
	return str(Sound.lib().cfg.get("club", {}).get("default", ""))


## A place's level at full: its "club_volume" (1 with none).
static func volume_for(place_cfg: Dictionary) -> float:
	return clampf(float(place_cfg.get("club_volume", 1.0)), 0.0, 1.0)


func is_live() -> bool:
	return live


func _enter_tree() -> void:
	if not _all.has(self):
		_all.append(self)


func _process(dt: float) -> void:
	if room:
		# Far from anyone: look again in a while, not every frame (render rule 10).
		_nap -= dt
		if _nap > 0.0:
			return
	measure()


## Where the player is from this club, now; then the loudest club goes to Sound.
func measure() -> void:
	var key := get_instance_id()
	if not is_instance_valid(target) and host != null and is_instance_valid(host):
		target = host.get("_player") as Node3D
	if playlist == "" or not is_instance_valid(target) or (follow != null and not is_instance_valid(follow)):
		_levels.erase(key)
		_hear(false)
	else:
		var p := target.global_position
		var d: float
		var inside: bool
		if room:
			var q := room_inv * p
			d = box_distance(room_box, q)
			inside = d <= 0.0 and (not shape_fn.is_valid() or bool(shape_fn.call(q)))
			if d <= 0.0 and not inside:
				d = 0.5                # in the box's corner, past the room's own wall
			_nap = nap_s if d > hear + nap_m else 0.0
		elif follow != null:
			d = maxf(0.0, p.distance_to(follow.global_position) - follow_r)
			inside = bool(inside_fn.call(p)) if inside_fn.is_valid() else d <= 0.0
		else:
			d = distance(rect, p.x, p.z)
			inside = d <= 0.0
			if not inside and target.get("piloting") != true:
				for r in also:
					if distance(r, p.x, p.z) <= 0.0:
						d = 0.0
						inside = true
						break
		_levels[key] = [playlist, near(d, hear), inside, volume, live, place]
		_hear(d < hear)
	_apply()


## The nodes in `wake` tick only while the club is heard.
func _hear(on: bool) -> void:
	if on == _heard:
		return
	_heard = on
	for n in wake:
		if is_instance_valid(n):
			(n as Node).set_process(on)


func _exit_tree() -> void:
	_levels.erase(get_instance_id())
	_all.erase(self)
	_apply()


## Issue #1242: a band member died at `at`: the club they stood in (the nearest
## within earshot) goes quiet, and only that one. False when there is none.
static func band_died(at: Vector3) -> bool:
	var best: ClubMusic = null
	var best_d := INF
	for c: ClubMusic in _all:
		if not is_instance_valid(c):
			continue
		var d := c.metres_from(at)
		if d <= c.hear and d < best_d:
			best = c
			best_d = d
	if best == null:
		return false
	best.live = false
	var key := best.get_instance_id()
	if _levels.has(key):
		(_levels[key] as Array)[4] = false
		_apply()
	return true


## Metres from the scene point `p` to this club's walls (0 inside).
func metres_from(p: Vector3) -> float:
	if room:
		return box_distance(room_box, room_inv * p)
	if follow != null:
		return maxf(0.0, p.distance_to(follow.global_position) - follow_r) if is_instance_valid(follow) else INF
	var d := distance(rect, p.x, p.z)
	for r in also:
		d = minf(d, distance(r, p.x, p.z))
	return d


## Issue #1242: what Sound was last told: { place, playlist, near, inside, level
## (0..1 of the club layer: the club's volume inside, less through the wall),
## live }, or {} with no club in earshot.
static func playing() -> Dictionary:
	if _best.is_empty() or float(_best[1]) <= 0.0:
		return {}
	var out_k := float(Sound.lib().cfg.get("club", {}).get("outside", 0.5))
	var vol := float(_best[3])
	return { "place": str(_best[5]), "playlist": str(_best[0]), "near": float(_best[1]), "inside": bool(_best[2]),
		"level": vol if bool(_best[2]) else float(_best[1]) * out_k * vol, "live": bool(_best[4]) }


## The loudest club in the scene is the one Sound plays.
static func _apply() -> void:
	var best: Array = []
	for k in _levels:
		var l: Array = _levels[k]
		if best.is_empty() or float(l[1]) > float(best[1]) or (bool(l[2]) and not bool(best[2])):
			best = l
	_best = best
	if best.is_empty():
		Sound.set_club("", 0.0, false)
	else:
		Sound.set_club(str(best[0]), float(best[1]), bool(best[2]), float(best[3]), bool(best[4]))


## Metres from (x, z) to the nearest point of `r` (0 inside it).
static func distance(r: Rect2, x: float, z: float) -> float:
	var dx := maxf(maxf(r.position.x - x, 0.0), x - r.end.x)
	var dz := maxf(maxf(r.position.y - z, 0.0), z - r.end.y)
	return sqrt(dx * dx + dz * dz)


## Metres from `q` to the nearest point of `box` (0 inside it).
static func box_distance(box: AABB, q: Vector3) -> float:
	var e := box.end
	var dx := maxf(maxf(box.position.x - q.x, 0.0), q.x - e.x)
	var dy := maxf(maxf(box.position.y - q.y, 0.0), q.y - e.y)
	var dz := maxf(maxf(box.position.z - q.z, 0.0), q.z - e.z)
	return sqrt(dx * dx + dy * dy + dz * dz)


## 1 at the walls, falling to 0 at `hear` metres out.
static func near(d: float, hear_m: float) -> float:
	return clampf(1.0 - d / maxf(hear_m, 0.001), 0.0, 1.0)
