#CONVERSATION EDITOR:
#	The window on one conversation of the module document (ModuleSchemas.md §3):
#	its entries on the left, and the entry picked on the right - the id its own
#	conversation knows it by, the actions that run with it, the words the player
#	hears, and the replies it offers. A reply either leads to another entry of the same
#	conversation, or names a space of the module and takes the play there, or, with
#	no destination, ends the talk, which returns the player to the space the talk
#	was entered from.
#	An entry's actions are a list, in the order they run, for the same reason a
#	space's are (place_form's rule): one script's work may be two things. An entry
#	need not state one at all - a line that does nothing but say its words is the
#	game's ShowText, which is not written out - so the rows are empty for most of a
#	converted module's entries and the file says nothing where nothing happens.
#	Each row draws the verb, its parameters and the condition it runs under, and
#	carries the rest of what it was filled from - anything the schema holds that this form has no
#	field for - through untouched. A reply row is the same: what it says, where it
#	leads, and what it asks before it is offered. Both are drawn by the one control
#	that draws a condition wherever one is asked for (condition_field.gd), so a
#	condition may ask the same things on an action, on a choice and on a reply.
#	The entries are the document's whole list for this conversation, edited in the
#	window and written to the tree at once through the session
#	(ItemSession.set_entries -> ConversationsDocument). The window holds a draft:
#	what the author has typed that the tree has not been given. A save - the File
#	menu's, or the conversations window's Save and close - asks every open window
#	for its draft first (keep_draft), so the tree the file is written from has
#	every window's typing; closing with a draft asks whether to keep it, discard
#	it, or stay.
#	The name the window is opened on is the resref every reference spells: a
#	choice's `conversation` and a person's. Renaming here follows them
#	(ConversationsDocument.rename_conversation) and moves the window's own key with
#	it. The entries are not among them: their ids are the conversation's own, so a
#	rename does not touch one of them, nor a reply's goto, nor a choice's `entry`.
#	A name the document already holds is marked as it is typed and refused when
#	Rename is pressed, with the document having the last word either way.
#	The window knows nothing of the file: it joins the session another window holds
#	for the module - the conversations list, the module tree, or a place window's
#	Open - and reads the file only when no window holds it. The tree is the one copy
#	the windows edit, so a change made here is what the list shows and what the next
#	save writes.

extends Control

const ItemSession = preload("res://middleware/items/ItemSession.gd")
const Conversations = preload("res://middleware/module/Conversations.gd")
const Actions = preload("res://middleware/module/ModuleActions.gd")
const ConditionField = preload("res://user_interface/condition_field.gd")
const Ids = preload("res://middleware/module/Ids.gd")
const PassageBox = preload("res://user_interface/passage_box.gd")
const PlaceTable = preload("res://user_interface/place_table.gd")
const WindowOpener = preload("res://user_interface/window_opener.gd")
const DialogLayout = preload("res://user_interface/dialog_layout.gd")
const UserPath = preload("res://user_interface/user_path.gd")

const SCENE := "res://screens/conversations_editor/conversation_editor.tscn"
const TITLE := "Conversation - %s"

const ENDS_TALK_TEXT := "Ends the talk"
const NO_ACTION_TEXT := "(no action)"
const NO_ENTRIES_TEXT := "This conversation has no entries - press Add"
const NO_ENTRY_TEXT := "Select an entry to read or write it."
const ENTRY_ADDED_REPLY := "Farewell."

const OPEN_SIZE := Vector2(680, 600)
const MIN_SIZE := Vector2(500, 380)
const FRAME_ALLOWANCE := Vector2(30, 40)
const STATUS_BAR_MARGIN := 3.0
const STATUS_BAR_GAP := 6.0
const FIELD_WIDTH := 90.0
const DESTINATION_WIDTH := 190.0
const LIST_WIDTH := 240.0

