#CHARACTER DOCUMENT:
#	The file one character is kept in (Documentation/CharacterSchema.md): its
#	identity, the game system its sheet is written in, the sheet itself
#	(capabilities with their backend values and the notation they came from) and
#	the item instances the character carries.
#	The same document is what a save embeds as its character block, so the game
#	has one shape for a character wherever it appears: standalone in
#	user://characters/<id>.json, or inside a save's `character`.
#	A character is not a game: the document says who the character is, never
#	where they are or what the world holds — that is the save's (#127).
#	`system` is the notation the sheet is defined in, stated once per character
#	the way a module states the system its items are written in. Play reads no
#	system; it is how the sheet is entered, converted and displayed.
#	Nothing here touches the scene tree or an autoload, so a headless MainLoop
#	can exercise it (test_scripts/).

extends Reference

const ItemInstance = preload("res://gamePlay/ItemInstance.gd")
const ModuleDocument = preload("res://gamePlay/ModuleDocument.gd")
const FileNames = preload("res://gamePlay/FileNames.gd")

const SUPPORTED_VERSION = 1
const DEFAULT_DIR = "user://characters"

#The engine's own sheet, the notation its fourteen backend values are written
#	in. A character of any other system has been converted into these values; a
#	character of this one is kept as them.
const NATIVE_SYSTEM = "BCIRPG_PERCENTILE"

#The template's own fields, written out rather than reflected.
const OWN_STRINGS = ["id", "name", "profession", "quote", "system",
	"output_A_label", "output_B_label"]
const OWN_ARRAYS = ["output_extras", "output_labels", "output_scores_A",
	"output_scores_B", "source_backend_capabilities"]


#FUNCTION: The document a character template becomes
#Params: a playerCharacterTemplate
#Returns: the document, stamped with the version this build writes
static func document(character) -> Dictionary:
	var doc = {}
	if character != null and character.has_method("to_dict"):
		doc = character.to_dict()
	doc["character_version"] = SUPPORTED_VERSION
	return doc


#FUNCTION: Load a document into a character template
#Params: the document, and the template to fill
#Returns: Nothing; keys the document does not know are ignored
#Notes: The one way a document becomes a character, so what every read of one
#	shares belongs here. What it does beyond the document's own fields is give
#	the character the values the game reads beside its sheet: Health, Defense and
#	Vision are derived here for every system
#	(playerCharacterTemplate.ensure_derived), and are the engine's rather than
#	rows when the sheet is not the engine's own. A character that already carries
#	them keeps what it carries, so a wound is not healed by being loaded.
static func apply(doc: Dictionary, character) -> void:
	if character != null and character.has_method("from_dict"):
		character.from_dict(doc)
		if character.has_method("ensure_derived"):
			character.ensure_derived(str(doc.get("system", "")) == NATIVE_SYSTEM)


#FUNCTION: Check a character document
#Params: the parsed document, the errors array, and a path prefix the caller
#	uses when the document is embedded (a save passes "character")
#Returns: Nothing; problems carry the JSON path they are about
#Notes: Strict about what the game reads and tolerant of keys it does not know,
#	so a later version can add fields without breaking this build.
static func validate(doc, errors: Array, prefix: String = "") -> void:
	var p = ""
	if prefix != "":
		p = prefix + "."
	if typeof(doc) != TYPE_DICTIONARY:
		errors.append(prefix + ": missing or not an object" if prefix != "" else
			"document is not an object")
		return
	var version = doc.get("character_version")
	if not ItemInstance.is_number(version):
		errors.append(p + "character_version: missing or not a number")
	elif int(version) > SUPPORTED_VERSION:
		errors.append(p + "character_version: %d is newer than this game reads (%d)" %
			[int(version), SUPPORTED_VERSION])
	elif int(version) < 1:
		errors.append(p + "character_version: not a known version")
	if not ItemInstance.non_empty_string(doc.get("id")):
		errors.append(p + "id: missing or not a non-empty string")
	if not ItemInstance.non_empty_string(doc.get("name")):
		errors.append(p + "name: missing or not a non-empty string")
	if not ItemInstance.non_empty_string(doc.get("system")):
		errors.append(p + "system: missing or not a non-empty string; the system the " +
			"sheet is defined in")
	for field in ["profession", "quote", "output_A_label", "output_B_label"]:
		if doc.has(field) and typeof(doc[field]) != TYPE_STRING:
			errors.append(p + field + ": not a string")
	if doc.has("is_output_B") and typeof(doc["is_output_B"]) != TYPE_BOOL:
		errors.append(p + "is_output_B: not a bool")
	for field in OWN_ARRAYS:
		if doc.has(field) and typeof(doc[field]) != TYPE_ARRAY:
			errors.append(p + field + ": not an array")
	_validate_capabilities(doc.get("player_capabilities"), p, errors)
	_validate_inventory(doc.get("inventory"), p, errors)


