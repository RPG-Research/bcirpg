extends Control


# https://stackoverflow.com/a/65774028 
# Be Sure to make these Vars as OnReadys; you can read up on it here.

#Allow us to link to the dropdowns on the UI:
export (NodePath) var genre_dropdown_path
export (NodePath) var game_dropdown_path
export (NodePath) var theme_dropdown_path

#Allows us to set the directory where themes will be looked for
export var theme_directory_path: String = "res://assets/Themes/"

#Where Back goes when this screen was opened the way the main menu opens it.
const MENU_SCENE = "res://Screens/MenuScreen.tscn"

onready var saveObject = get_node('/root/GlobalSaveInstance')

onready var genre_dropdown = get_node(genre_dropdown_path)
onready var game_dropdown = get_node(game_dropdown_path)
onready var theme_dropdown = get_node(theme_dropdown_path)

#res://SettingsMenuControl.tscn

#GAL is to hold instantiated Genre_Layer; needed for getting genre types
const Genre_Layer := preload("res://globalScripts/GAL_Lookups.gd")
onready var GAL = Genre_Layer.new()
#GSP is to hold instantiated GSP_Layer; needed for getting game types
const Game_Layer := preload("res://globalScripts/GSP_Lookups.gd")
onready var GSP = Game_Layer.new()

#Dictionary to store file paths for themes and their corresponding names, will be a 2D array
var themes_names_paths_dict = {}

# Vars For UI Widgets
onready var NameVar = get_node('Background/MarginContainer/Rows/SettingsScroll/GroupColumns/ColumnRight/RootVboxPlayerPreferences/VBoxPlayerPreferances/DisplayNameLineEdit')

onready var NRiskVar = get_node('Background/MarginContainer/Rows/SettingsScroll/GroupColumns/ColumnRight/RootVboxPlayerPreferences/VBoxPlayerPreferances/VBoxRiskFactor/RiskSlider')

onready var FontVar = get_node("Background/MarginContainer/Rows/SettingsScroll/GroupColumns/ColumnLeft/RootVboxVisualControls/VisualControlsVBox/FontSizeSlider")

#The label the slider is under, which says what the step it is on means.
onready var FontSizeLabel = get_node("Background/MarginContainer/Rows/SettingsScroll/GroupColumns/ColumnLeft/RootVboxVisualControls/VisualControlsVBox/HBoxFontSize/FontLabel")

onready var BrightnessVar = get_node('Background/MarginContainer/Rows/SettingsScroll/GroupColumns/ColumnLeft/RootVboxVisualControls/VisualControlsVBox/BrightnessSlider')

onready var VolumeVar = get_node("Background/MarginContainer/Rows/SettingsScroll/GroupColumns/ColumnLeft/RootVboxGeneralSettings/VBoxContainer/VolumeSlider")

onready var ClosedCaptionsVar = get_node('Background/MarginContainer/Rows/SettingsScroll/GroupColumns/ColumnLeft/RootVboxGeneralSettings/VBoxContainer/HBoxClosedCaptions/ClosedCaptionsCheckBox')

onready var saveButton = get_node("Background/MarginContainer/Rows/Header/SaveButton")

#What the screen says back to the player: an empty name is refused, and a refused
#save that only printed to the console looked like nothing happening at all.
onready var notice = get_node("Background/MarginContainer/Rows/Notice")


var iniFile = ConfigFile.new()

func saveToInstance():
	#Save to Singleton, so saveFile does not need to be constantly read
	saveObject.settingsInstance.inputName = NameVar.text
	saveObject.settingsInstance.riskFactor = NRiskVar.value
	saveObject.settingsInstance.fontSize = FontVar.value
	saveObject.settingsInstance.volume = VolumeVar.value
	saveObject.settingsInstance.brightness = BrightnessVar.value
	saveObject.settingsInstance.bClosedCaptions = ClosedCaptionsVar.is_pressed()
	saveObject.settingsInstance.genre_selection = saveObject.settingsInstance.genre_options[genre_dropdown.get_selected_id()]
	saveObject.settingsInstance.game_selection = saveObject.settingsInstance.game_options[game_dropdown.get_selected_id()]

	saveObject.settingsInstance.themeFile = themes_names_paths_dict[theme_dropdown.get_item_text(theme_dropdown.get_selected_id())]
	#Show the selected theme and text size on this screen now, not on the next
	#screen the player opens.
	GlobalSaveInstance.apply_display(self)


