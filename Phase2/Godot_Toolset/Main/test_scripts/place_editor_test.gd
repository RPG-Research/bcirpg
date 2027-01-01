#PLACE EDITOR TEST:
#	Checks the window a place is typed in: the one the Regions list opens on a row,
#	and the one the module tree's place rows open. A region, a location and a space
#	are each read into it the way the rows address them; what is typed is held as a
#	draft until the window is closed keeping it; closing asks when there is a draft
#	and goes without a word when there is not; keeping writes the tree through
#	RegionsDocument, refusing what the document refuses in its own words. Every
#	picker that names another record carries Open, and the suite follows each door
#	to the window it raises: a choice's destination, an item or a creature
#	placement, and a person's conversation. What a space holds is two lists of
#	doors - the people standing in it and the things placed in it - so the suite
#	opens a person's and a thing's own window (placement_editor.gd) and follows a
#	kit and a container into the windows their rows open. A choice's destination
#	field is sized from the ids its menu offers and stops at a third of the row.
#	It is opened here the way both doors open it - a panel holding the scene, with
#	the session in hand and, for the module tree's door, with none - so the session
#	the window joins or reads for itself is checked where a user would find it.
#	Run: godot3 --no-window --path Main res://test_scripts/place_editor_test.tscn

extends Node

const PLACE = preload("res://screens/regions_editor/place_editor.tscn")
const PlaceEditor = preload("res://screens/regions_editor/place_editor.gd")
const PlaceForm = preload("res://screens/regions_editor/place_form.gd")
const PLACEMENT = preload("res://screens/regions_editor/placement_editor.tscn")
const PANEL = preload("res://user_interface/PersistentWindow.tscn")
const ItemSession = preload("res://middleware/items/ItemSession.gd")
const Regions = preload("res://middleware/module/RegionsDocument.gd")
const WindowOpener = preload("res://user_interface/window_opener.gd")
const ConditionField = preload("res://user_interface/condition_field.gd")

const PLACE_SCENE := "res://screens/regions_editor/place_editor.tscn"
const PLACEMENT_SCENE := "res://screens/regions_editor/placement_editor.tscn"
const ITEM_SCENE := "res://screens/wizards/item_creation/item_description.tscn"
const CREATURE_SCENE := "res://screens/creature_editor/creature_editor.tscn"
const TALK_SCENE := "res://screens/conversations_editor/conversation_editor.tscn"

var failures = 0
var home = ""
var path = ""
var placed_path = ""
var wide_path = ""
var bad = ""
var api = Regions.new()


