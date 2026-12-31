#CHARACTER DOCUMENT TEST:
#	Headless test for the character document (Documentation/CharacterSchema.md):
#	the round trip of a sheet and its inventory, the messages a malformed
#	document gets, and the ids, listing and deleting a screen uses.
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    -s res://test_scripts/character_document_test.gd
#	Exits non-zero on failure.

extends MainLoop

const CharacterDocument = preload("res://gamePlay/CharacterDocument.gd")
const CharacterSheet = preload("res://globalScripts/playerCharacterTemplate.gd")
const Capability = preload("res://globalScripts/Char_Capability.gd")
const PcConflictStats = preload("res://gamePlay/conflict/PcConflictStats.gd")

const DIR = "user://character_document_test"

var failures = 0


func _initialize() -> void:
	_run()


func _iteration(_delta: float) -> bool:
	return true


func _run() -> void:
	print("--- character document test ---")
	_clean(DIR)
	Directory.new().make_dir_recursive(DIR)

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
	ring.Game_Raw = "60"
	ring.Game_Name = "The One Ring"
	pc.player_capabilities.append(ring)
	pc.inventory = [
		# What a thing carried off a module keeps: the copy of the definition it
		#	left (ItemSchemas.md §5). Written here in the form a save made before
		#	the copy was the whole definition carries it - the two words as bare
		#	strings - which is read as the texts a definition states them in.
		{"id": "ring_1", "definition_id": "one_ring",
			"source_module": "Module_Demo_003_Loc", "quantity": 1,
			"charges_current": 2, "equipped": true,
			"snapshot": {"name": "The One Ring", "description": "A ring of power."}},
		{"id": "bag_1", "definition_id": "bag", "source_module": "Module_Demo_003_Loc",
			"quantity": 1, "container_contents": [
				{"definition_id": "coin", "source_module": "Module_Demo_003_Loc",
					"quantity": 42}]},
		# A thing the character wrote for themselves: no module holds it, so
		#	nothing is stated about where it came from, and the copy is the whole
		#	of what it is. Its own id is its name made safe, the way a character's
		#	id is made from theirs (CharacterDocument.default_id).
		{"id": "moon_1", "definition_id": CharacterDocument.default_id("A Moon Blade"),
			"quantity": 1, "equipped": true,
			"snapshot": {
				"name": {"default": "A Moon Blade"},
				"description": {"default": "It answers to moonlight."},
				"aspects": {"equip": {"slot": "hand",
					"defense": {"raw": "+1", "backend": 1}}}}},
	]

	var doc = CharacterDocument.document(pc)
	_check(int(doc.get("character_version", 0)) == 1, "the document states its version")
	var path = CharacterDocument.file_path(DIR, pc.id)
	var saved = CharacterDocument.save_to(path, doc)
	_check(saved.ok and saved.errors.empty(), "a valid character is written")

	var read = CharacterDocument.load_path(path)
	_check(read.ok and read.errors.empty(), "and it loads again")
	var loaded = CharacterSheet.new()
	CharacterDocument.apply(read.doc, loaded)
	_check(loaded.id == "gandalf" and loaded.name == "Gandalf" and
		loaded.profession == "Wizard" and loaded.quote == pc.quote,
		"the identity comes back")
	_check(loaded.system == "OPEND6", "and the system the sheet is defined in")
	_check(loaded.player_capabilities.size() == pc.player_capabilities.size(),
		"every capability comes back")
	var loaded_ring = _capability(loaded, "The One Ring")
	_check(loaded_ring != null and int(loaded_ring.uses_max) == 3 and
		int(loaded_ring.uses_current) == 2, "with its charges")
	_check(_same(loaded.inventory, pc.inventory), "and the inventory, containers included")
	_check(int(loaded.inventory[0].charges_current) == 2 and
		loaded.inventory[0].equipped == true, "an instance keeps its charges and equipped flag")
	_check(loaded.inventory[1].container_contents[0].quantity == 42 or
		float(loaded.inventory[1].container_contents[0].quantity) == 42.0,
		"and a container keeps what it holds")
	_check(loaded.inventory.size() == 3 and
		not loaded.inventory[2].has("source_module") and
		str(loaded.inventory[2].definition_id) == "a_moon_blade",
		"and a thing the character wrote for themselves comes back, from no module, under the id its name makes")

	# Malformed documents say which field is wrong.
	var no_id = doc.duplicate(true)
	_id_wipe(no_id)
	_check(_mentions(CharacterDocument_errors(no_id), "id: missing"),
		"a document with no id is refused")
	var no_name = doc.duplicate(true)
	no_name["name"] = ""
	_check(_mentions(CharacterDocument_errors(no_name), "name: missing"),
		"a document with no name is refused")
	var no_system = doc.duplicate(true)
	no_system.erase("system")
	_check(_mentions(CharacterDocument_errors(no_system), "system: missing"),
		"a document with no system is refused")
	var newer = doc.duplicate(true)
	newer["character_version"] = 99
	_check(_mentions(CharacterDocument_errors(newer), "newer than this game reads"),
		"a newer document version is refused")
	var nameless_cap = doc.duplicate(true)
	nameless_cap["player_capabilities"][0]["name"] = ""
	_check(_mentions(CharacterDocument_errors(nameless_cap), ".name: missing"),
		"a capability with no name is refused")
	var bad_charges = doc.duplicate(true)
	bad_charges["player_capabilities"][0]["uses_current"] = "two"
	_check(_mentions(CharacterDocument_errors(bad_charges), "uses_current: not a number"),
		"a non-numeric charge is refused")
	var placed = doc.duplicate(true)
	placed["inventory"][0]["placement"] = {"holder": "space", "region": "R",
		"location": "L", "space": "S"}
	_check(_mentions(CharacterDocument_errors(placed), "states no placement"),
		"an inventory entry that says where it is is refused")
	var no_inventory = doc.duplicate(true)
	no_inventory["inventory"] = {}
	_check(_mentions(CharacterDocument_errors(no_inventory), "inventory: missing"),
		"a document with no inventory list is refused")
	var duplicate_item = doc.duplicate(true)
	duplicate_item["inventory"][1]["id"] = "ring_1"
	_check(_mentions(CharacterDocument_errors(duplicate_item), "duplicate instance id"),
		"two carried items with one id are refused")
	# The copy a thing keeps of its definition is checked as the definition it is
	#	(ItemSchemas.md §5's snapshot, ModuleDocument.validate_item_definition),
	#	so a thing written into a character is held to what a module's own items
	#	are held to.
	var bad_copy = doc.duplicate(true)
	bad_copy["inventory"][2]["snapshot"]["uses"] = "swing"
	_check(_mentions(CharacterDocument_errors(bad_copy), ".snapshot.uses: not an array"),
		"a carried thing whose copy of its definition is not one is refused")
	var bad_words = doc.duplicate(true)
	bad_words["inventory"][2]["snapshot"]["description"] = 7
	_check(_mentions(CharacterDocument_errors(bad_words), ".snapshot.description: not {default"),
		"and one whose words are neither the text a definition states nor the string an older copy carries")
	var not_a_copy = doc.duplicate(true)
	not_a_copy["inventory"][2]["snapshot"] = "A Moon Blade"
	_check(_mentions(CharacterDocument_errors(not_a_copy), ".snapshot: not an object"),
		"while a thing keeping something that is not a copy at all is refused")
	var dangling_use = doc.duplicate(true)
	dangling_use["inventory"][2]["snapshot"]["uses"] = [
		{"id": "swing", "requires": {"carries": "the_key"}}]
	_check(_mentions(CharacterDocument_errors(dangling_use), "not a definition the document holds"),
		"and a use of a carried thing may ask after only what the character carries")
	var carrying_use = doc.duplicate(true)
	carrying_use["inventory"][2]["snapshot"]["uses"] = [
		{"id": "swing", "requires": {"carries": "one_ring"}}]
	_check(CharacterDocument_errors(carrying_use).empty(),
		"which is the ids the inventory itself holds, whether the thing came from a module or not")
	var placed_item = doc.duplicate(true)
	placed_item["inventory"][2]["placement"] = {"holder": "space", "region": "R",
		"location": "L", "space": "S"}
	_check(_mentions(CharacterDocument_errors(placed_item), "states no placement"),
		"and a thing the character wrote for themselves states no placement either")
	var tolerant = doc.duplicate(true)
	tolerant["future_key"] = {"anything": true}
	_check(CharacterDocument_errors(tolerant).empty(), "unknown keys are carried, not refused")

	var refused = CharacterDocument.save_to(DIR + "/refused.json", {"name": "x"})
	_check(not refused.ok and not refused.errors.empty(), "an invalid document is not written")

	# Ids and the list a screen shows.
	_check(CharacterDocument.default_id("Gandalf") == "gandalf",
		"an id is the name, lower case")
	_check(CharacterDocument.default_id("Sir Test von Testerly") == "sir_test_von_testerly",
		"spaces become underscores")
	_check(CharacterDocument.default_id("!!!") == "character",
		"a name with nothing usable left gets a default")
	_check(CharacterDocument.file_path(DIR, "gandalf") == DIR + "/gandalf.json",
		"an id becomes a file path")

	var broken = File.new()
	broken.open(DIR + "/broken.json", File.WRITE)
	broken.store_string("{ not json")
	broken.close()
	var notes = File.new()
	notes.open(DIR + "/notes.txt", File.WRITE)
	notes.store_string("not a character")
	notes.close()

	var listed = CharacterDocument.list_characters(DIR)
	_check(listed.size() == 2, "the listing has the two .json files, not the .txt")
	var good = _listed(listed, "gandalf.json")
	var bad = _listed(listed, "broken.json")
	_check(good != null and good.ok and good.name == "Gandalf" and
		good.system == "OPEND6", "a good character lists its name and system")
	_check(bad != null and not bad.ok and bad.error != "", "a broken file lists with its error")
	_check(CharacterDocument.list_characters(DIR + "/nowhere").empty(),
		"no directory lists nothing")

	# Deleting a character's file, which is what the picker's Delete does. The
	#	file is what goes, and it goes whether or not it reads: a file that
	#	cannot be read is listed rather than hidden, and with nothing else to do
	#	with it, this is the one thing left.
	var gone = CharacterDocument.delete(DIR + "/gandalf.json")
	_check(gone.ok, "a character that reads can be deleted")
	_check(not File.new().file_exists(DIR + "/gandalf.json"), "and its file is gone")
	_check(File.new().file_exists(DIR + "/broken.json"), "while the other file is left alone")
	_check(CharacterDocument.list_characters(DIR).size() == 1,
		"and the listing holds only what is left")
	_check(CharacterDocument.delete(DIR + "/broken.json").ok,
		"a file that cannot be read can be deleted too")
	var missing = CharacterDocument.delete(DIR + "/gandalf.json")
	_check(not missing.ok and str(missing.error) != "",
		"deleting a character that is gone is refused, with a reason a screen can show")
	_check(not CharacterDocument.delete(DIR).ok, "a directory is refused")
	_check(not CharacterDocument.delete(DIR + "/notes.txt").ok,
		"and so is a file that is not a .json")
	_check(File.new().file_exists(DIR + "/notes.txt"), "which is left where it is")

	# The values a game reads beside the sheet. A conversion writes the fourteen
	#	backend values and nothing else, so Health -- which a conflict requires
	#	and refuses a character without (PcConflictStats.find_start_problem) --
	#	used to exist on a percentile character only, and a character written in
	#	another system reached a fight without it. What a read of a document adds
	#	is the engine's rather than the system's, so the sheet keeps showing the
	#	system's own attributes.
	var foreign_doc = _foreign_character_document()
	var from_foreign = CharacterSheet.new()
	CharacterDocument.apply(foreign_doc, from_foreign)
	var health = _capability(from_foreign, "Health")
	_check(health != null and int(health.score) == 80,
		"a character of another system is given the Health its CO comes to")
	_check(health != null and str(health.Game_Name) == "NA",
		"marked as the engine's, not as a row of the system's sheet")
	_check(_capability(from_foreign, "Defense") != null and
		_capability(from_foreign, "Vision") != null,
		"and Defense and Vision beside it")
	#The play-through's own state for that character, as the game holds and saves
	#	it. Nothing of the document is in it: a character is read from whatever
	#	sheet a game is playing, and the hit points a fight spends are the save's.
	var start_state = {"hp": from_foreign.health()}
	var stats = PcConflictStats.new(from_foreign, start_state)
	_check(stats.find_start_problem(["AG", "ST", "IN"]) == "",
		"so a conflict starts against a character of any system, which is what it refused")
	#The wound is the play-through's, so a fight writes the state and not the
	#	character: the sheet's Health is what the character is, and a new game
	#	starts from it however this save ended (Game._start_character_state).
	var sheet_health = int(_capability(from_foreign, "Health").score)
	var start_hp = int(start_state["hp"])
	stats.take_damage(12)
	_check(stats.get_hp() == start_hp - 12 and start_hp == 80,
		"damage lowers the hit points the play state carries")
	_check(int(_capability(from_foreign, "Health").score) == sheet_health,
		"and leaves the character's own Health where it was")
	#A character at no hit points is refused before the fight starts, from the
	#	state and not from the sheet.
	start_state["hp"] = 0
	_check(stats.find_start_problem(["AG", "ST", "IN"]).find("hit points") >= 0,
		"a play-through with no hit points left is refused, whatever the sheet says")

	# A character that carries Health carries the number it has: a Health below
	#	CO is a wound, and reading the character back must not heal it.
	var wounded_doc = foreign_doc.duplicate(true)
	wounded_doc["player_capabilities"].append(_made_cap("HEALTH", 30).to_dict())
	var wounded = CharacterSheet.new()
	CharacterDocument.apply(wounded_doc, wounded)
	var wounded_health = _capability(wounded, "HEALTH")
	_check(wounded_health != null and int(wounded_health.score) == 30,
		"a Health the character already carries is left as it is")
	_check(_capability(wounded, "Health") == null and
		wounded.player_capabilities.size() == from_foreign.player_capabilities.size(),
		"and no second one is added beside it, whatever case it is written in")

	# The ceiling a heal asks for, at the moment it heals. Health is one number
	#	-- its score is the current value and nothing holds the maximum -- so
	#	what a heal may raise the character to is re-derived from CO when it is
	#	asked for, while a wound stays where the character left it.
	_check(wounded.health_max() == 80,
		"the ceiling is what the sheet's CO comes to, not the Health carried")
	_capability(wounded, "CO").score = 120
	_check(wounded.health_max() == 120,
		"and it is re-derived when a level raises CO")
	_check(int(_capability(wounded, "HEALTH").score) == 30,
		"while the wound is where the character left it")

	# A potion of 10 drunk at 7 Health with 10 CO brings the character to the
	#	ceiling, 10, and not to 17. Nothing heals yet -- no use's effect
	#	resolves at play -- so this is the question the clamp will ask.
	var hurt_doc = _foreign_character_document()
	hurt_doc["player_capabilities"] = [
		_made_cap("CON", 10, "CON", false, "10").to_dict(),
		_made_cap("CO", 10, "NA").to_dict(),
		_made_cap("HEALTH", 7, "NA").to_dict()]
	var hurt = CharacterSheet.new()
	CharacterDocument.apply(hurt_doc, hurt)
	_check(min(int(_capability(hurt, "HEALTH").score) + 10, hurt.health_max()) == 10,
		"so a heal of 10 on a character of 7 Health comes to 10, not 17")

	# The ceiling is never below the Health the character carries: a clamp
	#	against it cannot take Health away, and a sheet carrying Health and no CO
	#	has no headroom rather than a ceiling of 0 to clamp down to.
	var own_doc = hurt_doc.duplicate(true)
	own_doc["player_capabilities"] = [_made_cap("HEALTH", 30, "NA").to_dict()]
	var own = CharacterSheet.new()
	CharacterDocument.apply(own_doc, own)
	_check(own.health_max() == 30,
		"a sheet carrying its own Health and no CO has no headroom, not 0")

	# The engine's own sheet is the one sheet these values are a part of: there
	#	they are rows, as they are on the sheet the editor draws.
	var engine_doc = foreign_doc.duplicate(true)
	engine_doc["system"] = CharacterDocument.NATIVE_SYSTEM
	var engine_char = CharacterSheet.new()
	CharacterDocument.apply(engine_doc, engine_char)
	var engine_health = _capability(engine_char, "Health")
	_check(engine_health != null and str(engine_health.Game_Name) != "NA",
		"while on the engine's own sheet the derived value is a row like any other")

	_clean(DIR)
	print("--- %d failure(s) ---" % failures)
	if failures > 0:
		OS.exit_code = 1


