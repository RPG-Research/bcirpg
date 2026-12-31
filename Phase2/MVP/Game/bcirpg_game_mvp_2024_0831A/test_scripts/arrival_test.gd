#ARRIVAL TEST:
#	Headless test for what a space does as the player arrives at it
#	(ScriptsAndState.md §9): a space states its arrival effects as an ordered
#	list of actions, each carrying the same condition a choice carries, so the
#	three arrivals an author means are written rather than named - nothing asked
#	is every arrival, `{visited: false}` the first, `{visited: true}` every one
#	after it. Driven by playing the game, because arriving at a space is what
#	runs the list.
#	* the space the play opens in is arrived at like any other, so a module whose
#	  opening room greets the player is heard
#	* a room that brings somebody in and opens a talk on the first arrival only
#	  is read as that: walking in lands on the talk, and the room's own words are
#	  in History before it
#	* the room walked into again is the room, with the person standing in it and
#	  the choice to talk to them - no second person, and no second ambush
#	* an action guarded `{visited: true}` runs on the later arrival and not on
#	  the first
#	* a person already standing somewhere is not brought in a second time, in
#	  this room or in another
#	* a save taken after an arrival that brought somebody in brings them back,
#	  which is what a document that places them nowhere needs
#	* and the reader refuses the malformed list: both spellings at once, an
#	  element that is not an action, and a condition of one
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/arrival_test.tscn
#	Exits non-zero on failure.

extends Node

const Game_Scene = preload("res://gamePlay/Game.tscn")
const GameSave = preload("res://gamePlay/GameSave.gd")
const ModuleDocument = preload("res://gamePlay/ModuleDocument.gd")
const CharacterDocument = preload("res://gamePlay/CharacterDocument.gd")
const CharacterTemplate = preload("res://globalScripts/playerCharacterTemplate.gd")

const DIR = "user://arrival_test"
const MODULE_PATH = DIR + "/Arrival_Test.json"

const DOCK_TEXT = "A dock at the water's edge. Ways on: the camp and the gate."
const CAMP_TEXT = "A camp under a cold sky. Ways on: the shore and the gate."
const SHORE_TEXT = "The shore is grey. Ways on: the camp."
const GATE_TEXT = "A gate in a wall. Ways on: the camp."
const AMBUSH = "Somebody comes at you out of the trees."
const SEB = "seb"
const DOG = "dog"

var failures = 0


func _ready() -> void:
	yield(get_tree(), "idle_frame")
	yield(_run(), "completed")
	get_tree().quit(failures)


