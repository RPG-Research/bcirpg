#GAME SAVE:
#	The file a play-through is kept in (#127). It records which module is being
#	played, the genre the game is being played in, where the character is, the
#	character sheet (with the uses and charges the sheet tracks) and the item
#	instances the game owns.
#	The genre is the game's, not the player's: it is chosen when the game starts
#	and a save carries it, so every participant in a multiplayer session plays
#	the same vocabulary and a loaded game reads as it did. Player settings only
#	supply the default for a new game.
#	The module document is initial state; after a save exists, the save is the
#	authority. A module reference is the document's own id plus the path it was
#	loaded from, so a moved file can still be found and a mismatched one is
#	refused on load rather than half-loaded.
#	Item instances follow ItemSchemas.md §5 and are carried verbatim: the game
#	creates none yet (#125 places them, #126 shows an inventory), but a save
#	written after those land keeps the same shape.
#	Nothing here touches the scene tree or an autoload, so the reader can be
#	exercised by a headless MainLoop (test_scripts/).

extends Reference

const SUPPORTED_VERSION = 1
const DEFAULT_DIR = "user://saves"

#FUNCTION: Build a save document
#Params: the slot name, {id, path, version?} for the module, {region,
#	location, space}, the genre the game is played in, the character template
#	and the instance list
#Returns: the document save_to() writes
#Notes: The genre is the game's, not the player's: a game (and in a
#	multiplayer session, every participant) plays in the genre it was started
#	in. The character is written through its own to_dict(), so the sheet's
#	uses_current/uses_max travel with it. The document is validated by save_to()
#	before it is written.
static func build(save_name: String, module_info: Dictionary, place: Dictionary,
		genre: String, character, instances: Array) -> Dictionary:
	var character_data = {}
	if character != null and character.has_method("to_dict"):
		character_data = character.to_dict()
	return {
		"save_version": SUPPORTED_VERSION,
		"name": str(save_name),
		"saved_at": OS.get_datetime(),
		"module": module_info.duplicate(true),
		"genre": str(genre),
		"place": place.duplicate(true),
		"character": character_data,
		"instances": instances.duplicate(true)
	}


#FUNCTION: Check a save document
#Params: the parsed document
#Returns: the problems, as messages carrying the JSON path they are about
#Notes: Strict about what the game reads, tolerant of keys it does not know.
static func validate(doc) -> Array:
	var errors = []
	if typeof(doc) != TYPE_DICTIONARY:
		errors.append("document is not an object")
		return errors
	var version = doc.get("save_version")
	if not _is_number(version):
		errors.append("save_version: missing or not a number")
	elif int(version) > SUPPORTED_VERSION:
		errors.append("save_version: %d is newer than this game reads (%d)" %
			[int(version), SUPPORTED_VERSION])
	elif int(version) < 1:
		errors.append("save_version: not a known version")
	if typeof(doc.get("name")) != TYPE_STRING:
		errors.append("name: missing or not a string")
	if not _non_empty_string(doc.get("genre")):
		errors.append("genre: missing or not a non-empty string")
	_validate_module(doc.get("module"), errors)
	_validate_place(doc.get("place"), errors)
	_validate_character(doc.get("character"), errors)

	var instances = doc.get("instances")
	if typeof(instances) != TYPE_ARRAY:
		errors.append("instances: missing or not an array")
		return errors
	var ids = {}
	var targets = []
	for i in range(instances.size()):
		_validate_instance(instances[i], "instances[%d]" % i, ids, targets, errors)
	for target in targets:
		if not ids.has(target["id"]):
			errors.append(target["path"] + ".instance: unknown instance '" +
				target["id"] + "'")
	return errors


static func _validate_module(module_info, errors: Array) -> void:
	if typeof(module_info) != TYPE_DICTIONARY:
		errors.append("module: missing or not an object")
		return
	if not _non_empty_string(module_info.get("id")):
		errors.append("module.id: missing or not a non-empty string")
	if not _non_empty_string(module_info.get("path")):
		errors.append("module.path: missing or not a non-empty string")
	if module_info.has("version") and typeof(module_info["version"]) != TYPE_STRING:
		errors.append("module.version: not a string")


