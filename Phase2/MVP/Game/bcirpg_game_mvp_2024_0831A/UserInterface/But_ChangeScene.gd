#BUT_CHANGESCENE:
#	Generic template script allowing GUI linking of scenes by button press.

tool
extends Button

#Creates param usable in the UI; and the params next to export make it string and file browser
export(String, FILE) var next_scene_path: = ""



func _on_But_NewGame_button_up():
	#The screen this button is on goes down with the change: one opened over a
	#	play (the main menu, from the game screen's header) is not the scene
	#	change_scene would take down, so GameCurrent takes it down - see
	#	leave_screen.
	get_node("/root/GameCurrent").leave_screen(self, next_scene_path)


func _get_configuration_warning() -> String:
	return "next_scene_path must be set for this button to work" if next_scene_path == "" else ""

