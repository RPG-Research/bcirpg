#DEATH TEST:
#	Headless test for what the game does when the play-through's hit points are
#	gone: the room says so, everything the room offers is shown and none of it can
#	be done, the space is still where the play is, and the game's own menu is
#	still reachable (Documentation/ScriptsAndState.md §8,
#	CharacterSchema.md q10).
#	Being dead is the state itself and nothing else - character_state.hp at 0 -
#	so there is no "you are dead" space, no flag and no field written for it: a
#	multiplayer game may have another character raise the number again, and this
#	suite checks that the number coming back above 0 is all a revival is.
#	What it checks, playing a module written for the test:
#	  * a living play sees the room's own words and nothing added to them
#	  * the fight's own way out still works when the fight killed the player -
#	    the play is back in the room it fell in, with the death said there
#	  * a blow harder than what is left costs what is left, in a fight and in a
#	    room alike: 0 hit points, never -1
#	  * every option the room offers is still listed, and every one is disabled,
#	    with the reason on it, while the header's own buttons are untouched
#	  * the box beside the play states Health: 0/N
#	  * arriving at a flag space while dead sets no flag, and arriving at a fight
#	    space starts no fight: the space is rendered instead
#	  * the keyboard still has somewhere to go - Tab starts from a control, so
#	    focus falls to the header
#	  * hit points back above 0 render the room as it was, with no death line
#	  * the game's own save states 0, and a play-through loaded from it is dead
#	    still, in the space it fell in
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/death_test.tscn
#	Exits non-zero on failure.

extends Node

const Game_Scene = preload("res://gamePlay/Game.tscn")
const GameSave = preload("res://gamePlay/GameSave.gd")
const CharacterDocument = preload("res://gamePlay/CharacterDocument.gd")
const CharacterTemplate = preload("res://globalScripts/playerCharacterTemplate.gd")
const Ability = preload("res://globalScripts/Char_Ability.gd")

const DIR = "user://death_test"
const MODULE_PATH = DIR + "/Death_Test.json"
const SAVE_PATH = DIR + "/Death_Test_Save.json"

const HUB_TEXT = "A cold hall, with a door on the far side."
const MARK_TEXT = "You scratch a mark into the door."
const HURT_TEXT = "The draft through the hall takes the last of your strength."
const FIGHT_TEXT = "The warden draws."

#The game's own line, as the room says it after its own words: the module never
#	says this, so it is the game's (Game.DEAD_LINE).
const DEAD_LINE = "You are dead."
const DEAD_HINT = "You are dead, so you cannot do this."

#The wound the hall deals, and the blow the fight lands: more than the character
#	has, so what a blow that lands harder than what is left costs is under test
#	(0, not -77).
const OVERKILL = 99

#The person the hall holds and the fight is about, with the numbers the module
#	gives them: enough hit points that the fight the player dies in is not ended
#	by anything but the player's own death.
const WARDEN_HP = 40
const WARDEN_CAPS = {"ST": 50, "AG": 50, "IN": 50, "CO": 50}

#The character: the values a conflict draws on, and a sheet whose Health is what
#	the play-through starts at. More hit points than a fight's own turn can take
#	off, so the death under test is the one dealt outright and not a dice roll.
const BACKEND_ROWS = [["AG", 50], ["CO", 40], ["CH", 50], ["EM", 50], ["IN", 50],
	["MD", 50], ["ME", 50], ["MX", 50], ["PR", 50], ["QU", 50], ["RE", 50],
	["SD", 50], ["ST", 50]]
const SHEET_HEALTH = 22
#Health on the sheet is the character's own value, so the box states it as the
#	most a fight may bring them back to: max(CO, Health).
const SHEET_MAX = 40

#The header's own buttons, in the order the scene states them: the game's menu,
#	which a dead character may still use.
const HEADER_ROW = "Screen/HeaderStrip/HeaderScroll/HeaderMargin/HeaderRow"

var failures = 0
var game = null


func _ready() -> void:
	yield(get_tree(), "idle_frame")
	yield(_run(), "completed")
	get_tree().quit(failures)


