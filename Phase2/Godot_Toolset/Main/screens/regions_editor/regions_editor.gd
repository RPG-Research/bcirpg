#REGIONS EDITOR:
#	The current module's regions, read and written: the places down the left, and
#	the one that is selected beside them. It reads and writes the module document
#	(ModuleSchemas.md §2) through RegionsDocument, which holds the rules and the
#	mutations, and the form beside the tree is place_form.gd, which is only rows.
#	The tree is the document's shape - a region holds locations, a location holds
#	spaces - and the form is what a place is made of: a region's and a location's
#	name, and a space's id, action, parameters, prose, start flag and choices. What
#	the rules have to say is said where the reader is looking rather than saved up
#	for a dialog: a space nothing can reach says so on its own row, and a choice
#	whose goto names no space says so on the choice.
#	The document is read with read_path rather than load_path: a screen that edits
#	the module wants it in front of the author with its problems marked, and a
#	document that breaks a rule is refused where it is written - Save - not where it
#	is read. Every edit goes through a mutation of the document held in memory, and
#	the file is written only by Save, which claims the regions section alone: another
#	writer's items survive a merge, and a regions section another writer changed
#	meanwhile is a conflict rather than a silent overwrite. Edits held in memory are
#	what the "* Modified" mark means, and closing over them asks first.
#	The placements the schema holds per space - the people standing in one and the
#	things placed in it - are not shown here. They belong to the items and the
#	creatures sections, which have editors of their own, and the module tree reads
#	them; ModuleEditor.md §8 carries whether this window should read them too as
#	the open question for this screen.
#	It works on the current module (CurrentModule), the document the app is working
#	on: opening one is the frame's job, so the window carries no path field and no
#	picker of its own. It reads the module that is current when it opens, and Reload
#	reads the current one again. Save writes the file this window holds rather than
#	whichever module is current now, so a module opened after this one was not read
#	by this window and is never written over. Show JSON opens a read-only window
#	printed the way a save would write the document.
#	The tree and the form are panes of the window rather than a page in it: the
#	header rows take what they need at the top, the tree and the form column share
#	the height that is left, and each scrolls within itself. Dragging the panel
#	taller gives the room to the tree and to the form, not to a scrollbar around
#	both.

extends Control

const Regions = preload("res://middleware/module/RegionsDocument.gd")
const DialogLayout = preload("res://user_interface/dialog_layout.gd")

const TITLE := "Regions"
# What the panel would like to open at, the smallest it can be dragged to before
# the panes scroll instead, and the room the panel's own chrome takes around its
# rect - its title bar above, its resize border along the edges.
const OPEN_SIZE := Vector2(840, 640)
const MIN_SIZE := Vector2(560, 340)
const FRAME_ALLOWANCE := Vector2(30, 40)
# The status bar keeps 3px above and below its row, and the panes above it stop 6px
# before the bar. The row is as tall as the theme's buttons.
const STATUS_BAR_MARGIN := 3.0
const STATUS_BAR_GAP := 6.0
# The room the place tree keeps for itself, which is a width only - its height is
# whatever the window has to give it. 320 rather than the 280 it was first drawn
# at: a module's space ids are long ("Sebastian's_camp_p1d10seb_dialog_e18"), and
# the column clips rather than wraps, so the room is what makes a row readable.
const PLACES_WIDTH := 320.0
const NO_MODULE_TEXT := "No module is open.\nOpen one from File > Open module..."
# What a place made by the Add buttons is called until the author names it. A name
# is what the validator asks for and what a tree row reads as, so a new place has
# one; a space's is an id, which is why it is spelled like one.
const NEW_REGION := "New region"
const NEW_LOCATION := "New location"
const NEW_SPACE := "New_space"

var api = Regions.new()
# The document as it was read, and the one being edited. The save merges against
# the first: what another writer changed in it since is not this window's to write.
var base = {}
var doc = {}
var revision = ""
var loaded_path = ""
# Why the last read failed, if it did: the window says so rather than drawing an
# empty module from a file it could not read.
var load_errors = []
# What the document's own rules have to say about it. Read once per reading - and
# again after every edit, since an edit is what the rules are about - so the
# summary counts what is here and the tree and the form mark the rows it names.
var findings = {"errors": [], "warnings": [], "unreachable": []}
# Edits live in memory until Save, so the bar says so.
var modified = false
# What the last refusal was about, so the list the button opens can be shown again
# without the status line being read to find out.
var problems = []
var problems_title := "Problems"
# While the window is drawing the tree. Selecting a row as part of that is not the
# author picking one, and the form has not been committed yet.
var filling := false

