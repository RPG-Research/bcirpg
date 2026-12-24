#CREATURE EDITOR:
#	One creature a module defines, in a window of its own: what the module tree's
#	creature row and the creatures editor's Edit open. It is a window opened on a
#	node rather than on a section, and the node it holds is one record of the
#	creatures array (ModuleSchemas.md §3).
#	The file still has one writer. The window that holds the file's work owns it:
#	this window joins the session another window holds (ItemSession) and loads that
#	one node out of it; when it is opened on its own - the module tree's creature
#	row opens it with no creatures editor beside it - it reads the file itself and
#	becomes the window that holds the session. What the form holds is merged back
#	into the tree when the window closes, so the edit is an edit to the tree in
#	memory, and File > Save writes the module through the session the frame keeps.
#	The fields are the record's own and no more: the tag every definition is
#	addressed by, the default name, one name override per genre, and the
#	conversation it starts when it has one. A person's other words - a description
#	- are not in the schema's creature record, so the form does not invent one; a
#	key the record carries and no field draws rides through untouched.
#	The conversation is a reference rather than a word typed here: the schema holds
#	a dialogue as a record of the conversations section (Conversations.gd), so the
#	field is chosen from the conversations the document holds, marked when the
#	file names one it does not, and the Open button beside it follows the reference
#	to that conversation's own window. The items side's save gate refuses a name
#	that dangles, so the picker and the check are the same rule read from both ends.
#	Closing asks - keep the change, drop it, or stay - and asks in other words when
#	the node is gone by then. A node gone while nothing is typed here is not asked
#	about at all, since there is nothing to keep and nothing to lose. Keeping
#	merges into the tree, never into the file: the frame keeps the session for the
#	run, so what this window merged is still there after it closes, and the file
#	is written by File > Save, by choosing another module, or by leaving the app.
#	The window carries no Add and no Remove: a node is added to and removed from
#	the list of them. It carries no Save either, now that writing the module is
#	File > Save's: a section window that opens later joins this one's session,
#	and the app's Save writes the tree every window is editing.

extends Control

const ItemSession = preload("res://middleware/items/ItemSession.gd")
const GameGenres = preload("res://middleware/genres/GameGenres.gd")
const Conversations = preload("res://middleware/module/Conversations.gd")
const Ids = preload("res://middleware/module/Ids.gd")
const ConversationEditor = preload("res://screens/conversations_editor/conversation_editor.gd")
const DialogLayout = preload("res://user_interface/dialog_layout.gd")
const UserPath = preload("res://user_interface/user_path.gd")

# The room the form wants, the floor it can be dragged down to, and where it sits:
# down the right side, where the list its row is on stays readable beside it.
const OPEN_SIZE := Vector2(620, 520)
const MIN_SIZE := Vector2(430, 300)
const RIGHT_GUTTER := 24.0
const OPEN_ACROSS := 0.4
const TOP_GUTTER := 64.0
const STATUS_BAR_MARGIN := 3.0
const STATUS_BAR_GAP := 6.0

# The file's working state, held by the creatures window and joined here.
var session = null
# The tag the form was filled from, which is also the name a rename starts from.
var loaded_id = ""
# The record the form was filled from: the form draws part of a definition, so an
# edit is merged onto this rather than built from the widgets.
var loaded_record = {}
# The conversation the form holds, as its resref: a member rather than the picker's
# text, because the picker shows "(none)" for the empty name and the record wants
# no field at all for it.
var loaded_conversation := ""
# Set while the form holds a change the tree has not been given.
var draft = false
# Set while the form is being filled, so a fill is not read as an edit.
var populating = false
# What the tag row is checked against as the author types: the tag the form was
# filled from (not a duplicate of itself) and the tags the section holds. The
# mark beside the row is early news; the session refuses the same tags when the
# window is kept.
var id_own := ""
var id_taken := []
var id_mark = null
# Genres the file used that the built-in list does not know, kept so a row offers
# them as well.
var extra_genres = []
# What the last refusal was about, so the list the button opens can be shown again.
var problems = []
var problems_title := "Problems"
# Set while this window is the one merging into the tree.
var writing = false
# Why a file this window tried to hold on its own could not be read, so the bar
# can say that rather than claiming no module is open.
var read_errors = []
# The button the close question offers for keeping.
var keep_button = null

