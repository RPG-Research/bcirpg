#MODULE TREE:
#	The current module's contents, read-only. The app works on one module at a time
#	(CurrentModule), and this window draws what that module holds: its sections of
#	definitions - the items and the creatures, each by the name it is shown by,
#	with the tag it is addressed by in the row's tooltip; the conversations, by the
#	resref every reference names them by, how many entries each holds and the first
#	line a player hears; the flags, by the name a SetFlag action and a condition
#	ask by and whose state each is - and its regions, down to
#	their locations and the spaces in them. A space is drawn with
#	what it holds beside it: the people standing in it and the things placed in it,
#	each a row of its own under the space, and a thing's contents under the thing.
#	Every row of the module itself says in its tooltip what kind of record it stands
#	for and the name or tag the document addresses it by, so a row that reads as a
#	name still says which record it is.
#	The tree is the module document in memory (ModuleSchemas.md): when an editor
#	holds the module's session it draws that tree, and redraws when a window
#	commits a change to it, so every open window is one instance of the module;
#	otherwise - no editor open - the file is read, on opening and on Refresh.
#	Nothing here writes.
#	The tree navigates rather than edits: double-clicking the module's own row
#	opens the window on the file's fields, double-clicking a section row opens that
#	section's editor, bringing up the one that is already open rather than stacking
#	another, and double-clicking an item, a creature or a conversation opens a
#	window on that record alone, which joins the module's session and merges the
#	record back into it when it closes. A record window reads the file itself when
#	no other window holds it,
#	so the row's window is the only one the row opens. A place's row - a region, a
#	location or a space - opens that place's window, the same one the Regions list
#	opens for the same place, so a place is typed in one window whichever door the
#	author came through. The rows for what a space holds are doors too: a person's
#	row, a placed thing's row, and a row of a person's kit or a container's
#	contents open that placement's own window, the one the space's People and
#	Things lists open on it, so a placement is typed in one window as well. The
#	editors are the scenes the app already has - the items wizard, the creatures
#	list, the conversations list (and the window a conversation opens in), the
#	window a node opens in, the place and placement windows, and the
#	regions list the Regions section row opens - so this window never changes them.
#	A person placed in a space reads as the creature template they were placed
#	from.
#	It opens with the module: the frame shows it when a module is opened, and
#	View > Module Tree brings it back. With no module, or a document that cannot
#	be read, the window says so in place of a tree of contents.
#	The tree opens one level deep - the module and its five sections - and the
#	author opens what they want under them. A redraw (a window committing a
#	change to the module) keeps the place the author is standing in: the rows
#	they opened and the row they selected, both kept by row path, while a row
#	the redraw makes new stays closed.
#	The find row above the tree searches the document, not the text the rows
#	show: a row stands for the strings of the record it draws - an item's or a
#	creature's whole definition, a conversation's entries, a space's own fields
#	but not what it holds, and so on - because ids live in tooltips and an
#	entry's lines are not drawn at all. A hit is a row. Typing reveals the
#	first, Enter and Shift+Enter step to the next and the previous one (wrapping
#	at the ends) and the count says where the author stands; revealing opens the
#	rows above the hit and selects it, leaving the hit row's own children closed.

extends Control

const ItemDocument = preload("res://middleware/items/ItemDocument.gd")
const ItemSession = preload("res://middleware/items/ItemSession.gd")
const Regions = preload("res://middleware/module/RegionsDocument.gd")
const Conversations = preload("res://middleware/module/Conversations.gd")
const Flags = preload("res://middleware/module/Flags.gd")
const PlaceEditor = preload("res://screens/regions_editor/place_editor.gd")
const ConversationEditor = preload("res://screens/conversations_editor/conversation_editor.gd")
const WindowOpener = preload("res://user_interface/window_opener.gd")

const TITLE := "Module Tree"
const ITEMS_SCENE := "res://screens/wizards/item_creation/item_creation_wizard.tscn"
const ITEM_SCENE := "res://screens/wizards/item_creation/item_description.tscn"
const CREATURES_SCENE := "res://screens/creatures_editor/creatures_editor.tscn"
const CREATURE_SCENE := "res://screens/creature_editor/creature_editor.tscn"
const REGIONS_SCENE := "res://screens/regions_editor/regions_editor.tscn"
const CONVERSATIONS_SCENE := "res://screens/conversations_editor/conversations_editor.tscn"
const FLAGS_SCENE := "res://screens/flags_editor/flags_editor.tscn"
const MODULE_SCENE := "res://screens/module_editor/module_editor.tscn"
const PLACE_SCENE := "res://screens/regions_editor/place_editor.tscn"
const PLACEMENT_SCENE := "res://screens/regions_editor/placement_editor.tscn"
const ITEMS_TITLE := "Items"
# The item window's title is the item it holds, since one of these windows is
# opened per item and two of them side by side have to be told apart.
const ITEM_TITLE := "Item - %s"
const CREATURES_TITLE := "Creature templates"
const CREATURE_TITLE := "Creature template - %s"
const REGIONS_TITLE := "Regions"
const CONVERSATIONS_TITLE := "Conversations"
const FLAGS_TITLE := "Flags"
const MODULE_TITLE := "Module"
# What the root row says it is: the module's own header, whose editor is the
# window on the file's fields. A section row says what section it is; the rows
# under a section carry none, and are there to be read.
const SECTION_MODULE := "module"
const SECTION_ITEMS := "items"
const SECTION_REGIONS := "regions"
# What an item row says it is, in the same place: the tag of the record it stands
# for. It is a record rather than the tag alone so that an item tagged "items" is
# not read as the Items section's own row.
const ITEM_META := "item"
# The same for a creature row (ModuleSchemas.md §3): the creatures section is the
# items section one noun over, and its rows are doors the same way.
const CREATURE_META := "creature"
const SECTION_CREATURES := "creatures"
# The conversations are the same shape one noun over: a section row that opens the
# list of them, and a row per conversation that opens the window on that dialogue
# alone. A conversation's row says the resref the document addresses it by, since
# that is the name every space option and placed person names it with.
const SECTION_CONVERSATIONS := "conversations"
const CONVERSATION_META := "conversation"
# The flags are a list of declarations rather than of records of their own: a row
# says a flag's name and whose state it is, and is there to be read - no window
# holds one flag, so the section row is the one door, onto the flags list.
const SECTION_FLAGS := "flags"
# What a region, a location or a space row says it is, and where it sits in the
# document's arrays: a place row is a door into that place's own window, the one
# the Regions list opens, and the address is what the window is opened on.
const PLACE_META := "place"
const PLACE_AT := "at"
# The same for a person or a thing a space holds: whether it is a person or a
# thing, and its address - the space and the path in it - so the row is a door
# into that placement's own window (placement_editor.gd), the one the space's
# People and Things lists open.
const PLACEMENT_META := "placement"
const PLACEMENT_AT := "at"
const NO_MODULE_TEXT := "No module is open.\nOpen one from File > Open module..."

