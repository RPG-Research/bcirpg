#FLAGS EDITOR TEST:
#	The window a module's flag declarations are edited in
#	(screens/flags_editor/flags_editor.gd): it lists one row per declaration from
#	the flags section, saying the name a SetFlag action gives a number and a
#	condition asks about and whose state it is; Add declares one, refusing a name
#	already declared and writing no `of` for the world's own; Change whose moves a
#	declared flag between the character, a person the module places, a place and
#	the world, offering the people and spaces the document has; Remove takes a
#	declaration away, which leaves the flag the world's own rather than refusing
#	it; and Save writes the section - refusing a section that would not load - and
#	says what the rest of the document has to say separately. Closing with edits
#	asks first, a file that cannot be read is said to be unreadable, and with no
#	module open there is nothing to edit.
#	Run: godot3 --no-window --path Main res://test_scripts/flags_editor_test.tscn

extends Node

const LIST = preload("res://screens/flags_editor/flags_editor.tscn")
const PANEL = preload("res://user_interface/PersistentWindow.tscn")
const ItemDocument = preload("res://middleware/items/ItemDocument.gd")
const Flags = preload("res://middleware/module/Flags.gd")

const LIST_ROWS := "Master/FlagsList"
const LIST_STATUS := "StatusBar/CommitRow/StatusLabel"
const LIST_MODIFIED := "StatusBar/CommitRow/ModifiedLabel"
const ADD_BUTTON := "Master/FlagsHeader/AddFlagButton"
const CHANGE_BUTTON := "Master/FlagsHeader/ChangeFlagButton"
const REMOVE_BUTTON := "Master/FlagsHeader/RemoveFlagButton"
const NAME_EDIT := "SubjectDialog/Fields/NameRow/NameEdit"
const KIND_ROW := "SubjectDialog/Fields/KindRow/KindOption"
const HOLDER_ROW := "SubjectDialog/Fields/HolderRow"
const HOLDER_EDIT := "SubjectDialog/Fields/HolderRow/HolderEdit"
const KNOWN_ROW := "SubjectDialog/Fields/KnownRow"
const KNOWN_OPTION := "SubjectDialog/Fields/KnownRow/KnownOption"
const MARK_LABEL := "SubjectDialog/Fields/MarkLabel"

var failures = 0
var api = ItemDocument.new()
var folder := ""
var path := ""