onready var id_edit = get_node("Scroll/VBox/Form/Rows/IdRow/IdEdit")
onready var name_edit = get_node("Scroll/VBox/Form/Rows/NameRow/NameEdit")
onready var conversation_picker = get_node("Scroll/VBox/Form/Rows/ConversationRow/ConversationPicker")
onready var conversation_mark = get_node("Scroll/VBox/Form/Rows/ConversationRow/ConversationMark")
onready var conversation_open_button = get_node("Scroll/VBox/Form/Rows/ConversationRow/ConversationOpenButton")
onready var overrides_container = get_node("Scroll/VBox/Form/Rows/OverridesContainer")
onready var add_override_button = get_node("Scroll/VBox/Form/Rows/OverridesHeader/AddOverrideButton")
onready var close_dialog = get_node("CloseDialog")
onready var status_label = get_node("StatusBar/CommitRow/StatusLabel")
onready var problems_button = get_node("StatusBar/CommitRow/ProblemsButton")
onready var modified_label = get_node("StatusBar/CommitRow/ModifiedLabel")
onready var close_button = get_node("StatusBar/CommitRow/CloseButton")
onready var problems_dialog = get_node("ProblemsDialog")
onready var problems_list = get_node("ProblemsDialog/List")


func _ready() -> void:
	# The tag row gets a mark beside it: what is typed is checked as it is typed,
	# so a blank or a tag another creature holds shows before the window is kept.
	id_mark = Label.new()
	id_mark.visible = false
	id_edit.get_parent().add_child(id_mark)
	id_edit.connect("text_changed", self, "_on_id_typed")
	name_edit.connect("text_changed", self, "_on_field_changed")
	# The conversation is picked from what the document holds and followed by the
	# button beside the picker, rather than typed.
	conversation_picker.get_popup().connect("id_pressed", self, "_on_conversation_picked")
	conversation_open_button.connect("pressed", self, "_on_conversation_open")
	add_override_button.connect("pressed", self, "_on_add_override")
	close_button.connect("pressed", self, "_on_close")
	problems_button.connect("pressed", self, "_on_problems_pressed")
	problems_dialog.get_ok().text = "Close"
	close_dialog.get_ok().text = "Discard"
	close_dialog.get_cancel().text = "Stay"
	keep_button = close_dialog.add_button("Keep changes", true, "keep")
	fit_dialogs()
	fit_status_bar()
	_size_window()
	_set_window_title("Creature")
	_set_status("No creature is loaded")


#FUNCTION: Load one node
#Params: the tag of the creature to load, and the session another window holds,
#	when the caller has it in hand
#Returns: nothing
#Notes: A tag asked for twice is the node this window already holds: coming back
#	to the row raises the window with the author's typing as it stands rather than
#	filling the form again over it.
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
	_set_window_title("Creature - %s" % id)
	if session == null:
		_clear_form()
		if not read_errors.empty():
			_show_errors(read_errors, "Not loaded: ", "Problems - not loaded")
		else:
			_set_status("No module open - open one from File > Open module...")
		return
	if not session.is_connected("creatures_changed", self, "_on_creatures_changed"):
		session.connect("creatures_changed", self, "_on_creatures_changed")
	if not session.is_connected("changed", self, "_on_session_changed"):
		session.connect("changed", self, "_on_session_changed")
	if not session.is_connected("modified_changed", self, "_on_modified_changed"):
		session.connect("modified_changed", self, "_on_modified_changed")
	# A conversation lives in the regions section, so a place window's edit is what
	# puts a new one in this picker.
	if not session.is_connected("regions_changed", self, "_on_regions_changed"):
		session.connect("regions_changed", self, "_on_regions_changed")
	# The window holds the file's work, so a section window opened afterwards joins
	# this one rather than reading the file over what this window holds unsaved,
	# and the frame keeps it for the run after this window closes.
	set_meta(ItemSession.SESSION_META, session)
	ItemSession.hold(_host(), session)
	modified_label.visible = session.modified
	_refresh_from_tree()
	_set_status("Editing %s" % loaded_id)


#FUNCTION: The file's work when no window holds it
#Returns: the session another window holds for this module, one read from the
#	file here, or null when no module is open or the file cannot be read
#Notes: The module tree opens a creature's window without raising the creatures
#	editor, so this window can be the only one open on the file: it joins the
#	session another window holds - or the frame already keeps for the run - and
#	only when there is none does it read the file. An unreadable file is reported
#	by show_node rather than shown as an empty one.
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
func has_draft() -> bool:
	return draft and session != null


