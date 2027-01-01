#MAIN MENU TEST:
#	Checks the app's entry screen: it asks for a module when it has none,
#	remembers the one that is opened, refuses a module that is not there, and
#	does not ask at all when it is a menu held inside another scene. The row
#	carries the app's actions, and no button of its own: the wizards the app
#	opens are items of the row, under View and Tools, and Find - Ctrl+F, which
#	puts the cursor in the module tree's find field - under Edit. The View menu
#	opens the module tree, the module window, the items editor, the creatures editor,
#	the regions list and the conversations list, raising the window that is
#	there; Tools opens genre
#	substitution and the older module editor. A module the app remembers at
#	startup puts the module tree up once the frame turns, below the menu row.
#	Run: godot3 --no-window --path Main res://test_scripts/main_menu_test.tscn

extends Node

const MENU = preload("res://screens/main_menu.tscn")
const PANEL = preload("res://user_interface/PersistentWindow.tscn")
const RefusingContent = preload("res://test_scripts/close_refusing_content.gd")
const ItemDocument = preload("res://middleware/items/ItemDocument.gd")
const ItemSession = preload("res://middleware/items/ItemSession.gd")
const WindowOpener = preload("res://user_interface/window_opener.gd")

const MODULE_TREE_SCENE := "res://screens/module_tree/module_tree.tscn"
const ITEMS_SCENE := "res://screens/wizards/item_creation/item_creation_wizard.tscn"
const REGIONS_SCENE := "res://screens/regions_editor/regions_editor.tscn"
const CONVERSATIONS_SCENE := "res://screens/conversations_editor/conversations_editor.tscn"
const MAP_SCENE := "res://screens/regions_canvas/regions_canvas.tscn"
const MODULE_SCENE := "res://screens/module_editor/module_editor.tscn"
const GENRE_SCENE := "res://screens/wizards/genre_substitution/genre_substitution_wizard.tscn"
const MODULE_CREATION_SCENE := "res://screens/wizards/module_creation/module_creation_wizard.tscn"

var failures = 0
var home = ""
var ashwood = ""
var module = ""


