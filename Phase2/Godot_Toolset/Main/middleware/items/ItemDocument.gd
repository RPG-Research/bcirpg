#ITEM DOCUMENT:
#	Load, validate and save the items side of a module document (JSON).
#	The document is the module's: its header (version, module, system, notes) and
#	its regions, with the item definitions in its "items" subschema. This class
#	reads and writes only that subschema - it carries the regions through and never
#	writes them - and it takes paths from the caller, so the same document is a file
#	today and whatever the module toolset makes it tomorrow.
#	Ownership is by section. Every writer declares the sections it changed; a save
#	from a stale revision merges the changed sections when untouched elsewhere and
#	refuses when they were. The items are one section, the regions another, so the
#	items wizard and a module editor can share one file.
#	The file says which module it belongs to and which game system its numbers are
#	written in, both once at the top: the system belongs to the module rather than
#	to each item, so one file cannot hold items that disagree about it. Written
#	before this, the system sits on each item - read here, never rewritten on load.
#	The items had a file of their own before the module document held them: a
#	document with item_definitions at the top is lifted into the module shape on
#	the way in, and written back in it.
#	Two things are put in one shape on the way in and on the way out, so that what
#	the toolset reads, draws and writes is one spelling of each: a container's slot
#	count, which a document may leave to this side to work out, and the actions a
#	space or a conversation entry does as the player arrives, which an older
#	document states as a single action beside the rest of the record's fields
#	(ModuleActions.with_list). Neither is this side's to author; both are read by
#	every screen that draws the regions, so the shape is settled before any of them
#	sees the document.

extends Reference

const GameSystems = preload("res://middleware/systems/GameSystems.gd")
const Conversations = preload("res://middleware/module/Conversations.gd")
const Actions = preload("res://middleware/module/ModuleActions.gd")
const WeaponRanges = preload("res://middleware/ranges/WeaponRanges.gd")
const ItemResolutions = preload("res://middleware/resolutions/ItemResolutions.gd")

const VERSION = "module-schema-draft-1"

const SECTIONS = ["version", "module", "system", "_notes", "regions", "items", "creatures",
	"flags"]

const ASPECTS = ["takeable", "weapon", "equip", "container", "charges", "plot", "scripts",
	"breakable"]

const RESOLUTIONS = ItemResolutions.IDS

const RANGES = WeaponRanges.IDS

const MESSAGES = ["success", "failure", "empty"]


#FUNCTION: The empty document
#Returns: a document for a file that is not there yet
#Notes: A new items file is a new module document: the module and the regions are
#	empty because this side writes neither, the system is the toolset's default
#	because every document that saves names one, and the items section is empty.
func empty_document() -> Dictionary:
	return {
		"version": VERSION,
		"module": "",
		"system": GameSystems.DEFAULT,
		"_notes": [],
		"regions": [],
		"items": {"item_definitions": []},
	}


#FUNCTION: The module document's shape
#Params: a document as a file or a caller handed it
#Returns: the same document with its items in the items subschema
#Notes: A document with item_definitions at the top is the items file the wizard
#	wrote before the module document held them; it is lifted here rather than being
#	refused, so the file an author was working on opens as it was. The version is
#	the document's, and a key neither shape knows - a placement list written before
#	placement moved to the holder, say - rides through untouched, the way the form
#	keeps a key it draws no widget for.
func _normalize(doc: Dictionary) -> Dictionary:
	if typeof(doc) != TYPE_DICTIONARY:
		return doc
	if typeof(doc.get("items")) == TYPE_DICTIONARY:
		return doc
	if typeof(doc.get("item_definitions")) != TYPE_ARRAY:
		return doc
	var out = {
		"version": VERSION,
		"module": doc.get("module", ""),
		"system": doc.get("system", ""),
		"_notes": doc.get("_notes", []),
		"regions": doc.get("regions", []),
		"items": {"item_definitions": doc["item_definitions"]},
	}
	for key in doc.keys():
		if key == "item_definitions" or out.has(key):
			continue
		out[key] = doc[key]
	return out


#FUNCTION: A slot count for every container that states none
#Params: a document
#Returns: the same document, every container that had no count given one
#Notes: NWN says only that a thing is a container - `HasInventory` - and the
#	module carries no capacity, so the conversion writes `container: {}` for the
#	chests and bags it defines. Rather than leaving those as a fault the author
#	cannot fix from the form, the toolset gives each one a floor: the most things
#	any one placement of it holds (a chest with five things in it has at least
#	five slots), and 1 when nothing is placed in it. A count the file states is
#	kept as it is, and one that is there but not a number is left for the
#	validator to refuse rather than silently replaced. Called on the way in and on
#	the way out, so the editor reads the number and a save writes it.
func _with_container_slots(doc: Dictionary) -> Dictionary:
	var definitions = definitions_of(doc)
	if definitions.empty():
		return doc
	var holds = {}
	for entry in _space_provisions(doc):
		if typeof(entry["value"]) == TYPE_ARRAY:
			_count_contents(entry["value"], holds)
	for definition in definitions:
		if typeof(definition) != TYPE_DICTIONARY:
			continue
		var aspects = definition.get("aspects")
		if typeof(aspects) != TYPE_DICTIONARY:
			continue
		var container = aspects.get("container")
		if typeof(container) != TYPE_DICTIONARY or container.has("slots"):
			continue
		var tag = str(definition.get("id", ""))
		container["slots"] = max(1, int(holds.get(tag, 0)))
	return doc


# The most a placement of each tag holds, counted beside the placements: an
# item's own contents are counted for the container that holds it, and a
# container inside that one is counted on its own, so a chest holding a bag asks
# for the bag's slot, not the bag's contents.
func _count_contents(items: Array, holds: Dictionary) -> void:
	for item in items:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var tag = str(item.get("id", ""))
		var contents = item.get("contents")
		var held = contents.size() if typeof(contents) == TYPE_ARRAY else 0
		if tag != "" and int(holds.get(tag, 0)) < held:
			holds[tag] = held
		if typeof(contents) == TYPE_ARRAY:
			_count_contents(contents, holds)


#FUNCTION: The definitions
#Params: a document
#Returns: its item definitions, as the array the document holds
#Notes: The array itself rather than a copy: the editor appends to and replaces
#	records in it, and what it edits is the document it holds. A document in the
#	old shape is read from where it keeps them.
func definitions_of(doc: Dictionary) -> Array:
	var items = doc.get("items")
	if typeof(items) == TYPE_DICTIONARY:
		var definitions = items.get("item_definitions")
		if typeof(definitions) == TYPE_ARRAY:
			return definitions
	var legacy = doc.get("item_definitions")
	return legacy if typeof(legacy) == TYPE_ARRAY else []


