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
##
## Issue #1193: a planet's two pictures, from orbit (planet_orbit) and of its town
## from above the landing bay (planet_town), the same way: one render each.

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


## Issue #1193: a planet from orbit, its ball as the system chart draws it (the
## planet builder's World page preview), on black.
static func planet_orbit(host: Node, file: Dictionary) -> PackedByteArray:
	var ball := PlanetBuilderPanel.BallPreview.new()
	ball.show_body(PlanetBuilderPanel.preview_body(file))
	return await take_canvas(host, ball)


## Issue #1193: a planet's main town from above its landing bay: the town's boxes
## as plain blocks (no props, no people), built from the planet as it would be.
## Empty when the town can not be built or there is no renderer.
static func planet_town(host: Node, file: Dictionary) -> PackedByteArray:
	if not _can_render(host):
		return PackedByteArray()
	var built := PlanetGen.make(CommunityPlanet.planet(file), load("res://src/systems/dataload/core_content.gd").shared())
	var town: Dictionary = built.get("town", {})
	if town.is_empty():
		return PackedByteArray()
	var layout = load("res://src/systems/world/town_layout.gd").new()
	layout.load_from_dict(town)
	var ts: Dictionary = CommunityPlanet.send_cfg().get("town_still", {})
	var ground := Color(str((built.get("cfg", {}).get("body", {}) as Dictionary).get("dark", "#504030")))
	var blocks := town_blocks(layout.boxes(), ts.get("colors", {}), ground)
	var bounds: Dictionary = town.get("bounds", {})
	var lo := Vector2(-60, -60)
	var hi := Vector2(60, 60)
	if bounds.has("min"):
		lo = Vector2(float(bounds.min[0]), float(bounds.min[1]))
		hi = Vector2(float(bounds.max[0]), float(bounds.max[1]))
	var mid := (lo + hi) * 0.5
	var half := maxf(hi.x - lo.x, hi.y - lo.y) * 0.5
	var bay: Vector3 = layout.spawn_pos()
	for z in layout.zones():
		if str(z.get("id", "")) == "spaceport":
			bay = Vector3((float(z.min[0]) + float(z.max[0])) * 0.5, 0.0, (float(z.min[1]) + float(z.max[1])) * 0.5)
	var aim := Vector3(mid.x, 0.0, mid.y)
	var away := Vector3(bay.x - aim.x, 0.0, bay.z - aim.z)
	away = away.normalized() if away.length() > 1.0 else Vector3.BACK
	var lift := deg_to_rad(float(ts.get("lift_deg", 50.0)))
	var d := half * float(ts.get("reach", 2.4))
	var eye := aim + away * d * cos(lift) + Vector3.UP * d * sin(lift)
	return await take(host, blocks, aim, d, { "eye": eye, "fov": float(ts.get("fov", 40.0)), "ground": false, "shadows": true })


## The town's boxes as plain blocks, one material per colour: walls, roofs and
## the rest by box kind (`colors`), the ground the planet's own shade. Only the
## biggest floor is drawn (two floors on one level would flash), and hollow rings
## (pit walls) are left out.
static func town_blocks(boxes: Array, colors: Dictionary, ground: Color) -> Node3D:
	var root := Node3D.new()
	var mats := {}
	var mat_of := func(c: Color) -> StandardMaterial3D:
		var key := c.to_html(false)
		if not mats.has(key):
			var m := StandardMaterial3D.new()
			m.albedo_color = c
			m.roughness = 0.9
			mats[key] = m
		return mats[key]
	var floor_b := {}
	var floor_a := -1.0
	for b in boxes:
		if str(b.get("kind", "")) == "floor":
			var a := absf((float(b.max[0]) - float(b.min[0])) * (float(b.max[2]) - float(b.min[2])))
			if a > floor_a:
				floor_a = a
				floor_b = b
	for b in boxes:
		var kind := str(b.get("kind", ""))
		if (kind == "floor" and b != floor_b) or (kind == "ring" and bool(b.get("hollow", false))):
			continue
		var mn := Vector3(float(b.min[0]), float(b.min[1]), float(b.min[2]))
		var mx := Vector3(float(b.max[0]), float(b.max[1]), float(b.max[2]))
		var sz := (mx - mn).abs()
		if sz.x < 0.01 or sz.y < 0.01 or sz.z < 0.01:
			continue
		var mi := MeshInstance3D.new()
		if str(b.get("shape", "")) == "round" or kind in ["ring", "bowl"]:
			var cyl := CylinderMesh.new()
			cyl.top_radius = minf(sz.x, sz.z) * 0.5
			cyl.bottom_radius = cyl.top_radius
			cyl.height = sz.y
			cyl.radial_segments = 24
			mi.mesh = cyl
		else:
			var box := BoxMesh.new()
			box.size = sz
			if b.has("turn_deg") and b.has("fit"):
				box.size = Vector3(float(b.fit[0]), sz.y, float(b.fit[1]))
				mi.rotation_degrees.y = float(b.turn_deg)     # as GlobeMap._turn turns its footprint
			mi.mesh = box
		mi.position = (mn + mx) * 0.5
		var col := ground if kind == "floor" else Color(str(colors.get(kind, colors.get("other", "#a08a6c"))))
		mi.material_override = mat_of.call(col)
		root.add_child(mi)
	return root


static func _can_render(host: Node) -> bool:
	return host != null and host.is_inside_tree() and DisplayServer.get_name() != "headless"


## Issue #1193: render a Control (freed afterwards) filling the picture, once.
## PNG bytes, or empty when there is no renderer.
static func take_canvas(host: Node, ctrl: Control) -> PackedByteArray:
	if not _can_render(host):
		ctrl.free()
		return PackedByteArray()
	var c := cfg()
	var vp := SubViewport.new()
	vp.size = Vector2i(int(c.get("width", 960)), int(c.get("height", 540)))
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	vp.process_mode = Node.PROCESS_MODE_ALWAYS
	ctrl.position = Vector2.ZERO
	ctrl.size = Vector2(vp.size)
	vp.add_child(ctrl)
	host.add_child(vp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	if img == null or img.is_empty():
		return PackedByteArray()
	return fit(img, int(c.get("max_bytes", 400000)))


## Render `subject` (freed afterwards) with the camera `distance` metres off,
## looking at `aim`. PNG bytes, or empty when there is no renderer. `opts`
## (issue #1193): "eye" (where the camera is, instead of in front of the aim),
## "fov", "ground" (false: no disc to stand on), "shadows" (the key light's).
static func take(host: Node, subject: Node3D, aim: Vector3, distance: float, opts: Dictionary = {}) -> PackedByteArray:
	if not _can_render(host):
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
	if bool(opts.get("shadows", false)):
		key.shadow_enabled = true
		key.directional_shadow_max_distance = maxf(100.0, distance * 3.0)
	vp.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-15, -140, 0)
	fill.light_energy = 0.5
	fill.light_color = Color(0.75, 0.85, 1.0)
	vp.add_child(fill)
	if bool(opts.get("ground", true)):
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
	cam.fov = float(opts.get("fov", 30.0))
	var eye: Vector3 = opts.get("eye", aim + Vector3(0, 0.15, distance))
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
