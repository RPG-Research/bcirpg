#EXAMINE TEST:
#	Headless test for asking a thing in a space to do something (#128's verbs):
#	a thing the module wrote an answer for that the room's own text does not say
#	is offered as an option, and pressing it shows that answer on a screen of its
#	own with a way back to the room.
#	Driven by playing the game against a module written for the test, because the
#	option is built from what a space states and the module is what states it.
#	What it checks:
#	  * a room whose things carry descriptions offers one option per thing with
#	    words of its own, after the space's own options, named the way the room
#	    names them, and offering nothing for a thing the module wrote nothing
#	    about - or for two things placed from one definition
#	  * a thing with one verb is offered as that verb and the thing - "Examine a
#	    chest" - which shows exactly the module's description, with the room's own
#	    text replaced rather than added to, and Back as the only option
#	  * a thing with several verbs is offered as itself, and the page that opens
#	    says what the module wrote about it and lists the rest by verb alone -
#	    looking at the thing being what that page *is*, not one of the verbs on it
#	  * asking it to do one of them answers with the words the module wrote for
#	    that use, the name it left in them filled from the definition
#	  * a use the module wrote no words for at all is offered the same way, a
#	    verb being what a thing is asked to do rather than something it says, and
#	    answered with the game's own words instead - which is what every verb of
#	    a converted module gets, its verbs being the original's own boxes
#	  * opening a container that holds something shows what is inside it, in the
#	    line a room builds for what it holds, with each thing inside offered by
#	    its own replies and looked at where it lies: what is inside a chest is a
#	    list a player acts on rather than a paragraph to read (#126). A container
#	    holding nothing is answered as any other wordless verb is, and the way
#	    back leaves the container altogether, as it leaves any thing
#	  * none of those screens is a place: no space is marked by one and no save is
#	    written for it
#	  * Back leaves the thing altogether and puts the room back, however deep
#	    inside the thing the play went, which is the arrival it always was
#	  * a space whose things have nothing to say grows no such option at all
#	Documentation/ScriptsAndState.md §4 q9 is the decision this implements.
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/examine_test.tscn
#	Exits non-zero on failure.

extends Node

const Game_Scene = preload("res://gamePlay/Game.tscn")
const GameSave = preload("res://gamePlay/GameSave.gd")
const ModuleDocument = preload("res://gamePlay/ModuleDocument.gd")
const CharacterDocument = preload("res://gamePlay/CharacterDocument.gd")
const CharacterTemplate = preload("res://globalScripts/playerCharacterTemplate.gd")

const DIR = "user://examine_test"
const MODULE_PATH = DIR + "/Examine_Test.json"

# The words the module writes about the chest, and the room's own line beside
# them: the option is offered for the first and not for the second.
const CHEST_WORDS = "You examine the chest and notice that it is locked with a golden lock that looks like a heart."
const HALL_TEXT = "You are in a hall with a chest in it."
const HALL_SAID = HALL_TEXT + "\nYou can see: a chest, a plain box and a chest."
const SIDE_TEXT = "A side room, with nothing worth a second look."
const STORE_TEXT = "A store room, mostly empty."
const STORE_SAID = STORE_TEXT + "\nYou can see: a sea chest."
# A thing with two verbs: what the module wrote about it, and what it answers
# when it is asked to do the other one. The use's words name the thing through
# {Name}, which is the definition's own name put in where the module left it.
const SEA_CHEST_WORDS = "The lid is heavier than it looks, and the lock has been broken off."
const SEA_CHEST_SEARCHED = "You rummage through a sea chest, past the rigging and the salt-crusted rope."

# A thing with one verb and no words behind it, which is what a converted module
# carries: the original's boxes rather than the author's prose. The option is
# built and the screen is shown, and what the screen says is the game's own
# answer for a use the module has no words to answer with (Game.NOTHING_YET).
const CELLAR_TEXT = "A cellar, under the floor of the store."
const CELLAR_SAID = CELLAR_TEXT + "\nYou can see: a hatchway."
const HATCHWAY_OPENED = "You open a hatchway. Nothing happens."

