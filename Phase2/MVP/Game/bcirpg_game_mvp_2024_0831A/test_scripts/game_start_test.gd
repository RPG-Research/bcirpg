#GAME START TEST:
#	Headless test for what the game records when a play-through starts: the line
#	it puts in the session's history naming the player and the risk threshold they
#	stated, and the same block in the save it would write. It also checks the
#	opening space reaches the screen through the one place a space becomes words
#	(ModuleText.space_text): the module a new game starts on is a hand-written
#	one, whose spaces say nothing about who is here, so what is shown for the
#	opening space is what it wrote and no line has been added to it.
#	Driven by instancing the game scene itself, because that is where both are
#	recorded.
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/game_start_test.tscn
#	Exits non-zero on failure.

extends Node

const Game_Scene = preload("res://gamePlay/Game.tscn")
const CharacterDocumentHelper = preload("res://gamePlay/CharacterDocument.gd")
const CharacterTemplate = preload("res://globalScripts/playerCharacterTemplate.gd")

var failures = 0
var game = null


func _ready() -> void:
	yield(get_tree(), "idle_frame")
	#_run waits for the game scene to come up, so the tree outlives it.
	yield(_run(), "completed")
	get_tree().quit(failures)


func _run() -> void:
	print("--- game start test ---")
	var settings = get_node("/root/GlobalSaveInstance").settingsInstance
	#The shipped default leaves the player unnamed, and this test is about the
	#line that names them, so give the settings a name to carry.
	settings.inputName = "Probe Player"
	#A save has to name the character it holds, and a game is started from a
	#	character the new game screen chose: write one the way the character
	#	screen writes it, and hand the game its path the way that screen does.
	var session = get_node("/root/GameCurrent")
	var character_path = _write_character("Probe Character")
	session.pending_character_path = character_path
	game = Game_Scene.instance()
	add_child(game)
	yield(get_tree(), "idle_frame")

	_check(get_node("/root/PlayerCharacter").pc.name == "Probe Character",
		"the game plays the character the new game screen chose")
	_check(str(session.pending_character_path) == "",
		"and the choice is consumed, so the next game does not start with it")

	#The player's statement is in the session's history, so a session's log says
	#who played it and what they said about risk.
	var history = get_node("/root/History").historyScreensSingleton.output_history_array
	var texts = []
	for entry in history:
		texts.append(str(entry.text))
	_check(_mentions(texts, "Player: Probe Player; Risk threshold: " + str(settings.riskFactor)),
		"the session's history names the player and the risk threshold they stated")

	#A space's words come from one place, on every screen that shows one: the
	#game builds the lines about the people in it from the records the module
	#carried (Documentation/ScriptsAndState.md, piece 2). The module a new game
	#starts on is a hand-written one, whose spaces say nothing about who is here,
	#so what a player reads for the opening space is exactly what it wrote -
	#checked here, on the instanced game, because this is where the records and
	#the definitions meet.
	var opening = game.current_space
	var plain = opening == null or opening.occupants == null
	#What the game shows it is the space's own words, put through the display
	#that resolves the module's **/flag**s - and nothing else: a space that says
	#nothing about who is here is not given a line about it.
	var shown = ""
	if opening != null:
		shown = game.display_text(str(opening.locale_description))
	var open_text = ""
	for text in texts:
		if shown != "" and str(text) == shown:
			open_text = str(text)
	_check(opening != null and plain,
		"the opening space is one that says nothing about who is here")
	_check(open_text != "", "and the game shows it as it was written, with no line added to it")

	#And the same block goes into the save the game would write.
	var state = game.get_save_state("start test")
	#Says something the game would actually write, not just that it is ready to:
	#the document itself has to pass the checks a save is written under.
	_check(state.ok and GameSaveHelper.validate(state.doc).empty(),
		"the game can be saved once its opening space is showing")
	_check(state.doc.get("player", {}).get("risk_threshold") == float(settings.riskFactor),
		"and the save records the same risk threshold")
	_check(str(state.doc.get("player", {}).get("name")) == str(settings.inputName),
		"and the same player")

	#A save from before the block existed loads and keeps the settings' answer.
	var older = state.doc.duplicate(true)
	older.erase("player")
	var older_path = _write_save(older)
	_check(older_path != "", "a save written without the player block is still accepted")
	if older_path != "":
		game.load_game_save(older_path)
		_check(game.played_player.get("risk_threshold") == float(settings.riskFactor),
			"loading a save with no player block falls back to the player's settings")

	#A save whose module has moved still loads: the game looks for the module by the
	#name the save records and then by the id it names, not only where it used to be.
	var moved = state.doc.duplicate(true)
	moved.module.path = "res://somewhere/" + str(moved.module.id) + ".json"
	var moved_path = _write_save(moved)
	_check(moved_path != "", "a save naming a module path that has moved is accepted")
	if moved_path != "":
		game.load_game_save(moved_path)
		_check(str(game.loaded_module.get("id", "")) == str(moved.module.id),
			"and the game finds the module where the game keeps it now")

	#The game focuses its first option by a deferred call. Let it land while the
	#tree is still here: at exit it would run against a node already taken out of
	#it, which the engine reports and nothing can act on.
	yield(get_tree(), "idle_frame")


# A character document in user://characters, the way the character screen writes
# one: the game is handed its path and reads what is in it.
func _write_character(name_text: String) -> String:
	var template = CharacterTemplate.new()
	template.id = CharacterDocumentHelper.default_id(name_text)
	template.name = name_text
	template.system = "OPEND6"
	#Every character carries all of the abilities, and a document names the backend
	#	set it was converted into (CharacterDocument.validate), so this one has them.
	template.populate_default_character()
	var path = CharacterDocumentHelper.file_path(
		CharacterDocumentHelper.DEFAULT_DIR, template.id)
	var written = CharacterDocumentHelper.save_to(
		path, CharacterDocumentHelper.document(template))
	if not written.ok:
		print("      (the character would not write: " + str(written.errors) + ")")
		return ""
	return path


const GameSaveHelper = preload("res://gamePlay/GameSave.gd")


func _write_save(doc: Dictionary) -> String:
	var path = "user://game_start_test.json"
	var result = GameSaveHelper.save_to(path, doc)
	if not result.ok:
		#Say why, rather than handing the game an empty path and letting the read
		#fail on it: that is how the reason went missing the first time.
		print("      (the save would not write: " + str(result.errors) + ")")
		return ""
	return path


func _mentions(texts: Array, needle: String) -> bool:
	for text in texts:
		if text.find(needle) != -1:
			return true
	return false


func _check(condition: bool, what: String) -> void:
	if condition:
		print("PASS  " + what)
	else:
		failures = failures + 1
		print("FAIL  " + what)
