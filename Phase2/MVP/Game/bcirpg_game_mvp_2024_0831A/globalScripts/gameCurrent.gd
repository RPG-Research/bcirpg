#gameCurrent: 
#	Simple singleton script for storing persistent game cene paths. 
#	These must then not be destroyed, but manually removed as a child of the 
#	node and they can always be re-added as needed. 

extends Node

var gameCurrent_scene

#Set by a screen before it changes to the Game scene; the Game consumes and
#	clears them in _ready(). One of the paths is set at a time: a module path
#	for a new game (the module picker) or a save path for a loaded one (Load
#	Game); pending_genre is the new game's genre, chosen on Player Selection.
#	A save's own module and genre override both. #127.
var pending_module_path = ""
var pending_save_path = ""
var pending_genre = "" 

	
#If the game quits while the game scene is set aside (e.g. from MoreOptions),
#	nothing else will free it.
func _exit_tree() -> void:
	if is_instance_valid(gameCurrent_scene) && !gameCurrent_scene.is_inside_tree():
		gameCurrent_scene.free()
