#MAIN MENU:
#	The toolset's entry screen: the wizards, the app's own actions, and the
#	module the app is working on. Its windows hold unsaved work, so a request
#	to close the app is turned into a request to close each window first: a
#	window whose content refuses keeps the app open. Before that question the
#	app writes what it holds for every file the run opened (ItemSession.flush),
#	so a close merges and this is where the merged trees reach their files; a
#	document that does not validate keeps the app open where the work is. Godot
#	accepts the window close on its own by default, which would skip that
#	question entirely.
#	The module is the one the author is working in, one at a time, which is how
#	the Aurora toolset works. The menu is the one place that asks for a module
#	when there is none - on a first run, or after the remembered module has been
#	moved away - and File > New module... writes one where the author names it
#	while File > Open module... opens one that is there. The wizards do not ask:
#	an author who is inside a module is not looking for a file. File > Save and
#	File > Reload are the app's too, rather than a button on each editor: one
#	module is open, so writing it and reading it again are things the app does,
#	and every window on the module follows the one tree the session holds.
#	The module itself is not carried on the form: a row saying which module is
#	open and a button beside it took room from the screen the author works on,
#	and which module is open is one of the app's own settings, kept in the file
#	they are read from, rather than something to keep in front of whoever is
#	editing.
#	Opening one is a FileDialog, as every picker in the app is: picking a file
#	is the operating system's dialog, and the app's own resizable windows are
#	for wizards. Godot 3.5 cannot mount a window inside a panel, so a dialog can
#	never wear the panel's chrome.
#	The View menu moves around the module: its Module Tree window shows what the
#	module holds, is opened by View > Module Tree, when a module is opened, and at
#	startup for a remembered module - down the left side, its title bar below the
#	menu row rather than over it; its Module, Items, Creatures, Regions,
#	Conversations and Space Map items bring up the six windows. The Space Map is
#	the spaces and the choices between them drawn, which is the one view of the
#	regions a list cannot give, and Conversations lists the module's dialogues
#	and opens each in a window of its own. The Tools
#	menu holds the two things that are
#	not a view of the module's sections: genre substitution and the older module
#	editor. Bringing one up raises the window that already holds it rather
#	than stacking another copy. A window pushed behind another is brought back by
#	pressing it: the press raises the window it lands on before the engine hands
#	it to the control under the pointer, so clicking a form's field in a window
#	over the one in front works the first time.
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
const ACTION_NEW_MODULE := 1
const ACTION_OPEN_MODULE := 2
const ACTION_QUIT := 3
const ACTION_ABOUT := 4
const ACTION_VIEW_MODULE_TREE := 5
const ACTION_VIEW_ITEMS := 6
const ACTION_VIEW_REGIONS := 7
const ACTION_VIEW_MODULE := 8
const ACTION_VIEW_CREATURES := 9
const ACTION_SAVE := 10
const ACTION_RELOAD := 11
const ACTION_GENRE_SUBSTITUTION := 12
const ACTION_MODULE_CREATION := 13
const ACTION_VIEW_MAP := 14
const ACTION_VIEW_CONVERSATIONS := 15
const ACTION_FIND := 16
const ACTION_VIEW_FLAGS := 17
const APP_ACTIONS := [
	{"menu": "File", "id": ACTION_NEW_MODULE, "label": "New module...", "accel": 0},
	{"menu": "File", "id": ACTION_OPEN_MODULE, "label": "Open module...", "accel": 0},
	{"menu": "File", "id": ACTION_SAVE, "label": "Save", "accel": KEY_MASK_CTRL | KEY_S},
	{"menu": "File", "id": ACTION_RELOAD, "label": "Reload", "accel": 0},
	{"menu": "File", "id": ACTION_QUIT, "label": "Quit", "accel": KEY_MASK_CTRL | KEY_Q},
	{"menu": "Edit", "id": ACTION_FIND, "label": "Find in Module Tree...",
		"accel": KEY_MASK_CTRL | KEY_F},
	{"menu": "View", "id": ACTION_VIEW_MODULE_TREE, "label": "Module Tree", "accel": 0},
	{"menu": "View", "id": ACTION_VIEW_MODULE, "label": "Module", "accel": 0},
	{"menu": "View", "id": ACTION_VIEW_ITEMS, "label": "Items", "accel": 0},
	{"menu": "View", "id": ACTION_VIEW_CREATURES, "label": "Creature templates", "accel": 0},
	{"menu": "View", "id": ACTION_VIEW_REGIONS, "label": "Regions", "accel": 0},
	{"menu": "View", "id": ACTION_VIEW_CONVERSATIONS, "label": "Conversations", "accel": 0},
	{"menu": "View", "id": ACTION_VIEW_FLAGS, "label": "Flags", "accel": 0},
	{"menu": "View", "id": ACTION_VIEW_MAP, "label": "Space Map", "accel": 0},
	{"menu": "Tools", "id": ACTION_GENRE_SUBSTITUTION, "label": "Genre Substitution", "accel": 0},
	{"menu": "Tools", "id": ACTION_MODULE_CREATION, "label": "Module Creation", "accel": 0},
	{"menu": "Help", "id": ACTION_ABOUT, "label": "About", "accel": 0},
]
# Saving and quitting are input actions rather than only lines in a popup: an
# accelerator on a popup item answers while that popup is open, and Ctrl+S and
# Ctrl+Q have to work with no menu in sight.
const SAVE_ACTION := "app_save"
const QUIT_ACTION := "app_quit"
# Find is one too, for the same reason: the Edit menu's item shows Ctrl+F, and
# the key has to answer wherever the author is in the app.
const FIND_ACTION := "app_find"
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
const ItemDocument = preload("res://middleware/items/ItemDocument.gd")
const ItemSession = preload("res://middleware/items/ItemSession.gd")
const WindowOpener = preload("res://user_interface/window_opener.gd")
const MODULE_TREE = preload("res://screens/module_tree/module_tree.tscn")
const ITEMS_SCENE := "res://screens/wizards/item_creation/item_creation_wizard.tscn"
const MODULE_SCENE := "res://screens/module_editor/module_editor.tscn"
const CREATURES_SCENE := "res://screens/creatures_editor/creatures_editor.tscn"
const REGIONS_SCENE := "res://screens/regions_editor/regions_editor.tscn"
const CONVERSATIONS_SCENE := "res://screens/conversations_editor/conversations_editor.tscn"
const FLAGS_SCENE := "res://screens/flags_editor/flags_editor.tscn"
const MAP_SCENE := "res://screens/regions_canvas/regions_canvas.tscn"
const GENRE_SCENE := "res://screens/wizards/genre_substitution/genre_substitution_wizard.tscn"
const MODULE_CREATION_SCENE := "res://screens/wizards/module_creation/module_creation_wizard.tscn"
const ITEMS_TITLE := "Items"
const MODULE_TITLE := "Module"
const CREATURES_TITLE := "Creature templates"
const REGIONS_TITLE := "Regions"
const CONVERSATIONS_TITLE := "Conversations"
const FLAGS_TITLE := "Flags"
const MAP_TITLE := "Space Map"
const GENRE_TITLE := "Genre Substitution"
const MODULE_CREATION_TITLE := "Module Editor"

