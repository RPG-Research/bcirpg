#REGIONS EDITOR TEST:
#	Checks the window that reads the current module's regions and lists them: the
#	list of regions with its two columns and its counts, the buttons that add,
#	remove and edit a region, the place window each of them opens, the places under
#	a region opened from its own window's rows, the reading of what the document's
#	rules say, the read-only JSON view, Reload, the launcher button, how the list
#	takes the height of the window, and the two states with no module or a file
#	that could not be read.
#	The editing half is driven the way a hand drives it - a row is opened, a field
#	is typed into, and the window is closed keeping the change - and every check
#	reads either the document the window holds or the file it wrote, so what is
#	checked is the edit and not the widget.
#	Run: godot3 --no-window --path Main res://test_scripts/regions_editor_test.tscn

extends Node

const EDITOR = preload("res://screens/regions_editor/regions_editor.tscn")
const PANEL = preload("res://user_interface/PersistentWindow.tscn")
const MENU = preload("res://screens/main_menu.tscn")
const WindowOpener = preload("res://user_interface/window_opener.gd")
const DialogLayout = preload("res://user_interface/dialog_layout.gd")
const PlaceEditor = preload("res://screens/regions_editor/place_editor.gd")

const EDITOR_SCENE := "res://screens/regions_editor/regions_editor.tscn"
const PLACE_SCENE := "res://screens/regions_editor/place_editor.tscn"
const PREVIEW_SCENE := "res://screens/wizards/item_creation/json_preview.tscn"

var failures = 0
var home = ""
# The list the window draws its regions in, kept where the row lookups can reach
# it as well as the checks.
var places = null
var module_a = ""
var module_b = ""
var module_c = ""
var module_d = ""
var module_e = ""
var bad = ""


