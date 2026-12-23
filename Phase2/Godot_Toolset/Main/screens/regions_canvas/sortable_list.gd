#SORTABLE LIST:
#	A column of rows a pointer drags up and down to reorder - one card's choices,
#	in the order the space offers them. Rows are the card's labels, added through
#	add_row; the order the rows are in when the pointer is let go is what the card
#	reads, which is why the drop is reported once rather than after every step.
#	The drag is followed here rather than by the row: a press on a row starts it,
#	and the pointer is read wherever it goes (the rows move under it, so the row
#	that would hear the motion is not the one being dragged). Rows stop moving
#	once the pointer leaves the list, so a drag out of the list keeps the order it
#	reached and the canvas can read where the pointer was let go.
#	Copied from the XML editor's canvas (screens/wizards/module_creation/
#	sortable_list.gd) and rebound: it reports a drop with the pointer's place
#	instead of rewriting numbered option pairs as the rows move.

extends VBoxContainer

signal row_dropped(row, point)

# The row the press started on, or null; and how far the pointer has moved since
# the row last changed places.
var _row = null
var _moved := Vector2.ZERO


#FUNCTION: Add a row to the column
#Params: the row, a Control the card has filled
#Notes: A row is the list's own to reorder, so it ignores the pointer and the
#	list hears the presses and motions the rows sit under.
func add_row(row: Control) -> void:
	add_child(row)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE


#FUNCTION: The option index of each row, top to bottom
#Returns: the indexes the rows were given, in the order the author left them
func row_order() -> Array:
	var order = []
	for row in get_children():
		order.append(int(row.get_meta("option", -1)))
	return order


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	if event.button_index != BUTTON_LEFT or not event.pressed:
		return
	_row = _row_at(get_global_mouse_position())
	_moved = Vector2.ZERO
	if _row != null:
		# The card under the list drags itself on a press; a press that starts a
		# row drag is the list's and is not the card's too.
		accept_event()


# The release normally happens with the pointer off the row it started on, so it
# is read here rather than by _gui_input: the drag belongs to the list until the
# button comes up, wherever that is.
func _input(event: InputEvent) -> void:
	if _row == null:
		return
	if event is InputEventMouseMotion:
		_moved += event.relative
		_slide()
	elif event is InputEventMouseButton and event.button_index == BUTTON_LEFT \
			and not event.pressed:
		var row = _row
		_row = null
		get_tree().set_input_as_handled()
		emit_signal("row_dropped", row, get_global_mouse_position())


# Move the dragged row a place at a time, and only while the pointer is over the
# list: leaving is how a choice is dragged onto another card, and the rows have to
# stay where they are while the pointer is out there.
func _slide() -> void:
	if not get_global_rect().has_point(get_global_mouse_position()):
		return
	var index = _row.get_index()
	if _moved.y <= -_row.rect_size.y and index > 0:
		move_child(_row, index - 1)
		_moved = Vector2.ZERO
	elif _moved.y >= _row.rect_size.y and index < get_child_count() - 1:
		move_child(_row, index + 1)
		_moved = Vector2.ZERO


func _row_at(point: Vector2) -> Control:
	for row in get_children():
		if row is Control and row.get_global_rect().has_point(point):
			return row
	return null
