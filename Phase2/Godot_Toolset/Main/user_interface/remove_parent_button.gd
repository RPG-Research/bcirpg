#CLOSE WINDOW BUTTON:
#	Closes the panel it sits in. The button sits in the title bar's row rather
#	than directly in the panel, so the panel is found by walking up rather than
#	by taking the parent.

extends Button


func _on_close_window_button_up():
	var panel = _find_panel()
	if panel != null:
		panel.queue_free()


func _find_panel():
	var node = get_parent()
	while node != null:
		if node.has_method("set_window_title"):
			return node
		node = node.get_parent()
	return null
