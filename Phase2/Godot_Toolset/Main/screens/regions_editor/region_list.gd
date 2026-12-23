#REGION LIST:
#	The regions editor's one pane: one row per region, the name and what it holds,
#	with Show JSON, Edit, Add and Remove beside the heading. The rows are the file
#	as it stands in memory, so a removal shows up here before it is written, and
#	the same list is what Save writes.
#	A row is a way into the region, not the region: Edit opens the selected record
#	in its own window, and a double-click on a row does the same - that window is
#	the one place a region is typed (place_editor.gd). The buttons stand and fall
#	with the selection, since both of them work on the row that is picked.
#	A region's locations and a location's spaces are not rows here: they are what
#	a place holds, and the window on the place lists them in the same table this
#	list is (place_table.gd), adding, opening and removing them the way a
#	creature's window is where a person is typed. This list is the file's regions
#	and nothing under them.
#	The table itself - its columns, selection, fitting and the one place a later
#	drag-and-drop reorder will live - is place_table.gd, so this file says only
#	what is the Regions window's own: which buttons it has, what an empty or an
#	unreadable file says, and where the selection is read from. An empty file says
#	so; a file that could not be read says that instead, because it may well hold
#	regions and Add is not the way to fix it.

extends "res://user_interface/place_table.gd"

signal edit_requested
signal add_requested
signal remove_requested

const EMPTY_HINT := "No regions yet - press Add to make one"
const UNREADABLE_HINT := "This module file could not be read - see the status line"

onready var edit_button = get_node("../RegionsHeader/EditRegionButton")
onready var add_button = get_node("../RegionsHeader/AddRegionButton")
onready var remove_button = get_node("../RegionsHeader/RemoveRegionButton")
onready var empty_label = get_node("../EmptyLabel")


func _ready() -> void:
	._ready()
	configure(["Region name", "Contents"], EMPTY_HINT)
	# A closed window's panel is put back rather than made again, so these are wired
	# once rather than at every visit.
	if not edit_button.is_connected("pressed", self, "_on_edit_pressed"):
		edit_button.connect("pressed", self, "_on_edit_pressed")
	if not add_button.is_connected("pressed", self, "_on_add_pressed"):
		add_button.connect("pressed", self, "_on_add_pressed")
	if not remove_button.is_connected("pressed", self, "_on_remove_pressed"):
		remove_button.connect("pressed", self, "_on_remove_pressed")


#FUNCTION: Rows
#Params: one dictionary per region - {index, name, contents}, the index being the
#	region's own in the document's array - and the index to select, if any
#Notes: Shows every region, and selects the one asked for, or the first. The
#	window's own empty note and buttons follow the rows; the table itself reports
#	nothing, so a fill never reads as a pick.
func show_regions(rows: Array, select_index := -1) -> void:
	show_rows(rows, select_index)
	actions_enabled(not rows.empty())
	empty_label.text = EMPTY_HINT
	empty_label.visible = rows.empty()


func show_unreadable() -> void:
	show_nothing()
	actions_enabled(false)
	empty_label.text = UNREADABLE_HINT
	empty_label.visible = true


#FUNCTION: The buttons that work on the picked row
#Notes: Edit and Remove are about one row, so they stand and fall together.
func actions_enabled(enabled: bool) -> void:
	edit_button.disabled = not enabled
	remove_button.disabled = not enabled


func _on_edit_pressed() -> void:
	emit_signal("edit_requested")


func _on_add_pressed() -> void:
	emit_signal("add_requested")


func _on_remove_pressed() -> void:
	emit_signal("remove_requested")