# The two things the module picker does. It is one dialog, and its mode is what
# it is for: opened on a module that is there, or on a name for a new one. Godot
# resets a FileDialog's title when its mode is set, so a prompt sets the mode
# first and the title after it.
const TITLE_OPEN := "Open a module"
const TITLE_NEW := "New module"
# The name the new-module picker starts on: a name to be replaced, not one the
# author is likely to accept unread.
const NEW_MODULE_FILE := "New_Module.json"

onready var menu_row = get_node("MenuBar/MenuRow")
onready var module_dialog = get_node("ModuleDialog")
onready var notice_dialog = get_node("NoticeDialog")
onready var about_dialog = get_node("AboutDialog")
onready var leave_dialog = get_node("LeaveDialog")

# The document reader and writer, for the new module the frame itself creates.
var api = ItemDocument.new()
# The module tree window this frame keeps up, and the scene inside it. The two
# are cleared when the window is closed, so either both are valid or neither is.
var module_tree_window = null
var module_tree = null

# What the author was leaving when a write was refused and the question went up:
# {"what": "quit"} or {"what": "open", "path": the module chosen}. A dictionary
# rather than a callback, this Godot having no lambdas to hand one over in, and
# empty while no question is up.
var pending_leave = {}


func _ready() -> void:
	get_tree().set_auto_accept_quit(false)
	_build_menu()
	_ensure_shortcuts()
	_follow_scale()
	about_dialog.get_ok().text = "Close"
	notice_dialog.get_ok().text = "Close"
	# The one way out of a refused write: the asking button says what leaving
	# costs, and the other one stays put. Its own text is set where the question
	# is put, since quitting and opening another module are not the same word.
	leave_dialog.get_cancel().text = "Stay"
	_build_about_links()
	CurrentModule.connect("module_changed", self, "_on_module_changed")
	# Whether this menu is the app's own screen is asked once the frame turns,
	# because a menu inside a scene that is still being built - a test's - has
	# to be left alone. The module the app was started with was opened by the
	# autoload before this screen existed, so its change was said to no one: the
	# tree asks once the frame turns whether there is a module to show.
	call_deferred("_ask_if_no_module")
	call_deferred("_open_module_tree_if_current")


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


