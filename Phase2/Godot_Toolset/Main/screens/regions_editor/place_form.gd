#PLACE FORM:
#	The rows that show one place of the module document - a region, a location or a
#	space - and take what the author types about it. A region and a location are
#	named and described here; a space is here in full: the id every reference
#	names it by, the action it runs, what the action is given, whether the module
#	starts in it, the prose a player reads, the choices it offers, the people
#	standing in it and the things placed in it (ModuleSchemas.md §4).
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
#	says the same way. A placement naming an item or a creature the module does not
#	define is kept the same way and marked beside its id, since an author may place
#	a thing ahead of its definition. A row the author has not filled in at all - a
#	choice with neither a label nor a destination, a person with no tag - is left
#	out rather than refused, the way the items wizard leaves out a new definition
#	with no tag yet.
#	Every picker that names another record is a reference, and each one carries an
#	Open button beside it that follows the reference to that record's own window:
#	a choice's destination to the space it leads to, a placement's item or creature
#	to the definition's window, and a person's conversation to its first entry. A
#	name no record answers is marked and its Open disabled, since it has nowhere to
#	go; the form says which reference was asked for and the window, which holds the
#	document, opens it.
#	A region and a location are named and described here; the rows the form cannot
#	write are shown as values, the way the read-only form showed all of them: the
#	counts, the choices that lead here, and the region a location sits in.
#	A region's window lists the locations it holds and a location's the spaces in
#	it in the same table the Regions window lists regions in (place_table.gd): a
#	heading with the count and the buttons that work on a picked row, then the
#	rows, each saying what the document calls that place and what it holds. A
#	double-click or Enter on a row, or Edit, opens that place's own window, and
#	Remove takes it away; the heading carries the button that makes a new one. The
#	form does not add or remove anything itself - it says what the author asked
#	for on a signal, and the window (which holds the document) decides.
#	The builders are static, so a card of the canvas draws its fields the same way.

extends VBoxContainer

const PlaceTable = preload("res://user_interface/place_table.gd")

signal changed
# A place under this one was asked for: open its window, add one, or remove it.
# The address is the one the row stands for in the document's arrays.
signal child_opened(child_kind, at)
signal child_added(child_kind)
signal child_removed(child_kind, at)
# A row of a place's table was picked: what the row says, so the window's bar can
# say what Edit will do with it.
signal child_selected(child_kind, at, label)
# A picker's Open was asked for: the id is a reference to something else in the
# module - a choice's destination space, an item or a creature definition, or a
# conversation - and the window that holds the document opens it.
signal reference_opened(source, id)

# What the form says with nothing selected. The tree is there to be read, so it
# asks for a row rather than showing a place that was never picked.
const NO_SELECTION_TEXT := "Select a region, a location or a space."
# The label column of a row, the width the items wizard's rows use.
const FIELD_WIDTH := 180.0
# The room a space's prose, or a list of parameters, is given before it scrolls
# within itself.
const TEXT_HEIGHT := 72.0
# The room a choice's destination keeps for itself: the ids are long, and the
# button clips rather than widening with every id in the module.
const DESTINATION_WIDTH := 180.0
# How far a row under its own heading is indented.
const INDENT := 12.0
# What a field says in the place of a value the record does not carry.
const NO_ACTION_TEXT := "(no action)"
const NO_DESTINATION_TEXT := "(no destination)"
const NO_DEFINITION_TEXT := "(none)"
# What a placement says beside an id the module defines nothing for.
const NOT_IN_MODULE_TEXT := "not in the module"
# The label columns of a person's own rows, and the width of a quantity box.
const NAME_WIDTH := 60.0
const CONVERSATION_WIDTH := 100.0
const QUANTITY_WIDTH := 70.0

# What is being shown: the kind of place, the address the window mutates, and the
# id a space is addressed by. An empty kind means nothing is selected, and the form
# holds no rows at all.
var kind := ""
var at := {}
var id := ""

