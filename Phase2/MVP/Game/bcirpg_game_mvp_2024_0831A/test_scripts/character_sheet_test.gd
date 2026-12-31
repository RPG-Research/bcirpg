#CHARACTER SHEET TEST:
#	Headless test for the box beside the play - the character sheet - and for the
#	sheet text it states: the character's name and profession, the hit points the
#	play-through has left over the most the sheet gives, then the values the sheet
#	carries, each named the way the character's system names it.
#	What it checks:
#	  * the word for a value is the system's own ("Manual Dexterity"), not the code
#	    its document stores ("MD"), for a character written in the engine's own
#	    system and for one converted into it from another; a value no system names
#	    is stated as the sheet writes it
#	  * the hit points are stated as "<left>/<most>", the most being what the
#	    sheet's CO comes to and asked for when the line is written; the row the
#	    engine's own sheet keeps for Health is not stated a second time beside them
#	  * a character no one is playing - a sheet with no play-through's state - states
#	    no hit points rather than the whole Health its sheet carries
#	  * a game states the box when it opens: the character the new game screen
#	    chose, at the wound an older save left in their sheet
#	  * a fight writes it again as it runs: a turn spends hit points and the box
#	    says the state's own number, not the number it was last written from
#	  * and that number is in the game's own save, the state being what a fight
#	    spends and the save what carries it
#	Driven by playing the game against a module written for the test, because the
#	box is drawn by the game and a turn of a fight is what moves it.
#	Documentation/CharacterSchema.md q10 is the decision this implements.
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/character_sheet_test.tscn
#	Exits non-zero on failure.

extends Node

const Game_Scene = preload("res://gamePlay/Game.tscn")
const GameSave = preload("res://gamePlay/GameSave.gd")
const CharacterDocument = preload("res://gamePlay/CharacterDocument.gd")
const CharacterTemplate = preload("res://globalScripts/playerCharacterTemplate.gd")
const Ability = preload("res://globalScripts/Char_Ability.gd")

const DIR = "user://sheet_test"
const MODULE_PATH = DIR + "/Sheet_Test.json"

const HUB_TEXT = "A crossroads, with a road running south."
const SHORE_TEXT = "The shore, and the sea beyond it."

#The character the box is read from: a BFRPG sheet converted into the engine's own
#	values, the way a character of another system is, carrying two of the system's
#	own rows over them. CO is what the sheet's Health comes to (40), and the Health
#	the sheet carries is 22 - the wound an older save left in it, which starting a
#	play-through resumes (Game._start_character_state) and reading it back does not
#	heal (playerCharacterTemplate.ensure_derived). The rest are the values a fight
#	draws on (ConflictManagerD20.INTENT_ABILITY_GROUPS).
const SYSTEM_ROWS = [["STR", 12], ["DEX", 9]]
const BACKEND_ROWS = [["AG", 50], ["CO", 40], ["CH", 50], ["EM", 50], ["IN", 50],
	["MD", 50], ["ME", 50], ["MX", 50], ["PR", 50], ["QU", 50], ["RE", 50],
	["SD", 50], ["ST", 50]]
const SHEET_HEALTH = 22

var failures = 0
var game = null


func _ready() -> void:
	yield(get_tree(), "idle_frame")
	yield(_run(), "completed")
	get_tree().quit(failures)


func _run() -> void:
	print("--- character sheet test ---")
	_sheet_text()
	yield(_box_beside_the_play(), "completed")