func _ready() -> void:
	print("--- regions editor test ---")
	var dirs = Directory.new()
	dirs.make_dir_recursive("user://regions_editor_test")
	home = ProjectSettings.globalize_path("user://regions_editor_test").rstrip("/")
	# A run keeps its own remembered module and settings, so it never reads or
	# writes the author's.
	CurrentModule.settings_path = "user://regions_editor_test/toolset.cfg"
	dirs.remove(CurrentModule.settings_path)
	CurrentModule.start([])
	UiScale.settings_path = "user://regions_editor_test/ui_scale.cfg"
	dirs.remove(UiScale.settings_path)
	UiScale.start()
	Settings.path = "user://regions_editor_test/settings.cfg"
	dirs.remove(Settings.path)

	module_a = home + "/Module_A.json"
	module_b = home + "/Module_B.json"
	module_c = home + "/Module_C.json"
	module_d = home + "/Module_D.json"
	module_e = home + "/Module_E.json"
	bad = home + "/Bad.json"
	_write_json(module_a, _module())
	_write_json(module_b, _unsound())
	_write_json(module_c, _no_start())
	_write_json(module_d, _odd_action())
	_write_json(module_e, _gapped())
	_write_text(bad, "{ not json")

	# The window in a panel and a host of its own, put together the way the
	# launcher puts it together: what is checked below is the window's own reading.
	var host = Control.new()
	host.rect_size = Vector2(1400, 900)
	add_child(host)
	var panel = PANEL.instance()
	host.add_child(panel)
	CurrentModule.open(module_a)
	var editor = EDITOR.instance()
	panel.add_child(editor)
	yield(get_tree(), "idle_frame")

	places = editor.list
	var empty_label = editor.get_node("Master/EmptyLabel")
	var heading = editor.get_node("Master/RegionsHeader/Label")
	var status_label = editor.get_node("StatusBar/CommitRow/StatusLabel")
	var modified_label = editor.get_node("StatusBar/CommitRow/ModifiedLabel")
	var add_region_button = editor.get_node("Master/RegionsHeader/AddRegionButton")
	var remove_button = editor.get_node("Master/RegionsHeader/RemoveRegionButton")
	var edit_button = editor.get_node("Master/RegionsHeader/EditRegionButton")

	# The heading, the bar's reading of the file, and the list of regions.
	_check(heading.text == "Regions in file", "the heading names the list")
	var counted = "Read Module_A.json - 2 regions, 3 locations, 5 spaces, starts at Boat_000, " \
		+ "1 space nothing reaches"
	_check(status_label.text == counted,
		"the bar says what the module holds, where it starts and what the rules make of it")
	if status_label.text != counted:
		print("   expected: ", counted)
		print("   bar:      ", status_label.text)
	_check(not empty_label.visible and places.visible,
		"and the list is shown rather than an empty-file note")
	_check(places.hide_root, "the list hides its root")
	_check(places.columns == 2 and places.get_column_title(0) == "Region name"
		and places.get_column_title(1) == "Contents",
		"with a column each for the region's name and what it holds")
	_check(places.column_titles_visible, "the column headings shown over the rows")

	var regions = _rows(places.get_root())
	_check(regions.size() == 2, "the two regions are the list's rows")
	_check(regions[0].get_text(0) == "Realm" and regions[0].get_text(1) == "2 locations, 4 spaces",
		"a region's row reads its name and what it holds")
	_check(regions[1].get_text(0) == "Harbour" and regions[1].get_text(1) == "1 location, 1 space",
		"and says it in the singular for one")
	_check(_rows(regions[0]).empty(),
		"with nothing under it: a region's places are its own window's rows")

	# The row the list drew is the one it picked, and picking another says what
	# Edit will do with it.
	_check(places.get_selected() == regions[0], "the first region is picked when the list is drawn")
	_check(not edit_button.disabled and not remove_button.disabled,
		"so Edit and Remove have a region to work on")
	regions[1].select(0)
	_check(status_label.text == "Harbour - double-click it, or press Edit, to edit it",
		"picking a row says what Edit will do with it")
	regions[0].select(0)
	_check(status_label.text.find("Realm - double-click it") == 0, "and says it for the row picked next")

	# A row is opened by a doubled click or Enter - the list's one activation - and
	# the Edit button does the same. The region's window shows what the record is,
	# and carries the rows for the places under it.
	places.emit_signal("item_activated")
	yield(get_tree(), "idle_frame")
	_check(_count_scene(host, PLACE_SCENE) == 1, "opening a row opens one place window")
	var window = _place_window(editor)
	var realm_window = window
	var form = window.form if window != null else null
	_check(window != null and window.kind == "region", "on the region the row names")
	_check(window.get_parent().window_title() == "Region - Realm", "with its name in the title")
	_check(_typed(form, "Region") == "Realm", "showing its name")
	_check(_typed(form, "Description") == "A sea", "and what it says about itself")
	_check(form.child_count.text == "2" and not _fields(form).has("Spaces"),
		"and how many locations it holds, with no total of the spaces under them")
	_check(_button(form, "Add location") != null,
		"with the button that makes a location under it, since the list adds only regions")
	_check(form.child_table != null and form.child_table.columns == 2
		and form.child_table.get_column_title(0) == "Location"
		and form.child_table.get_column_title(1) == "Spaces"
		and form.child_table.column_titles_visible,
		"listing them in the same table the Regions list is, column titles and all")
	_check(_child_texts(form) == ["Island", "Sea"]
		and _child_texts(form, 1) == ["3 spaces", "1 space"],
		"a row saying the location's name and how many spaces it holds")
	_check(form.child_table.get_selected() != null,
		"with the first location picked when the table is filled")
	_check(places.get_script().get_base_script() != null
		and places.get_script().get_base_script().resource_path
		== "res://user_interface/place_table.gd",
		"and the Regions list and a place's child list derived from one script")
	# The same row asked for again is the same window, not a second one.
	places.emit_signal("item_activated")
	yield(get_tree(), "idle_frame")
	_check(_count_scene(host, PLACE_SCENE) == 1, "opening the same row again raises the one window")

	# A region's window is the door to its locations, and a location's to its
	# spaces: the list has no row under a region to click.
	_open_child(form, 0)
	yield(get_tree(), "idle_frame")
	_check(_count_scene(host, PLACE_SCENE) == 2, "a location's row opens the location's own window")
	window = _place_window(editor)
	form = window.form
	_check(window.kind == "location"
		and window.get_parent().window_title() == "Location - Realm / Island",
		"a location's window says where it sits")
	_check(_typed(form, "Location") == "Island" and _fields(form)["Region"] == "Realm",
		"showing its name and the region it is in")
	_check(form.child_count.text == "3", "and how many spaces are in it")
	_check(form.child_table.get_column_title(0) == "Space"
		and form.child_table.get_column_title(1) == "Contents"
		and _child_texts(form) == ["Boat_000", "Boat_001", "Boat_orphan"],
		"with its spaces in a table of the same shape, named by the ids references use")
	_check(_typed(form, "Description") == "", "and shows it empty where the document says nothing")
	_check(_button(form, "Add space") != null, "with the button that makes a space in it")
	# The location's window is the door to its spaces, and it is kept: the list
	# under it is where the next rows are pressed.
	var island_window = _place_window(editor)
	_open_child(form, 0)
	yield(get_tree(), "idle_frame")
	_check(_count_scene(host, PLACE_SCENE) == 3, "a space's row opens the space's own window")
	window = _place_window(editor)
	form = window.form
	_check(window.kind == "space" and window.get_parent().window_title() == "Space - Boat_000",
		"on the space the row names, with its id in the title")
	_check(_typed(form, "Space") == "Boat_000", "showing the id references name it by")
	_check(_typed(form, "Action") == "ShowText", "and the action it runs")
	_check(_typed(form, "Parameters") == "", "and says nothing where it was given no parameters")
	_check(_widget(form, "Start").pressed, "and that the module starts here")
	_check(_typed(form, "Choices") == "1", "and how many choices it offers")
	_check(_fields(form)["Points here"] == "1", "and how many choices lead to it")
	_check(not _fields(form).has("Reachableness"),
		"and says nothing about reaching a space the walk arrives at")
	_check(_choices(form) == ["Look around -> Boat_001"],
		"the choices it offers, in the order it offers them")
	_check(_indents(form) == ["Boat_001: Back"], "then, indented, the choices that lead here")
	_check(_widget(form, "Text").text == "The game has begun.",
		"the prose a player reads is shown in full")
	_check(_widget(form, "Text").wrap_enabled,
		"in a box that wraps rather than a field one line tall")

	# Another place under the same location is another window, and the first one
	# stays as it stands.
	_open_child(island_window.form, 1)
	yield(get_tree(), "idle_frame")
	_check(_count_scene(host, PLACE_SCENE) == 4, "another place is another window")
	window = _window_titled(editor, "Space - Boat_001")
	form = window.form if window != null else null
	_check(not _widget(form, "Start").pressed,
		"a space that is not the start says so rather than staying silent")
	_check(_typed(form, "Choices") == "2" and _fields(form)["Points here"] == "1",
		"a space offering two choices says two")
	_check(_choices(form) == ["Back -> Boat_000", "Cross the sea -> Sea_000"],
		"and its choices are rows saying what they say and where they go")
	_check(_indents(form) == ["Boat_000: Look around"], "with what leads here under its own heading")
	_open_child(island_window.form, 2)
	yield(get_tree(), "idle_frame")
	window = _window_titled(editor, "Space - Boat_orphan")
	form = window.form if window != null else null
	_check(_typed(form, "Choices") == "none" and _fields(form)["Points here"] == "nothing",
		"a space nothing leads to and nothing leads from says both")
	_check(_fields(form)["Reachableness"] == "nothing reaches it",
		"and says on the space itself that no walk from the start arrives")
	_check(_choices(form).empty() and _indents(form).empty(), "with no rows under either heading")

	# The other location in the region, and the space it holds that moves the
	# player: a choice's destination picks it out by name, so the row is checked.
	_open_child(realm_window.form, 1)
	yield(get_tree(), "idle_frame")
	window = _window_titled(editor, "Location - Realm / Sea")
	form = window.form if window != null else null
	_check(form != null and form.child_table.row_count() == 1,
		"the region's other location holds one space")
	_open_child(form, 0)
	yield(get_tree(), "idle_frame")
	window = _window_titled(editor, "Space - Sea_000")
	form = window.form if window != null else null
	_check(_typed(form, "Action") == "ChangeLocation",
		"a space that moves the player names the action that moves them")
	var shown_params = "Harbour\nDock\nDock_000"
	_check(_typed(form, "Parameters") == shown_params,
		"and shows what the action was given, one parameter to a line, in the order it reads them")
	if _typed(form, "Parameters") != shown_params:
		print("   parameters shown as: ", _typed(form, "Parameters"))

	# The second region is the list's other row, and its window says what it holds.
	_row(1).select(0)
	places.emit_signal("item_activated")
	yield(get_tree(), "idle_frame")
	window = _window_titled(editor, "Region - Harbour")
	form = window.form if window != null else null
	_check(window != null and _typed(form, "Region") == "Harbour",
		"picking a region shows its name")
	_check(form.child_count.text == "1", "and how many locations are in it")

	# A document that breaks a rule is still drawn, with the rule counted above and
	# the choice marked where it is: a window that reads has no business refusing a
	# file it can show, and the refusal belongs where it is written.
	_close_places(editor)
	yield(get_tree(), "idle_frame")
	CurrentModule.open(module_b)
	editor.refresh()
	_check(status_label.text.find("Module_B") >= 0, "Reload reads the module that is current now")
	_check(places.visible and status_label.text.find("1 problem") >= 0,
		"a document that breaks a rule is counted as one and still drawn")
	_check(status_label.text.find("no problems") < 0, "and does not read as a sound one")
	var harbour_row = _row(1)
	_check(harbour_row != null and harbour_row.get_text(0) == "Harbour",
		"with its regions still on the list")
	harbour_row.select(0)
	places.emit_signal("item_activated")
	yield(get_tree(), "idle_frame")
	window = _place_window(editor)
	form = window.form
	_open_child(form, 0)
	yield(get_tree(), "idle_frame")
	window = _place_window(editor)
	_open_child(window.form, 0)
	yield(get_tree(), "idle_frame")
	window = _place_window(editor)
	form = window.form
	_check(form.choice_rows.size() == 1 and form.choice_rows[0]["destination"].text == "Ghost_000",
		"a choice that goes nowhere keeps the id it names")
	_check(form.choice_rows[0]["mark"].visible, "and says beside it that it goes nowhere")
	_close_places(editor)
	yield(get_tree(), "idle_frame")

	# A module that flags no start: the rule is reported, and the walk has nowhere
	# to begin, so nothing is called unreachable either.
	CurrentModule.open(module_c)
	editor.refresh()
	_check(status_label.text.find("no start") >= 0, "a module that flags no start says so")
	_check(status_label.text.find("nothing reaches") < 0,
		"with nothing counted as unreachable when there is no start to walk from")

	# ============================================================
	# Editing
	# ============================================================
	CurrentModule.open(module_a)
	editor.refresh()
	var close_button = editor.get_node("StatusBar/CommitRow/CloseButton")
	_check(close_button.text == "Close" and
		editor.get_node_or_null("StatusBar/CommitRow/SaveButton") == null,
		"the window commits from a bar under the list, with no Save of its own")
	_check(not modified_label.visible, "which says nothing is modified before anything is")
	_check(not add_region_button.disabled and places.get_selected() != null,
		"and offers Add with nothing picked, since a region needs no row to sit under")
	_check(not edit_button.disabled and not remove_button.disabled,
		"while Edit and Remove stand on the row the list picked")

	# A region's name is the field its window writes. What is typed is held by the
	# window until it is closed keeping it - the same moment the item window merges
	# its record - and that is what renames the place in the document.
	_row(0).select(0)
	places.emit_signal("item_activated")
	yield(get_tree(), "idle_frame")
	window = _place_window(editor)
	form = window.form
	_check(_typed(form, "Region") == "Realm", "opening a region shows its name")
	_type(form, "Region", "Old Realm")
	_check(modified_label.visible, "typing in a place window marks the document modified")
	_check(window.has_draft(), "and the window says it holds a change")
	_check(not editor.confirm_close(), "so the list refuses to close over it")
	editor.close_dialog.hide()
	window._on_close_action("keep")
	yield(get_tree(), "idle_frame")
	_check(not is_instance_valid(window), "closing the window keeping the change takes it away")
	_check(editor.doc["regions"][0]["name"] == "Old Realm",
		"and the tree holds the name that was typed")
	_check(_row(0).get_text(0) == "Old Realm", "which the row it was drawn on reads")

	# A space is named by its id, and the id is what every choice writes, so a
	# rename follows through to the choices that name it.
	window = _show_place(editor, "space", {"region": 0, "location": 0, "space": 0})
	form = window.form
	_type(form, "Space", "Boat_000_new")
	window._on_close_action("keep")
	yield(get_tree(), "idle_frame")
	_check(editor.doc["regions"][0]["locations"][0]["spaces"][0]["id"] == "Boat_000_new",
		"typing a new id renames the space")
	_check(editor.doc["regions"][0]["locations"][0]["spaces"][1]["options"][0]["goto"] == "Boat_000_new",
		"and the choice that named it names it still")
	_check(_row(0).get_text(1) == "2 locations, 4 spaces",
		"with the list's row still saying what the region holds")

	# The rest of a space's fields: the prose, the action, what the action is given,
	# and the flag that says the module begins here. The window is closed keeping
	# them, which is what puts them in the tree.
	window = _show_place(editor, "space", {"region": 0, "location": 0, "space": 1})
	form = window.form
	_type(form, "Text", "The boat rocks, and the sea is wide.")
	_type(form, "Parameters", "Harbour\nDock")
	_widget(form, "Start").pressed = true
	_widget(form, "Start").emit_signal("toggled", true)
	window._on_close_action("keep")
	yield(get_tree(), "idle_frame")
	var edited_space = editor.doc["regions"][0]["locations"][0]["spaces"][1]
	_check(edited_space["text"] == "The boat rocks, and the sea is wide.",
		"prose typed in the box is the space's text")
	_check(edited_space["actions"][0]["action_params"] == ["Harbour", "Dock"],
		"a parameter to a line is the list the document holds")
	_check(edited_space.has("start") and editor.doc["regions"][0]["locations"][0]["spaces"][0].has("start") == false,
		"and flagging a space as the start unflagged the one that had it")
	_check(editor._overview_text().find("starts at Boat_001") >= 0,
		"which the window's reading of the document says")

	# The choices: a row is added, a destination is picked, a row is taken out, and
	# the whole list goes to the document when the window is kept.
	window = _show_place(editor, "space", {"region": 0, "location": 0, "space": 1})
	form = window.form
	_check(_choices(form).size() == 2, "the space offers the two choices the document holds")
	_button(form, "Add choice").emit_signal("pressed")
	_check(_choices(form).size() == 3 and form.choice_rows[2]["destination"].text == "(no destination)",
		"Add choice adds a row with nothing said and no destination")
	_check(form.choice_rows[2]["mark"].visible == false, "which is not marked as going nowhere")
	form.choice_rows[2]["label"].text = "Row the boat"
	form.choice_rows[2]["label"].emit_signal("text_changed", "Row the boat")
	_pick_destination(form.choice_rows[2], "Boat_orphan")
	form.choice_rows[0]["label"].text = "Back to the beginning"
	form.choice_rows[0]["label"].emit_signal("text_changed", "Back to the beginning")
	_button(form.choice_rows[1]["line"], "Remove").emit_signal("pressed")
	_check(_choices(form) == ["Back to the beginning -> Boat_000_new", "Row the boat -> Boat_orphan"],
		"and a row taken out leaves the list with the rows that are left")
	window._on_close_action("keep")
	yield(get_tree(), "idle_frame")
	_check(_json(editor.doc["regions"][0]["locations"][0]["spaces"][1]["options"]) ==
		_json([{"label": "Back to the beginning", "goto": "Boat_000_new"},
			{"label": "Row the boat", "goto": "Boat_orphan"}]),
		"which is what the document is given when the window is kept")

	# Adding a region: a name has to exist before a row can, so the list makes one
	# and opens its window, which is where the name it keeps is given.
	add_region_button.emit_signal("pressed")
	yield(get_tree(), "idle_frame")
	_check(editor.doc["regions"].size() == 3, "Add adds a region to the document")
	_check(_row(2).get_text(0) == "region_1" and _row(2).get_text(1) == "0 locations, 0 spaces",
		"with a row of its own saying what it holds")
	_check(str(editor.doc["regions"][2]["name"]) == "region_1", "under a name the document can load")
	window = _place_window(editor)
	form = window.form
	_check(window.kind == "region" and _typed(form, "Region") == "region_1",
		"and opens the window on the region it made, asking to be typed in")
	_check(status_label.text.find("name it in its window") >= 0, "with the bar saying what to do next")
	_type(form, "Region", "Deep")
	window._on_close_action("keep")
	yield(get_tree(), "idle_frame")
	_check(str(editor.doc["regions"][2]["name"]) == "Deep",
		"and typing a name over the one it made is the rename that keeps it")
	_check(_row(2).get_text(0) == "Deep", "which the row it was drawn on reads")

	# A location is made in the window on its region and a space in the window on
	# its location: the list holds regions and nothing under them.
	_row(2).select(0)
	places.emit_signal("item_activated")
	yield(get_tree(), "idle_frame")
	var deep_window = _place_window(editor)
	_button(deep_window.form, "Add location").emit_signal("pressed")
	yield(get_tree(), "idle_frame")
	_check(editor.doc["regions"][2]["locations"].size() == 1,
		"Add location in a region's window adds a location to that region")
	window = _place_window(editor)
	_check(window.kind == "location"
		and window.get_parent().window_title() == "Location - Deep / location_1",
		"and its own window opens on it")
	_button(window.form, "Add space").emit_signal("pressed")
	yield(get_tree(), "idle_frame")
	_check(editor.doc["regions"][2]["locations"][0]["spaces"].size() == 1,
		"Add space in a location's window adds a space to that location")
	var made = editor.doc["regions"][2]["locations"][0]["spaces"][0]
	_check(str(made["id"]) == "space_1"
		and str(made["actions"][0]["action"]) == "ShowText" and made["options"].empty(),
		"a space the toolset made is one the game can load: an id, an action and nothing else")
	_check(_row(2).get_text(1) == "1 location, 1 space",
		"and the region's row counts what it now holds")

	# Removing: what nothing points at goes, and what something points at is refused
	# with the reference named - the one thing a list row cannot show. A window open
	# on the place goes with it.
	var location_window = _window_titled(editor, "Location - Deep / location_1")
	_remove_child(location_window.form, 0)
	yield(get_tree(), "idle_frame")
	_check(editor.doc["regions"][2]["locations"][0]["spaces"].empty(),
		"a place's Remove in its parent's window takes it out")
	_check(location_window.status_label.text.find("Removed space_1") >= 0,
		"and the bar says what went")
	_check(_count_scene_titled(editor, "Space - space_1") == 0,
		"with the window opened on it gone too")
	_check(_row(2).get_text(1) == "1 location, 0 spaces", "and the region's row counting it gone")

	# The region itself is the list's to remove, and the windows under it go.
	_row(2).select(0)
	remove_button.emit_signal("pressed")
	yield(get_tree(), "idle_frame")
	_check(editor.doc["regions"].size() == 2, "Remove in the list takes the region away")
	_check(status_label.text.find("Removed Deep") >= 0, "and the bar says what went")
	_check(editor.doc["regions"][1]["locations"].size() == 1, "with nothing else following it")

	# The choices the space offered were rewritten above, and the one that led to the
	# sea went with them, so the harbour's space has no way in; removing it is still
	# refused while a ChangeLocation lands on it.
	_row(1).select(0)
	places.emit_signal("item_activated")
	yield(get_tree(), "idle_frame")
	var harbour_window = _place_window(editor)
	_open_child(harbour_window.form, 0)
	yield(get_tree(), "idle_frame")
	var dock_window = _place_window(editor)
	_remove_child(dock_window.form, 0)
	_check(not editor.doc["regions"][1]["locations"][0]["spaces"].empty(),
		"a space a ChangeLocation lands on is not removed")
	_check(dock_window.status_label.text.find("names the space 'Dock_000'") >= 0,
		"and the refusal names the reference that stops it")

	# An action the toolset's list does not carry is kept as the file writes it: a
	# module may be written ahead of the engine, and the picker is not the schema.
	# Opening a place is a reading, and closing it untyped writes nothing back.
	_close_places(editor)
	yield(get_tree(), "idle_frame")
	CurrentModule.open(module_d)
	editor.refresh()
	window = _show_place(editor, "space", {"region": 0, "location": 0, "space": 0})
	form = window.form
	_check(_typed(form, "Action") == "TeleportAction", "an action the list does not carry is shown as it is")
	window._on_close_action("keep")
	yield(get_tree(), "idle_frame")
	_check(str(editor.doc["regions"][0]["locations"][0]["spaces"][0]["actions"][0]["action"])
		== "TeleportAction",
		"and closing the window untyped leaves it as the file wrote it")
	_check(not modified_label.visible,
		"with nothing marked modified, since the author typed nothing")

	# The JSON view: the regions section as a save would write it, in this window's
	# own dialog - the same read-only view the items wizard opens over its own
	# section, exclusive here, so the list is not edited while the section is being
	# read. A second press is the same dialog again rather than a second one.
	_close_places(editor)
	yield(get_tree(), "idle_frame")
	CurrentModule.open(module_a)
	editor.refresh()
	var json_button = editor.get_node("Master/RegionsHeader/ViewJSONButton")
	json_button.emit_signal("pressed")
	yield(get_tree(), "idle_frame")
	_check(editor.json_dialog.visible, "Show JSON shows the regions")
	_check(bool(editor.json_dialog.get("popup_exclusive")),
		"in a dialog that takes the input, so nothing behind it is edited while it is read")
	_check(editor.json_dialog.window_title == "Regions - current JSON", "which says what it shows")
	var preview = editor.get_node("JsonDialog/Preview")
	var preview_text = preview.get_node("Text")
	_check(preview_text.readonly, "holding the regions as read-only text")
	_check(preview_text.text.find("\"Boat_000\"") >= 0, "with the module's own places in it")
	var printed = JSON.parse(preview_text.text)
	_check(printed.error == OK and printed.result.size() == 2,
		"and the regions section as JSON, which parses back")
	# The text is the whole of the view: no band of its own under it, and no inset
	# beyond the frame the dialog draws, so what the view is saying when it is not
	# the document a save would write has to be said in the title.
	_check(not preview.has_node("StatusBar"), "with no band of its own under the text")
	_check(preview_text.rect_position == Vector2.ZERO and preview_text.rect_size == preview.rect_size,
		"and the text filling the view it is shown in")
	_check(bool(editor.json_dialog.get("resizable")), "the view can be dragged out like a window")
	# The line the app's own windows wear is drawn around the whole of this one, its
	# band included. The dialog places the edge panel where its body goes and the
	# line is drawn outside that rect by the stylebox's expand margins, so what is
	# checked is where the line lands rather than where the panel sits.
	var edge = editor.json_dialog.get_node("Edge")
	var edge_style = edge.get_stylebox("panel")
	var title_height = float(editor.json_dialog.get_constant("title_height", "WindowDialog"))
	var drawn = Rect2(edge.rect_position - Vector2(edge_style.expand_margin_left, edge_style.expand_margin_top),
		edge.rect_size + Vector2(edge_style.expand_margin_left + edge_style.expand_margin_right,
			edge_style.expand_margin_top + edge_style.expand_margin_bottom))
	if drawn.position != Vector2(-1.0, -title_height - 1.0) \
			or drawn.size != editor.json_dialog.rect_size + Vector2(2.0, title_height + 2.0):
		print("   edge drawn at ", drawn, "  dialog ", editor.json_dialog.rect_size,
			"  band ", title_height, "  panel at ", edge.rect_position, " ", edge.rect_size)
	_check(drawn.position == Vector2(-1.0, -title_height - 1.0)
		and drawn.size == editor.json_dialog.rect_size + Vector2(2.0, title_height + 2.0),
		"and the app's own windows wear a line around the whole of them, its band included")
	# A window is what the dialog's own line is read against, and a window wears
	# its outline once it is ready, so it is put in the tree before it is asked.
	var window_edge = PANEL.instance()
	add_child(window_edge)
	var window_style = window_edge.get_node("Edge").get_stylebox("panel")
	_check(not edge_style.draw_center and edge_style.border_width_left == window_style.border_width_left
		and edge_style.border_width_top == window_style.border_width_top
		and edge_style.border_width_right == window_style.border_width_right
		and edge_style.border_width_bottom == window_style.border_width_bottom,
		"which is a line rather than a panel, one pixel on every side")
	_check(edge_style.border_color == window_style.border_color,
		"in the same colour the app's windows draw it in")
	window_edge.free()
	# A dialog is given its line rather than carrying one in its scene, which is
	# what makes it one thing: a dialog anywhere in the app - the question a wizard
	# asks, the picker the menu opens a module with - is outlined with the same
	# line, and no scene has to say so.
	var bare = AcceptDialog.new()
	editor.add_child(bare)
	_check(bare.get_node_or_null("Edge") == null, "a dialog whose scene carries no edge of its own")
	DialogLayout.fit(bare)
	_check(bare.get_node_or_null("Edge") is Panel, "is given one when the app lays it out")
	bare.free()
	# Dragged out, the window takes its line and its text with it. The line is drawn
	# from the dialog's own rect through the panel the dialog places, so a new size
	# needs no refitting - which is what makes the corner behave like a window's.
	var first_size = editor.json_dialog.rect_size
	editor.json_dialog.rect_size = first_size + Vector2(100.0, 0.0)
	yield(get_tree(), "idle_frame")
	var drawn_again = Rect2(edge.rect_position - Vector2(edge_style.expand_margin_left, edge_style.expand_margin_top),
		edge.rect_size + Vector2(edge_style.expand_margin_left + edge_style.expand_margin_right,
			edge_style.expand_margin_top + edge_style.expand_margin_bottom))
	if drawn_again.position != Vector2(-1.0, -title_height - 1.0) \
			or drawn_again.size != editor.json_dialog.rect_size + Vector2(2.0, title_height + 2.0):
		print("   edge drawn at ", drawn_again, "  dialog ", editor.json_dialog.rect_size,
			"  band ", title_height, "  panel at ", edge.rect_position, " ", edge.rect_size,
			"  margins ", edge_style.expand_margin_left, " ", edge_style.expand_margin_top, " ",
			edge_style.expand_margin_right, " ", edge_style.expand_margin_bottom)
	_check(drawn_again.position == Vector2(-1.0, -title_height - 1.0)
		and drawn_again.size == editor.json_dialog.rect_size + Vector2(2.0, title_height + 2.0),
		"the line following it when it is dragged out")
	_check(preview_text.rect_size == preview.rect_size,
		"and the text filling the room that made")
	editor.json_dialog.rect_size = first_size
	yield(get_tree(), "idle_frame")
	json_button.emit_signal("pressed")
	yield(get_tree(), "idle_frame")
	_check(_count_scene(get_tree().current_scene, PREVIEW_SCENE) == 0,
		"and pressing it again opens no window of its own")
	_check(editor.json_dialog.visible, "the dialog already up being the one that shows it")
	editor.json_dialog.hide()
	yield(get_tree(), "idle_frame")

	# Save: the document held in memory is written, under the module this window
	# read, and the mark goes down with it. What a place window still holds is
	# merged into the tree first, the way File > Save merges every window's typing.
	window = _show_place(editor, "space", {"region": 1, "location": 0, "space": 0})
	form = window.form
	_type(form, "Text", "The dock is quiet.")
	editor._on_save()
	yield(get_tree(), "idle_frame")
	_check(not modified_label.visible, "Save puts the modified mark down")
	_check(status_label.text.find("Saved Module_A") >= 0, "and says what was written")
	var written = _read_json(module_a)
	_check(written["regions"][1]["locations"][0]["spaces"][0]["text"] == "The dock is quiet.",
		"the file on disk holds what the window held")
	_check(str(written["module"]) == "Module_A" and str(written["version"]) == "module-schema-draft-1",
		"with the rest of the document as it was")
	_check(_typed(form, "Space") == "Dock_000", "and the form still on the place it was on")

	# A document the rules refuse is not written: the file is left as it is, and the
	# refusal is the game's own words for what is wrong.
	_close_places(editor)
	yield(get_tree(), "idle_frame")
	CurrentModule.open(module_b)
	editor.refresh()
	var before = _read_text(module_b)
	editor._on_save()
	yield(get_tree(), "idle_frame")
	_check(_read_text(module_b) == before, "a document with a choice that goes nowhere is not written")
	_check(status_label.text.find("Not saved:") >= 0, "and the bar says it was refused")
	_check(status_label.text.find("unknown space 'Ghost_000'") >= 0,
		"in the game's own words for the rule it breaks")
	var problems_list = editor.get_node("ProblemsDialog/List")
	editor.problems_button.emit_signal("pressed")
	_check(problems_list.text.find("unknown space 'Ghost_000'") >= 0,
		"with the whole list behind the button saying the same")
	editor.problems_dialog.hide()

	# What the save refuses is this section's own rules. A module whose items are
	# missing something the items schema wants - a container count that is not a
	# number, the shape of the gap module 004 used to have - still has its regions
	# written, and what the items side makes of it is shown beside the save rather
	# than turning the save away.
	CurrentModule.open(module_e)
	editor.refresh()
	window = _show_place(editor, "space", {"region": 0, "location": 0, "space": 0})
	form = window.form
	_type(form, "Text", "The dock is gapped.")
	editor._on_save()
	yield(get_tree(), "idle_frame")
	_check(status_label.text.find("Saved Module_E") >= 0,
		"a module whose items are not this editor's to refuse is still saved")
	_check(status_label.text.find("1 problem elsewhere in the document") >= 0,
		"with the bar saying how much it left standing")
	_check(_read_json(module_e)["regions"][0]["locations"][0]["spaces"][0]["text"]
		== "The dock is gapped.", "and its regions written")
	_check(_read_json(module_e)["items"]["item_definitions"][0]["id"] == "harbour_chest",
		"with the items section left as the file had it")
	_check(editor.problems_button.visible, "and a button for the one problem the bar is not carrying")
	editor.problems_button.emit_signal("pressed")
	_check(editor.get_node("ProblemsDialog/List").text.find("container.slots") >= 0,
		"which opens the items side's own words for it")
	_check(editor.get_node("ProblemsDialog/List").text.find(
		"items.item_definitions[0] (harbour_chest)") >= 0,
		"naming the record it is about by its tag")
	editor.problems_dialog.hide()

	# The file is put back the way the checks found it, so what follows reads the
	# module the fixtures made rather than the one this run edited.
	_close_places(editor)
	yield(get_tree(), "idle_frame")
	_write_json(module_a, _module())
	CurrentModule.open(module_a)
	editor.refresh()

	# The window it asked its panel for, at the size the type is drawn.
	_check(panel.rect_min_size == editor.MIN_SIZE, "the window keeps a minimum size")
	_check(panel.rect_size.x == editor.OPEN_SIZE.x, "and opens at the width the list wants")
	UiScale.set_scale(1.5)
	var wide_panel = PANEL.instance()
	host.add_child(wide_panel)
	var wide_editor = EDITOR.instance()
	wide_panel.add_child(wide_editor)
	yield(get_tree(), "idle_frame")
	# 1020 is what is left of the host once the window's own left quarter and the
	# frame's allowance are taken, so it is the room this window has, not 700 x 1.5.
	_check(wide_panel.rect_size.x == 1020.0, "and asks for as much as the window has to give for a larger type")
	_check(wide_panel.rect_size.x > panel.rect_size.x, "which is wider than it opens at")
	UiScale.set_scale(1.0)
	wide_panel.queue_free()
	yield(get_tree(), "idle_frame")

	# The list is a pane of the window rather than a page in it: the heading takes
	# the height it needs, the list takes what is left, and a taller window hands the
	# list that much more instead of leaving it at a floor of its own with the rest
	# below the fold.
	var header = editor.get_node("Master/RegionsHeader")
	var header_height = header.rect_size.y
	var held = places.rect_size.y
	_check(places.size_flags_vertical == Control.SIZE_EXPAND_FILL,
		"the list takes the height the heading above it leaves")
	panel.rect_size = Vector2(panel.rect_size.x, panel.rect_size.y + 160.0)
	yield(get_tree(), "idle_frame")
	_check(places.rect_size.y == held + 160.0,
		"and a taller window handing the list the whole of the extra height")
	_check(header.rect_size.y == header_height, "with the heading keeping the height it needs")

	# With no module, and with a file that cannot be read: the window says so in
	# place of a list of nothing.
	CurrentModule.close(false)
	editor.refresh()
	_check(empty_label.visible and _rows(places.get_root()).empty(),
		"with no module the list says there is nothing to read")
	_check(empty_label.text.find("No regions yet") >= 0, "and offers Add for a module that has no regions")
	_check(status_label.text.find("No module open") >= 0, "and the bar says where to open one")
	_check(editor.get_node("Master/RegionsHeader/Label").text == "Regions in file",
		"with the heading naming no module")
	_check(remove_button.disabled and edit_button.disabled and add_region_button.disabled,
		"and nothing on offer to change in a module that is not open")
	_check(_commit_refused(editor), "Save refuses a module that is not open")

	CurrentModule.open(bad)
	editor.refresh()
	_check(empty_label.visible and empty_label.text.find("could not be read") >= 0,
		"a module that cannot be read is named, not drawn as an empty one")
	_check(status_label.text.find("Not loaded:") >= 0, "and the refusal is the reader's own")

	# The app's row: the door a reader reaches this window by, so what it opens and
	# what it is called are checked here rather than nowhere. The row is the menu
	# across the top, not a button on the form.
	CurrentModule.open(module_a)
	var app_menu = MENU.instance()
	get_tree().root.add_child(app_menu)
	yield(get_tree(), "idle_frame")
	var view_items = app_menu.get_node("MenuBar/MenuRow/View").get_popup()
	_check(view_items.get_item_text(4) == "Regions", "the app's View menu offers Regions")
	_check(view_items.get_item_id(4) == app_menu.ACTION_VIEW_REGIONS,
		"which opens this window under its own title")
	view_items.emit_signal("id_pressed", app_menu.ACTION_VIEW_REGIONS)
	yield(get_tree(), "idle_frame")
	var launched = WindowOpener.find_scene(app_menu, EDITOR_SCENE)
	_check(launched != null and launched.window_title() == "Regions", "and pressing it opens the window")
	if launched != null:
		launched.queue_free()
	app_menu.queue_free()
	yield(get_tree(), "idle_frame")

	# Closing: the window walks away from nothing, so a clean one lets the panel go
	# and one holding edits asks first - the panel asks by either of its buttons.
	editor.refresh()
	_check(editor.confirm_close(), "a window with nothing unsaved lets the panel close")
	_check(not editor.close_dialog.visible, "without asking anything")
	_row(0).select(0)
	places.emit_signal("item_activated")
	yield(get_tree(), "idle_frame")
	window = _place_window(editor)
	form = window.form
	# Setting a field's text is not a keystroke, so the signal the author's typing
	# sends is sent here: the mark going up as they type is what stops the window
	# closing over a name that was typed and never committed.
	_type(form, "Region", "Renamed at the last moment")
	_check(modified_label.visible, "typing in a field marks the document modified before it is committed")
	_check(not editor.confirm_close(), "a window holding edits refuses to close")
	_check(editor.close_dialog.visible, "and asks whether to save them, discard them or stay")
	editor._on_close_action("save")
	yield(get_tree(), "idle_frame")
	_check(is_instance_valid(panel) == false, "Save and close writes them and takes the panel away")
	_check(_read_json(module_a)["regions"][0]["name"] == "Renamed at the last moment",
		"with what was typed in the file")

	print("--- %d failure(s) ---" % failures)
	if failures > 0:
		OS.exit_code = 1
	get_tree().quit()


