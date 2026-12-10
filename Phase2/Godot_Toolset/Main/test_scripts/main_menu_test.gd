#MAIN MENU TEST:
#	Checks the app's entry screen: it says which workspace the app is working
#	in, asks for one when it has none, remembers the one that is chosen, refuses
#	a directory that is not there, and does not ask at all when it is a menu
#	held inside another scene.
#	Run: godot3 --no-window --path Main res://test_scripts/main_menu_test.tscn

extends Node

const MENU = preload("res://screens/main_menu.tscn")

var failures = 0
var home = ""
var ashwood = ""


func _ready() -> void:
	print("--- main menu test ---")
	var dirs = Directory.new()
	dirs.make_dir_recursive("user://menu_test/ashwood")
	home = ProjectSettings.globalize_path("user://menu_test").rstrip("/")
	ashwood = home + "/ashwood"
	# The app remembers its workspace in a file of its own; a run of the tests
	# keeps its own, so it never reads or writes the author's.
	Workspace.settings_path = "user://menu_test/toolset.cfg"
	dirs.remove(Workspace.settings_path)
	Workspace.start([])

	var menu = MENU.instance()
	add_child(menu)
	yield(get_tree(), "idle_frame")
	_check(menu.get_node_or_null("VBoxContainer/WorkspaceRow/WorkspacePath") != null,
		"the menu says which workspace the app is working in")
	_check(menu.workspace_path.text == "none chosen", "and says so plainly when there is none")
	_check(menu.get_node_or_null("WorkspaceDialog") != null, "the menu holds the directory picker")
	_check(menu.workspace_dialog.mode == FileDialog.MODE_OPEN_DIR, "and the picker chooses a directory")
	_check(not menu.wants_workspace(), "a menu held inside another scene does not ask for one")

	# The menu the tree is running is the app's own screen, and that one asks.
	var app_menu = MENU.instance()
	get_tree().root.add_child(app_menu)
	_check(app_menu.wants_workspace(), "the app's own screen asks for a workspace when it has none")
	# Chosen before the frame turns, which is what keeps the deferred ask from
	# putting a picker up in the middle of a test run.
	Workspace.set_root(ashwood)
	_check(not app_menu.wants_workspace(), "and stops asking once it has one")
	app_menu.queue_free()

	# Change, and a directory arriving from the picker.
	menu._on_workspace_dir_selected(ashwood)
	_check(menu.workspace_path.text == ashwood, "a chosen workspace is shown in the row")
	_check(Workspace.root() == ashwood, "and is where the app works")
	_check(Workspace.load_root(Workspace.settings_path) == ashwood,
		"and is what the next run starts in")

	menu._on_workspace_dir_selected(home + "/gone")
	_check(Workspace.root() == ashwood, "a directory that is not there is not taken")
	_check(menu.workspace_path.text == ashwood, "and the row goes on saying where the app works")

	menu.prompt_for_workspace()
	_check(menu.workspace_dialog.visible, "Change puts the directory picker up")
	_check(menu.workspace_dialog.current_dir.rstrip("/") == ashwood, "and starts where the app is working")
	menu.workspace_dialog.hide()

	# With no workspace at all it starts in the app's own directory. One is
	# remembered now, so the remembering is taken away first.
	dirs.remove(Workspace.settings_path)
	Workspace.start([])
	menu._show_workspace()
	_check(menu.workspace_path.text == "none chosen", "the row says so again when the workspace is cleared")
	menu.prompt_for_workspace()
	_check(menu.workspace_dialog.current_dir.rstrip("/") == Workspace.globalize("user://"),
		"and the picker starts in the app's own directory")
	menu.workspace_dialog.hide()

	print("--- %d failure(s) ---" % failures)
	if failures > 0:
		OS.exit_code = 1
	get_tree().quit()


func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  " + label)
	else:
		failures += 1
		print("FAIL  " + label)
