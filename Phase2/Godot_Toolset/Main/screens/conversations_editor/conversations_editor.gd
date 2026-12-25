#CONVERSATIONS EDITOR:
#	The window that lists the conversations a module defines (ModuleSchemas.md
#	§3) - one row per conversation, by the resref a choice and a person spell and
#	an entry's played name is built from, with what it holds - and the door to each
#	one's own window.
#	The module tree's Conversations section opens this list, and a row here opens
#	the conversation (conversation_editor.gd) by double-click or by Edit, which is
#	the one place its entries and replies are typed. Add makes a record that is
#	playable at once - one entry with one way out - so a name the author is trying
#	out can be renamed or removed without leaving a dialogue that cannot be left,
#	and Rename moves every reference with the name: the choices that offer it, the
#	people that carry it and the entries' own ids.
#	The list is the file as it stands in memory, shared with every other window on
#	the file through the session (ItemSession): a rename, an add or an entry typed
#	in a conversation window shows here before it is written, and the same tree is
#	what Save writes. A removal is refused while a talk choice, a person or another
#	conversation's reply still names the record, in the section's own words.
#	This window owns the conversations section as the creatures window owns its
#	own: Save gates on that section's rules, writes it, and reports a fault
#	elsewhere in the document on the bar after the write rather than refusing it
#	(ModuleEditor.md §8 q12). Before it writes it asks every open window for what
#	it holds, so a conversation still being typed is in the tree the file is
#	written from; closing with edits asks whether to save, discard or stay, and
#	puts the conversation windows this list opened away when it goes.
#	With no module open the list says so and Save refuses; the file itself is the
#	app's File menu's to open, so this window carries no path field.

extends Control

const ItemSession = preload("res://middleware/items/ItemSession.gd")
const Conversations = preload("res://middleware/module/Conversations.gd")
const Ids = preload("res://middleware/module/Ids.gd")
const JsonPreview = preload("res://screens/wizards/item_creation/json_preview.tscn")
const UserPath = preload("res://user_interface/user_path.gd")
const WindowOpener = preload("res://user_interface/window_opener.gd")
const DialogLayout = preload("res://user_interface/dialog_layout.gd")
const ConversationEditor = preload("res://screens/conversations_editor/conversation_editor.gd")

const NO_MODULE_TEXT := "No module open - open one from File > Open module..."
const OPEN_SIZE := Vector2(660, 540)
const MIN_SIZE := Vector2(430, 320)
const FRAME_ALLOWANCE := Vector2(30, 40)
const STATUS_BAR_MARGIN := 3.0
const STATUS_BAR_GAP := 6.0

# The document this window edits, shared with the other windows for the file.
var session = ItemSession.new()
# What the last refusal was about, so the list the button opens can be shown
# again without the status line being read to find out.
var problems = []
var problems_title := "Problems"
# Set while this window is the one writing the tree.
var writing = false
# The preview window this editor opened, and the view inside it.
var json_window = null
var json_preview = null

onready var list = get_node("Master/ConversationsList")
onready var view_json_button = get_node("Master/ConversationsHeader/ViewJSONButton")
onready var close_dialog = get_node("CloseDialog")
onready var rename_dialog = get_node("RenameDialog")
onready var rename_edit = get_node("RenameDialog/Fields/NameRow/NameEdit")
onready var rename_mark = get_node("RenameDialog/Fields/NameMark")
onready var status_label = get_node("StatusBar/CommitRow/StatusLabel")
onready var problems_button = get_node("StatusBar/CommitRow/ProblemsButton")
onready var modified_label = get_node("StatusBar/CommitRow/ModifiedLabel")
onready var close_button = get_node("StatusBar/CommitRow/CloseButton")
onready var problems_dialog = get_node("ProblemsDialog")
onready var problems_list = get_node("ProblemsDialog/List")

# The resref the rename field was opened on.
var renaming := ""


