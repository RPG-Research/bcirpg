#ITEM CREATION WIZARD:
#	Authoring screen for the items of a module. The file it works on is the module
#	document (ModuleSchemas.md): its "items" subschema is what this window reads
#	and writes through ItemDocument, and its regions are carried through untouched.
#	A file begun before the module document held the items - the old companion file
#	- is read as one, so nothing the author was working on is lost. The record is
#	validated and a stale revision cannot clobber another writer's section.
#	This window is the list: every definition the file holds, by tag and default
#	name, with Edit, Add and Remove beside the heading, and the commit row below
#	it. An item's own fields are not drawn here - they are the item's window
#	(item_description.gd), which is the one place a record is typed: a row opens it
#	by double-click or by Edit, and Add makes a record with a tag and a default
#	name and opens it at once. The document, the file it was read from and whether
#	it has been written are the session's (middleware/items/ItemSession.gd), so a
#	window opened on one node of the tree works on the same tree rather than on a
#	copy of the same file: it joins the session another window already holds, the
#	frame keeps that session for the run, and it reads and merges records through
#	it rather than holding the document itself.
#	The fields that belong to the module rather than to an item - which module the
#	file is, which game system its numbers are written in, and the author's notes -
#	are the module editor's (screens/module_editor). They live in the same tree,
#	and this window writes them as the tree holds them: saving the items never
#	rewrites the header another window edits.
#	The commit row and the status line sit outside the list, so the mark and the
#	problems are always in sight. The row is one line tall: the buttons keep the
#	height the theme gives them and the status is a single line that clips rather
#	than wrapping, with the whole message kept as its tooltip. A refusal with more
#	than one problem says how many beside the line, and that button opens the
#	list: a file with twelve problems is read there, not squeezed into the line.
#	The list fills the window it is given and scrolls within itself, and its tag
#	column is drawn at the longest tag on show; an empty file says so, and a file
#	that could not be read says that instead, because it may well hold items and
#	Add is not the way to fix it.
#	The file is read on open. A file that cannot be read is not shown as an empty
#	one: the list says so and File > Save refuses rather than overwriting what it
#	could not parse. The status bar carries a "* Modified" mark while the edits
#	held in the tree have not been written; File > Save and File > Reload clear
#	it. Closing the wizard with edits held in the tree asks whether to save
#	them, discard them or stay; closing the app writes what the run holds first
#	(ItemSession.flush), so a window left with nothing unsaved closes without the
#	question. A Show JSON button opens a read-only window printed the way Save
#	writes the items section - this window's subtree, not the whole file - and
#	refreshes it in place if pressed again. The window carries no Save and no
#	Reload button: one module is open, so writing it and reading it again are
#	the app's File menu's, and every window on the module follows.
#	The wizard edits the current module (CurrentModule), the module document the
#	app is working on: its items section. Opening a module is the frame's job -
#	File > Open module... on the app's menu - so the wizard carries no path field
#	and no picker of its own. It opens on the module that is current when it is
#	opened, and File > Reload reads the current one again; a wizard already open
#	goes on working on the file it holds, so an edit is never written over a
#	module opened after it. With no module open it says so and Save refuses.
#	The module tree's item row opens the window that edits that item alone
#	(item_description.gd): it joins this window's session - so this window comes up
#	with it, as the file's owner - and merges its item back into the tree when it
#	closes. Those windows are this file's windows as much as the list is: this one
#	asks them to keep what they hold before it writes, and puts them away when it
#	goes, and none of them ever writes a file.
#	Deliberately absent in v1: per-use gates, resolution beyond auto, failure and
#	empty texts, skill gates, economy, and placement.

extends Control

const ItemSession = preload("res://middleware/items/ItemSession.gd")
const Ids = preload("res://middleware/module/Ids.gd")
const JsonPreview = preload("res://screens/wizards/item_creation/json_preview.tscn")
const UserPath = preload("res://user_interface/user_path.gd")
const WindowOpener = preload("res://user_interface/window_opener.gd")
const DialogLayout = preload("res://user_interface/dialog_layout.gd")
# The scene of the window opened on one item of this file. This window owns the
# file, so it is the one that has to handle those windows: it asks them what they
# hold before it writes, and puts them away when it goes.
const ITEM_SCENE := "res://screens/wizards/item_creation/item_description.tscn"
const ITEM_TITLE := "Item - %s"

