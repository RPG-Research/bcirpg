#PLACE EDITOR WINDOW:
#	One place of a module's regions section, in a window of its own: a region, a
#	location or a space. It is the window a row of the Regions list opens, and the
#	one a place row of the module tree opens, so a place is typed in one window
#	whichever door the author came through. A region and a location are typed here
#	as far as their own fields go: the name and the description. A space is typed
#	here in full: the fields the game reads, its choices, and the two lists §4 keeps
#	on it - the people standing in it, each with their own kit, and the things
#	placed in it, nested as deep as a container's contents go.
#	The file still has one writer. This window joins the session the list (or
#	another window) holds (ItemSession) and resolves its node in that one tree;
#	opened on its own - the module tree's place row opens it with no list beside it
#	- it reads the file itself and becomes the window that holds the session. What
#	the form holds is merged into the tree when the window closes, so the edit is
#	an edit to the tree in memory, and File > Save writes the regions section
#	through the session the frame shares.
#	The node is named rather than addressed: a region by its name, a location by
#	its region's and its own, a space by its region's, its location's and its id.
#	The address in the arrays is worked out again every time the tree moves, so an
#	insertion above the place is not a different place, and a node that is gone -
#	removed in the list, or a reload that pulled a file without it - closes the
#	window.
#	Closing asks - keep the change, drop it, or stay. The window carries no Save:
#	the regions list's Save and the app's File > Save are what write the file. It
#	carries the Add and Remove of the places *under* it: a region's window lists
#	its locations and a location's its spaces, each row a door to that place's own
#	window, and a new one is made under a name that is not taken and opened the
#	way the list's Add opens it. A region is still added to and removed from only
#	the list, which is the tree that holds it.
#	The form's reference pickers are doors too: a choice's destination opens the
#	space it leads to, a placement's item or creature opens that definition's
#	window, and a person's conversation opens the window on its first entry. They
#	go through the same scene, keys and windows the list and the module tree use,
#	so a record already open is raised rather than stacked.

extends Control

const ItemSession = preload("res://middleware/items/ItemSession.gd")
const Regions = preload("res://middleware/module/RegionsDocument.gd")
const Conversations = preload("res://middleware/module/Conversations.gd")
const WindowOpener = preload("res://user_interface/window_opener.gd")
const DialogLayout = preload("res://user_interface/dialog_layout.gd")

const PLACE_SCENE := "res://screens/regions_editor/place_editor.tscn"
# The windows a picker's Open raises for a definition the form names: the same
# scenes and titles the module tree's item and creature rows use, so one record
# is one window whichever door asked for it.
const ITEM_SCENE := "res://screens/wizards/item_creation/item_description.tscn"
const CREATURE_SCENE := "res://screens/creature_editor/creature_editor.tscn"
const ITEM_TITLE := "Item - %s"
const CREATURE_TITLE := "Creature - %s"

# What the panel would like to open at and the smallest it can be dragged to before
# the form scrolls inside itself. A window on a place opens down the right side,
# beside the list the place is a row of, with a gutter from that edge.
const OPEN_SIZE := Vector2(700, 560)
const MIN_SIZE := Vector2(430, 320)
const RIGHT_GUTTER := 24.0
# How far across the app window the right side starts, and the room above the
# window when the panel cannot say how tall its title bar is.
const OPEN_ACROSS := 0.4
const TOP_GUTTER := 64.0
# The names a place is made under before the author gives it its own: a new record
# has to exist before its window can be opened on it, and the validator refuses
# one with no name at all.
const NEW_LOCATION := "New location"
const NEW_SPACE := "New_space"
# The status bar keeps 3px above and below its row, and the form above it stops 6px
# before the bar.
const STATUS_BAR_MARGIN := 3.0
const STATUS_BAR_GAP := 6.0

