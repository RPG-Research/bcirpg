#CONVERSATION TEST:
#	Headless test for a conversation as a record of the module document
#	(ModuleSchemas.md §3): what the game's reader makes of it, and how a talk is
#	played once the loader has expanded its entries into the room that offers it.
#	What it checks:
#	  * a document holding a conversation reads and validates, and the section is
#	    read by resref (ModuleDocument.conversation_definitions)
#	  * the loader puts a location's own spaces first and each entry of every
#	    conversation it offers after them, tagged with the conversation and with
#	    the space that offers it (Locale.conversation, Locale.talk_home)
#	  * a reply naming an entry leads to it, a reply naming none ends the talk
#	    (ModuleDocument.LEAVE_TALK_TOKEN), and a space's choice that names no
#	    entry opens the definition's first
#	  * a talk is played as the spaces it is: entering one remembers the space it
#	    was entered from (Game.talk_origin), and the reply that ends it returns
#	    the player there and forgets it
#	  * a save taken inside a talk records where it was entered from
#	    (place.talk), validates, and a game opened from it continues the talk and
#	    leaves it into the same room
#	  * and a save whose talk is not recorded - one written before the game kept
#	    it - leaves the talk to the space that offers it, which the loader put on
#	    every entry, rather than trapping the play in the talk
#	  * and the reader refuses every malformed conversation: an entry whose played
#	    name a space or another conversation's entry already has, a reply leading
#	    nowhere in its own conversation, a choice leading into what the module does
#	    not hold, and a conversation with nothing to open on
#	  * an entry's id is the conversation's own (`e00`), and the name the game plays
#	    it under - what a space of the module is called, what a save records and
#	    what a reply leads to - is the resref and that id together
#	    (ModuleDocument.entry_space_name)
#	  * a conversation offered from more than one room is sound, and each room
#	    gets its own copy of the entries, named for the room
#	    (ModuleDocument.ENTRY_OF_A_TALK), so a talk is played where it is offered
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/conversation_test.tscn
#	Exits non-zero on failure.

extends Node

const Game_Scene = preload("res://gamePlay/Game.tscn")
const GameSave = preload("res://gamePlay/GameSave.gd")
const ModuleDocument = preload("res://gamePlay/ModuleDocument.gd")
const CharacterDocument = preload("res://gamePlay/CharacterDocument.gd")
const CharacterTemplate = preload("res://globalScripts/playerCharacterTemplate.gd")

const DIR = "user://conversation_test"
const MODULE_PATH = DIR + "/Conversation_Test.json"

const CAMP_TEXT = "A camp under a cold sky. Ways on: the shore."
const SHORE_TEXT = "The shore is grey. Ways on: the camp."
const GREETING = "The boat greets you."
const CREAK = "The boat creaks."
const CHEST_TEXT = "The chest stands open. Ways on: the camp."

var failures = 0


func _ready() -> void:
	yield(get_tree(), "idle_frame")
	yield(_run(), "completed")
	get_tree().quit(failures)