# The tree asks for the room it wants at the size the type is drawn, never more
# than the window has to give, and keeps a low floor so it can be dragged down to
# a working minimum. It opens down the left side, the way a module's contents
# sit beside the work: a gutter from the edge, and enough above the body for the
# panel's own title bar.
const OPEN_SIZE := Vector2(520, 620)
const MIN_SIZE := Vector2(280, 240)
const LEFT_GUTTER := 24.0
# The room above the window's body when the panel cannot say how tall its title
# bar is. A panel that can say - the app's own - uses twice that height: one for
# its title bar, which is drawn above the body, and one for the frame's menu row,
# which the title bar has to stay below.
const TOP_GUTTER := 64.0

# The strings each drawn row stands for, keyed by the row: what Find searches.
# Built as the rows are, from the records they draw, so it cannot drift from the
# tree - the tree is the document, and the haystack is the document.
var haystacks := {}
# The rows that hold what is typed in the find field, in tree order, and which of
# them the author is standing on (-1 for none).
var hits := []
var hit_at := -1

var api = ItemDocument.new()
# The module document as the app's windows hold it in memory, when one is held:
# every editor for the module is a window on this one tree (ItemSession), so the
# tree draws it rather than reading the file over it, and redraws when a window
# adds, removes or changes a record.
var held = null
# The document the rows in the tree were drawn from, when no window holds it:
# what a place row's door reads the place at, without reading the file again.
var drawn = {}

onready var contents = get_node("Master/Contents")
onready var find_row = get_node("Master/FindRow")
onready var find_field = get_node("Master/FindRow/FindField")
onready var find_count = get_node("Master/FindRow/FindCount")
onready var status = get_node("Status")


func _ready() -> void:
	contents.connect("item_activated", self, "_on_item_activated")
	find_field.placeholder_text = "Find in the module..."
	find_field.connect("text_changed", self, "_on_find_typed")
	# Enter steps to the next hit. 3.5's `text_entered` cannot tell Enter and
	# Shift+Enter apart, so the shift key is read while Enter is arriving; a
	# gui_input filter would mean accepting the event the LineEdit handles.
	find_field.connect("text_entered", self, "_on_find_entered")
	find_field.connect("gui_input", self, "_on_find_key")
	get_node("Master/FindRow/FindPrevious").connect("pressed", self, "_on_find_previous")
	get_node("Master/FindRow/FindNext").connect("pressed", self, "_on_find_next")
	_set_window_title(TITLE)
	_size_window()
	refresh()


#FUNCTION: Draw the current module
#Returns: nothing
#Notes: The tree is the module in memory, not a fresh read of the file: all the
#	app's windows for one module are windows on one document held in a session
#	(ItemSession), so what any of them adds, removes or changes is what this tree
#	draws. A module no window holds is read here, on opening, on View > Module
#	Tree and when the frame opens another module. A document that cannot be read
#	is not drawn as an empty one: the window says what the file is and what went
#	wrong, rather than showing a module with nothing in it.
func refresh() -> void:
	follow_session()
	if not CurrentModule.has_module():
		_show_status(NO_MODULE_TEXT)
		return
	if held != null:
		status.visible = false
		contents.visible = true
		find_row.visible = true
		_fill(held.doc)
		return
	var loaded = api.load_path(CurrentModule.path)
	if not loaded.ok:
		_show_status(_unreadable_text(loaded))
		return
	status.visible = false
	contents.visible = true
	find_row.visible = true
	_fill(loaded.doc)


#FUNCTION: Follow the file's session
#Returns: nothing
#Notes: A window opened from the tree may be the one that makes or joins the
#	module's session - a creature's window does when the section window is not
#	open - so the door calls this after showing it. Connecting does not redraw:
#	a session just read from the file is the tree that is already drawn. The
#	redraw comes when a window commits a change (the signals below), and it puts
#	back the rows the author had opened and the row they had selected, so a
#	commit no longer shuts the row they are working from.
func follow_session() -> void:
	var next = ItemSession.find(_host(), CurrentModule.path)
	if next == held:
		return
	if held != null:
		if held.is_connected("changed", self, "_on_session_changed"):
			held.disconnect("changed", self, "_on_session_changed")
		if held.is_connected("creatures_changed", self, "_on_session_changed"):
			held.disconnect("creatures_changed", self, "_on_session_changed")
		if held.is_connected("regions_changed", self, "_on_session_changed"):
			held.disconnect("regions_changed", self, "_on_session_changed")
		if held.is_connected("conversations_changed", self, "_on_session_changed"):
			held.disconnect("conversations_changed", self, "_on_session_changed")
		if held.is_connected("flags_changed", self, "_on_session_changed"):
			held.disconnect("flags_changed", self, "_on_session_changed")
	held = next
	if held == null:
		return
	if not held.is_connected("changed", self, "_on_session_changed"):
		held.connect("changed", self, "_on_session_changed")
	if not held.is_connected("creatures_changed", self, "_on_session_changed"):
		held.connect("creatures_changed", self, "_on_session_changed")
	# A place window commits through the regions side of the session, which says
	# so on this signal rather than on `changed`: a place edited in its window is
	# the row's news here, whichever door the window was opened from.
	if not held.is_connected("regions_changed", self, "_on_session_changed"):
		held.connect("regions_changed", self, "_on_session_changed")
	# A conversation's window commits through the conversations side of the
	# session for the same reason: its entries are the section's records, not the
	# regions' or the items'.
	if not held.is_connected("conversations_changed", self, "_on_session_changed"):
		held.connect("conversations_changed", self, "_on_session_changed")
	# A flag declared, moved or dropped in the flags window is the section's own
	# news the same way, and the tree draws its rows from it.
	if not held.is_connected("flags_changed", self, "_on_session_changed"):
		held.connect("flags_changed", self, "_on_session_changed")


