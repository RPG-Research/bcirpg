#MAIN MENU:
#	The toolset's entry screen: the wizards, the app's own actions, and the
#	workspace the app is working in. Its windows hold unsaved work, so a request
#	to close the app is turned into a request to close each window first: a
#	window whose content refuses keeps the app open. Godot accepts the window
#	close on its own by default, which would skip that question entirely.
#	The workspace is the author's own directory. The menu is the one place that
#	asks for one when there is none - on a first run, or after the remembered
#	directory has been moved away - and File > Change workspace... asks for
#	another. The wizards do not ask: an author who is inside a module is not
#	looking for a directory.
#	The workspace itself is not carried on the form: a row saying where the app
#	works and a button beside it took room from the screen the author works on,
#	and where the app works is one of the app's own settings, kept in the file
#	they are read from, rather than something to keep in front of whoever is
#	editing.
#	Choosing is a FileDialog, as every picker in the app is: picking a file or a
#	directory is the operating system's dialog, and the app's own resizable
#	windows are for wizards. Godot 3.5 cannot mount a window inside a panel, so a
#	dialog can never wear the panel's chrome.
#	The app's own actions are the menu row across the top, on the app's own bar.
#	The menus are nodes in the scene, so the row is there to be seen and
#	rearranged in the editor, and their items are one list in APP_ACTIONS below,
#	so adding an action is a line there rather than a button somewhere. An item
#	that acts on the open windows asks them first, exactly as closing the app
#	does.
#	The row answers to the keyboard the way a desktop menu bar does - Alt and a
#	menu's first letter opens it, Left and Right move along the row - because
#	Godot 3.5's MenuButton gives neither: it is a button that pops its popup.
#	The app's own screen also carries the theme the app draws with - the one
#	UiScale builds - which is how one assignment reaches the panels opened from
#	the menu and the dialogs embedded in them.

extends Control

# The app's actions, in one place: the menu they belong to - the name of a
# MenuButton in the row - the id the popup reports, what the item says, and the
# key that answers for it, if any.
const ACTION_CHANGE_WORKSPACE := 1
const ACTION_QUIT := 2
const ACTION_ABOUT := 3
const APP_ACTIONS := [
	{"menu": "File", "id": ACTION_CHANGE_WORKSPACE, "label": "Change workspace...", "accel": 0},
	{"menu": "File", "id": ACTION_QUIT, "label": "Quit", "accel": KEY_MASK_CTRL | KEY_Q},
	{"menu": "Help", "id": ACTION_ABOUT, "label": "About", "accel": 0},
]
# Quitting is an input action rather than only a line in a popup: an accelerator
# on a popup item answers while that popup is open, and Ctrl+Q has to work with
# no menu in sight.
const QUIT_ACTION := "app_quit"
# What the app is called, what it is shown as, and which version of itself this
# build is. All three are the project file's, kept beside each other there, so a
# name is changed in the file the engine already reads rather than in the app.
# They are two names because they do different jobs: the project's own name is
# the one the app is kept under - Godot names the directory its settings live in
# after it - so the name shown to the author can change without moving
# everything the app remembers.
const NAME_SETTING := "application/config/name"
const DISPLAY_NAME_SETTING := "application/config/display_name"
const VERSION_SETTING := "application/config/version"
# The room About asks for at the size the app was built at: how wide the text
# is read in, and the most height it is given. The height itself is whatever
# the text needs - two lines do not want the room a page of paths did - and
# the type can be drawn larger, so the width grows with it.
const ABOUT_SIZE := Vector2(520, 200)
# Where the game this app belongs to lives, and where its source does. About
# offers these to be opened: Godot 3.5's dialog text is a plain Label with no
# links in it, so a link is a button that opens the browser rather than a word
# to click.
const GAME_URL := "https://www.bcirpg.com/"
const SOURCE_URL := "https://github.com/RPG-Research/bcirpg/"
const LINK_GAME := "about_game"
const LINK_SOURCE := "about_source"
const ABOUT_LINKS := [
	{"action": LINK_GAME, "label": "About the game", "url": GAME_URL},
	{"action": LINK_SOURCE, "label": "Source code", "url": SOURCE_URL},
]

const DialogLayout = preload("res://user_interface/dialog_layout.gd")

onready var menu_row = get_node("MenuBar/MenuRow")
onready var workspace_dialog = get_node("WorkspaceDialog")
onready var about_dialog = get_node("AboutDialog")


func _ready() -> void:
	get_tree().set_auto_accept_quit(false)
	_build_menu()
	_ensure_quit_shortcut()
	_follow_scale()
	about_dialog.get_ok().text = "Close"
	_build_about_links()
	# Whether this menu is the app's own screen is asked once the frame turns,
	# because a menu inside a scene that is still being built - a test's - has
	# to be left alone.
	call_deferred("_ask_if_no_workspace")