# The rows of a tree item. Walked one by one rather than through
# TreeItem.get_children(): that call does not type-check against a declared Array
# return in 3.5, and the walk is what the module tree's own suite does.
func _rows(parent: TreeItem) -> Array:
	var rows = []
	if parent == null:
		return rows
	var row = parent.get_children()
	while row != null:
		rows.append(row)
		row = row.get_next()
	return rows


# A region's row. A commit that writes anything draws the rows again, which takes
# every TreeItem away with it, so a row is asked for where it is used rather than
# held across an edit - a row held from before the edit is a row of the list that
# was.
func _row(region: int):
	var regions = _rows(places.get_root())
	if region < 0 or region >= regions.size():
		return null
	return regions[region]


# The place window a row, a child's Open or an Add has just asked for.
func _place_window(editor: Node):
	var windows = editor._place_windows()
	return windows[windows.size() - 1] if not windows.empty() else null


# The place window wearing a title, asked for where a child's Open or a picker's
# Open has opened one beside another.
func _window_titled(editor: Node, title: String):
	for content in editor._place_windows():
		var window = content.get_parent()
		if window != null and window.window_title() == title:
			return content
	return null


func _count_scene_titled(editor: Node, title: String) -> int:
	var count = 0
	for content in editor._place_windows():
		var window = content.get_parent()
		if window != null and window.window_title() == title:
			count += 1
	return count