func _ready() -> void:
	_join_session()
	close_button.connect("pressed", self, "_on_close")
	view_json_button.connect("pressed", self, "_on_view_json")
	problems_button.connect("pressed", self, "_on_problems_pressed")
	problems_dialog.get_ok().text = "Close"
	close_dialog.get_ok().text = "Discard"
	close_dialog.get_cancel().text = "Stay"
	close_dialog.add_button("Save and close", true, "save")
	rename_dialog.get_ok().text = "Rename"
	rename_dialog.get_cancel().text = "Cancel"
	rename_edit.connect("text_changed", self, "_on_rename_typed")
	rename_edit.connect("text_entered", self, "_on_rename_entered")
	list.connect("row_selected", self, "_on_row_selected")
	list.connect("row_activated", self, "_on_row_activated")
	list.connect("edit_requested", self, "_on_edit")
	list.connect("add_requested", self, "_on_add")
	list.connect("rename_requested", self, "_on_rename")
	list.connect("remove_requested", self, "_on_remove")
	fit_dialogs()
	fit_status_bar()
	_size_window()
	_set_window_title("Conversations")
	_open_current()


#FUNCTION: The file this window works on
#Notes: A window for this file may already be holding its tree, and reading the
#	file over it would drop what that window has not written. So this window joins
#	the session it finds and keeps its own; only a file no window holds is read
#	here.
func _open_current() -> void:
	if CurrentModule.path == "":
		_show_no_module()
		return
	var held = ItemSession.find(_host(), CurrentModule.path)
	if held != null:
		session = held
		_join_session()
		_show_document()
		_set_status("Loaded %d conversation(s) from %s"
			% [session.conversations().size(), _spelling(session.path)])
		return
	_load_module(CurrentModule.path)


func _join_session() -> void:
	if not session.is_connected("modified_changed", self, "_on_modified_changed"):
		session.connect("modified_changed", self, "_on_modified_changed")
	if not session.is_connected("conversations_changed", self, "_on_conversation_changed"):
		session.connect("conversations_changed", self, "_on_conversation_changed")
	if not session.is_connected("changed", self, "_on_session_changed"):
		session.connect("changed", self, "_on_session_changed")
	set_meta(ItemSession.SESSION_META, session)
	ItemSession.hold(_host(), session)
	modified_label.visible = session.modified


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


func _set_window_title(text: String) -> void:
	var window = get_parent()
	if window != null and window.has_method("set_window_title"):
		window.set_window_title(text)


func _host() -> Node:
	var window = get_parent()
	if not (window is Control):
		return null
	return window.get_parent()


func _on_close() -> void:
	var window = get_parent()
	if window == null:
		return
	if window.has_method("request_close"):
		window.request_close()
	else:
		window.queue_free()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(json_window):
		json_window.queue_free()
	if what == NOTIFICATION_THEME_CHANGED and is_inside_tree():
		call_deferred("_fit_theme")


func _fit_theme() -> void:
	fit_dialogs()
	fit_status_bar()
	list.refit()


#FUNCTION: Close guard
#Notes: With edits held in memory, closing would throw them away unseen, so the
#	editor refuses and puts up the question instead. A conversation window holding
#	entries the tree has not been given is the author's too.
func confirm_close() -> bool:
	if not _has_unsaved():
		return true
	close_dialog.popup_centered()
	return false


func _has_unsaved() -> bool:
	if session.modified:
		return true
	for window in _talk_windows():
		if window.has_method("has_draft") and window.has_draft():
			return true
	return false


func _talk_windows() -> Array:
	return WindowOpener.all_scenes(_host(), ConversationEditor.SCENE)


func _on_close_discard() -> void:
	_free_window()


func _on_close_action(action: String) -> void:
	if action != "save":
		return
	if _on_save():
		_free_window()
	else:
		close_dialog.hide()


func _free_window() -> void:
	for window in _talk_windows():
		if window.has_method("close_now"):
			window.close_now()
	var window = get_parent()
	if window != null:
		window.queue_free()


func _mark_modified() -> void:
	session.set_modified(true)


func _on_modified_changed(mark: bool) -> void:
	modified_label.visible = mark


#FUNCTION: The tree moved under the list
#Notes: A conversation added, renamed, removed or typed in another window is this
#	list's news. The row keeps its place by the resref, since a rename is the same
#	record under a new name.
func _on_conversation_changed(id: String) -> void:
	if writing:
		return
	var keep = _selected_resref()
	if id != "":
		keep = id
	_show_document(keep)
	if id != "":
		_set_status("%s was changed in another window" % id)


# A save or reload in another window replaces the whole tree; every row is read
# again from it rather than trusted.
func _on_session_changed(id: String) -> void:
	if writing or id != "":
		return
	_show_document(_selected_resref())