func _ready() -> void:
	print("--- place editor test ---")
	var dirs = Directory.new()
	dirs.make_dir_recursive("user://place_editor_test")
	home = ProjectSettings.globalize_path("user://place_editor_test").rstrip("/")
	# A run keeps its own remembered module and settings, so it never reads or
	# writes the author's.
	CurrentModule.settings_path = "user://place_editor_test/toolset.cfg"
	dirs.remove(CurrentModule.settings_path)
	CurrentModule.start([])
	UiScale.settings_path = "user://place_editor_test/ui_scale.cfg"
	dirs.remove(UiScale.settings_path)
	UiScale.start()

	path = home + "/Module_A.json"
	placed_path = home + "/Module_P.json"
	wide_path = home + "/Module_W.json"
	bad = home + "/Bad.json"
	_write_json(path, _module())
	_write_json(placed_path, _placed_module())
	_write_json(wide_path, _wide_module())
	_write_text(bad, "{ not json")

	CurrentModule.open(path)
	var host = Control.new()
	host.rect_size = Vector2(1400, 900)
	add_child(host)
	var session = ItemSession.new()
	_check(session.open(path), "the fixture reads")
	var wide_session = ItemSession.new()
	_check(wide_session.open(wide_path), "and the fixture with a long id beside it")

	# ============================================================
	# Reading a place
	# ============================================================
	var window = _place(host, "space", {"region": 0, "location": 0, "space": 0}, session)
	var form = window.form
	_check(window.get_parent().window_title() == "Space - Boat_000",
		"a space's window is titled by the id references name it by")
	_check(window.get_node("StatusBar/CommitRow/CloseButton").text == "Close",
		"the bar carries a Close")
	_check(window.get_node("StatusBar/CommitRow").get_node_or_null("SaveButton") == null,
		"and no Save of its own: the list's Save and the app's File > Save write the file")
	_check(not window.get_node("StatusBar/CommitRow/ProblemsButton").visible,
		"with no problems to show")
	_check(not window.get_node("StatusBar/CommitRow/ModifiedLabel").visible, "and nothing modified")
	_check(not window.has_draft(), "a window just filled holds no draft")
	_check(window.status_label.text == "Editing Boat_000",
		"and its bar says what it is on, and nothing more")
	_check(_typed(form, "Space") == "Boat_000", "the id is shown")
	_check(_typed(form, "Action") == "ShowText", "and the action it runs")
	# The four the play-through's own state is changed by are offered beside the
	# ones the module's own prose is drawn with, since the picker is the schema's
	# own list of actions (RegionsDocument.ACTIONS).
	var action_picker = _widget(form, "Action")
	var offered = []
	for index in range(action_picker.get_item_count()):
		offered.append(str(action_picker.get_item_metadata(index)))
	for state_action in ["SetFlag", "MovePerson", "KillPerson", "DamagePlayer"]:
		_check(offered.has(state_action), "the picker offers %s" % state_action)
	_check(_typed(form, "Parameters") == "", "and says nothing where the action was given nothing")
	_check(_widget(form, "Start").pressed, "and that the module starts here")
	_check(_typed(form, "Choices") == "1", "and how many choices it offers")
	_check(_choices(form) == ["Look around -> Boat_001"], "with each choice's destination named")
	# The destination field is the width of the widest id its menu offers rather
	# than a room fixed for every module: these ids are short, so it is narrower
	# than the 180 the field starts at. The fit waits for the form to be laid out.
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	var destination = form.choice_rows[0]["destination"]
	var longest = destination.get_font("font").get_string_size("Boat_orphan").x
	_check(destination.rect_min_size.x >= longest and destination.rect_min_size.x < longest + 40.0,
		"a choice's destination is as wide as the widest id its menu offers")
	_check(destination is OptionButton,
		"and drawn as a picker, with the arrow that says a list opens from it")
	# A choice's destination is a reference to a space, so the row carries Open:
	# pressing it raises the window on the space the choice leads to.
	_check(not form.choice_rows[0]["open"].disabled,
		"a destination the document holds has somewhere to go")
	form.choice_rows[0]["open"].emit_signal("pressed")
	var target_window = WindowOpener.find_scene(host, PLACE_SCENE, "space:Realm/Island/Boat_001")
	_check(target_window != null, "Open opens the space a choice leads to")
	_check(target_window != null and target_window.window_title() == "Space - Boat_001",
		"in a place window titled for it")
	if target_window != null:
		target_window.free()
	_check(_indents(form) == ["Boat_001: Back"], "and what leads here, indented")
	_check(_widget(form, "Text").text == "The game begins.", "and the prose in full")
	# The prose box is three lines of the type it is drawn with tall, measured from
	# that type rather than fixed at 72 pixels.
	var prose = _widget(form, "Text")
	var prose_line = prose.get_font("font").get_height() + prose.get_constant("line_spacing")
	_check(prose.rect_min_size.y == float(prose_line * 3),
		"in a box three lines of the current type tall")
	# The box has to wrap its lines in the type it is drawn with. The app's type is
	# larger than the default theme's, and a box measured before it joined the tree
	# kept the default's measurements: the prose ran off the right edge and neither
	# scroll bar came up, because the box believed every line fitted. A long line in
	# a box under the app's theme wraps, and the one bar it has - the vertical one -
	# carries what the three lines do not hold. (Godot 3.5 measures a line once and
	# keeps it; the form fills the box after it is in the tree for that reason.)
	UiScale.set_scale(2.0)
	var themed = Control.new()
	themed.theme = UiScale.make_theme()
	themed.rect_size = Vector2(900, 600)
	add_child(themed)
	var passage_form = PlaceForm.new()
	passage_form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	themed.add_child(passage_form)
	var passage = passage_form._text_row(
		"A familiar-looking figure races up on you from the woods. He screams: \"A pox o'"
		+ " your throat, you bawling, blasphemous, incharitable dog!\" It looks like he's"
		+ " going to charge right into you. Do you:")
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	_check(passage.get_total_visible_rows() > passage.get_line_count(),
		"a passage box wraps a long line at the app's type")
	_check(_scroll_bar(passage, "VScrollBar").visible,
		"and the vertical scroll bar is there for the rest")
	_check(not _scroll_bar(passage, "HScrollBar").visible, "with no horizontal one to scroll")
	UiScale.set_scale(1.0)
	themed.queue_free()
	_check(window.get_meta(ItemSession.SESSION_META) == session,
		"the window holds the session it was handed")
	_check(ItemSession.find(host, path) == session, "which is the file's one session")
	_check(window.get_parent().rect_min_size == window.MIN_SIZE, "the window keeps a minimum size")

	# A long id is read whole up to a third of the row and no further: the field
	# widens past the 180 it starts at for an id that needs it, and stops there so
	# what the choice says keeps the rest of the row. The rows are one column, so
	# they are given the one width.
	var wide_window = _place(host, "space", {"region": 0, "location": 0, "space": 0},
		wide_session)
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	var wide_form = wide_window.form
	var wide_destination = wide_form.choice_rows[0]["destination"]
	var room = wide_form.get_parent().get_parent().rect_size.x
	_check(wide_form.choice_rows.size() == 2, "the wide fixture offers two choices")
	_check(wide_destination.rect_min_size.x > 180.0,
		"a long id widens the destination past the room the field starts at")
	_check(abs(wide_destination.rect_min_size.x - room / 3.0) <= 1.0,
		"and stops at a third of the row it sits in")
	_check(wide_form.choice_rows[1]["destination"].rect_min_size
		== wide_destination.rect_min_size, "with every row of the column the same width")
	# A placement's picker naming a longer id than its share widens the same way,
	# in the placement's own window.
	var wide_thing = _placement(host, "thing",
		{"region": 0, "location": 0, "space": 0, "path": ["provisions", 0]}, wide_session)
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	var wide_picker = wide_thing.form.item_picker["picker"]
	var picker_room = wide_thing.form.get_parent().get_parent().rect_size.x
	_check(wide_picker.rect_min_size.x > 180.0,
		"and a placement's picker naming a longer id than its share widens past the room it starts at")
	_check(abs(wide_picker.rect_min_size.x - picker_room / 3.0) <= 1.0,
		"stopping at a third of the row, as the destination does")
	wide_thing.close_now()
	yield(get_tree(), "idle_frame")
	wide_window.close_now()
	yield(get_tree(), "idle_frame")

	# A region and a location are their own windows, titled by where they sit.
	var region_window = _place(host, "region", {"region": 0}, session)
	var region_form = region_window.form
	_check(region_window.get_parent().window_title() == "Region - Realm",
		"a region's window is titled by its name")
	_check(_typed(region_form, "Region") == "Realm", "showing the name it is written by")
	_check(_typed(region_form, "Description") == "A sea", "and the description it already has")
	_check(region_form.child_count.text == "2", "counting the locations it is divided into")
	_check(not _fields(region_form).has("Spaces"),
		"and no total of the spaces under those locations: a location's row already says what it holds")
	var location_window = _place(host, "location", {"region": 0, "location": 0}, session)
	_check(location_window.get_parent().window_title() == "Location - Realm / Island",
		"a location's window says where it sits")
	# A second window of a kind already on screen - every place is the same scene -
	# opens at the size of the one it steps out from, one title bar lower and to
	# the right, rather than exactly over it. The panels above are made by hand, as
	# the window is tested without its door; this pair goes through the door.
	var stepped_host = Control.new()
	stepped_host.rect_size = Vector2(1400, 900)
	add_child(stepped_host)
	var first_panel = WindowOpener.open_or_raise(stepped_host, PLACE_SCENE, "First place", "a")
	var second_panel = WindowOpener.open_or_raise(stepped_host, PLACE_SCENE, "Second place", "b")
	var step = float(first_panel.get("chrome_bezel_top"))
	_check(second_panel.rect_size == first_panel.rect_size,
		"a second place window opens at the size of the one already up")
	_check(second_panel.margin_left == first_panel.margin_left + step
		and second_panel.margin_top == first_panel.margin_top + step,
		"and starts a title bar lower and to the right, not exactly over it")
	# The step is taken from the window furthest right and down, not from the one
	# opened last: dragging the first past the second moves where the third opens.
	first_panel.margin_left += 300.0
	first_panel.margin_top += 300.0
	var third_panel = WindowOpener.open_or_raise(stepped_host, PLACE_SCENE, "Third place", "c")
	_check(third_panel.margin_left == first_panel.margin_left + step
		and third_panel.margin_top == first_panel.margin_top + step,
		"and a third steps out from the window furthest right and down, wherever it was dragged")
	third_panel.free()
	first_panel.free()
	second_panel.free()
	stepped_host.free()
	_check(_typed(location_window.form, "Location") == "Island", "showing its name")
	_check(_fields(location_window.form)["Region"] == "Realm", "and the region it sits in")
	_check(_typed(location_window.form, "Description") == "",
		"with its own description, which is empty in the fixture")
	_check(location_window.form.child_count.text == "3", "counting the spaces in it")
	_check(_child_texts(region_form) == ["Island", "Sea"],
		"a region's window lists its locations by name")
	_check(region_form.child_table != null and region_form.child_table.columns == 2
		and region_form.child_table.get_column_title(0) == "Location"
		and region_form.child_table.get_column_title(1) == "Spaces"
		and region_form.child_table.column_titles_visible,
		"in the same two-column table the Regions list is, column titles and all")
	_check(_child_texts(region_form, 1) == ["3 spaces", "1 space"],
		"a row saying how many spaces the location holds, in the singular for one")
	_check(region_form.child_table.get_selected() != null,
		"with its first location picked when the table is filled")
	_check(_child_texts(location_window.form) == ["Boat_000", "Boat_001", "Boat_orphan"],
		"and a location's lists its spaces by the id references name them by")
	_check(location_window.form.child_table.get_column_title(0) == "Space"
		and location_window.form.child_table.get_column_title(1) == "Contents",
		"in a table of the same shape, naming the space and what is in it")
	_check(_child_texts(location_window.form, 1) ==
		["0 people, 0 things", "0 people, 0 things", "0 people, 0 things"],
		"with a row's second column counting the people and things in it")
	# A region's and a location's form is short, so the list does not stop at the
	# rows it holds: the form takes the window's leftover height and the table grows
	# into it, running down to the bottom of the form.
	_check(region_form.size_flags_vertical == Control.SIZE_EXPAND_FILL
		and location_window.form.size_flags_vertical == Control.SIZE_EXPAND_FILL,
		"a place window's form takes the room under its rows")
	_check(region_form.child_table.size_flags_vertical == Control.SIZE_EXPAND_FILL
		and location_window.form.child_table.size_flags_vertical == Control.SIZE_EXPAND_FILL,
		"and the list of places it holds grows to the bottom of the form")
	# And the frame lays it out that way: a location's form ends in its list, so
	# the table's foot is the form's foot, taller than the three rows it holds.
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	var list = location_window.form.child_table
	_check(list.rect_size.y > list.rect_min_size.y,
		"the list of spaces is drawn taller than the rows it holds")
	_check(abs(list.rect_position.y + list.rect_size.y
		- location_window.form.rect_size.y) <= 1.0,
		"right down to the foot of the form")
	# The rows keep the same padding on both sides of the window: they stop as far
	# from the right edge as from the left, rather than running out to the frame on
	# the side the scrollbar lives on.
	var frame = location_window.get_parent().get_node("Panel").get_global_rect()
	var contents = location_window.form.get_global_rect()
	_check(is_equal_approx(contents.position.x - frame.position.x,
		frame.end.x - contents.end.x),
		"with the form padded on the right as much as on the left")

	# The lists are also how a place's window makes and removes what is under it:
	# a row says what was asked for and the window, which holds the document, does
	# it. Checked on a copy of the fixture, so the sections below read the module
	# they expect.
	var child_path = home + "/Module_Child.json"
	_write_json(child_path, _module())
	var child_session = ItemSession.new()
	_check(child_session.open(child_path), "a copy of the fixture reads")
	var child_window = _place(host, "region", {"region": 0}, child_session)
	var child_form = child_window.form
	_open_child(child_form, 0)
	yield(get_tree(), "idle_frame")
	_check(WindowOpener.find_scene(host, PLACE_SCENE, "location:Realm/Island") != null,
		"a location's row opens that location's window, keyed the way the list keys it")
	_remove_child(child_form, 1)
	yield(get_tree(), "idle_frame")
	_check(_child_texts(child_form) == ["Island"], "removing a location takes its row out")
	_check(child_session.modified, "and marks the file's tree modified")
	_remove_child(child_form, 0)
	yield(get_tree(), "idle_frame")
	_check(child_window.status_label.text.begins_with("Not kept:"),
		"a location holding the space the module starts in is refused by name")
	_check(_child_texts(child_form) == ["Island"], "and stays where it was")
	_button(child_form, "Add location").emit_signal("pressed")
	yield(get_tree(), "idle_frame")
	_check(_child_texts(child_form) == ["Island", "location_1"],
		"Add location makes one under a name that is not taken")
	var made_panel = WindowOpener.find_scene(host, PLACE_SCENE, "location:Realm/location_1")
	_check(made_panel != null and
		_typed(made_panel.get_node("place_editor").form, "Location") == "location_1",
		"and opens the window on it, where its name is given")
	var made_form = made_panel.get_node("place_editor").form if made_panel != null else null
	_check(made_form != null and made_form.child_table.row_count() == 0
		and made_form.child_edit_button.disabled and made_form.child_remove_button.disabled,
		"a place holding nothing says so, with Edit and Remove standing down")
	_check(made_form != null and made_form.child_table.get_column_title(0) == "Space",
		"and keeps the table its own places will be listed in")
	var child_location = _place(host, "location", {"region": 0, "location": 0}, child_session)
	_check(_child_texts(child_location.form) == ["Boat_000", "Boat_001", "Boat_orphan"],
		"a location's window lists the spaces in it")
	_button(child_location.form, "Add space").emit_signal("pressed")
	yield(get_tree(), "idle_frame")
	_check(_child_texts(child_location.form) ==
		["Boat_000", "Boat_001", "Boat_orphan", "space_1"],
		"Add space makes one the same way")
	_check(WindowOpener.find_scene(host, PLACE_SCENE, "space:Realm/Island/space_1") != null,
		"and opens the window where its id is given")
	_remove_child(child_location.form, 3)
	yield(get_tree(), "idle_frame")
	_check(_child_texts(child_location.form) == ["Boat_000", "Boat_001", "Boat_orphan"],
		"and a space nothing names is removed when its row is picked and Remove is pressed")
	_close_all(host)
	yield(get_tree(), "idle_frame")

	# A location's description is its own to type, and keeping the window writes
	# the prose beside the name: both are the record's fields, and one write
	# carries them.
	var described = _place(host, "location", {"region": 0, "location": 0}, session)
	_type(described.form, "Description", "A quiet island.")
	_check(described.has_draft(), "typing a location's description holds a draft")
	var described_kept = described.keep_draft()
	_check(described_kept.empty(), "and keeping it takes the prose")
	_check(str(session.doc["regions"][0]["locations"][0]["description"]) == "A quiet island.",
		"the tree holds what was typed")
	_check(str(session.doc["regions"][0]["locations"][0]["name"]) == "Island",
		"with the name it already had")
	described.close_now()
	yield(get_tree(), "idle_frame")

	# ============================================================
	# A draft, and what closing does with it
	# ============================================================
	window = _place(host, "space", {"region": 0, "location": 0, "space": 0}, session)
	form = window.form
	_type(form, "Text", "The game begins here.")
	_check(window.has_draft(), "typing says the window holds a change")
	_check(session.modified, "and marks the file's tree modified")
	_check(window.get_node("StatusBar/CommitRow/ModifiedLabel").visible,
		"with the mark on the window's own bar")
	_check(not window.confirm_close(), "closing before the change is kept asks first")
	var dialog = window.close_dialog
	_check(dialog.visible, "and the question is up")
	_check(dialog.get_ok().text == "Discard" and dialog.get_cancel().text == "Stay",
		"offering to discard the change, or to stay")
	_check(_button(dialog, "Keep changes") != null, "or to keep it")
	dialog.hide()
	var kept = window.keep_draft()
	_check(kept.empty(), "keeping the change takes what the form holds")
	_check(str(session.doc["regions"][0]["locations"][0]["spaces"][0]["text"])
		== "The game begins here.", "and the tree holds what was typed")
	_check(not window.has_draft(), "with the window no longer holding a draft")
	_check(window.confirm_close(), "so closing it now lets the window go")
	window.close_now()
	yield(get_tree(), "idle_frame")

	# Discarding leaves the tree as it stood.
	window = _place(host, "space", {"region": 0, "location": 0, "space": 0}, session)
	form = window.form
	_type(form, "Text", "Never written.")
	_check(window.has_draft(), "typing a second change holds a draft again")
	window._on_close_discard()
	yield(get_tree(), "idle_frame")
	_check(not is_instance_valid(window), "discarding takes the window away")
	_check(str(session.doc["regions"][0]["locations"][0]["spaces"][0]["text"])
		== "The game begins here.", "and leaves the tree as it was")
	_check(session.doc["regions"][0]["locations"][0]["spaces"][0]["id"] == "Boat_000",
		"with the record where it was")

	# ============================================================
	# What is typed is what the tree is given
	# ============================================================
	window = _place(host, "space", {"region": 0, "location": 0, "space": 0}, session)
	form = window.form
	_type(form, "Space", "Boat_010")
	_type(form, "Parameters", "Harbour\nDock")
	var kept_again = window.keep_draft()
	_check(kept_again.empty(), "keeping the id and the parameters takes them")
	_check(window.get_parent().window_title() == "Space - Boat_010",
		"the window's title follows the id it was given")
	_check(window_key_of(window) == "space:Realm/Island/Boat_010",
		"and the window it is now is keyed by that id")
	var space = session.doc["regions"][0]["locations"][0]["spaces"][0]
	_check(str(space["id"]) == "Boat_010", "the id typed is the id the record has")
	_check(session.doc["regions"][0]["locations"][0]["spaces"][1]["options"][0]["goto"] == "Boat_010",
		"and the choice that named it names it still")
	_check(space["actions"][0]["action_params"] == ["Harbour", "Dock"],
		"a parameter to a line is the list the record holds")
	window.close_now()
	yield(get_tree(), "idle_frame")

	# A destination picked in a choice row is the list the record is given.
	window = _place(host, "space", {"region": 0, "location": 0, "space": 0}, session)
	form = window.form
	_default_choice(form, "Boat_orphan")
	_check(window.has_draft(), "picking a destination is a change the window holds")
	_check(window.keep_draft().empty(), "keeping it takes the choice as it now stands")
	_check(str(session.doc["regions"][0]["locations"][0]["spaces"][0]["options"][0]["goto"])
		== "Boat_orphan", "which is the destination the record is given")
	window.close_now()
	yield(get_tree(), "idle_frame")

	# A choice that asks before it is offered says what it asks on its own row. The
	# condition is what tells three openings to one talk apart - a converted hub
	# offers the same words three times - so it is read on the row, and the fields
	# behind the words are a press away.
	session.doc["regions"][0]["locations"][0]["spaces"][0]["options"] = [
		{"label": "Look around", "goto": "Boat_001",
			"requires": {"occupant": "guard_1", "flag": "took_the_seal", "is": 1}},
		{"label": "Look around", "goto": "Boat_001",
			"requires": {"occupant": "guard_1", "flags": [
				{"flag": "took_the_seal", "is": 1}, {"flag": "left_the_key", "is": 0}]}}]
	window = _place(host, "space", {"region": 0, "location": 0, "space": 0}, session)
	form = window.form
	var asking = form.choice_rows[0]["condition"]
	_check(asking.summary() == "while guard_1 is here, if took_the_seal is 1",
		"a choice that asks something says what it asks on its own row")
	_check(asking.summary_button.text == asking.summary(),
		"which is the word the author reads there")
	_check(not asking.editor.visible, "with the fields behind the words until they are pressed")
	asking.summary_button.emit_signal("pressed")
	_check(asking.editor.visible, "and shown when the row is pressed")
	asking.summary_button.emit_signal("pressed")
	_check(form.choice_rows[1]["condition"].summary()
		== "while guard_1 is here, if took_the_seal is 1 and left_the_key is 0",
		"several tests read as the list they are, one row told from another by its own words")
	# Rewording the row leaves what it asks alone: the condition goes back as it came,
	# and the words that say it stay on the row.
	var reworded = form.choice_rows[0]["label"]
	reworded.text = "Sail on"
	reworded.emit_signal("text_changed", "Sail on")
	_check(window.keep_draft().empty(), "rewording a choice takes the new word")
	var kept_choice = session.doc["regions"][0]["locations"][0]["spaces"][0]["options"][0]
	_check(str(kept_choice["label"]) == "Sail on", "with the label the author typed")
	_check(str(kept_choice["goto"]) == "Boat_001", "and the destination it goes to")
	_check(_json(kept_choice.get("requires", {}))
		== _json({"occupant": "guard_1", "flag": "took_the_seal", "is": 1}),
		"and the condition the choice asks, put back in the spelling the file writes it in")
	_check(_json(session.doc["regions"][0]["locations"][0]["spaces"][0]["options"][1]["requires"])
		== _json({"occupant": "guard_1", "flags": [
			{"flag": "took_the_seal", "is": 1}, {"flag": "left_the_key", "is": 0}]}),
		"with the second row's several tests kept as the list they were read from")
	window.close_now()
	yield(get_tree(), "idle_frame")

	# What the author asks through the fields is what the record is given, and asking
	# nothing takes the condition out of the record rather than writing it empty.
	window = _place(host, "space", {"region": 0, "location": 0, "space": 0}, session)
	form = window.form
	asking = form.choice_rows[0]["condition"]
	_ask(asking, "harbourmaster", ConditionField.VISITED_FIRST,
		[{"flag": "took_the_seal", "is": 1}])
	_check(window.has_draft(), "asking something of a choice is a change the window holds")
	_check(asking.summary() == "on a first arrival, while harbourmaster is here, if took_the_seal is 1",
		"and the row says what is now asked, in the order the fields are read")
	_check(window.keep_draft().empty(), "keeping it takes what was asked")
	_check(_json(session.doc["regions"][0]["locations"][0]["spaces"][0]["options"][0]["requires"])
		== _json({"occupant": "harbourmaster", "flag": "took_the_seal", "is": 1, "visited": false}),
		"and the record states the person, the one test and the first arrival")
	window.close_now()
	yield(get_tree(), "idle_frame")

	window = _place(host, "space", {"region": 0, "location": 0, "space": 0}, session)
	form = window.form
	_ask(form.choice_rows[0]["condition"], "", ConditionField.VISITED_ANY, [])
	_check(window.keep_draft().empty(), "a choice asked nothing again is kept as it stands")
	_check(not session.doc["regions"][0]["locations"][0]["spaces"][0]["options"][0].has("requires"),
		"and the key is gone from the record rather than left asking nothing")
	window.close_now()
	yield(get_tree(), "idle_frame")

	# An action's condition is the same row in the same words: a converted room's
	# arrival is three openings, each asking something the one before it did not.
	var arrival = [
		{"action": "StartConversation",
			"action_params": ["p1d10seb_dialog1", "e18"],
			"requires": {"occupant": "p1D10Sebastian", "flag": "iGoneToBoat", "is": 1,
				"visited": false}},
		{"action": "StartConversation",
			"action_params": ["p1d10seb_dialog1", "e17"],
			"requires": {"occupant": "p1D10Sebastian", "flags": [
				{"flag": "iTalkedToSebastian", "is": 1}, {"flag": "iGoneToBoat", "is": 0}],
				"visited": false}},
		{"action": "StartConversation",
			"action_params": ["p1d10seb_dialog1", "e00"],
			"requires": {"occupant": "p1D10Sebastian", "flags": [
				{"flag": "iGoneToBoat", "is": 0}, {"flag": "iTalkedToSebastian", "is": 0}],
				"visited": false}},
	]
	var camp = session.doc["regions"][0]["locations"][0]["spaces"][0]
	var was_running = camp["actions"]
	camp["actions"] = arrival.duplicate(true)
	window = _place(host, "space", {"region": 0, "location": 0, "space": 0}, session)
	form = window.form
	_check(form.action_rows.size() == 3, "a room's arrival is a row to an action")
	_check(form.action_rows[0]["condition"].summary()
		== "on a first arrival, while p1D10Sebastian is here, if iGoneToBoat is 1",
		"each row saying what its action asks before it runs")
	_check(form.action_rows[2]["condition"].summary()
		== "on a first arrival, while p1D10Sebastian is here,"
		+ " if iGoneToBoat is 0 and iTalkedToSebastian is 0",
		"so the three openings to one talk are told apart on the rows themselves")
	# Kept as they stand, the rows go back as the file wrote them, in the file's
	# order: one test as `flag` with `is`, several as `flags`.
	_check(_json(form._actions_value()) == _json(arrival),
		"and going back as the file wrote them, in the order the game runs them")
	# What is asked on one row is written for that row alone: the others keep theirs.
	_ask(form.action_rows[1]["condition"], "p1D10Sebastian", ConditionField.VISITED_LATER,
		[{"flag": "iTalkedToSebastian", "is": 1}, {"flag": "iGoneToBoat", "is": 1}])
	_check(window.has_draft(), "asking something else of one action is a change the window holds")
	_check(window.keep_draft().empty(), "keeping the arrival takes the rows in order")
	_check(str(camp["actions"][0]["action_params"][1]) == "e18",
		"with the first action where it stood")
	_check(_json(camp["actions"][1]["requires"])
		== _json({"occupant": "p1D10Sebastian", "flags": [
			{"flag": "iTalkedToSebastian", "is": 1}, {"flag": "iGoneToBoat", "is": 1}],
			"visited": true}),
		"the second asked what the author asked of it")
	_check(_json(camp["actions"][2]["requires"]) == _json(arrival[2]["requires"]),
		"and the third left as it was read")
	window.close_now()
	yield(get_tree(), "idle_frame")

	# A row taken out and put back takes a condition of its own: the natural way to
	# change an action is not the way to lose what it asks.
	window = _place(host, "space", {"region": 0, "location": 0, "space": 0}, session)
	form = window.form
	_button(form.action_rows[1]["line"], "Remove").emit_signal("pressed")
	_check(form.action_rows.size() == 2, "an action row taken out leaves the others")
	_button(form, "Add action").emit_signal("pressed")
	_check(form.action_rows.size() == 3, "and one put back joins them")
	_pick_verb(form.action_rows[2], "SetFlag")
	_ask(form.action_rows[2]["condition"], "", ConditionField.VISITED_ANY,
		[{"flag": "the_boat_left", "is": 1}])
	_check(window.keep_draft().empty(), "the arrival as it now stands is kept")
	_check(camp["actions"].size() == 3, "with a row to an action still")
	_check(_json(camp["actions"][2])
		== _json({"action": "SetFlag", "action_params": [], "requires":
			{"flag": "the_boat_left", "is": 1}}),
		"the row put back stating the action and the condition it was given")
	_check(_json(camp["actions"][0]["requires"]) == _json(arrival[0]["requires"]),
		"the row that was not touched keeping what it asked")
	camp["actions"] = was_running
	window.close_now()
	yield(get_tree(), "idle_frame")

	# A destination naming no space is marked, and its Open has nowhere to go: the
	# id is kept as the file writes it rather than rewritten.
	session.doc["regions"][0]["locations"][0]["spaces"][0]["options"] = [
		{"label": "Nowhere", "goto": "Ghost_999"}]
	window = _place(host, "space", {"region": 0, "location": 0, "space": 0}, session)
	form = window.form
	_check(form.choice_rows[0]["mark"].visible,
		"a destination naming no space says so beside it")
	_check(form.choice_rows[0]["open"].disabled,
		"with Open disabled, since there is no space to open")
	session.doc["regions"][0]["locations"][0]["spaces"][0]["options"] = [
		{"label": "Look around", "goto": "Boat_001"}]
	window.close_now()
	yield(get_tree(), "idle_frame")

	# ============================================================
	# The tree moving under the window
	# ============================================================
	window = _place(host, "space", {"region": 0, "location": 0, "space": 0}, session)
	form = window.form
	api.set_space(session.doc, "Boat_010", {"text": "Changed in another window."})
	session.emit_signal("regions_changed", "Boat_010")
	yield(get_tree(), "idle_frame")
	_check(_widget(form, "Text").text == "Changed in another window.",
		"a change made in another window is read into an open one")
	_check(not window.has_draft(), "which does not make the window hold a draft")

	# The address is re-resolved from what names the place, so a place inserted
	# above it is not a different place.
	session.doc["regions"].insert(0, {"name": "First", "description": "", "locations": []})
	session.emit_signal("regions_changed", "")
	yield(get_tree(), "idle_frame")
	_check(int(window.at.get("region", -1)) == 1, "a place inserted above the window's moves its address")
	_check(_typed(form, "Space") == "Boat_010", "without it becoming a different place")
	session.doc["regions"].remove(0)
	session.emit_signal("regions_changed", "")
	yield(get_tree(), "idle_frame")

	# A place taken out of the tree is gone: with nothing typed the window goes with
	# it, and with a draft it stays to say so.
	var spare = api.add_space(session.doc, {"region": 0, "location": 1}, "Spare_000")
	_check(spare.ok, "the fixture gains a spare space")
	var spare_at = {"region": 0, "location": 1, "space": 1}
	var spare_window = _place(host, "space", spare_at, session)
	_check(not spare_window.has_draft(), "opened on the spare space with nothing typed")
	var gone = api.remove_place(session.doc, spare_at)
	_check(gone.ok, "which nothing points at, so it can go")
	session.emit_signal("regions_changed", "")
	yield(get_tree(), "idle_frame")
	_check(not is_instance_valid(spare_window), "a window on a place that is gone goes with it")

	var spare2 = api.add_space(session.doc, {"region": 0, "location": 1}, "Spare_001")
	_check(spare2.ok, "and another spare space is made")
	spare_window = _place(host, "space", spare_at, session)
	_type(spare_window.form, "Text", "Still being written.")
	spare_window.keep_draft()
	_type(spare_window.form, "Text", "Still being written, unsaved.")
	var gone2 = api.remove_place(session.doc, spare_at)
	_check(gone2.ok, "the spare space goes while the window holds a draft")
	session.emit_signal("regions_changed", "")
	yield(get_tree(), "idle_frame")
	_check(is_instance_valid(spare_window), "a window holding a draft is not taken away under it")
	_check(spare_window.status_label.text.find("not in the module any more") >= 0,
		"and its bar says the place is gone")
	var refused = spare_window.keep_draft()
	_check(not refused.empty() and str(refused[0]).find("not in the module any more") >= 0,
		"keeping it refuses in the same words")
	spare_window.close_now()
	yield(get_tree(), "idle_frame")

	# ============================================================
	# What the document refuses
	# ============================================================
	window = _place(host, "space", {"region": 0, "location": 0, "space": 0}, session)
	form = window.form
	_type(form, "Space", "Boat_orphan")
	_check(form.name_mark.visible
		and form.name_mark.text.find("already used by another space") >= 0,
		"the mark beside the row says so as it is typed: " + form.name_mark.text)
	_type(form, "Space", "  ")
	_check(form.name_mark.visible and form.name_mark.text.find("missing or empty") >= 0,
		"and a blank id is marked as no id at all")
	_type(form, "Space", "Boat_010")
	_check(not form.name_mark.visible, "while the record's own id is not a duplicate of itself")
	_type(form, "Space", "Boat_orphan")
	var problems = window.keep_draft()
	_check(not problems.empty(), "an id another space already has is refused")
	_check(str(problems[0]).find("already used") >= 0, "in the document's own words for it")
	_check(str(session.doc["regions"][0]["locations"][0]["spaces"][0]["id"]) == "Boat_010",
		"leaving the record under the id it had")
	_check(window.has_draft(), "with the window still holding what was typed")
	window._on_close_action("keep")
	yield(get_tree(), "idle_frame")
	_check(is_instance_valid(window), "and closing it keeping the refusal leaves it up to be corrected")
	_check(window.status_label.text.find("Not kept:") == 0, "with the bar saying it was not kept")
	window.close_now()
	yield(get_tree(), "idle_frame")

	# ============================================================
	# Moving a space to another location
	# ============================================================
	# A space's place in the tree is the document's, not the record's: the schema
	# gives a space no such field. The window reads where the space stands and opens
	# the document's own locations, and what the author picks is taken when the
	# window is kept, through the document's rule for it (RegionsDocument.move_space).
	# Nothing else has to follow - a choice names a space by id and a goto resolves
	# across the document - so the window's own work is to stand where the space now
	# stands, which is what lets it be edited on afterwards.
	window = _place(host, "space", {"region": 0, "location": 0, "space": 1}, session)
	form = window.form
	_check(form.location_label.text == "Realm / Island",
		"a space's window says where the space stands: " + form.location_label.text)
	_check(form.location_button.text == "Move...",
		"with the button that moves it beside the answer")
	_check(form.edited()["move"].empty(), "a window nothing was picked in asks for no move")
	var move_menu = form.location_button.get_popup()
	var places = []
	for index in range(move_menu.get_item_count()):
		places.append(move_menu.get_item_text(index))
	_check(places == ["Realm / Island", "Realm / Sea", "Harbour / Dock"],
		"the list is every location the document holds, named by its region and its own name: "
		+ str(places))
	_check(move_menu.is_item_checked(0) and move_menu.is_item_disabled(0),
		"the one the space stands in is ticked, and is not somewhere to move to")
	_check(not move_menu.is_item_checked(2) and not move_menu.is_item_disabled(2),
		"and another can be picked")
	_check(not window.has_draft(), "reading where a space stands is not an edit")
	move_menu.emit_signal("id_pressed", 2)
	_check(form.location_label.text == "Harbour / Dock",
		"picking a location reads back on the row")
	_check(JSON.print(form.edited()["move"]) == JSON.print({"region": 1, "location": 0}),
		"and the row hands the location over with the rest of what the form holds")
	_check(window.has_draft(), "which is a change the window holds until it is kept")
	_check(window.keep_draft().empty(), "and keeping takes")
	var docked = session.doc["regions"][1]["locations"][0]["spaces"]
	_check(docked.size() == 2 and str(docked[1]["id"]) == "Boat_001",
		"the space is in the location it was moved to, with what it holds")
	_check(str(docked[1]["text"]) == "The boat rocks."
		and str(docked[1]["options"][0]["label"]) == "Back",
		"the prose and the choices it held going with it")
	_check(session.doc["regions"][0]["locations"][0]["spaces"].size() == 2,
		"and is not in the one it came from any more")
	_check(JSON.print(window.at) == JSON.print({"region": 1, "location": 0, "space": 1}),
		"the window stands where the space now stands: " + str(window.at))
	_check(window.get_parent().window_title() == "Space - Boat_001",
		"still titled for the space rather than for the place")
	_check(window_key_of(window) == "space:Harbour/Dock/Boat_001",
		"so that a row in its new home asks for this window rather than a second one")
	_check(form.location_label.text == "Harbour / Dock", "and the row reads where it stands now")
	_check(str(api.links_of(session.doc, "Boat_001")["incoming"][0]["id"]) == "Boat_010",
		"the choice that names it names it still: a goto names a space wherever it stands")

	# And home again: the list read a second time ticks where the space stands now,
	# and the location it came from holds it at the end of its spaces.
	move_menu = form.location_button.get_popup()
	_check(move_menu.is_item_checked(2) and move_menu.is_item_disabled(2),
		"the list read again ticks the location the space is in")
	_check(not move_menu.is_item_checked(0), "and not the one it came from")
	move_menu.emit_signal("id_pressed", 0)
	_check(window.keep_draft().empty(), "and it goes back to where it came from")
	_check(_space_ids(session.doc["regions"][0]["locations"][0]["spaces"])
		== ["Boat_010", "Boat_orphan", "Boat_001"], "at the end of that location's spaces")
	_check(session.doc["regions"][1]["locations"][0]["spaces"].size() == 1,
		"leaving the location it was moved to as it was")
	_check(window.status_label.text == "Editing Boat_001", "with the bar saying what it is on")
	window.close_now()
	yield(get_tree(), "idle_frame")

	# ============================================================
	# The keys the two doors open a window under
	# ============================================================
	_check(PlaceEditor.window_key("region", {"region": 0}, session.doc) == "region:Realm",
		"a region is keyed by its name")
	_check(PlaceEditor.window_key("location", {"region": 0, "location": 0}, session.doc)
		== "location:Realm/Island", "a location by its region and its own name")
	_check(PlaceEditor.window_key("space", {"region": 0, "location": 0, "space": 0}, session.doc)
		== "space:Realm/Island/Boat_010", "a space by its region, its location and its id")
	_check(PlaceEditor.window_key("region", {"region": 99}, session.doc) == "region:?",
		"a place the document does not hold has a key of its own rather than another place's")

	# ============================================================
	# Opened on its own, the way the module tree opens it
	# ============================================================
	var lone_host = Control.new()
	lone_host.rect_size = Vector2(1400, 900)
	add_child(lone_host)
	window = _place(lone_host, "region", {"region": 0})
	form = window.form
	_check(window.session != null and window.session.path == path,
		"opened with no session in hand, the window reads the current module itself")
	_check(ItemSession.find(lone_host, path) == window.session,
		"and the file's session is the one it read, held where the next window finds it")
	_check(_typed(form, "Region") == "Realm", "showing the place it was opened on")
	_type(form, "Region", "harbour")
	_check(form.name_mark.visible
		and form.name_mark.text.find("already used by another region") >= 0,
		"a name another region holds is marked as it is typed, without case")
	# The same place asked for again is the node this window already holds: what is
	# typed is not filled over.
	_type(form, "Region", "Ongoing")
	window.show_place("region", {"region": 0})
	_check(_typed(form, "Region") == "Ongoing" and window.has_draft(),
		"asking for the same place again keeps the window's typing rather than refilling over it")
	window.close_now()
	yield(get_tree(), "idle_frame")

	# ============================================================
	# What a space holds: the people standing in it, the things placed in it
	# ============================================================
	CurrentModule.open(placed_path)
	var placed_session = ItemSession.new()
	_check(placed_session.open(placed_path), "the placement fixture reads")
	var placed_window = _place(host, "space", {"region": 0, "location": 0, "space": 0}, placed_session)
	var placed = placed_window.form
	var people = placed.placement_tables[0]
	var things = placed.placement_tables[1]
	_check(str(people["kind"]) == "person" and str(things["kind"]) == "thing",
		"a space's form lists the people standing in it and the things placed in it")
	_check(people["count"].text == "1" and things["count"].text == "2",
		"each heading counting the rows under it, a container's contents included")
	# The people and the things are listed in the same table the places are listed
	# in, with the same headings and a row picked when the table is filled. A row is
	# a door to that placement's own window rather than a form under the table.
	_check(_table_texts(people["table"]) == [["Guard_01", "guardbody"]],
		"the person listed in the same table the places are listed in")
	_check(people["table"].column_titles_visible
		and people["table"].get_column_title(0) == "Person"
		and people["table"].get_column_title(1) == "Template",
		"with the table's headings over the person and the template they were placed from")
	_check(_table_texts(things["table"]) == [["quiver", ""], ["arrow", "10"]],
		"and the things, with what the container holds nested under it")
	_check(things["table"].get_column_title(0) == "Thing"
		and things["table"].get_column_title(1) == "Quantity",
		"counted in a column of its own")
	_check(not people["empty"].visible and not things["empty"].visible,
		"nothing said about an empty list where there are rows")
	_check(people["table"].selected_index() == 0 and not people["edit"].disabled
		and not people["remove"].disabled,
		"the first row picked, with Edit and Remove standing for it")
	_check(not people["add"].disabled, "and Add standing for a new person")

	# A row is a door: a double-click or Enter - and Edit - opens the person's own
	# window, the same one the module tree's holdings row opens, so a person is one
	# window whichever door asked.
	_activate_table_row(people["table"], 0)
	yield(get_tree(), "idle_frame")
	var person_at = {"region": 0, "location": 0, "space": 0, "path": ["occupants", 0]}
	var person_key = PlaceEditor.placement_key("person", person_at, placed_session.doc)
	var person_panel = WindowOpener.find_scene(host, PLACEMENT_SCENE, person_key)
	_check(person_panel != null, "a person's row opens that person's window")
	_check(person_panel != null and person_panel.window_title() == "Person - Guard_01",
		"titled by the tag the module places them under")
	var person = person_panel.get_node("placement_editor") if person_panel != null else null
	_check(person.form.tag_edit.text == "Guard_01", "showing the tag the module looks them up by")
	_check(not person.form.name_mark.visible,
		"and the mark beside it says nothing, their own tag being their own")
	_check(person.form.creature_picker["picker"].text == "guardbody",
		"and the creature they were placed from")
	_check(person.form.creature_picker["picker"] is OptionButton,
		"drawn as a picker, as a choice's destination is")
	_check(not person.form.creature_picker["mark"].visible,
		"which the module defines, so nothing is marked")
	_check(person.form.placement_name.text == "Guard",
		"and the name their placement carries over the definition")
	_check(person.form.appearance_edit.text == "a black panther",
		"and what the source says they look like, which a name does not say")
	_check(person.form.conversation_picker["picker"].text == "guardtalk",
		"and their conversation, picked from the document's")
	_check(not person.form.conversation_picker["mark"].visible,
		"which the spaces hold, so nothing is marked")
	_check(person.form.conversation_picker["picker"].get_popup().get_item_count() == 3,
		"the picker offering the empty answer and both conversations the document holds")
	_check(not person.form.conversation_picker["open"].disabled,
		"with Open having somewhere to go")
	# A definition picker is fitted to the ids its own menu offers, as a choice's
	# destination is: as wide as the widest of them, so the id is read whole rather
	# than cut to a few letters. The fit waits for the form to be laid out.
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	var creature_picker = person.form.creature_picker["picker"]
	var creature_room = _widest_item(creature_picker)
	_check(creature_picker.rect_min_size.x >= creature_room
		and creature_picker.rect_min_size.x < creature_room + 40.0,
		"a definition picker is as wide as the widest id its menu offers")
	var talk_picker = person.form.conversation_picker["picker"]
	var talk_room = _widest_item(talk_picker)
	_check(talk_picker.rect_min_size.x >= talk_room
		and talk_picker.rect_min_size.x < talk_room + 40.0,
		"a conversation's as wide as the widest resref its menu offers")

	# Open follows the reference to the conversation's own window, joined to the
	# same session, titled for the conversation it is.
	person.form.conversation_picker["open"].emit_signal("pressed")
	var talk_window = WindowOpener.find_scene(host, TALK_SCENE, "conversation:guardtalk")
	_check(talk_window != null, "Open opens the conversation's window")
	_check(talk_window != null
		and talk_window.window_title() == "Conversation - guardtalk",
		"titled for the conversation it is on")
	if talk_window != null:
		talk_window.free()

	# The creature and the item a placement was made from are references too: each
	# picker carries Open, and it raises the window on that definition, keyed and
	# titled as the module tree's rows open it.
	person.form.creature_picker["open"].emit_signal("pressed")
	var creature_window = WindowOpener.find_scene(host, CREATURE_SCENE, "guardbody")
	_check(creature_window != null, "Open opens the creature template's window")
	_check(creature_window != null and creature_window.window_title() == "Creature template - guardbody",
		"titled for the template it is on")
	if creature_window != null:
		creature_window.free()

	# A person's kit is a list of things in that person's own window, each row a door
	# to the thing's window in turn.
	var kit = person.form.placement_tables[0]
	_check(str(kit["kind"]) == "thing" and _table_texts(kit["table"]) == [["sword", "1"]],
		"their kit is a list of things in the same table, holding what they start with")
	_check(kit["table"].get_column_title(0) == "Thing"
		and kit["table"].get_column_title(1) == "Quantity",
		"counted in a column of its own")
	_activate_table_row(kit["table"], 0)
	yield(get_tree(), "idle_frame")
	var kit_key = PlaceEditor.placement_key("thing",
		{"region": 0, "location": 0, "space": 0, "path": ["occupants", 0, "provisions", 0]},
		placed_session.doc)
	var kit_panel = WindowOpener.find_scene(host, PLACEMENT_SCENE, kit_key)
	_check(kit_panel != null and kit_panel.window_title() == "Thing - sword",
		"a kit row opens the thing's window, nested under the person")
	if kit_panel != null:
		kit_panel.get_node("placement_editor").close_now()
	person.close_now()
	yield(get_tree(), "idle_frame")

	# The thing placed in the space is a row of its own, with what it holds nested
	# under it; its window is the thing's fields and a list of its contents.
	_activate_table_row(things["table"], 0)
	yield(get_tree(), "idle_frame")
	var thing_at = {"region": 0, "location": 0, "space": 0, "path": ["provisions", 0]}
	var thing_key = PlaceEditor.placement_key("thing", thing_at, placed_session.doc)
	var thing_panel = WindowOpener.find_scene(host, PLACEMENT_SCENE, thing_key)
	_check(thing_panel != null and thing_panel.window_title() == "Thing - quiver",
		"a thing's row opens the thing's window")
	var thing = thing_panel.get_node("placement_editor") if thing_panel != null else null
	_check(thing.form.item_picker["picker"].text == "quiver",
		"naming the definition it was placed from")
	_check(not thing.form.item_picker["mark"].visible,
		"and nothing marked against an id the module defines")
	_check(not thing.form.item_picker["open"].disabled,
		"with Open having somewhere to go")
	var thing_contents = thing.form.placement_tables[0]
	_check(_table_texts(thing_contents["table"]) == [["arrow", "10"]],
		"with what the container holds listed in its own window")
	var item_picker = thing.form.item_picker["picker"]
	var item_room = _widest_item(item_picker)
	_check(item_picker.rect_min_size.x >= item_room
		and item_picker.rect_min_size.x < item_room + 40.0,
		"an item's picker is as wide as the widest id the items section holds")
	# A quantity box is as wide as the word it says when it is empty, in the type it
	# is drawn with rather than a number fixed here: drawn larger, it grows with the
	# word instead of cutting it to "quantit".
	var quantity_box = thing.form.quantity_edit
	var small_face = quantity_box.get_font("font")
	var word = small_face.get_string_size("quantity").x
	_check(quantity_box.rect_min_size.x >= word,
		"a quantity box is as wide as the word it says when it is empty")
	var big_face = DynamicFont.new()
	big_face.font_data = load(UiScale.FONT_PATH)
	big_face.size = 28
	quantity_box.add_font_override("font", big_face)
	thing.form.refit()
	var big_word = big_face.get_string_size("quantity").x
	_check(big_word > word and quantity_box.rect_min_size.x >= big_word,
		"drawn in a larger type, the box is fitted to the word in that type")
	quantity_box.add_font_override("font", small_face)
	thing.form.refit()
	thing.form.item_picker["open"].emit_signal("pressed")
	var item_window = WindowOpener.find_scene(host, ITEM_SCENE, "quiver")
	_check(item_window != null, "Open beside a thing's definition opens the item's window")
	_check(item_window != null and item_window.window_title() == "Item - quiver",
		"titled for the definition it is on")
	if item_window != null:
		item_window.free()
	thing.close_now()
	yield(get_tree(), "idle_frame")

	# A record naming a definition the module does not hold is kept and marked
	# beside the id it names rather than being rewritten: the author may be working
	# ahead of the definition, and the save is what refuses it.
	placed_session.doc["regions"][0]["locations"][0]["spaces"][0]["provisions"].append(
		{"id": "mystery"})
	var mystery = _placement(host, "thing",
		{"region": 0, "location": 0, "space": 0, "path": ["provisions", 1]}, placed_session)
	_check(mystery.form.item_picker["picker"].text == "mystery",
		"a thing placed from an undefined id is shown as the file names it")
	_check(mystery.form.item_picker["mark"].visible,
		"marked beside it as not in the module")
	_check(mystery.form.item_picker["open"].disabled,
		"with Open disabled, since the module defines nothing to open")
	mystery.close_now()
	yield(get_tree(), "idle_frame")

	# Typing writes the record where it sits: each placement is its own window's,
	# and keeping one writes it onto the tree the space's lists read.
	var arrow = _placement(host, "thing",
		{"region": 0, "location": 0, "space": 0, "path": ["provisions", 0, "contents", 0]},
		placed_session)
	_type(arrow.form, "Quantity", "5")
	_check(arrow.has_draft(), "typing a quantity holds a draft in the thing's window")
	_check(arrow.keep_draft().empty(), "and keeping it takes the number")
	var held_space = placed_session.doc["regions"][0]["locations"][0]["spaces"][0]
	_check(int(held_space["provisions"][0]["contents"][0]["quantity"]) == 5,
		"the quantity typed over the one the file held")
	arrow.close_now()
	yield(get_tree(), "idle_frame")

	# Add inside a container appends a record and opens its window; a thing picked
	# there is what the container holds.
	var quiver = _placement(host, "thing",
		{"region": 0, "location": 0, "space": 0, "path": ["provisions", 0]}, placed_session)
	var held_contents = quiver.form.placement_tables[0]
	_check(held_contents["count"].text == "1", "the container counts what it holds")
	held_contents["add"].emit_signal("pressed")
	yield(get_tree(), "idle_frame")
	var inside_key = PlaceEditor.placement_key("thing",
		{"region": 0, "location": 0, "space": 0, "path": ["provisions", 0, "contents", 1]},
		placed_session.doc)
	var inside_panel = WindowOpener.find_scene(host, PLACEMENT_SCENE, inside_key)
	_check(inside_panel != null, "Add inside appends a row and opens that thing's window")
	var inside = inside_panel.get_node("placement_editor") if inside_panel != null else null
	_pick(inside.form.item_picker, "coin")
	_check(inside.keep_draft().empty(), "a thing picked in it is kept")
	_check(str(held_space["provisions"][0]["contents"][1]["id"]) == "coin",
		"and the container holds what was put in it")
	inside.close_now()
	quiver.close_now()
	yield(get_tree(), "idle_frame")

	# A thing added to the space itself, and a person, come the same way: the space's
	# list makes the record and the placement's window writes it.
	placed = placed_window.form
	things = placed.placement_tables[1]
	things["add"].emit_signal("pressed")
	yield(get_tree(), "idle_frame")
	var lamp_key = PlaceEditor.placement_key("thing",
		{"region": 0, "location": 0, "space": 0, "path": ["provisions", 2]},
		placed_session.doc)
	var lamp_panel = WindowOpener.find_scene(host, PLACEMENT_SCENE, lamp_key)
	_check(lamp_panel != null, "Add thing makes a row and opens the new thing's window")
	var lamp = lamp_panel.get_node("placement_editor") if lamp_panel != null else null
	_pick(lamp.form.item_picker, "lamp")
	_check(lamp.keep_draft().empty(), "a definition picked there is kept")
	_check(str(held_space["provisions"][2]["id"]) == "lamp", "and the space holds it")
	lamp.close_now()
	yield(get_tree(), "idle_frame")

	placed = placed_window.form
	people = placed.placement_tables[0]
	people["add"].emit_signal("pressed")
	yield(get_tree(), "idle_frame")
	var walker_key = PlaceEditor.placement_key("person",
		{"region": 0, "location": 0, "space": 0, "path": ["occupants", 1]},
		placed_session.doc)
	var walker_panel = WindowOpener.find_scene(host, PLACEMENT_SCENE, walker_key)
	_check(walker_panel != null, "Add person makes a row and opens the new person's window")
	var walker = walker_panel.get_node("placement_editor") if walker_panel != null else null
	# A tag names one person across the module (ModuleSchemas.md §7 q10), so a tag
	# another person already holds is marked as it is typed, before the document
	# refuses it on keep.
	_type(walker.form, "Tag", "Guard_01")
	_check(walker.form.name_mark.visible
		and walker.form.name_mark.text.find("already used by another person") >= 0,
		"the mark beside the tag says so as it is typed: " + walker.form.name_mark.text)
	_type(walker.form, "Tag", "")
	_check(walker.form.name_mark.visible
		and walker.form.name_mark.text.find("missing or empty") >= 0,
		"and a blank tag is marked as no tag at all")
	_type(walker.form, "Tag", "Walker")
	_pick(walker.form.creature_picker, "guardbody")
	_type(walker.form, "Appearance", "a black panther")
	_check(walker.has_draft(), "what was added and typed is a change the window holds")
	_check(walker.keep_draft().empty(), "keeping it takes the person")
	_check(held_space["provisions"][0]["contents"].size() == 2, "the container holds both things inside it")
	_check(str(held_space["provisions"][0]["contents"][1]["id"]) == "coin", "the one added inside it")
	_check(str(held_space["provisions"][0]["note"]) == "kept",
		"with a key the window does not draw riding through the record")
	_check(str(held_space["occupants"][1]["id"]) == "Walker"
		and str(held_space["occupants"][1]["creature"]) == "guardbody",
		"the second person placed from the creature picked")
	_check(not held_space["occupants"][1].has("name"),
		"with the words that were left blank absent rather than empty")
	_check(str(held_space["occupants"][1].get("appearance", "")) == "a black panther",
		"and what the author typed about how they look written on the record")
	walker.close_now()
	yield(get_tree(), "idle_frame")

	# Emptying both lists leaves the space saying nothing about what is in it: the
	# keys go rather than being written as lists holding nothing.
	placed = placed_window.form
	people = placed.placement_tables[0]
	while people["table"].row_count() > 0:
		_select_table_row(people["table"], 0)
		people["remove"].emit_signal("pressed")
		yield(get_tree(), "idle_frame")
		placed = placed_window.form
		people = placed.placement_tables[0]
	things = placed.placement_tables[1]
	while things["table"].row_count() > 0:
		_select_table_row(things["table"], 0)
		things["remove"].emit_signal("pressed")
		yield(get_tree(), "idle_frame")
		placed = placed_window.form
		things = placed.placement_tables[1]
	# Every write refills the form, so both lists are read again from the form as
	# it stands rather than from the tables the loops emptied.
	placed = placed_window.form
	people = placed.placement_tables[0]
	things = placed.placement_tables[1]
	_check(people["table"].row_count() == 0 and things["table"].row_count() == 0,
		"Remove takes every row out, with what it held")
	_check(not held_space.has("occupants") and not held_space.has("provisions"),
		"which erases the keys rather than leaving a space saying it holds nothing")
	_check(people["empty"].visible and things["empty"].visible,
		"and each list says to press Add where it holds nothing")

	# A person carrying a conversation the document does not hold is shown and
	# marked rather than rewritten: the name the file was written with is kept, and
	# Open has nowhere to go until the spaces it names are there.
	held_space["occupants"] = [
		{"id": "Ghost_01", "creature": "guardbody", "conversation": "ghosttalk"}]
	var ghost = _placement(host, "person",
		{"region": 0, "location": 0, "space": 0, "path": ["occupants", 0]}, placed_session)
	_check(ghost.form.conversation_picker["picker"].text == "ghosttalk",
		"a conversation the document does not hold is shown as the file names it")
	_check(ghost.form.conversation_picker["mark"].visible,
		"and marked beside the picker")
	_check(ghost.form.conversation_picker["open"].disabled,
		"with Open disabled, since there is nowhere to go")
	ghost.close_now()
	yield(get_tree(), "idle_frame")
	held_space.erase("occupants")

	# A person with a tag and no creature is refused where the document refuses it.
	placed = placed_window.form
	people = placed.placement_tables[0]
	people["add"].emit_signal("pressed")
	yield(get_tree(), "idle_frame")
	var nameless_key = PlaceEditor.placement_key("person",
		{"region": 0, "location": 0, "space": 0, "path": ["occupants", 0]}, placed_session.doc)
	var nameless_panel = WindowOpener.find_scene(host, PLACEMENT_SCENE, nameless_key)
	_check(nameless_panel != null, "Add person opens the new person's window")
	var nameless = nameless_panel.get_node("placement_editor") if nameless_panel != null else null
	_type(nameless.form, "Tag", "Nameless")
	var refused_person = nameless.keep_draft()
	_check(not refused_person.empty() and str(refused_person[0]).find("creature") >= 0,
		"a person placed without a creature is refused")
	nameless._on_close_action("keep")
	yield(get_tree(), "idle_frame")
	_check(is_instance_valid(nameless) and nameless.status_label.text.find("Not kept:") == 0,
		"and closing the window keeping the refusal leaves it up to be corrected")
	nameless.close_now()
	yield(get_tree(), "idle_frame")
	_check(not held_space.has("occupants"),
		"closing it again takes the empty record out, leaving the space saying nothing")

	# A choice may lead into a conversation rather than a space. Its destination menu
	# lists each conversation the document holds as "Talk: <resref>"; picking one
	# shows an entry picker ("Opens the first entry" and every entry by the line it
	# opens with), and the record is given `conversation`, and `entry` when one is
	# named, instead of a goto. Open follows the choice into that conversation's own
	# window, as a person's does.
	placed = placed_window.form
	var talk_choice = placed.choice_rows[0]
	var direction_menu = talk_choice["destination"].get_popup()
	var directions = []
	for index in range(direction_menu.get_item_count()):
		directions.append(direction_menu.get_item_text(index))
	_check(directions.has("Talk: guardtalk") and directions.has("Talk: othertalk"),
		"a choice's destinations list the conversations the document holds")
	_check(not talk_choice["entry_picker"].visible,
		"with no entry picker while the choice leads to a space")
	_pick(talk_choice["destination"], "guardtalk")
	_check(talk_choice["entry_picker"].visible,
		"picking a conversation reveals the entry picker")
	var entry_menu = talk_choice["entry_picker"].get_popup()
	_check(entry_menu.get_item_count() == 2
		and entry_menu.get_item_text(0) == "Opens the first entry"
		and entry_menu.get_item_text(1) == "The guard looks up.",
		"which offers the first entry, then each entry by the line it opens with")
	_check(placed_window.keep_draft().empty(), "keeping it takes the choice as it now stands")
	var talk_row = held_space["options"][0]
	_check(str(talk_row.get("conversation", "")) == "guardtalk" and not talk_row.has("goto"),
		"the record names the conversation, and no space")
	_check(not talk_row.has("entry"), "with no entry named, so the talk opens on its first")
	yield(get_tree(), "idle_frame")
	placed = placed_window.form
	_pick(placed.choice_rows[0]["entry_picker"], "e00")
	_check(placed_window.keep_draft().empty(), "picking an entry is kept as well")
	_check(str(held_space["options"][0].get("entry", "")) == "e00",
		"the record naming the entry the talk opens on")
	yield(get_tree(), "idle_frame")
	placed = placed_window.form
	_check(not placed.choice_rows[0]["open"].disabled,
		"a conversation the document holds leaves Open somewhere to go")
	placed.choice_rows[0]["open"].emit_signal("pressed")
	var choice_talk = WindowOpener.find_scene(host, TALK_SCENE, "conversation:guardtalk")
	_check(choice_talk != null, "and Open opens the conversation's window")
	if choice_talk != null:
		choice_talk.free()
	placed_window.close_now()
	yield(get_tree(), "idle_frame")

	# A conversation the document does not hold is kept as the file names it, marked,
	# and has nowhere for Open to go: the author may be working ahead of the record.
	held_space["options"] = [{"label": "Ghost talk", "conversation": "ghosttalk"}]
	var ghost_choice = _place(host, "space", {"region": 0, "location": 0, "space": 0}, placed_session)
	var ghost_row = ghost_choice.form.choice_rows[0]
	_check(ghost_row["destination"].text == "Talk: ghosttalk",
		"a conversation the document does not hold is shown as the file names it")
	_check(ghost_row["mark"].visible, "and marked beside the picker")
	_check(ghost_row["open"].disabled, "with Open disabled, since there is nowhere to go")
	ghost_choice.close_now()
	yield(get_tree(), "idle_frame")

	# ============================================================
	# No module, and a file that cannot be read
	# ============================================================
	var empty_host = Control.new()
	add_child(empty_host)
	CurrentModule.close(false)
	window = _place(empty_host, "region", {"region": 0})
	_check(_typed(window.form, "Region") == "", "with no module the form is empty")
	_check(window.status_label.text.find("No module open") == 0, "and the bar says no module is open")
	_check(window.status_label.text.find("File > Open module") >= 0, "and where to open one")
	window.close_now()
	yield(get_tree(), "idle_frame")

	CurrentModule.open(bad)
	window = _place(empty_host, "region", {"region": 0})
	_check(window.status_label.text.find("Not loaded:") == 0,
		"a file that cannot be read is refused in the reader's own words")
	_check(_typed(window.form, "Region") == "", "with nothing drawn from it")
	window.close_now()
	yield(get_tree(), "idle_frame")

	print("--- %d failure(s) ---" % failures)
	if failures > 0:
		OS.exit_code = 1
	get_tree().quit()


