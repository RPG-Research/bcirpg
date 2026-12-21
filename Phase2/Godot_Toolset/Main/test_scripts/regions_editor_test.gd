#REGIONS EDITOR TEST:
#	Checks the window that reads and edits the current module's regions: the place
#	tree with its counts and its two marks, the form that follows the selection - a
#	region, a location or a space - the summary of what the document's rules say,
#	the read-only JSON view, Reload, the launcher button, how the tree and the form
#	share the height of the window, and the two states with no module or a file
#	that could not be read.
#	The editing half is driven the way a hand drives it - a field is typed into and
#	the selection moved on, which is what commits it - and every check reads either
#	the document the window holds or the file it wrote, so what is checked is the
#	edit and not the widget.
#	Run: godot3 --no-window --path Main res://test_scripts/regions_editor_test.tscn

extends Node

const EDITOR = preload("res://screens/regions_editor/regions_editor.tscn")
const PANEL = preload("res://user_interface/PersistentWindow.tscn")
const MENU = preload("res://screens/main_menu.tscn")
const WindowOpener = preload("res://user_interface/window_opener.gd")

const EDITOR_SCENE := "res://screens/regions_editor/regions_editor.tscn"
const PREVIEW_SCENE := "res://screens/wizards/item_creation/json_preview.tscn"

