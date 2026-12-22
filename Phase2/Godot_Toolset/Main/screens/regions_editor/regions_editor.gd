#REGIONS EDITOR:
#	The current module's regions, read and written: the regions as a list, with the
#	buttons that add one, remove one and open one. It reads and writes the module
#	document (ModuleSchemas.md §2) through RegionsDocument, which holds the rules
#	and the mutations.
#	The list is the regions and nothing under them. What a region holds is part of
#	what that region is: its window lists the locations it is divided into, and a
#	location's window the spaces in it, each row a door to that place's own window
#	with the buttons that add one and take it away. A region is typed in its own
#	window too (place_editor.gd), which a doubled click on its row, Enter, the Edit
#	button or an Add opens.
#	The shape is the items window's and the creatures window's: the heading names
#	the list and carries Show JSON, Edit, Add and Remove; a row carries the two
#	things a reader picks it by - the region's name, and what it holds; and a
#	picked row says what Edit will do with it. The counts, the start the document
#	flags and what the rules have to say are said on the bar when the file is read
#	and when it is saved, since the rows are the document's names and not its
#	substance.
#	The document is the file's session (ItemSession), the one tree every window on
#	the file edits: this window joins it rather than reading the file over work
#	another window holds, and reads the file itself only when no window holds one.
#	The read is the session's rather than a fresh load: a screen that edits the
#	module wants it in front of the author with its problems marked, and a document
#	that breaks a rule is refused where it is written - Save - not where it is
#	read. Every edit goes through a mutation of the tree held in memory, and the
#	file is written only by Save, which claims the regions section alone: another
#	writer's items survive a merge, and a regions section another writer changed
#	meanwhile is a conflict rather than a silent overwrite. Edits held in memory
#	are what the "* Modified" mark means, and closing over them asks first.
#	It works on the current module (CurrentModule): opening one is the frame's
#	job, so the window carries no path field and no picker of its own. The app's
#	File > Save and File > Reload reach it through the session like every other
#	window, and the file it writes is the one its session holds rather than
#	whichever module is current now. Show JSON opens a read-only window printed
#	the way a save would write the regions section, which is what this window
#	owns.
#	The list is a pane of the window rather than a page in it: the heading takes
#	what it needs at the top, the list takes the height that is left and scrolls
#	within itself. Dragging the panel taller gives the room to the list, not to a
#	scrollbar around the whole window.

extends Control

const Regions = preload("res://middleware/module/RegionsDocument.gd")
const ItemSession = preload("res://middleware/items/ItemSession.gd")
const PlaceEditor = preload("res://screens/regions_editor/place_editor.gd")
const WindowOpener = preload("res://user_interface/window_opener.gd")
const DialogLayout = preload("res://user_interface/dialog_layout.gd")

const TITLE := "Regions"
const PLACE_SCENE := "res://screens/regions_editor/place_editor.tscn"
# What the panel would like to open at, the smallest it can be dragged to before
# the panes scroll instead, and the room the panel's own chrome takes around its
# rect - its title bar above, its resize border along the edges. The same opening
# the creatures window asks for: the list is one row to a region rather than the
# whole tree under them.
const OPEN_SIZE := Vector2(700, 580)
const MIN_SIZE := Vector2(430, 320)
const FRAME_ALLOWANCE := Vector2(30, 40)
# The status bar keeps 3px above and below its row, and the list above it stops
# 6px before the bar. The row is as tall as the theme's buttons.
const STATUS_BAR_MARGIN := 3.0
const STATUS_BAR_GAP := 6.0
# What a region made by Add is called until the author names it. A name is what
# the validator asks for and what a list row reads as, so a new region has one.
const NEW_REGION := "New region"

var api = Regions.new()
# The file's working state, held by whichever window opened the file first and
# joined here: the document, the revision it was read at and the mark are the
# session's, so the regions are edited in the one tree the items and creatures
# windows edit.
var session = null
# The session's tree, kept here so the readings below need no null check. It is
# the same dictionary the session holds, and the session replaces it when it
# reads again - which this window hears as a change.
var doc = {}
# Why a file this window tried to hold on its own could not be read, so the bar
# can say that rather than claiming no module is open.
var read_errors = []
# What the document's own rules have to say about it. Read once per reading - and
# again after every edit, since an edit is what the rules are about - so the bar
# counts what is here and says what the rules make of it.
var findings = {"errors": [], "warnings": [], "unreachable": []}
# What the last refusal was about, so the list the button opens can be shown again
# without the status line being read to find out.
var problems = []
var problems_title := "Problems"