# The fields the author can change, kept so edited() can read them back. They are
# null for a kind of place, or a row, that does not have one.
var name_edit = null
# A region's and a location's prose. A space's prose is its `text` field.
var description_edit = null
var id_edit = null
var action_option = null
var params_edit = null
var start_check = null
var text_edit = null
# One per choice row: {label: LineEdit, destination: MenuButton, goto: String,
# line: HBoxContainer}, in the order the choices are offered.
var choice_rows = []
# The count beside the Choices heading, so a row added by hand is counted.
var choice_count = null
# The ids a choice's destination is picked from, as they were when the form was
# filled.
var destinations = []
# One per person standing here: {record, tag: LineEdit, creature: picker data,
# name: LineEdit, conversation: LineEdit, things: Array (thing rows), lines: Array
# (the widgets to take away with them)}.
var occupant_rows = []
# Every thing placed in the space or inside another thing, at any depth:
# {record, item: picker data, quantity: LineEdit, contents: Array, siblings: Array,
# line: HBoxContainer}.
var thing_rows = []
# The things placed in the space itself, which edited() reads as the space's
# provisions. A person's kit is each person row's `things` array.
var space_things = []
# The count beside the People heading.
var occupant_count = null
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
	action_option = null
	params_edit = null
	start_check = null
	text_edit = null
	choice_rows = []
	choice_count = null
	destinations = []
	occupant_rows = []
	thing_rows = []
	space_things = []
	occupant_count = null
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
#Params: the region, its address, how much is under it, and the locations it holds
#Notes: The name and the description are the region's own fields: the name is what
#	the places under it are grouped by, and the description is its prose. The
#	locations it is divided into are rows of their own, each a door to that
#	location's window, with the button that carries the author to a new one.
func fill_region(region: Dictionary, address: Dictionary, counts: Dictionary,
		locations := []) -> void:
	clear()
	kind = "region"
	at = address
	populating = true
	name_edit = _name_row("Region", "The name the places under it are grouped by",
		str(region.get("name", "")))
	description_edit = _description_row(str(region.get("description", "")),
		"The region's own prose, which the game does not read")
	_children_rows("Locations", "location", locations,
		"What this region is divided into; a row opens that location's window")
	_value_row("Spaces", "How many spaces those locations hold between them", str(counts["spaces"]))
	populating = false


#FUNCTION: A location's rows
#Params: the location, the region it sits in, its address, and the spaces it holds
func fill_location(region: Dictionary, location: Dictionary, address: Dictionary,
		spaces: Array) -> void:
	clear()
	kind = "location"
	at = address
	populating = true
	name_edit = _name_row("Location",
		"The name a ChangeLocation names this place by, with its region",
		str(location.get("name", "")))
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
#	actions the toolset's list carries, the item and creature definitions a
#	placement may name, the conversations a person may carry, and the kit and
#	holdings a space or a person carries. Everything the regions section holds for a
#	space is here, including the two lists §4 keeps on the space: the people
#	standing in it, each with their own kit, and the things placed in it, nested as
#	deep as the contents go.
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
		"The id every choice, every ChangeLocation and every script names this space by", id)
	action_option = _action_row(str(space.get("action", "")), context["actions"])
	params_edit = _params_row(space.get("action_params"))
	start_check = _start_row(bool(context["is_start"]))
	text_edit = _text_row(str(space.get("text", "")))
	destinations = context["ids"]
	_choices_row(space, context)
	_people_rows(space)
	_things_rows(space)
	_incoming_rows(context["links"]["incoming"])
	_reachableness_row(bool(context["unreachable"]))
	populating = false


