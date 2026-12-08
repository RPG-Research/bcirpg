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
	if event is InputEventMouseButton:
		if event.doubleclick and mouse_in_move_area:
			is_dragging = false
			_toggle_maximize()
			return
		if event.is_pressed():
			is_dragging = true
		elif not event.is_pressed():
			is_dragging = false

	if mouse_in_move_area && event is InputEventMouseMotion:
		if is_dragging:
			get_parent().rect_position += event.relative


func _toggle_maximize():
	var panel = get_parent()
	if panel != null and panel.has_method("toggle_maximize"):
		panel.toggle_maximize()
