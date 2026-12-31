#CHARACTER KIT TEST:
#	Headless test for a character who owns their own items (ItemSchemas.md §5's
#	five layers and its Portability, CharacterSchema.md's inventory): a character
#	document whose `inventory` is a starting kit, and what the play makes of a
#	thing the module also defines but the character's copy disagrees with, a thing
#	no module ever held, and a copy written before a copy was the whole
#	definition.
#	The character is the test's own and the module is written for it, and every
#	check is on what the game does with the two:
#	  * a kit reaches the first room as the character's own things: Inventory is
#	    offered, and the page reads each thing by the copy it carries
#	  * the room the module laid out and the character who carries a copy of the
#	    same definition read it differently, each by what it has
#	  * a thing the module also defines is read by the copy where the two
#	    disagree - named, described, asked for its use and valued in a fight by
#	    what it kept, not by what the module says now
#	  * a thing no module holds is read by its copy alone: named, described, worn
#	    and worth what the copy says, with the module holding no such definition
#	  * a copy written as two bare strings, which is what a save made before a copy
#	    was the whole definition carries, still reads - the module answering for
#	    everything the copy does not say
#	  * a use off a copy heals by the copy's own numbers and spends the pool the
#	    record holds where it was carried
#	  * picking a thing up takes the whole definition with it, uses included, and
#	    what it kept is not written again when it is put down and picked up again
#	  * a save and a load bring the kit back as it was, the character's own things
#	    among them and no module of their own
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/character_kit_test.tscn
#	Exits non-zero on failure.

extends Node

const Game_Scene = preload("res://gamePlay/Game.tscn")
const GameSave = preload("res://gamePlay/GameSave.gd")
const CharacterDocument = preload("res://gamePlay/CharacterDocument.gd")
const CharacterTemplate = preload("res://globalScripts/playerCharacterTemplate.gd")
const Ability = preload("res://globalScripts/Char_Ability.gd")
const PcConflictStats = preload("res://gamePlay/conflict/PcConflictStats.gd")

const DIR = "user://character_kit_test"
const MODULE_PATH = DIR + "/Character_Kit_Test.json"
const SAVE_PATH = DIR + "/kit_save.json"

const ROOM_TEXT = "A room with a sword in it."
const SEE_LINE = "You can see: "
const CARRY_LINE = "You are carrying: "
#What the room holds, read by the module: the sword the module placed reads as
#	the module's own bronze one, while the copy the character carries of the same
#	definition reads as their own long sword.
const ROOM_HOLDS = SEE_LINE + "a lantern, a bronze sword and a lucky charm."

const BACKEND_ROWS = [["AG", 50], ["CO", 40], ["ME", 50], ["ST", 50]]
const SHEET_HEALTH = 22
const AG = 50
const ST = 50

#What the module says its sword is worth, and what the character's copy says
#	their own is worth: the copy is what a fight reads.
const MODULE_BLADE_ATTACK = 3
const MODULE_BLADE_DEFENSE = 1
const KIT_BLADE_ATTACK = 5
const KIT_BLADE_DEFENSE = 2
#The ring no module holds, and the charm whose copy is words alone: the module
#	supplies what the charm is worn for, since the copy says nothing about it.
const RING_DEFENSE = 4
const CHARM_DEFENSE = 3
#What the kit's potion states and what its use costs.
const POTION_MAX = 2
const POTION_HEALS = 5

var failures = 0
var game = null


func _ready() -> void:
	yield(get_tree(), "idle_frame")
	yield(_run(), "completed")
	get_tree().quit(failures)