#FUNCTION: What the author has made of the record
#Returns: {name, description, fields, options, occupants, provisions}: the name
#	or id as it stands typed, a named place's prose, the fields set_space takes,
#	the choices, and the two lists set_placed takes. A kind of place that has no
#	such field hands back nothing for it.
#Notes: A choice row with neither half filled in is left out - the button was
#	pressed and the row not used - so pressing Add choice and moving on is not a
#	refusal. A person row with no tag and no creature, and a thing row with no
#	definition, no quantity and nothing inside it, are left out the same way. A row
#	with one half written is handed over as it stands, and the document refuses it
#	in its own words. The rest of a choice goes back as it came: a `requires` the
#	form does not draw is not this form's to drop. Each row keeps the record it was
#	built from, so a key the form does not draw rides through the edit.
func edited() -> Dictionary:
	var out = {"name": "", "fields": {}, "options": [], "occupants": [], "provisions": []}
	if kind == "":
		return out
	if kind == "space":
		out["name"] = _typed(id_edit)
		out["fields"] = {
			"action": _action_value(),
			"action_params": _lines_of(params_edit),
			"text": text_edit.text,
			"start": start_check.pressed,
		}
		for choice in choice_rows:
			var label = _typed(choice["label"])
			var goto = str(choice["goto"])
			if label == "" and goto == "":
				continue
			# The row draws a choice's two halves and the row it was filled from is
			# the rest of them, so a key it does not draw - `requires`, what a
			# choice asks of the play-through before it is offered - rides through
			# as it came rather than coming off a choice the author only reworded.
			var row_option = choice["held"].duplicate(true)
			row_option["label"] = label
			row_option["goto"] = goto
			out["options"].append(row_option)
		out["occupants"] = _occupants_edited()
		out["provisions"] = _provisions_edited(space_things)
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


func _name_row(name: String, hint: String, text: String) -> LineEdit:
	var edit = line(row(self, name, hint), text, "The name as it stands in the document")
	edit.connect("text_changed", self, "_on_changed")
	return edit


func _value_row(name: String, hint: String, text: String, value_hint := "") -> void:
	value(row(self, name, hint), text, value_hint)


# A region's or a location's description: prose, so it wraps and scrolls in a box
# the way a space's text does rather than running off one line.
func _description_row(text: String, hint: String) -> TextEdit:
	var edit = TextEdit.new()
	edit.text = text
	edit.wrap_enabled = true
	edit.rect_min_size = Vector2(0, TEXT_HEIGHT)
	edit.size_flags_horizontal = SIZE_EXPAND_FILL
	edit.connect("text_changed", self, "_on_changed")
	row(self, "Description", hint).add_child(edit)
	return edit


# A passage rather than a value: a space's prose is paragraphs, so it is a box that
# wraps and scrolls within itself, three lines of the type it is drawn with tall.
func _text_row(text: String) -> TextEdit:
	var edit = TextEdit.new()
	edit.text = text
	edit.wrap_enabled = true
	edit.size_flags_horizontal = SIZE_EXPAND_FILL
	edit.connect("text_changed", self, "_on_changed")
	row(self, "Text", "What the player reads when they stand here").add_child(edit)
	edit.rect_min_size = Vector2(0, _text_box_height(edit, 3))
	return edit


# The height of `lines` lines in a box of the type it is drawn with: the font's own
# height, the space the box puts between its lines, and the frame it draws them in.
# Measured from the box once it is in the tree, so a larger type asks for a taller
# box rather than a fixed 72 pixels.
func _text_box_height(edit: TextEdit, lines: int) -> float:
	var font = edit.get_font("font")
	if font == null:
		return TEXT_HEIGHT
	var line = font.get_height() + edit.get_constant("line_spacing")
	return float(line * lines) + edit.get_stylebox("normal").get_minimum_size().y


# The parameters, one to a line: the schema holds them as a list in the order the
# action reads them, and a line each is what a list is on a form. They are strings
# whatever the action makes of them, which is what a ChangeLocation's three place
# names are.
func _params_row(params) -> TextEdit:
	var edit = TextEdit.new()
	edit.text = PoolStringArray(_texts(params)).join("\n")
	edit.wrap_enabled = true
	edit.rect_min_size = Vector2(0, TEXT_HEIGHT)
	edit.size_flags_horizontal = SIZE_EXPAND_FILL
	edit.connect("text_changed", self, "_on_changed")
	row(self, "Parameters", "What the action is given, one to a line, in the order it reads them").add_child(edit)
	return edit


# The action is picked rather than typed, and the list is the actions the game
# dispatches; a module naming one the list does not carry keeps it, appended after
# them, rather than being rewritten behind the author's back.
func _action_row(action: String, actions: Array) -> OptionButton:
	var picker = OptionButton.new()
	picker.size_flags_horizontal = SIZE_EXPAND_FILL
	picker.connect("item_selected", self, "_on_changed")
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
	row(self, "Action", "The one action the game runs on arriving here").add_child(picker)
	return picker


