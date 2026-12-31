#FLAGS DOCUMENT:
#	The flags side of a module document (JSON): the `flags` section's
#	flag_definitions, one record for each flag whose state is somebody's
#	(Documentation/ModuleSchemas.md §3). It reads and writes only that section;
#	the file is still one writer's (middleware/items/ItemDocument.gd), and a save
#	from here declares the flags section, so a save from a stale revision merges
#	when another writer changed another section meanwhile.
#	A record is `{name, of?}`: the name a SetFlag action gives a number and a
#	condition asks about, and whose state the flag is - `character`, the
#	play-through's own; `occupant:<tag>`, a person the module places; `space:<id>`,
#	a place; or `world`, a fact nobody owns. An absent `of` says `world`, and so
#	does a flag the section does not name at all, which is what every flag meant
#	before the section existed. So the section is optional, declaring nothing is
#	not a fault, and a removal is never a door onto nothing: taking a record out
#	leaves the flag what it was before the record was written, the world's own.
#	What a save refuses: a section that is not an object, a list that is not an
#	array, a record that is not an object, a name that is missing or already
#	written, and an `of` that names no kind or names nobody after `occupant:` or
#	`space:`. What an author is told and may ignore: an `of` naming a person the
#	module places nowhere, or a space it does not have.
#	A mutation refuses what it cannot express - a wrong type, an empty name, a
#	name already declared, an `of` that names no kind - while a document as a whole
#	is report()'s business, and save_path refuses to write one report() calls
#	broken. A mutation that is given the world's own (`""` or `world`) writes no
#	`of` at all, so the record says the same thing in the one spelling.

extends Reference

const ItemDocument = preload("res://middleware/items/ItemDocument.gd")
const Regions = preload("res://middleware/module/RegionsDocument.gd")
const Flags = preload("res://middleware/module/Flags.gd")

# The one section this class owns, as ItemDocument.write_path wants it named.
const SECTION := "flags"

# The document half: parsing, the file's revision, and the merge. One instance,
# because it holds nothing of its own.
var api = ItemDocument.new()
# The regions reader, for the two walks a warning and a picker need: the spaces
# the module has and the people it places, by the tags the source addressed them
# by.
var places_api = Regions.new()


#FUNCTION: Declare a flag
#Params: the document, the flag's name, and whose state it is - a spelling
#	Flags.spelled makes, `""` meaning the world's own
#Returns: {ok, errors}; the record is appended to the section
#Notes: The name is what a SetFlag action and a condition ask by, so one another
#	record already declares is refused. The section is made when the document has
#	none, the way a conversation's is. The world's own is written as no `of` at
#	all: a record that says `world` says what its absence would say.
func add_flag(doc: Dictionary, name: String, spelling := "") -> Dictionary:
	if typeof(doc) != TYPE_DICTIONARY:
		return _refusal("document is not an object")
	var flag = name.strip_edges()
	if flag == "":
		return _refusal("name: missing or empty")
	if Flags.holds(doc, flag):
		return _refusal("name: '" + flag + "' is already declared")
	var subject = _subject(spelling)
	if not subject["ok"]:
		return {"ok": false, "errors": subject["errors"]}
	var opened = _section_of(doc)
	if not opened["ok"]:
		return _refusal(opened["errors"])
	var section = opened["section"]
	var record = {"name": flag}
	if subject["of"] != "":
		record["of"] = subject["of"]
	section["flag_definitions"].append(record)
	return {"ok": true, "errors": []}


#FUNCTION: Stop declaring a flag
#Params: the document and the flag's name
#Returns: {ok, errors}
#Notes: Never refused for being named elsewhere - a record is not what a use
#	points at but what says whose a name already in use is, so removing it leaves
#	the flag the world's own, which is what every use of the name meant before
#	the record was written.
func remove_flag(doc: Dictionary, name: String) -> Dictionary:
	var declarations = Flags.declarations_of(doc)
	for i in range(declarations.size()):
		if typeof(declarations[i]) == TYPE_DICTIONARY \
				and str(declarations[i].get("name", "")) == name:
			declarations.remove(i)
			return {"ok": true, "errors": []}
	return _refusal("no flag '" + name + "'")