func _run() -> void:
	print("--- conversation test ---")
	var session = get_node("/root/GameCurrent")
	var autosave = GameSave.autosave_path()
	var slot = GameSave.save_file_path(GameSave.DEFAULT_DIR, "Conversation Test")
	var early_slot = GameSave.save_file_path(GameSave.DEFAULT_DIR,
		"Conversation Early Test")
	_remove(autosave)
	_remove(slot)
	_remove(early_slot)

	# -- the document: the section reads, and the loader expands it where it is
	#	offered
	var module_path = _write_module()
	var read = ModuleDocument.load_path(module_path)
	_check(read.ok, "the module written for the test reads, and validates")
	if not read.ok:
		print("      (" + PoolStringArray(read.errors).join("; ") + ")")
		return
	var definitions = ModuleDocument.conversation_definitions(read.doc)
	_check(definitions.has("boat_talk") and \
			str(definitions["boat_talk"].get("entries", []).size()) == "2",
		"and its conversation is read by resref, with both its entries")

	var regions = ModuleDocument.build_regions(read.doc)
	var camp = _location(regions, "The Camp")
	var built = []
	for space in camp.contained_subLocations:
		built.append(str(space.locale_name))
	# The entries are stored under their own ids - e00, e01 - and the names below
	#	are what the loader builds from them and the resref: the spelling every
	#	module, and every save, has always carried.
	_check(str(built) == str(["camp", "shore", "chest", "boat_talk_e00", "boat_talk_e01"]),
		"the room's own spaces come first, and the conversation's entries after them, "
		+ "named for the conversation and their own ids")
	var greeting = _space(regions, "boat_talk_e00")
	var creaking = _space(regions, "boat_talk_e01")
	_check(greeting.locale_description == GREETING and
		greeting.locale_action == "ShowText" and greeting.locale_action_params.empty(),
		"an entry says the text the record gives it, with the action it defaults to")
	_check(greeting.conversation == "boat_talk" and greeting.talk_home == "camp",
		"and carries the conversation it is an entry of, and the space that offers it")
	_check(str(greeting.destinations_array) == str(["boat_talk_e01",
			ModuleDocument.LEAVE_TALK_TOKEN]),
		"a reply naming an entry leads to it, and a reply naming none ends the talk")
	_check(creaking.locale_action == "SetFlag" and
		str(creaking.locale_action_params) == str(["talked", "1"]) and
		str(creaking.destinations_array) == str([ModuleDocument.LEAVE_TALK_TOKEN]),
		"an entry's action runs where it stands, and its one reply ends the talk")
	_check(_space(regions, "camp").conversation == "",
		"and a room is no entry: it carries no conversation")

	# A reply may name a space of the module, the same where a room's choice may
	#	name (_destination_of): naming a space ends the talk and the play arrives
	#	at it, travelling when it stands in another location - how a reply whose
	#	words take the player along with somebody is written (ModuleSchemas.md
	#	§3). Two rooms here, so the reply's way on is the one between locations.
	var away = _mutated({})
	away["regions"][0]["locations"].append({"name": "The Shore", "spaces": [
		{"id": "banks", "action": "ShowText", "action_params": [], "text": SHORE_TEXT,
			"options": [{"label": "Walk back to camp", "goto": "camp"}]}]})
	away["conversations"]["conversation_definitions"][0]["entries"][0]["options"].append(
		{"label": "Go along with the boat", "goto": "banks"})
	_check(ModuleDocument.validate(away).empty(),
		"a reply naming a space of the module is accepted, as a choice's own goto is")
	var away_greeting = _space(ModuleDocument.build_regions(away), "boat_talk_e00")
	_check(str(away_greeting.destinations_array) == str(["boat_talk_e01",
			ModuleDocument.LEAVE_TALK_TOKEN, "banks"]),
		"and the loader reads it as the space it names, not as an entry of its own talk")

	# -- the play: a talk is the spaces it is, and leaving it returns the player
	#	to the space it was entered from
	var character_path = _write_character("Talk Probe")
	session.begin_new_game(module_path, character_path)
	var game = yield(_start_game(session), "completed")
	_check(str(game.current_space.locale_name) == "camp", "a new game opens on the start")
	_check(str(_labels(game)) == str(["Talk to the boat", "Talk again",
			"Walk to the shore"]),
		"and offers the space's two ways into the conversation, and the way on")

	_press(game, "Talk to the boat")
	yield(get_tree(), "idle_frame")
	_check(str(game.current_space.locale_name) == "boat_talk_e00" and
		_text_of(game) == GREETING,
		"choosing a conversation opens its first entry when the choice names none")
	_check(game.talk_origin != null and str(game.talk_origin.locale_name) == "camp",
		"and entering the talk remembers the room it was entered from")

	_press(game, "Ask about the crossing")
	yield(get_tree(), "idle_frame")
	_check(str(game.current_space.locale_name) == "boat_talk_e01" and
		_text_of(game) == CREAK,
		"a reply leads to the entry it names")
	_check(game.talk_origin != null and str(game.talk_origin.locale_name) == "camp",
		"and moving inside the talk does not change where it was entered from")
	_check(str(game.flags) == str({"talked": 1}),
		"the entry's own action is run where the entry is, as SetFlag always is")

	# The save taken inside the talk: the space it is in, and the room it was
	#	entered from.
	var mid = game.get_save_state("Conversation Test")
	_check(GameSave.validate(mid.doc).empty(),
		"a save taken inside a talk validates")
	_check(str(mid.doc.place.space) == "boat_talk_e01" and
		str(mid.doc.place.get("talk", {})) == str({"region": "Testland",
			"location": "The Camp", "space": "camp"}),
		"and says both the entry the player is in and the room the talk was entered from")
	_check(GameSave.save_to(slot, mid.doc).ok, "and it writes")

	_press(game, "Farewell.")
	yield(get_tree(), "idle_frame")
	_check(str(game.current_space.locale_name) == "camp" and game.talk_origin == null,
		"the reply that leads nowhere ends the talk in the room it began in")
	var after = game.get_save_state("Conversation Test")
	_check(not after.doc.place.has("talk"),
		"and a save taken after it records no talk at all")

	# -- a game opened from the save taken inside the talk continues where it was
	session.end_session()
	session.begin_from_save(slot)
	game = yield(_start_game(session), "completed")
	_check(str(game.current_space.locale_name) == "boat_talk_e01" and
		_text_of(game) == CREAK and int(game.flags.get("talked", -1)) == 1,
		"a game opened from it is in the entry it was saved in, with what the talk marked")
	_check(game.talk_origin != null and str(game.talk_origin.locale_name) == "camp",
		"and knows the room the talk was entered from, which is what the save kept")
	_press(game, "Farewell.")
	yield(get_tree(), "idle_frame")
	_check(str(game.current_space.locale_name) == "camp",
		"so leaving the talk after a reload returns the player to the same room")

	# -- a save written before the game kept a talk's origin: the entry is the
	#	space the play is in, and the space that offers the conversation is where
	#	leaving it goes
	var early = GameSave.load_path(slot)
	_check(early.ok, "the save taken inside the talk reads back")
	early.doc.place.erase("talk")
	_check(GameSave.save_to(early_slot, early.doc).ok,
		"a save written before the game kept a talk's origin is a save that writes")
	session.end_session()
	session.begin_from_save(early_slot)
	game = yield(_start_game(session), "completed")
	_check(str(game.current_space.locale_name) == "boat_talk_e01" and
		game.talk_origin == null,
		"it opens on the entry, with no room remembered")
	_press(game, "Farewell.")
	yield(get_tree(), "idle_frame")
	_check(str(game.current_space.locale_name) == "camp",
		"and leaving the talk finds the room that offers it, rather than staying in it")

	# -- a choice asking what the play carries: the same test a use asks, read by
	#	the same reader, and what a converted conversation's guarded replies are
	#	written with (ScriptsAndState.md §8). The play is at the camp here.
	_check(not _labels(game).has("Unlock the chest"),
		"a choice asking for a thing the play is not carrying is not offered")
	game._give_thing("key")
	game.show_space(game.current_space)
	yield(get_tree(), "idle_frame")
	_check(_labels(game).has("Unlock the chest"),
		"and it is offered once the thing is carried, the condition read out of the inventory")
	_press(game, "Unlock the chest")
	yield(get_tree(), "idle_frame")
	_check(str(game.current_space.locale_name) == "chest" and _text_of(game) == CHEST_TEXT,
		"so the way it guards is a way the play can take")
	_press(game, "Walk back to camp")
	yield(get_tree(), "idle_frame")

	# -- a choice that names its entry opens there
	_press(game, "Talk again")
	yield(get_tree(), "idle_frame")
	_check(str(game.current_space.locale_name) == "boat_talk_e01" and
		str(game.talk_origin.locale_name) == "camp",
		"a choice naming an entry opens on that entry")

	# -- a reply that names a space carries the play there: the module the words
	#	are read in has a room across the water, and the reply says the player goes
	#	along. This is "Go back to the boat with Trinculo": the words take the
	#	player, and the room the reply names is where they are taken, the talk
	#	ending as the player arrives.
	var away_path = _write_module(away, DIR + "/Away_Test.json")
	session.end_session()
	session.begin_new_game(away_path, character_path)
	game = yield(_start_game(session), "completed")
	_press(game, "Talk to the boat")
	yield(get_tree(), "idle_frame")
	_check(str(game.current_space.locale_name) == "boat_talk_e00",
		"a talk entered from a room opens on its first entry, as it always does")
	_press(game, "Go along with the boat")
	yield(get_tree(), "idle_frame")
	_check(str(game.current_space.locale_name) == "banks" and _text_of(game) == SHORE_TEXT,
		"a reply naming a space of another location ends the talk and the play arrives there")
	_check(game.talk_origin == null,
		"with the room the talk was entered from not remembered: the play has gone on")
	_check(str(_labels(game)) == str(["Walk back to camp"]),
		"and the arriving room's own ways on are what the player is offered")

	# -- the rules the reader keeps: every malformed conversation is refused
	_check(ModuleDocument.validate(_base_doc()).empty(),
		"the shape the record is, as the test writes it, is accepted")
	_refuses(_mutated({"conversations": []}), "a section that is not an object",
		"conversations: not an object")
	_refuses(_mutated({"conversations": {}}), "a section with no list",
		"conversations.conversation_definitions: missing or not an array")
	_refuses(_entry_mutated({"id": ""}), "an entry with no id",
		"id: missing or not a non-empty string")
	# An entry's id is its own conversation's small thing: the id a space of the
	#	module happens to have is nothing to it, since the game plays the entry
	#	under the name the resref and the id make together.
	_check(ModuleDocument.validate(_entry_mutated({"id": "camp"})).empty(),
		"an entry may hold an id a space of the module holds, played as boat_talk_camp")
	var named_like = _mutated({})
	named_like["conversations"]["conversation_definitions"][0]["entries"][0]["id"] = "e09"
	named_like["regions"][0]["locations"][0]["spaces"].append(
		{"id": "boat_talk_e09", "action": "ShowText", "action_params": [], "text": "",
			"options": []})
	_refuses(named_like, "an entry the game would play under a space's name",
		"is already a space id")
	_refuses(_entry_mutated({"text": 3}), "an entry whose text is not a string",
		"text: not a string")
	_refuses(_entry_mutated({"action": ""}), "an entry with an empty action",
		"action: not a non-empty string")
	_refuses(_entry_mutated({"action_params": "none"}),
		"an entry whose parameters are not a list",
		"action_params: not an array")
	_refuses(_entry_mutated({"action_params": [3]}),
		"an entry with a parameter that is not a string",
		"action_params[0]: not a string")
	_refuses(_entry_mutated({"action": "SetFlag", "action_params": ["talked"]}),
		"an entry whose SetFlag cannot say what to set",
		"SetFlag requires 2 parameters")
	_refuses(_entry_mutated({"options": {}}), "an entry with no replies",
		"options: missing or not an array")
	_refuses(_reply_mutated({"label": ""}), "a reply with no label",
		"label: missing or not a non-empty string")
	_refuses(_reply_mutated({"goto": "nowhere"}),
		"a reply leading to no entry of its conversation and no space of the module",
		"names no entry of this conversation and no space of this module 'nowhere'")
	_refuses(_reply_mutated({"goto": ""}), "a reply whose goto is empty",
		"goto: not a non-empty string")
	_refuses(_reply_mutated({"requires": {"flag": "talked"}}),
		"a reply asking one half of a condition",
		"flag and is are asked together or not at all")
	_refuses(_option_mutated({"conversation": "ghost_talk"}),
		"a choice leading into a conversation the module does not hold",
		"names no conversation in this module")
	_refuses(_option_mutated({"entry": "e09"}),
		"a choice naming no entry of the conversation it opens",
		"names no entry of conversation 'boat_talk'")
	_refuses(_option_mutated({"conversation": ""}),
		"a choice whose conversation is empty",
		"conversation: missing or not a non-empty string")
	var entry_alone = _mutated({})
	entry_alone["regions"][0]["locations"][0]["spaces"][0]["options"][0] = \
		{"label": "Talk", "entry": "e00"}
	_refuses(entry_alone, "a choice naming an entry and no conversation",
		"entry: named without a conversation")
	var both = _base_doc()
	both["regions"][0]["locations"][0]["spaces"][0]["options"].append(
		{"label": "Two ways", "goto": "camp", "conversation": "boat_talk"})
	_refuses(both, "a choice leading two ways at once",
		"states both goto and conversation")
	var empty_talk = _base_doc()
	empty_talk["conversations"]["conversation_definitions"][0]["entries"] = []
	_refuses(empty_talk, "a choice opening a conversation with no entries",
		"opens a conversation with no entries")
	# A conversation may be offered from more than one room, which is what a
	#	person a script sends somewhere needs: the room they are sent to offers
	#	their talk too. Each room it is offered from gets its own copy of the
	#	entries, named for the room (ModuleDocument.ENTRY_OF_A_TALK), so a talk is
	#	played where it is offered and leaving it returns there. The room that
	#	holds the bare names is the first one the document offers it from, so every
	#	space name a module written before this rule had is unchanged.
	var twice = _base_doc()
	twice["regions"][0]["locations"].append({"name": "The Shore", "spaces": [
		{"id": "banks", "action": "ShowText", "action_params": [], "text": SHORE_TEXT,
			"options": [{"label": "Talk to the boat", "conversation": "boat_talk"}]}]})
	var twice_errors = ModuleDocument.validate(twice)
	_check(twice_errors.empty(),
		"a conversation offered from two locations is sound (%s)"
		% PoolStringArray(twice_errors).join("; "))
	var twice_regions = ModuleDocument.build_regions(twice)
	var banks = _location(twice_regions, "The Shore")
	var there = []
	for space in banks.contained_subLocations:
		there.append(str(space.locale_name))
	_check(str(there) == str(["banks", "banks@boat_talk_e00", "banks@boat_talk_e01"]),
		"the room it is offered from a second time holds its own copy of the entries, named for the room")
	_check(_space(twice_regions, "boat_talk_e00") != null and
		_space(twice_regions, "boat_talk_e01") != null,
		"and the room the document offers it from first keeps the bare ids")
	var copy = _space(twice_regions, "banks@boat_talk_e00")
	_check(copy != null and str(copy.talk_home) == "banks" and
		str(copy.destinations_array) == str(["banks@boat_talk_e01",
			ModuleDocument.LEAVE_TALK_TOKEN]),
		"and a reply inside the copy leads to the copy, so the talk is played in the room it was entered from")
	var other = _base_doc()
	other["conversations"]["conversation_definitions"].append({"id": "boat",
		"entries": [{"id": "talk_e00", "text": "Other.", "options": [
			{"label": "Bye"}]}]})
	_refuses(other,
		"an entry the game would play under another conversation's entry's name",
		"is already another conversation's entry")
	var repeated = _base_doc()
	repeated["conversations"]["conversation_definitions"][0]["entries"].append(
		{"id": "e00", "text": "Again.", "options": [{"label": "Bye"}]})
	_refuses(repeated, "a repeated entry id within one conversation",
		"duplicate entry id 'e00'")
	var repeated_talk = _base_doc()
	repeated_talk["conversations"]["conversation_definitions"].append(
		{"id": "boat_talk", "entries": []})
	_refuses(repeated_talk, "a repeated conversation id",
		"duplicate conversation id 'boat_talk'")

	session.end_session()
	_remove(autosave)
	_remove(slot)
	_remove(early_slot)
	_remove(character_path)
	_remove(module_path)
	yield(get_tree(), "idle_frame")


