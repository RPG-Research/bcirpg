#ITEM CREATION WIZARD:
#	Authoring screen for the items of a module. The file it works on is the module
#	document (ModuleSchemas.md): its "items" subschema is what this wizard reads and
#	writes through ItemDocument, and its regions are carried through untouched. A
#	file begun before the module document held the items - the old companion file -
#	is read as one, so nothing the author was working on is lost. The record is
#	validated and a stale revision cannot clobber another writer's section. This
#	file holds the document, the file, the status line and the window; the list and
#	the form are nodes with scripts of their own (item_list.gd, item_form.gd).
#	An item has no genre field. It has a default name and description, plus any
#	number of genre overrides, each drawn in its own group.
#	Uses are a list too: one group per use, each with a verb and its success text.
#	An item and its uses keep the keys the form does not show - a gate, a plot or
#	scripts aspect, a use's effect - so editing one never loses them.
#	The file carries what belongs to the module rather than to an item, edited
#	above the list and written with the items: which module it is, which game
#	system its numbers are written in, and the author's own notes. The module is
#	the file's name, without the extension (and, for an old companion file, the
#	suffix that says it holds items), so the name a file claims and the name it
#	is written under cannot drift apart. The system
#	is chosen from the toolset's list of the systems it knows, and a file that
#	names one the list does not carry keeps it in the picker rather than being
#	rewritten behind the author's back.
#	The commit row and the status line sit outside the scrolling form, so Save is
#	always reachable. The row is one line tall: the buttons keep the height the
#	theme gives them and the status is a single line that clips rather than
#	wrapping, with the whole message kept as its tooltip. A refusal with more than
#	one problem says how many beside the line, and that button opens the list:
#	a file with twelve problems is read there, not squeezed into the line.
#	Aspect rows stay in place and grey out rather than vanish,
#	and the numeric fields are spin boxes of one fixed width, room for six
#	digits, so a bad number cannot be typed and the row does not stretch.
#	Max range is gated the same way one level down: it stays uneditable and
#	dimmed until Ranged? is on, because the value is ignored until then.
#	Above the form, every definition in the file is listed by tag and default
#	name, with Add and Remove beside the heading. Selecting a row fills the form
#	with that item; switching away keeps what was typed, in memory, so a session
#	can work through the whole file and Save writes all of it at once. The file is
#	read on open and when Reload is pressed. A file that cannot be read is not
#	shown as an empty one: the list says so, the form is cleared, and Save refuses
#	rather than overwriting what it could not parse. The list is as tall as the
#	rows it holds, up to five, and scrolls within itself beyond that; an empty one
#	says so. A line divides the list from the form and runs to the panel's edges,
#	and the status bar carries a "* Modified" mark while the edits held in memory
#	have not been written; Save and Reload clear it. Closing the wizard with
#	edits held in memory asks whether to save them, discard them or stay, and so
#	does closing the app. A Show JSON button opens a read-only window printed
#	the way Save writes the file, and refreshes it in place if pressed again.
#	The wizard edits the current module (CurrentModule), the module document the
#	app is working on: its items section. Opening a module is the frame's job -
#	File > Open module... on the app's menu - so the wizard carries no path field
#	and no picker of its own. It opens on the module that is current when it is
#	opened and Reload reads the current one again; a wizard already open goes on
#	working on the file it holds, so an edit is never written over a module
#	opened after it. With no module open it says so and Save refuses.
#	Deliberately absent in v1: per-use gates, resolution beyond auto, failure and
#	empty texts, skill gates, economy, and placement.

extends Control

const ItemDocument = preload("res://middleware/items/ItemDocument.gd")
const GameSystems = preload("res://middleware/systems/GameSystems.gd")
const OverrideCard = preload("res://screens/wizards/item_creation/genre_override_card.tscn")
const UseCard = preload("res://screens/wizards/item_creation/use_card.tscn")
const JsonPreview = preload("res://screens/wizards/item_creation/json_preview.tscn")
const UserPath = preload("res://user_interface/user_path.gd")
const WindowOpener = preload("res://user_interface/window_opener.gd")
const DialogLayout = preload("res://user_interface/dialog_layout.gd")
# What a file named for a module's items ends in. The module's name is what is
# left of it, so the wizard can say which module a file belongs to without the
# author typing it twice.
const ITEMS_SUFFIX := "_items.json"