func _run() -> void:
	print("--- character kit test ---")
	var session = get_node("/root/GameCurrent")
	_remove(GameSave.autosave_path())
	_remove(SAVE_PATH)

	var module_path = _write_module()
	var character_path = _write_character("Kit Test")
	var read = CharacterDocument.load_path(character_path)
	_check(read.ok and read.errors.empty(),
		"a character who carries a starting kit is a valid character document")

	session.begin_new_game(module_path, character_path)
	game = yield(_start_game(session), "completed")
	var sheet_before = _sheet()

	# -- the kit reaches the play
	_check(_has_option(game, "Inventory"),
		"a character who starts the game with things in hand is offered their own page in the first room")
	_check(_text_of(game).find(ROOM_HOLDS) >= 0,
		"while the room reads out what the module put there by what the module says")

	# -- the page: each thing read by the copy it carries
	_press(game, "Inventory")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == CARRY_LINE +
		"a long sword, a ghostly ring, a small potion and an old charm.",
		"the page names each thing by the copy it took with it, not by what the module holds")
	_check(_has_option(game, "a long sword") and _has_option(game, "a ghostly ring") and
		_has_option(game, "a small potion") and _has_option(game, "an old charm"),
		"and offers each of them by that name")

	# -- a thing the module also defines, read by the copy
	_press(game, "a long sword")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == "A long sword of your own.",
		"a thing whose copy disagrees with the module is described by the copy")
	_check(_has_option(game, "Swing") and _has_option(game, "Equip") and
		_has_option(game, "Drop"),
		"and its own use is offered beside what the holder lets be done with it")
	_press(game, "Equip")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == "You ready a long sword.",
		"wearing it is answered with the name the copy gives it")
	_check(bool(_thing_in(_inventory(), "sword").get("equipped", false)),
		"and the flag is written on the record the character carries")
	_press(game, "Back")
	yield(get_tree(), "idle_frame")

	# -- a thing no module ever held
	_check(game._item_definition("ghost_ring").empty(),
		"the module playing holds no definition of the ring at all")
	_press(game, "Inventory")
	yield(get_tree(), "idle_frame")
	_press(game, "a ghostly ring")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == "It hums faintly.",
		"so a thing no module defines is still described, by the copy it carries")
	_check(_has_option(game, "Equip"),
		"and can be worn, the copy saying what it is worn for")
	_press(game, "Equip")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == "You ready a ghostly ring.",
		"which it does")
	_press(game, "Back")
	yield(get_tree(), "idle_frame")

	# -- the loadout a fight reads: the copies, not the module
	_check(_sheet() == sheet_before,
		"and wearing two things writes nothing into the character's sheet")
	var worn = PcConflictStats.new(game.pSingleton.pc, game.character_state,
		game._worn_values())
	_check(worn.has_value("sword_defense") and worn.has_value("ghost_ring_defense"),
		"a fight knows the capabilities worn things carry by the names §5's suffix gives them")
	_check(worn.attack_percent() == ST + KIT_BLADE_ATTACK,
		"the sword's attack tally being the copy's number and not the module's")
	_check(worn.defence_percent() == AG + KIT_BLADE_DEFENSE + RING_DEFENSE,
		"and its defence tally the character's Agility plus both copies' own numbers")

	# -- a copy in the older form: the module answers for what it does not say
	_press(game, "Inventory")
	yield(get_tree(), "idle_frame")
	_press(game, "an old charm")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == "an old charm",
		"a copy written as one bare string still names the thing, over the module's own name for it")
	_check(_has_option(game, "Equip"),
		"and the module answers for everything the copy does not say")
	_press(game, "Equip")
	yield(get_tree(), "idle_frame")
	var charmed = PcConflictStats.new(game.pSingleton.pc, game.character_state,
		game._worn_values())
	_check(charmed.defence_percent() == AG + KIT_BLADE_DEFENSE + RING_DEFENSE + CHARM_DEFENSE,
		"so what it is worn for comes off the module's own definition of it")
	_press(game, "Back")
	yield(get_tree(), "idle_frame")

	# -- a use off the copy: the words and the numbers are the thing's own
	game.character_state["hp"] = 4
	_press(game, "Inventory")
	yield(get_tree(), "idle_frame")
	_press(game, "a small potion")
	yield(get_tree(), "idle_frame")
	_check(_has_option(game, "Drink"),
		"a thing the character wrote for themselves can be asked for the use they wrote for it")
	_press(game, "Drink")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == "You drink the small potion.",
		"which answers in the copy's own words")
	_check(int(game.character_state.get("hp", -1)) == 4 + POTION_HEALS,
		"and takes the effect the copy's own numbers state")
	_check(str(_thing_in(_inventory(), "kit_potion").get("charges_current", -1)) ==
		str(POTION_MAX - 1),
		"spending one of the pool the record holds where it was carried")
	_press(game, "Back")
	yield(get_tree(), "idle_frame")

	# -- picking a thing up: the whole definition goes with it
	_press(game, "a lantern")
	yield(get_tree(), "idle_frame")
	_check(_has_option(game, "Light") and _has_option(game, "Take"),
		"a thing standing where the module put it is offered by the module's own verbs")
	_press(game, "Take")
	yield(get_tree(), "idle_frame")
	_check(_text_of(game) == "You take a lantern.",
		"which are still answered in the game's own words")
	var lantern = _thing_in(_inventory(), "lantern")
	_check(str(lantern.get("source_module", "")) == "CharacterKitTest",
		"and the thing states the module it was taken off")
	_check(_kept(lantern).has("uses") and
		str(_kept(lantern).get("name", {}).get("default", "")) == "a lantern",
		"taking the whole definition with it, its uses included - which is what §5's copy is")
	_check(str(_kept(lantern).get("uses", [{}])[0].get("description", {}).get("success", {}).get("default", "")) ==
		"A lantern's flame steadies.",
		"word for word")
	_press(game, "Back")
	yield(get_tree(), "idle_frame")
	_press(game, "Inventory")
	yield(get_tree(), "idle_frame")
	_press(game, "a lantern")
	yield(get_tree(), "idle_frame")
	_check(_has_option(game, "Light"),
		"and the copy answers with the use the module named")
	_press(game, "Back")
	yield(get_tree(), "idle_frame")

	# -- put it down and take it up again: the copy is not written anew
	var kept_before = JSON.print(_kept(_thing_in(_inventory(), "lantern")))
	_press(game, "Inventory")
	yield(get_tree(), "idle_frame")
	_press(game, "a lantern")
	yield(get_tree(), "idle_frame")
	_press(game, "Drop")
	yield(get_tree(), "idle_frame")
	_check(_thing_in(_inventory(), "lantern").empty(),
		"a carried thing can be put down, as any other")
	_press(game, "Back")
	yield(get_tree(), "idle_frame")
	_press(game, "a lantern")
	yield(get_tree(), "idle_frame")
	_press(game, "Take")
	yield(get_tree(), "idle_frame")
	_check(JSON.print(_kept(_thing_in(_inventory(), "lantern"))) == kept_before,
		"and picking it up again leaves the copy it carries exactly as it was")
	_press(game, "Back")
	yield(get_tree(), "idle_frame")

	# -- the save: the kit comes back as it was
	var inventory_before = JSON.print(_inventory())
	var saved = game.get_save_state("Character Kit Test")
	_check(saved.ok and GameSave.validate(saved.doc).empty(),
		"the game can be saved with a kit the character wrote for themselves in it")
	var written = GameSave.save_to(SAVE_PATH, saved.doc)
	_check(written.ok, "and writes")
	if written.ok:
		var authored = saved.doc.get("character", {}).get("inventory", [])
		_check(authored.size() == 5 and
			not _thing_in(authored, "ghost_ring").has("source_module") and
			not _thing_in(authored, "charm").has("source_module") and
			str(_thing_in(authored, "lantern").get("source_module", "")) == "CharacterKitTest",
			"the save's character block carrying every thing the character owns: what they wrote for themselves with no module of theirs, and what the module gave them with it")
		_press(game, "Inventory")
		yield(get_tree(), "idle_frame")
		_press(game, "a ghostly ring")
		yield(get_tree(), "idle_frame")
		_press(game, "Drop")
		yield(get_tree(), "idle_frame")
		#A thing of the character's own lying on the floor is a world placement, and
		#	a world placement states the module it lies in: nothing about it came from
		#	a module, but the room it is in did, and a save has to be able to keep it.
		var with_dropped = game.get_save_state("Character Kit Test")
		var problems = GameSave.validate(with_dropped.doc)
		_check(problems.empty(),
			"and a save taken with one of the character's own things on the floor is a save the game can keep" +
			("" if problems.empty() else ": " + str(problems[0])))
		game.load_game_save(SAVE_PATH)
		yield(get_tree(), "idle_frame")
		_check(JSON.print(_inventory()) == inventory_before,
			"and loading it brings the kit back exactly as it was, worn things and spent pool included")
		_press(game, "Inventory")
		yield(get_tree(), "idle_frame")
		_check(_has_option(game, "a ghostly ring"),
			"the ring no module holds being the character's own again")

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


