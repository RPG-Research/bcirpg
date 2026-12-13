#ITEM CREATION WIZARD:
#	Authoring screen for the items of a module. The file it works on is the module
#	document (ModuleSchemas.md): its "items" subschema is what this wizard reads and
#	writes through ItemDocument, and its regions are carried through untouched. A
#	file started here is therefore a new module document with an empty items section,
#	and a file begun before the module document held the items - the old companion
#	file - is read as one, so nothing the author was working on is lost. The record
#	is validated and a stale revision cannot clobber another writer's section. This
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
#	the file's name without the suffix that says it holds items, so the name a
#	file claims and the name it is written under cannot drift apart. The system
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
#	can work through the whole file and Save writes all of it at once. The file
#	is read on open and when Reload is pressed, and a picked file becomes the
#	items file path. A file that cannot be read is not shown as an empty one:
#	the list says so, the form is cleared, and Save refuses rather than
#	overwriting what it could not parse. The list is as tall as the rows
#	it holds, up to five, and scrolls within itself beyond that; an empty one
#	says so. A line divides the list from the form and runs to the panel's edges,
#	and the status bar carries a "* Modified" mark while the edits held in memory
#	have not been written; Save and Reload clear it. Closing the wizard with
#	edits held in memory asks whether to save them, discard them or stay, and so
#	does closing the app. A Show JSON button opens a read-only window printed
#	the way Save writes the file, and refreshes it in place if pressed again.
#	The items file is a workspace file: the field opens on the file the wizard
#	was last working on in that workspace, and on the workspace's own items.json
#	only when there is none to remember - an author works on one module's items
#	for a while, and a name that was a placeholder every run is not a place to
#	come back to. A relative path in it is inside that workspace, and a file
#	picked inside it reads back as the short relative path it was written as.
#	Without a workspace the field keeps the app's own user:// default, which is
#	where it opened before there was one, and nothing is remembered: the name is
#	relative to a workspace, so a memory of it belongs to one.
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
# The items file a workspace is opened on when there is nothing remembered. How
# the directories inside the workspace are arranged is the author's to say - a
# module each, or one file - so the app names this one and the field is free to
# say otherwise.
const WORKSPACE_FILE := "items.json"
# What a file named for a module's items ends in. The module's name is what is
# left of it, so the wizard can say which module a file belongs to without the
# author typing it twice.
const ITEMS_SUFFIX := "_items.json"
# Where the file the wizard was working on is remembered, kept beside the
# workspace it was opened in: a name written for one project means nothing in
# another, so the workspace it was made in is part of the memory rather than a
# separate one to keep in step.
const SETTINGS_SECTION := "items"
const FILE_KEY := "file"
const OPENED_IN_KEY := "opened_in"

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
onready var reload_button = get_node("Scroll/VBox/Master/Rows/PathRow/ReloadButton")
onready var browse_button = get_node("Scroll/VBox/Master/Rows/PathRow/BrowseButton")
onready var view_json_button = get_node("Scroll/VBox/Master/Rows/PathRow/ViewJSONButton")
onready var path_edit = get_node("Scroll/VBox/Master/Rows/PathRow/PathEdit")
onready var module_value = get_node("Scroll/VBox/Master/Rows/ModuleRow/ModuleValue")
onready var system_option = get_node("Scroll/VBox/Master/Rows/SystemRow/SystemOption")
onready var notes_edit = get_node("Scroll/VBox/Master/Rows/NotesRow/NotesEdit")
onready var file_dialog = get_node("FileDialog")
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
	browse_button.connect("pressed", self, "_on_browse")
	view_json_button.connect("pressed", self, "_on_view_json")
	problems_button.connect("pressed", self, "_on_problems_pressed")
	problems_dialog.get_ok().text = "Close"
	close_dialog.get_ok().text = "Discard"
	close_dialog.add_button("Save and close", true, "save")
	list.connect("row_selected", self, "_on_row_selected")
	list.connect("add_requested", self, "_on_add_item")
	list.connect("remove_requested", self, "_on_remove_item")
	path_edit.connect("text_entered", self, "_on_path_entered")
	system_option.connect("item_selected", self, "_on_field_changed")
	notes_edit.connect("text_changed", self, "_on_field_changed")
	_fill_systems("")
	fit_dialogs()
	fit_status_bar()
	_size_window()
	_set_window_title("Items")
	# Only a workspace changes what the field opens on. Without one it keeps the
	# default the scene gives it, which is where it opened before there was a
	# workspace at all.
	if Workspace.has_root():
		path_edit.text = _opening_path()
	_reload_items()


#FUNCTION: The file to open on
#Returns: the path the field starts with inside a workspace
#Notes: The file the wizard was last working on here, so a run opens the
#	module's items file rather than a name that was only ever a placeholder. A
#	memory made in another workspace is not used: the name was written for the
#	files of that one.
func _opening_path() -> String:
	var remembered = str(Settings.get_value(SETTINGS_SECTION, FILE_KEY, ""))
	var opened_in = str(Settings.get_value(SETTINGS_SECTION, OPENED_IN_KEY, ""))
	if remembered != "" and opened_in == Workspace.root():
		return remembered
	return WORKSPACE_FILE


