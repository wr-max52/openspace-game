class_name CommunityBuilderPanel
extends CanvasLayer
## Issue #1188: what the game's builders share. The stall keeper's
## (CommunityNpcPanel, #147) and the planet's (PlanetBuilderPanel) both sit on it;
## the next builder is its pages, its checks and its file.
##
##   the frame       a panel in the middle of the screen, a title, the pages as
##                   tabs, a bar along the bottom (the builder's buttons, Close)
##                   and a status line; it fits the window, the smallest too
##   the game        paused while it is open, the mouse shown, Esc (or a pad's
##                   B) closes it; a pad's shoulder buttons turn the pages
##   a change        every control calls _changed: read the controls into the
##                   file (_pull, which keeps the draft), then the checks again
##   the checks      what is wrong, in plain words (✓ ready, or a ✗ line each)
##   the send page   where it goes, the checks, the builder's buttons, the file
##
## A builder overrides _pages, _bar, _pull, _validate, _where_text and _file_text,
## and opens with _show after filling its controls.

signal closed

const SIZE := Vector2(820, 660)
const INK_DIM := Color(1, 1, 1, 0.55)
const RED := Color("#e07060")
const GREEN := Color("#6ee07a")
const GOLD := Color("#d8b878")

var errors: Array = []               ## the builder's checks, as of the last change
var tabs: TabContainer
var status: Label
var _panel: PanelContainer
var _title: Label
var _f: Dictionary = {}              ## field -> its control
var _checks: VBoxContainer
var _file: TextEdit
var _where: Label
var _loading := false
var _was_mouse := Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	name = _builder_name()
	layer = 9
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.06, 0.06, 0.97)
	sb.border_color = Color("#b08e50")
	sb.set_border_width_all(1)
	for side in ["left", "right", "top", "bottom"]:
		sb.set("content_margin_" + side, 14)
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_panel.add_child(v)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 18)
	v.add_child(_title)
	tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.tab_changed.connect(func(_i): _refresh_checks())
	v.add_child(tabs)
	for page in _pages():
		tabs.add_child(page)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	v.add_child(h)
	_bar(h)
	var close_b := Button.new()
	close_b.text = _close_text()
	close_b.pressed.connect(close)
	h.add_child(close_b)
	status = Label.new()
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_color_override("font_color", INK_DIM)
	h.add_child(status)
	get_viewport().size_changed.connect(func(): if visible: _fit())
	visible = false


# ------------------------------------------------------------------ what a builder overrides

func _builder_name() -> String:
	return "CommunityBuilderPanel"


## The pages, in order: each a Control named for its tab.
func _pages() -> Array:
	return []


## The builder's buttons on the bottom bar, before Close.
func _bar(_h: HBoxContainer) -> void:
	pass


func _close_text() -> String:
	return "Close"


## Read the controls into the file and keep the draft.
func _pull() -> void:
	pass


## After a change has been read in, before the checks (counts, previews).
func _after_pull() -> void:
	pass


## What is wrong with the file: [{ field, text }], [] when it is good.
func _validate() -> Array:
	return []


## Whether there is a file to check yet.
func _has_file() -> bool:
	return true


func _where_text() -> String:
	return ""


func _file_text() -> String:
	return ""


## The checks have just been shown (enable a send button, say).
func _checked() -> void:
	pass


# ------------------------------------------------------------------ open and close

## Show the builder on the first page with the game paused. The builder has
## filled its controls first.
func _show(title: String) -> void:
	_fit()
	_title.text = title
	tabs.current_tab = 0
	status.text = ""
	visible = true
	_was_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	_refresh_checks()
	_focus_page.call_deferred()


func close() -> void:
	if not visible:
		return
	_pull()
	visible = false
	get_tree().paused = false
	Input.mouse_mode = _was_mouse
	closed.emit()


func _process(_dt: float) -> void:
	if visible and Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