# ============================================================
# The rows
# ============================================================

func _show_document(select_resref := "") -> void:
	list.show_conversations(_rows(), _index_of(select_resref))
	list.actions_enabled(_selected_resref() != "")


func _rows() -> Array:
	var rows = []
	var definitions = session.conversations()
	for i in range(definitions.size()):
		var definition = definitions[i]
		if typeof(definition) != TYPE_DICTIONARY:
			continue
		var id = str(definition.get("id", ""))
		rows.append({
			"index": i,
			"name": id,
			"contents": _contents(definition),
			"tooltip": _tooltip(definition),
		})
	return rows


func _contents(definition: Dictionary) -> String:
	var entries = definition.get("entries")
	var count = entries.size() if typeof(entries) == TYPE_ARRAY else 0
	if count == 0:
		return "no entries - it opens on nothing"
	var first = Conversations.first_entry(session.doc, str(definition.get("id", "")))
	return "%d %s - %s" % [count, "entry" if count == 1 else "entries",
		Conversations.opening_line(first, 48)]


func _tooltip(definition: Dictionary) -> String:
	var first = Conversations.first_entry(session.doc, str(definition.get("id", "")))
	return str(first.get("text", ""))


func _index_of(resref: String) -> int:
	if resref == "":
		return -1
	var definitions = session.conversations()
	for i in range(definitions.size()):
		if typeof(definitions[i]) == TYPE_DICTIONARY \
				and str(definitions[i].get("id", "")) == resref:
			return i
	return -1


func _selected_resref() -> String:
	var index = list.selected_index()
	var definitions = session.conversations()
	if index < 0 or index >= definitions.size():
		return ""
	if typeof(definitions[index]) != TYPE_DICTIONARY:
		return ""
	return str(definitions[index].get("id", ""))


func _on_row_selected(index: int) -> void:
	list.actions_enabled(index >= 0)
	if index < 0:
		return
	var id = _selected_resref()
	if id != "":
		_set_status("%s - double-click it, or press Edit, to open it" % id)


func _on_row_activated(index: int) -> void:
	if index >= 0:
		_open_conversation(_selected_resref())


# ============================================================
# What the buttons do
# ============================================================

func _open_conversation(resref: String) -> void:
	if resref == "":
		return
	ConversationEditor.open_conversation(_host(), session, resref)


func _on_edit() -> void:
	var id = _selected_resref()
	if id == "":
		_set_status("Select a conversation to open it")
		return
	_open_conversation(id)


func _on_add() -> void:
	if session.path == "":
		_set_status(NO_MODULE_TEXT)
		return
	var id = Ids.fresh(session.doc, "conversation")
	writing = true
	var out = session.add_conversation(id)
	writing = false
	if not out.ok:
		_show_errors(out.errors)
		return
	_mark_modified()
	_show_document(id)
	_set_status("Added %s - it opens in its own window" % id)
	_open_conversation(id)


func _on_remove() -> void:
	var id = _selected_resref()
	if id == "":
		return
	writing = true
	var out = session.remove_conversation(id)
	writing = false
	if not out.ok:
		_show_errors(out.errors, "Not removed: ", "Problems - not removed")
		return
	_show_document()
	_mark_modified()
	_set_status("Removed %s - File > Save writes it" % id)


# ============================================================
# Renaming
# ============================================================

# The rename is the section's write, not this window's: the document rewrites
# every reference and refuses a name already taken, so the field marks the name
# it can see taken and the document has the last word either way.
func _on_rename() -> void:
	var id = _selected_resref()
	if id == "":
		_set_status("Select a conversation to rename")
		return
	renaming = id
	rename_edit.text = id
	_check_rename()
	rename_dialog.window_title = "Rename %s" % id
	rename_dialog.popup_centered(Vector2(480, 210) * UiScale.scale)
	fit_dialogs()
	rename_edit.grab_focus()
	rename_edit.caret_position = rename_edit.text.length()


func _on_rename_typed(_value = null) -> void:
	_check_rename()


func _on_rename_entered(_value = null) -> void:
	if rename_dialog.get_ok().disabled:
		return
	_confirm_rename()


