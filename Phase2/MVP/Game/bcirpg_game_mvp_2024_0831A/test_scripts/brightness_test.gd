#BRIGHTNESS TEST:
#	Headless test for the brightness setting, which is the game's first overlay:
#	what a setting dims the screen to, that the game puts the saved setting on the
#	screen when it starts, and that moving the slider dims it as it moves. The
#	overlay is checked through the alpha of its rect, which is the whole of what
#	brightness does.
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/brightness_test.tscn
#	Exits non-zero on failure.

extends Node

const Brightness_Script = preload("res://globalScripts/brightness.gd")
const Settings_Scene = preload("res://Screens/SettingsMenuControl.tscn")
const BRIGHTNESS_SLIDER = "Background/MarginContainer/Rows/SettingsScroll/GroupColumns/ColumnLeft/RootVboxVisualControls/VisualControlsVBox/BrightnessSlider"
#The nodes whose controls were retired: nothing in the game read them. The theme
#ItemList is here too - an empty list that sat above the theme dropdown, left from
#when themes were chosen in a list.
const RETIRED_NODES = [
	"Background/MarginContainer/Rows/SettingsScroll/GroupColumns/ColumnLeft/RootVboxGeneralSettings/VBoxContainer/HBoxDevConsole",
	"Background/MarginContainer/Rows/SettingsScroll/GroupColumns/ColumnLeft/RootVboxVisualControls/VisualControlsVBox/HBoxVirtualKeyboardEnabled",
	"Background/MarginContainer/Rows/SettingsScroll/GroupColumns/ColumnLeft/RootVboxVisualControls/VisualControlsVBox/HBoxKeyboardLayout",
	"Background/MarginContainer/Rows/SettingsScroll/GroupColumns/ColumnLeft/RootVboxVisualControls/VisualControlsVBox/LayoutItemList",
	"Background/MarginContainer/Rows/SettingsScroll/GroupColumns/ColumnLeft/RootVboxVisualControls/VisualControlsVBox/ThemeItemList",
]

var failures = 0
var brightness = null
var settings = null
var screen = null


func _ready() -> void:
	yield(get_tree(), "idle_frame")
	_run()
	get_tree().quit(failures)


func _run() -> void:
	print("--- brightness test ---")
	brightness = get_node("/root/Brightness")
	settings = get_node("/root/GlobalSaveInstance").settingsInstance
	_check(brightness != null and brightness.screen_dim != null,
		"the game has a screen overlay to dim")

	#The mapping: the top of the slider is the screen as authored, the bottom is
	#the darkest, and it does not go outside either end.
	_check(_close(Brightness_Script.dim_alpha(5.0), 0.0),
		"the top of the slider leaves the screen as authored")
	_check(_close(Brightness_Script.dim_alpha(1.0), Brightness_Script.DIM_AT_LOWEST),
		"and the bottom of it is the darkest the overlay goes")
	_check(_close(Brightness_Script.dim_alpha(3.0),
		Brightness_Script.DIM_AT_LOWEST / 2.0), "with the steps between them even")
	_check(Brightness_Script.dim_alpha(0.0) == Brightness_Script.dim_alpha(1.0)
			and Brightness_Script.dim_alpha(9.0) == Brightness_Script.dim_alpha(5.0),
		"and a setting outside the slider's range clamped to what it can show")

	#The saved setting is on the screen from the start of the game.
	_check(_close(brightness.screen_dim.color.a, Brightness_Script.dim_alpha(float(settings.brightness))),
		"the saved brightness is on the screen when the game starts")
	_check(brightness.screen_dim.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"and the overlay does not swallow clicks on what is under it")

	#The settings screen draws the saved value and dims as it moves.
	screen = Settings_Scene.instance()
	add_child(screen)
	var slider = screen.get_node(BRIGHTNESS_SLIDER)
	_check(_close(slider.value, float(settings.brightness)),
		"the settings screen opens with the saved brightness on the slider")

	slider.value = 1.0
	_check(_close(float(settings.brightness), 1.0),
		"moving the slider is the new setting")
	_check(_close(brightness.screen_dim.color.a, Brightness_Script.DIM_AT_LOWEST),
		"and the screen dims while the slider moves")
	slider.value = 5.0
	_check(_close(brightness.screen_dim.color.a, 0.0),
		"and comes back to as authored at the top of it")

	#The controls that had no feature behind them are off the screen.
	for retired in RETIRED_NODES:
		_check(screen.get_node_or_null(retired) == null,
			"the screen no longer offers " + retired.get_file())

	#And the settings that remain are still read and written.
	_check(screen.get_node_or_null("Background/MarginContainer/Rows/SettingsScroll/GroupColumns/ColumnLeft/RootVboxGeneralSettings/VBoxContainer/HBoxClosedCaptions/ClosedCaptionsCheckBox") != null,
		"while closed captions, which waits for the first sound, is still offered")


func _close(a: float, b: float) -> bool:
	return abs(a - b) < 0.0001


func _check(condition: bool, what: String) -> void:
	if condition:
		print("PASS  " + what)
	else:
		failures = failures + 1
		print("FAIL  " + what)