#FUNCTION: Say whose a declared flag is
#Params: the document, the flag's name, and the subject's spelling - `""` for the
#	world's own
#Returns: {ok, errors}
#Notes: The name is not this mutation's: it is the flag's everywhere, and moving
#	it would leave every SetFlag and every condition naming a flag nobody declares
#	- silently the world's own again. A new name is a new declaration, so Remove
#	and Add are what rename one, and the author sees both steps.
func set_subject(doc: Dictionary, name: String, spelling := "") -> Dictionary:
	var found = Flags.declaration(doc, name)
	if found.empty():
		return _refusal("no flag '" + name + "'")
	var subject = _subject(spelling)
	if not subject["ok"]:
		return {"ok": false, "errors": subject["errors"]}
	if subject["of"] == "":
		found.erase("of")
	else:
		found["of"] = subject["of"]
	return {"ok": true, "errors": []}


#FUNCTION: Everything the document's flags have to say for themselves
#Params: the document
#Returns: the errors, in document order
#Notes: A document with no flags section declares nothing, which is not a fault.
func errors(doc: Dictionary) -> Array:
	var errors = []
	if typeof(doc) != TYPE_DICTIONARY:
		return ["document is not an object"]
	if not doc.has(SECTION):
		return errors
	if typeof(doc[SECTION]) != TYPE_DICTIONARY:
		return ["flags: not an object"]
	var definitions = doc[SECTION].get("flag_definitions")
	if typeof(definitions) != TYPE_ARRAY:
		return ["flags.flag_definitions: missing or not an array"]
	var names = {}
	for i in range(definitions.size()):
		var path = "flags.flag_definitions[%d]" % i
		var record = definitions[i]
		if typeof(record) != TYPE_DICTIONARY:
			errors.append(path + ": not an object")
			continue
		var name = record.get("name")
		if typeof(name) != TYPE_STRING or name == "":
			errors.append(path + ".name: missing or not a non-empty string")
		elif names.has(name):
			errors.append(path + ".name: duplicate flag name '" + name + "'")
		else:
			names[name] = true
		if record.has("of"):
			errors.append_array(_of_errors(record["of"], path + ".of"))
	return errors


#FUNCTION: Problems and wishes for the flags section
#Params: the document
#Returns: {errors, warnings}
#Notes: errors refuse a save; warnings are what the author is told and may
#	ignore - a declaration naming a person the module places nowhere, or a space
#	it does not have, which a save can still carry.
func report(doc: Dictionary) -> Dictionary:
	var errors = errors(doc)
	if not errors.empty():
		return {"errors": errors, "warnings": []}
	return {"errors": [], "warnings": _warnings(doc)}


#FUNCTION: The people the module places, by the tags it placed them under
#Params: the document
#Returns: the tags, in document order, each once
#Notes: What the editor's occupant picker offers and what a warning is checked
#	against. A tag is the string an occupant's `id` carries, which is also what a
#	condition's `occupant` names, so a declaration and a condition address a
#	person the same way.
func occupant_tags(doc: Dictionary) -> Array:
	var tags = []
	for person in _people(doc):
		var tag = str(person.get("id", ""))
		if tag != "" and not tags.has(tag):
			tags.append(tag)
	return tags


#FUNCTION: The spaces the module has
#Params: the document
#Returns: the space ids, in document order
#Notes: What the editor's space picker offers; the ids a declaration under
#	`space:` must name.
func space_ids(doc: Dictionary) -> Array:
	var ids = []
	for r in range(places_api.regions_of(doc).size()):
		var locations = places_api.locations_of(doc, r)
		for l in range(locations.size()):
			for space in places_api.spaces_of(doc, r, l):
				if typeof(space) == TYPE_DICTIONARY:
					var id = str(space.get("id", ""))
					if id != "":
						ids.append(id)
	return ids


#FUNCTION: Save a module document
#Params: the path, the document as it was loaded (base), the revision it was
#	loaded at, and the document to write
#Returns: {ok, revision, merged, errors, problems} - as ItemDocument.save_path
#	gives them, problems naming what the rest of the document has to say
#Notes: The flags section is what this class changed, so it is the one section
#	the save claims: another writer's edits survive a merge. A document whose
#	flags would not load is refused before the file is touched; what the rest of
#	the document is missing comes back in problems rather than refusing it, the
#	rule the conversations and creatures windows follow (ModuleEditor.md §8 q12).
func save_path(path: String, base: Dictionary, expected_revision: String,
		doc: Dictionary) -> Dictionary:
	var problems = errors(doc)
	if not problems.empty():
		return {"ok": false, "revision": "", "merged": false, "errors": problems,
			"problems": []}
	var out = api.write_path(path, base, expected_revision, doc, [SECTION])
	out["problems"] = api.validate(doc, true)
	return out