# A window merged a record in or removed one, or replaced the whole tree (id ""):
# the tree is that tree, so it is drawn again.
func _on_session_changed(_id = null) -> void:
	if held != null and CurrentModule.path != "":
		refresh()


# What the window says when the document could not be read: the file as the app
# spells it, and the first of the problems that stopped it.
func _unreadable_text(loaded: Dictionary) -> String:
	var reason = "the file could not be read"
	if not loaded.errors.empty():
		reason = str(loaded.errors[0])
	return "Could not read %s\n%s" % [CurrentModule.display(CurrentModule.path), reason]


func _show_status(text: String) -> void:
	contents.clear()
	contents.visible = false
	# No tree, nothing to find in: the row goes with the tree, and the search with
	# it, so a needle typed at one module is not left standing for the next.
	find_row.visible = false
	find_field.text = ""
	hits = []
	hit_at = -1
	haystacks = {}
	drawn = {}
	status.text = text
	status.visible = true


#FUNCTION: The tree
#Params: the module document
#Returns: nothing
#Notes: The root is the module's name, by the same rule the frame and the items
#	wizard read it - the file's name, which is what the document is written
#	under. Sections carry their count, so an empty one is visible as empty. The
#	regions walk guards every level: tolerant loading lets a hand-edited file
#	through, and the tree is not the place a malformed region should crash.
#	The rows it finds were there before the redraw are put back as they were, and
#	the find row's needle - if one is typed - searched again, landing on the hit
#	the author was on: a commit in a window is not a reason to lose one's place.
#	It opens one level deep, so a redraw with nothing kept (the first draw) is
#	the module and its five sections and nothing under them.
func _fill(doc: Dictionary) -> void:
	var place = _saved_place()
	drawn = doc
	contents.clear()
	haystacks = {}
	hits = []
	hit_at = -1
	var root = contents.create_item()
	root.set_text(0, CurrentModule.name())
	# The module itself is the root row's one door: the window on the file's own
	# fields, which in turn opens the three section editors.
	root.set_metadata(0, SECTION_MODULE)
	# The module's own fields are its row's strings; what the sections draw is
	# their rows' business.
	_set_haystack(root, _owned_strings(doc,
		["items", "creatures", "regions", "conversations", "flags"]))
	var catalogue = _catalogue(doc)
	_fill_items(root, api.definitions_of(doc))
	_fill_creatures(root, _creatures_of(doc))
	_fill_regions(root, _regions_of(doc), catalogue)
	_fill_conversations(root, doc, Conversations.resrefs(doc))
	_fill_flags(root, Flags.declarations_of(doc))
	root.set_collapsed(false)
	_restore_place(place)
	_search(find_field.text, place["hit"])


func _fill_items(parent: TreeItem, definitions: Array) -> void:
	var section = _section(parent, "Items (%d)" % definitions.size(), SECTION_ITEMS)
	for definition in definitions:
		if typeof(definition) != TYPE_DICTIONARY:
			continue
		var tag = _text_of(definition, "id", "")
		var named = _definition_name(definition)
		var row = _row(section)
		# A definition reads as the name a player is shown; when it has none, the
		# tag is all there is to read. The tag the record is addressed by - which
		# the row no longer says - is the row's tooltip. The whole definition is
		# the row's to find: an item is one record, drawn as one row.
		_set_haystack(row, _owned_strings(definition, []))
		row.set_text(0, named if named != "" else (tag if tag != "" else "(no tag)"))
		row.set_tooltip(0, "item definition: " + (tag if tag != "" else "(no tag)"))
		# The one kind of row that is a door to a record of its own: an item's row
		# opens that item's window, which edits the record the tag names and
		# nothing else. A record with no tag stands for nothing a window could be
		# opened on, so its row is there to be read.
		if tag != "":
			row.set_metadata(0, {ITEM_META: tag})


# The creatures the module defines, drawn the way the items are: a person is a
# definition like a thing is, and reads as the name it is shown by, with its tag
# in the tooltip. The section is drawn whether the document holds it or not - a
# module written before creatures existed says "Creature templates (0)" rather than
# leaving
# the reader to wonder.
func _fill_creatures(parent: TreeItem, definitions: Array) -> void:
	var section = _section(parent, "Creature templates (%d)" % definitions.size(),
		SECTION_CREATURES)
	for definition in definitions:
		if typeof(definition) != TYPE_DICTIONARY:
			continue
		var tag = _text_of(definition, "id", "(no tag)")
		var named = _definition_name(definition)
		var row = _row(section)
		row.set_text(0, named if named != "" else tag)
		row.set_tooltip(0, "creature template: " + tag)
		_set_haystack(row, _owned_strings(definition, []))
		if tag != "(no tag)":
			row.set_metadata(0, {CREATURE_META: tag})


# The conversations the module holds, drawn after its regions: every dialogue is
# a record of its own, not a run of spaces, so its row reads as the resref it is
# named by, how many entries it holds, and - in the tooltip, where a row has one
# line - the first thing a player hears. The section is drawn whether the document
# holds it or not, as the creatures section is.
func _fill_conversations(parent: TreeItem, doc: Dictionary, resrefs: Array) -> void:
	var section = _section(parent, "Conversations (%d)" % resrefs.size(),
		SECTION_CONVERSATIONS)
	for resref in resrefs:
		var entries = Conversations.entries(doc, str(resref))
		var row = _row(section)
		row.set_text(0, "%s (%d %s)" % [resref, entries.size(),
			"entry" if entries.size() == 1 else "entries"])
		row.set_tooltip(0, Conversations.opening_line(
			Conversations.first_entry(doc, str(resref)), 80))
		row.set_metadata(0, {CONVERSATION_META: str(resref)})
		# A conversation's entries have no rows of their own, so the dialogue is
		# one row to find: what its entries say is the conversation's.
		_set_haystack(row, _owned_strings(Conversations.definition(doc, str(resref)), []))


