#GAME SAVE:
#	The file a play-through is kept in (#127). It records which module is being
#	played, the genre the game is being played in, where the character is, the
#	character document (the sheet, its charges and the character's own inventory,
#	Documentation/CharacterSchema.md), the world's item placements, and the state
#	of the places the play-through has been in.
#	The genre is the game's, not the player's: it is chosen when the game starts
#	and a save carries it, so every participant in a multiplayer session plays
#	the same vocabulary and a loaded game reads as it did. Player settings only
#	supply the default for a new game.
#	The module document is initial state; after a save exists, the save is the
#	authority. A module reference is the document's own id plus the path it was
#	loaded from, so a moved file can still be found and a mismatched one is
#	refused on load rather than half-loaded.
#	An item instance follows ItemSchemas.md §5 (gamePlay/ItemInstance.gd). The
#	`instances` list holds the world's placements only — what lies in a space or
#	in a container there; what a character carries is in the character
#	document, so an instance in a character's inventory is never in this list.
#	The state of a place is the world's rather than the character's, so it is
#	kept here and not in the character document: `places` is a list of one record
#	per place the play-through has state for, {region, location, space, ...},
#	keyed the way `place` is. What a place carries today is `visited` - the game
#	marks every space it shows - and a later piece adds its own field to the same
#	record (who has been met here, what has been taken) rather than a second list
#	beside it. The list is optional: a save written before the game kept one
#	carries none and loads. Nothing reads a place's state to decide anything yet:
#	what a space does the first time and what it does after is not the module
#	document's to say (Documentation/ScriptsAndState.md §4 q8), and the record is
#	here so that the play-through is not lost while that is decided.
#	A save taken mid-talk says where the player came from: `place.talk` is
#	{region, location, space} naming the space the talk was entered from, and
#	nothing else. It is optional - a save taken in a room, or one written before
#	the game kept it - and it is what lets the play leave the talk into the room
#	it began in after a reload (Game.talk_origin).
#	What the play itself has done is kept in two more optional blocks beside
#	`place`: `flags`, {name: number}, is what the module's SetFlag
#	actions have marked - the original's SetLocalInt on the player character,
#	which the engine kept on the object because a module has nowhere else to put
#	it - and `moves` is one record per thing an action did to where somebody
#	stands: {person, to}, `to` being [region, location, space] or [] for a person
#	the play-through has taken out of the module. A record may also say `dead`
#	(KillPerson, replayed as the death it was) or `spawned` with the `creature`
#	they were made from (SpawnPerson, for somebody the module document places
#	nowhere and a replay must therefore make rather than look for). A flag
#	belongs to the play-through rather than to the
#	character, whose document is a sheet and an inventory, so it is kept here and
#	not there (Documentation/ScriptsAndState.md §4 q1); and a person's record is
#	a placement's, so the move is kept here as the fact it is and replayed onto
#	the module document on load (Game.gd, _replay_moves) rather than the document
#	being rewritten.
#	The character's hit points are the third: `character_state` is {hp: number},
#	what this play-through has done to the character that is not on their sheet.
#	Health on the sheet is the character's own value - what their CO comes to, and
#	the most a fight may bring them back to - while a wound is the
#	play-through's, kept here beside the flags and for the same reason
#	(Documentation/CharacterSchema.md q10). The character file therefore stays
#	whole: a new game starts the character at the Health its sheet carries,
#	whatever this save spent.
#	Nothing here touches the scene tree or an autoload, so the reader can be
#	exercised by a headless MainLoop (test_scripts/).

extends Reference

const ItemInstance = preload("res://gamePlay/ItemInstance.gd")
const CharacterDocument = preload("res://gamePlay/CharacterDocument.gd")
const FileNames = preload("res://gamePlay/FileNames.gd")

const SUPPORTED_VERSION = 1
const DEFAULT_DIR = "user://saves"
#The slot the game writes by itself as a play-through goes. One fixed name,
#	because it is written at every space: a name carrying the date, the way a
#	named slot's does, would leave a file per space.
const AUTOSAVE_NAME = "Autosave"

