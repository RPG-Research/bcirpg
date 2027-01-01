#PLACEMENT EDITOR WINDOW:
#	One person or thing a space holds, in a window of its own. It is the window a
#	row of a space's People or Things list opens, and the one a holdings row of the
#	module tree opens, so a placement is edited in one window whichever door the
#	author came through. A person is the tag the module places them under, the
#	creature template they were made from, the words the placement carries over
#	it, and their kit; a thing is the item definition it names, how many, and what
#	it holds. What a placement holds is a list of doors in turn: a row opens that
#	thing's own window, which is this window again, so a chest's contents are
#	edited the way the space holding the chest is.
#	The record is not named and looked up again: this window edits the very record
#	the session's tree holds, in place, so an edit is an edit to the tree in memory
#	and File > Save writes it. The window finds the record by identity on every
#	news of the tree, because a sibling added or removed above it moves its index
#	but not the record itself. A record the tree no longer holds - removed in
#	another window, or a reload - closes this window.
#	A record that was just made by Add opens with `added` set: until something is
#	written in it, closing it takes it out again, and File > Save's merge asks this
#	window first, so pressing Add person and saving does not write an empty person.
#	What it does write is checked before it is kept: the space's lists are copied
#	and handed to RegionsDocument.set_placed, which refuses the same shapes the
#	save does, and a refusal leaves the tree as it was.
#	Closing asks - keep the change, drop it, or stay. The window carries no Save:
#	the place's list and the app's File > Save are what write the file.

extends Control

const ItemSession = preload("res://middleware/items/ItemSession.gd")
const Regions = preload("res://middleware/module/RegionsDocument.gd")
const Conversations = preload("res://middleware/module/Conversations.gd")
const ConversationEditor = preload("res://screens/conversations_editor/conversation_editor.gd")
const PlaceEditor = preload("res://screens/regions_editor/place_editor.gd")
const WindowOpener = preload("res://user_interface/window_opener.gd")
const DialogLayout = preload("res://user_interface/dialog_layout.gd")

# The windows a picker's Open raises for a definition the form names: the same
# scenes and titles the module tree's item and creature template rows use, so one
# record is
# one window whichever door asked for it.
const ITEM_SCENE := "res://screens/wizards/item_creation/item_description.tscn"
const CREATURE_SCENE := "res://screens/creature_editor/creature_editor.tscn"
const ITEM_TITLE := "Item - %s"
const CREATURE_TITLE := "Creature template - %s"

# What the panel would like to open at and the smallest it can be dragged to
# before the form scrolls inside itself. It opens down the right side, beside the
# window the row was picked in, with a gutter from that edge.
const OPEN_SIZE := Vector2(640, 520)
const MIN_SIZE := Vector2(420, 300)
const RIGHT_GUTTER := 24.0
# How far across the app window the right side starts, and the room above the
# window when the panel cannot say how tall its title bar is.
const OPEN_ACROSS := 0.4
const TOP_GUTTER := 64.0
# The status bar keeps 3px above and below its row, and the form above it stops 6px
# before the bar.
const STATUS_BAR_MARGIN := 3.0
const STATUS_BAR_GAP := 6.0
# The list a placement's own children go in: a person carries a kit, which is a
# list of things; a thing holds contents, in turn.
const CHILD_KEY := {"person": "provisions", "thing": "contents"}

var api = Regions.new()
# The file's working state, held by the place window (or another) this one joined.
var session = null
# What is being edited: whether it is a person or a thing, the space's address and
# the path in it, the record itself (by reference), and the copy it was last read
# or kept as, which Discard puts back.
var kind := ""
var at := {}
var path := []
var space := {}
# The record itself, by reference, or null while no placement is loaded: an empty
# record just made by Add is a record like any other, so "nothing loaded" is null
# rather than an empty dictionary.
var record = null
var saved := {}
# Set for a record this window's Add made, until it is kept or dropped.
var created := false
# Set while the form holds a change the tree has not been given.
var draft := false
# Set while this window is the one writing the tree, so the tree's own news of
# that write is not read as another window having moved the record.
var writing := false
# What the last refusal was about, so the button that opens the list can show it.
var problems := []
var problems_title := "Problems"
# Why a file this window tried to hold on its own could not be read.
var read_errors = []

