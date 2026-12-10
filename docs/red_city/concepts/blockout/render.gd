extends SceneTree
# Block-out renderer: reads scenes.json, builds each scene from primitives, saves PNG shots.
const OUT := "res://out/"  # where the PNGs go; run from a scratch Godot project that holds this script and scenes.json
const W := 1600
const H := 900

var scenes: Array = []
var si := 0
var shi := 0
var wait := 0
var vp: SubViewport
var holder: Node3D
var cam: Camera3D
var env: Environment
var sun: DirectionalLight3D
var tagged: Dictionary = {}
var mats: Dictionary = {}
var texs: Dictionary = {}
var only := ""

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		only = args[0]
	var f := FileAccess.open("res://scenes.json", FileAccess.READ)
	scenes = JSON.parse_string(f.get_as_text())
	if only != "":
		var keep: Array = []
		for s in scenes:
			if String(s["id"]).begins_with(only):
				keep.append(s)
		scenes = keep
	vp = SubViewport.new()
	vp.size = Vector2i(W, H)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var we := WorldEnvironment.new()
	env = Environment.new()
	we.environment = env
	vp.add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 260.0
	sun.shadow_blur = 1.5
	vp.add_child(sun)
	cam = Camera3D.new()
	vp.add_child(cam)
	cam.current = true
	_build()

func _col(v: Variant, d: Color = Color.WHITE) -> Color:
	if v == null:
		return d
	return Color.html(String(v))

func _v3(a: Variant, d: Vector3 = Vector3.ZERO) -> Vector3:
	if a == null:
		return d
	return Vector3(a[0], a[1], a[2])

func _tex(pat: String, c1: Color, c2: Color) -> ImageTexture:
	var key := pat + c1.to_html() + c2.to_html()
	if texs.has(key):
		return texs[key]
	var n := 64
	var img := Image.create(n, n, true, Image.FORMAT_RGB8)
	for y in n:
		for x in n:
			var c := c1
			match pat:
				"checker":
					if (int(x / 32) + int(y / 32)) % 2 == 1:
						c = c2
				"planks":
					c = c1.lerp(c2, float((int(x / 16) * 37) % 5) / 5.0)
					if x % 16 == 0:
						c = c2.darkened(0.35)
				"stripes":
					if int(x / 16) % 2 == 1:
						c = c2
				"brick":
					var row := int(y / 16)
					var xx := x + (16 if row % 2 == 1 else 0)
					c = c1.lerp(c2, float(((int(xx / 32) * 13 + row * 7)) % 4) / 4.0)
					if y % 16 == 0 or xx % 32 == 0:
						c = c2.darkened(0.4)
				"tile":
					if x % 32 < 2 or y % 32 < 2:
						c = c2
				"grid":
					if x % 64 < 3 or y % 64 < 3:
						c = c2
				"diamond":
					var dx: int = abs((x % 32) - 16)
					var dy: int = abs((y % 32) - 16)
					if dx + dy < 10:
						c = c2
				"weave":
					var bx := int(x / 8)
					var by := int(y / 8)
					if (bx + by) % 2 == 0:
						c = c2 if x % 8 < 6 else c2.darkened(0.3)
					else:
						c = c1 if y % 8 < 6 else c1.darkened(0.3)
				"plate":
					if x % 64 < 2 or y % 32 < 2:
						c = c2
					if (x % 64 == 6 or x % 64 == 58) and (y % 32 == 6 or y % 32 == 26):
						c = c2.darkened(0.2)
				"dots":
					var ddx: int = (x % 16) - 8
					var ddy: int = (y % 16) - 8
					if ddx * ddx + ddy * ddy < 9:
						c = c2
				"cobble":
					var cx := (x + (8 if int(y / 16) % 2 == 1 else 0)) % 16
					var cy := y % 16
					c = c1.lerp(c2, float((int((x + int(y / 16) * 8) / 16) * 11 + int(y / 16) * 5) % 4) / 4.0)
					if cx < 2 or cy < 2:
						c = c2.darkened(0.45)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	texs[key] = t
	return t