static func _validate_place(place, errors: Array) -> void:
	if typeof(place) != TYPE_DICTIONARY:
		errors.append("place: missing or not an object")
		return
	for field in ["region", "location", "space"]:
		if not _non_empty_string(place.get(field)):
			errors.append("place.%s: missing or not a non-empty string" % field)


static func _validate_character(character, errors: Array) -> void:
	if typeof(character) != TYPE_DICTIONARY:
		errors.append("character: missing or not an object")
		return
	if typeof(character.get("name")) != TYPE_STRING:
		errors.append("character.name: missing or not a string")
	for field in ["profession", "quote", "output_A_label", "output_B_label"]:
		if character.has(field) and typeof(character[field]) != TYPE_STRING:
			errors.append("character.%s: not a string" % field)
	if character.has("is_output_B") and typeof(character["is_output_B"]) != TYPE_BOOL:
		errors.append("character.is_output_B: not a bool")
	var caps = character.get("player_capabilities")
	if typeof(caps) != TYPE_ARRAY:
		errors.append("character.player_capabilities: missing or not an array")
		return
	for i in range(caps.size()):
		if typeof(caps[i]) != TYPE_DICTIONARY:
			errors.append("character.player_capabilities[%d]: not an object" % i)
			continue
		for field in ["uses_max", "uses_current"]:
			if caps[i].has(field) and not _is_number(caps[i][field]):
				errors.append("character.player_capabilities[%d].%s: not a number" %
					[i, field])


static func _validate_instance(record, path: String, ids: Dictionary,
		targets: Array, errors: Array) -> void:
	if typeof(record) != TYPE_DICTIONARY:
		errors.append(path + ": not an object")
		return
	var id = record.get("id")
	if not _non_empty_string(id):
		errors.append(path + ".id: missing or not a non-empty string")
	elif ids.has(id):
		errors.append(path + ".id: duplicate instance id '" + id + "'")
	else:
		ids[id] = true
	if not _non_empty_string(record.get("definition_id")):
		errors.append(path + ".definition_id: missing or not a non-empty string")
	if not _non_empty_string(record.get("source_module")):
		errors.append(path + ".source_module: missing or not a non-empty string")
	if record.has("quantity") and not _is_number(record["quantity"]):
		errors.append(path + ".quantity: not a number")
	if record.has("charges_current") and not _is_number(record["charges_current"]):
		errors.append(path + ".charges_current: not a number")
	if record.has("equipped") and typeof(record["equipped"]) != TYPE_BOOL:
		errors.append(path + ".equipped: not a bool")
	if record.has("snapshot") and typeof(record["snapshot"]) != TYPE_DICTIONARY:
		errors.append(path + ".snapshot: not an object")
	var contents = record.get("container_contents")
	if contents != null:
		if typeof(contents) != TYPE_ARRAY:
			errors.append(path + ".container_contents: not an array")
		else:
			for c in range(contents.size()):
				_validate_contents(contents[c],
					path + ".container_contents[%d]" % c, errors)
	_validate_placement(record.get("placement"), path + ".placement", targets, errors)


static func _validate_contents(record, path: String, errors: Array) -> void:
	if typeof(record) != TYPE_DICTIONARY:
		errors.append(path + ": not an object")
		return
	if not _non_empty_string(record.get("definition_id")):
		errors.append(path + ".definition_id: missing or not a non-empty string")
	if not _non_empty_string(record.get("source_module")):
		errors.append(path + ".source_module: missing or not a non-empty string")
	for field in ["quantity", "charges_current"]:
		if record.has(field) and not _is_number(record[field]):
			errors.append(path + ".%s: not a number" % field)


static func _validate_placement(placement, path: String, targets: Array,
		errors: Array) -> void:
	if typeof(placement) != TYPE_DICTIONARY:
		errors.append(path + ": missing or not an object")
		return
	var holder = placement.get("holder")
	match holder:
		"space":
			for field in ["region", "location", "space"]:
				if not _non_empty_string(placement.get(field)):
					errors.append(path + ".%s: missing or not a non-empty string" % field)
		"character":
			pass
		"instance":
			if not _non_empty_string(placement.get("instance")):
				errors.append(path + ".instance: missing or not a non-empty string")
			else:
				targets.append({"path": path, "id": placement["instance"]})
		_:
			errors.append(path + ".holder: missing or not 'space', 'character' or 'instance'")