# What the panel would like to open at, the smallest it can be dragged to before
# the form starts scrolling instead, and the room the panel's own chrome (the
# title bar above its rect and the status bar over its bottom edge) takes up.
const OPEN_SIZE := Vector2(760, 620)
const MIN_SIZE := Vector2(430, 320)
const FRAME_ALLOWANCE := Vector2(30, 40)
# The status bar keeps 3px above and below its row, and the form above it stops
# 6px before the bar. The row is as tall as the theme's buttons.
const STATUS_BAR_MARGIN := 3.0
const STATUS_BAR_GAP := 6.0
var api = ItemDocument.new()
var base = {}
var revision = ""
var loaded_path = ""
# Why the last load failed, if it did. The list and the JSON view say so, and
# Save is left to refuse the file rather than overwrite what it could not read.
var load_errors = []
# The tag the form was filled from, so a changed tag can be treated as a rename.
var loaded_id = ""
# What the last refusal was about, so the list the button opens can be shown
# again without the status line being read to find out.
var problems = []
var problems_title = "Problems"
# Edits live in memory until Save, so the bar says so.
var modified = false
# The preview window this wizard opened, and the view inside it, so a second
# press refreshes that window instead of stacking another. The window is the
# wizard's own and closes with it.
var json_window = null
var json_preview = null

onready var list = get_node("Scroll/VBox/Master/Rows/ItemsList")
onready var reload_button = get_node("Scroll/VBox/Master/Rows/ModuleRow/ReloadButton")
onready var view_json_button = get_node("Scroll/VBox/Master/Rows/ModuleRow/ViewJSONButton")
onready var module_value = get_node("Scroll/VBox/Master/Rows/ModuleRow/ModuleValue")
onready var system_option = get_node("Scroll/VBox/Master/Rows/SystemRow/SystemOption")
onready var notes_edit = get_node("Scroll/VBox/Master/Rows/NotesRow/NotesEdit")
onready var close_dialog = get_node("CloseDialog")
onready var form = get_node("Scroll/VBox/Form")
onready var status_label = get_node("StatusBar/CommitRow/StatusLabel")
onready var problems_button = get_node("StatusBar/CommitRow/ProblemsButton")
onready var modified_label = get_node("StatusBar/CommitRow/ModifiedLabel")
onready var save_button = get_node("StatusBar/CommitRow/SaveButton")
onready var close_button = get_node("StatusBar/CommitRow/CloseButton")
onready var problems_dialog = get_node("ProblemsDialog")
onready var problems_list = get_node("ProblemsDialog/List")


func _ready() -> void:
	form.connect("changed", self, "_on_field_changed")
	save_button.connect("pressed", self, "_on_save")
	close_button.connect("pressed", self, "_on_close")
	reload_button.connect("pressed", self, "_reload_items")
	view_json_button.connect("pressed", self, "_on_view_json")
	problems_button.connect("pressed", self, "_on_problems_pressed")
	problems_dialog.get_ok().text = "Close"
	close_dialog.get_ok().text = "Discard"
	close_dialog.add_button("Save and close", true, "save")
	list.connect("row_selected", self, "_on_row_selected")
	list.connect("add_requested", self, "_on_add_item")
	list.connect("remove_requested", self, "_on_remove_item")
	system_option.connect("item_selected", self, "_on_field_changed")
	notes_edit.connect("text_changed", self, "_on_field_changed")
	_fill_systems("")
	fit_dialogs()
	fit_status_bar()
	_size_window()
	_set_window_title("Items")
	_reload_items()