onready var form = get_node("Scroll/VBox/Form")
onready var close_dialog = get_node("CloseDialog")
onready var status_label = get_node("StatusBar/CommitRow/StatusLabel")
onready var problems_button = get_node("StatusBar/CommitRow/ProblemsButton")
onready var modified_label = get_node("StatusBar/CommitRow/ModifiedLabel")
onready var close_button = get_node("StatusBar/CommitRow/CloseButton")
onready var problems_dialog = get_node("ProblemsDialog")
onready var problems_list = get_node("ProblemsDialog/List")


func _ready() -> void:
	form.connect("changed", self, "_on_field_changed")
	# What this placement holds is a list of doors in turn: a thing's own window
	# is opened on one row, and Add puts an empty record in the list for its window
	# to write. The window, which holds the document, is what opens, adds and
	# removes.
	form.connect("placement_opened", self, "_on_placement_opened")
	form.connect("placement_added", self, "_on_placement_added")
	form.connect("placement_removed", self, "_on_placement_removed")
	form.connect("placement_selected", self, "_on_placement_selected")
	# A picker's Open is a reference to another record: the item or creature
	# template
	# definition the placement names, or a person's conversation entry.
	form.connect("reference_opened", self, "_on_reference_opened")
	close_button.connect("pressed", self, "_on_close")
	problems_button.connect("pressed", self, "_on_problems_pressed")
	problems_dialog.get_ok().text = "Close"
	close_dialog.get_ok().text = "Discard"
	close_dialog.get_cancel().text = "Stay"
	close_dialog.add_button("Keep changes", true, "keep")
	fit_dialogs()
	fit_status_bar()
	_size_window()
	_set_window_title("Placement")
	_set_status("No placement is loaded")


#FUNCTION: Load one placement
#Params: whether it is a person or a thing, its address (the space and the path in
#	it), the session another window holds when the caller has it in hand, and
#	whether this window's Add just made the record
#Returns: nothing
#Notes: The same record asked for twice is what this window already holds, since
#	this is that record's window: coming back to the row raises the window rather
#	than filling the form again over the author's typing. A path that names no
#	record - a stale row - closes the window rather than opening on nothing.
func show_placement(placement_kind: String, address: Dictionary, held = null,
		added := false) -> void:
	if placement_kind == kind and session != null and not _locate().empty():
		return
	read_errors = []
	if held != null:
		session = held
	elif session == null:
		session = _session_for_file()
	kind = placement_kind
	path = address.get("path", []).duplicate()
	created = added
	draft = false
	if session == null:
		form.clear()
		_set_window_title("Placement")
		if not read_errors.empty():
			_show_errors(read_errors, "Not loaded: ", "Problems - not loaded")
		else:
			_set_status("No module open - open one from File > Open module...")
		return
	_join_session()
	if not _place_from_address(address):
		close_now()
		return
	_settle()
	_set_status("Editing %s" % _label())


#FUNCTION: Whether this window holds a change the tree has not been given
func has_draft() -> bool:
	return draft and session != null


#FUNCTION: Keep what the form holds
#Returns: the problems that stopped it, as a list; empty when the record is written
#Notes: What this window does instead of saving. The fields the form draws are
#	written onto the record in place - a word cleared erases its key - and the
#	space's lists are checked before they stand: the record is validated by the same
#	rules the save uses, on a copy of the document, so a half-written placement is
#	refused in the document's own words and the tree is left as it was. A record
#	with nothing in it is taken out again rather than written empty. The window
#	says the tree moved (regions_changed) so the lists and the module tree draw it.
func keep_draft() -> Array:
	if not has_draft():
		# A record Add made that the author never wrote in is not written: File >
		# Save's merge comes here first, and leaves the tree without it.
		if created and session != null:
			_drop_created()
		return []
	var found = _locate()
	if found.empty():
		return ["%s is not in the module any more" % _label()]
	_space_from(found)
	var before = record.duplicate(true)
	var fields = form.placement_edited()["fields"]
	for key in ["name", "appearance", "conversation", "hidden", "quantity", "takeable"]:
		record.erase(key)
	for key in fields.keys():
		record[key] = fields[key]
	if _is_empty(record):
		_drop()
		draft = false
		created = false
		session.set_modified(true)
		_announce()
		return []
	var errors = _check()
	if not errors.empty():
		_restore(before)
		return errors
	draft = false
	created = false
	session.set_modified(true)
	_settle()
	_set_status("Editing %s" % _label())
	return []


