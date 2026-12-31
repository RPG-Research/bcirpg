#FLAG LIST:
#	The flags editor's one pane: one row per flag the module declares, the name a
#	SetFlag action and a condition ask by and whose state it is, with Show JSON,
#	Add, Change whose and Remove beside the heading. The section is a list of
#	declarations, not of places, but the table is the same one every list of
#	records is (place_table.gd), so the columns, the selection and the fitting are
#	one code; this file says only what is this window's own - the buttons, what an
#	empty file says, and where the selection is read from.
#	A row is not a door: nothing in the document holds a flag, so there is no
#	record window behind one. Add and Change whose are what write the section.

extends "res://user_interface/place_table.gd"

signal add_requested
signal change_requested
signal remove_requested

# What an empty section says. A flag need not be declared to be set or asked
# about - one the section does not name is the world's own - so an empty list is
# a module whose flags are all the world's, not a section waiting to be filled.
const EMPTY_HINT := "No flag is declared - press Add for one whose state is somebody's"
const UNREADABLE_HINT := "This module file could not be read - see the status line"

onready var add_button = get_node("../FlagsHeader/AddFlagButton")
onready var change_button = get_node("../FlagsHeader/ChangeFlagButton")
onready var remove_button = get_node("../FlagsHeader/RemoveFlagButton")
onready var empty_label = get_node("../EmptyLabel")


func _ready() -> void:
	._ready()
	configure(["Flag", "Whose it is"], EMPTY_HINT)
	# A closed window's panel is put back rather than made again, so these are
	# wired once rather than at every visit.
	for pair in [[add_button, "_on_add_pressed"], [change_button, "_on_change_pressed"],
			[remove_button, "_on_remove_pressed"]]:
		if not pair[0].is_connected("pressed", self, pair[1]):
			pair[0].connect("pressed", self, pair[1])


#FUNCTION: Rows
#Params: one dictionary per declaration - {index, name, contents, tooltip}, the
#	index being the record's own in the document's array - and the index to
#	select, if any
#Notes: Shows every declaration, and selects the one asked for, or the first. The
#	window's own empty note and buttons follow the rows; the table itself reports
#	nothing, so a fill never reads as a pick.
func show_flags(rows: Array, select_index := -1) -> void:
	show_rows(rows, select_index)
	actions_enabled(not rows.empty())
	empty_label.text = EMPTY_HINT
	empty_label.visible = rows.empty()


func show_unreadable() -> void:
	show_nothing_said(UNREADABLE_HINT)


#FUNCTION: No rows, and the window's own words for why
#Params: what the empty list says
#Notes: For a host with something to say instead of rows - a file it could not
#	read, or no module open - the table is cleared and the buttons fall with it.
func show_nothing_said(hint: String) -> void:
	show_nothing()
	actions_enabled(false)
	empty_label.text = hint
	empty_label.visible = true


#FUNCTION: Nothing picked
#Notes: Emptying the selection - and the two buttons that need it, each of which
#	works on the row that is picked. For a host that clears the pick without a
#	fill.
func select_none() -> void:
	var row = get_selected()
	if row != null:
		row.deselect(0)
	actions_enabled(false)


#FUNCTION: The buttons that work on the picked row
#Notes: Change whose and Remove are about one row, so they stand and fall
#	together; Add is never about the pick.
func actions_enabled(enabled: bool) -> void:
	change_button.disabled = not enabled
	remove_button.disabled = not enabled


func _on_add_pressed() -> void:
	emit_signal("add_requested")


func _on_change_pressed() -> void:
	emit_signal("change_requested")


func _on_remove_pressed() -> void:
	emit_signal("remove_requested")