# A place's window opened the way every door opens it - the same static the list,
# a parent place's window and the module tree call - so a section of the checks
# that is about the form does not have to walk the doors first.
func _show_place(editor: Node, kind: String, at: Dictionary):
	var panel = PlaceEditor.open_place(editor._host(), editor.session, kind, at)
	if panel == null:
		return null
	for content in panel.get_children():
		if content.has_method("show_place"):
			return content
	return null


# Every place window the list has opened, taken away without asking: what a test
# does between sections that are about something else.
func _close_places(editor: Node) -> void:
	for content in editor._place_windows():
		if content.has_method("close_now"):
			content.close_now()


# The rows of a place window's child table, in order, in the column asked for:
# the first by default, the place's name; the second what it holds.
func _child_texts(form: Node, column := 0) -> Array:
	var texts = []
	var table = form.get("child_table")
	if table == null or table.get_root() == null:
		return texts
	var row = table.get_root().get_children()
	while row != null:
		texts.append(row.get_text(column))
		row = row.get_next()
	return texts


# One row of that table, picked and opened the way a doubled click or Enter
# opens it.
func _open_child(form: Node, index: int) -> void:
	var row = _child_row(form, index)
	if row != null:
		row.select(0)
		form.child_table.emit_signal("item_activated")


# One row picked and taken away by the table's Remove, which works on the picked
# row the way the Regions window's Remove works on the picked region.
func _remove_child(form: Node, index: int) -> void:
	var row = _child_row(form, index)
	if row != null:
		row.select(0)
		form.child_remove_button.emit_signal("pressed")