#FUNCTION: Go
#Notes: What the panel calls when there is nothing left for it to be. What was not
#	kept is dropped here, so a window closed from the title bar leaves the tree as
#	it was rather than as it was typed.
func close_now() -> void:
	_discard()
	var window = get_parent()
	if window != null:
		window.queue_free()


# The panel frees its content without calling close_now when it is closed from its
# own button, so the drop happens again from the tree going away. It is idempotent.
func _exit_tree() -> void:
	_discard()


#FUNCTION: Close guard
#Returns: whether the panel may close
func confirm_close() -> bool:
	if not has_draft():
		return true
	close_dialog.window_title = "Close the %s window" % kind
	close_dialog.dialog_text = "This %s has changes the file has not been given." % kind
	close_dialog.popup_centered()
	fit_dialogs()
	return false


# What the author dropped: a record this window made goes back out of the tree; a
# kept one goes back to what the tree holds.
func _discard() -> void:
	if session == null or typeof(record) != TYPE_DICTIONARY:
		return
	if created:
		_drop_created()
		return
	if not draft:
		return
	_restore(saved)
	draft = false
	session.set_modified(true)
	_announce()


# Take a record this window made out of the tree, wherever a sibling's removal has
# moved it to, and say the tree moved.
func _drop_created() -> void:
	var found = _locate()
	if not found.empty():
		_space_from(found)
	_drop()
	created = false
	draft = false
	session.set_modified(true)
	_announce()


# The record put back as a copy says it was: the record itself is kept, so every
# other window and row holding it sees the change.
func _restore(copy: Dictionary) -> void:
	record.clear()
	for key in copy.keys():
		record[key] = copy[key]


# ============================================================
# The tree under the window
# ============================================================

#FUNCTION: The file's work when no window holds it
#Returns: the session another window holds for this module, one read from the file
#	here, or null when no module is open or the file cannot be read
func _session_for_file() -> Reference:
	read_errors = []
	var held = ItemSession.find(_host(), CurrentModule.path)
	if held != null:
		return held
	if not CurrentModule.has_module():
		return null
	var opened = ItemSession.new()
	if not opened.open(CurrentModule.path):
		read_errors = opened.errors
		return null
	read_errors = []
	return opened


func _join_session() -> void:
	set_meta(ItemSession.SESSION_META, session)
	if not session.is_connected("changed", self, "_on_session_changed"):
		session.connect("changed", self, "_on_session_changed")
	if not session.is_connected("regions_changed", self, "_on_regions_changed"):
		session.connect("regions_changed", self, "_on_regions_changed")
	if not session.is_connected("modified_changed", self, "_on_modified_changed"):
		session.connect("modified_changed", self, "_on_modified_changed")
	ItemSession.hold(_host(), session)
	modified_label.visible = session.modified


#FUNCTION: The tree moved, or the whole tree was replaced
#Notes: The record is found again by identity, so a sibling added or removed above
#	it moves the path without moving the record. A record the tree no longer holds
#	is the one case this window has nothing left to be: it goes. A draft is never
#	thrown away by another window's edit - the line says a close will ask which of
#	the two to keep.
func _on_regions_changed(_id) -> void:
	if writing or session == null:
		return
	var found = _locate()
	if found.empty():
		if has_draft():
			_set_status("%s is not in the module any more - closing asks what to do"
				% _label())
		else:
			close_now()
		return
	_space_from(found)
	# A sibling added or removed above moves the path the window is keyed by; keeping
	# the key in step is what makes the row that moved raise this window rather than
	# a second one on the same record.
	_settle_key()
	_set_window_title(_title())
	if has_draft():
		_set_status("%s was changed in another window - closing asks which to keep"
			% _label())
		return
	saved = record.duplicate(true)
	_fill()


# The whole tree was replaced by a read (reload): the record is not that file's.
func _on_session_changed(id: String) -> void:
	if id != "":
		return
	_on_regions_changed("")


# A change here is a change to the file's work, so the mark goes up with it.
func _on_field_changed(_value = null) -> void:
	draft = true
	if session != null:
		session.set_modified(true)
	_set_status("%s - not kept yet" % _label())


