#PLAYERSELECTION:
#	The new game screen: what a game needs before it can start - the module it
#	plays, the genre it is played in, and the character who plays it - stated
#	here rather than implied, with Start offered only once there is a module and
#	a character to start with (#130).
#	The genre belongs to the game rather than to the player, so it is chosen here
#	(defaulting to the player's setting) and read by the Game scene; settings
#	only supply the default.
#	The module is chosen from a list of the modules the game can see, which is
#	the two places ModuleLocations reads - not from a file browser, which a web
#	build has no filesystem behind. A module the game ships is a module: it is
#	what plays when the player chooses nothing.
#	The character is chosen from the characters the player has, and a character
#	is made there too: the picker is the editor's only door, and this screen is
#	one of the picker's two - the menu's Characters entry is the other, and this
#	one is what tells the picker it came here to choose rather than to manage.

extends Control

const ModuleLocations = preload("res://gamePlay/ModuleLocations.gd")
const CharacterDocument = preload("res://gamePlay/CharacterDocument.gd")
const Genre_Layer := preload("res://globalScripts/GAL_Lookups.gd")
const Game_Layer := preload("res://globalScripts/GSP_Lookups.gd")

const PICKER_SCENE = "res://Screens/CharacterPicker.tscn"
const GAME_SCENE = "res://gamePlay/Game.tscn"
#This screen, as the picker's way back: it is what the picker reads to know it
#	was opened for a game rather than from the menu
const SELF_SCENE = "res://Screens/PlayerSelection.tscn"

onready var GAL = Genre_Layer.new()
#The systems library, for what the character row says about the sheet it is in
onready var GSP = Game_Layer.new()
onready var settings = get_node("/root/GlobalSaveInstance").settingsInstance
onready var session = get_node("/root/GameCurrent")
onready var module_label = $VBoxContainer/ModuleRow/ModuleLabel
onready var module_dialog = $ModuleDialog
onready var module_list = $ModuleDialog/ModulesList
onready var genre_option = $VBoxContainer/GenreRow/GenreOption
onready var character_label = $VBoxContainer/CharacterRow/CharacterLabel
onready var start_button = $VBoxContainer/But_StartGame

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	module_dialog.connect("confirmed", self, "_on_ModuleDialog_confirmed")
	module_list.connect("item_activated", self, "_on_ModulesList_item_activated")
	_show_current_module()
	_populate_genres()
	_show_current_character()
	_update_start()
	_focus_start()


#FUNCTION: Show the module this game would play, and let another be chosen
#Params: None
#Returns: Nothing
#Notes: The list is filled as it is opened, so a module the player has just put
#	in user://modules is there without the game being restarted. A module that
#	will not read is listed and disabled: a broken module is something the player
#	should see.
func _on_But_ChooseModule_pressed() -> void:
	_fill_module_list()
	#The dialog takes most of the screen and the list fills what its title and its
	#own button leave: a dialog sized exactly to its contents cut the button off at
	#the larger text sizes, which is the setting this screen exists for.
	module_dialog.popup_centered_ratio(0.8)


func _fill_module_list() -> void:
	module_list.clear()
	var current = _module_path()
	var select = -1
	for record in ModuleLocations.list_modules():
		var text = str(record["name"])
		if str(record["error"]) != "":
			text += "  —  cannot be read: " + str(record["error"])
		module_list.add_item(text)
		var row = module_list.get_item_count() - 1
		module_list.set_item_metadata(row, record["path"])
		module_list.set_item_disabled(row, str(record["error"]) != "")
		if str(record["path"]) == current:
			select = row
	if select >= 0:
		module_list.select(select)


func _on_ModuleDialog_confirmed() -> void:
	_take_module_selection()


func _on_ModulesList_item_activated(_index: int) -> void:
	_take_module_selection()
	module_dialog.hide()


#FUNCTION: Keep the module the player picked
#Params: None
#Returns: Nothing
#Notes: Nothing is chosen from a disabled row: it is a module that did not read,
#	and the row says why.
func _take_module_selection() -> void:
	var rows = module_list.get_selected_items()
	if rows.empty():
		return
	var row = rows[0]
	if module_list.is_item_disabled(row):
		return
	session.pending_module_path = str(module_list.get_item_metadata(row))
	_show_current_module()
	_update_start()


