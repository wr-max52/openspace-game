class_name PlanetBuilderPanel
extends CommunityBuilderPanel
## Issue #1188: the planet builder. Opened with Z by a free orbit's beacon in a
## frontier system's open space (SpaceTravel.chart_orbit, ShipPilot). Five pages,
## each a pick from what the game already has:
##
##   World           the kind of world, its colours, bands and a ring, and the
##                   ball as the system chart draws it
##   Town            one main town of four (CommunityPlanet's template): kinds
##                   that do not fit the world greyed out with the reason; the
##                   generated town's size; the style (a preset or words);
##                   Reroll layout; the town from above, as the map draws it
##   Cantina         club night, who plays (greyed when it does not fit), the
##                   mix, the owner's look (she is a new owner made for it)
##   Name            your handle and the planet's name (empty: the name engine's)
##   Check & send    every check (CommunityPlanet.validate) in plain words, the
##                   file as it will go in, Try it (#1189: in your game at once,
##                   and you in orbit over it), Remove from my game, Connect
##                   GitHub and Send (#1193: a pull request from your account
##                   with the file, two pictures and a planet sheet; again
##                   while it is open, it is updated), Export file and Copy file
##
## Every change is kept as the orbit's draft (CommunityPlanet.save_draft), so
## coming back to the orbit carries on. The game is paused while it is open. The
## previews are drawn once per change, never per frame (docs/RENDER_RULES.md).
## The labels and limits are data: community.json "planets" (and its "builder").

const MAP_WAIT := 0.15               ## seconds after the last change before the town map is rebuilt

signal tried(planet: Dictionary)     ## issue #1189: Try it was pressed (the builder is closed): PlanetTry.go
signal removed(planet: Dictionary)   ## issue #1189: Remove from my game was pressed (the file goes right after)
signal sent(planet: Dictionary, url: String)   ## issue #1193: its pull request is open (or updated)

var planet: Dictionary = {}          ## the file being made
var others: Array = []               ## the planet files already in (their ids are taken)
var authored: Array = []             ## the manifest's planet ids
var _files: Array = []               ## the planet files in the folder, read when it opens
var try_button: Button
var remove_button: Button            ## issue #1189: shown while this orbit's planet is in your game
var send_button: Button              ## issue #1193: the game opens the pull request for you
var connect_box: GitHubConnectBox    ## issue #1193: connect GitHub, on the Check & send page
var sent_row: HBoxContainer          ## "Sent" and Open on GitHub, after a send
var sent_url := ""
var _sent_label: Label
var _sending := false
var ball: Control                   ## the World page's preview
var town_map: Control                ## the Town page's map
var map_builds := 0                  ## times the town map was rebuilt (tests)
var _counts: Dictionary = {}         ## field -> Label "18 / 50"
var _kind_why: Label
var _act_why: Label
var _name_check: Label
var _seed_label: Label
var _map_due := -1.0                 ## when the town map is next rebuilt (-1: it is up to date)
var _off: Label                      ## why Try it is greyed out (in a LAN world)


func _builder_name() -> String:
	return "PlanetBuilderPanel"


func _close_text() -> String:
	return L("close")


static func L(key: String) -> String:
	return CommunityPlanet.label(key)


func _pages() -> Array:
	return [_world_page(), _town_page(), _cantina_page(), _name_page(), _send_page()]


## Open on the draft for `system`'s free orbit `orbit` (a blank the first time).
func open(system: String, orbit: int) -> void:
	open_on(CommunityPlanet.open_draft(system, orbit))


## Open on a file (a draft, or CommunityPlanet.blank).
func open_on(data: Dictionary) -> void:
	planet = data.duplicate(true)
	# Issue #1189: the shipped files and your own planets in other orbits (their
	# ids are taken too); this orbit's own file is the planet being made.
	_files = CommunityPlanet.load_files() + CommunityPlanet.load_files(PlanetTry.dir()).filter(func(e):
		return not (str(e.data.get("system", "")) == str(planet.get("system", "")) and int(e.data.get("orbit", 0)) == int(planet.get("orbit", 0))))
	others = CommunityPlanet.others_of(planet, _files)
	authored = CommunityPlanet.authored()
	_fit()
	_fill()
	sent_row.visible = false
	connect_box.refresh()
	_use_account()
	_pull()
	_after_pull()
	_show(L("title") % [PlanetGen.system_label(str(planet.get("system", ""))), int(planet.get("orbit", 0))])