func _size_window() -> void:
	# The persistent window panel opens at half the app window, which leaves most
	# of this form below the fold. Ask for as much room as the form wants at the
	# size the type is drawn - a bigger type wants a bigger panel - but no more
	# than the app window has to give: a panel wider than the window puts its own
	# resize borders off the edge, where they cannot be grabbed to shrink it
	# back. Whatever it opens at, the floor stays low, so the panel can be
	# dragged down until the form scrolls rather than the panel refusing to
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
#	below, and the form stops 6px before the band - the panel's title bar
#	follows its buttons the same way. A fixed band would let a bigger type's
#	buttons overflow it. A wizard standing alone - a test's - draws with the
#	default theme's 20px buttons and keeps the layout it had.
func fit_status_bar() -> void:
	var height = save_button.get_combined_minimum_size().y
	var bar = get_node("StatusBar")
	bar.margin_top = bar.margin_bottom - (height + STATUS_BAR_MARGIN * 2.0)
	get_node("Scroll").margin_bottom = bar.margin_top - STATUS_BAR_GAP


# The dialogs in this scene take their text's place from the theme, since the
# engine places it only when a dialog is built - before it has one.
func fit_dialogs() -> void:
	DialogLayout.fit(close_dialog)
	DialogLayout.fit(problems_dialog)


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
#	answered. A clean wizard simply lets the panel close.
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
	# A save that fails (bad form, or the path was retyped) keeps the window: the
	# errors are on the status bar, and the question is withdrawn.
	if _on_save():
		_free_window()
	else:
		close_dialog.hide()


func _free_window() -> void:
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
	# The list is as tall as its rows at the type it is drawn with, so a new theme
	# gives it a new height along with the rest of the chrome: left at the old
	# one, its rows are drawn past the box or behind a scrollbar.
	list.refit()


#FUNCTION: Modified mark
#Notes: The form says when a field is touched, and keeps its own fills from
#	reading as edits. The mark stays up once an edit has been made, even if it is
#	typed back, which is what editors do.
func _on_field_changed(_value = null) -> void:
	_mark_modified()


func _mark_modified() -> void:
	modified = true
	modified_label.visible = true


func _clear_modified() -> void:
	modified = false
	modified_label.visible = false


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


#FUNCTION: The form's record
#Notes: The form shows one definition at a time. The wizard keeps the tag it was
#	filled from, because a tag that changes is a rename; the form keeps the
#	record itself, because an edit is merged onto it.
func _show_record(id: String) -> void:
	loaded_id = id
	if id == "":
		form.clear()
		list.remove_enabled(false)
		return
	form.populate(_definition_for(id))
	list.remove_enabled(true)


#FUNCTION: JSON view
#Notes: Commit the form first, so the text is the whole file as Save would write
#	it, then show it read-only in a window of its own. The view is the text and
#	nothing else - no band under it saying what it is - so when the text is not
#	what Save would write, the window's own title carries the reason. Pressing the
#	button again refreshes that window, title and all, instead of stacking another.
func _on_view_json() -> void:
	var refusal = _commit_form(form.record([]))
	var text = JSON.print(base, "  ")
	var title = "Module - current JSON"
	if loaded_path == "":
		title += " - no module is open; there is nothing to save"
	elif not load_errors.empty():
		title += " - the file did not load; Save will refuse it"
	elif refusal != "":
		title += " - " + refusal
	if is_instance_valid(json_preview):
		json_preview.show_json(text)
		json_window.set_window_title(title)
		return
	json_preview = JsonPreview.instance()
	json_window = WindowOpener.open(get_tree().current_scene, json_preview, title)
	# Sit off the wizard's own panel, so the form and its JSON can be read side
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
#	cannot be read is not shown as an empty one: the list says so, the form is
#	cleared, and Save refuses rather than overwriting what it could not parse.
func _load_module(path: String, select_id = "") -> void:
	var shown = _spelling(path)
	var loaded = api.load_path(path)
	base = loaded.doc
	revision = loaded.revision
	loaded_path = path
	if not loaded.ok:
		load_errors = loaded.errors
		_show_file_fields(path)
		_clear_modified()
		list.show_unreadable()
		form.clear()
		_show_errors(loaded.errors, "Not loaded: ", "Problems - not loaded")
		return
	load_errors = []
	_show_file_fields(path)
	# The file's own fields are set the way a hand on them sets them - the notes
	# by a text edit that reports every change - so the flag is cleared after
	# them, not before: a file just read is not an edit.
	_clear_modified()
	_show_document(select_id)
	_set_status("Loaded %d item(s) from %s" % [api.definitions_of(base).size(), shown])


