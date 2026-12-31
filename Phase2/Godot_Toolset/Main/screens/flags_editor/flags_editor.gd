#FLAGS EDITOR:
#	The window that lists the flags a module declares (ModuleSchemas.md §3) - one
#	row per flag whose state is somebody's, the name a SetFlag action gives a
#	number and a condition asks about, and whose state it is - with Add, Change
#	whose and Remove beside the heading. This is the section window §7 q11 asked
#	for: no other record holds a flag, so no other window has a row to carry one.
#	The list is the file as it stands in memory, shared with every other window on
#	the file through the session (ItemSession): a declaration added or changed
#	shows here before it is written, and the same tree is what Save writes. A
#	subject is picked in the dialog: the character, a person the module places (by
#	the tag its placement carries, from the space's People list), a place (by its
#	space id), or the world. The world's own is written as no `of` at all, which is
#	what an absent field says.
#	The section declares whose a flag is, never its value: a flag the section does
#	not name is the world's own, which is what every flag meant before the section
#	existed, so declaring is optional and removing a declaration is never a door
#	onto nothing. The name is not renamed here: it is written where the flag is set
#	and asked about all over the document, so a new name is a new declaration -
#	Remove and Add, both of them visible.
#	This window owns the flags section as the conversations window owns its own:
#	Save gates on that section's rules, writes it, and reports a fault elsewhere in
#	the document on the bar after the write rather than refusing it
#	(ModuleEditor.md §8 q12). Closing with edits asks whether to save, discard or
#	stay. With no module open the list says so and Save refuses; the file itself is
#	the app's File menu's to open, so this window carries no path field.

extends Control

const ItemSession = preload("res://middleware/items/ItemSession.gd")
const Flags = preload("res://middleware/module/Flags.gd")
const Ids = preload("res://middleware/module/Ids.gd")
const JsonPreview = preload("res://screens/wizards/item_creation/json_preview.tscn")
const UserPath = preload("res://user_interface/user_path.gd")
const WindowOpener = preload("res://user_interface/window_opener.gd")
const DialogLayout = preload("res://user_interface/dialog_layout.gd")

const NO_MODULE_TEXT := "No module open - open one from File > Open module..."
const OPEN_SIZE := Vector2(620, 480)
const MIN_SIZE := Vector2(430, 300)
const FRAME_ALLOWANCE := Vector2(30, 40)
const STATUS_BAR_MARGIN := 3.0
const STATUS_BAR_GAP := 6.0

# The four subjects, in the order the picker offers them, and what each row says
# it is. The kind is the word before the colon in a record's `of`
# (Flags.KINDS), so the picker and the reader spell a subject the same way.
const SUBJECTS := [
	{"kind": "character", "words": "The character"},
	{"kind": "occupant", "words": "A person the module places"},
	{"kind": "space", "words": "A place in the module"},
	{"kind": "world", "words": "The world (nobody owns it)"},
]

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
# The declaration the subject dialog was opened on, or "" while it is adding one.
var editing := ""

onready var list = get_node("Master/FlagsList")
onready var view_json_button = get_node("Master/FlagsHeader/ViewJSONButton")
onready var close_dialog = get_node("CloseDialog")
onready var subject_dialog = get_node("SubjectDialog")
onready var name_edit = get_node("SubjectDialog/Fields/NameRow/NameEdit")
onready var kind_option = get_node("SubjectDialog/Fields/KindRow/KindOption")
onready var holder_row = get_node("SubjectDialog/Fields/HolderRow")
onready var holder_label = get_node("SubjectDialog/Fields/HolderRow/HolderLabel")
onready var holder_edit = get_node("SubjectDialog/Fields/HolderRow/HolderEdit")
onready var known_row = get_node("SubjectDialog/Fields/KnownRow")
onready var known_option = get_node("SubjectDialog/Fields/KnownRow/KnownOption")
onready var mark_label = get_node("SubjectDialog/Fields/MarkLabel")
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
	subject_dialog.get_cancel().text = "Cancel"
	name_edit.connect("text_changed", self, "_on_typed")
	holder_edit.connect("text_changed", self, "_on_typed")
	kind_option.connect("item_selected", self, "_on_kind_chosen")
	known_option.connect("item_selected", self, "_on_known_chosen")
	list.connect("row_selected", self, "_on_row_selected")
	list.connect("row_activated", self, "_on_row_activated")
	list.connect("add_requested", self, "_on_add")
	list.connect("change_requested", self, "_on_change")
	list.connect("remove_requested", self, "_on_remove")
	_fill_kinds()
	fit_dialogs()
	fit_status_bar()
	_size_window()
	_set_window_title("Flags")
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
		_set_status("Loaded %d declared flag(s) from %s"
			% [session.flag_declarations().size(), _spelling(session.path)])
		return
	_load_module(CurrentModule.path)


