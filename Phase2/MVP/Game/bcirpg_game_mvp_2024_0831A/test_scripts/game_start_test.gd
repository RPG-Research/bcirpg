#GAME START TEST:
#	Headless test for what the game records when a play-through starts: the line
#	it puts in the session's history naming the player and the risk threshold they
#	stated, and the same block in the save it would write. Driven by instancing
#	the game scene itself, because that is where both are recorded.
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/game_start_test.tscn
#	Exits non-zero on failure.

extends Node

const Game_Scene = preload("res://gamePlay/Game.tscn")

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
	game = Game_Scene.instance()
	add_child(game)
	yield(get_tree(), "idle_frame")

	#The player's statement is in the session's history, so a session's log says
	#who played it and what they said about risk.
	var history = get_node("/root/History").historyScreensSingleton.output_history_array
	var texts = []
	for entry in history:
		texts.append(str(entry.text))
	_check(_mentions(texts, "Player: Probe Player; Risk threshold: " + str(settings.riskFactor)),
		"the session's history names the player and the risk threshold they stated")

	#And the same block goes into the save the game would write.
	var state = game.get_save_state("start test")
	_check(state.ok, "the game can be saved once its opening space is showing")
	_check(state.doc.get("player", {}).get("risk_threshold") == float(settings.riskFactor),
		"and the save records the same risk threshold")
	_check(str(state.doc.get("player", {}).get("name")) == str(settings.inputName),
		"and the same player")

	#A save from before the block existed loads and keeps the settings' answer.
	var older = state.doc.duplicate(true)
	older.erase("player")
	game.load_game_save(_write_save(older))
	_check(game.played_player.get("risk_threshold") == float(settings.riskFactor),
		"loading a save with no player block falls back to the player's settings")


func _write_save(doc: Dictionary) -> String:
	var path = "user://game_start_test.json"
	var result = GameSaveHelper.save_to(path, doc)
	return path if result.ok else ""


const GameSaveHelper = preload("res://gamePlay/GameSave.gd")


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