func saveFile():
	iniFile.set_value("player_preferences", "player_name", NameVar.text)
	iniFile.set_value("player_preferences", "risk_threshold", NRiskVar.value)
	iniFile.set_value("visual_controls", "font_size", FontVar.value)
	iniFile.set_value("visual_controls", "brightness", BrightnessVar.value)
	
	iniFile.set_value("general_settings", "volume", VolumeVar.value)
	iniFile.set_value("general_settings", "closed_captions", ClosedCaptionsVar.is_pressed())

	# save the filepath to the theme we're using
	iniFile.set_value("theme", "theme_selection", themes_names_paths_dict[theme_dropdown.get_item_text(theme_dropdown.get_selected_id())])
	
	iniFile.set_value("player_preferences", "genre_selection", saveObject.settingsInstance.genre_options[genre_dropdown.get_selected_id()])
	iniFile.set_value("player_preferences", "game_selection", saveObject.settingsInstance.game_options[game_dropdown.get_selected_id()])
	#The player's own file (user://), never the copy this project ships: an export
	#cannot write to res://, which is why saving settings did nothing in the web
	#build. See the singleton for where the two files are.
	var err = iniFile.save(saveObject.settings_file)
	if err != OK:
		push_error("Could not save the settings to " + saveObject.settings_file + " (error " + str(err) + ")")

#FUNCTION: Save the settings on the button's press
#Params: None
#Returns: None
#Notes: The button is acted on once per press. Before this, _process tested its
#	pressed state every frame, so holding it down saved the settings, and re-read
#	the theme, once per frame.
func _on_SaveButton_pressed() -> void:
	if NameVar.text == "":
		#The name is what a save is filed under, so there is nothing to save yet.
		#Say so where the player is looking, and put the cursor in the field.
		notice.text = "Not saved: the player's name is empty."
		print("Settings not saved: the player's name is empty.")
		NameVar.grab_focus()
		return
	# Save to the template instance
	saveToInstance()
	saveFile()
	notice.text = ""


#FUNCTION: Add Genre Options (to dropdown)
#Params: None
#Returns: None
#Notes: Method to load genre options into our settings dropdown and our settings 
#	options. Fantasy exists by default, and hence is not added back to the settings.
func add_genre_options():
	var genreChoices = GAL.get_genre_options()
	for genre in genreChoices:
		if(genre != "FANTASY"):
			saveObject.settingsInstance.genre_options.append(genre)
		#The dropdown shows the id and the English name together; the value it
		#	stores is the id, which is what genre_options holds.
		genre_dropdown.add_item(GAL.get_genre_label(str(genre)))
		
#FUNCTION: Add Game System Options (to dropdown)
#Params: None
#Returns: None
#Notes: Method to load game system options into our settings dropdown and our settings 
#	options. OpenD6 exists by default, and hence is not added back to the settings.
func add_game_options():
	var gameChoices = GSP.get_game_options()
	for game in gameChoices:
		if(game != "OPEND6"):
			saveObject.settingsInstance.game_options.append(game)
		#The id and its English name together, as the genre dropdown shows them;
		#	the value stored is the id, which is what game_options holds.
		game_dropdown.add_item(GSP.get_game_label(str(game)))
		
#FUNCTION: Add Theme Options (to dropdown and dictionary)
#PARAMS: None
#Returns: None
#Notes: loads themes from theme_directory_path, themes_names_paths_dict is edited
func add_theme_options():
	var themeChoices = get_theme_paths_recursive(theme_directory_path)
	for theme_path in themeChoices:
		var theme_name = get_theme_name(theme_path)
		theme_dropdown.add_item(theme_name)
		themes_names_paths_dict[theme_name] = theme_path
		
#FUNCTION: Get Theme Paths Recursive
#PARAMS: None
#Returns: array of valid theme paths from theme_directory_path and subdirectories
#Notes: 
func get_theme_paths_recursive(directory_path) -> Array:
	var to_return_array = []
	var directory = Directory.new()
	# open() can return OK, FAILED, or ERR_...
	if directory.open(directory_path) == OK:
		# start a stream to list files and directories
		directory.list_dir_begin(true, true) # "true" leaves out . and .. directories and hidden files
		var file_name = directory.get_next()
		var file_path = directory_path + file_name
		# I don't know if this is the correct way to check for file existence
		# in an ideal world, this finds bundled resources, but I genuinely have no idea if this is the right way to do that
		while file_name != "":
			# check if the file is actually a directory
			if directory.current_is_dir():
				file_path = file_path + "/"
				to_return_array.append_array(get_theme_paths_recursive(file_path))
			elif ResourceLoader.exists(file_path) || directory.file_exists(file_path):
				# make sure the file is a theme file
				# check for the text "gd_resource type=\"Theme\""
				# this should be more efficient than loading the whole resource, then checking its type?
				var file = File.new()
				file.open(file_path, File.READ)
				var file_first_line = file.get_line()
				if file_first_line.find("gd_resource type=\"Theme\"") != -1:
					#file is a theme file
					to_return_array.append(file_path)
			file_name = directory.get_next()
			file_path = directory_path + file_name
		directory.list_dir_end()
		return to_return_array
	else:
		return []