#FUNCTION: Keep what the form holds
#Returns: the problems that stopped it, as a list; empty when the record is in the
#	tree
#Notes: What this window does instead of saving. The form's record is merged into
#	the tree by the session's own rule (ItemSession.keep_creature), so one
#	window's close, another's Save and a rename the document still places cannot
#	disagree.
func keep_draft() -> Array:
	if not has_draft():
		return []
	var errors = []
	var definition = record(errors)
	if not errors.empty():
		return errors
	writing = true
	var done = session.keep_creature(loaded_id, definition)
	writing = false
	if done["refusal"] != "":
		return [done["refusal"]]
	var kept = str(done["kept"])
	if kept != loaded_id:
		loaded_id = kept
		_set_window_title("Creature - %s" % kept)
	session.set_modified(true)
	_refresh_from_tree()
	return []


#FUNCTION: Save the creatures section
#Returns: whether it was written
#Notes: The nodes' own save, one noun over from the items window's: every
#	creature window's typing is kept into the tree first, then the section is
#	gated and written (ItemSession.save_creatures), so a fault elsewhere in the
#	document is reported after the write rather than refusing this record
#	(ModuleEditor.md §8 q12). The tree is read back afterwards, because a write
#	merged with another writer's file is not the tree in hand. The window carries
#	no Save button now that writing the module is the File menu's; this is the
#	entry point the suites drive.
func _on_save() -> bool:
	if session == null:
		_show_errors(["no module is open - open one from File > Open module..."],
			"Not saved: ", "Problems - not saved")
		return false
	var kept = _keep_creature_windows()
	if not kept.empty():
		_show_errors(kept)
		return false
	var saved = session.save_creatures()
	if not saved.ok:
		_show_errors(saved.errors, "Not saved: ", "Problems - not saved")
		return false
	writing = true
	session.open(session.path)
	writing = false
	_refresh_from_tree()
	var note = " (merged with another writer)" if saved.merged else ""
	var rest = saved.get("problems", [])
	if rest.empty():
		_set_status("Saved %s - %d creature(s)%s"
			% [_spelling(session.path), session.creatures().size(), note])
	else:
		_set_status("Saved %s - %d creature(s)%s - %s elsewhere in the document"
			% [_spelling(session.path), session.creatures().size(), note,
				_plural(rest.size(), "problem")])
		_set_problems(rest, "Problems - the rest of the document")
	return true


# Every open window's typing, this one's included, kept into the tree before the
# save writes it: a save is a save of the module in memory, so it merges all of
# them (ItemSession.merge_open_windows), not only the creature windows.
func _keep_creature_windows() -> Array:
	return ItemSession.merge_open_windows(_host(), self)


#FUNCTION: Go
#Notes: What the creatures window calls when it puts the file away. Nothing is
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
	_ask_before_close()
	return false


func _ask_before_close() -> void:
	close_dialog.window_title = "Close the creature window"
	if _node_is_gone():
		close_dialog.dialog_text = ("%s is not in the creatures any more. " +
			"Keeping it puts it back when this window closes.") % loaded_id
		keep_button.text = "Put it back"
	else:
		close_dialog.dialog_text = "This creature has changes the file has not been given."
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
	return session == null or session.creature_index_of(loaded_id) < 0


#FUNCTION: The form from the tree
func _refresh_from_tree() -> void:
	if session == null:
		return
	if session.creature_index_of(loaded_id) < 0:
		close_now()
		return
	populate(session.creature_for(loaded_id), _creature_ids())
	draft = false


# The tags the section holds, for the form's tag check: every tag is a name no
# other creature may take, which is what the session enforces when the window is
# kept.
func _creature_ids() -> Array:
	var ids = []
	for definition in session.creatures():
		if typeof(definition) == TYPE_DICTIONARY:
			ids.append(str(definition.get("id", "")))
	return ids


#FUNCTION: Fill the form
#Params: the record, and the tags the section's other creatures hold
#Notes: Filling is not an edit, so it clears the draft rather than setting it. The
#	genre rows are the record's overrides one each, and a genre the toolset's list
#	does not carry is offered again rather than renamed.
func populate(definition: Dictionary, taken := []) -> void:
	populating = true
	loaded_record = definition.duplicate(true)
	id_own = str(definition.get("id", ""))
	id_taken = taken
	id_edit.text = str(definition.get("id", ""))
	var name = definition.get("name", {})
	name_edit.text = str(name.get("default", ""))
	loaded_conversation = str(definition.get("conversation", ""))
	_fill_conversations()
	extra_genres = []
	for override in name.get("overrides", []):
		var genre = _genre_of(override)
		if genre != "" and not GameGenres.has_id(genre) and not extra_genres.has(genre):
			extra_genres.append(genre)
	_clear_overrides()
	for override in name.get("overrides", []):
		_add_override_row({
			"genre": _genre_of(override),
			"name": str(override.get("value", ""))
		})
	_check_id()
	populating = false