# The document as the windows for this file hold it, and the conversation this
# window writes.
var session = null
var resref := ""
# The entries as this window holds them, the picked one, and whether they hold a
# change the tree has not been given.
var working = []
var selected := 0
var draft := false
# Set while this window is the one writing the tree, so the news of its own write
# is not read as another window's.
var writing := false
# Set while this window is renaming itself, so the rename news is not read as a
# removal of the record it was holding.
var renaming := false
# Why the file could not be read, when no window held it and it could not be.
var read_errors = []
var problems = []
var problems_title := "Problems"
# The entries table, made in code so a table built for a window is the same one a
# card of the canvas builds.
var entries_table = null
# The entry form's fields, made in code beside the table.
var id_value = null
var text_edit = null
# What the entry's actions are drawn in: the box the rows go in, the count beside
# the heading, and one entry per row - {action: OptionButton, params: TextEdit,
# mark: Label, line: VBoxContainer, held: Dictionary} - in the order they run. An
# entry states a list for the same reason a space does (place_form's rule): one
# script's work may be two things - a flag set and somebody sent away - and the
# document holds them as the list it is.
var action_box = null
var action_count = null
var action_rows = []
var reply_box = null
var reply_count = null
# One per reply row, in the order the replies are offered: {label, destination,
# requires}, the destination's item metadata being the entry id or "" for the end
# of the talk, and requires being what the reply already asked of the play-through.
var reply_rows = []

onready var entry_count = get_node("Master/Header/EntryCountLabel")
onready var name_edit = get_node("Master/NameRow/NameEdit")
onready var name_mark = get_node("Master/NameRow/NameMark")
onready var rename_button = get_node("Master/NameRow/RenameButton")
onready var add_entry_button = get_node("Master/Split/EntriesBox/EntriesHeader/AddEntryButton")
onready var remove_entry_button = get_node("Master/Split/EntriesBox/EntriesHeader/RemoveEntryButton")
onready var entries_holder = get_node("Master/Split/EntriesBox/EntriesHolder")
onready var form = get_node("Master/Split/FormScroll/Form")
onready var status_label = get_node("StatusBar/CommitRow/StatusLabel")
onready var problems_button = get_node("StatusBar/CommitRow/ProblemsButton")
onready var modified_label = get_node("StatusBar/CommitRow/ModifiedLabel")
onready var close_button = get_node("StatusBar/CommitRow/CloseButton")
onready var close_dialog = get_node("CloseDialog")
onready var problems_dialog = get_node("ProblemsDialog")
onready var problems_list = get_node("ProblemsDialog/List")


#FUNCTION: The key a conversation's window is opened under
#Params: the resref
#Returns: the key, so two windows are never opened on one conversation
static func window_key(name: String) -> String:
	return "conversation:" + name


#FUNCTION: Open the window on a conversation
#Params: the node the app's windows live in, the session the file is held in (or
#	null to join or read it), and the resref
#Returns: the window's panel, or null when the scene is not in the build
#Notes: One window per conversation, raised when it is already open, whichever
#	door asked - the list, the module tree, or a place form's Open. The session is
#	handed to the content rather than read again, so the window edits the tree the
#	door is looking at.
static func open_conversation(host: Node, session, name: String) -> Control:
	if host == null or name == "":
		return null
	var window = WindowOpener.open_or_raise(host, SCENE, TITLE % name, window_key(name))
	if window == null:
		return null
	for content in window.get_children():
		if content.has_method("show_conversation"):
			content.show_conversation(name, session)
			return window
	return window


func _ready() -> void:
	_build_entries_table()
	_build_form()
	close_button.connect("pressed", self, "_on_close")
	rename_button.connect("pressed", self, "_on_rename")
	name_edit.connect("text_changed", self, "_on_name_typed")
	name_edit.connect("text_entered", self, "_on_name_entered")
	add_entry_button.connect("pressed", self, "_on_add_entry")
	remove_entry_button.connect("pressed", self, "_on_remove_entry")
	problems_button.connect("pressed", self, "_on_problems_pressed")
	problems_dialog.get_ok().text = "Close"
	close_dialog.get_ok().text = "Discard"
	close_dialog.get_cancel().text = "Stay"
	close_dialog.add_button("Keep changes", true, "keep")
	fit_dialogs()
	fit_status_bar()
	_size_window()
	_set_window_title(TITLE % "(no conversation)")


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and is_inside_tree():
		call_deferred("_fit_theme")


func _fit_theme() -> void:
	fit_dialogs()
	fit_status_bar()
	if entries_table != null:
		entries_table.refit()
	_fit_passages()