#The text itself, apart from any game: what a sheet states for a character in the
#	engine's own system, which is the sheet every other system is converted into.
func _sheet_text() -> void:
	var native = CharacterTemplate.new()
	native.name = "Native Probe"
	native.profession = "Sage"
	native.quote = "Ask the sea."
	native.system = CharacterDocument.NATIVE_SYSTEM
	native.populate_default_character()
	#The sheet's CO is what its Health comes to, and it carries no wound of its
	#	own: this is the sheet of a character who has just been made.
	_value_named(native, "CO").score = 40
	var unnamed = Ability.new()
	unnamed.name = "LUCK"
	native.player_abilities.append(unnamed)

	var played = native.to_string_perc_PC(40)
	_check(_states(played, "Health", ["Health: 40/40"]),
		"the sheet states the hit points as what the play-through has left over what the character's CO comes to")
	_check(_states(played, "Manual Dexterity", ["Manual Dexterity: 0"]),
		"a value the system names with two words is written with the word, not the code its document stores")
	_check(_states(played, "Agility", ["Agility: 0"]),
		"and a value it names with one is written with it too")
	_check(_states(played, "LUCK", ["LUCK: 0"]),
		"a value no system names is stated as the sheet writes it")
	_check(_states(played, "CO", []) and _states(played, "AG", []),
		"no line states the code in place of the word")
	_check(_states(played, "QUOTE", ["QUOTE: Ask the sea."]),
		"and the character's own words are last, as the sheet has always stated them")

	#Nobody is playing this one: with no play-through to state hit points from, the
	#	sheet states none, and its own Health row stands as the sheet has it.
	_check(_states(native.to_string_perc_PC(), "Health", ["Health: 0"]),
		"a character who is not being played states no hit points of their own")


#The box the game draws, and the fight that moves it.
func _box_beside_the_play() -> void:
	var session = get_node("/root/GameCurrent")
	var autosave = GameSave.autosave_path()
	_remove(autosave)

	var module_path = _write_module()
	var character_path = _write_character("Sheet Probe")
	session.begin_new_game(module_path, character_path)
	game = yield(_start_game(session), "completed")

	var box = game.charSheet.text
	_check(_states(box, "NAME", ["NAME: Sheet Probe"]) and
		_states(box, "PROF", ["PROF: Fighter"]),
		"the box states the character the new game screen chose")
	_check(_states(box, "Health", ["Health: 22/40"]),
		"at the wound an older save left in their sheet, over what the sheet's CO comes to")
	_check(_states(box, "Strength", ["Strength: 12"]) and _states(box, "STR", []),
		"and the sheet's values as their system names them, not as the document stores them")
	_check(_states(box, "CO", []),
		"the values a system's rows are converted into being the game's own and not the sheet's")

	#Into the fight: the road leads to the space that starts one, and the box is
	#	left as it is, nothing having been spent yet.
	_press(game, 0)
	yield(get_tree(), "idle_frame")
	_check(game.active_conflict != null, "the space the road leads to starts a fight")
	_check(str(_labels(game)) == str(["Talk", "Move", "Do", "Fight"]),
		"which opens on the intents a player picks one of")
	_check(_states(game.charSheet.text, "Health", ["Health: 22/40"]),
		"and the box states the character's hit points while it runs")

	#A turn of the fight. The state is what a fight spends and the box is written
	#	from it again as the turn lands rather than left as it was: the state is put
	#	below what the box was written from, so the two can be told apart - first
	#	that the box is not written of itself, then that a turn writes it.
	game.character_state["hp"] = 7
	_check(_states(game.charSheet.text, "Health", ["Health: 22/40"]),
		"the box goes on stating the number it was written from, the state a fight spends being no part of it")
	_press(game, 3)
	yield(get_tree(), "idle_frame")
	_check(_states(game.charSheet.text, "Health", ["Health: 7/40"]),
		"and a turn of the fight writes it again, from the state rather than from the sheet")
	_press(game, 0)
	yield(get_tree(), "idle_frame")
	var left = int(game.character_state.get("hp"))
	_check(left <= 7, "the turn's own roll spends the play-through's hit points")
	_check(_states(game.charSheet.text, "Health", ["Health: %d/40" % left]),
		"and the box states what the fight has left, over the sheet's own ceiling")

	#The way out of the fight is an arrival at a space, which is where the game
	#	writes its own save: the number the box states is in it.
	_press(game, 0)
	yield(get_tree(), "idle_frame")
	_check(game.current_space != null and str(game.current_space.locale_name) == "shore",
		"the fight's way out is the space it said it would return to")
	var read = GameSave.load_path(autosave)
	var stored = read.doc.get("character_state")
	_check(read.ok and typeof(stored) == TYPE_DICTIONARY and int(stored.get("hp", -1)) == left,
		"and the hit points the fight left are what the game's own save carries")

	#The game focuses its first option by a deferred call. Let it land while the
	#	tree is still here: at exit it would run against a node already taken out of
	#	it, which the engine reports and nothing can act on.
	yield(get_tree(), "idle_frame")


func _start_game(session):
	var started = Game_Scene.instance()
	get_tree().root.add_child(started)
	yield(get_tree(), "idle_frame")
	session.gameCurrent_scene = started
	return started


