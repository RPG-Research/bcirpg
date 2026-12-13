#SETTINGS TEST:
#	Checks the app's own preferences: the one store keeps every section in one
#	file, a save by one concern keeps what the others wrote, the current module
#	and the text scale both go through it, and a remembered window is only put
#	back where a screen can show it.
#	Run: godot3 --no-window --path Main res://test_scripts/settings_test.tscn

extends Node

const Store = preload("res://middleware/settings/SettingsStore.gd")

var failures = 0
var settings = ""
var screen = Rect2(0, 0, 1920, 1080)


func _ready() -> void:
	print("--- settings test ---")
	var dirs = Directory.new()
	dirs.make_dir_recursive("user://settings_test")
	settings = "user://settings_test/toolset.cfg"
	dirs.remove(settings)
	# A run keeps its own settings file, so it never reads or writes the
	# author's preferences.
	Settings.path = settings

	# A missing file, or a missing key in it, answers with the default.
	_check(Settings.get_value("display", "scale", 1.0) == 1.0,
		"settings with no file answer the default")
	Settings.set_value("module", "path", "/a/module")
	Settings.set_value("window", "size", Vector2(800, 500))
	_check(Settings.get_value("display", "scale", 1.0) == 1.0,
		"and a missing key answers the default beside the keys that are there")

	# Every section shares the one file, so a save by one concern has to keep
	# what the others wrote.
	_check(Settings.get_value("module", "path", "") == "/a/module",
		"a setting is kept where the app keeps its preferences")
	Settings.set_value("display", "scale", 1.5)
	_check(Settings.get_value("module", "path", "") == "/a/module" and
		Settings.get_value("window", "size", Vector2()) == Vector2(800, 500),
		"and saving one section keeps the others")
	Settings.set_value("display", "scale", 2.0)
	_check(Settings.get_value("display", "scale", 1.0) == 2.0,
		"a setting written again is the one that is read")

	# The window's three keys are written in one pass over the file.
	Store.save_values(settings, "window", {
		"size": Vector2(1600, 900),
		"position": Vector2(120, 60),
		"maximized": false,
	})
	_check(Settings.get_value("window", "size", Vector2()) == Vector2(1600, 900) and
		Settings.get_value("window", "position", Vector2()) == Vector2(120, 60),
		"the window's keys are written together")

	# The current module and the text scale go through the same store, so saving
	# one keeps the other - they used to write the file on their own.
	CurrentModule.save_remembered(settings, "/a/module")
	_check(CurrentModule.remembered_module(settings) == "/a/module",
		"the current module is saved through the one store")
	UiScale.save_scale(settings, 1.25)
	_check(Settings.get_value("display", "scale", 1.0) == 1.25 and
		Settings.get_value("window", "size", Vector2()) == Vector2(1600, 900),
		"and the text scale through it, keeping the module and the window")

	# A remembered window is kept where a screen can show it.
	_check(Store.fit_on_screens(Rect2(100, 100, 800, 500), [screen]) == Rect2(100, 100, 800, 500),
		"a window inside a screen is left where it is")
	_check(Store.fit_on_screens(Rect2(3000, 100, 800, 500), [screen]) == Rect2(560, 290, 800, 500),
		"a window no screen reaches goes to the middle of the first screen")
	_check(Store.fit_on_screens(Rect2(200, 100, 2500, 1500), [screen]) == Rect2(200, 100, 1920, 1080),
		"a window larger than any screen is shrunk to the largest")
	var second = Rect2(1920, 0, 1920, 1080)
	_check(Store.fit_on_screens(Rect2(2000, 100, 800, 500), [screen, second]) == Rect2(2000, 100, 800, 500),
		"a window on another screen is left where it is")
	_check(Store.fit_on_screens(Rect2(-700, 100, 800, 500), [screen]) == Rect2(-700, 100, 800, 500),
		"and one with a corner still on a screen is left where it is")
	_check(Store.fit_on_screens(Rect2(50, 50, 800, 500), []) == Rect2(50, 50, 800, 500),
		"with no screen to ask, the window is left alone")

	# The window the app really has is remembered, and put back from the file.
	Settings.save_window()
	_check(Settings.get_value("window", "size", null) is Vector2 and
		Settings.get_value("window", "maximized", null) is bool,
		"the app's own window is remembered with its size and maximised state")
	Settings.set_value("window", "size", Vector2(800, 500))
	Settings.set_value("window", "position", Vector2(100, 100))
	Settings.restore_window()
	_check(Settings.get_value("window", "size", Vector2()) == Vector2(800, 500),
		"and a remembered window is put back from the file")

	print("--- %d failure(s) ---" % failures)
	get_tree().quit(1 if failures > 0 else 0)


func _check(condition: bool, what: String) -> void:
	if condition:
		print("PASS  %s" % what)
	else:
		failures += 1
		print("FAIL  %s" % what)