#FUNCTION: Build a save document
#Params: the slot name, {id, path, version?} for the module, {region,
#	location, space} (and `talk`, naming the room a talk was entered from, when
#	the save is taken inside one), the genre the game is played in, {name,
#	risk_threshold} for the player at the keyboard, the character template, the
#	world's instance list, the places with the state the play-through has for
#	them, each {region, location, space, ...}, what the play-through has marked
#	({name: number}), the people its actions have moved, each {person, to}, and
#	what the play-through has done to the character that is not on their sheet
#	({hp: number})
#Returns: the document save_to() writes
#Notes: The genre is the game's, not the player's: a game (and in a
#	multiplayer session, every participant) plays in the genre it was started
#	in. The character is written as the character document it is, so the sheet's
#	uses_current/uses_max and the inventory travel with it. The document is
#	validated by save_to() before it is written.
static func build(save_name: String, module_info: Dictionary, place: Dictionary,
		genre: String, player: Dictionary, character, instances: Array,
		places: Array = [], flags: Dictionary = {}, moves: Array = [],
		character_state: Dictionary = {}) -> Dictionary:
	var character_data = {}
	if character != null and character.has_method("to_dict"):
		character_data = CharacterDocument.document(character)
	return {
		"save_version": SUPPORTED_VERSION,
		"name": str(save_name),
		"saved_at": OS.get_datetime(),
		"module": module_info.duplicate(true),
		"genre": str(genre),
		"player": player.duplicate(true),
		"place": place.duplicate(true),
		"places": places.duplicate(true),
		"flags": flags.duplicate(true),
		"moves": moves.duplicate(true),
		"character": character_data,
		"character_state": character_state.duplicate(true),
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
	if not ItemInstance.is_number(version):
		errors.append("save_version: missing or not a number")
	elif int(version) > SUPPORTED_VERSION:
		errors.append("save_version: %d is newer than this game reads (%d)" %
			[int(version), SUPPORTED_VERSION])
	elif int(version) < 1:
		errors.append("save_version: not a known version")
	if typeof(doc.get("name")) != TYPE_STRING:
		errors.append("name: missing or not a string")
	if not ItemInstance.non_empty_string(doc.get("genre")):
		errors.append("genre: missing or not a non-empty string")
	_validate_player(doc.get("player"), errors)
	_validate_module(doc.get("module"), errors)
	_validate_place(doc.get("place"), errors)
	_validate_places(doc.get("places"), errors)
	_validate_flags(doc.get("flags"), errors)
	_validate_moves(doc.get("moves"), errors)
	CharacterDocument.validate(doc.get("character"), errors, "character")
	_validate_character_state(doc.get("character_state"), errors)

	var instances = doc.get("instances")
	if typeof(instances) != TYPE_ARRAY:
		errors.append("instances: missing or not an array")
		return errors
	var ids = {}
	var targets = []
	for i in range(instances.size()):
		ItemInstance.validate(instances[i], "instances[%d]" % i, ids, errors, true, targets)
	for target in targets:
		if not ids.has(target["id"]):
			errors.append(target["path"] + ".instance: unknown instance '" +
				target["id"] + "'")
	return errors


static func _validate_module(module_info, errors: Array) -> void:
	if typeof(module_info) != TYPE_DICTIONARY:
		errors.append("module: missing or not an object")
		return
	if not ItemInstance.non_empty_string(module_info.get("id")):
		errors.append("module.id: missing or not a non-empty string")
	if not ItemInstance.non_empty_string(module_info.get("path")):
		errors.append("module.path: missing or not a non-empty string")
	if module_info.has("version") and typeof(module_info["version"]) != TYPE_STRING:
		errors.append("module.version: not a string")


static func _validate_place(place, errors: Array) -> void:
	if typeof(place) != TYPE_DICTIONARY:
		errors.append("place: missing or not an object")
		return
	for field in ["region", "location", "space"]:
		if not ItemInstance.non_empty_string(place.get(field)):
			errors.append("place.%s: missing or not a non-empty string" % field)
	# The room a talk was entered from, where the save was taken inside one. It
	# names a place the same way `place` does, and it is left to the game to find
	# that place on load (Game._restore_talk): a room the module has dropped since
	# the save was written leaves the talk with no way out but its offering space.
	if place.has("talk"):
		if typeof(place["talk"]) != TYPE_DICTIONARY:
			errors.append("place.talk: not an object")
			return
		for field in ["region", "location", "space"]:
			if not ItemInstance.non_empty_string(place["talk"].get(field)):
				errors.append("place.talk.%s: missing or not a non-empty string" % field)


#FUNCTION: Check the list recording the state of the places reached
#Params: the list, and the error list to add to
#Returns: None
#Notes: Optional, the way the player block is: a save written before the game
#	kept this has none, and loads. When it is there every entry must name a
#	place, because an entry that names none records nothing - and the game would
#	rather refuse the save than keep less of the play-through than it holds.
#	`visited` is checked for being a flag where it is there; a place carrying
#	none is a place whose state is something else, which is what the record is
#	shaped for.
#	Whether the named place is still in the module is not asked here: a place the
#	document has dropped since the save was written is a save this reader cannot
#	fault, and the game passes that entry over as it restores (Game.gd,
#	_restore_place_states).
static func _validate_places(places, errors: Array) -> void:
	if places == null:
		return
	if typeof(places) != TYPE_ARRAY:
		errors.append("places: not an array")
		return
	for i in range(places.size()):
		if typeof(places[i]) != TYPE_DICTIONARY:
			errors.append("places[%d]: not an object" % i)
			continue
		for field in ["region", "location", "space"]:
			if not ItemInstance.non_empty_string(places[i].get(field)):
				errors.append("places[%d].%s: missing or not a non-empty string" %
					[i, field])
		if places[i].has("visited") and typeof(places[i]["visited"]) != TYPE_BOOL:
			errors.append("places[%d].visited: not a flag" % i)


#FUNCTION: Check the block recording what the play-through has marked
#Params: the block, and the error list to add to
#Returns: None
#Notes: Optional like the others: a save written before the game kept it holds
#	none, and loads with nothing marked. Every value must be a number, because a
#	flag is read as one and a condition in the module asks whether it is one -
#	and a whole number, since the number is what a condition compares.
#	A flag nothing has set is not a flag the save writes, so the block says what
#	happened and nothing else: a name in it is a name the play-through set.
static func _validate_flags(flags, errors: Array) -> void:
	if flags == null:
		return
	if typeof(flags) != TYPE_DICTIONARY:
		errors.append("flags: not an object")
		return
	for name in flags:
		var value = flags[name]
		if typeof(value) != TYPE_INT and typeof(value) != TYPE_REAL:
			errors.append("flags.%s: not a number" % str(name))
		elif int(value) != value:
			errors.append("flags.%s: not a whole number" % str(name))


#FUNCTION: Check the list recording the people the play-through moved
#Params: the list, and the error list to add to
#Returns: None
#Notes: Optional, and every entry must name a person: a move that names nobody
#	is a record of nothing, and the game would rather refuse the save than keep
#	less of the play-through than it holds. `to` is checked for being the place
#	the person was sent to - three names, or an empty list for a person taken out
#	of the module - and left unchecked when it is not, which is a move the game
#	passes over rather than one it cannot read.
#	Whether the person is still in the module, and whether the place still
#	exists, is not asked here, for the reason the place records are not asked
#	about: a module the document has changed under a save is not a fault of the
#	save, and the game passes over what it cannot do (Game.gd, _replay_moves).
static func _validate_moves(moves, errors: Array) -> void:
	if moves == null:
		return
	if typeof(moves) != TYPE_ARRAY:
		errors.append("moves: not an array")
		return
	for i in range(moves.size()):
		if typeof(moves[i]) != TYPE_DICTIONARY:
			errors.append("moves[%d]: not an object" % i)
			continue
		if not ItemInstance.non_empty_string(moves[i].get("person")):
			errors.append("moves[%d].person: missing or not a non-empty string" % i)
		#A person the play-through brought into the module has to say what they
		#	were made from: a replay makes them again rather than looking for
		#	somebody to move, and a definition nothing names is a person who
		#	cannot come back (Game._spawn_person).
		if bool(moves[i].get("spawned", false)) \
				and not ItemInstance.non_empty_string(moves[i].get("creature")):
			errors.append("moves[%d].creature: a spawned person must name their definition" % i)
		var to = moves[i].get("to")
		if to == null:
			continue
		if typeof(to) != TYPE_ARRAY:
			errors.append("moves[%d].to: not an array" % i)
			continue
		if not to.empty():
			if to.size() != 3:
				errors.append("moves[%d].to: not three names" % i)
				continue
			for k in range(to.size()):
				if not ItemInstance.non_empty_string(to[k]):
					errors.append("moves[%d].to[%d]: not a non-empty string" % [i, k])


#FUNCTION: Check the block recording what the play-through has done to the
#	character that is not on their sheet
#Params: the block, and the error list to add to
#Returns: None
#Notes: Optional like the others: a save written before the game kept hit points
#	of its own holds none, and loads - the wound it wrote into the character's
#	sheet is the Health that play-through starts from (Game._start_character_state).
#	Hit points are the only field today, and they must be a whole number for the
#	reason a flag must: they are compared and spent rather than measured. What
#	they come to is not checked - a fight takes them below 0 rather than stopping
#	at it, and a save is read for what it says, so the count is the game's
#	business (PcConflictStats.find_start_problem refuses a character at 0).
#	An empty block records nothing and is tolerated: the game starts a character
#	whose state holds no hit points from their sheet, which is what it does for a
#	save holding no block at all, so there is nothing there to be strict about.
static func _validate_character_state(state, errors: Array) -> void:
	if state == null:
		return
	if typeof(state) != TYPE_DICTIONARY:
		errors.append("character_state: not an object")
		return
	if state.empty():
		return
	var hp = state.get("hp")
	if hp == null:
		errors.append("character_state.hp: missing")
	elif typeof(hp) != TYPE_INT and typeof(hp) != TYPE_REAL:
		errors.append("character_state.hp: not a number")
	elif int(hp) != hp:
		errors.append("character_state.hp: not a whole number")


#FUNCTION: Check the block recording who was at the keyboard
#Params: the block, and the error list to add to
#Returns: None
#Notes: The player's own name may be empty - a player need not have named
#	themselves in the settings - but a block that is there must carry the two
#	fields, and the tolerance has to be a number, because that is what the save
#	exists to record. Saves written before this block existed have none, and load.
static func _validate_player(player, errors: Array) -> void:
	if player == null:
		return
	if typeof(player) != TYPE_DICTIONARY:
		errors.append("player: not an object")
		return
	if typeof(player.get("name")) != TYPE_STRING:
		errors.append("player.name: missing or not a string")
	if not ItemInstance.is_number(player.get("risk_threshold")):
		errors.append("player.risk_threshold: missing or not a number")


#FUNCTION: Write a save document
#Params: the file path, and the document
#Returns: {ok, errors}; nothing is written when the document does not validate
#Notes: Creates the saves directory when it is not there. Writing a slot that
#	already exists replaces it.
static func save_to(path: String, doc: Dictionary) -> Dictionary:
	var errors = validate(doc)
	#empty() is the Godot 3 name for what 4 calls is_empty().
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


#FUNCTION: Every save in a directory, most recent first
#Params: the directory, usually DEFAULT_DIR
#Returns: one record per *.json file: {path, ok, name, module_id, character,
#	saved_at, written_at, error}, so the load screen can list a file it cannot
#	read too
#Notes: A file that does not load is kept with its first error rather than
#	hidden: a broken save is something the player should see and delete.
#	The order is by when the save was written, newest first, because that is
#	what a player is looking for at a load screen - and because the order a
#	directory hands its files back in is not the order they were written, and
#	can differ between machines. A save's own date is what it says it was
#	written; a file that cannot be read has none, so the file's own time stands
#	in for it.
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
				"module_id": "", "character": "", "saved_at": {}, "written_at": 0,
				"error": ""}
			if read.ok:
				record["name"] = str(read.doc.get("name", record["name"]))
				record["module_id"] = str(read.doc.module.get("id", ""))
				record["character"] = str(read.doc.character.get("name", ""))
				record["saved_at"] = read.doc.get("saved_at", {})
			else:
				record["error"] = str(read.errors[0])
			record["written_at"] = written_at(record)
			saves.append(record)
		entry = dir.get_next()
	dir.list_dir_end()
	saves.sort_custom(NewestFirst.new(), "before")
	return saves


