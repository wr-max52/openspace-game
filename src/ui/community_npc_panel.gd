class_name CommunityNpcPanel
extends CommunityBuilderPanel
## Issue #147: the NPC builder. Opened at a free market stall ([E] Make this
## stall keeper yours, CommunityStalls). Four pages:
##
##   Look            the kit pieces (the player's CharacterBuilder, NPC mode),
##                   height, build, voice and what is on the counter
##   Who             your handle, their name and label, temperament, how much
##                   they say, their side in the war, who they are, their past,
##                   how they speak, who they know, a secret
##   Lines           what they say with no AI model: greetings, small talk, goodbyes
##   Check & send    every check (CommunityNpc.validate), Connect GitHub, the file
##                   as it will go in, and Send (issue #1176: the game opens the
##                   pull request from your account) / Send without connecting (the
##                   browser route) / Export file / Copy file
##
## Issue #1182: opened at a free place at the cantina's bar too ([E] Make this
## regular yours): the same pages, with no "On the counter" (community.json
## spots: only a stall keeper has wares).
##
## Every change is kept as a draft for this place (CommunityNpc.save_draft), so
## coming back carries on. "Try them out" closes the panel and puts them behind
## the counter to talk to (tried); nothing of them goes in the save. The game
## is paused while it is open. The frame, the checks list and the send page's
## layout are CommunityBuilderPanel's (issue #1188), shared with the planet builder.

signal tried(npc: Dictionary)
signal sent(npc: Dictionary, url: String)    ## issue #1176: a pull request was opened or updated

const LINE_FIELDS := ["speech", "greetings_stranger", "greetings_regular", "small_talk", "bye"]

var npc: Dictionary = {}
var others: Array = []               ## the stall keepers already in (their names and ids are taken)
var look: CharacterBuilder
var pr_button: Button
var send_button: Button              ## issue #1176: the game opens the pull request for you
var sent_row: HBoxContainer          ## "Sent" and Open on GitHub, after a send
var connect_box: GitHubConnectBox    ## issue #1175: connect GitHub, on the Check & send page
var _sent_label: Label
var _sent_url := ""
var _sending := false
var _wares_heading: Label            ## issue #1182: hidden for a regular (no counter)
var _counts: Dictionary = {}         ## field -> Label "12 / 300"
var _knows: Dictionary = {}          ## knowable id -> [CheckBox, LineEdit]


func _builder_name() -> String:
	return "CommunityNpcPanel"


func _pages() -> Array:
	return [_look_page(), _who_page(), _lines_page(), _send_page()]


func _bar(h: HBoxContainer) -> void:
	var try_b := Button.new()
	try_b.text = "Try them out"
	try_b.tooltip_text = "Close the builder and talk to them where they stand. Nothing of them goes in your save."
	try_b.pressed.connect(_try)
	h.add_child(try_b)


## Open on `data` (a draft, or CommunityNpc.blank). `taken`: the stall keepers
## already in this town.
func open(data: Dictionary, taken: Array = []) -> void:
	npc = data.duplicate(true)
	others = taken
	_fit()
	_fill()
	_wares_heading.visible = _has("wares")
	(_f.wares as Control).visible = _has("wares")
	connect_box.refresh()
	_show("Your %s  ·  %s" % [CommunityNpc.title(CommunityNpc.spot_of(npc)), _stall_name()])


func _try() -> void:
	_pull()
	var data := npc.duplicate(true)
	close()
	tried.emit(data)


## Issue #1182: where they are ("stall 7 in the market", "place 3 at the cantina's bar").
func _stall_name() -> String:
	return CommunityNpc.place_name(npc)


## Issue #1182: the builder fits the spot: what is on the counter only for a stall keeper.
func _has(field: String) -> bool:
	return CommunityNpc.has_field(CommunityNpc.spot_of(npc), field)


# ------------------------------------------------------------------ pages

