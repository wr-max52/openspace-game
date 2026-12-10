extends CantinaKind
## Issue #1245: buy a private dance, at the Undertow (the dark ring station's
## cantina, StationHull.undertow). The regular is the bouncer who already stands
## by the waiting room's way in. Pay him the "price" and he names the room kept
## free for you ("private_room" [row, room] of the undertow's rows): it is taken
## at once (StationHull.set_private_taken: its door frame goes red) and a
## "dancer" is stood in it, dancing, for as long as the dance runs (the one new
## person, and only then). Walk in and sit on the bed ([E] within "sit_m", or walk
## right up to it): you sit on its edge facing her (BedPose's "edge", your own
## body, as BedShot poses it). It ends after "duration_s" sat, when you stand
## (jump or move), when you walk off more than "leave_m" from the room, or when
## nobody claims the room for "walk_s"; the room frees and the light goes back.
##
## The room's points are the bay town's markers (StationHull.town_for):
## private_room_bed (facing out into the room), private_room_dance, private_room_door.
## Numbers and lines: the station's "cantina" "interaction" block
## (content/core/stations/dark_station.json).

const BedPose := preload("res://src/systems/anim/bed_pose.gd")
const CoreContent := preload("res://src/systems/dataload/core_content.gd")
## The BedPose bed's mattress top (StudioHome's) over the Undertow's (bed.z).
const MATTRESS_DROP := 0.57 - 0.48
## How far in off the bed's front edge you sit (BedPose's edge is for a deeper bed).
const SIT_IN := 0.12
const STAND_OUT := 1.26        ## where you are left standing, out from the bed's middle

var state := ""                ## "", "walk" (paid, on the way in), "sat"
var t := 0.0
var near := false              ## been in the room on the way in
var dancer: Node3D
var room_num := 0
var _cool_until := 0
var _avatar: Node3D
var _hidden_weapons: Array = []
var _was_first := false


static func check(interaction: Dictionary, _cantina: Dictionary) -> String:
	if int(interaction.get("price", 0)) <= 0:
		return "private_dance: no price"
	if str(interaction.get("dancer", "")) == "":
		return "private_dance: no dancer profile"
	if CoreContent.shared().get_soldier(str(interaction.dancer)).is_empty():
		return "private_dance: unknown dancer profile %s" % str(interaction.dancer)
	if float(interaction.get("duration_s", 0.0)) <= 0.0:
		return "private_dance: no duration_s"
	var pr = interaction.get("private_room", [])
	if not (pr is Array) or (pr as Array).size() != 2:
		return "private_dance: private_room must be [row, room]"
	# The rows and the four taken rooms do not hang on the room's size.
	var ut := StationHull.undertow(20.0, 80.0, 0.4)
	var row := int(pr[0])
	var k := int(pr[1])
	if row < 0 or row >= (ut.rows as Array).size() or k < 0 or k >= int(ut.rows[row].n):
		return "private_dance: private_room %s is not a room" % str(pr)
	if (ut.taken as Array).has([row, k]):
		return "private_dance: private_room %s is one of the taken rooms" % str(pr)
	return ""


func offer() -> Dictionary:
	var l: Dictionary = data.get("lines", {})
	var price := int(data.get("price", 0))
	if running():
		return { "title": str(l.get("title", "Private dance")), "line": _fmt(str(l.get("busy", "")), room_num), "price": 0, "choices": [] }
	if Time.get_ticks_msec() < _cool_until or StationHull.private_taken(station_id()):
		return {}
	return { "title": str(l.get("title", "Private dance")), "line": _fmt(str(l.get("offer", "")), price), "price": price,
		"choices": [{ "id": "yes", "label": str(l.get("choice_yes", "Pay for a dance")) },
			{ "id": "no", "label": str(l.get("choice_no", "Not tonight")) }] }


func start(choice: String) -> bool:
	var l: Dictionary = data.get("lines", {})
	if choice != "yes":
		_say(str(l.get("no", "")))
		return false
	if running() or StationHull.private_taken(station_id()):
		return false
	if not director.pay(int(data.get("price", 0))):
		_say(str(l.get("poor", "")))
		return false
	room_num = _room_num()
	StationHull.set_private_taken(station_id(), true)
	_stand_dancer()
	state = "walk"
	t = 0.0
	near = false
	_say(_fmt(str(l.get("yes", "")), room_num))
	return true


func running() -> bool:
	return state != ""


func tick(dt: float) -> void:
	if not running():
		return
	t += dt
	var p: Node3D = director.player()
	var bed := _bed()
	match state:
		"walk":
			if t > float(data.get("walk_s", 60.0)):
				stop()
				return
			if p == null or bed == Transform3D():
				return
			var d := p.global_position.distance_to(bed.origin)
			var leave := float(data.get("leave_m", 7.0))
			if d < leave * 0.5:
				near = true
			elif near and d > leave:
				stop()                          # walked in and out again
				return
			var e := InputMap.has_action("interact") and Input.is_action_just_pressed("interact")
			if d < 0.9 or (e and d < float(data.get("sit_m", 1.8))):
				_seat()
		"sat":
			_pose()
			if t > float(data.get("duration_s", 45.0)) or _wants_up():
				stop()


func stop() -> void:
	if state == "sat":
		_unseat()
	if state != "" and t > 0.0:
		_say(str((data.get("lines", {}) as Dictionary).get("done", "")))
	state = ""
	t = 0.0
	if dancer != null and is_instance_valid(dancer):
		if demo != null and "stage_performers" in demo:
			(demo.stage_performers as Array).erase(dancer)
		dancer.queue_free()
	dancer = null
	StationHull.set_private_taken(station_id(), false)
	_cool_until = Time.get_ticks_msec() + int(float(data.get("cooldown_s", 20.0)) * 1000.0)


