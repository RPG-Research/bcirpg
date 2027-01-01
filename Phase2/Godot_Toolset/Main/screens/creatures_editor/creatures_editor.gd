#CREATURES EDITOR:
#	Authoring screen for the creature templates a module defines. The file it
#	works on is the module document (ModuleSchemas.md §3), whose "creatures"
#	subschema is what this window reads and writes through the session the file's
#	editors share (ItemSession): the same tree, the same file, the same one writer.
#	A record here is a template, not a person: an occupant in a space is the
#	person, and names the template it was placed from. So the window says template
#	throughout, and the section it edits keeps the schema's own word.
#	This window is the list: every creature template the file holds, by tag and
#	default name, with Edit, Add and Remove beside the heading, and the commit row
#	below it. A template's own fields are not drawn here - they are the
#	creature's window (creature_editor.gd), which is the one place a record is
#	typed: a row opens it by double-click or by Edit, and Add makes a record with a
#	tag and a default name and opens it at once.
#	The module tree's creature template row opens that same window without raising
#	this one, so a template window can be the only window open on the file; when
#	this list is open the two windows work on the tree in memory rather than on
#	copies of the file, and the frame keeps that tree for the run. The app's File >
#	Save writes the tree every window is editing; this window's own save, run by
#	"Save and close", asks every open window to keep what it holds before it
#	writes, and this window puts the template windows it opened away when it goes.
#	The commit row and the status line sit outside the list, so the mark and the
#	problems are always in sight; the bar is one line tall and clips, with the
#	whole message kept as its tooltip, and a refusal with more than one problem
#	says how many beside the line and opens the list.
#	The file is read on open. A file that cannot be read is not shown as an empty
#	one: the list says so and Save refuses rather than overwriting what it could
#	not parse. This window's save claims the creatures section: it gates on that
#	section's rules and writes it, and a fault anywhere else in the document is
#	reported on the bar after the write rather than refusing it, so a module whose
#	items or regions already have faults still has its people writable
#	(ModuleEditor.md §8 q12). The status bar carries a "* Modified" mark while the
#	edits held in the tree have not been written; closing with them asks whether to
#	save, discard or stay. A Show JSON button opens a read-only window printed the
#	way Save writes the creatures section - this window's subtree, not the whole
#	file. The window carries no Save and no Reload button: one module is open, so
#	writing it and reading it again are the app's File menu's.
#	The window edits the current module (CurrentModule). Opening a module is the
#	frame's job - File > Open module... on the app's menu - so it carries no path
#	field and no picker of its own. With no module open it says so and Save refuses.

extends Control

const ItemSession = preload("res://middleware/items/ItemSession.gd")
const Ids = preload("res://middleware/module/Ids.gd")
const JsonPreview = preload("res://screens/wizards/item_creation/json_preview.tscn")
const UserPath = preload("res://user_interface/user_path.gd")
const WindowOpener = preload("res://user_interface/window_opener.gd")
const DialogLayout = preload("res://user_interface/dialog_layout.gd")
# The scene of the window opened on one creature of this file. This window owns
# the section, so it is the one that asks those windows what they hold before it
# writes, and puts them away when it goes.
const CREATURE_SCENE := "res://screens/creature_editor/creature_editor.tscn"
const CREATURE_TITLE := "Creature template - %s"

const OPEN_SIZE := Vector2(700, 580)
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

onready var list = get_node("Master/CreaturesList")
onready var view_json_button = get_node("Master/CreaturesHeader/ViewJSONButton")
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
	view_json_button.connect("pressed", self, "_on_view_json")
	problems_button.connect("pressed", self, "_on_problems_pressed")
	problems_dialog.get_ok().text = "Close"
	close_dialog.get_ok().text = "Discard"
	close_dialog.get_cancel().text = "Stay"
	close_dialog.add_button("Save and close", true, "save")
	list.connect("row_selected", self, "_on_row_selected")
	list.connect("row_activated", self, "_on_row_activated")
	list.connect("edit_requested", self, "_on_edit_creature")
	list.connect("add_requested", self, "_on_add_creature")
	list.connect("remove_requested", self, "_on_remove_creature")
	fit_dialogs()
	fit_status_bar()
	_size_window()
	_set_window_title("Creature templates")
	_open_current()


#FUNCTION: The file this window works on
#Notes: A window for this file may already be holding its tree - the items window,
#	the module editor, or a second creatures window - and reading the file over it
#	would drop what that window has not written. So this window joins the session
#	it finds and keeps its own; only a file no window holds is read here.
func _open_current() -> void:
	if CurrentModule.path == "":
		_show_no_module()
		return
	var held = ItemSession.find(_host(), CurrentModule.path)
	if held != null:
		session = held
		_join_session()
		_show_document()
		_set_status("Loaded %d creature template(s) from %s" % [session.creatures().size(), _spelling(session.path)])
		return
	_load_module(CurrentModule.path)


func _join_session() -> void:
	if not session.is_connected("modified_changed", self, "_on_modified_changed"):
		session.connect("modified_changed", self, "_on_modified_changed")
	if not session.is_connected("creatures_changed", self, "_on_creature_changed"):
		session.connect("creatures_changed", self, "_on_creature_changed")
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
	var share = Vector2(window.anchor_right - window.anchor_left, window.anchor_bottom - window.anchor_top)
	var fits = room - Vector2(window.anchor_left, window.anchor_top) * room - FRAME_ALLOWANCE
	var wanted = OPEN_SIZE * UiScale.scale
	# The panel opens at half the app window and an anchor pair says where that
	# half is; the margin then sets how far past it the edge goes. The room the
	# list wants can be less than that half, so the margin is negative there - the
	# panel is narrower than its anchors span - and the floor it can be dragged to
	# is the rect_min_size above.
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