func _run() -> void:
	print("--- arrival test ---")
	var session = get_node("/root/GameCurrent")
	var autosave = GameSave.autosave_path()
	var slot = GameSave.save_file_path(GameSave.DEFAULT_DIR, "Arrival Test")
	_remove(autosave)
	_remove(slot)

	# -- the document, and the rules its reader keeps
	var module_path = _write_module()
	var read = ModuleDocument.load_path(module_path)
	_check(read.ok, "the module written for the test reads, and validates")
	if not read.ok:
		print("      (" + PoolStringArray(read.errors).join("; ") + ")")
		return
	_refuses(_both_spellings(), "a space stating an action and a list of them",
		"actions is the list spelling of action and action_params")
	_refuses(_list_mutated({"actions": [3]}),
		"a list holding something that is not an action", "actions[0]: not an object")
	_refuses(_list_mutated({"actions": [{"action": ""}]}), "an action with no verb",
		"action: missing or not a non-empty string")
	_refuses(_list_mutated({"actions": [{"action": "SpawnPerson"}]}),
		"a SpawnPerson that names nobody", "SpawnPerson requires 2 parameters")
	_refuses(_list_mutated({"actions": [{"action": "StartConversation",
		"action_params": ["seb_talk"]}]}),
		"a StartConversation that names no entry",
		"StartConversation requires 2 parameters")
	_refuses(_list_mutated({"actions": [{"action": "ShowText",
		"requires": {"flag": "been"}}]}),
		"an action asking one half of a condition",
		"flag and is are asked together or not at all")
	_refuses(_list_mutated({"actions": [{"action": "ShowText",
		"requires": {"visited": "yes"}}]}),
		"an action asking for a visited that is not a yes or a no",
		"visited: not a bool")

	# -- the first arrival: he comes in, and the talk opens on him
	#
	# The walk into the camp is what runs its list, so the game is started in a
	#	room next to it. The room the play opens in is arrived at like any other
	#	- Game.runJSON_NodeBuilder comes in through change_node - so the dock's
	#	own list runs as the game begins, which is what lets a module's opening
	#	room greet the player (the ship's Trinculo, in the converted module).
	var character_path = _write_character("Arrival Probe")
	session.begin_new_game(module_path, character_path)
	var game = yield(_start_game(session), "completed")
	_check(str(game.current_space.locale_name) == "dock" and
		_text_of(game) == DOCK_TEXT,
		"a game opens on the space the module starts in")
	_check(int(game.flags.get("opened", 0)) == 1,
		"and the space the play opens in runs its own arrival actions, as any other room does")
	_press(game, "Walk to the camp")
	yield(get_tree(), "idle_frame")
	_check(str(game.current_space.locale_name) == "seb_talk_e00" and
		_text_of(game) == AMBUSH,
		"walking into the camp the first time lands on the line the arrival opened")
	_check(game.talk_origin != null and str(game.talk_origin.locale_name) == "camp",
		"with the camp remembered as the room the talk was entered from")
	_check(_screen_is_history(game, AMBUSH),
		"so what is on screen is the talk, and the room's own words were read before it")
	_check(_people(game.talk_origin) == [DOG, SEB],
		"and the arrival brought him into the room, beside the one the document places")

	# -- the room walked into again: the person, the choice, and no second ambush
	_press(game, "Farewell.")
	yield(get_tree(), "idle_frame")
	_check(str(game.current_space.locale_name) == "camp" and
		_text_of(game).begins_with(CAMP_TEXT),
		"leaving the talk returns to the room, which says its own words")
	_check(_people(game.current_space) == [DOG, SEB],
		"with him standing in it, once - an arrival that brings somebody in does nothing when they are already here")
	_check(str(_labels(game)) == str(["Walk to the shore", "Walk to the gate",
			"Talk to Sebastian"]),
		"and the room offers the way on and the choice to talk to him")
	_check(_history_begins_with(game, CAMP_TEXT),
		"the room's words being what was read after the talk, in the order they happened")

	# -- the later arrival: `{visited: true}` runs, and `{visited: false}` does not
	_press(game, "Walk to the shore")
	yield(get_tree(), "idle_frame")
	_check(str(game.current_space.locale_name) == "shore" and
		int(game.flags.get("been", 0)) == 0,
		"an action guarded on the room having been seen before does not run on the first arrival")
	_check(_people(game.current_space).empty(),
		"and the person this room would bring in is already standing in another, so the arrival does nothing")
	_press(game, "Walk to the camp")
	yield(get_tree(), "idle_frame")
	_check(str(game.current_space.locale_name) == "camp" and
		_text_of(game).begins_with(CAMP_TEXT),
		"the camp walked into again is the room, the talk it opened the first time not opening again")
	_press(game, "Walk to the shore")
	yield(get_tree(), "idle_frame")
	_check(int(game.flags.get("been", 0)) == 1,
		"while the second arrival at the shore is a later one, and runs it")

	# -- a save taken after the arrival brings him back
	_press(game, "Walk to the camp")
	yield(get_tree(), "idle_frame")
	var saved = game.get_save_state("Arrival Test")
	_check(GameSave.validate(saved.doc).empty(), "a save taken in the camp validates")
	_check(GameSave.save_to(slot, saved.doc).ok, "and it writes")
	session.end_session()
	session.begin_from_save(slot)
	game = yield(_start_game(session), "completed")
	_check(str(game.current_space.locale_name) == "camp",
		"a game opened from it is in the room it was saved in")
	_check(_people(game.current_space) == [DOG, SEB],
		"with the person the arrival brought in still standing in it, the document placing him nowhere")

	# -- a choice starts a talk the way an arrival does
	_press(game, "Talk to Sebastian")
	yield(get_tree(), "idle_frame")
	_check(str(game.current_space.locale_name) == "seb_talk_e00" and
		str(game.talk_origin.locale_name) == "camp",
		"and the room's own choice opens the same talk it opened on arrival")

	_finish()