func _ready() -> void:
	print("--- flags editor test ---")
	var dir = Directory.new()
	dir.make_dir_recursive("user://flags_editor_test")
	folder = ProjectSettings.globalize_path("user://flags_editor_test").rstrip("/")
	# A run keeps its own remembered module, scale and settings.
	CurrentModule.settings_path = "user://flags_editor_test/toolset.cfg"
	dir.remove(CurrentModule.settings_path)
	CurrentModule.start([])
	UiScale.settings_path = "user://flags_editor_test/ui_scale.cfg"
	dir.remove(UiScale.settings_path)
	UiScale.start()
	Settings.path = "user://flags_editor_test/settings.cfg"
	dir.remove(Settings.path)
	path = folder + "/Module_F.json"
	dir.remove(path)
	_write_json(path, _module())
	CurrentModule.open(path)

	# The list, in a panel the way the frame puts it.
	var host = Control.new()
	host.rect_size = Vector2(1600, 1300)
	add_child(host)
	var panel = PANEL.instance()
	host.add_child(panel)
	var editor = LIST.instance()
	panel.add_child(editor)
	var session = editor.session
	_check(session.path == path and session.flag_declarations().size() == 2,
		"the flags window reads the module's declarations")
	_check(_row_count(editor) == 2, "and lists one row per declaration")
	var tree = editor.get_node(LIST_ROWS)
	_check(tree.get_column_title(0) == "Flag" and tree.get_column_title(1) == "Whose it is",
		"by name and whose state it is")
	_check(_row_contents(tree, "arrivedAtDock") == "the world",
		"a record with no `of` reads as the world's own")
	_check(_row_tooltip(tree, "arrivedAtDock") == "flag: arrivedAtDock - the world",
		"with the name and the subject on the tooltip")
	_check(_row_contents(tree, "iTalkedToGuard") == "the person Guard_01",
		"and a person's flag says so")
	_check(editor.get_node(ADD_BUTTON).disabled == false, "Add is always in reach")
	_check(editor.get_node(CHANGE_BUTTON).disabled == false
		and editor.get_node(REMOVE_BUTTON).disabled == false,
		"Change whose and Remove are there for the picked row")
	tree.select_none()
	_check(editor.get_node(CHANGE_BUTTON).disabled
		and editor.get_node(REMOVE_BUTTON).disabled,
		"with nothing picked, neither is in reach")
	_check(editor.get_node(LIST_STATUS).text.find("Loaded 2 declared flag(s)") == 0,
		"the line says what was loaded: " + editor.get_node(LIST_STATUS).text)

	# The panel asks for the room the list wants.
	_check(panel.rect_size == Vector2(620, 480),
		"the window opens at the size it asks for: " + str(panel.rect_size))
	_check(panel.rect_min_size == Vector2(430, 300),
		"with a floor it can be dragged down to")
	UiScale.set_scale(1.5)
	editor._size_window()
	_check(panel.rect_size == Vector2(930, 720), "and asks for more room at a larger type")
	UiScale.set_scale(1.0)
	editor._fit_theme()

	# Add declares a flag: a free name is offered, one already declared is marked
	# and refused, and the world's own is written as no `of` at all.
	editor._on_add()
	_check(editor.get_node("SubjectDialog").visible
		and editor.subject_dialog.window_title == "Add a flag",
		"Add asks for the flag's name and whose it is")
	_check(editor.get_node(NAME_EDIT).text.begins_with("flag"),
		"with a name the module does not hold: " + editor.get_node(NAME_EDIT).text)
	_check(editor._kind() == "character",
		"and the picker on the character, the commonest subject")
	_type(editor, NAME_EDIT, "arrivedAtDock")
	_check(editor.get_node(MARK_LABEL).visible
		and editor.get_node(MARK_LABEL).text.find("already declared") >= 0
		and editor.subject_dialog.get_ok().disabled,
		"a name another record declares is marked, and Add is not offered")
	editor._confirm_subject()
	_check(Flags.names(session.doc).size() == 2, "and the refused press wrote nothing")
	_pick_kind(editor, "world")
	_type(editor, NAME_EDIT, "heardTheBell")
	_check(not editor.get_node(MARK_LABEL).visible
		and not editor.subject_dialog.get_ok().disabled,
		"a free name is offered")
	editor._confirm_subject()
	_check(Flags.subject_of(session.doc, "heardTheBell") == "",
		"and the declared flag is the world's own")
	_check(not Flags.declaration(session.doc, "heardTheBell").has("of"),
		"written as the absence a record's `of` should be")
	_check(_row_count(editor) == 3 and
		editor.get_node(LIST_STATUS).text.find("Added heardTheBell") == 0,
		"its row is in the list and the line says what was added")
	_check(editor.get_node(LIST_MODIFIED).visible, "and the file is marked unwritten")

	# Change whose: the name is not the dialog's, and the picker moves the subject
	# between the character, a person the module places, a place and the world.
	_select_row(tree, "arrivedAtDock")
	editor._on_change()
	_check(editor.subject_dialog.window_title == "Whose is arrivedAtDock",
		"Change whose asks whose the picked flag is")
	_check(not editor.get_node(NAME_EDIT).editable
		and editor.get_node(NAME_EDIT).text == "arrivedAtDock",
		"with the name shown and not typed over: the name is the flag's everywhere")
	_check(editor._kind() == "world", "and the picker on the subject the record states")
	_check(not editor.get_node(HOLDER_ROW).visible
		and not editor.get_node(KNOWN_ROW).visible,
		"with no name field for the world, which carries none")
	_pick_kind(editor, "occupant")
	_check(editor.get_node(HOLDER_ROW).visible and editor.get_node(KNOWN_ROW).visible,
		"picking a person asks for the tag the module places them under")
	_check(editor.subject_dialog.get_ok().disabled,
		"and a person with no tag names nobody, so Change is not offered yet")
	_check(editor.known_option.get_item_count() == 2
		and editor.known_option.get_item_text(1) == "Guard_01",
		"the picker offers the people the module places")
	editor.known_option.select(1)
	editor.known_option.emit_signal("item_selected", 1)
	_check(editor.get_node(HOLDER_EDIT).text == "Guard_01",
		"picking one puts its tag in the field")
	_check(not editor.subject_dialog.get_ok().disabled, "and Change is offered")
	editor._confirm_subject()
	_check(Flags.subject_of(session.doc, "arrivedAtDock") == "occupant:Guard_01",
		"the record states the person")
	_check(_row_contents(tree, "arrivedAtDock") == "the person Guard_01",
		"and its row says so")
	_check(editor.get_node(LIST_STATUS).text.find("arrivedAtDock is now the person Guard_01") == 0,
		"the line says what changed: " + editor.get_node(LIST_STATUS).text)

	_select_row(tree, "iTalkedToGuard")
	editor._on_change()
	_pick_kind(editor, "space")
	_check(editor.known_option.get_item_count() == 2
		and editor.known_option.get_item_text(1) == "Boat_000",
		"picking a place offers the module's spaces instead")
	editor.known_option.select(1)
	editor.known_option.emit_signal("item_selected", 1)
	editor._confirm_subject()
	_check(Flags.subject_of(session.doc, "iTalkedToGuard") == "space:Boat_000",
		"and a place is written by its space id")
	_select_row(tree, "iTalkedToGuard")
	editor._on_change()
	_pick_kind(editor, "world")
	editor._confirm_subject()
	_check(not Flags.declaration(session.doc, "iTalkedToGuard").has("of"),
		"and back to the world's own leaves `of` out again")

	# Remove takes the declaration away, which leaves the flag what it was before
	# the record was written - the world's own - rather than refusing.
	_select_row(tree, "iTalkedToGuard")
	editor._on_remove()
	_check(not Flags.holds(session.doc, "iTalkedToGuard"),
		"Remove takes a declaration away, even one uses name elsewhere")
	_check(_row_count(editor) == 2, "and its row is gone")
	_check(editor.get_node(LIST_STATUS).text.find("Removed iTalkedToGuard") == 0,
		"the line says what was removed: " + editor.get_node(LIST_STATUS).text)

	# Save writes the section the window owns.
	_select_row(tree, "heardTheBell")
	_check(editor._on_save(), "Save writes the declarations")
	var written = api.load_path(path)
	_check(written.ok and Flags.holds(written.doc, "heardTheBell")
		and Flags.subject_of(written.doc, "arrivedAtDock") == "occupant:Guard_01",
		"with every change the window held")
	_check(not Flags.holds(written.doc, "iTalkedToGuard"),
		"and the removed declaration gone from the file")
	_check(not editor.get_node(LIST_MODIFIED).visible, "saving clears the modified mark")
	_check(editor.get_node(LIST_STATUS).text.find("Saved") >= 0,
		"and says so: " + editor.get_node(LIST_STATUS).text)

	# A broken section refuses the save rather than writing it.
	var good = _clone(session.doc)
	session.doc["flags"]["flag_definitions"].append({"name": "heardTheBell"})
	_check(not editor._on_save(), "a section that two records declare a name in is refused")
	_check(editor.get_node(LIST_STATUS).text.find("Not saved:") == 0,
		"in the section's words: " + editor.get_node(LIST_STATUS).text)
	_check(Flags.names(api.load_path(path).doc).size() == 2,
		"the file keeps what was last written")
	session.doc = good
	editor._show_document()

	# Show JSON prints the section as Save would write it.
	editor._on_view_json()
	_check(is_instance_valid(editor.json_preview), "Show JSON opens a view")
	_check(editor.json_preview.text_edit.text.find("flag_definitions") >= 0,
		"of the flags section")

	# Closing with edits asks; the answer keeps or drops them.
	editor.session.set_modified(true)
	_check(not editor.confirm_close(), "closing with edits asks first")
	_check(editor.get_node("CloseDialog").visible, "in the close dialog")
	editor._on_close_action("save")
	_check(_window_queued(editor),
		"Save and close writes and puts the window away: "
			+ editor.get_node(LIST_STATUS).text)
	yield(get_tree(), "idle_frame")
	_check(not is_instance_valid(editor), "and it is gone once the frame ends")

	# With no module open there is nothing to edit.
	Directory.new().remove(CurrentModule.settings_path)
	CurrentModule.start([])
	var none_panel = PANEL.instance()
	host.add_child(none_panel)
	var none = LIST.instance()
	none_panel.add_child(none)
	_check(none.session.path == ""
		and none.get_node(LIST_STATUS).text.find("No module open") == 0,
		"with no module the window says to open one")
	_check(not none._on_save(), "and Save refuses")
	none._free_window()

	# A file that cannot be parsed is not shown as an empty one.
	var bad = folder + "/Broken.json"
	var file = File.new()
	file.open(bad, File.WRITE)
	file.store_string("{ not json")
	file.close()
	var bad_panel = PANEL.instance()
	host.add_child(bad_panel)
	var broken_list = LIST.instance()
	bad_panel.add_child(broken_list)
	broken_list._load_module(bad)
	_check(broken_list.get_node("Master/EmptyLabel").visible
		and broken_list.get_node("Master/EmptyLabel").text.find("could not be read") >= 0,
		"an unreadable file is said to be unreadable rather than shown empty")
	_check(broken_list.get_node(LIST_STATUS).text.find("Not loaded:") == 0,
		"with the reason on the line: " + broken_list.get_node(LIST_STATUS).text)

	dir.remove(path)

	print("--- %d failure(s) ---" % failures)
	if failures > 0:
		OS.exit_code = 1
	get_tree().quit()


