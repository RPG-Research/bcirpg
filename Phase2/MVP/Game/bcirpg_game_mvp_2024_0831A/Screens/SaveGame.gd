#SAVEGAME:
#	Names and writes a save for the game that is running, and then leaves it:
#	saving is how a session ends, so this screen goes to the main menu rather
#	than back to the game it saved. Back, beside Save, writes nothing and goes
#	back into the play this screen was opened over, which is the game screen's
#	own Save Game entry (But_SetGameAside). The Game scene is held by the
#	GameCurrent singleton while this screen is shown; this reads its state through
#	Game.get_save_state(), so the save is the game's own position, character and
#	instances, not a copy of the scene.
#	A session that came from a save writes back to that slot, and the name it
#	offers is that slot's own: a game saved twice does not ask twice. The slot
#	name becomes the file name in user://saves; the name offered for a new slot
#	is the module and the date, not the character's - the character is named
#	inside the save, where the single-player screen reads it from.

extends Control

const GameSave = preload("res://gamePlay/GameSave.gd")

const MENU_SCENE = "res://Screens/MenuScreen.tscn"

onready var session = get_node("/root/GameCurrent")
onready var name_edit = $Background/MarginContainer/Rows/NameRow/NameEdit
onready var notice = $Background/MarginContainer/Rows/Notice
onready var save_button = $Background/MarginContainer/Rows/Buttons/But_Save

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	var game = _game()
	if game == null:
		_refuse("No game is running to save.")
		return
	var state = game.get_save_state("")
	if not state.ok:
		_refuse("This game cannot be saved: " + str(state.errors[0]))
		return
	name_edit.text = _slot_name(state)
	name_edit.call_deferred("grab_focus")


#FUNCTION: The name this save goes under
#Params: the game's save state, as get_save_state() gives it
#Returns: the slot the session came from, or the name a new slot is given
func _slot_name(state: Dictionary) -> String:
	if session.current_save_path != "":
		return session.current_save_path.get_file().get_basename()
	return GameSave.default_name(str(state.doc.module.id))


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
	var written = save_and_end_session()
	if written.ok:
		#The save is what is left of the game, so the menu is where the player
		#	lands. A save that was refused above keeps the game where it is.
		#This screen was opened over the play, so it goes down with the change
		#	rather than being left in the tree under the menu - see leave_screen.
		session.leave_screen(self, MENU_SCENE)
		return
	notice.text = "Not saved:\n" + PoolStringArray(written.errors).join("\n")


#FUNCTION: Write the save, and end the session it came from
#Params: None
#Returns: {ok, path, errors}; the session is ended only when the save was written
#Notes: The two halves are one act - saving is how a session ends, rather than
#	how it goes on - and they are a function rather than only a button handler so
#	what they do can be exercised without the scene changing underneath the test.
func save_and_end_session() -> Dictionary:
	var game = _game()
	if game == null:
		return {"ok": false, "path": "", "errors": ["no game is running to save"]}
	var state = game.get_save_state(name_edit.text)
	if not state.ok:
		return {"ok": false, "path": "", "errors": state.errors}
	var path = GameSave.save_file_path(GameSave.DEFAULT_DIR, name_edit.text)
	var written = GameSave.save_to(path, state.doc)
	if not written.ok:
		return {"ok": false, "path": "", "errors": written.errors}
	session.end_session()
	return {"ok": true, "path": path, "errors": []}