#FUNCTION: Show a conversation
#Params: the resref and the session its file is held in, when the door has one
#Notes: The door hands its session over, so the window edits the tree the door is
#	looking at rather than reading the file a second time. With none, the window
#	joins what another window holds or reads the file itself.
func show_conversation(name: String, held = null) -> void:
	# A second door on the window that is already open on this conversation raises
	# it: the entries this window holds are the author's typing, and reading the
	# record again would drop them.
	if name == resref and has_draft():
		return
	if held != null:
		session = held
	elif session == null:
		session = _session_for_file()
	resref = name
	_set_window_title(TITLE % name)
	draft = false
	if session == null:
		_clear_form()
		if not read_errors.empty():
			_show_errors(read_errors, "Not loaded: ", "Problems - not loaded")
		else:
			_set_status("No module open - open one from File > Open module...")
		return
	_join_session()
	name_edit.text = name
	_check_name()
	_refresh_from_tree()
	_set_status("Editing %s" % resref)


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


func _join_session() -> void:
	if not session.is_connected("conversations_changed", self, "_on_conversations_changed"):
		session.connect("conversations_changed", self, "_on_conversations_changed")
	if not session.is_connected("changed", self, "_on_session_changed"):
		session.connect("changed", self, "_on_session_changed")
	if not session.is_connected("modified_changed", self, "_on_modified_changed"):
		session.connect("modified_changed", self, "_on_modified_changed")
	set_meta(ItemSession.SESSION_META, session)
	ItemSession.hold(_host(), session)
	modified_label.visible = session.modified


#FUNCTION: Whether this window holds a change the tree has not been given
func has_draft() -> bool:
	return draft and session != null


#FUNCTION: Keep what the window holds
#Returns: the problems that stopped it, as a list; empty when the entries are in
#	the tree
#Notes: What this window does instead of saving. The whole list is written at
#	once through the session, so the record in the tree is never half an edit, and
#	the section's rules - a reply that names no entry, an entry a choice still
#	opens on - are the refusal rather than a check of this window's own.
func keep_draft() -> Array:
	if not has_draft():
		return []
	_take_entry()
	writing = true
	var out = session.set_entries(resref, working)
	writing = false
	if not out.ok:
		return out.errors
	draft = false
	_reload_working()
	return []


#FUNCTION: Go
#Notes: What the conversations window calls when it puts the file away. Nothing is
#	asked here: the window that owns the file has already asked about the work
#	being put away.
func close_now() -> void:
	draft = false
	var window = get_parent()
	if window != null:
		window.queue_free()


func confirm_close() -> bool:
	if not has_draft():
		return true
	close_dialog.window_title = "Close the conversation window"
	close_dialog.dialog_text = "This conversation has changes the module has not been given."
	close_dialog.popup_centered()
	fit_dialogs()
	return false


func _on_close() -> void:
	var window = get_parent()
	if window == null:
		return
	if window.has_method("request_close"):
		window.request_close()
	else:
		window.queue_free()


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


# ============================================================
# The table and the form, made in code
# ============================================================

func _build_entries_table() -> void:
	entries_table = PlaceTable.new()
	entries_table.size_flags_horizontal = SIZE_EXPAND_FILL
	entries_table.size_flags_vertical = SIZE_EXPAND_FILL
	entries_holder.add_child(entries_table)
	entries_table.configure(["Entry", "What it says"], NO_ENTRIES_TEXT, 120, 0.55)
	entries_table.connect("row_selected", self, "_on_entry_selected")
	entries_table.connect("row_activated", self, "_on_entry_activated")


func _build_form() -> void:
	id_value = _value_row("Entry id",
		"The conversation's own id for this entry - the name the game gives it")
	var actions_header = HBoxContainer.new()
	var actions_label = Label.new()
	actions_label.text = "Actions"
	actions_label.size_flags_horizontal = SIZE_EXPAND_FILL
	actions_header.add_child(actions_label)
	action_count = Label.new()
	actions_header.add_child(action_count)
	var add_action = Button.new()
	add_action.text = "Add action"
	add_action.hint_tooltip = "Adds an action to run when the player hears this entry"
	add_action.connect("pressed", self, "_on_add_action")
	actions_header.add_child(add_action)
	form.add_child(actions_header)
	action_box = VBoxContainer.new()
	form.add_child(action_box)
	text_edit = _passage_row(form, "Text", "What the player hears")
	var replies_header = HBoxContainer.new()
	var replies_label = Label.new()
	replies_label.text = "Replies"
	replies_label.size_flags_horizontal = SIZE_EXPAND_FILL
	replies_header.add_child(replies_label)
	reply_count = Label.new()
	replies_header.add_child(reply_count)
	var add_reply = Button.new()
	add_reply.text = "Add reply"
	add_reply.connect("pressed", self, "_on_add_reply")
	replies_header.add_child(add_reply)
	form.add_child(replies_header)
	reply_box = VBoxContainer.new()
	form.add_child(reply_box)


