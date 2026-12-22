#ITEM CREATION WIZARD TEST:
#	The window that lists a module's items: the door a row opens into the item's
#	own window, Edit, Add and Remove, Save, the JSON view, the list's sizing under
#	the theme, the close guard, and the current module it reads.
#	An item's fields are not drawn in this window - the form is the item's own
#	window's now, and what its fields do is checked by item_description_test - so
#	this suite is about the window being the list and nothing else, and about add,
#	edit and remove going through the window the record belongs to.
#	Run: godot3 --no-window --path Main res://test_scripts/wizard_test.tscn

extends Node

const ItemDocument = preload("res://middleware/items/ItemDocument.gd")
const WIZARD = preload("res://screens/wizards/item_creation/item_creation_wizard.tscn")
const PANEL = preload("res://user_interface/PersistentWindow.tscn")
const FittingTree = preload("res://user_interface/fitting_tree.gd")
const UserPath = preload("res://user_interface/user_path.gd")
const WindowOpener = preload("res://user_interface/window_opener.gd")

const ITEM_SCENE := "res://screens/wizards/item_creation/item_description.tscn"
const PATH := "user://wizard_test/items.json"
# The node paths this test names over and over, as constants: a node renamed in
# the scene is then one line here instead of forty through the test.
const ITEMS := "Master/ItemsList"
const EMPTY := "Master/EmptyLabel"
const HEADER := "Master/ItemsHeader/"
const STATUS := "StatusBar/CommitRow/StatusLabel"
const MODIFIED := "StatusBar/CommitRow/ModifiedLabel"

var failures = 0
# The document's reader, for the checks that look at what was written and for
# the empty module a test opens when it needs one that is not there yet.
var api = ItemDocument.new()


