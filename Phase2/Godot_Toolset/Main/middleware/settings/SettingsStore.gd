#SETTINGS STORE:
#	The one reader and writer of the app's settings file. Every concern keeps
#	its own section - the workspace in [workspace], the text scale in
#	[display], the window's place in [window] - and all of them share the one
#	file, so a save reads the file first and writes it back whole. A fresh
#	ConfigFile would drop the sections the saver did not know about, which is
#	how the workspace was once lost to a scale change.
#
#	The file lives under user://, the directory the app owns: never the
#	author's workspace, and never the app's own res:// code, which is read-only
#	once exported.

extends Reference


static func load_value(path: String, section: String, key: String, default = null):
	var config = ConfigFile.new()
	if config.load(path) != OK:
		return default
	# A nil default is not a default to the ConfigFile: it answers with an
	# error for a key it does not hold, so a missing key is asked for first.
	if not config.has_section_key(section, key):
		return default
	return config.get_value(section, key, default)


static func save_value(path: String, section: String, key: String, value) -> void:
	save_values(path, section, {key: value})


static func save_values(path: String, section: String, values: Dictionary) -> void:
	var config = ConfigFile.new()
	config.load(path)
	for key in values:
		config.set_value(section, key, values[key])
	config.save(path)


#FUNCTION: Window on screen
#Params: the window's rect, and the rects of the screens there are
#Returns: the rect, kept where a screen can show it
#Notes: A remembered window is put back where it was, but only where some
#	screen reaches it: a window remembered on a monitor that is no longer
#	attached would come back where nobody can see or grab it. A window larger
#	than any screen is shrunk to the largest; one that no screen overlaps is
#	put in the middle of the first screen.
static func fit_on_screens(rect: Rect2, screens: Array) -> Rect2:
	var fitted = rect
	if screens.size() == 0:
		return fitted
	var largest = screens[0].size
	for screen in screens:
		largest = Vector2(max(largest.x, screen.size.x), max(largest.y, screen.size.y))
	fitted.size = Vector2(min(rect.size.x, largest.x), min(rect.size.y, largest.y))
	for screen in screens:
		var on_it = screen.clip(fitted)
		if on_it.size.x >= 40 and on_it.size.y >= 20:
			return fitted
	var first = screens[0]
	fitted.position = first.position + (first.size - fitted.size) / 2
	return fitted