## The station this cantina is in: the interaction's own "station", else the
## cantina's place (CantinaIndex's "where", else its "id").
func station_id() -> String:
	for k in ["station", "where", "id"]:
		var src: Dictionary = data if k == "station" else cantina
		var v := str(src.get(k, ""))
		if v != "" and StationHull.for_id(v) != null:
			return v
	return "dark_station"


# ------------------------------------------------------------------ the room

func _room_num() -> int:
	var h := StationHull.for_id(station_id())
	var pr := h.private_room() if h != null else {}
	return int(pr.get("num", 0))


## Where the room's dancer dances, in the world (INF with no room).
func _dance_at() -> Vector3:
	var st := _station()
	if st != null:
		var pr: Dictionary = st.hull.private_room()
		if not pr.is_empty():
			return st.to_world(pr.dance as Vector3)
	return director.marker("private_room_dance")


## The SpaceStation this cantina is in, if it is built (a station over a planet
## stands its own people: its points are not the town's markers then).
func _station() -> Node:
	if demo == null or not ("stations" in demo):
		return null
	for s in demo.stations:
		if is_instance_valid(s) and s.hull != null and str(s.hull.id) == station_id():
			return s
	return null


## The bed's frame in the world (BedPose's: x along the wall, z out into the
## room); identity with none.
func _bed() -> Transform3D:
	var st := _station()
	if st != null:
		var pr: Dictionary = st.hull.private_room()
		if not pr.is_empty():
			return (st.frame as Transform3D) * (pr.bed as Transform3D)
	var at: Vector3 = director.marker("private_room_bed")
	var to: Vector3 = director.marker("private_room_dance")
	if not at.is_finite() or not to.is_finite():
		return Transform3D()
	var into := Vector3(to.x - at.x, 0.0, to.z - at.z).normalized()
	if into == Vector3.ZERO:
		return Transform3D()
	return Transform3D(Basis(Vector3.UP.cross(into), Vector3.UP, into), at)


func _stand_dancer() -> void:
	if demo == null or not demo.has_method("make_soldier"):
		return
	var at := _dance_at()
	if not at.is_finite():
		return
	var bed := _bed().origin
	var yaw := atan2(bed.x - at.x, bed.z - at.z)
	dancer = demo.make_soldier(str(data.get("dancer", "dancer_dark")), at, yaw, "private_dancer", "private_dancer")


# ------------------------------------------------------------------ sat on the bed

func _seat() -> void:
	var p: Node3D = director.player()
	var kit = demo.get("player_kit") if demo != null else null
	_avatar = kit.avatar if kit != null else null
	if p == null or _avatar == null:
		state = "sat"                  # nobody to pose (headless): the dance still runs
		t = 0.0
		return
	var bed := _bed()
	p.global_position = bed * Vector3(0.0, 0.05, STAND_OUT)
	p.set("locked", true)
	p.process_mode = Node.PROCESS_MODE_DISABLED
	_was_first = bool(_avatar.get("first_person"))
	_avatar.call("set_first_person", false)
	for w in (_avatar.get("weapons") as Dictionary).values():
		if (w as Node3D).visible:
			(w as Node3D).visible = false
			_hidden_weapons.append(w)
	_avatar.top_level = true
	state = "sat"
	t = 0.0
	_pose()
	_say(str((data.get("lines", {}) as Dictionary).get("sat", "")))


## Sat on the bed's edge, facing out into the room (and the dancer).
func _pose() -> void:
	if _avatar == null or not is_instance_valid(_avatar):
		return
	var p := BedPose.at(0.0, 1.0, { "edge": 1.0 })
	var bed := _bed() * Transform3D(Basis.IDENTITY, Vector3(0.0, -MATTRESS_DROP, -SIT_IN))
	_avatar.global_transform = bed * Transform3D(p.basis as Basis, p.origin as Vector3)
	var joints: Dictionary = _avatar.get("joints")
	for jn in p.joints:
		if joints.has(jn):
			(joints[jn] as Node3D).rotation_degrees = p.joints[jn]
	if joints.has("pelvis"):
		(joints.pelvis as Node3D).position = p.pelvis
	_avatar.call("_sync_skin")


## Jump or any move key stands you up.
func _wants_up() -> bool:
	for a in ["jump", "move_forward", "move_back", "move_left", "move_right"]:
		if InputMap.has_action(a) and Input.is_action_just_pressed(a):
			return true
	return false


## You on your feet by the bed, facing the door, your own again.
func _unseat() -> void:
	var p: Node3D = director.player()
	var bed := _bed()
	if _avatar != null and is_instance_valid(_avatar):
		_avatar.top_level = false
		_avatar.call("set_first_person", _was_first)
	if p != null and is_instance_valid(p):
		p.global_position = bed * Vector3(0.0, 0.05, STAND_OUT)
		p.process_mode = Node.PROCESS_MODE_INHERIT
		p.set("locked", false)
		if p.has_method("align_to_ground"):
			p.call("align_to_ground", true)
	for w in _hidden_weapons:
		if is_instance_valid(w):
			(w as Node3D).visible = true
	_hidden_weapons.clear()
	_avatar = null


func _say(text: String) -> void:
	if text == "" or director == null:
		return
	director.say("bouncer", text)


static func _fmt(s: String, n: int) -> String:
	return s % n if s.contains("%d") else s
