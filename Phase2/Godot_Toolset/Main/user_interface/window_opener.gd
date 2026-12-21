#WINDOW OPENER:
#	The app's windows are controls rather than OS windows: opening one is a panel
#	with the scene inside it, added to the app's scene. The menu buttons and the
#	screens that open a window of their own go through here, so a window is put
#	together the same way wherever it is opened from.
#	The panel is a sibling of whatever opened it, never a child of it: the title
#	bar drags the panel it belongs to, so a panel inside a panel would drag its
#	host instead of itself. The caller keeps the panel it is handed, which is what
#	lets it put the window away again when it goes.

extends Reference

const PANEL = preload("res://user_interface/PersistentWindow.tscn")
# The marker open_or_raise sets on the content it instances, so a window it
# opened can be found again even where the scene's own path is not readable.
const SCENE_META := "scene_path"


# Opens a window holding `content` in `host`, and returns the panel the caller
# owns. Where the window sits is the caller's business: a menu button leaves the
# panel where it opens, a screen opening one beside itself sets its anchors.
# The window's edge is raised once the content is in, because the content draws
# to the window's own edge and would otherwise cover the outline with its own.
static func open(host: Node, content: Node, title: String) -> Control:
	var panel = PANEL.instance()
	panel.add_child(content)
	panel.set_window_title(title)
	panel.raise_edge()
	host.add_child(panel)
	return panel


#FUNCTION: A window already holding a scene
#Params: the host windows live in, and the scene's path
#Returns: the panel holding that scene, or null when none does
#Notes: Every panel holds its content as its one child, and a content the app
#	instanced carries the scene it came from. The last match is the one to use,
#	because later children draw over earlier ones when two windows show the
#	same scene.
static func find_scene(host: Node, scene_path: String) -> Control:
	if host == null:
		return null
	var found = null
	for child in host.get_children():
		if not (child is Control):
			continue
		for content in child.get_children():
			if content.get_filename() == scene_path:
				found = child
			elif content.has_meta(SCENE_META) and str(content.get_meta(SCENE_META)) == scene_path:
				found = child
	return found


# Brings a window to the front of the host's children, where it draws over the
# ones behind it. A window that is not in the tree has nowhere to be raised to.
static func raise_window(window: Control) -> void:
	if window != null and window.is_inside_tree():
		window.raise()


#FUNCTION: Open a scene, or bring up the window that already shows it
#Params: the host, the scene's path, and the title to give a new window
#Returns: the panel showing the scene, or null when the scene is not there
#Notes: What a menu command wants: asking for an editor that is already open
#	brings that window up rather than stacking a second copy of it. A scene the
#	build does not carry opens nothing.
static func open_or_raise(host: Node, scene_path: String, title: String) -> Control:
	var found = find_scene(host, scene_path)
	if found != null:
		raise_window(found)
		return found
	if not ResourceLoader.exists(scene_path):
		return null
	var content = ResourceLoader.load(scene_path).instance()
	content.set_meta(SCENE_META, scene_path)
	return open(host, content, title)
