#SETTINGS SAVE TEST:
#	Headless test for the settings screen's Save button: that it writes the
#	player's own settings file, the one under user:// that an export can write,
#	and never the copy the project ships in res:// (writing to res:// is what made
#	Save do nothing in the web build). The singleton is pointed at a test file for
#	the save, so a run never touches the player's real settings.
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/settings_save_test.tscn
#	Exits non-zero on failure.

extends Node

const Settings_Scene = preload("res://Screens/SettingsMenuControl.tscn")
const TEST_SETTINGS = "user://test_saved_settings.cfg"
const SHIPPED_SETTINGS = "res://_userFiles/PlayerPreferencesDefault.cfg"
const NAME_EDIT = "SettingsScroll/HBoxContainer/RootVboxPlayerPreferences/Label/VBoxPlayerPreferances/DisplayNameLineEdit"
const FONT_SLIDER = "SettingsScroll/HBoxContainer/RootVboxVisualControls/VisualControlsLabel/VisualControlsVBox/FontSizeSlider"
const NOTICE = "Notice"

var failures = 0
var saveObject = null
var screen = null
var shipped_before = ""


func _ready() -> void:
	yield(get_tree(), "idle_frame")
	_run()
	get_tree().quit(failures)


func _run() -> void:
	print("--- settings save test ---")
	saveObject = get_node("/root/GlobalSaveInstance")
	shipped_before = _text_of(SHIPPED_SETTINGS)
	_remove(TEST_SETTINGS)
	#The screen saves to the singleton's file, which is where a test may point it.
	saveObject.settings_file = TEST_SETTINGS

	screen = Settings_Scene.instance()
	add_child(screen)
	var name_edit = screen.get_node(NAME_EDIT)

	#The screen opens in the player's own theme and text size, rather than the
	#theme its own scene carries, which is what it used to show until Save.
	_check(screen.theme != null and screen.theme.resource_path == saveObject.settingsInstance.themeFile,
		"the screen opens in the theme the player has chosen")
	var labels_font = screen.theme.get_font("font", "Label")
	_check(labels_font != null and labels_font.resource_path == _font_for(saveObject.settingsInstance.fontSize),
		"and reads at the text size the player has chosen")
	#The dropdowns are controls of their own types, and the size has to name them
	#or they keep the theme's own font while everything around them grows.
	var dropdown_font = screen.theme.get_font("font", "OptionButton")
	var popup_font = screen.theme.get_font("font", "PopupMenu")
	_check(dropdown_font != null
			and dropdown_font.resource_path == _font_for(saveObject.settingsInstance.fontSize)
			and popup_font != null
			and popup_font.resource_path == _font_for(saveObject.settingsInstance.fontSize),
		"the dropdowns, and the list they open, read at it too")

	#The library's own names are what the dropdowns show: the values were never
	#lower-cased, only the labels were.
	for dropdown in [screen.genre_dropdown, screen.game_dropdown]:
		var all_upper = true
		for i in range(dropdown.get_item_count()):
			if dropdown.get_item_text(i) != dropdown.get_item_text(i).to_upper():
				all_upper = false
		_check(dropdown.get_item_count() > 0 and all_upper,
			"the dropdown shows the library's names as the library spells them")
	var chosen_size = float(saveObject.settingsInstance.fontSize)
	screen.get_node(FONT_SLIDER).value = 4.0
	_check(labels_font == null or screen.theme.get_font("font", "Label").resource_path == _font_for(4.0),
		"choosing a size re-reads the screen at it")
	screen.get_node(FONT_SLIDER).value = chosen_size

	#The sliders show where the keyboard is. The theme gives a slider no focus cue
	#of its own - no focus stylebox, and its highlighted grabber is the ordinary
	#one - so each draws a ring while it holds the focus.
	var sliders = [screen.NRiskVar, screen.FontVar, screen.BrightnessVar, screen.VolumeVar]
	var quiet_at_rest = true
	for slider in sliders:
		var ring = slider.get_node_or_null("FocusRing")
		if ring == null or ring.visible:
			quiet_at_rest = false
	_check(quiet_at_rest, "every slider carries a focus ring, and shows none at rest")
	screen.FontVar.grab_focus()
	_check(screen.FontVar.get_node("FocusRing").visible,
		"tabbing to a slider shows where the keyboard has landed")
	screen.BrightnessVar.grab_focus()
	_check(screen.BrightnessVar.get_node("FocusRing").visible
			and not screen.FontVar.get_node("FocusRing").visible,
		"and tabbing on moves the cue with it")

	#Saving with a name writes the file.
	name_edit.text = "Test Player"
	screen._on_SaveButton_pressed()

	_check(File.new().file_exists(TEST_SETTINGS),
		"Save writes the player's settings file under user://, which an export can write")
	var written = ConfigFile.new()
	written.load(TEST_SETTINGS)
	_check(written.get_value("player_preferences", "player_name") == "Test Player",
		"with the name that was on the screen")
	_check(written.has_section_key("general_settings", "volume")
			&& written.has_section_key("theme", "theme_selection"),
		"and the rest of the settings with it")
	_check(written.get_value("theme", "theme_selection") == saveObject.settingsInstance.themeFile,
		"naming the theme the screen is showing")
	_check(_text_of(SHIPPED_SETTINGS) == shipped_before,
		"and leaves the settings file the project ships untouched")
	_check(screen.get_node(NOTICE).text == "", "and says nothing, because the save went through")

	#A settings file is filed under the player's name, so an empty one saves nothing
	#- and the screen says so where the player is looking, not only in the log.
	_remove(TEST_SETTINGS)
	name_edit.text = ""
	screen._on_SaveButton_pressed()
	_check(not File.new().file_exists(TEST_SETTINGS),
		"an empty name is refused rather than saved")
	_check(screen.get_node(NOTICE).text != "",
		"and the refusal is shown on the screen, not just printed to the log")

	_remove(TEST_SETTINGS)


#The font file the game reads a text size with (see load_fontSize).
func _font_for(size: float) -> String:
	match int(size):
		1:
			return "res://assets/liberation_serif.tres"
		2:
			return "res://assets/liberation_serif_20pt.tres"
		3:
			return "res://assets/liberation_serif_30pt.tres"
		4:
			return "res://assets/liberation_serif_40pt.tres"
	return "res://assets/liberation_serif_50pt.tres"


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


func _check(condition: bool, what: String) -> void:
	if condition:
		print("PASS  " + what)
	else:
		failures = failures + 1
		print("FAIL  " + what)