#FUNCTION: A press on a window
#Params: any input event
#Returns: nothing
#Notes: The windows are this screen's children and draw in that order, so the
#	one a press lands on is raised over its neighbours before the GUI pass hands
#	the press to the control under the pointer. A press not on a window, or one
#	made while a dialog is up, leaves the order as it was.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == BUTTON_LEFT:
		WindowOpener.raise_window_at(self, event.position)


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
		quit_app()
		return
	if event.is_action_pressed(SAVE_ACTION):
		get_tree().set_input_as_handled()
		_save_module()
		return
	if event.is_action_pressed(FIND_ACTION):
		get_tree().set_input_as_handled()
		_find_in_module_tree()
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
		ACTION_NEW_MODULE:
			prompt_for_new_module()
		ACTION_OPEN_MODULE:
			prompt_for_module()
		ACTION_SAVE:
			_save_module()
		ACTION_RELOAD:
			_reload_module()
		ACTION_QUIT:
			quit_app()
		ACTION_VIEW_MODULE_TREE:
			_show_module_tree()
		ACTION_FIND:
			_find_in_module_tree()
		ACTION_VIEW_ITEMS:
			WindowOpener.open_or_raise(self, ITEMS_SCENE, ITEMS_TITLE)
		ACTION_VIEW_MODULE:
			WindowOpener.open_or_raise(self, MODULE_SCENE, MODULE_TITLE)
		ACTION_VIEW_CREATURES:
			WindowOpener.open_or_raise(self, CREATURES_SCENE, CREATURES_TITLE)
		ACTION_VIEW_REGIONS:
			WindowOpener.open_or_raise(self, REGIONS_SCENE, REGIONS_TITLE)
		ACTION_VIEW_CONVERSATIONS:
			WindowOpener.open_or_raise(self, CONVERSATIONS_SCENE, CONVERSATIONS_TITLE)
		ACTION_VIEW_FLAGS:
			WindowOpener.open_or_raise(self, FLAGS_SCENE, FLAGS_TITLE)
		ACTION_VIEW_MAP:
			WindowOpener.open_or_raise(self, MAP_SCENE, MAP_TITLE)
		ACTION_GENRE_SUBSTITUTION:
			WindowOpener.open_or_raise(self, GENRE_SCENE, GENRE_TITLE)
		ACTION_MODULE_CREATION:
			WindowOpener.open_or_raise(self, MODULE_CREATION_SCENE, MODULE_CREATION_TITLE)
		ACTION_ABOUT:
			about_dialog.dialog_text = about_text()
			var room = _dialog_size()
			# The width is asked for; the height is what the text needs, up to
			# the room About is allowed.
			var width = min(ABOUT_SIZE.x * UiScale.scale, room.x)
			var height = min(about_dialog.get_combined_minimum_size().y, room.y)
			about_dialog.popup_centered(Vector2(width, height))
	# A window opened from the View menu may have read or joined the file's
	# session; the tree follows it so the module in memory is what is drawn, and a
	# change made there redraws the tree.
	if is_instance_valid(module_tree) and module_tree.has_method("follow_session"):
		module_tree.follow_session()


