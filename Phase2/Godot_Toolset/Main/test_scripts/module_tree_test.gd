#MODULE TREE TEST:
#	Checks the window that shows the current module: its sections of definitions,
#	its regions, and what the spaces in them hold - the people
#	standing in a space and the things placed in one, with a container's contents
#	under the container - read-only; the no-module and unreadable states; and the
#	one action, double-clicking a row: the module's own row opens the window on the
#	file's fields, a section's row opens that section's editor - raised instead of
#	stacked - and an item's row opens the window on that item alone, which reads the
#	file itself when no items window is open to hold it. The
#	creatures section is a door one noun over: its row opens the creatures editor,
#	and a creature's row opens the window on that creature. The conversations are
#	one more: a row reads as the resref, how many entries it holds and the first
#	line, its section row opens the list of them and its own row the window on that
#	dialogue - the same window a space's choice opens on it. A place's row - a
#	region, a location or a space - opens that place's own window, the one the
#	Regions list opens, so both doors raise one window; a row for what a space holds
#	- a person, a thing, or a container's contents nested under it - opens that
#	placement's own window, again the one the space's lists open. The tree opens
#	one level deep and the find row above it searches the document - a tag only
#	a tooltip shows, a line only a conversation's entries hold - revealing the
#	rows above a hit and leaving the hit row closed; a redraw keeps the rows the
#	author opened and the row they stood on. The frame half -
#	the window opening with the module and following a change - is checked here on
#	the app's own screen, and the View menu itself in main_menu_test.
#	Run: godot3 --no-window --path Main res://test_scripts/module_tree_test.tscn

extends Node

const TREE = preload("res://screens/module_tree/module_tree.tscn")
const PANEL = preload("res://user_interface/PersistentWindow.tscn")
const MENU = preload("res://screens/main_menu.tscn")
const EDITOR = preload("res://screens/regions_editor/regions_editor.tscn")
const WindowOpener = preload("res://user_interface/window_opener.gd")
const ItemSession = preload("res://middleware/items/ItemSession.gd")

