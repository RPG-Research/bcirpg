#MODULE EDITOR:
#	The file's own fields, and the one place they are typed: which module the
#	document is, which game system its numbers are written in, and the author's
#	notes. An item's fields are not here - they are the item's own window
#	(item_description.gd) - and the items themselves are the items editor's list;
#	this window is what the file says about the module rather than about any one
#	thing in it.
#	The module is read off the file's name rather than typed, so the name it
#	claims and the name it is written under cannot drift apart (and, for an old
#	companion file, the suffix that says it holds items is dropped). The system is
#	chosen from the toolset's list of the systems it knows, and a file that names
#	one the list does not carry keeps it in the picker rather than being rewritten
#	behind the author's back. Notes are one per line, since the file keeps them as
#	a list the JSON parser cannot comment. The version is shown beside them and
#	never typed: it is the stamp the writer puts on the file, and the document owns
#	it rather than this window.
#	The fields are written into the tree the file's session holds as they are
#	typed, so this window and the items window work on one document: nothing here
#	waits for Save to reach the tree, and closing this window loses no edit that
#	the tree has not been given. File > Save writes the file from the tree - its
#	own fields as much as an edit the items window has made - and the mark is the
#	session's, so either window shows when the file has unwritten work.
#	Opening a module is the frame's job - File > Open module... on the app's menu
#	- so this window carries no path field and no picker of its own, and with no
#	module open it says so and Save refuses. A session another window holds, or
#	one the frame keeps for the run, is joined (ItemSession.find), so two editors
#	of one file share its tree instead of each reading the file; only a file the
#	run holds no session for is read here.
#	The commit row and the status line sit outside the fields, so the mark and the
#	problems are always in sight, and the bar is one line tall with the whole
#	message kept as a tooltip: a refusal with more than one problem says how many
#	beside the line and opens the list. The window carries no Save and no Reload
#	button: one module is open, so writing it and reading it again are the app's
#	File menu's.
#	The row of buttons above the fields is the way on from the module to what it
#	holds: each opens that section's editor beside this window, and because those
#	windows join the session this one holds, they edit the same tree. The app's own
#	View menu opens the same windows; this row is the same navigation from the
#	module the author is looking at.

extends Control

const ItemSession = preload("res://middleware/items/ItemSession.gd")
const GameSystems = preload("res://middleware/systems/GameSystems.gd")
const UserPath = preload("res://user_interface/user_path.gd")
const DialogLayout = preload("res://user_interface/dialog_layout.gd")
const WindowOpener = preload("res://user_interface/window_opener.gd")

# The four section editors this window's buttons open. They are the scenes the
# app's own View menu opens, so a section reached from here and one reached from
# the menu are the same window, raised rather than stacked.
const ITEMS_SCENE := "res://screens/wizards/item_creation/item_creation_wizard.tscn"
const ITEMS_TITLE := "Items"
const CREATURES_SCENE := "res://screens/creatures_editor/creatures_editor.tscn"
const CREATURES_TITLE := "Creature templates"
const REGIONS_SCENE := "res://screens/wizards/module_creation/module_creation_wizard.tscn"
const REGIONS_TITLE := "Module Editor"
const CONVERSATIONS_SCENE := "res://screens/conversations_editor/conversations_editor.tscn"
const CONVERSATIONS_TITLE := "Conversations"
const FLAGS_SCENE := "res://screens/flags_editor/flags_editor.tscn"
const FLAGS_TITLE := "Flags"

# What the panel would like to open at, the smallest it can be dragged to, and
# the room the panel's own chrome (the title bar above its rect and the status bar
# over its bottom edge) takes up.
const OPEN_SIZE := Vector2(560, 400)
const MIN_SIZE := Vector2(430, 300)
const FRAME_ALLOWANCE := Vector2(30, 40)
# The status bar keeps 3px above and below its row, and the fields above it stop
# 6px before the bar. The row is as tall as the theme's buttons.
const STATUS_BAR_MARGIN := 3.0
const STATUS_BAR_GAP := 6.0
# The document this window edits: the tree held in memory, the file it was read
# from, and whether it has been written. It belongs to the session rather than to
# this file, so the items window and the item windows are handed the same one.
var session = ItemSession.new()
# What the last refusal was about, so the list the button opens can be shown
# again without the status line being read to find out.
var problems = []
var problems_title := "Problems"
# Set while the fields are being filled from the tree, so a fill is not read as
# an edit and written back into the tree it came from.
var writing = false