onready var places = get_node("Master/Rows/Body/PlacesPane/Places")
onready var form = get_node("Master/Rows/Body/FormScroll/Form")
onready var module_value = get_node("Master/Rows/ModuleRow/ModuleValue")
onready var summary_value = get_node("Master/Rows/SummaryRow/SummaryValue")
onready var reload_button = get_node("Master/Rows/ModuleRow/ReloadButton")
onready var view_json_button = get_node("Master/Rows/ModuleRow/ViewJSONButton")
onready var add_region_button = get_node("Master/Rows/Body/PlacesPane/PlaceButtons/AddRegionButton")
onready var add_location_button = get_node("Master/Rows/Body/PlacesPane/PlaceButtons/AddLocationButton")
onready var add_space_button = get_node("Master/Rows/Body/PlacesPane/PlaceButtons/AddSpaceButton")
onready var remove_button = get_node("Master/Rows/Body/PlacesPane/PlaceButtons/RemoveButton")
onready var notice = get_node("Notice")
onready var close_dialog = get_node("CloseDialog")
onready var problems_dialog = get_node("ProblemsDialog")
onready var problems_list = get_node("ProblemsDialog/List")
# The view of the document is this window's own dialog rather than a window of its
# own: it holds the same read-only view the items wizard opens, and being a child
# it closes with the window and cannot be stacked twice.
onready var json_dialog = get_node("JsonDialog")
onready var json_preview = get_node("JsonDialog/Preview")
onready var status_label = get_node("StatusBar/CommitRow/StatusLabel")
onready var problems_button = get_node("StatusBar/CommitRow/ProblemsButton")
onready var modified_label = get_node("StatusBar/CommitRow/ModifiedLabel")
onready var save_button = get_node("StatusBar/CommitRow/SaveButton")
onready var close_button = get_node("StatusBar/CommitRow/CloseButton")


func _ready() -> void:
	reload_button.connect("pressed", self, "_on_reload")
	view_json_button.connect("pressed", self, "_on_view_json")
	save_button.connect("pressed", self, "_on_save")
	close_button.connect("pressed", self, "_on_close")
	problems_button.connect("pressed", self, "_on_problems_pressed")
	add_region_button.connect("pressed", self, "_on_add_region")
	add_location_button.connect("pressed", self, "_on_add_location")
	add_space_button.connect("pressed", self, "_on_add_space")
	remove_button.connect("pressed", self, "_on_remove")
	places.connect("item_selected", self, "_on_row_selected")
	form.connect("changed", self, "_on_field_changed")
	problems_dialog.get_ok().text = "Close"
	close_dialog.get_ok().text = "Discard"
	close_dialog.add_button("Save and close", true, "save")
	json_dialog.get_ok().text = "Close"
	fit_dialogs()
	fit_status_bar()
	places.rect_min_size = Vector2(PLACES_WIDTH, 0)
	_set_window_title(TITLE)
	_size_window()
	refresh()


func _size_window() -> void:
	# The panel opens at half the app window, which leaves most of a place tree
	# below the fold. Ask for as much room as the window wants at the size the type
	# is drawn - a bigger type wants a bigger panel - but no more than the app
	# window has to give: a panel wider than the window puts its own resize borders
	# off the edge, where they cannot be grabbed to shrink it back. Whatever it
	# opens at, the floor stays low, so the panel can be dragged down until the
	# panes scroll rather than the panel refusing to shrink.
	var window = get_parent()
	if not (window is Control):
		return
	window.rect_min_size = MIN_SIZE
	var host = window.get_parent()
	if not (host is Control):
		return
	var room = Vector2(host.rect_size.x, host.rect_size.y)
	var share = Vector2(window.anchor_right - window.anchor_left, window.anchor_bottom - window.anchor_top)
	var fits = room - Vector2(window.anchor_left, window.anchor_top) * room - FRAME_ALLOWANCE
	var wanted = OPEN_SIZE * UiScale.scale
	window.margin_right = max(0.0, min(wanted.x, fits.x) - share.x * room.x)
	window.margin_bottom = max(0.0, min(wanted.y, fits.y) - share.y * room.y)


#FUNCTION: Fit the status bar to the theme
#Notes: The bar is a band as tall as its row plus the 3px it keeps above and below,
#	and the panes stop 6px before the band - the panel's title bar follows its
#	buttons the same way. A fixed band would let a bigger type's buttons overflow
#	it. A window standing alone - a test's - draws with the default theme's 20px
#	buttons and keeps the layout it had.
func fit_status_bar() -> void:
	var height = save_button.get_combined_minimum_size().y
	var bar = get_node("StatusBar")
	bar.margin_top = bar.margin_bottom - (height + STATUS_BAR_MARGIN * 2.0)
	get_node("Master").margin_bottom = bar.margin_top - STATUS_BAR_GAP


# The dialogs in this scene take their text's place from the theme, since the
# engine places it only when a dialog is built - before it has one.
func fit_dialogs() -> void:
	DialogLayout.fit(close_dialog)
	DialogLayout.fit(problems_dialog)
	DialogLayout.fit(json_dialog)