# The flags the module declares, drawn after its conversations: a row says the
# name a SetFlag action and a condition ask by, and whose state it is. The section
# is drawn whether the document holds it or not, as the creatures section is - an
# empty one means every flag the module uses is the world's own, which is not a
# fault. A flag's row is not a door: nothing in the document holds one flag, so
# this is a row to read, and the section row is the one door, onto the flags list.
func _fill_flags(parent: TreeItem, declarations: Array) -> void:
	var section = _section(parent, "Flags (%d)" % declarations.size(), SECTION_FLAGS)
	for declaration in declarations:
		if typeof(declaration) != TYPE_DICTIONARY:
			continue
		var name = str(declaration.get("name", ""))
		if name == "":
			continue
		var spelling = declaration.get("of")
		var subjects = Flags.words_of(spelling if typeof(spelling) == TYPE_STRING else "")
		var row = _row(section)
		row.set_text(0, "%s (%s)" % [name, subjects])
		row.set_tooltip(0, "flag: %s - %s" % [name, subjects])
		# The row is one record to find: its name is in its own text, and the
		# declaration holds nothing else worth searching.
		_set_haystack(row, [name, subjects])


func _fill_regions(parent: TreeItem, regions: Array, catalogue: Dictionary) -> void:
	var section = _section(parent, "Regions (%d)" % regions.size(), SECTION_REGIONS)
	for r in range(regions.size()):
		if typeof(regions[r]) != TYPE_DICTIONARY:
			continue
		var region_row = _row(section)
		var region_name = _named(regions[r], "(unnamed region)")
		region_row.set_text(0, region_name)
		# The tooltip names the kind of record and the name the document addresses
		# it by, so a row that reads as a name still says what it is.
		region_row.set_tooltip(0, "region: " + region_name)
		region_row.set_metadata(0, _place_meta("region", {"region": r}))
		# A place row carries its own fields; the places under it are their rows'.
		_set_haystack(region_row, _owned_strings(regions[r], ["locations"]))
		var locations = regions[r].get("locations")
		if typeof(locations) != TYPE_ARRAY:
			continue
		for l in range(locations.size()):
			if typeof(locations[l]) != TYPE_DICTIONARY:
				continue
			var location_row = _row(region_row)
			var location_name = _named(locations[l], "(unnamed location)")
			location_row.set_text(0, location_name)
			location_row.set_tooltip(0, "location: " + location_name)
			location_row.set_metadata(0, _place_meta("location", {"region": r, "location": l}))
			_set_haystack(location_row, _owned_strings(locations[l], ["spaces"]))
			var spaces = locations[l].get("spaces")
			if typeof(spaces) != TYPE_ARRAY:
				continue
			for s in range(spaces.size()):
				if typeof(spaces[s]) != TYPE_DICTIONARY:
					continue
				var space_row = _row(location_row)
				var tag = _text_of(spaces[s], "id", "(no id)")
				space_row.set_text(0, _holder_text(spaces[s], tag))
				space_row.set_tooltip(0, "space: " + tag)
				space_row.set_metadata(0, _place_meta("space",
					{"region": r, "location": l, "space": s}))
				_set_haystack(space_row, _owned_strings(spaces[s], ["occupants",
					"provisions"]))
				_fill_holdings(space_row, spaces[s], catalogue,
					{"region": r, "location": l, "space": s})


# What a place row says it is, and where the place sits: a region, a location or a
# space row is the door to that place's own window (place_editor), opened by the
# same key the Regions list asks for, so both doors raise the one window.
func _place_meta(kind: String, at: Dictionary) -> Dictionary:
	return {PLACE_META: kind, PLACE_AT: at}


#FUNCTION: What a space holds
#Params: the row to hang them under, the space, the definitions a placement names,
#	and the space's address
#Returns: nothing
#Notes: The people come first and then the things, which is the order the document
#	writes them in. A placement is held by its holder and only the holder differs
#	(ModuleSchemas.md §4), so a person's kit is read here as well - but under the
#	key the schema gives it, `provisions`, while a placed container's insides are
#	`contents`. A person holding a thing is not the walk repeating: the holder is
#	a different kind of record. Each row carries the placement's address - the
#	space and the path in it, list key and index alternating - and is a door into
#	that placement's own window, the one the space's People and Things lists open.
func _fill_holdings(parent: TreeItem, holder: Dictionary, catalogue: Dictionary,
		at: Dictionary) -> void:
	for entry in _placed_records(holder, "occupants"):
		var person = entry["record"]
		var person_row = _row(parent)
		person_row.set_text(0, _person_text(person, catalogue))
		person_row.set_tooltip(0, "person: " + _text_of(person, "id", "(no id)"))
		person_row.set_metadata(0, _placement_meta("person",
			_with_path(at, ["occupants", entry["index"]])))
		# The person's own record, not the kit drawn under them.
		_set_haystack(person_row, _owned_strings(person, ["provisions"]))
		for kit in _placed_records(person, "provisions"):
			_fill_thing(person_row, kit["record"], catalogue,
				_with_path(at, ["occupants", entry["index"], "provisions", kit["index"]]))
	for entry in _placed_records(holder, "provisions"):
		_fill_thing(parent, entry["record"], catalogue,
			_with_path(at, ["provisions", entry["index"]]))


#FUNCTION: A placed thing
#Params: the row to hang it under, the placement, the definitions a placement names,
#	and the placement's address
#Returns: nothing
#Notes: Its own row here, and a row under it for each placement inside it - a
#	quiver's arrows, a chest's torch - to whatever depth the document nests them.
#	The walk ends because `contents` are nested records rather than references to
#	records, so a thing cannot be inside itself. Every row is a door into that
#	thing's own window, as a person's row is.
func _fill_thing(parent: TreeItem, thing: Dictionary, catalogue: Dictionary,
		at: Dictionary) -> void:
	var thing_row = _row(parent)
	thing_row.set_text(0, _thing_text(thing, catalogue))
	thing_row.set_tooltip(0, "thing: " + _text_of(thing, "id", "(no id)"))
	thing_row.set_metadata(0, _placement_meta("thing", at))
	# The thing's own record, not what it holds: its contents are rows below.
	_set_haystack(thing_row, _owned_strings(thing, ["contents"]))
	for entry in _placed_records(thing, "contents"):
		_fill_thing(thing_row, entry["record"], catalogue,
			_with_path(at, ["contents", entry["index"]]))


