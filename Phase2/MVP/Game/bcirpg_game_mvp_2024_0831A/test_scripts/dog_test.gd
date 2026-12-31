#DOG TEST:
#	Headless test of the dog in the converted module, played the way a player
#	plays it: what a conversation's own scripts come to when the talk is had.
#	The source's scripts are not in the document (a module holds no scripts), so
#	what they said is written into it and the game reads it there
#	(nwn_to_module.py, CONVERSATION_SCRIPTS; Documentation/ScriptsAndState.md
#	pieces 3 and 4): the talk's opening space sets WeMet, the space a talk can
#	only end in moves the dog out of the module, and an option asks for both the
#	person and the flag before it is offered.
#	What it checks, walking the shipped module as far as the scrub:
#	  * a room's own options are offered when the person they are about is
#	    standing there, and the ways on are what the player walks
#	  * nothing is marked before the dog is met, and the room the dog is in says
#	    it is there, in the game's own line rather than in the room's words
#	  * the talk opens with the line the source's starting list gives a
#	    play-through that has not met it, and opening the talk marks it
#	  * a save taken in the talk carries the mark and no move: the mark and the
#	    move are separate blocks, and what the save says is what happened so far
#	  * the branch the player picks ends with the dog out of the module: the room
#	    stops saying anybody is here and keeps its words about the place, the
#	    option is gone rather than answered, and the move is what the save carries
#	  * a game opened from that save has the dog gone still, because the module
#	    document is initial state and the save's moves are replayed onto it - the
#	    half a fresh read of the document could not have
#	  * and a game opened from the save taken mid-talk has the dog here still,
#	    with the mark it had: a branch the player did not pick finds it there, and
#	    the source's own end script takes it away when it is picked
#	  * the branch that kills it records a death rather than a move - the source's
#	    EffectDeath, written into the document as KillPerson - and a save and a
#	    game opened from that save have the animal dead still: the room's own words
#	    are the same either way, so the record is what tells the two departures
#	    apart, and it is replayed as a death rather than as a walk
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/dog_test.tscn
#	Exits non-zero on failure.

extends Node

const Game_Scene = preload("res://gamePlay/Game.tscn")
const GameSave = preload("res://gamePlay/GameSave.gd")
const ModuleLocations = preload("res://gamePlay/ModuleLocations.gd")
const CharacterDocument = preload("res://gamePlay/CharacterDocument.gd")
const CharacterTemplate = preload("res://globalScripts/playerCharacterTemplate.gd")

const MODULE_PATH = ModuleLocations.SHIPPED_DIR + "/Module_Demo_004_Tempestia.json"

# The dog, and the lines the source wrote for the two states of the talk.
const DOG = "p1_F7_injured_animal"
const WHINES = "*whines*"
const BARK = "*Bark*"
const ROPES = "This canine seems to be caught in some rope hindering its movement."
# The author's own brackets, which the module carries as written and the game
#	shows as written: the labels are the source's, not this game's.
const HELP = "[[Help the animal !!]]"
const LEAVE = "[[Leave the animal alone]]"
const KILL = "[[Kill the animal]]"
const RELEASED = "You feel bad for the creature and release it from the ropes. After resting for a bit, it gets back up and trots off into the rocks."
# The branch that kills it. The source's script there was EffectDeath() on the
#	dog, and the converter wrote the document's own death in its place
#	(nwn_to_module.py, CONVERSATION_SCRIPTS "kills"). The room's words are the
#	same either way - the animal was never the room's prose - so what tells a
#	dead dog from one that trotted off is the departure record and nothing a
#	player reads.
const KILLED = "You kill the animal for reasons best known to yourself."
# Who is in the scrub, as the game says it: the dog is the only one there with
#	anything to say, and after the talk the room says nothing about anybody at
#	all - the line for a space holding nobody is no line, so the middle of the
#	text is HERE before the talk and simply absent from it after.
const HERE = "Here: Dog."
# The scrub's words about the place itself, which do not change while the
#	play-through is in it: the room's own line about the ground, the line the
#	game builds for the things the module placed there, and the ways on, which
#	the module always has the last word on. The words about the animal are other
#	people's - the dog's, in the talk (ROPES), and the tracks' (the converter's
#	line for using them, WORDS) - so the room's prose never claims the animal and
#	nothing has to be taken out of it when the dog goes: the two states of the
#	room are these lines with a different middle one, which is what _scrub_text
#	puts together. The whole of the text is checked rather than a word of it,
#	because a description that names somebody need not say their name: the line
#	that stood here, "an animal is caught in rope here, whining", was the room's
#	own words and outlived the dog.
const SCRUB_PLACE = "You are in the scrub.\nTracks cross the scrub."
const SCRUB_HOLDS = "You can see: an orange tree, tracks, tracks, tracks and a stone door."
const SCRUB_WAYS = "\nWays on: Caliban's ground and the beach."

var failures = 0