onready var version_value = get_node("Master/VersionRow/VersionValue")
onready var module_value = get_node("Master/ModuleRow/ModuleValue")
onready var items_button = get_node("Master/EditorsRow/ItemsButton")
onready var creatures_button = get_node("Master/EditorsRow/CreaturesButton")
onready var regions_button = get_node("Master/EditorsRow/RegionsButton")
onready var conversations_button = get_node("Master/EditorsRow/ConversationsButton")
onready var flags_button = get_node("Master/EditorsRow/FlagsButton")
onready var system_option = get_node("Master/SystemRow/SystemOption")
onready var notes_edit = get_node("Master/NotesRow/NotesEdit")
onready var close_dialog = get_node("CloseDialog")
onready var status_label = get_node("StatusBar/CommitRow/StatusLabel")
onready var problems_button = get_node("StatusBar/CommitRow/ProblemsButton")
onready var modified_label = get_node("StatusBar/CommitRow/ModifiedLabel")
onready var close_button = get_node("StatusBar/CommitRow/CloseButton")
onready var problems_dialog = get_node("ProblemsDialog")
onready var problems_list = get_node("ProblemsDialog/List")


func _ready() -> void:
	_join_session()
	close_button.connect("pressed", self, "_on_close")
	items_button.connect("pressed", self, "_on_open_items")
	creatures_button.connect("pressed", self, "_on_open_creatures")
	regions_button.connect("pressed", self, "_on_open_regions")
	conversations_button.connect("pressed", self, "_on_open_conversations")
	flags_button.connect("pressed", self, "_on_open_flags")
	system_option.connect("item_selected", self, "_on_system_chosen")
	notes_edit.connect("text_changed", self, "_on_notes_changed")
	problems_button.connect("pressed", self, "_on_problems_pressed")
	problems_dialog.get_ok().text = "Close"
	close_dialog.get_ok().text = "Discard"
	close_dialog.get_cancel().text = "Stay"
	close_dialog.add_button("Save and close", true, "save")
	fit_dialogs()
	fit_status_bar()
	_size_window()
	_set_window_title("Module")
	_open_current()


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


# The host the app's windows live in: this window's panel is a child of it, and
# the windows another editor opened for the same file are beside that panel. A
# window standing alone - a test's, added to a node rather than put in a panel -
# has no such host, and says so.
func _host() -> Node:
	var window = get_parent()
	if not (window is Control):
		return null
	return window.get_parent()


#FUNCTION: A section's editor
#Params: the scene and the title the app's View menu opens it under
#Notes: The button is navigation, not an edit: it opens the section window beside
#	this one, or raises the one already open. That window joins the session this
#	window holds (ItemSession.find), so both edit one tree; a window standing alone
#	- a test's, added to a node rather than put in a panel - has nowhere to open it.
func _open_editor(scene_path: String, title: String) -> void:
	var host = _host()
	if host == null:
		return
	WindowOpener.open_or_raise(host, scene_path, title)


func _on_open_items() -> void:
	_open_editor(ITEMS_SCENE, ITEMS_TITLE)


func _on_open_creatures() -> void:
	_open_editor(CREATURES_SCENE, CREATURES_TITLE)


func _on_open_regions() -> void:
	_open_editor(REGIONS_SCENE, REGIONS_TITLE)


func _on_open_conversations() -> void:
	_open_editor(CONVERSATIONS_SCENE, CONVERSATIONS_TITLE)


func _on_open_flags() -> void:
	_open_editor(FLAGS_SCENE, FLAGS_TITLE)


#FUNCTION: The file this window works on
#Notes: A window for this file may already be holding its tree - the items window,
#	or a second module editor the frame raised - and reading the file over it would
#	drop what that window has not written. So the window joins the session it finds
#	and keeps its own; only a file no window holds is read here.
func _open_current() -> void:
	if CurrentModule.path == "":
		_show_no_module()
		return
	var held = ItemSession.find(_host(), CurrentModule.path)
	if held != null:
		session = held
		_join_session()
		_fill_fields()
		_set_status("Loaded %s" % _spelling(session.path))
		return
	_load_module(CurrentModule.path)


