#LOADGAME:
#	Lists the named saves in user://saves and starts the game from one (#127).
#	Each save says which module it belongs to; opening it hands the save path to
#	the Game scene through the GameCurrent singleton.
#	A save that cannot be read is listed with its error, disabled, so a broken
#	file is visible rather than silently missing - and it can still be deleted,
#	which is the one thing a player can do with a save that will not open.
#	Deleting asks first, and says so if the file cannot be removed.

extends Control

const GameSave = preload("res://gamePlay/GameSave.gd")
const GAME_SCENE = "res://gamePlay/Game.tscn"

onready var settings = get_node("/root/GlobalSaveInstance").settingsInstance
onready var save_list = $Background/MarginContainer/Rows/ItemList
onready var empty_label = $Background/MarginContainer/Rows/EmptyLabel
onready var load_button = $Background/MarginContainer/Rows/Buttons/But_Load
onready var delete_button = $Background/MarginContainer/Rows/Buttons/But_Delete
onready var delete_dialog = $DeleteDialog
onready var error_dialog = $ErrorDialog

var saves = []
var pending_delete = ""

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	theme=load(settings.themeFile)
	_refresh()
	$Background/MarginContainer/Rows/Buttons/But_Back.call_deferred("grab_focus")


func _refresh() -> void:
	saves = GameSave.list_saves(GameSave.DEFAULT_DIR)
	save_list.clear()
	var first_readable = -1
	for record in saves:
		var text = ""
		if record.ok:
			text = "%s  —  %s  —  %s  —  %s" % [record.name, record.module_id,
				record.character, GameSave.format_date(record.saved_at)]
		else:
			text = "%s  —  cannot be read: %s" % [record.name, record.error]
		save_list.add_item(text)
		var index = save_list.get_item_count() - 1
		save_list.set_item_metadata(index, record.path)
		#Written dim rather than disabled: a disabled row cannot be selected,
		#and this is the row a player has to select in order to delete it.
		if not record.ok:
			save_list.set_item_custom_fg_color(index, _dimmed())
		if record.ok and first_readable < 0:
			first_readable = index
	empty_label.visible = saves.empty()
	#select() does not emit item_selected, so the buttons have to be set here too.
	load_button.disabled = first_readable < 0
	if first_readable >= 0:
		save_list.select(first_readable)
	#Delete does not care whether the save reads - the one that will not open is
	#the one worth being rid of - so it only needs a row to be chosen.
	delete_button.disabled = save_list.get_selected_items().empty()


func _on_ItemList_item_selected(index: int) -> void:
	load_button.disabled = not saves[index].ok
	delete_button.disabled = false


#FUNCTION: The colour a save that cannot be read is written in
#Params: None
#Returns: the list's own text colour, faded
func _dimmed() -> Color:
	var colour = theme.get_color("font_color", "ItemList")
	colour.a = 0.5
	return colour


func _on_ItemList_item_activated(_index: int) -> void:
	_load_selected()


func _on_But_Load_pressed() -> void:
	_load_selected()


func _on_But_Delete_pressed() -> void:
	var selected = save_list.get_selected_items()
	if selected.empty():
		return
	var index = selected[0]
	pending_delete = str(save_list.get_item_metadata(index))
	delete_dialog.dialog_text = ("Delete the saved game \"%s\"?\n\n"
		+ "The file is removed, and a deleted game cannot be brought back."
		+ ("\n\nIt cannot be read, so this is the only thing to do with it."
			if not saves[index].ok else "")) % saves[index].name
	delete_dialog.popup_centered_ratio(0.5)


#FUNCTION: Delete the save the player agreed to delete
#Params: None
#Returns: Nothing; the list is rebuilt without it
#Notes: The file is removed rather than the row, so what the screen shows after
#	this is what is actually on disk. A file that will not go says why in its own
#	dialog: a player who pressed Delete has to be told when nothing happened.
func _on_DeleteDialog_confirmed() -> void:
	if pending_delete == "":
		return
	var removed = GameSave.delete(pending_delete)
	pending_delete = ""
	if not removed.ok:
		error_dialog.dialog_text = str(removed.error)
		error_dialog.popup_centered_ratio(0.5)
		return
	_refresh()


#FUNCTION: Open the selected save
#Params: None
#Returns: Nothing; changes to the Game scene
#Notes: The save path is handed to the Game scene through GameCurrent, which
#	consumes it in _ready(); a module path left over from a cancelled new game
#	is cleared so the save's own module is the one loaded.
func _load_selected() -> void:
	var selected = save_list.get_selected_items()
	if selected.empty():
		return
	var index = selected[0]
	#A save that cannot be read cannot be opened, and the row no longer says so
	#by being disabled - it has to be selectable in order to be deleted.
	if not saves[index].ok:
		return
	var game_singleton = get_node("/root/GameCurrent")
	game_singleton.pending_save_path = save_list.get_item_metadata(index)
	game_singleton.pending_module_path = ""
	var _err = get_tree().change_scene(GAME_SCENE)