func _ensure_shortcuts() -> void:
	_add_shortcut(SAVE_ACTION, KEY_S)
	_add_shortcut(QUIT_ACTION, KEY_Q)
	_add_shortcut(FIND_ACTION, KEY_F)


# Ctrl and a key, the way a desktop app spells its own actions. A key already
# taken by the project's input map is left as it was rather than added again.
func _add_shortcut(action: String, scancode: int) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	var key = InputEventKey.new()
	key.scancode = scancode
	key.control = true
	InputMap.action_add_event(action, key)


#FUNCTION: About
#Returns: what the app says about itself, and where its links go
#Notes: What it is, which build of it, and what it is running on - the things
#	wanted when something has gone wrong, and what a bug report needs to be
#	about a particular build. The name it shows and the version it shows come
#	from the project file, which is the file the engine reads and the one an
#	export carries, so About and the build cannot disagree. The name shown is
#	the display name the project carries, falling back to the name it is kept
#	under - which is the one Godot names the app's own directory after. Which
#	module is open is not said here: it is one of the app's own settings, kept
#	in the file they are read from, not something to read off a dialog.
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


#FUNCTION: The module
#Notes: The picker answers two questions, so what a chosen file means is read
#	off the mode it was opened in: a name is a new module to write, and an
#	existing file is one to open. Opening one seeds the screens opened after it -
#	a wizard already open goes on working on the file it holds.
func _on_module_file_selected(path: String) -> void:
	# The run's work is written before another module is chosen: the frame owns
	# the sessions, so this is where the "save when a module changes" rule lives
	# (ItemSession.flush). A refusal is put to the author as a question, and only
	# a "stay" keeps them where the work is - nothing the rules refuse is written
	# either way.
	if module_dialog.mode == FileDialog.MODE_SAVE_FILE:
		# A new module leaves no file behind it: the author's own is still the one
		# they are in, so a refusal here is a notice rather than a way out.
		if not _flush_sessions():
			return
		_new_module(path)
		return
	if not _flush_sessions({"what": "open", "path": path}):
		return
	if not _close_module_windows():
		return
	CurrentModule.open(path)


#FUNCTION: Close the windows open on the module being left
#Params: whether they are asked first
#Returns: whether every one of them went
#Notes: A window on a file is a window on the module the app is working on, so
#	another module chosen closes them: what they held is in the tree the flush
#	just wrote, and one left open would be editing a file that is no longer
#	current. The module tree is the frame's own window and stays: it follows the
#	module in place rather than being stacked per module. A window that still
#	refuses - a place window holding a draft, say - is where the author stays,
#	and the module is not changed. The asking is what a window's own keep-changes
#	question is (request_close); it is skipped when the author has already
#	answered the frame's question about the same work, since asking again would
#	put the same refusal back in front of them one window at a time.
func _close_module_windows(asking := true) -> bool:
	for child in get_children():
		if not (child is Control) or child == module_tree_window:
			continue
		if not child.has_method("request_close"):
			continue
		if not asking:
			child.queue_free()
			continue
		if not child.request_close():
			return false
	return true


#FUNCTION: Write what the run holds
#Params: the transition the write is for, if one is being made
#Returns: whether everything was written
#Notes: Every node window's typing is merged into its tree, then each held session
#	with changes is written (ItemSession.flush). Only a problem this run's edit made
#	refuses it: a fault the file already had is reported, not a reason to be unable
#	to leave the module. A transition is not made on its own account - the author is
#	asked (see _ask_to_leave), and may leave without the work - while a write with
#	nothing being left behind it (File > New module) is only said: the windows and
#	their work are still there to be fixed with an explicit Save, and quitting is
#	still a way out of it.
func _flush_sessions(what := {}) -> bool:
	var problems = ItemSession.flush(self)
	if problems.empty():
		return true
	if what.empty():
		notice("Some work could not be saved:\n" + str(problems[0]), "Not saved")
		return false
	_ask_to_leave(problems, what)
	return false