var api = Regions.new()
# The file's working state, held by the list or read here when no window holds it.
var session = null
# What is being edited: the kind of place and the address it resolves to now.
var kind := ""
var at := {}
# What names the node across a rename, an insertion or a reload: the names of its
# region and location, and a space's id. Empty where the document gives none, and
# the address the window last held stands in for it.
var identity := {}
# The address the window last resolved, used for a record the document gives no
# name to look up by.
var home := {}
# Set while the form holds a change the tree has not been given.
var draft := false
# What the last refusal was about, so the list the button opens can be shown again.
var problems := []
var problems_title := "Problems"
# Set while this window is the one writing the tree, so the tree's own news of
# that write is not read as another window having moved the node.
var writing := false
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
	# A region's window lists its locations and a location's its spaces; the rows
	# ask this window, which holds the document, to open, add or remove one.
	form.connect("child_opened", self, "_on_child_opened")
	form.connect("child_added", self, "_on_child_added")
	form.connect("child_removed", self, "_on_child_removed")
	# Picking a row of that table says on the bar what Edit will do with it, the
	# way the Regions list's bar says it for a region.
	form.connect("child_selected", self, "_on_child_selected")
	# A picker's Open is a reference to another record: a choice's destination
	# space, an item or creature definition, or a conversation's first entry. The
	# row asks for its window, and this window, which holds the session, opens it.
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
	_set_window_title("Place")
	_set_status("No place is loaded")


#FUNCTION: Load one place
#Params: the kind of place, the address it was picked at, and the session another
#	window holds, when the caller has it in hand
#Returns: nothing
#Notes: What the list and the module tree call after opening this window on a row.
#	The session is joined rather than demanded, the way the item window's show_node
#	does it, so the module tree's place row opens this window alone. The same place
#	asked for twice is the node this window already holds, since this is that
#	place's window: coming back to the row raises the window rather than filling
#	the form again over the author's typing.
func show_place(place_kind: String, address: Dictionary, held = null) -> void:
	if place_kind == kind and session != null and not _resolve().empty():
		return
	read_errors = []
	if held != null:
		session = held
	elif session == null:
		session = _session_for_file()
	kind = place_kind
	at = address.duplicate()
	draft = false
	if session == null:
		form.clear()
		_set_window_title("Place")
		if not read_errors.empty():
			_show_errors(read_errors, "Not loaded: ", "Problems - not loaded")
		else:
			_set_status("No module open - open one from File > Open module...")
		return
	_join_session()
	identity = _identity_at(at)
	home = at.duplicate()
	_set_window_title(_title())
	if _resolve().empty():
		close_now()
		return
	_fill()
	_set_status("Editing %s" % _label())


#FUNCTION: Whether this window holds a change the tree has not been given
func has_draft() -> bool:
	return draft and session != null


#FUNCTION: Keep what the form holds
#Returns: the problems that stopped it, as a list; empty when the node is in the
#	tree
#Notes: What this window does instead of saving. The name goes first for a space,
#	since every other field is addressed by its id and a rename is what rewrites
#	the choices that name it, then the fields, the choices and the placements the
#	space holds that differ from what the tree holds. The window says the tree moved
#	(regions_changed) so the list and the module tree draw it and any other window
#	on the place reads it again.
func keep_draft() -> Array:
	if not has_draft():
		return []
	var found = _resolve()
	if found.empty():
		return ["%s is not in the module any more" % _label()]
	at = found
	var edited = form.edited()
	var errors = []
	writing = true
	if kind == "space":
		errors = _keep_space(edited)
	else:
		errors = _keep_named(edited)
	writing = false
	if not errors.empty():
		return errors
	draft = false
	session.set_modified(true)
	_settle()
	session.emit_signal("regions_changed", _signal_id())
	return []


#FUNCTION: Go
#Notes: What the list calls when it puts the file away, and what this window calls
#	when there is nothing left for it to be. Nothing is asked here.
func close_now() -> void:
	draft = false
	var window = get_parent()
	if window != null:
		window.queue_free()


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