#FUNCTION: The validator's messages with the records they name made readable
#Params: the messages, and the document they were found in
#Returns: the same messages, each definition named by its tag as well as its place
#Notes: The validator addresses a definition by its index in the array, which is
#	how it walks the document; an author reading the list thinks in tags. A
#	message about `items.item_definitions[6]` is answered as being about that
#	place and `p1d10seb_loot`. Display only - what is refused or written is the
#	validator's own words - and a message naming a place no definition holds is
#	left as it was.
func named_problems(errors: Array, doc: Dictionary) -> Array:
	var definitions = definitions_of(doc)
	var out = []
	for line in errors:
		out.append(_named_problem(str(line), definitions))
	return out


func _named_problem(line: String, definitions: Array) -> String:
	var prefix = "items.item_definitions["
	var start = line.find(prefix)
	if start < 0:
		return line
	var open = start + prefix.length()
	var close = line.find("]", open)
	if close < 0:
		return line
	var index = int(line.substr(open, close - open))
	if index < 0 or index >= definitions.size():
		return line
	var definition = definitions[index]
	if typeof(definition) != TYPE_DICTIONARY:
		return line
	var tag = str(definition.get("id", ""))
	if tag == "":
		return line
	return line.substr(0, close + 1) + " (" + tag + ")" + line.substr(close + 1)


#FUNCTION: The creatures
#Params: a document
#Returns: its creature definitions, as the array the document holds
#Notes: The items section one noun over (ModuleSchemas.md §3). A document
#	written before the section existed has none, and one that has never had a
#	creature edited has no section at all: the empty array says so either way.
func creatures_of(doc: Dictionary) -> Array:
	if typeof(doc) != TYPE_DICTIONARY:
		return []
	var creatures = doc.get("creatures")
	if typeof(creatures) != TYPE_DICTIONARY:
		return []
	var definitions = creatures.get("creature_definitions")
	return definitions if typeof(definitions) == TYPE_ARRAY else []


#FUNCTION: The creatures' own rules
#Params: a document, and whether the save's stricter rules apply
#Returns: what is wrong with the creatures section, and with the people placed in
#	spaces from it
#Notes: What the creatures window gates its save on. `validate` is the whole
#	document and refuses a save on any section's faults, which would leave the
#	creatures unwritable in a module whose items or regions already have them
#	(Module_Demo_004_Tempestia.json is one); a screen that owns a section checks
#	that section and reports the rest, the way the regions editor does
#	(ModuleEditor.md §8 q12).
func creature_errors(doc: Dictionary, strict := false) -> Array:
	return _validate_creatures(doc, strict)


#FUNCTION: Load
#Params: path to an items file
#Returns: {ok, exists, doc, revision, errors}
#Notes: Absence is "no items", not an error. Parse failures and dangling
#	references are errors; unknown and deferred fields are tolerated.
func load_path(path: String) -> Dictionary:
	var out = {"ok": true, "exists": false, "doc": {}, "revision": "", "errors": []}
	var f = File.new()
	if not f.file_exists(path):
		out.doc = empty_document()
		return out
	out.exists = true
	var text = _read_text(path)
	if text == null:
		out.ok = false
		out.errors.append("cannot read: " + path)
		out.doc = empty_document()
		return out
	out.revision = text.md5_text()
	var parsed = JSON.parse(text)
	if parsed.error != OK:
		out.ok = false
		out.errors.append("parse error at line %d: %s" % [parsed.error_line, path])
		out.doc = empty_document()
		return out
	if typeof(parsed.result) != TYPE_DICTIONARY:
		out.ok = false
		out.errors.append("top level is not an object: " + path)
		out.doc = empty_document()
		return out
	out.doc = _with_container_slots(Actions.with_list(_normalize(parsed.result)))
	out.errors = validate(out.doc, false)
	if not out.errors.empty():
		out.ok = false
	return out


#FUNCTION: Validate
#Params: document, strict (save) or tolerant (load)
#Returns: array of messages; empty means valid
#Notes: Tolerant mode checks identity, duplication and reference integrity only.
#	Strict mode adds the shapes and cross-field dependencies. A document in the
#	old shape is read as the module document it is lifted into, so a caller may
#	hand either shape to either function.
func validate(doc: Dictionary, strict: bool) -> Array:
	var errors = []
	doc = _normalize(doc)
	if typeof(doc) != TYPE_DICTIONARY:
		errors.append("document is not an object")
		return errors
	var items = doc.get("items")
	if typeof(items) != TYPE_DICTIONARY:
		errors.append("items: missing or not an object")
		return errors
	if not items.has("item_definitions") or typeof(items["item_definitions"]) != TYPE_ARRAY:
		errors.append("items.item_definitions: missing or not an array")
		return errors
	if strict:
		if not doc.has("version") or typeof(doc["version"]) != TYPE_STRING:
			errors.append("version: missing or not a string")
		if doc.has("module") and typeof(doc["module"]) != TYPE_STRING:
			errors.append("module: not a string")
		if not doc.has("system") or typeof(doc["system"]) != TYPE_STRING or doc["system"] == "":
			errors.append("system: missing or empty")
		if doc.has("_notes") and typeof(doc["_notes"]) != TYPE_ARRAY:
			errors.append("_notes: not an array")
		if doc.has("regions") and typeof(doc["regions"]) != TYPE_ARRAY:
			errors.append("regions: not an array")

	var definitions = items["item_definitions"]
	var ids = {}
	for i in range(definitions.size()):
		var definition = definitions[i]
		var path = "items.item_definitions[%d]" % i
		if typeof(definition) != TYPE_DICTIONARY:
			errors.append(path + ": not an object")
			continue
		if not definition.has("id") or typeof(definition["id"]) != TYPE_STRING or definition["id"] == "":
			errors.append(path + ".id: missing or empty")
		elif ids.has(definition["id"]):
			errors.append(path + ".id: duplicate " + str(definition["id"]))
		else:
			ids[definition["id"]] = true
		if strict:
			errors.append_array(_validate_definition(definition, path))

	errors.append_array(_validate_placements_in(doc, ids))
	errors.append_array(_validate_creatures(doc, strict))
	return errors


