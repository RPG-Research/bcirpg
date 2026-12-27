#ROW STATE:
#	What a form does to a row it is not asking the author about: the row stays
#	where it is and fades, and the fields on it stop taking the keyboard.
#	A form's rows do not come and go as switches are turned - a field that vanished
#	would move every row below it, and an author reading down a form would lose
#	their place every time they turned something off. So a row with nothing to say
#	yet is drawn faintly and out of reach instead, and comes back where it was.
#	The two halves are here rather than in each form because getting one without
#	the other is a field that looks dead and still takes the caret, or one that is
#	unreachable but reads as live. Both forms that draw gated rows - an item's
#	definition and one of its uses - ask this, so a row behaves the same in either.

extends Reference

# How faint a row goes when it is out of reach. Not invisible: what the field is
# for is still read, which is the point of keeping it in place.
const FADED := Color(1, 1, 1, 0.45)


#FUNCTION: A row out of the author's reach
#Params: the row, and whether it is being asked about
#Returns: nothing
#Notes: The whole row: it stays visible, it fades, and each field on it stops
#	taking input. A field the walk does not know - a Label - is left as it is, and
#	a row that holds rows hands each of them here rather than nesting one inside
#	another.
static func enabled(row: Control, on: bool) -> void:
	row.visible = true
	faded(row, on)
	for child in row.get_children():
		editable(child, on)


#FUNCTION: A field that stops taking input, without being faded
#Params: the field, and whether it is being asked about
#Returns: nothing
#Notes: For a field whose dimming its own row already carries: a fade here would
#	be multiplied into the row's, so a field inside a faded row would go fainter
#	than its neighbours. A control type this does not know is left alone, which is
#	what a Label wants - it takes no input to begin with.
static func editable(control: Node, on: bool) -> void:
	if control is LineEdit:
		control.editable = on
	elif control is SpinBox:
		control.editable = on
	elif control is TextEdit:
		control.editable = on
	elif control is OptionButton:
		control.disabled = not on
	elif control is CheckBox:
		control.disabled = not on
	elif control is Button:
		control.disabled = not on


#FUNCTION: One control, faded or not
#Params: the control, and whether it is being asked about
#Returns: nothing
#Notes: What `enabled` does to a row, for a control that stands on a row rather
#	than being one - a field beside a field, where each is gated on its own.
static func faded(control: Control, on: bool) -> void:
	control.modulate = Color(1, 1, 1, 1) if on else FADED