func _child_row(form: Node, index: int):
	var table = form.get("child_table")
	if table == null or table.get_root() == null:
		return null
	var row = table.get_root().get_children()
	var at = 0
	while row != null:
		if at == index:
			return row
		at += 1
		row = row.get_next()
	return null


# The form rows whose first child is the field's own label: the ones that hold a
# value rather than a widget to type in. Those are read by _widget.
func _fields(form: Node) -> Dictionary:
	var fields = {}
	for row in form.get_children():
		if not (row is HBoxContainer):
			continue
		var children = row.get_children()
		if children.size() < 2 or not (children[0] is Label):
			continue
		var value = children[children.size() - 1]
		if value is Label:
			fields[children[0].text] = value.text
	return fields


# The rows indented under a heading, in order.
func _indents(form: Node) -> Array:
	var texts = []
	for row in form.get_children():
		if not (row is HBoxContainer):
			continue
		var children = row.get_children()
		if children.size() < 2 or children[0] is Label:
			continue
		var value = children[children.size() - 1]
		if value is Label:
			texts.append(value.text)
	return texts


# The widget a field row holds, by the field's own name.
func _widget(form: Node, name: String):
	for row in form.get_children():
		if row is HBoxContainer:
			var children = row.get_children()
			if children.size() >= 2 and children[0] is Label and children[0].text == name:
				return children[1]
		# A space's actions are a repeater, so a row of one sits inside a block of
		# its own rather than among the form's own rows: the walk goes down through
		# what it is given rather than only over its children.
		var found = _widget(row, name)
		if found != null:
			return found
	return null


