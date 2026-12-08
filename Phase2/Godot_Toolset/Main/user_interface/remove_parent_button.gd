#CLOSE WINDOW BUTTON:
#	Closes the panel it sits in. The button sits in the title bar's row rather
#	than directly in the panel, so the panel is found by walking up rather than
#	by taking the parent. The panel is asked to close rather than freed here, so
#	content holding unsaved work gets to refuse.

extends Button


func _on_close_window_button_up():
	var panel = _find_panel()
	if panel == null:
		return
	if panel.has_method("request_close"):
		panel.request_close()
	else:
		panel.queue_free()


func _find_panel():
	var node = get_parent()
	while node != null:
		if node.has_method("set_window_title"):
			return node
		node = node.get_parent()
	return null
