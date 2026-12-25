#SPACE OBJECT SCROLL CONTAINER:
#	A card's list of choices, scrolled when it is too long for the card and letting
#	the wheel through when it is not: the wheel over a card with room for all its
#	choices is the canvas's, and zooms, rather than being eaten by a list with
#	nothing to scroll.
#	The list is also the control a hover over the rows finds - the rows and the
#	list itself take neither a press nor a hover - so it answers with the card's
#	one hovertext, drawn at the app's scale rather than the canvas's zoom.
#	Copied from the XML editor's canvas (screens/wizards/module_creation/
#	space_object_scroll_container.gd), changed by the hovertext above.

extends ScrollContainer

const AppScaleTooltip = preload("res://user_interface/app_scale_tooltip.gd")


# The hovertext is the card's, which hands this list the same words it carries;
# at zoom one build() returns nothing and the engine's own tooltip stands.
func _make_custom_tooltip(text: String) -> Control:
	return AppScaleTooltip.build(self, text)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == BUTTON_WHEEL_UP || event.button_index == BUTTON_WHEEL_DOWN:
			if get_child(0).rect_size.y > rect_size.y:
				accept_event()
