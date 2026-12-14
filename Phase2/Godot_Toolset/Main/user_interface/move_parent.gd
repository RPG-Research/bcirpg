#MOVE STRIP:
#	The title bar of the panel it belongs to. A left press that lands on the
#	strip drags the panel until the button comes up, and a double-click on it
#	toggles the panel between its place and the whole app window.
#	The press is what arms the drag, so a press that landed anywhere else - in
#	the form, on a border, with a button that is not the left one - is not a
#	grab. The hover flag is the tie-breaker only: the strip and the resize
#	borders overlap at the corners, and which of the two the pointer is over is
#	what says which of them the drag is.

extends Control

var mouse_in_move_area = false
var is_dragging = false


func _ready():
	connect("mouse_entered", self, "_mouse_entered_move_area")
	connect("mouse_exited", self, "_mouse_exited_move_area")

func _mouse_entered_move_area():
	mouse_in_move_area = true

func _mouse_exited_move_area():
	mouse_in_move_area = false

func _input(event):
	if event is InputEventMouseButton and event.button_index == BUTTON_LEFT:
		if event.doubleclick and get_global_rect().has_point(event.position):
			is_dragging = false
			_toggle_maximize()
			return
		is_dragging = event.pressed and get_global_rect().has_point(event.position)

	if mouse_in_move_area && event is InputEventMouseMotion:
		if is_dragging:
			get_parent().rect_position += event.relative


func _toggle_maximize():
	var panel = get_parent()
	if panel != null and panel.has_method("toggle_maximize"):
		panel.toggle_maximize()
