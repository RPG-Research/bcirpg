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
const WINDOW_SCRIPT = preload("res://user_interface/persistent_window.gd")
# The marker open_or_raise sets on the content it instances, so a window it
# opened can be found again even where the scene's own path is not readable.
const SCENE_META := "scene_path"
# What a window says it is one of, when one scene is opened more than once: a
# window opened for a node of a document is that node's window and not another
# node's. A window opened with no key is the scene's one window, as before.
const KEY_META := "window_key"


# Opens a window holding `content` in `host`, and returns the panel the caller
# owns. Where the window sits is the caller's business: a menu button leaves the
# panel where it opens, a screen opening one beside itself sets its anchors.
# The panel enters the tree before its content does: the chrome - how tall the
# title bar is under the theme in effect - is fitted when the panel is ready,
# and content that places itself down a side of the screen asks the panel for
# that height so its title bar stays below the menu row. Content sized before
# the fitting would read the default theme's bar and start over the menu row at
# a larger type.
# The window's edge is raised once the content is in, because the content draws
# to the window's own edge and would otherwise cover the outline with its own.
static func open(host: Node, content: Node, title: String) -> Control:
	var panel = PANEL.instance()
	panel.set_window_title(title)
	host.add_child(panel)
	panel.add_child(content)
	panel.raise_edge()
	return panel


#FUNCTION: A window already holding a scene
#Params: the host windows live in, the scene's path, and the key it was opened
#	with when one scene is opened more than once
#Returns: the panel holding that scene, or null when none does
#Notes: Every panel holds its content as its one child, and a content the app
#	instanced carries the scene it came from. The last match is the one to use,
#	because later children draw over earlier ones when two windows show the
#	same scene. A key asks for one window of that scene - the item a window was
#	opened on - and a window opened without one is not it: the scene's own window
#	and a window per node are two different questions, and a keyless scene always
#	finds its own.
static func find_scene(host: Node, scene_path: String, key = null) -> Control:
	var found = null
	for content in all_scenes(host, scene_path):
		if key != null and str(content.get_meta(KEY_META, "")) != str(key):
			continue
		found = content.get_parent()
	return found


#FUNCTION: Every window holding a scene
#Params: the host windows live in, and the scene's path
#Returns: the contents of those windows, in the order they were opened
#Notes: What a caller wants when one scene's windows have to be handled together
#	rather than singled out: the window that owns a file puts away the ones the app
#	opened on its nodes, so none is left holding work nothing will write.
static func all_scenes(host: Node, scene_path: String) -> Array:
	var found = []
	if host == null:
		return found
	for child in host.get_children():
		if not (child is Control):
			continue
		for content in child.get_children():
			if content.get_filename() == scene_path or _same_scene(content, scene_path):
				found.append(content)
	return found


# Whether a content came from a scene, by the path it carries: a scene Godot
# loaded has a filename, and one the app instanced carries the marker instead.
static func _same_scene(content: Node, scene_path: String) -> bool:
	return content.has_meta(SCENE_META) and str(content.get_meta(SCENE_META)) == scene_path


# Brings a window to the front of the host's children, where it draws over the
# ones behind it. A window that is not in the tree has nowhere to be raised to.
static func raise_window(window: Control) -> void:
	if window != null and window.is_inside_tree():
		window.raise()


#FUNCTION: Raise the window a press lands on
#Params: the host the windows are children of, and where the pointer pressed
#Returns: the window raised, or null when the press was not on one
#Notes: The windows overlap, so the one that was pushed behind has to be brought
#	back by pressing it - the item window stuck over the window under it is the
#	window that never heard the press. The hit test is here rather than in the
#	panel because a panel's own controls take the pointer for themselves: a
#	press on a button never reaches the panel under it, and every part of a
#	window is some control or another. At the host the windows are siblings, and
#	the last one whose room holds the point is the one drawn in front of it.
#	A dialog on the screen keeps the front: the question the author is answering
#	is drawn over the windows, and a press beside it must not shuffle them.
static func raise_window_at(host: Node, point: Vector2) -> Control:
	if host == null or not host.is_inside_tree():
		return null
	if _dialog_open(host):
		return null
	var children = host.get_children()
	for index in range(children.size() - 1, -1, -1):
		var window = children[index]
		if not _is_window(window) or not window.visible:
			continue
		if window_rect(window).has_point(point):
			raise_window(window)
			return window
	return null