onready var list = get_node("Master/Places")
onready var add_region_button = get_node("Master/RegionsHeader/AddRegionButton")
onready var view_json_button = get_node("Master/RegionsHeader/ViewJSONButton")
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
onready var close_button = get_node("StatusBar/CommitRow/CloseButton")


func _ready() -> void:
	view_json_button.connect("pressed", self, "_on_view_json")
	close_button.connect("pressed", self, "_on_close")
	problems_button.connect("pressed", self, "_on_problems_pressed")
	# The list owns the buttons that work on its rows - Edit and Remove - and the
	# Add that needs no row; this window owns the document they work on.
	list.connect("row_selected", self, "_on_row_selected")
	list.connect("row_activated", self, "_on_row_activated")
	list.connect("edit_requested", self, "_on_edit")
	list.connect("add_requested", self, "_on_add_region")
	list.connect("remove_requested", self, "_on_remove")
	problems_dialog.get_ok().text = "Close"
	close_dialog.get_ok().text = "Discard"
	close_dialog.add_button("Save and close", true, "save")
	json_dialog.get_ok().text = "Close"
	fit_dialogs()
	fit_status_bar()
	_set_window_title(TITLE)
	_size_window()
	_load()


func _size_window() -> void:
	# The list opens at the size the creatures window asks for - one row to a
	# region, not the tree under them - but no bigger than the app window has room
	# for. Whatever it opens at, the floor stays low, so the panel can be dragged
	# down until the list scrolls rather than the panel refusing to shrink.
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
#	and the list stops 6px before the band - the panel's title bar follows its
#	buttons the same way. A fixed band would let a bigger type's buttons overflow
#	it. A window standing alone - a test's - draws with the default theme's 20px
#	buttons and keeps the layout it had.
func fit_status_bar() -> void:
	var height = close_button.get_combined_minimum_size().y
	var bar = get_node("StatusBar")
	bar.margin_top = bar.margin_bottom - (height + STATUS_BAR_MARGIN * 2.0)
	get_node("Master").margin_bottom = bar.margin_top - STATUS_BAR_GAP


# The dialogs in this scene take their text's place from the theme, since the
# engine places it only when a dialog is built - before it has one - and the line
# around them is fitted from the same theme. Every dialog the scene holds, so one
# added to it later needs nothing said here.
func fit_dialogs() -> void:
	DialogLayout.fit_all(self)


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
#	held in memory - this window's or a place window's, both in the file's tree -
#	closing would throw them away unseen, so the window refuses and puts up the
#	question instead; the panel stays until the question is answered. A window with
#	nothing unsaved simply lets the panel close.
func confirm_close() -> bool:
	if session != null and session.modified:
		close_dialog.popup_centered()
		return false
	for window in _place_windows():
		if window.has_method("has_draft") and window.has_draft():
			close_dialog.popup_centered()
			return false
	return true


#FUNCTION: The windows opened on this file's places
#Returns: their content, in the order they were opened
#Notes: One window per place, opened from a row here or from the module tree,
#	each of them working on this window's session rather than on a file of its
#	own. They are read from where the app keeps them, which is the host beside
#	this window's panel; a window standing alone - a test's - has none.
func _place_windows() -> Array:
	return WindowOpener.all_scenes(_host(), PLACE_SCENE)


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
	# The windows opened on this file's places go with it: they hold no file of
	# their own and what they have typed is the tree being put away, so one left
	# behind would be editing work nothing writes. Nothing is asked of them - the
	# question they are part of has just been answered.
	for content in _place_windows():
		if content.has_method("close_now"):
			content.close_now()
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
	list.refit()


# ============================================================
# Modified mark
# ============================================================

# A mutation landed: the file's tree holds unwritten work, and every window
# showing it is told - this one redraws, the module tree follows, and a place
# window reads its node again. The id is a space's, "" when no one place moved.
func _place_wrote(id: String) -> void:
	if session == null:
		return
	session.set_modified(true)
	session.emit_signal("regions_changed", id)


# The bar's mark follows the session's flag rather than being set beside it, so a
# window that writes the tree without this one knowing still moves the mark.
func _on_modified_changed(mark: bool) -> void:
	modified_label.visible = mark


