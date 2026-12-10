class_name ClubTextures
extends RefCounted
## Issue #261: the surfaces the clubs are dressed in, painted in code so nothing has
## to be downloaded or generated elsewhere: wood planks, a checker dance floor, a
## patterned rug, velvet, tufted leather, brushed metal, speaker cloth and panelled
## walls. Each is an albedo and a normal map (Image.bump_map_to_normal_map from the
## same height), on a StandardMaterial3D that maps it world triplanar, so a box or a
## cylinder of any size takes it without UVs and two props side by side line up.
##
## Images are made once a session (they take a few ms each at TEX px) and shared by
## every material that uses them; materials are cached by their arguments.

const TEX := 256

static var _images := {}        ## key -> [albedo ImageTexture, normal ImageTexture]
static var _mats := {}          ## key -> StandardMaterial3D
## Issue #693: paint on a worker (a coming-down handoff turns it on). A texture not
## painted yet is a flat stand-in in its own colour at once, and the painting lands
## in the same ImageTexture a few frames later, so every material that shares it
## (copies too) picks it up. Off, a texture is painted where it is asked for.
static var async_paint := false
static var _tasks := {}         ## key -> WorkerThreadPool task id, while it paints


## Dark warm planks, `width` metres each (the texture repeats every 4 planks).
static func wood(tint := Color("#5a3a24"), width := 0.18, roughness := 0.62) -> StandardMaterial3D:
	return _mat("wood_%s_%s" % [tint.to_html(), width], func(): return _paint_wood(tint), 1.0 / (width * 4.0), roughness, 0.0, 0.6, tint)


## Black and cream squares `size` metres across with a thin grout.
static func checker(a := Color("#1a1716"), b := Color("#d8cbb0"), size := 0.6) -> StandardMaterial3D:
	return _mat("checker_%s_%s_%s" % [a.to_html(), b.to_html(), size], func(): return _paint_checker(a, b), 1.0 / (size * 2.0), 0.35, 0.0, 0.5, a.lerp(b, 0.5))


## A deco rug: a field, a border and a diamond lattice, `repeat` metres a tile.
static func rug(field := Color("#5a1e22"), line := Color("#c9a058"), repeat := 1.2) -> StandardMaterial3D:
	return _mat("rug_%s_%s_%s" % [field.to_html(), line.to_html(), repeat], func(): return _paint_rug(field, line), 1.0 / repeat, 0.95, 0.0, 0.3, field)


## Deep velvet: a fine nap with a soft sheen.
static func velvet(tint := Color("#6a1a24")) -> StandardMaterial3D:
	var m := _mat("velvet_" + tint.to_html(), func(): return _paint_velvet(tint), 3.0, 0.85, 0.0, 0.4, tint)
	m.rim_enabled = true
	m.rim = 0.35
	m.rim_tint = 0.6
	return m


## Button-tufted leather, `cell` metres between buttons.
static func leather(tint := Color("#3a1e16"), cell := 0.22) -> StandardMaterial3D:
	return _mat("leather_%s_%s" % [tint.to_html(), cell], func(): return _paint_leather(tint), 1.0 / (cell * 4.0), 0.45, 0.0, 1.2, tint)


## Brushed metal: fine streaks along X.
static func brushed(tint := Color("#8a8c90"), metallic := 0.85) -> StandardMaterial3D:
	return _mat("brushed_%s_%s" % [tint.to_html(), metallic], func(): return _paint_brushed(tint), 2.0, 0.32, metallic, 0.2, tint)


## Speaker cloth: a dark woven grille.
static func grille(tint := Color("#1c1c1e")) -> StandardMaterial3D:
	return _mat("grille_" + tint.to_html(), func(): return _paint_grille(tint), 6.0, 0.9, 0.0, 0.8, tint)


## Panelled wainscot: raised frames `panel` metres wide on a stained board.
static func panels(tint := Color("#4a2e1c"), panel := 1.2) -> StandardMaterial3D:
	return _mat("panels_%s_%s" % [tint.to_html(), panel], func(): return _paint_panels(tint), 1.0 / panel, 0.55, 0.0, 1.0, tint)