var failures = 0
var home = ""
# The tree the window draws its places in, kept where the row lookups can reach it
# as well as the checks.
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

	places = editor.places
	var form = editor.form
	var notice = editor.notice
	var summary = editor.summary_value
	var status_label = editor.get_node("StatusBar/CommitRow/StatusLabel")
	var modified_label = editor.get_node("StatusBar/CommitRow/ModifiedLabel")
	var add_region_button = editor.get_node("Master/Rows/Body/PlacesPane/PlaceButtons/AddRegionButton")
	var remove_button = editor.get_node("Master/Rows/Body/PlacesPane/PlaceButtons/RemoveButton")

	# The module it read, the summary of it, and the tree of places.
	_check(editor.module_value.text == "Module_A", "the window names the module it read")
	_check(not notice.visible and places.visible and form.visible,
		"and shows the places rather than a status line")
	_check(places.hide_root, "the place tree hides its root, since the row above names the module")
	var counted = "2 regions, 3 locations, 5 spaces, starts at Boat_000, 1 warning, 1 space nothing reaches"
	_check(summary.text == counted, "the summary counts the document and what the rules have to say about it")
	if summary.text != counted:
		print("   expected: ", counted)
		print("   summary:  ", summary.text)

	var regions = _rows(places.get_root())
	_check(regions.size() == 2, "the two regions are the tree's top rows")
	_check(regions[0].get_text(0) == "Realm (2 locations)", "a region says how many locations it holds")
	_check(regions[1].get_text(0) == "Harbour (1 location)", "and says it in the singular for one")
	var locations = _rows(regions[0])
	_check(locations.size() == 2 and locations[1].get_text(0) == "Sea (1 space)",
		"a location says how many spaces are in it")
	var spaces = _rows(locations[0])
	_check(spaces.size() == 3, "the spaces hang under their location")
	_check(spaces[0].get_text(0) == "Boat_000 (start)", "the space the module starts at says so")
	_check(spaces[1].get_text(0) == "Boat_001", "a space with nothing to mark is its bare id")
	_check(spaces[2].get_text(0) == "Boat_orphan (nothing reaches it)",
		"and a space no walk arrives at says that")

	# The form follows the selection, and says what to pick before there is one.
	_check(form.get_child_count() == 1 and form.get_child(0).get("text") == form.NO_SELECTION_TEXT,
		"with no row picked the form says what to pick")

	spaces[0].select(0)
	editor._on_place_selected()
	_check(_typed(form, "Space") == "Boat_000", "picking a space shows the id references name it by")
	_check(_typed(form, "Action") == "ShowText", "and the action it runs")
	_check(_typed(form, "Parameters") == "", "and says nothing where it was given no parameters")
	_check(_widget(form, "Start").pressed, "and that the module starts here")
	_check(_typed(form, "Choices") == "1", "and how many choices it offers")
	_check(_fields(form)["Points here"] == "1", "and how many choices lead to it")
	_check(not _fields(form).has("Reachableness"),
		"and says nothing about reaching a space the walk arrives at")
	_check(_choices(form) == ["Look around -> Boat_001"], "the choices it offers, in the order it offers them")
	_check(_indents(form) == ["Boat_001: Back"], "then, indented, the choices that lead here")
	_check(_widget(form, "Text").text == "The game has begun.", "the prose a player reads is shown in full")
	_check(_widget(form, "Text").wrap_enabled,
		"in a box that wraps rather than a field one line tall")

	spaces[1].select(0)
	editor._on_place_selected()
	_check(not _widget(form, "Start").pressed, "a space that is not the start says so rather than staying silent")
	_check(_typed(form, "Choices") == "2" and _fields(form)["Points here"] == "1",
		"a space offering two choices says two")
	_check(_choices(form) == ["Back -> Boat_000", "Cross the sea -> Sea_000"],
		"and its choices are rows saying what they say and where they go")
	_check(_indents(form) == ["Boat_000: Look around"], "with what leads here under its own heading")

	spaces[2].select(0)
	editor._on_place_selected()
	_check(_typed(form, "Choices") == "none" and _fields(form)["Points here"] == "nothing",
		"a space nothing leads to and nothing leads from says both")
	_check(_fields(form)["Reachableness"] == "nothing reaches it",
		"and says on the space itself that no walk from the start arrives")
	_check(_choices(form).empty() and _indents(form).empty(), "with no rows under either heading")

	var sea = _rows(locations[1])[0]
	sea.select(0)
	editor._on_place_selected()
	_check(_typed(form, "Action") == "ChangeLocation",
		"a space that moves the player names the action that moves them")
	var shown_params = "Harbour\nDock\nDock_000"
	_check(_typed(form, "Parameters") == shown_params,
		"and shows what the action was given, one parameter to a line, in the order it reads them")
	if _typed(form, "Parameters") != shown_params:
		print("   parameters shown as: ", _typed(form, "Parameters"))

	regions[0].select(0)
	editor._on_place_selected()
	_check(_typed(form, "Region") == "Realm", "picking a region shows its name")
	_check(_fields(form)["Description"] == "A sea", "and what it says about itself")
	_check(_fields(form)["Locations"] == "2" and _fields(form)["Spaces"] == "4",
		"and how much is under it")

	locations[0].select(0)
	editor._on_place_selected()
	_check(_typed(form, "Location") == "Island" and _fields(form)["Region"] == "Realm",
		"picking a location says where it sits")
	_check(_fields(form)["Spaces"] == "3", "and how many spaces are in it")
	_check(_fields(form)["Description"] == "(none)", "and says so where the document says nothing")

	# A document that breaks a rule is still drawn, with the rule counted above and
	# the choice marked where it is: a window that reads has no business refusing a
	# file it can show, and the refusal belongs where it is written.
	CurrentModule.open(module_b)
	editor.refresh()
	_check(editor.module_value.text == "Module_B", "Reload reads the module that is current now")
	_check(places.visible and summary.text.find("1 problem") >= 0,
		"a document that breaks a rule is counted as one and still drawn")
	_check(summary.text.find("no problems") < 0, "and does not read as a sound one")
	var dock = _rows(_rows(_rows(places.get_root())[1])[0])[0]
	dock.select(0)
	editor._on_place_selected()
	_check(form.choice_rows.size() == 1 and form.choice_rows[0]["destination"].text == "Ghost_000",
		"a choice that goes nowhere keeps the id it names")
	_check(form.choice_rows[0]["mark"].visible, "and says beside it that it goes nowhere")

	# A module that flags no start: the rule is reported, and the walk has nowhere
	# to begin, so nothing is called unreachable either.
	CurrentModule.open(module_c)
	editor.refresh()
	_check(summary.text.find("no start") >= 0, "a module that flags no start says so")
	_check(summary.text.find("nothing reaches") < 0,
		"with nothing counted as unreachable when there is no start to walk from")

	# ============================================================
	# Editing
	# ============================================================
	CurrentModule.open(module_a)
	editor.refresh()
	var save_button = editor.get_node("StatusBar/CommitRow/SaveButton")
	var close_button = editor.get_node("StatusBar/CommitRow/CloseButton")
	_check(save_button.text == "Save" and close_button.text == "Close",
		"the window commits from a bar under the panes")
	_check(not modified_label.visible, "which says nothing is modified before anything is")
	_check(not add_region_button.disabled and remove_button.disabled,
		"and offers to add a region with nothing, since a region needs no row to sit under")

	# A region's name is the field the form writes. What is typed is held until the
	# selection moves - the same moment the items wizard commits its form - and the
	# commit is what renames the place in the document.
	regions = _rows(places.get_root())
	regions[0].select(0)
	editor._on_place_selected()
	_widget(form, "Region").text = "Old Realm"
	locations = _rows(regions[0])
	locations[1].select(0)
	editor._on_place_selected()
	_check(editor.doc["regions"][0]["name"] == "Old Realm",
		"typing a new name and moving on renames the region in the document")
	_check(_rows(places.get_root())[0].get_text(0) == "Old Realm (2 locations)",
		"and the row it was drawn on reads the new name")
	_check(modified_label.visible, "the bar says the edit is held in memory")
	_check(status_label.text.find("Renamed to Old Realm") >= 0, "and says what was renamed")

	# A row is picked in the app through the tree's own signal, and Godot 3.5 refuses
	# to rebuild a tree from inside that signal: `Tree::clear` and `create_item` do
	# nothing while it is emitting, so a redraw there would leave the rows reading the
	# place they read before with no say so. The editor hands the work to the end of
	# the frame, and these two checks are what that looks like: nothing yet, then
	# everything - the row drawn again is what would have been silently missed.
	_row(1).select(0)
	editor._on_place_selected()
	_widget(form, "Region").text = "Named by a click"
	_row(1).select(0)
	places.emit_signal("item_selected")
	_check(editor.doc["regions"][1]["name"] == "Harbour",
		"a row picked through the tree's own signal is not committed inside it")
	if editor.doc["regions"][1]["name"] != "Harbour":
		print("   the harbour is called: ", editor.doc["regions"][1]["name"])
	yield(get_tree(), "idle_frame")
	_check(editor.doc["regions"][1]["name"] == "Named by a click", "but at the end of the frame")
	_check(_row(1).get_text(0) == "Named by a click (1 location)",
		"with the tree drawn again by then, so its row reads the new name")

	# A space is named by its id, and the id is what every choice writes, so a
	# rename follows through to the choices that name it and to the ChangeLocation
	# that lands on it.
	_row(0, 0, 0).select(0)
	editor._on_place_selected()
	_widget(form, "Space").text = "Boat_000_new"
	_row(0, 0, 1).select(0)
	editor._on_place_selected()
	_check(editor.doc["regions"][0]["locations"][0]["spaces"][0]["id"] == "Boat_000_new",
		"typing a new id renames the space")
	_check(editor.doc["regions"][0]["locations"][0]["spaces"][1]["options"][0]["goto"] == "Boat_000_new",
		"and the choice that named it names it still")
	_check(_row(0, 0, 0).get_text(0) == "Boat_000_new (start)",
		"with the row reading the new id, and the start flag it still carries")
	_check(_choices(form)[0] == "Back -> Boat_000_new", "and the form's own row for that choice saying so")

	# The rest of a space's fields: the prose, the action, what the action is given,
	# and the flag that says the module begins here.
	var second = _row(0, 0, 1)
	second.select(0)
	editor._on_place_selected()
	_widget(form, "Text").text = "The boat rocks, and the sea is wide."
	_widget(form, "Parameters").text = "Harbour\nDock"
	_widget(form, "Start").pressed = true
	_row(0, 0, 2).select(0)
	editor._on_place_selected()
	var edited_space = editor.doc["regions"][0]["locations"][0]["spaces"][1]
	_check(edited_space["text"] == "The boat rocks, and the sea is wide.",
		"prose typed in the box is the space's text")
	_check(edited_space["action_params"] == ["Harbour", "Dock"],
		"a parameter to a line is the list the document holds")
	_check(edited_space.has("start") and editor.doc["regions"][0]["locations"][0]["spaces"][0].has("start") == false,
		"and flagging a space as the start unflagged the one that had it")
	_check(summary.text.find("starts at Boat_001") >= 0, "which the summary reads")
	_check(_row(0, 0, 0).get_text(0) == "Boat_000_new",
		"and the tree stops marking the space that is no longer the start")

	# The choices: a row is added, a destination is picked, a row is taken out, and
	# the whole list goes to the document at once when the selection moves.
	second = _row(0, 0, 1)
	second.select(0)
	editor._on_place_selected()
	_check(_choices(form).size() == 2, "the space offers the two choices the document holds")
	_button(form, "Add choice").emit_signal("pressed")
	_check(_choices(form).size() == 3 and form.choice_rows[2]["destination"].text == "(no destination)",
		"Add choice adds a row with nothing said and no destination")
	_check(form.choice_rows[2]["mark"].visible == false, "which is not marked as going nowhere")
	form.choice_rows[2]["label"].text = "Row the boat"
	_pick_destination(form.choice_rows[2], "Boat_orphan")
	form.choice_rows[0]["label"].text = "Back to the beginning"
	_button(form.choice_rows[1]["line"], "Remove").emit_signal("pressed")
	_check(_choices(form) == ["Back to the beginning -> Boat_000_new", "Row the boat -> Boat_orphan"],
		"and a row taken out leaves the list with the rows that are left")
	_row(0, 0, 2).select(0)
	editor._on_place_selected()
	_check(_json(editor.doc["regions"][0]["locations"][0]["spaces"][1]["options"]) ==
		_json([{"label": "Back to the beginning", "goto": "Boat_000_new"},
			{"label": "Row the boat", "goto": "Boat_orphan"}]),
		"which is what the document is given when the selection moves on")

	# Adding a place: a name has to exist before a row can, so the window makes one
	# and moves the selection to it, which is where the name it keeps is typed.
	add_region_button.emit_signal("pressed")
	_check(editor.doc["regions"].size() == 3, "Add region adds a region to the document")
	_check(_row(2).get_text(0) == "New region (0 locations)",
		"with a row of its own saying it holds nothing")
	_check(str(editor.doc["regions"][2]["name"]) == "New region", "under a name the document can load")
	_check(_typed(form, "Region") == "New region", "and the form on the row it made, asking to be typed in")
	_check(status_label.text.find("give it a name") >= 0, "with the bar saying what to do next")
	add_region_button.emit_signal("pressed")
	_check(str(editor.doc["regions"][3]["name"]) == "New region 2",
		"a second region is named something the first is not")
	_check(str(editor.doc["regions"][2]["name"]) == "New region", "with the first keeping the name it was given")
	_widget(form, "Region").text = "Deep"
	_row(3).select(0)
	editor._on_place_selected()
	_check(str(editor.doc["regions"][3]["name"]) == "Deep",
		"and typing a name over the one it made is the rename that keeps it")
	_check(_row(3).get_text(0) == "Deep (0 locations)", "which the row it was drawn on reads")

	_button_named(editor, "AddLocationButton").emit_signal("pressed")
	_check(editor.doc["regions"][3]["locations"].size() == 1,
		"Add location adds a location to the region the selected row is in")
	_check(_row(3, 0).get_text(0) == "New location (0 spaces)", "and the selection moves to it")
	_button_named(editor, "AddSpaceButton").emit_signal("pressed")
	_check(editor.doc["regions"][3]["locations"][0]["spaces"].size() == 1,
		"Add space adds a space to the location the selected row is in")
	var made = editor.doc["regions"][3]["locations"][0]["spaces"][0]
	_check(str(made["id"]) == "New_space" and str(made["action"]) == "ShowText" and made["options"].empty(),
		"a space the toolset made is one the game can load: an id, an action and nothing else")
	_check(summary.text.find("4 regions") >= 0 and summary.text.find("4 locations") >= 0,
		"and the summary counts what the document now holds")

	# Removing: what nothing points at goes, and what something points at is refused
	# with the reference named - the one thing a tree row cannot show.
	_row(3, 0, 0).select(0)
	editor._on_place_selected()
	remove_button.emit_signal("pressed")
	_check(editor.doc["regions"][3]["locations"][0]["spaces"].empty(), "the selected place is removed")
	_check(status_label.text.find("Removed New_space") >= 0, "and the bar says what went")
	_check(editor.doc["regions"][3]["locations"].size() == 1, "with nothing else following it")

	# The choices the space offered were rewritten above, and the one that led to the
	# sea went with them, so the harbour's space has no way in and its row says so.
	var dock_row = _row(1, 0, 0)
	var dock_text = "" if dock_row == null else str(dock_row.get_text(0))
	_check(dock_text.find("Dock_000") == 0, "the harbour's space is there to be picked")
	if dock_text.find("Dock_000") != 0:
		print("   the harbour's row reads: ", dock_text)
	dock_row.select(0)
	editor._on_place_selected()
	remove_button.emit_signal("pressed")
	_check(not editor.doc["regions"][1]["locations"][0]["spaces"].empty(),
		"a space a ChangeLocation lands on is not removed")
	_check(status_label.text.find("names the space 'Dock_000'") >= 0,
		"and the refusal names the reference that stops it")

	# An action the toolset's list does not carry is kept as the file writes it: a
	# module may be written ahead of the engine, and the picker is not the schema.
	CurrentModule.open(module_d)
	editor.refresh()
	_row(0, 0, 0).select(0)
	editor._on_place_selected()
	_check(_typed(form, "Action") == "TeleportAction", "an action the list does not carry is shown as it is")
	_row(0, 0, 1).select(0)
	editor._on_place_selected()
	_check(str(editor.doc["regions"][0]["locations"][0]["spaces"][0]["action"]) == "TeleportAction",
		"and moving off the row leaves it as the file wrote it")
	_check(not modified_label.visible,
		"with the whole form written back unchanged, since the author typed nothing")

	# The JSON view: the document as a save would write it, in this window's own
	# dialog - the same read-only view the items wizard opens, exclusive here, so the
	# places and the form are not edited while the document is being read. A second
	# press is the same dialog again rather than a second one.
	CurrentModule.open(module_a)
	editor.refresh()
	var json_button = editor.get_node("Master/Rows/ModuleRow/ViewJSONButton")
	json_button.emit_signal("pressed")
	yield(get_tree(), "idle_frame")
	_check(editor.json_dialog.visible, "Show JSON shows the document")
	_check(bool(editor.json_dialog.get("popup_exclusive")),
		"in a dialog that takes the input, so nothing behind it is edited while it is read")
	_check(editor.json_dialog.window_title == "Module - current JSON", "which says what it shows")
	var preview = editor.get_node("JsonDialog/Preview")
	var preview_text = preview.get_node("Text")
	_check(preview_text.readonly, "holding the document as read-only text")
	_check(preview_text.text.find("\"Boat_000\"") >= 0, "with the module's own places in it")
	var printed = JSON.parse(preview_text.text)
	_check(printed.error == OK and printed.result["regions"].size() == 2,
		"and the whole document as JSON, which parses back")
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
	var window_edge = PANEL.instance()
	var window_style = window_edge.get_node("Edge").get_stylebox("panel")
	_check(not edge_style.draw_center and edge_style.border_width_left == window_style.border_width_left
		and edge_style.border_width_top == window_style.border_width_top
		and edge_style.border_width_right == window_style.border_width_right
		and edge_style.border_width_bottom == window_style.border_width_bottom,
		"which is a line rather than a panel, one pixel on every side")
	_check(edge_style.border_color == window_style.border_color,
		"in the same colour the app's windows draw it in")
	window_edge.free()
	# Dragged out, the window takes its line and its text with it. The line is drawn
	# from the dialog's own rect through the panel the dialog places, so a new size
	# needs no refitting - which is what makes the corner behave like a window's.
	var first_size = editor.json_dialog.rect_size
	editor.json_dialog.rect_size = first_size + Vector2(100.0, 0.0)
	yield(get_tree(), "idle_frame")
	var drawn_again = Rect2(edge.rect_position - Vector2(edge_style.expand_margin_left, edge_style.expand_margin_top),
		edge.rect_size + Vector2(edge_style.expand_margin_left + edge_style.expand_margin_right,
			edge_style.expand_margin_top + edge_style.expand_margin_bottom))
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
	# read, and the mark goes down with it.
	_row(1, 0, 0).select(0)
	editor._on_place_selected()
	_widget(form, "Text").text = "The dock is quiet."
	save_button.emit_signal("pressed")
	yield(get_tree(), "idle_frame")
	_check(not modified_label.visible, "Save puts the modified mark down")
	_check(status_label.text.find("Saved Module_A") >= 0, "and says what was written")
	var written = _read_json(module_a)
	_check(written["regions"][1]["locations"][0]["spaces"][0]["text"] == "The dock is quiet.",
		"the file on disk holds what the form said")
	_check(str(written["module"]) == "Module_A" and str(written["version"]) == "module-schema-draft-1",
		"with the rest of the document as it was")
	_check(_typed(form, "Space") == "Dock_000", "and the form still on the place it was on")

	# A document the rules refuse is not written: the file is left as it is, and the
	# refusal is the game's own words for what is wrong.
	CurrentModule.open(module_b)
	editor.refresh()
	var before = _read_text(module_b)
	save_button.emit_signal("pressed")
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
	# missing something the items schema wants - module 004's shape, a container
	# with no slot count - still has its regions written, and what the items side
	# makes of it is shown beside the save rather than turning the save away.
	CurrentModule.open(module_e)
	editor.refresh()
	_row(0, 0, 0).select(0)
	editor._on_place_selected()
	_widget(form, "Text").text = "The dock is gapped."
	save_button.emit_signal("pressed")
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
	editor.problems_dialog.hide()

	# The file is put back the way the checks found it, so what follows reads the
	# module the fixtures made rather than the one this run edited.
	_write_json(module_a, _module())
	CurrentModule.open(module_a)
	editor.refresh()

	# The window it asked its panel for, at the size the type is drawn.
	_check(panel.rect_min_size == editor.MIN_SIZE, "the window keeps a minimum size")
	_check(panel.rect_size.x == editor.OPEN_SIZE.x, "and opens at the width the places and the form want")
	UiScale.set_scale(1.5)
	var wide_panel = PANEL.instance()
	host.add_child(wide_panel)
	var wide_editor = EDITOR.instance()
	wide_panel.add_child(wide_editor)
	yield(get_tree(), "idle_frame")
	_check(wide_panel.rect_size.x == 1020.0, "and asks for as much as the window has to give for a larger type")
	_check(wide_panel.rect_size.x > panel.rect_size.x, "which is wider than it opens at")
	UiScale.set_scale(1.0)
	wide_panel.queue_free()
	yield(get_tree(), "idle_frame")

	# The place tree is a pane of the window rather than a page in it: the pane takes
	# the height the rows above it leave, the tree takes what the buttons above it
	# leave, and a taller window hands the tree that much more instead of leaving it
	# at a floor of its own with the rest below the fold.
	var body = editor.get_node("Master/Rows/Body")
	var places_pane = editor.get_node("Master/Rows/Body/PlacesPane")
	var place_buttons = editor.get_node("Master/Rows/Body/PlacesPane/PlaceButtons")
	var header = editor.get_node("Master/Rows/ModuleRow")
	var header_height = header.rect_size.y
	var held = places.rect_size.y
	_check(places_pane.rect_size.y == body.rect_size.y,
		"the pane of places fills the body it shares with the form")
	_check(held == places_pane.rect_size.y - place_buttons.rect_size.y - 4.0,
		"with the tree taking the height the buttons above it leave")
	if held != places_pane.rect_size.y - place_buttons.rect_size.y - 4.0:
		print("   tree: ", held, "  pane: ", places_pane.rect_size.y, "  buttons: ", place_buttons.rect_size.y)
	panel.rect_size = Vector2(panel.rect_size.x, panel.rect_size.y + 160.0)
	yield(get_tree(), "idle_frame")
	_check(places.rect_size.y == held + 160.0,
		"and a taller window handing the tree the whole of the extra height")
	_check(header.rect_size.y == header_height, "with the rows above the body keeping the height they need")

	# With no module, and with a file that cannot be read: the window says so in
	# place of a tree of nothing, and the form goes with it.
	CurrentModule.close(false)
	editor.refresh()
	_check(notice.visible and not places.visible and not form.visible, "with no module the window steps aside")
	_check(notice.text.find("No module is open") >= 0, "and says so")
	_check(notice.text.find("File > Open module...") >= 0, "and where to open one")
	_check(editor.module_value.text == "(no module)", "with the module row saying there is none")
	_check(remove_button.disabled and add_region_button.disabled,
		"and nothing on offer to change in a module that is not open")
	_check(_commit_refused(editor, save_button), "Save refuses a module that is not open")

	CurrentModule.open(bad)
	editor.refresh()
	_check(notice.visible and notice.text.find("Bad.json") >= 0,
		"a module that cannot be read is named, not drawn as an empty one")
	_check(notice.text.find("Could not read") >= 0, "and the refusal is the reader's own")

	# The launcher: the only way a reader reaches this window, so what it opens and
	# what it is called are checked here rather than nowhere.
	CurrentModule.open(module_a)
	var app_menu = MENU.instance()
	get_tree().root.add_child(app_menu)
	yield(get_tree(), "idle_frame")
	var button = app_menu.get_node_or_null("VBoxContainer/ButtonRegions")
	_check(button != null, "the app's launcher carries a Regions button")
	_check(button != null and button.scene_path == EDITOR_SCENE and button.window_title == "Regions",
		"which opens this window under its own title")
	if button != null:
		button.emit_signal("button_up")
		yield(get_tree(), "idle_frame")
		var launched = WindowOpener.find_scene(app_menu.get_tree().current_scene, EDITOR_SCENE)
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
	editor._on_place_selected()
	var name_box = _widget(form, "Region")
	name_box.text = "Renamed at the last moment"
	# Setting a field's text is not a keystroke, so the signal the author's typing
	# sends is sent here: the mark going up as they type is what stops the window
	# closing over a name that was typed and never committed.
	name_box.emit_signal("text_changed", name_box.text)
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