func _clear_form() -> void:
	populating = true
	loaded_record = {}
	id_own = ""
	id_taken = []
	id_edit.text = ""
	name_edit.text = ""
	loaded_conversation = ""
	_fill_conversations()
	extra_genres = []
	_clear_overrides()
	if id_mark != null:
		id_mark.text = ""
		id_mark.visible = false
	populating = false


# What the mark beside the tag says about what is typed: nothing when the tag is
# there and no other creature holds it. The session refuses the same two when the
# window is kept, so the mark is early news rather than the rule. Tags are
# matched exactly: the form writes them lower case, and so do the documents.
func _check_id() -> void:
	if id_mark == null:
		return
	var typed = id_edit.text.strip_edges().to_lower()
	var problem = ""
	if typed == "":
		problem = "tag: missing or empty"
	elif Ids.held(typed, id_taken, id_own):
		problem = "tag: '%s' is already used by another creature" % typed
	id_mark.text = problem
	id_mark.visible = problem != ""


func _on_id_typed(_value = null) -> void:
	_check_id()
	_on_field_changed()


func _genre_of(override) -> String:
	if typeof(override) != TYPE_DICTIONARY:
		return ""
	var genre = override.get("genre", "")
	return str(genre) if typeof(genre) == TYPE_STRING else ""


#FUNCTION: The genre rows
#Notes: A creature's override is a name only, so a row is a genre, a name and a
#	button that takes it away - not the item form's card, which draws a
#	description a creature does not have.
func _add_override_row(record: Dictionary) -> void:
	var row = HBoxContainer.new()
	row.size_flags_horizontal = 3
	var genre = OptionButton.new()
	genre.name = "GenreOption"
	genre.size_flags_horizontal = 3
	var names = GameGenres.ids()
	for extra in extra_genres:
		if not names.has(extra):
			names.append(extra)
	genre.add_item("(choose)")
	for value in names:
		genre.add_item(str(value))
	row.add_child(genre)
	var name = LineEdit.new()
	name.name = "NameEdit"
	name.size_flags_horizontal = 3
	name.placeholder_text = "Name for this genre"
	name.text = str(record.get("name", ""))
	row.add_child(name)
	var remove = Button.new()
	remove.name = "RemoveButton"
	remove.text = "Remove"
	row.add_child(remove)
	overrides_container.add_child(row)
	_select_genre(genre, str(record.get("genre", "")))
	genre.connect("item_selected", self, "_on_field_changed")
	name.connect("text_changed", self, "_on_field_changed")
	remove.connect("pressed", self, "_on_remove_override", [row])
	if not populating:
		_on_field_changed()


func _select_genre(option: OptionButton, genre: String) -> void:
	if genre == "":
		option.select(0)
		return
	for i in range(option.get_item_count()):
		if option.get_item_text(i) == genre:
			option.select(i)
			return
	option.add_item(genre)
	option.select(option.get_item_count() - 1)


#FUNCTION: The conversations the picker offers
#Notes: Every conversation the document holds, by the resref its entry spaces are
#	named by, with "(none)" first for a person with nothing to say. A record naming
#	a conversation the document does not hold - a file written by hand, or one whose
#	spaces have not caught up - keeps the name it has, appended after the ones that
#	are there and marked, rather than being silently renamed.
func _fill_conversations() -> void:
	var resrefs = Conversations.resrefs(session.doc) if session != null else []
	var popup = conversation_picker.get_popup()
	popup.clear()
	popup.add_item("(none)", 0)
	popup.set_item_metadata(0, "")
	var at = 0 if loaded_conversation == "" else -1
	for index in range(resrefs.size()):
		var resref = str(resrefs[index])
		popup.add_item(resref, index + 1)
		popup.set_item_metadata(index + 1, resref)
		if resref == loaded_conversation:
			at = index + 1
	if at < 0:
		at = popup.get_item_count()
		popup.add_item(loaded_conversation, at)
		popup.set_item_metadata(at, loaded_conversation)
	conversation_picker.text = str(popup.get_item_text(at))
	_mark_conversation(resrefs)


# A conversation the document does not hold is marked beside the picker rather
# than rewritten, and there is nowhere for Open to go: the items side's save gate
# refuses the name until the spaces it names are there.
func _mark_conversation(resrefs: Array) -> void:
	var held = loaded_conversation != "" and resrefs.has(loaded_conversation)
	conversation_mark.visible = loaded_conversation != "" and not held
	conversation_open_button.disabled = not held


func _on_conversation_picked(index: int) -> void:
	var popup = conversation_picker.get_popup()
	loaded_conversation = str(popup.get_item_metadata(index))
	conversation_picker.text = str(popup.get_item_text(index))
	_mark_conversation(Conversations.resrefs(session.doc) if session != null else [])
	_on_field_changed()