# The document the rules are kept over: a camp offering a two-entry conversation,
#	and a shore to walk to.
func _base_doc() -> Dictionary:
	return {
		"version": "1.0",
		"module": "ConversationTest",
		"system": "OPEND6",
		"regions": [{
			"name": "Testland",
			"description": "A region written for the conversation test.",
			"locations": [{
				"name": "The Camp",
				"spaces": [
					{"id": "camp", "action": "ShowText", "action_params": [],
						"start": true, "text": CAMP_TEXT,
						"options": [
							{"label": "Talk to the boat",
								"conversation": "boat_talk"},
							{"label": "Talk again",
								"conversation": "boat_talk", "entry": "e01"},
							# A choice asking what the play carries: the same test a
							#	use asks, read by the same reader, and what a
							#	converted conversation's guarded replies are written
							#	with (ScriptsAndState.md §8).
							{"label": "Unlock the chest", "goto": "chest",
								"requires": {"carries": "key"}},
							{"label": "Walk to the shore", "goto": "shore"}]},
					{"id": "shore", "action": "ShowText", "action_params": [],
						"text": SHORE_TEXT,
						"options": [{"label": "Walk back to camp", "goto": "camp"}]},
					{"id": "chest", "action": "ShowText", "action_params": [],
						"text": CHEST_TEXT,
						"options": [{"label": "Walk back to camp", "goto": "camp"}]},
				],
			}],
		}],
		"items": {"item_definitions": [
			{"id": "key", "name": {"default": "a key"}},
		]},
		"conversations": {"conversation_definitions": [{
			"id": "boat_talk",
			"entries": [
				{"id": "e00", "text": GREETING,
					"options": [
						{"label": "Ask about the crossing", "goto": "e01"},
						{"label": "Farewell."}]},
				{"id": "e01", "text": CREAK, "action": "SetFlag",
					"action_params": ["talked", "1"],
					"options": [{"label": "Farewell."}]},
			],
		}]},
	}