func _ready() -> void:
	print("--- item creation wizard test ---")
	# The current module is remembered in the author's app directory. A run of
	# the tests keeps its own, so what the wizard opens on does not depend on
	# which module the author happened to be working in.
	CurrentModule.settings_path = "user://wizard_test/toolset.cfg"
	var settings_files = Directory.new()
	settings_files.remove(CurrentModule.settings_path)
	CurrentModule.start([])
	# The text scale is remembered in a file too; a run keeps its own.
	UiScale.settings_path = "user://wizard_test/ui_scale.cfg"
	settings_files.remove(UiScale.settings_path)
	UiScale.start()
	# The app's window is remembered in its settings file, which a run keeps to
	# itself for the same reason.
	Settings.path = "user://wizard_test/settings.cfg"
	settings_files.remove(Settings.path)
	var dir = Directory.new()
	if dir.dir_exists("user://wizard_test"):
		for name in ["items.json", "two.json", "ruler.json", "Module_Demo_003_Loc_items.json",
				"broken.json", "many_problems.json", "none.json", "old_shape.json",
				"ashwood/items.json", "ashwood/second.json", "ashwood/Module_A.json"]:
			dir.remove("user://wizard_test/" + name)

	var wizard = WIZARD.instance()
	add_child(wizard)
	_seed_items(PATH)
	_open_module(PATH)
	wizard._reload_items()
	_check(not wizard.get_node(MODIFIED).visible,
		"a freshly loaded file is not marked modified")

	# This window is the list. An item is edited in its own window and nowhere
	# else, so there is no form here to type one into, and the module's own fields
	# are the module editor's.
	_check(wizard.get_node_or_null("Master/Form") == null
		and wizard.get_node_or_null("Scroll") == null,
		"the items window draws no form")
	_check(wizard.get_node_or_null("Master/SystemRow") == null
		and wizard.get_node_or_null("Master/NotesRow") == null
		and wizard.get_node_or_null("Master/ModuleRow") == null,
		"and carries none of the module's own fields")
	_check(wizard.get_node(ITEMS) is Tree, "the list is the window's one pane")
	var items_list = wizard.get_node(ITEMS)
	_check(items_list.size_flags_vertical & Control.SIZE_EXPAND != 0,
		"and takes the room the window has to give")
	_check(wizard.get_node(EMPTY).get_index() < items_list.get_index(),
		"with the empty hint above it, where it is read without scrolling")

	# Opening belongs to the frame: the wizard carries no path field and no
	# picker of its own, so there is nothing here to type a file into.
	_check(wizard.get_node_or_null("Master/PathRow") == null,
		"the wizard carries no path row")
	_check(wizard.get_node_or_null("FileDialog") == null, "and no picker of its own")

	# The panel a wizard opens in asks for the room the type wants: the built-in
	# size keeps the opening it always had, and a bigger type asks for a wider
	# panel, with the app window's room setting the cap.
	var host = Control.new()
	host.rect_size = Vector2(1400, 900)
	add_child(host)
	var sized_panel = PANEL.instance()
	host.add_child(sized_panel)
	var sized = WIZARD.instance()
	sized_panel.add_child(sized)
	_check(sized_panel.rect_size.x == 760, "a wizard opens its panel at the size it always did")
	UiScale.set_scale(1.5)
	sized._size_window()
	_check(sized_panel.rect_size.x == 1020,
		"and asks for a wider panel when the type is drawn larger, up to the room the app window has")

	# The status bar follows the theme's buttons the way the panel's title bar
	# does: a bigger type gets a taller bar rather than the buttons overflowing a
	# fixed band, and the list stops above it.
	var tall_panel = PANEL.instance()
	tall_panel.theme = UiScale.make_theme()
	host.add_child(tall_panel)
	var tall = WIZARD.instance()
	tall_panel.add_child(tall)
	var tall_bar = tall.get_node("StatusBar")
	var tall_button = tall.get_node("StatusBar/CommitRow/CloseButton").get_combined_minimum_size().y
	_check(tall_button == 31, "a larger type makes the status buttons taller")
	_check(tall_bar.margin_top == tall_bar.margin_bottom - (tall_button + 6.0),
		"the status bar grows to hold them")
	_check(tall.get_node("Master").margin_bottom == tall_bar.margin_top - 6.0,
		"and the list stops above the taller bar")
	_check(tall.get_node("CloseDialog").get_label().margin_top == 12,
		"and the wizard's dialogs keep the frame's padding, the band drawn above them")
	_check(tall.get_node("CloseDialog").has_node("Edge"),
		"and wear the line the app outlines its windows with")

	# And a theme put on the screen above a wizard refits the bar, one frame
	# later, the way the panel's chrome is refitted.
	UiScale.set_scale(2.0)
	tall_panel.theme = UiScale.make_theme()
	yield(get_tree(), "idle_frame")
	var tallest_button = tall.get_node("StatusBar/CommitRow/CloseButton").get_combined_minimum_size().y
	_check(tallest_button == 39 and tall_bar.margin_top == tall_bar.margin_bottom - (tallest_button + 6.0),
		"and a theme put on the screen above refits it")
	_check(tall.get_node("CloseDialog").get_label().margin_top == 16,
		"and their padding follows the scale the theme is drawn at, not the band's height")

	# The list measures its rows again when the type is drawn larger, and does so
	# without disturbing the rows, which are what the height is for.
	var two_file = File.new()
	two_file.open("user://wizard_test/two.json", File.WRITE)
	two_file.store_string(JSON.print({
		"version": "item-schema-draft-1",
		"module": "",
		"item_definitions": [
			{"id": "a_first", "name": {"default": "First"}, "description": {"default": ""}},
			{"id": "b_second", "name": {"default": "Second"}, "description": {"default": ""}}],
		"provisions": []}))
	two_file.close()
	var growing_panel = PANEL.instance()
	host.add_child(growing_panel)
	UiScale.set_scale(1.0)
	growing_panel.theme = UiScale.make_theme()
	var growing = WIZARD.instance()
	growing_panel.add_child(growing)
	_open_module("user://wizard_test/two.json")
	growing._reload_items()
	var growing_list = growing.get_node(ITEMS)
	var small_height = growing_list.rect_min_size.y
	UiScale.set_scale(2.0)
	growing_panel.theme = UiScale.make_theme()
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	_check(growing_list.rect_min_size.y > small_height,
		"the list is sized again when the type is drawn larger under it")
	_check(growing_list.rect_min_size.y == _list_height_for(growing_panel, 2),
		"and is as tall as its rows at that type")
	_check(_row_count(growing) == 2, "with the rows it was showing still there")
	_check(growing_list.get_column_width(0) == growing_list.MIN_TAG_WIDTH,
		"and the tag column keeps the ruler's floor while every tag is shorter than it")
	growing_panel.queue_free()

	# The tag column is the list's ruler rather than a share of the width: drawn
	# at the longest tag it is showing, at the type it is drawn with, with the
	# room a cell leaves its text. A tag past the old fixed 160 widens it, a
	# larger type widens it again, and what it may take stops at half the list.
	var ruler_file = File.new()
	ruler_file.open("user://wizard_test/ruler.json", File.WRITE)
	ruler_file.store_string(JSON.print({
		"version": "item-schema-draft-1",
		"module": "",
		"item_definitions": [
			{"id": "sword_cane_of_the_mystery_genre", "name": {"default": "Sword Cane"},
				"description": {"default": ""}}],
		"provisions": []}))
	ruler_file.close()
	var ruler_panel = PANEL.instance()
	host.add_child(ruler_panel)
	UiScale.set_scale(1.0)
	ruler_panel.theme = UiScale.make_theme()
	var ruler = WIZARD.instance()
	ruler_panel.add_child(ruler)
	_open_module("user://wizard_test/ruler.json")
	ruler._reload_items()
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	var ruler_list = ruler.get_node(ITEMS)
	var cell_margin = int(ruler_list.get_constant("item_margin")) * 2
	var long_width = ruler_list.get_column_width(0)
	_check(long_width >= ruler_list.get_font("font").get_string_size(
			"sword_cane_of_the_mystery_genre").x + cell_margin,
		"the tag column is drawn wide enough for the longest tag on the list")
	UiScale.set_scale(2.0)
	ruler_panel.theme = UiScale.make_theme()
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	var large_width = ruler_list.get_column_width(0)
	_check(large_width > long_width,
		"a larger type widens the tag column the way it heightens the rows")
	_check(large_width == int(ruler_list.rect_size.x * 0.5),
		"and half the list is where a tag asking for more than that stops")
	ruler_panel.queue_free()

	tall_panel.queue_free()
	sized_panel.queue_free()
	host.queue_free()
	UiScale.set_scale(1.0)

	# A file written before the module belonged to the document carries the items
	# suffix; it is read as the module document it is, and the module it names is
	# the file's own name with the suffix taken off.
	var legacy_path = "user://wizard_test/Module_Demo_003_Loc_items.json"
	var legacy_file = File.new()
	legacy_file.open(legacy_path, File.WRITE)
	legacy_file.store_string(JSON.print({
		"version": "item-schema-draft-1",
		"module": "",
		"_notes": ["Written before the module stated a system."],
		"item_definitions": [
			{"id": "a_first", "system": "D6POOL", "name": {"default": "First"}, "description": {"default": ""}},
			{"id": "b_second", "system": "D6POOL", "name": {"default": "Second"}, "description": {"default": ""}}],
		"provisions": []}))
	legacy_file.close()
	var legacy = WIZARD.instance()
	add_child(legacy)
	_open_module(legacy_path)
	legacy._reload_items()
	_check(_row_count(legacy) == 2, "an old companion file is read as a module document, its items listed")
	_check(legacy.session.doc.get("module", "") == "Module_Demo_003_Loc",
		"and names the module the file's own name gives it")
	_check(_notes_of(legacy.session.doc) == ["Written before the module stated a system."],
		"the file's notes are in the tree the module editor fills from")
	legacy.queue_free()

	# The door: a row is a pick, and the window the record belongs to is where it
	# is edited. The buttons that work on a pick stand and fall with it.
	var doors_host = Control.new()
	doors_host.rect_size = Vector2(1400, 900)
	add_child(doors_host)
	var owner_panel = PANEL.instance()
	doors_host.add_child(owner_panel)
	var owner = WIZARD.instance()
	owner_panel.add_child(owner)
	_open_module(PATH)
	owner._reload_items()
	var owner_list = owner.get_node(ITEMS)
	_check(owner_list.selected_id() == "sword", "a loaded list picks its first row")
	_check(not owner.get_node(HEADER + "EditItemButton").disabled,
		"and Edit is there for the row it picked")
	owner_list.select_none()
	_check(owner.get_node(HEADER + "EditItemButton").disabled
		and owner.get_node(HEADER + "RemoveItemButton").disabled,
		"with nothing picked, neither button is in reach")
	_select_row(owner_list, "torch")
	_check(not owner.get_node(HEADER + "EditItemButton").disabled,
		"a picked row puts them back")
	_check(owner.get_node(STATUS).text.find("press Edit") >= 0,
		"saying where the record is edited: " + owner.get_node(STATUS).text)

	owner.get_node(HEADER + "EditItemButton").emit_signal("pressed")
	var torch_window = _item_window(doors_host, "torch")
	_check(torch_window != null, "Edit opens the picked item's own window")
	_check(torch_window.get_parent().window_title() == "Item - torch",
		"the window says which item it holds")
	var torch_panel = torch_window.get_parent()
	owner._on_edit_item()
	_check(_item_window(doors_host, "torch").get_parent() == torch_panel,
		"and asking again raises that window rather than stacking another")
	_check(WindowOpener.all_scenes(doors_host, ITEM_SCENE).size() == 1,
		"one window per item, however many presses")

	# A double-click is the mouse's way in: the list reports the picked row as
	# activated and the wizard opens it.
	_select_row(owner_list, "sword")
	owner_list.emit_signal("item_activated")
	var sword_window = _item_window(doors_host, "sword")
	_check(sword_window != null and sword_window.get_parent().window_title() == "Item - sword",
		"a double-click on a row opens that item's window")

	# Add makes the record the item's window can be opened on - a tag the file does
	# not hold and a default name - and opens its window, since that is the one
	# place the record is typed.
	owner._on_add_item()
	_check(owner.session.index_of("new_item") >= 0, "Add makes a record the file can hold")
	_check(owner.session.definition_for("new_item")["name"]["default"] == "New item",
		"with the default name a new record starts with")
	_check(owner.get_node(STATUS).text.find("opens in its own window") >= 0,
		"and says where it is edited: " + owner.get_node(STATUS).text)
	var new_window = _item_window(doors_host, "new_item")
	_check(new_window != null and new_window.get_parent().window_title() == "Item - new_item",
		"Add opens the window on what it made")
	owner._on_add_item()
	_check(owner.session.index_of("new_item_2") >= 0, "a second Add takes the next tag")
	_check(_row_count(owner) == 4, "both records are in the list")
	_check(owner.get_node(MODIFIED).visible, "and the file is marked unwritten")

	# Save is the one writer: what a window holds is kept into the tree first, so
	# nothing typed in one is left out of the file it writes.
	_type(new_window, "Rows/NameRow/NameEdit", "New Item of the Deep")
	_check(owner._on_save(), "the items window saves with its item windows open")
	var written = api.load_path(ProjectSettings.globalize_path(PATH)).doc
	_check(_name_of(written, "new_item") == "New Item of the Deep",
		"with what the item window held")
	_check(not owner.get_node(MODIFIED).visible, "saving clears the modified mark")
	_check(owner.get_node(STATUS).text.find("Saved") >= 0,
		"and says so: " + owner.get_node(STATUS).text)

	# The window a wizard opened is the wizard's own: it goes with the wizard.
	var followed = _item_window(doors_host, "sword")
	owner._free_window()
	yield(get_tree(), "idle_frame")
	_check(not is_instance_valid(followed), "the item windows go with the items window")
	doors_host.queue_free()

	# The list stops at five rows and says so when empty.
	var sizer = WIZARD.instance()
	add_child(sizer)
	_open_module(PATH)
	sizer._reload_items()
	var sizer_list = sizer.get_node(ITEMS)
	var definitions = sizer.session.definitions()
	while definitions.size() < 7:
		definitions.append(definitions[0].duplicate(true))
	sizer.list.show_definitions(definitions, "")
	_check(sizer_list.rect_min_size.y == sizer.list.fitting.window_height(5),
		"the list stops growing after five rows")
	_check(not sizer.get_node(EMPTY).visible, "a full list shows no empty hint")

	var blank = WIZARD.instance()
	add_child(blank)
	_open_module("user://wizard_test/none.json")
	blank._reload_items()
	var blank_list = blank.get_node(ITEMS)
	_check(blank.get_node(EMPTY).visible, "an empty file says there are no items")
	_check(blank_list.rect_min_size.y == blank.list.fitting.fit_height(0),
		"an empty file's list shrinks to its header")
	_check(blank_list.rect_min_size.y < sizer_list.rect_min_size.y,
		"an empty list is shorter than a full one")

	# Show JSON prints the items section as Save would write it, pretty-printed, in
	# a read-only window of its own: this window's subtree rather than the whole
	# file. A second press refreshes that window instead of stacking another.
	var viewer = WIZARD.instance()
	add_child(viewer)
	_open_module(PATH)
	viewer._reload_items()
	var json_button = viewer.get_node(HEADER + "ViewJSONButton")
	_check(json_button is Button and json_button.text == "Show JSON", "the header offers the JSON view")
	viewer._on_view_json()
	_check(is_instance_valid(viewer.json_preview), "the JSON view opens in a window of its own")
	var preview_panel = viewer.json_preview.get_parent()
	_check(preview_panel.window_title() == "Items - current JSON",
		"the JSON window says what it shows")
	var preview_text = viewer.json_preview.get_node("Text")
	_check(preview_text.readonly, "the JSON view cannot be edited")
	_check(preview_text.text.begins_with("{\n") and preview_text.text.find("\n  \"") >= 0,
		"the JSON is pretty-printed")
	_check(preview_text.text.find("item_definitions") >= 0 and
		preview_text.text.find("new_item") >= 0,
		"the view shows the items section and no other section")
	_check(preview_text.text.find("regions") < 0 and preview_text.text.find("creatures") < 0,
		"and nothing of the file outside it")
	viewer._on_view_json()
	_check(preview_panel == viewer.json_preview.get_parent(), "a second press refreshes the same window")
	preview_panel.free()
	viewer.json_preview = null

	# The JSON window lands beside the wizard's panel and closes with it.
	var json_owner = PANEL.instance()
	add_child(json_owner)
	var json_wizard = WIZARD.instance()
	json_owner.add_child(json_wizard)
	_open_module(PATH)
	json_wizard._reload_items()
	json_wizard._on_view_json()
	var owned_window = json_wizard.json_window
	_check(owned_window != null and owned_window.get_parent() == get_tree().current_scene,
		"the JSON window lands in the app's scene, beside the wizard's panel")
	json_owner.get_node("Row/close window").emit_signal("button_up")
	_check(json_owner.is_queued_for_deletion(), "the panel's close button closes the panel")
	yield(get_tree(), "idle_frame")
	_check(not is_instance_valid(json_wizard), "the wizard goes with its panel")
	_check(not is_instance_valid(owned_window) or owned_window.is_queued_for_deletion(),
		"and the JSON window goes with the wizard")

	# A file that cannot be read is reported, not mistaken for an empty one, and
	# Save refuses rather than overwriting it.
	var broken_path = "user://wizard_test/broken.json"
	var broken_file = File.new()
	broken_file.open(broken_path, File.WRITE)
	broken_file.store_string("{ \"item_definitions\": [")
	broken_file.close()
	var broken = WIZARD.instance()
	add_child(broken)
	_open_module(broken_path)
	broken._reload_items()
	var broken_status = broken.get_node(STATUS).text
	_check(broken_status.find("Not loaded") >= 0, "a corrupt file is reported as a load failure: " + broken_status)
	var broken_hint = broken.get_node(EMPTY)
	_check(broken_hint.visible and broken_hint.text.find("could not be read") >= 0,
		"the list says the file could not be read")
	_check(broken.get_node(HEADER + "RemoveItemButton").disabled,
		"a failed load disables Remove")
	broken._on_view_json()
	_check(is_instance_valid(broken.json_preview), "the JSON view opens on a failed load")
	var broken_view = JSON.parse(broken.json_preview.get_node("Text").text)
	_check(broken_view.error == OK and broken_view.result["item_definitions"].empty(),
		"the JSON view shows the empty items section, not a previous file's items")
	_check(broken.json_preview.get_parent().window_title().find("did not load") >= 0,
		"the window it opens in saying so in its title")
	broken.json_preview.get_parent().free()
	broken.json_preview = null
	_check(not broken._on_save(), "Save refuses over a corrupt file")
	_check(broken.get_node(STATUS).text.find("Not saved") >= 0,
		"the refusal is reported as not saved")
	var broken_check = File.new()
	broken_check.open(broken_path, File.READ)
	var broken_text = broken_check.get_as_text()
	broken_check.close()
	_check(broken_text == "{ \"item_definitions\": [", "the corrupt file is left as it was")

	# A refusal that is a list and not a sentence: the line carries the first
	# problem and says how many there are, and the button opens the rest.
	var many_path = "user://wizard_test/many_problems.json"
	var many_doc = {
		"_notes": [],
		"version": "item-schema-draft-1",
		"module": "",
		"item_definitions": [
			{"id": "sword", "system": "OPEND6", "name": {"default": "Sword"}},
			{"id": "sword", "system": "OPEND6", "name": {"default": "Twice"}},
			{"system": "OPEND6", "name": {"default": "No tag"}},
			{"id": "no_name", "system": "OPEND6"},
		],
		"provisions": [{"space": "Shore_001", "items": [
			{"id": "nowhere", "quantity": 1},
			{"id": "sword", "contents": [{"id": "also_nowhere"}]},
		]}],
	}
	var many_writer = File.new()
	many_writer.open(many_path, File.WRITE)
	many_writer.store_string(JSON.print(many_doc, "  "))
	many_writer.close()
	var listed = WIZARD.instance()
	add_child(listed)
	_open_module(many_path)
	listed._reload_items()
	var listed_status = listed.get_node(STATUS).text
	_check(listed_status ==
		"Not loaded: items.item_definitions[1] (sword).id: duplicate sword",
		"the line carries the first problem only, naming its record: " + listed_status)
	var problems_button = listed.get_node("StatusBar/CommitRow/ProblemsButton")
	_check(problems_button.visible, "more than one problem puts the button up")
	_check(problems_button.text == "4 problems",
		"the button says how many there are: " + problems_button.text)
	_check(listed.get_node(STATUS).hint_tooltip.split("\n").size() == 4,
		"the tooltip keeps the whole list")
	problems_button.emit_signal("pressed")
	var problems_dialog = listed.get_node("ProblemsDialog")
	_check(problems_dialog.visible, "the button opens the problems list")
	_check(problems_dialog.window_title == "Problems - not loaded",
		"the list says what it is a list of: " + problems_dialog.window_title)
	var problems = problems_dialog.get_node("List").text.split("\n")
	_check(problems.size() == 4, "the dialog lists every problem: " + str(problems.size()))
	_check(problems[0] == "items.item_definitions[1] (sword).id: duplicate sword"
		and problems[3].find("also_nowhere") >= 0,
		"the list is the line's problem and the rest, in the order they were found")
	_check(problems_dialog.get_node("List").readonly, "the list cannot be edited")
	problems_dialog.get_ok().emit_signal("pressed")
	_check(not problems_dialog.visible, "the list can be dismissed")

	# One problem is not a list, and a status that is not a refusal takes the
	# button and the list away with it.
	listed._show_errors(["one thing is wrong"])
	_check(not problems_button.visible, "one problem needs no button")
	_check(listed.get_node(STATUS).hint_tooltip == listed.get_node(STATUS).text,
		"one problem is the whole message")
	_check(listed.get_node(STATUS).text == "Not saved: one thing is wrong",
		"a single problem is written out in full")
	listed._set_status("Loaded items.json")
	_check(not problems_button.visible and listed.problems.empty(),
		"a status that is not a refusal forgets the list")

	# The panel asks the wizard before it goes. A clean wizard lets it close; one
	# holding edits refuses and puts the question up instead.
	var closer = WIZARD.instance()
	add_child(closer)
	_open_module(PATH)
	closer._reload_items()
	_check(closer.confirm_close(), "a clean wizard may close")
	closer._on_add_item()
	_check(not closer.confirm_close(), "an edited wizard refuses to close")
	_check(closer.get_node("CloseDialog").visible, "the close question is put up")
	_check(closer.get_node("CloseDialog").get_ok().text == "Discard", "the question offers to discard")
	_check(closer.get_node("CloseDialog").get_cancel().text == "Stay", "and to stay")

	# The current module is what the wizard opens on. Opening is the frame's job,
	# so the wizard carries no path field and no picker: it reads the module that
	# is current when it is opened, Reload reads it again, and a module opened
	# under a wizard leaves that wizard on the file it holds.
	var module_dirs = Directory.new()
	module_dirs.make_dir_recursive("user://wizard_test/ashwood")
	var ashwood = ProjectSettings.globalize_path("user://wizard_test/ashwood").rstrip("/")
	var module_path = ashwood + "/Module_A.json"
	var module_file = File.new()
	module_file.open(module_path, File.WRITE)
	module_file.store_string(JSON.print(api.empty_document()))
	module_file.close()
	CurrentModule.open(module_path)
	var in_module = WIZARD.instance()
	add_child(in_module)
	_check(in_module.session.path == module_path,
		"the wizard opens on the current module")
	in_module._on_add_item()
	_check(in_module.session.index_of("new_item") >= 0, "Add makes its record in that module's tree")
	_check(in_module._on_save(), "and Save writes it into the module")
	_check(module_dirs.file_exists(module_path), "which writes the module's own file")
	_check(api.definitions_of(api.load_path(module_path).doc).size() == 1,
		"and what it writes is the items section of a module document")
	var saved_status = in_module.get_node(STATUS).text
	_check(saved_status.find("Saved Module_A.json") >= 0,
		"the status says so in the short spelling: " + saved_status)

	_open_module("user://wizard_test/other.json")
	_check(in_module.session.path == module_path,
		"a module opened under the wizard leaves it on the file it holds")
	in_module._reload_items()
	_check(in_module.session.path == ProjectSettings.globalize_path("user://wizard_test/other.json"),
		"while Reload reads the current module")
	in_module.queue_free()

	# A wizard opened after a module is opened seeds on it.
	var second_path = ashwood + "/second.json"
	_open_module(second_path)
	var reopening = WIZARD.instance()
	add_child(reopening)
	_check(reopening.session.path == second_path,
		"a wizard opened after a module opens on it")
	reopening.queue_free()

	# With no module there is nothing to edit, so the wizard says to open one.
	module_dirs.remove(CurrentModule.settings_path)
	CurrentModule.start([])
	var no_module = WIZARD.instance()
	add_child(no_module)
	_check(no_module.session.path == "" and no_module.get_node(STATUS).text.find("No module open") == 0,
		"with no module the wizard says to open one")
	no_module._on_add_item()
	_check(no_module.session.path == "" and _row_count(no_module) == 0,
		"and nothing can be added until one is open")
	_check(not no_module._on_save(), "nor anything saved")
	no_module.queue_free()

	print("--- %d failure(s) ---" % failures)
	if failures > 0:
		OS.exit_code = 1
	get_tree().quit()