# Press an option by its label, as the button's own button_up handler does.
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


# The copy of its definition a carried thing kept, or {} where it kept none.
func _kept(record: Dictionary) -> Dictionary:
	var snapshot = record.get("snapshot")
	return snapshot if typeof(snapshot) == TYPE_DICTIONARY else {}


# The first record in a list that was made from this definition, or {} where the
#	list holds none.
func _thing_in(records, definition_id: String) -> Dictionary:
	for record in records:
		if typeof(record) == TYPE_DICTIONARY and \
				str(record.get("definition_id", "")) == definition_id:
			return record
	return {}


# A module written for the test: one room holding a lantern with a use of its
#	own, a sword and a charm, none of which is a player's to carry off - so the
#	kit below is the only way the character has anything, and the module's own
#	sword is what a copy of the same definition is read against.
func _write_module() -> String:
	Directory.new().make_dir_recursive(DIR)
	var doc = {
		"version": "1.0",
		"module": "CharacterKitTest",
		"system": "OPEND6",
		"regions": [{
			"name": "Testland",
			"description": "A region written for the character kit test.",
			"locations": [{
				"name": "The Room",
				"spaces": [
					{"id": "hub", "action": "ShowText", "action_params": [], "start": true,
						"text": ROOM_TEXT, "options": [],
						"provisions": [
							{"id": "lantern", "takeable": true},
							{"id": "sword"},
							{"id": "charm"},
						]},
				],
			}],
		}],
		"items": {"item_definitions": [
			{"id": "lantern", "name": {"default": "a lantern"},
				"description": {"default": "A brass lantern."},
				"uses": [{"id": "light",
					"description": {"success": {"default": "A lantern's flame steadies."}}}]},
			{"id": "sword", "name": {"default": "a bronze sword"},
				"description": {"default": "A bronze sword from the module."},
				"aspects": {
					"weapon": {"damage_modifier": MODULE_BLADE_ATTACK},
					"equip": {"slot": "hand",
						"defense": {"raw": "+%d" % MODULE_BLADE_DEFENSE,
							"backend": MODULE_BLADE_DEFENSE}}},
				"uses": [{"id": "swing",
					"description": {"success": {"default": "You swing a bronze sword."}}}]},
			{"id": "charm", "name": {"default": "a lucky charm"},
				"aspects": {"equip": {"slot": "finger",
					"defense": {"raw": "+%d" % CHARM_DEFENSE,
						"backend": CHARM_DEFENSE}}}},
		]},
		"creatures": {"creature_definitions": []},
	}
	var file = File.new()
	file.open(MODULE_PATH, File.WRITE)
	file.store_string(JSON.print(doc, "  "))
	file.close()
	return MODULE_PATH