# The panel a screen is put in draws the title, and the chrome belongs to the
# panel rather than to this control; a window standing alone - a test's - has no
# title to set.
func _set_window_title(text: String) -> void:
	var window = get_parent()
	if window != null and window.has_method("set_window_title"):
		window.set_window_title(text)


# ============================================================
# Closing
# ============================================================

func _on_close() -> void:
	var window = get_parent()
	if window == null:
		return
	if window.has_method("request_close"):
		window.request_close()
	else:
		window.queue_free()


#FUNCTION: Close guard
#Notes: The panel asks this before it goes, by either window button. With edits
#	held in memory, closing would throw them away unseen, so the window refuses and
#	puts up the question instead; the panel stays until the question is answered. A
#	window with nothing unsaved simply lets the panel close.
func confirm_close() -> bool:
	if not modified:
		return true
	close_dialog.popup_centered()
	return false


func _on_close_discard() -> void:
	_free_window()


func _on_close_action(action: String) -> void:
	if action != "save":
		return
	# A save that fails - a rule the document breaks, or no module at all - keeps
	# the window: the errors are on the status bar, and the question is withdrawn.
	if _on_save():
		_free_window()
	else:
		close_dialog.hide()


func _free_window() -> void:
	var window = get_parent()
	if window != null:
		window.queue_free()


# The status bar and the dialogs follow the theme, so a theme put on the window or
# on the screen above it is fitted again, one frame later: the notification reaches
# the controls in tree order and the buttons have not measured their new size when
# the window is told.
func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and is_inside_tree():
		call_deferred("_fit_theme")


func _fit_theme() -> void:
	fit_dialogs()
	fit_status_bar()


# ============================================================
# Modified mark
# ============================================================

# The form says when a field is touched. The mark stays up once an edit has been
# made, even if it is typed back, which is what editors do.
func _on_field_changed() -> void:
	_mark_modified()


func _mark_modified() -> void:
	modified = true
	modified_label.visible = true


func _clear_modified() -> void:
	modified = false
	modified_label.visible = false


# ============================================================
# Reading
# ============================================================

#FUNCTION: Read the current module
#Returns: nothing
#Notes: The one reading of the document, on opening, on Reload and when the app
#	opens another module. With no module open, or a file that could not be read,
#	the window says so in place of a tree of nothing: an empty module drawn from a
#	file that did not parse would read as a module with no places in it.
func refresh() -> void:
	base = {}
	doc = {}
	revision = ""
	loaded_path = ""
	load_errors = []
	findings = {"errors": [], "warnings": [], "unreachable": []}
	_clear_modified()
	_clear_problems()
	if not CurrentModule.has_module():
		_show_notice(NO_MODULE_TEXT)
		_set_status("No module open - open one from File > Open module...")
		return
	_read(CurrentModule.path, {})


#FUNCTION: Read a module document
#Params: the path, and the address to put the selection back on
#Returns: nothing
#Notes: The reading itself, so Reload reads what is current while Save rereads the
#	file it just wrote rather than a module opened under it. A file that cannot be
#	read is not shown as an empty one: the window says so in place of the tree, and
#	Save refuses rather than overwriting what it could not parse.
func _read(path: String, at: Dictionary) -> void:
	var loaded = api.read_path(path)
	if not loaded.ok:
		load_errors = loaded.errors
		_show_notice(_unreadable_text(path, loaded))
		_show_errors(loaded.errors, "Not loaded: ", "Problems - not loaded")
		return
	base = loaded.doc
	doc = base.duplicate(true)
	revision = str(loaded.revision)
	loaded_path = path
	load_errors = []
	findings = api.report(doc)
	notice.visible = false
	places.visible = true
	form.visible = true
	module_value.text = _module_name(path)
	# A row picked in the document that was open before is not a row of this one,
	# so the form is left asking to be told what to show unless the caller names an
	# address that is still there.
	_show_places(at)
	# A file just read is not an edit, so the mark is cleared after everything the
	# reading fills in rather than before it.
	_clear_modified()
	_set_status("Read %s - %s" % [CurrentModule.display(path), _counts_text()])


# What the window says when the file could not be read: the file as the app spells
# it, and the first of the problems that stopped it.
func _unreadable_text(path: String, loaded: Dictionary) -> String:
	var reason = "the file could not be read"
	if not loaded.errors.empty():
		reason = str(loaded.errors[0])
	return "Could not read %s\n%s" % [CurrentModule.display(path), reason]


func _show_notice(text: String) -> void:
	places.clear()
	places.visible = false
	form.clear()
	form.visible = false
	module_value.text = "(no module)"
	summary_value.text = ""
	notice.text = text
	notice.visible = true
	_update_buttons()


# ============================================================
# The places
# ============================================================