# A place window in a panel of its own, opened the way both doors open it.
func _place(host: Node, kind: String, at: Dictionary, held = null):
	var panel = PANEL.instance()
	host.add_child(panel)
	var content = PLACE.instance()
	panel.add_child(content)
	content.show_place(kind, at, held)
	return content


# A placement window in a panel of its own, the way a row of a space's list or a
# holdings row of the module tree opens it.
func _placement(host: Node, kind: String, address: Dictionary, held, added := false):
	var panel = PANEL.instance()
	host.add_child(panel)
	var content = PLACEMENT.instance()
	panel.add_child(content)
	content.show_placement(kind, address, held, added)
	return content


func _close_all(host: Node) -> void:
	for scene in [PLACE_SCENE, PLACEMENT_SCENE]:
		for content in WindowOpener.all_scenes(host, scene):
			if content.has_method("close_now"):
				content.close_now()


# The key a window holds, as the app sets it when it opens or renames one.
func window_key_of(window: Node) -> String:
	return str(window.get_meta(WindowOpener.KEY_META, ""))


# Typing into a field the way a hand does: setting a widget's text from code says
# nothing to the form, so the signal the author's keystroke sends is sent too.
func _type(form: Node, name: String, text: String) -> void:
	var widget = _widget(form, name)
	if widget == null:
		return
	widget.text = text
	widget.emit_signal("text_changed", text)