#FUNCTION: Ask whether to leave without the work
#Params: the problems the write came back with, and what is being left
#Notes: The door out of a refused write. The author is told what could not be
#	saved, in the words the write used, and what leaving costs; the two answers
#	are to go anyway (a detail of a ConfirmationDialog, whose ok button is what
#	was confirmed) and to stay, which leaves everything exactly as it was. What
#	the question was asked about is kept (pending_leave), because the answer
#	comes back to the frame rather than to this call.
func _ask_to_leave(problems: Array, what: Dictionary) -> void:
	pending_leave = what
	var quitting = str(what.get("what", "")) == "quit"
	leave_dialog.window_title = "Not saved"
	leave_dialog.dialog_text = ("Some work could not be saved:\n\n%s\n\n%s discards it, and the "
		+ "file keeps what is already on disk.") % [
			PoolStringArray(problems).join("\n"),
			"Quitting now" if quitting else "Opening another module now"]
	leave_dialog.get_ok().text = "Quit without saving" if quitting else "Leave without saving"
	leave_dialog.popup_centered(_dialog_size())


#FUNCTION: The author will leave without the work
#Notes: What the question's ok button comes to. Quitting ends the app; opening
#	another module puts the windows on the file being left away unasked - they
#	hold the work the author has just agreed to lose - and makes the chosen
#	module current. Nothing is written here: what the write refused stays refused.
func _on_leave_confirmed() -> void:
	var what = pending_leave
	pending_leave = {}
	match str(what.get("what", "")):
		"quit":
			_quit_now()
		"open":
			_close_module_windows(false)
			CurrentModule.open(str(what.get("path", "")))


#FUNCTION: Save the module
#Notes: What File > Save does now that the editors carry no Save button of their
#	own. A save is a save of the module in memory, so every open window's typing
#	is merged into the one tree and the current module's session is written with
#	the transition's own rule (ItemSession.flush, named that one file): a problem
#	this run's edit made refuses it, while a fault the file already had does not
#	keep the author from writing the rest, and the written file is read back so
#	the revision in hand is its own. The file written is the current module's: a
#	session the run read earlier and moved off is not rewritten by a Save the
#	author aimed at the module they are in. Every window on the file is on the
#	session - the regions window included - so the tree the flush writes is the
#	one every window is looking at. A refusal is said in a notice rather than a
#	bar: the frame has no status line, and the author asked for the whole module.
func _save_module() -> void:
	if not CurrentModule.has_module():
		notice("No module is open.\nOpen one from File > Open module...", "Not saved")
		return
	if ItemSession.find(self, CurrentModule.path) == null:
		notice("No editor has this module open, so there is nothing to save.", "Not saved")
		return
	var problems = ItemSession.flush(self, CurrentModule.path)
	if not problems.empty():
		notice("The module was not saved:\n" + str(problems[0]), "Not saved")


#FUNCTION: Read the current module again
#Notes: What File > Reload does: the session the windows share is read from the
#	file again, so every window on the module redraws from the file as it now
#	stands - another writer's edit, or a change made outside the app. Each
#	window's unsaved typing is left in its window rather than merged, since
#	reloading is the opposite of saving; a window opened on one node says it
#	holds a change and that closing will ask which to keep. Every window on the
#	file is on the session, so the one read is every window's reading. With no
#	module open there is nothing to read, and a file that cannot be parsed is
#	said in a notice rather than shown as an empty module.
func _reload_module() -> void:
	if not CurrentModule.has_module():
		notice("No module is open.\nOpen one from File > Open module...", "Nothing to reload")
		return
	var session = ItemSession.find(self, CurrentModule.path)
	if session == null:
		notice("No editor has this module open, so there is nothing to reload.",
			"Nothing to reload")
		return
	if not session.open(CurrentModule.path):
		notice("The module could not be read:\n" + str(session.errors[0]), "Not reloaded")