# A hint is drawn for the control the pointer is over, and a Label lets the
# pointer through unless it is told to take it, so a label that carries one takes
# it - as the place form's rows and the creature editor's fight rows do. Without
# that, every hint on this form, the name the game gives the entry included, is
# written for nobody.
func _value_row(text: String, hint: String) -> Label:
	var label = Label.new()
	label.autowrap = true
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	label.hint_tooltip = hint
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	_field_row(form, text, hint, label)
	return label


# One row of the form: the field's name in its own column, and the control beside
# it. The column is what lets a row be read down rather than across, so a block
# under the form - an action's own two rows - is passed its own box and the rows
# line up with the form's.
func _field_row(parent: VBoxContainer, text: String, hint: String, control: Control) -> HBoxContainer:
	var line = HBoxContainer.new()
	var label = Label.new()
	label.text = text
	label.rect_min_size = Vector2(FIELD_WIDTH, 0)
	label.hint_tooltip = hint
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	label.valign = Label.VALIGN_TOP
	line.add_child(label)
	control.size_flags_horizontal = SIZE_EXPAND_FILL
	line.add_child(control)
	parent.add_child(line)
	return line


func _passage_row(parent: VBoxContainer, text: String, hint: String) -> TextEdit:
	var edit = TextEdit.new()
	edit.wrap_enabled = true
	edit.size_flags_horizontal = SIZE_EXPAND_FILL
	edit.connect("text_changed", self, "_on_changed")
	_field_row(parent, text, hint, edit)
	edit.rect_min_size = Vector2(0, PassageBox.height(edit))
	return edit


# The passage boxes measure their lines in the font they are drawn with, which a
# theme change swaps underneath them; the text is put in again so the boxes
# measure it in the new font (PassageBox says why).
func _fit_passages() -> void:
	var boxes = [text_edit]
	for entry in action_rows:
		boxes.append(entry["params"])
	for edit in boxes:
		if edit == null or not is_instance_valid(edit):
			continue
		PassageBox.remeasure(edit)


# ============================================================
# The entries table
# ============================================================

func _entry_rows() -> Array:
	var rows = []
	for i in range(working.size()):
		var entry = working[i]
		rows.append({
			"index": i,
			"name": str(entry.get("id", "")),
			"contents": _entry_words(entry),
			"tooltip": str(entry.get("text", "")),
		})
	return rows


func _entry_words(entry: Dictionary) -> String:
	var options = entry.get("options")
	var replies = options.size() if typeof(options) == TYPE_ARRAY else 0
	var words = Conversations.opening_line(entry, 48)
	return "%d %s - %s" % [replies, "reply" if replies == 1 else "replies", words]


func _show_entries(select_index := -1) -> void:
	entries_table.show_rows(_entry_rows(), select_index)
	entry_count.text = "%d %s" % [working.size(),
		"entry" if working.size() == 1 else "entries"]
	remove_entry_button.disabled = working.empty()


func _on_entry_selected(index: int) -> void:
	if index < 0:
		return
	_take_entry()
	_update_row(selected)
	_fill_entry(index)


func _on_entry_activated(index: int) -> void:
	if index >= 0:
		_fill_entry(index)


# A row says what the entry says while it is being typed, without a fill that
# would move the pick off it.
func _update_row(index: int) -> void:
	if index < 0 or index >= working.size():
		return
	var entry = working[index]
	entries_table.set_row_texts(index, str(entry.get("id", "")), _entry_words(entry))


func _on_add_entry() -> void:
	_take_entry()
	var id = _next_entry_id()
	working.append({"id": id, "text": "",
		"options": [{"label": ENTRY_ADDED_REPLY}]})
	_touch()
	_show_entries(working.size() - 1)
	_fill_entry(working.size() - 1)


func _on_remove_entry() -> void:
	if working.empty():
		return
	_take_entry()
	var gone = str(working[selected].get("id", ""))
	working.remove(selected)
	# A reply that led to it goes with it; a choice still opening on it is the
	# document's news, and the keep refuses rather than leaving a reply leading
	# nowhere.
	for entry in working:
		var kept = []
		var options = entry.get("options")
		for option in options if typeof(options) == TYPE_ARRAY else []:
			if typeof(option) != TYPE_DICTIONARY or str(option.get("goto", "")) != gone:
				kept.append(option)
		entry["options"] = kept
	_touch()
	selected = int(clamp(selected, 0, working.size() - 1))
	_show_entries(selected)
	_fill_entry(selected)