# A character who starts the game with a kit of their own: a sword the module
#	also defines and disagrees about, a ring no module holds at all, a potion with
#	a use of its own and a pool, and a charm whose copy is the two words alone -
#	the form a save made before a copy was the whole definition carries.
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
	template.inventory = [
		{"id": "sword_1", "definition_id": "sword", "quantity": 1,
			"snapshot": {
				"name": {"default": "a long sword"},
				"description": {"default": "A long sword of your own."},
				"aspects": {
					"weapon": {"damage_modifier": KIT_BLADE_ATTACK},
					"equip": {"slot": "hand",
						"defense": {"raw": "+%d" % KIT_BLADE_DEFENSE,
							"backend": KIT_BLADE_DEFENSE}}},
				"uses": [{"id": "swing",
					"description": {"success": {"default": "You swing your own sword."}}}]}},
		{"id": "ring_1", "definition_id": "ghost_ring", "quantity": 1,
			"snapshot": {
				"name": {"default": "a ghostly ring"},
				"description": {"default": "It hums faintly."},
				"aspects": {"equip": {"slot": "finger",
					"defense": {"raw": "+%d" % RING_DEFENSE,
						"backend": RING_DEFENSE}}}}},
		{"id": "potion_1", "definition_id": "kit_potion", "quantity": 1,
			"charges_current": POTION_MAX,
			"snapshot": {
				"name": {"default": "a small potion"},
				"aspects": {"charges": {"max": POTION_MAX}},
				"uses": [{"id": "drink",
					"description": {
						"success": {"default": "You drink the small potion."},
						"empty": {"default": "The small potion is empty."}},
					"effect": {"stats": ["Health"],
						"amount": {"raw": "+%d" % POTION_HEALS, "backend": POTION_HEALS}},
					"consumes": {"charges": 1}}]}},
		{"id": "charm_1", "definition_id": "charm", "quantity": 1,
			"snapshot": {"name": "an old charm"}},
	]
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
