#PLACE FORM:
#	The rows that show one place of the module document - a region, a location or a
#	space - and take what the author types about it. A region and a location are
#	named and described here; a space is here in full: the id every reference
#	names it by, the actions it runs on arriving, what each is given, whether the
#	module starts in it, the prose a player reads, the choices it offers, the
#	people standing in it and the things placed in it (ModuleSchemas.md §4).
#	The form knows nothing of the document. It is filled from a record and asked
#	for what was made of it, so the window decides what an edit means - which
#	mutation a changed field is, and in what order they have to run - and this file
#	is only how a row is drawn and how it is read back. Nothing is written as the
#	author types: the window asks for the record when the selection moves, before a
#	Save and before the JSON view, which is the moment the items wizard commits its
#	own form.
#	Two things a record has and a widget cannot say round are said round rather than
#	lost: an action the module names that the toolset's list does not carry is
#	appended to the list rather than being rewritten to something the list happens to
#	hold, and a choice whose destination names no space in the module keeps what it
#	says the same way. A placement naming an item or a creature template the module
#	does not define is kept the same way and marked beside its id, since an author may place
#	a thing ahead of its definition. A choice row with neither a label nor a
#	destination is left out rather than refused, the way the items wizard leaves out
#	a new definition with no tag yet, and an action row with no verb picked is left
#	out the same way.
#	A space's arrival is a list rather than one action, and an entry's is the same
#	list, because a room may set a flag, bring somebody in and start a talk as the
#	player walks in, in that order. Each row draws the verb, its parameters and the
#	condition it runs under, and carries the rest of what it was filled from -
#	anything the schema holds that this form has no field for - through untouched, as
#	a choice row carries its own. The condition is drawn by one control wherever one
#	is asked for (condition_field.gd): the same words, the same fields and the same
#	spelling on an action, on a choice and on a reply, so what a condition may ask
#	does not differ between the windows that ask it.
#	Every picker that names another record is a reference, and each one carries an
#	Open button beside it that follows the reference to that record's own window:
#	a choice's destination to the space it leads to (or to the conversation it
#	starts), a placement's item or creature template
#	to the definition's window, and a person's conversation to that conversation's
#	own window. A
#	name no record answers is marked and its Open disabled, since it has nowhere to
#	go; the form says which reference was asked for and the window, which holds the
#	document, opens it. A choice's destination field is as wide as the widest id its
#	menu offers - an id is read whole rather than clipped - but no wider than a
#	third of the row, so what the choice says keeps the rest of it. A definition
#	picker is fitted the same way: as wide as the widest id its own menu offers, and
#	no wider than a third of the row, so the item or conversation it names is read
#	whole rather than cut to a few letters. A quantity box is as wide as the word it
#	says when it is empty, in whatever type it is drawn, so that word is read whole
#	too.
#	A region and a location are named and described here; the rows the form cannot
#	write are shown as values, the way the read-only form showed all of them: the
#	choices that lead here, whether the walk from the start arrives, and the region
#	a location sits in. A count of what a place's children hold is not one of them:
#	the child's own row says it, and the totals are the child's business.
#	A region's window lists the locations it holds and a location's the spaces in
#	it in the same table the Regions window lists regions in (place_table.gd): a
#	heading with the count and the buttons that work on a picked row, then the
#	rows, each saying what the document calls that place and what it holds. A
#	double-click or Enter on a row, or Edit, opens that place's own window, and
#	Remove takes it away; the heading carries the button that makes a new one. The
#	form does not add or remove anything itself - it says what the author asked
#	for on a signal, and the window (which holds the document) decides.
#	A space's people and things are the same table again: the People table shows the
#	tag each person is looked up by and the creature template they were placed from,
#	and the
#	Things table shows each thing placed with what a container holds nested under
#	it. Each row is a door to that placement's own window (placement_editor.gd),
#	where its fields are typed and what it holds is listed in turn, so a person's
#	kit and a container's contents are edited the way the space itself is. Edit, a
#	double-click or Enter opens the picked row's window, Add makes a record and
#	opens it, and Remove takes the picked row away with everything under it. The
#	form adds nothing to the document itself: it says what was asked for on a
#	signal, and the window, which holds the document, does it.
#	The builders are static, so a card of the canvas draws its fields the same way.

extends VBoxContainer

const PlaceTable = preload("res://user_interface/place_table.gd")
const Ids = preload("res://middleware/module/Ids.gd")
const Actions = preload("res://middleware/module/ModuleActions.gd")
const ConditionField = preload("res://user_interface/condition_field.gd")
const PassageBox = preload("res://user_interface/passage_box.gd")

signal changed
# A place under this one was asked for: open its window, add one, or remove it.
# The address is the one the row stands for in the document's arrays.
signal child_opened(child_kind, at)
signal child_added(child_kind)
signal child_removed(child_kind, at)
# A row of a place's table was picked: what the row says, so the window's bar can
# say what Edit will do with it.
signal child_selected(child_kind, at, label)
# A placement was asked for: open a person's or a thing's own window, add one to
# the list, or take one out. The path is the placement's own under the space - the
# list it sits in and its index, alternating to any depth, as in
# [provisions, 0, contents, 1].
signal placement_opened(child_kind, path)
signal placement_added(child_kind)
signal placement_removed(child_kind, path)
# A placement row was picked: what it is called, so the window's bar can say what
# Edit will do with it.
signal placement_selected(child_kind, path, label)
# A picker's Open was asked for: the id is a reference to something else in the
# module - a choice's destination space, an item or a creature template, or a
# conversation - and the window that holds the document opens it.
signal reference_opened(source, id)

# What the form says with nothing selected. The tree is there to be read, so it
# asks for a row rather than showing a place that was never picked.
const NO_SELECTION_TEXT := "Select a region, a location or a space."
# The label column of a row, the width the items wizard's rows use.
const FIELD_WIDTH := 180.0
# The room a picker keeps before it is fitted to the ids its menu offers: a field
# with no starting width would be a word in the row. A choice's destination and a
# definition picker are both fitted from here.
const DESTINATION_WIDTH := 180.0
# How far a row under its own heading is indented.
const INDENT := 12.0
# What a field says in the place of a value the record does not carry.
const NO_ACTION_TEXT := "(no action)"
const NO_DESTINATION_TEXT := "(no destination)"
# What a choice's destination reads as when it opens a conversation rather than
# moving to a space, and what its entry picker says when it opens the first entry.
const TALK_PREFIX := "Talk: "
const FIRST_ENTRY_TEXT := "Opens the first entry"
# A conversation's entry addresses are what two entries of one dialogue are told
# apart by in a document, but a picker shows the words the player will hear - the
# same rule the conversation window's list keeps - so a very long first line is cut.
const ENTRY_LINE_LENGTH := 40
const NO_DEFINITION_TEXT := "(none)"
# What a placement says beside an id the module defines nothing for.
const NOT_IN_MODULE_TEXT := "not in the module"
# The least a quantity box takes.
const QUANTITY_WIDTH := 70.0

# What is being shown: the kind of place, the address the window mutates, and the
# id a space is addressed by. An empty kind means nothing is selected, and the form
# holds no rows at all.
var kind := ""
var at := {}
var id := ""
# What the name or id row is checked against as the author types: the names in use
# at that level, the record's own name (which is not a duplicate of itself), and
# whether the names are matched without case, as the engine matches region and
# location names. The mark beside the row says what is wrong with what is typed;
# the document still has the last word when the window keeps it.
var name_mark = null
var name_row_edit = null
var name_noun := "name"
var name_own := ""
var name_taken := []
var name_folded := false

