#CONFLICT TEST:
#	Headless test for what a module says about a fight and what the play keeps
#	of it: the numbers a person fights with, where the module gives them, the
#	point at which they give up, and the two ways a space changes the
#	play-through's own state without a flag standing for it.
#	The source of all of it is Phase 1's Neverwinter Nights module, whose boss
#	was hostile by its own faction table and surrendered at his last hit point
#	(Documentation/ScriptsAndState.md). A document cannot run the author's
#	scripts, so what they did is written into it: a `fight` block on the person's
#	definition, and the actions the module's own words stand beside
#	(nwn_to_module.py, FIGHTS and CONVERSATION_SCRIPTS).
#	What it checks, playing a module written for the test:
#	  * a room offers a fight for each person standing in it
#	  * a fight against a person the module gave numbers to is fought with those
#	    numbers - their capability scores and their hit points, not the demo
#	    opponent's - and with the point at which they give up
#	  * a hit that leaves them there ends in their surrender rather than their
#	    defeat, which is what the source's own boss did
#	  * a person with no fight block is fought with the demo opponent still, as
#	    every fight was before a module could say anything about one
#	  * a space whose own words say the player was hurt spends the play-through's
#	    hit points, and the box beside the play states them
#	  * and the wound is in the game's own save, the play-through's state being
#	    what a room spends and a save carries
#	A death is the other action of that kind, and it is checked against the
#	shipped module, where the source had one: test_scripts/dog_test.gd's kill
#	branch (the animal is recorded dead rather than moved, and a game opened from
#	the save has it dead still).
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/conflict_test.tscn
#	Exits non-zero on failure.

extends Node

const Game_Scene = preload("res://gamePlay/Game.tscn")
const GameSave = preload("res://gamePlay/GameSave.gd")
const CharacterDocument = preload("res://gamePlay/CharacterDocument.gd")
const CharacterTemplate = preload("res://globalScripts/playerCharacterTemplate.gd")
const Ability = preload("res://globalScripts/Char_Ability.gd")

const DIR = "user://conflict_test"
const MODULE_PATH = DIR + "/Conflict_Test.json"

const HUB_TEXT = "A crossroads, where two people are waiting."
const WARDEN_AFTER_TEXT = "The warden lowers their hands."
const HURT_TEXT = "A thrown stone catches you on the shoulder."

#The person the module gives numbers to, written into the test's own module: the
#	play's percentiles restated from the source's abilities (ST 65 for a
#	Strength of 15), the play's hit points, and the point they give up at.
const WARDEN_HP = 18
const WARDEN_YIELDS_AT = 1
const WARDEN_CAPS = {"ST": 65, "AG": 65, "IN": 65, "CO": 65}
#What rules.make_default_npc() gives a person a module says nothing about: the
#	demo "Bandit" of the original design. The fight's argument is a name rather
#	than a person in that case, so the fight is named by it.
const DEMO_HP = 12
const DEMO_ST = 55