func CharacterDocument_errors(doc) -> Array:
	var errors = []
	CharacterDocument.validate(doc, errors)
	return errors


func _id_wipe(doc: Dictionary) -> void:
	doc["id"] = ""


func _capability(pc, cap_name: String):
	for cap in pc.player_capabilities:
		if str(cap.name) == cap_name:
			return cap
	return null


# A character document of another system, as the editor writes one: the system's
#	own attribute in its notation, the backend values the conversion made from it
#	(marked "NA", so the sheet does not show them), and no derived value -- which
#	is the character a conflict used to refuse. It carries the backend values this
#	test reads: CO, which Health is derived from, and the three a conflict
#	requires. A document the editor saves has all fourteen.
func _foreign_character_document() -> Dictionary:
	var pc = CharacterSheet.new()
	pc.id = "theodred"
	pc.name = "Theodred"
	pc.profession = "Fighter"
	pc.system = "BFRPG"
	pc.player_capabilities = [
		_made_cap("CON", 16, "CON", false, "16"),
		_made_cap("CO", 80, "NA"),
		_made_cap("AG", 60, "NA"),
		_made_cap("ST", 70, "NA"),
		_made_cap("IN", 50, "NA")]
	return CharacterDocument.document(pc)


# A capability to write a document with: its name and score, the name the
#	system's notation gives it (null when the sheet does not show it), whether
#	the sheet shows it, and the value it was written as.
func _made_cap(cap_name: String, score, game_name = null, to_display: bool = true,
		raw = null):
	var cap = Capability.new()
	cap.name = cap_name
	cap.score = score
	cap.Game_Name = game_name
	cap.Game_toDisplay = to_display
	cap.Game_Raw = raw
	return cap


func _listed(characters: Array, file_name: String):
	for record in characters:
		if record.path.get_file() == file_name:
			return record
	return null


func _mentions(errors: Array, message: String) -> bool:
	for error in errors:
		if str(error).find(message) >= 0:
			return true
	return false


# Deep equality for the shapes a document holds. Numbers compare by value,
# because JSON may read back an int as a float.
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