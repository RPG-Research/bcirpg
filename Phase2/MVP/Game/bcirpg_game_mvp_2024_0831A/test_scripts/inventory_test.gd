#INVENTORY TEST:
#	Headless test for what a character carries and what it does for them
#	(ItemSchemas.md §5, ScriptsAndState.md §9): the module's provisions becoming
#	the play-through's own things, taking one out of a room and out of a chest,
#	the page that says what is carried, putting a thing down in the room the
#	character stands in, drinking a potion, wearing a shield, and the two tallies
#	a fight rolls reading what is worn.
#	The character is the test's own (BFRPG, fifty percentiles and a Health of
#	22), the module is written for the test, and every check is on what the game
#	does with them:
#	  * a new game lays out one of the play's own things per provision, a
#	    container's contents kept inside it, and the room reads them out
#	  * what the module marked a player's to carry off is offered a Take and what
#	    it left as furniture is not
#	  * Take moves the record from the world's instances to the character's
#	    inventory, Drop moves it back into the room the character is standing in,
#	    and a carried thing states no placement of its own
#	  * the Inventory option appears with the character's first thing and opens a
#	    page the keyboard walks, drawn from the same options list as the room's
#	  * the tallies a fight rolls are the character's own plus what is worn, and
#	    wearing a thing writes nothing into the sheet
#	  * a use heals no further than health_max(), spends a pool, is refused with
#	    its own empty words where the pool cannot pay, and takes the thing with it
#	    when the last charge goes - and a use that is the thing's own last takes
#	    the thing with no pool to count at all, which is what the converter writes
#	    for a potion it met inside a chest
#	  * a save and a load bring back the world's instances, what is carried, the
#	    equipped flag, the charges spent and the hit points - and a loaded save
#	    does not lay the module's provisions out again
#	  * a thing carried off a module is read by the copy it took with it - its
#	    name, its words, its uses and what it is worth in a fight - so the same
#	    thing reads the same in a module that has never heard of it, which is §5's
#	    portability and what a character carrying their own items means
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/inventory_test.tscn
#	Exits non-zero on failure.

extends Node

const Game_Scene = preload("res://gamePlay/Game.tscn")
const GameSave = preload("res://gamePlay/GameSave.gd")
const CharacterDocument = preload("res://gamePlay/CharacterDocument.gd")
const CharacterTemplate = preload("res://globalScripts/playerCharacterTemplate.gd")
const Ability = preload("res://globalScripts/Char_Ability.gd")
const PcConflictStats = preload("res://gamePlay/conflict/PcConflictStats.gd")
const ItemProjection = preload("res://gamePlay/ItemProjection.gd")

const DIR = "user://inventory_test"
const MODULE_PATH = DIR + "/Inventory_Test.json"
const SAVE_PATH = DIR + "/carry_save.json"
const THIN_PATH = DIR + "/thin_save.json"
#A second module the play arrives in with things carried from the first: the same
#	place names, so a save written in the test's own module restores into it, and
#	no items at all.
const ELSEWHERE_ID = "InventoryTestElsewhere"
const ELSEWHERE_MODULE_PATH = DIR + "/Inventory_Test_Elsewhere.json"
const ELSEWHERE_PATH = DIR + "/elsewhere_save.json"

const ROOM_TEXT = "A room with things in it."
const YARD_TEXT = "A bare yard."
const ELSEWHERE_TEXT = "A bare room in another module."
const SEE_LINE = "You can see: "
const CARRY_LINE = "You are carrying: "
#What the room holds at the moments it is read out as the play empties it: all
#	six provisions, the same less the lantern that was taken, and the same again
#	less the scroll, which is carried off before the lantern is put down.
const ROOM_HOLDS = SEE_LINE + "a lantern, a door, a chest, a shield, a blade and a scroll."
const ROOM_HOLDS_LESS_LANTERN = SEE_LINE + "a door, a chest, a shield, a blade and a scroll."
const ROOM_HOLDS_AFTER_THE_SCROLL = SEE_LINE + "a door, a chest, a shield and a blade."
#And what the save left standing in the room: the door and the chest, the sword,
#	the shield and the scroll having been carried off and the lantern put down in
#	the yard.
const HUB_AT_THE_SAVE = SEE_LINE + "a door and a chest."