# What the panel would like to open at, the smallest it can be dragged to before
# the list starts scrolling instead, and the room the panel's own chrome (the
# title bar above its rect and the status bar over its bottom edge) takes up.
const OPEN_SIZE := Vector2(760, 620)
const MIN_SIZE := Vector2(430, 320)
const FRAME_ALLOWANCE := Vector2(30, 40)
# The status bar keeps 3px above and below its row, and the list above it stops
# 6px before the bar. The row is as tall as the theme's buttons.
const STATUS_BAR_MARGIN := 3.0
const STATUS_BAR_GAP := 6.0
# The document this window edits: the tree held in memory, the file it was read
# from, why the last read failed if it did, and whether it has been written. It
# belongs to the session rather than to this file, so a window opened on one node
# of the tree, or the module editor, can be handed the same one and work on it.
var session = ItemSession.new()
# What the last refusal was about, so the list the button opens can be shown
# again without the status line being read to find out.
var problems = []
var problems_title := "Problems"
# Set while this window is the one writing the tree. A change it made itself is
# not news to it: the list it draws next is what it writes anyway, and the status
# line is about to be set by the caller that wrote.
var writing = false
# The preview window this wizard opened, and the view inside it, so a second
# press refreshes that window instead of stacking another. The window is the
# wizard's own and closes with it.
var json_window = null
var json_preview = null

onready var list = get_node("Master/ItemsList")
onready var view_json_button = get_node("Master/ItemsHeader/ViewJSONButton")
onready var close_dialog = get_node("CloseDialog")
onready var status_label = get_node("StatusBar/CommitRow/StatusLabel")
onready var problems_button = get_node("StatusBar/CommitRow/ProblemsButton")
onready var modified_label = get_node("StatusBar/CommitRow/ModifiedLabel")
onready var close_button = get_node("StatusBar/CommitRow/CloseButton")
onready var problems_dialog = get_node("ProblemsDialog")
onready var problems_list = get_node("ProblemsDialog/List")


func _ready() -> void:
	# The session is marked on this window's content, and so is the one a window
	# opened later for the same file joins: one document, one tree, one writer at
	# a time (ItemSession.find).
	_join_session()
	close_button.connect("pressed", self, "_on_close")
	view_json_button.connect("pressed", self, "_on_view_json")
	problems_button.connect("pressed", self, "_on_problems_pressed")
	problems_dialog.get_ok().text = "Close"
	close_dialog.get_ok().text = "Discard"
	close_dialog.get_cancel().text = "Stay"
	close_dialog.add_button("Save and close", true, "save")
	# The list picks a row; the row's own window is where it is edited.
	list.connect("row_selected", self, "_on_row_selected")
	list.connect("row_activated", self, "_on_row_activated")
	list.connect("edit_requested", self, "_on_edit_item")
	list.connect("add_requested", self, "_on_add_item")
	list.connect("remove_requested", self, "_on_remove_item")
	fit_dialogs()
	fit_status_bar()
	_size_window()
	_set_window_title("Items")
	_open_current()


#FUNCTION: The file this window works on
#Notes: A window for this file may already be holding its tree - the module
#	editor, or a second items window the frame raised - and reading the file over
#	it would drop what that window has not written. So the window joins the
#	session it finds and keeps its own; only a file no window holds is read here.
func _open_current() -> void:
	if CurrentModule.path == "":
		_show_no_module()
		return
	var held = ItemSession.find(_host(), CurrentModule.path)
	if held != null:
		session = held
		_join_session()
		_show_document()
		_set_status("Loaded %d item(s) from %s" % [session.definitions().size(), _spelling(session.path)])
		return
	_load_module(CurrentModule.path)