static func _validate_capabilities(caps, p: String, errors: Array) -> void:
	if typeof(caps) != TYPE_ARRAY:
		errors.append(p + "player_capabilities: missing or not an array")
		return
	for i in range(caps.size()):
		var cap = caps[i]
		var cap_path = p + "player_capabilities[%d]" % i
		if typeof(cap) != TYPE_DICTIONARY:
			errors.append(cap_path + ": not an object")
			continue
		if not ItemInstance.non_empty_string(cap.get("name")):
			errors.append(cap_path + ".name: missing or not a non-empty string")
		for field in ["uses_max", "uses_current"]:
			if cap.has(field) and not ItemInstance.is_number(cap[field]):
				errors.append(cap_path + ".%s: not a number" % field)


# What a character carries: the instances themselves (ItemInstance), and - where
#	a thing kept one - the copy of the definition it took with it when it left its
#	module, checked as the item definition it is (ItemSchemas.md §5's snapshot,
#	ModuleDocument.validate_item_definition). The item's own id is the entry's
#	`definition_id` and is already checked there, so a snapshot is not asked for
#	one.
# The ids a use of a snapshot may ask after are the ids the character carries:
#	a thing of theirs can ask to be used only beside something they have, since
#	what is in the module is not known where a character is written.
static func _validate_inventory(items, p: String, errors: Array) -> void:
	if typeof(items) != TYPE_ARRAY:
		errors.append(p + "inventory: missing or not an array")
		return
	var ids = {}
	var carried_ids = {}
	for item in items:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var named = item.get("definition_id")
		if ItemInstance.non_empty_string(named):
			carried_ids[named] = true
	for i in range(items.size()):
		var path = p + "inventory[%d]" % i
		ItemInstance.validate(items[i], path, ids, errors, false)
		if typeof(items[i]) != TYPE_DICTIONARY:
			continue
		var snapshot = items[i].get("snapshot")
		if typeof(snapshot) == TYPE_DICTIONARY:
			ModuleDocument.validate_item_definition(
				ModuleDocument.kept_as_definition(snapshot), path + ".snapshot",
				carried_ids, errors)


#FUNCTION: Write a character document
#Params: the file path and the document
#Returns: {ok, errors}; nothing is written when the document does not validate
#Notes: Creates the characters directory when it is not there. Writing an id
#	that already exists replaces that character's file.
static func save_to(path: String, doc: Dictionary) -> Dictionary:
	var errors = []
	validate(doc, errors)
	if not errors.empty():
		return {"ok": false, "errors": errors}
	var folder = path.get_base_dir()
	var dir = Directory.new()
	if not dir.dir_exists(folder):
		dir.make_dir_recursive(folder)
	var file = File.new()
	if file.open(path, File.WRITE) != OK:
		return {"ok": false, "errors": ["cannot write: " + path]}
	file.store_string(JSON.print(doc, "  "))
	file.close()
	return {"ok": true, "errors": []}