func _on_modified_changed(mark: bool) -> void:
	modified_label.visible = mark


# The record an address names, taken as the one this window edits: the space and
# its own position, then the record at the path, by reference. False when the
# address names no record - a row drawn from a tree that has since moved.
func _place_from_address(address: Dictionary) -> bool:
	var r = int(address.get("region", -1))
	var regions = api.regions_of(session.doc)
	if r < 0 or r >= regions.size():
		return false
	var locations = api.locations_of(session.doc, r)
	var l = int(address.get("location", -1))
	if l < 0 or l >= locations.size():
		return false
	var spaces = api.spaces_of(session.doc, r, l)
	var s = int(address.get("space", -1))
	if s < 0 or s >= spaces.size() or typeof(spaces[s]) != TYPE_DICTIONARY:
		return false
	var found = _walk(spaces[s], path)
	if typeof(found) != TYPE_DICTIONARY:
		return false
	at = {"region": r, "location": l, "space": s}
	space = spaces[s]
	record = found
	return true


# The record's address and identity now: the space it sits in, found by identity,
# and the path to the record under it. Empty when either is gone.
func _locate() -> Dictionary:
	if session == null or space.empty() or typeof(record) != TYPE_DICTIONARY:
		return {}
	for r in range(api.regions_of(session.doc).size()):
		var locations = api.locations_of(session.doc, r)
		for l in range(locations.size()):
			var spaces = api.spaces_of(session.doc, r, l)
			for s in range(spaces.size()):
				if typeof(spaces[s]) != TYPE_DICTIONARY or spaces[s] != space:
					continue
				var found = _find_path(spaces[s], record, [])
				if found.empty():
					return {}
				return {"at": {"region": r, "location": l, "space": s},
					"space": spaces[s], "path": found}
	return {}


# The path to a record under a holder, by identity: the list key and the index,
# pair by pair, down through everything the record holds.
func _find_path(holder: Dictionary, wanted: Dictionary, prefix: Array) -> Array:
	for key in ["occupants", "provisions", "contents"]:
		var list = holder.get(key)
		if typeof(list) != TYPE_ARRAY:
			continue
		for index in range(list.size()):
			if typeof(list[index]) != TYPE_DICTIONARY:
				continue
			var here = prefix + [key, index]
			if list[index] == wanted:
				return here
			var deeper = _find_path(list[index], wanted, here)
			if not deeper.empty():
				return deeper
	return []


# The address and space the lookup found, kept so the form and the title read the
# record where it is now rather than where the row once stood.
func _space_from(found: Dictionary) -> void:
	at = found["at"]
	space = found["space"]
	path = found["path"]


# The address the form and the window key are given: the space and the path.
func _address() -> Dictionary:
	var address = at.duplicate()
	address["path"] = path.duplicate()
	return address


# The form from the record. Filling is not an edit: the form keeps its own fills
# from reading as changes.
func _fill() -> void:
	form.fill_placement(kind, record, _address(), _context())
	draft = false


# What a picker may name: the definitions the module holds under each section and
# the conversations its space ids hold entries for.
func _context() -> Dictionary:
	return {
		"items": _definition_ids(session.definitions()),
		"creatures": _definition_ids(session.creatures()),
		"conversations": Conversations.resrefs(session.doc),
		# Every person the module places, with the space they stand in: a tag
		# names one person (ModuleSchemas.md §7 q10), so the form marks a tag
		# another placement already holds as it is typed.
		"people": _people_placed(),
	}


# Every occupant tag in the module and the space its person stands in, by the
# walk the space ids are gathered with, the record the window holds included: the
# form passes that record's own tag as the record's, since a record may keep it.
func _people_placed() -> Dictionary:
	var people = {}
	for r in range(api.regions_of(session.doc).size()):
		for l in range(api.locations_of(session.doc, r).size()):
			for space in api.spaces_of(session.doc, r, l):
				if typeof(space) != TYPE_DICTIONARY:
					continue
				var occupants = space.get("occupants")
				if typeof(occupants) != TYPE_ARRAY:
					continue
				for person in occupants:
					if typeof(person) != TYPE_DICTIONARY:
						continue
					var id = str(person.get("id", ""))
					if id != "" and not people.has(id):
						people[id] = str(space.get("id", ""))
	return people