# The next id this conversation may give out: the document's own mint, told what
# this window's draft already holds - ids the draft carries but the document does
# not have yet.
func _next_entry_id() -> String:
	var taken = []
	for entry in working:
		taken.append(str(entry.get("id", "")))
	return session.conversations_api.next_entry_id(session.doc, resref, taken)


# ============================================================
# The entry form
# ============================================================

func _fill_entry(index: int) -> void:
	if index < 0 or index >= working.size():
		_clear_form()
		return
	selected = index
	var entry = working[index]
	id_value.text = str(entry.get("id", ""))
	# The id is the conversation's own and is written here as the replies write it,
	#	scoped by the talk they are read in; the name the game gives the entry - the
	#	two together, which is what a space of the module is called - is said in the
	#	row's hint rather than spelled a second time beside it.
	id_value.hint_tooltip = "The game addresses this entry as '"
	id_value.hint_tooltip += Conversations.entry_space_name(resref, id_value.text) + "'"
	text_edit.text = str(entry.get("text", ""))
	# The replies first: an action's mark is the rule read against the entry as it
	# stands, and the replies are part of what the rule reads.
	_clear_replies()
	var options = entry.get("options")
	for option in options if typeof(options) == TYPE_ARRAY else []:
		if typeof(option) != TYPE_DICTIONARY:
			continue
		_add_reply_row(str(option.get("label", "")), str(option.get("goto", "")), option)
	_update_reply_count()
	_fill_actions(entry)


func _clear_form() -> void:
	if id_value == null:
		return
	id_value.text = ""
	_clear_actions()
	text_edit.text = ""
	_clear_replies()
	_update_reply_count()


# The action rows, one per action the entry states, in the order they run.
func _fill_actions(entry: Dictionary) -> void:
	_clear_actions()
	for action in Actions.list_of(entry):
		_add_action_row(str(action.get("action", "")), action.get("action_params"), action)
	_update_action_count()


func _clear_actions() -> void:
	action_rows = []
	if action_box == null:
		return
	for child in action_box.get_children():
		action_box.remove_child(child)
		child.queue_free()


# One action row: what runs, what it is given and what it asks before it runs, in a
# block of its own because the parameters are a list and a list is a box of lines.
# The mark beside the picker is what the action's own rule says about the entry as
# it stands, and the Remove button takes the row out.
#	`held` is the action this row was filled from, which the row keeps so that a key
# it draws no field for goes back as it came (_take_entry). A row the author adds
# holds nothing.
func _add_action_row(action: String, params, held = {}) -> Dictionary:
	var block = VBoxContainer.new()
	action_box.add_child(block)
	var picker = OptionButton.new()
	picker.clip_text = true
	var mark = Label.new()
	mark.visible = false
	var line = HBoxContainer.new()
	line.add_child(picker)
	line.add_child(mark)
	var remove = Button.new()
	remove.text = "Remove"
	remove.hint_tooltip = "Takes this action out of the entry"
	line.add_child(remove)
	_field_row(block, "Action", "What runs when the player hears this entry", line)
	var edit = _passage_row(block, "Parameters", "What the action is given, one to a line")
	edit.text = PoolStringArray(_texts(params)).join("\n")
	var condition = ConditionField.new(ConditionField.condition_of(held), FIELD_WIDTH,
		"Condition", "What the action asks of the play-through before it runs")
	condition.connect("changed", self, "_on_changed")
	block.add_child(condition)
	var kept = held.duplicate(true) if typeof(held) == TYPE_DICTIONARY else {}
	var entry = {"action": picker, "params": edit, "mark": mark, "condition": condition,
		"line": block, "held": kept}
	action_rows.append(entry)
	_fill_action_picker(picker, action)
	picker.connect("item_selected", self, "_on_action_picked", [entry])
	remove.connect("pressed", self, "_on_remove_action", [entry])
	_show_action_mark(entry)
	return entry


# The actions are picked rather than typed, and an entry naming one the list does
# not carry keeps it, appended after the list rather than rewritten (place_form's
# rule for a space).
func _fill_action_picker(picker: OptionButton, action: String) -> void:
	picker.clear()
	picker.add_item(NO_ACTION_TEXT)
	picker.set_item_metadata(0, "")
	var chosen = 0
	for known in Actions.ACTIONS:
		picker.add_item(str(known))
		picker.set_item_metadata(picker.get_item_count() - 1, str(known))
		if str(known) == action:
			chosen = picker.get_item_count() - 1
	if action != "" and chosen == 0:
		picker.add_item(action)
		picker.set_item_metadata(picker.get_item_count() - 1, action)
		chosen = picker.get_item_count() - 1
	picker.select(chosen)