# The room a window takes on the screen: its own rect plus the chrome drawn
# outside it - the title bar above, the resize borders and corners around - so
# pressing any part of a window brings it forward, not only its form.
static func window_rect(window: Control) -> Rect2:
	var rect = window.get_global_rect()
	for child in window.get_children():
		if child is Control:
			rect = rect.merge(child.get_global_rect())
	return rect


# Whether a panel is one of the app's windows: the panels all carry the one
# script, and a screen or a spacer in the host's children does not.
static func _is_window(node) -> bool:
	return node is Control and node.get_script() == WINDOW_SCRIPT


# Whether a dialog is up anywhere in the app, over the windows. The app's
# questions - About, a file picker, a close question - are popups, and while one
# is shown a press must leave the windows where the author put them.
static func _dialog_open(host: Node) -> bool:
	var scene = host.get_tree().current_scene
	if scene == null:
		scene = host
	return _has_popup(scene)


static func _has_popup(node: Node) -> bool:
	for child in node.get_children():
		if child is Popup and child.is_visible_in_tree():
			return true
		if _has_popup(child):
			return true
	return false


#FUNCTION: Open a scene, or bring up the window that already shows it
#Params: the host, the scene's path, the title to give a new window, and the key
#	this window is one of when the same scene is opened per node
#Returns: the panel showing the scene, or null when the scene is not there
#Notes: What a menu command wants: asking for an editor that is already open
#	brings that window up rather than stacking a second copy of it. A scene the
#	build does not carry opens nothing. A key is for a scene opened once per node
#	of a document: the node's window comes up rather than a second one, and two
#	nodes are two windows - and a new window of a kind already on screen steps out
#	from the furthest of them rather than opening exactly over it.
static func open_or_raise(host: Node, scene_path: String, title: String, key = null) -> Control:
	var found = find_scene(host, scene_path, key)
	if found != null:
		raise_window(found)
		return found
	if not ResourceLoader.exists(scene_path):
		return null
	var prior = _window_furthest_down_right(host, scene_path)
	var content = ResourceLoader.load(scene_path).instance()
	content.set_meta(SCENE_META, scene_path)
	if key != null:
		content.set_meta(KEY_META, key)
	var panel = open(host, content, title)
	if prior != null:
		_step_out(panel, prior)
	return panel


#FUNCTION: The window a new one of a scene steps out from
#Params: the host windows live in, and the scene's path
#Returns: the panel of the scene's window furthest right and down, or null when
#	none is up
#Notes: The windows of one scene are one kind: every space of a module opens the
#	same place window, every creature the same creature window. A new window steps
#	out from the one whose corner is furthest right and down, not from the one
#	opened last: the windows of a kind form a staircase, and the staircase
#	continues from its far end however the author has since raised or dragged them.
static func _window_furthest_down_right(host: Node, scene_path: String) -> Control:
	var found = null
	var corner = -INF
	for content in all_scenes(host, scene_path):
		var panel = content.get_parent()
		if not (panel is Control):
			continue
		var place = panel.rect_position
		if found == null or place.x + place.y > corner:
			found = panel
			corner = place.x + place.y
	return found


#FUNCTION: Step a new window out from the one of its kind already up
#Params: the new panel, and the panel it steps out from
#Returns: nothing
#Notes: The new window takes the older one's place and size - the size its
#	content asked for, or the size the author last dragged a window of that kind
#	to - and starts one title bar lower and to the right, so the window behind
#	keeps its title and its right and bottom edges in view and the kind reads as
#	a stack rather than as one window. The bar's height is the one the panel
#	fitted to the theme, so a larger type steps further. A maximised window has no
#	place of its own to copy, and the new one is left where its content put it.
static func _step_out(panel: Control, prior: Control) -> void:
	if prior.get("normal_state") != null:
		return
	var bar = prior.get("chrome_bezel_top")
	if typeof(bar) != TYPE_REAL and typeof(bar) != TYPE_INT:
		return
	var offset = float(bar)
	panel.anchor_left = prior.anchor_left
	panel.anchor_top = prior.anchor_top
	panel.anchor_right = prior.anchor_right
	panel.anchor_bottom = prior.anchor_bottom
	panel.margin_left = prior.margin_left + offset
	panel.margin_top = prior.margin_top + offset
	panel.margin_right = prior.margin_right + offset
	panel.margin_bottom = prior.margin_bottom + offset