# The tags of a section's records, in document order, leaving out one that has
# none rather than offering a blank.
func _definition_ids(records: Array) -> Array:
	var ids = []
	for record in records:
		if typeof(record) != TYPE_DICTIONARY:
			continue
		var id = str(record.get("id", ""))
		if id != "":
			ids.append(id)
	return ids


# ============================================================
# What the placement holds
# ============================================================

#FUNCTION: Open the window on one thing this placement holds
func _on_placement_opened(child_kind: String, child_path: Array) -> void:
	if session == null:
		return
	PlaceEditor.open_placement(_host(), session, child_kind, _child_address(child_path))


#FUNCTION: A row of this placement's list was picked
func _on_placement_selected(_child_kind: String, _child_path: Array, label: String) -> void:
	if session == null:
		return
	_set_status("%s - double-click it, or press Edit, to edit it" % label)


#FUNCTION: Put a thing in this placement's list
#Notes: The record has to exist before its window can edit it, so an empty one is
#	appended and its window opened on it; that window writes the fields and takes
#	an empty record out again if the author leaves it.
func _on_placement_added(child_kind: String) -> void:
	var refused = keep_draft()
	if not refused.empty():
		_show_errors(refused)
		return
	if session == null:
		return
	var key = str(CHILD_KEY.get(kind, "contents"))
	var list = record.get(key)
	if typeof(list) != TYPE_ARRAY:
		list = []
		record[key] = list
	list.append({})
	var child_path = path.duplicate()
	child_path.append(key)
	child_path.append(list.size() - 1)
	session.set_modified(true)
	_announce()
	_fill()
	PlaceEditor.open_placement(_host(), session, child_kind, _child_address(child_path),
		true)
	_set_status("Added a %s - name it in its window, then File > Save writes it"
		% child_kind)


#FUNCTION: Take a thing out of this placement's list
#Notes: Everything a container holds goes with it, since the row is the record. The
#	list's key is erased when it is left empty, so a placement the author emptied
#	says it holds nothing.
func _on_placement_removed(child_kind: String, child_path: Array) -> void:
	var refused = keep_draft()
	if not refused.empty():
		_show_errors(refused)
		return
	if session == null or child_path.size() < 2:
		return
	var gone = _walk(space, child_path)
	if typeof(gone) != TYPE_DICTIONARY:
		return
	var label = _placement_label(child_kind, gone)
	var parent = _parent_record(space, child_path)
	if typeof(parent) != TYPE_DICTIONARY:
		return
	var key = str(child_path[child_path.size() - 2])
	var list = parent.get(key)
	if typeof(list) != TYPE_ARRAY:
		return
	list.remove(int(child_path[child_path.size() - 1]))
	if list.empty():
		parent.erase(key)
	session.set_modified(true)
	_announce()
	_fill()
	_set_status("Removed %s - File > Save writes it" % label)


# The address a child's window is opened with: this window's space and the child's
# path in it.
func _child_address(child_path: Array) -> Dictionary:
	var address = at.duplicate()
	address["path"] = child_path
	return address


# ============================================================
# Writing the record
# ============================================================

# Whether a placement says nothing at all: no id, no other field, and nothing it
# holds. A record like that is not written, the way an empty choice row is left
# out of the space's options.
func _is_empty(target: Dictionary) -> bool:
	for key in target.keys():
		var value = target[key]
		if typeof(value) == TYPE_ARRAY:
			if not value.empty():
				return false
		elif typeof(value) == TYPE_STRING:
			if value != "":
				return false
		else:
			return false
	return true


# The placement checked the way the save checks it: the space's two lists are
# copied into a copy of the document and handed to set_placed, which refuses the
# same shapes File > Save would. The copy is thrown away.
func _check() -> Array:
	var space_id = str(space.get("id", ""))
	if space_id == "":
		return []
	var probe = session.doc.duplicate(true)
	var checked = api.set_placed(probe, space_id, {
		"occupants": _records_of(space, "occupants").duplicate(true),
		"provisions": _records_of(space, "provisions").duplicate(true)})
	return [] if checked.ok else checked.errors