#FUNCTION: System
#Params: a document
#Returns: the module's game system, or "" when the document says nothing usable
#Notes: The system belongs to the module, so the document carries it once, at the
#	top, beside the module it names. Records written before that carry it on each
#	item - the wizard stamped every one it made - so they are read here rather
#	than rewritten on load: a load that put a key into the document the file does
#	not have would make the next save read its own lift as another writer's
#	change to a section this run never touched. Items that disagree say nothing,
#	and the caller falls back the way it does for a file with no items yet.
func system_of(doc: Dictionary) -> String:
	if typeof(doc) != TYPE_DICTIONARY:
		return ""
	if doc.has("system") and typeof(doc["system"]) == TYPE_STRING and doc["system"] != "":
		return doc["system"]
	var agreed = ""
	for definition in definitions_of(doc):
		if typeof(definition) != TYPE_DICTIONARY:
			continue
		var each = str(definition.get("system", ""))
		if each == "":
			continue
		if agreed == "":
			agreed = each
		elif agreed != each:
			return ""
	return agreed


# What a file named for a module's items ends in. The module's name is what is
# left of it, so a file says which module it belongs to without the author typing
# it twice.
const ITEMS_SUFFIX := "_items.json"


#FUNCTION: The module a file names
#Params: the document's path
#Returns: the module's name: the file's, without the extension
#Notes: Derived rather than stored, so the name a file claims and the name it is
#	written under cannot drift apart. An old companion file still carries the
#	suffix that said it holds items, which is taken off too; any other name keeps
#	its own with the extension off.
func module_name_for(path: String) -> String:
	var name = path.get_file()
	if name.ends_with(ITEMS_SUFFIX):
		return name.substr(0, name.length() - ITEMS_SUFFIX.length())
	return name.get_basename()


#FUNCTION: Changed sections
#Params: the document as it was loaded, and the document about to be written
#Returns: the sections whose value differs between the two
#Notes: What a save declares as its own: the merge hands a writer only the
#	sections it changed, so a section this run left alone must not be named
#	here. Naming one would make another writer's edit to it a conflict with a
#	change that never happened.
func changed_sections(base: Dictionary, doc: Dictionary) -> Array:
	var changed = []
	for section in SECTIONS:
		if not _deep_equal(_section(base, section), _section(doc, section)):
			changed.append(section)
	return changed


func _is_int(value) -> bool:
	# Godot 3.5 JSON parses every number as a float, so "int" means "integral".
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) == TYPE_REAL:
		return value == floor(value)
	return false


#FUNCTION: The creatures section
#Params: a document, and whether the save's stricter rules apply
#Returns: messages for every fault in the section and every occupant that names
#	nothing in it
#Notes: The section is optional - a module that defines no creature has none, and
#	a file written before it existed reads the same way - but one that is there has
#	the shape the schema gives: `creature_definitions`, records with the item
#	side's id alphabet and a name. A save also wants a conversation a definition
#	names to be one the document holds, which is what the picker offers and what
#	keeps the two halves of the module from drifting apart. The occupants are
#	checked last, in the spaces that hold them, because a person may not be placed
#	from a creature its own module does not define, nor carry a conversation its
#	own module does not hold (ModuleSchemas.md §3). The walk is the placement walk
#	one noun over, so the two sides refuse the same fault in the same words.
func _validate_creatures(doc: Dictionary, strict: bool) -> Array:
	var errors = []
	var creatures = doc.get("creatures")
	if creatures == null:
		return errors
	if typeof(creatures) != TYPE_DICTIONARY:
		errors.append("creatures: not an object")
		return errors
	if not creatures.has("creature_definitions") or typeof(creatures["creature_definitions"]) != TYPE_ARRAY:
		errors.append("creatures.creature_definitions: missing or not an array")
		return errors
	var definitions = creatures["creature_definitions"]
	var ids = {}
	for i in range(definitions.size()):
		var definition = definitions[i]
		var path = "creatures.creature_definitions[%d]" % i
		if typeof(definition) != TYPE_DICTIONARY:
			errors.append(path + ": not an object")
			continue
		if not definition.has("id") or typeof(definition["id"]) != TYPE_STRING or definition["id"] == "":
			errors.append(path + ".id: missing or empty")
		elif ids.has(definition["id"]):
			errors.append(path + ".id: duplicate " + str(definition["id"]))
		else:
			ids[definition["id"]] = true
		if strict:
			if not definition.has("name") or typeof(definition["name"]) != TYPE_DICTIONARY:
				errors.append(path + ".name: missing or not an object")
			else:
				errors.append_array(_validate_text(definition["name"], path + ".name"))
			if definition.has("conversation"):
				if typeof(definition["conversation"]) != TYPE_STRING or definition["conversation"] == "":
					errors.append(path + ".conversation: missing or empty")
				elif not Conversations.holds(doc, definition["conversation"]):
					errors.append(path + ".conversation: names no conversation in this document")
			# What the person is worth in a fight is checked whether a save is being
			# written or a window is reporting: the game refuses a broken block
			# either way, so a report that passed one would be promising a module
			# the game will not load.
			errors.append_array(_validate_fight(definition, path))
	errors.append_array(_validate_occupants_in(doc, ids, strict))
	return errors


#FUNCTION: The numbers a person fights with
#Params: a creature definition, and the path to report it at
#Returns: messages for every fault in its `fight` block
#Notes: gamePlay/ModuleDocument.gd's _validate_fight, rule for rule and message
#	for message: the capability scores a conflict reads off them, the hit points
#	taken off them, and the point at which they give up. A definition with no
#	`fight` block is no fault - a module need not say what anyone is worth, and
#	then the demo opponent stands in for them - and `as_written` is read here no
#	more than it is at play: it is the source's own numbers kept beside the
#	play's, for a reader comparing the two files.
func _validate_fight(definition: Dictionary, path: String) -> Array:
	var errors = []
	if not definition.has("fight"):
		return errors
	var fight = definition["fight"]
	var fight_path = path + ".fight"
	if typeof(fight) != TYPE_DICTIONARY:
		errors.append(fight_path + ": not an object")
		return errors
	var caps = fight.get("caps")
	if typeof(caps) != TYPE_DICTIONARY or caps.empty():
		errors.append(fight_path + ".caps: missing or not a non-empty object")
	else:
		for cap_name in caps:
			var score = caps[cap_name]
			if typeof(score) != TYPE_INT and typeof(score) != TYPE_REAL:
				errors.append("%s.caps.%s: not a number" % [fight_path, str(cap_name)])
			elif int(score) < 0 or int(score) > 100:
				errors.append("%s.caps.%s: %s is not a percentile score (0 to 100)"
					% [fight_path, str(cap_name), str(score)])
	var hit_points = fight.get("hp")
	if typeof(hit_points) != TYPE_INT and typeof(hit_points) != TYPE_REAL:
		errors.append(fight_path + ".hp: missing or not a number")
	elif int(hit_points) < 1:
		errors.append(fight_path + ".hp: a fight starts at 1 hit point or more")
	if fight.has("yields_at"):
		var gives_up = fight["yields_at"]
		if typeof(gives_up) != TYPE_INT and typeof(gives_up) != TYPE_REAL:
			errors.append(fight_path + ".yields_at: not a number")
		elif int(gives_up) < 0:
			errors.append(fight_path + ".yields_at: not a number of hit points")
	return errors