# Press one of the screen's options, as the button's own button_up handler does.
func _press(target, index: int) -> void:
	var option = target.options_container.get_child(index)
	option.emit_signal("option_pressed", option.destinationLabel)


func _labels(target) -> Array:
	var labels = []
	for option in target.options_container.get_children():
		labels.append(str(option.words()))
	return labels


# Whether the lines of a screen's text that open with this are exactly these, in
#	this order. Read as text rather than compared as arrays, the way the other
#	screen tests compare labels.
func _states(text: String, opening: String, lines: Array) -> bool:
	var said = []
	for line in text.split("\n", false):
		if line.begins_with(opening):
			said.append(line)
	return str(said) == str(lines)


#The value the sheet holds under a name, whichever half it is in: a row of the
#	system's own sheet, one of the backend values it was converted into, or a
#	capability (playerCharacterTemplate.sheet_values).
func _value_named(character, value_name: String):
	for value in character.sheet_values():
		if str(value.name) == value_name:
			return value
	return null


# A module with a room, the space the road leads to that starts a fight, and the
#	space the fight returns to: a conflict is started by arriving at a space whose
#	action starts one, and it returns to the first option the space states.
func _write_module() -> String:
	Directory.new().make_dir_recursive(DIR)
	var doc = {
		"version": "1.0",
		"module": "SheetTest",
		"system": "OPEND6",
		"regions": [{
			"name": "Testland",
			"description": "A region written for the character sheet test.",
			"locations": [{
				"name": "The Crossroads",
				"spaces": [
					{"id": "hub", "action": "ShowText", "action_params": [], "start": true,
						"text": HUB_TEXT,
						"options": [{"label": "Take the road south", "goto": "ambush"}]},
					{"id": "ambush", "action": "StartSimpleConflict", "action_params": ["Bandit"],
						"text": "NA",
						"options": [{"label": "NA", "goto": "shore"}]},
					{"id": "shore", "action": "ShowText", "action_params": [],
						"text": SHORE_TEXT,
						"options": []},
				],
			}],
		}],
		"items": {"item_definitions": []},
	}
	var file = File.new()
	file.open(MODULE_PATH, File.WRITE)
	file.store_string(JSON.print(doc, "  "))
	file.close()
	return MODULE_PATH


# The character as its system's sheet states it, over the values the game reads:
#	the six values BFRPG writes are cut to two here, the rest being rows the
#	conversion is not under test for.
func _write_character(name_text: String) -> String:
	var template = CharacterTemplate.new()
	template.id = CharacterDocument.default_id(name_text)
	template.name = name_text
	template.profession = "Fighter"
	template.quote = "The sea keeps its own counsel."
	template.system = "BFRPG"
	for row in SYSTEM_ROWS:
		var stated = Ability.new()
		stated.name = row[0]
		stated.Game_Name = row[0]
		stated.Game_Raw = str(row[1])
		stated.Game_toDisplay = false
		template.player_abilities.append(stated)
	#Every character carries all of the abilities, so the whole backend set is
	#	here, and a document names the set it was converted into (validate).
	for value_name in template.source_backend_abilities:
		var backend = Ability.new()
		backend.name = value_name
		backend.score = _backend_score(value_name)
		template.player_abilities.append(backend)
	var wound = Ability.new()
	wound.name = "Health"
	wound.score = SHEET_HEALTH
	template.player_abilities.append(wound)
	var path = CharacterDocument.file_path(CharacterDocument.DEFAULT_DIR, template.id)
	var saved = CharacterDocument.save_to(path, CharacterDocument.document(template))
	if not saved.ok:
		print("      (the character would not write: " + str(saved.errors) + ")")
		return ""
	return path



#The score this case gives a backend value: what BACKEND_ROWS states for the few
#	it is about, and 50 for the rest of the set.
func _backend_score(value_name: String) -> int:
	for row in BACKEND_ROWS:
		if row[0] == value_name:
			return row[1]
	return 50


func _remove(path: String) -> void:
	if File.new().file_exists(path):
		Directory.new().remove(path)


func _check(condition: bool, what: String) -> void:
	if condition:
		print("PASS  " + what)
	else:
		failures = failures + 1
		print("FAIL  " + what)
