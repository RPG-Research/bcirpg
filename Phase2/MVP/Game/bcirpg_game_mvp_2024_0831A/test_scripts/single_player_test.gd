#SINGLE PLAYER TEST:
#	Headless test for the screen a game is played from: the game that is running
#	(set aside by More Options, and still there when the player comes back to the
#	menu), the saves the player has written, and the rule that nothing is offered
#	to play when there is nothing to play. Nothing here presses Play: what that
#	button does is change the scene. What the row's two verbs are - Enter choosing
#	the row the buttons act on, a doubled click playing it - is checked in
#	test_scripts/two_key_list_test.gd, which drives this screen's own list.
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/single_player_test.tscn
#	Exits non-zero on failure.

extends Node

const Screen = preload("res://Screens/SinglePlayer.tscn")
const Game_Scene = preload("res://gamePlay/Game.tscn")
const GameSave = preload("res://gamePlay/GameSave.gd")
const ModuleLocations = preload("res://gamePlay/ModuleLocations.gd")
const CharacterDocument = preload("res://gamePlay/CharacterDocument.gd")
const CharacterTemplate = preload("res://globalScripts/playerCharacterTemplate.gd")

var failures = 0


func _ready() -> void:
	yield(get_tree(), "idle_frame")
	yield(_run(), "completed")
	get_tree().quit(failures)


func _run() -> void:
	print("--- single player test ---")
	var session = get_node("/root/GameCurrent")
	session.end_session()
	session.pending_module_path = ""
	session.pending_save_path = ""
	session.pending_genre = ""
	session.pending_character_path = ""

	#Nothing to play: no game running, no saves written.
	var screen = yield(_show(), "completed")
	_check(not _node(screen, "But_Continue").visible,
		"with no game running there is nothing to continue")
	_check(_node(screen, "EmptyLabel").visible, "and the screen says there are no saves")
	_check(_node(screen, "Buttons/But_Play").disabled, "so nothing can be played")
	_check(_node(screen, "Buttons/But_NewGame").has_focus(),
		"and the keyboard starts on a new game")
	_check(_row_asks_for_its_text(screen),
		"and the whole bottom row has room for its text")
	_leave(screen)
	yield(get_tree(), "idle_frame")

	#A save the player has written: it is listed, with what is in it.
	var save_path = _write_save("Test Save")
	_check(save_path != "", "a save can be written")
	screen = yield(_show(), "completed")
	_check(_node(screen, "ItemList").get_item_count() == 1, "and is the one save listed")
	var row = str(_node(screen, "ItemList").get_item_text(0))
	_check(row.find("Test Save") != -1 and row.find("Probe Character") != -1,
		"and the row says which save it is and who is in it")
	_check(not _node(screen, "Buttons/But_Play").disabled, "and it can be played")
	_check(screen.marked_save_path() == save_path,
		"and the save that would play is the one the screen rests on")
	_check(_node(screen, "Buttons/But_Play").has_focus(), "with the keyboard on it")

	#A game that is running is offered first, and Continue goes back to it. It is
	#	started the way the new game screen starts one, with a character chosen,
	#	so the row has something to name.
	var character_path = _write_character("Probe Character")
	session.begin_new_game(ModuleLocations.DEFAULT_PATH, character_path)
	var game = Game_Scene.instance()
	get_tree().root.add_child(game)
	yield(get_tree(), "idle_frame")
	session.gameCurrent_scene = game
	get_tree().root.remove_child(game)
	screen._refresh()
	yield(get_tree(), "idle_frame")
	var continue_button = _node(screen, "But_Continue")
	_check(continue_button.visible, "a game that is running is offered to continue")
	_check(str(continue_button.text).begins_with("Continue:"),
		"as a row that says what it would continue")
	_check(str(continue_button.text).find("Probe Character") != -1,
		"naming the character that game is playing")
	_check(continue_button.has_focus(), "and the keyboard starts there")
	continue_button.emit_signal("pressed")
	yield(get_tree(), "idle_frame")
	_check(session.has_session() and session.gameCurrent_scene.is_inside_tree(),
		"and continuing puts the game back on screen")
	_check(not is_instance_valid(screen), "leaving the screen behind")
	session.end_session()
	_remove(character_path)
	_remove(save_path)
	yield(get_tree(), "idle_frame")


# A character document in user://characters, the way the character screen writes
# one.
func _write_character(name_text: String) -> String:
	var template = _template(name_text)
	var path = CharacterDocument.file_path(
		CharacterDocument.DEFAULT_DIR, template.id)
	var written = CharacterDocument.save_to(
		path, CharacterDocument.document(template))
	if not written.ok:
		print("      (the character would not write: " + str(written.errors) + ")")
		return ""
	return path


func _template(name_text: String):
	var template = CharacterTemplate.new()
	template.id = CharacterDocument.default_id(name_text)
	template.name = name_text
	template.system = "OPEND6"
	#Every character carries all of the abilities, and a document names the backend
	#	set it was converted into (CharacterDocument.validate), so this one has them.
	template.populate_default_character()
	return template


# A save with a character in it, written the way the game writes one: the screen
# about to be checked only ever lists them.
func _write_save(slot_name: String) -> String:
	var template = _template("Probe Character")
	var doc = GameSave.build(slot_name,
		{"id": "Module_Demo_003_Loc", "path": ModuleLocations.DEFAULT_PATH},
		{"region": "Realm", "location": "Island", "space": "Boat"},
		"FANTASY", {"name": "Probe Player", "risk_threshold": 2.0}, template, [])
	var path = GameSave.save_file_path(GameSave.DEFAULT_DIR, slot_name)
	var written = GameSave.save_to(path, doc)
	if not written.ok:
		print("      (the save would not write: " + str(written.errors) + ")")
		return ""
	return path


func _show():
	var screen = Screen.instance()
	get_tree().root.add_child(screen)
	yield(get_tree(), "idle_frame")
	return screen


func _leave(screen) -> void:
	screen.queue_free()


func _node(screen, path: String) -> Node:
	return screen.get_node("Background/MarginContainer/Rows/" + path)


func _remove(path: String) -> void:
	if File.new().file_exists(path):
		Directory.new().remove(path)


#FUNCTION: Whether the bottom row's buttons each ask for their own text
#Params: screen - the screen, in the tree
#Returns: true when every button asks for as much width as its text needs, false
#	with a line saying which one asks for less
#Notes: The row is an HBoxContainer, so each button is given what it asks for and
#	no more, and what it asks for comes from its font. A Button with clip_text set
#	asks for nothing - Godot 3.5 gives it a minimum width of 0 whatever its text -
#	so the short width pinned in the scene is the one it keeps, and at a larger
#	text size the text runs off the end of it. Asking for the pinned width instead
#	would pass either way, which is why this measures against the text.
func _row_asks_for_its_text(screen) -> bool:
	for button_name in ["But_Play", "But_Delete", "But_NewGame", "But_Back"]:
		var button = _node(screen, "Buttons/" + button_name)
		var text_width = button.get_font("font").get_string_size(button.text).x
		if button.get_minimum_size().x + 0.5 < text_width:
			print("      (" + button.text + " asks for "
				+ str(int(button.get_minimum_size().x)) + " where its text needs "
				+ str(int(text_width)) + ")")
			return false
	return true


func _check(condition: bool, what: String) -> void:
	if condition:
		print("PASS  " + what)
	else:
		failures = failures + 1
		print("FAIL  " + what)