# What the action's own rule says about the entry as it stands, marked beside the
# picker: the document refuses the same thing when the window is kept, so the mark
# is early news rather than the rule. A row saying no action is not marked - the
# row is not an action, and pressing Add action and moving on is not a refusal
# (place_form's rule for a choice).
func _show_action_mark(entry: Dictionary) -> void:
	var mark = entry["mark"]
	var action = _action_of(entry)
	if action == "":
		mark.text = ""
		mark.visible = false
		return
	var errors = Actions.errors(action, _lines_of(entry["params"]),
		_read_replies(), "entry")
	mark.text = "" if errors.empty() else str(errors[0])
	mark.visible = not errors.empty()


# What one action row's picker says: the verb it picked, or "" where it says no
# action at all.
func _action_of(entry: Dictionary) -> String:
	var picker = entry["action"]
	if picker == null or picker.selected < 0:
		return ""
	return str(picker.get_item_metadata(picker.selected))


func _update_action_count() -> void:
	if action_count != null:
		action_count.text = "%d %s" % [action_rows.size(),
			"action" if action_rows.size() == 1 else "actions"]


# The reply rows: what they say, where they lead, whether they lead anywhere at all
# and what they ask before they are offered. The destination's metadata is an entry
# id, "" for the end of the talk, and the id the option already named when the entry
# holds a destination the draft no longer does - kept and marked rather than
# rewritten.
func _clear_replies() -> void:
	reply_rows = []
	for child in reply_box.get_children():
		reply_box.remove_child(child)
		child.queue_free()


# One reply row: what they may say, where it leads, and the condition it is offered
# under. A block of its own rather than one line, for the same reason a choice row
# is (place_form): what the reply asks stands under it, and the rows of a list are
# read down rather than across. The condition is set in under the words, where the
# reply's own line begins, so the list reads as its own column.
#	`held` is the option this row was filled from, which the row keeps so that a key
# it draws no field for goes back as it came (_read_replies). A row the author adds
# holds nothing.
func _add_reply_row(label: String, goto: String, held = {}) -> void:
	var block = VBoxContainer.new()
	reply_box.add_child(block)
	var line = HBoxContainer.new()
	block.add_child(line)
	var edit = LineEdit.new()
	edit.text = label
	edit.placeholder_text = "What they may say"
	edit.size_flags_horizontal = SIZE_EXPAND_FILL
	edit.connect("text_changed", self, "_on_changed")
	line.add_child(edit)
	var picker = OptionButton.new()
	picker.clip_text = true
	picker.rect_min_size = Vector2(DESTINATION_WIDTH, 0)
	picker.connect("item_selected", self, "_on_changed")
	_fill_destinations(picker, goto)
	line.add_child(picker)
	var remove = Button.new()
	remove.text = "Remove"
	remove.hint_tooltip = "Take this reply out of the entry"
	line.add_child(remove)
	var kept = held.duplicate(true) if typeof(held) == TYPE_DICTIONARY else {}
	var condition = ConditionField.new(ConditionField.condition_of(kept), 0.0, "",
		"What the reply asks of the play-through before it is offered")
	condition.connect("changed", self, "_on_changed")
	block.add_child(condition)
	var row = {"label": edit, "destination": picker, "condition": condition,
		"line": block, "held": kept}
	reply_rows.append(row)
	remove.connect("pressed", self, "_on_remove_reply", [row])


func _fill_destinations(picker: OptionButton, goto: String) -> void:
	picker.clear()
	picker.add_item(ENDS_TALK_TEXT)
	picker.set_item_metadata(0, "")
	var chosen = 0
	for entry in working:
		var id = str(entry.get("id", ""))
		picker.add_item("%s - %s" % [id, Conversations.opening_line(entry, 36)])
		picker.set_item_metadata(picker.get_item_count() - 1, id)
		if id != "" and id == goto:
			chosen = picker.get_item_count() - 1
	# A reply may also name a space of the module, which ends the talk there and
	#	takes the play to it - the reply whose words say the player goes along with
	#	somebody (ModuleSchemas.md §3). The places come after the entries, named
	#	by their own ids.
	if session != null:
		for id in session.conversations_api.space_ids_of(session.doc):
			if str(id) == "":
				continue
			picker.add_item(str(id))
			picker.set_item_metadata(picker.get_item_count() - 1, str(id))
			if str(id) == goto:
				chosen = picker.get_item_count() - 1
	if goto != "" and chosen == 0:
		picker.add_item(goto)
		picker.set_item_metadata(picker.get_item_count() - 1, goto)
		chosen = picker.get_item_count() - 1
	picker.select(chosen)