func _size_window() -> void:
	# Ask for the room the fields want at the size the type is drawn, but no more
	# than the app window has to give: a panel wider than the window puts its own
	# resize borders off the edge, where they cannot be grabbed to shrink it back.
	# The floor stays low, so the panel can be dragged down until the notes scroll
	# rather than the panel refusing to shrink.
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
	# The panel opens at half the app window and an anchor pair says where that
	# half is; the margin then sets how far past it the edge goes. These fields want
	# less than half a wide window, so the margin is negative here - the panel is
	# narrower than its anchors span - and the floor it can be dragged to is the
	# rect_min_size above.
	window.margin_right = min(wanted.x, fits.x) - share.x * room.x
	window.margin_bottom = min(wanted.y, fits.y) - share.y * room.y


#FUNCTION: Fit the status bar to the theme
#Notes: The bar is a band as tall as its row plus the 3px it keeps above and
#	below, and the fields stop 6px before the band - the panel's title bar follows
#	its buttons the same way.
func fit_status_bar() -> void:
	var height = close_button.get_combined_minimum_size().y
	var bar = get_node("StatusBar")
	bar.margin_top = bar.margin_bottom - (height + STATUS_BAR_MARGIN * 2.0)
	get_node("Master").margin_bottom = bar.margin_top - STATUS_BAR_GAP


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
#Notes: The panel asks this before it goes. The fields are in the tree as they
#	are typed, so nothing typed here is lost by closing - but the tree's edits may
#	be this window's (the system it chose, the notes it wrote), and with no other
#	editor open closing would throw them away unseen. So a marked tree asks, and a
#	clean one lets the panel close.
func confirm_close() -> bool:
	if not session.modified:
		return true
	close_dialog.popup_centered()
	return false


func _on_close_discard() -> void:
	var window = get_parent()
	if window != null:
		window.queue_free()


func _on_close_action(action: String) -> void:
	if action != "save":
		return
	if _on_save():
		var window = get_parent()
		if window != null:
			window.queue_free()
	else:
		close_dialog.hide()


func _notification(what: int) -> void:
	# The status bar and the dialogs follow the theme, so a theme put on the window
	# or on the screen above it is fitted again, one frame later: the notification
	# reaches the controls in tree order and the buttons have not measured their new
	# size when the window is told.
	if what == NOTIFICATION_THEME_CHANGED and is_inside_tree():
		call_deferred("_fit_theme")
	# A window for this file still open when this one goes on editing the tree is
	# no news to it, but it does not hold a copy: the session outlives the panel,
	# and the last window to go leaves it to be collected with the app.


func _fit_theme() -> void:
	fit_dialogs()
	fit_status_bar()


func _on_modified_changed(mark: bool) -> void:
	modified_label.visible = mark


#FUNCTION: The tree moved under the fields
#Params: the tag of the record that changed, "" when the whole tree was replaced
#Returns: nothing
#Notes: A save or a reload in another window replaces the tree this window fills
#	from; the fields are drawn again from it. A fill of this window's own goes
#	through the writing flag, so it is not read as the tree moving.
func _on_session_changed(id: String) -> void:
	if writing:
		return
	# A record moving in the tree is not this window's news - its fields are the
	# file's, and only a read or a save names the whole tree. The fill follows
	# that, so an item kept in another window does not move the caret in the notes.
	if id == "":
		_fill_fields()


#FUNCTION: The module's own fields
#Notes: The module is read off the tree rather than typed (the session derives it
#	from the file's name when the file is read). The system is the module's -
#	falling back to the list's default when the file says nothing - and notes are
#	one per line. The version is shown and never written, the way the module is:
#	it is the writer's own stamp on the file, and ItemDocument owns it.
func _fill_fields() -> void:
	writing = true
	version_value.text = str(session.doc.get("version", ""))
	module_value.text = str(session.doc.get("module", ""))
	_fill_systems(ItemSession.system_of(session.doc))
	var lines = []
	for note in session.doc.get("_notes", []):
		lines.append(str(note))
	notes_edit.text = PoolStringArray(lines).join("\n")
	writing = false
	var title := "Module"
	if module_value.text != "":
		title = "Module - " + module_value.text
	_set_window_title(title)


#FUNCTION: The system picker
#Params: the id the file carries, if any
#Returns: nothing
#Notes: The toolset's own list, and then the file's own id when the list does not
#	carry it: a file naming a system this list has never heard of - one written
#	before a rename, or by hand - shows what it says rather than being quietly
#	rewritten to something the picker happens to hold.
func _fill_systems(file_system: String) -> void:
	system_option.clear()
	for id in GameSystems.ids():
		system_option.add_item(id)
	var selected = GameSystems.index_of(file_system)
	if selected < 0 and file_system != "":
		system_option.add_item(file_system)
		selected = system_option.get_item_count() - 1
	if selected < 0:
		selected = GameSystems.index_of(GameSystems.DEFAULT)
	system_option.select(selected)


