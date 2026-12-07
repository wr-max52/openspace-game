class_name LevelBadge
extends Control
## Issue #1123: the level badge on the HUD banner, left of the credits. A flat,
## minimal silhouette of the logo's hat and goggles in the HUD colour, the level
## cut out of the hat's crown, and a thin bar under the goggles filling to the
## next level. No other numbers.
##
## Drawn in code, every shape in one triangle batch (render rules), and only
## redrawn when the level, the bar's step or the HUD colour changes. RetroHud
## calls show_level(); the badge only draws. Numbers: content/look/ui.json
## "level_badge".

const LOOK_KEY := "level_badge"
const BOX := Vector2(44, 32)           ## the design box the shapes are laid out in

## The hat's crown (a fedora's pinched top) and brim, and the goggles, in BOX units.
const CROWN := [Vector2(10, 13), Vector2(12.5, 2), Vector2(18, 0.5), Vector2(22, 2.5),
	Vector2(26, 0.5), Vector2(31.5, 2), Vector2(34, 13)]
const BRIM := [Vector2(1, 15), Vector2(6, 12.5), Vector2(38, 12.5), Vector2(43, 15),
	Vector2(38, 17), Vector2(6, 17)]
const LENS_L := Vector2(16, 21.5)
const LENS_R := Vector2(28, 21.5)
const LENS_R_PX := 4.0
const BRIDGE := Rect2(19, 20.5, 6, 2)
const BAR := Rect2(7, 28, 30, 2)

var level := 1
var frac := 0.0                        ## 0..1 through this level
var _sig := ""


func _init() -> void:
	name = "LevelBadge"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_SHRINK_END
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	custom_minimum_size = BOX
	tooltip_text = "Level"


static func cfg() -> Dictionary:
	return RetroUI.ui().get(LOOK_KEY, {})


## How many of the bar's steps are lit at `f` (the redraw only follows steps).
static func lit(f: float) -> int:
	var n := maxi(1, int(cfg().get("bar_steps", 24)))
	return clampi(floori(clampf(f, 0.0, 1.0) * n), 0, n)


## Show `lvl` and `f` (0..1 to the next); redraws only when something it draws changed.
func show_level(lvl: int, f: float) -> void:
	level = lvl
	frac = clampf(f, 0.0, 1.0)
	var sig := "%d:%d:%s" % [lvl, lit(frac), RetroUI.accent.to_html()]
	if sig != _sig:
		_sig = sig
		queue_redraw()


func _draw() -> void:
	var c := cfg()
	var k := minf(size.x / BOX.x, size.y / BOX.y)
	var off := (size - BOX * k) * 0.5
	var ink := RetroUI.accent
	var track := Color(ink, float(c.get("track_alpha", 0.25)))
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	_poly(pts, cols, CROWN, ink, k, off)
	_poly(pts, cols, BRIM, ink, k, off)
	_disc(pts, cols, LENS_L, LENS_R_PX, ink, k, off)
	_disc(pts, cols, LENS_R, LENS_R_PX, ink, k, off)
	_rect(pts, cols, BRIDGE, ink, k, off)
	_rect(pts, cols, BAR, track, k, off)
	var fill := float(lit(frac)) / float(maxi(1, int(c.get("bar_steps", 24))))
	if fill > 0.0:
		_rect(pts, cols, Rect2(BAR.position, Vector2(BAR.size.x * fill, BAR.size.y)), ink, k, off)
	CockpitDash.tris(self, pts, cols)
	# The level, cut out of the crown in the banner's black.
	var font := RetroUI.font("Bold")
	var fs := int(round(float(c.get("number_size", 12)) * k))
	var t := str(level)
	var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var mid := off + Vector2(22, 8) * k
	var base := mid.y + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5
	draw_string(font, Vector2(mid.x - w * 0.5, base), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.92))


static func _poly(pts: PackedVector2Array, cols: PackedColorArray, poly: Array, col: Color, k: float, off: Vector2) -> void:
	var p := PackedVector2Array()
	for v in poly:
		p.append(off + (v as Vector2) * k)
	var idx := Geometry2D.triangulate_polygon(p)
	for i in idx:
		pts.append(p[i])
		cols.append(col)


static func _disc(pts: PackedVector2Array, cols: PackedColorArray, at: Vector2, r: float, col: Color, k: float, off: Vector2) -> void:
	var seg := 14
	var c := off + at * k
	for i in seg:
		var a0 := TAU * float(i) / seg
		var a1 := TAU * float(i + 1) / seg
		pts.append(c)
		pts.append(c + Vector2(cos(a0), sin(a0)) * r * k)
		pts.append(c + Vector2(cos(a1), sin(a1)) * r * k)
		for j in 3:
			cols.append(col)


static func _rect(pts: PackedVector2Array, cols: PackedColorArray, r: Rect2, col: Color, k: float, off: Vector2) -> void:
	var a := off + r.position * k
	var b := off + r.end * k
	for p in [a, Vector2(b.x, a.y), b, a, b, Vector2(a.x, b.y)]:
		pts.append(p)
		cols.append(col)