# The fields the author can change, kept so edited() can read them back. They are
# null for a kind of place, or a row, that does not have one.
var name_edit = null
# A region's and a location's prose. A space's prose is its `text` field.
var description_edit = null
var id_edit = null
# One per action row: {action: OptionButton, params: TextEdit, held: Dictionary,
# line: HBoxContainer}, in the order the actions run. What arriving at a space does
# is a list - a room may set a flag, bring somebody in and start a talk as the
# player walks in - and each row is one of them.
var action_rows = []
# The count beside the Actions heading, so a row added by hand is counted.
var action_count = null
# The verbs an action row is picked from, as they were when the form was filled, so
# a row the author adds offers the same list.
var actions = []
var start_check = null
var text_edit = null
# Where the space stands, and the button that opens the list of locations it could
# stand in. A space's place in the tree is not one of its fields - the document's
# structure holds it, not the record - so the row is a request the window makes of
# the editor rather than a field it writes: what the author picks is held here and
# handed over by edited(), and the editor moves the space through the document's
# own rule when the window is kept.
var location_label = null
var location_button = null
var location_choices = []
var move_to := {}
# One per choice row: {label: LineEdit, destination: OptionButton, goto: String,
# conversation: String, entry: String, entry_picker: OptionButton, mark: Label,
# line: HBoxContainer}, in the order the choices are offered. A row leads either to
# a space or into a conversation, never both: `goto` is a space id while
# `conversation` is empty, and a conversation's resref with the entry it opens on
# (empty for the first) while `goto` is.
var choice_rows = []
# The count beside the Choices heading, so a row added by hand is counted.
var choice_count = null
# The ids a choice's destination is picked from, as they were when the form was
# filled.
var destinations = []
# The conversations a choice may open, each with its entries: {resref: [{id,
# line}]}, the line being the first thing the player hears. What the destination
# picker offers after the spaces, and what an entry picker lists.
var talks = {}
# Every definition picker the form holds - an item, a creature template or a
# conversation -
# as `_picker` built it, so each is fitted to the ids its menu offers.
var picker_rows = []
# Every quantity box the form holds, so each is fitted to the word it says when it
# is empty, in whatever type the app is drawn at.
var quantity_boxes = []
# Every passage box the form holds - a space's text or parameters, a region's or a
# location's description - so its lines are measured again when the type changes.
var passages = []
# Every list of placements the form shows - a space's people and things, or a
# placement's kit or contents - as {kind, table, empty, count, edit, add, remove,
# rows, base}: `rows` is one {path, name, contents, depth} per row in the order the
# table draws them, and `base` is the path the list hangs from in the space.
var placement_tables = []
# The fields of a placement window's own record: a person's tag and words, and the
# picker each reference is chosen from; a thing's item, quantity. They are null for
# the kinds of the record that does not have them.
var tag_edit = null
var creature_picker = null
var placement_name = null
var conversation_picker = null
var item_picker = null
var quantity_edit = null
var takeable_check = null
var hidden_check = null
var appearance_edit = null
# The ids a definition is picked from, as they were when the form was filled: what
# the module defines under items and under creatures.
var definition_ids = {"items": [], "creatures": []}
# The table of the places under this one - a region's locations or a location's
# spaces - and the buttons that work on its picked row. The table is the same
# code the Regions list is (place_table.gd). Null for a space, which holds none.
var child_table = null
var child_edit_button = null
var child_remove_button = null
# The count beside the Locations or Spaces heading.
var child_count = null
# While the form is being filled. A fill is not an edit, and the widgets that
# report every keystroke would otherwise say one had been made - 3.5's CheckBox
# says so even when its state is set from code.
var populating := false


func _ready() -> void:
	# The window is dragged wider and narrower, and a choice's destination and a
	# picker are measured against the room the rows have: the fit follows a resize.
	# The room is the scroll's width - the window's - rather than the form's, which
	# follows what it holds, so fitting a row cannot ask for another fit.
	var room = _room_node()
	if room != null:
		room.connect("resized", self, "_fit_columns")


#FUNCTION: Empty the form
#Notes: The rows go at once and are freed at the end of the frame: what the form
#	holds is what was just asked for, never the row before it as well.
func clear() -> void:
	kind = ""
	at = {}
	id = ""
	name_edit = null
	description_edit = null
	id_edit = null
	name_mark = null
	name_row_edit = null
	name_noun = "name"
	name_own = ""
	name_taken = []
	name_folded = false
	action_rows = []
	action_count = null
	actions = []
	start_check = null
	text_edit = null
	location_label = null
	location_button = null
	location_choices = []
	move_to = {}
	choice_rows = []
	choice_count = null
	destinations = []
	talks = {}
	picker_rows = []
	quantity_boxes = []
	placement_tables = []
	tag_edit = null
	creature_picker = null
	placement_name = null
	conversation_picker = null
	item_picker = null
	quantity_edit = null
	takeable_check = null
	hidden_check = null
	appearance_edit = null
	definition_ids = {"items": [], "creatures": [], "conversations": []}
	child_table = null
	child_edit_button = null
	child_remove_button = null
	child_count = null
	populating = true
	for child in get_children():
		remove_child(child)
		child.queue_free()
	populating = false


#FUNCTION: Say what to pick
func show_placeholder() -> void:
	clear()
	var label = Label.new()
	label.text = NO_SELECTION_TEXT
	label.autowrap = true
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(label)


#FUNCTION: A region's rows
#Params: the region, its address, the locations it holds, and the names the
#	document's regions hold
#Notes: The name and the description are the region's own fields: the name is what
#	the places under it are grouped by, and the description is its prose. The
#	locations it is divided into are rows of their own, each a door to that
#	location's window, with the button that carries the author to a new one. What
#	each location holds is that location's business and its row's second column
#	says it; the region does not add the totals up a second time.
func fill_region(region: Dictionary, address: Dictionary, locations := [],
		region_names := []) -> void:
	clear()
	kind = "region"
	at = address
	populating = true
	name_edit = _name_row("Region", "The name the places under it are grouped by",
		str(region.get("name", "")), region_names, str(region.get("name", "")), true)
	description_edit = _description_row(str(region.get("description", "")),
		"The region's own prose, which the game does not read")
	_children_rows("Locations", "location", locations,
		"What this region is divided into; a row opens that location's window")
	populating = false


#FUNCTION: A location's rows
#Params: the location, the region it sits in, its address, the spaces it holds,
#	and the names its sibling locations hold
func fill_location(region: Dictionary, location: Dictionary, address: Dictionary,
		spaces: Array, location_names := []) -> void:
	clear()
	kind = "location"
	at = address
	populating = true
	name_edit = _name_row("Location",
		"The name a ChangeLocation names this place by, with its region",
		str(location.get("name", "")), location_names, str(location.get("name", "")), true)
	_value_row("Region", "The region this location sits in", _named(region, "(unnamed)"))
	description_edit = _description_row(str(location.get("description", "")),
		"The location's own prose, which the game does not read")
	_children_rows("Spaces", "space", spaces,
		"What is in this location; a row opens that space's window")
	populating = false


#FUNCTION: A space's rows
#Params: the space, its address, and what the document knows about it
#Returns: nothing
#Notes: The context is what the form cannot work out from the record: whether the
#	module starts here, whether a walk from that start arrives, the choices that
#	lead here and the ones this space offers, the ids a destination may name, the
#	actions the toolset's list carries, the item definitions and creature templates a
#	placement may name, the conversations a person may carry, and the entries of
#	each conversation a choice may open. Where the space stands, and the locations
#	it could be moved to, come with it too, since a space's place is the document's
#	and not the record's: the form draws the names it is handed. Everything the
#	regions section holds for a space is here, including the two lists §4 keeps on
#	the space - the people standing in it and the things placed in it - each a list
#	of doors to the placement's own window rather than a form under the table.
func fill_space(space: Dictionary, address: Dictionary, context: Dictionary) -> void:
	clear()
	kind = "space"
	at = address
	id = str(space.get("id", ""))
	populating = true
	definition_ids = {
		"items": context.get("items", []),
		"creatures": context.get("creatures", []),
		"conversations": context.get("conversations", []),
	}
	id_edit = _name_row("Space",
		"The id every choice, every ChangeLocation and every script names this space by",
		id, context.get("ids", []), id, false, "id")
	start_check = _start_row(bool(context["is_start"]))
	_location_row(context.get("locations", []), str(context.get("location", "")))
	text_edit = _text_row(str(space.get("text", "")))
	destinations = context["ids"]
	talks = context.get("conversation_entries", {})
	actions = context.get("actions", [])
	_actions_row(space, context)
	_choices_row(space, context)
	_people_rows(space)
	_things_rows(space)
	_incoming_rows(context["links"]["incoming"])
	_reachableness_row(bool(context["unreachable"]))
	populating = false


#FUNCTION: What the author has made of the record
#Returns: {name, description, fields, options, move}: the name or id as it stands
#	typed, a named place's prose, the fields set_space takes, the choices, and the
#	location the author has asked a space to move to ({} when they have asked for
#	none). A kind of place that has no such field hands back nothing for it.
#Notes: A space's `move` is not one of its fields: the document holds where a space
#	stands, so the window hands the request to the editor, which moves the space
#	through RegionsDocument.move_space. A choice row with neither half filled in is
#	left out - the button was
#	pressed and the row not used - so pressing Add choice and moving on is not a
#	refusal. An action row with no verb picked is left out the same way. A choice
#	with one half written, or an action with a verb and no parameters, is handed over
#	as it stands, and the document refuses it in its own words. The rest of a choice
#	and the rest of an action go back as they came: a key the form draws no field for
#	is not this form's to drop. What the space
#	holds is not read here: a
#	placement is its own record in the session's tree, edited in its own window
#	(placement_editor.gd), so the space's form never writes it.
func edited() -> Dictionary:
	var out = {"name": "", "fields": {}, "options": []}
	if kind == "":
		return out
	if kind == "space":
		out["name"] = _typed(id_edit)
		out["fields"] = {
			"actions": _actions_value(),
			"text": text_edit.text,
			"start": start_check.pressed,
		}
		out["move"] = move_to.duplicate()
		for choice in choice_rows:
			var label = _typed(choice["label"])
			var goto = str(choice["goto"])
			var conversation = str(choice["conversation"])
			if label == "" and goto == "" and conversation == "":
				continue
			# The row draws a choice's two halves and what it asks, and the row it
			# was filled from is the rest of them, so a key the form draws no field
			# for rides through as it came rather than coming off a choice the
			# author only reworded. What the row says and where it leads are this
			# form's own, though, and stated one way: a space's id, or a talk with
			# the entry it opens on - none, its first - and the condition last,
			# which is the order the converter writes a choice in.
			var row_option = choice["held"].duplicate(true)
			row_option["label"] = label
			for key in ["goto", "conversation", "entry", "requires"]:
				row_option.erase(key)
			if conversation != "":
				row_option["conversation"] = conversation
				if str(choice["entry"]) != "":
					row_option["entry"] = str(choice["entry"])
			else:
				row_option["goto"] = goto
			ConditionField.set_condition(row_option, choice["condition"].value())
			out["options"].append(row_option)
		return out
	out["name"] = _typed(name_edit)
	out["description"] = "" if description_edit == null else description_edit.text
	return out