func _look_page() -> Control:
	var scroll := _scroll("Look")
	look = CharacterBuilder.new(true)
	look.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	look.outfit_changed.connect(func(_o): _changed())
	scroll.get_child(0).add_child(look)
	var col := look.controls
	var cfg: Dictionary = CommunityNpc.config().get("look", {})
	for k in ["height", "build"]:
		var r: Dictionary = cfg.get(k, {})
		col.add_child(_heading("Height" if k == "height" else "Build"))
		var s := HSlider.new()
		s.min_value = float(r.get("min", 0.9))
		s.max_value = float(r.get("max", 1.1))
		s.step = 0.01
		s.custom_minimum_size = Vector2(300, 0)
		s.value_changed.connect(func(_x): _changed())
		col.add_child(s)
		_f[k] = s
	col.add_child(_heading("Voice"))
	col.add_child(_options("voice", CommunityNpc.voices().map(func(id): return [id, str(id).capitalize()])))
	_wares_heading = _heading("On the counter")
	col.add_child(_wares_heading)
	var wares: Dictionary = CommunityNpc.template().get("wares", {})
	col.add_child(_options("wares", wares.keys().map(func(id): return [id, str(wares[id]).capitalize()])))
	return scroll


func _who_page() -> Control:
	var scroll := _scroll("Who")
	var v: VBoxContainer = scroll.get_child(0)
	_line(v, "author", "Your handle", "Your GitHub name: the pull request and the file say who made them. Connected (Check & send), it is your account's.")
	_line(v, "name", "Their name", "Leave it empty and they never give a name: people call them by their label.")
	_line(v, "label", "What people call them", "Their trade, in a word or two: Potter, Water seller.")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	v.add_child(grid)
	var t := CommunityNpc.template()
	var temps: Dictionary = t.get("temperaments", {})
	grid.add_child(_label("Temperament"))
	grid.add_child(_options("temperament", temps.keys().map(func(id): return [id, str(temps[id].get("label", id))])))
	grid.add_child(_label("Says at a time"))
	grid.add_child(_options("sentences", [[1, "One sentence"], [2, "Two sentences"], [3, "Three sentences"]]))
	var sides: Dictionary = t.get("sides", {})
	grid.add_child(_label("In the war"))
	grid.add_child(_options("side", sides.keys().map(func(id): return [id, str(sides[id].get("label", id))])))
	_text(v, "identity", "Who they are", "One or two sentences: \"A retired miner who sells pots to pay off his debts.\"", 60)
	_text(v, "backstory", "Their past", "What happened to them, what they want, what they fear.", 90)
	_text(v, "speech", "How they speak (one per line)", "\"Calls everyone 'dear'.\"  \"Laughs at their own jokes.\"", 70)
	v.add_child(_heading("Who they know (tick, then say what they think of them)"))
	var known := CommunityNpc.knowable()
	for id in known:
		var h := HBoxContainer.new()
		var cb := CheckBox.new()
		cb.text = str(known[id])
		cb.custom_minimum_size = Vector2(170, 0)
		cb.toggled.connect(func(_on): _changed())
		h.add_child(cb)
		var le := LineEdit.new()
		le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		le.placeholder_text = "What they think of %s" % known[id]
		le.max_length = int(CommunityNpc.limit("knows").get("max", 140))
		le.text_changed.connect(func(_s): _changed())
		h.add_child(le)
		v.add_child(h)
		_knows[id] = [cb, le]
	_line(v, "secret", "A secret (optional)", "Only told to a player they trust.")
	return scroll


func _lines_page() -> Control:
	var scroll := _scroll("Lines")
	var v: VBoxContainer = scroll.get_child(0)
	var note := _label("What they say when no AI model is set up, and how they open a talk. One line each.")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_color_override("font_color", INK_DIM)
	v.add_child(note)
	_text(v, "greetings_stranger", "Greeting a stranger", "\"New face. Looking or buying?\"", 70)
	_text(v, "greetings_regular", "Greeting a regular (optional)", "\"You again! Sit, sit.\"", 70)
	_text(v, "small_talk", "Small talk", "\"Sand in everything this week.\"", 90)
	_text(v, "bye", "Goodbye", "\"Mind the gate.\"", 60)
	return scroll


