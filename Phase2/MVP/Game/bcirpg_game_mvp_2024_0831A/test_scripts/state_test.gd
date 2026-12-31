#STATE TEST:
#	Headless test for the play-through's own state - what a module's actions set
#	and move, and what a choice, an action and a use ask before they happen
#	(Documentation/ScriptsAndState.md pieces 3 and 4): `requires` on a choice and
#	on a use, and the `SetFlag`, `MovePerson`, `GiveThing` and `Speak` actions.
#	Driven by playing a module written for the test, because the module is what
#	states a condition and an action, and a play is what reads them.
#	What it checks:
#	  * a flag nothing has set reads as 0, so the option asking for that state is
#	    the one offered and the option asking for 1 is not - and with the flag set,
#	    the other way round, which is the pair a converted conversation's openings
#	    carry and the filter that replaces the source's ordered starting list
#	  * a condition asking several things at once - `flags` - is offered only with
#	    every one of its tests met, one failing test being enough to keep it away,
#	    which is how a conversation with more than two openings is offered one at
#	    a time without depending on the order its options are in
#	  * an option asking for somebody who is not in the room is not offered, and
#	    one asking for somebody who is becomes offered when they arrive
#	  * SetFlag marks the play-through where the module says it is set, and the
#	    mark rides in the save
#	  * MovePerson with the person alone takes them out of the module: the room
#	    stops saying anybody is here - it has no line about anybody at all - and
#	    every option about them is gone
#	  * MovePerson with a place puts them there, with the record the module placed
#	    them with - their name and what they carry - so a room that asks for them
#	    finds them, and the room they left does not
#	  * every move is in the save in the order it happened, and a game opened from
#	    that save has them all made again: the module document is initial state,
#	    so the absence of a person is the one thing a fresh read could not have
#	  * a save written before the game kept either block opens with the module as
#	    its document states it
#	  * and a move the module can no longer make - a person it does not place, a
#	    place it does not have - is passed over with the person left standing,
#	    because a play can go on without it
#	  * a condition asking what the play carries is read the same way by a use as
#	    by a choice: the chest's verb is offered whether or not the key is in hand,
#	    and pressing it without the key is answered rather than done - which is
#	    what the original's engine said about a lock and what a converted module's
#	    guarded `open` use comes to
#	  * GiveThing puts a thing definition in the character's hands, so the room
#	    that gives it is followed by what the play now carries being offered
#	  * Speak puts a line in the room's words, attributed to whoever said it, once
#	    per arrival - the room shown again without being walked into does not say
#	    it a second time
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/state_test.tscn
#	Exits non-zero on failure.

extends Node

const Game_Scene = preload("res://gamePlay/Game.tscn")
const GameSave = preload("res://gamePlay/GameSave.gd")
const ModuleDocument = preload("res://gamePlay/ModuleDocument.gd")
const CharacterDocument = preload("res://gamePlay/CharacterDocument.gd")
const CharacterTemplate = preload("res://globalScripts/playerCharacterTemplate.gd")

const DIR = "user://state_test"
const MODULE_PATH = DIR + "/State_Test.json"

# The two people the module places, each in one room, and the rooms as the game
#	says them: a person with a conversation is named as being here, and one
#	without is named as having nothing to say. A room holding nobody has no line
#	about anybody - the composer builds one only for somebody it can name - so
#	the room a person has left says the room's own words and nothing else:
#	CAMP_TEXT and CELL_TEXT are that text.
const PRISONER = "prisoner"
const SENTRY = "sentry"
const CAMP_TEXT = "A camp under a cold sky."
const CAMP_HOLDS = CAMP_TEXT + "\nHere: Prisoner."
const CAMP_WITH_SENTRY = CAMP_TEXT + "\nSentry is here, and has nothing to say."
# Both of them: what a move that could not be made leaves behind, since the
#	prisoner a save tried to move to nowhere is still where the document put them.
const CAMP_HOLDS_BOTH = CAMP_HOLDS + "\nSentry is here, and has nothing to say."
const CELL_TEXT = "A cell dug into the hillside."
const CELL_HOLDS = CELL_TEXT + "\nSentry is here, and has nothing to say."

