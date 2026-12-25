#CONDITION FIELD:
#	What a row asks of the play-through before it happens or is offered - an
#	action that runs, a choice or a reply that is shown - drawn as the condition
#	in words, with the tests behind those words edited under them.
#
#	The shape drawn is the document's own (ModuleSchemas.md §2, `requires` on an
#	action, on an option and on a use): a person who has to be standing here,
#	what the play has to be carrying, whether the place has been shown before,
#	and the numbers named flags have to hold. One control draws it wherever it is
#	asked - a space's action rows and choice rows, a conversation's action rows
#	and reply rows, and a thing's use rows all hold one of these - so what a
#	condition may ask for is the same in every window that asks it, and the words
#	under a row cannot drift from the fields behind them.
#
#	Only the words stand in the row until they are pressed. A list of choices is
#	read down for which of them are guarded - the three openings of a converted
#	hub are three rows of the same words otherwise, which is what the toolset
#	showed before this - and a row that set out every test at once would be
#	several lines of fields that mostly ask nothing. The words are the whole of
#	the condition read back: `always` where it asks nothing, and otherwise what it
#	asks, in the order the fields are read.
#
#	What is written back is written the converter's way (Phase2/Tools/
#	nwn_to_module.py's _a_condition): a person as `occupant`, a thing as
#	`carries`, one test as `flag` with `is` and several as `flags`, and the
#	shown-before test as `visited`, each written only where it is asked and in
#	that order. So a condition a converted module states goes back into the file
#	in the spelling it was read from, and a condition asking nothing is left out
#	of the record altogether rather than written empty.

extends VBoxContainer

# A condition states its tests or not at all
signal changed

# The three answers the shown-before test can have: not asked, asked of a space
# the play has not been shown before this arrival, and asked of one it has.
# The two that are asked are one key, `visited`, written true or false, because
# that is what the game reads (Game._requires_holds).
const VISITED_ANY := 0
const VISITED_FIRST := 1
const VISITED_LATER := 2

# What the words say where the condition asks nothing: a row that is offered
# every time, which is what a condition-less record is.
const ALWAYS := "always"

# How the fields under the words are set in, and how wide their own names are:
# the words stand where the form's other fields do, and what is set under them is
# set in from there.
const INDENT := 24.0
const FIELD_WIDTH := 90.0

# How wide the number a flag must hold is given room to be, so a number of a few
# digits reads whole rather than being clipped by the button beside it.
const VALUE_WIDTH := 70.0

const OCCUPANT_HINT := "The tag the module places somebody under, from the space's own " \
	+ "People list; what it asks is that they are standing here"
const CARRIES_HINT := "The id of a thing definition this module holds, from the items " \
	+ "list; what it asks is that the play-through is carrying one. A chest's lock is " \
	+ "written this way - its open use asks for the key's id"
const VISITED_HINT := "Whether this is asked of a first arrival or of later ones. " \
	+ "A space is shown before it is walked into, so a first arrival is the one " \
	+ "that sees it not yet visited; an action asking `on a first arrival` runs once, " \
	+ "which is how the source's own arrival scripts happened once"
const FLAGS_HINT := "Numbers the play-through's own flags must hold. A flag nothing has " \
	+ "set reads as 0, so asking for 0 is asking that nothing has set it"
const SUMMARY_HINT := "What this asks before it happens or is offered; press to change it"

var summary_button = null
var editor = null
var occupant_edit = null
var carries_edit = null
var visited_picker = null
var test_box = null
var test_rows = []
# Set while the fields are being filled from a record, so a fill is not read as
# the author's own change and news of one does not go out - the form would take
# it for a draft on a record nobody has touched.
var populating = false

#FUNCTION: A condition, drawn
#Params: the condition as the record states it (or null where it asks nothing),
#	the width of the form's own name column, the name to put in it - blank where
#	the row is one of a list and the width is what sets it in - and what to say
#	of the field
#Returns: the control, which the caller adds to the row it belongs to
#Notes: The form draws the name column itself, so the width is the form's, and a
#	blank name with the row's indent as the width sets the words in under the row
#	they belong to rather than beside it.
func _init(requires = null, column := 180.0, name := "Condition", hint := "") -> void:
	_build(column, name, hint)
	fill(requires)


#FUNCTION: The condition a record states
#Params: the record a row was filled from - an action, a choice, a reply - or
#	anything at all
#Returns: the condition as the record states it, or nothing where it states none
#Notes: A row is filled from what the document holds, and a `requires` that is not
#	an object is read as asking nothing rather than being drawn as a condition the
#	toolset cannot say. Static, so a form reads a record's condition without knowing
#	how one is shaped.
static func condition_of(held) -> Dictionary:
	if typeof(held) != TYPE_DICTIONARY:
		return {}
	var requires = held.get("requires")
	return requires if typeof(requires) == TYPE_DICTIONARY else {}