func _join_session() -> void:
	if not session.is_connected("modified_changed", self, "_on_modified_changed"):
		session.connect("modified_changed", self, "_on_modified_changed")
	if not session.is_connected("changed", self, "_on_session_changed"):
		session.connect("changed", self, "_on_session_changed")
	set_meta(ItemSession.SESSION_META, session)
	ItemSession.hold(_host(), session)
	# The mark is the tree's, so a window joining a file that has already been
	# edited shows it: the signal only says when the flag moves.
	modified_label.visible = session.modified


func _size_window() -> void:
	# The persistent window panel opens at half the app window, which leaves most
	# of this list below the fold. Ask for as much room as the list wants at the
	# size the type is drawn - a bigger type wants a bigger panel - but no more
	# than the app window has to give: a panel wider than the window puts its own
	# resize borders off the edge, where they cannot be grabbed to shrink it
	# back. Whatever it opens at, the floor stays low, so the panel can be
	# dragged down until the list scrolls rather than the panel refusing to
	# shrink.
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
#Params: nothing
#Returns: nothing
#Notes: The bar is a band as tall as its row plus the 3px it keeps above and
#	below, and the list stops 6px before the band - the panel's title bar
#	follows its buttons the same way. A fixed band would let a bigger type's
#	buttons overflow it. A wizard standing alone - a test's - draws with the
#	default theme's 20px buttons and keeps the layout it had.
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


func _set_window_title(text: String) -> void:
	var window = get_parent()
	if window != null and window.has_method("set_window_title"):
		window.set_window_title(text)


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
#	held in memory, closing would throw them away unseen, so the wizard refuses
#	and puts up the question instead; the panel stays until the question is
#	answered. A clean wizard simply lets the panel close - and one is not clean
#	while a window opened on one of its items is holding a change the tree has not
#	been given, since that change is the author's too.
func confirm_close() -> bool:
	if not _has_unsaved():
		return true
	close_dialog.popup_centered()
	return false


func _has_unsaved() -> bool:
	if session.modified:
		return true
	for window in _node_windows():
		if window.has_method("has_draft") and window.has_draft():
			return true
	return false


#FUNCTION: The windows opened on this file's items
#Returns: their content, in the order they were opened
#Notes: One window per item, opened by the module tree, each of them working on
#	this window's session rather than on a file of its own. Naming them from the
#	session would be the wrong way round - the session is the file's work, not its
#	windows - so they are read from where the app keeps them, which is the host
#	beside this window's panel. A wizard standing alone has none, which is the
#	answer a test wants.
func _node_windows() -> Array:
	return WindowOpener.all_scenes(_host(), ITEM_SCENE)


#FUNCTION: What the item windows are holding
#Returns: the problems that stopped them, as a list; empty when every one of them
#	has put its record in the tree
#Notes: What each of them says on the way in is which window it was in, since the
#	author is looking at this one and the form the problem is about is somewhere
#	else on the screen. A window holding nothing of its own says nothing, which is
#	most of them most of the time.
# Every open window's typing is in the tree before the save writes it: a save is
# a save of the module in memory, so it merges all of them, not only the item
# windows this list opened (ItemSession.merge_open_windows).
func _keep_node_windows() -> Array:
	return ItemSession.merge_open_windows(_host())


# The host the app's windows live in: this window's panel is a child of it, and a
# window opened from here lands beside that panel. A wizard standing alone - a
# test's, added to a node rather than put in a panel - has no such host, and says
# so instead of reading some other structure as one.
func _host() -> Node:
	var window = get_parent()
	if not (window is Control):
		return null
	return window.get_parent()


func _on_close_discard() -> void:
	_free_window()


func _on_close_action(action: String) -> void:
	if action != "save":
		return
	# A save that fails keeps the window: the errors are on the status bar, and
	# the question is withdrawn.
	if _on_save():
		_free_window()
	else:
		close_dialog.hide()


func _free_window() -> void:
	# The windows opened on this file's items go with it: they hold no file of
	# their own and what they have typed is the tree being put away, so one left
	# behind would be editing work nothing writes. Nothing is asked of them - the
	# question they are part of has just been answered.
	for window in _node_windows():
		if window.has_method("close_now"):
			window.close_now()
	var window = get_parent()
	if window != null:
		window.queue_free()