func _run() -> void:
	print("--- death test ---")
	var session = get_node("/root/GameCurrent")
	_remove(GameSave.autosave_path())
	_remove(SAVE_PATH)

	var module_path = _write_module()
	var character_path = _write_character("Death Probe")
	session.begin_new_game(module_path, character_path)
	game = yield(_start_game(session), "completed")

	# -- a living play: the room's own words, nothing added, and everything the
	#	room offers still pressable
	_check(not game.character_is_dead(), "a character with hit points left is not dead")
	_check(_text_of(game) == _room_words() and _text_of(game).find(DEAD_LINE) < 0,
		"and the room says its own words and nothing else")
	_check(_all_pressable(game), "with every option the room offers pressable")

	# -- a fight the player dies in: the fight's own way out is the screen the
	#	player was killed on, so it has to keep working. The player's hit points
	#	are spent outright rather than rolled for, because what is under test is
	#	the ending and not the dice.
	_press(game, "Draw on the warden")
	yield(get_tree(), "idle_frame")
	var fight = game.active_conflict
	_check(fight != null, "the room can still start a fight while the play is alive")
	_to_pc_turn()
	_check(_has_option(game, "Attack"), "which waits for the player's own turn")
	fight.pc_stats.take_damage(OVERKILL)
	_check(int(game.character_state.get("hp", -1)) == 0,
		"a blow harder than what is left costs what is left: 0 hit points, not fewer")
	_check(game.character_is_dead(), "which is what being dead is")
	_press(game, "Move")
	yield(get_tree(), "idle_frame")
	_check(_has_option(game, "End turn"),
		"the fight's own turn still runs while the player is dead")
	_press(game, "End turn")
	yield(get_tree(), "idle_frame")
	_press(game, "Continue")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game).find("You are defeated") >= 0,
		"and the fight the player died in says so and stops")
	_check(_has_option(game, "Continue"),
		"with its own way out still on the screen - a dead player is not trapped in the fight")
	_press(game, "Continue")
	yield(get_tree(), "idle_frame")

	# -- back in the room, dead: the room's words, then the game's
	_check(game.active_conflict == null and str(game.current_space.locale_name) == "hub",
		"the fight's way out returns the play to the room it fell in")
	_check(_text_of(game) == _room_words() + "\n" + DEAD_LINE,
		"and the room's own words are followed by the game's own line: the play is dead")
	_check(_labels(game) == ["Mark the door", "Draw on the warden", "Stand in the draft"],
		"nothing the room offered has been taken off the screen")
	_check(_all_disabled(game),
		"and every one of them is disabled, so a dead character can do none of it")
	_check(_hint_of(game, "Draw on the warden") == DEAD_HINT,
		"with the reason on the option itself")
	_check(_states(game.charSheet.text, "Health", ["Health: 0/%d" % SHEET_MAX]),
		"while the box beside the play states 0 hit points")
	_check(_any_header_button_pressable(game),
		"and the game's own header buttons are untouched")
	#Tab needs a focused control to start from, and every option has left the
	#	keyboard's path: focus has to land on the header instead. Deferred, so it
	#	is read a frame later.
	yield(get_tree(), "idle_frame")
	_check(_first_header_button(game).has_focus(),
		"and the keyboard's focus falls to the header, so Tab and Enter still reach the game's menu")

	# -- a dead character's arrival: the space is rendered and its own action is
	#	not run. Asked of change_node directly, because that is the way the game
	#	itself arrives anywhere with a dead character (the way back from a fight,
	#	Game._on_conflict_finished) - a room's own options are all disabled.
	game.change_node("mark")
	yield(get_tree(), "idle_frame")
	_check(str(game.current_space.locale_name) == "mark",
		"a dead character arriving at a space renders it")
	_check(not game.flags.has("BeenMarked"),
		"and the flag that space sets is not set: a dead character does nothing on arrival")
	_check(_text_of(game) == MARK_TEXT + "\n" + DEAD_LINE,
		"the space's own words followed by the game's, as in the room")
	_check(_all_disabled(game) and not _labels(game).empty(),
		"with its own options shown disabled")
	game.change_node("fight")
	yield(get_tree(), "idle_frame")
	_check(game.active_conflict == null,
		"and a dead character arriving at a fight space starts no fight")
	_check(str(game.current_space.locale_name) == "fight",
		"the fight's own space being what is on screen")

	# -- the wound a room deals: the hall's own draft, which is more than the
	#	character has left. The play is put back on its feet first, so the wound
	#	is what ends it.
	game.character_state["hp"] = SHEET_HEALTH
	game.show_space(game.current_space)
	yield(get_tree(), "idle_frame")
	_check(not game.character_is_dead(), "hit points back above 0 are a revival")
	_check(_text_of(game) == FIGHT_TEXT,
		"and the space renders as it did, with no death line")
	_check(_all_pressable(game), "and the options it offers are pressable again")
	_press(game, "Leave the fight")
	yield(get_tree(), "idle_frame")
	_check(str(game.current_space.locale_name) == "hub" and _text_of(game) == _room_words(),
		"a revived character walks the module as any living one does")
	_press(game, "Stand in the draft")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == HURT_TEXT + "\n" + DEAD_LINE,
		"a room whose own words wound the character says so, and then that the play is dead")
	_check(int(game.character_state.get("hp", -1)) == 0,
		"and the wound that takes the last hit point leaves exactly 0")
	_check(_all_disabled(game), "with the room's own options disabled")

	# -- the save: death is the state, so the save already says it
	var saved = game.get_save_state("Death Test")
	_check(saved.ok and int(saved.doc.get("character_state", {}).get("hp", -1)) == 0,
		"the game's own save states the hit points a dead play-through has: 0")
	var written = GameSave.save_to(SAVE_PATH, saved.doc)
	_check(written.ok, "and writes")
	if written.ok:
		game.load_game_save(SAVE_PATH)
		yield(get_tree(), "idle_frame")
		_check(game.character_is_dead(),
			"a play-through loaded from it is dead still, with nothing written for a death to read")
		_check(str(game.current_space.locale_name) == "hurt",
			"in the space it fell in")
		_check(_text_of(game) == HURT_TEXT + "\n" + DEAD_LINE,
			"which says its own words and then the game's")
		_check(_all_disabled(game), "and offers nothing a dead character can do")

	# -- a character whose own sheet states no hit points: they have none to have
	#	spent, so the game states no death for them. That is what the other suites'
	#	probe characters are - a character written for a test of people moving or
	#	rooms being read - and freezing them where they stand would be a death said
	#	over a Health row their sheet never had.
	_zero_sheet_health(game)
	game.character_state["hp"] = 0
	game.show_space(game.current_space)
	yield(get_tree(), "idle_frame")
	_check(not game.character_is_dead(),
		"a character whose sheet states no hit points is not dead")
	_check(_text_of(game) == _room_words() and _all_pressable(game),
		"so the room is offered to them as it always was, with no death stated")

	session.end_session()
	_remove(GameSave.autosave_path())
	_remove(SAVE_PATH)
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