#FUNCTION: Occupant validation
#Params: a document, the creature definitions' ids, and whether the save's stricter
#	rules apply
#Returns: messages for every occupant that names nothing an id defines
#Notes: An occupant is held by its space (§4), and its `creature` is the
#	definition a player is shown - the reference the items side already refuses to
#	let dangle. Only the reference and the placement's own tag are checked here:
#	the rest of a person's placement is the regions side's (q14 there). A save also
#	wants the conversation a placement carries to be one the document holds, the
#	same rule as a definition's; a load tolerates it, so a file whose spaces have
#	not caught up can still be opened and fixed.
func _validate_occupants_in(doc: Dictionary, ids: Dictionary, strict: bool) -> Array:
	var errors = []
	for entry in _space_occupants(doc):
		if typeof(entry["value"]) != TYPE_ARRAY:
			errors.append(entry["path"] + ": not an array")
			continue
		for i in range(entry["value"].size()):
			var person = entry["value"][i]
			var path = entry["path"] + ("[%d]" % i)
			if typeof(person) != TYPE_DICTIONARY:
				errors.append(path + ": not an object")
				continue
			if not person.has("id") or typeof(person["id"]) != TYPE_STRING or person["id"] == "":
				errors.append(path + ".id: missing or empty")
			if not person.has("creature") or typeof(person["creature"]) != TYPE_STRING:
				errors.append(path + ".creature: missing or not a string")
			elif not ids.has(person["creature"]):
				errors.append(path + ".creature: references unknown creature definition "
					+ str(person["creature"]))
			if strict and typeof(person.get("conversation")) == TYPE_STRING \
					and person["conversation"] != "" \
					and not Conversations.holds(doc, person["conversation"]):
				errors.append(path + ".conversation: names no conversation in this document")
	return errors


# The spaces' occupant lists, the way `_space_provisions` reaches the provision
# lists: a {path, value} entry for every space that holds an occupants key.
func _space_occupants(doc: Dictionary) -> Array:
	var found = []
	var regions = doc.get("regions")
	if typeof(regions) != TYPE_ARRAY:
		return found
	for r in range(regions.size()):
		var region = regions[r]
		if typeof(region) != TYPE_DICTIONARY:
			continue
		var locations = region.get("locations")
		if typeof(locations) != TYPE_ARRAY:
			continue
		for l in range(locations.size()):
			var location = locations[l]
			if typeof(location) != TYPE_DICTIONARY:
				continue
			var spaces = location.get("spaces")
			if typeof(spaces) != TYPE_ARRAY:
				continue
			for s in range(spaces.size()):
				var space = spaces[s]
				if typeof(space) != TYPE_DICTIONARY or not space.has("occupants"):
					continue
				found.append({
					"path": "regions[%d].locations[%d].spaces[%d].occupants" % [r, l, s],
					"value": space["occupants"],
				})
	return found


#FUNCTION: The people placed from a creature
#Params: a document, and a creature definition's id
#Returns: the occupant objects that name it, in the order they are written
#Notes: What the creatures editor asks before it removes or renames a definition:
#	an occupant naming a creature the module no longer defines would not load, so
#	the refusal and the validator's complaint are one and the same walk.
func occupants_of(doc: Dictionary, id: String) -> Array:
	var found = []
	for entry in _space_occupants(doc):
		if typeof(entry["value"]) != TYPE_ARRAY:
			continue
		for person in entry["value"]:
			if typeof(person) == TYPE_DICTIONARY and str(person.get("creature", "")) == id:
				found.append(person)
	return found


func _validate_definition(definition: Dictionary, path: String) -> Array:
	var errors = []
	# A definition's own "system" is not checked: the system belongs to the module
	# now, and a file written before that carries one on each item. system_of()
	# reads those; a save writes the module's, and leaves them where they are.
	if not definition.has("name") or typeof(definition["name"]) != TYPE_DICTIONARY:
		errors.append(path + ".name: missing or not an object")
	else:
		errors.append_array(_validate_text(definition["name"], path + ".name"))
	if definition.has("description"):
		if typeof(definition["description"]) != TYPE_DICTIONARY:
			errors.append(path + ".description: not an object")
		else:
			errors.append_array(_validate_text(definition["description"], path + ".description"))
	if definition.has("stackable") and typeof(definition["stackable"]) != TYPE_BOOL:
		errors.append(path + ".stackable: not a bool")
	# What the thing is worth and what it weighs. Three bare numbers with no unit
	# settled yet (#120), so one is written whole rather than as a notation to
	# convert: the schema registers each as an int, and a scale that is not
	# decided is a question about what the number means, not about its shape.
	if definition.has("economy"):
		# A price and a weight are a thing in a hand's: a chest, a barrel or a
		# tree has no price and nothing to pack, so where a definition states the
		# three numbers its kind must be a player's to pick up. The pair is
		# checked once here rather than field by field, because it is one rule
		# (aspects.takeable, ModuleSchemas.md §4).
		var aspects = definition.get("aspects", {})
		var carried = aspects.get("takeable") if typeof(aspects) == TYPE_DICTIONARY else null
		if typeof(carried) != TYPE_BOOL or not carried:
			errors.append(path + ".economy: a thing a player cannot pick up has no cost, "
				+ "weight or resale value")
		var economy = definition["economy"]
		if typeof(economy) != TYPE_DICTIONARY:
			errors.append(path + ".economy: not an object")
		else:
			for field in ["cost", "weight", "resale_value"]:
				if economy.has(field) and not _is_int(economy[field]):
					errors.append("%s.economy.%s: not an int" % [path, field])
	if definition.has("skill_gate"):
		errors.append_array(_validate_gate(definition["skill_gate"], path + ".skill_gate"))
	if definition.has("aspects"):
		errors.append_array(_validate_aspects(definition["aspects"], path + ".aspects"))
	if definition.has("uses"):
		errors.append_array(_validate_uses(definition, path))
	return errors


