#ITEM DESCRIPTION WINDOW:
#	One item of a module's items section, in a window of its own: what the module
#	tree's item row opens. It is a window opened on a node rather than on a
#	section, and the node it holds is one record of the items array.
#	The file still has one writer. This window joins the session the items window
#	holds (ItemSession) and loads that one node out of it; when it is opened on its
#	own - the module tree's item row opens it with no items window beside it - it
#	reads the file itself and becomes the window that holds the session. What the
#	form holds is merged back into the tree when the window closes, so the edit is
#	an edit to the tree in memory, and File > Save writes the items section through
#	the session the frame shares. A window that finds no module open, or one
#	whose file cannot be read, says so instead of showing a form nothing could be
#	kept from.
#	Closing asks - keep the change, drop it, or stay - and asks in other words
#	when the node is gone by then: removed in the items list, or a reload that
#	pulled a file without it. A node gone while nothing is typed here is not asked
#	about at all, since there is nothing to keep and nothing to lose: the window
#	goes, and so it goes with the items window when that one is put away.
#	The form (item_form.tscn) is drawn here and nowhere else: the items window is
#	the list of the file's items, and this window is the one place a record is
#	typed, so a field added to an item is a field here. The window carries no Add
#	and no Remove - a node is added to and removed from the list of them, which is
#	the items window, and Add there opens this window on the record it made. It
#	carries no Save either, now that writing the module is File > Save's: a close
#	merges what the form holds into the tree, and the app's Save writes the tree
#	every window is editing.

extends Control

const ItemSession = preload("res://middleware/items/ItemSession.gd")
const DialogLayout = preload("res://user_interface/dialog_layout.gd")

# What the panel would like to open at and the smallest it can be dragged to before
# the form scrolls inside itself. A window on a file opens over the middle of the
# app window, so this one opens down the right side instead - where the way into it
# is the list the item is a row of - with a gutter from that edge, and no more room
# than the app window has to give: a panel past the edge would put its own resize
# borders off the window, where they cannot be grabbed to bring it back.
const OPEN_SIZE := Vector2(700, 560)
const MIN_SIZE := Vector2(430, 320)
const RIGHT_GUTTER := 24.0
# How far across the app window the right side starts: far enough that the window
# the item belongs to stays readable beside it, near enough to leave the form room
# on a small window.
const OPEN_ACROSS := 0.4
# The room above the window's body when the panel cannot say how tall its title bar
# is. A panel that can say - the app's own - uses twice that height: one for its
# title bar, which is drawn above the body, and one for the frame's menu row, which
# the title bar has to stay below.
const TOP_GUTTER := 64.0
# The status bar keeps 3px above and below its row, and the form above it stops
# 6px before the bar. The row is as tall as the theme's buttons.
const STATUS_BAR_MARGIN := 3.0
const STATUS_BAR_GAP := 6.0

# The file's working state, held by the items window or read here when no window
# holds it.
var session = null
# The tag the form was filled from, which is also the name a rename starts from.
var loaded_id = ""
# Set while the form holds a change the tree has not been given. The session's own
# mark is set with it - the file has unwritten work either way - but the question
# this window asks on close is about this flag: what the tree already holds is the
# items window's to write, and closing here loses nothing of it.
var draft = false
# What the last refusal was about, so the list the button opens can be shown again
# without the status line being read to find out.
var problems = []
var problems_title := "Problems"
# Set while this window is the one merging into the tree, so the tree's own news
# of that merge is not read as another window having moved the node.
var writing = false
# Why a file this window tried to hold on its own could not be read, so the bar
# can say that rather than claiming no module is open.
var read_errors = []
# The button the close question offers for keeping, so its label can say which of
# the two things keeping does - keep the change, or put the node back.
var keep_button = null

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
	close_button.connect("pressed", self, "_on_close")
	problems_button.connect("pressed", self, "_on_problems_pressed")
	problems_dialog.get_ok().text = "Close"
	close_dialog.get_ok().text = "Discard"
	close_dialog.get_cancel().text = "Stay"
	keep_button = close_dialog.add_button("Keep changes", true, "keep")
	fit_dialogs()
	fit_status_bar()
	_size_window()
	_set_window_title("Item")
	_set_status("No item is loaded")