# The whole text of the scrub with the line for who is here spliced in where the
#	game puts it: the room's own words about the place, that line, the line the
#	game builds for the things the module placed there, and the ways on. An
#	empty `who` is a room holding nobody, for which the composer builds no line
#	at all, so nothing is spliced in.
func _scrub_text(who: String) -> String:
	return SCRUB_PLACE + "\n" + (who + "\n" if not who.empty() else "") + \
		SCRUB_HOLDS + SCRUB_WAYS


func _ready() -> void:
	yield(get_tree(), "idle_frame")
	yield(_run(), "completed")
	get_tree().quit(failures)


func _run() -> void:
	print("--- dog test ---")
	var session = get_node("/root/GameCurrent")
	var autosave = GameSave.autosave_path()
	var slot = GameSave.save_file_path(GameSave.DEFAULT_DIR, "Dog Test")
	var met_slot = GameSave.save_file_path(GameSave.DEFAULT_DIR, "Dog Met Test")
	var killed_slot = GameSave.save_file_path(GameSave.DEFAULT_DIR, "Dog Killed Test")
	_remove(autosave)
	_remove(slot)
	_remove(met_slot)
	_remove(killed_slot)

	var character_path = _write_character("Dog Probe")
	session.begin_new_game(MODULE_PATH, character_path)
	var game = yield(_start_game(session), "completed")

	# -- the walk to the scrub: the people the ship holds are offered, and the
	#	ways on are what takes the player away from it
	_check(str(game.current_space.locale_name) == "The_ship_hub",
		"a new game opens on the space the module marks as its start")
	_check(str(_labels(game)) == str(["Talk to Trinculo", "Talk to Sebastian",
			"Talk to Stephano", "Take the door to the beach", "Unplaced conversations"]),
		"and offers a talk for each person standing there, the way on, and the module's own catch-all")
	_check(game.flags.empty(), "with nothing marked: the play-through has just begun")

	_press(game, "Take the door to the beach")
	yield(get_tree(), "idle_frame")
	_check(str(game.current_space.locale_name) == "The_beach_hub",
		"the way on takes the player to the beach")
	_press(game, "Go north to the scrub")
	yield(get_tree(), "idle_frame")
	_check(str(game.current_space.locale_name) == "The_scrub_hub",
		"and on again to the scrub, where the tracks lead")

	# -- the talk on offer: the dog is here and nothing is marked, so the line
	#	the source gives a play-through that has not met it is the one offered
	_check(_text_of(game) == _scrub_text(HERE),
		"the scrub says the dog is here, built from the record the module places it with, and nothing of its own about the animal")
	var offered = _options_labelled(game, "Talk to Dog")
	_check(offered.size() == 1,
		"and exactly one of the two 'Talk to Dog' options the document carries is offered")
	_check(offered.size() == 1 and str(offered[0].destinationLabel) == "p1_f7_inj_dog_e00",
		"the one the source's starting list gives first for a marking of nothing, which is the state an unset flag reads as")

	# -- meeting it: the talk's own script marks the play-through
	_press(game, "Talk to Dog")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == WHINES, "the talk opens with the line the source wrote for it")
	_check(game.flags.size() == 1 and int(game.flags.get("WeMet", -1)) == 1,
		"and opening it marks what the play-through has met, as the source's own script did")

	# A save taken here: the mark is in it and no move is, because nothing has
	#	moved yet. The two are separate blocks, which is what makes this the half
	#	of the state that a read of the document alone could not restore.
	var met = game.get_save_state("Dog Met Test")
	_check(GameSave.save_to(met_slot, met.doc).ok, "a save taken with the dog met writes")
	_check(str(met.doc.get("flags", {})) == str({"WeMet": 1}) and met.doc.get("moves", []).empty(),
		"carrying the mark and no move, the dog being where the document put it still")

	# -- the branch: help the animal, which the module says releases it
	_press(game, ROPES)
	yield(get_tree(), "idle_frame")
	_check(str(game.current_space.locale_name) == "p1_f7_inj_dog_e01",
		"the talk goes on to what the author wrote next")
	_press(game, HELP)
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == RELEASED, "and the branch the player picked says what came of helping it")

	# The end script the conversation carries, read where the game reads it: the
	#	dog is out of the module, which is the source's EscapeArea - off to a
	#	waypoint and gone - said in the only way a document can say it.
	_check(not game.people_moved.empty() and \
			str(game.people_moved[0].get("person", "")) == DOG and \
			game.people_moved[0].get("to", []).empty(),
		"the line the talk ended on took the dog out of the module")
	_press(game, "[Continue]")
	yield(get_tree(), "idle_frame")
	_check(str(game.current_space.locale_name) == "The_scrub_hub",
		"and the talk leaves the player back in the room they were in")
	_check(_text_of(game) == _scrub_text(""),
		"which now says nothing about anybody, with the very same words about the place: the animal was never the room's prose, so the scrub is true the moment the dog has gone")
	_check(_options_labelled(game, "Talk to Dog").empty(),
		"and it is not offered a talk with somebody who is not there")

	# -- the save after the talk: what the play-through did, and what a game
	#	opened from it has to put back onto an untouched read of the document
	var released = game.get_save_state("Dog Test")
	_check(GameSave.save_to(slot, released.doc).ok, "a save taken after the talk writes")
	_check(str(released.doc.get("flags", {})) == str({"WeMet": 1}) and \
			str(released.doc.get("moves", [])) == str([{"person": DOG, "to": []}]),
		"carrying the mark and the move, in the order they happened")

	session.end_session()
	session.begin_from_save(slot)
	game = yield(_start_game(session), "completed")
	_check(str(game.current_space.locale_name) == "The_scrub_hub",
		"a game opened from that save is back in the scrub")
	_check(int(game.flags.get("WeMet", -1)) == 1, "with the mark it was saved with")
	_check(_text_of(game) == _scrub_text("") and _options_labelled(game, "Talk to Dog").empty(),
		"and the dog gone: the move was replayed onto a document that places it, which is the half a fresh read could not have")

	# -- the other half: a save taken in the talk, before anything moved, opens
	#	with the dog here still. The branch the player then picks finds it here,
	#	and the source's own end script takes it away - which is what the two
	#	options on the room were for, and why a play-through that has met the dog
	#	and not yet lost it is a state the document can be in.
	session.end_session()
	session.begin_from_save(met_slot)
	game = yield(_start_game(session), "completed")
	_check(str(game.current_space.locale_name) == "p1_f7_inj_dog_e00" and \
			int(game.flags.get("WeMet", -1)) == 1,
		"a game opened from the save taken in the talk is where it was, with the dog met")
	_check(game.people_moved.empty(), "and nothing moved, the save having been taken before it did")
	_press(game, ROPES)
	yield(get_tree(), "idle_frame")
	_press(game, LEAVE)
	yield(get_tree(), "idle_frame")
	_press(game, "[Continue]")
	yield(get_tree(), "idle_frame")
	_check(str(game.current_space.locale_name) == "The_scrub_hub" and \
			_text_of(game) == _scrub_text(""),
		"the branch the player did not pick first finds the dog here and takes it away all the same")

	# -- and the branch that kills it. The same save again, so the dog is here to
	#	be killed; what comes of it is a departure record that says how, since the
	#	conversation's own end script would have walked the animal off from this
	#	branch too - the room cannot tell the two apart, so the save has to.
	session.end_session()
	session.begin_from_save(met_slot)
	game = yield(_start_game(session), "completed")
	_press(game, ROPES)
	yield(get_tree(), "idle_frame")
	_press(game, KILL)
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == KILLED,
		"the kill branch says what came of killing it, in the source's own words")
	_check(not game.people_moved.empty() and \
			str(game.people_moved[0].get("person", "")) == DOG and \
			bool(game.people_moved[0].get("dead", false)),
		"and the line it ended on recorded the animal dead rather than moved, which is what the source's EffectDeath was")
	_press(game, "[Continue]")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == _scrub_text("") and _options_labelled(game, "Talk to Dog").empty(),
		"the room then says nothing about anybody, with the same words about the place as for the animal that trotted off")

	var killed = game.get_save_state("Dog Killed Test")
	_check(GameSave.save_to(killed_slot, killed.doc).ok, "a save taken after the kill writes")
	_check(str(killed.doc.get("moves", [])) == \
			str([{"person": DOG, "to": [], "dead": true}]),
		"carrying the death, which is the record of how the animal went")
	session.end_session()
	session.begin_from_save(killed_slot)
	game = yield(_start_game(session), "completed")
	_check(str(game.current_space.locale_name) == "The_scrub_hub" and \
			game.people_moved.size() == 1 and bool(game.people_moved[0].get("dead", false)) and \
			_options_labelled(game, "Talk to Dog").empty(),
		"and a game opened from it has the animal dead still: the death was replayed as a death and not as a walk")

	session.end_session()
	_remove(autosave)
	_remove(slot)
	_remove(met_slot)
	_remove(killed_slot)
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


# Press an option by its label, as the button's own button_up handler does.
#	By label rather than by row, because which row an option is in depends on
#	what else the space offers, and the labels are what a player reads.
func _press(game, label: String) -> void:
	for option in game.options_container.get_children():
		if str(option.words()) == label:
			option.emit_signal("option_pressed", option.destinationLabel)
			return
	print("      (there is no option '%s' on this screen: %s)" % [label, str(_labels(game))])


# The buttons for one label, as the objects themselves: a space may offer the
#	same words twice, and the player is offered one of them.
func _options_labelled(game, label: String) -> Array:
	var out = []
	for option in game.options_container.get_children():
		if str(option.words()) == label:
			out.append(option)
	return out


func _labels(game) -> Array:
	var labels = []
	for option in game.options_container.get_children():
		labels.append(str(option.words()))
	return labels


func _text_of(game) -> String:
	return str(game.current_text.get_child(0).text)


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
