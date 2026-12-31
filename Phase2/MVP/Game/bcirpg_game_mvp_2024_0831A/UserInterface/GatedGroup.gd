#GATED GROUP:
#	One switch and the rows it decides, drawn as one panel whose heading is the
#	switch.
#	An aspect of a thing is one answer: `equip` says both that the kind has a
#	place on the body and what that place is worth, `charges` both that there is
#	a pool and how big it is (ItemSchemas.md §3's dependency table). So the switch
#	and the rows that hang on it are drawn together and read together - a row
#	behind the switch is written only while it is on - rather than being asked in
#	two places on one form.
#	The toolset draws its aspects the same way (Phase2/Godot_Toolset/Main/
#	user_interface/gated_group.gd, and row_state.gd for what a row out of reach
#	is), which is where this shape comes from: a group is asked, never a row
#	inside it, so a form and a screen cannot disagree about what "off" means.
#	What "off" means is stated once, below, and every group in every form follows:
#	one word to change, so a change of paradigm - the rows faint where they are,
#	or out of the form until the switch is on again - is made in one place.

extends PanelContainer

#What a group whose switch is off does to the rows behind it. "disable": the rows
#	stay where they are and go faint, with nothing on them taking the keyboard.
#	"hide": the rows come out of the form while the switch is off.
const WHEN_CLOSED := "disable"

#How faint a row goes while its switch is off: still read, and read as not being
#	asked about. The toolset's own RowState.FADED.
const FADED := Color(1, 1, 1, 0.45)

#Where a control's own place in the focus chain is kept while a group is holding
#	it out of reach, so it is handed back as it was and not as this component
#	guesses it was.
const STOP = "gated_group_focus_mode"

#The rows behind the switch have come into reach or gone out of it: to a player
#	walking this screen with Tab it is not the shape it was, so the chain is made
#	again (CharacterEditor._wire_row_focus).
signal rows_changed

onready var gate = get_node("Margin/Box/Gate")
onready var fields = get_node("Margin/Box/Fields")


#FUNCTION: Take the switch and show the rows as it says (internal)
#Params: None
#Returns: Nothing; all work done in function
func _ready() -> void:
	gate.connect("toggled", self, "_on_gate_toggled")
	refresh()


#FUNCTION: The rows, as the switch says they are
#Params: None
#Returns: Nothing; every row in the group is live or out of reach
#Notes: Asked again when a form is filled from a record and whenever the switch
#	is turned, so the rows follow the box whichever way its state arrived. This is
#	the one place a group's off-state is decided, and the reason a form never
#	reaches a grouped row itself: it calls this, and the policy above is what
#	happens to every row it holds.
func refresh() -> void:
	if gate == null:
		return
	var live = bool(gate.pressed)
	for row in fields.get_children():
		if WHEN_CLOSED == "hide":
			row.visible = live
		else:
			_set_row_live(row, live)


#FUNCTION: The switch was turned (internal)
#Params: the state on the box, which the box itself is read for
#Returns: Nothing; the rows follow it, and the screen is told its shape changed
func _on_gate_toggled(_pressed: bool) -> void:
	refresh()
	emit_signal("rows_changed")


#FUNCTION: One row, live or out of the author's reach (internal)
#Params: the row, and whether the switch is on
#Returns: Nothing; all work done in function
#Notes: The row stays where it is. A form that reshaped itself as switches were
#	turned would move every row below the one that changed and lose the author's
#	place, so a row with nothing to say is drawn faint instead - what the field is
#	for is still read - and what is on it stops taking input: a box that is not
#	editable, a switch that cannot be pressed.
#	It also stops being a stop on the way through the screen. Godot 3.5 walks
#	onto a button that is disabled and onto a LineEdit that is not editable, so a
#	row that says nothing would cost a player two presses to pass - and this
#	screen is played with Tab and Enter alone (CharacterSchema.md), so a field
#	that is out of reach is out of the chain as well.
#	(In Godot 4, `editable = false` and `disabled = true` still leave a control
#	focusable, so this half is the same there.)
func _set_row_live(row, live: bool) -> void:
	row.visible = true
	row.modulate = Color(1, 1, 1, 1) if live else FADED
	for control in row.get_children():
		_set_live(control, live)


#FUNCTION: One control, live or out of reach (internal)
#Params: the control, and whether the switch is on
#Returns: Nothing; a kind this walk does not know - a Label - is left alone,
#	which is what it wants: it takes no input to begin with
func _set_live(control, live: bool) -> void:
	if control is LineEdit or control is TextEdit or control is SpinBox:
		control.editable = live
	elif control is BaseButton:
		control.disabled = not live
	else:
		return
	var stop = control.get_meta(STOP) if control.has_meta(STOP) else control.focus_mode
	control.set_meta(STOP, stop)
	control.focus_mode = stop if live else Control.FOCUS_NONE