#FUNCTION: Draw the document in the tree
#Returns: nothing
#Notes: Regions, the locations in them, the spaces in those - each row saying what
#	it holds and carrying the address the form and the mutations both read. The
#	root is hidden rather than naming the module twice, since the row above the
#	tree names it. Two facts are marked on a space's row rather than left for the
#	reader to work out: where the module starts, and a space no walk from that start
#	reaches.
func _fill_places() -> void:
	places.clear()
	var root = places.create_item()
	root.set_text(0, module_value.text)
	var start = str(api.start_of(doc).get("id", ""))
	var regions = api.regions_of(doc)
	for r in range(regions.size()):
		var region = regions[r]
		if typeof(region) != TYPE_DICTIONARY:
			continue
		var locations = api.locations_of(doc, r)
		var region_row = places.create_item(root)
		region_row.set_text(0, "%s (%s)" % [_named(region, "(unnamed region)"),
			_plural(locations.size(), "location")])
		region_row.set_metadata(0, {"kind": "region", "at": {"region": r}})
		for l in range(locations.size()):
			var location = locations[l]
			if typeof(location) != TYPE_DICTIONARY:
				continue
			var spaces = api.spaces_of(doc, r, l)
			var location_row = places.create_item(region_row)
			location_row.set_text(0, "%s (%s)" % [_named(location, "(unnamed location)"),
				_plural(spaces.size(), "space")])
			location_row.set_metadata(0, {"kind": "location", "at": {"region": r, "location": l}})
			for s in range(spaces.size()):
				var space = spaces[s]
				if typeof(space) != TYPE_DICTIONARY:
					continue
				var id = _text_or(space, "id", "(no id)")
				var space_row = places.create_item(location_row)
				space_row.set_text(0, _place_text(id, id == start, findings["unreachable"].has(id)))
				space_row.set_metadata(0, {"kind": "space", "at": {"region": r, "location": l,
					"space": s}, "id": id})


# What a space's row reads as: its id, and what is worth saying about it. Marked
# in the order a reader asks - it is where the module starts, and whether anyone
# can get there - so the two read as one phrase rather than two brackets.
func _place_text(id: String, is_start: bool, is_unreachable: bool) -> String:
	var marks = PoolStringArray()
	if is_start:
		marks.append("start")
	if is_unreachable:
		marks.append("nothing reaches it")
	if marks.empty():
		return id
	return "%s (%s)" % [id, marks.join(", ")]


#FUNCTION: Draw the document again
#Params: the address to put the selection back on, if any
#Returns: nothing
#Notes: What every mutation ends with, and what a rename needs as well: the rows
#	say what the document says, and the marks and the counts are the document's own
#	rules read again rather than the ones it was opened with.
func _show_places(at: Dictionary) -> void:
	findings = api.report(doc)
	_summary()
	filling = true
	_fill_places()
	if not at.empty():
		_select_at(at)
	filling = false
	_fill_selected()


func _summary() -> void:
	var parts = PoolStringArray()
	parts.append(_counts_text())
	var start = api.start_of(doc)
	parts.append("no start" if start.empty() else "starts at " + str(start["id"]))
	parts.append(_findings_text())
	summary_value.text = parts.join(", ")


# How much is in the document, in the numbers the counts are: "2 regions, 3
# locations, 5 spaces".
func _counts_text() -> String:
	return "%s, %s, %s" % [
		_plural(api.regions_of(doc).size(), "region"),
		_plural(_location_count(), "location"),
		_plural(_space_count(), "space")]


# What the document's own rules have to say, in one phrase: the reader's first
# question about a module is whether it is sound, so a document with nothing wrong
# says so rather than saying nothing.
func _findings_text() -> String:
	var parts = PoolStringArray()
	if not findings["errors"].empty():
		parts.append(_plural(findings["errors"].size(), "problem"))
	if not findings["warnings"].empty():
		parts.append(_plural(findings["warnings"].size(), "warning"))
	if not findings["unreachable"].empty():
		parts.append("%s nothing reaches" % _plural(findings["unreachable"].size(), "space"))
	if parts.empty():
		return "no problems"
	return parts.join(", ")


func _location_count() -> int:
	var count = 0
	for r in range(api.regions_of(doc).size()):
		count += api.locations_of(doc, r).size()
	return count


func _space_count() -> int:
	var count = 0
	for r in range(api.regions_of(doc).size()):
		for l in range(api.locations_of(doc, r).size()):
			count += api.spaces_of(doc, r, l).size()
	return count


# ============================================================
# The selection
# ============================================================

#FUNCTION: A row of the place tree was picked
#Notes: A commit that writes anything draws the rows again (a row reads a name, a
#	start mark and a count from the document), and Godot 3.5 refuses to rebuild a
#	tree from inside its own item_selected handling: `Tree::clear` and
#	`Tree::create_item` do nothing while the tree is emitting, so drawing the rows
#	there would leave them reading the place they read before the edit with no say
#	so. The work is put at the end of the frame instead, where the tree is its own
#	again; nothing else about it differs from _on_place_selected.
func _on_row_selected() -> void:
	call_deferred("_on_place_selected")