#FUNCTION: A condition put back into the record a row was filled from
#Params: the record being written, and the condition as the fields state it
#Returns: nothing
#Notes: A condition asking nothing is left out rather than written empty, so a row
#	that asks nothing is a row with no `requires` at all, which is what the document
#	and the game read as one that happens every time.
static func set_condition(record: Dictionary, requires: Dictionary) -> void:
	if requires.empty():
		record.erase("requires")
	else:
		record["requires"] = requires


#FUNCTION: Put a condition in the fields
#Params: the condition as a record states it, or null
#Returns: nothing
#Notes: A condition the record states is read whole: a `flag` with `is` and a
#	`flags` list are one list of tests here, which is what they are, and the
#	spelling is decided again when the condition is written back (value). A
#	record stating neither round-trips as nothing asked.
func fill(requires) -> void:
	populating = true
	var condition = requires if typeof(requires) == TYPE_DICTIONARY else {}
	occupant_edit.text = str(condition.get("occupant", ""))
	carries_edit.text = str(condition.get("carries", ""))
	if condition.has("visited"):
		visited_picker.select(VISITED_LATER if bool(condition["visited"]) else VISITED_FIRST)
	else:
		visited_picker.select(VISITED_ANY)
	for row in test_rows:
		test_box.remove_child(row["line"])
		row["line"].queue_free()
	test_rows = []
	for test in _tests_of(condition):
		_add_test(str(test.get("flag", "")), int(test.get("is", 0)))
	populating = false
	_words()


#FUNCTION: The condition the fields say
#Returns: the condition as a record states it, or an empty dictionary where the
#	fields ask nothing
#Notes: Written the converter's way, and in the converter's order - `occupant`
#	first, then `carries`, then the tests, then `visited` - so a condition that
#	came out of a converted module and was not changed goes back into the file as
#	it stood. A test with no flag named is left out, the way a choice row with
#	half a choice on it is: the button was pressed and the row not used.
func value() -> Dictionary:
	var condition = {}
	var occupant = str(occupant_edit.text).strip_edges()
	if occupant != "":
		condition["occupant"] = occupant
	var carried = str(carries_edit.text).strip_edges()
	if carried != "":
		condition["carries"] = carried
	var tests = _tests()
	if tests.size() == 1:
		condition["flag"] = tests[0]["flag"]
		condition["is"] = tests[0]["is"]
	elif not tests.empty():
		condition["flags"] = tests
	if visited_picker.get_selected() == VISITED_FIRST:
		condition["visited"] = false
	elif visited_picker.get_selected() == VISITED_LATER:
		condition["visited"] = true
	return condition


#FUNCTION: The condition in words
#Returns: what the row reads, asking nothing included
func summary() -> String:
	var said = []
	if visited_picker.get_selected() == VISITED_FIRST:
		said.append("on a first arrival")
	elif visited_picker.get_selected() == VISITED_LATER:
		said.append("on a later arrival")
	var occupant = str(occupant_edit.text).strip_edges()
	if occupant != "":
		said.append("while %s is here" % occupant)
	var carried = str(carries_edit.text).strip_edges()
	if carried != "":
		said.append("carrying %s" % carried)
	var tests = _tests()
	if tests.size() == 1:
		said.append("if %s is %d" % [tests[0]["flag"], tests[0]["is"]])
	elif not tests.empty():
		var asked = []
		for test in tests:
			asked.append("%s is %d" % [test["flag"], test["is"]])
		said.append("if " + PoolStringArray(asked).join(" and "))
	if said.empty():
		return ALWAYS
	return PoolStringArray(said).join(", ")


# ============================================================
# The fields
# ============================================================

# The words, and the fields they are the words of. The words are a button rather
# than a label because they are the way into the fields: a row reads what it asks
# and nothing else until it is pressed.
func _build(column: float, name: String, hint: String) -> void:
	var line = HBoxContainer.new()
	line.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(line)
	var name_label = Label.new()
	name_label.text = name
	name_label.rect_min_size = Vector2(column, 0)
	name_label.hint_tooltip = hint
	name_label.mouse_filter = Control.MOUSE_FILTER_STOP
	line.add_child(name_label)
	summary_button = Button.new()
	summary_button.text = ALWAYS
	summary_button.clip_text = true
	summary_button.size_flags_horizontal = SIZE_EXPAND_FILL
	summary_button.hint_tooltip = SUMMARY_HINT + "\n\n" + hint
	summary_button.connect("pressed", self, "_on_summary_pressed")
	line.add_child(summary_button)

	editor = VBoxContainer.new()
	editor.size_flags_horizontal = SIZE_EXPAND_FILL
	editor.visible = false
	add_child(editor)
	occupant_edit = LineEdit.new()
	occupant_edit.placeholder_text = "anyone"
	occupant_edit.size_flags_horizontal = SIZE_EXPAND_FILL
	occupant_edit.connect("text_changed", self, "_on_field_changed")
	_row("Who is here", OCCUPANT_HINT).add_child(occupant_edit)

	carries_edit = LineEdit.new()
	carries_edit.placeholder_text = "nothing"
	carries_edit.size_flags_horizontal = SIZE_EXPAND_FILL
	carries_edit.connect("text_changed", self, "_on_field_changed")
	_row("Carrying", CARRIES_HINT).add_child(carries_edit)

	visited_picker = OptionButton.new()
	visited_picker.clip_text = true
	visited_picker.size_flags_horizontal = SIZE_EXPAND_FILL
	visited_picker.add_item("asked nothing")
	visited_picker.add_item("only on a first arrival")
	visited_picker.add_item("only on a later arrival")
	visited_picker.hint_tooltip = VISITED_HINT
	visited_picker.connect("item_selected", self, "_on_field_changed")
	_row("Shown before", VISITED_HINT).add_child(visited_picker)

	var add = Button.new()
	add.text = "Add test"
	add.hint_tooltip = "Adds a flag the play-through must be carrying"
	add.connect("pressed", self, "_on_add_test")
	_row("Flags", FLAGS_HINT).add_child(add)
	test_box = VBoxContainer.new()
	test_box.size_flags_horizontal = SIZE_EXPAND_FILL
	editor.add_child(test_box)


