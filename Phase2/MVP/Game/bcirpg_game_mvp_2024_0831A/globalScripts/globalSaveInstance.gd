extends Node

# Declare new settings template object
var settingsInstance =  PlayerSettingsTemplate.new()
#The player's own settings. They live in user:// because that is the only place a
#running game may write: res:// is the project or the exported package, and is
#read-only in an export, which is why saving settings used to work in the editor
#and do nothing in the web build.
var settings_file = "user://PlayerPreferences.cfg"
#The settings this project ships, read and never written. A player who has never
#saved anything starts from these, so the game opens on the theme, genre and game
#this checkout was built with rather than on the template's own values.
var default_settings_file = "res://_userFiles/PlayerPreferencesDefault.cfg"

#The volume slider runs 0..10 (see Screens/SettingsMenuControl.tscn), and its
#value is the fraction of full volume the player asked for.
const VOLUME_MAX = 10.0
#AudioServer's bus 0 is Master; every sound the game plays goes through it.
const MASTER_BUS = 0

func _ready() -> void:
	load_settings_file()
	apply_volume()

	#Config/ini:
func load_settings_file():
	#The player's saved settings, over the ones this project ships. Either file
	#may be missing: a game that has never been saved into, or a build that ships
	#no defaults.
	var saved = ConfigFile.new()
	var defaults = ConfigFile.new()
	var saved_found = saved.load(settings_file) == OK
	var defaults_found = defaults.load(default_settings_file) == OK
	if not saved_found && not defaults_found:
		#Neither file is there, so the template's own values are the settings.
		return
	#Preferences:
	settingsInstance.inputName = _setting(saved, defaults, "player_preferences", "player_name")
	settingsInstance.riskFactor = _setting(saved, defaults, "player_preferences", "risk_threshold")
	#Genre and game system; the template's values stand in for files without these keys:
	settingsInstance.genre_selection = _setting(saved, defaults, "player_preferences", "genre_selection", settingsInstance.genre_selection)
	settingsInstance.game_selection = _setting(saved, defaults, "player_preferences", "game_selection", settingsInstance.game_selection)
	#Controls:
	settingsInstance.fontSize = _setting(saved, defaults, "visual_controls", "font_size")
	settingsInstance.brightness = _setting(saved, defaults, "visual_controls", "brightness")
	#General Settings:
	settingsInstance.volume = _setting(saved, defaults, "general_settings", "volume", settingsInstance.volume)
	settingsInstance.bClosedCaptions = _setting(saved, defaults, "general_settings", "closed_captions")
	settingsInstance.bdevConsole = _setting(saved, defaults, "general_settings", "dev_console")
	#Keyboard:
	settingsInstance.visualKeyboardLayout = _setting(saved, defaults, "virtual_keyboard", "keyboard_layout")
	#Theme:
	#settingsInstance.themeChoice = config.get_value("theme", "theme_selection")
	#Every screen loads settingsInstance.themeFile and styles itself with what it
	#gets back, so a settings file naming a theme this checkout does not have
	#leaves the template's own theme in place rather than handing screens nothing.
	var chosen_theme = str(_setting(saved, defaults, "theme", "theme_selection", ""))
	if chosen_theme != "" && ResourceLoader.exists(chosen_theme):
		settingsInstance.themeFile = chosen_theme
	elif chosen_theme != "":
		print("Theme not found: " + chosen_theme + "; using " + settingsInstance.themeFile)

	#load_themeFile()

#FUNCTION: Read one setting
#Returns: the player's own value for it when they have saved one, the value this
#	project ships when they have not, and the template's value when neither file
#	carries it.
func _setting(saved: ConfigFile, defaults: ConfigFile, section: String, key: String, fallback = null):
	if saved.has_section_key(section, key):
		return saved.get_value(section, key)
	if defaults.has_section_key(section, key):
		return defaults.get_value(section, key)
	return fallback

#Put the player's volume on the Master bus, which every sound the game plays
#goes through. Called when the settings file is read and each time the volume
#slider moves, so the setting is in force before any sound has been played and
#the code that plays a sound never has to ask for it.
func apply_volume() -> void:
	var wanted = float(settingsInstance.volume)
	#0 on the slider means silence: mute the bus rather than ask it for the
	#-inf dB that linear2db(0) would give it.
	AudioServer.set_bus_mute(MASTER_BUS, wanted <= 0.0)
	if wanted > 0.0:
		AudioServer.set_bus_volume_db(MASTER_BUS, linear2db(wanted / VOLUME_MAX))

func load_themeFile() -> void:
	#DKM TEMP: this shouldn't be hard-coded:
#	if(settingsInstance.themeChoice == 1):
#		settingsInstance.themeFile = "res://assets/ui_controlNode_light_theme.tres"
#	else:
#		settingsInstance.themeFile = "res://assets/ui_controlNode_dark_theme.tres"

	#settingsInstance.themeFile =  "res://assets/Themes/" + settingsInstance.themeChoice
	pass

func load_fontSize(theme):
	if theme == null:
		return
	var fontToUse
	match settingsInstance.fontSize:
		1.0:
			fontToUse = load("res://assets/liberation_serif.tres")
		2.0:
			fontToUse = load("res://assets/liberation_serif_20pt.tres")
		3.0:
			fontToUse = load("res://assets/liberation_serif_30pt.tres")
		4.0:
			fontToUse = load("res://assets/liberation_serif_40pt.tres")
		_:
			fontToUse = load("res://assets/liberation_serif_50pt.tres")
			
	theme.set_font("font","font", fontToUse)
	theme.set_font("font","Button", fontToUse)
	theme.set_font("font","ItemList", fontToUse)
	theme.set_font("font","Label", fontToUse)
	theme.set_font("font","LineEdit", fontToUse)
	theme.set_font("font","Tabs", fontToUse)
	theme.set_font("font","TextEdit", fontToUse)