#The character the play is made with: the values a conflict draws on, and the
#	sheet's own Health, which is what the play-through starts at.
const BACKEND_ROWS = [["AG", 50], ["CO", 40], ["CH", 50], ["EM", 50], ["IN", 50],
	["MD", 50], ["ME", 50], ["MX", 50], ["PR", 50], ["QU", 50], ["RE", 50],
	["SD", 50], ["ST", 50]]
const SHEET_HEALTH = 22
#What a wound may be healed back to: the sheet's CO, which is its own ceiling and
#	above the Health the play-through starts at (playerCharacterTemplate.health_max)
const HEALTH_MAX = 40
const ST = 50
const AG = 50
const ME = 50
#What the module's shield states: a weapon aspect and an equip aspect, which is
#	the pair §5 says one thing projects onto
const SHIELD_ATTACK = 3
const SHIELD_DEFENSE = 2
#The pool the potion's uses draw on, and what each of them costs: one charge for
#	a sip, the whole of it for a drain, which is the use the pool cannot always pay
const POTION_MAX = 3
const SIP_COST = 1
const DRAIN_COST = 3

var failures = 0
var game = null


func _ready() -> void:
	yield(get_tree(), "idle_frame")
	yield(_run(), "completed")
	get_tree().quit(failures)


func _run() -> void:
	print("--- inventory test ---")
	var session = get_node("/root/GameCurrent")
	_remove(GameSave.autosave_path())
	_remove(SAVE_PATH)
	_remove(THIN_PATH)

	var module_path = _write_module()
	var character_path = _write_character("Carry Probe")
	session.begin_new_game(module_path, character_path)
	game = yield(_start_game(session), "completed")

	# -- the opening room: the module's provisions are the play's own things
	var laid_out = _records_in("hub")
	_check(laid_out.size() == 6,
		"a new game lays out one of the play's own things per provision the room states")
	_check(_records_in("yard").empty(),
		"in the room the module placed it and in no other")
	var lantern = _thing_in(laid_out, "lantern")
	_check(str(lantern.get("id", "")) != "" and \
			str(lantern.get("placement", {}).get("space", "")) == "hub",
		"each with a name of the play's own and the placement the module gave it")
	var chest = _thing_in(laid_out, "chest")
	_check(_inside(chest).size() == 3,
		"and what a container starts with is kept inside it, one record per thing the module put there")
	_check(_inside(chest).size() == 3 and not _inside(chest)[0].has("placement"),
		"with no placement of their own, the chest being where they are")
	_check(str(_inside(chest)[0].get("charges_current", -1)) == str(POTION_MAX),
		"and a pool of the charges its definition states, taken when the play laid it out")
	_check(_text_of(game).find(ROOM_HOLDS) >= 0,
		"so the room reads out what the play holds there, in the order the module states it")

	# -- what a room offers to be taken, and what it does not
	_check(_has_option(game, "Take a lantern") and _has_option(game, "Take a shield"),
		"a thing the module marked a player's to carry off is offered as one to take")
	_check(not _has_option(game, "Take a door") and not _has_option(game, "a door"),
		"while what the module left as furniture is offered nothing of the kind")
	_check(not _has_option(game, "Inventory"),
		"and a room is not one option longer for a character with empty hands")

	# -- taking it out of the room
	_press(game, "Take a lantern")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == "You take a lantern.",
		"taking a thing says so in the game's own words")
	_press(game, "Back")
	yield(get_tree(), "idle_frame")
	_check(_thing_in(_records_in("hub"), "lantern").empty(),
		"and it is no longer one of the things lying in the room")
	var carried = _thing_in(_inventory(), "lantern")
	_check(carried.size() != 0, "it is what the character carries")
	_check(carried.size() != 0 and not carried.has("placement"),
		"with no placement of its own, the character being the container")
	var kept = carried.get("snapshot")
	_check(typeof(kept) == TYPE_DICTIONARY and
		str(kept.get("name", {}).get("default", "")) == "a lantern" and
		str(carried.get("source_module", "")) == "InventoryTest",
		"and taking the module's own definition of it with it, which is §5's snapshot - the copy a thing is read by once it has left")
	_check(_text_of(game).find(ROOM_HOLDS_LESS_LANTERN) >= 0,
		"the room no longer says it is here")
	_check(not _has_option(game, "Take a lantern"), "nor offers it again")
	_check(_has_option(game, "Inventory"),
		"while it now offers the character's own page, in the room's own list")

	# -- the page: what is carried, and the keyboard on it
	_press(game, "Inventory")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == CARRY_LINE + "a lantern.",
		"the Inventory option opens a page saying what the character is carrying")
	_check(_has_option(game, "Drop a lantern"), "with what can be done with it")
	_check(_focus_is_an_option(),
		"and the keyboard is on the page's own options, as it is on the room's")
	_check(_has_option(game, "Back"), "with the way back to the room")
	_press(game, "Back")
	yield(get_tree(), "idle_frame")

	# -- taking it out of a chest, which is a holder one noun in
	_press(game, "a chest")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == "A chest with things in it.",
		"a thing the module wrote a description for is offered as itself, and looking at it says what the module wrote")
	_press(game, "Open")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game).find("You open a chest.") == 0,
		"opening it is answered in the game's words where the module wrote none")
	_check(_text_of(game).find(SEE_LINE + "a potion, a ring and a flask.") >= 0,
		"and reads out what is inside it, as the room reads out what is in it")
	_check(_has_option(game, "Take a ring"),
		"offering each thing the module said a player may carry off")
	_press(game, "Take a ring")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == "You take a ring.", "and taking one out of it says so")
	_check(_inside(_thing_in(_records_in("hub"), "chest")).size() == 2,
		"the chest the player was looking in holding one thing fewer")
	_check(_thing_in(_inventory(), "ring").size() != 0,
		"and the ring being what the character carries")
	_press(game, "Back")
	yield(get_tree(), "idle_frame")

	# -- a thing with verbs of its own: a page listing them, and Take among them
	_press(game, "a chest")
	yield(get_tree(), "idle_frame")
	_press(game, "Open")
	yield(get_tree(), "idle_frame")
	_press(game, "a potion")
	yield(get_tree(), "idle_frame")
	_check(_has_option(game, "Sip") and _has_option(game, "Take"),
		"a thing with a use of its own is offered by name, and its page lists the module's verbs and the game's")
	_press(game, "Take")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == "You take a potion." and _inside(_thing_in(_records_in("hub"), "chest")).size() == 1,
		"and the module's own potion comes out of the chest into the character's hands")
	_press(game, "Back")
	yield(get_tree(), "idle_frame")

	# -- a use: healing no further than the sheet's own ceiling, and spending
	game.character_state["hp"] = HEALTH_MAX - 2
	_press(game, "Inventory")
	yield(get_tree(), "idle_frame")
	_press(game, "a potion")
	yield(get_tree(), "idle_frame")
	_check(_has_option(game, "Sip") and _has_option(game, "Drain") and _has_option(game, "Drop"),
		"a carried thing offers its own uses and what the holder lets be done with it")
	_press(game, "Sip")
	yield(get_tree(), "idle_frame")
	_check(str(_thing_in(_inventory(), "potion").get("charges_current", -1)) == str(POTION_MAX - SIP_COST),
		"drinking one spends one of the pool the definition states")
	_check(_text_of(game) == "You sip a potion and feel steadier.",
		"and answers with the module's own words for the use coming off")
	_check(int(game.character_state.get("hp", -1)) == HEALTH_MAX,
		"the wound it heals is no more than the sheet's own ceiling, being asked at the moment it is spent")
	_check(_states(game.charSheet.text, "Health", ["Health: %d/%d" % [HEALTH_MAX, HEALTH_MAX]]),
		"which the box beside the play states, as it states a fight's own spending")
	_press(game, "Back")
	yield(get_tree(), "idle_frame")

	# -- a use the pool cannot pay for: the module's empty words, and nothing spent
	game.character_state["hp"] = 5
	_press(game, "Inventory")
	yield(get_tree(), "idle_frame")
	_press(game, "a potion")
	yield(get_tree(), "idle_frame")
	_press(game, "Drain")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == "There is not enough left in a potion.",
		"a use the pool cannot pay for is refused with the module's own words for it")
	_check(int(game.character_state.get("hp", -1)) == 5 and \
			str(_thing_in(_inventory(), "potion").get("charges_current", -1)) == str(POTION_MAX - SIP_COST),
		"with nothing healed and nothing spent")
	_press(game, "Back")
	yield(get_tree(), "idle_frame")

	# -- and the last charge takes the thing with it
	_press(game, "Inventory")
	yield(get_tree(), "idle_frame")
	_press(game, "a potion")
	yield(get_tree(), "idle_frame")
	_press(game, "Sip")
	yield(get_tree(), "idle_frame")
	_check(int(game.character_state.get("hp", -1)) != 5,
		"a use the pool can still pay for heals the character")
	_press(game, "Back")
	yield(get_tree(), "idle_frame")
	_press(game, "Inventory")
	yield(get_tree(), "idle_frame")
	_press(game, "a potion")
	yield(get_tree(), "idle_frame")
	_press(game, "Sip")
	yield(get_tree(), "idle_frame")
	_check(_thing_in(_inventory(), "potion").empty(),
		"and the thing whose last charge has gone is gone with it")
	_press(game, "Back")
	yield(get_tree(), "idle_frame")

	# -- a thing with a verb and no pool of its own: nothing counts it, so nothing runs out
	_press(game, "a scroll")
	yield(get_tree(), "idle_frame")
	_check(_has_option(game, "Read") and _has_option(game, "Take"),
		"a thing with several verbs is offered by its name, and its page lists them all")
	_press(game, "Take")
	yield(get_tree(), "idle_frame")
	_press(game, "Back")
	yield(get_tree(), "idle_frame")
	_press(game, "Inventory")
	yield(get_tree(), "idle_frame")
	_check(_has_option(game, "a scroll"),
		"which is the name it is offered under where it is carried, the two buttons saying it once")
	_press(game, "a scroll")
	yield(get_tree(), "idle_frame")
	_press(game, "Read")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == "You read the scroll aloud.",
		"a thing with no pool of its own answers with its use's words")
	_press(game, "Back")
	yield(get_tree(), "idle_frame")
	_press(game, "Inventory")
	yield(get_tree(), "idle_frame")
	_press(game, "a scroll")
	yield(get_tree(), "idle_frame")
	_press(game, "Read")
	yield(get_tree(), "idle_frame")
	_check(_thing_in(_inventory(), "scroll").size() != 0,
		"and is still there after being asked twice, nothing counting it")
	_press(game, "Back")
	yield(get_tree(), "idle_frame")

	# -- a use that is the thing's own last: the drink takes the flask with it
	_press(game, "Back")
	yield(get_tree(), "idle_frame")
	_press(game, "a chest")
	yield(get_tree(), "idle_frame")
	_press(game, "Open")
	yield(get_tree(), "idle_frame")
	_press(game, "a flask")
	yield(get_tree(), "idle_frame")
	_check(_has_option(game, "Drink") and _has_option(game, "Take"),
		"a thing the converter gave a verb for, and no pool and no words with it, offers that verb")
	_press(game, "Take")
	yield(get_tree(), "idle_frame")
	_press(game, "Back")
	yield(get_tree(), "idle_frame")
	_press(game, "Back")
	yield(get_tree(), "idle_frame")
	_press(game, "Inventory")
	yield(get_tree(), "idle_frame")
	_press(game, "a flask")
	yield(get_tree(), "idle_frame")
	_press(game, "Drink")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == "You drink a flask.",
		"drinking it is answered in the game's words, the definition writing none for it")
	_check(_thing_in(_inventory(), "flask").empty(),
		"and the thing a use spends is spent by it, no pool having to run out first")
	_press(game, "Back")
	yield(get_tree(), "idle_frame")
	_check(not _has_option(game, "a flask"),
		"so there is nothing left to ask a second time, the page having stopped listing it")
	_press(game, "Back")
	yield(get_tree(), "idle_frame")

	# -- putting a thing down: in the room the character is standing in
	_press(game, "Out to the yard")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == YARD_TEXT, "the character can walk out of the room")
	_press(game, "Inventory")
	yield(get_tree(), "idle_frame")
	_press(game, "Drop a lantern")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == "You put a lantern down." and _thing_in(_inventory(), "lantern").empty(),
		"putting a carried thing down takes it out of the character's hands")
	_check(str(_thing_in(_records_in("yard"), "lantern").get("placement", {}).get("space", "")) == "yard",
		"and leaves it standing in the room the character is in, not the one it was taken from")
	_press(game, "Back")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game).find(SEE_LINE + "a lantern.") >= 0,
		"which the room it was put down in now says is here")
	_press(game, "Back inside")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game).find(ROOM_HOLDS_AFTER_THE_SCROLL) >= 0,
		"while the room it came from says nothing about it")

	# -- wearing a thing: the tallies a fight rolls, and nothing written into the sheet
	var sheet_before = _sheet()
	_press(game, "Take a blade")
	yield(get_tree(), "idle_frame")
	_press(game, "Back")
	yield(get_tree(), "idle_frame")
	_press(game, "Take a shield")
	yield(get_tree(), "idle_frame")
	_press(game, "Back")
	yield(get_tree(), "idle_frame")
	_press(game, "Inventory")
	yield(get_tree(), "idle_frame")
	_check(_has_option(game, "a shield") and _has_option(game, "a blade"),
		"a thing with more than one thing to do with it is offered by name")
	_press(game, "a shield")
	yield(get_tree(), "idle_frame")
	_check(_has_option(game, "Equip") and _has_option(game, "Drop"),
		"and a thing the module gave an equip aspect to can be readied there")
	_press(game, "Equip")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == "You ready a shield.", "wearing a thing says so")
	_check(bool(_thing_in(_inventory(), "shield").get("equipped", false)),
		"and the flag is written on the instance, which is what the play asks")
	_check(_sheet() == sheet_before,
		"and the character's sheet is exactly as it was: what is worn is derived, never written")
	_press(game, "Back")
	yield(get_tree(), "idle_frame")

	# -- what a fight reads: the character's own tallies with nothing worn, and
	#	with the shield and the blade on
	var bare = PcConflictStats.new(game.pSingleton.pc, game.character_state, [])
	_check(bare.attack_percent() == ST and bare.defence_percent() == AG,
		"a fight with nothing handed over rolls the character's own Strength and Agility, as it did before things could be worn")
	_check(bare.has_value("shield_defense") == false,
		"and knows no capability a thing carries")
	_press(game, "Inventory")
	yield(get_tree(), "idle_frame")
	_press(game, "a blade")
	yield(get_tree(), "idle_frame")
	_press(game, "Equip")
	yield(get_tree(), "idle_frame")
	_check(_sheet() == sheet_before, "and a second thing worn writes nothing either")
	var worn = PcConflictStats.new(game.pSingleton.pc, game.character_state,
		game._worn_values())
	_check(worn.has_value("shield_defense"),
		"a fight reads a worn thing's defence by the name §5's suffix gives it")
	_check(worn.defence_percent() == AG + SHIELD_DEFENSE,
		"its defence tally being the character's Agility plus the shield's own number")
	_check(worn.attack_percent() == ST + SHIELD_ATTACK + ME,
		"and its attack tally the character's Strength plus what is held: the shield's own adjustment and the blade's score, which is the character's own skill at it")
	#A thing worn that cannot be worn is not worn: `equip` is what says the kind has
	#	a place on the body, so a record that says this copy is in one anyway - a
	#	file written by hand, or one saved before the form asked the two together -
	#	is worth nothing to a fight. Play cannot reach this state (Equip is offered
	#	only where the aspect is, Game._holder_verbs), which is why it is asked of
	#	the projection itself rather than by pressing anything.
	var loose_blade = {"id": "loose_blade", "name": {"default": "a loose blade"},
		"aspects": {"weapon": {"damage_modifier": SHIELD_ATTACK}}}
	_check(ItemProjection.project(loose_blade, {"equipped": true}, game.pSingleton.pc).empty(),
		"a weapon with no place to be worn in projects nothing, however its record reads")
	_check(ItemProjection.project(loose_blade, {}, game.pSingleton.pc).empty(),
		"and one that is not worn projects nothing either")
	var held_blade = {"id": "held_blade",
		"aspects": {"weapon": {"damage_modifier": SHIELD_ATTACK},
			"equip": {"slot": "hand"}}}
	var held_caps = ItemProjection.project(held_blade, {"equipped": true}, game.pSingleton.pc)
	_check(held_caps.size() == 2 and str(held_caps[0].name) == "held_blade" and
		held_caps[0].attack and int(held_caps[0].modifier) == SHIELD_ATTACK and
		held_caps[1].defend,
		"while the same weapon with a place to be worn in projects both capabilities, worn")
	_press(game, "Back")
	yield(get_tree(), "idle_frame")

	# -- and the fight itself rolls them
	#The wound the play-through carries into the fight is set, as the conflict
	#	test sets it too: what is under test is the tallies the roll is made with.
	game.character_state["hp"] = HEALTH_MAX
	_press(game, "Draw on the warden")
	yield(get_tree(), "idle_frame")
	var fight = game.active_conflict
	_check(fight != null, "the room can still start a fight with things being worn")
	_check(fight != null and fight.pc_stats.defence_percent() == AG + SHIELD_DEFENSE and \
			fight.pc_stats.attack_percent() == ST + SHIELD_ATTACK + ME,
		"and the fight it starts is fought with the tallies what is worn makes")
	_to_pc_turn()
	_check(_has_option(game, "Attack"), "the fight waits for the player's own turn")
	_press(game, "Attack")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game).find("[Attack] PC") >= 0,
		"and the attack it rolls is the attack as a stat")
	_press(game, "Flee")
	yield(get_tree(), "idle_frame")
	_press(game, "Continue")
	yield(get_tree(), "idle_frame")
	_check(game.active_conflict == null and str(game.current_space.locale_name) == "hub",
		"the fight can be left, and the room is where it leaves the player")

	# -- the save: what is carried, what is worn, what is spent and what is left
	var instances_before = JSON.print(game.instances)
	var inventory_before = JSON.print(_inventory())
	var hp_before = int(game.character_state.get("hp", -1))
	var saved = game.get_save_state("Inventory Test")
	_check(saved.ok and GameSave.validate(saved.doc).empty(),
		"the game can be saved with things carried, worn and spent")
	var written = GameSave.save_to(SAVE_PATH, saved.doc)
	_check(written.ok, "and writes")
	if written.ok:
		#Something is put down between the save and the load, so a load that did
		#	not restore the world's things would show it standing in the room.
		_press(game, "Inventory")
		yield(get_tree(), "idle_frame")
		_press(game, "Drop a ring")
		yield(get_tree(), "idle_frame")
		game.load_game_save(SAVE_PATH)
		yield(get_tree(), "idle_frame")
		_check(JSON.print(game.instances) == instances_before,
			"a loaded save brings back the things standing in the world exactly as they were")
		_check(JSON.print(_inventory()) == inventory_before,
			"and what the character carries, with the charges spent and the flag that says what is worn")
		_check(bool(_thing_in(_inventory(), "shield").get("equipped", false)),
			"which is the thing that was readied")
		_check(int(game.character_state.get("hp", -1)) == hp_before,
			"and the play-through's hit points, which are not the character's sheet")
		_check(_records_in("hub").size() == 2 and _records_in("yard").size() == 1,
			"the module's provisions not laid out again over what the save holds")
		_check(_has_option(game, "Take a blade") == false,
			"so a thing the play already took is not on offer a second time")
		_check(_text_of(game).find(HUB_AT_THE_SAVE) >= 0,
			"and the room reads out what the save left standing in it")

	# -- a save that holds no instances: nothing is laid out to replace them
	var thin = saved.doc.duplicate(true)
	thin["instances"] = []
	var thin_written = GameSave.save_to(THIN_PATH, thin)
	_check(thin_written.ok, "a save written with no instances in it is accepted")
	if thin_written.ok:
		game.load_game_save(THIN_PATH)
		yield(get_tree(), "idle_frame")
		_check(game.instances.empty() and _text_of(game).find(SEE_LINE) < 0,
			"and loading it leaves the world holding nothing, the module's provisions not standing in for what the save does not have")

	# -- what a character carries into a module that has never heard of it: the
	#	copies they took with them are the whole of what their things are (ItemSchemas.md
	#	§5's Portability), which is what a character who owns their own items means
	var elsewhere_path = _write_elsewhere_module()
	var elsewhere = saved.doc.duplicate(true)
	elsewhere["module"] = {"id": ELSEWHERE_ID, "path": elsewhere_path, "version": "1.0"}
	elsewhere["instances"] = []
	var moved = GameSave.save_to(ELSEWHERE_PATH, elsewhere)
	_check(moved.ok, "a save carries a character's things into a module that holds none of them")
	if moved.ok:
		var carried_before = JSON.print(_inventory())
		game.load_game_save(ELSEWHERE_PATH)
		yield(get_tree(), "idle_frame")
		_check(game._item_definition("scroll").empty() and
			game._item_definition("shield").empty(),
			"the module the play is standing in now defines none of the things it is carrying")
		_check(JSON.print(_inventory()) == carried_before,
			"which came through the load exactly as they were, copies and worn flags and all")
		_press(game, "Inventory")
		yield(get_tree(), "idle_frame")
		_check(_has_option(game, "a scroll") and _has_option(game, "a shield"),
			"and are still offered by the names their copies give them")
		_press(game, "a scroll")
		yield(get_tree(), "idle_frame")
		_check(_text_of(game) == "A scroll of the test's own.",
			"described by the copy, where this module has nothing to say about it")
		_check(_has_option(game, "Read"), "with the use the copy kept")
		_press(game, "Read")
		yield(get_tree(), "idle_frame")
		_check(_text_of(game) == "You read the scroll aloud.",
			"answered in the same words the module it came from wrote")
		_press(game, "Back")
		yield(get_tree(), "idle_frame")
		var elsewhere_worn = PcConflictStats.new(game.pSingleton.pc, game.character_state,
			game._worn_values())
		_check(elsewhere_worn.has_value("shield_defense") and
			elsewhere_worn.attack_percent() == ST + SHIELD_ATTACK + ME and
			elsewhere_worn.defence_percent() == AG + SHIELD_DEFENSE,
			"and still worth in a fight exactly what they were, this module having no other answer about them")

	session.end_session()
	_remove(GameSave.autosave_path())
	_remove(SAVE_PATH)
	_remove(THIN_PATH)
	_remove(ELSEWHERE_PATH)
	_remove(elsewhere_path)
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


