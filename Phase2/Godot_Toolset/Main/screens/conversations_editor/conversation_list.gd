#CONVERSATION LIST:
#	The conversations editor's one pane: one row per conversation definition, the
#	resref every reference names it by and what it holds - how many entries, and
#	the first line a player hears - with Show JSON, Edit, Add, Rename and Remove
#	beside the heading. The rows are the file as it stands in memory, so a rename
#	or a removal shows up here before it is written, and the same list is what Save
#	writes.
#	A row is a way into the conversation, not the conversation: Edit opens the
#	selected record in its own window, and a double-click or Enter on a row does
#	the same - that window is the one place a dialogue's entries are typed
#	(conversation_editor.gd). The buttons stand and fall with the selection, since
#	every one of them works on the row that is picked.
#	The table itself is place_table.gd, the same one every list of places is, so
#	the columns, the selection and the fitting are one code; this file says only
#	what is this window's own: the buttons, what an empty or an unreadable file
#	says, and where the selection is read from.

extends "res://user_interface/place_table.gd"

signal edit_requested
signal add_requested
signal rename_requested
signal remove_requested

const EMPTY_HINT := "No conversations yet - press Add to write one"
const UNREADABLE_HINT := "This module file could not be read - see the status line"

onready var edit_button = get_node("../ConversationsHeader/EditConversationButton")
onready var add_button = get_node("../ConversationsHeader/AddConversationButton")
onready var rename_button = get_node("../ConversationsHeader/RenameConversationButton")
onready var remove_button = get_node("../ConversationsHeader/RemoveConversationButton")
onready var empty_label = get_node("../EmptyLabel")


func _ready() -> void:
	._ready()
	configure(["Conversation", "What it holds"], EMPTY_HINT)
	# A closed window's panel is put back rather than made again, so these are
	# wired once rather than at every visit.
	for pair in [[edit_button, "_on_edit_pressed"], [add_button, "_on_add_pressed"],
			[rename_button, "_on_rename_pressed"], [remove_button, "_on_remove_pressed"]]:
		if not pair[0].is_connected("pressed", self, pair[1]):
			pair[0].connect("pressed", self, pair[1])


#FUNCTION: Rows
#Params: one dictionary per conversation - {index, name, contents, tooltip}, the
#	index being the definition's own in the document's array - and the index to
#	select, if any
#Notes: Shows every conversation, and selects the one asked for, or the first. The
#	window's own empty note and buttons follow the rows; the table itself reports
#	nothing, so a fill never reads as a pick.
func show_conversations(rows: Array, select_index := -1) -> void:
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
#Notes: Emptying the selection - and the buttons with it, since each of them works
#	on the row that is picked. For a host that clears the pick without a fill.
func select_none() -> void:
	var row = get_selected()
	if row != null:
		row.deselect(0)
	actions_enabled(false)


#FUNCTION: The buttons that work on the picked row
#Notes: Edit, Rename and Remove are about one row, so they stand and fall together.
func actions_enabled(enabled: bool) -> void:
	edit_button.disabled = not enabled
	rename_button.disabled = not enabled
	remove_button.disabled = not enabled


func _on_edit_pressed() -> void:
	emit_signal("edit_requested")


func _on_add_pressed() -> void:
	emit_signal("add_requested")


func _on_rename_pressed() -> void:
	emit_signal("rename_requested")


func _on_remove_pressed() -> void:
	emit_signal("remove_requested")