# ============================================================
# Reading
# ============================================================

#FUNCTION: Read the current module again
#Returns: nothing
#Notes: The one reading of the document, on Reload and when the app opens another
#	module. The window joins the file's session - one tree per file - and reads
#	the current module through it, so a window opened later joins this tree rather
#	than reading over it. With no module open, or a file that could not be read,
#	the window says so in place of a list of nothing: an empty module drawn from a
#	file that did not parse would read as a module with no regions in it.
func refresh() -> void:
	_clear_problems()
	if not CurrentModule.has_module():
		_show_no_module()
		return
	var found = _session_for_file()
	if found == null:
		_show_unreadable(read_errors)
		return
	_join_session(found)
	if not session.open(CurrentModule.path):
		_show_unreadable(session.errors)
		return
	_redraw({})
	_set_status("Read %s - %s" % [CurrentModule.display(session.path), _overview_text()])


#FUNCTION: Open the current module
#Notes: What the window does on opening: join the session another window holds
#	for the file and draw the list as it stands, reading the file itself only when
#	no window holds one. Reading again over what another window holds unsaved is
#	Reload's business, not a window's, so this never reopens a session it finds.
func _load() -> void:
	_clear_problems()
	if not CurrentModule.has_module():
		_show_no_module()
		return
	var found = _session_for_file()
	if found == null:
		_show_unreadable(read_errors)
		return
	_join_session(found)
	_redraw({})
	_set_status("Read %s - %s" % [CurrentModule.display(session.path), _overview_text()])


#FUNCTION: The file's work when no window holds it
#Returns: the session another window holds for this module, one read from the
#	file here, or null when no module is open or the file cannot be read
#Notes: The same rule the item and creature windows follow, so one file has one
#	tree whichever door was opened first.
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


#FUNCTION: Hold a session and follow it
#Notes: The window keeps the meta the other windows find the session by, and the
#	frame keeps it for the run, so work merged when a window closes is still the
#	file's tree when another opens it. A session this window already follows is
#	not connected twice.
func _join_session(found: Reference) -> void:
	if session != found:
		session = found
		set_meta(ItemSession.SESSION_META, session)
		if not session.is_connected("changed", self, "_on_session_changed"):
			session.connect("changed", self, "_on_session_changed")
		if not session.is_connected("regions_changed", self, "_on_regions_changed"):
			session.connect("regions_changed", self, "_on_regions_changed")
		if not session.is_connected("modified_changed", self, "_on_modified_changed"):
			session.connect("modified_changed", self, "_on_modified_changed")
	ItemSession.hold(_host(), session)
	doc = session.doc
	modified_label.visible = session.modified


#FUNCTION: Draw the list from the session
#Params: the address to put the selection back on
#Notes: The drawing on its own, so a change made in another window redraws the
#	rows without claiming to have read the file.
func _redraw(at: Dictionary) -> void:
	doc = session.doc if session != null else {}
	_show_places(at)


#FUNCTION: The whole tree moved
#Params: the record id, "" when the whole tree was replaced
#Notes: A save, a reload or a merge from another window replaces the tree every
#	window is looking at, so the rows are drawn from it again. One node's change
#	is not this window's news: the rows read names and counts from the tree, and
#	regions_changed is what says a place moved.
func _on_session_changed(id: String) -> void:
	if id != "" or session == null:
		return
	_redraw(_selection_at())


#FUNCTION: A place was written into the tree
#Params: the space id that changed, "" when no one place moved
#Notes: What a place window says after writing through RegionsDocument. A
#	region's row reads its name and how much is under it, so the whole list is
#	drawn rather than the one row.
func _on_regions_changed(_id: String) -> void:
	if session == null:
		return
	_redraw(_selection_at())


# What the window says when there is no module to read: the list is empty, and the
# bar says where one is opened. Nothing is held.
func _show_no_module() -> void:
	_forget()
	list.show_regions([])
	_update_buttons()
	_set_status("No module open - open one from File > Open module...")


# What the window says when the file could not be read: the list says it was not
# read rather than showing an empty module, and the bar carries the reader's own
# words for why.
func _show_unreadable(errors: Array) -> void:
	_forget()
	list.show_unreadable()
	_update_buttons()
	_show_errors(errors, "Not loaded: ", "Problems - not loaded")