#The character the fight is fought with: the values a conflict draws on, and a
#	sheet whose Health is what the play-through starts at.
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
	print("--- conflict test ---")
	var session = get_node("/root/GameCurrent")
	_remove(GameSave.autosave_path())

	var module_path = _write_module()
	var character_path = _write_character("Fight Probe")
	session.begin_new_game(module_path, character_path)
	game = yield(_start_game(session), "completed")

	# -- the crossroads: a fight on offer for each person the module placed, and
	#	the character's hit points before anything is fought
	_check(_has_option(game, "Draw on the warden") and _has_option(game, "Draw on the stranger"),
		"a room offers a fight for each person standing in it")
	_check(_states(game.charSheet.text, "Health", ["Health: 22/40"]),
		"and the box beside the play states the character's hit points before anything is fought")

	# -- a person the module gave numbers to: the fight is theirs, not the demo
	#	opponent's - scores, hit points, and the point they give up at
	_press(game, "Draw on the warden")
	yield(get_tree(), "idle_frame")
	var fight = game.active_conflict
	_check(fight != null, "the option the room offered starts a fight")
	_check(fight != null and str(fight.npc["name"]) == "Warden",
		"and it is with the person the room named, as the room names them")
	_check(fight != null and int(fight.npc["hp"]) == WARDEN_HP,
		"at the hit points the module's own definition gives them, not the demo opponent's")
	_check(fight != null and int(fight.npc["caps"]["IN"]) == int(WARDEN_CAPS["IN"]) and \
			int(fight.npc["caps"]["AG"]) == int(WARDEN_CAPS["AG"]),
		"with the capability scores the definition restated from the source's abilities")
	_check(fight != null and int(fight.npc.get("yields_at", 0)) == WARDEN_YIELDS_AT,
		"and the point at which they give up, which is the last hit point the source's own script surrendered them at")

	# -- the surrender: a hit that leaves them at that point ends the fight, and
	#	the screen says which ending it was. The hit points are set here rather
	#	than rolled for, because what is under test is the ending and not the dice.
	_to_pc_turn()
	_check(_has_option(game, "Attack"),
		"the fight waits for the player's own turn, whatever initiative rolled")
	fight.npc["hp"] = WARDEN_YIELDS_AT
	_press(game, "Attack")
	yield(get_tree(), "idle_frame")
	var said = _text_of(game)
	_check(said.find("gives up the fight") >= 0,
		"a hit that leaves them at their limit ends in their giving up")
	_check(said.find("is defeated") < 0,
		"and not in their defeat, which is what the same hit would have been without the module's number")
	_check(_has_option(game, "Continue"), "the fight then offers the one way out of it")
	_press(game, "Continue")
	yield(get_tree(), "idle_frame")
	_check(game.active_conflict == null and str(game.current_space.locale_name) == "warden_after",
		"and that way out is the space the fight said it would return to")

	# -- the wound behind the fight: a room whose own words say the player was
	#	hurt, which the source wrote as EffectDamage and the module carries as the
	#	DamagePlayer action (Game._spend_hit_points). Read against what the fight
	#	left rather than against the sheet's own Health: the fight is a fight, and
	#	the turns it rolled took hit points off the player whether or not the
	#	player's side of it was under test here.
	var left_by_the_fight = int(game.character_state.get("hp", -1))
	_press(game, "Take the stone")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == HURT_TEXT, "a room's own words can say the player was hurt")
	_check(int(game.character_state.get("hp", -1)) == left_by_the_fight - 1,
		"and the wound is spent from the play-through's hit points")
	_check(_states(game.charSheet.text, "Health", ["Health: %d/40" % (left_by_the_fight - 1)]),
		"which the box beside the play states, as it states a fight's own spending")
	#The save is written here, with the wound the last thing to have happened:
	#	what follows is another fight, and its turns take hit points off the player
	#	as well, so a save read after it would say nothing about the wound.
	var saved = game.get_save_state("Conflict Test")
	_check(int(saved.doc.get("character_state", {}).get("hp", -1)) == left_by_the_fight - 1,
		"and the wound a room's words dealt is what the game's own save carries")

	# -- a person the module said nothing about: the fight still happens, with the
	#	demo opponent's numbers, which is what every fight was before a module
	#	could say anything about one
	_press(game, "Back to the crossroads")
	yield(get_tree(), "idle_frame")
	_press(game, "Draw on the stranger")
	yield(get_tree(), "idle_frame")
	fight = game.active_conflict
	_check(fight != null and int(fight.npc["hp"]) == DEMO_HP and \
			int(fight.npc["caps"]["ST"]) == DEMO_ST,
		"a person with no fight block of their own is fought with the demo opponent's numbers")
	_check(fight != null and int(fight.npc.get("yields_at", 0)) == 0,
		"and gives up at no point, having no number for one")
	_check(fight != null and str(fight.npc["name"]) == "STRANGER",
		"named by the id the module placed them under, the demo opponent being built from the name the fight is passed")

	# -- and out of that one by leaving it, which is the way out a fight always
	#	had
	_to_pc_turn()
	_press(game, "Flee")
	yield(get_tree(), "idle_frame")
	_press(game, "Continue")
	yield(get_tree(), "idle_frame")
	_check(game.active_conflict == null and str(game.current_space.locale_name) == "hub",
		"a fight can still be left by fleeing, which returns the player to the room")

	session.end_session()
	_remove(GameSave.autosave_path())
	_remove(character_path)
	_remove(module_path)
	yield(get_tree(), "idle_frame")


func _start_game(session):
	var started = Game_Scene.instance()
	get_tree().root.add_child(started)
	yield(get_tree(), "idle_frame")
	session.gameCurrent_scene = started
	return started


# Press the fight's own way on until the player's turn is the screen, which is
#	what the fight asks for while it rolls initiative and while the other side
#	takes their turn. Bounded: a screen that never arrives is a failure, not
#	something to wait on for ever.
func _to_pc_turn() -> void:
	for _i in range(4):
		if _has_option(game, "Attack"):
			return
		_press(game, "Continue")


