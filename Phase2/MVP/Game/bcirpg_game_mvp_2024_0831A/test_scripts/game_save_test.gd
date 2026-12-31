#GAME SAVE TEST:
#	Headless test for the save document (#127): the round trip of a character
#	sheet, a place and item instances (quantities, charges, containers,
#	placements), the messages a malformed save gets, and the slot naming and
#	listing the Load Game screen uses.
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    -s res://test_scripts/game_save_test.gd
#	Exits non-zero on failure.

extends MainLoop

const GameSave = preload("res://gamePlay/GameSave.gd")
const CharacterSheet = preload("res://globalScripts/playerCharacterTemplate.gd")
const Capability = preload("res://globalScripts/Char_Capability.gd")
const Genre_Layer = preload("res://globalScripts/GAL_Lookups.gd")

const DIR = "user://game_save_test"
const SAVES = DIR + "/saves"

#Who is at the keyboard, as the settings screen hands it to a save: the player's
#own name and their stated tolerance for risk, which is recorded and changes no
#rule.
const PLAYER = {"name": "Conrad", "risk_threshold": 4.0}

var failures = 0
var module_info = {"id": "Module_Demo_003_Loc",
	"path": "res://modules/Module_Demo_003_Loc.json",
	"version": "module-schema-draft-1"}
var place = {"region": "Realm of Tempestia", "location": "Island of Sorrows",
	"space": "Boat_000"}


func _initialize() -> void:
	_run()


func _iteration(_delta: float) -> bool:
	return true


