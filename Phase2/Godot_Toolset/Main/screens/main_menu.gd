#MAIN MENU:
#	The toolset's entry screen: the wizards, and the workspace the app is
#	working in. Its windows hold unsaved work, so a request to close the app is
#	turned into a request to close each window first: a window whose content
#	refuses keeps the app open. Godot accepts the window close on its own by
#	default, which would skip that question entirely.
#	The workspace is the author's own directory. The menu says which one is
#	current and is the one place that asks for one when there is none - on a
#	first run, or after the remembered directory has been moved away. The
#	wizards do not ask: an author who is inside a module is not looking for a
#	directory.

extends Control

onready var workspace_path = get_node("VBoxContainer/WorkspaceRow/WorkspacePath")
onready var workspace_button = get_node("VBoxContainer/WorkspaceRow/ChangeWorkspaceButton")
onready var workspace_dialog = get_node("WorkspaceDialog")


func _ready() -> void:
	get_tree().set_auto_accept_quit(false)
	workspace_button.connect("pressed", self, "prompt_for_workspace")
	_show_workspace()
	# Whether this menu is the app's own screen is asked once the frame turns,
	# because a menu inside a scene that is still being built - a test's - has
	# to be left alone.
	call_deferred("_ask_if_no_workspace")


#FUNCTION: The workspace
#Notes: The row says where the app is working; Change asks for another
#	directory and remembers it, which is where the next run starts. Changing it
#	seeds the screens opened after it - a wizard already open goes on working
#	on the file it holds - so the row is the app's own place for actions of
#	this kind, with Help and About beside it when they are written.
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