# What a placement row says it is, and where the placement sits: a person or a
# thing row is the door to that placement's own window, opened by the same key the
# space's list asks for, so both doors raise the one window.
func _placement_meta(kind: String, at: Dictionary) -> Dictionary:
	return {PLACEMENT_META: kind, PLACEMENT_AT: at}


# The address of a placement: the space's and the path in it.
func _with_path(at: Dictionary, steps: Array) -> Dictionary:
	var address = at.duplicate()
	address["path"] = steps
	return address


# What a space reads as: the id it is addressed by, and what it holds counted. A
# space holding nothing is its bare id, so the count appears only where there is
# something to count - which is most of a module's spaces.
func _holder_text(holder: Dictionary, tag: String) -> String:
	var counts = PoolStringArray()
	var people = _records(holder, "occupants").size()
	var things = _records(holder, "provisions").size()
	if people > 0:
		counts.append("%d %s" % [people, "person" if people == 1 else "people"])
	if things > 0:
		counts.append("%d %s" % [things, "thing" if things == 1 else "things"])
	if counts.empty():
		return tag
	return "%s (%s)" % [tag, counts.join(", ")]


# A person reads as the tag the module placed them under and what a player is
# shown: the placement's own name, else the name of the definition they were
# placed from, else that definition's id - the rule the placement side reads a
# person by, and the reason a placed person is a row here rather than only in the
# creatures section.
func _person_text(person: Dictionary, catalogue: Dictionary) -> String:
	var tag = _text_of(person, "id", "(no id)")
	var creature = _text_of(person, "creature", "")
	var shown = _text_of(person, "name", "")
	if shown == "":
		shown = _definition_name(catalogue["creatures"].get(creature))
	return _tagged_text(tag, creature if shown == "" else shown)


# A thing reads as the tag it was placed under, the name of the definition it is
# an instance of, and how many of it the placement holds when it says.
func _thing_text(thing: Dictionary, catalogue: Dictionary) -> String:
	var tag = _text_of(thing, "id", "(no id)")
	var text = _tagged_text(tag, _definition_name(catalogue["items"].get(tag)))
	var quantity = thing.get("quantity")
	if typeof(quantity) == TYPE_INT or typeof(quantity) == TYPE_REAL:
		text += " (x%d)" % int(quantity)
	return text


# The tag a record is addressed by, and what it is - the name it is shown by, when
# there is one that says more than the tag already does.
func _tagged_text(tag: String, shown: String) -> String:
	return tag if shown == "" or shown == tag else "%s - %s" % [tag, shown]


# A definition's default name, or "" when it has none to show or is not a record
# the document holds at all.
func _definition_name(definition) -> String:
	if typeof(definition) != TYPE_DICTIONARY:
		return ""
	var name = definition.get("name")
	if typeof(name) != TYPE_DICTIONARY:
		return ""
	return _text_of(name, "default", "")


func _section(parent: TreeItem, text: String, section: String) -> TreeItem:
	var row = _row(parent)
	row.set_text(0, text)
	row.set_metadata(0, section)
	return row


# A row under another, closed. Godot 3.5's TreeItem opens itself unless it is
# told not to, and the tree opens one level deep with the module, so every row
# the author has not opened is closed as it is made.
func _row(parent: TreeItem) -> TreeItem:
	var row = contents.create_item(parent)
	row.set_collapsed(true)
	return row


# A region or location is named by its name; one written without a name still
# needs a row, so it says what it is instead.
func _named(record: Dictionary, fallback: String) -> String:
	var name = record.get("name")
	if typeof(name) != TYPE_STRING or name == "":
		return fallback
	return name


# A string field, or the fallback when the record does not carry one.
func _text_of(record: Dictionary, key: String, fallback: String) -> String:
	var value = record.get(key)
	if typeof(value) != TYPE_STRING or value == "":
		return fallback
	return value


# The regions are the document's own section; the tree reads them here rather
# than through ItemDocument, which owns the items side of the document. A file
# that says nothing usable about regions has none to draw.
func _regions_of(doc: Dictionary) -> Array:
	var regions = doc.get("regions")
	return regions if typeof(regions) == TYPE_ARRAY else []


# The creatures the document defines: the items section one noun over, under its
# own key (ModuleSchemas.md §3). A file written before the section existed has
# none, and the items side of the document says nothing about this one.
func _creatures_of(doc: Dictionary) -> Array:
	var creatures = doc.get("creatures")
	if typeof(creatures) != TYPE_DICTIONARY:
		return []
	var definitions = creatures.get("creature_definitions")
	return definitions if typeof(definitions) == TYPE_ARRAY else []


#FUNCTION: The definitions a placement names, by id
#Params: the module document
#Returns: {items: {id: record}, creatures: {id: record}}
#Notes: What lets a row for a placed thing or person say what it is rather than
#	only what it is called. Of two definitions of one id the first is the one a
#	row resolves to, the way the engine resolves a reference, so what the tree
#	shows is what the game would find.
func _catalogue(doc: Dictionary) -> Dictionary:
	return {"items": _definitions_by_id(api.definitions_of(doc)),
		"creatures": _definitions_by_id(_creatures_of(doc))}


func _definitions_by_id(definitions: Array) -> Dictionary:
	var by_id = {}
	for definition in definitions:
		if typeof(definition) != TYPE_DICTIONARY:
			continue
		var id = _text_of(definition, "id", "")
		if id != "" and not by_id.has(id):
			by_id[id] = definition
	return by_id


# The records a key holds - the people in a space, the things in a space or in a
# person's hands, the things in a container - skipping what a hand-edited file put
# there that is not a record.
func _records(record: Dictionary, key: String) -> Array:
	var value = record.get(key)
	if typeof(value) != TYPE_ARRAY:
		return []
	var records = []
	for entry in value:
		if typeof(entry) == TYPE_DICTIONARY:
			records.append(entry)
	return records


# The same list with each record's own place in it kept: [{index, record}], an
# entry that is not a record passed over. The index is what a placement's address
# is made of - a record the document does not give a name is told apart by where
# it sits - so the walk that draws the rows carries it.
func _placed_records(record: Dictionary, key: String) -> Array:
	var value = record.get(key)
	if typeof(value) != TYPE_ARRAY:
		return []
	var entries = []
	for index in range(value.size()):
		if typeof(value[index]) == TYPE_DICTIONARY:
			entries.append({"index": index, "record": value[index]})
	return entries