func _process(dt: float) -> void:
	super(dt)
	if _map_due >= 0.0 and visible:
		_map_due -= dt
		if _map_due < 0.0:
			_rebuild_map()


# ------------------------------------------------------------------ what each page offers

## The choices the pages offer for `p`, each [value, label, why]: why is "" when
## it may be picked, else the reason it is greyed out. The pages are built from
## this and the headless test walks it.
static func offers(p: Dictionary) -> Dictionary:
	var c := CommunityPlanet.config()
	var b := CommunityPlanet.builder()
	var t := CommunityPlanet.template()
	var type := str(p.get("type", ""))
	var kind := str(p.get("town", {}).get("kind", ""))
	var types: Array = []
	for id in c.get("types", []):
		types.append([str(id), str(b.get("type_labels", {}).get(id, str(id).capitalize())), ""])
	var kinds: Array = []
	var tk: Dictionary = t.get("town_kinds", {})
	for id in tk:
		kinds.append([str(id), str(tk[id].get("label", id)), CommunityPlanet.kind_problem(type, str(id))])
	var acts: Array = []
	var ta: Dictionary = t.get("acts", {})
	for id in ta:
		var fits := (ta[id].get("kinds", []) as Array).has(kind)
		var why := "" if fits else str(ta[id].get("why", "%s does not fit this main town." % str(ta[id].get("label", id))))
		acts.append([str(id), str(ta[id].get("label", id)), why])
	var presets: Array = []
	var styles: Dictionary = _read_json("res://content/look/town_styles.json").get("presets", {})
	for id in styles:
		if str(id) != "note":
			presets.append([str(id), str(id).capitalize().replace("_", " "), ""])
	return {
		"types": types,
		"kinds": kinds,
		"acts": acts,
		"mixes": (c.get("mixes", []) as Array).map(func(m): return [str(m), str(b.get("mix_labels", {}).get(m, m)), ""]),
		"owner_looks": ([""] + (c.get("owner_looks", []) as Array)).map(func(o): return [str(o), str(b.get("owner_labels", {}).get(o, o)), ""]),
		"styles": presets,
		"size": c.get("town_size", { "min": 1, "max": 50 }),
		"bands": { "min": 0, "max": int(c.get("bands_max", 12.0)) },
		"seed": c.get("seed", { "min": 0, "max": 99999 }),
		"name": c.get("name", { "max": 24 }),
	}


static func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if d is Dictionary else {}


## The first choice in `list` that may be picked ("" none).
static func first_ok(list: Array) -> String:
	for it in list:
		if str(it[2]) == "":
			return str(it[0])
	return ""


static func _ok(list: Array, value: String) -> bool:
	for it in list:
		if str(it[0]) == value:
			return str(it[2]) == ""
	return false


## `p` made whole after a pick: a town kind that fits the world, an act that fits
## the town (or no club night when none does), a mix when the club is on.
static func settle(p: Dictionary) -> Dictionary:
	var town: Dictionary = p.get("town", {})
	var o := offers(p)
	if not _ok(o.kinds, str(town.get("kind", ""))):
		town["kind"] = first_ok(o.kinds)
		p["town"] = town
		o = offers(p)
	var can: Dictionary = p.get("cantina", {})
	if bool(can.get("club", false)):
		if not _ok(o.acts, str(can.get("act", ""))):
			can["act"] = first_ok(o.acts)
		if str(can.act) == "":
			can["club"] = false
		if str(can.get("mix", "")) == "" and not (o.mixes as Array).is_empty():
			can["mix"] = str(o.mixes[0][0])
	else:
		can["act"] = ""
		can["mix"] = ""
	p["cantina"] = can
	# Mountains (#1190) and camps and posts (#1191) only on dune ground.
	var type := str(p.get("type", ""))
	if not CommunityPlanet.mountain_types().has(type):
		p["mountains"] = "none"
	if PlanetPlaces.type_problem(type) != "":
		p["places"] = {}
	return p