# The section a record is appended to, made when the document has none: {ok,
# section, errors}. A section or list that is not what it should be is not
# written over - an author's file that says something else is theirs to fix.
func _section_of(doc: Dictionary) -> Dictionary:
	if doc.has(SECTION) and typeof(doc[SECTION]) != TYPE_DICTIONARY:
		return {"ok": false, "section": {}, "errors": "flags: not an object"}
	if not doc.has(SECTION):
		doc[SECTION] = {"flag_definitions": []}
	var section = doc[SECTION]
	if section.has("flag_definitions") \
			and typeof(section["flag_definitions"]) != TYPE_ARRAY:
		return {"ok": false, "section": {}, "errors": "flags.flag_definitions: not an array"}
	if not section.has("flag_definitions"):
		section["flag_definitions"] = []
	return {"ok": true, "section": section, "errors": ""}


# The subject a mutation is given, read as a record would state it: {ok, of,
# errors}, with `of` "" for the world's own - absent from the record - and the
# spelling as given for anything else. "" and `world` are both the world's own.
func _subject(spelling) -> Dictionary:
	if typeof(spelling) != TYPE_STRING:
		return {"ok": false, "of": "", "errors": ["of: not a string"]}
	if spelling == "" or spelling == "world":
		return {"ok": true, "of": "", "errors": []}
	var kind = Flags.kind_of(spelling)
	if kind == "character":
		return {"ok": true, "of": spelling, "errors": []}
	if kind == "occupant" or kind == "space":
		var after = "tag" if kind == "occupant" else "id"
		if Flags.holder_of(spelling) == "":
			var bodiless = "of: '" + spelling + "' names nobody - write " \
				+ kind + ":<" + after + ">"
			return {"ok": false, "of": "", "errors": [bodiless]}
		return {"ok": true, "of": spelling, "errors": []}
	return {"ok": false, "of": "", "errors": [_no_kind("of: '" + spelling)]}


# A record's `of` as the save reads it. An `of` that is present says something:
# the empty string is not one of the four kinds, so it is refused rather than
# taken for the absence it should have been.
func _of_errors(spelling, path: String) -> Array:
	if typeof(spelling) != TYPE_STRING:
		return [path + ": not a string"]
	if spelling == "":
		return [path + ": empty - leave it out to say the world's own"]
	var kind = Flags.kind_of(spelling)
	if kind == "world" or kind == "character":
		return []
	if kind == "occupant" or kind == "space":
		var after = "tag" if kind == "occupant" else "id"
		if Flags.holder_of(spelling) == "":
			var bodiless = path + ": '" + spelling + "' names nobody - write " \
				+ kind + ":<" + after + ">"
			return [bodiless]
		return []
	return [_no_kind(path + ": '" + spelling)]


func _warnings(doc: Dictionary) -> Array:
	var warnings = []
	var placed = {}
	for tag in occupant_tags(doc):
		placed[tag] = true
	var definitions = Flags.declarations_of(doc)
	for i in range(definitions.size()):
		if typeof(definitions[i]) != TYPE_DICTIONARY:
			continue
		var spelling = definitions[i].get("of")
		if typeof(spelling) != TYPE_STRING:
			continue
		var kind = Flags.kind_of(spelling)
		var holder = Flags.holder_of(spelling)
		var path = "flags.flag_definitions[%d].of" % i
		if kind == "occupant" and not placed.has(holder):
			warnings.append(path + ": no person is placed under '" + holder + "'")
		elif kind == "space" and places_api.find_space(doc, holder).empty():
			warnings.append(path + ": names no space '" + holder + "' in this module")
	return warnings


func _people(doc: Dictionary) -> Array:
	var people = []
	for r in range(places_api.regions_of(doc).size()):
		var locations = places_api.locations_of(doc, r)
		for l in range(locations.size()):
			for space in places_api.spaces_of(doc, r, l):
				if typeof(space) != TYPE_DICTIONARY:
					continue
				var occupants = space.get("occupants")
				if typeof(occupants) != TYPE_ARRAY:
					continue
				for person in occupants:
					if typeof(person) == TYPE_DICTIONARY:
						people.append(person)
	return people


# What a spelling that names no kind is told, after the field it was written in.
func _no_kind(said: String) -> String:
	return said + "' names no kind - write character, occupant:<tag>, space:<id> or world"


func _refusal(message: String) -> Dictionary:
	return {"ok": false, "errors": [message]}