# The replies as the entry holds them: a row with no words is left out, the way
# the place form leaves out a choice with no label, and a destination of nothing is
# the end of the talk rather than a goto that leads nowhere. What else the option
# held rides through as it came, and what the reply asks is written from its own
# row - last, which is the order the converter writes a condition in.
func _read_replies() -> Array:
	var options = []
	for row in reply_rows:
		var label = str(row["label"].text).strip_edges()
		if label == "":
			continue
		var option = row["held"].duplicate(true)
		option["label"] = label
		option.erase("goto")
		option.erase("requires")
		var picker = row["destination"]
		var goto = ""
		if picker.selected >= 0:
			goto = str(picker.get_item_metadata(picker.selected))
		if goto != "":
			option["goto"] = goto
		ConditionField.set_condition(option, row["condition"].value())
		options.append(option)
	return options


func _update_reply_count() -> void:
	if reply_count != null:
		reply_count.text = "%d %s" % [reply_rows.size(),
			"reply" if reply_rows.size() == 1 else "replies"]


func _on_add_reply() -> void:
	if working.empty():
		return
	_add_reply_row("", "")
	_update_reply_count()
	_touch()


func _on_remove_reply(row: Dictionary) -> void:
	reply_rows.erase(row)
	reply_box.remove_child(row["line"])
	row["line"].queue_free()
	_update_reply_count()
	_touch()


# What the form now says, put into the entry it was filled from: the writes are
# the window's, so nothing is written to the tree until keep_draft.
func _take_entry() -> void:
	if working.empty() or selected < 0 or selected >= working.size():
		return
	var entry = working[selected]
	entry["text"] = text_edit.text
	var actions = []
	for row in action_rows:
		var verb = _action_of(row)
		if verb == "":
			continue
		# The rest of the action goes back as it came: a key the form draws no field
		# for is not this form's to drop. What the action asks is written from its own
		# row, and left out of the record where it asks nothing.
		var action = row["held"].duplicate(true)
		action["action"] = verb
		action["action_params"] = _lines_of(row["params"])
		ConditionField.set_condition(action, row["condition"].value())
		actions.append(action)
	# An entry stating no action states none at all, and states it one way: never
	# the singular spelling. A line that does nothing but say its words is the
	# game's ShowText, so the key is left out rather than written empty - the file
	# says nothing where nothing happens, and a row saying ShowText would read as an
	# effect of the line rather than as the showing that happens anyway.
	entry.erase("action")
	entry.erase("action_params")
	entry.erase("actions")
	if not actions.empty():
		entry["actions"] = actions
	entry["options"] = _read_replies()


func _on_action_picked(_index: int, row: Dictionary) -> void:
	_show_action_mark(row)
	_on_changed()


func _on_add_action() -> void:
	if working.empty():
		return
	_add_action_row("", [], {})
	_update_action_count()
	_on_changed()


func _on_remove_action(row: Dictionary) -> void:
	action_rows.erase(row)
	action_box.remove_child(row["line"])
	row["line"].queue_free()
	_update_action_count()
	_on_changed()


func _on_changed(_value = null) -> void:
	_touch()


# The window holds a change now, and the file does: the session's modified mark is
# what the other windows and the File menu read.
func _touch() -> void:
	if session == null:
		return
	draft = true
	session.set_modified(true)


# ============================================================
# The tree moving under the window
# ============================================================

func _on_conversations_changed(id: String) -> void:
	if writing or renaming or session == null:
		return
	# A rename of this record leaves the window holding a name nothing answers to;
	# the list that renamed it has already kept every window's typing, so the
	# window goes rather than editing a record no longer there.
	if not Conversations.holds(session.doc, resref):
		close_now()
		return
	if id != "" and id != resref:
		return
	_refresh_from_tree()


# A save or reload in another window replaces the whole tree; this window reads
# the record again from it rather than trusting what it held.
func _on_session_changed(id: String) -> void:
	if writing or renaming or id != "":
		return
	_refresh_from_tree()


