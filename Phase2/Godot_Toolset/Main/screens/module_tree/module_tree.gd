#MODULE TREE:
#	The current module's contents, read-only. The app works on one module at a time
#	(CurrentModule), and this window draws what that module holds: its sections of
#	definitions - the items and the creatures, each by the name it is shown by,
#	with the tag it is addressed by in the row's tooltip; the conversations, by the
#	resref every reference names them by, how many entries each holds and the first
#	line a player hears - and its regions, down to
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
#	A person placed in a space reads as the creature definition they were placed
#	from.
#	It opens with the module: the frame shows it when a module is opened, and
#	View > Module Tree brings it back. With no module, or a document that cannot
#	be read, the window says so in place of a tree of contents.

extends Control

const ItemDocument = preload("res://middleware/items/ItemDocument.gd")
const ItemSession = preload("res://middleware/items/ItemSession.gd")
const Regions = preload("res://middleware/module/RegionsDocument.gd")
const Conversations = preload("res://middleware/module/Conversations.gd")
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
const MODULE_SCENE := "res://screens/module_editor/module_editor.tscn"
const PLACE_SCENE := "res://screens/regions_editor/place_editor.tscn"
const PLACEMENT_SCENE := "res://screens/regions_editor/placement_editor.tscn"
const ITEMS_TITLE := "Items"
# The item window's title is the item it holds, since one of these windows is
# opened per item and two of them side by side have to be told apart.
const ITEM_TITLE := "Item - %s"
const CREATURES_TITLE := "Creatures"
const CREATURE_TITLE := "Creature - %s"
const REGIONS_TITLE := "Regions"
const CONVERSATIONS_TITLE := "Conversations"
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

var api = ItemDocument.new()
# The module document as the app's windows hold it in memory, when one is held:
# every editor for the module is a window on this one tree (ItemSession), so the
# tree draws it rather than reading the file over it, and redraws when a window
# adds, removes or changes a record.
var held = null
# The document the rows in the tree were drawn from, when no window holds it:
# what a place row's door reads the place at, without reading the file again.
var drawn = {}

onready var contents = get_node("Contents")
onready var status = get_node("Status")


func _ready() -> void:
	contents.connect("item_activated", self, "_on_item_activated")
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
		_fill(held.doc)
		return
	var loaded = api.load_path(CurrentModule.path)
	if not loaded.ok:
		_show_status(_unreadable_text(loaded))
		return
	status.visible = false
	contents.visible = true
	_fill(loaded.doc)


#FUNCTION: Follow the file's session
#Returns: nothing
#Notes: A window opened from the tree may be the one that makes or joins the
#	module's session - a creature's window does when the section window is not
#	open - so the door calls this after showing it. Connecting does not redraw:
#	a session just read from the file is the tree that is already drawn, and
#	redrawing would collapse the rows the author is standing in. The redraw
#	comes when a window commits a change (the signals below).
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
func _fill(doc: Dictionary) -> void:
	drawn = doc
	contents.clear()
	var root = contents.create_item()
	root.set_text(0, CurrentModule.name())
	# The module itself is the root row's one door: the window on the file's own
	# fields, which in turn opens the three section editors.
	root.set_metadata(0, SECTION_MODULE)
	var catalogue = _catalogue(doc)
	_fill_items(root, api.definitions_of(doc))
	_fill_creatures(root, _creatures_of(doc))
	_fill_regions(root, _regions_of(doc), catalogue)
	_fill_conversations(root, doc, Conversations.resrefs(doc))


func _fill_items(parent: TreeItem, definitions: Array) -> void:
	var section = _section(parent, "Items (%d)" % definitions.size(), SECTION_ITEMS)
	for definition in definitions:
		if typeof(definition) != TYPE_DICTIONARY:
			continue
		var tag = _text_of(definition, "id", "")
		var named = _definition_name(definition)
		var row = contents.create_item(section)
		# A definition reads as the name a player is shown; when it has none, the
		# tag is all there is to read. The tag the record is addressed by - which
		# the row no longer says - is the row's tooltip.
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
# module written before creatures existed says "Creatures (0)" rather than leaving
# the reader to wonder.
func _fill_creatures(parent: TreeItem, definitions: Array) -> void:
	var section = _section(parent, "Creatures (%d)" % definitions.size(), SECTION_CREATURES)
	for definition in definitions:
		if typeof(definition) != TYPE_DICTIONARY:
			continue
		var tag = _text_of(definition, "id", "(no tag)")
		var named = _definition_name(definition)
		var row = contents.create_item(section)
		row.set_text(0, named if named != "" else tag)
		row.set_tooltip(0, "creature definition: " + tag)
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
		var row = contents.create_item(section)
		row.set_text(0, "%s (%d %s)" % [resref, entries.size(),
			"entry" if entries.size() == 1 else "entries"])
		row.set_tooltip(0, Conversations.opening_line(
			Conversations.first_entry(doc, str(resref)), 80))
		row.set_metadata(0, {CONVERSATION_META: str(resref)})


func _fill_regions(parent: TreeItem, regions: Array, catalogue: Dictionary) -> void:
	var section = _section(parent, "Regions (%d)" % regions.size(), SECTION_REGIONS)
	for r in range(regions.size()):
		if typeof(regions[r]) != TYPE_DICTIONARY:
			continue
		var region_row = contents.create_item(section)
		var region_name = _named(regions[r], "(unnamed region)")
		region_row.set_text(0, region_name)
		# The tooltip names the kind of record and the name the document addresses
		# it by, so a row that reads as a name still says what it is.
		region_row.set_tooltip(0, "region: " + region_name)
		region_row.set_metadata(0, _place_meta("region", {"region": r}))
		var locations = regions[r].get("locations")
		if typeof(locations) != TYPE_ARRAY:
			continue
		for l in range(locations.size()):
			if typeof(locations[l]) != TYPE_DICTIONARY:
				continue
			var location_row = contents.create_item(region_row)
			var location_name = _named(locations[l], "(unnamed location)")
			location_row.set_text(0, location_name)
			location_row.set_tooltip(0, "location: " + location_name)
			location_row.set_metadata(0, _place_meta("location", {"region": r, "location": l}))
			var spaces = locations[l].get("spaces")
			if typeof(spaces) != TYPE_ARRAY:
				continue
			for s in range(spaces.size()):
				if typeof(spaces[s]) != TYPE_DICTIONARY:
					continue
				var space_row = contents.create_item(location_row)
				var tag = _text_of(spaces[s], "id", "(no id)")
				space_row.set_text(0, _holder_text(spaces[s], tag))
				space_row.set_tooltip(0, "space: " + tag)
				space_row.set_metadata(0, _place_meta("space",
					{"region": r, "location": l, "space": s}))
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
		var person_row = contents.create_item(parent)
		person_row.set_text(0, _person_text(person, catalogue))
		person_row.set_tooltip(0, "person: " + _text_of(person, "id", "(no id)"))
		person_row.set_metadata(0, _placement_meta("person",
			_with_path(at, ["occupants", entry["index"]])))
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
	var thing_row = contents.create_item(parent)
	thing_row.set_text(0, _thing_text(thing, catalogue))
	thing_row.set_tooltip(0, "thing: " + _text_of(thing, "id", "(no id)"))
	thing_row.set_metadata(0, _placement_meta("thing", at))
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
	var row = contents.create_item(parent)
	row.set_text(0, text)
	row.set_metadata(0, section)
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