func _join_session() -> void:
	if not session.is_connected("modified_changed", self, "_on_modified_changed"):
		session.connect("modified_changed", self, "_on_modified_changed")
	if not session.is_connected("flags_changed", self, "_on_flag_changed"):
		session.connect("flags_changed", self, "_on_flag_changed")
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
#	editor refuses and puts up the question instead.
func confirm_close() -> bool:
	if not session.modified:
		return true
	close_dialog.popup_centered()
	return false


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
	var window = get_parent()
	if window != null:
		window.queue_free()


func _mark_modified() -> void:
	session.set_modified(true)


func _on_modified_changed(mark: bool) -> void:
	modified_label.visible = mark


#FUNCTION: The tree moved under the list
#Notes: A declaration added, changed or removed in another window is this list's
#	news. The row keeps its place by the name, since the name is the record.
func _on_flag_changed(id: String) -> void:
	if writing:
		return
	var keep = _selected_name()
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
	_show_document(_selected_name())


# ============================================================
# The rows
# ============================================================

func _show_document(select_name := "") -> void:
	list.show_flags(_rows(), _index_of(select_name))
	list.actions_enabled(_selected_name() != "")


func _rows() -> Array:
	var rows = []
	var declarations = session.flag_declarations()
	for i in range(declarations.size()):
		var declaration = declarations[i]
		if typeof(declaration) != TYPE_DICTIONARY:
			continue
		var name = str(declaration.get("name", ""))
		rows.append({
			"index": i,
			"name": name,
			"contents": Flags.words_of(_spelling_of(declaration)),
			"tooltip": "flag: %s - %s" % [name, Flags.words_of(_spelling_of(declaration))],
		})
	return rows


func _spelling_of(declaration: Dictionary) -> String:
	var spelling = declaration.get("of")
	return spelling if typeof(spelling) == TYPE_STRING else ""


func _index_of(name: String) -> int:
	if name == "":
		return -1
	var declarations = session.flag_declarations()
	for i in range(declarations.size()):
		if typeof(declarations[i]) == TYPE_DICTIONARY \
				and str(declarations[i].get("name", "")) == name:
			return i
	return -1


func _selected_name() -> String:
	var index = list.selected_index()
	var declarations = session.flag_declarations()
	if index < 0 or index >= declarations.size():
		return ""
	if typeof(declarations[index]) != TYPE_DICTIONARY:
		return ""
	return str(declarations[index].get("name", ""))


func _on_row_selected(index: int) -> void:
	list.actions_enabled(index >= 0)
	var name = _selected_name()
	if name != "":
		_set_status("%s is %s - press Change whose to move it"
			% [name, Flags.words_of(Flags.subject_of(session.doc, name))])


func _on_row_activated(_index: int) -> void:
	# A row is not a door; Enter on one asks the question the row is about.
	_on_change()


# ============================================================
# What the buttons do
# ============================================================

func _on_add() -> void:
	if session.path == "":
		_set_status(NO_MODULE_TEXT)
		return
	editing = ""
	name_edit.editable = true
	name_edit.text = Ids.fresh(session.doc, "flag")
	kind_option.select(_kind_index("character"))
	holder_edit.text = ""
	_refresh_subject()
	subject_dialog.window_title = "Add a flag"
	subject_dialog.get_ok().text = "Add"
	_check()
	_popup_subject()
	name_edit.grab_focus()
	name_edit.select_all()


func _on_change() -> void:
	var name = _selected_name()
	if name == "":
		_set_status("Select a flag to say whose it is")
		return
	editing = name
	name_edit.editable = false
	name_edit.text = name
	var spelling = Flags.subject_of(session.doc, name)
	var kind = Flags.kind_of(spelling)
	kind_option.select(_kind_index("world" if kind == "" else kind))
	holder_edit.text = Flags.holder_of(spelling)
	_refresh_subject()
	subject_dialog.window_title = "Whose is %s" % name
	subject_dialog.get_ok().text = "Change"
	_check()
	_popup_subject()
	kind_option.grab_focus()


func _popup_subject() -> void:
	var room = Vector2(520, 280) * UiScale.scale
	subject_dialog.popup_centered(room)
	fit_dialogs()


func _on_remove() -> void:
	var name = _selected_name()
	if name == "":
		return
	writing = true
	var out = session.remove_flag(name)
	writing = false
	if not out.ok:
		_show_errors(out.errors, "Not removed: ", "Problems - not removed")
		return
	_show_document()
	_mark_modified()
	_set_status("Removed %s - the flag is the world's own again; File > Save writes it" % name)


