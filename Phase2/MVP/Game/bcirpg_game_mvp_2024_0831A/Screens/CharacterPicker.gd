#CHARACTERPICKER:
#	The characters the player has, and the way to make one. Choosing hands the
#	document to the new game screen, which starts the game with it: nothing is
#	read into the character here, so this screen only ever says *which*
#	character, never what is in one.
#	A character that will not read is listed with its error and disabled, the way
#	a save that will not read is - a broken file is something the player should
#	see rather than something that quietly went missing.
#	This is the editor's only door: the main menu carries no Characters entry, so
#	a character is made from the screen a game is started from. New Character...
#	opens the editor on a blank sheet and Edit... opens it on the character
#	selected, which is how one already made is changed; both come back here, so
#	what was just saved is in the list.

extends Control

const CharacterDocument = preload("res://gamePlay/CharacterDocument.gd")
const Game_Layer := preload("res://globalScripts/GSP_Lookups.gd")

const NEW_GAME_SCENE = "res://Screens/PlayerSelection.tscn"
const EDITOR_SCENE = "res://Screens/CharacterEditor.tscn"

onready var session = get_node("/root/GameCurrent")
#The systems library, for what a row says about the sheet a character is written in
onready var GSP = Game_Layer.new()
onready var character_list = $Background/MarginContainer/Rows/ItemList
onready var empty_label = $Background/MarginContainer/Rows/EmptyLabel
onready var choose_button = $Background/MarginContainer/Rows/Buttons/But_Choose
onready var edit_button = $Background/MarginContainer/Rows/Buttons/But_Edit

var characters = []


func _ready() -> void:
	_refresh()


#FUNCTION: List the characters the player has
#Params: None
#Returns: Nothing; the character already chosen for the new game, if any, is
#	selected, so opening this screen twice does not lose the choice
func _refresh() -> void:
	characters = CharacterDocument.list_characters(CharacterDocument.DEFAULT_DIR)
	character_list.clear()
	var first_readable = -1
	var chosen_row = -1
	var chosen_path = str(session.pending_character_path)
	for record in characters:
		var text = ""
		if record.ok:
			var name_text = str(record.name)
			if name_text == "":
				name_text = str(record.id)
			text = "%s  —  %s" % [name_text, GSP.get_game_shown(str(record.system))]
		else:
			text = "%s  —  cannot be read: %s" % [record.id, record.error]
		character_list.add_item(text)
		var index = character_list.get_item_count() - 1
		character_list.set_item_metadata(index, record.path)
		character_list.set_item_disabled(index, not record.ok)
		if record.ok and first_readable < 0:
			first_readable = index
		if str(record.path) == chosen_path:
			chosen_row = index
	empty_label.visible = characters.empty()
	#select() does not emit item_selected, so the buttons have to be set here too.
	#A row that will not read is not one the player can act on, even when it is the
	#	character the new game was already told to use: chosen_path() answers "" for
	#	it, so a button left enabled would be a button that does nothing.
	var select = chosen_row if chosen_row >= 0 else first_readable
	if select >= 0 and character_list.is_item_disabled(select):
		select = -1
	_set_actions_enabled(select >= 0)
	if select >= 0:
		character_list.select(select)
	_focus_start(select)


#FUNCTION: Say what can be done with a character
#Params: whether a character that reads is selected
#Returns: Nothing; Choose and Edit are the two things this screen does with one,
#	and a row that will not read can do neither
func _set_actions_enabled(enabled: bool) -> void:
	choose_button.disabled = not enabled
	edit_button.disabled = not enabled


func _focus_start(selected: int) -> void:
	if selected >= 0:
		choose_button.call_deferred("grab_focus")
	else:
		$Background/MarginContainer/Rows/Buttons/But_New.call_deferred("grab_focus")


func _on_ItemList_item_selected(index: int) -> void:
	_set_actions_enabled(not character_list.is_item_disabled(index))


func _on_ItemList_item_activated(index: int) -> void:
	_on_But_Choose_pressed()


#FUNCTION: Play this character
#Params: None
#Returns: Nothing; the new game screen has the character and starts the game
func _on_But_Choose_pressed() -> void:
	var path = chosen_path()
	if path == "":
		return
	session.pending_character_path = path
	var _err = get_tree().change_scene(NEW_GAME_SCENE)


#FUNCTION: The character the player has selected
#Params: None
#Returns: its document's path, or "" when nothing readable is selected
func chosen_path() -> String:
	var rows = character_list.get_selected_items()
	if rows.empty():
		return ""
	var row = rows[0]
	if character_list.is_item_disabled(row):
		return ""
	return str(character_list.get_item_metadata(row))


#FUNCTION: Ask the editor for a character
#Params: the document to open on, or "" for a blank sheet
#Returns: Nothing; the editor is told what to open on, and where to come back to
#Notes: The editor reads these two when it starts, which is why they are set
#	here rather than passed: a screen is changed to by path, with no arguments.
#	Both of this screen's doors into the editor are this request - a blank sheet
#	for a new character, a document for one already made - so the editor needs no
#	notion of which door it came in by, only of what to open.
func begin_character(path: String) -> void:
	session.edit_character_path = path
	session.return_path = "res://Screens/CharacterPicker.tscn"


func _on_But_New_pressed() -> void:
	begin_character("")
	var _err = get_tree().change_scene(EDITOR_SCENE)


#FUNCTION: Change a character the player already has
#Params: None
#Returns: Nothing; the selected document is what the editor opens on, and it comes
#	back here, so what was just saved is in the list
#Notes: The editor is the file's one author (Documentation/CharacterSchema.md), so
#	this is the way a character is changed: no module in hand, and no game on.
func _on_But_Edit_pressed() -> void:
	var path = chosen_path()
	if path == "":
		return
	begin_character(path)
	var _err = get_tree().change_scene(EDITOR_SCENE)


func _on_But_Back_pressed() -> void:
	var _err = get_tree().change_scene(NEW_GAME_SCENE)