#FUNCTION: Get Theme Name
#PARAMS: path to theme
#Returns: name of theme resource or theme's filename if theme has no name
#Notes: 
func get_theme_name(theme_path) -> String:
	var regex = RegEx.new()
	regex.compile("resource_name = \"(.*)\"")

	var theme_file = File.new()
	theme_file.open(theme_path, File.READ)
	var file_text = theme_file.get_as_text()
	# get the first capture group from the regex as the name
	var regex_result = regex.search(file_text)

	if regex_result != null:
		# if the theme has a name
		var theme_name = regex_result.get_string(1)
		return theme_name
	
	regex.compile(".*\/(.*$)")
	return regex.search(theme_path).get_string(1)
	
		
func _on_volume_changed(value: float) -> void:
	saveObject.settingsInstance.volume = value
	saveObject.apply_volume()
	#And play the level being set, on the bus it was just put on.
	saveObject.preview_volume()

func _on_brightness_changed(value: float) -> void:
	saveObject.settingsInstance.brightness = value
	Brightness.apply_brightness(value)

func _on_font_size_changed(value: float) -> void:
	saveObject.settingsInstance.fontSize = value
	GlobalSaveInstance.apply_display(self)
	_show_font_size()


#FUNCTION: Say what size the slider is asking for
#Params: None
#Returns: None
#Notes: The value on the slider is a step, not a size: 1.0 is the smallest this
#	game offers and 4.0 the largest, and what each step means is the ladder in the
#	singleton. This is what tells the player what they are choosing.
func _show_font_size() -> void:
	FontSizeLabel.text = "Font Size: " + str(saveObject.text_size_for(FontVar.value)) + "pt"

func _ready():
	#Get our initial genre options for dropdown:
	add_genre_options()
	#Get our initial game system options for dropdown:
	add_game_options()	
	#Get theme options for dropdown:
	add_theme_options()
	
	#Get the singleton's values for initial settings:
	NameVar.text = saveObject.settingsInstance.inputName
	NRiskVar.value = saveObject.settingsInstance.riskFactor
	FontVar.value = saveObject.settingsInstance.fontSize
	#The label over the slider says what the step it is on is drawn at.
	_show_font_size()
	BrightnessVar.value = saveObject.settingsInstance.brightness
	VolumeVar.value = saveObject.settingsInstance.volume
	ClosedCaptionsVar.pressed = saveObject.settingsInstance.bClosedCaptions
	#The volume slider is live: moving it changes the sound as it moves, so the
	#player hears what they are setting. Save writes the value it is already
	#using.
	VolumeVar.connect("value_changed", self, "_on_volume_changed")
	#Brightness is live in the same way: the screen dims as the slider moves, so
	#the player sees what they are setting.
	BrightnessVar.connect("value_changed", self, "_on_brightness_changed")
	#The text size is live too: the screen re-reads at the size being chosen.
	FontVar.connect("value_changed", self, "_on_font_size_changed")
	saveButton.connect("pressed", self, "_on_SaveButton_pressed")

	#genre_dropdown.select(saveObject.settingsInstance.genre_selection)
	genre_dropdown.select(saveObject.settingsInstance.genre_options.find(saveObject.settingsInstance.genre_selection))
	game_dropdown.select(saveObject.settingsInstance.game_options.find(saveObject.settingsInstance.game_selection))

	#loop through the theme dropdown ooptions until we find the one that matches the name of the saved theme and select it
	for i in range(theme_dropdown.get_item_count()):
		#print("theme dropdown i = " + str(i))
		#print("theme dropdown text = " + theme_dropdown.get_item_text(i))
		if theme_dropdown.get_item_text(i) == get_theme_name(saveObject.settingsInstance.themeFile):
				theme_dropdown.select(i)
				break

	notice.text = ""

	$Background/MarginContainer/Rows/Header/But_Back.call_deferred("grab_focus")


#FUNCTION: Leave the settings screen
#Params: None
#Returns: Nothing
#Notes: Settings is reached from the main menu and from a play, and Back goes
#	where it came from. Which one that was is in the tree rather than in a field
#	to keep in step: the menu opens this screen with a scene change, so this
#	screen is the current scene, and the game screen opens it beside the game
#	(But_SetGameAside), which leaves no current scene at all - taking the game out
#	of the tree clears it - and holds the game set aside for the way back.
func _on_But_Back_button_up() -> void:
	var session = get_node("/root/GameCurrent")
	if get_tree().current_scene != self:
		if session.back_to_game(self):
			return
		#A play that is gone leaves nothing to go back to, and the menu is the
		#	app's home.
	var _err = get_tree().change_scene(MENU_SCENE)