## A pad: the shoulder buttons turn the pages (the d-pad and A move and press,
## Godot's own ui_ actions; B is ui_cancel).
func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventJoypadButton) or not event.pressed:
		return
	var step := 0
	if event.button_index == JOY_BUTTON_LEFT_SHOULDER:
		step = -1
	elif event.button_index == JOY_BUTTON_RIGHT_SHOULDER:
		step = 1
	if step == 0 or tabs.get_tab_count() == 0:
		return
	tabs.current_tab = posmod(tabs.current_tab + step, tabs.get_tab_count())
	get_viewport().set_input_as_handled()
	_focus_page.call_deferred()


## The first control on the page in front takes the focus, so a pad can move.
func _focus_page() -> void:
	if not visible or not is_inside_tree():
		return
	var page := tabs.get_current_tab_control()
	var first := _first_focusable(page) if page != null else null
	if first != null:
		first.grab_focus()


static func _first_focusable(n: Node) -> Control:
	for c in n.get_children():
		if c is Control and (c as Control).visible:
			if (c as Control).focus_mode == Control.FOCUS_ALL and not (c is BaseButton and (c as BaseButton).disabled):
				return c
			var deeper := _first_focusable(c)
			if deeper != null:
				return deeper
	return null


## The panel fits the window (at most SIZE), centred.
func _fit() -> void:
	var vp := get_viewport().get_visible_rect().size if is_inside_tree() else SIZE
	var s := Vector2(minf(SIZE.x, vp.x - 40.0), minf(SIZE.y, vp.y - 40.0))
	_panel.custom_minimum_size = s
	_panel.size = s
	_panel.position = (vp - s) * 0.5


# ------------------------------------------------------------------ a change and the checks

func _changed() -> void:
	if _loading:
		return
	_pull()
	_after_pull()
	_refresh_checks()


func _refresh_checks() -> void:
	if _checks == null or not _has_file():
		return
	errors = _validate()
	show_checks(_checks, errors)
	_where.text = _where_text()
	_file.text = _file_text()
	_checked()


## The checks as lines in `box`: "✓ Ready to send." or a red "✗" line for each.
static func show_checks(box: VBoxContainer, errs: Array, ready_text := "✓  Ready to send.") -> void:
	for c in box.get_children():
		c.queue_free()
	if errs.is_empty():
		var ok := Label.new()
		ok.text = ready_text
		ok.add_theme_color_override("font_color", GREEN)
		box.add_child(ok)
	for e in errs:
		var l := Label.new()
		l.text = "✗  " + str(e.text)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_color_override("font_color", RED)
		box.add_child(l)


## The send page's frame: where it goes, the checks, then a row for the builder's
## buttons (returned), then "The file" as it will go in.
func _send_frame(page: VBoxContainer, file_heading := "The file") -> HBoxContainer:
	_where = _label("")
	_where.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(_where)
	_checks = VBoxContainer.new()
	page.add_child(_checks)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	page.add_child(h)
	page.add_child(_heading(file_heading))
	_file = TextEdit.new()
	_file.editable = false
	_file.custom_minimum_size = Vector2(0, 260)
	page.add_child(_file)
	return h


# ------------------------------------------------------------------ controls

## A page that scrolls: the ScrollContainer, its VBox the page's first child.
func _scroll(title: String) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	scroll.add_child(v)
	return scroll


func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l


func _heading(text: String) -> Label:
	var l := _label(text)
	l.add_theme_color_override("font_color", GOLD)
	return l


func _dim(text: String) -> Label:
	var l := _label(text)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", INK_DIM)
	return l


## A dropdown for `field`: items [[value, label]]. Picking one is a change.
func _options(field: String, items: Array) -> OptionButton:
	var ob := OptionButton.new()
	ob.custom_minimum_size = Vector2(260, 0)
	for it in items:
		ob.add_item(str(it[1]))
		ob.set_item_metadata(ob.item_count - 1, it[0])
	ob.item_selected.connect(func(_i): _changed())
	_f[field] = ob
	return ob


func _select(ob: OptionButton, value) -> void:
	for i in ob.item_count:
		if str(ob.get_item_metadata(i)) == str(value) or (value is float and str(ob.get_item_metadata(i)) == str(int(value))):
			ob.select(i)
			return