# One row of the editor: the form's name column, set in under the words, and
# whatever the caller puts beside it.
func _row(name: String, hint: String) -> HBoxContainer:
	var line = HBoxContainer.new()
	line.size_flags_horizontal = SIZE_EXPAND_FILL
	var spacer = Control.new()
	spacer.rect_min_size = Vector2(INDENT, 0)
	line.add_child(spacer)
	var name_label = Label.new()
	name_label.text = name
	name_label.rect_min_size = Vector2(FIELD_WIDTH, 0)
	name_label.hint_tooltip = hint
	name_label.mouse_filter = Control.MOUSE_FILTER_STOP
	line.add_child(name_label)
	editor.add_child(line)
	return line


# One flag test: the flag's name, the number it must hold, and the button that
# takes the test out. The number is a box of its own rather than a field typed
# into, because a flag is a whole number and one the game reads.
func _add_test(flag: String, holds: int) -> Dictionary:
	var line = HBoxContainer.new()
	line.size_flags_horizontal = SIZE_EXPAND_FILL
	var spacer = Control.new()
	spacer.rect_min_size = Vector2(INDENT + FIELD_WIDTH, 0)
	line.add_child(spacer)
	var edit = LineEdit.new()
	edit.text = flag
	edit.placeholder_text = "flag"
	edit.size_flags_horizontal = SIZE_EXPAND_FILL
	edit.hint_tooltip = FLAGS_HINT
	edit.connect("text_changed", self, "_on_field_changed")
	line.add_child(edit)
	var is_label = Label.new()
	is_label.text = "is"
	is_label.hint_tooltip = "The number the flag must hold"
	is_label.mouse_filter = Control.MOUSE_FILTER_STOP
	line.add_child(is_label)
	var value = SpinBox.new()
	value.min_value = -9999
	value.max_value = 9999
	value.step = 1
	value.value = holds
	value.rect_min_size = Vector2(VALUE_WIDTH, 0)
	value.hint_tooltip = "The number the flag must hold"
	value.connect("value_changed", self, "_on_field_changed")
	line.add_child(value)
	var remove = Button.new()
	remove.text = "Remove"
	remove.hint_tooltip = "Takes this test out"
	line.add_child(remove)
	test_box.add_child(line)
	var row = {"flag": edit, "holds": value, "line": line}
	test_rows.append(row)
	remove.connect("pressed", self, "_on_remove_test", [row])
	return row


# The tests the fields state: what each row says, and only the rows that name a
# flag. Order is the rows' order, and the rows are in the order the tests are
# asked - the first of them the one the Original asked first.
func _tests() -> Array:
	var tests = []
	for row in test_rows:
		var flag = str(row["flag"].text).strip_edges()
		if flag == "":
			continue
		tests.append({"flag": flag, "is": int(row["holds"].value)})
	return tests


# The tests a record states whichever way it spells them: one flag with its
# number, or the several-test list the same thing is written as where there is
# more than one.
func _tests_of(condition: Dictionary) -> Array:
	var listed = condition.get("flags")
	if typeof(listed) == TYPE_ARRAY:
		return listed
	if condition.has("flag"):
		return [{"flag": condition["flag"], "is": condition.get("is", 0)}]
	return []


# The words are what the row reads, so they follow every change to the fields
# under them, and the change goes out to the form holding the row.
func _on_field_changed(_value = null) -> void:
	if populating:
		return
	_words()
	emit_signal("changed")


func _on_summary_pressed() -> void:
	editor.visible = not editor.visible


func _on_add_test() -> void:
	_add_test("", 0)
	if not populating:
		_words()
		emit_signal("changed")


func _on_remove_test(row: Dictionary) -> void:
	test_rows.erase(row)
	test_box.remove_child(row["line"])
	row["line"].queue_free()
	if not populating:
		_words()
		emit_signal("changed")


func _words() -> void:
	summary_button.text = summary()