## Diamond plate: raised diamonds on steel, for a stage deck.
static func plate(tint := Color("#5a5c62")) -> StandardMaterial3D:
	return _mat("plate_" + tint.to_html(), func(): return _paint_plate(tint), 2.5, 0.38, 0.8, 1.2, tint)


## #269 cleanup: rusty hull plating: riveted steel plates, two to a `plate`-metre
## tile, rust blooming out of the seams and running down in streaks.
static func rust(tint := Color("#5a5450"), plate := 3.2) -> StandardMaterial3D:
	return _mat("rust_%s_%s" % [tint.to_html(), plate], func(): return _paint_rust(tint), 1.0 / plate, 0.82, 0.45, 1.1, tint)


## A work floor (AZ-406's port, PortFlair): steel floor plates `plate` metres
## across, four to a tile, scuffed along the way things are dragged, with oil
## stains and a scorch here and there.
static func shopfloor(tint := Color("#4a4640"), plate := 2.0) -> StandardMaterial3D:
	return _mat("shopfloor_%s_%s" % [tint.to_html(), plate], func(): return _paint_shopfloor(tint), 1.0 / (plate * 2.0), 0.62, 0.5, 0.7, tint)


## Poured concrete (AZ-406's port): slabs `slab` metres across, two to a tile,
## with joints, hairline cracks, pores and water stains.
static func concrete(tint := Color("#8a857c"), slab := 3.0) -> StandardMaterial3D:
	return _mat("concrete_%s_%s" % [tint.to_html(), slab], func(): return _paint_concrete(tint), 1.0 / (slab * 2.0), 0.9, 0.0, 0.6, tint)


## Hazard paint (AZ-406's port): diagonal stripes of `a` and `b`, `stripe` metres
## each, chipped at the edges.
static func hazard(a := Color("#e0b020"), b := Color("#1c1a18"), stripe := 0.25) -> StandardMaterial3D:
	return _mat("hazard_%s_%s_%s" % [a.to_html(), b.to_html(), stripe], func(): return _paint_hazard(a, b), 1.0 / (stripe * 8.0), 0.6, 0.3, 0.3, a.lerp(b, 0.5))


## A floor grating (AZ-406's port): flat bars `pitch` metres apart over the dark
## underneath, a cross bar every fourth.
static func grate(tint := Color("#5a5c60"), pitch := 0.06) -> StandardMaterial3D:
	return _mat("grate_%s_%s" % [tint.to_html(), pitch], func(): return _paint_grate(tint), 1.0 / (pitch * 16.0), 0.5, 0.7, 1.4, tint)


## #269 cleanup: a solar panel: navy cells `cell` metres across in a dark frame,
## the lines between them glowing `line` (emission from the same tile).
static func solar(line := Color("#3aa8ff"), cell := 0.5, energy := 1.4) -> StandardMaterial3D:
	var key := "solar_%s_%s_%s" % [line.to_html(), cell, energy]
	if _mats.has(key):
		return _mats[key]
	var m := _mat("solar_base_%s" % cell, func(): return _paint_solar(), 1.0 / (cell * 4.0), 0.5, 0.15, 0.6, Color("#0e1c3e")).duplicate() as StandardMaterial3D
	if not _images.has("solar_glow"):
		if async_paint:
			_images["solar_glow"] = ImageTexture.create_from_image(_flat(Color.BLACK))
			_tasks["solar_glow"] = WorkerThreadPool.add_task(ClubTextures._glow_job.bind(_images["solar_glow"]), false, "club texture")
		else:
			var g := _paint_solar_glow()
			g.generate_mipmaps()
			_images["solar_glow"] = ImageTexture.create_from_image(g)
	m.emission_enabled = true
	m.emission_texture = _images["solar_glow"]
	m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY     # only the lines glow
	m.emission = line
	m.emission_energy_multiplier = energy
	_mats[key] = m
	return m