const ITEMS_SCENE := "res://screens/wizards/item_creation/item_creation_wizard.tscn"
const ITEM_SCENE := "res://screens/wizards/item_creation/item_description.tscn"
const CREATURES_SCENE := "res://screens/creatures_editor/creatures_editor.tscn"
const CREATURE_SCENE := "res://screens/creature_editor/creature_editor.tscn"
const REGIONS_SCENE := "res://screens/regions_editor/regions_editor.tscn"
const CONVERSATIONS_SCENE := "res://screens/conversations_editor/conversations_editor.tscn"
const FLAGS_SCENE := "res://screens/flags_editor/flags_editor.tscn"
const CONVERSATION_SCENE := "res://screens/conversations_editor/conversation_editor.tscn"
const MODULE_SCENE := "res://screens/module_editor/module_editor.tscn"
const MODULE_TREE_SCENE := "res://screens/module_tree/module_tree.tscn"
const PLACE_SCENE := "res://screens/regions_editor/place_editor.tscn"
const PLACEMENT_SCENE := "res://screens/regions_editor/placement_editor.tscn"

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

	# Contents: the module at the root, then the five sections and what they hold.
	var contents = tree.get_node("Master/Contents")
	var root = contents.get_root()
	_check(root != null and root.get_text(0) == "Module_A", "the root is the module's name")
	_check(not contents.hide_root, "the root is shown")
	var sections = _rows(root)
	_check(sections.size() == 5, "the module has five sections")
	_check(sections[0].get_text(0) == "Items (4)", "Items counts the definitions")
	_check(sections[0].get_metadata(0) == "items", "and says what section it is")
	var items = _rows(sections[0])
	_check(items.size() == 4, "with one row per definition")
	_check(items[0].get_text(0) == "Iron Sword",
		"an item reads as the name a player is shown")
	_check(items[0].get_tooltip(0) == "item definition: sword",
		"and its tooltip names the record it stands for")
	_check(items[1].get_text(0) == "Torch", "and so does the next")
	_check(items[1].get_tooltip(0) == "item definition: torch",
		"with its own tag on the tooltip too")
	_check(items[3].get_text(0) == "gem", "and one the module never named reads as its tag alone")

	# The creature templates are the items section one noun over: a person is a
	# definition like a thing is, and reads the same way.
	_check(sections[1].get_text(0) == "Creature templates (2)",
		"Creature templates counts the definitions")
	_check(sections[1].get_metadata(0) == "creatures", "and says what section it is")
	var creatures = _rows(sections[1])
	_check(creatures.size() == 2, "with one row per definition")
	_check(creatures[0].get_text(0) == "Town Guard",
		"a creature template reads as the name it is shown by")
	_check(creatures[0].get_tooltip(0) == "creature template: guard",
		"with the record it stands for on the tooltip")
	_check(creatures[1].get_text(0) == "crab",
		"and one the module never named reads as its tag alone")
	_check(creatures[1].get_tooltip(0) == "creature template: crab",
		"its tooltip naming it the same way")

	_check(sections[2].get_text(0) == "Regions (2)", "Regions counts the regions")
	_check(sections[2].get_metadata(0) == "regions", "and says what section it is")
	var regions = _rows(sections[2])
	_check(regions.size() == 2, "with one row per region")
	_check(regions[0].get_text(0) == "Realm", "a region is named by its name")
	_check(regions[0].get_tooltip(0) == "region: Realm",
		"with its kind and its name on the tooltip")
	_check(regions[1].get_text(0) == "Faerun", "and the next one too")
	var locations = _rows(regions[0])
	_check(locations.size() == 1 and locations[0].get_text(0) == "Island",
		"a location hangs under its region")
	_check(locations[0].get_tooltip(0) == "location: Island",
		"its tooltip saying which location it is")
	var spaces = _rows(locations[0])
	_check(spaces.size() == 2 and spaces[1].get_text(0) == "Boat_001 (2 people)",
		"a space hangs under its location, and says what it holds in the plural")
	_check(spaces[1].get_tooltip(0) == "space: Boat_001",
		"with the id it is addressed by on the tooltip, whatever the row says it holds")
	_check(spaces[0].get_text(0) == "Boat_000 (1 person, 1 thing)",
		"a space holding both counts both, each in its own number")
	_check(spaces[0].get_tooltip(0) == "space: Boat_000",
		"its tooltip naming it by id alone")

	# What a space holds: the people first and then the things, each a row of its
	# own, and a holder's own holdings under the holder.
	var boat = _rows(spaces[0])
	_check(boat.size() == 2, "the people and the things in a space are rows under it")
	_check(boat[0].get_text(0) == "Boat_000_GUARD - Town Guard",
		"a person reads as their tag and the name of the creature they were placed from")
	_check(boat[0].get_tooltip(0) == "person: Boat_000_GUARD",
		"with the tag the placement is looked up by on the tooltip")
	_check(boat[1].get_text(0) == "torch - Torch", "and a placed thing as its tag and its name")
	_check(boat[1].get_tooltip(0) == "thing: torch",
		"its tooltip naming the placed thing by tag")
	var stowaways = _rows(spaces[1])
	_check(stowaways[0].get_text(0) == "BOAT001_CRAB - Crab",
		"a person the placement itself names is shown by that name")
	_check(stowaways[1].get_text(0) == "STOWAWAY - crab",
		"and a person nothing names reads as the creature they were placed from")
	_check(_rows(stowaways[0]).size() == 1 and _rows(stowaways[0])[0].get_text(0) == "gem",
		"and what a person is holding hangs under the person")

	var faerun_locations = _rows(regions[1])
	_check(faerun_locations.size() == 1 and faerun_locations[0].get_text(0) == "Gate",
		"the second region has its own location")
	var dock = _rows(faerun_locations[0])
	_check(dock.size() == 1 and dock[0].get_text(0) == "Dock_000 (1 thing)",
		"and its own space, holding a thing")
	var chest = _rows(dock[0])
	_check(chest.size() == 1 and chest[0].get_text(0) == "chest - Sea Chest",
		"the thing reads as its tag and the name of the definition it is an instance of")
	_check(chest[0].get_tooltip(0) == "thing: chest",
		"with the tag it was placed under on the tooltip")
	var chest_rows = _rows(chest[0])
	_check(chest_rows.size() == 3, "and what is inside it hangs under it")
	_check(chest_rows[0].get_text(0) == "gem", "a thing the module never named")
	_check(chest_rows[1].get_text(0) == "torch - Torch (x3)",
		"and a stack, by how many of it the placement holds")
	_check(_rows(chest_rows[2]).size() == 1 and _rows(chest_rows[2])[0].get_text(0) == "gem",
		"and a thing inside a thing hangs under the thing it is inside")

	# The conversations are the items section one noun over again: a row says the
	# resref every reference names the dialogue by, how many entries it holds, and -
	# where a row has one line - the first thing a player hears, on the tooltip.
	_check(sections[3].get_text(0) == "Conversations (2)",
		"Conversations counts the definitions")
	_check(sections[3].get_metadata(0) == "conversations",
		"and says what section it is")
	var talks = _rows(sections[3])
	_check(talks.size() == 2, "with one row per conversation")
	_check(talks[0].get_text(0) == "guardtalk (2 entries)",
		"a conversation reads as its resref and how many entries it holds")
	_check(talks[0].get_tooltip(0) == "The guard looks up.",
		"with its first line on the tooltip")
	_check(talks[1].get_text(0) == "dogtalk (1 entry)",
		"and an entry is counted in the singular")
	_check(talks[1].get_tooltip(0) == "The dog wags its tail.",
		"its own first line on its tooltip")

	# The flags are the conversations one noun over, read-only: a row says the
	# name a SetFlag action and a condition ask by, and whose state it is. The
	# section says nothing when every flag the module uses is the world's own,
	# which is not a fault.
	_check(sections[4].get_text(0) == "Flags (2)", "Flags counts the declarations")
	_check(sections[4].get_metadata(0) == "flags", "and says what section it is")
	var flags = _rows(sections[4])
	_check(flags.size() == 2, "with one row per declaration")
	_check(flags[0].get_text(0) == "arrivedAtDock (the world)",
		"a declaration with no subject says its state is the world's")
	_check(flags[0].get_tooltip(0) == "flag: arrivedAtDock - the world",
		"its tooltip naming the flag and its subject")
	_check(flags[1].get_text(0) == "iTalkedToGuard (the person Boat_000_GUARD)",
		"and a flag the module places under a person says whose it is")
	_check(flags[1].get_metadata(0) == null,
		"a flag's row is not a door: nothing in the document holds one flag")

	# The tree opens one level deep - the module row and its five sections - and
	# everything under them is closed until the author opens it.
	_check(not root.is_collapsed(), "the tree opens with the module's row open")
	_check(sections[0].is_collapsed() and sections[1].is_collapsed()
		and sections[2].is_collapsed() and sections[3].is_collapsed()
		and sections[4].is_collapsed(),
		"and its five sections closed under it")
	_check(spaces[0].is_collapsed() and boat[0].is_collapsed(),
		"and a space and what it holds closed until the author opens them")

	# The find row above the tree searches the document, not the text the rows
	# show: ids live in tooltips and an entry's lines are not drawn at all.
	var find_row = tree.get_node("Master/FindRow")
	var field = tree.get_node("Master/FindRow/FindField")
	var count = tree.get_node("Master/FindRow/FindCount")
	_check(find_row.visible and count.text == "",
		"the find row is drawn over the tree, saying nothing while its field is empty")

	field.text = "opend6"
	field.emit_signal("text_changed", "opend6")
	_check(count.text == "1 of 1", "a field no row draws is found, matched whatever its case")
	_check(contents.get_selected() == root, "and the row that holds it is selected")

	# A conversation's entries have no rows of their own, so a line only an entry
	# holds is the dialogue's hit, and its row reads as a resref and a count.
	field.text = "night watch"
	field.emit_signal("text_changed", "night watch")
	_check(count.text == "1 of 1" and contents.get_selected() == talks[0],
		"a line only an entry holds finds the conversation's row")
	_check(not sections[3].is_collapsed() and talks[0].is_collapsed(),
		"revealing opens the rows above the hit and leaves the hit row itself closed")

	# A hit deep in the document opens the rows above it, one by one.
	field.text = "boat_001"
	field.emit_signal("text_changed", "boat_001")
	_check(contents.get_selected() == spaces[1]
		and not sections[2].is_collapsed() and not regions[0].is_collapsed()
		and not locations[0].is_collapsed(),
		"a hit deep in the regions opens every row above it")
	_check(spaces[1].is_collapsed(),
		"and leaves the hit row closed, with what it holds still where it was")

	# A person's row is the placement's own record, not the space holding them.
	field.text = "stowaway"
	field.emit_signal("text_changed", "stowaway")
	_check(count.text == "1 of 1" and contents.get_selected() == stowaways[1],
		"a person's tag finds the person's row, not the space they stand in")

	# One needle may be held by several rows: the count says where the author
	# stands, Enter steps down the tree's own order and wraps at its ends.
	field.text = "gem"
	field.emit_signal("text_changed", "gem")
	_check(count.text == "1 of 4" and contents.get_selected() == items[3],
		"a needle four rows hold says how many, starting at the first")
	tree._on_find_entered("gem")
	_check(count.text == "2 of 4" and contents.get_selected() == _rows(stowaways[0])[0],
		"Enter steps to the next row holding it")
	tree._on_find_entered("gem")
	_check(count.text == "3 of 4" and contents.get_selected() == chest_rows[0],
		"and then to the gem inside the chest")
	tree._on_find_entered("gem")
	_check(count.text == "4 of 4" and contents.get_selected() == _rows(chest_rows[2])[0],
		"and to the one inside the chest inside it")
	tree._on_find_entered("gem")
	_check(count.text == "1 of 4" and contents.get_selected() == items[3],
		"after the last hit is the first again")
	tree._step_find(-1)
	_check(count.text == "4 of 4" and contents.get_selected() == _rows(chest_rows[2])[0],
		"and before the first is the last")
	tree._on_find_key(_key_event(KEY_ESCAPE))
	_check(field.text == "" and count.text == "", "Escape clears the field and the count")
	_check(contents.get_selected() == _rows(chest_rows[2])[0],
		"and leaves the selection where the author stood")
	field.text = "zebra"
	field.emit_signal("text_changed", "zebra")
	_check(count.text == "no match", "a needle nothing holds says so")
	field.text = ""
	field.emit_signal("text_changed", "")

	# A redraw keeps the author's place: the rows they opened and the row they
	# stood on, which the redraw makes afresh.
	tree.refresh()
	var kept_sections = _rows(contents.get_root())
	_check(not kept_sections[0].is_collapsed() and not kept_sections[2].is_collapsed()
		and not kept_sections[3].is_collapsed(),
		"a redraw keeps the sections the author had open")
	_check(kept_sections[1].is_collapsed(), "and leaves the one nothing opened shut")
	var kept_chest = _rows(_rows(_rows(_rows(kept_sections[2])[1])[0])[0])[0]
	var kept_gem = _rows(_rows(kept_chest)[2])[0]
	_check(contents.get_selected() == kept_gem,
		"and selects the row the author stood on again")

	# A search still typed is a search the redraw makes again, landing where it
	# was rather than back at the first hit.
	field.text = "gem"
	field.emit_signal("text_changed", "gem")
	tree._on_find_entered("gem")
	tree.refresh()
	_check(count.text == "2 of 4", "a redraw searches the needle again")
	_check(contents.get_selected() != null
		and contents.get_selected().get_tooltip(0) == "thing: gem",
		"and lands on the hit the author was on rather than the first")
	field.text = ""
	field.emit_signal("text_changed", "")

	# The window opens at the size the content asks for, with its own floor.
	_check(panel.rect_min_size == tree.MIN_SIZE, "the window keeps a minimum size")
	_check(panel.rect_size.x == tree.OPEN_SIZE.x, "and opens at the width the tree wants")
	_check(panel.anchor_left == 0.0 and panel.rect_position.x < 100,
		"down the left side, beside the work rather than over it")
	# The find row is fixed above the tree, and the tree takes the height that is
	# left and scrolls inside itself - the pane pattern the other editors use.
	var find_box = tree.get_node("Master/FindRow")
	_check(find_box.rect_size.y > 0 and
		find_box.rect_position.y < contents.rect_position.y,
		"the find row sits above the tree")
	_check(contents.rect_size.y > find_box.rect_size.y * 2,
		"and the tree takes the height left below it")
	_check(contents.get_parent() == find_box.get_parent() and
		contents.size_flags_vertical == Control.SIZE_EXPAND | Control.SIZE_FILL,
		"both inside one pane, so the two share the window's height")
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

	# The module's own row is the door to the window on the file's fields, which is
	# the way on to the section editors from there - the tree opens no section
	# editor beside it.
	root.select(0)
	tree._on_item_activated()
	var module_panel = WindowOpener.find_scene(host, MODULE_SCENE)
	_check(module_panel != null and module_panel.window_title().begins_with("Module"),
		"the module's row opens the window on the file's fields")
	_check(_count_scene(host, ITEMS_SCENE) == 0 and
		_count_scene(host, CREATURES_SCENE) == 0 and _count_scene(host, REGIONS_SCENE) == 0
		and _count_scene(host, CONVERSATIONS_SCENE) == 0
		and _count_scene(host, FLAGS_SCENE) == 0,
		"and opens no section editor beside it")
	module_panel.queue_free()
	yield(get_tree(), "idle_frame")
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

	# An item's row is the door to that item's window alone: it holds the one record
	# the row stands for and merges it back into the file's tree when it closes. The
	# items window is not raised beside it.
	var item_rows = _rows(sections[0])
	item_rows[0].select(0)
	tree._on_item_activated()
	_check(item_rows[0].get_metadata(0)["item"] == "sword",
		"an item's row names the record it stands for")
	var item_panel = WindowOpener.find_scene(host, ITEM_SCENE, "sword")
	_check(item_panel != null and item_panel.window_title() == "Item - sword",
		"opening an item brings up the window on that item")
	_check(_count_scene(host, ITEMS_SCENE) == 1,
		"and opens no items window of its own")
	_check(_count_scene(host, ITEM_SCENE) == 1, "one window of it at a time")
	tree._on_item_activated()
	_check(_count_scene(host, ITEM_SCENE) == 1 and
		item_panel.get_index() == host.get_child_count() - 1,
		"and opening it again raises the one already open")
	item_rows[1].select(0)
	tree._on_item_activated()
	_check(_count_scene(host, ITEM_SCENE) == 2, "another item is another window")
	var other_panel = WindowOpener.find_scene(host, ITEM_SCENE, "torch")
	_check(other_panel != null and other_panel.window_title() == "Item - torch",
		"holding the item its row named")

	# A place's row - a region, a location or a space - opens that place's own
	# window, the one the Regions list opens for the same place. It is checked in a
	# host of its own, since the checks below are about the item and creature rows
	# of the first one: a place opened here reads the file itself and holds that
	# host's session.
	var place_host = Control.new()
	place_host.rect_size = Vector2(1400, 900)
	add_child(place_host)
	var place_panel = PANEL.instance()
	place_host.add_child(place_panel)
	var place_tree = TREE.instance()
	place_panel.add_child(place_tree)
	yield(get_tree(), "idle_frame")
	var realm_row = _rows(_rows(place_tree.get_node("Master/Contents").get_root())[2])[0]
	var realm_meta = realm_row.get_metadata(0)
	_check(realm_meta["place"] == "region" and realm_meta["at"]["region"] == 0,
		"a region's row says it is a place and where it sits")
	realm_row.select(0)
	place_tree._on_item_activated()
	var realm_window = WindowOpener.find_scene(place_host, PLACE_SCENE, "region:Realm")
	_check(realm_window != null and realm_window.window_title() == "Region - Realm",
		"a region's row opens the window on that region")
	_check(_count_scene(place_host, PLACE_SCENE) == 1, "one window of it at a time")
	place_tree._on_item_activated()
	_check(_count_scene(place_host, PLACE_SCENE) == 1 and
		realm_window.get_index() == place_host.get_child_count() - 1,
		"and opening it again raises the one already open")
	var island_row = _rows(realm_row)[0]
	island_row.select(0)
	place_tree._on_item_activated()
	var island_window = WindowOpener.find_scene(place_host, PLACE_SCENE, "location:Realm/Island")
	_check(island_window != null and
		island_window.window_title() == "Location - Realm / Island",
		"a location's row opens the window on that location")
	var boat_row = _rows(island_row)[0]
	boat_row.select(0)
	place_tree._on_item_activated()
	var boat_window = WindowOpener.find_scene(place_host, PLACE_SCENE,
		"space:Realm/Island/Boat_000")
	_check(boat_window != null and boat_window.window_title() == "Space - Boat_000",
		"a space's row opens the window on that space")
	_check(_count_scene(place_host, PLACE_SCENE) == 3, "each place is a window of its own")
	# A row for what a space holds - a person, a thing, and a container's contents
	# nested under it - is a door to that placement's own window, the same window
	# the space's People and Things lists open.
	var person_row = _rows(boat_row)[0]
	var person_meta = person_row.get_metadata(0)
	_check(person_meta["placement"] == "person"
		and person_meta["at"]["path"] == ["occupants", 0],
		"a person's row says it is a placement and where it sits")
	var open_windows = place_host.get_child_count()
	person_row.select(0)
	place_tree._on_item_activated()
	var person_window = WindowOpener.find_scene(place_host, PLACEMENT_SCENE,
		"person:space:Realm/Island/Boat_000/Boat_000_GUARD")
	_check(person_window != null and person_window.window_title() == "Person - Boat_000_GUARD",
		"a person's row opens the window on that person")
	_check(place_host.get_child_count() == open_windows + 1, "one window for it, opened once")
	var kit_row = _rows(person_row)[0]
	var kit_meta = kit_row.get_metadata(0)
	_check(kit_meta["placement"] == "thing"
		and kit_meta["at"]["path"] == ["occupants", 0, "provisions", 0],
		"with their kit listed under them as things")
	kit_row.select(0)
	place_tree._on_item_activated()
	var kit_window = WindowOpener.find_scene(place_host, PLACEMENT_SCENE,
		"thing:space:Realm/Island/Boat_000/occupants.0.provisions.0")
	_check(kit_window != null and kit_window.window_title() == "Thing - torch",
		"and a kit row opens the window on that thing")
	var thing_row = _rows(boat_row)[1]
	thing_row.select(0)
	place_tree._on_item_activated()
	var thing_window = WindowOpener.find_scene(place_host, PLACEMENT_SCENE,
		"thing:space:Realm/Island/Boat_000/provisions.0")
	_check(thing_window != null and thing_window.window_title() == "Thing - torch",
		"and a thing placed in the space opens the window on its record")

	# The Regions list is the other door, and it asks for the same window: its row
	# comes up on the window the tree opened rather than stacking a second.
	var list_panel = PANEL.instance()
	place_host.add_child(list_panel)
	var list = EDITOR.instance()
	list_panel.add_child(list)
	yield(get_tree(), "idle_frame")
	var list_realm = _rows(list.list.get_root())[0]
	list_realm.select(0)
	list.list.emit_signal("item_activated")
	yield(get_tree(), "idle_frame")
	_check(_count_scene(place_host, PLACE_SCENE) == 3,
		"the list opens no second window on a place the tree already opened")
	_check(realm_window.get_index() == place_host.get_child_count() - 1,
		"and raises the window the tree opened")
	list_panel.queue_free()
	yield(get_tree(), "idle_frame")

	# A place committed in its window is the tree's news: the session says the
	# regions side changed, and the row is drawn again where it stands.
	var boat_session = _session_of(boat_window)
	_check(boat_session != null and boat_session.path == module_a,
		"a place window opened from the tree reads the file itself and holds its session")
	boat_session.places_api.set_placed(boat_session.doc, "Boat_000",
		{"occupants": [], "provisions": []})
	boat_session.emit_signal("regions_changed", "Boat_000")
	var boat_row_again = _rows(_rows(_rows(_rows(
		place_tree.get_node("Master/Contents").get_root())[2])[0])[0])[0]
	_check(boat_row_again.get_text(0) == "Boat_000",
		"a place committed in a window redraws its row here")
	var empty_form = boat_window.get_node("place_editor").form
	_check(empty_form.placement_tables[0]["table"].row_count() == 0
		and empty_form.placement_tables[1]["table"].row_count() == 0,
		"and the window on it reads the place the session now holds")
	place_host.queue_free()
	yield(get_tree(), "idle_frame")
	for window in WindowOpener.all_scenes(host, ITEM_SCENE):
		window.get_parent().free()
	marker.queue_free()
	items_panel.queue_free()
	yield(get_tree(), "idle_frame")

	# The item window is enough on its own: with the items window closed, the row
	# still opens the window it names, and that window reads the file itself and
	# holds the session for the run - a window opened later joins it rather than
	# reading the file over it.
	var alone_rows = _rows(_rows(contents.get_root())[0])
	alone_rows[0].select(0)
	tree._on_item_activated()
	var alone_panel = WindowOpener.find_scene(host, ITEM_SCENE, "sword")
	_check(alone_panel != null, "with no items window open, the row still opens the item's window")
	_check(_count_scene(host, ITEMS_SCENE) == 0, "and raises no items window beside it")
	var alone_session = _session_of(alone_panel)
	_check(alone_session != null and alone_session.path == module_a,
		"and the item window holds the file's session when nothing else does")
	_check(alone_session == ItemSession.find(host, module_a),
		"so a window opened later joins it rather than reading the file again")
	alone_panel.queue_free()
	yield(get_tree(), "idle_frame")

	# A module change closes the windows on the old module, and the new module's
	# item row opens a window on its own file: a session held for another module is
	# not this module's, so the window reads this file and holds that session.
	CurrentModule.open(module_b)
	tree.refresh()
	var b_items = _rows(_rows(contents.get_root())[0])
	b_items[0].select(0)
	tree._on_item_activated()
	var b_panel = WindowOpener.find_scene(host, ITEM_SCENE, "sword")
	var b_session = _session_of(b_panel)
	_check(b_panel != null and b_session != null and b_session.path == module_b,
		"an item of another module opens a window on that module's file")
	_check(_count_scene(host, ITEMS_SCENE) == 0,
		"and still raises no items window beside it")
	b_panel.queue_free()
	CurrentModule.open(module_a)
	tree.refresh()
	# A refresh clears the tree, so the rows the checks below select are taken again
	# rather than kept from before it.
	root = contents.get_root()
	sections = _rows(root)

	# The creatures section is a door one noun over: its row opens the creatures
	# editor, and a creature's row opens the window on that creature - that window
	# alone, since a creature is edited in its own window and the list of them is
	# the section's row's business.
	var creature_rows = _rows(sections[1])
	_check(creature_rows[0].get_metadata(0)["creature"] == "guard",
		"a creature's row names the record it stands for")
	creature_rows[0].select(0)
	tree._on_item_activated()
	_check(_count_scene(host, CREATURES_SCENE) == 0,
		"a creature's row opens no creatures window of its own")
	var guard_panel = WindowOpener.find_scene(host, CREATURE_SCENE, "guard")
	_check(guard_panel != null and guard_panel.window_title() == "Creature template - guard",
		"opening a creature template brings up the window on that template")
	_check(guard_panel != null and
		guard_panel.get_node("creature_editor/Scroll/VBox/Form/Rows/IdRow/IdEdit").text == "guard",
		"holding the record its row named")
	_check(_count_scene(host, CREATURE_SCENE) == 1, "one window per creature")
	tree._on_item_activated()
	_check(_count_scene(host, CREATURE_SCENE) == 1 and
		guard_panel.get_index() == host.get_child_count() - 1,
		"and opening it again raises the one already open")
	creature_rows[1].select(0)
	tree._on_item_activated()
	_check(_count_scene(host, CREATURE_SCENE) == 2, "another creature template is another window")
	_check(WindowOpener.find_scene(host, CREATURE_SCENE, "crab") != null,
		"holding the creature its row named")
	# The section's row is the door to the list of them, and the list opens on the
	# session the creature windows are holding rather than reading the file over it.
	sections[1].select(0)
	tree._on_item_activated()
	var creatures_panel = WindowOpener.find_scene(host, CREATURES_SCENE)
	_check(creatures_panel != null and creatures_panel.window_title() == "Creature templates",
		"opening Creature templates brings up the creature templates editor, titled for it")
	_check(_count_scene(host, CREATURES_SCENE) == 1, "one window of it at a time")
	_check(creatures_panel.get_node("creatures_editor").session ==
		guard_panel.get_node("creature_editor").session,
		"and it joins the session the creature window holds")
	# One instance of the module: the tree draws the session the open windows hold,
	# so a change committed there redraws the tree where it stands - no reader of
	# the file, and no refresh of ours, in between.
	var held = creatures_panel.get_node("creatures_editor").session
	held.merge_creature("guard", {"id": "guard", "name": {"default": "Gate Warden"}})
	var live_creatures = _rows(_rows(contents.get_root())[1])
	_check(live_creatures.size() == 2 and
		live_creatures[0].get_text(0) == "Gate Warden"
		and live_creatures[0].get_tooltip(0) == "creature template: guard",
		"a creature template committed in a window redraws its row in the tree")
	held.remove_creature("crab")
	live_creatures = _rows(_rows(contents.get_root())[1])
	_check(live_creatures.size() == 1,
		"and a creature removed there leaves the tree's row gone")

	# A redraw clears the tree, so the rows are taken again after it.
	sections = _rows(contents.get_root())
	# The Regions section row is the door to the regions list - the window the
	# launcher's Regions button opens - not the XML editor.
	sections[2].select(0)
	tree._on_item_activated()
	var regions_panel = WindowOpener.find_scene(host, REGIONS_SCENE)
	_check(regions_panel != null and regions_panel.window_title() == "Regions",
		"opening Regions brings up the regions list")
	_check(regions_panel != null and
		regions_panel.get_node("regions_editor").list != null,
		"which draws the current module's regions")
	tree._on_item_activated()
	_check(_count_scene(host, REGIONS_SCENE) == 1, "and opening it again raises it")
	regions_panel.queue_free()
	yield(get_tree(), "idle_frame")

	# The conversations section is one more noun over: its row opens the list of
	# them, and a conversation's row opens the window on that dialogue alone - the
	# same window a space's choice opens on it, which is what the window's key says.
	var sections_now = _rows(contents.get_root())
	var talk_rows = _rows(sections_now[3])
	_check(talk_rows[0].get_metadata(0)["conversation"] == "guardtalk",
		"a conversation's row names the resref it stands for")
	talk_rows[0].select(0)
	tree._on_item_activated()
	_check(_count_scene(host, CONVERSATIONS_SCENE) == 0,
		"a conversation's row opens no list of conversations")
	var talk_panel = WindowOpener.find_scene(host, CONVERSATION_SCENE,
		"conversation:guardtalk")
	_check(talk_panel != null and talk_panel.window_title() == "Conversation - guardtalk",
		"opening a conversation brings up the window on that dialogue")
	_check(talk_panel != null and
		talk_panel.get_node("conversation_editor").resref == "guardtalk",
		"holding the record its row named")
	tree._on_item_activated()
	_check(_count_scene(host, CONVERSATION_SCENE) == 1 and
		talk_panel.get_index() == host.get_child_count() - 1,
		"and opening it again raises the one already open")
	sections_now = _rows(contents.get_root())
	sections_now[3].select(0)
	tree._on_item_activated()
	var talks_panel = WindowOpener.find_scene(host, CONVERSATIONS_SCENE)
	_check(talks_panel != null and talks_panel.window_title() == "Conversations",
		"opening Conversations brings up the list of them")
	_check(talks_panel != null and talks_panel.get_node("conversations_editor").list != null,
		"which draws the current module's conversations")
	_check(talks_panel != null and talks_panel.get_node("conversations_editor").session ==
		talk_panel.get_node("conversation_editor").session,
		"and joins the session the conversation window holds")
	# One instance of the module: a conversation committed in a window redraws its
	# row here, as a creature does.
	var conversations = talks_panel.get_node("conversations_editor")
	var held_talks = conversations.session
	_check(held_talks.set_entries("dogtalk", [{"id": "e00",
		"text": "The dog barks once.", "options": [{"label": "Farewell."}]}]).ok,
		"a conversation's entries are written through the session")
	var live_talks = _rows(_rows(contents.get_root())[3])
	_check(live_talks.size() == 2 and live_talks[1].get_tooltip(0) == "The dog barks once.",
		"and the tree's row reads its first line again")
	# The flags section row is the door to the list of declarations, and that
	# window joins the session the tree holds: a flag declared there redraws its
	# row here, and a row added to the list when the section was empty is drawn
	# the same as one the file came with.
	sections_now = _rows(contents.get_root())
	sections_now[4].select(0)
	tree._on_item_activated()
	var flags_panel = WindowOpener.find_scene(host, FLAGS_SCENE)
	_check(flags_panel != null and flags_panel.window_title() == "Flags",
		"opening Flags brings up the list of declarations")
	_check(flags_panel != null and flags_panel.get_node("flags_editor").list != null,
		"which draws the current module's flags")
	_check(flags_panel != null and flags_panel.get_node("flags_editor").session ==
		talks_panel.get_node("conversations_editor").session,
		"and joins the session the section windows hold")
	var flags_editor = flags_panel.get_node("flags_editor")
	_check(flags_editor.session.add_flag("countedTorches", "space:Dock_000").ok,
		"a flag is declared through the session")
	var live_flags = _rows(_rows(contents.get_root())[4])
	_check(live_flags.size() == 3 and
		live_flags[2].get_text(0) == "countedTorches (the place Dock_000)",
		"and the tree's Flags row reads it again, saying whose it is")
	_check(_rows(contents.get_root())[4].get_text(0) == "Flags (3)",
		"with the section's own count moved")
	flags_panel.queue_free()
	talks_panel.queue_free()
	var talk_window = talk_panel
	talk_window.queue_free()
	yield(get_tree(), "idle_frame")
	tree.get_parent().queue_free()
	host.queue_free()
	yield(get_tree(), "idle_frame")

	# The app's own screen puts the tree up for the module it was started with.
	# Only the menu at the root does this, so it is the menu at the root that is
	# asked, not one held in a scene. The autoload opened the module before the
	# screen existed, so the screen asks once the frame has turned - and by then
	# the menu row is laid out, which is what the tree's title bar has to stay
	# below. The type is drawn at a larger step here because the title bar and the
	# menu row are both made taller by it, and a bar sized from the built-in
	# height would start over the row at this size.
	UiScale.set_scale(1.5)
	var app_menu = MENU.instance()
	get_tree().root.add_child(app_menu)
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	var tree_panel = WindowOpener.find_scene(app_menu, MODULE_TREE_SCENE)
	_check(tree_panel != null and tree_panel.window_title() == "Module Tree",
		"a module the app already has puts the tree up when the screen opens")
	_check(tree_panel != null and
		tree_panel.get_node("module_tree/Master/Contents").get_root().get_text(0) == "Module_A",
		"showing the module that is open")
	var app_bar = app_menu.get_node("MenuBar")
	_check(tree_panel != null and
		tree_panel.get_node("move").get_global_rect().position.y >=
			app_bar.get_global_rect().position.y + app_bar.rect_size.y,
		"and the title bar sits below the menu row rather than over it")
	UiScale.set_scale(1.0)

	# A change of module refreshes the tree where it stands.
	CurrentModule.open(module_b)
	_check(is_instance_valid(app_menu.module_tree_window) and
		app_menu.module_tree_window == tree_panel, "another module refreshes the same window")
	_check(tree_panel.get_node("module_tree/Master/Contents").get_root().get_text(0) == "Module_B" and
		_rows(tree_panel.get_node("module_tree/Master/Contents").get_root())[0].get_text(0) == "Items (3)",
		"with the new module's contents")
	var b_sections = _rows(tree_panel.get_node("module_tree/Master/Contents").get_root())
	_check(b_sections.size() == 5 and b_sections[1].get_text(0) == "Creature templates (0)",
		"a module written before the creatures section says it defines none")
	_check(b_sections[3].get_text(0) == "Conversations (0)",
		"and one written before the conversations section is drawn as holding none")
	_check(b_sections[4].get_text(0) == "Flags (0)",
		"and one written before the flags section is drawn as declaring none")
	var b_space = _rows(_rows(_rows(b_sections[2])[0])[0])[0]
	_check(b_space.get_text(0) == "Tent_000" and _rows(b_space).empty(),
		"and a space holding nothing reads as its bare id, with no rows under it")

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


