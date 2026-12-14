extends Button

signal option_pressed(destinationLabel)

var destinationLabel

func _on_Option_button_up() -> void:
	emit_signal("option_pressed", destinationLabel)
