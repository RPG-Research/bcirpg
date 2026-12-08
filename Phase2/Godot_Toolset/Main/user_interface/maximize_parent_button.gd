#MAXIMIZE WINDOW BUTTON:
#	Toggles the panel it sits in between its normal place and the whole app
#	window. The panel owns the state; this only asks it and shows the result.

extends Button


func _ready():
	connect("button_up", self, "_on_maximize_button_up")


func _on_maximize_button_up():
	var panel = get_parent()
	if panel == null or not panel.has_method("toggle_maximize"):
		return
	var maximized = panel.toggle_maximize()
	text = "rest" if maximized else "max"