# A room of holders, under the cellar's floor: one holding two things, one
# holding nothing, and one the module wrote words for the opening of. Opening a
# container shows what is inside it - the line a room builds for what it holds,
# one holder in - and offers each of those things by its own replies, so the
# seal in the strongbox is looked at where it lies and the key, the module
# having written nothing about it, stays prose in the line above (Game.show_contents).
const ATTIC_TEXT = "An attic under the roof, with what nobody has taken away."
const ATTIC_SAID = ATTIC_TEXT + "\nYou can see: a strongbox, some jars and a crate."
const STRONGBOX_OPENED = "You open a strongbox."
const STRONGBOX_SAID = STRONGBOX_OPENED + "\nYou can see: a wax seal and a bronze key."
const SEAL_WORDS = "The seal is stamped with a bird in flight, and the wax has set hard."
const JARS_OPENED = "You open some jars. Nothing happens."
const CRATE_WORDS = "You ease the lid off the crate and look inside."
const CRATE_SAID = CRATE_WORDS + "\nYou can see: a folded chart and a tinderbox."
# A container inside a container: opened from a room, found two holders in, and
# opened the way the one holding it was.
const TINDERBOX_OPENED = "You open a tinderbox."
const TINDERBOX_SAID = TINDERBOX_OPENED + "\nYou can see: a flint."

var failures = 0


func _ready() -> void:
	yield(get_tree(), "idle_frame")
	yield(_run(), "completed")
	get_tree().quit(failures)