#FUNCTION: The key this window is opened under
#Params: the kind of place, its address and the document
#Returns: a key saying which place the window is on
#Notes: Used by both doors before they open the window, so the same place asks for
#	the same window from the list and the module tree rather than stacking a
#	second. A record the document gives no name is keyed by its address, which
#	stays the same while nothing above it moves.
static func window_key(place_kind: String, address: Dictionary, doc: Dictionary) -> String:
	var places = Regions.new()
	var r = int(address.get("region", -1))
	var regions = places.regions_of(doc)
	if r < 0 or r >= regions.size() or typeof(regions[r]) != TYPE_DICTIONARY:
		return "%s:?" % place_kind
	var region = regions[r]
	if place_kind == "region":
		var named = str(region.get("name", ""))
		return "region:%s" % (named if named != "" else "@%d" % r)
	var l = int(address.get("location", -1))
	var locations = places.locations_of(doc, r)
	if l < 0 or l >= locations.size() or typeof(locations[l]) != TYPE_DICTIONARY:
		return "%s:?" % place_kind
	var location = locations[l]
	var location_name = str(location.get("name", ""))
	if place_kind == "location":
		return "location:%s/%s" % [_or(str(region.get("name", "")), "@%d" % r),
			_or(location_name, "@%d" % l)]
	var s = int(address.get("space", -1))
	var spaces = places.spaces_of(doc, r, l)
	if s < 0 or s >= spaces.size() or typeof(spaces[s]) != TYPE_DICTIONARY:
		return "space:?"
	var id = str(spaces[s].get("id", ""))
	return "space:%s/%s/%s" % [_or(str(region.get("name", "")), "@%d" % r),
		_or(location_name, "@%d" % l), _or(id, "@%d" % s)]


#FUNCTION: Open the window on a place
#Params: the host windows live in, the session the place belongs to, the kind of
#	place, and its address
#Returns: the panel showing the window, or null when there is nowhere to show it
#Notes: Every door to a place goes through here - the Regions list, a parent
#	place's child row, the Module Tree's place row, and a choice destination's Open
#	button - so the same place is one window whichever door asked, keyed and
#	titled the same way, and a window already open is raised rather than stacked.
#	The window joins the session it is handed rather than reading the file again.
static func open_place(host: Node, held, place_kind: String, address: Dictionary) -> Control:
	if host == null or held == null:
		return null
	var key = window_key(place_kind, address, held.doc)
	var window = WindowOpener.open_or_raise(host, PLACE_SCENE,
		_place_title_at(place_kind, address, held.doc), key)
	if window == null:
		return null
	for content in window.get_children():
		if content.has_method("show_place"):
			content.show_place(place_kind, address, held)
			break
	return window


# ============================================================
# The tree under the window
# ============================================================

#FUNCTION: The file's work when no window holds it
#Returns: the session another window holds for this module, one read from the
#	file here, or null when no module is open or the file cannot be read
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


#FUNCTION: The node moved, or the whole tree was replaced
#Params: the id of the space that changed, "" when no one place moved
#Notes: The address is worked out again from what names the node, so an insertion
#	or a removal above it is not a different place. A node that is gone with
#	nothing typed here is the one case this window has nothing left to be: it
#	goes. A draft is never thrown away by another window's edit - the line says a
#	close will ask which of the two to keep.
func _on_regions_changed(_id) -> void:
	if writing or session == null:
		return
	var found = _resolve()
	if found.empty():
		if has_draft():
			_set_status("%s is not in the module any more - closing asks what to do" % _label())
		else:
			close_now()
		return
	at = found
	home = at.duplicate()
	if has_draft():
		_set_status("%s was changed in another window - closing asks which to keep" % _label())
		return
	_fill()


# The whole tree was replaced by a read (reload): the places are that file's.
func _on_session_changed(id: String) -> void:
	if id != "":
		return
	_on_regions_changed("")


# A change here is a change to the file's work, so the mark goes up with it.
func _on_field_changed(_value = null) -> void:
	draft = true
	if session != null:
		session.set_modified(true)


func _on_modified_changed(mark: bool) -> void:
	modified_label.visible = mark


# ============================================================
# The places under this one
# ============================================================

#FUNCTION: Open the window on a place under this one
#Notes: A region's window lists its locations and a location's its spaces; a row's
#	Open is the same door the lists are, so the window is asked for by the key the
#	list asks for and comes up beside this one rather than stacking a second.
func _on_child_opened(child_kind: String, child_at: Dictionary) -> void:
	if session == null:
		return
	_open_sibling(child_kind, child_at)


