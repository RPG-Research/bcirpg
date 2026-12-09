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


# Opens a window holding `content` in `host`, and returns the panel the caller
# owns. Where the window sits is the caller's business: a menu button leaves the
# panel where it opens, a screen opening one beside itself sets its anchors.
static func open(host: Node, content: Node, title: String) -> Control:
	var panel = PANEL.instance()
	panel.add_child(content)
	panel.set_window_title(title)
	host.add_child(panel)
	return panel