# The first choice row pointed somewhere else, picked the way its menu picks one.
func _default_choice(form: Node, id: String) -> void:
	if form.choice_rows.empty():
		return
	_pick(form.choice_rows[0]["destination"], id)


# A condition asked of a row the way the author asks it (condition_field.gd): who
# has to be here, whether the row is asked of a first arrival or a later one, and a
# test for each flag the play-through must be carrying. Each field is set the way
# its own signal sets it, so what is read back is what the fields say.
func _ask(condition, occupant: String, visited: int, tests: Array) -> void:
	condition.occupant_edit.text = occupant
	condition.occupant_edit.emit_signal("text_changed", occupant)
	condition.visited_picker.select(visited)
	condition.visited_picker.emit_signal("item_selected", visited)
	while condition.test_rows.size() > tests.size():
		var last = condition.test_rows[condition.test_rows.size() - 1]
		_button(last["line"], "Remove").emit_signal("pressed")
	while condition.test_rows.size() < tests.size():
		_button(condition, "Add test").emit_signal("pressed")
	for index in range(tests.size()):
		var row = condition.test_rows[index]
		row["flag"].text = tests[index]["flag"]
		row["flag"].emit_signal("text_changed", tests[index]["flag"])
		row["holds"].value = tests[index]["is"]