# ------------------------------------------------------------------ pages

func _world_page() -> Control:
	var scroll := _scroll(L("page_world"))
	var v: VBoxContainer = scroll.get_child(0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	v.add_child(row)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 6)
	row.add_child(col)
	col.add_child(_heading(L("type")))
	col.add_child(_choice("type"))
	col.add_child(_heading(L("colors")))
	var own := CheckBox.new()
	own.text = L("own_colors")
	own.toggled.connect(func(_on): _changed())
	col.add_child(own)
	_f["own_colors"] = own
	for k in ["color", "dark"]:
		var h := HBoxContainer.new()
		var l := _label(L(k))
		l.custom_minimum_size = Vector2(90, 0)
		h.add_child(l)
		var cp := ColorPickerButton.new()
		cp.custom_minimum_size = Vector2(120, 28)
		cp.edit_alpha = false
		cp.color_changed.connect(func(_c): _changed())
		h.add_child(cp)
		col.add_child(h)
		_f[k] = cp
	_slider(col, "bands", L("bands"), offers({}).bands, 1.0)
	var ring := CheckBox.new()
	ring.text = L("ring")
	ring.toggled.connect(func(_on): _changed())
	col.add_child(ring)
	_f["ring"] = ring
	var pv := VBoxContainer.new()
	pv.add_child(_heading(L("preview")))
	var px := float(CommunityPlanet.builder().get("ball_px", 220))
	ball = BallPreview.new()
	ball.custom_minimum_size = Vector2(px, px)
	pv.add_child(ball)
	row.add_child(pv)
	return scroll


func _town_page() -> Control:
	var scroll := _scroll(L("page_town"))
	var v: VBoxContainer = scroll.get_child(0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	v.add_child(row)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 6)
	row.add_child(col)
	col.add_child(_heading(L("kind")))
	col.add_child(_choice("kind"))
	_kind_why = _dim("")
	col.add_child(_kind_why)
	_slider(col, "size", L("size"), offers({}).size, 1.0)
	col.add_child(_heading(L("style")))
	col.add_child(_label(L("style_preset")))
	col.add_child(_choice("style"))
	col.add_child(_label(L("style_words")))
	var words := LineEdit.new()
	words.placeholder_text = L("style_words_hint")
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.text_changed.connect(func(_s): _changed())
	col.add_child(words)
	_f["style_words"] = words
	var rr := HBoxContainer.new()
	rr.add_theme_constant_override("separation", 10)
	var reroll := Button.new()
	reroll.text = L("reroll")
	reroll.pressed.connect(reroll_layout)
	rr.add_child(reroll)
	_seed_label = _count_label()
	rr.add_child(_seed_label)
	col.add_child(rr)
	var mv := VBoxContainer.new()
	mv.add_child(_heading(L("map")))
	var px := float(CommunityPlanet.builder().get("map_px", 300))
	town_map = TownMap.new()
	town_map.custom_minimum_size = Vector2(px, px)
	(town_map as TownMap).none_text = L("map_none")
	mv.add_child(town_map)
	row.add_child(mv)
	return scroll


func _cantina_page() -> Control:
	var scroll := _scroll(L("page_cantina"))
	var v: VBoxContainer = scroll.get_child(0)
	var club := CheckBox.new()
	club.text = L("club")
	club.toggled.connect(func(_on): _changed())
	v.add_child(club)
	_f["club"] = club
	v.add_child(_heading(L("act")))
	v.add_child(_choice("act"))
	_act_why = _dim("")
	v.add_child(_act_why)
	v.add_child(_heading(L("mix")))
	v.add_child(_choice("mix"))
	v.add_child(_heading(L("owner")))
	v.add_child(_choice("owner_look"))
	v.add_child(_dim(L("owner_note")))
	return scroll