func _start_row(is_start: bool) -> CheckBox:
	var check = CheckBox.new()
	check.text = "The module begins in this space"
	check.pressed = is_start
	check.hint_tooltip = "Flagging one space takes the flag off whatever space had it"
	check.connect("toggled", self, "_on_changed")
	row(self, "Start", "Whether the module begins here").add_child(check)
	return check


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


# One choice row. The destination is picked rather than typed: it is the id of a
# space, and a typo in it is a module the game will not load.
#	`held` is the option this row was filled from, which the row keeps so that a
# key it does not draw - `requires`, what the choice asks of the play-through
# before it is offered - goes back as it came (edited()). A row the author adds
# holds nothing.
func _add_choice(label: String, goto: String, context: Dictionary, held = {}) -> Dictionary:
	var line_row = HBoxContainer.new()
	line_row.size_flags_horizontal = SIZE_EXPAND_FILL
	var spacer = Control.new()
	spacer.rect_min_size = Vector2(INDENT, 0)
	line_row.add_child(spacer)
	add_child(line_row)
	var label_edit = LineEdit.new()
	label_edit.text = label
	label_edit.size_flags_horizontal = SIZE_EXPAND_FILL
	label_edit.hint_tooltip = "What the choice says"
	label_edit.connect("text_changed", self, "_on_changed")
	line_row.add_child(label_edit)
	var destination = MenuButton.new()
	destination.clip_text = true
	destination.rect_min_size = Vector2(DESTINATION_WIDTH, 0)
	destination.hint_tooltip = "The space the player is taken to when they pick this"
	line_row.add_child(destination)
	var mark = Label.new()
	mark.text = "nowhere"
	mark.hint_tooltip = "No space in this module has this id, so the choice goes nowhere"
	mark.mouse_filter = Control.MOUSE_FILTER_STOP
	line_row.add_child(mark)
	# The destination is a reference to a space, so the row carries the door to it:
	# the window on the space the player is taken to.
	var open = Button.new()
	open.text = "Open"
	open.hint_tooltip = "Opens the space this choice leads to in its own window"
	line_row.add_child(open)
	var remove = Button.new()
	remove.text = "Remove"
	remove.hint_tooltip = "Takes this choice out"
	line_row.add_child(remove)
	# What the row was filled from, so the keys it does not draw go back as they
	# came rather than being dropped by a reworded choice.
	var kept = held.duplicate(true) if typeof(held) == TYPE_DICTIONARY else {}
	var choice = {"label": label_edit, "destination": destination, "goto": goto, "mark": mark,
		"open": open, "line": line_row, "held": kept}
	choice_rows.append(choice)
	_fill_destinations(choice, context["ids"])
	open.connect("pressed", self, "_on_destination_open", [choice])
	remove.connect("pressed", self, "_on_remove_choice", [choice])
	_refresh_choice_count()
	return choice


# What a choice may be pointed at: every space in the module, and then what the
# record says when that is not one of them. A destination naming a space that is
# not there yet is a place to work towards, not a mistake to erase - and a choice
# with none at all says so rather than reading as a space called "".
func _fill_destinations(choice: Dictionary, ids: Array) -> void:
	var goto = str(choice["goto"])
	var popup = choice["destination"].get_popup()
	popup.clear()
	var at = -1
	for index in range(ids.size()):
		popup.add_item(str(ids[index]), index)
		popup.set_item_metadata(index, str(ids[index]))
		if str(ids[index]) == goto:
			at = index
	if at < 0:
		at = popup.get_item_count()
		popup.add_item(NO_DESTINATION_TEXT if goto == "" else goto, at)
		popup.set_item_metadata(at, goto)
	popup.connect("id_pressed", self, "_on_destination_picked", [choice])
	choice["destination"].text = str(popup.get_item_text(at))
	_mark_destination(choice, ids)


