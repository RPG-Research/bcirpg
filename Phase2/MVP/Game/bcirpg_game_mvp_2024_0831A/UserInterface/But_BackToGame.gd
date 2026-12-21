#BUT_BACKTOGAME:
#	Leaves the screen this button is on and puts the game that was set aside back
#	on screen. What resuming means is GameCurrent's - the same call the single
#	player screen's Continue makes - so this is only the part about the screen
#	being left.
#	The same button is the way back out of Game Options, History, Save Game and
#	Settings, so the screen it takes down is found by walking up to the root
#	rather than named here.

extends Button

const MENU_SCENE = "res://Screens/MenuScreen.tscn"


func _on_button_up() -> void:
	var session = get_node("/root/GameCurrent")
	if session.back_to_game(_screen_root()):
		return
	#Nothing to go back to: every screen this button is on is opened from a play,
	#	so this is a screen whose game is gone. The menu is the app's home, and
	#	leaving for it beats a button that does nothing - and this screen is one
	#	change_scene would not take down, so the change is GameCurrent's.
	session.leave_screen(self, MENU_SCENE)


#FUNCTION: The screen this button is on
#Params: None
#Returns: the node it was put on screen in, or the button itself when it is not
#	in the tree
func _screen_root() -> Node:
	var root_node = get_node("/root")
	var node = self
	while node.get_parent() != null and node.get_parent() != root_node:
		node = node.get_parent()
	return node