func _run() -> void:
	print("--- game save test ---")
	_clean(DIR)
	Directory.new().make_dir_recursive(SAVES)

	# A character as the game holds it, with a capability that has charges and
	# something in its inventory.
	var pc = CharacterSheet.new()
	pc.populate_default_character()
	pc.id = "gandalf"
	pc.name = "Gandalf"
	pc.profession = "Wizard"
	pc.quote = "A wizard is never late, nor is he early."
	pc.system = "OPEND6"
	pc.is_output_B = true
	var ring = Capability.new()
	ring.name = "The One Ring"
	ring.score = "60"
	ring.uses_max = 3
	ring.uses_current = 2
	ring.Game_toDisplay = false
	ring.Game_Name = "The One Ring"
	ring.Game_Value = 60
	pc.player_capabilities.append(ring)
	pc.inventory = [
		{"id": "ring_1", "definition_id": "one_ring",
			"source_module": "Module_Demo_003_Loc", "quantity": 1,
			"charges_current": 2, "equipped": true}
	]

	# Instances in the shape ItemSchemas.md §5 defines. The save's list is the
	# world's: what a character carries is in the character document above.
	var instances = [
		{"id": "torch_1", "definition_id": "torch", "source_module": "Module_Demo_003_Loc",
			"quantity": 3, "charges_current": 1, "equipped": false,
			"snapshot": {"name": "Torch", "damage": 0, "uses": 3},
			"placement": {"holder": "space", "region": place.region,
				"location": place.location, "space": place.space}},
		{"id": "chest_1", "definition_id": "chest", "source_module": "Module_Demo_003_Loc",
			"quantity": 1, "equipped": false,
			"container_contents": [{"definition_id": "coin",
				"source_module": "Module_Demo_003_Loc", "quantity": 42}],
			"placement": {"holder": "space", "region": place.region,
				"location": place.location, "space": place.space}},
		{"id": "arrow_1", "definition_id": "arrow", "source_module": "Module_Demo_003_Loc",
			"quantity": 10, "placement": {"holder": "instance", "instance": "chest_1"}}
	]

	var built = GameSave.build("The tavern", module_info, place, "FANTASY", PLAYER, pc, instances)
	var saved = GameSave.save_to(SAVES + "/tavern.json", built)
	_check(saved.ok and saved.errors.empty(), "a valid save is written")
	if not saved.ok:
		print(saved.errors)

	var read = GameSave.load_path(SAVES + "/tavern.json")
	_check(read.ok and read.errors.empty(), "and it loads again")
	_check(read.doc.has("save_version") and int(read.doc["save_version"]) == 1,
		"with the version this build writes")
	_check(read.doc.get("name") == "The tavern", "its slot name")
	_check(read.doc.module.get("id") == module_info["id"] and
		read.doc.module.get("path") == module_info["path"], "the module it names")
	_check(read.doc.place.get("region") == place["region"] and
		read.doc.place.get("location") == place["location"] and
		read.doc.place.get("space") == place["space"], "and the place")
	_check(read.doc.get("genre") == "FANTASY",
		"and the genre the game is played in")
	_check(read.doc.player.get("name") == "Conrad" and
		read.doc.player.get("risk_threshold") == 4.0,
		"and who was at the keyboard, with the risk threshold they stated")
	_check(GameSave.format_date(read.doc.get("saved_at")) != "", "and a readable date")

	# The character: the document's identity, system, sheet and inventory.
	var loaded_pc = CharacterSheet.new()
	loaded_pc.from_dict(read.doc.character)
	_check(loaded_pc.id == "gandalf" and loaded_pc.system == "OPEND6",
		"the character's identity and system come back")
	_check(loaded_pc.name == "Gandalf" and loaded_pc.profession == "Wizard" and
		loaded_pc.quote == pc.quote and loaded_pc.is_output_B,
		"the character's own fields come back")
	_check(loaded_pc.player_capabilities.size() == pc.player_capabilities.size(),
		"every capability comes back")
	var loaded_ring = _value(loaded_pc, "The One Ring")
	_check(loaded_ring != null and str(loaded_ring.score) == "60",
		"an imported score is kept as it was")
	_check(loaded_ring != null and int(loaded_ring.uses_max) == 3 and
		int(loaded_ring.uses_current) == 2, "with its charges")
	_check(loaded_ring != null and loaded_ring.Game_Name == "The One Ring",
		"and the game-facing fields")
	_check(_same(loaded_pc.inventory, pc.inventory),
		"and what the character carries")
	_check(_same(read.doc.instances, instances), "the world's instances round-trip exactly")
	_check(_same(read.doc.instances[0].placement, instances[0].placement),
		"placement, nesting and targets included")

	# A character-held instance belongs to the character document, not the
	# world list, and is refused there.
	var held = GameSave.build("Held", module_info, place, "FANTASY", PLAYER, pc, [])
	var misplaced = instances[0].duplicate(true)
	misplaced["placement"] = {"holder": "character"}
	held["instances"] = [misplaced]
	_check(_mentions(GameSave.validate(held), "held by the character document"),
		"a character-held instance in the world list is refused")

	# A save without instances is a game with nothing placed yet.
	var empty = GameSave.build("Empty", module_info, place, "FANTASY", PLAYER, pc, [])
	_check(GameSave.validate(empty).empty(), "a game with no instances validates")

	# Saves written before the player block existed carry none, and still load.
	var older = GameSave.build("Older", module_info, place, "FANTASY", PLAYER, pc, [])
	older.erase("player")
	_check(GameSave.validate(older).empty(),
		"a save from before the player block was recorded still validates")

	# A block that is there carries both fields, because it exists to record them.
	var partial = GameSave.build("Partial", module_info, place, "FANTASY", PLAYER, pc, [])
	partial["player"] = {"name": "Conrad"}
	_check(_mentions(GameSave.validate(partial), "player.risk_threshold"),
		"a player block without the risk threshold is refused")

	# The state of the places the play-through has been in: the world's rather
	# than the character's, so it sits beside the place, keyed the same way and
	# shaped to take the fields a later piece records there. Optional like the
	# player block, because a save written before the game kept it has none.
	var been = [
		{"region": place.region, "location": place.location, "space": place.space,
			"visited": true},
		{"region": place.region, "location": place.location, "space": "Hull_000",
			"visited": true}
	]
	var travelled = GameSave.build("Travelled", module_info, place, "FANTASY", PLAYER, pc, [],
		been)
	_check(GameSave.validate(travelled).empty(),
		"a save carrying the state of the places it has been in validates")
	var travelled_path = SAVES + "/travelled.json"
	_check(GameSave.save_to(travelled_path, travelled).ok, "and writes")
	_check(_same(GameSave.load_path(travelled_path).doc.places, been),
		"coming back through the file as the places it recorded, state and all")
	#Removed again, so the listing further down counts what it means to.
	Directory.new().remove(travelled_path)
	var no_been = GameSave.build("Untravelled", module_info, place, "FANTASY", PLAYER, pc, [])
	no_been.erase("places")
	_check(GameSave.validate(no_been).empty(),
		"a save from before the places reached were kept still validates")
	var bad_been = GameSave.build("Bad been", module_info, place, "FANTASY", PLAYER, pc, [])
	bad_been["places"] = [{"region": "R", "location": "L"}]
	_check(_mentions(GameSave.validate(bad_been), "places[0].space"),
		"a place with no space is refused")
	var bad_flag = GameSave.build("Bad flag", module_info, place, "FANTASY", PLAYER, pc, [])
	bad_flag["places"] = [{"region": "R", "location": "L", "space": "S",
		"visited": "yes"}]
	_check(_mentions(GameSave.validate(bad_flag), "places[0].visited"),
		"a visited flag that is not a flag is refused")
	var not_a_list = GameSave.build("Not a list", module_info, place, "FANTASY", PLAYER, pc, [])
	not_a_list["places"] = {}
	_check(_mentions(GameSave.validate(not_a_list), "places: not an array"),
		"a places list that is not a list is refused")

	# What the play-through has done to the character that is not on their sheet:
	#	the hit points a fight has spent. Health on the sheet is the character's own
	#	value - what their CO comes to, and the most a fight may bring them back to
	#	- while the wound is the play-through's, so it rides here beside the flags
	#	and the character block is left whole (CharacterSchema.md q10).
	var spent = GameSave.build("Spent", module_info, place, "FANTASY", PLAYER, pc, [], [],
		{}, [], {"hp": 12})
	_check(GameSave.validate(spent).empty(),
		"a save carrying the character's hit points validates")
	_check(_same(spent.character, empty.character),
		"and the character block is the one a save with no fight behind it holds")
	var spent_path = SAVES + "/spent.json"
	_check(GameSave.save_to(spent_path, spent).ok, "and writes")
	var stored_state = GameSave.load_path(spent_path).doc.get("character_state")
	_check(typeof(stored_state) == TYPE_DICTIONARY and
		int(stored_state.get("hp", -1)) == 12,
		"coming back through the file as the number the fight left")
	#Removed again, so the listing further down counts what it means to.
	Directory.new().remove(spent_path)

	var no_hp = GameSave.build("No hp", module_info, place, "FANTASY", PLAYER, pc, [])
	no_hp.erase("character_state")
	_check(GameSave.validate(no_hp).empty(),
		"a save from before the game kept hit points of its own still validates")
	var blank_hp = GameSave.build("Blank hp", module_info, place, "FANTASY", PLAYER, pc, [])
	blank_hp["character_state"] = {}
	_check(GameSave.validate(blank_hp).empty(),
		"an empty state block records nothing, and is read as one holding none")
	var not_a_block = GameSave.build("Not a block", module_info, place, "FANTASY", PLAYER, pc, [])
	not_a_block["character_state"] = 12
	_check(_mentions(GameSave.validate(not_a_block), "character_state: not an object"),
		"a state that is not an object is refused")
	var missing_hp = GameSave.build("Missing hp", module_info, place, "FANTASY", PLAYER, pc, [])
	missing_hp["character_state"] = {"hits": 12}
	_check(_mentions(GameSave.validate(missing_hp), "character_state.hp: missing"),
		"a state with no hit points is refused")
	var text_hp = GameSave.build("Text hp", module_info, place, "FANTASY", PLAYER, pc, [])
	text_hp["character_state"] = {"hp": "twelve"}
	_check(_mentions(GameSave.validate(text_hp), "character_state.hp: not a number"),
		"hit points that are not a number are refused")
	var partial_hp = GameSave.build("Partial hp", module_info, place, "FANTASY", PLAYER, pc, [])
	partial_hp["character_state"] = {"hp": 12.5}
	_check(_mentions(GameSave.validate(partial_hp), "character_state.hp: not a whole number"),
		"and a count that is not whole is refused")

	# The genre a save names is one the genre library knows, and it is what
	# substitutes the module's generics at play.
	var genre_layer = Genre_Layer.new()
	var genres = genre_layer.get_genre_options()
	_check(genres.has("FANTASY") and genres.has("SCIENCE_FICTION"),
		"the genre library lists the genres a game can be played in")
	_check(genre_layer.genrify(read.doc.genre, "boat") == "frigate",
		"and the saved genre substitutes the module's prose")

	# Malformed saves say which field is wrong.
	var bad_version = empty.duplicate(true)
	bad_version["save_version"] = 99
	_check(_mentions(GameSave.validate(bad_version), "newer than this game reads"),
		"a newer save version is refused")
	var bad_version_type = empty.duplicate(true)
	bad_version_type["save_version"] = "one"
	_check(_mentions(GameSave.validate(bad_version_type), "not a number"),
		"a non-numeric version is refused")
	var no_module = empty.duplicate(true)
	no_module["module"] = {"path": "res://x.json"}
	_check(_mentions(GameSave.validate(no_module), "module.id"), "a module with no id is refused")
	var no_place = empty.duplicate(true)
	no_place["place"] = {"region": "R", "location": "L"}
	_check(_mentions(GameSave.validate(no_place), "place.space"), "a place with no space is refused")
	# The room a talk was entered from, where the save was taken inside one: a
	# place names itself the way the place does, and being absent is a save taken
	# in a room.
	var no_talk_space = empty.duplicate(true)
	no_talk_space["place"] = {"region": "R", "location": "L", "space": "S",
		"talk": {"region": "R", "location": "L"}}
	_check(_mentions(GameSave.validate(no_talk_space), "place.talk.space"),
		"a talk with no room it was entered from is refused")
	var talk_not_an_object = empty.duplicate(true)
	talk_not_an_object["place"] = {"region": "R", "location": "L", "space": "S",
		"talk": "camp"}
	_check(_mentions(GameSave.validate(talk_not_an_object), "place.talk: not an object"),
		"a talk that is not a place is refused")
	var no_genre = empty.duplicate(true)
	no_genre["genre"] = ""
	_check(_mentions(GameSave.validate(no_genre), "genre: missing"),
		"a game with no genre is refused")
	var bad_genre = empty.duplicate(true)
	bad_genre["genre"] = 3
	_check(_mentions(GameSave.validate(bad_genre), "genre: missing"),
		"a non-string genre is refused")
	var bad_character = empty.duplicate(true)
	bad_character["character"] = {"name": 3, "player_capabilities": []}
	_check(_mentions(GameSave.validate(bad_character), "character.name"),
		"a character with no name is refused")
	var bad_charges = pc.to_dict()
	bad_charges.player_capabilities[0]["uses_current"] = "two"
	var bad_charge_doc = empty.duplicate(true)
	bad_charge_doc["character"] = bad_charges
	_check(_mentions(GameSave.validate(bad_charge_doc), "uses_current: not a number"),
		"a non-numeric charge is refused")

	var not_an_array = empty.duplicate(true)
	not_an_array["instances"] = {}
	_check(_mentions(GameSave.validate(not_an_array), "instances: missing or not an array"),
		"a non-array instance list is refused")
	var duplicate = empty.duplicate(true)
	duplicate["instances"] = [instances[0].duplicate(true), instances[0].duplicate(true)]
	_check(_mentions(GameSave.validate(duplicate), "duplicate instance id 'torch_1'"),
		"two instances with one id are refused")
	var bad_quantity = empty.duplicate(true)
	var q = instances[0].duplicate(true)
	q["quantity"] = "three"
	bad_quantity["instances"] = [q]
	_check(_mentions(GameSave.validate(bad_quantity), "quantity: not a number"),
		"a non-numeric quantity is refused")
	var bad_holder = empty.duplicate(true)
	var h = instances[0].duplicate(true)
	h["placement"] = {"holder": "box"}
	bad_holder["instances"] = [h]
	_check(_mentions(GameSave.validate(bad_holder), "holder: missing or not"),
		"an unknown placement holder is refused")
	var unknown_target = empty.duplicate(true)
	var t = instances[2].duplicate(true)
	t["placement"] = {"holder": "instance", "instance": "chest_9"}
	unknown_target["instances"] = [t]
	_check(_mentions(GameSave.validate(unknown_target), "unknown instance 'chest_9'"),
		"an instance placed in an unknown container is refused")
	var bad_contents = empty.duplicate(true)
	var c = instances[1].duplicate(true)
	c["container_contents"] = "coins"
	bad_contents["instances"] = [c]
	_check(_mentions(GameSave.validate(bad_contents), "container_contents: not an array"),
		"non-array container contents are refused")

	var tolerant = empty.duplicate(true)
	tolerant["future_key"] = {"anything": true}
	_check(GameSave.validate(tolerant).empty(), "unknown keys are carried, not refused")

	var refused = GameSave.save_to(SAVES + "/refused.json", {"save_version": 1})
	_check(not refused.ok and not refused.errors.empty(), "an invalid save is not written")
	_check(not File.new().file_exists(SAVES + "/refused.json"), "and no file appears")

	# Slot names and the load screen's listing.
	_check(GameSave.safe_name("Gandalf at the tavern") == "Gandalf at the tavern",
		"a safe name is kept")
	_check(GameSave.safe_name("a/b:c*d") == "a-b-c-d", "unsafe characters are replaced")
	_check(GameSave.safe_name("   ") == "save", "an empty name gets a default")
	_check(GameSave.save_file_path(SAVES, "slot one") == SAVES + "/slot one.json",
		"a slot name becomes a file path")
	#The name suggested for a new slot says which module the play-through is in and
	#when it was written. Who the character is stays out of the file name: the save
	#names them inside the document, and the load screen lists it from there.
	var suggested = GameSave.save_file_path(SAVES, GameSave.default_name(str(built.module.id)))
	_check(suggested.begins_with(SAVES + "/" + module_info.id + " - "),
		"the name suggested for a save names the module and the date it was written")
	_check(suggested.find(str(built.character.name)) == -1,
		"and leaves the character's name out of the file the save is written to")

	var broken = File.new()
	broken.open(SAVES + "/broken.json", File.WRITE)
	broken.store_string("{ not json")
	broken.close()
	var text = File.new()
	text.open(SAVES + "/notes.txt", File.WRITE)
	text.store_string("not a save")
	text.close()

	var listed = GameSave.list_saves(SAVES)
	_check(listed.size() == 2, "the listing has the two .json files, not the .txt")
	var good = _listed(listed, "tavern.json")
	var bad = _listed(listed, "broken.json")
	_check(good != null and good.ok and good.module_id == "Module_Demo_003_Loc" and
		good.character == "Gandalf" and good.name == "The tavern",
		"a good save lists its module, character and name")
	_check(bad != null and not bad.ok and bad.error != "",
		"a broken save lists with its error")
	_check(GameSave.list_saves(DIR + "/nowhere").empty(), "no directory lists nothing")

	_clean(DIR)
	print("--- %d failure(s) ---" % failures)
	if failures > 0:
		OS.exit_code = 1