#FUNCTION: Show what the selected row holds, having committed the one before it
#Notes: The form shows whatever row is selected, which is the one the mutations
#	take an address for, so the row that was showing is committed before the new
#	one is filled - what the author typed belongs to the place they typed it about.
#	A row that is not one of the three kinds - the hidden root - leaves the form
#	saying what to do rather than showing a place that is not there.
func _on_place_selected() -> void:
	if filling:
		return
	var at = _selection_at()
	var done = _commit_form()
	if done["wrote"]:
		# The rows read a name, a start mark and a count from the document, so what
		# was just written is drawn again, with the row the author moved to selected.
		_show_places(at)
	else:
		_fill_selected()
	if not done["errors"].empty():
		_show_errors(done["errors"])
	elif done["renamed"] != "":
		_set_status("Renamed to %s - press Save to write it" % done["renamed"])


#FUNCTION: Fill the form from the selected row
func _fill_selected() -> void:
	var meta = _meta_of(places.get_selected())
	var record = {} if meta.empty() else _record_at(meta["at"], str(meta.get("kind", "")))
	if record.empty():
		form.show_placeholder()
		_update_buttons()
		return
	var at = meta["at"]
	var kind = str(meta["kind"])
	if kind == "region":
		form.fill_region(record, at, _region_counts(at))
	elif kind == "location":
		form.fill_location(_record_at(at, "region"), record, at,
			api.spaces_of(doc, int(at["region"]), int(at["location"])).size())
	else:
		form.fill_space(record, at, _context(record))
	_update_buttons()


# How much is under a region: what its own row reads as, and what the form shows.
func _region_counts(at: Dictionary) -> Dictionary:
	var r = int(at["region"])
	var locations = api.locations_of(doc, r)
	var spaces = 0
	for l in range(locations.size()):
		spaces += api.spaces_of(doc, r, l).size()
	return {"locations": locations.size(), "spaces": spaces}


# What the form cannot work out from the record it is given: where the walk from
# the start arrives, what leads here, what a choice may be pointed at, and the
# actions the toolset's list carries.
func _context(record: Dictionary) -> Dictionary:
	var id = str(record.get("id", ""))
	var links = {"outgoing": [], "incoming": []}
	if id != "":
		links = api.links_of(doc, id)
	return {
		"is_start": str(api.start_of(doc).get("id", "")) == id,
		"unreachable": findings["unreachable"].has(id),
		"links": links,
		"ids": _space_ids(),
		"actions": api.ACTIONS,
	}


# The three buttons that add a place are enabled by what is selected: a location
# belongs to a region, a space to a location, and a removal needs something to
# remove. The rows a button cannot work on are already the answer to why it is
# dimmed, so the line below stays for what the document itself refuses.
func _update_buttons() -> void:
	var none = loaded_path == ""
	var at = _selection_at()
	add_region_button.disabled = none
	add_location_button.disabled = none or at.empty()
	add_space_button.disabled = none or at.empty() or not at.has("location")
	remove_button.disabled = none or at.empty()


func _selection_at() -> Dictionary:
	var meta = _meta_of(places.get_selected())
	return {} if meta.empty() else meta["at"]


func _selection_kind() -> String:
	var meta = _meta_of(places.get_selected())
	return "" if meta.empty() else str(meta.get("kind", ""))


func _meta_of(row) -> Dictionary:
	if row == null:
		return {}
	var meta = row.get_metadata(0)
	return meta if typeof(meta) == TYPE_DICTIONARY else {}


# The record an address names, by walking the document the way the tree was drawn
# rather than by looking a name up: the row the author is looking at is the record
# being edited, whether or not the document gives it a name to be found by.
func _record_at(at: Dictionary, kind: String) -> Dictionary:
	var regions = api.regions_of(doc)
	var r = int(at.get("region", -1))
	if kind == "region":
		return _at_index(regions, r)
	if r < 0 or r >= regions.size():
		return {}
	var locations = api.locations_of(doc, r)
	var l = int(at.get("location", -1))
	if kind == "location":
		return _at_index(locations, l)
	if l < 0 or l >= locations.size():
		return {}
	return _at_index(api.spaces_of(doc, r, l), int(at.get("space", -1)))


func _at_index(records: Array, index: int) -> Dictionary:
	if index < 0 or index >= records.size():
		return {}
	var record = records[index]
	return record if typeof(record) == TYPE_DICTIONARY else {}


func _select_at(at: Dictionary) -> void:
	var row = _row_at(at)
	if row == null:
		return
	row.select(0)
	places.scroll_to_item(row)


func _row_at(at: Dictionary):
	var row = places.get_root()
	if row == null:
		return null
	for level in ["region", "location", "space"]:
		if not at.has(level):
			break
		row = _child_at(row, int(at[level]))
		if row == null:
			return null
	return row