# The dictionary entries of a list a record holds: a malformed entry has no fields
# to write and is passed over.
func _records_of(holder: Dictionary, key: String) -> Array:
	var value = holder.get(key)
	if typeof(value) != TYPE_ARRAY:
		return []
	var out = []
	for entry in value:
		if typeof(entry) == TYPE_DICTIONARY:
			out.append(entry)
	return out


# Take this window's record out of the list it was added to, with everything the
# record holds; the list's key is erased when nothing is left in it.
func _drop() -> void:
	if typeof(space) != TYPE_DICTIONARY:
		return
	var holder = _parent_record(space, path)
	if typeof(holder) != TYPE_DICTIONARY or path.size() < 2:
		return
	var key = str(path[path.size() - 2])
	var list = holder.get(key)
	if typeof(list) != TYPE_ARRAY:
		return
	for index in range(list.size()):
		if typeof(list[index]) == TYPE_DICTIONARY and list[index] == record:
			list.remove(index)
			break
	if list.empty():
		holder.erase(key)


# The record a path hangs from: the space itself for a first-level record, or the
# placement holding the list below it. Null when the path runs off the records it
# was drawn from.
func _parent_record(holder: Dictionary, target_path: Array):
	var steps = []
	for index in range(target_path.size() - 2):
		steps.append(target_path[index])
	return holder if steps.empty() else _walk(holder, steps)


# The record a path names, pair by pair, or null when it names none.
func _walk(holder: Dictionary, target_path: Array):
	var here = holder
	var step = 0
	while step + 1 < target_path.size():
		var list = here.get(str(target_path[step]))
		var index = int(target_path[step + 1])
		if typeof(list) != TYPE_ARRAY or index < 0 or index >= list.size() \
				or typeof(list[index]) != TYPE_DICTIONARY:
			return null
		here = list[index]
		step += 2
	return here


# The tree moved because of this window's own change: say so on the session for
# the lists and the module tree, without reading it back as another window's edit.
func _announce() -> void:
	writing = true
	session.emit_signal("regions_changed", str(space.get("id", "")))
	writing = false


# ============================================================
# Doors to other records
# ============================================================

#FUNCTION: Open what a picker named
#Params: the kind of reference the form asked for, and the id it names
#Notes: An item or a creature template opens the window on that record, keyed by
#	the id as the module tree's rows open it, so one record is one window whichever
#	door asked. A conversation opens its own window, where its entries and replies
#	are typed. A name the document holds nothing for says so on the bar rather than
#	opening on nothing.
func _on_reference_opened(source: String, id: String) -> void:
	if session == null:
		return
	if source == "items":
		_open_definition(ITEM_SCENE, ITEM_TITLE, id)
	elif source == "creatures":
		_open_definition(CREATURE_SCENE, CREATURE_TITLE, id)
	elif source == "conversations":
		if not Conversations.holds(session.doc, id):
			_show_errors(["'%s' names no conversation in this document" % id])
			return
		ConversationEditor.open_conversation(_host(), session, id)


# The window on one item or creature template, joined to this window's session.
func _open_definition(scene_path: String, title: String, id: String) -> void:
	var host = _host()
	if host == null:
		return
	var window = WindowOpener.open_or_raise(host, scene_path, title % id, id)
	if window == null:
		return
	for content in window.get_children():
		if content.has_method("show_node"):
			content.show_node(id, session)
			break


# ============================================================
# Naming
# ============================================================

func _title() -> String:
	if kind == "person":
		return "Person - %s" % _label()
	return "Thing - %s" % _label()


# What the window is on: a person's tag, a thing's definition.
func _label() -> String:
	var id = str(record.get("id", ""))
	if id != "":
		return id
	return "(no tag)" if kind == "person" else "(no item)"


# What a placement reads as in a list of them, for a window other than this one.
func _placement_label(placement_kind: String, target: Dictionary) -> String:
	var id = str(target.get("id", ""))
	if id != "":
		return id
	return "(no tag)" if placement_kind == "person" else "(no item)"


# After a write: the key the window is opened under is what the record now says,
# so a later row asks for this window rather than a second one.
func _settle() -> void:
	saved = record.duplicate(true)
	_settle_key()
	_set_window_title(_title())
	_fill()


# The key this window answers to: what the record says it is now, so a later row
# asks for this window rather than a second one on the same record.
func _settle_key() -> void:
	set_meta(WindowOpener.KEY_META, PlaceEditor.placement_key(kind, _address(),
		session.doc))