#The value the sheet holds under a name, whichever half it is in
#	(playerCharacterTemplate.sheet_values).
func _value(pc, value_name: String):
	for value in pc.sheet_values():
		if str(value.name) == value_name:
			return value
	return null


func _listed(saves: Array, file_name: String):
	for save in saves:
		if save.path.get_file() == file_name:
			return save
	return null


func _mentions(errors: Array, message: String) -> bool:
	for error in errors:
		if str(error).find(message) >= 0:
			return true
	return false


# Deep equality for the shapes a save holds. Numbers compare by value, because
# JSON may read back an int as a float.
func _same(a, b) -> bool:
	if typeof(a) == TYPE_DICTIONARY and typeof(b) == TYPE_DICTIONARY:
		if a.size() != b.size():
			return false
		for key in a:
			if not b.has(key) or not _same(a[key], b[key]):
				return false
		return true
	if typeof(a) == TYPE_ARRAY and typeof(b) == TYPE_ARRAY:
		if a.size() != b.size():
			return false
		for i in range(a.size()):
			if not _same(a[i], b[i]):
				return false
		return true
	if _is_number(a) and _is_number(b):
		return float(a) == float(b)
	return typeof(a) == typeof(b) and a == b


func _is_number(value) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_REAL


# Removes the test directory's files and subdirectories recursively.
func _clean(path: String) -> void:
	var dir = Directory.new()
	if not dir.dir_exists(path):
		return
	dir.open(path)
	dir.list_dir_begin()
	var entry = dir.get_next()
	while entry != "":
		if entry != "." and entry != "..":
			var child = path + "/" + entry
			if dir.current_is_dir():
				_clean(child)
			dir.remove(child)
		entry = dir.get_next()
	dir.list_dir_end()
	Directory.new().remove(path)


func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  " + label)
	else:
		failures += 1
		print("FAIL  " + label)