func _name_page() -> Control:
	var scroll := _scroll(L("page_name"))
	var v: VBoxContainer = scroll.get_child(0)
	v.add_child(_heading(L("author")))
	var a := LineEdit.new()
	a.placeholder_text = L("author_hint")
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	a.text_changed.connect(func(_s): _changed())
	v.add_child(a)
	_f["author"] = a
	var h := HBoxContainer.new()
	var t := _heading(L("name"))
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	var n := _count_label()
	h.add_child(n)
	_counts["name"] = n
	v.add_child(h)
	var le := LineEdit.new()
	le.placeholder_text = L("name_hint")
	le.max_length = int(offers({}).name.get("max", 24))
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.text_changed.connect(func(_s): _changed())
	v.add_child(le)
	_f["name"] = le
	_name_check = _label("")
	_name_check.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_name_check)
	return scroll


func _send_page() -> Control:
	var scroll := _scroll(L("page_send"))
	var page: VBoxContainer = scroll.get_child(0)
	var h := _send_frame(page, L("file"))
	try_button = Button.new()
	try_button.text = L("try")
	try_button.disabled = true          # until the file has no errors (_checked)
	try_button.tooltip_text = L("try_tip")
	try_button.pressed.connect(try_it)
	h.add_child(try_button)
	remove_button = Button.new()
	remove_button.text = L("remove")
	remove_button.tooltip_text = L("remove_tip")
	remove_button.visible = false
	remove_button.pressed.connect(remove_it)
	h.add_child(remove_button)
	# Issue #1193: Connect GitHub sits between the checks and the buttons, as in
	# the stall keeper's builder; Send opens the pull request from that account.
	connect_box = GitHubConnectBox.new()
	connect_box.changed.connect(func(_login): _use_account(); _changed())
	page.add_child(connect_box)
	page.move_child(connect_box, h.get_index())
	send_button = Button.new()
	send_button.text = L("send")
	send_button.disabled = true         # until connected and the file has no errors (_sync_send)
	send_button.tooltip_text = L("send_tip")
	send_button.pressed.connect(send)
	h.add_child(send_button)
	var export_b := Button.new()
	export_b.text = L("export")
	export_b.pressed.connect(_export)
	h.add_child(export_b)
	var copy := Button.new()
	copy.text = L("copy")
	copy.pressed.connect(func():
		_pull()
		DisplayServer.clipboard_set(CommunityPlanet.to_json(planet))
		status.text = L("copied"))
	h.add_child(copy)
	# Why Try it is greyed out in a LAN world, where a pad player can read it.
	_off = _dim("")
	page.add_child(_off)
	page.move_child(_off, h.get_index() + 1)
	# Issue #1193: after a send, "Sent" and Open on GitHub, under the buttons.
	sent_row = HBoxContainer.new()
	sent_row.add_theme_constant_override("separation", 10)
	sent_row.visible = false
	page.add_child(sent_row)
	page.move_child(sent_row, _off.get_index() + 1)
	_sent_label = _label("")
	_sent_label.add_theme_color_override("font_color", GREEN)
	_sent_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sent_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sent_row.add_child(_sent_label)
	var open_b := Button.new()
	open_b.text = L("open_github")
	open_b.pressed.connect(func(): OS.shell_open(sent_url))
	sent_row.add_child(open_b)
	return scroll


# ------------------------------------------------------------------ controls

## A dropdown for one of offers()' lists; its items are set by _fill.
func _choice(field: String) -> OptionButton:
	return _options(field, [])