#FUNCTION: When a save was written, as a number that can be sorted
#Params: a record from list_saves
#Returns: seconds since the epoch, as the save's own date, or the file's time
#	when the save states none - a file that cannot be read states nothing
#Notes: The save's date is what the game recorded when it wrote the file; the
#	file's own time is when the bytes landed on disk, which a copy or a backup
#	restore can move. The save's word is therefore taken first, and the file's
#	only where there is no word to take.
#	Both calls are Godot 3 names: 4 has Time.get_unix_time_from_datetime_dict in
#	place of OS.get_unix_time_from_datetime, and FileAccess and DirAccess in place
#	of File and Directory - which is what every function below reaches a save with.
static func written_at(record: Dictionary) -> int:
	var stamp = record.get("saved_at")
	if typeof(stamp) == TYPE_DICTIONARY and stamp.has("year"):
		return OS.get_unix_time_from_datetime(stamp)
	var file = File.new()
	if file.file_exists(str(record.get("path", ""))):
		return file.get_modified_time(str(record["path"]))
	return 0


#Why sorting is written this way: Array.sort_custom wants an object holding the
#	comparison, and a static function has no self to hand it, so the comparison
#	lives in a class of its own. Earlier records are not compared, so saves
#	written in the same second keep the order they were found in.
#	Godot 4 hands sort_custom a Callable instead, so this class becomes a lambda.
class NewestFirst:
	func before(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("written_at", 0)) > int(b.get("written_at", 0))