# ============================================================
# The subject dialog
# ============================================================

func _fill_kinds() -> void:
	kind_option.clear()
	for subject in SUBJECTS:
		kind_option.add_item(str(subject["words"]))
		kind_option.set_item_metadata(kind_option.get_item_count() - 1, str(subject["kind"]))


func _kind() -> String:
	var index = kind_option.selected
	if index < 0:
		return "world"
	return str(kind_option.get_item_metadata(index))


func _kind_index(kind: String) -> int:
	for i in range(SUBJECTS.size()):
		if str(SUBJECTS[i]["kind"]) == kind:
			return i
	return 0


# The name field and the known-value picker follow the kind: a person is named by
# the tag the module places them under, a place by its space id, and neither is
# asked for the character or the world. The picker offers what the document has,
# and the field beside it takes a name the module has not placed yet - an author
# may declare a person before placing them, and be told on save.
func _refresh_subject() -> void:
	var kind = _kind()
	var named = kind == "occupant" or kind == "space"
	holder_row.visible = named
	known_row.visible = named
	if not named:
		return
	var after = "tag" if kind == "occupant" else "id"
	holder_label.text = "Tag" if kind == "occupant" else "Id"
	holder_edit.placeholder_text = "the %s the module uses" % after
	known_option.clear()
	known_option.add_item("(pick one the module has)")
	for value in _known_values(kind):
		known_option.add_item(str(value))
	known_option.select(0)
	known_option.disabled = known_option.get_item_count() <= 1


func _known_values(kind: String) -> Array:
	if kind == "occupant":
		return session.flags_api.occupant_tags(session.doc)
	if kind == "space":
		return session.flags_api.space_ids(session.doc)
	return []


func _on_kind_chosen(_index: int) -> void:
	_refresh_subject()
	_check()


func _on_known_chosen(index: int) -> void:
	if index <= 0:
		return
	holder_edit.text = known_option.get_item_text(index)
	_check()


func _on_typed(_value = null) -> void:
	_check()


# What the dialog would refuse, said under the fields before it is pressed.
func _check() -> void:
	var problem = _problem()
	mark_label.text = problem
	mark_label.visible = problem != ""
	subject_dialog.get_ok().disabled = problem != ""


func _problem() -> String:
	if editing == "":
		var name = str(name_edit.text).strip_edges()
		if name == "":
			return "name: missing or empty"
		if Flags.holds(session.doc, name):
			return "name: '%s' is already declared" % name
	var kind = _kind()
	if (kind == "occupant" or kind == "space") \
			and str(holder_edit.text).strip_edges() == "":
		return "of: names nobody - type the %s, or pick one" \
			% ("tag" if kind == "occupant" else "id")
	return ""


func _confirm_subject() -> void:
	if _problem() != "":
		_check()
		return
	var name = str(name_edit.text).strip_edges()
	var spelling = Flags.spelled(_kind(), holder_edit.text)
	subject_dialog.hide()
	writing = true
	var out = {}
	if editing == "":
		out = session.add_flag(name, spelling)
	else:
		out = session.set_flag_subject(editing, spelling)
	writing = false
	if not out.ok:
		_show_errors(out.errors, "Not saved: ", "Problems - not saved")
		return
	_show_document(name)
	_mark_modified()
	if editing == "":
		_set_status("Added %s - %s; File > Save writes it" % [name, Flags.words_of(spelling)])
	else:
		_set_status("%s is now %s - File > Save writes it"
			% [name, Flags.words_of(spelling)])


# ============================================================
# Saving and the status line
# ============================================================

func _load_module(path: String, select_name := "") -> void:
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
	_show_document(select_name)
	_set_status("Loaded %d declared flag(s) from %s"
		% [session.flag_declarations().size(), shown])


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
	var id = _selected_name()
	var saved = session.save_flags()
	if not saved.ok:
		_show_errors(saved.errors)
		return false
	_load_module(session.path, id)
	var note = " (merged with another writer)" if saved.merged else ""
	var rest = saved.get("problems", [])
	if rest.empty():
		_set_status("Saved %s - %d declared flag(s)%s"
			% [shown, session.flag_declarations().size(), note])
	else:
		_set_status("Saved %s - %d declared flag(s)%s - %s elsewhere in the document"
			% [shown, session.flag_declarations().size(), note,
				_plural(rest.size(), "problem")])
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


# The JSON view is the flags section as Save would write it - the subtree this
# window owns, not the whole file.
func _on_view_json() -> void:
	var kept = ItemSession.merge_open_windows(_host())
	var flags = session.doc.get("flags", {"flag_definitions": []})
	var text = JSON.print(flags, "  ")
	var title := "Flags - current JSON"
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