# A row of the place tree by address: a region, or a location or a space under it.
# A commit that writes anything draws the rows again, which takes every TreeItem
# away with it, so a row is asked for where it is used rather than held across an
# edit - a row held from before the edit is a row of the tree that was.
func _row(region: int, location := -1, space := -1):
	var regions = _rows(places.get_root())
	if region < 0 or region >= regions.size():
		return null
	var found = regions[region]
	if location < 0:
		return found
	var locations = _rows(found)
	if location >= locations.size():
		return null
	found = locations[location]
	if space < 0:
		return found
	var spaces = _rows(found)
	if space >= spaces.size():
		return null
	return spaces[space]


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
		if not (row is HBoxContainer):
			continue
		var children = row.get_children()
		if children.size() < 2 or not (children[0] is Label) or children[0].text != name:
			continue
		return children[1]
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
		if str(popup.get_item_metadata(index)) == id:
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


func _button_named(editor: Node, name: String) -> Button:
	return editor.get_node("Master/Rows/Body/PlacesPane/PlaceButtons/" + name) as Button


func _commit_refused(editor: Node, save_button: Button) -> bool:
	save_button.emit_signal("pressed")
	return editor.get_node("StatusBar/CommitRow/StatusLabel").text.find("no module is open") >= 0


func _count_scene(host: Node, scene_path: String) -> int:
	var count = 0
	for child in host.get_children():
		if not (child is Control):
			continue
		for content in child.get_children():
			if content.get_filename() == scene_path:
				count += 1
	return count


# ============================================================
# The fixtures
# ============================================================

# The module the checks are made on: two regions, three locations, five spaces -
# one of them the start, one of them a space nothing leads to, one ChangeLocation
# that lands on a space in another location, and one choice that leaves its
# location. That last one is what the schema wishes against and the game plays
# anyway, so the document has exactly one warning, and everything else about it is
# sound.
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
					{"id": "Sea_000", "action": "ChangeLocation",
						"action_params": ["Harbour", "Dock", "Dock_000"], "text": "", "options": []},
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
	doc["regions"][0]["locations"][0]["spaces"][0]["action"] = "TeleportAction"
	return doc


# The same module whose items section the items schema refuses: one definition
# carries a container with no slot count, which is the shape of module 004's own
# gap. The regions of it are sound, so this is the document a save has to write
# while saying what the section it does not own is missing.
func _gapped() -> Dictionary:
	var doc = _module()
	doc["items"]["item_definitions"].append({"id": "harbour_chest",
		"name": {"default": "Chest"}, "aspects": {"container": {}}})
	return doc


func _space(id: String, text: String, options: Array, start := false) -> Dictionary:
	var space = {"id": id, "action": "ShowText", "action_params": [], "text": text,
		"options": options}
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