#FUNCTION: Write a save document
#Params: the file path, and the document
#Returns: {ok, errors}; nothing is written when the document does not validate
#Notes: Creates the saves directory when it is not there. Writing a slot that
#	already exists replaces it.
static func save_to(path: String, doc: Dictionary) -> Dictionary:
	var errors = validate(doc)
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


#FUNCTION: Load a save document
#Params: the save's path
#Returns: {ok, doc, errors}: the parsed document even when it does not
#	validate, and the problems that stopped it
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
	out["errors"] = validate(parsed.result)
	out["ok"] = out["errors"].empty()
	return out


#FUNCTION: Every save in a directory
#Params: the directory, usually DEFAULT_DIR
#Returns: one record per *.json file: {path, ok, name, module_id, character,
#	saved_at, error}, so the load screen can list a file it cannot read too
#Notes: A file that does not load is kept with its first error rather than
#	hidden: a broken save is something the player should see and delete.
static func list_saves(dir_path: String = DEFAULT_DIR) -> Array:
	var saves = []
	var dir = Directory.new()
	if not dir.dir_exists(dir_path):
		return saves
	if dir.open(dir_path) != OK:
		return saves
	dir.list_dir_begin()
	var entry = dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and entry.ends_with(".json"):
			var path = dir_path + "/" + entry
			var read = load_path(path)
			var record = {"path": path, "ok": read.ok, "name": entry.get_basename(),
				"module_id": "", "character": "", "saved_at": {}, "error": ""}
			if read.ok:
				record["name"] = str(read.doc.get("name", record["name"]))
				record["module_id"] = str(read.doc.module.get("id", ""))
				record["character"] = str(read.doc.character.get("name", ""))
				record["saved_at"] = read.doc.get("saved_at", {})
			else:
				record["error"] = str(read.errors[0])
			saves.append(record)
		entry = dir.get_next()
	dir.list_dir_end()
	return saves


#FUNCTION: A file name for a slot name
#Params: the directory and the name the player typed
#Returns: "<directory>/<safe name>.json"
static func save_file_path(dir_path: String, save_name: String) -> String:
	return dir_path + "/" + safe_name(save_name) + ".json"


#FUNCTION: A slot name that is safe as a file name
#Params: the name the player typed
#Returns: the name with anything outside [A-Za-z0-9 _.-] replaced, and "save"
#	when nothing usable is left
static func safe_name(save_name: String) -> String:
	var out = ""
	for i in range(save_name.length()):
		var ch = save_name[i]
		if (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") \
				or (ch >= "0" and ch <= "9") or ch in " .-_":
			out += ch
		else:
			out += "-"
	out = out.strip_edges()
	if out.length() > 80:
		out = out.substr(0, 80).strip_edges()
	if out == "":
		out = "save"
	return out


#FUNCTION: A name to suggest when saving
#Params: the module id and the character name
#Returns: "<module> - <character> - <YYYY-MM-DD HH-MM>"
static func default_name(module_id: String, character_name: String) -> String:
	var now = OS.get_datetime()
	return "%s - %s - %s" % [module_id, character_name, format_date(now)]


#FUNCTION: A date as text
#Params: the saved_at dictionary OS.get_datetime() gives
#Returns: "YYYY-MM-DD HH:MM", or "" when the record has no usable date
static func format_date(stamp) -> String:
	if typeof(stamp) != TYPE_DICTIONARY:
		return ""
	if not (stamp.has("year") and stamp.has("month") and stamp.has("day")):
		return ""
	var text = "%04d-%02d-%02d" % [int(stamp["year"]), int(stamp["month"]),
		int(stamp["day"])]
	if stamp.has("hour") and stamp.has("minute"):
		text += " %02d:%02d" % [int(stamp["hour"]), int(stamp["minute"])]
	return text


static func _non_empty_string(value) -> bool:
	return typeof(value) == TYPE_STRING and value != ""


static func _is_number(value) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_REAL