#FUNCTION: A new module
#Params: the path the picker gave
#Returns: nothing
#Notes: A new module is a module document with an empty items section and no
#	regions, written where the author named it and then made current, so the
#	wizards have a module to work on. An existing file is never written over -
#	that would destroy a module the author already has, and Open is the way to
#	work on one that is there - and a document that cannot be written says why
#	rather than leaving the app looking as though it has a module.
func _new_module(path: String) -> void:
	var target = path if path.ends_with(".json") else path + ".json"
	if File.new().file_exists(target):
		var taken = "A module document already exists at\n%s" % target
		notice(taken + "\nChoose another name, or open it from File > Open module...")
		return
	var doc = api.empty_document()
	doc["module"] = _module_name_of(target)
	var saved = api.save_path(target, {}, "", doc, ItemDocument.SECTIONS)
	if not saved.ok:
		notice("The module could not be created:\n" + str(saved.errors[0]))
		return
	if not _close_module_windows():
		return
	CurrentModule.open(target)


# The module a document names: its file's, without the extension and without
# the suffix an old items file carried - the same rule CurrentModule reads the
# current module by, so the name a new document is written with is the one the
# frame will call it.
func _module_name_of(path: String) -> String:
	var name = path.get_file()
	if name.ends_with(".json"):
		name = name.substr(0, name.length() - ".json".length())
	if name.ends_with("_items"):
		name = name.substr(0, name.length() - "_items".length())
	return name


# A notice about something the app could not do, or would not: the title says
# what it was about, and the text says what happened.
func notice(text: String, title := TITLE_NEW) -> void:
	notice_dialog.window_title = title
	notice_dialog.dialog_text = text
	var room = _dialog_size()
	notice_dialog.popup_centered(Vector2(min(520 * UiScale.scale, room.x), room.y * 0.3))


#FUNCTION: The module tree
#Notes: The tree is the frame's own window: one per app, shown with the module
#	and brought up again by View > Module Tree. Refreshing it in place is what
#	keeps an open tree true when another module is opened, rather than stacking
#	a window for each one.
func _show_module_tree() -> Control:
	if is_instance_valid(module_tree_window) and module_tree_window.is_inside_tree():
		module_tree.refresh()
		WindowOpener.raise_window(module_tree_window)
		return module_tree_window
	module_tree = MODULE_TREE.instance()
	module_tree_window = WindowOpener.open(self, module_tree, "Module Tree")
	module_tree_window.connect("tree_exited", self, "_on_module_tree_closed")
	return module_tree_window


#FUNCTION: Find in the module tree
#Notes: Ctrl+F and Edit > Find in Module Tree. Finding is the tree's own row, so
#	this is only the way to it from anywhere in the app: the window is brought up
#	as View > Module Tree brings it up, and the panel puts the cursor in its field.
#	With no module open the panel has no field to come to and says so in place of
#	the tree, so the window is raised and the find row stays shut with it.
func _find_in_module_tree() -> void:
	_show_module_tree()
	if is_instance_valid(module_tree):
		module_tree.focus_find()


#FUNCTION: The tree the app was started with
#Notes: The autoload opened the remembered module before this screen existed, so
#	its change never reached the screen's listener. It is asked for once the
#	frame has turned, which is also when the menu row above the tree has been
#	laid out: the tree places its title bar below that row.
func _open_module_tree_if_current() -> void:
	if not is_apps_own_screen():
		return
	if CurrentModule.has_module():
		_show_module_tree()


#FUNCTION: The module changed
#Notes: New and Open module both say so. An open tree follows the module in
#	place; a tree the author closed is opened again when a module is opened, and
#	stays closed when the app merely loses the one it had.
func _on_module_changed(_path: String) -> void:
	if not is_apps_own_screen():
		return
	if is_instance_valid(module_tree_window) and module_tree_window.is_inside_tree():
		module_tree.refresh()
		return
	if _path != "":
		_show_module_tree()


# The window going makes the scene inside it go too, so neither is kept.
func _on_module_tree_closed() -> void:
	module_tree_window = null
	module_tree = null


