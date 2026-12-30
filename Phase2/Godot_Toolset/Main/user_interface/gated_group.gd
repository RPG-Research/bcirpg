#GATED GROUP:
#	An aspect's switch and the rows it decides, drawn as one panel whose heading is
#	the switch. Every aspect a form turns on and off this way wears this shape - the
#	item form's takeable, weapon, equippable, container, spendable-by-charges,
#	breakable and capability gate, and the use card's gate and its whole-item cost -
#	so what "off" means is stated once, here, and every group in every form follows.
#
#	The panel's own shape is three nodes the scene writes: this PanelContainer, a
#	Box, and inside it the Gate (the CheckBox that heads the group) and the Fields
#	(the rows the switch decides, one row each).
#
#	A group is one switch and the fields behind it, drawn together because they are
#	one answer: ItemSchemas.md §3's dependency table states which fields hang on
#	which aspect, and a form that drew the switch away from its fields would be
#	asking two questions in two places where the schema asks one.
extends PanelContainer

const RowState = preload("res://user_interface/row_state.gd")

# How a group whose switch is off reads. "disable": the rows stay in place and
# fade, their fields out of reach, so the form's shape does not move and an author
# keeps their place (row_state.gd's own note). "hide": the rows come out of the
# form while the switch is off. One word to change, and every aspect in every form
# changes together.
const WHEN_CLOSED := "disable"

# Whether the rows are live while the switch is ticked. A gate's rows are: asking
# for a capability means filling it in. A use's whole-item cost is not: the box
# ticked is the whole of what the use costs, so it is the charge counts that fall
# out of reach (use_card.gd).
export var live_when_ticked := true

onready var gate = get_node("Box/Gate")
onready var fields = get_node("Box/Fields")


#FUNCTION: The rows, as the switch says they are (internal)
#Notes: Asked again when a form fills a record and whenever the switch is turned,
#	so the rows follow the box whichever way its state arrived.
func _ready() -> void:
	refresh()


#FUNCTION: A group's rows, set from its switch
#Params: nothing
#Returns: nothing
#Notes: The one place a group's off-state is decided, so a form never reaches a
#	grouped row itself: it calls this and the policy above is what happens.
func refresh() -> void:
	if gate == null:
		return
	var live = gate.pressed == live_when_ticked
	for row in fields.get_children():
		if WHEN_CLOSED == "hide":
			row.visible = live
		else:
			RowState.enabled(row, live)