func _all_disabled(target) -> bool:
	var options = target.options_container.get_children()
	if options.empty():
		return false
	for option in options:
		if not option.disabled:
			return false
	return true


func _all_pressable(target) -> bool:
	var options = target.options_container.get_children()
	if options.empty():
		return false
	for option in options:
		if option.disabled:
			return false
	return true


func _hint_of(target, label: String) -> String:
	for option in target.options_container.get_children():
		if str(option.words()) == label:
			return str(option.hint_tooltip)
	return ""


func _first_header_button(target) -> Control:
	var row = target.get_node(HEADER_ROW)
	for button in row.get_children():
		if button is Control and not button.disabled:
			return button
	return null


func _any_header_button_pressable(target) -> bool:
	return _first_header_button(target) != null


func _text_of(target) -> String:
	return str(target.current_text.get_child(0).text)


# The room's own words: what a space says by itself, with the people and things
#	in it built from its records. The game's own line about being dead is added to
#	this by show_space and is not part of it, which is what the checks below are
#	about.
func _room_words() -> String:
	return game.space_text(game.current_space)


# Take the hit points off the character's own sheet, the way a character written
#	without a Health row has none: what the sheet states is the character's, and
#	what the play-through has spent is the game's (character_state).
func _zero_sheet_health(target) -> void:
	for cap in get_node("/root/PlayerCharacter").pc.sheet_values():
		if str(cap.name).to_upper() == "HEALTH":
			cap.score = 0


# Whether the lines of a screen's text that open with this are exactly these, in
#	this order - the way the other screen tests compare what a sheet states.
func _states(text: String, opening: String, lines: Array) -> bool:
	var said = []
	for line in text.split("\n", false):
		if line.begins_with(opening):
			said.append(line)
	return str(said) == str(lines)


# A module with one hall, a door to mark (a flag), a space whose own words wound
#	the player, and a fight space: the four ways the play-through's state is
#	changed, so a dead character can be walked at each of them.
func _write_module() -> String:
	Directory.new().make_dir_recursive(DIR)
	var doc = {
		"version": "1.0",
		"module": "DeathTest",
		"system": "BFRPG",
		"regions": [{
			"name": "Testland",
			"description": "A region written for the death test.",
			"locations": [{
				"name": "The Cold Hall",
				"spaces": [
					{"id": "hub", "action": "ShowText", "action_params": [], "start": true,
						"text": HUB_TEXT,
						"options": [
							{"label": "Mark the door", "goto": "mark"},
							{"label": "Draw on the warden", "goto": "fight",
								"requires": {"occupant": "WARDEN"}},
							{"label": "Stand in the draft", "goto": "hurt"},
						],
						"occupants": [
							{"id": "WARDEN", "creature": "nw_warden", "name": "Warden"},
						]},
					{"id": "mark", "action": "SetFlag", "action_params": ["BeenMarked", "1"],
						"text": MARK_TEXT,
						"options": [{"label": "Back to the hall", "goto": "hub"}]},
					{"id": "hurt", "action": "DamagePlayer", "action_params": [str(OVERKILL)],
						"text": HURT_TEXT,
						"options": [{"label": "Back to the hall", "goto": "hub"}]},
					{"id": "fight", "action": "StartExtendedConflict",
						"action_params": ["WARDEN"],
						"text": FIGHT_TEXT,
						"options": [{"label": "Leave the fight", "goto": "hub"}]},
				],
			}],
		}],
		"items": {"item_definitions": []},
		"creatures": {"creature_definitions": [
			{"id": "nw_warden", "name": {"default": "a warden"},
				"fight": {"caps": WARDEN_CAPS, "hp": WARDEN_HP}},
		]},
	}
	var file = File.new()
	file.open(MODULE_PATH, File.WRITE)
	file.store_string(JSON.print(doc, "  "))
	file.close()
	return MODULE_PATH


# The character as its system's sheet states it, over the values a conflict
#	draws on.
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