# Nothing is shown and nothing is held: a document drawn from a file that did not
# parse would read as a module with no regions in it.
func _forget() -> void:
	doc = {}
	session = null
	findings = {"errors": [], "warnings": [], "unreachable": []}
	if has_meta(ItemSession.SESSION_META):
		remove_meta(ItemSession.SESSION_META)


# ============================================================
# The regions
# ============================================================

#FUNCTION: Draw the regions in the list
#Params: the address to put the selection back on, if any
#Returns: nothing
#Notes: What every mutation ends with, and what a rename needs as well: the rows
#	say what the document says, and the counts are the document's own rules read
#	again rather than the ones it was opened with.
func _show_places(at: Dictionary) -> void:
	findings = api.report(doc)
	list.show_regions(_region_rows(), int(at.get("region", -1)))
	_update_buttons()


# The rows the list draws: one per region, in document order, saying what the
# document calls it and how much is under it. The index is the region's own in
# the document's array, since that is what every mutation here addresses.
func _region_rows() -> Array:
	var rows = []
	var regions = api.regions_of(doc)
	for r in range(regions.size()):
		var region = regions[r]
		if typeof(region) != TYPE_DICTIONARY:
			continue
		rows.append({"index": r, "name": _named(region, "(unnamed region)"),
			"contents": _contents_text(r)})
	return rows


# What a region's row says it holds: its locations, and the spaces in them, in the
# numbers the counts are.
func _contents_text(region_index: int) -> String:
	var locations = api.locations_of(doc, region_index)
	var spaces = 0
	for l in range(locations.size()):
		spaces += api.spaces_of(doc, region_index, l).size()
	return "%s, %s" % [_plural(locations.size(), "location"), _plural(spaces, "space")]


# What the document holds and what its own rules have to say, in one line: the
# reader's first question about a module is whether it is sound, so a document
# with nothing wrong says so rather than saying nothing.
func _overview_text() -> String:
	var parts = PoolStringArray()
	parts.append(_counts_text())
	var start = api.start_of(doc)
	parts.append("no start" if start.empty() else "starts at " + str(start["id"]))
	parts.append(_findings_text())
	return parts.join(", ")


# How much is in the document, in the numbers the counts are: "2 regions, 3
# locations, 5 spaces".
func _counts_text() -> String:
	return "%s, %s, %s" % [
		_plural(api.regions_of(doc).size(), "region"),
		_plural(_location_count(), "location"),
		_plural(_space_count(), "space")]


# What the document's own rules have to say, in one phrase.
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

#FUNCTION: A row of the list was picked
#Notes: The selection decides what Edit and Remove can work on, and the bar says
#	what picking it means. The list enables its own buttons; the line is this
#	window's, since it reads the document for the region's name.
func _on_row_selected(index: int) -> void:
	if index < 0:
		return
	_set_status("%s - double-click it, or press Edit, to edit it" % _label_at({"region": index}, "region"))


#FUNCTION: A row of the list was opened
#Notes: Double-clicking a row and Enter on it are the list's one activation. It
#	opens the region's own window, the same one the Edit button and an Add open.
func _on_row_activated(index: int) -> void:
	_open_place("region", {"region": index})


#FUNCTION: Open the selected region
func _on_edit() -> void:
	var at = _selection_at()
	if at.empty():
		_set_status("Pick a region to edit")
		return
	_open_place("region", at)


#FUNCTION: A place's own window
#Params: the kind of place, and the address it sits at
#Returns: nothing
#Notes: One window per place, keyed by what names it (place_editor.window_key), so
#	the list, a parent place's window and the module tree ask for the same window
#	rather than stacking a second. The window joins this session rather than
#	reading the file over what other windows hold.
func _open_place(kind: String, at: Dictionary) -> void:
	var host = _host()
	if host == null or session == null or kind == "":
		return
	var key = PlaceEditor.window_key(kind, at, session.doc)
	var window = WindowOpener.open_or_raise(host, PLACE_SCENE, _place_title(kind, at), key)
	if window == null:
		return
	for content in window.get_children():
		if content.has_method("show_place"):
			content.show_place(kind, at, session)
			break


# What a place's window reads as before it names itself: its kind and what the
# document calls it.
func _place_title(kind: String, at: Dictionary) -> String:
	if kind == "space":
		return "Space - " + _label_at(at, "space")
	if kind == "location":
		return "Location - %s / %s" % [_label_at(at, "region"), _label_at(at, "location")]
	return "Region - " + _label_at(at, "region")