# The room the packs are kept in, and the three things that happen there: a
#	person who says a line as the play walks in, a chest the play cannot open
#	without a key, and a room whose words give it the key. The line is said once
#	per arrival - it is read on the screen the arrival draws and the record is
#	emptied in the same breath (Game.said_here) - so the room shown again says
#	its own words, who is here and what can be seen, and nothing more. That is
#	PACKS_BARE against PACKS_HOLDS.
const GUARD = "guard"
const KEY = "key"
const PACKS_TEXT = "Canvas packs are stacked against the wall."
const PACKS_SAID = "Guard says, \"You'll not open that.\""
const PACKS_HOLDS = PACKS_TEXT + "\nGuard is here, and has nothing to say." \
	+ "\nYou can see: a sea chest." + "\n" + PACKS_SAID
const PACKS_BARE = PACKS_TEXT + "\nGuard is here, and has nothing to say." \
	+ "\nYou can see: a sea chest."
const KEY_TEXT = "You dig through the bedding and come up with a key."

var failures = 0


func _ready() -> void:
	yield(get_tree(), "idle_frame")
	yield(_run(), "completed")
	get_tree().quit(failures)


func _run() -> void:
	print("--- state test ---")
	var session = get_node("/root/GameCurrent")
	var autosave = GameSave.autosave_path()
	var slot = GameSave.save_file_path(GameSave.DEFAULT_DIR, "State Test")
	_remove(autosave)
	_remove(slot)

	var module_path = _write_module()
	var read = ModuleDocument.load_path(module_path)
	_check(read.ok, "the module written for the test reads, and validates")
	if not read.ok:
		print("      (" + PoolStringArray(read.errors).join("; ") + ")")
		return

	var character_path = _write_character("State Probe")
	session.begin_new_game(module_path, character_path)
	var game = yield(_start_game(session), "completed")

	# -- a condition reads a flag nothing has set as 0
	_check(_text_of(game) == CAMP_HOLDS, "the room says who is in it, built from the record it places")
	_check(str(_labels(game)) == str(["Talk to the prisoner", "Go down to the cell"]),
		"and offers the talk the module guards with the flag's absence, not the one it guards with the flag")
	_check(game.flags.empty(), "nothing being marked, which is why that one is the talk on offer")

	# -- SetFlag: the mark, where the module sets it
	_press(game, "Talk to the prisoner")
	yield(get_tree(), "idle_frame")
	_check(str(game.current_space.locale_name) == "camp__talk_e00" and \
			_text_of(game) == "The prisoner looks up as you come near.",
		"the talk opens on the space the module marked, saying what it says")
	_check(str(game.flags) == str({"met": 1}),
		"and arriving there marks the play-through, which is the state the module's own action set")

	# -- the other side of the pair, from a real play: the mark is what changes
	#	which of the two talks the room offers, with the prisoner still in it
	_press(game, "[Cut the ropes]")
	yield(get_tree(), "idle_frame")
	_press(game, "[Leave them where they are]")
	yield(get_tree(), "idle_frame")
	_check(str(game.current_space.locale_name) == "camp" and _text_of(game) == CAMP_HOLDS,
		"the way back is the room again, with the prisoner still in it")
	_check(str(_labels(game)) == str(["Talk to the prisoner again", "Go down to the cell"]),
		"and now the talk for a play-through that has met them is the one offered, the other being gone")

	# -- MovePerson with the person alone: out of the module
	_press(game, "Talk to the prisoner again")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == "The prisoner has nothing more to say to you.",
		"the talk the mark opened says what the module wrote for it")
	_check(str(game.people_moved) == str([{"person": PRISONER, "to": []}]),
		"and the space it ends on takes the prisoner out of the module, recording the move")
	_press(game, "[Go on]")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == CAMP_TEXT and str(_labels(game)) == str(["Go down to the cell"]),
		"so the room has no line about anybody, and the talks about them are gone rather than answered")

	# -- MovePerson with a place: the record travels, and the room that asks for
	#	the person finds them there
	_press(game, "Go down to the cell")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == CELL_HOLDS, "the cell says the sentry is in it")
	_check(str(_labels(game)) == str(["Send the sentry back up", "Go back up to the camp"]),
		"and the room the sentry is in offers nothing about the prisoner, who is nowhere")
	_press(game, "Send the sentry back up")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == "You send the sentry back up to the camp." and \
			str(game.people_moved) == str([{"person": PRISONER, "to": []},
				{"person": SENTRY, "to": ["Testland", "The Camp", "camp"]}]),
		"moving somebody to another room records where they went, with the room named the way a place is")
	_press(game, "[Go on]")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == CELL_TEXT, "and the room they left has no line about anybody either")
	_press(game, "Go back up to the camp")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == CAMP_WITH_SENTRY,
		"while the room they went to names them, out of the record the module placed them with")
	_check(str(_labels(game)) == str(["Call out to the sentry", "Go down to the cell"]),
		"and offers what the module guards with them being here, which it did not before they arrived")

	# -- the save: both blocks, in the order the moves happened
	var played = game.get_save_state("State Test")
	_check(GameSave.save_to(slot, played.doc).ok, "a save of the play writes")
	_check(str(played.doc.get("flags", {})) == str({"met": 1}) and \
			str(played.doc.get("moves", [])) == str([{"person": PRISONER, "to": []},
				{"person": SENTRY, "to": ["Testland", "The Camp", "camp"]}]),
		"carrying the mark and both moves, the second one naming where the sentry stands")

	session.end_session()
	session.begin_from_save(slot)
	game = yield(_start_game(session), "completed")
	_check(str(game.flags) == str({"met": 1}), "a game opened from it has the mark back")
	_check(_text_of(game) == CAMP_WITH_SENTRY and \
			str(_labels(game)) == str(["Call out to the sentry", "Go down to the cell"]),
		"and both moves made again onto a document that places neither person where the play left them")

	# -- a save written before either block was kept: the module as its document
	#	states it, and nothing invented for it
	var early = GameSave.load_path(slot)
	early.doc.erase("flags")
	early.doc.erase("moves")
	_check(GameSave.save_to(slot, early.doc).ok,
		"a save written before the play-through's own state was kept is a save that writes")
	session.end_session()
	session.begin_from_save(slot)
	game = yield(_start_game(session), "completed")
	_check(game.flags.empty() and _text_of(game) == CAMP_HOLDS and \
			str(_labels(game)) == str(["Talk to the prisoner", "Go down to the cell"]),
		"and it opens on the module the document states: the prisoner here, the sentry in the cell, and nothing marked")

	# -- a move the module can no longer make: a person it does not place, and a
	#	place it does not have. Both are passed over, and the person a move cannot
	#	be made for stays where the document puts them.
	var stale = GameSave.load_path(slot)
	stale.doc["moves"] = [{"person": "ghost", "to": []},
		{"person": PRISONER, "to": ["Nowhere", "Nowhere", "Nowhere"]},
		{"person": SENTRY, "to": ["Testland", "The Camp", "camp"]}]
	_check(GameSave.save_to(slot, stale.doc).ok,
		"a save naming a person and a place the module does not have is a save that writes")
	session.end_session()
	session.begin_from_save(slot)
	game = yield(_start_game(session), "completed")
	_check(_text_of(game) == CAMP_HOLDS_BOTH,
		"and it opens with the moves the module can make made, and the rest passed over")
	_check(str(_labels(game)) == str(["Talk to the prisoner", "Call out to the sentry", "Go down to the cell"]),
		"the prisoner standing where the document places them, the move naming a place this module does not have having changed nothing")
	_check(str(game.people_moved) == str([{"person": SENTRY, "to": ["Testland", "The Camp", "camp"]}]),
		"and only the move that was made recorded, a move the module cannot make not being one")

	# -- a condition asking several things at once: `flags` is the same question
	#	asked more than once, and every test of it must hold. That is what lets a
	#	converted conversation offer one opening at a time without depending on the
	#	order its options are in (ScriptsAndState.md §8): the option states the whole
	#	state it belongs to, and one test failing is enough to keep it away.
	#	The flags are set directly, the way the conflict test sets hit points: what
	#	is under test is the condition, not the room that sets them.
	var box = "Open the strongbox"
	_check(not _labels(game).has(box),
		"the strongbox, whose lid asks for the mark and for the key, is not offered with neither had")
	game._set_flag("met", 1)
	game.show_space(game.current_space)
	yield(get_tree(), "idle_frame")
	_check(str(_labels(game)) == str(["Talk to the prisoner again", "Call out to the sentry", "Go down to the cell"]),
		"marking the play-through offers the talk for one that has met the prisoner and still not the strongbox")
	game._set_flag("keys", 1)
	game.show_space(game.current_space)
	yield(get_tree(), "idle_frame")
	_check(_labels(game).has(box),
		"and it is offered once the second flag holds too, both of the condition's tests being met")

	# -- what the play carries, asked by a use rather than by a choice: the same
	#	condition read by the same reader, so a chest the module gated is answered
	#	rather than opened whichever verb is pressed on it (ScriptsAndState.md §8)
	#	- and the two actions whose effect is on the play rather than on the room,
	#	a line somebody says as it walks in and a thing its words give it.
	#	The room is walked into directly, because reaching it is not what is under
	#	test here: what is under test is the condition and the two actions, and
	#	the play above is left standing where its own assertions put it. Nothing
	#	of the room is read out anywhere else in this test.
	game.change_node("camp__packs")
	yield(get_tree(), "idle_frame")
	_check(str(game.current_space.locale_name) == "camp__packs" and \
			_text_of(game) == PACKS_HOLDS,
		"a room says what is here, what can be seen, and what somebody said as the play walked in")
	_check(str(_labels(game)) == str(["Look under the bedding", "Go back to the ropes",
			"Open a sea chest"]),
		"and offers the room's own ways on, then the one verb its chest has")
	# The line belongs to the arrival rather than to the room: the room shown
	#	again without being walked into does not say it a second time.
	game.show_space(game.current_space)
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == PACKS_BARE,
		"showing the room again does not say it a second time")
	_press(game, "Open a sea chest")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == "You cannot open a sea chest." and \
			str(_labels(game)) == str(["Back"]),
		"a use asking for what the play is not carrying is answered rather than done")
	_press(game, "Back")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == PACKS_BARE,
		"and the way back is the room, which has nothing new to say")
	_press(game, "Look under the bedding")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == KEY_TEXT and str(_labels(game)) == str(["[Take it]", "Inventory"]),
		"the words of a room give the play the key, which is what the chest asks for")
	# Walking back in is an arrival like any other, so the guard says it again -
	#	and what the play carries is offered among the ways on rather than after
	#	what stands in the room.
	_press(game, "[Take it]")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == PACKS_HOLDS and \
			str(_labels(game)) == str(["Look under the bedding", "Go back to the ropes",
				"Inventory", "Open a sea chest"]),
		"and coming back says the line again, with what the play carries offered among the ways on")
	_press(game, "Open a sea chest")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == "You open a sea chest.\nYou can see: a silver coin." and \
			str(_labels(game)) == str(["Back"]),
		"with the key carried the same use opens the chest onto what it holds")

	session.end_session()
	_remove(autosave)
	_remove(slot)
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