## A slider with its count and its limit: "18 / 50".
func _slider(parent: Control, field: String, title: String, lim: Dictionary, step: float) -> void:
	var h := HBoxContainer.new()
	var t := _heading(title)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	var n := _count_label()
	h.add_child(n)
	_counts[field] = n
	parent.add_child(h)
	var s := HSlider.new()
	s.min_value = float(lim.get("min", 0))
	s.max_value = float(lim.get("max", 1))
	s.step = step
	s.custom_minimum_size = Vector2(260, 0)
	s.focus_mode = Control.FOCUS_ALL
	s.value_changed.connect(func(_x): _changed())
	parent.add_child(s)
	_f[field] = s


## A count with its limit ("18 / 50"), on one line.
func _count_label() -> Label:
	var l := _label("")
	l.add_theme_color_override("font_color", INK_DIM)
	return l


## Fill a dropdown from an offers() list, greying out what may not be picked.
func _items(field: String, list: Array, value: String) -> void:
	var ob: OptionButton = _f[field]
	ob.clear()
	for it in list:
		ob.add_item(str(it[1]))
		var i := ob.item_count - 1
		ob.set_item_metadata(i, str(it[0]))
		if str(it[2]) != "":
			ob.set_item_disabled(i, true)
			ob.set_item_tooltip(i, str(it[2]))
	_select(ob, value)


## The greyed-out choices of a list and why, one line each.
static func why_lines(list: Array, head: String) -> String:
	var out: Array = []
	for it in list:
		if str(it[2]) != "":
			out.append("%s: %s" % [str(it[1]), str(it[2])])
	return "" if out.is_empty() else head + "\n" + "\n".join(PackedStringArray(out))


# ------------------------------------------------------------------ data <-> controls

## Put the file in the controls.
func _fill() -> void:
	_loading = true
	planet = settle(planet)
	var o := offers(planet)
	var town: Dictionary = planet.get("town", {})
	var can: Dictionary = planet.get("cantina", {})
	var look: Dictionary = planet.get("look", {}) if planet.get("look") is Dictionary else {}
	_items("type", o.types, str(planet.get("type", "")))
	var body := _type_body(str(planet.get("type", "")))
	(_f.own_colors as CheckBox).button_pressed = not look.has("color")
	(_f.color as ColorPickerButton).color = Color(str(look.get("color", body.get("color", "#a08060"))))
	(_f.dark as ColorPickerButton).color = Color(str(look.get("dark", body.get("dark", "#504030"))))
	(_f.bands as HSlider).value = float(look.get("bands", 0.0))
	(_f.ring as CheckBox).button_pressed = bool(look.get("ring", false))
	_items("kind", o.kinds, str(town.get("kind", "")))
	(_f.size as HSlider).value = float(town.get("size", 20))
	var style := str(town.get("style", "desert"))
	var preset := (o.styles as Array).any(func(it): return str(it[0]) == style)
	_items("style", o.styles, style if preset else "desert")
	(_f.style_words as LineEdit).text = "" if preset else style
	(_f.club as CheckBox).button_pressed = bool(can.get("club", false))
	_items("act", o.acts, str(can.get("act", "")))
	_items("mix", o.mixes, str(can.get("mix", "")))
	_items("owner_look", o.owner_looks, str(can.get("owner_look", "")))
	(_f.author as LineEdit).text = str(planet.get("author", ""))
	(_f.name as LineEdit).text = str(planet.get("name", ""))
	_loading = false


## What, once changed, greys out or settles other picks.
static func _picks(p: Dictionary) -> Array:
	var town: Dictionary = p.get("town", {})
	var can: Dictionary = p.get("cantina", {})
	return [str(p.get("type", "")), str(town.get("kind", "")), bool(can.get("club", false)), str(can.get("act", ""))]


## The value picked in a dropdown ("" when none is).
func _meta(field: String) -> String:
	var ob: OptionButton = _f[field]
	return str(ob.get_selected_metadata()) if ob.selected >= 0 else ""


static func _type_body(type: String) -> Dictionary:
	return PlanetGen.types().get("types", {}).get(type, {}).get("body", {})