func _run() -> void:
	print("--- examine test ---")
	var session = get_node("/root/GameCurrent")
	var autosave = GameSave.autosave_path()
	_remove(autosave)

	var module_path = _write_module()
	var read = ModuleDocument.load_path(module_path)
	_check(read.ok, "the module written for the test reads, and validates")
	if not read.ok:
		print("      (" + PoolStringArray(read.errors).join("; ") + ")")
		return

	var character_path = _write_character("Examine Probe")
	session.begin_new_game(module_path, character_path)
	var game = yield(_start_game(session), "completed")

	#The room as the module states it: its own option first, then the thing it
	#	wrote words about. The plain box has a name but nothing behind it, and the
	#	second chest is placed from the same definition as the first, so neither
	#	earns an option of its own.
	_check(_text_of(game) == HALL_SAID, "the room says what the module wrote and what it holds")
	_check(str(_labels(game)) == str(["Go into the side room", "Examine a chest"]),
		"with the thing the module wrote about offered after the space's own options")
	_check(str(_destinations(game)) == str(["side", "VERB:chest:examine"]),
		"and the option carrying the definition it was placed from and the verb, not a space")

	#Looking at it: the words take the place of the room's text, and the way back
	#	is the only thing left to press.
	var places_before = game.place_states().size()
	_remove(autosave)
	_press(game, 1)
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == CHEST_WORDS,
		"looking at the chest shows exactly the description the module wrote for it")
	_check(str(_labels(game)) == str(["Back"]),
		"and the screen's only option is the way back to the room")
	_check(_screen_is_history(game, CHEST_WORDS),
		"the words a player read are in the history, as any screen's text is")

	#The screen is not a place: the play-through has been nowhere new, and nothing
	#	was written to the game's own save for it.
	_check(game.current_space != null and str(game.current_space.locale_name) == "hub",
		"looking at a thing in a room leaves the game in that room")
	_check(game.current_space.visited and game.place_states().size() == places_before,
		"and marks no place, since a screen is not somewhere the play has been")
	_check(not File.new().file_exists(autosave),
		"and writes no save of its own")

	#The way back is the room again: the same words, the same options, and the
	#	arrival it always was - which is the save being written at that point, as
	#	arriving at any space writes it.
	_press(game, 0)
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == HALL_SAID, "Back puts the room's own text back")
	_check(str(_labels(game)) == str(["Go into the side room", "Examine a chest"]),
		"and the room's own options, with the thing offered once more")
	_check(File.new().file_exists(autosave),
		"the way back being an arrival at the room, which is where the game saves")

	#A room whose one thing has nothing to say about it: nothing to offer, which is
	#	every space of a module that writes no descriptions at all.
	_press(game, 0)
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == SIDE_TEXT + "\nYou can see: a plain box.",
		"a room whose thing the module wrote nothing about says what it holds")
	_check(str(_labels(game)) == str(["Go into the store"]),
		"and offers nothing to look at, having no words to show")

	#A thing with more than one verb: the room cannot offer it as either of them,
	#	so it is offered as itself and its own page lists the rest.
	_press(game, 0)
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == STORE_SAID, "a room holding such a thing says what it holds")
	_check(str(_labels(game)) == str(["Go down into the cellar", "a sea chest"]),
		"and offers the thing itself rather than one of the things it can be asked to do")
	_check(str(_destinations(game)) == str(["cellar", "THING:seachest"]),
		"the option carrying the definition the page is about, after the space's own")

	#Its own page: what the module wrote about it, then what else it can be asked
	#	to do by the verb alone. Looking at the thing is what the page *is*, so
	#	Examine is not one of them, and the way back is last.
	places_before = game.place_states().size()
	_remove(autosave)
	_press(game, 1)
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == SEA_CHEST_WORDS, "the thing's page says what the module wrote about it")
	_check(str(_labels(game)) == str(["Search", "Back"]),
		"and lists its other verbs by their own name, with the way back at the end")
	_check(game.current_space != null and str(game.current_space.locale_name) == "store" and
		game.place_states().size() == places_before,
		"and marks no place, a thing's page not being somewhere the play has been")
	_check(not File.new().file_exists(autosave), "and writes no save of its own either")

	#Asking it to search: the words the module wrote for that use, with the name
	#	it left in them filled from the definition.
	_press(game, 0)
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == SEA_CHEST_SEARCHED,
		"asking the thing to do one of them answers with the words the module wrote for it")
	_check(str(_labels(game)) == str(["Back"]), "and the answer is left by the way back, as a description is")

	#The way back leaves the thing altogether: the page was how the play got into
	#	it, and the room is what a player returns to from anywhere inside it.
	_press(game, 0)
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == STORE_SAID and str(_labels(game)) == str(["Go down into the cellar", "a sea chest"]),
		"and the way back from inside the thing is the room, however deep the play went")
	_check(File.new().file_exists(autosave),
		"that being an arrival at the room, which is where the game saves")

	#A thing whose only reply is a verb the module wrote no words for, which is
	#	what a converted module carries: the verbs the original offered on a thing
	#	and no prose at all (nwn_to_module.py, _verbs_the_source_offers). The verb
	#	is one of the thing's own nevertheless - a thing is offered by what the
	#	module states and not by what it says - so the room offers it as the one
	#	thing it can be asked to do, and the screen answers with the game's own
	#	words for a use the module left empty (Game.NOTHING_YET, #128).
	_press(game, 0)
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == CELLAR_SAID,
		"a room holding a thing the module wrote a verb for and no words says what it holds")
	_check(str(_labels(game)) == str(["Go up into the attic", "Open a hatchway"]),
		"and offers it as the one thing it can be asked to do, though the module wrote no words for it")
	_check(str(_destinations(game)) == str(["attic", "VERB:hatchway:open"]),
		"the option carrying the definition and the verb the module states")

	_press(game, 1)
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == HATCHWAY_OPENED,
		"and asking it says what came of the verb and the thing, there being no words of the module's to say")
	_check(str(_labels(game)) == str(["Back"]), "with the way back, as every screen of a thing's is")

	# A container holding something: opening it shows what is inside, and the
	#	line is the one a room builds for what it holds - a holder is a space one
	#	noun over, and what is inside a chest is a list a player acts on rather
	#	than a paragraph to read (#126).
	_press(game, 0)
	yield(get_tree(), "idle_frame")
	_press(game, 0)
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == ATTIC_SAID, "a room holding containers says what it holds")
	_check(str(_labels(game)) == str(["Go back down into the cellar", "Open a strongbox",
		"Open some jars", "Open a crate"]),
		"and offers each of them by the verb the module states for it")

	places_before = game.place_states().size()
	_remove(autosave)
	_press(game, 1)
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == STRONGBOX_SAID,
		"opening a container holding something says so and shows what is inside it, in the line a room builds for what it holds")
	_check(str(_labels(game)) == str(["Examine a wax seal", "Back"]),
		"offering each thing inside by its own replies, and the way back - the key, the module having written nothing about it, staying prose in the line above")
	_check(str(_destinations(game)) == str(["VERB:seal:examine", "BACK:"]),
		"the option carrying the definition of the thing inside, as the room's own options do")

	#The screen is not a place either: the container is something the play opened
	#	where it was standing, and no more an arrival than looking at it was.
	_check(game.current_space != null and str(game.current_space.locale_name) == "attic" and
		game.place_states().size() == places_before,
		"and the screen inside a container marks no place, as no screen of a thing's does")
	_check(not File.new().file_exists(autosave), "and writes no save of its own either")

	#A thing inside it is looked at where it lies - the replies are the
	#	definition's whoever holds it - and the way back leaves the container
	#	altogether, as it leaves any thing.
	_press(game, 0)
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == SEAL_WORDS,
		"a thing inside a container is looked at there, with the module's own words for it")
	_check(str(_labels(game)) == str(["Back"]), "and the way back is its only option, as at any thing")
	_press(game, 0)
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == ATTIC_SAID and str(_labels(game)[1]) == "Open a strongbox",
		"the way back from a thing inside a container being the room, however deep the play went")

	#A container holding nothing is answered like any other verb with no words of
	#	the module's: the game says what came of it, which is nothing.
	_press(game, 2)
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == JARS_OPENED,
		"opening a container that holds nothing is answered with the game's own line, as every wordless verb is")
	_check(str(_labels(game)) == str(["Back"]), "with the way back and nothing to show")

	#A container whose opening the module wrote words for: the words answer, and
	#	what is inside is built onto them, as a room's own prose carries the line
	#	about what it holds. A container inside one is offered there like any
	#	other thing, and opening it is the same screen again - the option names
	#	the definition it was placed from, and the game finds it wherever it lies.
	_press(game, 0)
	yield(get_tree(), "idle_frame")
	_press(game, 3)
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == CRATE_SAID,
		"opening a container the module wrote words for says the module's words, with what is inside built below them")
	_check(str(_labels(game)) == str(["Open a tinderbox", "Back"]),
		"and the chart inside is prose, the module having written nothing about it, while a container inside is offered like any thing")

	_press(game, 0)
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == TINDERBOX_SAID,
		"opening a container inside one shows what it holds, the game finding it two holders in")
	_check(str(_labels(game)) == str(["Back"]), "with the way back and nothing to show")
	_press(game, 0)
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == ATTIC_SAID and str(_labels(game)[1]) == "Open a strongbox",
		"and the way back from it is the room as well, however deep inside a thing the play went")

	session.end_session()
	_remove(autosave)
	_remove(character_path)
	_remove(module_path)
	yield(get_tree(), "idle_frame")


