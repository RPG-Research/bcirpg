#PLACE FORM:
#	The rows that show one place of the module document - a region, a location or a
#	space - and take what the author types about it. A region and a location are
#	named here and nothing else; a space is here in full: the id every reference
#	names it by, the action it runs, what the action is given, whether the module
#	starts in it, the prose a player reads, and the choices it offers.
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
#	says the same way. A row the author has not filled in at all - a choice with
#	neither a label nor a destination - is left out rather than refused, the way the
#	items wizard leaves out a new definition with no tag yet.
#	The rows the form cannot write are shown as values, the way the read-only form
#	showed all of them: a description, the counts, and the choices that lead here.
#	The builders are static, so a card of the canvas draws its fields the same way.

extends VBoxContainer

signal changed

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

# What is being shown: the kind of place, the address the window mutates, and the
# id a space is addressed by. An empty kind means nothing is selected, and the form
# holds no rows at all.
var kind := ""
var at := {}
var id := ""

# The fields the author can change, kept so edited() can read them back. They are
# null for a kind of place, or a row, that does not have one.
var name_edit = null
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
	id_edit = null
	action_option = null
	params_edit = null
	start_check = null
	text_edit = null
	choice_rows = []
	choice_count = null
	destinations = []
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
#Params: the region, its address, and how much is under it
#Notes: The name is what the form writes; a region is named by its name and by
#	nothing else, and the description the schema allows is shown as the value it is
#	until the document has a field for it.
func fill_region(region: Dictionary, address: Dictionary, counts: Dictionary) -> void:
	clear()
	kind = "region"
	at = address
	populating = true
	name_edit = _name_row("Region", "The name the places under it are grouped by",
		str(region.get("name", "")))
	_value_row("Description", "The region's own note, which the game does not read",
		_text_or(region, "description", "(none)"))
	_value_row("Locations", "How many places this region is divided into", str(counts["locations"]))
	_value_row("Spaces", "How many spaces those locations hold between them", str(counts["spaces"]))
	populating = false


#FUNCTION: A location's rows
#Params: the location, the region it sits in, its address, and its space count
func fill_location(region: Dictionary, location: Dictionary, address: Dictionary, spaces: int) -> void:
	clear()
	kind = "location"
	at = address
	populating = true
	name_edit = _name_row("Location",
		"The name a ChangeLocation names this place by, with its region",
		str(location.get("name", "")))
	_value_row("Region", "The region this location sits in", _named(region, "(unnamed)"))
	_value_row("Description", "The location's own note, which the game does not read",
		_text_or(location, "description", "(none)"))
	_value_row("Spaces", "How many spaces are in it", str(spaces))
	populating = false


#FUNCTION: A space's rows
#Params: the space, its address, and what the document knows about it
#Returns: nothing
#Notes: The context is what the form cannot work out from the record: whether the
#	module starts here, whether a walk from that start arrives, the choices that
#	lead here and the ones this space offers, the ids a destination may name, and
#	the actions the toolset's list carries. Everything the regions section holds for
#	a space is here; what the schema holds elsewhere - the people standing in it and
#	the things placed in it - belongs to those sections.
func fill_space(space: Dictionary, address: Dictionary, context: Dictionary) -> void:
	clear()
	kind = "space"
	at = address
	id = str(space.get("id", ""))
	populating = true
	id_edit = _name_row("Space",
		"The id every choice, every ChangeLocation and every script names this space by", id)
	action_option = _action_row(str(space.get("action", "")), context["actions"])
	params_edit = _params_row(space.get("action_params"))
	start_check = _start_row(bool(context["is_start"]))
	text_edit = _text_row(str(space.get("text", "")))
	destinations = context["ids"]
	_choices_row(space, context)
	_incoming_rows(context["links"]["incoming"])
	_reachableness_row(bool(context["unreachable"]))
	populating = false


#FUNCTION: What the author has made of the record
#Returns: {name, fields, options}: the name or id as it stands typed, the fields
#	set_space takes, and the choices. A kind of place that has no such field hands
#	back nothing for it.
#Notes: A choice row with neither half filled in is left out - the button was
#	pressed and the row not used - so pressing Add choice and moving on is not a
#	refusal. A row with one half written is handed over as it stands, and the
#	document refuses it in its own words.
func edited() -> Dictionary:
	var out = {"name": "", "fields": {}, "options": []}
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
			out["options"].append({"label": label, "goto": goto})
		return out
	out["name"] = _typed(name_edit)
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


# A passage rather than a value: a space's prose is paragraphs, so it is a box that
# wraps and scrolls within itself.
func _text_row(text: String) -> TextEdit:
	var edit = TextEdit.new()
	edit.text = text
	edit.wrap_enabled = true
	edit.rect_min_size = Vector2(0, TEXT_HEIGHT)
	edit.size_flags_horizontal = SIZE_EXPAND_FILL
	edit.connect("text_changed", self, "_on_changed")
	row(self, "Text", "What the player reads when they stand here").add_child(edit)
	return edit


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
		_add_choice(str(option.get("label", "")), str(option.get("goto", "")), context)
	_refresh_choice_count()


# One choice row. The destination is picked rather than typed: it is the id of a
# space, and a typo in it is a module the game will not load.
func _add_choice(label: String, goto: String, context: Dictionary) -> Dictionary:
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
	var remove = Button.new()
	remove.text = "Remove"
	remove.hint_tooltip = "Takes this choice out"
	line_row.add_child(remove)
	var choice = {"label": label_edit, "destination": destination, "goto": goto, "mark": mark,
		"line": line_row}
	choice_rows.append(choice)
	_fill_destinations(choice, context["ids"])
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
# names a space that exists.
func _mark_destination(choice: Dictionary, ids: Array) -> void:
	var goto = str(choice["goto"])
	choice["mark"].visible = goto != "" and not ids.has(goto)


func _on_destination_picked(index: int, choice: Dictionary) -> void:
	var popup = choice["destination"].get_popup()
	choice["goto"] = str(popup.get_item_metadata(index))
	choice["destination"].text = str(popup.get_item_text(index))
	_mark_destination(choice, destinations)
	_on_changed()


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
	var options = space.get("options")
	if typeof(options) != TYPE_ARRAY:
		return []
	var rows = []
	for option in options:
		if typeof(option) == TYPE_DICTIONARY:
			rows.append(option)
	return rows


func _named(record: Dictionary, fallback: String) -> String:
	return _text_or(record, "name", fallback)


func _text_or(record: Dictionary, key: String, fallback: String) -> String:
	var held = record.get(key)
	if typeof(held) != TYPE_STRING or held == "":
		return fallback
	return held