# The nth row under a row, walked rather than indexed: 3.5's TreeItem.get_children
# gives the first child and does not type-check against a declared Array.
func _child_at(parent: TreeItem, index: int):
	var child = parent.get_children()
	var at = 0
	while child != null:
		if at == index:
			return child
		child = child.get_next()
		at += 1
	return null


# ============================================================
# Committing what the form holds
# ============================================================

#FUNCTION: What the form asks the document to change
#Returns: {errors, renamed, wrote}: what the document refused, the name a rename
#	landed on ("" when the form named nothing new), and whether the document was
#	changed at all
#Notes: Nothing is called for a field the author left as it was, so moving the
#	selection over a form is not an edit and the modified mark means what it says.
#	The name goes first for a space: every other field is addressed by the id, and a
#	rename is what rewrites the choices that name it. A commit that wrote anything
#	is the caller's cue to draw the rows again, since a row reads a name, a start
#	mark and a count from the document.
func _commit_form() -> Dictionary:
	var out = {"errors": [], "renamed": "", "wrote": false}
	if form.kind == "":
		return out
	var edited = form.edited()
	if form.kind == "space":
		return _commit_space(edited)
	var record = _record_at(form.at, form.kind)
	if record.empty():
		return out
	if _differs(str(record.get("name", "")), edited["name"]):
		var renamed = api.rename_place(doc, form.at, edited["name"])
		if renamed.ok:
			out["renamed"] = edited["name"]
			out["wrote"] = true
			_mark_modified()
		else:
			out["errors"] = renamed.errors
	return out


func _commit_space(edited: Dictionary) -> Dictionary:
	var out = {"errors": [], "renamed": "", "wrote": false}
	var id = form.id
	if _differs(id, edited["name"]):
		var renamed = api.rename_place(doc, form.at, edited["name"])
		if not renamed.ok:
			out["errors"] = renamed.errors
			return out
		id = edited["name"]
		out["renamed"] = id
		out["wrote"] = true
		# The form is addressed by the id it now holds: a second commit is a rename
		# from this name to itself, which the document allows, and not a rename from
		# a name the space no longer has.
		form.id = id
	if id == "":
		# A space the document gives no id to: the rest of its fields are addressed
		# by id, so there is nothing else that can be written until it has one.
		return out
	var space = _record_at(form.at, "space")
	if space.empty():
		return out
	var errors = []
	var fields = {}
	for field in edited["fields"].keys():
		var held = space.get(field, false if field == "start" else "")
		if _differs(held, edited["fields"][field]):
			fields[field] = edited["fields"][field]
	if not fields.empty():
		var set = api.set_space(doc, id, fields)
		errors.append_array(set.errors)
		if set.ok:
			out["wrote"] = true
	var options = space.get("options")
	if _differs([] if typeof(options) != TYPE_ARRAY else options, edited["options"]):
		var given = api.set_options(doc, id, edited["options"])
		errors.append_array(given.errors)
		if given.ok:
			out["wrote"] = true
	if out["wrote"]:
		_mark_modified()
	out["errors"] = errors
	return out


# Whether a value the form holds differs from the one the document holds. JSON
# spells both the same way, which is the comparison 3.5 has for two dictionaries.
func _differs(held, typed) -> bool:
	return JSON.print(held) != JSON.print(typed)


# ============================================================
# Adding and removing
# ============================================================

#FUNCTION: Add a region
#Notes: A new place has to exist before the author can name it - a tree with no row
#	in it has nowhere to type - so it is added under a name that is not taken, and
#	the form the selection moves to is where the name it keeps is given. The rows
#	the form holds are committed first, so the new place is added to the document as
#	the author has it rather than to the one it was read as.
func _on_add_region() -> void:
	if not _commit_or_report():
		return
	var name = _fresh_name(NEW_REGION, _region_names(), " ")
	var added = api.add_region(doc, name)
	if not added.ok:
		_show_errors(added.errors)
		return
	_mark_modified()
	_show_places({"region": api.regions_of(doc).size() - 1})
	_set_status("Added %s - give it a name, then Save" % name)


func _on_add_location() -> void:
	if not _commit_or_report():
		return
	var at = _selection_at()
	if at.empty():
		_set_status("Pick a region to add a location to")
		return
	var r = int(at["region"])
	var name = _fresh_name(NEW_LOCATION, _location_names(r), " ")
	var added = api.add_location(doc, r, name)
	if not added.ok:
		_show_errors(added.errors)
		return
	_mark_modified()
	_show_places({"region": r, "location": api.locations_of(doc, r).size() - 1})
	_set_status("Added %s to %s - give it a name, then Save" % [name, _label_at({"region": r}, "region")])