# A module written for the test: a camp that brings a person in and opens their
#	talk on the first arrival, a shore that marks a later arrival, and a gate to
#	walk through. The camp also places a dog, and the shore tries to bring the
#	same dog in, which is what a person already standing somewhere is. The gate
#	states its one action in the older singular spelling, which still reads.
func _base_doc() -> Dictionary:
	return {
		"version": "1.0",
		"module": "ArrivalTest",
		"system": "OPEND6",
		"regions": [{
			"name": "Testland",
			"description": "A region written for the arrival test.",
			"locations": [{
				"name": "The Camp",
				"spaces": [
					{"id": "dock", "start": true, "actions": [
							{"action": "SetFlag", "action_params": ["opened", "1"]},
							{"action": "ShowText", "action_params": []}],
						"text": DOCK_TEXT,
						"options": [
							{"label": "Walk to the camp", "goto": "camp"},
							{"label": "Walk to the gate", "goto": "gate"}]},
					{"id": "camp",
						"actions": [
							{"action": "ShowText", "action_params": []},
							{"action": "SpawnPerson", "action_params": [SEB, SEB]},
							{"action": "SpawnPerson", "action_params": [DOG, DOG]},
							{"action": "StartConversation",
								"action_params": ["seb_talk", "e00"],
								"requires": {"occupant": SEB, "visited": false}}],
						"text": CAMP_TEXT,
						"occupants": [{"id": DOG, "creature": DOG}],
						"options": [
							{"label": "Walk to the shore", "goto": "shore"},
							{"label": "Walk to the gate", "goto": "gate"},
							{"label": "Talk to Sebastian", "conversation": "seb_talk",
								"requires": {"occupant": SEB}}]},
					{"id": "shore",
						"actions": [
							{"action": "ShowText", "action_params": []},
							{"action": "SetFlag", "action_params": ["been", "1"],
								"requires": {"visited": true}},
							{"action": "SpawnPerson", "action_params": [DOG, DOG]}],
						"text": SHORE_TEXT,
						"options": [{"label": "Walk to the camp", "goto": "camp"}]},
					{"id": "gate", "action": "ShowText", "action_params": [],
						"text": GATE_TEXT,
						"options": [{"label": "Walk to the camp", "goto": "camp"}]},
				],
			}],
		}],
		"creatures": {"creature_definitions": [
			{"id": SEB, "name": {"default": "Sebastian"}, "conversation": "seb_talk"},
			{"id": DOG, "name": {"default": "a dog"}}]},
		"conversations": {"conversation_definitions": [{
			"id": "seb_talk",
			"entries": [
				{"id": "e00", "text": AMBUSH,
					"options": [{"label": "Farewell."}]}],
		}]},
	}


# The camp of a copy of the base document, which is where the arrival list is.
func _camp_of(doc: Dictionary) -> Dictionary:
	for space in doc["regions"][0]["locations"][0]["spaces"]:
		if str(space.get("id", "")) == "camp":
			return space
	return {}


# A copy of the base document with the camp's arrival list replaced.
func _list_mutated(replacement: Dictionary) -> Dictionary:
	var doc = JSON.parse(JSON.print(_base_doc())).result
	var camp = _camp_of(doc)
	for key in replacement:
		camp[key] = replacement[key]
	return doc


# The base document with the camp stating its actions both ways at once.
func _both_spellings() -> Dictionary:
	var doc = _base_doc()
	var camp = _camp_of(doc)
	camp["action"] = "ShowText"
	camp["action_params"] = []
	return doc


# Whether the reader refuses a document with the message the rule is stated in.
func _refuses(doc: Dictionary, what: String, message: String) -> void:
	var errors = ModuleDocument.validate(doc)
	if errors.empty():
		_check(false, "%s is refused (%s)" % [what, message])
		return
	_check(PoolStringArray(errors).join("; ").find(message) >= 0,
		"%s is refused: %s" % [what, message])


# Start a game the way a screen does: the session holds the pending choices and
#	the Game scene the singleton points at reads them in _ready().
func _start_game(session):
	var game = Game_Scene.instance()
	get_tree().root.add_child(game)
	yield(get_tree(), "idle_frame")
	session.gameCurrent_scene = game
	return game


# Press an option by its label, as the button's own button_up handler does.
func _press(game, label: String) -> void:
	for option in game.options_container.get_children():
		if str(option.words()) == label:
			option.emit_signal("option_pressed", option.destinationLabel)
			return
	print("      (there is no option '%s' on this screen: %s)" % [label, str(_labels(game))])


func _labels(game) -> Array:
	var labels = []
	for option in game.options_container.get_children():
		labels.append(str(option.words()))
	return labels


func _text_of(game) -> String:
	return str(game.current_text.get_child(0).text)


# The ids of the people a space holds, sorted, so two sets of them can be
#	compared however the document and the arrivals happened to order them.
func _people(space) -> Array:
	var ids = []
	if space == null or typeof(space.occupants) != TYPE_ARRAY:
		return ids
	for person in space.occupants:
		if typeof(person) == TYPE_DICTIONARY:
			ids.append(str(person.get("id", "")))
	ids.sort()
	return ids


# Whether the words are the last thing the History singleton was given, which is
#	where the text of every screen this play has shown is kept.
func _screen_is_history(game, words: String) -> bool:
	var history = get_node("/root/History").historyScreensSingleton.output_history_array
	if history.empty():
		return false
	return str(history[history.size() - 1].text) == words


# Whether what History was last given starts with these words. A room's screen
#	is its own words and then who is in it, so the room's words are what it
#	begins with rather than all of it.
func _history_begins_with(game, words: String) -> bool:
	var history = get_node("/root/History").historyScreensSingleton.output_history_array
	if history.empty():
		return false
	return str(history[history.size() - 1].text).begins_with(words)


# A module written for the test, and the path it was written to.
func _write_module() -> String:
	Directory.new().make_dir_recursive(DIR)
	var file = File.new()
	file.open(MODULE_PATH, File.WRITE)
	file.store_string(JSON.print(_base_doc(), "  "))
	file.close()
	return MODULE_PATH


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


func _finish() -> void:
	if failures == 0:
		print("all checks passed")
	else:
		print("%d check(s) failed" % failures)