# Whether the keyboard is on one of the options on screen: the list every screen
#	of the play is reached through, the Inventory page included.
func _focus_is_an_option() -> bool:
	var owner = game.get_focus_owner()
	return owner != null and game.options_container.get_children().has(owner)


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


# What the character carries.
func _inventory() -> Array:
	return game.pSingleton.pc.inventory


# The character's sheet as it stands, for comparing one moment with another: the
#	fields a value persists, in the order the definition writes them, both halves
#	of the sheet included so that a change to either is a change here.
func _sheet() -> String:
	var rows = []
	for value in game.pSingleton.pc.sheet_values():
		rows.append(value.to_dict())
	return JSON.print(rows)


# The play's own things standing in one room of the test's module, in the order
#	the play made them.
func _records_in(space_id: String) -> Array:
	var records = []
	for record in game.instances:
		if typeof(record) != TYPE_DICTIONARY:
			continue
		if str(record.get("placement", {}).get("space", "")) == space_id:
			records.append(record)
	return records


# The first record in a list that was made from this definition, or {} where the
#	list holds none.
func _thing_in(records, definition_id: String) -> Dictionary:
	for record in records:
		if typeof(record) == TYPE_DICTIONARY and \
				str(record.get("definition_id", "")) == definition_id:
			return record
	return {}