# ============================================================
# The rows
# ============================================================

# One row: the name of the field in its own column, and what the author types or
# reads beside it. The column is what lets a row be read down rather than across.
#FUNCTION: A row to put a field in
#Returns: the row, which the caller adds the field itself to
static func row(form: VBoxContainer, name: String, hint: String) -> HBoxContainer:
	var line = HBoxContainer.new()
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var label = Label.new()
	label.text = name
	label.rect_min_size = Vector2(FIELD_WIDTH, 0)
	label.hint_tooltip = hint
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	line.add_child(label)
	form.add_child(line)
	return line


#FUNCTION: A value beside its field's name
#Returns: the label, so a caller may keep it
static func value(line: HBoxContainer, text: String, hint: String) -> Label:
	var label = Label.new()
	label.text = text
	label.autowrap = true
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	if hint != "":
		label.hint_tooltip = hint
	line.add_child(label)
	return label


#FUNCTION: A field to type in
#Returns: the line edit, for the caller to fill and connect
static func line(line_row: HBoxContainer, text: String, hint: String) -> LineEdit:
	var edit = LineEdit.new()
	edit.text = text
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if hint != "":
		edit.hint_tooltip = hint
	line_row.add_child(edit)
	return edit


#FUNCTION: The name or id row, with its check
#Params: the field's name, its hint, its text, the names in use at its level, the
#	record's own name, whether the names are matched without case, and the noun a
#	message calls the field
#Notes: What is typed is checked as it is typed, and the mark beside the row says
#	what is wrong: empty, or a name another place at that level already holds. The
#	document refuses the same two when the window is kept, so the mark is early
#	news rather than the rule.
func _name_row(name: String, hint: String, text: String, taken := [], own := "",
		fold_case := false, noun := "name") -> LineEdit:
	var row_node = row(self, name, hint)
	var edit = line(row_node, text, "The name as it stands in the document")
	name_mark = Label.new()
	name_mark.visible = false
	row_node.add_child(name_mark)
	name_row_edit = edit
	name_noun = noun
	name_own = own
	name_taken = taken
	name_folded = fold_case
	edit.connect("text_changed", self, "_on_name_typed")
	_check_name()
	return edit


# What the mark beside the name or id row says about what is typed: nothing when
# the name is there and no other place at its level has it.
func _check_name() -> void:
	if name_mark == null:
		return
	var typed = _typed(name_row_edit)
	var problem = ""
	if typed == "":
		problem = "%s: missing or empty" % name_noun
	elif Ids.held(typed, name_taken, name_own, name_folded):
		problem = "%s: '%s' is already used by another %s" % [name_noun, typed, kind]
	name_mark.text = problem
	name_mark.visible = problem != ""


func _on_name_typed(_value = null) -> void:
	_check_name()
	_on_changed()


func _value_row(name: String, hint: String, text: String, value_hint := "") -> void:
	value(row(self, name, hint), text, value_hint)


# A region's or a location's description: prose, so it wraps and scrolls in a box
# the way a space's text does rather than running off one line.
func _description_row(text: String, hint: String) -> TextEdit:
	var edit = TextEdit.new()
	edit.wrap_enabled = true
	edit.size_flags_horizontal = SIZE_EXPAND_FILL
	edit.connect("text_changed", self, "_on_changed")
	row(self, "Description", hint).add_child(edit)
	_fill_passage(edit, text)
	return edit


# A passage rather than a value: a space's prose is paragraphs, so it is a box that
# wraps and scrolls within itself, three lines of the type it is drawn with tall.
func _text_row(text: String) -> TextEdit:
	var edit = TextEdit.new()
	edit.wrap_enabled = true
	edit.size_flags_horizontal = SIZE_EXPAND_FILL
	edit.connect("text_changed", self, "_on_changed")
	row(self, "Text", "What the player reads when they stand here").add_child(edit)
	_fill_passage(edit, text)
	return edit


# The parameters, one to a line: the schema holds them as a list in the order the
# action reads them, and a line each is what a list is on a form. They are strings
# whatever the action makes of them, which is what a ChangeLocation's three place
# names are.
func _params_row(form: VBoxContainer, params) -> TextEdit:
	var edit = TextEdit.new()
	edit.wrap_enabled = true
	edit.size_flags_horizontal = SIZE_EXPAND_FILL
	edit.connect("text_changed", self, "_on_changed")
	row(form, "Parameters", "What the action is given, one to a line, in the order it reads them").add_child(edit)
	_fill_passage(edit, PoolStringArray(_texts(params)).join("\n"))
	return edit


# The app's type is put on the screens above the form when the author changes its
# size, and every passage box measures its lines again: the font a box draws with
# is the theme's, and the engine keeps the measurements it made with the old one.
# (PassageBox says why the text has to go in again rather than the height being
# asked for a second time.)
func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		for edit in passages:
			if is_instance_valid(edit):
				PassageBox.remeasure(edit)


#FUNCTION: Put a passage in its box, and remember the box
#Params: the box, and what it shows
#Returns: nothing
#Notes: The box is in the tree by the time this is called, so the passage is
#	measured in the font the form is drawn with (PassageBox). Remembering it is
#	what lets the theme-change above measure every one of them again.
func _fill_passage(edit: TextEdit, text: String) -> void:
	PassageBox.fill(edit, text)
	passages.append(edit)


# The actions: a heading with the count and the button that adds one, then a row
# each - what it does, what it is given, and the button that takes it out. The order
# is the order the game runs them in, so the rows are in document order.
func _actions_row(space: Dictionary, context: Dictionary) -> void:
	var heading = row(self, "Actions", "What the game runs as the player arrives, in this order")
	action_count = Label.new()
	action_count.mouse_filter = Control.MOUSE_FILTER_STOP
	heading.add_child(action_count)
	var add = Button.new()
	add.text = "Add action"
	add.hint_tooltip = "Adds an action to run on arriving here"
	add.connect("pressed", self, "_on_add_action")
	heading.add_child(add)
	for entry in Actions.list_of(space):
		_add_action_row(str(entry.get("action", "")), entry.get("action_params"), context, entry)
	_refresh_action_count()


# One action row: what the action does, what it is given, and what it asks before
# it runs. A block of its own rather than one line, because the parameters are a
# list and a list is a box of lines - and two actions in a room are two blocks, read
# down rather than across.
#	`held` is the action this row was filled from, which the row keeps so that a key
# it draws no field for goes back as it came (edited()). A row the author adds holds
# nothing.
func _add_action_row(action: String, params, context: Dictionary, held = {}) -> Dictionary:
	var block = VBoxContainer.new()
	block.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(block)
	var picker = OptionButton.new()
	picker.clip_text = true
	picker.size_flags_horizontal = SIZE_EXPAND_FILL
	picker.hint_tooltip = "What the game does on arriving here"
	picker.connect("item_selected", self, "_on_changed")
	_fill_action_picker(picker, action, context.get("actions", []))
	var remove = Button.new()
	remove.text = "Remove"
	remove.hint_tooltip = "Takes this action out"
	var verb_row = row(block, "Action", "The verb, and the button that takes this action out")
	verb_row.add_child(picker)
	verb_row.add_child(remove)
	var edit = _params_row(block, params)
	var condition = ConditionField.new(ConditionField.condition_of(held), FIELD_WIDTH, "Condition",
		"What the action asks of the play-through before it runs")
	condition.connect("changed", self, "_on_changed")
	block.add_child(condition)
	# What the row was filled from, so the keys it does not draw go back as they came
	# rather than being dropped by an action the author only reworded.
	var kept = held.duplicate(true) if typeof(held) == TYPE_DICTIONARY else {}
	var entry = {"action": picker, "params": edit, "condition": condition,
		"line": block, "held": kept}
	action_rows.append(entry)
	remove.connect("pressed", self, "_on_remove_action", [entry])
	_refresh_action_count()
	return entry


# The actions are picked rather than typed, and the list is the actions the game
# dispatches; a module naming one the list does not carry keeps it, appended after
# them, rather than being rewritten behind the author's back.
func _fill_action_picker(picker: OptionButton, action: String, actions: Array) -> void:
	picker.clear()
	var selected = -1
	for known in actions:
		picker.add_item(str(known))
		picker.set_item_metadata(picker.get_item_count() - 1, str(known))
		if str(known) == action:
			selected = picker.get_item_count() - 1
	if selected < 0:
		picker.add_item(NO_ACTION_TEXT if action == "" else action)
		picker.set_item_metadata(picker.get_item_count() - 1, action)
		selected = picker.get_item_count() - 1
	picker.select(selected)


func _start_row(is_start: bool) -> CheckBox:
	var check = CheckBox.new()
	check.text = "The module begins in this space"
	check.pressed = is_start
	check.hint_tooltip = "Flagging one space takes the flag off whatever space had it"
	check.connect("toggled", self, "_on_changed")
	row(self, "Start", "Whether the module begins here").add_child(check)
	return check