# The window the wizard opened is a sibling of the panel the wizard sits in, not
# a child of it, so it does not ride the panel down: it is closed here instead.
# Whichever way the panel goes - its close button, the question it asks first, the
# app quitting - the read-only view of a file that is no longer in memory goes
# with it.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(json_window):
		json_window.queue_free()
	# The status bar, the dialogs and the list follow the theme, so a theme put on
	# the wizard or on the screen above it is fitted again, one frame later: the
	# notification reaches the controls in tree order and the buttons have not
	# measured their new size when the wizard is told.
	if what == NOTIFICATION_THEME_CHANGED and is_inside_tree():
		call_deferred("_fit_theme")


func _fit_theme() -> void:
	fit_dialogs()
	fit_status_bar()
	# The rows are drawn taller at a larger type, so the list measures them again
	# along with the rest of the chrome.
	list.refit()


#FUNCTION: Modified mark
#Notes: The list says when a row is added or removed, and the session says when
#	anything else in the tree moved - including a field typed in another window.
#	The mark stays up once an edit has been made, even if it is typed back, which
#	is what editors do.
func _mark_modified() -> void:
	session.set_modified(true)


func _clear_modified() -> void:
	session.set_modified(false)


# The bar's mark follows the session's flag rather than being set beside it, so a
# window that writes the tree without this one knowing still moves the mark.
func _on_modified_changed(mark: bool) -> void:
	modified_label.visible = mark


#FUNCTION: The tree moved under the list
#Params: the tag of the record that changed, "" when the whole tree was replaced
#Returns: nothing
#Notes: One document, one tree: a window opened on one node merges into the same
#	tree this list draws, the module editor writes the file's own fields in it,
#	and a Reload replaces all of it. The list is drawn again either way, and the
#	row that was picked stays picked.
func _on_session_changed(id: String) -> void:
	if writing:
		return
	_show_document(list.selected_id())
	if id != "":
		_set_status("%s was changed in another window" % id)


#FUNCTION: How a path reads in the status bar
#Params: a filesystem path, as the module gives it
#Returns: the short spelling
#Notes: Inside the module's directory it reads relative to it - the module's own
#	file is just its name - and inside the app's own directory it reads as
#	user://; anywhere else it is a path and reads as one. Only what the status
#	bar says uses this now: opening a module is the frame's job, so the wizard
#	carries no field for the path.
func _spelling(path: String) -> String:
	return UserPath.display(Workspace.display(path))


#FUNCTION: JSON view
#Notes: The windows holding an item are asked to keep first, so the text is the
#	items section as Save would write it - the subtree this window owns rather than
#	the whole file, which is the module window's business - and a window that
#	cannot is named in the title. The view is the text and nothing else - no band
#	under it saying what it is - so when the text is not what Save would write, the
#	window's own title carries the reason. Pressing the button again refreshes that
#	window instead of stacking another.
func _on_view_json() -> void:
	var kept = _keep_node_windows()
	var text = JSON.print(session.doc.get("items", {}), "  ")
	var title := "Items - current JSON"
	if session.path == "":
		title += " - no module is open; there is nothing to save"
	elif not session.errors.empty():
		title += " - the file did not load; Save will refuse it"
	elif not kept.empty():
		title += " - " + str(kept[0])
	if is_instance_valid(json_preview):
		json_preview.show_json(text)
		json_window.set_window_title(title)
		return
	json_preview = JsonPreview.instance()
	json_window = WindowOpener.open(get_tree().current_scene, json_preview, title)
	# Sit off the wizard's own panel, so the list and its JSON can be read side
	# by side.
	json_window.anchor_left = 0.45
	json_window.anchor_top = 0.3
	json_window.anchor_right = 0.95
	json_window.anchor_bottom = 0.9
	json_preview.show_json(text)


#FUNCTION: Reload
#Notes: Reads the current module, whose items section this wizard edits. With no
#	module open there is nothing to read, and the wizard says so rather than
#	showing an empty file that Save would then refuse: opening a module is the
#	frame's job. A module opened after this wizard is just as good a one on
#	Reload - it is the current module now - while a wizard that is held open
#	keeps the file it loaded until then.
func _reload_items() -> void:
	if CurrentModule.path == "":
		_show_no_module()
		return
	_load_module(CurrentModule.path)


