extends SceneTree
## Issue #1222: the line-up stills of the cantina dancers and the bands' looks,
## built by the kit as the game builds them (CharacterKit.build) and posed a few
## seconds into each one's dance. Saves docs/npc/cantina_dancers/lineup.png and
## bands.png.
##
## Needs a real renderer:
##   godot --path . --resolution 1920x760 -s res://tools/look/shoot_dancer_lineup.gd

const OUT := "res://docs/npc/cantina_dancers"
## [label, look, dance ("" = the cantina loop), seconds into it]
const DANCERS := [
	["Crown", "dancer_crown", "", 3.0], ["Pilgrims' Rest", "dancer_pilgrim", "moon_sway", 4.0],
	["Sootwell", "dancer_sootwell", "low_grind", 6.5], ["Highfold", "dancer_highfold", "", 7.5],
	["Lantern Market", "dancer_lantern", "over_shoulder", 5.0], ["Tide world", "dancer_tide", "zero_g_turn", 3.5],
	["AZ-406", "field_dancer_violet", "zero_g_turn", 8.0], ["Ring station", "dancer_ring", "body_roll", 4.5],
	["Dark station", "dancer_dark", "low_grind", 11.0], ["Home port", "dancer_home", "", 12.0],
]
const BANDS := [
	["Sootwell", "band_sootwell"], ["Highfold", "band_highfold"], ["Tide world", "band_tide"],
	["Ring station", "band_ring"], ["Dark station", "band_dark"], ["Lantern Market", "band_lantern"],
	["Home port (as it is)", "club_band"],
]
const STEP := 1.15

var kit: CharacterKit
var cam: Camera3D
var _root: Node3D
var _row: Node3D
var _frame := 0
var _shot := 0


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_root = Node3D.new()
	get_root().add_child(_root)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#2b2622")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#b8b0a8")
	env.environment.ambient_light_energy = 0.75
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_root.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-38, 28, 0)
	key.light_energy = 1.25
	key.shadow_enabled = true
	_root.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-15, -140, 0)
	fill.light_energy = 0.35
	_root.add_child(fill)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 30)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color("#4a3f36")
	fm.roughness = 0.9
	floor_mi.material_override = fm
	_root.add_child(floor_mi)
	cam = Camera3D.new()
	cam.fov = 24.0
	_root.add_child(cam)
	cam.current = true
	kit = CharacterKit.new(LookMaterials.new(), -1000.0)


func _stand(cells: Array, dance: bool) -> void:
	if _row != null:
		_row.free()
	_row = Node3D.new()
	_root.add_child(_row)
	var n := cells.size()
	for i in n:
		var c: Array = cells[i]
		var body := kit.build(str(c[1]))
		_row.add_child(body)
		body.position = Vector3((i - (n - 1) * 0.5) * STEP, 0, 0)
		var joints: Dictionary = body.get_meta("joints")
		if dance:
			var anim := BodyAnimator.new()
			var inp := { "speed": 0.0, "dance": true, "dance_style": str(c[2]), "upper": BodyAnimator.UPPER_FREE }
			var out := {}
			for f in int(float(c[3]) * 60.0):
				out = anim.step(1.0 / 60.0, inp)
			for jn in out.joints:
				if joints.has(jn):
					(joints[jn] as Node3D).rotation_degrees = out.joints[jn]
			(joints.pelvis as Node3D).position.y = out.pelvis_y
			(joints.pelvis as Node3D).position.x = out.pelvis_x
			if str(c[2]) != "":
				FloatDances.reach_hands(kit, body, joints, out)
		if body.has_meta("skin"):
			(body.get_meta("skin") as SkinnedBody).sync(body)
		var tag := Label3D.new()
		tag.text = str(c[0])
		tag.font_size = 40
		tag.pixel_size = 0.0028
		tag.modulate = Color("#f0e6d8")
		tag.outline_size = 8
		tag.position = body.position + Vector3(0, 2.2, 0)
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_row.add_child(tag)
	var at := Vector3(0, 1.05, 0)
	var back := n * STEP * 0.5 / tan(deg_to_rad(cam.fov * 0.5) * 1.0) / (1920.0 / 760.0) * 1.12
	cam.global_transform = Transform3D(Basis(), at + Vector3(0, 0.25, maxf(back, 6.0))).looking_at(at, Vector3.UP)


func _save(file: String) -> void:
	var img := get_root().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("%s/%s" % [OUT, file]))
	print("LINEUP ", file, " ", img.get_size())


func _process(_d: float) -> bool:
	_frame += 1
	if _frame == 5:
		_stand(DANCERS, true)
	elif _frame == 40:
		_save("lineup.png")
		_stand(BANDS, false)
	elif _frame == 75:
		_save("bands.png")
		return true
	return false