# ============================================================
# Helpers
# ============================================================

func _pick_kind(window, kind: String) -> void:
	for index in range(window.kind_option.get_item_count()):
		if str(window.kind_option.get_item_metadata(index)) == kind:
			window.kind_option.select(index)
			window.kind_option.emit_signal("item_selected", index)
			return


func _row_contents(tree: Tree, name: String) -> String:
	var row = tree.get_root().get_children()
	while row != null:
		if str(row.get_text(0)) == name:
			return str(row.get_text(1))
		row = row.get_next()
	return ""


func _row_tooltip(tree: Tree, name: String) -> String:
	var row = tree.get_root().get_children()
	while row != null:
		if str(row.get_text(0)) == name:
			return str(row.get_tooltip(0))
		row = row.get_next()
	return ""


func _row_count(window) -> int:
	var tree = window.get_node(LIST_ROWS)
	var root = tree.get_root()
	if root == null:
		return 0
	var count = 0
	var row = root.get_children()
	while row != null:
		count += 1
		row = row.get_next()
	return count


func _select_row(tree: Tree, name: String) -> void:
	var row = tree.get_root().get_children()
	while row != null:
		if str(row.get_text(0)) == name:
			row.select(0)
			tree.emit_signal("item_selected")
			return
		row = row.get_next()