#FUNCTION: Where the space stands, and the way to move it somewhere else
#Params: the locations it could stand in, and the name of the one it is in
#Notes: The row is not a field: which region and location hold a space is the
#	document's structure, and the record states no such thing, so nothing here is
#	written into the space. It reads where the space stands and opens a list of the
#	document's locations - a place is named by its region and its name, which is how
#	a ChangeLocation names one too - and what the author picks is handed to the
#	editor, which moves the space with everything placed in it when the window is
#	kept. The location the space already stands in is shown in the list, ticked and
#	unpickable, so that the list says where the space is as well as where it could
#	go. A menu rather than a second dialog: the row is a line like any other, and
#	the whole answer fits in it.
func _location_row(choices: Array, here: String) -> void:
	var line_row = row(self, "Location",
		"The region and location the space stands in - the way a ChangeLocation names it")
	location_label = value(line_row, here, "Where the space stands in the document")
	location_button = MenuButton.new()
	location_button.text = "Move..."
	location_button.hint_tooltip = "Moves the space, and everything placed in it, to another location"
	line_row.add_child(location_button)
	location_choices = choices
	var popup = location_button.get_popup()
	popup.clear()
	for index in range(choices.size()):
		var choice = choices[index]
		popup.add_item(str(choice["label"]), index)
		popup.set_item_metadata(index, choice["at"])
		popup.set_item_disabled(index, bool(choice["here"]))
		popup.set_item_checked(index, bool(choice["here"]))
	popup.connect("id_pressed", self, "_on_location_picked")


# The location the author has asked for: the label reads it back, so a window
# holds where the space is going as well as where it is until it is kept.
func _on_location_picked(index: int) -> void:
	var popup = location_button.get_popup()
	var chosen = popup.get_item_metadata(index)
	if typeof(chosen) != TYPE_DICTIONARY:
		return
	move_to = chosen.duplicate()
	location_label.text = str(popup.get_item_text(index))
	_on_changed()


# The choices: a heading with the count and the button that adds one, then a row
# each - what it says, where it goes, and the button that takes it out. The order
# is the order the player is offered them in, so the rows are in document order.
func _choices_row(space: Dictionary, context: Dictionary) -> void:
	var heading = row(self, "Choices", "What a player can pick here, in the order they are offered")
	choice_count = Label.new()
	choice_count.mouse_filter = Control.MOUSE_FILTER_STOP
	heading.add_child(choice_count)
	var add = Button.new()
	add.text = "Add choice"
	add.hint_tooltip = "Adds a choice to this space"
	add.connect("pressed", self, "_on_add_choice")
	heading.add_child(add)
	for option in _options_of(space):
		_add_choice(str(option.get("label", "")), str(option.get("goto", "")), context, option)
	_refresh_choice_count()
	# The column is fitted once the rows are in and the form has its width, which
	# the fill itself does not wait for.
	call_deferred("_fit_columns")


# One choice row: what it says, where it goes, the button that takes it out, and
# the condition it is offered under. The destination is picked rather than typed: it
# is the id of a space, and a typo in it is a module the game will not load. It is
# drawn as a picker rather than as a word - an option field, its text left-aligned
# with the arrow that says a list opens from it - so the row says what it is before
# it is clicked.
#	A block of its own rather than one line, so that what the choice asks stands
# under it and the rows of a list are read down rather than across; the condition
# is set in under the words, where the choice's own label stands, so a list of
# three openings to the same talk is told apart by reading down it.
#	`held` is the option this row was filled from, which the row keeps so that a key
# it does not draw goes back as it came (edited()). A row the author adds holds
# nothing.
func _add_choice(label: String, goto: String, context: Dictionary, held = {}) -> Dictionary:
	var block = VBoxContainer.new()
	block.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(block)
	var line_row = HBoxContainer.new()
	line_row.size_flags_horizontal = SIZE_EXPAND_FILL
	block.add_child(line_row)
	var spacer = Control.new()
	spacer.rect_min_size = Vector2(INDENT, 0)
	line_row.add_child(spacer)
	var label_edit = LineEdit.new()
	label_edit.text = label
	label_edit.size_flags_horizontal = SIZE_EXPAND_FILL
	label_edit.hint_tooltip = "What the choice says"
	label_edit.connect("text_changed", self, "_on_changed")
	line_row.add_child(label_edit)
	var destination = OptionButton.new()
	destination.clip_text = true
	destination.rect_min_size = Vector2(DESTINATION_WIDTH, 0)
	destination.hint_tooltip = "Where the player is taken when they pick this: " \
		+ "a space in the module, or a conversation it starts"
	line_row.add_child(destination)
	# What a conversation choice opens on: its first entry, or one the author picked
	# by the words a player hears. It shows only for a choice that starts a talk.
	var entry_picker = OptionButton.new()
	entry_picker.clip_text = true
	entry_picker.rect_min_size = Vector2(DESTINATION_WIDTH, 0)
	entry_picker.hint_tooltip = "The entry the talk opens on"
	entry_picker.visible = false
	line_row.add_child(entry_picker)
	var mark = Label.new()
	mark.text = "nowhere"
	mark.hint_tooltip = "No space in this module has this id, so the choice goes nowhere"
	mark.mouse_filter = Control.MOUSE_FILTER_STOP
	line_row.add_child(mark)
	# The destination is a reference to a space, so the row carries the door to it:
	# the window on the space the player is taken to.
	var open = Button.new()
	open.text = "Open"
	open.hint_tooltip = "Opens what this choice leads to in its own window"
	line_row.add_child(open)
	var remove = Button.new()
	remove.text = "Remove"
	remove.hint_tooltip = "Takes this choice out"
	line_row.add_child(remove)
	# What the row was filled from, so the keys it does not draw go back as they
	# came rather than being dropped by a reworded choice.
	var kept = held.duplicate(true) if typeof(held) == TYPE_DICTIONARY else {}
	# What the choice asks before it is offered, drawn where the choice's own words
	# stand: the form's name column is not filled in, so the words are set in under
	# the label rather than beside it.
	var condition = ConditionField.new(ConditionField.condition_of(kept), INDENT, "",
		"What the choice asks of the play-through before it is offered")
	condition.connect("changed", self, "_on_changed")
	block.add_child(condition)
	var choice = {"label": label_edit, "destination": destination, "goto": goto,
		"conversation": str(kept.get("conversation", "")),
		"entry": str(kept.get("entry", "")),
		"entry_picker": entry_picker, "mark": mark, "condition": condition,
		"open": open, "line": block, "held": kept}
	choice_rows.append(choice)
	# The entry picker is fitted like a definition picker: as wide as the words its
	# own menu holds, and no wider than a third of the row.
	picker_rows.append({"picker": entry_picker, "source": "entries"})
	_fill_destinations(choice, context["ids"])
	if str(choice["conversation"]) != "":
		entry_picker.visible = true
		_fill_entries(choice)
	entry_picker.get_popup().connect("id_pressed", self, "_on_entry_picked", [choice])
	open.connect("pressed", self, "_on_destination_open", [choice])
	remove.connect("pressed", self, "_on_remove_choice", [choice])
	_refresh_choice_count()
	return choice


# What a choice may be pointed at: every space in the module, then every
# conversation it holds, then what the record says when that is not one of them. A
# destination naming a space, or a talk naming a conversation, that is not there
# yet is a place to work towards, not a mistake to erase - and a choice with none
# at all says so rather than reading as a space called "". The field keeps the
# picker's own list of items, so the one it shows is the one it picked; each item
# carries where it leads as {kind, id}, a space's kind "space" and a talk's "talk".
func _fill_destinations(choice: Dictionary, ids: Array) -> void:
	var goto = str(choice["goto"])
	var conversation = str(choice["conversation"])
	var destination = choice["destination"]
	destination.clear()
	var at = -1
	for index in range(ids.size()):
		var id = str(ids[index])
		destination.add_item(id, index)
		destination.set_item_metadata(index, {"kind": "space", "id": id})
		if conversation == "" and id == goto:
			at = index
	for resref in talks.keys():
		var index = destination.get_item_count()
		var name = str(resref)
		destination.add_item(TALK_PREFIX + name, index)
		destination.set_item_metadata(index, {"kind": "talk", "id": name})
		if name == conversation:
			at = index
	if at < 0 and conversation != "":
		at = destination.get_item_count()
		destination.add_item(TALK_PREFIX + conversation, at)
		destination.set_item_metadata(at, {"kind": "talk", "id": conversation})
	if at < 0:
		at = destination.get_item_count()
		destination.add_item(NO_DESTINATION_TEXT if goto == "" else goto, at)
		destination.set_item_metadata(at, {"kind": "space", "id": goto})
	destination.selected = at
	destination.get_popup().connect("id_pressed", self, "_on_destination_picked", [choice])
	_mark_destination(choice, ids)


# What the entries of a conversation choice's picker say: the first entry as the
# answer that always exists, then each entry by the words a player hears. An entry
# the record names that the conversation no longer holds is kept as it stands, so
# reworded choices are not silently repointed; the document refuses it on save.
func _fill_entries(choice: Dictionary) -> void:
	var picker = choice["entry_picker"]
	var resref = str(choice["conversation"])
	var entries = talks.get(resref, [])
	picker.clear()
	picker.add_item(FIRST_ENTRY_TEXT, 0)
	picker.set_item_metadata(0, "")
	var at = 0
	for index in range(entries.size()):
		var entry = entries[index]
		var id = str(entry.get("id", ""))
		var line = str(entry.get("line", ""))
		picker.add_item(line if line != "" else id, index + 1)
		picker.set_item_metadata(index + 1, id)
		if id == str(choice["entry"]):
			at = index + 1
	if at == 0 and str(choice["entry"]) != "":
		at = picker.get_item_count()
		picker.add_item(str(choice["entry"]), at)
		picker.set_item_metadata(at, str(choice["entry"]))
	picker.selected = at


