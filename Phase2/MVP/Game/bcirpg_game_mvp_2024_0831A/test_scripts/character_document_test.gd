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
		{"id": "ring_1", "definition_id": "one_ring",
			"source_module": "Module_Demo_003_Loc", "quantity": 1,
			"charges_current": 2, "equipped": true,
			"snapshot": {"name": "The One Ring", "uses": 3}},
		{"id": "bag_1", "definition_id": "bag", "source_module": "Module_Demo_003_Loc",
			"quantity": 1, "container_contents": [
				{"definition_id": "coin", "source_module": "Module_Demo_003_Loc",
					"quantity": 42}]}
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
		if cap.name == cap_name:
			return cap
	return null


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