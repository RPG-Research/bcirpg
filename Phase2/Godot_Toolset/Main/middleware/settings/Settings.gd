#SETTINGS:
#	The toolset's own preferences: where the workspace is, how large the type
#	is drawn, where the app's window sits and how big it is, and which items
#	file the item wizard was last working on in that workspace. They are kept
#	in one small config file under user:// - the directory the app owns, never
#	the author's workspace and never the app's own res:// code, which is
#	read-only once exported.
#
#	One store owns the file: every concern reads and writes its own section
#	through SettingsStore, which reads the file before writing it back whole,
#	so a save by one can never drop what another keeps. Tests point `path` at
#	a file of their own, so a run never reads or writes the author's.
#
#	Godot 3.5 has no window moved or resized notification, so the window's
#	place is remembered when the app is asked to quit - however it was asked -
#	and when it loses focus, and it is put back when the app starts. It is only
#	put back where a screen can show it: a window remembered on a monitor that
#	is no longer attached would come back where nobody can see it.

extends Node

const Store = preload("res://middleware/settings/SettingsStore.gd")

const DEFAULT_PATH := "user://toolset.cfg"
const WINDOW_SECTION := "window"
const SIZE_KEY := "size"
const POSITION_KEY := "position"
const MAXIMIZED_KEY := "maximized"

# Where the settings are kept. A test points this at a file of its own.
var path = DEFAULT_PATH


func _ready() -> void:
	restore_window()


func get_value(section: String, key: String, default = null):
	return Store.load_value(path, section, key, default)


func set_value(section: String, key: String, value) -> void:
	Store.save_value(path, section, key, value)


# Writes several keys of one section together, in one pass over the file, for
# the settings that are one fact about the app and want to be kept as one.
func set_values(section: String, values: Dictionary) -> void:
	Store.save_values(path, section, values)


#FUNCTION: The app's window
#Notes: Where the window sits and how big it is, kept with the rest of the
#	app's preferences. The three keys are written together, in one pass over
#	the file, since they are one fact about the window.
func save_window() -> void:
	set_values(WINDOW_SECTION, {
		SIZE_KEY: OS.window_size,
		POSITION_KEY: OS.window_position,
		MAXIMIZED_KEY: OS.window_maximized,
	})


# Puts the remembered window back, kept where a screen can show it. An app
# started without one keeps the size the project gives it.
func restore_window() -> void:
	var size = get_value(WINDOW_SECTION, SIZE_KEY, null)
	if not (size is Vector2):
		return
	var somewhere = Rect2(get_value(WINDOW_SECTION, POSITION_KEY, Vector2.ZERO), size)
	var fitted = Store.fit_on_screens(somewhere, screen_rects())
	OS.window_size = fitted.size
	OS.window_position = fitted.position
	if bool(get_value(WINDOW_SECTION, MAXIMIZED_KEY, false)):
		OS.window_maximized = true


# The screens there are, as the rects the window is kept within.
func screen_rects() -> Array:
	var rects = []
	for screen in range(OS.get_screen_count()):
		rects.append(Rect2(OS.get_screen_position(screen), OS.get_screen_size(screen)))
	return rects


func _notification(what: int) -> void:
	if what == MainLoop.NOTIFICATION_WM_QUIT_REQUEST or what == MainLoop.NOTIFICATION_WM_FOCUS_OUT:
		save_window()