#MODULE EDITOR TEST:
#	The window that holds the file's own fields - which module the document is,
#	which game system its numbers are written in, and the author's notes - and the
#	nothing-else it is: no item list, no item form, no path field. Checks the
#	module read off the file's name, the system picker and its unknown id, notes
#	written one per line into the tree as they are typed, the save that writes the
#	file from the tree, the session it shares with the items window, its four
#	buttons that open the section editors, the close guard and the current module
#	it reads.
#	Run: godot3 --no-window --path Main res://test_scripts/module_editor_test.tscn

extends Node

const EDITOR = preload("res://screens/module_editor/module_editor.tscn")
const WIZARD = preload("res://screens/wizards/item_creation/item_creation_wizard.tscn")
const PANEL = preload("res://user_interface/PersistentWindow.tscn")
const WindowOpener = preload("res://user_interface/window_opener.gd")
const ITEMS_SCENE := "res://screens/wizards/item_creation/item_creation_wizard.tscn"
const CREATURES_SCENE := "res://screens/creatures_editor/creatures_editor.tscn"
const REGIONS_SCENE := "res://screens/wizards/module_creation/module_creation_wizard.tscn"
const CONVERSATIONS_SCENE := "res://screens/conversations_editor/conversations_editor.tscn"
const FLAGS_SCENE := "res://screens/flags_editor/flags_editor.tscn"
const ItemDocument = preload("res://middleware/items/ItemDocument.gd")
const ItemSession = preload("res://middleware/items/ItemSession.gd")
const GameSystems = preload("res://middleware/systems/GameSystems.gd")
const UserPath = preload("res://user_interface/user_path.gd")

const VERSION_VALUE := "Master/VersionRow/VersionValue"
const MODULE := "Master/ModuleRow/ModuleValue"
const SYSTEM := "Master/SystemRow/SystemOption"
const NOTES := "Master/NotesRow/NotesEdit"
const STATUS := "StatusBar/CommitRow/StatusLabel"
const MODIFIED := "StatusBar/CommitRow/ModifiedLabel"
const QUESTION := "CloseDialog"

var failures = 0
var api = ItemDocument.new()
var folder := ""


