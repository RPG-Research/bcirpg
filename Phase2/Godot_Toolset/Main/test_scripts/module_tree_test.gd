#MODULE TREE TEST:
#	Checks the window that shows the current module: its items and its regions,
#	read-only; the no-module and unreadable states; and the one action, a section
#	opened by double-click, which opens the right editor and raises it instead of
#	stacking another. The frame half - the window opening with the module and
#	following a change - is checked here on the app's own screen, and the View
#	menu itself in main_menu_test.
#	Run: godot3 --no-window --path Main res://test_scripts/module_tree_test.tscn

extends Node

const TREE = preload("res://screens/module_tree/module_tree.tscn")
const PANEL = preload("res://user_interface/PersistentWindow.tscn")
const MENU = preload("res://screens/main_menu.tscn")
const WindowOpener = preload("res://user_interface/window_opener.gd")

const ITEMS_SCENE := "res://screens/wizards/item_creation/item_creation_wizard.tscn"
const REGIONS_SCENE := "res://screens/wizards/module_creation/module_creation_wizard.tscn"
const MODULE_TREE_SCENE := "res://screens/module_tree/module_tree.tscn"

var failures = 0
var home = ""
var module_a = ""
var module_b = ""
var bad = ""


func _ready() -> void:
	print("--- module tree test ---")
	var dirs = Directory.new()
	dirs.make_dir_recursive("user://module_tree_test")
	home = ProjectSettings.globalize_path("user://module_tree_test").rstrip("/")
	# A run keeps its own remembered module and settings, so it never reads or
	# writes the author's.
	CurrentModule.settings_path = "user://module_tree_test/toolset.cfg"
	dirs.remove(CurrentModule.settings_path)
	CurrentModule.start([])
	UiScale.settings_path = "user://module_tree_test/ui_scale.cfg"
	dirs.remove(UiScale.settings_path)
	UiScale.start()
	Settings.path = "user://module_tree_test/settings.cfg"
	dirs.remove(Settings.path)

	module_a = home + "/Module_A.json"
	module_b = home + "/Module_B.json"
	bad = home + "/Bad.json"
	_write_json(module_a, _module_a())
	_write_json(module_b, _module_b())
	_write_text(bad, "{ not json")

	# The window in a host of its own: the checks below are of the content, so it
	# is put in a panel the way the frame would put it.
	var host = Control.new()
	host.rect_size = Vector2(1400, 900)
	add_child(host)
	var panel = PANEL.instance()
	host.add_child(panel)
	CurrentModule.open(module_a)
	var tree = TREE.instance()
	panel.add_child(tree)
	yield(get_tree(), "idle_frame")

	# Contents: the module at the root, then the two sections and what they hold.
	var contents = tree.get_node("Contents")
	var root = contents.get_root()
	_check(root != null and root.get_text(0) == "Module_A", "the root is the module's name")
	_check(not contents.hide_root, "the root is shown")
	var sections = _rows(root)
	_check(sections.size() == 2, "the module has two sections")
	_check(sections[0].get_text(0) == "Items (2)", "Items counts the definitions")
	_check(sections[0].get_metadata(0) == "items", "and says what section it is")
	var items = _rows(sections[0])
	_check(items.size() == 2, "with one row per definition")
	_check(items[0].get_text(0) == "sword - Iron Sword",
		"an item reads as its tag and its default name")
	_check(items[1].get_text(0) == "torch - Torch", "and so does the next")
	_check(sections[1].get_text(0) == "Regions (2)", "Regions counts the regions")
	_check(sections[1].get_metadata(0) == "regions", "and says what section it is")
	var regions = _rows(sections[1])
	_check(regions.size() == 2, "with one row per region")
	_check(regions[0].get_text(0) == "Realm", "a region is named by its name")
	_check(regions[1].get_text(0) == "Faerun", "and the next one too")
	var locations = _rows(regions[0])
	_check(locations.size() == 1 and locations[0].get_text(0) == "Island",
		"a location hangs under its region")
	var spaces = _rows(locations[0])
	_check(spaces.size() == 2 and spaces[0].get_text(0) == "Boat_000" and
		spaces[1].get_text(0) == "Boat_001", "a space hangs under its location, by id")
	var faerun_locations = _rows(regions[1])
	_check(faerun_locations.size() == 1 and faerun_locations[0].get_text(0) == "Gate",
		"the second region has its own location")
	_check(_rows(faerun_locations[0]).size() == 1 and
		_rows(faerun_locations[0])[0].get_text(0) == "Dock_000", "and its own space")

	# The window opens at the size the content asks for, with its own floor.
	_check(panel.rect_min_size == tree.MIN_SIZE, "the window keeps a minimum size")
	_check(panel.rect_size.x == tree.OPEN_SIZE.x, "and opens at the width the tree wants")
	_check(panel.anchor_left == 0.0 and panel.rect_position.x < 100,
		"down the left side, beside the work rather than over it")
	UiScale.set_scale(1.5)
	var wide_panel = PANEL.instance()
	host.add_child(wide_panel)
	var wide_tree = TREE.instance()
	wide_panel.add_child(wide_tree)
	yield(get_tree(), "idle_frame")
	_check(wide_panel.rect_size.x == tree.OPEN_SIZE.x * 1.5,
		"and asks for a wider window when the type is drawn larger")
	UiScale.set_scale(1.0)
	wide_panel.queue_free()

	# With no module the window says what to do rather than drawing an empty one.
	CurrentModule.close(false)
	tree.refresh()
	var status = tree.get_node("Status")
	_check(status.visible and not contents.visible, "with no module the tree steps aside")
	_check(status.text.find("No module is open") >= 0, "and says so")
	_check(status.text.find("File > Open module...") >= 0, "and where to open one")

	# A document that cannot be read is named, not drawn as an empty module.
	CurrentModule.open(bad)
	tree.refresh()
	_check(status.visible and not contents.visible, "an unreadable module shows the status")
	_check(status.text.find("Bad.json") >= 0, "with the file it could not read")
	_check(status.text.find("parse error") >= 0, "and the reason")

	# A section opened with a double-click opens its editor. The window is asked
	# for by scene, so it is the same answer after the window has been closed.
	CurrentModule.open(module_a)
	tree.refresh()
	# A refresh clears the tree, so the rows are taken again rather than kept
	# from before the no-module and unreadable checks above.
	root = contents.get_root()
	sections = _rows(root)
	sections[0].select(0)
	tree._on_item_activated()
	var items_panel = WindowOpener.find_scene(host, ITEMS_SCENE)
	_check(items_panel != null and items_panel.window_title() == "Items",
		"opening Items brings up the items editor, titled for it")
	_check(_count_scene(host, ITEMS_SCENE) == 1, "one window of it at a time")
	var marker = Control.new()
	host.add_child(marker)
	tree._on_item_activated()
	_check(_count_scene(host, ITEMS_SCENE) == 1, "opening it again does not stack another")
	_check(items_panel.get_index() == host.get_child_count() - 1,
		"and raises the one already open")
	_check(not tree.has_method("confirm_close"), "the tree holds no work to ask about on close")
	marker.queue_free()
	items_panel.queue_free()

	# The regions editor is the module editor the app already has, untouched.
	sections[1].select(0)
	tree._on_item_activated()
	var regions_panel = WindowOpener.find_scene(host, REGIONS_SCENE)
	_check(regions_panel != null and regions_panel.window_title() == "Module Editor",
		"opening Regions brings up the module editor")
	tree._on_item_activated()
	_check(_count_scene(host, REGIONS_SCENE) == 1, "and opening it again raises it")
	regions_panel.queue_free()
	yield(get_tree(), "idle_frame")
	tree.get_parent().queue_free()
	host.queue_free()
	yield(get_tree(), "idle_frame")

	# The frame opens the tree with the module. Only the app's own screen does
	# this, so it is the menu at the root that is asked, not one held in a scene.
	CurrentModule.open(module_a)
	var app_menu = MENU.instance()
	get_tree().root.add_child(app_menu)
	yield(get_tree(), "idle_frame")
	var tree_panel = WindowOpener.find_scene(app_menu, MODULE_TREE_SCENE)
	_check(tree_panel != null and tree_panel.window_title() == "Module Tree",
		"the app's own screen opens the module tree with the module")
	_check(tree_panel != null and
		tree_panel.get_node("module_tree/Contents").get_root().get_text(0) == "Module_A",
		"showing the module that is open")

	# A change of module refreshes the tree where it stands.
	CurrentModule.open(module_b)
	_check(is_instance_valid(app_menu.module_tree_window) and
		app_menu.module_tree_window == tree_panel, "another module refreshes the same window")
	_check(tree_panel.get_node("module_tree/Contents").get_root().get_text(0) == "Module_B" and
		_rows(tree_panel.get_node("module_tree/Contents").get_root())[0].get_text(0) == "Items (3)",
		"with the new module's contents")

	# A tree the author closed comes back when a module is opened.
	tree_panel.queue_free()
	yield(get_tree(), "idle_frame")
	CurrentModule.open(module_a)
	_check(WindowOpener.find_scene(app_menu, MODULE_TREE_SCENE) != null,
		"a closed tree opens again when a module is opened")
	app_menu.queue_free()
	yield(get_tree(), "idle_frame")

	# With no module there is nothing for the tree to open on, and the start of
	# the app does not open one.
	CurrentModule.close(false)
	var quiet_menu = MENU.instance()
	get_tree().root.add_child(quiet_menu)
	yield(get_tree(), "idle_frame")
	_check(WindowOpener.find_scene(quiet_menu, MODULE_TREE_SCENE) == null,
		"with no module the app's own screen opens no tree")
	quiet_menu.queue_free()
	yield(get_tree(), "idle_frame")

	print("--- %d failure(s) ---" % failures)
	if failures > 0:
		OS.exit_code = 1
	get_tree().quit()