# A choice whose destination names no space says so beside the id it names rather
# than reading as one that is there. The document keeps it - an author may work a
# space ahead of the space it leads to - and the rules refuse the save until it
# names a space that exists. Open has nowhere to go for the same reason, so it is
# disabled while the mark is up.
func _mark_destination(choice: Dictionary, ids: Array) -> void:
	var goto = str(choice["goto"])
	var known = goto != "" and ids.has(goto)
	choice["mark"].visible = goto != "" and not known
	choice["open"].disabled = not known


func _on_destination_picked(index: int, choice: Dictionary) -> void:
	var popup = choice["destination"].get_popup()
	choice["goto"] = str(popup.get_item_metadata(index))
	choice["destination"].text = str(popup.get_item_text(index))
	_mark_destination(choice, destinations)
	_on_changed()


# The Open beside a destination: the window on the space the choice leads to.
# The form holds no document, so it says which space was asked for and nothing
# else; the window the form is in finds it and opens it.
func _on_destination_open(choice: Dictionary) -> void:
	var goto = str(choice["goto"])
	if goto == "" or not destinations.has(goto):
		return
	emit_signal("reference_opened", "destinations", goto)


func _on_add_choice() -> void:
	_add_choice("", "", {"ids": destinations})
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
#	form keeps the room it now needs.
func refit() -> void:
	if child_table != null:
		child_table.refit()


# ============================================================
# People and things (ModuleSchemas.md §4)
# ============================================================

# The people standing here, a heading with their count and the button that adds
# one, then a block each: the tag and the creature they were placed from, the
# words the placement carries over the definition, and their kit.
func _people_rows(space: Dictionary) -> void:
	var heading = row(self, "People", "Who is standing here; the tag is what the module's own scripts look them up by")
	occupant_count = Label.new()
	occupant_count.mouse_filter = Control.MOUSE_FILTER_STOP
	heading.add_child(occupant_count)
	var add = Button.new()
	add.text = "Add person"
	add.hint_tooltip = "Adds a person standing here"
	add.connect("pressed", self, "_on_add_person")
	heading.add_child(add)
	for person in _objects_of(space, "occupants"):
		_add_occupant(person)
	_refresh_occupant_count()


# One person: three lines, kept together so Remove takes the whole block away.
func _add_occupant(person: Dictionary) -> Dictionary:
	var top = HBoxContainer.new()
	top.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(top)
	_indent(top, INDENT)
	var tag = LineEdit.new()
	tag.text = str(person.get("id", ""))
	tag.placeholder_text = "tag"
	tag.size_flags_horizontal = SIZE_EXPAND_FILL
	tag.hint_tooltip = "The tag the module places this person under"
	tag.connect("text_changed", self, "_on_changed")
	top.add_child(tag)
	var creature = _picker(top, "creatures", str(person.get("creature", "")))
	var remove = Button.new()
	remove.text = "Remove"
	remove.hint_tooltip = "Takes this person out"
	top.add_child(remove)
	var named = HBoxContainer.new()
	named.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(named)
	_indent(named, INDENT)
	_label(named, "Name", NAME_WIDTH)
	var name_edit = LineEdit.new()
	name_edit.text = _string_or(person, "name", "")
	name_edit.placeholder_text = "as the placement names them"
	name_edit.size_flags_horizontal = SIZE_EXPAND_FILL
	name_edit.connect("text_changed", self, "_on_changed")
	named.add_child(name_edit)
	_label(named, "Conversation", CONVERSATION_WIDTH)
	var conversation = _picker(named, "conversations",
		_string_or(person, "conversation", ""))
	var kit = HBoxContainer.new()
	kit.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(kit)
	_indent(kit, INDENT)
	_label(kit, "Kit", NAME_WIDTH)
	var add = Button.new()
	add.text = "Add thing"
	add.hint_tooltip = "Adds something this person starts holding"
	kit.add_child(add)
	var data = {"record": person, "tag": tag, "creature": creature, "name": name_edit,
		"conversation": conversation, "conversation_open": conversation["open"],
		"things": [], "lines": [top, named, kit]}
	occupant_rows.append(data)
	add.connect("pressed", self, "_on_add_thing", [data["things"], 2])
	for thing in _objects_of(person, "provisions"):
		_add_thing(thing, data["things"], 2)
	remove.connect("pressed", self, "_on_remove_person", [data])
	return data