# A key pressed, the way the field's gui_input reads one.
func _key_event(scancode: int) -> InputEventKey:
	var event = InputEventKey.new()
	event.scancode = scancode
	event.pressed = true
	return event


# The session a window's content holds, as the content sets it when it reads or
# joins a file: the panel's own children come first, so the content is found by
# the meta it carries rather than by its place.
func _session_of(panel: Control) -> Reference:
	if panel == null:
		return null
	for child in panel.get_children():
		if child.has_meta(ItemSession.SESSION_META):
			return child.get_meta(ItemSession.SESSION_META)
	return null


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


# A module with everything the tree draws: its definition sections, regions down
# to their spaces, and spaces holding people and things - including a person the
# placement names itself, a person nothing names, a container whose contents hold
# another container, and a stack. The item references resolve, because the items
# side of the document refuses a placement that names a definition the module does
# not hold.
func _module_a() -> Dictionary:
	return {
		"version": "module-schema-draft-1",
		"module": "Module_A",
		"system": "OPEND6",
		"_notes": [],
		"regions": [
			{"name": "Realm", "description": "", "locations": [
				{"name": "Island", "description": "", "spaces": [
					_held_space("Boat_000",
						[_person("Boat_000_GUARD", "guard", "", [{"id": "torch"}])],
						[{"id": "torch"}]),
					_held_space("Boat_001", [
						_person("BOAT001_CRAB", "crab", "Crab", [{"id": "gem"}]),
						_person("STOWAWAY", "crab"),
					], [])]}]},
			{"name": "Faerun", "description": "", "locations": [
				{"name": "Gate", "description": "", "spaces": [
					_held_space("Dock_000", [], [{"id": "chest", "contents": [
						{"id": "gem"},
						{"id": "torch", "quantity": 3},
						{"id": "chest", "contents": [{"id": "gem"}]},
					]}])]}]},
		],
		"items": {"item_definitions": [
			{"id": "sword", "name": {"default": "Iron Sword"}},
			{"id": "torch", "name": {"default": "Torch"}},
			{"id": "chest", "name": {"default": "Sea Chest"}},
			{"id": "gem"},
		]},
		"creatures": {"creature_definitions": [
			{"id": "guard", "name": {"default": "Town Guard"}},
			{"id": "crab"},
		]},
		"conversations": {"conversation_definitions": [
			{"id": "guardtalk", "entries": [
				{"id": "e00", "text": "The guard looks up.", "options": [
					{"label": "Farewell."},
					{"label": "Who are you?", "goto": "e01"},
				]},
				{"id": "e01", "text": "A guard of the night watch.",
					"options": [{"label": "Good day."}]},
			]},
			{"id": "dogtalk", "entries": [
				{"id": "e00", "text": "The dog wags its tail.", "options": [
					{"label": "Good dog."}]},
			]},
		]},
		"flags": {"flag_definitions": [
			{"name": "arrivedAtDock"},
			{"name": "iTalkedToGuard", "of": "occupant:Boat_000_GUARD"},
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


# A space with what it holds: the people standing in it and the things placed in
# it, each key written only when there is something to write.
func _held_space(id: String, occupants: Array, provisions: Array) -> Dictionary:
	var space = _space(id)
	if not occupants.empty():
		space["occupants"] = occupants
	if not provisions.empty():
		space["provisions"] = provisions
	return space


# A person placed in a space: the tag the module placed them under, the creature
# definition they were placed from, and what the placement itself says - a name
# typed over the definition, and what the person is holding.
func _person(tag: String, creature: String, shown := "", holding := []) -> Dictionary:
	var person = {"id": tag, "creature": creature}
	if shown != "":
		person["name"] = shown
	if not holding.empty():
		person["provisions"] = holding
	return person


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