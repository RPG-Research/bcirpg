#OPEN IN WINDOW BUTTON:
#	A menu button that opens its scene in a window of the app's own. Godot 4 has
#	resizable non-popup windows to do this with; in 3.x the app makes its own out
#	of panels, which is what window_opener.gd is for.

extends Button

const WindowOpener = preload("res://user_interface/window_opener.gd")

export(String, FILE) var scene_path: = "Scene Path"
export(String) var window_title = "New Window"


func _ready():
	connect("button_up", self, "_on_button_up")


func _on_button_up():
	if not ResourceLoader.exists(scene_path):
		return
	WindowOpener.open(get_tree().current_scene, ResourceLoader.load(scene_path).instance(), window_title)