## Read the controls into the file and keep the draft. A pick that leaves another
## page's pick unfit settles it (settle), and the pages are filled again.
func _pull() -> void:
	if planet.is_empty() or _f.is_empty():
		return
	var was := _picks(planet)
	var was_type := str(planet.get("type", ""))
	planet["type"] = _meta("type")
	var look := {}
	if not (_f.own_colors as CheckBox).button_pressed and planet.type == was_type:
		look["color"] = "#" + (_f.color as ColorPickerButton).color.to_html(false)
		look["dark"] = "#" + (_f.dark as ColorPickerButton).color.to_html(false)
	if (_f.bands as HSlider).value > 0.0:
		look["bands"] = int((_f.bands as HSlider).value)
	if (_f.ring as CheckBox).button_pressed:
		look["ring"] = true
	planet["look"] = look
	var words := (_f.style_words as LineEdit).text.strip_edges()
	var town: Dictionary = planet.get("town", {})
	town["kind"] = _meta("kind")
	town["size"] = int((_f.size as HSlider).value)
	town["style"] = words if words != "" else _meta("style")
	planet["town"] = town
	var can: Dictionary = planet.get("cantina", {})
	can["club"] = (_f.club as CheckBox).button_pressed
	can["act"] = _meta("act") if can.club else ""
	can["mix"] = _meta("mix") if can.club else ""
	can["owner_look"] = _meta("owner_look")
	planet["cantina"] = can
	planet["author"] = (_f.author as LineEdit).text.strip_edges()
	planet["name"] = (_f.name as LineEdit).text.strip_edges()
	planet = settle(planet)
	planet["id"] = CommunityPlanet.id_for(planet)
	others = CommunityPlanet.others_of(planet, _files)
	if _picks(planet) != was:
		_fill()                          # the greyed-out items and the colours follow the new pick
	CommunityPlanet.save_draft(planet)
	if str(planet.author) != "":
		CommunityNpc.save_author(str(planet.author))


func _after_pull() -> void:
	var o := offers(planet)
	var town: Dictionary = planet.get("town", {})
	var sized := bool(CommunityPlanet.template().get("town_kinds", {}).get(str(town.get("kind", "")), {}).get("sized", false))
	(_f.size as HSlider).editable = sized
	(_counts.size as Label).text = L("of") % [int(town.get("size", 0)), int(o.size.get("max", 50))] if sized \
		else L("size_fixed") % str(CommunityPlanet.template().town_kinds.get(str(town.get("kind", "")), {}).get("label", ""))
	(_counts.bands as Label).text = L("of") % [int(planet.get("look", {}).get("bands", 0)), int(o.bands.max)]
	(_counts.name as Label).text = L("of") % [str(planet.get("name", "")).length(), int(o.name.get("max", 24))]
	_seed_label.text = L("seed") % [int(town.get("seed", 0)), int(o.seed.get("max", 99999))]
	_kind_why.text = why_lines(o.kinds, L("kind_no"))
	_act_why.text = why_lines(o.acts, L("act_no"))
	var own := (_f.own_colors as CheckBox).button_pressed
	(_f.color as ColorPickerButton).disabled = own
	(_f.dark as ColorPickerButton).disabled = own
	var club := bool(planet.get("cantina", {}).get("club", false))
	(_f.act as OptionButton).disabled = not club
	(_f.mix as OptionButton).disabled = not club
	_name_line()
	(ball as BallPreview).show_body(preview_body(planet))
	_map_due = MAP_WAIT


## The name, checked as it is typed.
func _name_line() -> void:
	var nm := str(planet.get("name", ""))
	var bad: Array = CommunityPlanet.validate(planet, others, authored).filter(func(e): return str(e.field) == "name")
	if nm == "":
		_name_check.text = L("name_engine")
		_name_check.add_theme_color_override("font_color", INK_DIM)
	elif not bad.is_empty():
		_name_check.text = "✗  " + str(bad[0].text)
		_name_check.add_theme_color_override("font_color", RED)
	else:
		_name_check.text = L("name_ok")
		_name_check.add_theme_color_override("font_color", GREEN)


