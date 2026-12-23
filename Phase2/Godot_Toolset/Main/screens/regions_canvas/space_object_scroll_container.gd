#SPACE OBJECT SCROLL CONTAINER:
#	A card's list of choices, scrolled when it is too long for the card and letting
#	the wheel through when it is not: the wheel over a card with room for all its
#	choices is the canvas's, and zooms, rather than being eaten by a list with
#	nothing to scroll.
#	Copied from the XML editor's canvas (screens/wizards/module_creation/
#	space_object_scroll_container.gd) unchanged in what it does.

extends ScrollContainer


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == BUTTON_WHEEL_UP || event.button_index == BUTTON_WHEEL_DOWN:
			if get_child(0).rect_size.y > rect_size.y:
				accept_event()