func _typed(form: Node, name: String) -> String:
	var widget = _widget(form, name)
	if widget == null:
		return ""
	var text = widget.get("text")
	return "" if text == null else str(text)


# The choices the form offers, as "what it says -> where it goes", in the order a
# player is offered them.
func _choices(form: Node) -> Array:
	var parts = []
	for row in form.choice_rows:
		parts.append("%s -> %s" % [row["label"].text, row["goto"]])
	return parts


# A choice's destination, picked the way its own menu picks one.
func _pick_destination(choice: Dictionary, id: String) -> void:
	var popup = choice["destination"].get_popup()
	for index in range(popup.get_item_count()):
		var value = popup.get_item_metadata(index)
		var named = str(value.get("id", "")) if typeof(value) == TYPE_DICTIONARY else str(value)
		if named == id:
			popup.emit_signal("id_pressed", index)
			return


# A button by the text it carries: the rows of a form nest, so the walk goes down
# through them rather than only over the form's own children. The cast is what 3.5
# asks for - what a node walk hands back is a Node whatever the check beside it says.
func _button(node: Node, text: String) -> Button:
	for child in node.get_children():
		if child is Button and child.text == text:
			return child as Button
		var found = _button(child, text)
		if found != null:
			return found
	return null


# Typing into a field the way a hand does: setting a widget's text from code says
# nothing to the form, so the signal the author's keystroke sends is sent too.
func _type(form: Node, name: String, text: String) -> void:
	var widget = _widget(form, name)
	if widget == null:
		return
	widget.text = text
	widget.emit_signal("text_changed", text)


