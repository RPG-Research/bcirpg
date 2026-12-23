#PLACE EDITOR TEST:
#	Checks the window a place is typed in: the one the Regions list opens on a row,
#	and the one the module tree's place rows open. A region, a location and a space
#	are each read into it the way the rows address them; what is typed is held as a
#	draft until the window is closed keeping it; closing asks when there is a draft
#	and goes without a word when there is not; keeping writes the tree through
#	RegionsDocument, refusing what the document refuses in its own words. Every
#	picker that names another record carries Open, and the suite follows each door
#	to the window it raises: a choice's destination, an item or a creature
#	placement, and a person's conversation.
#	It is opened here the way both doors open it - a panel holding the scene, with
#	the session in hand and, for the module tree's door, with none - so the session
#	the window joins or reads for itself is checked where a user would find it.
#	Run: godot3 --no-window --path Main res://test_scripts/place_editor_test.tscn

extends Node

const PLACE = preload("res://screens/regions_editor/place_editor.tscn")
const PlaceEditor = preload("res://screens/regions_editor/place_editor.gd")
const PANEL = preload("res://user_interface/PersistentWindow.tscn")
const ItemSession = preload("res://middleware/items/ItemSession.gd")
const Regions = preload("res://middleware/module/RegionsDocument.gd")
const WindowOpener = preload("res://user_interface/window_opener.gd")

const PLACE_SCENE := "res://screens/regions_editor/place_editor.tscn"
const ITEM_SCENE := "res://screens/wizards/item_creation/item_description.tscn"
const CREATURE_SCENE := "res://screens/creature_editor/creature_editor.tscn"