# Writes the file the checks open on: two definitions, one of them the first row.
func _seed_items(path: String) -> void:
	var doc = api.empty_document()
	doc["items"]["item_definitions"] = [
		{"id": "sword", "name": {"default": "Iron Sword"}, "description": {"default": "A blade."}},
		{"id": "torch", "name": {"default": "Torch"}},
	]
	api.save_path(ProjectSettings.globalize_path(path), api.empty_document(), "", doc, ["items"])


func _open_module(path: String) -> void:
	var resolved = UserPath.globalize(Workspace.resolve(path))
	var file = File.new()
	if not file.file_exists(resolved):
		file.open(resolved, File.WRITE)
		file.store_string(JSON.print(api.empty_document()))
		file.close()
	CurrentModule.open(resolved)


# The window opened on one item, found by the tag it was keyed with, the way the
# module tree looks for it.
func _item_window(host: Node, id: String):
	for content in WindowOpener.all_scenes(host, ITEM_SCENE):
		if str(content.get_meta(WindowOpener.KEY_META, "")) == id:
			return content
	return null


# Types into a field: the value, and the signal a hand on it would send, since
# setting the text of a line edit says nothing.
func _type(window, node_path: String, text: String) -> void:
	var field = window.get_node("Scroll/VBox/Form/" + node_path)
	field.text = text
	field.emit_signal("text_changed", text)


