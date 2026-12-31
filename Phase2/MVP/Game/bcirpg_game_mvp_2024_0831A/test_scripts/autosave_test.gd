#AUTOSAVE TEST:
#	Headless test for the save the game writes by itself as a play-through goes:
#	one file with one name in the saves directory, rewritten at each space the
#	player arrives at, holding the whole character, and never the slot a named
#	save was put in. Driven by playing the game - instancing the scene, pressing
#	an option - because arriving at a space is what writes it.
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/autosave_test.tscn
#	Exits non-zero on failure.

extends Node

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
	print("--- autosave test ---")
	var session = get_node("/root/GameCurrent")
	var autosave = GameSave.autosave_path()
	_remove(autosave)
	_check(not session.autosave_session().ok,
		"there is nothing to autosave before a game is started")

	var character_path = _write_character("Probe Character")
	session.begin_new_game(ModuleLocations.DEFAULT_PATH, character_path)
	var game = yield(_start_game(session), "completed")

	#The space a game opens on is not written: the character is still being
	#	settled onto the singleton while it is rendered, so a save written then
	#	would be one no game could load back.
	_check(not File.new().file_exists(autosave),
		"opening a game writes no autosave")

	#A move is a press on an option, which is how a player makes one.
	var opening_space = str(game.current_space.locale_name)
	_press_first_option(game)
	yield(get_tree(), "idle_frame")
	_check(str(game.current_space.locale_name) != opening_space,
		"pressing an option moves the game to another space")
	_check(File.new().file_exists(autosave),
		"and arriving there writes the game's own save")
	var read = GameSave.load_path(autosave)
	_check(read.ok, "which is a save the game can read")
	_check(str(read.doc.get("name", "")) == GameSave.AUTOSAVE_NAME,
		"named for the game's own slot, not for the module and the date")
	_check(str(read.doc.get("place", {}).get("space", "")) ==
			str(game.current_space.locale_name),
		"and naming the space the player is in")
	#The character has to be the whole character: a play-through that was never
	#	saved by hand has this file as its only record, and a stub would be worse
	#	than no save at all.
	_check(str(read.doc.get("character", {}).get("id", "")) != ""
			and str(read.doc.get("character", {}).get("system", "")) != "",
		"holding a character with an id and a system")
	_check(session.current_save_path == "",
		"and leaving the player's own slot unset, since they chose none")
	_check(_names(GameSave.list_saves()).has(GameSave.AUTOSAVE_NAME),
		"the load screen lists it as a save, because that is what it is")

	#A second space rewrites that file rather than leaving a second one: a name
	#	carrying the date, as a named slot's does, would leave a file per space.
	var files_before = GameSave.list_saves().size()
	_press_first_option(game)
	yield(get_tree(), "idle_frame")
	_check(GameSave.list_saves().size() == files_before,
		"the next space rewrites the one file")
	_check(str(GameSave.load_path(autosave).doc.get("place", {}).get("space", "")) ==
			str(game.current_space.locale_name),
		"which then names the space the player is in now")

	#A named save is a file of its own, and the game goes on writing its own.
	var named_path = GameSave.save_file_path(GameSave.DEFAULT_DIR, "Autosave Test")
	var named = game.get_save_state("Autosave Test")
	_check(GameSave.save_to(named_path, named.doc).ok,
		"a named save can be written beside it")
	_press_first_option(game)
	yield(get_tree(), "idle_frame")
	_check(str(GameSave.load_path(named_path).doc.get("place", {}).get("space", "")) !=
			str(game.current_space.locale_name),
		"and the game's own save does not write over it")
	_check(str(GameSave.load_path(autosave).doc.get("place", {}).get("space", "")) ==
			str(game.current_space.locale_name),
		"while the game's own save keeps up with the play")

	#Opening a saved game writes nothing: the space a save records is rendered,
	#	not arrived at. Removing the file first is what makes that sayable - a
	#	rewrite within the same second would leave the same text behind.
	_remove(autosave)
	session.end_session()
	session.begin_from_save(named_path)
	game = yield(_start_game(session), "completed")
	_check(session.current_save_path == named_path,
		"a game started from a save belongs to that save's slot")
	_check(str(game.current_space.locale_name) == str(named.doc.place.space),
		"and opens on the space the save recorded")
	_check(not File.new().file_exists(autosave),
		"and opening it writes no autosave")
	_press_first_option(game)
	yield(get_tree(), "idle_frame")
	_check(str(GameSave.load_path(autosave).doc.get("place", {}).get("space", "")) ==
			str(game.current_space.locale_name),
		"the first space moved to is written, as any other is")

	#The autosave is a save like any other to play: it becomes the session's.
	session.end_session()
	session.begin_from_save(autosave)
	game = yield(_start_game(session), "completed")
	_check(session.current_save_path == autosave,
		"a game started from the autosave belongs to that slot")
	_check(str(game.current_space.locale_name) ==
			str(GameSave.load_path(autosave).doc.get("place", {}).get("space", "")),
		"and opens on the space the file recorded")

	session.end_session()
	_remove(autosave)
	_remove(named_path)
	_remove(character_path)
	yield(get_tree(), "idle_frame")


# Start a game the way a screen does: the session holds the pending choices and
#	the Game scene the singleton points at reads them in _ready().
func _start_game(session):
	var game = Game_Scene.instance()
	get_tree().root.add_child(game)
	yield(get_tree(), "idle_frame")
	session.gameCurrent_scene = game
	return game


# Press the first option, as the button's own button_up handler does.
func _press_first_option(game) -> void:
	var option = game.options_container.get_child(0)
	option.emit_signal("option_pressed", option.destinationLabel)


func _names(saves: Array) -> Array:
	var out = []
	for record in saves:
		out.append(str(record.get("name", "")))
	return out


func _write_character(name_text: String) -> String:
	var template = CharacterTemplate.new()
	template.id = CharacterDocument.default_id(name_text)
	template.name = name_text
	template.system = "OPEND6"
	#Every character carries all of the abilities, and a document names the backend
	#	set it was converted into (CharacterDocument.validate), so this one has them.
	template.populate_default_character()
	var path = CharacterDocument.file_path(CharacterDocument.DEFAULT_DIR, template.id)
	var written = CharacterDocument.save_to(path, CharacterDocument.document(template))
	if not written.ok:
		print("      (the character would not write: " + str(written.errors) + ")")
		return ""
	return path


func _remove(path: String) -> void:
	if File.new().file_exists(path):
		Directory.new().remove(path)


func _check(condition: bool, what: String) -> void:
	if condition:
		print("PASS  " + what)
	else:
		failures = failures + 1
		print("FAIL  " + what)