func _on_close() -> void:
	var window = get_parent()
	if window == null:
		return
	if window.has_method("request_close"):
		window.request_close()
	else:
		window.queue_free()


func _host() -> Node:
	var window = get_parent()
	if not (window is Control):
		return null
	return window.get_parent()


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
#	editor refuses and puts up the question instead. A window opened on one
#	creature template holding a change the tree has not been given is the
#	author's too.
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


func _node_windows() -> Array:
	return WindowOpener.all_scenes(_host(), CREATURE_SCENE)


# Every open window's typing is in the tree before the save writes it: a save is
# a save of the module in memory, so it merges all of them, not only the creature
# windows this list opened (ItemSession.merge_open_windows).
func _keep_node_windows() -> Array:
	return ItemSession.merge_open_windows(_host())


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
	for window in _node_windows():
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
#Notes: A creature template merged in another window is this list's news.
func _on_creature_changed(id: String) -> void:
	if writing:
		return
	_show_document(list.selected_id())
	if id != "":
		_set_status("%s was changed in another window" % id)


# A save or reload in another window replaces the tree every window is looking
# at, so the list is drawn again - and no record is named, since the whole tree
# moved rather than one creature template in it.
func _on_session_changed(id: String) -> void:
	if writing or id != "":
		return
	_show_document(list.selected_id())


func _spelling(path: String) -> String:
	return UserPath.display(Workspace.display(path))


# The JSON view is the creatures section as Save would write it - the subtree this
# window owns, not the whole file - with the records the window's own rule keeps.
func _on_view_json() -> void:
	var kept = _keep_node_windows()
	var creatures = session.doc.get("creatures", {"creature_definitions": []})
	var text = JSON.print(creatures, "  ")
	var title := "Creature templates - current JSON"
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


func _reload_creatures() -> void:
	if CurrentModule.path == "":
		_show_no_module()
		return
	_load_module(CurrentModule.path)


func _load_module(path: String, select_id = "") -> void:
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
	_show_document(select_id)
	_set_status("Loaded %d creature template(s) from %s" % [session.creatures().size(), shown])


func _show_no_module() -> void:
	writing = true
	session.clear()
	writing = false
	ItemSession.hold(_host(), session)
	list.show_definitions([], "")
	_set_status("No module open - open one from File > Open module...")
	modified_label.visible = session.modified


func _show_document(select_id := "") -> void:
	list.show_definitions(session.creatures(), select_id)
	list.actions_enabled(list.selected_id() != "")


func _on_row_selected(id: String) -> void:
	list.actions_enabled(id != "")
	if id != "":
		_set_status("%s - double-click it, or press Edit, to edit it" % id)


func _open_creature(id: String) -> void:
	var host = _host()
	if host == null:
		return
	var window = WindowOpener.open_or_raise(host, CREATURE_SCENE, CREATURE_TITLE % id, id)
	if window == null:
		return
	for content in window.get_children():
		if content.has_method("show_node"):
			content.show_node(id, session)
			return


func _on_row_activated(id: String) -> void:
	_open_creature(id)


func _on_edit_creature() -> void:
	var id = list.selected_id()
	if id == "":
		_set_status("Select a creature template to open it")
		return
	_open_creature(id)


func _on_add_creature() -> void:
	if session.path == "":
		_set_status("No module open - open one from File > Open module...")
		return
	var id = Ids.fresh(session.doc, "creature")
	writing = true
	session.merge_creature(id, {"id": id, "name": {"default": "New creature"}})
	writing = false
	_mark_modified()
	_show_document(id)
	_set_status("Added %s - it opens in its own window" % id)
	_open_creature(id)


func _on_remove_creature() -> void:
	var id = list.selected_id()
	if id == "":
		return
	var refusal = session.creature_place_refusal(id, "remove")
	if refusal != "":
		_set_status(refusal)
		return
	writing = true
	session.remove_creature(id)
	writing = false
	_show_document()
	_mark_modified()
	_set_status("Removed %s - File > Save writes it" % id)


func _on_save() -> bool:
	var shown = _spelling(session.path)
	if session.path == "":
		_show_errors(["no module is open - open one from File > Open module..."])
		return false
	var kept = _keep_node_windows()
	if not kept.empty():
		_show_errors(kept)
		return false
	var id = list.selected_id()
	# This window owns the creatures section, so it gates on that section's rules
	# and writes it through the session's section save: a module whose items or
	# regions already have faults keeps them rather than having them refused here,
	# and they are reported on the bar after the write (ModuleEditor.md §8 q12).
	var saved = session.save_creatures()
	if not saved.ok:
		_show_errors(saved.errors)
		return false
	_load_module(session.path, id)
	var note = " (merged with another writer)" if saved.merged else ""
	var rest = saved.get("problems", [])
	if rest.empty():
		_set_status("Saved %s - %d creature template(s)%s" % [shown, session.creatures().size(), note])
	else:
		_set_status("Saved %s - %d creature template(s)%s - %s elsewhere in the document"
			% [shown, session.creatures().size(), note, _plural(rest.size(), "problem")])
		_set_problems(rest, "Problems - the rest of the document")
	return true


# What the rest of the document is missing, kept where the Problems button reads
# it. Shown after a save that succeeded: the section this window owns was written,
# and this is what stands in the file elsewhere (ModuleEditor.md §8 q12).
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