func _on_add_space() -> void:
	if not _commit_or_report():
		return
	var at = _selection_at()
	if at.empty() or not at.has("location"):
		_set_status("Pick a location to add a space to")
		return
	var r = int(at["region"])
	var l = int(at["location"])
	var name = _fresh_name(NEW_SPACE, _space_ids(), "_")
	var added = api.add_space(doc, {"region": r, "location": l}, name)
	if not added.ok:
		_show_errors(added.errors)
		return
	_mark_modified()
	_show_places({"region": r, "location": l, "space": api.spaces_of(doc, r, l).size() - 1})
	_set_status("Added %s to %s - give it an id, then Save" % [name, _label_at(at, "location")])


#FUNCTION: Remove the selected place
#Notes: A location goes with its spaces and a region with its locations, which is
#	what the tree makes visible; everything invisible that would break - a choice
#	that names a space being removed, a ChangeLocation that names the place, a space
#	the module starts in - is refused by the document and named in the list.
func _on_remove() -> void:
	if not _commit_or_report():
		return
	var at = _selection_at()
	if at.empty():
		_set_status("Pick a place to remove")
		return
	var kind = _selection_kind()
	var label = _label_at(at, kind)
	var gone = api.remove_place(doc, at)
	if not gone.ok:
		_show_errors(gone.errors)
		return
	_mark_modified()
	_show_places({})
	_set_status("Removed %s - press Save to write it" % label)


# The commit every change to the shape of the document starts with, and the report
# that goes with a refusal: an edit that is refused would otherwise be dropped
# silently by the change that follows it.
func _commit_or_report() -> bool:
	var errors = _commit_form()["errors"]
	if errors.empty():
		return true
	_show_errors(errors)
	return false


# A name for a place that is about to be made rather than the one it will keep: the
# validator refuses a name that is missing, and a tree row has to be there before
# the author can type over it. The number is what makes it the only one.
func _fresh_name(name: String, taken: Array, join: String) -> String:
	if not taken.has(name):
		return name
	var n = 2
	while taken.has(name + join + str(n)):
		n += 1
	return name + join + str(n)


func _region_names() -> Array:
	var names = []
	for region in api.regions_of(doc):
		if typeof(region) == TYPE_DICTIONARY:
			names.append(str(region.get("name", "")))
	return names


func _location_names(region_index: int) -> Array:
	var names = []
	for location in api.locations_of(doc, region_index):
		if typeof(location) == TYPE_DICTIONARY:
			names.append(str(location.get("name", "")))
	return names


# Every space id in the document, in document order: what a choice may be pointed
# at. A space with no id is left out rather than offered as a blank.
func _space_ids() -> Array:
	var ids = []
	for r in range(api.regions_of(doc).size()):
		for l in range(api.locations_of(doc, r).size()):
			for space in api.spaces_of(doc, r, l):
				if typeof(space) != TYPE_DICTIONARY:
					continue
				var id = _text_or(space, "id", "")
				if id != "":
					ids.append(id)
	return ids


# What an address is called: a region's or a location's name, a space's id.
func _label_at(at: Dictionary, kind: String) -> String:
	var record = _record_at(at, kind)
	if record.empty():
		return kind
	if kind == "space":
		return _text_or(record, "id", "(no id)")
	return _named(record, "(unnamed %s)" % kind)


# ============================================================
# Saving and showing
# ============================================================

func _on_reload() -> void:
	refresh()


#FUNCTION: Save
#Returns: true when the file was written
#Notes: Writes the module this window read, with the form's own rows committed
#	first, since what the author is looking at is what they mean to save. What this
#	run changed is named by the document API rather than worked out here: naming a
#	section this run left alone would turn another writer's edit to it into a
#	conflict. A document the rules refuse is not written, and the errors are the
#	game's own words for what is wrong with it.
func _on_save() -> bool:
	var errors = []
	var done = {"renamed": "", "wrote": false}
	if loaded_path == "":
		errors.append("no module is open - open one from File > Open module...")
	else:
		done = _commit_form()
		errors.append_array(done["errors"])
	if not errors.empty():
		# A commit that wrote something has changed what a row reads as, and the
		# window is staying open, so the rows are drawn again on the way out.
		if done["wrote"]:
			_show_places(form.at)
		_show_errors(errors)
		return false
	var at = form.at.duplicate()
	var saved = api.save_path(loaded_path, base, revision, doc)
	if not saved.ok:
		_show_errors(saved.errors)
		return false
	var shown = CurrentModule.display(loaded_path)
	_read(loaded_path, at)
	var note = " (merged with another writer)" if saved.merged else ""
	# The rest of the document was not this save's to write, so what it is missing is
	# shown rather than refused. The bar says what the save did and how much is still
	# standing in the file; the button beside it opens the list, and it is the only
	# way to read them, so it is there for one problem as well as for eight.
	var rest = saved.get("problems", [])
	if rest.empty():
		_set_status("Saved %s - %s%s" % [shown, _counts_text(), note])
	else:
		_set_status("Saved %s - %s%s - %s elsewhere in the document"
			% [shown, _counts_text(), note, _plural(rest.size(), "problem")])
		_set_problems(rest, "Problems - the rest of the document", false)
	return true


