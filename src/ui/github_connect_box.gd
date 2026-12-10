class_name GitHubConnectBox
extends VBoxContainer
## Issue #1175: Connect GitHub, as one box the Settings' Community page and the
## NPC builder's Check & send page both show.
##
##   not connected   "Connect GitHub": a short code (copied for you), GitHub's page
##                   opens in the browser, and the box waits for the approval
##   waiting         the code, big, with Copy code and Stop
##   connected       "Connected as @handle" and Disconnect (which says where on
##                   GitHub to revoke the game's access too)
##   not set up      this build has no app id (community.json github.client_id):
##                   says so, and the browser route still works
##
## `changed(login)` fires when the player connects or disconnects ("" then).

signal changed(login: String)

const INK_DIM := Color(1, 1, 1, 0.6)
const RED := Color("#e07060")
const GREEN := Color("#6ee07a")
const GOLD := Color("#d8b878")

var client: GitHubClient
var status: Label
var code_label: Label
var hint: Label
var button: Button
var copy_b: Button
var stop_b: Button
var revoke_b: Button
var _code := ""


func _ready() -> void:
	add_theme_constant_override("separation", 6)
	client = GitHubClient.new()
	add_child(client)
	client.code_ready.connect(_on_code)
	client.connected.connect(_on_connected)
	client.failed.connect(_on_failed)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(status)
	code_label = Label.new()
	code_label.add_theme_font_size_override("font_size", 28)
	code_label.add_theme_color_override("font_color", GOLD)
	code_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(code_label)
	hint = Label.new()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_color_override("font_color", INK_DIM)
	add_child(hint)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	add_child(h)
	button = Button.new()
	button.pressed.connect(_press)
	h.add_child(button)
	copy_b = Button.new()
	copy_b.text = "Copy code"
	copy_b.pressed.connect(func(): DisplayServer.clipboard_set(_code))
	h.add_child(copy_b)
	stop_b = Button.new()
	stop_b.text = "Stop"
	stop_b.pressed.connect(_stop)
	h.add_child(stop_b)
	revoke_b = Button.new()
	revoke_b.text = "Open GitHub's app settings"
	revoke_b.pressed.connect(func(): OS.shell_open(str(GitHubAuth.cfg().get("apps_url", "https://github.com/settings/applications"))))
	h.add_child(revoke_b)
	refresh()


## Show what is true now (connected or not), with no message.
func refresh() -> void:
	if status == null or client.busy:
		return
	code_label.visible = false
	copy_b.visible = false
	stop_b.visible = false
	revoke_b.visible = false
	button.visible = true
	button.disabled = false
	status.remove_theme_color_override("font_color")
	if GitHubAuth.connected():
		status.text = "Connected as @%s" % GitHubAuth.login()
		status.add_theme_color_override("font_color", GREEN)
		hint.text = "Pull requests you send from the game are opened from this account."
		button.text = "Disconnect"
	elif not GitHubAuth.configured():
		status.text = "GitHub sign-in is not set up in this build yet."
		hint.text = "You can still send what you make: the builder opens GitHub in your browser instead."
		button.visible = false
	else:
		status.text = "Not connected"
		hint.text = ("Connect once and the game opens pull requests for you. GitHub will ask you to let the game "
			+ "write to your public repositories: it uses that only to make your copy of this game and open pull requests from it.")
		button.text = "Connect GitHub"


func _press() -> void:
	if GitHubAuth.connected():
		GitHubAuth.forget()
		refresh()
		status.text = "Disconnected. The game forgot your sign-in."
		hint.text = "To take away the game's access on GitHub too, open GitHub's app settings and revoke it there."
		revoke_b.visible = true
		changed.emit("")
		return
	button.disabled = true
	status.text = "Asking GitHub for a code..."
	hint.text = ""
	client.sign_in()


func _on_code(user_code: String, url: String, expires_in: int) -> void:
	_code = user_code
	DisplayServer.clipboard_set(user_code)
	OS.shell_open(url)
	status.text = "Type this code on GitHub's page (it is on your clipboard):"
	code_label.text = user_code
	code_label.visible = true
	hint.text = "GitHub's page is open in your browser (%s). Sign in, paste the code and approve. This box carries on by itself. The code is good for %d minutes." % [url, maxi(1, expires_in / 60)]
	button.visible = false
	copy_b.visible = true
	stop_b.visible = true


func _on_connected(login: String) -> void:
	refresh()
	changed.emit(login)


func _on_failed(text: String) -> void:
	refresh()
	status.text = text
	status.add_theme_color_override("font_color", RED)
	if GitHubAuth.configured():
		button.text = "Try again"


func _stop() -> void:
	client.cancel()
	refresh()
	status.text = "Stopped. Nothing was connected."
