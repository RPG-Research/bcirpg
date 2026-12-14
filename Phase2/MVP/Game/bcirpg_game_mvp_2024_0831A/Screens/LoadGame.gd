#LOADGAME:
#	Lists the named saves in user://saves and starts the game from one (#127).
#	Each save says which module it belongs to; opening it hands the save path to
#	the Game scene through the GameCurrent singleton.
#	A save that cannot be read is listed with its error, disabled, so a broken
#	file is visible rather than silently missing.

extends Control

const GameSave = preload("res://gamePlay/GameSave.gd")
const GAME_SCENE = "res://gamePlay/Game.tscn"

onready var settings = get_node("/root/GlobalSaveInstance").settingsInstance
onready var save_list = $Background/MarginContainer/Rows/ItemList
onready var empty_label = $Background/MarginContainer/Rows/EmptyLabel
onready var load_button = $Background/MarginContainer/Rows/Buttons/But_Load

var saves = []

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
		save_list.set_item_disabled(index, not record.ok)
		if record.ok and first_readable < 0:
			first_readable = index
	empty_label.visible = saves.empty()
	#select() does not emit item_selected, so the button has to be set here too.
	load_button.disabled = first_readable < 0
	if first_readable >= 0:
		save_list.select(first_readable)


func _on_ItemList_item_selected(index: int) -> void:
	load_button.disabled = save_list.is_item_disabled(index)


func _on_ItemList_item_activated(_index: int) -> void:
	_load_selected()


func _on_But_Load_pressed() -> void:
	_load_selected()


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
	if save_list.is_item_disabled(index):
		return
	var game_singleton = get_node("/root/GameCurrent")
	game_singleton.pending_save_path = save_list.get_item_metadata(index)
	game_singleton.pending_module_path = ""
	var _err = get_tree().change_scene(GAME_SCENE)