#MENUSERVEROPTIONS:
#	The multiplayer screen. It is shown with its four multiplayer options switched
#	off (see the scene), because the game has no multiplayer in it yet: pressing one
#	did nothing, and three of them had lost the script their scene carries, so
#	pressing one raised an error instead of doing nothing quietly.
#	What is left on is the way back to the main menu, and the keyboard starts there.

extends Control

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	$VBoxContainer/But_MainMenu.call_deferred("grab_focus")