# A verb picked on an action row's menu, the way the menu picks one.
func _pick_verb(row: Dictionary, verb: String) -> void:
	var picker = row["action"]
	for index in range(picker.get_item_count()):
		if str(picker.get_item_metadata(index)) != verb:
			continue
		picker.select(index)
		picker.emit_signal("item_selected", index)
		return


# A definition picked in a placement's menu, the way its own menu picks one. The
# form keeps a picker's row rather than the button itself, so either is taken.
func _pick(picker_data, id: String) -> void:
	var picker = picker_data["picker"] if typeof(picker_data) == TYPE_DICTIONARY else picker_data
	var popup = picker.get_popup()
	for index in range(popup.get_item_count()):
		var value = popup.get_item_metadata(index)
		var named = str(value.get("id", "")) if typeof(value) == TYPE_DICTIONARY else str(value)
		if named == id:
			popup.emit_signal("id_pressed", index)
			return


# The names on the rows of what a place holds below it, in order.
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


# What a table says, row by row at any depth, as [name, contents].
func _table_texts(table: Node) -> Array:
	var texts = []
	if table == null or table.get_root() == null:
		return texts
	var row = table.get_root().get_children()
	while row != null:
		_gather_table_texts(row, texts)
		row = row.get_next()
	return texts


func _gather_table_texts(row, texts: Array) -> void:
	texts.append([row.get_text(0), row.get_text(1)])
	var child = row.get_children()
	while child != null:
		_gather_table_texts(child, texts)
		child = child.get_next()