func _commit_refused(editor: Node) -> bool:
	editor._on_save()
	return editor.get_node("StatusBar/CommitRow/StatusLabel").text.find("no module is open") >= 0


func _count_scene(host: Node, scene_path: String) -> int:
	return WindowOpener.all_scenes(host, scene_path).size()


# ============================================================
# The fixtures
# ============================================================

# The module the checks are made on: two regions, three locations, five spaces -
# one of them the start, one of them a space nothing leads to, one ChangeLocation
# that lands on a space in another location, and one choice that leaves its
# location. The choice is the way between locations, and the ChangeLocation is
# the hand-written way of travelling, so the document has no warnings and
# everything about it is sound.
func _module() -> Dictionary:
	return {
		"version": "module-schema-draft-1",
		"module": "Module_A",
		"system": "OPEND6",
		"_notes": [],
		"regions": [
			{"name": "Realm", "description": "A sea", "locations": [
				{"name": "Island", "description": "", "spaces": [
					_space("Boat_000", "The game has begun.",
						[{"label": "Look around", "goto": "Boat_001"}], true),
					_space("Boat_001", "The boat rocks.", [
						{"label": "Back", "goto": "Boat_000"},
						{"label": "Cross the sea", "goto": "Sea_000"},
					]),
					_space("Boat_orphan", "Nobody comes here.", []),
				]},
				{"name": "Sea", "description": "", "spaces": [
					{"id": "Sea_000", "actions": [{"action": "ChangeLocation",
						"action_params": ["Harbour", "Dock", "Dock_000"]}], "text": "", "options": []},
				]},
			]},
			{"name": "Harbour", "description": "", "locations": [
				{"name": "Dock", "description": "", "spaces": [_space("Dock_000", "", [])]}]},
		],
		"items": {"item_definitions": []},
		"creatures": {"creature_definitions": []},
	}