func _mat(p: Dictionary) -> StandardMaterial3D:
	var key := JSON.stringify([p.get("c"), p.get("c2"), p.get("pat"), p.get("ps"), p.get("e"), p.get("a"), p.get("rough"), p.get("metal")])
	if mats.has(key):
		return mats[key]
	var m := StandardMaterial3D.new()
	var c := _col(p.get("c"), Color(0.7, 0.7, 0.7))
	m.albedo_color = c
	m.roughness = float(p.get("rough", 0.85))
	m.metallic = float(p.get("metal", 0.0))
	if p.has("pat"):
		m.albedo_color = Color.WHITE
		m.albedo_texture = _tex(String(p["pat"]), c, _col(p.get("c2"), c.darkened(0.25)))
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		var s := 1.0 / float(p.get("ps", 2.0))
		m.uv1_scale = Vector3(s, s, s)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var e := float(p.get("e", 0.0))
	if e > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = e
	var a := float(p.get("a", 1.0))
	if a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color.a = a
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mats[key] = m
	return m

func _prism_mesh() -> ArrayMesh:
	# unit gable: base 1x1 on xz centred, ridge along z at y=+0.5, base y=-0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a := Vector3(-0.5, -0.5, -0.5)
	var b := Vector3(0.5, -0.5, -0.5)
	var c := Vector3(0.0, 0.5, -0.5)
	var d := Vector3(-0.5, -0.5, 0.5)
	var e := Vector3(0.5, -0.5, 0.5)
	var f := Vector3(0.0, 0.5, 0.5)
	for tri in [[a, c, b], [d, e, f], [a, d, f], [a, f, c], [b, c, f], [b, f, e], [a, b, e], [a, e, d]]:
		for v in tri:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()

var _prism: ArrayMesh