#FUNCTION: Follow the conversation
#Notes: A conversation is a record of its own, and its window is where its entries
#	are typed and its replies followed. The window is opened beside this one, from
#	the session this window holds, the way the module tree's row opens it.
func _on_conversation_open() -> void:
	if session == null or loaded_conversation == "":
		return
	if not Conversations.holds(session.doc, loaded_conversation):
		_show_errors(["'%s' names no conversation in this document" % loaded_conversation])
		return
	ConversationEditor.open_conversation(_host(), session, loaded_conversation)


func _clear_overrides() -> void:
	for row in overrides_container.get_children():
		overrides_container.remove_child(row)
		row.free()


func _genre_of_row(row: Node) -> String:
	var option = row.get_node("GenreOption")
	var at = option.get_selected()
	if at <= 0:
		return ""
	return option.get_item_text(at)


func _collect_overrides(errors: Array) -> Array:
	var records = []
	var seen = {}
	for row in overrides_container.get_children():
		var genre = _genre_of_row(row)
		if genre == "":
			errors.append("every genre override needs a genre")
			continue
		if seen.has(genre):
			errors.append("two genre overrides use %s" % genre)
			continue
		seen[genre] = true
		var name = row.get_node("NameEdit").text.strip_edges()
		if name == "":
			errors.append("the %s override needs a name" % genre)
			continue
		records.append({"genre": genre, "value": name})
	return records


func _on_add_override() -> void:
	_add_override_row({"genre": "", "name": ""})
	_on_field_changed()


func _on_remove_override(row: Node) -> void:
	overrides_container.remove_child(row)
	row.free()
	_on_field_changed()


#FUNCTION: The record
#Params: an array to report the problems into
#Returns: the record to keep in the tree
#Notes: The form draws part of a definition, so an edit is merged onto the record
#	it was filled from: a key the form does not draw rides through, and a
#	conversation cleared in the form comes out rather than staying empty.
func record(errors: Array) -> Dictionary:
	var id = id_edit.text.strip_edges().to_lower()
	if id == "":
		errors.append("creature tag is required")
	var display_name = name_edit.text.strip_edges()
	if display_name == "":
		errors.append("name is required")
	var overrides = _collect_overrides(errors)
	var definition = loaded_record.duplicate(true)
	definition["id"] = id
	var name = {"default": display_name}
	if not overrides.empty():
		name["overrides"] = overrides
	definition["name"] = name
	var conversation = loaded_conversation
	if conversation == "":
		definition.erase("conversation")
	else:
		definition["conversation"] = conversation
	return definition


#FUNCTION: The tree moved under this window
#Params: the tag of the creature that changed, "" when the whole tree was replaced
#Notes: A change to some other creature is not this window's business. A change to
#	this window's own node while the form holds typing is the one case worth saying
#	out loud, because filling the form from the tree would throw that typing away.
func _on_creatures_changed(id: String) -> void:
	if writing or session == null:
		return
	if id != "" and id != loaded_id:
		return
	_follow_tree()


func _on_session_changed(id: String) -> void:
	if writing or session == null or id != "":
		return
	_follow_tree()


# Conversations are the regions section's spaces, so a place window's edit is what
# puts a new one in this picker. The record's own field is not touched, and the
# fill cannot be read as an edit.
func _on_regions_changed(_id) -> void:
	if writing or session == null:
		return
	_fill_conversations()


func _follow_tree() -> void:
	if has_draft():
		_set_status("%s was changed in another window - closing asks which to keep" % loaded_id)
		return
	_refresh_from_tree()


func _on_field_changed(_value = null) -> void:
	if populating:
		return
	draft = true
	if session != null:
		session.set_modified(true)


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


func fit_dialogs() -> void:
	DialogLayout.fit_all(self)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and is_inside_tree():
		call_deferred("_fit_theme")


func _fit_theme() -> void:
	fit_dialogs()
	fit_status_bar()


func _size_window() -> void:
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


func _host() -> Node:
	var window = get_parent()
	return window.get_parent() if window != null else null


func _spelling(path: String) -> String:
	return UserPath.display(Workspace.display(path))


# What the rest of the document is missing, kept where the Problems button reads
# it. Shown after a save that succeeded: the section this window holds was
# written, and this is what stands in the file elsewhere (ModuleEditor.md §8 q12).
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


func _show_errors(errors: Array, prefix := "Not kept: ", title := "Problems - not kept") -> void:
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
	fit_dialogs()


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