func _ready() -> void:
	print("--- module editor (file fields) test ---")
	var dir = Directory.new()
	dir.make_dir_recursive("user://module_editor_test")
	folder = ProjectSettings.globalize_path("user://module_editor_test").rstrip("/")
	# A run keeps its own remembered module, scale and settings.
	CurrentModule.settings_path = "user://module_editor_test/toolset.cfg"
	dir.remove(CurrentModule.settings_path)
	CurrentModule.start([])
	UiScale.settings_path = "user://module_editor_test/ui_scale.cfg"
	dir.remove(UiScale.settings_path)
	UiScale.start()
	Settings.path = "user://module_editor_test/settings.cfg"
	dir.remove(Settings.path)
	var path = folder + "/Module_A.json"
	dir.remove(path)
	_write_json(path, _module())
	CurrentModule.open(path)

	# The window as the frame puts it: in a panel, in the app's scene.
	var host = Control.new()
	host.rect_size = Vector2(1400, 900)
	add_child(host)
	var panel = PANEL.instance()
	host.add_child(panel)
	var editor = EDITOR.instance()
	panel.add_child(editor)

	# The fields it carries, and the ones it does not: the module is what the file
	# is called, the system is the file's, the notes are its list one per line.
	_check(editor.get_node(MODULE).text == "Module_A",
		"the module is read off the file's name, not the name the file claims")
	_check(panel.window_title() == "Module - Module_A", "and the window says so in its title")
	_check(editor.get_node(SYSTEM).get_item_count() == GameSystems.ids().size(),
		"the system picker offers the toolset's list")
	_check(editor.get_node(SYSTEM).get_item_text(editor.get_node(SYSTEM).get_selected()) == "OPEND6",
		"with the system the file says it is written in selected")
	_check(editor.get_node(NOTES).text == "First note.\nSecond note.",
		"and the notes one per line: " + editor.get_node(NOTES).text)
	# The version is the file's own stamp, written by the document rather than by
	# this window: it is shown, and there is no field beside it to type in.
	_check(editor.get_node(VERSION_VALUE).text == ItemDocument.VERSION
		and editor.get_node(VERSION_VALUE).text != "",
		"the version the file carries is shown: " + editor.get_node(VERSION_VALUE).text)
	_check(editor.get_node(VERSION_VALUE) is Label,
		"as words rather than a field: nothing here writes it")
	_check(editor.get_node_or_null("Master/VersionRow/VersionEdit") == null
		and editor.get_node_or_null("Master/VersionRow/VersionOption") == null,
		"and the row holds no box and no picker")
	_check(not editor.get_node(MODIFIED).visible, "a freshly read file marks nothing")
	_check(editor.get_node_or_null("Master/ItemsList") == null
		and editor.get_node_or_null("Master/Form") == null
		and editor.get_node_or_null("Scroll") == null,
		"the window holds no list and no form")
	_check(editor.get_node_or_null("Master/PathRow") == null
		and editor.get_node_or_null("FileDialog") == null,
		"and carries no path field and no picker of its own")
	_check(editor.get_node(NOTES).size_flags_vertical & Control.SIZE_EXPAND != 0,
		"the notes take the room the window has to give")
	_check(not editor.has_node("StatusBar/CommitRow/ViewJSONButton"),
		"and the fields window has no JSON view of its own")
	_check(editor.session.path == path and editor.session.doc.has("items"),
		"the window holds the whole document, not just its header")

	# The window is the way on to what the module holds: five buttons, each
	# opening or raising that section's editor beside this one, where it joins the
	# session this window holds.
	_check(editor.get_node("Master/EditorsRow/ItemsButton").text == "Items"
		and editor.get_node("Master/EditorsRow/CreaturesButton").text == "Creature templates"
		and editor.get_node("Master/EditorsRow/RegionsButton").text == "Regions"
		and editor.get_node("Master/EditorsRow/ConversationsButton").text == "Conversations"
		and editor.get_node("Master/EditorsRow/FlagsButton").text == "Flags",
		"the fields window offers its five section editors")
	editor.get_node("Master/EditorsRow/ItemsButton").emit_signal("pressed")
	var items_panel = WindowOpener.find_scene(host, ITEMS_SCENE)
	_check(items_panel != null and items_panel.window_title() == "Items",
		"Items opens the items editor beside the fields window")
	_check(items_panel != null and
		items_panel.get_node("item_creation_wizard").session == editor.session,
		"which joins the session the fields window holds")
	editor.get_node("Master/EditorsRow/ItemsButton").emit_signal("pressed")
	_check(_count_scene(host, ITEMS_SCENE) == 1, "and pressing it again raises the one open")
	editor.get_node("Master/EditorsRow/CreaturesButton").emit_signal("pressed")
	_check(WindowOpener.find_scene(host, CREATURES_SCENE) != null,
		"Creature templates opens the creature templates editor")
	editor.get_node("Master/EditorsRow/RegionsButton").emit_signal("pressed")
	_check(WindowOpener.find_scene(host, REGIONS_SCENE) != null,
		"Regions opens the regions editor")
	editor.get_node("Master/EditorsRow/ConversationsButton").emit_signal("pressed")
	_check(WindowOpener.find_scene(host, CONVERSATIONS_SCENE) != null,
		"Conversations opens the conversations editor")
	editor.get_node("Master/EditorsRow/FlagsButton").emit_signal("pressed")
	var flags_panel = WindowOpener.find_scene(host, FLAGS_SCENE)
	_check(flags_panel != null and flags_panel.window_title() == "Flags",
		"Flags opens the flags editor")
	_check(flags_panel != null and
		flags_panel.get_node("flags_editor").session == editor.session,
		"which joins the session the fields window holds")
	for extra in [items_panel, WindowOpener.find_scene(host, CREATURES_SCENE),
			WindowOpener.find_scene(host, REGIONS_SCENE),
			WindowOpener.find_scene(host, CONVERSATIONS_SCENE), flags_panel]:
		extra.queue_free()
	yield(get_tree(), "idle_frame")

	# The panel asks for the room the fields want, and no more than the app window
	# has: half-size anchors make the share the panel's to keep.
	_check(panel.rect_size.x == 560, "the window opens at the size it asks for: " + str(panel.rect_size))
	UiScale.set_scale(1.5)
	editor._size_window()
	_check(panel.rect_size.x == 840, "and asks for more room at a larger type")
	var bar = editor.get_node("StatusBar")
	var bar_button = editor.get_node("StatusBar/CommitRow/CloseButton").get_combined_minimum_size().y
	_check(bar.margin_top == bar.margin_bottom - (bar_button + 6.0),
		"the status bar grows to hold a larger type's buttons")
	UiScale.set_scale(1.0)
	editor._fit_theme()

	# Typing is the edit: the fields go into the tree the file's session holds as
	# they are typed, so nothing is held in a widget for a close to lose.
	var options = editor.get_node(SYSTEM)
	options.select(GameSystems.index_of("BFRPG"))
	options.emit_signal("item_selected", options.get_selected())
	_check(editor.session.doc["system"] == "BFRPG", "choosing a system writes it into the tree")
	_check(editor.get_node(MODIFIED).visible, "and the file is marked unwritten")
	editor.get_node(NOTES).text = "A note.\n\n  Spaced note.  \n"
	editor.get_node(NOTES).emit_signal("text_changed")
	_check(_same(editor.session.doc["_notes"], ["A note.", "Spaced note."]),
		"notes are written one per line, trimmed, blank ones dropped: " + str(editor.session.doc["_notes"]))
	_check(editor.session.doc["module"] == "Module_A",
		"while the module name is still the file's own")

	# One document, one tree: the items window opened afterwards joins this
	# session rather than reading the file over what is unwritten.
	var second_panel = PANEL.instance()
	host.add_child(second_panel)
	var wizard = WIZARD.instance()
	second_panel.add_child(wizard)
	_check(wizard.session == editor.session, "the items window joins the session this window holds")
	_check(wizard.get_node("StatusBar/CommitRow/ModifiedLabel").visible,
		"and shows the mark the tree already carries")
	wizard.session.merge("gem", {"id": "gem", "name": {"default": "Gem"}})
	_check(editor.get_node(NOTES).text == "A note.\n\n  Spaced note.  \n",
		"an item written in another window does not move the notes")
	_check(editor.get_node(MODULE).text == "Module_A", "nor the module")

	# Save writes the file from the tree: this window's fields and the other
	# window's record, with the module name corrected to the file's own.
	_check(editor._on_save(), "the fields window saves")
	var written = api.load_path(path)
	_check(written.ok, "and the file it writes can be read back")
	_check(written.doc["system"] == "BFRPG", "with the system chosen here")
	_check(_same(written.doc["_notes"], ["A note.", "Spaced note."]), "and the notes typed here")
	_check(written.doc["module"] == "Module_A", "written under the file's own name")
	_check(written.doc["items"]["item_definitions"].size() == 2,
		"and the record the items window put in the tree")
	_check(not editor.get_node(MODIFIED).visible, "saving clears the mark")
	_check(editor.get_node(STATUS).text.find("Saved Module_A.json") >= 0,
		"and says so: " + editor.get_node(STATUS).text)
	_check(editor.get_node(NOTES).text == "A note.\nSpaced note.",
		"the window shows the file as written, one note per line")

	# A system the list does not name is shown as written rather than rewritten to
	# the first the picker holds.
	var odd_path = folder + "/Module_B.json"
	var odd = api.empty_document()
	odd["system"] = "HOMEBREW"
	_write_json(odd_path, odd)
	CurrentModule.open(odd_path)
	wizard.queue_free()
	second_panel.queue_free()
	var odd_panel = PANEL.instance()
	host.add_child(odd_panel)
	var odd_editor = EDITOR.instance()
	odd_panel.add_child(odd_editor)
	var odd_options = odd_editor.get_node(SYSTEM)
	var odd_last = odd_options.get_item_count() - 1
	_check(odd_options.get_item_text(odd_last) == "HOMEBREW"
		and odd_options.get_selected() == odd_last,
		"a system the list does not carry is offered as written and picked")
	_check(odd_editor._on_save(), "and saving it keeps it")
	_check(api.load_path(odd_path).doc["system"] == "HOMEBREW",
		"rather than replacing it with a listed one")
	odd_panel.free()

	# The close guard: nothing typed here waits for a save - the tree holds it -
	# but a marked tree is unwritten work, so closing asks, unless the tree is
	# clean.
	var closer_path = folder + "/Module_C.json"
	_write_json(closer_path, api.empty_document())
	CurrentModule.open(closer_path)
	var closer_panel = PANEL.instance()
	host.add_child(closer_panel)
	var closer = EDITOR.instance()
	closer_panel.add_child(closer)
	_check(closer.confirm_close(), "a clean window lets the panel close")
	closer.get_node(NOTES).text = "Something to write."
	closer.get_node(NOTES).emit_signal("text_changed")
	_check(not closer.confirm_close(), "an edited window refuses to close")
	var question = closer.get_node(QUESTION)
	_check(question.visible, "and puts the question up")
	_check(question.get_ok().text == "Discard" and question.get_cancel().text == "Stay",
		"offering to discard, to stay, and to save and close")
	_check(_button_named(question, "Save and close"),
		"and to save and close")
	closer._on_close_discard()
	_check(closer_panel.is_queued_for_deletion(), "discarding closes the panel")

	# Reload reads the current module, and a module opened under the window is
	# not read until it is asked to be.
	CurrentModule.open(path)
	var reload_panel = PANEL.instance()
	host.add_child(reload_panel)
	var reloader = EDITOR.instance()
	reload_panel.add_child(reloader)
	_check(reloader.get_node(MODULE).text == "Module_A", "a window opened after a module reads it")
	CurrentModule.open(odd_path)
	_check(reloader.get_node(MODULE).text == "Module_A",
		"a module opened under the window leaves it on the file it holds")
	reloader._reload()
	_check(reloader.get_node(MODULE).text == "Module_B",
		"and Reload reads the current module")

	# The path the test reads the module name off is the app's own spelling of the
	# file: a file outside the module's directory still says its own name.
	_check(reloader.session.path == odd_path, "the window reloads the file it was asked for")
	reload_panel.free()

	# With no module open there is nothing to edit, so the window says to open one
	# and Save refuses.
	dir.remove(CurrentModule.settings_path)
	CurrentModule.start([])
	var empty_panel = PANEL.instance()
	host.add_child(empty_panel)
	var empty_editor = EDITOR.instance()
	empty_panel.add_child(empty_editor)
	_check(empty_editor.session.path == ""
		and empty_editor.get_node(STATUS).text.find("No module open") == 0,
		"with no module the window says to open one")
	_check(empty_editor.get_node(MODULE).text == "", "shows no module")
	_check(not empty_editor._on_save(), "and Save refuses")

	print("--- %d failure(s) ---" % failures)
	if failures > 0:
		OS.exit_code = 1
	get_tree().quit()


func _module() -> Dictionary:
	var doc = api.empty_document()
	doc["module"] = "Wrong_Name"
	doc["system"] = "OPEND6"
	doc["_notes"] = ["First note.", "Second note."]
	doc["items"]["item_definitions"] = [
		{"id": "sword", "name": {"default": "Iron Sword"}},
	]
	return doc


func _write_json(path: String, doc: Dictionary) -> void:
	var file = File.new()
	file.open(path, File.WRITE)
	file.store_string(JSON.print(doc, "  "))
	file.close()


# Two arrays compared value by value: a Godot 3.5 Array == is element-wise, so
# the tags are compared through their printed form to say what broke when it did.
# Whether a dialog offers a button with this label, wherever the engine put it.
func _button_named(node: Node, text: String) -> bool:
	for child in node.get_children():
		if child is Button and child.text == text:
			return true
		if _button_named(child, text):
			return true
	return false


func _same(actual, expected) -> bool:
	return JSON.print(actual) == JSON.print(expected)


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