func _selected_system() -> String:
	var at = system_option.get_selected()
	if at < 0:
		return ""
	return system_option.get_item_text(at)


# The notes the author wrote, one per line. Blank lines are dropped rather than
# kept as empty notes: a note is something the author meant to say.
func _notes_lines() -> Array:
	var lines = []
	for line in notes_edit.text.split("\n"):
		var note = line.strip_edges()
		if note != "":
			lines.append(note)
	return lines


#FUNCTION: Typing is the edit
#Notes: A field goes into the tree as it is typed, so there is nothing held in a
#	widget that a close would lose and nothing Save has to collect from the form
#	first. The tree is the session's, not this window's: the items window's Save
#	writes these fields too, as they stand.
func _on_system_chosen(_index: int) -> void:
	_apply_fields()


func _on_notes_changed() -> void:
	_apply_fields()


func _apply_fields() -> void:
	if writing or session.path == "":
		return
	session.doc["system"] = _selected_system()
	session.doc["_notes"] = _notes_lines()
	session.set_modified(true)


#FUNCTION: How a path reads
#Params: a filesystem path, as the module gives it
#Returns: the short spelling, the way the status bar says it
func _spelling(path: String) -> String:
	return UserPath.display(Workspace.display(path))


#FUNCTION: Reload
#Notes: Reads the current module again. The app's File > Reload does this through
#	the shared session, so every window follows; this is the entry point the suites
#	drive, and the window carries no Reload button of its own.
func _reload() -> void:
	if CurrentModule.path == "":
		_show_no_module()
		return
	_load_module(CurrentModule.path)


#FUNCTION: Read a module
#Params: the document's path
#Returns: nothing
#Notes: A file that cannot be read is not shown as an empty one: the fields keep
#	what they had, the bar says why, and Save refuses rather than overwriting what
#	could not be parsed.
func _load_module(path: String) -> void:
	var shown = _spelling(path)
	writing = true
	var read = session.open(path)
	writing = false
	if not read:
		_show_errors(session.errors, "Not loaded: ", "Problems - not loaded")
		return
	ItemSession.hold(_host(), session)
	modified_label.visible = session.modified
	_fill_fields()
	_set_status("Loaded %s" % shown)


#FUNCTION: No module
#Notes: The app works on one module at a time, opened from the frame's File menu.
#	Until one is open the window has nothing to edit, so it says what to do rather
#	than showing an empty file that Save would refuse.
func _show_no_module() -> void:
	writing = true
	session.clear()
	writing = false
	ItemSession.hold(_host(), session)
	_fill_fields()
	_set_status("No module open - open one from File > Open module...")
	modified_label.visible = session.modified


#FUNCTION: Save
#Notes: What "Save and close" runs, and what a test drives: it writes the file
#	from the tree, so the fields written are the ones the tree holds - typed here
#	or by another window before this one opened - and the file half (what this run
#	changed, and the stale revision it must not clobber) is the session's. The
#	app's File > Save writes the same session through the frame's own path. Either
#	writes the file the session holds, not whichever module is current now.
func _on_save() -> bool:
	if session.path == "":
		_show_errors(["no module is open - open one from File > Open module..."])
		return false
	var shown = _spelling(session.path)
	# A save is a save of the module in memory, so every open window's typing is in
	# the tree first, whichever window's Save was pressed.
	var kept = ItemSession.merge_open_windows(_host())
	if not kept.empty():
		_show_errors(kept)
		return false
	var saved = session.save()
	if not saved.ok:
		_show_errors(saved.errors)
		return false
	_load_module(session.path)
	var note = " (merged with another writer)" if saved.merged else ""
	_set_status("Saved %s%s" % [shown, note])
	return true


#FUNCTION: Problems
#Params: the messages, the word for what was refused, and a title for the list
#Notes: The bar is one line tall and clips, so it carries the first problem and,
#	when there is more than one, a button that says how many there are and opens
#	the whole list.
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
	status_label.hint_tooltip = line if parts.size() < 2 else PoolStringArray(parts).join("\n")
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