#FUNCTION: The room a choice's destination takes
#Notes: The column is as wide as the widest id its menu offers, so a destination is
#	read whole rather than clipped, and stops at a third of the row it sits in, so
#	what the choice says keeps the rest of it. Every row is given the one width,
#	since they are one column. The width is taken from a button holding the widest
#	id with its clipping off rather than added up from a font, so the arrow and the
#	padding are the button's own. A form not laid out yet has no room to fit into
#	and is fitted again on the next frame, or when the window is resized.
func _fit_destinations() -> void:
	if choice_rows.empty():
		return
	var first = choice_rows[0]["destination"]
	var font = first.get_font("font")
	var texts = []
	for choice in choice_rows:
		var picker = choice["destination"]
		for index in range(picker.get_item_count()):
			texts.append(picker.get_item_text(index))
	var widest = ""
	var widest_width = -1.0
	for text in texts:
		var width = font.get_string_size(text).x
		if width > widest_width:
			widest_width = width
			widest = text
	var shown = first.text
	first.clip_text = false
	first.text = widest
	var room = first.get_minimum_size().x
	first.text = shown
	first.clip_text = true
	var across = _room_width()
	if across > 0.0:
		room = min(room, across / 3.0)
	for choice in choice_rows:
		choice["destination"].rect_min_size = Vector2(room, 0)


#FUNCTION: Fit the fields narrowed by what they show
#Notes: A choice's destination and a definition picker are the two fields that
#	hold an id, and an id is what sets their width: both are fitted when the form is
#	filled, when a row is added, and when the window is resized. The quantity box is
#	fitted with them, since its width is the word it says when it is empty rather
#	than a number fixed here.
func _fit_columns() -> void:
	_fit_destinations()
	_fit_pickers()
	_fit_quantities()


#FUNCTION: The room a picker takes
#Notes: A picker is as wide as the widest id its menu offers, as a choice's
#	destination is, and stops at a third of the row it sits in, so what stands
#	beside it - the tag, the name, the quantity - keeps the rest. The width is taken
#	from the button with its clipping off, so the arrow and the well it sits in are
#	the button's own rather than added up from the font. A picker's menu is the
#	same list of ids in every row, so each is fitted to the same text.
func _fit_pickers() -> void:
	var across = _room_width()
	for data in picker_rows:
		var picker = data["picker"]
		var font = picker.get_font("font")
		var widest = ""
		var widest_width = -1.0
		for index in range(picker.get_item_count()):
			var text = picker.get_item_text(index)
			var width = font.get_string_size(text).x
			if width > widest_width:
				widest_width = width
				widest = text
		var shown = picker.text
		picker.clip_text = false
		picker.text = widest
		var room = picker.get_minimum_size().x
		picker.text = shown
		picker.clip_text = true
		if across > 0.0:
			room = min(room, across / 3.0)
		picker.rect_min_size = Vector2(room, 0)


#FUNCTION: The room a quantity box takes
#Notes: The box holds a number or nothing, and when it holds nothing it says
#	"quantity": that word, in the type the box is drawn with, is what its width has
#	to show, so it is not cut to "quantit" when the app is scaled up. The box's own
#	margins and a caret's room are added to the word, and QUANTITY_WIDTH stays the
#	least it takes at any size.
func _fit_quantities() -> void:
	for box in quantity_boxes:
		var font = box.get_font("font")
		var word = font.get_string_size(box.placeholder_text).x
		var margins = box.get_stylebox("normal").get_minimum_size().x
		box.rect_min_size = Vector2(max(QUANTITY_WIDTH, ceil(word + margins + 2.0)), 0)


# The node the rows are laid out in: the scroll the window puts them in, whose width
# is the window's, or nothing when the form is drawn without one.
func _room_node() -> Node:
	var node = get_parent()
	while node != null and not (node is ScrollContainer):
		node = node.get_parent()
	return node


func _room_width() -> float:
	var room = _room_node()
	return room.rect_size.x if room != null else rect_size.x


# A choice whose destination names no space, or whose talk names no conversation,
# says so beside it rather than reading as one that is there. The document keeps it
# - an author may work a space, or a dialogue, ahead of the one it leads to - and
# the rules refuse the save until it names one that exists. Open has nowhere to go
# for the same reason, so it is disabled while the mark is up.
func _mark_destination(choice: Dictionary, ids: Array) -> void:
	var conversation = str(choice["conversation"])
	if conversation != "":
		choice["mark"].visible = not talks.has(conversation)
		choice["mark"].hint_tooltip = "No conversation in this module has this resref, so the choice leads into nothing"
		choice["open"].disabled = not talks.has(conversation)
		return
	var goto = str(choice["goto"])
	var known = goto != "" and ids.has(goto)
	choice["mark"].visible = goto != "" and not known
	choice["mark"].hint_tooltip = "No space in this module has this id, so the choice goes nowhere"
	choice["open"].disabled = not known


# The picker said where the choice leads. A space takes the row to that space; a
# talk starts the conversation, which opens on its first entry until an entry is
# picked, so the entry picker stands beside it from then on.
func _on_destination_picked(index: int, choice: Dictionary) -> void:
	var destination = choice["destination"]
	var picked = destination.get_item_metadata(index)
	var kind = str(picked.get("kind", "")) if typeof(picked) == TYPE_DICTIONARY else "space"
	var id = str(picked.get("id", "")) if typeof(picked) == TYPE_DICTIONARY else str(picked)
	if kind == "talk":
		choice["conversation"] = id
		choice["goto"] = ""
		choice["entry"] = ""
		choice["entry_picker"].visible = true
		_fill_entries(choice)
	else:
		choice["conversation"] = ""
		choice["entry"] = ""
		choice["goto"] = id
		choice["entry_picker"].visible = false
	destination.selected = index
	_mark_destination(choice, destinations)
	_fit_destinations()
	_on_changed()


# The entry picker said which entry the talk opens on; "" is the first one, which
# a file writes by leaving `entry` out.
func _on_entry_picked(index: int, choice: Dictionary) -> void:
	var picker = choice["entry_picker"]
	choice["entry"] = str(picker.get_item_metadata(index))
	picker.selected = index
	_on_changed()


# The Open beside a destination: the window on the space the choice leads to, or on
# the conversation it starts. The form holds no document, so it says which reference
# was asked for and nothing else; the window the form is in finds it and opens it.
func _on_destination_open(choice: Dictionary) -> void:
	var conversation = str(choice["conversation"])
	if conversation != "":
		if talks.has(conversation):
			emit_signal("reference_opened", "conversations", conversation)
		return
	var goto = str(choice["goto"])
	if goto == "" or not destinations.has(goto):
		return
	emit_signal("reference_opened", "destinations", goto)


func _on_add_action() -> void:
	_add_action_row("", [], {"actions": actions})
	_on_changed()


func _on_remove_action(entry: Dictionary) -> void:
	action_rows.erase(entry)
	remove_child(entry["line"])
	entry["line"].queue_free()
	_refresh_action_count()
	_on_changed()


func _refresh_action_count() -> void:
	if action_count == null:
		return
	action_count.text = "none" if action_rows.empty() else str(action_rows.size())


func _on_add_choice() -> void:
	_add_choice("", "", {"ids": destinations})
	_fit_destinations()
	_on_changed()


func _on_remove_choice(choice: Dictionary) -> void:
	choice_rows.erase(choice)
	remove_child(choice["line"])
	choice["line"].queue_free()
	_refresh_choice_count()
	_on_changed()


func _refresh_choice_count() -> void:
	if choice_count == null:
		return
	choice_count.text = "none" if choice_rows.empty() else str(choice_rows.size())


# ============================================================
# What a place holds below it
# ============================================================

