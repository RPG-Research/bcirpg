#SLIDER CONTROLS:
#	Tabbing to a slider gave the player nothing to see. The theme gives a slider
#	no focus stylebox and its highlighted grabber is the same as the ordinary one,
#	so this draws the cue the rest of the game shows focus with - the amber box a
#	text field gets - over the slider while the keyboard is on it.
#	It also lets ui_accept step the slider, for keyboard and switch players.

extends HSlider

#The amber the Lantern theme draws focus in; the Dark and Light themes have no
#focus stylebox at all, so this is the one colour that cues on all three.
const FOCUS_COLOUR = Color(1.0, 0.757, 0.271)
const FOCUS_BORDER_WIDTH = 3
const FOCUS_CORNER_RADIUS = 6

var focus_ring: Panel


func _ready():
	focus_ring = Panel.new()
	focus_ring.name = "FocusRing"
	#A ring, not a cover: the fill is what the slider is showing.
	focus_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	#Drawn on the slider's own rect, not around it. A scroller shows the rect of
	#	the control it has scrolled to and nothing outside it, so a cue that stands
	#	out by even three pixels loses its border at whichever edge the list was
	#	scrolled to: the settings screen's sliders had no left border, the list
	#	having been scrolled to put them at its left edge, and the ones Tab reached
	#	at the end of a scroll lost it on that side. The slider's own rect is what
	#	the scroller keeps in view, so a cue drawn inside it is always whole - and
	#	there is room for it, the track being drawn with a few pixels of air above
	#	and below. It does take the outermost pixels of the grabber when the slider
	#	rests at either end, which is the price of a cue that is never cut.
	focus_ring.anchor_right = 1.0
	focus_ring.anchor_bottom = 1.0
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