#FUNCTION: Read a module
#Params: the document's path and the tag to show after the list is filled
#Returns: nothing
#Notes: The reading itself, so Reload reads what is current while Save rereads
#	the file it just wrote rather than a module opened under it. A file that
#	cannot be read is not shown as an empty one: the list says so and Save
#	refuses rather than overwriting what it could not parse.
func _load_module(path: String, select_id = "") -> void:
	var shown = _spelling(path)
	# The reading is the session's, and so is the mark: a file just read is not an
	# edit. This window is the one reading, so what the session says is not news
	# to it.
	writing = true
	var read = session.open(path)
	writing = false
	if not read:
		_clear_modified()
		list.show_unreadable()
		_show_errors(session.errors, "Not loaded: ", "Problems - not loaded")
		return
	_clear_modified()
	ItemSession.hold(_host(), session)
	modified_label.visible = session.modified
	_show_document(select_id)
	_set_status("Loaded %d item(s) from %s" % [session.definitions().size(), shown])


#FUNCTION: No module
#Notes: The app works on one module at a time, opened from the frame's File menu.
#	Until one is open the wizard has nothing to edit, so it says what to do
#	rather than showing an empty file that Save would refuse.
func _show_no_module() -> void:
	writing = true
	session.clear()
	writing = false
	ItemSession.hold(_host(), session)
	list.show_definitions([], "")
	_set_status("No module open - open one from File > Open module...")
	modified_label.visible = session.modified


#FUNCTION: List
#Notes: One row per definition, the tag and the default name, no detail, drawn
#	by the list. The rows are the file as it stands in memory, so a removal shows
#	up here before it is written, and the same list is what Save writes. Filling
#	is not a pick, and the buttons that work on a pick follow whatever the fill
#	left selected.
func _show_document(select_id := "") -> void:
	list.show_definitions(session.definitions(), select_id)
	list.actions_enabled(list.selected_id() != "")


#FUNCTION: A row picked
#Notes: The row is a pick for Edit and Remove, not an edit: the record itself is
#	typed in its own window, and the line says where that is.
func _on_row_selected(id: String) -> void:
	list.actions_enabled(id != "")
	if id != "":
		_set_status("%s - double-click it, or press Edit, to edit it" % id)


#FUNCTION: The item's own window
#Params: the record's tag
#Returns: nothing
#Notes: One window per item, keyed by the tag, so a second press raises the one
#	already open rather than stacking another. It is handed this window's session
#	- a window opened on one node is a door onto the same tree, not a second copy
#	of the file.
func _open_item(id: String) -> void:
	var host = _host()
	if host == null:
		return
	var window = WindowOpener.open_or_raise(host, ITEM_SCENE, ITEM_TITLE % id, id)
	if window == null:
		return
	for content in window.get_children():
		if content.has_method("show_node"):
			content.show_node(id, session)
			return


func _on_row_activated(id: String) -> void:
	_open_item(id)


func _on_edit_item() -> void:
	var id = list.selected_id()
	if id == "":
		_set_status("Select an item to open it")
		return
	_open_item(id)


#FUNCTION: Add and remove
#Notes: Both work on the file held in memory; Save is what writes it, so an
#	item removed by mistake is still there until the commit row is used. Add makes
#	the record the item's window can be opened on - a tag the file does not hold
#	and the default name a new record starts with - and opens that window at once,
#	since it is the one place the record is typed.
func _on_add_item() -> void:
	# Nothing can be authored before a module is open: the record would have no
	# document to go into, and Save would refuse it.
	if session.path == "":
		_set_status("No module open - open one from File > Open module...")
		return
	var id = Ids.fresh(session.doc, "item")
	writing = true
	# A new record is an item, and the catalogue holds two kinds of thing: its
	# `aspects.takeable` is what says so, and what the economy rows hang on
	# (ItemSchemas.md §4, ModuleSchemas.md §4). A piece of scenery is made by
	# unticking the box in its own window.
	session.merge(id, {"id": id, "name": {"default": "New item"},
		"aspects": {"takeable": true}})
	writing = false
	_mark_modified()
	_show_document(id)
	_set_status("Added %s - it opens in its own window" % id)
	_open_item(id)