#FUNCTION: A row of the places under this one was picked
#Notes: The bar says what Edit will do with it, the same sentence the Regions
#	list gives a picked region.
func _on_child_selected(_child_kind: String, _child_at: Dictionary, label: String) -> void:
	if session == null:
		return
	_set_status("%s - double-click it, or press Edit, to edit it" % label)


#FUNCTION: Open what a picker named
#Params: the kind of reference the form asked for, and the id it names
#Notes: Every reference field in the form is a door, the way a row of a list is.
#	A choice's destination opens the window on the space it leads to, through the
#	same open_place every place door uses, so it is keyed and raised like the
#	list's rows. An item or a creature definition opens the window on that record,
#	keyed by the id as the module tree's rows open it, so one record is one
#	window whichever door asked. A conversation is a tree of spaces, so its editor
#	is the window on its first entry: that space's choices lead on to the rest. A
#	name the document holds nothing for - a file whose field outran its records -
#	says so on the bar rather than opening on nothing.
func _on_reference_opened(source: String, id: String) -> void:
	if session == null:
		return
	if source == "destinations":
		var found = api.find_space(session.doc, id)
		if found.empty():
			_show_errors(["'%s' names no space in this document" % id])
			return
		open_place(_host(), session, "space", found["at"])
	elif source == "items":
		_open_definition(ITEM_SCENE, ITEM_TITLE, id)
	elif source == "creatures":
		_open_definition(CREATURE_SCENE, CREATURE_TITLE, id)
	elif source == "conversations":
		var target = Conversations.first_space(session.doc, id)
		if target.empty():
			_show_errors(["'%s' names no conversation in this document" % id])
			return
		open_place(_host(), session, "space", target)


# The window on one item or creature definition, joined to this window's session
# the way the module tree opens it with no list beside it.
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


#FUNCTION: Make a place under this one
#Notes: A new location or space has to exist before it can be named, so it is added
#	under a name that is not taken and opened in its own window, the way the list's
#	Add works. What this window holds is kept first: the record the new place goes
#	under is the one this window's name belongs to.
func _on_child_added(child_kind: String) -> void:
	var refused = keep_draft()
	if not refused.empty():
		_show_errors(refused)
		return
	var found = _resolve()
	if found.empty() or session == null:
		return
	var made = _add_child(child_kind, found)
	if made.empty():
		return
	session.set_modified(true)
	_announce()
	_fill()
	_open_sibling(child_kind, made)
	_set_status("Added %s - name it in its window, then File > Save writes it"
		% _place_label(child_kind, made))


#FUNCTION: Take a place under this one away
#Notes: The document decides whether it can go: a space something names, or the
#	space the module starts in, is refused in its own words and shown on the bar.
#	The window open on the removed place resolves it as gone and closes itself.
func _on_child_removed(child_kind: String, child_at: Dictionary) -> void:
	var refused = keep_draft()
	if not refused.empty():
		_show_errors(refused)
		return
	if session == null:
		return
	var label = _place_label(child_kind, child_at)
	var gone = api.remove_place(session.doc, child_at)
	if not gone.ok:
		_show_errors(gone.errors)
		return
	session.set_modified(true)
	_announce()
	_fill()
	_set_status("Removed %s - File > Save writes it" % label)


func _add_child(child_kind: String, found: Dictionary) -> Dictionary:
	var doc = session.doc
	var r = int(found.get("region", -1))
	if child_kind == "location":
		var name = _fresh_name(NEW_LOCATION, _location_names(r), " ")
		var added = api.add_location(doc, r, name)
		if not added.ok:
			_show_errors(added.errors)
			return {}
		return {"region": r, "location": api.locations_of(doc, r).size() - 1}
	var l = int(found.get("location", -1))
	var id = _fresh_name(NEW_SPACE, _space_ids(), "_")
	var added = api.add_space(doc, {"region": r, "location": l}, id)
	if not added.ok:
		_show_errors(added.errors)
		return {}
	return {"region": r, "location": l, "space": api.spaces_of(doc, r, l).size() - 1}