#FUNCTION: A level as the module writes it
#Params: the value, and the path to name it by
#Returns: messages for every fault in the value's shape
#Notes: The schema's `level` (item_schema.json's grammar): the notation the author
#	writes in `raw`, and the number the game reads in `backend`. The backend is
#	not checked, because a scale that is not decided yet (#122) leaves it null and
#	a file written before that may hold anything there; what a level must have is
#	its raw, so that the author's own words are never lost.
func _validate_level(value, path: String) -> Array:
	var errors = []
	if typeof(value) != TYPE_DICTIONARY:
		errors.append(path + ": not an object")
		return errors
	if not value.has("raw") or typeof(value["raw"]) != TYPE_STRING:
		errors.append(path + ".raw: missing or not a string")
	return errors


func _validate_text(value, path: String) -> Array:
	var errors = []
	if not value.has("default") or typeof(value["default"]) != TYPE_STRING:
		errors.append(path + ".default: missing or not a string")
	if value.has("overrides"):
		if typeof(value["overrides"]) != TYPE_ARRAY:
			errors.append(path + ".overrides: not an array")
		else:
			for i in range(value["overrides"].size()):
				var override = value["overrides"][i]
				var opath = path + (".overrides[%d]" % i)
				if typeof(override) != TYPE_DICTIONARY:
					errors.append(opath + ": not an object")
					continue
				if not override.has("genre") or typeof(override["genre"]) != TYPE_STRING \
						or override["genre"] == "":
					errors.append(opath + ".genre: missing or empty")
				if not override.has("value") or typeof(override["value"]) != TYPE_STRING:
					errors.append(opath + ".value: missing or not a string")
	return errors


func _validate_gate(gate, path: String) -> Array:
	var errors = []
	if typeof(gate) != TYPE_DICTIONARY:
		errors.append(path + ": not an object")
		return errors
	if not gate.has("skill") or typeof(gate["skill"]) != TYPE_STRING or gate["skill"] == "":
		errors.append(path + ".skill: missing or empty")
	if gate.has("required_level"):
		errors.append_array(_validate_level(gate["required_level"], path + ".required_level"))
	if gate.has("refusal"):
		if typeof(gate["refusal"]) != TYPE_DICTIONARY:
			errors.append(path + ".refusal: not an object")
		else:
			errors.append_array(_validate_text(gate["refusal"], path + ".refusal"))
	return errors


# What a definition says it is, checked against the aspects this tool knows
# (ASPECTS): a key that is not one of them is refused, so an aspect no form draws
# is news to the author rather than a field silently kept until a window writes
# over it. The game has no list of its own - it reads the aspects it knows through
# ItemProjection and Game and rides the rest along - so this is the toolset holding
# the document to the schema it writes rather than a rule the two sides share, and
# a name added here is one the game ignores.
func _validate_aspects(aspects, path: String) -> Array:
	var errors = []
	if typeof(aspects) != TYPE_DICTIONARY:
		errors.append(path + ": not an object")
		return errors
	for key in aspects.keys():
		if not ASPECTS.has(key):
			errors.append(path + ": unknown aspect " + str(key))
	if aspects.has("weapon"):
		var weapon = aspects["weapon"]
		if typeof(weapon) != TYPE_DICTIONARY:
			errors.append(path + ".weapon: not an object")
		else:
			if not weapon.has("damage"):
				errors.append(path + ".weapon.damage: missing or not an object")
			else:
				errors.append_array(_validate_level(weapon["damage"], path + ".weapon.damage"))
			# The flat adjustment a fight adds while the thing is worn
			# (ItemProjection): a bare number, not a level, because it is a
			# number of the fight's own scale rather than a notation to convert.
			if weapon.has("damage_modifier") and not _is_int(weapon["damage_modifier"]):
				errors.append(path + ".weapon.damage_modifier: not an int")
			if weapon.has("range"):
				var reach = weapon["range"]
				if typeof(reach) != TYPE_DICTIONARY:
					errors.append(path + ".weapon.range: not an object")
				else:
					if not reach.has("type") or not RANGES.has(reach["type"]):
						errors.append(path + ".weapon.range.type: missing or not " + str(RANGES))
					if reach.has("max_range") and not _is_int(reach["max_range"]):
						errors.append(path + ".weapon.range.max_range: not an int")
					if (reach.has("max_range") and not reach.has("type")):
						errors.append(path + ".weapon.range.max_range: requires range.type")
	if aspects.has("equip"):
		var equip = aspects["equip"]
		if typeof(equip) != TYPE_DICTIONARY:
			errors.append(path + ".equip: not an object")
		else:
			if not equip.has("slot") or typeof(equip["slot"]) != TYPE_STRING:
				errors.append(path + ".equip.slot: missing or not a string")
			# The armour class the thing adds while it is worn
			# (ItemProjection): a level, because it is a notation to convert
			# once the defence scale is decided (#122).
			if equip.has("defense"):
				errors.append_array(_validate_level(equip["defense"], path + ".equip.defense"))
	if aspects.has("container"):
		var container = aspects["container"]
		if typeof(container) != TYPE_DICTIONARY:
			errors.append(path + ".container: not an object")
		elif container.has("slots") and not _is_int(container["slots"]):
			# A container with no count is given one on the way in and out
			# (_with_container_slots), so only a stated non-number is a fault.
			errors.append(path + ".container.slots: not an int")
	if aspects.has("charges"):
		var charges = aspects["charges"]
		if typeof(charges) != TYPE_DICTIONARY:
			errors.append(path + ".charges: not an object")
		elif not charges.has("max") or not _is_int(charges["max"]):
			errors.append(path + ".charges.max: missing or not an int")
	# What a bash works through: the hit points, and the hardness a blow is
	# blunted by first. Only the numbers are here - whether a thing can be bashed
	# at all is said by having a `bash` use, and `plot` means something else
	# (cannot be sold or dropped), so neither is a field of this block.
	if aspects.has("breakable"):
		var breakable = aspects["breakable"]
		if typeof(breakable) != TYPE_DICTIONARY:
			errors.append(path + ".breakable: not an object")
		else:
			if not _is_int(breakable.get("hp")):
				errors.append(path + ".breakable.hp: missing or not an int")
			elif int(breakable["hp"]) < 1:
				errors.append(path + ".breakable.hp: a thing has 1 hit point or more")
			# Optional: a thing that states none is one whose damage is not
			# blunted, so the field is left out rather than written as 0.
			if breakable.has("hardness"):
				if not _is_int(breakable["hardness"]):
					errors.append(path + ".breakable.hardness: not an int")
				elif int(breakable["hardness"]) < 0:
					errors.append(path + ".breakable.hardness: not a hardness (0 or more)")
	# Whether the kind is a player's to pick up at all: the line the source itself
	# draws between an item and a placeable, stated on the definition (the
	# converter reads it there, and ModuleSchemas.md §4 says what a placement's
	# own `takeable` does beside it). A flag, so the only fault is not being one.
	if aspects.has("takeable") and typeof(aspects["takeable"]) != TYPE_BOOL:
		errors.append(path + ".takeable: not a bool")
	if aspects.has("plot") and typeof(aspects["plot"]) != TYPE_BOOL:
		errors.append(path + ".plot: not a bool")
	if aspects.has("scripts") and typeof(aspects["scripts"]) != TYPE_ARRAY:
		errors.append(path + ".scripts: not an array")
	return errors