#FUNCTION: Show the document
#Notes: The same read-only view the items wizard opens, over this window's
#	document: what a Save would write, which is the document held in memory with
#	what the form holds committed into it. The view is the text and nothing else
#	- no band under it saying what it is - so what it shows is said in the
#	dialog's title: the plain title while the text is what a save would write,
#	and the title with the reason on it when it is not, since then the text is
#	not the document the file would get. The view is shown in this window's own
#	dialog and it is exclusive: what the author is reading is the whole document,
#	and nothing behind it is half-committed while they read it.
func _on_view_json() -> void:
	var done = _commit_form()
	# What was written changes what a row reads as, so the rows are drawn again
	# before the document is printed, and the selected place is shown from what the
	# document now holds.
	if done["wrote"]:
		_show_places(form.at)
	var title = "Module - current JSON"
	if loaded_path == "":
		title += " - no module is open; there is nothing to show"
	elif not load_errors.empty():
		title += " - the file did not load; nothing was read"
	elif not done["errors"].empty():
		title += " - " + str(done["errors"][0])
	json_dialog.window_title = title
	json_preview.show_json(JSON.print(doc, "  "))
	json_dialog.popup_centered()
	# The dialog lays its band, its body and its children out as it is shown, and
	# the edge it wears is fitted from where it put them, so it is fitted here as
	# well - on the numbers this showing of it will draw with.
	DialogLayout.fit(json_dialog)


# ============================================================
# Problems
# ============================================================

#FUNCTION: A refusal
#Params: the messages, the word for what was refused, and a title for the list
#Notes: What the bar says and what the list behind its button holds are one thing,
#	so both are set here: the caller that has a status of its own to keep - a save
#	that landed but left another section's problems standing - sets the problems
#	without it, with _set_problems.
func _show_errors(errors: Array, prefix := "Not saved: ", title := "Problems - not saved") -> void:
	var parts = []
	for line in errors:
		parts.append(str(line))
	var text = prefix
	if not parts.empty():
		text += parts[0]
	_write_status(text)
	if parts.size() < 2:
		status_label.hint_tooltip = text
	else:
		status_label.hint_tooltip = PoolStringArray(parts).join("\n")
	_set_problems(parts, title)


#FUNCTION: The list behind the bar's button
#Params: the messages, a title for the dialog, and whether the bar is carrying
#	them already
#Notes: The bar is one line tall and clips, so it carries the first problem and,
#	when there is more than one, a button that says how many there are and opens
#	the whole list: a space with twelve references is a list, not a sentence. One
#	problem needs no button - but only while the line is saying it, which is what
#	the last parameter tells this: a save that landed carries its own sentence
#	instead, so the button is the only way to read what it left standing. Nothing
#	is written to the bar here.
func _set_problems(parts: Array, title: String, in_bar := true) -> void:
	problems = parts
	problems_title = title
	problems_button.visible = not parts.empty() and (parts.size() > 1 or not in_bar)
	problems_button.text = "%d problems" % parts.size()
	problems_button.hint_tooltip = PoolStringArray(parts).join("\n")
	if problems_dialog.visible:
		_fill_problems()


func _set_status(text: String) -> void:
	_write_status(text)
	_clear_problems()


func _on_problems_pressed() -> void:
	_fill_problems()
	problems_dialog.popup_centered()


func _fill_problems() -> void:
	problems_dialog.window_title = problems_title
	problems_list.text = PoolStringArray(problems).join("\n")


# The dialog is a snapshot of the last refusal, so a status that is not a refusal
# takes both the button and the dialog away with it.
func _clear_problems() -> void:
	problems = []
	if is_instance_valid(problems_button):
		problems_button.visible = false
	if is_instance_valid(problems_dialog) and problems_dialog.visible:
		problems_dialog.hide()


# The bar is one line tall, so a long message is clipped at its edge. The whole
# message is kept as a tooltip, so nothing becomes unreadable.
func _write_status(text: String) -> void:
	status_label.text = text
	status_label.hint_tooltip = text


# ============================================================
# Small readings
# ============================================================

# The module's own name: the file it is written in without the extension, which is
# what the document calls itself. Read off the path this window holds rather than
# the one the app has current, so a window left open over a module the app has
# moved on from still says which file it is writing.
func _module_name(path: String) -> String:
	var base = path.get_file()
	if base.ends_with(".json"):
		return base.substr(0, base.length() - ".json".length())
	return base


func _named(record: Dictionary, fallback: String) -> String:
	return _text_or(record, "name", fallback)


func _text_or(record: Dictionary, key: String, fallback: String) -> String:
	var value = record.get(key)
	if typeof(value) != TYPE_STRING or value == "":
		return fallback
	return value


# A count and what it counts, in the number the count is: "1 space", "2 spaces".
func _plural(count: int, noun: String) -> String:
	return "%d %s" % [count, noun if count == 1 else noun + "s"]