# The places under this one - a region's locations or a location's spaces - in
# the table every list of places uses (place_table.gd). The heading carries the
# count and the buttons that work on the picked row: Edit opens the row's own
# window, Add makes a new place here and opens it, Remove takes the picked one
# away. The table picks its first row when it is filled, as the Regions list
# does, so Edit and Remove have a row to stand on. Nothing is added or removed
# here: the buttons say what was asked for and the window, which holds the
# document, does it.
func _children_rows(heading_text: String, child_kind: String, records: Array,
		hint: String) -> void:
	var heading = HBoxContainer.new()
	heading.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(heading)
	var heading_label = Label.new()
	heading_label.text = heading_text
	heading_label.size_flags_horizontal = SIZE_EXPAND_FILL
	heading_label.hint_tooltip = hint
	heading_label.mouse_filter = Control.MOUSE_FILTER_STOP
	heading.add_child(heading_label)
	child_count = Label.new()
	child_count.mouse_filter = Control.MOUSE_FILTER_STOP
	heading.add_child(child_count)
	child_edit_button = Button.new()
	child_edit_button.text = "Edit"
	child_edit_button.hint_tooltip = "Opens the picked " + child_kind + " in its own window"
	heading.add_child(child_edit_button)
	var add = Button.new()
	add.text = "Add " + child_kind
	add.hint_tooltip = "Makes a new " + child_kind + " here and opens its window"
	heading.add_child(add)
	child_remove_button = Button.new()
	child_remove_button.text = "Remove"
	child_remove_button.hint_tooltip = "Takes the picked " + child_kind + " out of the document"
	heading.add_child(child_remove_button)
	var empty = Label.new()
	empty.text = "No %ss yet - press Add %s to make one" % [child_kind, child_kind]
	empty.autowrap = true
	empty.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(empty)
	child_table = PlaceTable.new()
	child_table.size_flags_horizontal = SIZE_EXPAND_FILL
	# A region's and a location's form is short, so the list takes whatever room
	# the form has left rather than stopping at the rows it holds: it runs down to
	# the bottom of the window, as the Regions list fills its pane. A form of few
	# rows still measures its own minimum; this only lets the list grow past it.
	child_table.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(child_table)
	child_table.configure(_child_titles(child_kind), empty.text)
	var rows = []
	for index in range(records.size()):
		var record = records[index]
		if typeof(record) == TYPE_DICTIONARY:
			rows.append({"index": index, "name": _child_text(child_kind, record),
				"contents": _child_contents(child_kind, record)})
	child_table.show_rows(rows)
	empty.visible = rows.empty()
	_refresh_child_count()
	_update_child_buttons()
	child_table.connect("row_selected", self, "_on_child_row_selected", [child_kind, records])
	child_table.connect("row_activated", self, "_on_child_row_activated", [child_kind])
	child_edit_button.connect("pressed", self, "_on_child_edit_pressed", [child_kind])
	add.connect("pressed", self, "_on_child_add_pressed", [child_kind])
	child_remove_button.connect("pressed", self, "_on_child_remove_pressed", [child_kind])


# The two headings of a child table: what the rows are, and what they hold.
func _child_titles(child_kind: String) -> Array:
	if child_kind == "space":
		return ["Space", "Contents"]
	return ["Location", "Spaces"]


# What a child row says it holds: a location its spaces, a space the people
# standing in it and the things placed in it. The same counts the Regions list's
# second column gives a region, so one table reads like the next.
func _child_contents(child_kind: String, record: Dictionary) -> String:
	if child_kind == "space":
		return "%s, %s" % [
			_count_text(_objects_of(record, "occupants").size(), "person", "people"),
			_count_text(_objects_of(record, "provisions").size(), "thing", "things")]
	return _count_text(_objects_of(record, "spaces").size(), "space", "spaces")


# The address of the nth record under the place the form shows: the index is the
# record's own in the document's array, which is what the row stands for.
func _child_at(child_kind: String, index: int) -> Dictionary:
	var address = at.duplicate()
	address["location" if child_kind == "location" else "space"] = index
	return address


# What a child row reads as: a location by its name, a space by its id, and a
# record the document gives neither as what it is missing rather than as blank.
func _child_text(child_kind: String, record: Dictionary) -> String:
	if child_kind == "space":
		return _text_or(record, "id", "(no id)")
	return _text_or(record, "name", "(unnamed location)")


func _on_child_row_selected(index: int, child_kind: String, records: Array) -> void:
	_update_child_buttons()
	if index < 0 or index >= records.size():
		return
	emit_signal("child_selected", child_kind, _child_at(child_kind, index),
		_child_text(child_kind, records[index]))


func _on_child_row_activated(index: int, child_kind: String) -> void:
	if index < 0:
		return
	emit_signal("child_opened", child_kind, _child_at(child_kind, index))


func _on_child_edit_pressed(child_kind: String) -> void:
	var index = child_table.selected_index()
	if index < 0:
		return
	emit_signal("child_opened", child_kind, _child_at(child_kind, index))


func _on_child_add_pressed(child_kind: String) -> void:
	emit_signal("child_added", child_kind)


func _on_child_remove_pressed(child_kind: String) -> void:
	var index = child_table.selected_index()
	if index < 0:
		return
	emit_signal("child_removed", child_kind, _child_at(child_kind, index))


# Edit and Remove work on one row, so they stand and fall with the selection; Add
# needs none.
func _update_child_buttons() -> void:
	var picked = child_table != null and child_table.selected_index() >= 0
	if child_edit_button != null:
		child_edit_button.disabled = not picked
	if child_remove_button != null:
		child_remove_button.disabled = not picked


func _refresh_child_count() -> void:
	if child_count == null:
		return
	child_count.text = "none" if child_table == null or child_table.row_count() == 0 \
		else str(child_table.row_count())


func _count_text(count: int, singular: String, plural: String) -> String:
	return "%d %s" % [count, singular if count == 1 else plural]


#FUNCTION: Following the type
#Notes: A table measured its rows under the type it was filled with; a theme
#	change draws them taller or shorter, so the table is measured again and the
#	form keeps the room it now needs. A choice's destination is fitted against the
#	type too, since an id drawn larger needs more room to be read whole.
func refit() -> void:
	if child_table != null:
		child_table.refit()
	for data in placement_tables:
		if data["table"] != null:
			data["table"].refit()
	_fit_columns()


# ============================================================
# What a space holds (ModuleSchemas.md §4)
# ============================================================

# One list of placements in the table every list uses (place_table.gd), as the
# places under a region or a location are: a heading with the count and the
# buttons that work on a picked row, then the rows. A person reads as the tag the
# module looks them up by and the creature template they were placed from; a thing
# as the
# definition it names and how many, with what a container holds nested under it.
# A row is a door to that placement's own window (placement_editor.gd), where its
# fields are typed and its own list is drawn, so a person's kit and a container's
# contents are edited where they are read rather than in a form under the table.
# Edit, a double-click or Enter opens the picked row's window, Add makes a record
# and opens it, and Remove takes the picked row away with everything under it.
# Nothing is added or removed here: the buttons say what was asked for on a
# signal, and the window, which holds the document, does it.
#	`base` is the path the list hangs from in the space, and `rows` is one
#	{path, name, contents, depth} per row in the order the table draws them,
#	which is what a picked row stands for.
func _placement_list_rows(heading_text: String, placement_kind: String, hint: String,
		empty_text: String, records: Array, base_path: Array) -> Dictionary:
	var heading = HBoxContainer.new()
	heading.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(heading)
	var heading_label = Label.new()
	heading_label.text = heading_text
	heading_label.size_flags_horizontal = SIZE_EXPAND_FILL
	heading_label.hint_tooltip = hint
	heading_label.mouse_filter = Control.MOUSE_FILTER_STOP
	heading.add_child(heading_label)
	var data = {"kind": placement_kind, "table": null, "empty": null, "count": null,
		"edit": null, "add": null, "remove": null, "rows": [], "base": base_path}
	data["count"] = Label.new()
	data["count"].mouse_filter = Control.MOUSE_FILTER_STOP
	heading.add_child(data["count"])
	data["edit"] = Button.new()
	data["edit"].text = "Edit"
	data["edit"].hint_tooltip = "Opens the picked " + placement_kind + " in its own window"
	heading.add_child(data["edit"])
	data["add"] = Button.new()
	data["add"].text = "Add " + placement_kind
	data["add"].hint_tooltip = "Makes a new " + placement_kind + " and opens its window"
	heading.add_child(data["add"])
	data["remove"] = Button.new()
	data["remove"].text = "Remove"
	data["remove"].hint_tooltip = "Takes the picked " + placement_kind + " out, with what it holds"
	heading.add_child(data["remove"])
	var empty = Label.new()
	empty.text = empty_text
	empty.autowrap = true
	empty.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(empty)
	data["empty"] = empty
	var table = PlaceTable.new()
	table.size_flags_horizontal = SIZE_EXPAND_FILL
	# A list takes whatever room the form has left rather than stopping at the
	# rows it holds, as the Regions list fills its pane; a form of few rows still
	# measures its own minimum.
	table.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(table)
	var titles = ["Person", "Template"] if placement_kind == "person" \
		else ["Thing", "Quantity"]
	table.configure(titles, empty_text, 100)
	data["table"] = table
	placement_tables.append(data)
	_fill_placement_table(data, records)
	table.connect("row_selected", self, "_on_placement_row_selected", [data])
	table.connect("row_activated", self, "_on_placement_row_activated", [data])
	data["edit"].connect("pressed", self, "_on_placement_edit", [data])
	data["add"].connect("pressed", self, "_on_placement_add", [data])
	data["remove"].connect("pressed", self, "_on_placement_remove", [data])
	return data


# The people standing here, and the things placed in the space itself. Each is a
# list of doors: the person's kit and the container's contents are edited in the
# window the row opens, in the same table again.
func _people_rows(space: Dictionary) -> void:
	_placement_list_rows("People", "person",
		"Who is standing here; the tag is what the module's own scripts look them up by",
		"No people yet - press Add person to place one",
		_objects_of(space, "occupants"), ["occupants"])


func _things_rows(space: Dictionary) -> void:
	_placement_list_rows("Things", "thing",
		"What is placed here; a container holds its own, nested under it",
		"No things yet - press Add thing to place one",
		_objects_of(space, "provisions"), ["provisions"])