#FUNCTION: Load a character document
#Params: the document's path
#Returns: {ok, doc, errors}: the parsed document even when it does not validate
static func load_path(path: String) -> Dictionary:
	var out = {"ok": false, "doc": {}, "errors": []}
	var file = File.new()
	if not file.file_exists(path):
		out["errors"].append("file does not exist: " + path)
		return out
	if file.open(path, File.READ) != OK:
		out["errors"].append("cannot read: " + path)
		return out
	var text = file.get_as_text()
	file.close()
	var parsed = JSON.parse(text)
	if parsed.error != OK:
		out["errors"].append("parse error at line %d: %s" %
			[parsed.error_line, parsed.error_string])
		return out
	if typeof(parsed.result) != TYPE_DICTIONARY:
		out["errors"].append("top level is not an object: " + path)
		return out
	out["doc"] = parsed.result
	validate(parsed.result, out["errors"])
	out["ok"] = out["errors"].empty()
	return out


#FUNCTION: Every character in a directory
#Params: the directory, usually DEFAULT_DIR
#Returns: one record per *.json file: {path, ok, id, name, system, error}, so a
#	screen can list a file it cannot read too
static func list_characters(dir_path: String = DEFAULT_DIR) -> Array:
	var characters = []
	var dir = Directory.new()
	if not dir.dir_exists(dir_path):
		return characters
	if dir.open(dir_path) != OK:
		return characters
	dir.list_dir_begin()
	var entry = dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and entry.ends_with(".json"):
			var path = dir_path + "/" + entry
			var read = load_path(path)
			var record = {"path": path, "ok": read.ok, "id": entry.get_basename(),
				"name": "", "system": "", "error": ""}
			if read.ok:
				record["id"] = str(read.doc.get("id", record["id"]))
				record["name"] = str(read.doc.get("name", ""))
				record["system"] = str(read.doc.get("system", ""))
			else:
				record["error"] = str(read.errors[0])
			characters.append(record)
		entry = dir.get_next()
	dir.list_dir_end()
	return characters


#FUNCTION: A character's file path
#Params: the directory and the character's id
#Returns: "<directory>/<safe id>.json"
static func file_path(dir_path: String, character_id: String) -> String:
	return dir_path + "/" + FileNames.safe_name(character_id) + ".json"


#FUNCTION: Delete a character's file
#Params: the path a record gave
#Returns: {ok, error} - the file is gone, or why it is not
#Notes: The file rather than the record, as a save's delete is: what a screen
#	shows after this is what is on disk. A file that will not read can still be
#	deleted - it is listed, and with nothing else to do with it that is the
#	reason to - which is why this reads no document. A path that is not a
#	character's file is refused rather than removed, so the one thing this
#	function can do is the thing it is named for.
static func delete(path: String) -> Dictionary:
	var out = {"ok": false, "error": ""}
	if not path.ends_with(".json"):
		out["error"] = "not a character: " + path
		return out
	if not File.new().file_exists(path):
		out["error"] = "there is no character at " + path
		return out
	var err = Directory.new().remove(path)
	if err != OK:
		out["error"] = "the character could not be deleted (error %d): %s" % [err, path]
		return out
	out["ok"] = true
	return out


#FUNCTION: An id for a character's display name
#Params: the name the player typed
#Returns: a lower-case id of [a-z0-9_], or "character" when the name has
#	nothing usable in it
#Notes: The display name stays free text; the id is what the file is called and
#	what an instance or a save would refer to, so it follows the schema's safe
#	alphabet the way an item id does. Runs of word separators become one
#	underscore, and leading and trailing ones are dropped.
static func default_id(character_name: String) -> String:
	var id = ""
	var pending_underscore = false
	for i in range(character_name.length()):
		var ch = character_name[i].to_lower()
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			if pending_underscore:
				id += "_"
				pending_underscore = false
			id += ch
		elif id != "":
			pending_underscore = true
	if id.length() > 80:
		id = id.substr(0, 80)
	if id == "":
		id = "character"
	return id