# What is placed in the space itself: a heading and the button that adds one, then
# a row each, nested by what a container holds.
func _things_rows(space: Dictionary) -> void:
	var heading = row(self, "Things", "What is placed here; a container holds its own, nested")
	var add = Button.new()
	add.text = "Add thing"
	add.hint_tooltip = "Adds a thing placed in this space"
	add.connect("pressed", self, "_on_add_thing", [space_things, 1])
	heading.add_child(add)
	for thing in _objects_of(space, "provisions"):
		_add_thing(thing, space_things, 1)


# One thing at a depth: the definition it names, how many, and the two buttons that
# nest and remove. `siblings` is the list this row belongs to - the space's things,
# a person's kit, or a container's contents.
func _add_thing(provision: Dictionary, siblings: Array, depth: int) -> Dictionary:
	var line_row = HBoxContainer.new()
	line_row.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(line_row)
	_indent(line_row, INDENT * depth)
	var item = _picker(line_row, "items", str(provision.get("id", "")))
	var quantity = LineEdit.new()
	quantity.text = _quantity_text(provision.get("quantity"))
	quantity.placeholder_text = "quantity"
	quantity.rect_min_size = Vector2(QUANTITY_WIDTH, 0)
	quantity.hint_tooltip = "How many; blank for as the definition says"
	quantity.connect("text_changed", self, "_on_changed")
	line_row.add_child(quantity)
	var add = Button.new()
	add.text = "Add inside"
	add.hint_tooltip = "Adds something this one holds"
	line_row.add_child(add)
	var remove = Button.new()
	remove.text = "Remove"
	remove.hint_tooltip = "Takes this thing out"
	line_row.add_child(remove)
	var data = {"record": provision, "item": item, "quantity": quantity,
		"contents": [], "siblings": siblings, "line": line_row}
	thing_rows.append(data)
	siblings.append(data)
	add.connect("pressed", self, "_on_add_thing", [data["contents"], depth + 1])
	remove.connect("pressed", self, "_on_remove_thing", [data])
	for child in _objects_of(provision, "contents"):
		_add_thing(child, data["contents"], depth + 1)
	return data