func _send_page() -> Control:
	var scroll := _scroll("Check & send")
	var page: VBoxContainer = scroll.get_child(0)
	var h := _send_frame(page)
	# Issue #1175: Connect GitHub sits between the checks and the buttons.
	connect_box = GitHubConnectBox.new()
	connect_box.changed.connect(func(_login): _use_account(); _changed())
	page.add_child(connect_box)
	page.move_child(connect_box, h.get_index())
	send_button = Button.new()
	send_button.text = "Send"
	send_button.tooltip_text = "Opens a pull request from your GitHub account with this file in it."
	send_button.pressed.connect(_send)
	h.add_child(send_button)
	pr_button = Button.new()
	pr_button.text = "Send without connecting"
	pr_button.tooltip_text = "Opens GitHub's new-file page with the file filled in. Sign in there, then Propose new file and Create pull request."
	pr_button.pressed.connect(_open_pr)
	h.add_child(pr_button)
	var export_b := Button.new()
	export_b.text = "Export file"
	export_b.pressed.connect(_export)
	h.add_child(export_b)
	var copy := Button.new()
	copy.text = "Copy file"
	copy.pressed.connect(func():
		DisplayServer.clipboard_set(CommunityNpc.to_json(npc))
		status.text = "The file is on your clipboard.")
	h.add_child(copy)
	# Issue #1176: after a send, "Sent" and Open on GitHub, under the buttons.
	sent_row = HBoxContainer.new()
	sent_row.add_theme_constant_override("separation", 10)
	sent_row.visible = false
	page.add_child(sent_row)
	page.move_child(sent_row, h.get_index() + 1)
	_sent_label = _label("")
	_sent_label.add_theme_color_override("font_color", GREEN)
	_sent_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sent_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sent_row.add_child(_sent_label)
	var open_b := Button.new()
	open_b.text = "Open on GitHub"
	open_b.pressed.connect(func(): OS.shell_open(_sent_url))
	sent_row.add_child(open_b)
	return scroll


# ------------------------------------------------------------------ controls

func _line(parent: Control, field: String, title: String, hint: String) -> void:
	parent.add_child(_heading(title))
	var le := LineEdit.new()
	le.placeholder_text = hint
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lim := CommunityNpc.limit(field)
	if lim.has("max"):
		le.max_length = int(lim.max)
	le.text_changed.connect(func(_s): _changed())
	parent.add_child(le)
	_f[field] = le


func _text(parent: Control, field: String, title: String, hint: String, height: float) -> void:
	var h := HBoxContainer.new()
	var t := _heading(title)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	var n := _label("")
	n.add_theme_color_override("font_color", INK_DIM)
	h.add_child(n)
	parent.add_child(h)
	_counts[field] = n
	var te := TextEdit.new()
	te.placeholder_text = hint
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	te.custom_minimum_size = Vector2(0, height)
	te.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	te.text_changed.connect(_changed)
	parent.add_child(te)
	_f[field] = te


# ------------------------------------------------------------------ data <-> controls