#FUNCTION: A placement's rows
#Params: whether it is a person or a thing, the record, its address (the space and
#	the path in it), and what a picker may name
#Returns: nothing
#Notes: A person is the tag the module places them under, the creature template
#	they were made from, the words the placement carries over it, and their kit; a
#	thing is the item definition it names, how many, whether a player may carry it
#	off, and what it holds. What a placement holds is a list of placements in turn,
#	drawn in the same table as a space's own, and each of those rows opens its own
#	window.
func fill_placement(placement_kind: String, record: Dictionary, address: Dictionary,
		context: Dictionary) -> void:
	clear()
	kind = placement_kind
	at = address
	populating = true
	definition_ids = {
		"items": context.get("items", []),
		"creatures": context.get("creatures", []),
		"conversations": context.get("conversations", []),
	}
	var path = address.get("path", [])
	if kind == "person":
		# The tag is marked as it is typed, like a region's or a space's name: a
		# tag names one person across the module (ModuleSchemas.md §7 q10), so
		# one another placement holds is refused by the document on keep, and
		# the mark says so first. The record's own tag is not another's.
		tag_edit = _name_row("Tag", "The tag the module places this person under",
			str(record.get("id", "")), context.get("people", {}).keys(),
			str(record.get("id", "")), false, "tag")
		tag_edit.placeholder_text = "tag"
		creature_picker = _picker(row(self, "Template",
			"The creature template this person was placed from"), "creatures",
			str(record.get("creature", "")))
		placement_name = line(row(self, "Name",
			"What a player is shown; blank for the definition's own name"),
			_string_or(record, "name", ""), "What a player is shown")
		placement_name.placeholder_text = "as the placement names them"
		placement_name.connect("text_changed", self, "_on_changed")
		conversation_picker = _picker(row(self, "Conversation",
			"The conversation this person carries, by the resref its spaces are named by"),
			"conversations", _string_or(record, "conversation", ""))
		appearance_edit = line(row(self, "Appearance",
			"What the source says they look like, where that is more than a name"),
			_string_or(record, "appearance", ""), "What the source says they look like")
		appearance_edit.placeholder_text = "what the source says they look like"
		appearance_edit.connect("text_changed", self, "_on_changed")
		hidden_check = _hidden_row(bool(record.get("hidden", false)))
		_placement_list_rows("Kit", "thing", "Something this person starts holding",
			"Nothing carried yet - press Add thing to give them something",
			_objects_of(record, "provisions"), path + ["provisions"])
	else:
		item_picker = _picker(row(self, "Item",
			"The item definition this placement names"), "items",
			str(record.get("id", "")))
		quantity_edit = _quantity_row(record.get("quantity"))
		takeable_check = _takeable_row(bool(record.get("takeable", false)))
		_placement_list_rows("Contents", "thing", "What this one holds, nested",
			"Nothing inside it yet - press Add thing to put something in",
			_objects_of(record, "contents"), path + ["contents"])
	populating = false
	call_deferred("_fit_columns")


#FUNCTION: What the author has made of one placement
#Returns: {fields}: the keys the record takes from its own rows - a person's id,
#	creature template and, when written, name and conversation; a thing's id,
#	quantity and
#	takeable
#Notes: A word left blank is left out, so the window erases it from the record
#	rather than writing an empty one. A quantity that is not a whole number is
#	handed over as it stands and the document refuses it in its own words. A thing
#	nobody may pick up states nothing: `takeable` is written where the box is
#	ticked and erased where it is not, so unticking it is how an author puts a
#	thing down again. What the placement holds is not read here: that list is the
#	session tree's own, added to and taken out of by the windows the rows open.
func placement_edited() -> Dictionary:
	var fields = {}
	if kind == "person":
		fields["id"] = _typed(tag_edit)
		fields["creature"] = str(creature_picker["id"])
		var named = _typed(placement_name)
		var conversation = str(conversation_picker["id"])
		if named != "":
			fields["name"] = named
		if conversation != "":
			fields["conversation"] = conversation
		var appearance = _typed(appearance_edit)
		if appearance != "":
			fields["appearance"] = appearance
		if hidden_check != null and hidden_check.pressed:
			fields["hidden"] = true
	elif kind == "thing":
		fields["id"] = str(item_picker["id"])
		var quantity = _typed(quantity_edit)
		if quantity != "":
			fields["quantity"] = int(quantity) if quantity.is_valid_integer() else quantity
		if takeable_check != null and takeable_check.pressed:
			fields["takeable"] = true
	return {"fields": fields}


# The table of one list: every thing at the depth it sits at, each table row's
# index being its place in `rows`, which is what the table reports when it is
# picked. A person's list is flat: their kit is in their own window.
func _fill_placement_table(data: Dictionary, records: Array) -> void:
	var rows = []
	_flatten_placements(str(data["kind"]), records, data["base"], 1, rows)
	data["rows"] = rows
	var table_rows = []
	for index in range(rows.size()):
		table_rows.append({"index": index, "name": rows[index]["name"],
			"contents": rows[index]["contents"], "depth": rows[index]["depth"]})
	if data["kind"] == "thing":
		data["table"].show_nested_rows(table_rows)
	else:
		data["table"].show_rows(table_rows)
	data["empty"].visible = rows.empty()
	data["count"].text = "none" if rows.empty() else str(rows.size())
	_update_placement_buttons(data)


func _flatten_placements(kind: String, records: Array, base_path: Array, depth: int,
		out: Array) -> void:
	for index in range(records.size()):
		var record = records[index]
		if typeof(record) != TYPE_DICTIONARY:
			continue
		var path = base_path + [index]
		out.append({"path": path, "name": _placement_text(kind, record),
			"contents": _placement_note(kind, record), "depth": depth})
		if kind == "thing":
			_flatten_placements(kind, _objects_of(record, "contents"),
				path + ["contents"], depth + 1, out)


# What a row of a list of placements reads as: a person by the tag the module
# placed them under, a thing by the definition it names, and a record the author
# has not filled in yet as what it is missing rather than as blank.
func _placement_text(kind: String, record: Dictionary) -> String:
	var id = str(record.get("id", ""))
	if kind == "person":
		return id if id != "" else "(no tag)"
	return id if id != "" else "(no item)"


# What the row's second column says: the creature template a person was placed
# from, and
# how many of a thing the placement is.
func _placement_note(kind: String, record: Dictionary) -> String:
	if kind == "person":
		var creature = str(record.get("creature", ""))
		return creature if creature != "" else NO_DEFINITION_TEXT
	return _quantity_text(record.get("quantity"))


func _on_placement_row_selected(index: int, data: Dictionary) -> void:
	_update_placement_buttons(data)
	if index < 0 or index >= data["rows"].size():
		return
	var row = data["rows"][index]
	emit_signal("placement_selected", str(data["kind"]), row["path"], str(row["name"]))


func _on_placement_row_activated(index: int, data: Dictionary) -> void:
	_open_placement_row(index, data)


func _on_placement_edit(data: Dictionary) -> void:
	_open_placement_row(data["table"].selected_index(), data)


func _open_placement_row(index: int, data: Dictionary) -> void:
	if index < 0 or index >= data["rows"].size():
		return
	emit_signal("placement_opened", str(data["kind"]), data["rows"][index]["path"])


func _on_placement_add(data: Dictionary) -> void:
	emit_signal("placement_added", str(data["kind"]))


func _on_placement_remove(data: Dictionary) -> void:
	var index = data["table"].selected_index()
	if index < 0 or index >= data["rows"].size():
		return
	emit_signal("placement_removed", str(data["kind"]), data["rows"][index]["path"])


# Edit and Remove work on one row, so they stand and fall with the selection; Add
# needs none.
func _update_placement_buttons(data: Dictionary) -> void:
	var picked = data["table"] != null and data["table"].selected_index() >= 0
	if data["edit"] != null:
		data["edit"].disabled = not picked
	if data["remove"] != null:
		data["remove"].disabled = not picked


# A quantity as it is typed: the number the record holds, or nothing, in a box
# fitted to the word it says when it is empty (see _fit_quantities).
func _quantity_row(value) -> LineEdit:
	var edit = line(row(self, "Quantity", "How many; blank for as the definition says"),
		_quantity_text(value), "How many; blank for as the definition says")
	edit.placeholder_text = "quantity"
	edit.rect_min_size = Vector2(QUANTITY_WIDTH, 0)
	edit.connect("text_changed", self, "_on_changed")
	quantity_boxes.append(edit)
	return edit


# Whether a player may pick this thing up: a box, and nothing where it is unticked
# (ModuleSchemas.md §4, `takeable`). The converted module's own answer is on it -
# what the source held inside something is a player's to carry, and what the area
# placed stands where it is - so the box is how an author changes their mind about
# one placement rather than how the flag is put there in the first place.
func _takeable_row(value: bool) -> CheckBox:
	var check = CheckBox.new()
	check.text = "A player may pick this up"
	check.pressed = value
	check.hint_tooltip = ("Unticked, the thing stands where it is: a room offers Take " +
		"on what the module says is a player's to carry")
	check.connect("toggled", self, "_on_changed")
	row(self, "Takeable", "Whether a player may carry this thing off").add_child(check)
	return check


# Whether the room names this person among the people standing here: a box, and
# nothing where it is unticked (ModuleSchemas.md §4, `hidden`). They are standing
# here all the same - their talk is still offered, a talk with them still begins,
# and a condition asking for them by `occupant` still holds - so the box is about
# what the room says and not about who is present. The converted module's own
# answer is on it: Ariel's spawn script makes her permanently invisible, and the
# source's own notice script has her speak before she is seen.
func _hidden_row(value: bool) -> CheckBox:
	var check = CheckBox.new()
	check.text = "Not named among the people here"
	check.pressed = value
	check.hint_tooltip = ("Ticked, the room's own lines say nothing about them; their talk " +
		"is still offered and a condition asking for them still holds")
	check.connect("toggled", self, "_on_changed")
	row(self, "Hidden", "Whether the room names this person among the people here").add_child(check)
	return check


