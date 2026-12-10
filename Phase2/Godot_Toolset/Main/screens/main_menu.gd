#MAIN MENU:
#	The toolset's entry screen: the wizards, the app's own actions, and the
#	workspace the app is working in. Its windows hold unsaved work, so a request
#	to close the app is turned into a request to close each window first: a
#	window whose content refuses keeps the app open. Godot accepts the window
#	close on its own by default, which would skip that question entirely.
#	The workspace is the author's own directory. The menu says which one is
#	current and is the one place that asks for one when there is none - on a
#	first run, or after the remembered directory has been moved away. The
#	wizards do not ask: an author who is inside a module is not looking for a
#	directory.
#	The app's own actions are the menu row across the top. The menus are nodes
#	in the scene, so the row is there to be seen and rearranged in the editor,
#	and their items are one list in APP_ACTIONS below, so adding an action is a
#	line there rather than a button somewhere. An item that acts on the open
#	windows asks them first, exactly as closing the app does.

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

onready var menu_row = get_node("MenuRow")
onready var workspace_path = get_node("VBoxContainer/WorkspaceRow/WorkspacePath")
onready var workspace_button = get_node("VBoxContainer/WorkspaceRow/ChangeWorkspaceButton")
onready var workspace_dialog = get_node("WorkspaceDialog")
onready var about_dialog = get_node("AboutDialog")


func _ready() -> void:
	get_tree().set_auto_accept_quit(false)
	_build_menu()
	_ensure_quit_shortcut()
	workspace_button.connect("pressed", self, "_on_change_workspace_pressed")
	about_dialog.get_ok().text = "Close"
	_show_workspace()
	# Whether this menu is the app's own screen is asked once the frame turns,
	# because a menu inside a scene that is still being built - a test's - has
	# to be left alone.
	call_deferred("_ask_if_no_workspace")


#FUNCTION: The menu row
#Notes: Every MenuButton in the row is filled from APP_ACTIONS with the items
#	that name it. The items are the popup's own, so they take the keyboard, show
#	their keys, and can be disabled rather than taken away as the app grows.
func _build_menu() -> void:
	for child in menu_row.get_children():
		if not (child is MenuButton):
			continue
		var popup = child.get_popup()
		popup.clear()
		for action in APP_ACTIONS:
			if action["menu"] != child.name:
				continue
			# The accelerator is the item's third argument in this Godot; the
			# call returns nothing, so it is not an index to set it on after.
			popup.add_item(action["label"], action["id"], action["accel"])
		popup.connect("id_pressed", self, "_on_app_action")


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
			about_dialog.popup_centered()


func _on_change_workspace_pressed() -> void:
	_on_app_action(ACTION_CHANGE_WORKSPACE)


func _ensure_quit_shortcut() -> void:
	if InputMap.has_action(QUIT_ACTION):
		return
	InputMap.add_action(QUIT_ACTION)
	var key = InputEventKey.new()
	key.scancode = KEY_Q
	key.control = true
	InputMap.action_add_event(QUIT_ACTION, key)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(QUIT_ACTION):
		quit_if_clear()


#FUNCTION: About
#Returns: what the app says about itself
#Notes: What it is, what it is running on, and where it is working - the three
#	things wanted when something has gone wrong. The toolset carries no version
#	of its own yet, so the engine's stands in, and where the workspace is
#	remembered is worth saying because it is the app's own file, not the
#	author's.
func about_text() -> String:
	var where = Workspace.root() if Workspace.has_root() else "none chosen"
	return "%s\nGodot %s\n\nWorkspace: %s\nRemembered in: %s" % [
		str(ProjectSettings.get_setting("application/config/name")),
		str(Engine.get_version_info()["string"]),
		where,
		ProjectSettings.globalize_path(Workspace.settings_path)]


#FUNCTION: The workspace
#Notes: The row says where the app is working; Change asks for another
#	directory and remembers it, which is where the next run starts. Changing it
#	seeds the screens opened after it - a wizard already open goes on working
#	on the file it holds - so the row is the app's own place for actions of
#	this kind.
func _show_workspace() -> void:
	if Workspace.has_root():
		workspace_path.text = Workspace.root()
		workspace_path.hint_tooltip = "The author's directory\nA relative path in a wizard is inside it"
	else:
		workspace_path.text = "none chosen"
		workspace_path.hint_tooltip = "No workspace directory is chosen"


# Reports whether this menu has to ask for a workspace. Only the app's own
# screen asks, which is the menu the tree is running rather than a menu inside
# another scene, so nothing puts a directory picker up in the middle of a test.
func wants_workspace() -> bool:
	return Workspace.needs_choice() and get_parent() == get_tree().root


func _ask_if_no_workspace() -> void:
	if wants_workspace():
		prompt_for_workspace()


func prompt_for_workspace() -> void:
	if Workspace.has_root():
		workspace_dialog.current_dir = Workspace.root()
	else:
		workspace_dialog.current_dir = Workspace.globalize("user://")
	workspace_dialog.popup_centered()


func _on_workspace_dir_selected(directory: String) -> void:
	if Workspace.set_root(directory):
		_show_workspace()


func _notification(what: int) -> void:
	if what == MainLoop.NOTIFICATION_WM_QUIT_REQUEST:
		quit_if_clear()


# Each open panel is asked to close. One that refuses has put up its own
# question, so the app stays to let it be answered; closing again after that
# runs this once more, over whatever windows are left.
func quit_if_clear() -> void:
	for child in get_children():
		if child is Control and child.has_method("request_close"):
			if not child.request_close():
				return
	get_tree().quit()