func _rows(parent: TreeItem) -> Array:
	var rows = []
	if parent == null:
		return rows
	var row = parent.get_children()
	while row != null:
		rows.append(row)
		row = row.get_next()
	return rows


func _count_scene(host: Node, scene_path: String) -> int:
	var count = 0
	for child in host.get_children():
		if not (child is Control):
			continue
		for content in child.get_children():
			if (content.get_filename() == scene_path or
					content.has_meta("scene_path") and
					str(content.get_meta("scene_path")) == scene_path):
				count += 1
				break
	return count


func _module_a() -> Dictionary:
	return {
		"version": "module-schema-draft-1",
		"module": "Module_A",
		"system": "OPEND6",
		"_notes": [],
		"regions": [
			{"name": "Realm", "description": "", "locations": [
				{"name": "Island", "description": "", "spaces": [
					_space("Boat_000"), _space("Boat_001")]}]},
			{"name": "Faerun", "description": "", "locations": [
				{"name": "Gate", "description": "", "spaces": [_space("Dock_000")]}]},
		],
		"items": {"item_definitions": [
			{"id": "sword", "name": {"default": "Iron Sword"}},
			{"id": "torch", "name": {"default": "Torch"}},
		]},
	}


func _module_b() -> Dictionary:
	return {
		"version": "module-schema-draft-1",
		"module": "Module_B",
		"system": "OPEND6",
		"_notes": [],
		"regions": [
			{"name": "North", "description": "", "locations": [
				{"name": "Camp", "description": "", "spaces": [_space("Tent_000")]}]},
		],
		"items": {"item_definitions": [
			{"id": "sword", "name": {"default": "Iron Sword"}},
			{"id": "torch", "name": {"default": "Torch"}},
			{"id": "rope", "name": {"default": "Hemp Rope"}},
		]},
	}


func _space(id: String) -> Dictionary:
	return {"id": id, "action": "ShowText", "action_params": [], "text": "", "options": []}


func _write_json(path: String, doc: Dictionary) -> void:
	_write_text(path, JSON.print(doc, "  "))


func _write_text(path: String, text: String) -> void:
	var file = File.new()
	file.open(path, File.WRITE)
	file.store_string(text)
	file.close()


func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  " + label)
	else:
		failures += 1
		print("FAIL  " + label)