func _on_remove_item() -> void:
	var id = list.selected_id()
	if id == "":
		return
	var refusal = session.place_refusal(id, "remove")
	if refusal != "":
		_set_status(refusal)
		return
	writing = true
	session.remove(id)
	writing = false
	_show_document()
	_mark_modified()
	_set_status("Removed %s - File > Save writes it" % id)


#FUNCTION: Save
#Notes: What "Save and close" runs, and what a test drives: it writes the module
#	the wizard loaded. The app's File > Save writes the same session through the
#	frame's own path, so the two cannot write different things. The windows opened on its items are
#	asked to keep first, so nothing typed in one is left out of the file, and a
#	window that cannot keep is a problem like any other. The tree is the session's,
#	so the file's own fields are written as they stand in it - the module editor's
#	work, if it has done any - and the file half (what this run changed, and the
#	stale revision it must not clobber) is the session's too. Save writes the file
#	the session holds, not whichever module is current now: a module opened after
#	this one was not read by this editor and must not be written over.
func _on_save() -> bool:
	var shown = _spelling(session.path)
	if session.path == "":
		_show_errors(["no module is open - open one from File > Open module..."])
		return false

	# A window opened on one item holds its change until it closes, and this Save
	# is the moment its change has to be in the tree: what the author has typed is
	# theirs whoever typed it, so each of those windows keeps what it holds before
	# the file is written.
	var kept = _keep_node_windows()
	if not kept.empty():
		_show_errors(kept)
		return false

	var id = list.selected_id()
	var saved = session.save()
	if not saved.ok:
		_show_errors(saved.errors)
		return false

	# Read the file back, so the tree and the revision in hand are the written
	# file's rather than what this window remembers having written.
	_load_module(session.path, id)
	var note = " (merged with another writer)" if saved.merged else ""
	_set_status("Saved %s - %d definition(s)%s" % [shown, session.definitions().size(), note])
	return true


#FUNCTION: Problems
#Params: the messages, the word for what was refused, and a title for the list
#Notes: The bar is one line tall and clips, so it carries the first problem and,
#	when there is more than one, a button that says how many there are and opens
#	the whole list: a file with twelve problems is a list, not a sentence, and it
#	has to be readable without hovering a tooltip. One problem needs no button -
#	the line already says it.
func _show_errors(errors: Array, prefix := "Not saved: ", title := "Problems - not saved") -> void:
	if session != null:
		errors = session.api.named_problems(errors, session.doc)
	var parts = []
	for line in errors:
		parts.append(str(line))
	var line = prefix
	if not parts.empty():
		line += parts[0]
	_write_status(line)
	problems = parts
	problems_title = title
	problems_button.visible = parts.size() > 1
	problems_button.text = "%d problems" % parts.size()
	if parts.size() < 2:
		status_label.hint_tooltip = line
	else:
		status_label.hint_tooltip = PoolStringArray(parts).join("\n")
	if problems_dialog.visible:
		_fill_problems()


func _set_status(text: String) -> void:
	_write_status(text)
	_clear_problems()


#FUNCTION: The list of problems
#Notes: The dialog is a snapshot of the last refusal, so a second one while it is
#	open refreshes it rather than stacking, and a status that is not a refusal
#	takes both the button and the dialog away with it.
func _on_problems_pressed() -> void:
	_fill_problems()
	problems_dialog.popup_centered()


func _fill_problems() -> void:
	problems_dialog.window_title = problems_title
	problems_list.text = PoolStringArray(problems).join("\n")


func _clear_problems() -> void:
	problems = []
	problems_button.visible = false
	if problems_dialog.visible:
		problems_dialog.hide()


#FUNCTION: Status line
#Notes: The bar is one line tall, so a long message is clipped at its edge. The
#	whole message is kept as a tooltip, so nothing becomes unreadable.
func _write_status(text: String) -> void:
	status_label.text = text
	status_label.hint_tooltip = text