# ============================================================
# The window
# ============================================================

func _on_close_discard() -> void:
	close_now()


func _on_close_action(action: String) -> void:
	if action != "keep":
		return
	var refused = keep_draft()
	if not refused.empty():
		_show_errors(refused)
		close_dialog.hide()
		return
	close_now()


func _on_close() -> void:
	var window = get_parent()
	if window == null:
		return
	if window.has_method("request_close"):
		window.request_close()
	else:
		window.queue_free()


func _set_window_title(text: String) -> void:
	var window = get_parent()
	if window != null and window.has_method("set_window_title"):
		window.set_window_title(text)


func fit_status_bar() -> void:
	var height = close_button.get_combined_minimum_size().y
	var bar = get_node("StatusBar")
	bar.margin_top = bar.margin_bottom - (height + STATUS_BAR_MARGIN * 2.0)
	get_node("Scroll").margin_bottom = bar.margin_top - STATUS_BAR_GAP


func fit_dialogs() -> void:
	DialogLayout.fit_all(self)


func _notification(what: int) -> void:
	# The status bar and the dialogs follow the theme, so a theme put on this
	# window or on the screen above it is fitted again, one frame later.
	if what == NOTIFICATION_THEME_CHANGED and is_inside_tree():
		call_deferred("_fit_theme")


func _fit_theme() -> void:
	fit_dialogs()
	fit_status_bar()
	form.refit()


func _size_window() -> void:
	# The panel is put down the right side rather than where it opens by itself:
	# the way into this window is a row of the window behind it, so that window
	# stays readable beside it. It keeps a low floor, so it can be dragged down
	# until the form scrolls rather than refusing to shrink.
	var window = get_parent()
	if not (window is Control):
		return
	window.rect_min_size = MIN_SIZE
	var host = window.get_parent()
	if not (host is Control):
		return
	var room = Vector2(host.rect_size.x, host.rect_size.y)
	var top = TOP_GUTTER
	var chrome = window.get("chrome_bezel_top")
	if typeof(chrome) == TYPE_REAL or typeof(chrome) == TYPE_INT:
		top = float(chrome) * 2.0
	var wanted = OPEN_SIZE * UiScale.scale
	var left = max(RIGHT_GUTTER, room.x * OPEN_ACROSS)
	var width = max(MIN_SIZE.x, min(wanted.x, room.x - left - RIGHT_GUTTER))
	var height = max(MIN_SIZE.y, min(wanted.y, room.y - top - RIGHT_GUTTER))
	window.anchor_left = 0.0
	window.anchor_top = 0.0
	window.anchor_right = 0.0
	window.anchor_bottom = 0.0
	window.margin_left = left
	window.margin_top = top
	window.margin_right = left + width
	window.margin_bottom = top + height


# The windows live in the app's scene, beside the panel that holds this one.
func _host() -> Node:
	var window = get_parent()
	return window.get_parent() if window != null else null


# ============================================================
# Problems and the bar
# ============================================================

func _show_errors(errors: Array, prefix := "Not kept: ", title := "Problems - not kept") -> void:
	errors = api.named_problems(errors, session.doc) if session != null else errors
	var parts = []
	for line in errors:
		parts.append(str(line))
	var text = prefix
	if not parts.empty():
		text += parts[0]
	_write_status(text)
	problems = parts
	problems_title = title
	problems_button.visible = parts.size() > 1
	problems_button.text = "%d problems" % parts.size()
	status_label.hint_tooltip = PoolStringArray(parts).join("\n") if parts.size() > 1 else text
	if problems_dialog.visible:
		_fill_problems()


func _set_status(text: String) -> void:
	_write_status(text)
	_clear_problems()


func _on_problems_pressed() -> void:
	_fill_problems()
	problems_dialog.popup_centered()
	fit_dialogs()


func _fill_problems() -> void:
	problems_dialog.window_title = problems_title
	problems_list.text = PoolStringArray(problems).join("\n")


func _clear_problems() -> void:
	problems = []
	problems_button.visible = false
	if problems_dialog.visible:
		problems_dialog.hide()


func _write_status(text: String) -> void:
	status_label.text = text
	status_label.hint_tooltip = text