func _validate_uses(definition: Dictionary, path: String) -> Array:
	var errors = []
	var uses = definition["uses"]
	if typeof(uses) != TYPE_ARRAY:
		errors.append(path + ".uses: not an array")
		return errors
	for i in range(uses.size()):
		var use = uses[i]
		var upath = path + (".uses[%d]" % i)
		if typeof(use) != TYPE_DICTIONARY:
			errors.append(upath + ": not an object")
			continue
		if not use.has("id") or typeof(use["id"]) != TYPE_STRING or use["id"] == "":
			errors.append(upath + ".id: missing or empty")
		if use.has("requires"):
			errors.append_array(_validate_requires(use["requires"], upath + ".requires"))
		if use.has("skill_gate"):
			errors.append_array(_validate_gate(use["skill_gate"], upath + ".skill_gate"))
		if use.has("resolution"):
			var resolution = use["resolution"]
			if typeof(resolution) != TYPE_DICTIONARY:
				errors.append(upath + ".resolution: not an object")
			else:
				if not resolution.has("kind") or not RESOLUTIONS.has(resolution["kind"]):
					errors.append(upath + ".resolution.kind: missing or not " + str(RESOLUTIONS))
				if resolution.has("kind") and resolution["kind"] == "check":
					if not resolution.has("skill") or typeof(resolution["skill"]) != TYPE_STRING:
						errors.append(upath + ".resolution.skill: a check requires a skill")
				# The adjustment to the roll, in the game's own percentile scale
				# (§6), the way a weapon's damage modifier is: a bare number of the
				# fight's scale and not a notation to convert, so one is written
				# whole and 0 is left out rather than stated.
				if resolution.has("modifier") and not _is_int(resolution["modifier"]):
					errors.append(upath + ".resolution.modifier: not an int")
		if use.has("description"):
			var description = use["description"]
			if typeof(description) != TYPE_DICTIONARY:
				errors.append(upath + ".description: not an object")
			else:
				for key in description.keys():
					if not MESSAGES.has(key):
						errors.append(upath + ".description: unknown message " + str(key))
					else:
						errors.append_array(_validate_text(description[key], upath + ".description." + key))
		if use.has("consumes"):
			var consumes = use["consumes"]
			#The other form a cost is written in: `true` for a use that is the
			#	thing's own last, which needs no pool and no stack - the instance
			#	is taken when the use comes off (ItemSchemas.md §8, Game._spend_use).
			#	A `false` states no cost at all, so it is refused rather than read
			#	as one: a use that costs nothing leaves the field out.
			if typeof(consumes) == TYPE_BOOL:
				if not consumes:
					errors.append(upath + ".consumes: false is not a cost; leave it out")
			elif typeof(consumes) != TYPE_DICTIONARY:
				errors.append(upath + ".consumes: not an object or true")
			else:
				if consumes.has("charges") and not _is_int(consumes["charges"]):
					errors.append(upath + ".consumes.charges: not an int")
				if consumes.has("charges") and not _has_charges(definition):
					errors.append(upath + ".consumes.charges: requires aspects.charges")
				if consumes.has("quantity"):
					if not _is_int(consumes["quantity"]):
						errors.append(upath + ".consumes.quantity: not an int")
					elif not definition.get("stackable", false):
						errors.append(upath + ".consumes.quantity: requires stackable")
		if use.has("effect"):
			var effect = use["effect"]
			if typeof(effect) != TYPE_DICTIONARY:
				errors.append(upath + ".effect: not an object")
			else:
				if effect.has("stats") and typeof(effect["stats"]) != TYPE_ARRAY:
					errors.append(upath + ".effect.stats: not an array")
				if effect.has("amount"):
					errors.append_array(_validate_level(effect["amount"], upath + ".effect.amount"))
				# How long the effect lasts. A level like the amount, and optional
				# the same way: a use whose effect is over at once states none, so
				# the key being absent is not a fault - and neither is a null,
				# which is what a level with no number yet is written as (#120).
				if effect.has("duration") and effect["duration"] != null:
					errors.append_array(_validate_level(effect["duration"], upath + ".effect.duration"))
	return errors