func _check_rename() -> void:
	var typed = str(rename_edit.text).strip_edges()
	var problem = ""
	if typed == "":
		problem = "name: missing or empty"
	elif typed != renaming and Ids.held(typed, Conversations.resrefs(session.doc), renaming):
		problem = "name: '%s' is already used by another conversation" % typed
	rename_mark.text = problem
	rename_mark.visible = problem != ""
	rename_dialog.get_ok().disabled = problem != "" or typed == renaming


func _confirm_rename() -> void:
	var from = renaming
	var to = str(rename_edit.text).strip_edges()
	if from == "" or to == "":
		return
	if to == from:
		rename_dialog.hide()
		return
	_check_rename()
	if rename_mark.visible:
		return
	# A rename moves the tree every window is looking at, so what they hold is kept
	# into it first; a refusal leaves them where they are to be fixed.
	var kept = ItemSession.merge_open_windows(_host())
	if not kept.empty():
		_show_errors(kept)
		return
	rename_dialog.hide()
	writing = true
	var out = session.rename_conversation(from, to)
	writing = false
	if not out.ok:
		_show_errors(out.errors, "Not renamed: ", "Problems - not renamed")
		return
	_show_document(to)
	_mark_modified()
	_set_status("Renamed %s to %s - File > Save writes it" % [from, to])


# ============================================================
# Saving and the status line
# ============================================================

func _load_module(path: String, select_resref := "") -> void:
	var shown = _spelling(path)
	writing = true
	var read = session.open(path)
	writing = false
	if not read:
		session.set_modified(false)
		list.show_unreadable()
		_show_errors(session.errors, "Not loaded: ", "Problems - not loaded")
		return
	session.set_modified(false)
	ItemSession.hold(_host(), session)
	modified_label.visible = session.modified
	_show_document(select_resref)
	_set_status("Loaded %d conversation(s) from %s"
		% [session.conversations().size(), shown])


func _show_no_module() -> void:
	writing = true
	session.clear()
	writing = false
	ItemSession.hold(_host(), session)
	list.show_nothing_said(NO_MODULE_TEXT)
	_set_status(NO_MODULE_TEXT)
	modified_label.visible = session.modified


func _on_save() -> bool:
	var shown = _spelling(session.path)
	if session.path == "":
		_show_errors(["no module is open - open one from File > Open module..."])
		return false
	# Every open window's typing is in the tree before the save writes it.
	var kept = ItemSession.merge_open_windows(_host())
	if not kept.empty():
		_show_errors(kept)
		return false
	var id = _selected_resref()
	var saved = session.save_conversations()
	if not saved.ok:
		_show_errors(saved.errors)
		return false
	_load_module(session.path, id)
	var note = " (merged with another writer)" if saved.merged else ""
	var rest = saved.get("problems", [])
	if rest.empty():
		_set_status("Saved %s - %d conversation(s)%s"
			% [shown, session.conversations().size(), note])
	else:
		_set_status("Saved %s - %d conversation(s)%s - %s elsewhere in the document"
			% [shown, session.conversations().size(), note, _plural(rest.size(), "problem")])
		_set_problems(rest, "Problems - the rest of the document")
	return true


func _set_problems(parts: Array, title: String) -> void:
	if session != null:
		parts = session.api.named_problems(parts, session.doc)
	problems = parts
	problems_title = title
	problems_button.visible = not parts.empty()
	problems_button.text = "%d problems" % parts.size()
	problems_button.hint_tooltip = PoolStringArray(parts).join("\n")
	if problems_dialog.visible:
		_fill_problems()


# The JSON view is the conversations section as Save would write it - the subtree
# this window owns, not the whole file.
func _on_view_json() -> void:
	var kept = ItemSession.merge_open_windows(_host())
	var conversations = session.doc.get("conversations", {"conversation_definitions": []})
	var text = JSON.print(conversations, "  ")
	var title := "Conversations - current JSON"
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
	json_window.anchor_left = 0.45
	json_window.anchor_top = 0.3
	json_window.anchor_right = 0.95
	json_window.anchor_bottom = 0.9
	json_preview.show_json(text)


func _spelling(path: String) -> String:
	return UserPath.display(Workspace.display(path))


func _plural(count: int, noun: String) -> String:
	return "%d %s" % [count, noun if count == 1 else noun + "s"]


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


func _write_status(text: String) -> void:
	status_label.text = text
	status_label.hint_tooltip = text
