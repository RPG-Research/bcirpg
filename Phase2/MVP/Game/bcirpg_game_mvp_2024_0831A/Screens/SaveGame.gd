#SAVEGAME:
#	Names and writes a save for the game that is running (#127). The Game scene
#	is held by the GameCurrent singleton while More Options is shown; this reads
#	its state through Game.get_save_state(), so the save is the game's own
#	position, character and instances, not a copy of the scene.
#	The slot name becomes the file name in user://saves; saving a name that
#	already exists replaces that slot.

extends Control

const GameSave = preload("res://gamePlay/GameSave.gd")

onready var settings = get_node("/root/GlobalSaveInstance").settingsInstance
onready var name_edit = $Background/MarginContainer/Rows/NameRow/NameEdit
onready var notice = $Background/MarginContainer/Rows/Notice
onready var save_button = $Background/MarginContainer/Rows/Buttons/But_Save

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	theme=load(settings.themeFile)
	var game = _game()
	if game == null:
		_refuse("No game is running to save.")
		return
	var state = game.get_save_state("")
	if not state.ok:
		_refuse("This game cannot be saved: " + str(state.errors[0]))
		return
	name_edit.text = GameSave.default_name(str(state.doc.module.id),
		str(state.doc.character.name))
	name_edit.call_deferred("grab_focus")


func _game():
	var game_singleton = get_node("/root/GameCurrent")
	if game_singleton.gameCurrent_scene == null:
		return null
	if not is_instance_valid(game_singleton.gameCurrent_scene):
		return null
	return game_singleton.gameCurrent_scene


func _refuse(message: String) -> void:
	notice.text = message
	name_edit.editable = false
	save_button.disabled = true


func _on_But_Save_pressed() -> void:
	var game = _game()
	if game == null:
		_refuse("No game is running to save.")
		return
	var state = game.get_save_state(name_edit.text)
	if not state.ok:
		notice.text = "Not saved: " + str(state.errors[0])
		return
	var path = GameSave.save_file_path(GameSave.DEFAULT_DIR, name_edit.text)
	var written = GameSave.save_to(path, state.doc)
	if written.ok:
		notice.text = "Saved: " + path
	else:
		notice.text = "Not saved:\n" + PoolStringArray(written.errors).join("\n")