var failures = 0
var home = ""
var path = ""
var placed_path = ""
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
	bad = home + "/Bad.json"
	_write_json(path, _module())
	_write_json(placed_path, _placed_module())
	_write_text(bad, "{ not json")

	CurrentModule.open(path)
	var host = Control.new()
	host.rect_size = Vector2(1400, 900)
	add_child(host)
	var session = ItemSession.new()
	_check(session.open(path), "the fixture reads")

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
	_check(_typed(form, "Parameters") == "", "and says nothing where the action was given nothing")
	# The four the play-through's own state is changed by are offered beside the
	# ones the module's own prose is drawn with, since the picker is the schema's
	# own list of actions (RegionsDocument.ACTIONS).
	var action_picker = _widget(form, "Action")
	var offered = []
	for index in range(action_picker.get_item_count()):
		offered.append(str(action_picker.get_item_metadata(index)))
	for state_action in ["SetFlag", "MovePerson", "KillPerson", "DamagePlayer"]:
		_check(offered.has(state_action), "the picker offers %s" % state_action)
	_check(_widget(form, "Start").pressed, "and that the module starts here")
	_check(_typed(form, "Choices") == "1", "and how many choices it offers")
	_check(_choices(form) == ["Look around -> Boat_001"], "with each choice's destination named")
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
	_check(window.get_meta(ItemSession.SESSION_META) == session,
		"the window holds the session it was handed")
	_check(ItemSession.find(host, path) == session, "which is the file's one session")
	_check(window.get_parent().rect_min_size == window.MIN_SIZE, "the window keeps a minimum size")

	# A region and a location are their own windows, titled by where they sit.
	var region_window = _place(host, "region", {"region": 0}, session)
	var region_form = region_window.form
	_check(region_window.get_parent().window_title() == "Region - Realm",
		"a region's window is titled by its name")
	_check(_typed(region_form, "Region") == "Realm", "showing the name it is written by")
	_check(_typed(region_form, "Description") == "A sea", "and the description it already has")
	_check(region_form.child_count.text == "2", "counting the locations it is divided into")
	_check(_fields(region_form)["Spaces"] == "4", "and the spaces they hold between them")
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
	_check(_child_texts(child_form) == ["Island", "New location"],
		"Add location makes one under a name that is not taken")
	var made_panel = WindowOpener.find_scene(host, PLACE_SCENE, "location:Realm/New location")
	_check(made_panel != null and
		_typed(made_panel.get_node("place_editor").form, "Location") == "New location",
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
		["Boat_000", "Boat_001", "Boat_orphan", "New_space"],
		"Add space makes one the same way")
	_check(WindowOpener.find_scene(host, PLACE_SCENE, "space:Realm/Island/New_space") != null,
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
	_check(space["action_params"] == ["Harbour", "Dock"], "a parameter to a line is the list the record holds")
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

	# A choice that asks before it is offered keeps what it asks when the author
	# only reworks the row: the fields the form does not draw are not its to drop.
	session.doc["regions"][0]["locations"][0]["spaces"][0]["options"] = [
		{"label": "Look around", "goto": "Boat_001",
			"requires": {"occupant": "guard_1", "flag": "took_the_seal", "is": 1}}]
	window = _place(host, "space", {"region": 0, "location": 0, "space": 0}, session)
	form = window.form
	var reworded = form.choice_rows[0]["label"]
	reworded.text = "Sail on"
	reworded.emit_signal("text_changed", "Sail on")
	_check(window.keep_draft().empty(), "rewording a choice takes the new word")
	var kept_choice = session.doc["regions"][0]["locations"][0]["spaces"][0]["options"][0]
	_check(str(kept_choice["label"]) == "Sail on", "with the label the author typed")
	_check(str(kept_choice["goto"]) == "Boat_001", "and the destination it goes to")
	_check(_json(kept_choice.get("requires", {}))
		== _json({"occupant": "guard_1", "flag": "took_the_seal", "is": 1}),
		"and the condition the choice asks, which the form does not draw, going back as it came")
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
	_check(_typed(placed, "People") == "1", "the person standing here is a row, and the heading counts them")
	_check(placed.occupant_rows.size() == 1, "one row for the one person")
	_check(placed.occupant_rows[0]["tag"].text == "Guard_01",
		"with the tag the module placed them under")
	_check(placed.occupant_rows[0]["creature"]["picker"].text == "guardbody",
		"and the creature they were placed from")
	_check(not placed.occupant_rows[0]["creature"]["mark"].visible,
		"which the module defines, so nothing is marked")
	_check(placed.occupant_rows[0]["name"].text == "Guard",
		"and the name their placement carries over the definition")
	_check(placed.occupant_rows[0]["conversation"]["picker"].text == "guardtalk",
		"and their conversation, picked from the document's conversations")
	_check(not placed.occupant_rows[0]["conversation"]["mark"].visible,
		"which the spaces hold, so nothing is marked")
	_check(placed.occupant_rows[0]["conversation"]["picker"].get_popup().get_item_count() == 3,
		"the picker offers the empty answer and both conversations the document holds")
	_check(not placed.occupant_rows[0]["conversation_open"].disabled,
		"and Open has somewhere to go")

	# Open follows the reference to the conversation's first entry: its own place
	# window, joined to the same session, titled for the space it is.
	var talk_key = "space:Realm/Island/Boat_000__guardtalk_e00"
	placed.occupant_rows[0]["conversation_open"].emit_signal("pressed")
	var talk_window = WindowOpener.find_scene(host, PLACE_SCENE, talk_key)
	_check(talk_window != null, "Open opens the conversation's first entry")
	_check(talk_window != null
		and talk_window.window_title() == "Space - Boat_000__guardtalk_e00",
		"in a place window titled for it")
	if talk_window != null:
		talk_window.free()

	# The creature and the item a placement was made from are references too: each
	# picker carries Open, and it raises the window on that definition, keyed and
	# titled as the module tree's rows open it.
	_check(not placed.occupant_rows[0]["creature"]["open"].disabled,
		"Open beside the creature has somewhere to go")
	placed.occupant_rows[0]["creature"]["open"].emit_signal("pressed")
	var creature_window = WindowOpener.find_scene(host, CREATURE_SCENE, "guardbody")
	_check(creature_window != null, "Open opens the creature definition's window")
	_check(creature_window != null and creature_window.window_title() == "Creature - guardbody",
		"titled for the definition it is on")
	if creature_window != null:
		creature_window.free()
	_check(not placed.space_things[0]["item"]["open"].disabled,
		"Open beside a thing's definition has somewhere to go")
	placed.space_things[0]["item"]["open"].emit_signal("pressed")
	var item_window = WindowOpener.find_scene(host, ITEM_SCENE, "quiver")
	_check(item_window != null, "Open opens the item definition's window")
	_check(item_window != null and item_window.window_title() == "Item - quiver",
		"titled for the definition it is on")
	if item_window != null:
		item_window.free()
	_check(placed.occupant_rows[0]["things"].size() == 1, "and their kit, nested under them")
	_check(placed.occupant_rows[0]["things"][0]["item"]["picker"].text == "sword",
		"holding what they start with")
	_check(placed.space_things.size() == 1, "the thing placed in the space is a row")
	_check(placed.space_things[0]["item"]["picker"].text == "quiver",
		"naming the definition it was placed from")
	_check(placed.space_things[0]["contents"].size() == 1, "with what the container holds nested under it")
	_check(placed.space_things[0]["contents"][0]["item"]["picker"].text == "arrow", "named in its own row")
	_check(placed.space_things[0]["contents"][0]["quantity"].text == "10", "with how many")
	_check(not placed.space_things[0]["item"]["mark"].visible,
		"and nothing marked against an id the module defines")
	placed_window.close_now()
	yield(get_tree(), "idle_frame")

	# A record naming a definition the module does not hold is kept and marked
	# beside the id it names rather than being rewritten: the author may be working
	# ahead of the definition, and the save is what refuses it.
	placed_session.doc["regions"][0]["locations"][0]["spaces"][0]["provisions"].append({"id": "mystery"})
	placed_window = _place(host, "space", {"region": 0, "location": 0, "space": 0}, placed_session)
	placed = placed_window.form
	_check(placed.space_things.size() == 2, "a thing placed from an undefined id is a row too")
	_check(placed.space_things[1]["item"]["mark"].visible,
		"marked beside it as not in the module")
	_check(placed.space_things[1]["item"]["open"].disabled,
		"with Open disabled, since the module defines nothing to open")
	_check(placed.space_things[1]["item"]["picker"].text == "mystery",
		"and keeping the id it names")

	# Typing and pressing the buttons is a draft; keeping it writes both lists the
	# way the schema holds them - nested contents, a person's kit, and a key the
	# form does not draw riding through the record it was built from.
	placed.space_things[0]["contents"][0]["quantity"].text = "5"
	placed.space_things[0]["contents"][0]["quantity"].emit_signal("text_changed", "5")
	_button(placed.space_things[0]["line"], "Add inside").emit_signal("pressed")
	var coin_row = placed.space_things[0]["contents"][1]
	_pick(coin_row["item"], "coin")
	_button(placed.space_things[1]["line"], "Remove").emit_signal("pressed")
	_widget(placed, "Things").emit_signal("pressed")
	var lamp_row = placed.space_things[placed.space_things.size() - 1]
	_pick(lamp_row["item"], "lamp")
	_button(placed.occupant_rows[0]["lines"][2], "Add thing").emit_signal("pressed")
	_pick(placed.occupant_rows[0]["things"][1]["item"], "shield")
	_button(placed, "Add person").emit_signal("pressed")
	_check(placed.occupant_rows.size() == 2, "Add person adds a row")
	placed.occupant_rows[1]["tag"].text = "Walker"
	placed.occupant_rows[1]["tag"].emit_signal("text_changed", "Walker")
	_pick(placed.occupant_rows[1]["creature"], "guardbody")
	_check(placed_window.has_draft(), "what was added and typed is a change the window holds")
	var held = placed_window.keep_draft()
	_check(held.empty(), "keeping it takes the lists")
	var held_space = placed_session.doc["regions"][0]["locations"][0]["spaces"][0]
	_check(held_space["provisions"].size() == 2, "the things placed here are the rows the form held")
	_check(str(held_space["provisions"][0]["id"]) == "quiver", "first the container")
	_check(held_space["provisions"][0]["contents"].size() == 2, "with both things inside it")
	_check(int(held_space["provisions"][0]["contents"][0]["quantity"]) == 5,
		"the quantity typed over the one the file held")
	_check(str(held_space["provisions"][0]["contents"][1]["id"]) == "coin", "and the one added inside it")
	_check(str(held_space["provisions"][0]["note"]) == "kept",
		"with a key the form does not draw riding through the record")
	_check(str(held_space["provisions"][1]["id"]) == "lamp", "and the thing added to the space")
	_check(held_space["occupants"].size() == 2, "and both people are placed")
	_check(held_space["occupants"][0]["provisions"].size() == 2, "the first with their kit as added to")
	_check(int(held_space["occupants"][0]["provisions"][0]["quantity"]) == 1, "holding what they started with")
	_check(str(held_space["occupants"][0]["provisions"][1]["id"]) == "shield", "and what was added")
	_check(str(held_space["occupants"][1]["id"]) == "Walker"
		and str(held_space["occupants"][1]["creature"]) == "guardbody",
		"the second placed from the creature picked")
	_check(not held_space["occupants"][1].has("name"),
		"with the words that were left blank absent rather than empty")
	placed_window.close_now()
	yield(get_tree(), "idle_frame")

	# Emptying both lists leaves the space saying nothing about what is in it: the
	# keys go rather than being written as lists holding nothing.
	placed_window = _place(host, "space", {"region": 0, "location": 0, "space": 0}, placed_session)
	placed = placed_window.form
	while not placed.occupant_rows.empty():
		_button(placed.occupant_rows[0]["lines"][0], "Remove").emit_signal("pressed")
	while not placed.space_things.empty():
		_button(placed.space_things[0]["line"], "Remove").emit_signal("pressed")
	_check(placed.occupant_rows.empty() and placed.space_things.empty(),
		"Remove takes a person and a thing out, with what they held")
	_check(placed_window.keep_draft().empty(), "keeping the empty lists takes them")
	_check(not placed_session.doc["regions"][0]["locations"][0]["spaces"][0].has("occupants")
		and not placed_session.doc["regions"][0]["locations"][0]["spaces"][0].has("provisions"),
		"which erases the keys rather than leaving a space saying it holds nothing")
	placed_window.close_now()
	yield(get_tree(), "idle_frame")

	# A person carrying a conversation the document does not hold is shown and
	# marked rather than rewritten: the name the file was written with is kept, and
	# Open has nowhere to go until the spaces it names are there.
	placed_session.doc["regions"][0]["locations"][0]["spaces"][0]["occupants"] = [
		{"id": "Ghost_01", "creature": "guardbody", "conversation": "ghosttalk"}]
	placed_window = _place(host, "space", {"region": 0, "location": 0, "space": 0}, placed_session)
	placed = placed_window.form
	_check(placed.occupant_rows[0]["conversation"]["picker"].text == "ghosttalk",
		"a conversation the document does not hold is shown as the file names it")
	_check(placed.occupant_rows[0]["conversation"]["mark"].visible,
		"and marked beside the picker")
	_check(placed.occupant_rows[0]["conversation_open"].disabled,
		"with Open disabled, since there is nowhere to go")
	placed_session.doc["regions"][0]["locations"][0]["spaces"][0].erase("occupants")
	placed_window.close_now()
	yield(get_tree(), "idle_frame")

	# A person with a tag and no creature is refused where the document refuses it.
	placed_window = _place(host, "space", {"region": 0, "location": 0, "space": 0}, placed_session)
	placed = placed_window.form
	_button(placed, "Add person").emit_signal("pressed")
	placed.occupant_rows[0]["tag"].text = "Nameless"
	placed.occupant_rows[0]["tag"].emit_signal("text_changed", "Nameless")
	var nameless = placed_window.keep_draft()
	_check(not nameless.empty() and str(nameless[0]).find("creature") >= 0,
		"a person placed without a creature is refused")
	placed_window._on_close_action("keep")
	yield(get_tree(), "idle_frame")
	_check(is_instance_valid(placed_window) and placed_window.status_label.text.find("Not kept:") == 0,
		"and closing the window keeping the refusal leaves it up to be corrected")
	placed_window.close_now()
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


func _close_all(host: Node) -> void:
	for content in WindowOpener.all_scenes(host, PLACE_SCENE):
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


# A definition picked in a placement's menu, the way its own menu picks one. The
# form keeps a picker's row rather than the button itself, so either is taken.
func _pick(picker_data, id: String) -> void:
	var picker = picker_data["picker"] if typeof(picker_data) == TYPE_DICTIONARY else picker_data
	var popup = picker.get_popup()
	for index in range(popup.get_item_count()):
		if str(popup.get_item_metadata(index)) == id:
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


func _space(id: String, text: String, options: Array, start := false) -> Dictionary:
	var space = {"id": id, "action": "ShowText", "action_params": [], "text": text,
		"options": options}
	if start:
		space["start"] = true
	return space


# The same module with the definitions placements may name, a person standing in
# the first space holding a thing, and two things placed there - one a container
# with something inside it, one naming a definition the module does not hold.
func _placed_module() -> Dictionary:
	var doc = _module()
	doc["regions"][0]["locations"][0]["spaces"][0]["occupants"] = [
		{"id": "Guard_01", "creature": "guardbody", "name": "Guard",
			"conversation": "guardtalk", "provisions": [{"id": "sword", "quantity": 1}]}]
	doc["regions"][0]["locations"][0]["spaces"][0]["provisions"] = [
		{"id": "quiver", "note": "kept",
			"contents": [{"id": "arrow", "quantity": 10}]}]
	# The conversations a person may carry: a dialogue is the group of spaces its
	# entries are, and these are the two the placement fixture holds.
	doc["regions"][0]["locations"][0]["spaces"].append(
		_space("Boat_000__guardtalk_e00", "The guard looks up.", []))
	doc["regions"][0]["locations"][0]["spaces"].append(
		_space("Boat_000__othertalk_e00", "The harbourmaster nods.", []))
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