## The ball's look as the chart draws it: { color, dark (Colors), bands, ring }.
static func preview_body(p: Dictionary) -> Dictionary:
	var body: Dictionary = CommunityPlanet.planet(p).get("body", {})
	return {
		"color": Color(str(body.get("color", "#a08060"))),
		"dark": Color(str(body.get("dark", "#504030"))),
		"bands": float(body.get("bands", 0.0)),
		"ring": body.get("ring", {}),
	}


## Reroll layout: a new seed for the town, inside the limits.
func reroll_layout() -> void:
	var lim: Dictionary = offers(planet).seed
	var lo := int(lim.get("min", 0))
	var span := int(lim.get("max", 99999)) - lo + 1
	var town: Dictionary = planet.get("town", {})
	var now := int(town.get("seed", 0))
	town["seed"] = lo + NameEngine.fnv("%d:reroll" % now) % span
	planet["town"] = town
	CommunityPlanet.save_draft(planet)
	_after_pull()
	_refresh_checks()


## The town from above, as the map page draws a town: built from the planet as it
## would be (PlanetGen.make), a moment after the last change.
func _rebuild_map() -> void:
	_map_due = -1.0
	map_builds += 1
	(town_map as TownMap).show_place(town_place(planet), (preview_body(planet).color as Color).darkened(0.55))


static func town_place(p: Dictionary) -> Dictionary:
	var cfg := CommunityPlanet.planet(p)
	if str(cfg.id) == "":
		cfg["id"] = "planet_builder_preview"
	var built := PlanetGen.make(cfg, load("res://src/systems/dataload/core_content.gd").shared())
	var town: Dictionary = built.get("town", {})
	if town.is_empty():
		return {}
	var layout = load("res://src/systems/world/town_layout.gd").new()
	layout.data = town
	return GlobeMap.town_details(layout, func(v: Vector3) -> Vector2: return Vector2(v.x, v.z))


# ------------------------------------------------------------------ checks and send

func _has_file() -> bool:
	return not planet.is_empty()


func _validate() -> Array:
	return CommunityPlanet.validate(planet, others, authored)


func _where_text() -> String:
	var out: String = L("where") % [PlanetGen.system_label(str(planet.get("system", ""))), int(planet.get("orbit", 0)), CommunityPlanet.repo_path(planet)]
	if PlanetTry.in_game(planet):
		out += "\n" + L("in_game")
		var now := PlanetTry.orbit_now(planet)
		if now > 0 and now != int(planet.get("orbit", 0)):
			out += "  " + L("moved") % [int(planet.get("orbit", 0)), now]
	return out


## Issue #1189: Try it is there once the file has no errors (never in a LAN world);
## Remove from my game while this orbit's planet is in your game.
func _checked() -> void:
	var why := PlanetTry.why_not()
	try_button.disabled = not errors.is_empty() or why != ""
	try_button.tooltip_text = why if why != "" else L("try_tip")
	remove_button.visible = PlanetTry.in_game(planet)
	_off.text = why
	_off.visible = why != ""
	_sync_send()


## Issue #1193: Send needs a connected account and a file with no errors.
func _sync_send() -> void:
	if send_button == null:
		return
	var on := GitHubAuth.connected()
	send_button.text = L("sending") if _sending else (L("send") if on else L("send_connect"))
	send_button.disabled = _sending or not on or not errors.is_empty()


## Issue #1193: connected, the handle is the account's and can not be typed over
## (the check on GitHub wants the file's author to be who opens the pull request).
func _use_account() -> void:
	var le: LineEdit = _f.get("author")
	if le == null:
		return
	var login := GitHubAuth.login()
	le.editable = login == ""
	if login != "":
		le.text = login                  # read in by the next _pull