#FUNCTION: No module
#Notes: The app works on one module at a time, opened from the frame's File menu.
#	Until one is open the wizard has nothing to edit, so it says what to do
#	rather than showing an empty file that Save would refuse, and the form is
#	cleared so no other module's record can be typed into this state.
func _show_no_module() -> void:
	base = api.empty_document()
	revision = ""
	loaded_path = ""
	load_errors = []
	_clear_modified()
	_show_file_fields("")
	list.show_definitions([], "")
	form.clear()
	_set_status("No module open - open one from File > Open module...")


#FUNCTION: List
#Notes: One row per definition, the tag and the default name, no detail, drawn
#	by the list. The rows are the file as it stands in memory, so a removal shows
#	up here before it is written, and the same list is what Save writes. Filling
#	is not a pick: the row the fill lands on is shown by the caller, so the form
#	that is still showing the last item is never committed into the file just
#	loaded.
func _show_document(select_id := "") -> void:
	list.show_definitions(api.definitions_of(base), select_id)
	_show_record(list.selected_id())


#FUNCTION: The module's own fields
#Params: the module document's path, as the wizard holds it
#Returns: nothing
#Notes: What the document says about the module rather than about one of its
#	items. The module is read off the file's name rather than typed, so the name
#	it claims and the name it is written under cannot drift apart. The system is
#	the module's - or, for a file written before the system belonged to the
#	module, the one its items agree on - falling back to the list's default when
#	the file says nothing. Notes are one per line, since the file keeps them as a
#	list the JSON parser cannot comment.
func _show_file_fields(written: String) -> void:
	module_value.text = _module_name_for(written)
	_fill_systems(api.system_of(base))
	var lines = []
	for note in base.get("_notes", []):
		lines.append(str(note))
	notes_edit.text = PoolStringArray(lines).join("\n")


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


#FUNCTION: The module a file names
#Params: the module document's path
#Returns: the module's name: the file's, without the extension
#Notes: Derived rather than typed. An old companion file still carries the
#	suffix that said it holds items, which is taken off too; any other name
#	keeps its own with the extension off.
func _module_name_for(written: String) -> String:
	var name = written.get_file()
	if name.ends_with(ITEMS_SUFFIX):
		return name.substr(0, name.length() - ITEMS_SUFFIX.length())
	return name.get_basename()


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


func _definition_for(id: String) -> Dictionary:
	for definition in api.definitions_of(base):
		if str(definition.get("id", "")) == id:
			return definition
	return {}


func _on_row_selected(id: String) -> void:
	var refusal = _commit_form(form.record([]))
	_show_record(id)
	if refusal != "":
		_set_status(refusal)
		return
	if id != "":
		_set_status("Editing " + id)


#FUNCTION: Add and remove
#Notes: Both work on the file held in memory; Save is what writes it, so an
#	item removed by mistake is still there until the commit row is used.
func _on_add_item() -> void:
	# Nothing can be authored before a module is open: the record would have no
	# document to go into, and Save would refuse it. Say so rather than let the
	# author type into a form that cannot be written.
	if loaded_path == "":
		_set_status("No module open - open one from File > Open module...")
		return
	var refusal = _commit_form(form.record([]))
	form.clear()
	list.select_none()
	list.remove_enabled(false)
	loaded_id = ""
	form.focus_tag()
	# A refused rename is worth more to the author than the hint it replaces: it
	# says why the tag they typed is not the one the file now holds.
	_set_status(refusal if refusal != "" else "New item - give it a tag and a name, then Save")


func _on_remove_item() -> void:
	var id = list.selected_id()
	if id == "":
		return
	var refusal = _refusal_for(id, "remove")
	if refusal != "":
		_set_status(refusal)
		return
	var definitions = api.definitions_of(base)
	var at = _index_of(definitions, id)
	if at >= 0:
		definitions.remove(at)
	loaded_id = ""
	_show_document()
	_mark_modified()
	_set_status("Removed %s - press Save to write it" % id)