# A definition picked rather than typed: an item or a creature template, by the ids
# the
# module defines, with what the record says beyond them kept and marked. A
# conversation is picked the same way, by the resrefs the document's entry spaces
# name: the field is a reference to a group of spaces elsewhere, so it is chosen
# from what is there rather than typed. Each of the three is a reference to a
# record with a window of its own, so each picker carries an Open button beside
# it: the item's or the creature template's own window, or the conversation's
# first entry.
# Like a choice's destination, the field is drawn as a picker - its text on the
# left and the arrow that says a list opens from it - rather than as a word.
func _picker(line_row: HBoxContainer, source: String, id: String) -> Dictionary:
	var picker = OptionButton.new()
	picker.clip_text = true
	# A picker is what Edit puts the cursor on, so it takes focus and opens from the
	# keyboard as a button does.
	picker.focus_mode = Control.FOCUS_ALL
	picker.rect_min_size = Vector2(DESTINATION_WIDTH, 0)
	var hints = {
		"items": "The item definition this placement names",
		"creatures": "The creature template this person was placed from",
		"conversations": "The conversation this person carries, by the resref its spaces are named by",
	}
	picker.hint_tooltip = str(hints.get(source, ""))
	var mark = Label.new()
	mark.text = NOT_IN_MODULE_TEXT
	mark.hint_tooltip = "This module defines nothing with this id"
	mark.mouse_filter = Control.MOUSE_FILTER_STOP
	var open = Button.new()
	open.text = "Open"
	open.hint_tooltip = _open_hint(source)
	var data = {"picker": picker, "source": source, "id": id, "mark": mark, "open": open}
	line_row.add_child(picker)
	line_row.add_child(mark)
	line_row.add_child(open)
	picker_rows.append(data)
	_fill_picker(data)
	picker.get_popup().connect("id_pressed", self, "_on_picker_picked", [data])
	open.connect("pressed", self, "_on_reference_open", [data])
	return data


# What Open does for a source: the words a reader of the tooltip is given.
func _open_hint(source: String) -> String:
	if source == "items":
		return "Opens this item definition in its own window"
	if source == "creatures":
		return "Opens this creature template in its own window"
	if source == "conversations":
		return "Opens this conversation in its own window"
	return ""


func _fill_picker(data: Dictionary) -> void:
	var ids = definition_ids.get(data["source"], [])
	var picker = data["picker"]
	picker.clear()
	var at = -1
	# A conversation may be cleared - a person with nothing to say carries none -
	# so its picker always offers the empty answer first. An item or a creature
	# template is
	# what the placement was made from, so there is no empty answer to offer it.
	var offset = 0
	if data["source"] == "conversations":
		picker.add_item(NO_DEFINITION_TEXT, 0)
		picker.set_item_metadata(0, "")
		offset = 1
		if str(data["id"]) == "":
			at = 0
	for index in range(ids.size()):
		picker.add_item(str(ids[index]), index + offset)
		picker.set_item_metadata(index + offset, str(ids[index]))
		if str(ids[index]) == str(data["id"]):
			at = index + offset
	if at < 0:
		at = picker.get_item_count()
		picker.add_item(NO_DEFINITION_TEXT if str(data["id"]) == "" else str(data["id"]), at)
		picker.set_item_metadata(at, str(data["id"]))
	picker.selected = at
	_mark_picker(data)


# An id this module defines nothing for is marked beside the id it names rather
# than rewritten: an author may place a thing ahead of its definition, and the
# save reports it while the placement is being worked on. Open has no window to
# raise for it, so it waits until the definition is there.
func _mark_picker(data: Dictionary) -> void:
	var id = str(data["id"])
	var ids = definition_ids.get(data["source"], [])
	var known = id != "" and ids.has(id)
	data["mark"].visible = id != "" and not known
	data["open"].disabled = not known


func _on_picker_picked(index: int, data: Dictionary) -> void:
	var picker = data["picker"]
	data["id"] = str(picker.get_item_metadata(index))
	picker.selected = index
	_mark_picker(data)
	_on_changed()


# The Open beside a picker: the id is a reference to a record with a window of
# its own, and the form says which one was asked for. A dangling id - the empty
# answer, or a name the appended item kept rather than rewriting - has no window
# to open and its button is disabled, so nothing is said for one.
func _on_reference_open(data: Dictionary) -> void:
	var id = str(data["id"])
	if id == "" or not definition_ids.get(data["source"], []).has(id):
		return
	emit_signal("reference_opened", str(data["source"]), id)


# The choices that lead here, indented under their own heading: they belong to
# other spaces and are shown rather than edited.
func _incoming_rows(links: Array) -> void:
	_value_row("Points here", "Every choice anywhere in the module that leads to this space",
		"nothing" if links.empty() else str(links.size()))
	for link in links:
		var label = _text_or(link, "label", "")
		var text = str(link.get("id", "")) if label == "" else "%s: %s" % [str(link.get("id", "")), label]
		_indented(text, "The space that offers it, and the choice it offers")


func _reachableness_row(unreachable: bool) -> void:
	if not unreachable:
		return
	_value_row("Reachableness", "Whether the walk from the start space arrives here",
		"nothing reaches it", "No choice and no ChangeLocation leads here from the start")


# A row under the field name rather than beside one: a list indented under its own
# heading reads as a list rather than as a row of the form.
func _indented(text: String, hint: String) -> void:
	var line_row = HBoxContainer.new()
	line_row.size_flags_horizontal = SIZE_EXPAND_FILL
	var spacer = Control.new()
	spacer.rect_min_size = Vector2(FIELD_WIDTH, 0)
	line_row.add_child(spacer)
	add_child(line_row)
	value(line_row, text, hint)


# ============================================================
# Readings
# ============================================================

func _on_changed(_value = null) -> void:
	if populating:
		return
	emit_signal("changed")


func _typed(edit) -> String:
	return "" if edit == null else edit.text.strip_edges()


# The actions as the document holds them, in the order the rows stand: a list of
# {action, action_params}, each with what its condition asks and the rest of what
# it was filled from put back as it came. A row whose picker says no action is left
# out, the way a choice row with neither half filled in is: the button was pressed
# and the row not used. A row with a verb and no parameters is handed over as it
# stands, and the document refuses it in its own words. A condition asking nothing
# is left out of the record rather than written empty, so an action that asks
# nothing reads as one.
func _actions_value() -> Array:
	var out = []
	for entry in action_rows:
		var verb = _action_of(entry)
		if verb == "":
			continue
		var action = entry["held"].duplicate(true)
		action["action"] = verb
		action["action_params"] = _lines_of(entry["params"])
		ConditionField.set_condition(action, entry["condition"].value())
		out.append(action)
	return out


# What one action row's picker says: the verb it picked, or "" where it says no
# action at all.
func _action_of(entry: Dictionary) -> String:
	var picker = entry["action"]
	if picker == null or picker.get_item_count() == 0:
		return ""
	return str(picker.get_item_metadata(picker.get_selected()))


# The parameters as a list of strings: the box holds one to a line, and a blank
# line at the end is the newline that ends the last one rather than a parameter.
func _lines_of(edit) -> Array:
	var lines = []
	if edit != null:
		for text in edit.text.split("\n"):
			lines.append(str(text))
	while not lines.empty() and lines[lines.size() - 1] == "":
		lines.pop_back()
	return lines


func _texts(params) -> Array:
	var texts = []
	if typeof(params) != TYPE_ARRAY:
		return texts
	for value in params:
		texts.append(str(value))
	return texts


func _options_of(space: Dictionary) -> Array:
	return _objects_of(space, "options")


# The objects of a list a record holds, in order: a malformed entry is passed over
# rather than drawn as a row of nothing.
func _objects_of(record: Dictionary, key: String) -> Array:
	var value = record.get(key)
	if typeof(value) != TYPE_ARRAY:
		return []
	var rows = []
	for entry in value:
		if typeof(entry) == TYPE_DICTIONARY:
			rows.append(entry)
	return rows


# A string a record holds, or "" where it says nothing: the box a placement's name
# or conversation is typed in reads its own emptiness, not the form's fallback.
func _string_or(record: Dictionary, key: String, fallback: String) -> String:
	var held = record.get(key)
	return held if typeof(held) == TYPE_STRING else fallback


# A quantity as typed: the number a placement holds, or "" where it says nothing.
# A file's count reads back as a float (JSON numbers parse as floats in 3.5), so a
# whole one is shown as an int rather than as "2.0".
func _quantity_text(value) -> String:
	if typeof(value) == TYPE_INT:
		return str(value)
	if typeof(value) == TYPE_REAL:
		return str(int(value)) if value == int(value) else str(value)
	return ""


func _named(record: Dictionary, fallback: String) -> String:
	return _text_or(record, "name", fallback)


func _text_or(record: Dictionary, key: String, fallback: String) -> String:
	var held = record.get(key)
	if typeof(held) != TYPE_STRING or held == "":
		return fallback
	return held