#FUNCTION: The menu row
#Notes: Every MenuButton in the row is filled from APP_ACTIONS with the items
#	that name it. The items are the popup's own, so they take the keyboard, show
#	their keys, and can be disabled rather than taken away as the app grows.
func _build_menu() -> void:
	for child in _menus():
		var popup = child.get_popup()
		popup.clear()
		for action in APP_ACTIONS:
			if action["menu"] != child.name:
				continue
			# The accelerator is the item's third argument in this Godot; the
			# call returns nothing, so it is not an index to set it on after.
			popup.add_item(action["label"], action["id"], action["accel"])
		popup.connect("id_pressed", self, "_on_app_action")


# The row's menus, left to right, which is the order the row draws them in.
func _menus() -> Array:
	var menus = []
	for child in menu_row.get_children():
		if child is MenuButton:
			menus.append(child)
	return menus


#FUNCTION: The row from the keyboard
#Params: an unhandled key
#Returns: nothing
#Notes: Alt and a menu's first letter opens it and opens it again to put it
#	away, and Left and Right while a menu is open move along the row, wrapping
#	at the ends, the way a desktop menu bar does. Godot 3.5 gives neither, so
#	the row answers for the keys its buttons do not. A menu is opened by
#	pressing its button - the click the pointer makes - so the engine places and
#	focuses the popup rather than this code saying where it goes.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(QUIT_ACTION):
		get_tree().set_input_as_handled()
		quit_if_clear()
		return
	if not (event is InputEventKey):
		return
	var key = event as InputEventKey
	if not key.pressed or key.echo:
		return
	if key.alt and not key.shift and not key.control and key.scancode != 0:
		var named = _menu_starting_with(key.scancode)
		if named != null:
			get_tree().set_input_as_handled()
			_press_menu(named)
			return
	if key.scancode != KEY_LEFT and key.scancode != KEY_RIGHT:
		return
	var opened = _open_menu()
	if opened == null:
		return
	get_tree().set_input_as_handled()
	_hop(opened, 1 if key.scancode == KEY_RIGHT else -1)


# The menu whose first letter is this key, or null when no menu answers to it.
func _menu_starting_with(scancode: int) -> MenuButton:
	for menu in _menus():
		var letter = str(menu.text).strip_edges().substr(0, 1).to_upper()
		if letter != "" and OS.find_scancode_from_string(letter) == scancode:
			return menu
	return null


# The menu that is open, if one is.
func _open_menu() -> MenuButton:
	for menu in _menus():
		if menu.get_popup().visible:
			return menu
	return null


# Opens a menu by pressing its button, or puts it away when it is the one
# already open. A menu that is open takes a click for itself - that is how a
# popup closes when the pointer goes elsewhere - so it is put away first and the
# button pressed with nothing in the way.
func _press_menu(menu: MenuButton, toggle := true) -> void:
	if toggle and menu.get_popup().visible:
		menu.get_popup().hide()
		return
	var open = _open_menu()
	if open != null and open != menu:
		open.get_popup().hide()
	var point = menu.rect_global_position + menu.rect_size / 2
	for pressed in [true, false]:
		var click = InputEventMouseButton.new()
		click.button_index = BUTTON_LEFT
		click.pressed = pressed
		click.position = point
		Input.parse_input_event(click)


func _hop(open_menu: MenuButton, step: int) -> void:
	var menus = _menus()
	var index = menus.find(open_menu)
	if index < 0:
		return
	_press_menu(menus[(index + step + menus.size()) % menus.size()], false)


#FUNCTION: The app's actions
#Params: the id of the item that was picked
#Returns: nothing
#Notes: One handler, so what an action does is stated once whether it was
#	picked from a menu or pressed on the row below. Quit goes through the
#	asking of the open windows rather than straight to the tree, or a window
#	holding unsaved work would be closed without the question.
func _on_app_action(id: int) -> void:
	match id:
		ACTION_CHANGE_WORKSPACE:
			prompt_for_workspace()
		ACTION_QUIT:
			quit_if_clear()
		ACTION_ABOUT:
			about_dialog.dialog_text = about_text()
			var room = _dialog_size()
			# The width is asked for; the height is what the text needs, up to
			# the room About is allowed.
			var width = min(ABOUT_SIZE.x * UiScale.scale, room.x)
			var height = min(about_dialog.get_combined_minimum_size().y, room.y)
			about_dialog.popup_centered(Vector2(width, height))


func _ensure_quit_shortcut() -> void:
	if InputMap.has_action(QUIT_ACTION):
		return
	InputMap.add_action(QUIT_ACTION)
	var key = InputEventKey.new()
	key.scancode = KEY_Q
	key.control = true
	InputMap.action_add_event(QUIT_ACTION, key)


#FUNCTION: About
#Returns: what the app says about itself, and where its links go
#Notes: What it is, which build of it, and what it is running on - the things
#	wanted when something has gone wrong, and what a bug report needs to be
#	about a particular build. The name it shows and the version it shows come
#	from the project file, which is the file the engine reads and the one an
#	export carries, so About and the build cannot disagree. The name shown is
#	the display name the project carries, falling back to the name it is kept
#	under - which is the one Godot names the app's own directory after. Where
#	the app works is not said here:
#	the workspace is the author's own directory, chosen once and kept in the
#	app's own settings file, not something to read off a dialog.
#	The links are one list, so a link is a line there rather than a button
#	somewhere: each is added to the dialog in ABOUT_LINKS order, on the left
#	of the row, and answers by its action name.
func about_text() -> String:
	var version = app_version()
	var itself = app_name()
	if version != "":
		itself = "%s %s" % [itself, version]
	return "%s\nGodot %s" % [itself, str(Engine.get_version_info()["string"])]