func _build() -> void:
	if holder:
		holder.queue_free()
	tagged = {}
	if si >= scenes.size():
		quit()
		return
	var s: Dictionary = scenes[si]
	holder = Node3D.new()
	vp.add_child(holder)
	var e: Dictionary = s.get("env", {})
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = _col(e.get("sky_top"), Color("#3a6ea8"))
	sm.sky_horizon_color = _col(e.get("sky_horizon"), Color("#c9d6e0"))
	sm.ground_horizon_color = _col(e.get("sky_horizon"), Color("#c9d6e0"))
	sm.ground_bottom_color = _col(e.get("ground"), Color("#b08a5a")).darkened(0.3)
	sm.sun_angle_max = 8.0
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = float(e.get("ambient", 1.0))
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = float(e.get("exposure", 1.0))
	env.glow_enabled = true
	env.glow_intensity = float(e.get("glow", 0.9))
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 1.0
	env.ssao_enabled = true
	env.ssao_radius = 1.6
	env.ssao_intensity = 2.2
	env.fog_enabled = e.has("fog")
	if e.has("fog"):
		env.fog_light_color = _col(e["fog"])
		env.fog_density = float(e.get("fog_density", 0.004))
		env.fog_sky_affect = 0.3
	var sd: Array = e.get("sun", [-42.0, 35.0])
	sun.rotation_degrees = Vector3(sd[0], sd[1], 0.0)
	sun.light_color = _col(e.get("sun_color"), Color("#fff1d6"))
	sun.light_energy = float(e.get("sun_energy", 1.4))
	if not _prism:
		_prism = _prism_mesh()
	for p in s["prims"]:
		if String(p["t"]) == "label":
			var lb := Label3D.new()
			lb.text = String(p.get("text", ""))
			lb.font_size = 96
			lb.outline_size = 24
			lb.pixel_size = float(p.get("px", 0.012))
			lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			lb.no_depth_test = true
			lb.modulate = _col(p.get("c"), Color.WHITE)
			lb.outline_modulate = Color(0, 0, 0, 0.85)
			lb.position = _v3(p.get("p"))
			holder.add_child(lb)
			for t in String(p.get("tag", "lbl")).split(","):
				if not tagged.has(t):
					tagged[t] = []
				tagged[t].append(lb)
			continue
		var mi := MeshInstance3D.new()
		var sz := _v3(p.get("s"), Vector3.ONE)
		match String(p["t"]):
			"box":
				var bm := BoxMesh.new()
				bm.size = sz
				mi.mesh = bm
			"cyl":
				var cm := CylinderMesh.new()
				cm.bottom_radius = sz.x * 0.5
				cm.top_radius = sz.x * 0.5 * float(p.get("top", 1.0))
				cm.height = sz.y
				cm.radial_segments = int(p.get("seg", 28))
				cm.rings = 1
				mi.mesh = cm
			"sphere":
				var spm := SphereMesh.new()
				spm.radius = sz.x * 0.5
				spm.height = sz.y if not p.get("hemi", false) else sz.y * 0.5
				spm.is_hemisphere = p.get("hemi", false)
				spm.radial_segments = 32
				spm.rings = 14
				mi.mesh = spm
				if absf(sz.z - sz.x) > 0.001:
					mi.scale = Vector3(1, 1, sz.z / sz.x)
			"prism":
				mi.mesh = _prism
				mi.scale = sz
			"torus":
				var tm := TorusMesh.new()
				tm.outer_radius = sz.x * 0.5
				tm.inner_radius = sz.x * 0.5 - sz.y
				tm.rings = 40
				tm.ring_segments = 10
				mi.mesh = tm
			"cap":
				var cp := CapsuleMesh.new()
				cp.radius = sz.x * 0.5
				cp.height = sz.y
				mi.mesh = cp
		mi.material_override = _mat(p)
		mi.position = _v3(p.get("p"))
		mi.rotation_degrees = _v3(p.get("r"))
		if float(p.get("a", 1.0)) < 1.0 or float(p.get("e", 0.0)) > 1.5:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mi)
		if p.has("tag"):
			for t in String(p["tag"]).split(","):
				if not tagged.has(t):
					tagged[t] = []
				tagged[t].append(mi)
	for l in s.get("lights", []):
		var node: Light3D
		if l.has("spot"):
			var sp := SpotLight3D.new()
			sp.spot_range = float(l.get("range", 12.0))
			sp.spot_angle = float(l["spot"])
			node = sp
		else:
			var ol := OmniLight3D.new()
			ol.omni_range = float(l.get("range", 8.0))
			ol.omni_attenuation = 1.4
			node = ol
		node.light_color = _col(l.get("c"), Color("#ffcf8a"))
		node.light_energy = float(l.get("e", 2.0))
		node.shadow_enabled = l.get("shadow", false)
		node.position = _v3(l.get("p"))
		node.rotation_degrees = _v3(l.get("r"), Vector3(-90, 0, 0))
		holder.add_child(node)
		if l.has("tag"):
			for t in String(l["tag"]).split(","):
				if not tagged.has(t):
					tagged[t] = []
				tagged[t].append(node)
	shi = 0
	_shot()

func _shot() -> void:
	var s: Dictionary = scenes[si]
	var sh: Dictionary = s["shots"][shi]
	for t in tagged:
		for n in tagged[t]:
			n.visible = true
	for t in sh.get("hide", []):
		for n in tagged.get(t, []):
			n.visible = false
	for t in tagged:
		if String(t).begins_with("only_") and String(t) != "only_" + String(sh["name"]):
			for n in tagged[t]:
				n.visible = false
	cam.fov = float(sh.get("fov", 45.0))
	cam.look_at_from_position(_v3(sh["cam"]), _v3(sh["target"]))
	env.tonemap_exposure = float(sh.get("exposure", s.get("env", {}).get("exposure", 1.0)))
	sun.light_energy = float(sh.get("sun_energy", s.get("env", {}).get("sun_energy", 1.4)))
	env.ambient_light_energy = float(sh.get("ambient", s.get("env", {}).get("ambient", 1.0)))
	wait = 0

func _process(_d: float) -> bool:
	if si >= scenes.size():
		return true
	wait += 1
	if wait == 10:
		var s: Dictionary = scenes[si]
		var sh: Dictionary = s["shots"][shi]
		var img := vp.get_texture().get_image()
		var path := OUT + String(s["id"]) + "_" + String(sh["name"]) + ".png"
		img.save_png(path)
		print("saved ", path)
		shi += 1
		if shi >= s["shots"].size():
			si += 1
			_build()
		else:
			_shot()
	return false