#FUNCTION: Load one node
#Params: the tag of the item to load, and the session another window holds, when
#	the caller has it in hand
#Returns: nothing
#Notes: What the module tree calls after opening this window on a row. The session
#	is joined rather than demanded: a caller hands this window the session it has in
#	hand, and a window opened with nothing in hand joins the session another window
#	holds for the file - or the frame already keeps for the run - and only when
#	there is none does it read the file itself (see `_session_for_file`), so the
#	module tree's row opens this window alone. A tag asked for twice is the node
#	this window already holds, since this is that tag's window: coming back to the
#	row raises the window with the author's typing as it stands rather than filling
#	the form again over it.
func show_node(id: String, held = null) -> void:
	if id == loaded_id and session != null:
		return
	read_errors = []
	if held != null:
		session = held
	elif session == null:
		session = _session_for_file()
	loaded_id = id
	draft = false
	_set_window_title("Item - %s" % id)
	if session == null:
		form.clear()
		if not read_errors.empty():
			_show_errors(read_errors, "Not loaded: ", "Problems - not loaded")
		else:
			_set_status("No module open - open one from File > Open module...")
		return
	if not session.is_connected("changed", self, "_on_session_changed"):
		session.connect("changed", self, "_on_session_changed")
	if not session.is_connected("modified_changed", self, "_on_modified_changed"):
		session.connect("modified_changed", self, "_on_modified_changed")
	# The window holds the file's work, so a section window opened afterwards joins
	# this one rather than reading the file over what this window holds unsaved,
	# and the frame keeps it for the run after this window closes.
	set_meta(ItemSession.SESSION_META, session)
	ItemSession.hold(_host(), session)
	# The mark is the file's, so a window joining a file that has already been
	# edited shows it: the signal only says when the flag moves.
	modified_label.visible = session.modified
	_refresh_from_tree()
	_set_status("Editing %s" % loaded_id)


#FUNCTION: The file's work when no window holds it
#Returns: the session another window holds for this module, one read from the
#	file here, or null when no module is open or the file cannot be read
#Notes: The module tree opens an item's window without raising the items window,
#	so this window can be the only one open on the file: it joins the session
#	another window holds - or the frame already keeps for the run - and only when
#	there is none does it read the file. An unreadable file is reported by show_node
#	rather than shown as an empty one.
func _session_for_file() -> Reference:
	var held = ItemSession.find(_host(), CurrentModule.path)
	if held != null:
		return held
	if CurrentModule.path == "":
		return null
	var opened = ItemSession.new()
	if not opened.open(CurrentModule.path):
		read_errors = opened.errors
		return null
	read_errors = []
	return opened


#FUNCTION: Whether this window holds a change the tree has not been given
#Returns: whether it does
#Notes: What the items window asks before it writes the file: a change held here is
#	the author's and belongs in what is being saved, so that window has this one
#	keep it first.
func has_draft() -> bool:
	return draft and session != null


#FUNCTION: Keep what the form holds
#Returns: the problems that stopped it, as a list; empty when the record is in the
#	tree
#Notes: What this window does instead of saving. The form's record is merged into
#	the tree the items window owns by the session's own rule (ItemSession.keep), so
#	one window's close, another's Save and the section's own form cannot disagree
#	about what keeping a record does, or about a rename the document still places
#	being refused. The form is read first: a form that is not ready is refused with
#	its own problems rather than half written into the tree.
func keep_draft() -> Array:
	if not has_draft():
		return []
	var errors = []
	var definition = form.record(errors)
	if not errors.empty():
		return errors
	writing = true
	var done = session.keep(loaded_id, definition)
	writing = false
	if done["refusal"] != "":
		return [done["refusal"]]
	var kept = str(done["kept"])
	if kept != loaded_id:
		loaded_id = kept
		_set_window_title("Item - %s" % kept)
	# The tree has moved on from the file, whether or not it had before: what is
	# kept here is unwritten work, and the mark is the file's rather than a
	# window's.
	session.set_modified(true)
	_refresh_from_tree()
	return []