# One row picked in a table, the way a click picks it: the row's selection moving
# is what the table reports.
func _select_table_row(table: Node, index: int) -> void:
	var row = _table_row_of(table.get_root(), index)
	if row == null:
		return
	row.select(0)
	table.emit_signal("item_selected")


# A picked row opened, the way a double-click or Enter opens it: the table reports
# the pick again as an activation, and the window behind it opens that row's door.
func _activate_table_row(table: Node, index: int) -> void:
	_select_table_row(table, index)
	table.emit_signal("item_activated")


func _table_row_of(item, index: int):
	if item == null:
		return null
	if item.get_parent() != null and item.get_metadata(0) != null \
			and int(item.get_metadata(0)) == index:
		return item
	var child = item.get_children()
	while child != null:
		var found = _table_row_of(child, index)
		if found != null:
			return found
		child = child.get_next()
	return null


# One row of a place's table, picked and opened the way a doubled click or Enter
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


# The ids of a list of spaces, in document order.
func _space_ids(spaces: Array) -> Array:
	var ids = []
	for space in spaces:
		ids.append(str(space.get("id", "")))
	return ids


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


# The scroll bar of a kind that a passage box holds: the box keeps both and shows
# the one its lines need.
func _scroll_bar(edit: Node, kind: String) -> Control:
	for child in edit.get_children():
		if child.get_class() == kind:
			return child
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


