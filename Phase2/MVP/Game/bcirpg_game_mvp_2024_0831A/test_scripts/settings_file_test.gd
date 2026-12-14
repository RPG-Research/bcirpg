#SETTINGS FILE TEST:
#	Headless test for where the player's settings live and which file wins. The
#	settings are read from user:// (the only place an exported game may write)
#	over the copy the project ships in res://, which is read and never written.
#	Nothing here touches the real settings file: the singleton is pointed at a
#	test file under user://, which is removed at the end.
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    -s res://test_scripts/settings_file_test.gd
#	Exits non-zero on failure.

extends MainLoop

const Save_Instance = preload("res://globalScripts/globalSaveInstance.gd")
const SHIPPED_SETTINGS = "res://_userFiles/PlayerPreferencesDefault.cfg"
const TEST_SETTINGS = "user://test_settings.cfg"
const MISSING_THEME = "res://assets/Themes/No Such Theme/nope.tres"

var failures = 0
var shipped = null
var shipped_text = ""


func _initialize() -> void:
	print("--- settings file test ---")
	shipped = ConfigFile.new()
	_check(shipped.load(SHIPPED_SETTINGS) == OK, "the project ships a settings file")
	shipped_text = _text_of(SHIPPED_SETTINGS)
	_remove(TEST_SETTINGS)

	#The player's settings are kept where the game can write them.
	_check(Save_Instance.new().settings_file.begins_with("user://"),
		"the settings are saved under user://, which an export can write")

	#A player who has never saved anything starts from what the project ships.
	var first = _singleton()
	first.load_settings_file()
	_check(first.settingsInstance.inputName == _shipped("player_preferences", "player_name"),
		"with nothing saved, the name is the one the project ships")
	_check(first.settingsInstance.fontSize == _shipped("visual_controls", "font_size"),
		"and so is the font size")
	_check(first.settingsInstance.themeFile == _shipped("theme", "theme_selection"),
		"and the theme, so a new player still opens on the project's own theme")

	#What the player saves wins over the shipped values, key by key.
	_write(TEST_SETTINGS, {"player_preferences": {"player_name": "Test Player"},
		"general_settings": {"volume": 9.0}})
	var second = _singleton()
	second.load_settings_file()
	_check(second.settingsInstance.inputName == "Test Player",
		"a saved name is the player's own")
	_check(second.settingsInstance.volume == 9.0,
		"and a saved volume is the player's own")
	_check(second.settingsInstance.fontSize == _shipped("visual_controls", "font_size"),
		"while a setting the player's file does not carry still comes from the project")
	_check(second.settingsInstance.themeFile == _shipped("theme", "theme_selection"),
		"as does the theme, which the player's file did not name")

	#A saved theme that this checkout does not have is refused, as before.
	_write(TEST_SETTINGS, {"theme": {"theme_selection": MISSING_THEME}})
	var third = _singleton()
	third.load_settings_file()
	_check(third.settingsInstance.themeFile != MISSING_THEME
			&& ResourceLoader.exists(third.settingsInstance.themeFile),
		"a saved theme that is not there is refused in favour of one that is")

	#Reading and writing the player's file never touches the shipped one.
	_check(_text_of(SHIPPED_SETTINGS) == shipped_text,
		"the settings file the project ships is read only, and was not written")

	_remove(TEST_SETTINGS)
	_check(not File.new().file_exists(TEST_SETTINGS), "the test's own settings file is gone")
	print("--- " + str(failures) + " failures ---")
	OS.exit_code = failures


func _singleton():
	var save = Save_Instance.new()
	#Point the singleton at the test's own file rather than the player's.
	save.settings_file = TEST_SETTINGS
	return save


func _shipped(section: String, key: String):
	return shipped.get_value(section, key)


func _write(path: String, contents: Dictionary) -> void:
	var config = ConfigFile.new()
	for section in contents:
		for key in contents[section]:
			config.set_value(section, key, contents[section][key])
	config.save(path)


func _text_of(path: String) -> String:
	var file = File.new()
	if not file.file_exists(path):
		return ""
	file.open(path, File.READ)
	var text = file.get_as_text()
	file.close()
	return text


func _remove(path: String) -> void:
	var directory = Directory.new()
	if directory.file_exists(path):
		directory.remove(path)


func _iteration(_delta: float) -> bool:
	return true


func _check(condition: bool, what: String) -> void:
	if condition:
		print("PASS  " + what)
	else:
		failures = failures + 1
		print("FAIL  " + what)