# What a container's record holds.
func _inside(record: Dictionary) -> Array:
	var contents = record.get("container_contents")
	return contents if typeof(contents) == TYPE_ARRAY else []


# A module written for the test: one room holding a thing to carry off, a thing
#	the module left as furniture, a chest with a potion, a ring and a flask inside
#	it, a shield, a blade and a scroll; a yard with nothing in it, which is where a
#	thing put down is left; and a fight.
func _write_module() -> String:
	Directory.new().make_dir_recursive(DIR)
	var doc = {
		"version": "1.0",
		"module": "InventoryTest",
		"system": "OPEND6",
		"regions": [{
			"name": "Testland",
			"description": "A region written for the inventory test.",
			"locations": [{
				"name": "The Room",
				"spaces": [
					{"id": "hub", "action": "ShowText", "action_params": [], "start": true,
						"text": ROOM_TEXT,
						"options": [
							{"label": "Out to the yard", "goto": "yard"},
							{"label": "Draw on the warden", "goto": "fight",
								"requires": {"occupant": "WARDEN"}},
						],
						"occupants": [
							{"id": "WARDEN", "creature": "nw_warden", "name": "Warden"},
						],
						"provisions": [
							{"id": "lantern", "takeable": true},
							{"id": "door"},
							{"id": "chest", "takeable": false, "contents": [
								{"id": "potion", "takeable": true},
								{"id": "ring", "takeable": true},
								{"id": "flask", "takeable": true},
							]},
							{"id": "shield", "takeable": true},
							{"id": "blade", "takeable": true},
							{"id": "scroll", "takeable": true},
						]},
					{"id": "yard", "action": "ShowText", "action_params": [],
						"text": YARD_TEXT,
						"options": [{"label": "Back inside", "goto": "hub"}]},
					{"id": "fight", "action": "StartExtendedConflict",
						"action_params": ["WARDEN"],
						"text": "NA",
						"options": [{"label": "NA", "goto": "hub"}]},
				],
			}],
		}],
		"items": {"item_definitions": [
			{"id": "lantern", "name": {"default": "a lantern"}},
			{"id": "door", "name": {"default": "a door"}},
			{"id": "chest", "name": {"default": "a chest"},
				"description": {"default": "A chest with things in it."},
				"aspects": {"container": {"slots": 3}},
				"uses": [{"id": "open"}]},
			{"id": "potion", "name": {"default": "a potion"},
				"aspects": {"charges": {"max": POTION_MAX}},
				"uses": [
					{"id": "sip",
						"description": {
							"success": {"default": "You sip a potion and feel steadier."},
							"empty": {"default": "There is not enough left in a potion."}},
						"effect": {"stats": ["Health"],
							"amount": {"raw": "+5", "backend": 5}},
						"consumes": {"charges": SIP_COST}},
					{"id": "drain",
						"description": {
							"success": {"default": "You drain a potion to the last drop."},
							"empty": {"default": "There is not enough left in a potion."}},
						"effect": {"stats": ["Health"],
							"amount": {"raw": "+20", "backend": 20}},
						"consumes": {"charges": DRAIN_COST}},
				]},
			{"id": "ring", "name": {"default": "a ring"}},
			#A thing whose use is the thing's own last, and which states no pool:
			#	what the converter writes for a potion it met inside a chest, where
			#	the source's own numbers are not carried (nwn_to_module.py,
			#	VERBS_BY_KIND). Nothing here says what drinking it does, so the game
			#	answers in its own words - and the drink takes the flask with it.
			{"id": "flask", "name": {"default": "a flask"},
				"uses": [{"id": "drink", "consumes": true}]},
			{"id": "scroll", "name": {"default": "a scroll"},
				"description": {"default": "A scroll of the test's own."},
				"uses": [{"id": "read",
					"description": {"success": {"default": "You read the scroll aloud."}}}]},
			{"id": "shield", "name": {"default": "a shield"},
				"aspects": {
					"weapon": {"damage_modifier": SHIELD_ATTACK},
					"equip": {"slot": "hand",
						"defense": {"raw": "+2", "backend": SHIELD_DEFENSE}}}},
			#A blade is held in a hand, which is what an `equip` aspect states, so
			#	it is a thing that can be readied - and what it is worth in a fight
			#	is its own skill gate's score rather than any number of its own: a
			#	definition with a `weapon` aspect and nothing to be worn in is a
			#	thing nothing can put on, and so one that projects nothing.
			{"id": "blade", "name": {"default": "a blade"},
				"skill_gate": {"skill": "ME", "required_level": {"raw": "1", "backend": 1}},
				"aspects": {
					"weapon": {"damage_modifier": 0},
					"equip": {"slot": "hand",
						"defense": {"raw": "+0", "backend": 0}}}},
		]},
		"creatures": {"creature_definitions": [
			{"id": "nw_warden", "name": {"default": "a warden"},
				"fight": {"caps": {"ST": 65, "AG": 65, "IN": 65, "CO": 65}, "hp": 18}},
		]},
	}
	var file = File.new()
	file.open(MODULE_PATH, File.WRITE)
	file.store_string(JSON.print(doc, "  "))
	file.close()
	return MODULE_PATH


# A second module, standing in for one the play arrives in with things carried
#	from elsewhere: the same place names, so a save written in the test's own
#	module restores into it, and no items at all - so everything the character
#	carries is read by the copy it took with it and by nothing else.
func _write_elsewhere_module() -> String:
	Directory.new().make_dir_recursive(DIR)
	var doc = {
		"version": "1.0",
		"module": ELSEWHERE_ID,
		"system": "OPEND6",
		"regions": [{
			"name": "Testland",
			"description": "A region written for the inventory test.",
			"locations": [{
				"name": "The Room",
				"spaces": [
					{"id": "hub", "action": "ShowText", "action_params": [], "start": true,
						"text": ELSEWHERE_TEXT, "options": []},
				],
			}],
		}],
		"items": {"item_definitions": []},
		"creatures": {"creature_definitions": []},
	}
	var file = File.new()
	file.open(ELSEWHERE_MODULE_PATH, File.WRITE)
	file.store_string(JSON.print(doc, "  "))
	file.close()
	return ELSEWHERE_MODULE_PATH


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
