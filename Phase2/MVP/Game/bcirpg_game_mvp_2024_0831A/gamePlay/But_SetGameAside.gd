#BUT_SETGAMEASIDE:
#	Opens another screen over the game that is running, without ending it: the
#	game scene is handed to GameCurrent and taken out of the tree, and the screen
#	this button names takes its place. The game is put back by that screen's own
#	way out (But_BackToGame), so a trip out of a play costs nothing and cannot
#	lose it. Every entry in the game screen's header that leaves the play for a
#	screen is one of these.
#	The plain scene-change button cannot be used from the game screen: it frees
#	the scene that is current, which is the play itself.
#	A screen opened this way is never made the current scene, and taking the game
#	out of the tree clears that (Godot 3.5 nulls current_scene when the node in it
#	leaves the tree), so a screen that is not the current scene is one that was
#	opened over a play. That is how a screen with two ways in (Settings) tells
#	which one it came through.
#	It is also why such a screen has to be taken down by hand when it leaves for
#	another scene: change_scene takes down the current scene, which this one is
#	not. GameCurrent.leave_screen is that, and every way out of one of these
#	screens comes through it.

tool
extends Button

#Creates param usable in the UI; and the params next to export make it string and file browser
export(String, FILE) var next_scene_path: = ""


func _on_button_up() -> void:
	var root_node = get_node("/root")
	var gameCurrent = get_node("/root/GameCurrent")
	var game = get_node("/root/Game")
	var nextScene = load(next_scene_path)

	gameCurrent.gameCurrent_scene = game
	root_node.remove_child(game)
	root_node.add_child(nextScene.instance())


func _get_configuration_warning() -> String:
		return "next_scene_path must be set for this button to work" if next_scene_path == "" else ""