#FUNCTION: The strings a record stands for
#Params: the record, and the keys whose records are drawn as rows beneath it
#Returns: every string field the record holds, to whatever depth
#Notes: A row is the unit of a hit, so a record's nested records are not its own
#	strings when they have rows of their own: the `skip` keys are where this
#	walk stops and a row below starts. Numbers and flags are not searchable - an
#	id, a name, a line and a reference are strings, and the rest is not something
#	an author types into a find field.
func _owned_strings(record: Dictionary, skip: Array) -> Array:
	var found = []
	for key in record:
		if not skip.has(key):
			_collect_strings(record[key], found)
	return found


func _collect_strings(value, found: Array) -> void:
	if typeof(value) == TYPE_STRING:
		if value != "":
			found.append(value)
	elif typeof(value) == TYPE_ARRAY:
		for entry in value:
			_collect_strings(entry, found)
	elif typeof(value) == TYPE_DICTIONARY:
		for key in value:
			_collect_strings(value[key], found)


func _set_haystack(row: TreeItem, strings: Array) -> void:
	haystacks[row] = strings


#FUNCTION: What the field says, searched
#Params: the needle, and the row path to stand on when a redraw searches again
#Returns: nothing
#Notes: Matching is a case-insensitive substring of any string the row stands
#	for, one hit per row however many of its strings match. The hits are the rows
#	in tree order - a depth-first walk, so stepping reads down the map - and the
#	first is revealed as the author types. An empty field clears the hits and the
#	count and leaves the selection where the author put it.
func _search(needle: String, wanted := "") -> void:
	hits = []
	hit_at = -1
	var text = needle.strip_edges().to_lower()
	var root = contents.get_root()
	if text == "" or root == null:
		find_count.text = ""
		return
	hits = _hits_under(root, text)
	if hits.empty():
		find_count.text = "no match"
		return
	var index = 0
	if wanted != "":
		var rows = _rows_by_path()
		if rows.has(wanted) and hits.has(rows[wanted]):
			index = hits.find(rows[wanted])
	_stand_on(index)


func _hits_under(row: TreeItem, needle: String) -> Array:
	var found = [] if not _row_matches(row, needle) else [row]
	var child = row.get_children()
	while child != null:
		found += _hits_under(child, needle)
		child = child.get_next()
	return found


func _row_matches(row: TreeItem, needle: String) -> bool:
	if not haystacks.has(row):
		return false
	for text in haystacks[row]:
		if str(text).to_lower().find(needle) != -1:
			return true
	return false


# Stand on a hit: say where it sits in the count, and reveal it.
func _stand_on(index: int) -> void:
	hit_at = index
	find_count.text = "%d of %d" % [hit_at + 1, hits.size()]
	_reveal(hits[hit_at])


# Show a row: every row above it is opened, the row is selected and scrolled to,
# and the row itself is left as it was - what it holds stays shut until the
# author opens it.
func _reveal(row: TreeItem) -> void:
	var above = row.get_parent()
	while above != null:
		above.set_collapsed(false)
		above = above.get_parent()
	row.select(0)
	contents.scroll_to_item(row)


func _on_find_typed(text: String) -> void:
	_search(text)


# Enter steps to the next hit and Shift+Enter to the previous one. The focus
# stays in the field while stepping, so Enter here steps rather than opening the
# selected row's record; that is still the tree's own Enter or double-click.
func _on_find_entered(_text: String) -> void:
	_step_find(-1 if Input.is_key_pressed(KEY_SHIFT) else 1)