# Start a game the way a screen does: the session holds the pending choices and
#	the Game scene the singleton points at reads them in _ready().
func _start_game(session):
	var game = Game_Scene.instance()
	get_tree().root.add_child(game)
	yield(get_tree(), "idle_frame")
	session.gameCurrent_scene = game
	return game


# Press one of the room's options, as the button's own button_up handler does.
func _press(game, index: int) -> void:
	var option = game.options_container.get_child(index)
	option.emit_signal("option_pressed", option.destinationLabel)


func _text_of(game) -> String:
	return str(game.current_text.get_child(0).text)


func _labels(game) -> Array:
	var labels = []
	for option in game.options_container.get_children():
		labels.append(str(option.words()))
	return labels


func _destinations(game) -> Array:
	var destinations = []
	for option in game.options_container.get_children():
		destinations.append(str(option.destinationLabel))
	return destinations


# Whether the words are the last thing the History singleton was given, which is
#	where the text of every screen this play has shown is kept.
func _screen_is_history(game, words: String) -> bool:
	var history = get_node("/root/History").historyScreensSingleton.output_history_array
	if history.empty():
		return false
	return str(history[history.size() - 1].text) == words


# A module written for the test: a room holding a thing the module wrote about,
#	a second room holding one it did not, and a third holding one it wrote two
#	answers about - the description looked at, and one use beside it. A fourth
#	holds a wordless verb with nothing behind it, and the last holds three
#	containers: one with two things inside, one with nothing, and one whose
#	opening the module wrote words for.
func _write_module() -> String:
	Directory.new().make_dir_recursive(DIR)
	var doc = {
		"version": "1.0",
		"module": "ExamineTest",
		"system": "OPEND6",
		"regions": [{
			"name": "Testland",
			"description": "A region written for the examine test.",
			"locations": [{
				"name": "The Hall",
				"spaces": [
					{"id": "hub", "action": "ShowText", "action_params": [], "start": true,
						"text": HALL_TEXT,
						"options": [{"label": "Go into the side room", "goto": "side"}],
						"provisions": [{"id": "chest"}, {"id": "plainbox"}, {"id": "chest"}]},
					{"id": "side", "action": "ShowText", "action_params": [],
						"text": SIDE_TEXT,
						"options": [{"label": "Go into the store", "goto": "store"}],
						"provisions": [{"id": "plainbox"}]},
					{"id": "store", "action": "ShowText", "action_params": [],
						"text": STORE_TEXT,
						"options": [{"label": "Go down into the cellar", "goto": "cellar"}],
						"provisions": [{"id": "seachest"}]},
					{"id": "cellar", "action": "ShowText", "action_params": [],
						"text": CELLAR_TEXT,
						"options": [{"label": "Go up into the attic", "goto": "attic"}],
						"provisions": [{"id": "hatchway"}]},
					{"id": "attic", "action": "ShowText", "action_params": [],
						"text": ATTIC_TEXT,
						"options": [{"label": "Go back down into the cellar", "goto": "cellar"}],
						"provisions": [
							{"id": "strongbox", "contents": [{"id": "seal"}, {"id": "key"}]},
							{"id": "jar"},
							{"id": "crate", "contents": [{"id": "chart"},
								{"id": "tinderbox", "contents": [{"id": "flint"}]}]}]},
				],
			}],
		}],
		"items": {"item_definitions": [
			{"id": "chest", "name": {"default": "a chest"},
				"description": {"default": CHEST_WORDS}},
			{"id": "plainbox", "name": {"default": "a plain box"}},
			{"id": "seachest", "name": {"default": "a sea chest"},
				"description": {"default": SEA_CHEST_WORDS},
				"uses": [{"id": "search", "description": {"success": {"default":
					"You rummage through {Name}, past the rigging and the salt-crusted rope."}}}]},
			{"id": "hatchway", "name": {"default": "a hatchway"},
				"uses": [{"id": "open"}]},
			{"id": "strongbox", "name": {"default": "a strongbox"},
				"uses": [{"id": "open"}]},
			{"id": "jar", "name": {"default": "some jars"},
				"uses": [{"id": "open"}]},
			{"id": "crate", "name": {"default": "a crate"},
				"uses": [{"id": "open", "description": {"success": {"default": CRATE_WORDS}}}]},
			{"id": "seal", "name": {"default": "a wax seal"},
				"description": {"default": SEAL_WORDS}},
			{"id": "key", "name": {"default": "a bronze key"}},
			{"id": "chart", "name": {"default": "a folded chart"}},
			{"id": "tinderbox", "name": {"default": "a tinderbox"},
				"uses": [{"id": "open"}]},
			{"id": "flint", "name": {"default": "a flint"}},
		]},
	}
	var file = File.new()
	file.open(MODULE_PATH, File.WRITE)
	file.store_string(JSON.print(doc, "  "))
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