# What the app is called on screen: the display name the project carries, or the
# name the project is kept under when it carries none - so a project that names
# the app once is enough, and a display name is only needed where the two differ.
func app_name() -> String:
	if ProjectSettings.has_setting(DISPLAY_NAME_SETTING):
		var shown = str(ProjectSettings.get_setting(DISPLAY_NAME_SETTING))
		if shown != "":
			return shown
	return str(ProjectSettings.get_setting(NAME_SETTING))


# The version this build of the toolset carries, as the project file gives it,
# or "" when it gives none. Godot 3.5 has no version setting of its own, so the
# key is the project's; a build without one says nothing about a version rather
# than showing an empty number.
func app_version() -> String:
	# Asked before it is read: Godot 3.5's get_setting takes no default, and
	# reading a key a project does not define is an error rather than null.
	if not ProjectSettings.has_setting(VERSION_SETTING):
		return ""
	return str(ProjectSettings.get_setting(VERSION_SETTING))


func _build_about_links() -> void:
	# The row is built from its end: a button placed on the left of the dialog's
	# own row goes to the front of it, so adding the links backwards leaves them
	# in the order ABOUT_LINKS reads.
	for i in range(ABOUT_LINKS.size() - 1, -1, -1):
		var link = ABOUT_LINKS[i]
		about_dialog.add_button(link["label"], false, link["action"])
	about_dialog.connect("custom_action", self, "_on_about_link")


func _on_about_link(action: String) -> void:
	var url = link_url(action)
	if url != "":
		OS.shell_open(url)


# The URL a link's action opens, or "" for an action that names no link.
func link_url(action: String) -> String:
	for link in ABOUT_LINKS:
		if link["action"] == action:
			return link["url"]
	return ""


#FUNCTION: The workspace
#Notes: Change asks for another directory and remembers it, which is where the
#	next run starts. Changing it seeds the screens opened after it - a wizard
#	already open goes on working on the file it holds.
func _on_workspace_dir_selected(directory: String) -> void:
	Workspace.set_root(directory)


#FUNCTION: The theme
#Notes: The app's own screen carries the theme everything in front of the
#	author draws with: the panels opened from it are its children, and a
#	dialog embedded in the app window draws with the theme of the control it
#	was put in. So a new text size is one theme put on one screen, rather than
#	a walk over every control, and a menu held inside another scene is left
#	without one, the way it is left not asking for a workspace.
#	The dialogs in the scene take their text's place from the theme too, since
#	the engine places it only when the dialog is built - before it has one.
func _follow_scale() -> void:
	if not is_apps_own_screen():
		return
	UiScale.connect("scale_changed", self, "_on_scale_changed")
	_apply_theme()


func _on_scale_changed(_scale: float) -> void:
	_apply_theme()


func _apply_theme() -> void:
	theme = UiScale.make_theme()
	DialogLayout.fit(workspace_dialog)
	DialogLayout.fit(about_dialog)


# Reports whether this menu is the app's own screen: the menu the tree is
# running, rather than one held inside another scene. Only that one asks for a
# workspace and answers the app's keys, so a menu inside a panel, were there
# ever one, would leave both alone.
func is_apps_own_screen() -> bool:
	return get_parent() == get_tree().root


# Reports whether this menu has to ask for a workspace.
func wants_workspace() -> bool:
	return Workspace.needs_choice() and is_apps_own_screen()


func _ask_if_no_workspace() -> void:
	if wants_workspace():
		prompt_for_workspace()


func prompt_for_workspace() -> void:
	if Workspace.has_root():
		workspace_dialog.current_dir = Workspace.root()
	else:
		workspace_dialog.current_dir = Workspace.globalize("user://")
	workspace_dialog.popup_centered(_dialog_size())


# Dialogs are sized from the app window rather than a fixed rectangle: the type
# can be drawn larger, and a file list that stayed 1024x600 would crowd itself
# once the type outgrew it.
func _dialog_size() -> Vector2:
	return get_viewport().size * 0.9


func _notification(what: int) -> void:
	if what == MainLoop.NOTIFICATION_WM_QUIT_REQUEST:
		quit_if_clear()


# Each open panel is asked to close. One that refuses has put up its own
# question, so the app stays to let it be answered; closing again after that
# runs this once more, over whatever windows are left.
# The app's own Quit runs this without a window-manager request - the menu
# item, the accelerator and Ctrl+Q all come here - so the window's place is
# remembered here too, not only when the window manager asks.
func quit_if_clear() -> void:
	for child in get_children():
		if child is Control and child.has_method("request_close"):
			if not child.request_close():
				return
	Settings.save_window()
	get_tree().quit()