# A definition picked rather than typed: an item or a creature, by the ids the
# module defines, with what the record says beyond them kept and marked. A
# conversation is picked the same way, by the resrefs the document's entry spaces
# name: the field is a reference to a group of spaces elsewhere, so it is chosen
# from what is there rather than typed. Each of the three is a reference to a
# record with a window of its own, so each picker carries an Open button beside
# it: the item's or the creature's own window, or the conversation's first entry.
func _picker(line_row: HBoxContainer, source: String, id: String) -> Dictionary:
	var picker = MenuButton.new()
	picker.clip_text = true
	picker.rect_min_size = Vector2(DESTINATION_WIDTH, 0)
	var hints = {
		"items": "The item definition this placement names",
		"creatures": "The creature definition this person was placed from",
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
	_fill_picker(data)
	picker.get_popup().connect("id_pressed", self, "_on_picker_picked", [data])
	open.connect("pressed", self, "_on_reference_open", [data])
	return data


# What Open does for a source: the words a reader of the tooltip is given.
func _open_hint(source: String) -> String:
	if source == "items":
		return "Opens this item definition in its own window"
	if source == "creatures":
		return "Opens this creature definition in its own window"
	if source == "conversations":
		return "Opens this conversation's first entry in its own window"
	return ""


func _fill_picker(data: Dictionary) -> void:
	var ids = definition_ids.get(data["source"], [])
	var popup = data["picker"].get_popup()
	popup.clear()
	var at = -1
	# A conversation may be cleared - a person with nothing to say carries none -
	# so its picker always offers the empty answer first. An item or a creature is
	# what the placement was made from, so there is no empty answer to offer it.
	var offset = 0
	if data["source"] == "conversations":
		popup.add_item(NO_DEFINITION_TEXT, 0)
		popup.set_item_metadata(0, "")
		offset = 1
		if str(data["id"]) == "":
			at = 0
	for index in range(ids.size()):
		popup.add_item(str(ids[index]), index + offset)
		popup.set_item_metadata(index + offset, str(ids[index]))
		if str(ids[index]) == str(data["id"]):
			at = index + offset
	if at < 0:
		at = popup.get_item_count()
		popup.add_item(NO_DEFINITION_TEXT if str(data["id"]) == "" else str(data["id"]), at)
		popup.set_item_metadata(at, str(data["id"]))
	data["picker"].text = str(popup.get_item_text(at))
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
	var popup = data["picker"].get_popup()
	data["id"] = str(popup.get_item_metadata(index))
	data["picker"].text = str(popup.get_item_text(index))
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


func _on_add_person() -> void:
	_add_occupant({})
	_refresh_occupant_count()
	_on_changed()


func _on_remove_person(data: Dictionary) -> void:
	for line in data["lines"]:
		remove_child(line)
		line.queue_free()
	for thing in data["things"]:
		_forget_thing(thing)
	occupant_rows.erase(data)
	_refresh_occupant_count()
	_on_changed()


func _on_add_thing(siblings: Array, depth: int) -> void:
	_add_thing({}, siblings, depth)
	_on_changed()


func _on_remove_thing(data: Dictionary) -> void:
	data["siblings"].erase(data)
	_forget_thing(data)
	_on_changed()


# Everything under a thing row goes with it, widgets and all.
func _forget_thing(data: Dictionary) -> void:
	for child in data["contents"]:
		_forget_thing(child)
	thing_rows.erase(data)
	remove_child(data["line"])
	data["line"].queue_free()


func _refresh_occupant_count() -> void:
	if occupant_count == null:
		return
	occupant_count.text = "none" if occupant_rows.empty() else str(occupant_rows.size())


func _indent(line_row: HBoxContainer, width: float) -> void:
	var spacer = Control.new()
	spacer.rect_min_size = Vector2(width, 0)
	line_row.add_child(spacer)


func _label(line_row: HBoxContainer, text: String, width: float) -> Label:
	var label = Label.new()
	label.text = text
	label.rect_min_size = Vector2(width, 0)
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	line_row.add_child(label)
	return label


# ============================================================
# The placements read back
# ============================================================

func _occupants_edited() -> Array:
	var out = []
	for row in occupant_rows:
		var name = _typed(row["name"])
		var conversation = str(row["conversation"]["id"])
		var kit = _provisions_edited(row["things"])
		if _typed(row["tag"]) == "" and str(row["creature"]["id"]) == "" \
				and name == "" and conversation == "" and kit.empty():
			continue
		var record = _record_of(row)
		record["id"] = _typed(row["tag"])
		record["creature"] = str(row["creature"]["id"])
		if name == "":
			record.erase("name")
		else:
			record["name"] = name
		if conversation == "":
			record.erase("conversation")
		else:
			record["conversation"] = conversation
		if kit.empty():
			record.erase("provisions")
		else:
			record["provisions"] = kit
		out.append(record)
	return out


func _provisions_edited(rows: Array) -> Array:
	var out = []
	for row in rows:
		var id = str(row["item"]["id"])
		var quantity = _typed(row["quantity"])
		var contents = _provisions_edited(row["contents"])
		if id == "" and quantity == "" and contents.empty():
			continue
		var record = _record_of(row)
		record["id"] = id
		if quantity == "":
			record.erase("quantity")
		elif quantity.is_valid_integer():
			record["quantity"] = int(quantity)
		else:
			record["quantity"] = quantity
		if contents.empty():
			record.erase("contents")
		else:
			record["contents"] = contents
		out.append(record)
	return out


func _record_of(row: Dictionary) -> Dictionary:
	var record = row["record"]
	return record.duplicate(true) if typeof(record) == TYPE_DICTIONARY else {}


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


func _action_value() -> String:
	if action_option == null or action_option.get_item_count() == 0:
		return ""
	return str(action_option.get_item_metadata(action_option.get_selected()))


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