#FUNCTION: Remembering the file the wizard is working on
#Params: the path as the field spells it
#Returns: nothing
#Notes: Written only for a file that is there - a path typed and not saved
#	names nothing to come back to - and only inside a workspace, since that is
#	what the name is relative to. The two keys go in together, in one pass over
#	the settings file, because they are one fact.
func _remember_file(written: String) -> void:
	if not Workspace.has_root():
		return
	Settings.set_values(SETTINGS_SECTION, {FILE_KEY: written, OPENED_IN_KEY: Workspace.root()})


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
	DialogLayout.fit(file_dialog)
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


func _on_path_entered(_text: String) -> void:
	_reload_items()


#FUNCTION: Items file picker
#Notes: The dialog knows filesystem paths only, so the field's path is resolved
#	before the dialog opens - out of the workspace when it is written relative
#	to it, out of user:// or a filesystem path otherwise - and a pick inside
#	the workspace or the app's own directory is shown back the short way, which
#	is how the field reads. A field with no file in it opens the picker in the
#	workspace, which is where an author's files are. Picking a file is an
#	opening of it, so the list reloads.
func _on_browse() -> void:
	var path = UserPath.globalize(Workspace.resolve(path_edit.text.strip_edges()))
	if path != "":
		file_dialog.current_path = path
	elif Workspace.has_root():
		file_dialog.current_dir = Workspace.root()
	# Sized from the app window rather than a fixed rectangle: the app's type can
	# be drawn larger, and a file list that stayed 1024x600 would crowd itself.
	file_dialog.popup_centered(get_viewport().size * 0.9)


func _on_file_dialog_file_selected(path: String) -> void:
	path_edit.text = _spelling(path)
	_reload_items()


#FUNCTION: How a path reads in the field
#Params: a filesystem path, as the picker gives it
#Returns: the short spelling the field shows and writes
#Notes: Inside the workspace it reads relative to it - a module's items file is
#	just items.json - and inside the app's own directory it reads as user://;
#	anywhere else it is a path and reads as one.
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
#	it, then show it read-only in a window of its own. Pressing the button again
#	refreshes that window instead of stacking another.
func _on_view_json() -> void:
	var refusal = _commit_form(form.record([]))
	var text = JSON.print(base, "  ")
	var note = "Read-only - this is what Save would write"
	if not load_errors.empty():
		note = "Read-only - the file did not load; Save will refuse it"
	elif refusal != "":
		note = "Read-only - " + refusal
	if is_instance_valid(json_preview):
		json_preview.show_json(text, note)
		return
	json_preview = JsonPreview.instance()
	json_window = WindowOpener.open(get_tree().current_scene, json_preview, "Items file - current JSON")
	# Sit off the wizard's own panel, so the form and its JSON can be read side
	# by side.
	json_window.anchor_left = 0.45
	json_window.anchor_top = 0.3
	json_window.anchor_right = 0.95
	json_window.anchor_bottom = 0.9
	json_preview.show_json(text, note)


func _reload_items(select_id = "") -> void:
	var written = path_edit.text.strip_edges()
	if written == "":
		_clear_modified()
		_set_status("")
		return
	# The field holds the path in the author's own spelling; the file the wizard
	# works on is the resolved one, so changing the workspace under an open
	# wizard cannot move the file out from under it.
	var path = Workspace.resolve(written)
	var loaded = api.load_path(path)
	base = loaded.doc
	revision = loaded.revision
	loaded_path = path
	# A file that is there is the one to come back to, whether or not it could be
	# read: an author who opened a file it refused is working on that file.
	if loaded.exists:
		_remember_file(written)
	if not loaded.ok:
		load_errors = loaded.errors
		_show_file_fields(written)
		_clear_modified()
		list.show_unreadable()
		form.clear()
		_show_errors(loaded.errors, "Not loaded: ", "Problems - not loaded")
		return
	load_errors = []
	_show_file_fields(written)
	# The file's own fields are set the way a hand on them sets them - the notes
	# by a text edit that reports every change - so the flag is cleared after
	# them, not before: a file just read is not an edit.
	_clear_modified()
	_show_document(select_id)
	_set_status("Loaded %d item(s) from %s" % [api.definitions_of(base).size(), written])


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


#FUNCTION: The file's own fields
#Params: the items file's path as the field spells it
#Returns: nothing
#Notes: What the file says about the module rather than about one of its items.
#	The module is read off the file's name rather than typed, so the name it
#	claims and the name it is written under cannot drift apart. The system is
#	the file's - or, for a file written before the system belonged to the module,
#	the one its items agree on - falling back to the list's default when the file
#	says nothing, which is what a new file is written with. Notes are one per
#	line, since the file keeps them as a list the JSON parser cannot comment.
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
#Params: the items file's path as the field spells it
#Returns: the module's name: the file's, without the suffix that says it holds items
#Notes: Derived rather than typed. A file named for something else keeps its own
#	name with the extension off: the wizard can be pointed at any path, and a name
#	is worth showing for a file that was not named the way this one expects.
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
#Notes: Writes the file held in memory. The form's own errors are collected
#	first, so a form that is not ready is refused rather than half written. The
#	file's own fields are written with the items, and what this run changed is
#	worked out from the file as it was loaded: naming a section this run left
#	alone would turn another writer's edit to it into a conflict.
func _on_save() -> bool:
	var errors = []

	var written = path_edit.text.strip_edges()
	if written == "":
		errors.append("the items file path is required")
	elif Workspace.resolve(written) != loaded_path:
		errors.append("the path changed - press Reload before saving")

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

	_reload_items(id)
	var note = " (merged with another writer)" if saved.merged else ""
	_set_status("Saved %s - %d definition(s)%s" % [written, api.definitions_of(base).size(), note])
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