# A name for a place that is about to be made rather than the one it will keep:
# the validator refuses a name that is missing, and a row has to exist before the
# author can name it. The number is what makes it the only one.
func _fresh_name(name: String, taken: Array, join: String) -> String:
	if not taken.has(name):
		return name
	var n = 2
	while taken.has(name + join + str(n)):
		n += 1
	return name + join + str(n)


func _location_names(region_index: int) -> Array:
	var names = []
	for location in api.locations_of(session.doc, region_index):
		if typeof(location) == TYPE_DICTIONARY:
			names.append(str(location.get("name", "")))
	return names


# The tree moved because of this window's own change: say so on the session for
# the list and the module tree, without reading it back as another window's edit.
func _announce() -> void:
	writing = true
	session.emit_signal("regions_changed", "")
	writing = false


# The window on a place under this one: the same scene, keyed and filled the way
# every door to a place does it, joined to this window's session.
func _open_sibling(child_kind: String, child_at: Dictionary) -> void:
	open_place(_host(), session, child_kind, child_at)


# What a place reads as by its record: a space's id, a location's region and name,
# a region's name - the text its window's title is made of.
func _place_label(place_kind: String, place_at: Dictionary) -> String:
	return _place_label_at(place_kind, place_at, session.doc)


# The same reading for a caller that holds the document rather than a session: a
# door opens a window on a place before the window exists to hold it.
static func _place_title_at(place_kind: String, place_at: Dictionary, doc: Dictionary) -> String:
	var label = _place_label_at(place_kind, place_at, doc)
	if place_kind == "space":
		return "Space - %s" % label
	if place_kind == "location":
		return "Location - %s" % label
	return "Region - %s" % label


static func _place_label_at(place_kind: String, place_at: Dictionary, doc: Dictionary) -> String:
	var places = Regions.new()
	var regions = places.regions_of(doc)
	var r = int(place_at.get("region", -1))
	if r < 0 or r >= regions.size() or typeof(regions[r]) != TYPE_DICTIONARY:
		return "(no id)" if place_kind == "space" else "(unnamed region)"
	var region = regions[r]
	if place_kind == "region":
		return _or(str(region.get("name", "")), "(unnamed region)")
	var locations = places.locations_of(doc, r)
	var l = int(place_at.get("location", -1))
	if l < 0 or l >= locations.size() or typeof(locations[l]) != TYPE_DICTIONARY:
		return "(no id)" if place_kind == "space" else "(unnamed region)"
	var location = locations[l]
	if place_kind == "location":
		return "%s / %s" % [_or(str(region.get("name", "")), "(unnamed region)"),
			_or(str(location.get("name", "")), "(unnamed location)")]
	var spaces = places.spaces_of(doc, r, l)
	var s = int(place_at.get("space", -1))
	if s < 0 or s >= spaces.size() or typeof(spaces[s]) != TYPE_DICTIONARY:
		return "(no id)"
	return _or(str(spaces[s].get("id", "")), "(no id)")


# ============================================================
# Resolving and filling
# ============================================================

# The record's address now, from what names it. Empty when the node is gone: a
# name that no record holds, or an address a nameless record has moved off.
func _resolve() -> Dictionary:
	if session == null or kind == "":
		return {}
	var regions = api.regions_of(session.doc)
	var r = _index_named(regions, str(identity.get("region", "")), int(home.get("region", -1)))
	if r < 0:
		return {}
	if kind == "region":
		return {"region": r}
	var locations = api.locations_of(session.doc, r)
	var l = _index_named(locations, str(identity.get("location", "")),
		int(home.get("location", -1)))
	if l < 0:
		return {}
	if kind == "location":
		return {"region": r, "location": l}
	var spaces = api.spaces_of(session.doc, r, l)
	var s = _index_of_space(spaces, str(identity.get("space", "")), int(home.get("space", -1)))
	if s < 0:
		return {}
	return {"region": r, "location": l, "space": s}