# ============================================================
# The fixture
# ============================================================

func _module() -> Dictionary:
	return {
		"version": "module-schema-draft-1",
		"module": "Module_A",
		"system": "OPEND6",
		"_notes": [],
		"regions": [
			{"name": "Realm", "description": "A sea", "locations": [
				{"name": "Island", "description": "", "spaces": [
					_space("Boat_000", "The game begins.",
						[{"label": "Look around", "goto": "Boat_001"}], true),
					_space("Boat_001", "The boat rocks.",
						[{"label": "Back", "goto": "Boat_000"}]),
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


func _space(id: String, text: String, options: Array, start := false) -> Dictionary:
	var space = {"id": id, "actions": [{"action": "ShowText", "action_params": []}],
		"text": text, "options": options}
	if start:
		space["start"] = true
	return space


# The fixture with a destination longer than a third of the window's row, and a
# second choice beside it, so the one width a column takes can be checked against
# the row rather than against the widest id alone. A thing placed from an item id
# too long for its share gives a picker the same question to answer.
func _wide_module() -> Dictionary:
	var doc = _module()
	var spaces = doc["regions"][0]["locations"][0]["spaces"]
	var long_id = "Dock_000_at_the_end_of_a_very_long_pier"
	spaces[0]["options"] = [
		{"label": "The long way", "goto": long_id},
		{"label": "Back", "goto": "Boat_000"},
	]
	spaces.append(_space(long_id, "", []))
	var long_item = "the_lantern_the_pier_keeper_left_behind_for_the_winter_festival"
	doc["items"]["item_definitions"] = [{"id": long_item, "name": {"default": "Lantern"}}]
	spaces[0]["provisions"] = [{"id": long_item}]
	return doc


# The same module with the definitions placements may name, a person standing in
# the first space holding a thing, and two things placed there - one a container
# with something inside it, one naming a definition the module does not hold.
func _placed_module() -> Dictionary:
	var doc = _module()
	doc["regions"][0]["locations"][0]["spaces"][0]["occupants"] = [
		{"id": "Guard_01", "creature": "guardbody", "name": "Guard",
			"appearance": "a black panther", "conversation": "guardtalk",
			"provisions": [{"id": "sword", "quantity": 1}]}]
	doc["regions"][0]["locations"][0]["spaces"][0]["provisions"] = [
		{"id": "quiver", "note": "kept",
			"contents": [{"id": "arrow", "quantity": 10}]}]
	# The conversations a person may carry: each is a record of the conversations
	# section, and these are the two the placement fixture holds.
	doc["conversations"] = {"conversation_definitions": [
		{"id": "guardtalk", "entries": [
			{"id": "e00", "text": "The guard looks up.",
				"options": [{"label": "Farewell."}]},
		]},
		{"id": "othertalk", "entries": [
			{"id": "e00", "text": "The harbourmaster nods.",
				"options": [{"label": "Farewell."}]},
		]},
	]}
	doc["items"]["item_definitions"] = [
		{"id": "sword", "name": {"default": "Sword"}},
		{"id": "quiver", "name": {"default": "Quiver"}},
		{"id": "arrow", "name": {"default": "Arrow"}},
		{"id": "coin", "name": {"default": "Coin"}},
		{"id": "shield", "name": {"default": "Shield"}},
		{"id": "lamp", "name": {"default": "Lamp"}},
	]
	doc["creatures"]["creature_definitions"] = [
		{"id": "guardbody", "name": {"default": "Guard"}}]
	return doc


func _json(value) -> String:
	return JSON.print(value)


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


# The widest of a picker's own menu items, in the type the field is drawn in: the
# width the field has to show whole.
func _widest_item(picker: OptionButton) -> float:
	var font = picker.get_font("font")
	var widest = -1.0
	for index in range(picker.get_item_count()):
		widest = max(widest, font.get_string_size(picker.get_item_text(index)).x)
	return widest
