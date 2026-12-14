#PLAYERSELECTION:
#	Choose the module and genre a new game plays, and how to make its character.
#	Both choices go into the GameCurrent singleton, which the Game scene
#	consumes (#127): a save has to name its module, and the genre belongs to the
#	game rather than to the player, so it is chosen here (defaulting to the
#	player's setting) rather than read from settings during play.

extends Control

const ModuleDocument = preload("res://gamePlay/ModuleDocument.gd")
const Genre_Layer := preload("res://globalScripts/GAL_Lookups.gd")
const DEFAULT_MODULE_PATH = "res://_userFiles/Module_Demo_003_Loc.json"

onready var GAL = Genre_Layer.new()
onready var settings = get_node("/root/GlobalSaveInstance").settingsInstance
onready var module_label = $VBoxContainer/ModuleRow/ModuleLabel
onready var module_dialog = $ModuleDialog
onready var genre_option = $VBoxContainer/GenreRow/GenreOption
onready var notice_dialog = $NoticeDialog

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	theme=load(settings.themeFile)
	_show_current_module()
	_populate_genres()
	$VBoxContainer/But_ChoosePlayer.call_deferred("grab_focus")


func _on_But_ChooseModule_pressed() -> void:
	module_dialog.popup_centered_ratio(0.8)


#FUNCTION: Module chosen in the file dialog
#Params: the path picked
#Returns: Nothing
#Notes: A file that is not a module document (an items companion, an old flat
#	module, anything malformed) is refused with the reader's messages rather
#	than accepted here and failing when the game starts.
func _on_ModuleDialog_file_selected(path: String) -> void:
	var read = ModuleDocument.load_path(path)
	if not read.ok:
		notice_dialog.dialog_text = "That file is not a module document:\n" + \
			PoolStringArray(read.errors).join("\n")
		notice_dialog.popup_centered()
		return
	get_node("/root/GameCurrent").pending_module_path = path
	_set_module_label(_module_name(path, read.doc))


#FUNCTION: Genres from the genre library
#Params: None
#Returns: Nothing
#Notes: The choices are the library's, as the settings screen shows them
#	(lower case); the game starts in whichever is selected, and the player's
#	setting is only the starting selection. An empty library leaves the list
#	empty, and the game then falls back to that setting.
func _populate_genres() -> void:
	var genres = GAL.get_genre_options()
	genre_option.clear()
	var chosen = get_node("/root/GameCurrent").pending_genre
	if chosen == "":
		chosen = settings.genre_selection
	var chosen_index = -1
	for i in range(genres.size()):
		genre_option.add_item(str(genres[i]).to_lower())
		genre_option.set_item_metadata(i, str(genres[i]))
		if str(genres[i]) == chosen:
			chosen_index = i
	if chosen_index >= 0:
		genre_option.select(chosen_index)
	_on_GenreOption_item_selected(genre_option.get_selected())


func _on_GenreOption_item_selected(index: int) -> void:
	if index < 0:
		return
	get_node("/root/GameCurrent").pending_genre = \
		str(genre_option.get_item_metadata(index))


func _show_current_module() -> void:
	var path = get_node("/root/GameCurrent").pending_module_path
	if path == "":
		path = DEFAULT_MODULE_PATH
	_set_module_label(_module_name(path, null))


#The label is clipped to the column; the tooltip carries the whole name.
func _set_module_label(module_name: String) -> void:
	module_label.text = "Module: " + module_name
	module_label.hint_tooltip = module_label.text


func _module_name(path: String, doc) -> String:
	if typeof(doc) == TYPE_DICTIONARY:
		var id = str(doc.get("module", ""))
		if id != "":
			return id
	return path.get_file()