#FUNCTION: The theme
#Notes: The app's own screen carries the theme everything in front of the
#	author draws with: the panels opened from it are its children, and a
#	dialog embedded in the app window draws with the theme of the control it
#	was put in. So a new text size is one theme put on one screen, rather than
#	a walk over every control, and a menu held inside another scene is left
#	without one, the way it is left not asking for a module.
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
	# Every dialog this screen holds is drawn the app's way, the line around its
	# band included - the one a module is opened with most of all, since its band
	# stands against the menu bar it was opened from. One call, so a dialog added
	# to the scene later needs nothing said here.
	DialogLayout.fit_all(self)


# Reports whether this menu is the app's own screen: the menu the tree is
# running, rather than one held inside another scene. Only that one asks for a
# module and answers the app's keys, so a menu inside a panel, were there
# ever one, would leave both alone.
func is_apps_own_screen() -> bool:
	return get_parent() == get_tree().root


#FUNCTION: The app's header
#Params: nothing
#Returns: how far down the menu row reaches, in pixels
#Notes: The menu row is the app's header rather than room for its windows: the
#	room is what is below the row, and a window that fills the app fills that
#	room and no more, so the menus a window was opened from stay readable. The
#	row's height follows the theme with everything else, so it is read rather
#	than fixed.
func header_height() -> float:
	return get_node("MenuBar").rect_size.y


# Reports whether this menu has to ask for a module.
func wants_module() -> bool:
	return CurrentModule.needs_choice() and is_apps_own_screen()


func _ask_if_no_module() -> void:
	if wants_module():
		prompt_for_module()


func prompt_for_module() -> void:
	module_dialog.mode = FileDialog.MODE_OPEN_FILE
	module_dialog.window_title = TITLE_OPEN
	if CurrentModule.has_module():
		module_dialog.current_path = CurrentModule.path
	else:
		module_dialog.current_dir = CurrentModule.globalize("user://")
	module_dialog.popup_centered(_dialog_size())


# The same picker, in its other mode: a name for a module that is not written
# yet. It starts in the current module's directory, since that is where the
# author's files are, or in the app's own directory with none open.
func prompt_for_new_module() -> void:
	module_dialog.mode = FileDialog.MODE_SAVE_FILE
	module_dialog.window_title = TITLE_NEW
	if CurrentModule.has_module():
		module_dialog.current_dir = CurrentModule.directory()
	else:
		module_dialog.current_dir = CurrentModule.globalize("user://")
	module_dialog.current_file = NEW_MODULE_FILE
	module_dialog.popup_centered(_dialog_size())


# Dialogs are sized from the app window rather than a fixed rectangle: the type
# can be drawn larger, and a file list that stayed 1024x600 would crowd itself
# once the type outgrew it.
func _dialog_size() -> Vector2:
	return get_viewport().size * 0.9


func _notification(what: int) -> void:
	if what == MainLoop.NOTIFICATION_WM_QUIT_REQUEST:
		quit_app()


# The run's work is written first, as choosing another module does: leaving the
# app is one of the two points its sessions are flushed at. Once written, the
# editor windows have nothing to ask about and close; a window still holding a
# draft of its own - a place window, say - still asks. A write the rules refuse
# does not hold the author in the app: they are asked whether to leave without it
# (_ask_to_leave), and only a "stay" keeps them here, with the work still in hand.
# The app's own Quit runs this without a window-manager request - the menu item,
# the accelerator and Ctrl+Q all come here - so the window's place is remembered
# here too, not only when the window manager asks.
func quit_app() -> void:
	if not _flush_sessions({"what": "quit"}):
		return
	_finish_quit()


# Each open panel is asked to close. One that refuses has put up its own
# question, so the app stays to let it be answered; closing again after that
# runs this once more, over whatever windows are left.
func _finish_quit() -> void:
	for child in get_children():
		if child is Control and child.has_method("request_close"):
			if not child.request_close():
				return
	_quit_now()


# The last of it, and the door both quit paths end at: the window's place is kept
# and the app goes. It is reached without the windows being asked when the author
# has already answered the frame's own question about the same work.
func _quit_now() -> void:
	Settings.save_window()
	get_tree().quit()