#FUNCTION: Genres from the genre library
#Params: None
#Returns: Nothing
#Notes: The choices are the library's own ids, shown with the English name it
#	gives each, as the settings screen shows them; the game starts in whichever
#	is selected, and the player's setting is only the starting selection. An
#	empty library leaves the list empty, and the game then falls back to that
#	setting. The id is what a game stores, so it rides along as the item's
#	metadata rather than being read out of the text the player sees.
func _populate_genres() -> void:
	var genres = GAL.get_genre_options()
	genre_option.clear()
	var chosen = str(session.pending_genre)
	if chosen == "":
		chosen = str(settings.genre_selection)
	var chosen_index = -1
	for i in range(genres.size()):
		genre_option.add_item(GAL.get_genre_label(str(genres[i])))
		genre_option.set_item_metadata(i, str(genres[i]))
		if str(genres[i]) == chosen:
			chosen_index = i
	if chosen_index >= 0:
		genre_option.select(chosen_index)
	_on_GenreOption_item_selected(genre_option.get_selected())


func _on_GenreOption_item_selected(index: int) -> void:
	if index < 0:
		return
	session.pending_genre = str(genre_option.get_item_metadata(index))


#FUNCTION: The character this game would play
#Params: None
#Returns: Nothing; the row says the character's name, the system its sheet is
#	written in, or that none is chosen
#Notes: The system is shown because it is the character's, not the player's
#	setting, and it is the notation the sheet is read and shown in. What play
#	reads is the engine's own values, which a character of any system has been
#	converted into and had derived beside it (CharacterDocument.apply), so the
#	row tells the player which character they are about to play and how its sheet
#	is written rather than warning them off one.
func _show_current_character() -> void:
	var path = str(session.pending_character_path)
	if path == "" or not File.new().file_exists(path):
		character_label.text = "Character: not chosen yet"
		character_label.hint_tooltip = "Choose a character, or make one, before starting."
		return
	var read = CharacterDocument.load_path(path)
	var name_text = str(read.doc.get("name", "")) if read.ok else "(cannot be read)"
	var system = str(read.doc.get("system", ""))
	if read.ok and system != "":
		name_text += "  (" + GSP.get_game_shown(system) + ")"
	character_label.text = "Character: " + name_text
	character_label.hint_tooltip = character_label.text


#FUNCTION: Say that the picker is this game's character step
#Params: None
#Returns: Nothing; the picker will come back here, and offers Choose
#Notes: A request of the same kind the picker makes of the editor
#	(CharacterPicker.begin_character): what is said is said in one place, and a
#	test can check it without a screen changing under it, which is why the scene
#	change is the button's own line rather than part of this.
func begin_character_picker() -> void:
	session.characters_return_path = SELF_SCENE


#FUNCTION: Choose the character to play, or make one
#Params: None
#Returns: Nothing; the picker is opened, and told to come back here
#Notes: The path set here is what tells the picker it was opened for a game
#	rather than from the menu: it is the difference between a screen that offers
#	Choose and one that only keeps the characters (see CharacterPicker.gd).
func _on_But_ChooseCharacter_pressed() -> void:
	begin_character_picker()
	var _err = get_tree().change_scene(PICKER_SCENE)


#FUNCTION: Whether this game can start
#Params: None
#Returns: Nothing; Start is disabled until a module and a character are set
#Notes: Stated once here rather than left to the button: a screen that offers
#	Start and then plays something else is the defect this replaces.
func _update_start() -> void:
	start_button.disabled = _module_path() == "" or not _has_character()


func _has_character() -> bool:
	var path = str(session.pending_character_path)
	return path != "" and File.new().file_exists(path)


#FUNCTION: The module this game would play
#Params: None
#Returns: the module the player chose, the one the game ships when none is
#	chosen, or "" when neither is there
func _module_path() -> String:
	var chosen = str(session.pending_module_path)
	if chosen != "" and File.new().file_exists(chosen):
		return chosen
	if File.new().file_exists(ModuleLocations.DEFAULT_PATH):
		return ModuleLocations.DEFAULT_PATH
	return ""


func _show_current_module() -> void:
	var path = _module_path()
	if path == "":
		module_label.text = "Module: not chosen yet"
	else:
		module_label.text = "Module: " + ModuleLocations.module_name(path)
	module_label.hint_tooltip = module_label.text


#The keyboard starts on the first thing this screen is still missing.
func _focus_start() -> void:
	if _module_path() == "":
		$VBoxContainer/ModuleRow/But_ChooseModule.call_deferred("grab_focus")
	elif not _has_character():
		$VBoxContainer/CharacterRow/But_ChooseCharacter.call_deferred("grab_focus")
	else:
		start_button.call_deferred("grab_focus")


#FUNCTION: Start the game this screen has set up
#Params: None
#Returns: Nothing; changes to the Game scene
#Notes: What is handed over is the module and the genre; the Game scene reads
#	the character from the path the picker set. What starting a game means is
#	GameCurrent's, including clearing a save path left over from an earlier game,
#	which the Game would otherwise load instead of this new one.
func _on_But_StartGame_pressed() -> void:
	if start_button.disabled:
		return
	session.begin_new_game(_module_path(), str(session.pending_character_path))
	var _err = get_tree().change_scene(GAME_SCENE)