## #269 cleanup: the same material mapped in the mesh's own space instead of the
## world's, for things that move (the barge): world triplanar slides the pattern
## across a moving hull. Cached per material.
static func local(m: StandardMaterial3D) -> StandardMaterial3D:
	var key := "local_%d" % m.get_instance_id()
	if _mats.has(key):
		return _mats[key]
	var l := m.duplicate() as StandardMaterial3D
	l.uv1_world_triplanar = false
	_mats[key] = l
	return l


## Emission on top of any of these (a glowing edge, a lit sign), not cached.
static func glow(color: Color, energy := 3.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color.darkened(0.5)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


## Light that adds itself on (a beam of haze, a lens flare), not cached.
static func beam(color: Color, alpha := 0.18) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	m.proximity_fade_enabled = true
	m.proximity_fade_distance = 0.6
	return m


# ------------------------------------------------------------------ materials

static func _mat(key: String, paint: Callable, scale: float, roughness: float, metallic: float, normal_depth: float,
		hint := Color(0.5, 0.5, 0.5)) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var texs: Array = _images.get(key, [])
	if texs.is_empty():
		if async_paint:
			texs = [ImageTexture.create_from_image(_flat(hint)), ImageTexture.create_from_image(_flat(Color(0.5, 0.5, 1.0)))]
			_tasks[key] = WorkerThreadPool.add_task(ClubTextures._paint_job.bind(key, paint, texs), false, "club texture")
		else:
			var imgs := _bake(paint.call())
			texs = [ImageTexture.create_from_image(imgs[0]), ImageTexture.create_from_image(imgs[1])]
		_images[key] = texs
	var m := StandardMaterial3D.new()
	m.albedo_texture = texs[0]
	m.normal_enabled = normal_depth > 0.0
	m.normal_texture = texs[1]
	m.normal_scale = normal_depth
	m.roughness = roughness
	m.metallic = metallic
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_triplanar_sharpness = 4.0
	m.uv1_scale = Vector3.ONE * scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mats[key] = m
	return m


## [albedo, height] Images to [albedo, normal], mipmapped (any thread).
static func _bake(out: Array) -> Array:
	var h: Image = out[1]
	h.bump_map_to_normal_map(4.0)
	h.generate_mipmaps()
	(out[0] as Image).generate_mipmaps()
	return [out[0], h]


## A tiny one-colour image: the stand-in till the painting lands.
static func _flat(c: Color) -> Image:
	var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	img.fill(Color(c.r, c.g, c.b, 1.0))
	return img


## Issue #693, on a worker: paints, then hands the images to the main thread.
static func _paint_job(key: String, paint: Callable, texs: Array) -> void:
	ClubTextures._land.call_deferred(key, texs, _bake(paint.call()))


static func _glow_job(tex: ImageTexture) -> void:
	var g := _paint_solar_glow()
	g.generate_mipmaps()
	ClubTextures._land.call_deferred("solar_glow", [tex], [g])


## Main thread: the painted images into the textures every material already holds.
static func _land(key: String, texs: Array, imgs: Array) -> void:
	for i in texs.size():
		(texs[i] as ImageTexture).set_image(imgs[i])
	if _tasks.has(key):
		WorkerThreadPool.wait_for_task_completion(_tasks[key])
		_tasks.erase(key)


## Whether any texture is still being painted.
static func painting() -> bool:
	return not _tasks.is_empty()


# ------------------------------------------------------------------ painting
# Each returns [albedo, height], both TEX x TEX and seamless (every pattern repeats
# a whole number of times across the tile, and the noise is sampled tileable).

static func _noise(seed: int, freq: float, octaves := 3) -> Image:
	var n := FastNoiseLite.new()
	n.seed = seed
	n.frequency = freq
	n.fractal_octaves = octaves
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	return n.get_seamless_image(TEX, TEX)


static func _pair() -> Array:
	return [Image.create(TEX, TEX, false, Image.FORMAT_RGBA8), Image.create(TEX, TEX, false, Image.FORMAT_RGBA8)]


static func _gray(v: float) -> Color:
	v = clampf(v, 0.0, 1.0)
	return Color(v, v, v)


static func _paint_wood(tint: Color) -> Array:
	var out := _pair()
	var grain := _noise(7, 0.02, 4)
	var fine := _noise(19, 0.12, 2)
	var planks := 4
	var pw := TEX / planks
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var shade: Array = []
	var shift: Array = []
	for i in planks:
		shade.append(rng.randf_range(-0.12, 0.12))
		shift.append(rng.randi_range(0, TEX - 1))
	for y in TEX:
		for x in TEX:
			var p := x / pw
			var u := x % pw
			var g := grain.get_pixel(x, (y + int(shift[p])) % TEX).r
			var f := fine.get_pixel(x, y).r
			var streak := 0.5 + 0.5 * sin((float(u) * 0.55 + g * 5.0) * 1.3)
			var v := 1.0 + float(shade[p]) + (streak - 0.5) * 0.16 + (f - 0.5) * 0.05
			var seam := u < 2 or (y + int(shift[p])) % TEX < 2
			var c := tint * v
			if seam:
				c = tint.darkened(0.6)
			c.a = 1.0
			out[0].set_pixel(x, y, c)
			out[1].set_pixel(x, y, _gray(0.15 if seam else 0.55 + streak * 0.015))
	return out


static func _paint_checker(a: Color, b: Color) -> Array:
	var out := _pair()
	var wear := _noise(3, 0.03, 3)
	var half := TEX / 2
	for y in TEX:
		for x in TEX:
			var on := ((x / half) + (y / half)) % 2 == 0
			var gx := mini(x % half, half - 1 - x % half)
			var gy := mini(y % half, half - 1 - y % half)
			var grout := mini(gx, gy) < 2
			var w := wear.get_pixel(x, y).r
			var c: Color = (a if on else b) * (0.92 + w * 0.16)
			if grout:
				c = Color("#2a2622")
			c.a = 1.0
			out[0].set_pixel(x, y, c)
			out[1].set_pixel(x, y, _gray(0.2 if grout else 0.6))
	return out


static func _paint_rug(field: Color, line: Color) -> Array:
	var out := _pair()
	var nap := _noise(11, 0.25, 2)
	for y in TEX:
		for x in TEX:
			var u := float(x) / TEX
			var v := float(y) / TEX
			# A diamond lattice (two diagonal line sets) and a ring in each cell.
			var d1 := absf(fposmod(u + v, 0.5) - 0.25)
			var d2 := absf(fposmod(u - v, 0.5) - 0.25)
			var lattice := minf(d1, d2) < 0.012
			var cx := fposmod(u, 0.5) - 0.25
			var cy := fposmod(v + 0.25, 0.5) - 0.25
			var ring := absf(sqrt(cx * cx + cy * cy) - 0.08) < 0.01
			var n := nap.get_pixel(x, y).r
			var c := field * (0.85 + n * 0.3)
			if lattice or ring:
				c = line * (0.85 + n * 0.2)
			c.a = 1.0
			out[0].set_pixel(x, y, c)
			out[1].set_pixel(x, y, _gray(0.45 + n * 0.2))
	return out


static func _paint_velvet(tint: Color) -> Array:
	var out := _pair()
	var nap := _noise(23, 0.35, 2)
	var crush := _noise(29, 0.015, 3)
	for y in TEX:
		for x in TEX:
			var n := nap.get_pixel(x, y).r
			var k := crush.get_pixel(x, y).r
			var c := tint * (0.75 + k * 0.45 + n * 0.1)
			c.a = 1.0
			out[0].set_pixel(x, y, c)
			out[1].set_pixel(x, y, _gray(0.4 + n * 0.3))
	return out


static func _paint_leather(tint: Color) -> Array:
	var out := _pair()
	var pores := _noise(31, 0.4, 2)
	var cells := 4
	var cw := float(TEX) / cells
	for y in TEX:
		for x in TEX:
			# Distance to the nearest button on a diamond grid (offset every other row).
			var row := floori(y / cw)
			var ox := cw * 0.5 if row % 2 == 1 else 0.0
			var bx := fposmod(x + ox, cw) - cw * 0.5
			var by := fposmod(float(y), cw) - cw * 0.5
			var d := sqrt(bx * bx + by * by) / (cw * 0.5)
			var dome := clampf(1.0 - d, 0.0, 1.0)
			var pore := pores.get_pixel(x, y).r
			var h := pow(dome, 0.6) * 0.8 + pore * 0.06
			var button := d > 0.9 or d < 0.08
			var c := tint * (0.55 + dome * 0.6 + pore * 0.08)
			if d < 0.08:
				c = tint.darkened(0.7)
			c.a = 1.0
			out[0].set_pixel(x, y, c)
			out[1].set_pixel(x, y, _gray(0.05 if button else h))
	return out


static func _paint_brushed(tint: Color) -> Array:
	var out := _pair()
	var n := FastNoiseLite.new()
	n.seed = 41
	n.frequency = 0.5
	var streaks := Image.create(TEX, TEX, false, Image.FORMAT_RGBA8)
	for y in TEX:
		var row := n.get_noise_1d(y * 3.1) * 0.5 + 0.5
		for x in TEX:
			streaks.set_pixel(x, y, _gray(row))
	var blot := _noise(43, 0.02, 3)
	for y in TEX:
		for x in TEX:
			var s := streaks.get_pixel(x, y).r
			var b := blot.get_pixel(x, y).r
			var c := tint * (0.85 + s * 0.2 + (b - 0.5) * 0.1)
			c.a = 1.0
			out[0].set_pixel(x, y, c)
			out[1].set_pixel(x, y, _gray(0.5 + s * 0.08))
	return out


static func _paint_grille(tint: Color) -> Array:
	var out := _pair()
	var cell := 8
	for y in TEX:
		for x in TEX:
			var u := x % cell - cell * 0.5 + 0.5
			var v := y % cell - cell * 0.5 + 0.5
			var hole := u * u + v * v < 6.0
			var c := tint.darkened(0.7) if hole else tint * 1.15
			c.a = 1.0
			out[0].set_pixel(x, y, c)
			out[1].set_pixel(x, y, _gray(0.1 if hole else 0.6))
	return out


static func _paint_panels(tint: Color) -> Array:
	var out := _pair()
	var grain := _noise(53, 0.03, 4)
	var frame := 18
	var bevel := 6
	for y in TEX:
		for x in TEX:
			var g := grain.get_pixel(x, (y * 3) % TEX).r
			var ex := mini(x, TEX - 1 - x)
			var ey := mini(y, TEX - 1 - y)
			var e := mini(ex, ey)
			var h := 0.7
			var shade := 1.0
			if e < frame:
				h = 0.85
				shade = 1.08
			elif e < frame + bevel:
				var k := float(e - frame) / bevel
				h = lerpf(0.85, 0.45, k)
				shade = 0.8 if ex < ey else 0.95
			else:
				h = 0.5
				shade = 0.92
			if e < 2:
				h = 0.1
				shade = 0.4
			var c := tint * (shade + (g - 0.5) * 0.25)
			c.a = 1.0
			out[0].set_pixel(x, y, c)
			out[1].set_pixel(x, y, _gray(h))
	return out


static func _paint_plate(tint: Color) -> Array:
	var out := _pair()
	var scuff := _noise(61, 0.05, 3)
	var cell := TEX / 8
	for y in TEX:
		for x in TEX:
			var row := y / cell
			var ox := cell / 2 if row % 2 == 1 else 0
			var u := float((x + ox) % cell) / cell - 0.5
			var v := float(y % cell) / cell - 0.5
			# A diamond leaning one way on even rows, the other on odd ones.
			var a := u * 0.7 + v * 0.7 if row % 2 == 0 else u * 0.7 - v * 0.7
			var b := -u * 0.7 + v * 0.7 if row % 2 == 0 else u * 0.7 + v * 0.7
			var on := absf(a) < 0.32 and absf(b) < 0.07
			var w := scuff.get_pixel(x, y).r
			var c := tint * (0.85 + w * 0.25) * (1.25 if on else 1.0)
			c.a = 1.0
			out[0].set_pixel(x, y, c)
			out[1].set_pixel(x, y, _gray(0.85 if on else 0.4))
	return out


## #269 cleanup: steel plates with a seam and a row of rivets round each, rust in
## patches that grow out of the seams, and streaks running down from them.
static func _paint_rust(tint: Color) -> Array:
	var out := _pair()
	var patch := _noise(71, 0.018, 4)
	var pit := _noise(73, 0.15, 2)
	var streak := _noise(79, 0.05, 2)
	var orange := Color("#8a4a22")
	var dark := Color("#4a2a18")
	var plates := 2
	var pw := TEX / plates
	for y in TEX:
		for x in TEX:
			var u := x % pw
			var v := (y + (pw / 2 if (x / pw) % 2 == 1 else 0)) % pw
			var e := mini(mini(u, pw - 1 - u), mini(v, pw - 1 - v))
			var seam := e < 2
			var rivet := e >= 5 and e <= 8 and (u + v) % 14 < 4 and (e == 6 or e == 7)
			var near_seam := clampf(1.0 - float(e) / 40.0, 0.0, 1.0)
			# Streaks: noise squeezed across x and stretched down y, so they run.
			var s := streak.get_pixel((x * 5) % TEX, (y / 3) % TEX).r
			var r := clampf((patch.get_pixel(x, y).r - 0.48) * 4.0 + near_seam * 0.6 + (s - 0.55) * 1.2, 0.0, 1.0)
			var p := pit.get_pixel(x, y).r
			var c := tint * (0.85 + p * 0.3)
			c = c.lerp(orange * (0.8 + p * 0.4), r * 0.85)
			c = c.lerp(dark, clampf(r - 0.6, 0.0, 1.0) * 1.5)
			var h := 0.55 - r * 0.15 * p
			if seam:
				c = c.darkened(0.55)
				h = 0.15
			elif rivet:
				c = c.lightened(0.12)
				h = 0.9
			c.a = 1.0
			out[0].set_pixel(x, y, c)
			out[1].set_pixel(x, y, _gray(h))
	return out


## #269 cleanup: 4 x 4 navy cells a tile, each with a faint crystal grain and two thin
## bus bars, in a dark frame.
static func _paint_solar() -> Array:
	var out := _pair()
	var grain := _noise(83, 0.2, 2)
	var navy := Color("#0e1c3e")
	var cell := TEX / 4
	for y in TEX:
		for x in TEX:
			var u := x % cell
			var v := y % cell
			var e := mini(mini(u, cell - 1 - u), mini(v, cell - 1 - v))
			var g := grain.get_pixel(x, y).r
			var c := navy * (0.85 + g * 0.35)
			var h := 0.6
			if e < 3:
				c = Color("#05080f")
				h = 0.3
			elif u == cell / 3 or u == cell * 2 / 3:
				c = navy.lightened(0.25)
				h = 0.65
			c.a = 1.0
			out[0].set_pixel(x, y, c)
			out[1].set_pixel(x, y, _gray(h))
	return out


## #269 cleanup: the glow of the solar tile: a thin bright line down the middle of
## each gap between cells (thin, so far off it doesn't wash the navy out).
static func _paint_solar_glow() -> Image:
	var img := Image.create(TEX, TEX, false, Image.FORMAT_RGBA8)
	var cell := TEX / 4
	for y in TEX:
		for x in TEX:
			var u := x % cell
			var v := y % cell
			var d := float(mini(mini(u, cell - 1 - u), mini(v, cell - 1 - v)))
			var k := clampf(1.0 - d / 1.5, 0.0, 1.0)
			img.set_pixel(x, y, _gray(k))
	return img


## Steel floor plates, 2 x 2 a tile: seams, a bolt in each corner, drag scuffs
## along x, dark oil blots and a few scorches.
static func _paint_shopfloor(tint: Color) -> Array:
	var out := _pair()
	var grime := _noise(101, 0.02, 4)
	var blot := _noise(103, 0.035, 2)
	var scuff := _noise(107, 0.09, 2)
	var pw := TEX / 2
	var oil := Color("#14110e")
	for y in TEX:
		for x in TEX:
			var u := x % pw
			var v := y % pw
			var e := mini(mini(u, pw - 1 - u), mini(v, pw - 1 - v))
			var corner := maxi(mini(u, pw - 1 - u), mini(v, pw - 1 - v))
			var bolt := e >= 5 and e <= 8 and corner <= 8
			var g := grime.get_pixel(x, y).r
			# Scuffs: noise stretched along x, so they read as drag marks.
			var s := scuff.get_pixel((x / 6) % TEX, (y * 3) % TEX).r
			var c := tint * (0.78 + g * 0.4)
			c = c.lightened(clampf((s - 0.62) * 1.6, 0.0, 0.25))
			var o := clampf((blot.get_pixel(x, y).r - 0.72) * 5.0, 0.0, 1.0)
			c = c.lerp(oil, o * 0.45)
			var h := 0.55 + (s - 0.5) * 0.08
			if e < 2:
				c = c.darkened(0.6)
				h = 0.1
			elif bolt:
				c = c.lightened(0.18)
				h = 0.95
			c.a = 1.0
			out[0].set_pixel(x, y, c)
			out[1].set_pixel(x, y, _gray(h))
	return out


## Concrete slabs, 2 x 2 a tile: a joint round each, pores, stains and cracks
## (thin dark lines where two noises cross).
static func _paint_concrete(tint: Color) -> Array:
	var out := _pair()
	var cloud := _noise(111, 0.012, 4)
	var pore := _noise(113, 0.2, 2)
	var crack := _noise(117, 0.022, 3)
	var pw := TEX / 2
	for y in TEX:
		for x in TEX:
			var u := x % pw
			var v := y % pw
			var e := mini(mini(u, pw - 1 - u), mini(v, pw - 1 - v))
			var w := cloud.get_pixel(x, y).r
			var p := pore.get_pixel(x, y).r
			var c := tint * (0.8 + w * 0.36)
			c = c.darkened(clampf((p - 0.72) * 2.0, 0.0, 0.3))
			var k := absf(crack.get_pixel(x, y).r - 0.5)
			var cracked := k < 0.006 and w > 0.5
			var h := 0.6 - clampf((p - 0.72) * 1.5, 0.0, 0.2)
			if e < 2:
				c = c.darkened(0.45)
				h = 0.2
			elif cracked:
				c = c.darkened(0.5)
				h = 0.25
			c.a = 1.0
			out[0].set_pixel(x, y, c)
			out[1].set_pixel(x, y, _gray(h))
	return out


## Diagonal stripes, four pairs a tile, with paint chipped off along their edges.
static func _paint_hazard(a: Color, b: Color) -> Array:
	var out := _pair()
	var chip := _noise(121, 0.12, 2)
	var wear := _noise(123, 0.03, 3)
	var band := TEX / 4
	var steel := Color("#55575a")
	for y in TEX:
		for x in TEX:
			var t := (x + y) % band
			var first := t < band / 2
			var edge := mini(t % (band / 2), band / 2 - 1 - t % (band / 2))
			var c := a if first else b
			var w := wear.get_pixel(x, y).r
			c = c * (0.82 + w * 0.3)
			var chipped := chip.get_pixel(x, y).r > 0.74 - clampf(1.0 - edge / 5.0, 0.0, 1.0) * 0.12
			var h := 0.6
			if chipped:
				c = steel * (0.8 + w * 0.3)
				h = 0.45
			c.a = 1.0
			out[0].set_pixel(x, y, c)
			out[1].set_pixel(x, y, _gray(h))
	return out


## Grating: sixteen bars a tile along y, a cross bar every quarter tile, dark between.
static func _paint_grate(tint: Color) -> Array:
	var out := _pair()
	var wear := _noise(127, 0.06, 2)
	var pitch := TEX / 16
	var cross := TEX / 4
	var gap := Color("#0c0c0d")
	for y in TEX:
		for x in TEX:
			var bar := x % pitch < pitch / 2 or y % cross < 5
			var c := tint * (0.85 + wear.get_pixel(x, y).r * 0.3) if bar else gap
			c.a = 1.0
			out[0].set_pixel(x, y, c)
			out[1].set_pixel(x, y, _gray(0.85 if bar else 0.1))
	return out