#FUNCTION: What a use asks before it happens
#Params: the condition as the record states it, and the path to name it by
#Returns: messages for every fault in the condition's shape
#Notes: The same rule the game keeps (ModuleDocument._validate_requires), which
#	is also the rule a space's action and a choice are held to: a person standing
#	here, what the play-through is carrying, the flags its own words have set, and
#	whether the place has been shown before this arrival. Several questions are
#	`flags`, one test for each, all of which must hold; asking the same thing both
#	ways at once is refused. The game goes one step further and checks that a
#	`carries` names a definition the module holds; here the shape is all that is
#	read, the way `occupant` is read everywhere in the toolset.
func _validate_requires(requires, path: String) -> Array:
	var errors = []
	if typeof(requires) != TYPE_DICTIONARY:
		errors.append(path + ": not an object")
		return errors
	if requires.has("occupant"):
		if typeof(requires["occupant"]) != TYPE_STRING or requires["occupant"] == "":
			errors.append(path + ".occupant: not a non-empty string")
	if requires.has("carries"):
		if typeof(requires["carries"]) != TYPE_STRING or requires["carries"] == "":
			errors.append(path + ".carries: not a non-empty string")
	if requires.has("visited") and typeof(requires["visited"]) != TYPE_BOOL:
		errors.append(path + ".visited: not a bool")
	if requires.has("flag") != requires.has("is"):
		errors.append(path + ": flag and is are asked together or not at all")
		return errors
	if requires.has("flag") and requires.has("flags"):
		errors.append(path + ": flags is the several-test spelling of flag and is")
		return errors
	if requires.has("flags"):
		if typeof(requires["flags"]) != TYPE_ARRAY or requires["flags"].empty():
			errors.append(path + ".flags: not a non-empty list of flag and is")
			return errors
		for at in range(requires["flags"].size()):
			errors.append_array(_validate_flag_test(requires["flags"][at],
				"%s.flags[%d]" % [path, at]))
		return errors
	if requires.has("flag"):
		errors.append_array(_validate_flag_test(requires, path))
	return errors


#FUNCTION: One flag question a condition asks
#Params: the test as the record states it, and the path to name it by
#Returns: messages for every fault in the test's shape
#Notes: The flag's name and the number it must hold, asked together or not at
#	all, and a number a flag can be - a whole one, since that is what the game
#	compares (Game._requires_holds).
func _validate_flag_test(test, path: String) -> Array:
	var errors = []
	if typeof(test) != TYPE_DICTIONARY:
		errors.append(path + ": not an object")
		return errors
	if test.has("flag") != test.has("is"):
		errors.append(path + ": flag and is are asked together or not at all")
		return errors
	if typeof(test["flag"]) != TYPE_STRING or test["flag"] == "":
		errors.append(path + ".flag: not a non-empty string")
	var value = test["is"]
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_REAL:
		errors.append(path + ".is: not a number")
	elif not _is_int(value):
		errors.append(path + ".is: not a whole number")
	return errors


func _has_charges(definition: Dictionary) -> bool:
	if not definition.has("aspects") or typeof(definition["aspects"]) != TYPE_DICTIONARY:
		return false
	return definition["aspects"].has("charges")


#FUNCTION: Placement validation
#Params: a document, and the definitions' ids
#Returns: messages for every placement fault, in the order the walk finds them
#Notes: A placement is held by its holder (a space, or a container placement
#	inside one), so each space's own list is checked where it sits. A document
#	written before placement moved keeps the old top-level list; it is checked in
#	the shape it has, since the save hands it back as it stands.
func _validate_placements_in(doc: Dictionary, ids: Dictionary) -> Array:
	var errors = []
	var legacy = doc.get("provisions")
	if legacy != null and typeof(legacy) != TYPE_ARRAY:
		errors.append("provisions: not an array")
	if typeof(legacy) == TYPE_ARRAY:
		for i in range(legacy.size()):
			var provision = legacy[i]
			var path = "provisions[%d]" % i
			if typeof(provision) != TYPE_DICTIONARY:
				errors.append(path + ": not an object")
				continue
			if not provision.has("space") or typeof(provision["space"]) != TYPE_STRING:
				errors.append(path + ".space: missing or not a string")
			if not provision.has("items") or typeof(provision["items"]) != TYPE_ARRAY:
				errors.append(path + ".items: missing or not an array")
				continue
			errors.append_array(_validate_placements(provision["items"], path + ".items", ids))
	for entry in _space_provisions(doc):
		if typeof(entry["value"]) != TYPE_ARRAY:
			errors.append(entry["path"] + ": not an array")
			continue
		errors.append_array(_validate_placements(entry["value"], entry["path"], ids))
	return errors


#FUNCTION: The places' provision lists
#Params: a document
#Returns: a {path, value} entry for every holder that carries a provisions key
#Notes: What the two walks below need to reach a holder that hangs four levels
#	down. A person's kit is held by the person and is a placement list by the same
#	shape and the same rule as a space's (ModuleSchemas.md §4), so it is a holder
#	here too: whatever the validator and the editors ask of a space's provisions,
#	they ask of a kit. An entry is kept for a value that is not an array as well,
#	so the validator can complain about the shape where the holder is.
func _space_provisions(doc: Dictionary) -> Array:
	var found = []
	var regions = doc.get("regions")
	if typeof(regions) != TYPE_ARRAY:
		return found
	for r in range(regions.size()):
		var region = regions[r]
		if typeof(region) != TYPE_DICTIONARY:
			continue
		var locations = region.get("locations")
		if typeof(locations) != TYPE_ARRAY:
			continue
		for l in range(locations.size()):
			var location = locations[l]
			if typeof(location) != TYPE_DICTIONARY:
				continue
			var spaces = location.get("spaces")
			if typeof(spaces) != TYPE_ARRAY:
				continue
			for s in range(spaces.size()):
				var space = spaces[s]
				if typeof(space) != TYPE_DICTIONARY:
					continue
				if space.has("provisions"):
					found.append({
						"path": "regions[%d].locations[%d].spaces[%d].provisions" % [r, l, s],
						"value": space["provisions"],
					})
				var occupants = space.get("occupants")
				if typeof(occupants) != TYPE_ARRAY:
					continue
				for o in range(occupants.size()):
					var person = occupants[o]
					if typeof(person) == TYPE_DICTIONARY and person.has("provisions"):
						found.append({
							"path": "regions[%d].locations[%d].spaces[%d].occupants[%d].provisions"
								% [r, l, s, o],
							"value": person["provisions"],
						})
	return found



#FUNCTION: Placements
#Params: a document, and the tag a definition is known by
#Returns: the placement objects that name that tag, in the order they are written
#Notes: The editor refuses a removal or a rename that would leave a placement
#	pointing at a tag nothing defines, so it asks the document rather than
#	walking the holders itself. The walk is the one the validator uses, so the
#	refusal and the validator's complaint about the same tag cannot end up
#	disagreeing about what the document places. A document in the old shape has
#	its placements at the top, and they are counted too.
func placements_of(doc: Dictionary, id: String) -> Array:
	var found = []
	doc = _normalize(doc)
	var walk = []
	var legacy = doc.get("provisions")
	if typeof(legacy) == TYPE_ARRAY:
		for i in range(legacy.size()):
			var provision = legacy[i]
			if typeof(provision) != TYPE_DICTIONARY:
				continue
			if not provision.has("items") or typeof(provision["items"]) != TYPE_ARRAY:
				continue
			_walk_placements(provision["items"], "provisions[%d].items" % i, walk)
	for entry in _space_provisions(doc):
		if typeof(entry["value"]) == TYPE_ARRAY:
			_walk_placements(entry["value"], entry["path"], walk)
	for entry in walk:
		if entry["node"] != null and str(entry["node"].get("id", "")) == id:
			found.append(entry["node"])
	return found