func _name_of(doc: Dictionary, id: String) -> String:
	for definition in api.definitions_of(doc):
		if typeof(definition) == TYPE_DICTIONARY and str(definition.get("id", "")) == id:
			return str(definition.get("name", {}).get("default", ""))
	return ""


# The notes a document holds, as the lines the module editor fills its field with.
func _notes_of(doc: Dictionary) -> Array:
	var lines = []
	for note in doc.get("_notes", []):
		lines.append(str(note))
	return lines


# What a list holding `rows` should be as tall as, measured here from the same
# theme on a tree of the test's own: the check is then of the list's size rather
# than of the list's own arithmetic.
func _list_height_for(host: Control, rows: int) -> int:
	var peer = Tree.new()
	peer.visible = false
	peer.hide_root = true
	host.add_child(peer)
	var fitting = FittingTree.new()
	fitting.measure(peer)
	var height = fitting.fit_height(rows)
	peer.queue_free()
	return height


# how many rows the item list is showing
# Picks a row the way a hand does: selecting it in the tree is what the list
# reads as a pick.
func _select_row(tree: Tree, id: String) -> void:
	var row = tree.get_root().get_children()
	while row != null:
		if str(row.get_metadata(0)) == id:
			row.select(0)
			# A tree's own select() says nothing; what reports a pick is the
			# signal a hand on the rows sends.
			tree.emit_signal("item_selected")
			return
		row = row.get_next()


func _row_count(wizard) -> int:
	var tree = wizard.get_node(ITEMS)
	var root = tree.get_root()
	if root == null:
		return 0
	var count = 0
	var row = root.get_children()
	while row != null:
		count += 1
		row = row.get_next()
	return count


func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  " + label)
	else:
		failures += 1
		print("FAIL  " + label)
