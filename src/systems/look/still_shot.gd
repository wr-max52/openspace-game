class_name StillShot
extends RefCounted
## Issue #1177: a one-off picture for a pull request, taken in the game when the
## player presses Send. A small SubViewport with a world of its own: the subject,
## a plain backdrop, a key and a fill light and a camera. Nothing of the town is in
## it (no HUD, no prompt, no one in front), and it reads the same by day or night.
## One render, then it is gone: never per frame, no new shader or material.
##
## Sizes: content/core/flow/community.json "still" (width, height, max_bytes). A
## picture over max_bytes is scaled down until it fits. Headless (no renderer) it
## gives empty bytes, and the caller sends without a picture.

const CONFIG_PATH := "res://content/core/flow/community.json"
const BG := Color(0.16, 0.13, 0.11)


static func cfg() -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH)) if FileAccess.file_exists(CONFIG_PATH) else null
	return d.get("still", {}) if d is Dictionary and d.get("still") is Dictionary else {}


## A stall keeper standing for their portrait, in their look and size.
static func npc(host: Node, file: Dictionary) -> PackedByteArray:
	var kit := CharacterKit.new(LookMaterials.new(), -1000.0)
	var body: Node3D = kit.build(str(CommunityNpc.config().get("look", {}).get("archetype", "local")), "idle", CommunityNpc.outfit(file))
	body.scale = CommunityNpc.scale_of(file)
	body.rotation_degrees.y = 18.0
	return await take(host, body, Vector3(0, 0.95, 0), 3.9)


## Render `subject` (freed afterwards) with the camera `distance` metres off,
## looking at `aim`. PNG bytes, or empty when there is no renderer.
static func take(host: Node, subject: Node3D, aim: Vector3, distance: float) -> PackedByteArray:
	if host == null or not host.is_inside_tree() or DisplayServer.get_name() == "headless":
		subject.free()
		return PackedByteArray()
	var c := cfg()
	var vp := SubViewport.new()
	vp.size = Vector2i(int(c.get("width", 960)), int(c.get("height", 540)))
	vp.own_world_3d = true
	vp.transparent_bg = false
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	vp.process_mode = Node.PROCESS_MODE_ALWAYS
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = BG
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.55, 0.5)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, 30, 0)
	key.light_energy = 1.5
	key.light_color = Color(1.0, 0.92, 0.8)
	vp.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-15, -140, 0)
	fill.light_energy = 0.5
	fill.light_color = Color(0.75, 0.85, 1.0)
	vp.add_child(fill)
	var ground := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.1
	disc.bottom_radius = 1.1
	disc.height = 0.04
	ground.mesh = disc
	ground.position.y = -0.02
	var mat := StandardMaterial3D.new()
	mat.albedo_color = BG.lightened(0.15)
	ground.material_override = mat
	vp.add_child(ground)
	var cam := Camera3D.new()
	cam.fov = 30.0
	var eye := aim + Vector3(0, 0.15, distance)
	cam.transform = Transform3D(Basis.looking_at(aim - eye, Vector3.UP), eye)
	vp.add_child(cam)
	vp.add_child(subject)
	host.add_child(vp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	if img == null or img.is_empty():
		return PackedByteArray()
	return fit(img, int(c.get("max_bytes", 400000)))


## The picture as PNG, scaled down until it is at most `max_bytes`.
static func fit(img: Image, max_bytes: int) -> PackedByteArray:
	var png := img.save_png_to_buffer()
	var tries := 0
	while png.size() > max_bytes and img.get_width() > 240 and tries < 8:
		img.resize(int(img.get_width() * 0.8), int(img.get_height() * 0.8), Image.INTERPOLATE_LANCZOS)
		png = img.save_png_to_buffer()
		tries += 1
	return png