# Press an option by its label, as the button's own button_up handler does. By
#	label rather than by row, because which row an option is in depends on what
#	else the space offers, and the labels are what a player reads.
func _press(target, label: String) -> void:
	for option in target.options_container.get_children():
		if str(option.words()) == label:
			option.emit_signal("option_pressed", option.destinationLabel)
			return
	print("      (there is no option '%s' on this screen: %s)" % [label, str(_labels(target))])


func _has_option(target, label: String) -> bool:
	for option in target.options_container.get_children():
		if str(option.words()) == label:
			return true
	return false


func _labels(target) -> Array:
	var labels = []
	for option in target.options_container.get_children():
		labels.append(str(option.words()))
	return labels


func _text_of(target) -> String:
	return str(target.current_text.get_child(0).text)


# Whether the lines of a screen's text that open with this are exactly these, in
#	this order - the way the other screen tests compare what a sheet states.
func _states(text: String, opening: String, lines: Array) -> bool:
	var said = []
	for line in text.split("\n", false):
		if line.begins_with(opening):
			said.append(line)
	return str(said) == str(lines)


# A module with a room holding two people: one the module gives numbers to and
#	one it says nothing about, a fight space for each, the space the warden's
#	fight returns to with a wound on it, and the room again beyond that. A
#	conflict is started by arriving at a space whose action starts one, and it
#	returns to the first option the space states.
func _write_module() -> String:
	Directory.new().make_dir_recursive(DIR)
	var doc = {
		"version": "1.0",
		"module": "ConflictTest",
		"system": "OPEND6",
		"regions": [{
			"name": "Testland",
			"description": "A region written for the conflict test.",
			"locations": [{
				"name": "The Crossroads",
				"spaces": [
					{"id": "hub", "action": "ShowText", "action_params": [], "start": true,
						"text": HUB_TEXT,
						"options": [
							{"label": "Draw on the warden", "goto": "warden_fight",
								"requires": {"occupant": "WARDEN"}},
							{"label": "Draw on the stranger", "goto": "stranger_fight",
								"requires": {"occupant": "STRANGER"}},
						],
						"occupants": [
							{"id": "WARDEN", "creature": "nw_warden", "name": "Warden"},
							{"id": "STRANGER", "creature": "nw_stranger"},
						]},
					{"id": "warden_fight", "action": "StartExtendedConflict",
						"action_params": ["WARDEN"],
						"text": "NA",
						"options": [{"label": "NA", "goto": "warden_after"}]},
					{"id": "warden_after", "action": "ShowText", "action_params": [],
						"text": WARDEN_AFTER_TEXT,
						"options": [
							{"label": "Take the stone", "goto": "hurt"},
							{"label": "Back to the crossroads", "goto": "hub"},
						]},
					{"id": "hurt", "action": "DamagePlayer", "action_params": ["1"],
						"text": HURT_TEXT,
						"options": [{"label": "Back to the crossroads", "goto": "hub"}]},
					{"id": "stranger_fight", "action": "StartExtendedConflict",
						"action_params": ["STRANGER"],
						"text": "NA",
						"options": [{"label": "NA", "goto": "hub"}]},
				],
			}],
		}],
		"items": {"item_definitions": []},
		"creatures": {"creature_definitions": [
			{"id": "nw_warden", "name": {"default": "a warden"},
				"fight": {"caps": WARDEN_CAPS, "hp": WARDEN_HP,
					"yields_at": WARDEN_YIELDS_AT,
					"as_written": {"hit_points": 288, "challenge_rating": 48,
						"abilities": {"STR": 15, "DEX": 15, "CON": 15, "INT": 20,
							"WIS": 15, "CHA": 15}}}},
			{"id": "nw_stranger", "name": {"default": "a stranger"}},
		]},
	}
	var file = File.new()
	file.open(MODULE_PATH, File.WRITE)
	file.store_string(JSON.print(doc, "  "))
	file.close()
	return MODULE_PATH


# The character as its system's sheet states it, over the values a conflict
#	draws on: the six values BFRPG writes are left out here, the conversion being
#	under test elsewhere.
func _write_character(name_text: String) -> String:
	var template = CharacterTemplate.new()
	template.id = CharacterDocument.default_id(name_text)
	template.name = name_text
	template.profession = "Fighter"
	template.system = "BFRPG"
	#Every character carries all of the abilities, so the whole backend set is
	#	here, and a document names the set it was converted into (validate).
	for value_name in template.source_backend_abilities:
		var backend = Ability.new()
		backend.name = value_name
		backend.score = _backend_score(value_name)
		template.player_abilities.append(backend)
	var health = Ability.new()
	health.name = "Health"
	health.score = SHEET_HEALTH
	template.player_abilities.append(health)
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