# A copy of the base document with a top-level key replaced.
func _mutated(replacement: Dictionary) -> Dictionary:
	var doc = JSON.parse(JSON.print(_base_doc())).result
	for key in replacement:
		doc[key] = replacement[key]
	return doc


# A copy of the base document with one field of the conversation's first entry
#	replaced.
func _entry_mutated(fields: Dictionary) -> Dictionary:
	var doc = _mutated({})
	for key in fields:
		doc["conversations"]["conversation_definitions"][0]["entries"][0][key] = \
			fields[key]
	return doc


# A copy of the base document with one field of the first entry's first reply
#	replaced.
func _reply_mutated(fields: Dictionary) -> Dictionary:
	var doc = _mutated({})
	for key in fields:
		doc["conversations"]["conversation_definitions"][0]["entries"][0]["options"][0][key] = \
			fields[key]
	return doc


# A copy of the base document with the camp's way into the conversation replaced.
func _option_mutated(fields: Dictionary) -> Dictionary:
	var doc = _mutated({})
	var option = {"label": "Talk", "conversation": "boat_talk"}
	for key in fields:
		option[key] = fields[key]
	doc["regions"][0]["locations"][0]["spaces"][0]["options"][0] = option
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


# The location by name, in the graph the reader built.
func _location(regions, name_text: String):
	for region in regions:
		for location in region.contained_subLocations:
			if location.locale_name == name_text:
				return location
	return null


# The space by id, in the graph the reader built.
func _space(regions, id: String):
	for region in regions:
		for location in region.contained_subLocations:
			for space in location.contained_subLocations:
				if space.locale_name == id:
					return space
	return null


# A module written for the test: a camp offering a conversation of two entries,
#	one of which marks the play-through, and a shore to walk to.
func _write_module(doc: Dictionary = {}, where: String = MODULE_PATH) -> String:
	Directory.new().make_dir_recursive(DIR)
	var file = File.new()
	file.open(where, File.WRITE)
	file.store_string(JSON.print(_base_doc() if doc.empty() else doc, "  "))
	file.close()
	return where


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