func _on_modified_changed(mark: bool) -> void:
	modified_label.visible = mark


func _refresh_from_tree() -> void:
	if session == null or not is_instance_valid(entries_table):
		return
	if not Conversations.holds(session.doc, resref):
		close_now()
		return
	draft = false
	_reload_working()


func _reload_working() -> void:
	working = Conversations.entries(session.doc, resref).duplicate(true)
	selected = int(clamp(selected, 0, working.size() - 1))
	if working.empty():
		_show_entries()
		_clear_form()
		return
	_show_entries(selected)
	_fill_entry(selected)


# ============================================================
# Renaming
# ============================================================

func _on_name_typed(_value = null) -> void:
	_check_name()


func _on_name_entered(_value = null) -> void:
	_on_rename()


func _check_name() -> void:
	var typed = str(name_edit.text).strip_edges()
	var problem = ""
	if typed == "":
		problem = "name: missing or empty"
	elif typed != resref and Ids.held(typed, Conversations.resrefs(session.doc) if session != null else [],
			resref):
		problem = "name: '%s' is already used by another conversation" % typed
	name_mark.text = problem
	name_mark.visible = problem != ""
	rename_button.disabled = problem != "" or typed == resref


# The rename follows every reference to the conversation - a choice that offers it
# and a person that carries it - so the window reads the renamed record back from
# the tree. The entries are read back with it, their ids and their replies' gotos
# being what they were.
func _on_rename() -> void:
	if session == null or resref == "":
		return
	var typed = str(name_edit.text).strip_edges()
	_check_name()
	if typed == resref:
		return
	if name_mark.visible:
		_show_errors([name_mark.text])
		return
	var refused = keep_draft()
	if not refused.empty():
		_show_errors(refused)
		return
	renaming = true
	var out = session.rename_conversation(resref, typed)
	renaming = false
	if not out.ok:
		_show_errors(out.errors)
		_check_name()
		return
	selected = int(clamp(selected, 0, working.size() - 1))
	resref = typed
	set_meta(WindowOpener.KEY_META, window_key(resref))
	_set_window_title(TITLE % resref)
	_refresh_from_tree()
	_set_status("Renamed to %s - File > Save writes it" % resref)


# ============================================================
# The window
# ============================================================

func _host() -> Node:
	var window = get_parent()
	if not (window is Control):
		return null
	return window.get_parent()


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
	var room = Vector2(host.rect_size.x, host.rect_size.y)
	var share = Vector2(window.anchor_right - window.anchor_left,
		window.anchor_bottom - window.anchor_top)
	var fits = room - Vector2(window.anchor_left, window.anchor_top) * room - FRAME_ALLOWANCE
	var wanted = OPEN_SIZE * UiScale.scale
	window.margin_right = min(wanted.x, fits.x) - share.x * room.x
	window.margin_bottom = min(wanted.y, fits.y) - share.y * room.y


func fit_status_bar() -> void:
	var height = close_button.get_combined_minimum_size().y
	var bar = get_node("StatusBar")
	bar.margin_top = bar.margin_bottom - (height + STATUS_BAR_MARGIN * 2.0)
	get_node("Master").margin_bottom = bar.margin_top - STATUS_BAR_GAP


func fit_dialogs() -> void:
	DialogLayout.fit_all(self)


func _spelling(path: String) -> String:
	return UserPath.display(Workspace.display(path))


func _plural(count: int, noun: String) -> String:
	return "%d %s" % [count, noun if count == 1 else noun + "s"]


func _set_status(text: String) -> void:
	_write_status(text)
	_clear_problems()


func _show_errors(errors: Array, prefix := "Not saved: ", title := "Problems - not saved") -> void:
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


func _write_status(text: String) -> void:
	status_label.text = text
	status_label.hint_tooltip = text


func _texts(values) -> Array:
	var out = []
	if typeof(values) != TYPE_ARRAY:
		return out
	for value in values:
		out.append(str(value))
	return out


# The parameters as a list of strings: the box holds one to a line, and a blank
# line at the end is the newline that ends the last one rather than a parameter
# (place_form._lines_of).
func _lines_of(edit) -> Array:
	var lines = []
	if edit != null:
		for text in edit.text.split("\n"):
			lines.append(str(text))
	while not lines.empty() and lines[lines.size() - 1] == "":
		lines.pop_back()
	return lines