#FUNCTION: Delete a save
#Params: the save's path, as list_saves reports it
#Returns: {ok, error}: whether the file is gone, and why it is not
#Notes: Deleting goes by file, the way listing does, because the save a player
#	most wants rid of is the one that will not read - a file this cannot parse
#	is still a file it can remove. Only a *.json file is removed, so a path
#	that has been mangled, or one naming a directory, says so instead of taking
#	something else with it.
static func delete(path: String) -> Dictionary:
	var out = {"ok": false, "error": ""}
	if not path.ends_with(".json"):
		out["error"] = "not a saved game: " + path
		return out
	if not File.new().file_exists(path):
		out["error"] = "there is no saved game at " + path
		return out
	var err = Directory.new().remove(path)
	if err != OK:
		out["error"] = "the saved game could not be deleted (error %d): %s" % [err, path]
		return out
	out["ok"] = true
	return out


#FUNCTION: A file name for a slot name
#Params: the directory and the name the player typed
#Returns: "<directory>/<safe name>.json"
static func save_file_path(dir_path: String, save_name: String) -> String:
	return dir_path + "/" + safe_name(save_name) + ".json"


#FUNCTION: Where the game's own save is kept
#Params: the directory, usually DEFAULT_DIR
#Returns: "<directory>/Autosave.json"
#Notes: It is a save like any other - the load screen lists it and plays it - and
#	the only thing that sets it apart is that the game writes it without being
#	asked, so it is where a play-through a closed tab interrupted is found.
static func autosave_path(dir_path: String = DEFAULT_DIR) -> String:
	return save_file_path(dir_path, AUTOSAVE_NAME)


#FUNCTION: A slot name that is safe as a file name
#Params: the name the player typed
#Returns: the name with anything outside [A-Za-z0-9 _.-] replaced, and "save"
#	when nothing usable is left
static func safe_name(save_name: String) -> String:
	return FileNames.safe_name(save_name)


#FUNCTION: A name to suggest when saving
#Params: the module id
#Returns: "<module> - <YYYY-MM-DD HH:MM>"
#Notes: The slot name is what the file is called and what the Load Game screen
#	lists, so it says which module the play-through is in and when it was written.
#	Who the character is belongs in the save, not in the name of the file holding
#	them: a save is the play-through, and the character in it can be renamed.
static func default_name(module_id: String) -> String:
	var now = OS.get_datetime()
	return "%s - %s" % [module_id, format_date(now)]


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