#FUNCTION: Save
#Returns: whether the items section was written
#Notes: The same save the app's File > Save makes from a window that holds the
#	record when no list is open beside it: every open window's typing is merged
#	into the tree first (ItemSession.merge_open_windows), then the tree is written
#	through the session's own save - the same call the items window uses, so the
#	rules and the sections written cannot differ - and the file is read back, so
#	the revision in hand is the written file's rather than this window's memory of
#	it. The window carries no Save button now that writing the module is the File
#	menu's; this is the entry point the suites drive.
func _on_save() -> bool:
	if session == null:
		_show_errors(["no module is open - open one from File > Open module..."],
			"Not saved: ", "Problems - not saved")
		return false
	var kept = keep_draft()
	if not kept.empty():
		_show_errors(kept)
		return false
	# The window that asks for the save may be the only one open, so it is not
	# left to be found among the host's windows: its own change is kept above.
	kept = ItemSession.merge_open_windows(_host(), self)
	if not kept.empty():
		_show_errors(kept)
		return false
	var saved = session.save()
	if not saved.ok:
		_show_errors(saved.errors)
		return false
	writing = true
	session.open(session.path)
	writing = false
	_refresh_from_tree()
	var note = " (merged with another writer)" if saved.merged else ""
	_set_status("Saved %s - %d definition(s)%s"
		% [session.path, session.definitions().size(), note])
	return true


#FUNCTION: Go
#Notes: What the items window calls when it puts the file away, and what this
#	window calls when there is nothing left for it to be. Nothing is asked here:
#	the window that owns the file has already asked about the work being put away.
func close_now() -> void:
	draft = false
	var window = get_parent()
	if window != null:
		window.queue_free()


#FUNCTION: Close guard
#Returns: whether the panel may close
#Notes: The panel asks this before it goes, by either of its window's buttons. A
#	change held here would go unseen, so the window refuses and puts the question
#	up instead; what the tree already holds is the file's to write, so a window
#	holding none of its own lets the panel close.
func confirm_close() -> bool:
	if not has_draft():
		return true
	_ask_before_close()
	return false


func _ask_before_close() -> void:
	close_dialog.window_title = "Close the item window"
	if _node_is_gone():
		close_dialog.dialog_text = ("%s is not in the items any more. " +
			"Keeping it puts it back when this window closes.") % loaded_id
		keep_button.text = "Put it back"
	else:
		close_dialog.dialog_text = "This item has changes the file has not been given."
		keep_button.text = "Keep changes"
	close_dialog.popup_centered()
	fit_dialogs()


func _on_close_discard() -> void:
	close_now()


func _on_close_action(action: String) -> void:
	if action != "keep":
		return
	var refused = keep_draft()
	if not refused.empty():
		# The window stays with the form the author has to fix, so the question
		# comes down rather than covering it: the problems are on the bar and in
		# the list its button opens.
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


func _node_is_gone() -> bool:
	return session == null or session.index_of(loaded_id) < 0


#FUNCTION: The form from the tree
#Returns: nothing
#Notes: Filling is not an edit - the form keeps its own fills from reading as
#	changes - so what the tree holds can be shown without the window claiming to
#	hold a change of its own. A node the tree no longer holds is the one case this
#	window has nothing left to be: with nothing typed here, the window goes rather
#	than showing a form for a record that is not in the file.
func _refresh_from_tree() -> void:
	if session == null:
		return
	if session.index_of(loaded_id) < 0:
		close_now()
		return
	form.populate(session.definition_for(loaded_id), _item_ids())
	draft = false


# The tags the section holds, for the form's tag check: every tag is a name no
# other item may take, which is what the document enforces when the window is kept.
func _item_ids() -> Array:
	var ids = []
	for definition in session.definitions():
		if typeof(definition) == TYPE_DICTIONARY:
			ids.append(str(definition.get("id", "")))
	return ids