# Escape clears the search and leaves the selection where it is. The LineEdit
# does nothing with Escape itself, so the key is read here rather than taken.
func _on_find_key(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	if event.pressed and not event.echo and event.scancode == KEY_ESCAPE:
		_clear_find()


func _on_find_previous() -> void:
	_step_find(-1)


func _on_find_next() -> void:
	_step_find(1)


# Wrap at the ends: after the last hit is the first, and before the first the
# last, so stepping never comes to a stop the author has to get out of.
func _step_find(direction: int) -> void:
	if hits.empty():
		return
	_stand_on(posmod(hit_at + direction, hits.size()))


func _clear_find() -> void:
	find_field.text = ""
	_search("")


#FUNCTION: Where the tree stands
#Returns: {expanded: {path: true}, selected: path, hit: path}
#Notes: Kept by row path - the child indices from the root, "" for the root -
#	because a redraw makes new rows and the old ones are gone. Godot 3.5's
#	TreeItem has no index of its own, so the paths are built by a walk carrying
#	them down rather than asked of each row. A row added above another shifts a
#	path, which is taken as it is: the alternative is a second address vocabulary
#	for a document this file already draws.
func _saved_place() -> Dictionary:
	var place = {"expanded": {}, "selected": "", "hit": ""}
	var rows = _rows_by_path()
	for path in rows:
		if not rows[path].is_collapsed():
			place["expanded"][path] = true
	place["selected"] = _path_in(rows, contents.get_selected())
	place["hit"] = _path_in(rows, _hit_row())
	return place


# Every drawn row by its path: "" is the root, "2/0/1" the third section's first
# location's second space. Godot 3.5's TreeItem.get_children() hands back the
# first child rather than a list, so a row's children are walked by get_next().
func _rows_by_path() -> Dictionary:
	var rows = {}
	var root = contents.get_root()
	if root == null:
		return rows
	var pending = [{"row": root, "path": ""}]
	while not pending.empty():
		var step = pending.pop_back()
		var row = step["row"]
		rows[step["path"]] = row
		var child = row.get_children()
		var index = 0
		while child != null:
			var path = str(index) if step["path"] == "" else "%s/%d" % [step["path"], index]
			pending.append({"row": child, "path": path})
			child = child.get_next()
			index += 1
	return rows


# The path of a row in that map, or "" for no row - and for the root, which is
# the row under nothing.
func _path_in(rows: Dictionary, row: TreeItem) -> String:
	if row == null:
		return ""
	for path in rows:
		if rows[path] == row:
			return path
	return ""


func _hit_row() -> TreeItem:
	if hit_at < 0 or hit_at >= hits.size():
		return null
	return hits[hit_at]


# Put the tree back where it stood: the rows that were open open again and the
# selected row is selected. A row the redraw did not draw is not there to open,
# and a row the redraw made new was made closed.
func _restore_place(place: Dictionary) -> void:
	var rows = _rows_by_path()
	for path in place["expanded"]:
		if rows.has(path):
			rows[path].set_collapsed(false)
	var selected = place["selected"]
	if selected != "" and rows.has(selected):
		rows[selected].select(0)


#FUNCTION: Come to the find field
#Returns: nothing
#Notes: The frame's Edit > Find in Module Tree, and Ctrl+F, raise this window and
#	put the cursor in the field with what is typed there selected, so the author
#	types over it or presses Enter to step through what it found.
func focus_find() -> void:
	if not find_row.visible:
		return
	find_field.grab_focus()
	find_field.select(0, find_field.text.length())


#FUNCTION: A row was opened
#Notes: Double-clicking is the tree's one action. The root row - the module
#	itself - opens the window on the file's own fields, which is also the way to
#	the section editors from there. A section row opens that section's editor, an
#	item row opens a window on that item alone, a creature row a window on that
#	creature alone, a conversation row a window on that dialogue alone - the same
#	window a space's choice opens on it - a place row the place's own window, the
#	one the Regions list opens on the same place - and a place's holdings row the
#	window on that person
#	or thing, the one the space's People and Things lists open on it. A row with no
#	door says nothing: the tree shows the module, and its editors are the scenes
#	that edit it.
func _on_item_activated() -> void:
	var section = _selected_section()
	if section == SECTION_MODULE:
		_open_editor(MODULE_SCENE, MODULE_TITLE)
		return
	if section == SECTION_ITEMS:
		_open_editor(ITEMS_SCENE, ITEMS_TITLE)
	elif section == SECTION_CREATURES:
		_open_editor(CREATURES_SCENE, CREATURES_TITLE)
	elif section == SECTION_REGIONS:
		_open_editor(REGIONS_SCENE, REGIONS_TITLE)
		return
	elif section == SECTION_CONVERSATIONS:
		_open_editor(CONVERSATIONS_SCENE, CONVERSATIONS_TITLE)
	elif section == SECTION_FLAGS:
		_open_editor(FLAGS_SCENE, FLAGS_TITLE)
	var item = _selected_item()
	if item != "":
		_open_item(item)
	var creature = _selected_creature()
	if creature != "":
		_open_creature(creature)
	var conversation = _selected_conversation()
	if conversation != "":
		_open_conversation(conversation)
	var place = _selected_place()
	if not place.empty():
		_open_place(str(place["kind"]), place["at"])
	var placement = _selected_placement()
	if not placement.empty():
		_open_placement(str(placement["kind"]), placement["at"])


func _selected_section() -> String:
	var value = _selected_metadata()
	return value if typeof(value) == TYPE_STRING else ""


func _selected_item() -> String:
	var value = _selected_metadata()
	if typeof(value) != TYPE_DICTIONARY:
		return ""
	return str(value.get(ITEM_META, ""))


func _selected_creature() -> String:
	var value = _selected_metadata()
	if typeof(value) != TYPE_DICTIONARY:
		return ""
	return str(value.get(CREATURE_META, ""))


func _selected_conversation() -> String:
	var value = _selected_metadata()
	if typeof(value) != TYPE_DICTIONARY:
		return ""
	return str(value.get(CONVERSATION_META, ""))


# The kind of place a selected row stands for and its address, or an empty
# dictionary for any other row.
func _selected_place() -> Dictionary:
	var value = _selected_metadata()
	if typeof(value) != TYPE_DICTIONARY:
		return {}
	var kind = value.get(PLACE_META, "")
	if typeof(kind) != TYPE_STRING or kind == "":
		return {}
	var at = value.get(PLACE_AT)
	return {"kind": kind, "at": at if typeof(at) == TYPE_DICTIONARY else {}}


# The kind of placement a selected row stands for and its address, or an empty
# dictionary for any other row.
func _selected_placement() -> Dictionary:
	var value = _selected_metadata()
	if typeof(value) != TYPE_DICTIONARY:
		return {}
	var kind = value.get(PLACEMENT_META, "")
	if typeof(kind) != TYPE_STRING or kind == "":
		return {}
	var at = value.get(PLACEMENT_AT)
	return {"kind": kind, "at": at if typeof(at) == TYPE_DICTIONARY else {}}


func _selected_metadata():
	var row = contents.get_selected()
	return null if row == null else row.get_metadata(0)


func _open_editor(scene_path: String, title: String) -> Control:
	var window = WindowOpener.open_or_raise(_host(), scene_path, title)
	# The editor's ready has run, so a session it read or made is in the store.
	follow_session()
	return window


#FUNCTION: An item's own window
#Params: the tag of the item, as the row carries it
#Returns: nothing
#Notes: An item's row is a door into its record, not into the list of records:
#	the window on that item is the only one this opens. It joins the session a
#	window already holds for the file when there is one, and reads the file itself
#	when there is none (item_description.show_node), so the window can hold and
#	write the section with no items window raised beside it.
func _open_item(id: String) -> void:
	var host = _host()
	if host == null:
		return
	var session = ItemSession.find(host, CurrentModule.path)
	var window = WindowOpener.open_or_raise(host, ITEM_SCENE, ITEM_TITLE % id, id)
	if window == null:
		return
	for content in window.get_children():
		if content.has_method("show_node"):
			content.show_node(id, session)
			break
	# The window has read or joined the file's session by now; the tree follows it
	# so a commit made there is drawn here.
	follow_session()


#FUNCTION: A creature's own window
#Params: the tag of the creature, as the row carries it
#Returns: nothing
#Notes: A creature's row is a door into its record, not into the list of records:
#	the window on that creature is the only one this opens. It joins the session
#	a window already holds for the file when there is one, and reads the file
#	itself when there is none (creature_editor.show_node), so the window can hold
#	and write the section with no creatures editor raised beside it.
func _open_creature(id: String) -> void:
	var host = _host()
	if host == null:
		return
	var session = ItemSession.find(host, CurrentModule.path)
	var window = WindowOpener.open_or_raise(host, CREATURE_SCENE, CREATURE_TITLE % id, id)
	if window == null:
		return
	for content in window.get_children():
		if content.has_method("show_node"):
			content.show_node(id, session)
			break
	# The window has read or joined the file's session by now; the tree follows it
	# so a commit made there is drawn here.
	follow_session()


#FUNCTION: A conversation's own window
#Params: the resref the row carries
#Returns: nothing
#Notes: A conversation's row is a door into its record, not into the list of them:
#	the window on that dialogue is the only one this opens (conversation_editor),
#	and it is the same window a space's choice opens on the same conversation, since
#	both ask for it by the same key (ConversationEditor.window_key). The window
#	joins the session a window already holds for the file when there is one, and
#	reads the file itself when there is none.
func _open_conversation(resref: String) -> void:
	var host = _host()
	if host == null:
		return
	var session = ItemSession.find(host, CurrentModule.path)
	ConversationEditor.open_conversation(host, session, resref)
	# The window has read or joined the file's session by now; the tree follows it
	# so a commit made there is drawn here.
	follow_session()


#FUNCTION: A place's own window
#Params: the kind of place - "region", "location" or "space" - and the address the
#	row carries
#Returns: nothing
#Notes: The row is the same door the Regions list has: the window is asked for by
#	the key the list asks for (place_editor.window_key), so the same place opens
#	one window whichever door the author came through, and opening it again raises
#	that window rather than stacking a second. The window joins the session a
#	window already holds for the file when there is one, and reads the file itself
#	when there is none, so this row is the only window it opens.
func _open_place(kind: String, at: Dictionary) -> void:
	var host = _host()
	if host == null:
		return
	var doc = _drawn_doc()
	if doc.empty():
		return
	var key = PlaceEditor.window_key(kind, at, doc)
	var window = WindowOpener.open_or_raise(host, PLACE_SCENE, _place_title(kind, at, doc), key)
	if window == null:
		return
	for content in window.get_children():
		if content.has_method("show_place"):
			content.show_place(kind, at, held)
			break
	# The window has read or joined the file's session by now; the tree follows it
	# so a commit made there is drawn here.
	follow_session()


#FUNCTION: A placement's own window
#Params: whether it is a person or a thing, and the address the row carries - the
#	space and the path in it
#Returns: nothing
#Notes: The same door the space's People and Things lists have: the window is
#	asked for by the key the list asks for (place_editor.placement_key), so the
#	same person or thing opens one window whichever door the author came through,
#	and opening it again raises that window rather than stacking a second. The
#	window joins the session a window already holds for the file when there is one,
#	and reads the file itself when there is none, so this row is the only window it
#	opens.
func _open_placement(kind: String, at: Dictionary) -> void:
	var host = _host()
	if host == null:
		return
	var doc = _drawn_doc()
	if doc.empty():
		return
	var key = PlaceEditor.placement_key(kind, at, doc)
	var window = WindowOpener.open_or_raise(host, PLACEMENT_SCENE,
		PlaceEditor.placement_title(kind, at, doc), key)
	if window == null:
		return
	for content in window.get_children():
		if content.has_method("show_placement"):
			content.show_placement(kind, at, held)
			break
	# The window has joined the file's session by now; the tree follows it so a
	# commit made there is drawn here.
	follow_session()


# The document the rows were drawn from: the one the app's windows hold, when one
# does, and the file's own reading otherwise. The address a row carries is an
# index into this document's arrays.
func _drawn_doc() -> Dictionary:
	return held.doc if held != null else drawn


# What a place's window reads as before it names itself, the same text the list
# puts on it.
func _place_title(kind: String, at: Dictionary, doc: Dictionary) -> String:
	var places = Regions.new()
	var r = int(at.get("region", -1))
	var region = _record_by(places.regions_of(doc), r)
	if kind == "region":
		return "Region - " + _named(region, "(unnamed region)")
	var l = int(at.get("location", -1))
	var location = _record_by(places.locations_of(doc, r), l)
	if kind == "location":
		return "Location - %s / %s" % [_named(region, "(unnamed region)"),
			_named(location, "(unnamed location)")]
	var space = _record_by(places.spaces_of(doc, r, l), int(at.get("space", -1)))
	return "Space - " + _text_of(space, "id", "(no id)")


# The record at an address step, when there is one to be found there.
func _record_by(records: Array, index: int) -> Dictionary:
	if index < 0 or index >= records.size() or typeof(records[index]) != TYPE_DICTIONARY:
		return {}
	return records[index]
# a window inside a window would be dragged by the wrong title bar. The panel
# itself is not the host - its parent is.
func _host() -> Node:
	var parent = get_parent()
	if parent != null and parent.has_method("set_window_title") and parent.get_parent() != null:
		return parent.get_parent()
	return parent


func _set_window_title(text: String) -> void:
	var window = get_parent()
	if window != null and window.has_method("set_window_title"):
		window.set_window_title(text)


func _size_window() -> void:
	var window = get_parent()
	if not (window is Control):
		return
	window.rect_min_size = MIN_SIZE
	var host = window.get_parent()
	if not (host is Control):
		return
	# The tree is a contents pane rather than a dialog: it opens down the left
	# side, beside the launchers, at the size the tree wants at the size the type
	# is drawn - no larger than the room there is. The top leaves the panel's
	# title bar and the frame's menu row above it, and the floor keeps it usable
	# when the app's window is small.
	var room = Vector2(host.rect_size.x, host.rect_size.y)
	var top = TOP_GUTTER
	var chrome = window.get("chrome_bezel_top")
	if typeof(chrome) == TYPE_REAL or typeof(chrome) == TYPE_INT:
		top = float(chrome) * 2.0
	var wanted = OPEN_SIZE * UiScale.scale
	var width = max(MIN_SIZE.x, min(wanted.x, room.x - LEFT_GUTTER * 2))
	var height = max(MIN_SIZE.y, min(wanted.y, room.y - top - LEFT_GUTTER))
	window.anchor_left = 0.0
	window.anchor_top = 0.0
	window.anchor_right = 0.0
	window.anchor_bottom = 0.0
	window.margin_left = LEFT_GUTTER
	window.margin_top = top
	window.margin_right = LEFT_GUTTER + width
	window.margin_bottom = top + height