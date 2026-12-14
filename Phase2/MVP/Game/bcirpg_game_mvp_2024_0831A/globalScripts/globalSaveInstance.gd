extends Node

# Declare new settings template object
var settingsInstance =  PlayerSettingsTemplate.new()
var settings_file = "res://_userFiles/PlayerPreferences.cfg"

func _ready() -> void:
	load_settings_file() 
	
	#Config/ini:
func load_settings_file():
	var config = ConfigFile.new()
	# Load data from a file.
	var err = config.load(settings_file)
	# If the file didn't load, ignore it.
	if err != OK:
		return
	#Preferences:
	settingsInstance.inputName = config.get_value("player_preferences", "player_name")
	settingsInstance.riskFactor = config.get_value("player_preferences", "risk_threshold")
	#Genre and game system; fall back to the template defaults for older files without these keys:
	settingsInstance.genre_selection = config.get_value("player_preferences", "genre_selection", settingsInstance.genre_selection)
	settingsInstance.game_selection = config.get_value("player_preferences", "game_selection", settingsInstance.game_selection)
	#Controls:
	settingsInstance.fontSize = config.get_value("visual_controls", "font_size")
	settingsInstance.brightness = config.get_value("visual_controls", "brightness")	
	#General Settings:
	settingsInstance.volume = config.get_value("general_settings", "volume")
	settingsInstance.bClosedCaptions = config.get_value("general_settings", "closed_captions")	
	settingsInstance.bdevConsole = config.get_value("general_settings", "dev_console")				
	#Keyboard:
	settingsInstance.visualKeyboardLayout = config.get_value("virtual_keyboard", "keyboard_layout")	
	#Theme:
	#settingsInstance.themeChoice = config.get_value("theme", "theme_selection")
	#Every screen loads settingsInstance.themeFile and styles itself with what it
	#gets back, so a settings file naming a theme this checkout does not have
	#leaves the template's own theme in place rather than handing screens nothing.
	var chosen_theme = str(config.get_value("theme", "theme_selection", ""))
	if chosen_theme != "" && ResourceLoader.exists(chosen_theme):
		settingsInstance.themeFile = chosen_theme
	else:
		print("Theme not found: " + chosen_theme + "; using " + settingsInstance.themeFile)
	print(settingsInstance.themeFile)
	
	#load_themeFile()
	
	#DKM TEMP: working
	print("Input name loaded as: " + str(settingsInstance.inputName))
	print("Theme loaded as: " + str(settingsInstance.themeFile))
	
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