func _ready() -> void:
	print("--- main menu test ---")
	var dirs = Directory.new()
	dirs.make_dir_recursive("user://menu_test/ashwood")
	home = ProjectSettings.globalize_path("user://menu_test").rstrip("/")
	ashwood = home + "/ashwood"
	module = ashwood + "/Module_A.json"
	_write(module, "{}")
	# The app remembers its module in a file of its own; a run of the tests
	# keeps its own, so it never reads or writes the author's.
	CurrentModule.settings_path = "user://menu_test/toolset.cfg"
	dirs.remove(CurrentModule.settings_path)
	CurrentModule.start([])
	# The text scale is remembered in a file too; a run of the tests keeps its
	# own, so the size the author's app was left at never reaches a check.
	UiScale.settings_path = "user://menu_test/ui_scale.cfg"
	dirs.remove(UiScale.settings_path)
	UiScale.start()

	var menu = MENU.instance()
	add_child(menu)
	yield(get_tree(), "idle_frame")
	_check(menu.get_node_or_null("VBoxContainer") == null,
		"the menu carries no column of buttons on its form")
	_check(menu.get_node_or_null("ModuleDialog") != null, "the menu holds the module picker")
	_check(menu.module_dialog.mode == FileDialog.MODE_OPEN_FILE, "and the picker chooses a file")
	_check(not menu.wants_module(), "a menu held inside another scene does not ask for one")

	# A module arriving from the picker is what the app works on, and is what
	# the next run starts with.
	menu.prompt_for_module()
	menu.module_dialog.hide()
	menu._on_module_file_selected(module)
	_check(CurrentModule.path == module, "an opened module is what the app works on")
	_check(CurrentModule.remembered_module(CurrentModule.settings_path) == module,
		"and is what the next run starts with")
	_check(WindowOpener.find_scene(menu, MODULE_TREE_SCENE) == null,
		"a menu held inside another scene does not open the module tree")

	menu._on_module_file_selected(home + "/gone.json")
	_check(CurrentModule.path == module, "a module that is not there is not taken")

	menu.prompt_for_module()
	_check(menu.module_dialog.visible, "Open puts the module picker up")
	_check(menu.module_dialog.current_dir.rstrip("/") == ashwood,
		"and starts where the current module is")
	_check(menu.module_dialog.current_file == "Module_A.json", "with the module itself selected")
	_check(menu.module_dialog.rect_size == (menu.get_viewport().size * 0.9).floor(),
		"and is sized from the app window rather than a fixed rectangle")
	menu.module_dialog.hide()

	# With no module at all it starts in the app's own directory. One is
	# remembered now, so the remembering is taken away first.
	dirs.remove(CurrentModule.settings_path)
	CurrentModule.start([])
	menu.prompt_for_module()
	_check(menu.module_dialog.current_dir.rstrip("/") == CurrentModule.globalize("user://"),
		"and the picker starts in the app's own directory")
	menu.module_dialog.hide()

	# File > New module... writes a module document where the author names it and
	# makes it current, so the wizards have something to work on.
	var new_path = ashwood + "/Fresh_Module.json"
	menu.prompt_for_new_module()
	_check(menu.module_dialog.visible, "New module puts the module picker up")
	_check(menu.module_dialog.mode == FileDialog.MODE_SAVE_FILE,
		"in the mode that names a new file")
	_check(menu.module_dialog.window_title == "New module", "and says what it is for")
	_check(menu.module_dialog.current_file == "New_Module.json", "with a name to be replaced")
	menu.module_dialog.hide()
	dirs.remove(new_path)
	menu._on_module_file_selected(new_path)
	_check(CurrentModule.path == new_path, "a named new module is made current")
	_check(File.new().file_exists(new_path), "and written")
	var fresh = ItemDocument.new().load_path(new_path)
	_check(fresh.ok, "as a module document that loads")
	_check(fresh.doc["module"] == "Fresh_Module", "named for its file")
	_check(fresh.doc["items"]["item_definitions"].empty() and fresh.doc["regions"].empty(),
		"with an empty items section and no regions")

	# A name already used is not written over: that would destroy a module the
	# author already has.
	var before_file = File.new()
	before_file.open(new_path, File.READ)
	var before = before_file.get_as_text()
	before_file.close()
	menu.prompt_for_new_module()
	menu._on_module_file_selected(new_path)
	_check(menu.notice_dialog.visible, "a name already used puts up a notice")
	before_file = File.new()
	before_file.open(new_path, File.READ)
	_check(before_file.get_as_text() == before, "and leaves that module as it was")
	before_file.close()
	menu.notice_dialog.hide()

	# Open puts the one picker back to opening, so the two actions cannot be
	# confused by whichever was used last.
	menu.prompt_for_module()
	_check(menu.module_dialog.mode == FileDialog.MODE_OPEN_FILE and
		menu.module_dialog.window_title == "Open a module",
		"and Open puts the picker back to opening")
	menu.module_dialog.hide()

	# The app's own actions are a menu row, and the items are the popup's own
	# rather than buttons inside it: they take the keyboard, and their ids are
	# what a test presses.
	var file_menu = menu.get_node_or_null("MenuBar/MenuRow/File")
	var edit_menu = menu.get_node_or_null("MenuBar/MenuRow/Edit")
	var view_menu = menu.get_node_or_null("MenuBar/MenuRow/View")
	var tools_menu = menu.get_node_or_null("MenuBar/MenuRow/Tools")
	var help_menu = menu.get_node_or_null("MenuBar/MenuRow/Help")
	_check(file_menu is MenuButton and edit_menu is MenuButton and view_menu is MenuButton
		and tools_menu is MenuButton and help_menu is MenuButton, "the app has a menu row")
	_check(file_menu.text == "File" and edit_menu.text == "Edit" and view_menu.text == "View"
		and tools_menu.text == "Tools" and help_menu.text == "Help",
		"with the app's own menus on it, File, Edit, View, Tools and Help in that order")
	_check(file_menu.get_index() < edit_menu.get_index() and
		edit_menu.get_index() < view_menu.get_index(),
		"Edit standing between File and View")
	var file_items = file_menu.get_popup()
	_check(file_items.get_item_count() == 5, "the File menu holds the actions declared for it")
	_check(file_items.get_item_text(0) == "New module..." and
		file_items.get_item_text(1) == "Open module..." and
		file_items.get_item_text(2) == "Save" and
		file_items.get_item_text(3) == "Reload" and
		file_items.get_item_text(4) == "Quit", "and says what they are")
	_check(file_items.get_item_id(0) == menu.ACTION_NEW_MODULE and
		file_items.get_item_id(1) == menu.ACTION_OPEN_MODULE and
		file_items.get_item_id(2) == menu.ACTION_SAVE and
		file_items.get_item_id(3) == menu.ACTION_RELOAD and
		file_items.get_item_id(4) == menu.ACTION_QUIT, "and answers with the ids they were given")
	_check(file_items.get_item_accelerator(2) == (KEY_MASK_CTRL | KEY_S),
		"Save shows the key that answers for it")
	_check(file_items.get_item_accelerator(4) == (KEY_MASK_CTRL | KEY_Q), "Quit shows the key that answers for it")
	var edit_items = edit_menu.get_popup()
	_check(edit_items.get_item_count() == 1, "the Edit menu holds the actions declared for it")
	_check(edit_items.get_item_text(0) == "Find in Module Tree...",
		"and says what its one action does")
	_check(edit_items.get_item_id(0) == menu.ACTION_FIND, "answering with the id it was given")
	_check(edit_items.get_item_accelerator(0) == (KEY_MASK_CTRL | KEY_F),
		"and shows the key that answers for it")
	var view_items = view_menu.get_popup()
	_check(view_items.get_item_count() == 8, "the View menu holds the windows it opens")
	_check(view_items.get_item_text(0) == "Module Tree" and
		view_items.get_item_text(1) == "Module" and
		view_items.get_item_text(2) == "Items" and
		view_items.get_item_text(3) == "Creature templates" and
		view_items.get_item_text(4) == "Regions" and
		view_items.get_item_text(5) == "Conversations" and
		view_items.get_item_text(6) == "Flags" and
		view_items.get_item_text(7) == "Space Map", "with their names and no question mark")
	_check(view_items.get_item_id(0) == menu.ACTION_VIEW_MODULE_TREE and
		view_items.get_item_id(1) == menu.ACTION_VIEW_MODULE and
		view_items.get_item_id(2) == menu.ACTION_VIEW_ITEMS and
		view_items.get_item_id(3) == menu.ACTION_VIEW_CREATURES and
		view_items.get_item_id(4) == menu.ACTION_VIEW_REGIONS and
		view_items.get_item_id(5) == menu.ACTION_VIEW_CONVERSATIONS and
		view_items.get_item_id(6) == menu.ACTION_VIEW_FLAGS and
		view_items.get_item_id(7) == menu.ACTION_VIEW_MAP,
		"and answers with the ids they were given")
	var tools_items = tools_menu.get_popup()
	_check(tools_items.get_item_count() == 2, "the Tools menu holds the two tools the buttons used to be")
	_check(tools_items.get_item_text(0) == "Genre Substitution" and
		tools_items.get_item_text(1) == "Module Creation", "and says what they are")
	_check(tools_items.get_item_id(0) == menu.ACTION_GENRE_SUBSTITUTION and
		tools_items.get_item_id(1) == menu.ACTION_MODULE_CREATION,
		"and answers with the ids they were given")
	var help_items = help_menu.get_popup()
	_check(help_items.get_item_count() == 1 and help_items.get_item_text(0) == "About", "the Help menu holds About")

	# Pressing an item runs the action it names, the same way the row's button
	# does, because both go through the one handler.
	file_items.emit_signal("id_pressed", menu.ACTION_NEW_MODULE)
	_check(menu.module_dialog.visible and menu.module_dialog.mode == FileDialog.MODE_SAVE_FILE,
		"the File menu's New module opens the picker for a new file")
	menu.module_dialog.hide()
	file_items.emit_signal("id_pressed", menu.ACTION_OPEN_MODULE)
	_check(menu.module_dialog.visible and menu.module_dialog.mode == FileDialog.MODE_OPEN_FILE,
		"and Open module opens it for a module that is there")
	menu.module_dialog.hide()
	_check(not file_items.is_item_disabled(0), "and the item is there to be pressed")

	# The View menu brings the windows up, and asking again carries on with the
	# one that is open rather than stacking another.
	view_items.emit_signal("id_pressed", menu.ACTION_VIEW_ITEMS)
	var items_panel = WindowOpener.find_scene(menu, ITEMS_SCENE)
	_check(items_panel != null and items_panel.window_title() == "Items",
		"View > Items brings up the items editor")
	view_items.emit_signal("id_pressed", menu.ACTION_VIEW_MODULE)
	var module_panel = WindowOpener.find_scene(menu, MODULE_SCENE)
	_check(module_panel != null and module_panel.window_title().begins_with("Module"),
		"View > Module brings up the module window: " +
			(module_panel.window_title() if module_panel != null else "none"))
	view_items.emit_signal("id_pressed", menu.ACTION_VIEW_REGIONS)
	var regions_panel = WindowOpener.find_scene(menu, REGIONS_SCENE)
	_check(regions_panel != null and regions_panel.window_title() == "Regions",
		"View > Regions brings up the regions list")
	view_items.emit_signal("id_pressed", menu.ACTION_VIEW_CONVERSATIONS)
	var conversations_panel = WindowOpener.find_scene(menu, CONVERSATIONS_SCENE)
	_check(conversations_panel != null and conversations_panel.window_title() == "Conversations",
		"View > Conversations brings up the conversations list")
	view_items.emit_signal("id_pressed", menu.ACTION_VIEW_MAP)
	var map_panel = WindowOpener.find_scene(menu, MAP_SCENE)
	_check(map_panel != null and map_panel.window_title() == "Space Map",
		"View > Space Map brings up the spaces and the choices between them")
	view_items.emit_signal("id_pressed", menu.ACTION_VIEW_MAP)
	_check(WindowOpener.all_scenes(menu, MAP_SCENE).size() == 1,
		"and asking again carries on with the one map window")
	_check(WindowOpener.find_scene(menu, MODULE_CREATION_SCENE) == null,
		"and not the older module editor")
	view_items.emit_signal("id_pressed", menu.ACTION_VIEW_MODULE_TREE)
	var tree_panel = WindowOpener.find_scene(menu, MODULE_TREE_SCENE)
	_check(tree_panel != null and tree_panel.window_title() == "Module Tree",
		"View > Module Tree brings up the module tree")

	# Find is the tree's own row, reached from anywhere in the app: Ctrl+F brings
	# the tree up and puts the cursor in its field.
	_check(InputMap.has_action(menu.FIND_ACTION), "and Ctrl+F is an input action like Ctrl+S")
	var find_key = InputEventKey.new()
	find_key.scancode = KEY_F
	find_key.control = true
	find_key.pressed = true
	Input.parse_input_event(find_key)
	yield(get_tree(), "idle_frame")
	var find_field = tree_panel.get_node("module_tree/Master/FindRow/FindField")
	_check(find_field.has_focus(), "so Ctrl+F puts the cursor in the module tree's find field")
	tools_items.emit_signal("id_pressed", menu.ACTION_GENRE_SUBSTITUTION)
	var genre_panel = WindowOpener.find_scene(menu, GENRE_SCENE)
	_check(genre_panel != null and genre_panel.window_title() == "Genre Substitution",
		"Tools > Genre Substitution brings up the genre wizard")
	tools_items.emit_signal("id_pressed", menu.ACTION_MODULE_CREATION)
	var creation_panel = WindowOpener.find_scene(menu, MODULE_CREATION_SCENE)
	_check(creation_panel != null and creation_panel.window_title() == "Module Editor",
		"Tools > Module Creation brings up the older module editor")
	var marker = Control.new()
	menu.add_child(marker)
	view_items.emit_signal("id_pressed", menu.ACTION_VIEW_ITEMS)
	_check(items_panel.get_index() == menu.get_child_count() - 1,
		"and a window already open is raised rather than stacked")
	_check(_count_scene(menu, ITEMS_SCENE) == 1, "one items window, not two")
	marker.queue_free()
	tree_panel.queue_free()
	items_panel.queue_free()
	regions_panel.queue_free()
	genre_panel.queue_free()
	creation_panel.queue_free()
	yield(get_tree(), "idle_frame")

	# Choosing another module writes what the frame holds for the one it leaves:
	# a window's work is merged when it closes and kept by the frame, so this is
	# where the kept tree reaches the file.
	var leaving = ItemSession.new()
	_check(leaving.open(new_path), "the current module opens into a session the frame holds")
	leaving.doc["_notes"] = ["Kept for the next module."]
	ItemSession.hold(menu, leaving)
	menu._on_module_file_selected(module)
	_check(ItemDocument.new().load_path(new_path).doc["_notes"] ==
		["Kept for the next module."],
		"choosing another module writes the work the frame held for this one")
	_check(CurrentModule.path == module, "and the chosen module is current")

	# Save and Reload are the app's, not a button on each editor: both work on the
	# session the current module's windows share. Save writes that one file - a
	# session the run read earlier and left is not rewritten by a Save aimed at
	# the module the author is in - and Reload reads this file again, dropping
	# what was only in memory.
	var elsewhere = home + "/Elsewhere.json"
	_write(elsewhere, JSON.print(ItemDocument.new().empty_document(), "  "))
	# The module opened above was only a file that exists: reading it into a
	# session asks for a module document, so it is written as one here.
	_write(module, JSON.print(ItemDocument.new().empty_document(), "  "))
	var left = ItemSession.new()
	_check(left.open(elsewhere), "a second module is read and kept by the run")
	left.doc["_notes"] = ["Not the module being saved."]
	ItemSession.hold(menu, left)
	var current = ItemSession.new()
	_check(current.open(module), "the current module is read into the session its windows share")
	current.doc["_notes"] = ["Written by the File menu."]
	ItemSession.hold(menu, current)
	file_items.emit_signal("id_pressed", menu.ACTION_SAVE)
	_check(ItemDocument.new().load_path(module).doc["_notes"] ==
		["Written by the File menu."], "File > Save writes the current module's session")
	_check(ItemDocument.new().load_path(elsewhere).doc["_notes"].empty(),
		"and only that module: a session the run left is not rewritten")
	_check(not menu.notice_dialog.visible, "and a save that worked puts up no notice")
	current.doc["_notes"] = ["Only in memory."]
	file_items.emit_signal("id_pressed", menu.ACTION_RELOAD)
	_check(current.doc["_notes"] == ["Written by the File menu."],
		"File > Reload reads the file again, dropping what was only in memory")
	_check(InputMap.has_action(menu.SAVE_ACTION), "and Ctrl+S is an input action like Ctrl+Q")
	current.doc["_notes"] = ["Typed with Ctrl+S."]
	var save_key = InputEventKey.new()
	save_key.scancode = KEY_S
	save_key.control = true
	save_key.pressed = true
	Input.parse_input_event(save_key)
	yield(get_tree(), "idle_frame")
	_check(ItemDocument.new().load_path(module).doc["_notes"] == ["Typed with Ctrl+S."],
		"so Ctrl+S saves with no menu open")

	# Choosing another module closes the windows open on the one it leaves: what
	# they held was written above, and they are windows on a file that is no
	# longer current. The module tree is the frame's own window and follows.
	view_items.emit_signal("id_pressed", menu.ACTION_VIEW_ITEMS)
	view_items.emit_signal("id_pressed", menu.ACTION_VIEW_MODULE)
	_check(_count_scene(menu, ITEMS_SCENE) == 1 and _count_scene(menu, MODULE_SCENE) == 1,
		"two windows are open on the current module")
	menu._on_module_file_selected(new_path)
	yield(get_tree(), "idle_frame")
	_check(_count_scene(menu, ITEMS_SCENE) == 0 and _count_scene(menu, MODULE_SCENE) == 0,
		"choosing another module closes the windows open on the one it leaves")
	_check(CurrentModule.path == new_path, "and the chosen module is current")

	# Quit is the app's, not the tree's: with a window holding work, the app
	# stays and the window is asked. Quitting straight through get_tree().quit()
	# would close it without the question.
	var work = PANEL.instance()
	menu.add_child(work)
	var content = RefusingContent.new()
	work.add_child(content)
	file_items.emit_signal("id_pressed", menu.ACTION_QUIT)
	_check(content.asked, "the menu's Quit asks the window holding work before it goes")
	_check(menu.is_inside_tree() and work.is_inside_tree(), "and the app stays for the answer")

	# The key that answers for Quit works with no menu open, which is why it is
	# an input action rather than only an accelerator drawn on the item.
	content.asked = false
	var quit_key = InputEventKey.new()
	quit_key.scancode = KEY_Q
	quit_key.control = true
	quit_key.pressed = true
	Input.parse_input_event(quit_key)
	yield(get_tree(), "idle_frame")
	_check(content.asked, "and Ctrl+Q asks it too")

	content.may_close = true
	work.queue_free()

	# A write the rules refuse does not hold the author in the app. The refusal is
	# put to them as a question whose two answers are to leave without the work and
	# to stay, and staying leaves everything exactly as it was - the file included.
	# Only a problem this run's edit made refuses the write at all, so the fault is
	# put in the tree after the file was read (ItemSession.flush).
	var faulty_path = home + "/Faulty.json"
	_write(faulty_path, JSON.print(ItemDocument.new().empty_document(), "  "))
	var faulty = ItemSession.new()
	_check(faulty.open(faulty_path), "a module opens into a session for the frame's own write")
	faulty.doc["items"] = {"item_definitions": [
		{"id": "gem", "name": {"default": "Gem"},
			"aspects": {"container": {"slots": "four"}}}]}
	ItemSession.hold(menu, faulty)
	var faulty_as_written = _read(faulty_path)
	menu.quit_app()
	_check(menu.is_inside_tree(), "a write the rules refuse leaves the app standing")
	_check(menu.leave_dialog.visible, "and puts the question up rather than saying no")
	_check(menu.leave_dialog.get_ok().text == "Quit without saving" and
		menu.leave_dialog.get_cancel().text == "Stay",
		"offering to leave without the work, or to stay")
	_check(menu.leave_dialog.dialog_text.find("container.slots") >= 0 and
		menu.leave_dialog.dialog_text.find("discards it") >= 0,
		"naming what could not be saved and what leaving costs: " +
			menu.leave_dialog.dialog_text.replace("\n", " "))
	menu.leave_dialog.hide()
	_check(menu.is_inside_tree() and _read(faulty_path) == faulty_as_written,
		"and staying leaves the file as the write left it")

	# The same question one menu item over, and this one driven to the end: opening
	# another module is the other way out of a refused write, and the answer to it
	# is to go. The windows on the file being left go with it, unasked - the author
	# has just been told their work is lost, so asking window by window would only
	# put the same refusal back in front of them. (What the quit question's ok
	# button comes to cannot be driven from in here: it ends at get_tree().quit(),
	# which would end this run with its summary unprinted. It is the same two lines
	# the module change makes, reached from `_on_leave_confirmed`.)
	view_items.emit_signal("id_pressed", menu.ACTION_VIEW_ITEMS)
	_check(_count_scene(menu, ITEMS_SCENE) == 1, "a window is open on the file being left")
	menu._on_module_file_selected(module)
	_check(CurrentModule.path != module and menu.leave_dialog.visible,
		"opening another module while the write is refused asks the same question")
	_check(menu.leave_dialog.get_ok().text == "Leave without saving",
		"which says what that costs instead")
	menu.leave_dialog.get_ok().emit_signal("pressed")
	yield(get_tree(), "idle_frame")
	_check(CurrentModule.path == module, "and leaving without the work opens the chosen module")
	_check(_count_scene(menu, ITEMS_SCENE) == 0,
		"with the windows on the file it left put away unasked")

	# About says what the app is, and what it runs on. It does not say which module
	# is open: that is a thing to look up, not to keep in front of whoever is
	# editing, and a module path would have been most of the text.
	CurrentModule.open(module)
	var about = menu.about_text()
	# Two names, doing different jobs: the project's name is what the app is kept
	# under - Godot names its settings directory after it - and the display name
	# is what About shows, so a name shown to the author can change without
	# moving what the app remembers. A project naming the app once is enough.
	var shown = str(ProjectSettings.get_setting(menu.DISPLAY_NAME_SETTING))
	_check(shown != "" and about.find(shown) >= 0, "About names the app as the project shows it")
	_check(about.find(str(ProjectSettings.get_setting(menu.NAME_SETTING))) < 0,
		"and not by the name the app is kept under")
	ProjectSettings.set_setting(menu.DISPLAY_NAME_SETTING, "")
	_check(menu.about_text().find(str(ProjectSettings.get_setting(menu.NAME_SETTING))) >= 0,
		"while a project with no display name falls back to that name")
	ProjectSettings.set_setting(menu.DISPLAY_NAME_SETTING, shown)
	_check(about.find(Engine.get_version_info()["string"]) >= 0, "and the engine it runs on")
	# The toolset's own version comes from the project file, so what the app says
	# and what the build is cannot drift apart; a project carrying none says
	# nothing about a version rather than showing an empty number.
	var version = menu.app_version()
	_check(version != "" and about.find(version) >= 0,
		"and the version this build of the toolset carries")
	ProjectSettings.set_setting(menu.VERSION_SETTING, "")
	_check(menu.about_text() == "%s\nGodot %s" % [shown, str(Engine.get_version_info()["string"])],
		"while a build carrying no version says nothing about one")
	ProjectSettings.set_setting(menu.VERSION_SETTING, version)
	_check(about.find(ashwood) < 0, "and does not carry the module's path around it")
	menu._on_app_action(menu.ACTION_ABOUT)
	_check(menu.about_dialog.visible, "and About puts itself up")
	# The width is asked for; the height is whatever the text needs, so two lines
	# are not given the room a page of paths was.
	_check(menu.about_dialog.rect_size.x == menu.ABOUT_SIZE.x, "at the width it was built for")
	_check(menu.about_dialog.rect_size.y <= menu.ABOUT_SIZE.y, "and only as tall as its text needs")
	menu.about_dialog.hide()
	# A link in an About box is a button: Godot 3.5's dialog text is a plain
	# Label with nothing clickable in it. Where a link goes is a lookup, so the
	# mapping is checked here rather than by opening a browser.
	var link_labels = []
	for link in menu.ABOUT_LINKS:
		link_labels.append(link["label"])
		_check(menu.link_url(link["action"]) == link["url"],
			"About's %s link has its URL" % link["label"])
	_check(menu.link_url(menu.LINK_SOURCE).begins_with("https://"),
		"and it is a URL to open")
	_check(menu.link_url("no_such_link") == "", "while an action that names no link opens nothing")
	var buttons = []
	for child in menu.about_dialog.get_children():
		if child is HBoxContainer:
			for button in child.get_children():
				if button is Button:
					buttons.append(button.text)
	var carried = true
	for label in link_labels:
		carried = carried and buttons.has(label)
	_check(carried, "and About carries those links as buttons")
	# The type can be drawn larger, so About asks for more room, and its text
	# wraps: it is read at whatever size the app is drawn.
	_check(menu.about_dialog.dialog_autowrap, "About wraps its text")
	UiScale.set_scale(2.0)
	var about_room = menu.get_viewport().size * 0.9
	var about_width = min(menu.ABOUT_SIZE.x * 2.0, about_room.x)
	menu._on_app_action(menu.ACTION_ABOUT)
	_check(menu.about_dialog.rect_size.x == about_width and menu.about_dialog.rect_size.y <= about_room.y,
		"and a larger type asks for a wider dialog, no larger than the window")
	menu.about_dialog.hide()
	UiScale.set_scale(1.0)

	# The bar the row sits on carries its own contrast and its own edge, the way
	# the title bar does, rather than borrowing one from a theme the toolset
	# does not have.
	var bar = menu.get_node_or_null("MenuBar")
	_check(bar is PanelContainer, "the menu row sits on a bar of its own")
	var bar_style = bar.get_stylebox("panel")
	_check(bar_style.border_width_bottom == 1 and bar_style.bg_color.get_luminance() > 0.5,
		"and the bar reads light with an edge along its bottom")
	_check(bar.anchor_right == 1.0, "the bar spans the app's window")
	# The default theme's text is white, which is the title bar's problem the
	# other way round: the bar is light, so the menus have to carry their own
	# dark text or the row is unreadable.
	var menu_text = file_menu.get_color("font_color")
	_check(menu_text.get_luminance() < 0.5, "and the menu names read dark on it")
	_check(bar.get_node_or_null("MenuRow") != null, "and holds the row")

	# The row answers to the keyboard the way a desktop menu bar does. The keys
	# are handed to the handler the way the other handlers in this suite are
	# pressed: a second synthetic key pushed through the engine after the Ctrl+Q
	# check above tears the tree down in this headless build, with no handler of
	# the app's running and nothing printed, so what is checked here is what the
	# row does with a key. That the engine delivers keys to the row at all is
	# what the Ctrl+Q check above pins, and the whole path - Alt+F, the arrows,
	# Escape - was driven through the engine in a throwaway scene of its own,
	# where it opens File, hops along the row and back, and closes on Escape.
	CurrentModule.start([])
	menu._unhandled_input(_key_event(KEY_F, true))
	yield(get_tree(), "idle_frame")
	_check(file_menu.get_popup().visible, "Alt and a menu's first letter opens it")

	menu._unhandled_input(_key_event(KEY_F, true))
	yield(get_tree(), "idle_frame")
	_check(not file_menu.get_popup().visible, "and the same letter puts it away again")

	menu._unhandled_input(_key_event(KEY_E, true))
	yield(get_tree(), "idle_frame")
	_check(edit_items.visible and not file_items.visible, "and Edit answers to its own letter")
	menu._unhandled_input(_key_event(KEY_E, true))
	yield(get_tree(), "idle_frame")

	menu._unhandled_input(_key_event(KEY_F, true))
	yield(get_tree(), "idle_frame")
	menu._unhandled_input(_key_event(KEY_RIGHT))
	yield(get_tree(), "idle_frame")
	_check(not file_items.visible and edit_items.visible,
		"with a menu open, the next one along takes over")

	menu._unhandled_input(_key_event(KEY_RIGHT))
	yield(get_tree(), "idle_frame")
	_check(not edit_items.visible and view_items.visible, "and the one after that")

	menu._unhandled_input(_key_event(KEY_RIGHT))
	yield(get_tree(), "idle_frame")
	_check(not view_items.visible and tools_items.visible, "and the next one along")

	menu._unhandled_input(_key_event(KEY_RIGHT))
	yield(get_tree(), "idle_frame")
	_check(not tools_items.visible and help_items.visible, "and the one after that")

	menu._unhandled_input(_key_event(KEY_RIGHT))
	yield(get_tree(), "idle_frame")
	_check(file_items.visible and not help_items.visible, "and the row wraps at its end")

	menu._unhandled_input(_key_event(KEY_H, true))
	yield(get_tree(), "idle_frame")
	_check(help_items.visible and not file_items.visible, "a letter opens its own menu, whichever is open")

	# A letter no menu answers to opens nothing; a menu already open is left
	# where it is, so Help is put away first.
	menu._unhandled_input(_key_event(KEY_H, true))
	yield(get_tree(), "idle_frame")
	menu._unhandled_input(_key_event(KEY_Q, true))
	yield(get_tree(), "idle_frame")
	_check(not file_items.visible and not help_items.visible, "a letter no menu answers to opens nothing")
	menu._unhandled_input(_key_event(KEY_V, true))
	yield(get_tree(), "idle_frame")
	_check(view_items.visible and not file_items.visible, "and View answers to its own letter")
	menu._unhandled_input(_key_event(KEY_V, true))
	yield(get_tree(), "idle_frame")

	# The app's own screen - the menu the tree is running - is the one that asks
	# for a module, and that is checked last: a second menu instance under the
	# tree root answers the same keys as the app's, and it has no windows of its
	# own to ask, so a Quit pressed while it is alive closes the app under the
	# checks above.
	# The menu the tree is running is the app's own screen, and that one asks.
	# Nothing is remembered for it to find, so it does ask.
	Directory.new().remove(CurrentModule.settings_path)
	CurrentModule.start([])
	var app_menu = MENU.instance()
	get_tree().root.add_child(app_menu)
	_check(app_menu.wants_module(), "the app's own screen asks for a module when it has none")

	# The app's own screen carries the theme the app draws with. It is set on
	# this one screen, and everything put in it draws with it - the panels
	# opened from here are children of the menu, and a dialog embedded in the
	# app window falls back to the theme of the control it was put in. The
	# theme and its font are taken once and each check says whether it found
	# them, so a screen without them fails every check rather than crashing
	# the run on the first one.
	var app_theme = app_menu.theme
	var theme_font = app_theme.default_font if app_theme != null else null
	_check(theme_font != null, "the app's own screen carries the theme the app draws with")
	_check(theme_font != null and app_menu.get_node("MenuBar/MenuRow/File").get_font("font") == theme_font,
		"and what the menu holds draws with it")
	_check(theme_font != null and app_menu.module_dialog.get_ok().get_font("font") == theme_font,
		"and so does the dialog embedded in it")
	UiScale.set_scale(1.5)
	app_theme = app_menu.theme
	theme_font = app_theme.default_font if app_theme != null else null
	_check(theme_font != null and theme_font.size == 21,
		"and a new scale puts a theme drawn at the new size on the screen")
	_check(theme_font != null and app_theme.get_font("title_font", "WindowDialog") == theme_font,
		"and a dialog's own title bar draws with it")
	_check(theme_font != null and app_menu.module_dialog.get_constant("title_height", "WindowDialog") == 30,
		"and the dialog's title bar is as tall as the size asks")
	var panel_style = app_menu.module_dialog.get_stylebox("panel", "WindowDialog")
	_check(theme_font != null and panel_style.border_width_top == 30 and
		panel_style.expand_margin_top == 30,
		"and the band its frame draws is as tall as the title")
	_check(theme_font != null and app_menu.about_dialog.get_label().margin_top == 12,
		"and the dialog's text keeps the frame's padding below the band")
	# The dialog a module is opened with is the one an author meets first, and its
	# band stands against the menu bar, which is made of the same light the band
	# is: with nothing between them the two run together into one grey.
	var module_edge = app_menu.module_dialog.get_node_or_null("Edge")
	var module_line = module_edge.get_stylebox("panel") if module_edge != null else null
	_check(module_line != null and not module_line.draw_center and module_line.border_width_top == 1
		and module_line.border_color == UiScale.WINDOW_EDGE,
		"and the dialog a module is opened with wears the app's line, in the windows' own colour")
	if module_line != null:
		var module_band = float(app_menu.module_dialog.get_constant("title_height", "WindowDialog"))
		var module_drawn = Rect2(
			module_edge.rect_position - Vector2(module_line.expand_margin_left, module_line.expand_margin_top),
			module_edge.rect_size + Vector2(module_line.expand_margin_left + module_line.expand_margin_right,
				module_line.expand_margin_top + module_line.expand_margin_bottom))
		_check(module_drawn == Rect2(Vector2(-1.0, -module_band - 1.0),
			app_menu.module_dialog.rect_size + Vector2(2.0, module_band + 2.0)),
			"the line covering the whole of it, the band against the menu bar included")
	_check(app_menu.notice_dialog.has_node("Edge") and app_menu.about_dialog.has_node("Edge"),
		"as does every other dialog the screen holds")
	UiScale.set_scale(1.0)

	# Chosen before the frame turns, which is what keeps the deferred ask from
	# putting a picker up in the middle of a test run. Opening it is also what
	# brings the module tree up on the app's own screen.
	CurrentModule.open(module)
	_check(not app_menu.wants_module(), "and stops asking once it has one")
	_check(WindowOpener.find_scene(app_menu, MODULE_TREE_SCENE) != null,
		"and opens the module tree with the module")
	app_menu.queue_free()
	yield(get_tree(), "idle_frame")

	# A module the app already has when the screen is built - the app's own
	# start, with a remembered module - puts the module tree up once the frame
	# turns: the autoload opened the module before this screen existed, so the
	# screen asks after it. The tree opens below the menu row, where its title
	# bar can be read and the menus reached.
	var quiet_menu = MENU.instance()
	get_tree().root.add_child(quiet_menu)
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	var quiet_tree = WindowOpener.find_scene(quiet_menu, MODULE_TREE_SCENE)
	_check(quiet_tree != null and quiet_tree.window_title() == "Module Tree",
		"a module remembered at startup puts the module tree up")
	var quiet_bar = quiet_menu.get_node("MenuBar")
	_check(quiet_tree != null and
		quiet_tree.get_node("move").get_global_rect().position.y >=
			quiet_bar.get_global_rect().position.y + quiet_bar.rect_size.y,
		"below the menu row rather than over it")
	quiet_menu.queue_free()
	yield(get_tree(), "idle_frame")


	print("--- %d failure(s) ---" % failures)
	if failures > 0:
		OS.exit_code = 1
	get_tree().quit()


# A key as a keyboard sends it, for the row's handler to be handed.
func _key_event(scancode: int, alt := false) -> InputEventKey:
	var key = InputEventKey.new()
	key.scancode = scancode
	key.alt = alt
	key.pressed = true
	return key


func _write(path: String, text: String) -> void:
	var file = File.new()
	file.open(path, File.WRITE)
	file.store_string(text)
	file.close()


func _read(path: String) -> String:
	var file = File.new()
	if not file.file_exists(path):
		return ""
	file.open(path, File.READ)
	var text = file.get_as_text()
	file.close()
	return text


# How many windows in the host show a scene, counted the way WindowOpener finds
# them: a panel holds the content, and the content carries the scene it came
# from.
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


func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  " + label)
	else:
		failures += 1
		print("FAIL  " + label)