# The record a name points at: the first one that reads as it, so a rename in
# another window is followed. With no name to go by - a record the document gives
# none - the address the window last held is the answer, as long as a record is
# still in it.
func _index_named(records: Array, name: String, fallback: int) -> int:
	if name != "":
		for i in range(records.size()):
			var record = records[i]
			if typeof(record) == TYPE_DICTIONARY and str(record.get("name", "")) == name:
				return i
		return -1
	return fallback if fallback >= 0 and fallback < records.size() else -1


func _index_of_space(spaces: Array, id: String, fallback: int) -> int:
	if id != "":
		for i in range(spaces.size()):
			var space = spaces[i]
			if typeof(space) == TYPE_DICTIONARY and str(space.get("id", "")) == id:
				return i
		return -1
	return fallback if fallback >= 0 and fallback < spaces.size() else -1


# What names the record at an address, as the lookup above reads it.
func _identity_at(address: Dictionary) -> Dictionary:
	var out = {"region": "", "location": "", "space": ""}
	var region = _record_at(address, "region")
	out["region"] = str(region.get("name", ""))
	if kind == "region":
		return out
	var location = _record_at(address, "location")
	out["location"] = str(location.get("name", ""))
	if kind == "location":
		return out
	out["space"] = str(_record_at(address, "space").get("id", ""))
	return out


# The record an address names, by walking the tree the way the rows were drawn.
func _record_at(address: Dictionary, record_kind: String) -> Dictionary:
	var regions = api.regions_of(session.doc)
	var r = int(address.get("region", -1))
	if r < 0 or r >= regions.size() or typeof(regions[r]) != TYPE_DICTIONARY:
		return {}
	if record_kind == "region":
		return regions[r]
	var locations = api.locations_of(session.doc, r)
	var l = int(address.get("location", -1))
	if l < 0 or l >= locations.size() or typeof(locations[l]) != TYPE_DICTIONARY:
		return {}
	if record_kind == "location":
		return locations[l]
	var spaces = api.spaces_of(session.doc, r, l)
	var s = int(address.get("space", -1))
	if s < 0 or s >= spaces.size() or typeof(spaces[s]) != TYPE_DICTIONARY:
		return {}
	return spaces[s]


# The form from the tree. Filling is not an edit: the form keeps its own fills
# from reading as changes.
func _fill() -> void:
	var record = _record_at(at, kind)
	if record.empty():
		return
	if kind == "region":
		form.fill_region(record, at, _region_counts(),
			api.locations_of(session.doc, int(at["region"])))
	elif kind == "location":
		var location = _record_at(at, "location")
		form.fill_location(_record_at(at, "region"), location, at,
			api.spaces_of(session.doc, int(at["region"]), int(at["location"])))
	else:
		form.fill_space(record, at, _space_context(record))
	draft = false


# How much is under a region: what its row reads as, and what the form shows.
func _region_counts() -> Dictionary:
	var r = int(at["region"])
	var locations = api.locations_of(session.doc, r)
	var spaces = 0
	for l in range(locations.size()):
		spaces += api.spaces_of(session.doc, r, l).size()
	return {"locations": locations.size(), "spaces": spaces}


# What the form cannot work out from the record: where the walk from the start
# arrives, what leads here, what a choice may be pointed at, and the actions.
func _space_context(record: Dictionary) -> Dictionary:
	var id = str(record.get("id", ""))
	var links = {"outgoing": [], "incoming": []}
	if id != "":
		links = api.links_of(session.doc, id)
	return {
		"is_start": str(api.start_of(session.doc).get("id", "")) == id,
		"unreachable": api.report(session.doc)["unreachable"].has(id),
		"links": links,
		"ids": _space_ids(),
		"actions": api.ACTIONS,
		# What a placement may name: the definitions the module holds under each
		# section, and the conversations its space ids hold entries for, which the
		# form picks from and marks against.
		"items": _definition_ids(session.definitions()),
		"creatures": _definition_ids(session.creatures()),
		"conversations": Conversations.resrefs(session.doc),
	}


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