# A module written for the test: two rooms, a person in each, a talk that marks
#	the play-through and can end by taking the prisoner away, and a way to send
#	the sentry into the other room. The camp's options ask for the flag on both
#	sides and for the sentry, who is not in the camp until the play puts them
#	there, and one of them asks two things at once - the mark and a key - which
#	is the shape a conversation with three openings needs.
#	Off the talk's second line, which nothing else in the test reads, hangs a
#	third room: a guard who says a line as the play walks in, a sea chest whose
#	one verb asks for a key, and a room whose own words give the play that key.
func _write_module() -> String:
	Directory.new().make_dir_recursive(DIR)
	var doc = {
		"version": "1.0",
		"module": "StateTest",
		"system": "OPEND6",
		"regions": [{
			"name": "Testland",
			"description": "A region written for the state test.",
			"locations": [{
				"name": "The Camp",
				"spaces": [
					{"id": "camp", "action": "ShowText", "action_params": [], "start": true,
						"text": CAMP_TEXT,
						"options": [
							{"label": "Talk to the prisoner", "goto": "camp__talk_e00",
								"requires": {"occupant": PRISONER, "flag": "met", "is": 0}},
							{"label": "Talk to the prisoner again", "goto": "camp__talk_e05",
								"requires": {"occupant": PRISONER, "flag": "met", "is": 1}},
							{"label": "Call out to the sentry", "goto": "camp__sentry_e00",
								"requires": {"occupant": SENTRY}},
							# The one condition asking two things at once: the mark
							#	the talk sets, and a key nothing in this module sets
							#	- the play puts it there itself.
							{"label": "Open the strongbox", "goto": "camp__box",
								"requires": {"flags": [{"flag": "met", "is": 1},
									{"flag": "keys", "is": 1}]}},
							{"label": "Go down to the cell", "goto": "cell"}],
						"occupants": [{"id": PRISONER, "creature": "prisonerbody",
							"name": "Prisoner", "conversation": "talk"}]},
					{"id": "cell", "action": "ShowText", "action_params": [],
						"text": CELL_TEXT,
						"options": [
							{"label": "Send the sentry back up", "goto": "cell__send"},
							{"label": "Go back up to the camp", "goto": "camp"}],
						"occupants": [{"id": SENTRY, "creature": "sentrybody",
							"name": "Sentry"}]},
					{"id": "camp__talk_e00", "action": "SetFlag",
						"action_params": ["met", "1"],
						"text": "The prisoner looks up as you come near.",
						"options": [{"label": "[Cut the ropes]", "goto": "camp__talk_e01"}]},
					{"id": "camp__talk_e01", "action": "ShowText", "action_params": [],
						"text": "The ropes are old, and give at the third strand.",
						"options": [
							{"label": "[Set them free]", "goto": "camp__talk_e03"},
							{"label": "[Leave them where they are]", "goto": "camp"},
							{"label": "Search the packs", "goto": "camp__packs"}]},
					# The room the packs are kept in: somebody says a line as the
					#	play walks in, and a chest stands there with a verb that
					#	asks what the play is carrying. The chest's own definition
					#	states the verb and the condition, the way a converted
					#	module's locked chest does; the room states the chest.
					{"id": "camp__packs", "actions": [
							{"action": "Speak",
								"action_params": [GUARD, "You'll not open that."]}],
						"text": PACKS_TEXT,
						"options": [
							{"label": "Look under the bedding", "goto": "camp__key"},
							{"label": "Go back to the ropes", "goto": "camp__talk_e01"}],
						"occupants": [{"id": GUARD, "creature": "guardbody", "name": "Guard"}],
						"provisions": [{"id": "seachest",
							"contents": [{"id": "coin"}]}]},
					# The room whose words give the play the key: the effect is an
					#	action, so it is made as the play walks in and the room is
					#	shown over it (ScriptsAndState.md §8).
					{"id": "camp__key", "actions": [
							{"action": "GiveThing", "action_params": [KEY]}],
						"text": KEY_TEXT,
						"options": [{"label": "[Take it]", "goto": "camp__packs"}]},
					{"id": "camp__talk_e03", "action": "MovePerson",
						"action_params": [PRISONER],
						"text": "The prisoner is gone before you turn around.",
						"options": [{"label": "[Go on]", "goto": "camp"}]},
					{"id": "camp__talk_e05", "action": "MovePerson",
						"action_params": [PRISONER],
						"text": "The prisoner has nothing more to say to you.",
						"options": [{"label": "[Go on]", "goto": "camp"}]},
					{"id": "camp__sentry_e00", "action": "ShowText", "action_params": [],
						"text": "The sentry is close enough to hear you.",
						"options": [{"label": "[Go on]", "goto": "camp"}]},
					{"id": "camp__box", "action": "ShowText", "action_params": [],
						"text": "The strongbox comes open at the key's turn.",
						"options": [{"label": "[Close it]", "goto": "camp"}]},
					{"id": "cell__send", "action": "MovePerson",
						"action_params": [SENTRY, "Testland", "The Camp", "camp"],
						"text": "You send the sentry back up to the camp.",
						"options": [{"label": "[Go on]", "goto": "cell"}]},
				],
			}],
		}],
		"creatures": {"creature_definitions": [
			{"id": "prisonerbody", "name": {"default": "a prisoner"}},
			{"id": "sentrybody", "name": {"default": "a sentry"}},
			{"id": "guardbody", "name": {"default": "a guard"}},
		]},
		# The chest states its own verb and what that verb asks for, which is
		#	where a converted module's lock is written; the key and the coin are
		#	things the room's words and the chest's contents name.
		"items": {"item_definitions": [
			{"id": "seachest", "name": {"default": "a sea chest"},
				"uses": [{"id": "open", "requires": {"carries": KEY}}]},
			{"id": KEY, "name": {"default": "a key"}},
			{"id": "coin", "name": {"default": "a silver coin"}},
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