# The same module with one choice naming a space that is not in it: the one
# reference the validator refuses and the window still has to draw.
func _unsound() -> Dictionary:
	var doc = _module()
	doc["regions"][1]["locations"][0]["spaces"][0]["options"] = [
		{"label": "Sail back", "goto": "Ghost_000"}]
	return doc


# The same module with nothing flagged as the start.
func _no_start() -> Dictionary:
	var doc = _module()
	doc["regions"][0]["locations"][0]["spaces"][0].erase("start")
	return doc


# The same module with an action the toolset's list does not carry, which the form
# has to keep as the file writes it.
func _odd_action() -> Dictionary:
	var doc = _module()
	doc["regions"][0]["locations"][0]["spaces"][0]["actions"][0]["action"] = "TeleportAction"
	return doc


# The same module whose items section the items schema refuses: one definition
# carries a container count that is not a number - the items side's own to refuse,
# and not something this editor owns. The regions of it are sound, so this is the
# document a save has to write while saying what the section it does not own is
# missing.
func _gapped() -> Dictionary:
	var doc = _module()
	doc["items"]["item_definitions"].append({"id": "harbour_chest",
		"name": {"default": "Chest"}, "aspects": {"container": {"slots": "four"}}})
	return doc


func _space(id: String, text: String, options: Array, start := false) -> Dictionary:
	var space = {"id": id, "actions": [{"action": "ShowText", "action_params": []}],
		"text": text, "options": options}
	if start:
		space["start"] = true
	return space


func _write_json(path: String, doc: Dictionary) -> void:
	_write_text(path, JSON.print(doc, "  "))


func _write_text(path: String, text: String) -> void:
	var file = File.new()
	file.open(path, File.WRITE)
	file.store_string(text)
	file.close()


func _read_text(path: String) -> String:
	var file = File.new()
	if file.open(path, File.READ) != OK:
		return ""
	var text = file.get_as_text()
	file.close()
	return text


func _read_json(path: String) -> Dictionary:
	var parsed = JSON.parse(_read_text(path))
	return parsed.result if parsed.error == OK else {}


func _json(value) -> String:
	return JSON.print(value)


func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  " + label)
	else:
		failures += 1
		print("FAIL  " + label)