#FUNCTION: The tree moved under this window
#Params: the tag of the record that changed, "" when the whole tree was replaced
#Returns: nothing
#Notes: A change to some other node is not this window's: it holds one node, and
#	the tree's record for it is what the form shows. A change to this window's own
#	node while the form holds typing is the one case worth saying out loud - filling
#	the form from the tree would throw that typing away - so the line says that a
#	close will ask which of the two to keep. With nothing typed here there is
#	nothing to protect, and the form is filled from the tree.
func _on_session_changed(id: String) -> void:
	if writing or session == null:
		return
	if id != "" and id != loaded_id:
		return
	if has_draft():
		_set_status("%s was changed in another window - closing asks which to keep" % loaded_id)
		return
	_refresh_from_tree()


# A change here is a change to the file's work, so the mark the items window shows
# goes up with it: what is typed here is unwritten until that window is saved.
func _on_field_changed(_value = null) -> void:
	draft = true
	if session != null:
		session.set_modified(true)


# The bar's mark follows the session's flag rather than being set beside it, so a
# window that writes the tree without this one knowing still moves the mark.
func _on_modified_changed(mark: bool) -> void:
	modified_label.visible = mark


func _set_window_title(text: String) -> void:
	var window = get_parent()
	if window != null and window.has_method("set_window_title"):
		window.set_window_title(text)


func fit_status_bar() -> void:
	var height = close_button.get_combined_minimum_size().y
	var bar = get_node("StatusBar")
	bar.margin_top = bar.margin_bottom - (height + STATUS_BAR_MARGIN * 2.0)
	get_node("Scroll").margin_bottom = bar.margin_top - STATUS_BAR_GAP


# The dialogs in this scene take their text's place from the theme, since the
# engine places it only when a dialog is built - before it has one - and the line
# around them is fitted from the same theme.
func fit_dialogs() -> void:
	DialogLayout.fit_all(self)


func _notification(what: int) -> void:
	# The status bar and the dialogs follow the theme, so a theme put on this
	# window or on the screen above it is fitted again, one frame later: the
	# notification reaches the controls in tree order and the buttons have not
	# measured their new size when this window is told.
	if what == NOTIFICATION_THEME_CHANGED and is_inside_tree():
		call_deferred("_fit_theme")


func _fit_theme() -> void:
	fit_dialogs()
	fit_status_bar()


func _size_window() -> void:
	# The panel is put down the right side rather than where it opens by itself: the
	# way into this window is a row of the list behind it, so the window that owns
	# the file stays readable beside it and the two title bars do not land on each
	# other. It asks for the room the form wants at the size the type is drawn, no
	# more than the app window has to give, and keeps a low floor, so it can be
	# dragged down until the form scrolls rather than refusing to shrink.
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


# The windows live in the app's scene, beside the panel that holds this one: a
# window inside a window would be dragged by the wrong title bar. The panel itself
# is not the host - its parent is - and a window standing alone has none.
func _host() -> Node:
	var window = get_parent()
	return window.get_parent() if window != null else null


#FUNCTION: Problems
#Params: the messages, the word for what was refused, and a title for the list
#Notes: The bar is one line tall and clips, so it carries the first problem and,
#	when there is more than one, a button that says how many there are and opens
#	the whole list: a form with four problems is a list, not a sentence, and it has
#	to be readable without hovering a tooltip. One problem needs no button - the
#	line already says it.
func _show_errors(errors: Array, prefix := "Not kept: ", title := "Problems - not kept") -> void:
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
#	open refreshes it rather than stacking, and a status that is not a refusal takes
#	both the button and the dialog away with it.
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


#FUNCTION: Status line
#Notes: The bar is one line tall, so a long message is clipped at its edge. The
#	whole message is kept as a tooltip, so nothing becomes unreadable.
func _write_status(text: String) -> void:
	status_label.text = text
	status_label.hint_tooltip = text