## Put the file in the controls.
func _fill() -> void:
	_loading = true
	var l: Dictionary = npc.get("look", {})
	look.show_outfit(CommunityNpc.outfit(npc))
	(_f.height as HSlider).value = CommunityNpc.height(npc)
	(_f.build as HSlider).value = CommunityNpc.build(npc)
	_apply_scale()
	for k in ["author", "name", "label", "secret"]:
		(_f[k] as LineEdit).text = str(npc.get(k, ""))
	_use_account()
	for k in ["voice", "wares", "temperament", "sentences", "side"]:
		_select(_f[k], npc.get(k, ""))
	for k in ["identity", "backstory"]:
		(_f[k] as TextEdit).text = str(npc.get(k, ""))
	var g: Dictionary = npc.get("greetings", {})
	var lines: Dictionary = npc.get("lines", {})
	var lists := { "speech": npc.get("speech", []), "greetings_stranger": g.get("stranger", []),
		"greetings_regular": g.get("regular", []), "small_talk": lines.get("small_talk", []), "bye": lines.get("bye", []) }
	for k in lists:
		(_f[k] as TextEdit).text = "\n".join(PackedStringArray((lists[k] as Array).map(func(x): return str(x))))
	var knows: Dictionary = npc.get("knows", {})
	var here := CommunityNpc.knowable(str(npc.get("town", "")))     # issue #1181: that planet's own people
	for id in _knows:
		var row: Control = (_knows[id][0] as CheckBox).get_parent()
		row.visible = here.has(id)
		(_knows[id][0] as CheckBox).text = str(here.get(id, (_knows[id][0] as CheckBox).text))
		(_knows[id][1] as LineEdit).placeholder_text = "What they think of %s" % str(here.get(id, ""))
		(_knows[id][0] as CheckBox).button_pressed = knows.has(id) and here.has(id)
		(_knows[id][1] as LineEdit).text = str(knows.get(id, ""))
	_loading = false
	_counts_update()
	if l.is_empty():
		_pull()


## Read the controls into the file. The id follows the name (or the label).
func _pull() -> void:
	var o := look.outfit
	npc["look"] = { "head": str(o.get("head", "local")), "torso": str(o.get("torso", "local")), "legs": str(o.get("legs", "local")),
		"height": snappedf((_f.height as HSlider).value, 0.01), "build": snappedf((_f.build as HSlider).value, 0.01) }
	for k in ["author", "name", "label", "secret"]:
		npc[k] = (_f[k] as LineEdit).text.strip_edges()
	for k in ["voice", "wares", "temperament", "side"]:
		if k == "wares" and not _has("wares"):
			npc.erase("wares")              # issue #1182: a regular has no counter
			continue
		npc[k] = str((_f[k] as OptionButton).get_selected_metadata())
	npc["sentences"] = int((_f.sentences as OptionButton).get_selected_metadata())
	for k in ["identity", "backstory"]:
		npc[k] = (_f[k] as TextEdit).text.strip_edges()
	npc["speech"] = _lines_of("speech")
	npc["greetings"] = { "stranger": _lines_of("greetings_stranger"), "regular": _lines_of("greetings_regular") }
	npc["lines"] = { "small_talk": _lines_of("small_talk"), "bye": _lines_of("bye") }
	var knows := {}
	for id in _knows:
		if (_knows[id][0] as CheckBox).button_pressed and ((_knows[id][0] as CheckBox).get_parent() as Control).visible:
			knows[id] = (_knows[id][1] as LineEdit).text.strip_edges()
	npc["knows"] = knows
	npc["id"] = CommunityNpc.slug(str(npc.name) if str(npc.name) != "" else str(npc.label))
	CommunityNpc.save_draft(npc)
	if str(npc.author) != "":
		CommunityNpc.save_author(str(npc.author))


## Issue #1175: connected, the handle is the account's and can not be typed over.
func _use_account() -> void:
	var le: LineEdit = _f.get("author")
	if le == null:
		return
	var login := GitHubAuth.login()
	le.editable = login == ""
	if login != "":
		le.text = login
		le.tooltip_text = "Your connected GitHub account. Disconnect on Check & send to change it."
	else:
		le.tooltip_text = ""


func _lines_of(field: String) -> Array:
	var out: Array = []
	for l in (_f[field] as TextEdit).text.split("\n", false):
		if l.strip_edges() != "":
			out.append(l.strip_edges())
	return out


func _after_pull() -> void:
	_apply_scale()
	_counts_update()