#FUNCTION: Placement walk
#Params: one items array, its path, and the list to add to
#Returns: nothing; `found` gains a {path, node} entry per placement, depth first
#Notes: A placement may hold placements of its own, so the walk is the recursion
#	both callers need: the validator reports the path, the editor counts the
#	nodes. An entry that is not an object is kept with a null node, so the walk
#	covers the whole shape of the document and a caller can tell the two apart.
func _walk_placements(items: Array, path: String, found: Array) -> void:
	for i in range(items.size()):
		var item = items[i]
		var ipath = path + ("[%d]" % i)
		if typeof(item) != TYPE_DICTIONARY:
			found.append({"path": ipath, "node": null})
			continue
		found.append({"path": ipath, "node": item})
		if item.has("contents") and typeof(item["contents"]) == TYPE_ARRAY:
			_walk_placements(item["contents"], ipath + ".contents", found)


func _validate_placements(items: Array, path: String, ids: Dictionary) -> Array:
	var errors = []
	var found = []
	_walk_placements(items, path, found)
	for entry in found:
		var ipath = entry["path"]
		var item = entry["node"]
		if item == null:
			errors.append(ipath + ": not an object")
			continue
		if not item.has("id") or typeof(item["id"]) != TYPE_STRING:
			errors.append(ipath + ".id: missing or not a string")
		elif not ids.has(item["id"]):
			errors.append(ipath + ".id: references unknown definition " + str(item["id"]))
		if item.has("quantity") and not _is_int(item["quantity"]):
			errors.append(ipath + ".quantity: not an int")
		if item.has("contents") and typeof(item["contents"]) != TYPE_ARRAY:
			errors.append(ipath + ".contents: not an array")
	return errors


#FUNCTION: Save
#Params: path, the document as loaded (base), the revision it was loaded at,
#	the modified document, and the sections the caller changed
#Returns: {ok, revision, merged, errors}
#Notes: This is the file half with this section's own gate in front of it: the
#	document is validated before the file is touched, so one the rules refuse is
#	not written. A screen that owns one section of the document rather than all of
#	it calls write_path instead, having validated its own section itself - an
#	error in a section it does not own is not its to refuse (RegionsDocument
#	save_path does this, and ModuleEditor.md §8 q7 asks it).
func save_path(path: String, base: Dictionary, expected_revision: String, doc: Dictionary,
		changed_sections: Array) -> Dictionary:
	var errors = validate(doc, true)
	if not errors.empty():
		return {"ok": false, "revision": "", "merged": false, "errors": errors}
	return write_path(path, base, expected_revision, doc, changed_sections)


#FUNCTION: Write
#Params: as save_path
#Returns: {ok, revision, merged, errors}
#Notes: The file half of save_path with the validation left out, for a caller that
#	has done its own. If the file changed since the base was loaded, only sections
#	untouched by the other writer are taken from the caller. A section changed on
#	both sides is a conflict, never a silent overwrite. A document in the old shape
#	is normalized first, so the file written is always a module document - the
#	items' file becomes the module's on its first save.
func write_path(path: String, base: Dictionary, expected_revision: String, doc: Dictionary,
		changed_sections: Array) -> Dictionary:
	var out = {"ok": true, "revision": "", "merged": false, "errors": []}
	doc = _with_container_slots(Actions.with_list(_normalize(doc)))
	base = Actions.with_list(_normalize(base))

	var current = empty_document()
	var current_revision = ""
	var f = File.new()
	if f.file_exists(path):
		var text = _read_text(path)
		if text == null:
			out.ok = false
			out.errors.append("cannot read: " + path)
			return out
		current_revision = text.md5_text()
		var parsed = JSON.parse(text)
		if parsed.error != OK or typeof(parsed.result) != TYPE_DICTIONARY:
			out.ok = false
			out.errors.append("existing file does not parse: " + path)
			return out
		# The file's own document is put in the same shape as the two above before
		#	the sections are compared: a file stating the older single action and a
		#	base stating the list are the same document, and a merge that read them
		#	as two would refuse a save nothing had changed.
		current = Actions.with_list(_normalize(parsed.result))

	var to_write = doc
	if current_revision != expected_revision:
		to_write = current.duplicate(true)
		for section in changed_sections:
			if _deep_equal(_section(current, section), _section(base, section)):
				to_write[section] = doc.get(section)
			else:
				out.ok = false
				out.errors.append("conflict: section changed by another writer: " + str(section))
		if not out.ok:
			return out
		out.merged = true

	var dir = Directory.new()
	var base_dir = path.get_base_dir()
	if base_dir != "" and not dir.dir_exists(base_dir):
		dir.make_dir_recursive(base_dir)
	var text_out = JSON.print(to_write, "  ")
	var writer = File.new()
	if writer.open(path, File.WRITE) != OK:
		out.ok = false
		out.errors.append("cannot write: " + path)
		return out
	writer.store_string(text_out)
	writer.close()
	out.revision = text_out.md5_text()
	return out


func revision_of(path: String) -> String:
	var f = File.new()
	if not f.file_exists(path):
		return ""
	var text = _read_text(path)
	if text == null:
		return ""
	return text.md5_text()


func _section(doc: Dictionary, section: String):
	if doc.has(section):
		return doc[section]
	return null


func _read_text(path: String):
	var f = File.new()
	if f.open(path, File.READ) != OK:
		return null
	var text = f.get_as_text()
	f.close()
	return text


func _deep_equal(a, b) -> bool:
	if typeof(a) != typeof(b):
		return false
	match typeof(a):
		TYPE_DICTIONARY:
			if a.size() != b.size():
				return false
			for key in a.keys():
				if not b.has(key):
					return false
				if not _deep_equal(a[key], b[key]):
					return false
			return true
		TYPE_ARRAY:
			if a.size() != b.size():
				return false
			for i in range(a.size()):
				if not _deep_equal(a[i], b[i]):
					return false
			return true
		_:
			return a == b