func _space_ids() -> Array:
	var ids = []
	for r in range(api.regions_of(session.doc).size()):
		for l in range(api.locations_of(session.doc, r).size()):
			for space in api.spaces_of(session.doc, r, l):
				if typeof(space) != TYPE_DICTIONARY:
					continue
				var id = str(space.get("id", ""))
				if id != "":
					ids.append(id)
	return ids


# ============================================================
# Writing the tree
# ============================================================

# A region's or a location's name is the only field the form gives.
func _keep_named(edited: Dictionary) -> Array:
	var record = _record_at(at, kind)
	if record.empty():
		return []
	var same_name = str(record.get("name", "")) == str(edited["name"])
	var same_note = str(record.get("description", "")) == str(edited.get("description", ""))
	if same_name and same_note:
		return []
	return api.rename_place(session.doc, at, str(edited["name"]),
		str(edited.get("description", ""))).errors


func _keep_space(edited: Dictionary) -> Array:
	var errors = []
	var space = _record_at(at, "space")
	if space.empty():
		return errors
	var id = str(edited["name"])
	if str(space.get("id", "")) != id:
		var renamed = api.rename_place(session.doc, at, id)
		if not renamed.ok:
			return renamed.errors
	if id == "":
		return errors
	var fields = {}
	for field in edited["fields"].keys():
		var held = space.get(field, false if field == "start" else "")
		if JSON.print(held) != JSON.print(edited["fields"][field]):
			fields[field] = edited["fields"][field]
	if not fields.empty():
		errors.append_array(api.set_space(session.doc, id, fields).errors)
	var options = space.get("options")
	if JSON.print([] if typeof(options) != TYPE_ARRAY else options) \
			!= JSON.print(edited["options"]):
		errors.append_array(api.set_options(session.doc, id, edited["options"]).errors)
	# What the space holds is written together, the way the form holds it: the
	# people standing here and the things placed here. An empty list erases the key,
	# which set_placed does, so a space the author emptied says it holds nothing.
	var occupants = space.get("occupants")
	var provisions = space.get("provisions")
	var same_people = JSON.print([] if typeof(occupants) != TYPE_ARRAY else occupants) \
		== JSON.print(edited["occupants"])
	var same_things = JSON.print([] if typeof(provisions) != TYPE_ARRAY else provisions) \
		== JSON.print(edited["provisions"])
	if not same_people or not same_things:
		errors.append_array(api.set_placed(session.doc, id, {
			"occupants": edited["occupants"], "provisions": edited["provisions"]}).errors)
	return errors


# After a write: what names the node is what it now says, and the window it is
# opened under is that name, so a later row asks for this window rather than a
# second one.
func _settle() -> void:
	home = at.duplicate()
	identity = _identity_at(at)
	set_meta(WindowOpener.KEY_META, window_key(kind, at, session.doc))
	_set_window_title(_title())
	_fill()


# The id regions_changed carries: the space that moved, "" for a region or a
# location, which no window holds by id.
func _signal_id() -> String:
	return str(_record_at(at, "space").get("id", "")) if kind == "space" else ""


# ============================================================
# Naming
# ============================================================

func _title() -> String:
	if kind == "space":
		return "Space - %s" % _label()
	if kind == "location":
		return "Location - %s" % _label()
	return "Region - %s" % _label()


# What the window is on: a space's id, a location's region and name, a region's
# name. The record it names is the one at the address it now resolves to (or the
# one it was handed, before the tree is joined).
func _label() -> String:
	var record = _record_at(at, kind) if session != null else {}
	if kind == "space":
		return _or(str(record.get("id", "")), "(no id)")
	if kind == "location":
		var region = _record_at(at, "region") if session != null else {}
		return "%s / %s" % [_or(str(region.get("name", "")), "(unnamed region)"),
			_or(str(record.get("name", "")), "(unnamed location)")]
	return _or(str(record.get("name", "")), "(unnamed region)")


static func _or(text: String, fallback: String) -> String:
	return text if text != "" else fallback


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
	# the way into this window is a row of the list behind it, so that window stays
	# readable beside it. It keeps a low floor, so it can be dragged down until the
	# form scrolls rather than refusing to shrink.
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