func _window_queued(window) -> bool:
	return is_instance_valid(window) and window.get_parent().is_queued_for_deletion()


func _type(window, node_path: String, text: String) -> void:
	var field = window.get_node(node_path)
	field.text = text
	field.emit_signal("text_changed", text)


func _clone(doc: Dictionary) -> Dictionary:
	return parse_json(JSON.print(doc))


func _write_json(p: String, doc: Dictionary) -> void:
	var file = File.new()
	file.open(p, File.WRITE)
	file.store_string(JSON.print(doc, "  "))
	file.close()


func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  " + label)
	else:
		failures += 1
		print("FAIL  " + label)


# A module with one place whose person the flags can be about, and two
# declarations: one the world's own by absence, one a person's.
func _module() -> Dictionary:
	var doc = api.empty_document()
	doc["module"] = "Module_F"
	doc["flags"] = {"flag_definitions": [
		{"name": "arrivedAtDock"},
		{"name": "iTalkedToGuard", "of": "occupant:Guard_01"},
	]}
	doc["regions"] = [{
		"name": "Realm", "description": "", "locations": [{
			"name": "Island", "description": "", "spaces": [{
				"id": "Boat_000", "action": "ShowText", "action_params": [],
				"text": "The pier.", "start": true, "options": [],
				"occupants": [{"id": "Guard_01", "creature": "guardbody"}],
			}],
		}],
	}]
	doc["creatures"] = {"creature_definitions": [
		{"id": "guardbody", "name": {"default": "Guard"}},
	]}
	return doc