# Add is the one button that needs no row - a region sits under nothing - so it
# follows only whether there is a module at all. Edit and Remove are the list's,
# which knows what is picked.
func _update_buttons() -> void:
	add_region_button.disabled = session == null or session.path == ""


func _selection_at() -> Dictionary:
	var index = list.selected_index()
	return {} if index < 0 else {"region": index}


# The record an address names, by walking the document the way the rows were drawn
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


# ============================================================
# Adding and removing
# ============================================================

#FUNCTION: Add a region
#Notes: A new place has to exist before the author can name it - a list with no row
#	in it has nowhere to type - so it is added under a name that is not taken and
#	opened in its own window, which is where the name it keeps is given (as the
#	items list opens a window on the item it made).
func _on_add_region() -> void:
	if session == null or session.path == "":
		_set_status("No module open - open one from File > Open module...")
		return
	var name = _fresh_name(NEW_REGION, _region_names(), " ")
	var added = api.add_region(doc, name)
	if not added.ok:
		_show_errors(added.errors)
		return
	var at = {"region": api.regions_of(doc).size() - 1}
	_place_wrote("")
	_show_places(at)
	_open_place("region", at)
	_set_status("Added %s - name it in its window, then File > Save writes it" % name)


#FUNCTION: Remove the selected region
#Notes: A region goes with its locations and their spaces, which is what the row
#	counts; everything invisible that would break - a choice that names a space
#	being removed, a ChangeLocation that names the place, a space the module starts
#	in - is refused by the document and named in the list. The windows open on
#	what went resolve it as gone and close themselves.
func _on_remove() -> void:
	var at = _selection_at()
	if at.empty():
		_set_status("Pick a region to remove")
		return
	var label = _label_at(at, "region")
	var gone = api.remove_place(doc, at)
	if not gone.ok:
		_show_errors(gone.errors)
		return
	_place_wrote("")
	_show_places({})
	_set_status("Removed %s - File > Save writes it" % label)


# A name for a place that is about to be made rather than the one it will keep: the
# validator refuses a name that is missing, and a row has to be there before the
# author can type over it. The number is what makes it the only one.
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

#FUNCTION: Save
#Returns: true when the file was written
#Notes: The entry point the suites drive and the close question's "Save and
#	close" runs; File > Save writes the module through the session like every
#	window's. Every open place window's typing is merged into the tree before it
#	is written. The save claims the regions section alone: another writer's items
#	survive a merge, and a fault elsewhere in the document is reported rather than
#	refusing the regions their write.
func _on_save() -> bool:
	if session == null or session.path == "":
		_show_errors(["no module is open - open one from File > Open module..."])
		return false
	var kept = ItemSession.merge_open_windows(_host(), self)
	if not kept.empty():
		_show_errors(kept)
		return false
	var at = _selection_at()
	var saved = session.save_regions()
	if not saved.ok:
		_show_errors(saved.errors)
		return false
	# The session read the file back on a successful write, so what is drawn is
	# the document as the file now stands rather than this window's memory of it.
	_show_places(at)
	var shown = CurrentModule.display(session.path)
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


#FUNCTION: Show the regions
#Notes: The same read-only view the items wizard opens, over the section this
#	window owns: the regions as a Save would write them - not the whole file, which
#	is the module window's business. Every open place window's typing is merged
#	into the tree first, the way the save merges it, so what is printed is what the
#	save would write. The view is the text and nothing else - no band under it
#	saying what it is - so what it shows is said in the dialog's title: the plain
#	title while the text is what a save would write, and the title with the reason
#	on it when it is not. The view is shown in this window's own dialog and it is
#	exclusive: what the author is reading is this window's section.
func _on_view_json() -> void:
	var kept = ItemSession.merge_open_windows(_host(), self) if session != null else []
	var title = "Regions - current JSON"
	if session == null or session.path == "":
		title += " - no module is open; there is nothing to show"
	elif not session.errors.empty():
		title += " - the file did not load; nothing was read"
	elif not kept.empty():
		title += " - " + str(kept[0])
	json_dialog.window_title = title
	json_preview.show_json(JSON.print(doc.get("regions", []), "  "))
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
	parts = api.named_problems(parts, doc)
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
func _host() -> Node:
	var window = get_parent()
	return window.get_parent() if window != null else null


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
