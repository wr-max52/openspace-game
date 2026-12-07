extends Control
## Issue #1124: an upgrade's ranks on the skill tree (Settings > Player > Skills):
## one small square a rank, filled for each one bought, in the HUD colour. Redraws
## only when the rank changes. Preloaded, not a class_name (headless runs only
## learn new class names after an import).

const PIP := 7.0
const GAP := 3.0

var have := 0
var ink := Color(0, 0, 0, 0)            ## the lane's colour; unset: the HUD colour
var of := 3
var _sig := ""


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	custom_minimum_size = Vector2(3.0 * (PIP + GAP), PIP + 2.0)


func show_rank(n: int, m: int) -> void:
	have = n
	of = maxi(1, m)
	custom_minimum_size.x = float(of) * (PIP + GAP)
	var sig := "%d/%d:%s:%s" % [n, m, RetroUI.accent.to_html(), ink.to_html()]
	if sig != _sig:
		_sig = sig
		queue_redraw()


func _draw() -> void:
	var col := ink if ink.a > 0.0 else RetroUI.accent
	var y := (size.y - PIP) * 0.5
	for i in of:
		var r := Rect2(float(i) * (PIP + GAP), y, PIP, PIP)
		if i < have:
			draw_rect(r, col)
		else:
			draw_rect(r.grow(-0.5), Color(col, 0.45), false, 1.0)