func _apply_scale() -> void:
	look.set_body_scale(CommunityNpc.scale_of({ "look": { "height": (_f.height as HSlider).value, "build": (_f.build as HSlider).value } }))


func _counts_update() -> void:
	for k in _counts:
		var lim := CommunityNpc.limit(k)
		var lbl: Label = _counts[k]
		if LINE_FIELDS.has(k):
			var n := _lines_of(k).size()
			lbl.text = "%d of %d–%d lines" % [n, int(lim.get("min_lines", 0)), int(lim.get("max_lines", 5))]
		else:
			lbl.text = "%d / %d" % [(_f[k] as TextEdit).text.strip_edges().length(), int(lim.get("max", 300))]


func _has_file() -> bool:
	return not npc.is_empty()


func _validate() -> Array:
	return CommunityNpc.validate(npc, others)


func _where_text() -> String:
	return "%s %s. Once the pull request is merged, everyone meets them there in the next build. The file: %s" % [
		CommunityNpc.display_name(npc), ("keeps " if _has("wares") else "is a regular at ") + _stall_name(), CommunityNpc.repo_path(npc)]


func _file_text() -> String:
	return CommunityNpc.to_json(npc)


func _checked() -> void:
	pr_button.disabled = not errors.is_empty()
	_sync_send()


## Issue #1176: Send needs a connected account and a file with no errors.
func _sync_send() -> void:
	if send_button == null:
		return
	var on := GitHubAuth.connected()
	send_button.text = "Sending..." if _sending else ("Send" if on else "Connect GitHub to send")
	send_button.disabled = _sending or not on or not errors.is_empty()


# ------------------------------------------------------------------ send

func _open_pr() -> void:
	_pull()
	if not CommunityNpc.validate(npc, others).is_empty():
		_refresh_checks()
		return
	var link := CommunityNpc.pr_url(npc)
	var err := OS.shell_open(str(link.url))
	if not bool(link.full):
		DisplayServer.clipboard_set(CommunityNpc.to_json(npc))
		status.text = "The file is too long for a link: it is on your clipboard. Paste it into the page GitHub opened."
	else:
		status.text = "GitHub is open in your browser: sign in, then Propose new file and Create pull request."
	if err != OK:
		DisplayServer.clipboard_set(str(link.url))
		status.text = "Could not open the browser. The link is on your clipboard: paste it into one."


## Issue #1176: fork, commit and open the pull request (CommunitySubmission). The
## draft is kept whatever happens; pressing again carries on.
func _send() -> void:
	_pull()
	errors = CommunityNpc.validate(npc, others)
	if not errors.is_empty() or _sending:
		_refresh_checks()
		return
	_sending = true
	sent_row.visible = false
	_sync_send()
	status.text = "Taking their picture..."
	var still: PackedByteArray = await StillShot.npc(self, npc)      # issue #1177: in the pull request with the file
	var res: Dictionary = await CommunitySubmission.send(connect_box.client, CommunityNpc.submission(npc, still), func(t: String): status.text = t)
	_sending = false
	if bool(res.get("ok", false)):
		_sent_url = str(res.url)
		_sent_label.text = ("Sent: your pull request is updated. " if bool(res.get("updated", false)) else "Sent: ") + _sent_url
		sent_row.visible = true
		status.text = "Sent. They are in your game now; the link is in Settings > Community. Check its status on GitHub."
		CommunityNpc.keep_mine(npc, _sent_url, int(res.get("number", 0)))     # issue #1179
		sent.emit(npc, _sent_url)
	else:
		status.text = str(res.get("text", "Could not send."))
		if bool(res.get("connect_again", false)):
			GitHubAuth.forget()
			connect_box.refresh()
			_use_account()
	_sync_send()


func _export() -> void:
	_pull()
	var path := CommunityNpc.export_file(npc)
	if path == "":
		status.text = "Could not write the file."
		return
	DisplayServer.clipboard_set(CommunityNpc.to_json(npc))
	status.text = "Saved to %s (and copied)." % path