## Issue #1193: Send. Two pictures (empty when headless: the sheet says so), then
## fork, commit and open the pull request (CommunitySubmission), or update the
## open one. The draft is kept whatever happens; pressing again carries on.
func send() -> void:
	_pull()
	errors = _validate()
	if not errors.is_empty() or _sending:
		_refresh_checks()
		return
	_sending = true
	sent_row.visible = false
	_sync_send()
	status.text = L("pictures")
	var data := planet.duplicate(true)
	var pics := {}
	pics["orbit"] = await StillShot.planet_orbit(self, data)
	pics["town"] = await StillShot.planet_town(self, data)
	var res: Dictionary = await CommunitySubmission.send(connect_box.client, CommunityPlanet.submission(data, pics), func(t: String): status.text = t)
	_sending = false
	if bool(res.get("ok", false)):
		sent_url = str(res.url)
		_sent_label.text = (L("sent_again") if bool(res.get("updated", false)) else L("sent")) % sent_url
		sent_row.visible = true
		status.text = L("sent_status")
		CommunityPlanet.record_sent(data, sent_url, int(res.get("number", 0)))
		sent.emit(data, sent_url)
	else:
		status.text = str(res.get("text", L("send_failed")))
		if bool(res.get("connect_again", false)):
			GitHubAuth.forget()
			connect_box.refresh()
			_use_account()
	_sync_send()


## Try it: keep the draft, close, and hand the file to whoever opened the builder
## (SpaceTravel: PlanetTry.go, the planet in your game and you in orbit over it).
func try_it() -> void:
	_pull()
	errors = _validate()
	if not errors.is_empty() or PlanetTry.why_not() != "":
		_refresh_checks()
		return
	var data := planet.duplicate(true)
	close()
	tried.emit(data)


## Remove from my game: the file goes, the orbit is free again, the draft stays.
func remove_it() -> void:
	_pull()
	var data := planet.duplicate(true)
	removed.emit(data)               # first: the host may need where it was (PlanetTry.leave_plan)
	PlanetTry.remove(data)
	status.text = L("removed")
	_refresh_checks()


func _file_text() -> String:
	return CommunityPlanet.to_json(planet)


func _export() -> void:
	_pull()
	var path := CommunityPlanet.export_file(planet)
	if path == "":
		status.text = L("not_saved")
		return
	DisplayServer.clipboard_set(CommunityPlanet.to_json(planet))
	status.text = L("saved") % path


# ------------------------------------------------------------------ the previews

## The ball, drawn as the system chart draws it, once per change.
class BallPreview extends Control:
	var body: Dictionary = {}

	func show_body(b: Dictionary) -> void:
		body = b
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.06))
		if body.is_empty():
			return
		var ring := float((body.get("ring", {}) as Dictionary).get("outer", 1.0))
		var r := minf(size.x, size.y) * 0.5 / maxf(1.0, ring) * 0.86
		SystemView.paint_body(self, size * 0.5, r, body)


## A town from above, the map page's footprints (GlobeMap.town_details), fitted to
## the box, once per change.
class TownMap extends Control:
	var place: Dictionary = {}
	var ground := Color(0.1, 0.09, 0.08)
	var none_text := ""

	func show_place(p: Dictionary, ground_col: Color) -> void:
		place = p
		ground = ground_col
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), ground)
		if place.is_empty() or (place.get("tris", PackedVector2Array()) as PackedVector2Array).is_empty():
			draw_string(get_theme_default_font(), Vector2(10, 22), none_text, HORIZONTAL_ALIGNMENT_LEFT, size.x - 20.0)
			return
		var ext := maxf(float(place.get("extent", 100.0)), 1.0)
		var k := minf(size.x, size.y) * 0.5 * 0.92 / ext
		var c: Vector2 = place.get("center", Vector2.ZERO)
		var xf := Transform2D(Vector2(k, 0), Vector2(0, k), size * 0.5 - c * k)
		var pts: PackedVector2Array = xf * (place.tris as PackedVector2Array)
		if pts.size() >= 3:
			RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), PackedInt32Array(), pts, place.cols)
		var wall := Color(str(GlobeMap.look().get("details", {}).get("wall", "#c8b48a")))
		for w in place.get("walls", []):
			draw_polyline(xf * (w as PackedVector2Array), wall, 2.0, true)