#FUNCTION: Placement guard
#Params: the tag a change is about, and the word for the change
#Returns: the sentence refusing the change, or "" when the change is allowed
#Notes: A provision places an item by tag, so removing the definition - or
#	renaming it, which drops the old tag just as surely - would leave the file
#	unable to load. Both are refused here, in the same words, and both ask the
#	document rather than walking the provisions themselves: the walk behind the
#	answer is the validator's, so the refusal and the validator's complaint
#	about the same tag cannot end up disagreeing.
func _refusal_for(id: String, verb: String) -> String:
	if id == "":
		return ""
	var placed = api.placements_of(base, id).size()
	if placed == 0:
		return ""
	return "Cannot %s %s: %d placement(s) still place it" % [verb, id, placed]


func _index_of(definitions: Array, id: String) -> int:
	for i in range(definitions.size()):
		if typeof(definitions[i]) == TYPE_DICTIONARY and str(definitions[i].get("id", "")) == id:
			return i
	return -1


func _store_record(definitions: Array, id: String, definition: Dictionary) -> void:
	var at = _index_of(definitions, id)
	if at >= 0:
		definitions[at] = definition
	else:
		definitions.append(definition)


#FUNCTION: Save
#Notes: Writes the module the wizard loaded. The form's own errors are collected
#	first, so a form that is not ready is refused rather than half written. The
#	module's own fields are written with the items, and what this run changed is
#	worked out from the document as it was loaded: naming a section this run left
#	alone would turn another writer's edit to it into a conflict. Save writes the
#	file the wizard holds, not whichever module is current now: a module opened
#	after this one was not read by this editor and must not be written over.
func _on_save() -> bool:
	var errors = []

	var shown = _spelling(loaded_path)
	if loaded_path == "":
		errors.append("no module is open - open one from File > Open module...")

	var definition = form.record(errors)
	var id = str(definition.get("id", ""))

	if not errors.empty():
		_show_errors(errors)
		return false

	var refusal = _commit_form(definition)
	if refusal != "":
		_show_errors([refusal])
		return false

	var doc = base.duplicate(true)
	doc["module"] = module_value.text.strip_edges()
	doc["system"] = _selected_system()
	doc["_notes"] = _notes_lines()
	var changed = api.changed_sections(base, doc)
	var saved = api.save_path(loaded_path, base, revision, doc, changed)
	if not saved.ok:
		_show_errors(saved.errors)
		return false

	_load_module(loaded_path, id)
	var note = " (merged with another writer)" if saved.merged else ""
	_set_status("Saved %s - %d definition(s)%s" % [shown, api.definitions_of(base).size(), note])
	return true


#FUNCTION: Commit
#Returns: the sentence refusing the change, or "" when the record was kept
#Notes: Keeps the form's record in the document held in memory, replacing by
#	tag. A tag that was changed on a loaded item is a rename: the old record
#	goes with it. A rename the file still places is refused the way a removal
#	is - it would leave the file unable to load - and the record is kept under
#	the tag the file still defines, so the rest of the edit survives and the
#	tag the author sees is the tag that was kept. Nothing here touches the
#	file; that is Save's job.
func _commit_form(definition: Dictionary) -> String:
	var id = str(definition.get("id", ""))
	if id == "" or str(definition.get("name", {}).get("default", "")) == "":
		return ""
	var definitions = api.definitions_of(base)
	if typeof(definitions) != TYPE_ARRAY:
		return ""
	if _index_of(definitions, id) >= 0:
		_store_record(definitions, id, definition)
		loaded_id = id
		return ""
	if loaded_id != "" and loaded_id != id:
		var refusal = _refusal_for(loaded_id, "rename")
		if refusal != "":
			definition["id"] = loaded_id
			_store_record(definitions, loaded_id, definition)
			return refusal
		var at = _index_of(definitions, loaded_id)
		if at >= 0:
			definitions.remove(at)
	definitions.append(definition)
	loaded_id = id
	return ""


#FUNCTION: Problems
#Params: the messages, the word for what was refused, and a title for the list
#Notes: The bar is one line tall and clips, so it carries the first problem and,
#	when there is more than one, a button that says how many there are and opens
#	the whole list: a file with twelve problems is a list, not a sentence, and it
#	has to be readable without hovering a tooltip. One problem needs no button -
#	the line already says it.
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