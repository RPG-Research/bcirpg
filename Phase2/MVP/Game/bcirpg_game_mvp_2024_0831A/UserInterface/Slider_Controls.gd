#SLIDER CONTROLS:
#	Tabbing to a slider gave the player nothing to see. The theme gives a slider
#	no focus stylebox and its highlighted grabber is the same as the ordinary one,
#	so this draws the cue the rest of the game shows focus with - the amber box a
#	text field gets - around the slider while the keyboard is on it.
#	It also lets ui_accept step the slider, for keyboard and switch players.

extends HSlider

#The amber the Lantern theme draws focus in; the Dark and Light themes have no
#focus stylebox at all, so this is the one colour that cues on all three.
const FOCUS_COLOUR = Color(1.0, 0.757, 0.271)
const FOCUS_BORDER_WIDTH = 3
const FOCUS_CORNER_RADIUS = 6
const FOCUS_OUTSET = 3.0

var focus_ring: Panel


func _ready():
	focus_ring = Panel.new()
	focus_ring.name = "FocusRing"
	#A ring, not a cover: the fill is what the slider is showing.
	focus_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_ring.anchor_right = 1.0
	focus_ring.anchor_bottom = 1.0
	focus_ring.margin_left = -FOCUS_OUTSET
	focus_ring.margin_top = -FOCUS_OUTSET
	focus_ring.margin_right = FOCUS_OUTSET
	focus_ring.margin_bottom = FOCUS_OUTSET
	focus_ring.add_stylebox_override("panel", _focus_ring_style())
	focus_ring.visible = false
	add_child(focus_ring)
	connect("focus_entered", self, "_on_focus_changed", [true])
	connect("focus_exited", self, "_on_focus_changed", [false])


func _focus_ring_style() -> StyleBoxFlat:
	var ring = StyleBoxFlat.new()
	ring.bg_color = Color(0, 0, 0, 0)
	ring.border_color = FOCUS_COLOUR
	ring.set_border_width_all(FOCUS_BORDER_WIDTH)
	ring.set_corner_radius_all(FOCUS_CORNER_RADIUS)
	return ring


#FUNCTION: Show or hide the focus cue
#Params: whether the slider holds the keyboard's focus now
#Returns: None
func _on_focus_changed(focused: bool) -> void:
	if focus_ring != null:
		focus_ring.visible = focused


func _input(event):
	if event.is_action_pressed("ui_accept") && get_focus_owner() == self:
		if value >= max_value:
			value = min_value
		else:
			value = value + step
