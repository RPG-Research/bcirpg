#MODULE DOCUMENT:
#	Reads the module document the toolset writes (ModuleSchemas.md): one JSON
#	file per module, holding its regions, its items and its creatures.
#	The game builds the same Locale graph the XML loader builds, so everything
#	downstream - nodeArray, regionsArray, change_node, ChangeLocation - sees the
#	module the same way whichever format it came from. A region is the region,
#	a location is what a space's id is found inside, and a space is the node the
#	player is in: its text, its action and parameters, its options, and the
#	start flag.
#	A provision is what the space starts with, carried on the space's Locale as
#	the document states it - and these the game does read: what a space is shown
#	saying about the things in it is built from them when it is shown
#	(ModuleText.space_text), so the module records what is here rather than
#	leaving the room bare (ScriptsAndState.md, piece 5). The section those
#	records name is what a thing is: item_definitions gives the words a
#	placement does not carry, and a thing the module has no name for is shown by
#	the definition's id, which is what a converted module's stock blueprints
#	are. Moving a thing, taking it and using it are not read at all: there is no
#	inventory yet (#125, #126).
#	An occupant is who stands in the space, carried the same way - and these the
#	game does read: a space's words about the people in it are built from its
#	occupants when it is shown (ModuleText.space_text), so the module records
#	who is here rather than saying it twice (ScriptsAndState.md, piece 2). The
#	section those records name is what a person is: creature_definitions gives
#	the words a placement does not carry, and a module without the section -
#	every hand-written one - records nothing about who is here, which the words
#	no longer tell apart from a space whose record says it holds nobody: both
#	say nothing, a room that holds nobody having nothing to tell a player
#	(ModuleText.here_lines).
#	The document is checked before it is built. It is tolerant about what it
#	does not need - version, module, system, notes and unknown keys ride along -
#	and strict about what the game consumes, so a malformed module says what is
#	wrong instead of half-loading and crashing later.
#	Nothing here touches the scene tree, the autoloads or a window, so the
#	reader can be exercised by a headless MainLoop (test_scripts/).

extends Reference

const Locale = preload("res://UserInterface/Locale.gd")


#FUNCTION: Load a module document
#Params: the document's path, as res:// or a filesystem path
#Returns: {ok, doc, errors}: the parsed document even when it does not
#	validate, and the problems that stopped it
#Notes: Absence, an unreadable file and a parse error are told apart in the
#	message, because they are different mistakes and the author can act on each.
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
		out["errors"].append("parse error at line %d: %s" % [parsed.error_line, parsed.error_string])
		return out
	if typeof(parsed.result) != TYPE_DICTIONARY:
		out["errors"].append("top level is not an object: " + path)
		return out
	out["doc"] = parsed.result
	out["errors"] = validate(parsed.result)
	out["ok"] = out["errors"].empty()
	return out


#FUNCTION: Check a module document
#Params: the parsed document
#Returns: the problems, as messages carrying the JSON path they are about
#Notes: Strict about the hierarchy and the fields the game reads; tolerant of
#	everything else. The paths are written the way the document is (regions[0]
#	.locations[1].spaces[3]), so the author can find the node in the file.
static func validate(doc) -> Array:
	var errors = []
	if typeof(doc) != TYPE_DICTIONARY:
		errors.append("document is not an object")
		return errors
	var regions = doc.get("regions")
	if typeof(regions) != TYPE_ARRAY:
		errors.append("regions: missing or not an array")
		return errors
	if regions.empty():
		errors.append("regions: no regions")
		return errors

	# The definitions sections are read first: a provision or an occupant names
	# one, and the ids it may name must be known before the spaces are walked. A
	# document written before a section existed holds none, and then nothing may
	# name it - which is the self-containment rule (ModuleSchemas.md §3).
	var item_ids = _validate_items(doc, errors)
	var creature_ids = _validate_creatures(doc, errors)

	# Every space is checked before any goto is resolved: an option may point to
	# a space defined later in the document.
	var ids = {}
	var gotos = []
	var starts = 0
	for r in range(regions.size()):
		var region = regions[r]
		var region_path = "regions[%d]" % r
		if typeof(region) != TYPE_DICTIONARY:
			errors.append(region_path + ": not an object")
			continue
		_check_named(region, region_path, errors)
		var locations = region.get("locations")
		if typeof(locations) != TYPE_ARRAY:
			errors.append(region_path + ".locations: missing or not an array")
			continue
		for l in range(locations.size()):
			var location = locations[l]
			var location_path = region_path + ".locations[%d]" % l
			if typeof(location) != TYPE_DICTIONARY:
				errors.append(location_path + ": not an object")
				continue
			_check_named(location, location_path, errors)
			var spaces = location.get("spaces")
			if typeof(spaces) != TYPE_ARRAY:
				errors.append(location_path + ".spaces: missing or not an array")
				continue
			for s in range(spaces.size()):
				var space_path = location_path + ".spaces[%d]" % s
				starts += _validate_space(spaces[s], space_path, ids, gotos,
					creature_ids, item_ids, errors)

	for goto in gotos:
		if not ids.has(goto["id"]):
			errors.append(goto["path"] + ".goto: unknown space '" + goto["id"] + "'")
	if starts == 0:
		errors.append("no space is marked start")
	return errors


# A region or location is named; the description is optional but, when it is
# there, it is text.
static func _check_named(record: Dictionary, path: String, errors: Array) -> void:
	if typeof(record.get("name")) != TYPE_STRING or record["name"] == "":
		errors.append(path + ".name: missing or not a non-empty string")
	if record.has("description") and typeof(record["description"]) != TYPE_STRING:
		errors.append(path + ".description: not a string")


# The items section, and the ids a provision is allowed to name.
# Returns: {id: true} for every definition the document holds
# Notes: What a thing is, as ModuleSchemas.md §3 states it - the same shape as a
#	creature definition, one noun over. Every field but the id is optional: a
#	stock blueprint the module has no words for is defined by its id alone, and
#	that id is what a space says the thing is when it has no name to give it.
static func _validate_items(doc: Dictionary, errors: Array) -> Dictionary:
	var ids = {}
	if not doc.has("items"):
		return ids
	var items = doc["items"]
	if typeof(items) != TYPE_DICTIONARY:
		errors.append("items: not an object")
		return ids
	var definitions = items.get("item_definitions")
	if typeof(definitions) != TYPE_ARRAY:
		errors.append("items.item_definitions: missing or not an array")
		return ids
	for i in range(definitions.size()):
		var path = "items.item_definitions[%d]" % i
		var definition = definitions[i]
		if typeof(definition) != TYPE_DICTIONARY:
			errors.append(path + ": not an object")
			continue
		var id = definition.get("id")
		if typeof(id) != TYPE_STRING or id == "":
			errors.append(path + ".id: missing or not a non-empty string")
		elif ids.has(id):
			errors.append(path + ".id: duplicate item id '" + id + "'")
		else:
			ids[id] = true
		_validate_definition_words(definition, path, errors)
	return ids


# The creatures section, and the ids an occupant is allowed to name.
# Returns: {id: true} for every definition the document holds
# Notes: What a person is, as ModuleSchemas.md §3 states it: the same shape as
#	an item definition, one noun over. Every field but the id is optional - a
#	stock blueprint the module has no words for is defined by its id alone -
#	but a field that is there has to be what the game reads for it.
static func _validate_creatures(doc: Dictionary, errors: Array) -> Dictionary:
	var ids = {}
	if not doc.has("creatures"):
		return ids
	var creatures = doc["creatures"]
	if typeof(creatures) != TYPE_DICTIONARY:
		errors.append("creatures: not an object")
		return ids
	var definitions = creatures.get("creature_definitions")
	if typeof(definitions) != TYPE_ARRAY:
		errors.append("creatures.creature_definitions: missing or not an array")
		return ids
	for i in range(definitions.size()):
		var path = "creatures.creature_definitions[%d]" % i
		var definition = definitions[i]
		if typeof(definition) != TYPE_DICTIONARY:
			errors.append(path + ": not an object")
			continue
		var id = definition.get("id")
		if typeof(id) != TYPE_STRING or id == "":
			errors.append(path + ".id: missing or not a non-empty string")
		elif ids.has(id):
			errors.append(path + ".id: duplicate creature id '" + id + "'")
		else:
			ids[id] = true
		_validate_person_words(definition, path, errors)
	return ids


# The words any definition gives a thing: the name a player is shown, and the
# description of it. A creature adds the dialogue it carries, checked below.
static func _validate_definition_words(definition: Dictionary, path: String, errors: Array) -> void:
	if definition.has("name"):
		_validate_text(definition["name"], path + ".name", errors)
	if definition.has("description"):
		_validate_text(definition["description"], path + ".description", errors)


# One field of a definition's words. Both are a text: what a player is shown,
# with the per-genre overrides a module may carry beside it (item_schema.json's
# `text` grammar, which module_schema.json gives a creature's words as well) -
# the default is what the game reads, and the overrides are the toolset's to
# check.
static func _validate_text(text, path: String, errors: Array) -> void:
	if typeof(text) != TYPE_DICTIONARY or typeof(text.get("default")) != TYPE_STRING:
		errors.append(path + ": not {default: string}")
	elif text.has("overrides") and typeof(text["overrides"]) != TYPE_ARRAY:
		errors.append(path + ".overrides: not an array")


# The words a definition gives a person: the name a player is shown, the
# dialogue they carry, and the description of them.
static func _validate_person_words(definition: Dictionary, path: String, errors: Array) -> void:
	_validate_definition_words(definition, path, errors)
	if definition.has("conversation") and typeof(definition["conversation"]) != TYPE_STRING:
		errors.append(path + ".conversation: not a string")


# One thing placed in a space, or held by a container or a person. The id is the
# definition it was placed from - a module is self-contained, so that definition
# has to be one this document holds, or the game would be showing a thing it
# knows nothing about - and what is inside a container nests, so a chest holds
# its contents rather than the space listing them beside it (ModuleSchemas.md §4).
static func _validate_provision(provision, path: String, item_ids: Dictionary, errors: Array) -> void:
	if typeof(provision) != TYPE_DICTIONARY:
		errors.append(path + ": not an object")
		return
	var id = provision.get("id")
	if typeof(id) != TYPE_STRING or id == "":
		errors.append(path + ".id: missing or not a non-empty string")
	elif not item_ids.has(id):
		errors.append(path + ".id: '" + id + "' is not a definition this module holds")
	if provision.has("quantity") and typeof(provision["quantity"]) != TYPE_REAL and \
			typeof(provision["quantity"]) != TYPE_INT:
		errors.append(path + ".quantity: not a number")
	# Whether a player may carry this off where it stands (ModuleSchemas.md §4).
	# Absent is the answer "no", so only the wrong kind of value is refused: a
	# flag the game reads as true only where the module wrote the boolean true
	# (Game._bool_field) must not be a string a reader would have to guess at.
	if provision.has("takeable") and typeof(provision["takeable"]) != TYPE_BOOL:
		errors.append(path + ".takeable: not a bool")
	if provision.has("contents"):
		if typeof(provision["contents"]) != TYPE_ARRAY:
			errors.append(path + ".contents: not an array")
		else:
			for c in range(provision["contents"].size()):
				_validate_provision(provision["contents"][c],
					path + ".contents[%d]" % c, item_ids, errors)


# One person standing in a space. The id is the tag the module placed them
# under, which the original's own scripts look a person up by, and the creature
# is the definition they were placed from: a module is self-contained, so that
# definition has to be one this document holds, or the game would be showing a
# person it knows nothing about.
static func _validate_occupant(person, path: String, creature_ids: Dictionary,
		item_ids: Dictionary, errors: Array) -> void:
	if typeof(person) != TYPE_DICTIONARY:
		errors.append(path + ": not an object")
		return
	var id = person.get("id")
	if typeof(id) != TYPE_STRING or id == "":
		errors.append(path + ".id: missing or not a non-empty string")
	var creature = person.get("creature")
	if typeof(creature) != TYPE_STRING or creature == "":
		errors.append(path + ".creature: missing or not a non-empty string")
	elif not creature_ids.has(creature):
		errors.append(path + ".creature: '" + creature +
			"' is not a definition this module holds")
	if person.has("name") and typeof(person["name"]) != TYPE_STRING:
		errors.append(path + ".name: not a string")
	if person.has("conversation") and typeof(person["conversation"]) != TYPE_STRING:
		errors.append(path + ".conversation: not a string")
	if person.has("provisions"):
		if typeof(person["provisions"]) != TYPE_ARRAY:
			errors.append(path + ".provisions: not an array")
		else:
			for k in range(person["provisions"].size()):
				_validate_provision(person["provisions"][k],
					path + ".provisions[%d]" % k, item_ids, errors)


# One space, with the fields the game reads. The ids it defines are recorded, its
# gotos are kept for a pass of their own, and whether it is the start is the
# count the caller keeps.
static func _validate_space(space, path: String, ids: Dictionary, gotos: Array,
		creature_ids: Dictionary, item_ids: Dictionary, errors: Array) -> int:
	if typeof(space) != TYPE_DICTIONARY:
		errors.append(path + ": not an object")
		return 0

	var id = space.get("id")
	if typeof(id) != TYPE_STRING or id == "":
		errors.append(path + ".id: missing or not a non-empty string")
	elif ids.has(id):
		errors.append(path + ".id: duplicate space id '" + id + "'")
	else:
		ids[id] = true

	var action = space.get("action")
	if typeof(action) != TYPE_STRING or action == "":
		errors.append(path + ".action: missing or not a non-empty string")

	var params = space.get("action_params")
	if typeof(params) != TYPE_ARRAY:
		errors.append(path + ".action_params: missing or not an array")
	else:
		for i in range(params.size()):
			if typeof(params[i]) != TYPE_STRING:
				errors.append(path + ".action_params[%d]: not a string" % i)

	if typeof(space.get("text")) != TYPE_STRING:
		errors.append(path + ".text: missing or not a string")

	var options = space.get("options")
	if typeof(options) != TYPE_ARRAY:
		errors.append(path + ".options: missing or not an array")
	else:
		for o in range(options.size()):
			_validate_option(options[o], path + ".options[%d]" % o, gotos, errors)

	if space.has("start") and typeof(space["start"]) != TYPE_BOOL:
		errors.append(path + ".start: not a bool")
	# What is here, and who is here. A space states what it holds only when it
	# holds something, so an absent list and an empty one both leave a space
	# saying nothing about the things in it - which is every space of a
	# hand-written module, and the reason the words are only built from what is
	# stated (ModuleText.space_text). Who is here is carried the same way for a
	# different reason: the records are what a condition asks about, and an
	# absent list and an empty one both leave a space holding nobody, which the
	# words no longer tell apart either (ModuleText.here_lines).
	if space.has("provisions"):
		if typeof(space["provisions"]) != TYPE_ARRAY:
			errors.append(path + ".provisions: not an array")
		else:
			for p in range(space["provisions"].size()):
				_validate_provision(space["provisions"][p], path + ".provisions[%d]" % p,
					item_ids, errors)
	if space.has("occupants"):
		if typeof(space["occupants"]) != TYPE_ARRAY:
			errors.append(path + ".occupants: not an array")
		else:
			for o in range(space["occupants"].size()):
				_validate_occupant(space["occupants"][o], path + ".occupants[%d]" % o,
					creature_ids, item_ids, errors)

	_check_action(action, params, options, path, errors)
	var start = space.get("start", false)
	return 1 if typeof(start) == TYPE_BOOL and start else 0


static func _validate_option(option, path: String, gotos: Array, errors: Array) -> void:
	if typeof(option) != TYPE_DICTIONARY:
		errors.append(path + ": not an object")
		return
	var label = option.get("label")
	if typeof(label) != TYPE_STRING or label == "":
		errors.append(path + ".label: missing or not a non-empty string")
	var goto = option.get("goto")
	if typeof(goto) != TYPE_STRING or goto == "":
		errors.append(path + ".goto: missing or not a non-empty string")
	else:
		gotos.append({"path": path, "id": goto})
	if option.has("requires"):
		_validate_requires(option["requires"], path + ".requires", errors)


# What an option asks of the play-through before it is shown: a person standing
# in the place, and a flag the play-through carries. Both are optional and an
# option stating neither is offered always - which is every option of a module
# that states no conditions, and every option of a hand-written one.
#
# The two flags are asked together or not at all: a `flag` with nothing to
# compare it to would be a condition the reader has to invent an answer for.
# Nothing here asks the module to define the flag: a flag is the play-through's
# own, set as it goes (the SetFlag action below), and a condition naming one
# nothing has set is the flag's absence, which reads as 0.
static func _validate_requires(requires, path: String, errors: Array) -> void:
	if typeof(requires) != TYPE_DICTIONARY:
		errors.append(path + ": not an object")
		return
	if requires.has("occupant"):
		if typeof(requires["occupant"]) != TYPE_STRING or requires["occupant"] == "":
			errors.append(path + ".occupant: not a non-empty string")
	if requires.has("flag") != requires.has("is"):
		errors.append(path + ": flag and is are asked together or not at all")
		return
	if requires.has("flag"):
		if typeof(requires["flag"]) != TYPE_STRING or requires["flag"] == "":
			errors.append(path + ".flag: not a non-empty string")
		var value = requires["is"]
		if typeof(value) != TYPE_INT and typeof(value) != TYPE_REAL:
			errors.append(path + ".is: not a number")
		elif int(value) != value:                 # a flag is a whole number
			errors.append(path + ".is: not a whole number")


# The checks the game indexes into before it knows the counts, so a module that
# would run out of parameters or options is refused here rather than in the
# middle of play.
#
# The two the play-through's own state is changed by are checked the same way.
# SetFlag names a flag and the number to give it, and it takes ShowText's place
# on the space it stands on: the game shows the space and sets the flag, so an
# action that could not say what to set is refused rather than run.
# MovePerson names the person, and then either nothing - they are out of the
# module, which is what the original's EscapeArea does - or the region,
# location and space they are standing in now. Anything between the two is not
# a move this game can make.
static func _check_action(action, params, options, path: String, errors: Array) -> void:
	if typeof(action) != TYPE_STRING:
		return
	if action == "TestAbilityCheck" and typeof(params) == TYPE_ARRAY and params.size() < 2:
		errors.append(path + ".action_params: TestAbilityCheck requires 2 parameters")
	elif action == "AbilityCheck_Conditional":
		if typeof(params) == TYPE_ARRAY and params.size() < 2:
			errors.append(path + ".action_params: AbilityCheck_Conditional requires 2 parameters")
		if typeof(options) == TYPE_ARRAY and options.size() < 2:
			errors.append(path + ".options: AbilityCheck_Conditional requires 2 options")
	elif action == "SetFlag":
		if typeof(params) != TYPE_ARRAY or params.size() != 2:
			errors.append(path + ".action_params: SetFlag requires 2 parameters")
		elif not _is_whole_number_text(params[1]):
			errors.append(path + ".action_params[1]: SetFlag needs a whole number")
	elif action == "MovePerson":
		if typeof(params) != TYPE_ARRAY or (params.size() != 1 and params.size() != 4):
			errors.append(path +
				".action_params: MovePerson requires 1 parameter (and the person "
				+ "leaves) or 4 (region, location and space they move to)")
		else:
			for i in range(params.size()):
				if typeof(params[i]) != TYPE_STRING or params[i] == "":
					errors.append(path + ".action_params[%d]: not a non-empty string" % i)


# Whether a parameter states a whole number, which the game reads a flag as.
# A parameter is a string in the document (the schema), but a number is what
# the game keeps, and "1.5" is a flag this game has no answer for.
static func _is_whole_number_text(value) -> bool:
	var text = str(value).strip_edges()
	if text == "" or not text.is_valid_float():
		return false
	return int(float(text)) == float(text)


#FUNCTION: The module as Locale objects
#Params: a document that validated
#Returns: the regions, each holding its locations, each holding its spaces
#Notes: The same graph the XML loader builds, field for field: the region says
#	its type and name, a location leaves the Locale's default type (as the XML
#	loader does) and is flagged start when one of its spaces is, and a space
#	carries the id, the text, the action and its parameters, the options as the
#	two parallel arrays change_node pairs by index, the start flag, and the
#	document's provisions. Malformed entries are skipped rather than crashing a
#	caller that skipped validation.
static func build_regions(doc) -> Array:
	var regions = []
	if typeof(doc) != TYPE_DICTIONARY:
		return regions
	var region_dicts = doc.get("regions")
	if typeof(region_dicts) != TYPE_ARRAY:
		return regions
	for region_dict in region_dicts:
		if typeof(region_dict) != TYPE_DICTIONARY:
			continue
		var region = Locale.new()
		region.locale_type = "REGION"
		region.locale_name = str(region_dict.get("name", ""))
		region.locale_description = str(region_dict.get("description", ""))
		var location_dicts = region_dict.get("locations")
		if typeof(location_dicts) == TYPE_ARRAY:
			for location_dict in location_dicts:
				if typeof(location_dict) != TYPE_DICTIONARY:
					continue
				region.contained_subLocations.append(_build_location(location_dict))
		regions.append(region)
	return regions


static func _build_location(location_dict: Dictionary):
	var location = Locale.new()
	location.locale_name = str(location_dict.get("name", ""))
	location.locale_description = str(location_dict.get("description", ""))
	var space_dicts = location_dict.get("spaces")
	if typeof(space_dicts) == TYPE_ARRAY:
		for space_dict in space_dicts:
			if typeof(space_dict) != TYPE_DICTIONARY:
				continue
			var space = _build_space(space_dict)
			# The game finds the starting location, not the starting space: the
			# location is flagged, and its first space is what opens the module.
			if space.is_starting_locale:
				location.is_starting_locale = true
			location.contained_subLocations.append(space)
	return location


static func _build_space(space_dict: Dictionary):
	var space = Locale.new()
	space.locale_type = "SPACE"
	space.locale_name = str(space_dict.get("id", ""))
	space.locale_description = str(space_dict.get("text", ""))
	space.locale_action = str(space_dict.get("action", ""))
	var params = space_dict.get("action_params")
	if typeof(params) == TYPE_ARRAY:
		for param in params:
			space.locale_action_params.append(str(param))
	# One option object fills all three arrays, so a label, its goto and what it
	# asks of the play-through cannot land on different rows.
	var options = space_dict.get("options")
	if typeof(options) == TYPE_ARRAY:
		for option in options:
			if typeof(option) != TYPE_DICTIONARY:
				continue
			space.options_array.append(str(option.get("label", "")))
			space.destinations_array.append(str(option.get("goto", "")))
			var requires = option.get("requires")
			if typeof(requires) != TYPE_DICTIONARY:
				space.requires_array.append({})
			else:
				# Carried as the document states it: the game reads the three
				# fields it knows (Game._option_offered) rather than this reader
				# inventing a shape for them.
				space.requires_array.append(requires.duplicate(true))
	var start = space_dict.get("start", false)
	space.is_starting_locale = typeof(start) == TYPE_BOOL and start
	var provisions = space_dict.get("provisions")
	if typeof(provisions) == TYPE_ARRAY:
		space.provisions = provisions.duplicate(true)
	# Who is here, carried as the document states it, and left null where the
	# document says nothing: what a space is shown saying about the people in it
	# is built from this, and a space that says nothing is left to its own words.
	if space_dict.has("occupants") and typeof(space_dict["occupants"]) == TYPE_ARRAY:
		space.occupants = space_dict["occupants"].duplicate(true)
	return space


#FUNCTION: What a thing is, by definition id
#Params: a document that validated
#Returns: {id: definition} for the module's items, empty where it holds none
#Notes: The words a placement does not carry: the name a player is shown for a
#	thing, and the reason a space saying what it holds is worth reading. A
#	definition the module has no name for says only its id, and that is what the
#	space shows instead (ScriptsAndState.md §4 q4). The converter names most of
#	them on the way in, out of this tool's own table (Phase2/Tools/nwn_to_module.py
#	NAMES), which is where an author puts words to the rest: a thing nobody can
#	name is shown by its id rather than left out of the room. The records are
#	carried as the document states them, so a later piece reads what the game
#	reads. Malformed entries are skipped, as everywhere here.
static func item_definitions(doc) -> Dictionary:
	return _definitions_of(doc, "items", "item_definitions")


#FUNCTION: What a person is, by definition id
#Params: a document that validated
#Returns: {id: definition} for the module's creatures, empty where it holds none
#Notes: The words a placement does not carry are here: what a person is shown as
#	when the area never named them, and the dialogue they carry when the
#	blueprint's is the only one - a person the module puts in a space by their
#	blueprint carries neither of its own (ModuleSchemas.md §4). The records are
#	carried as the document states them, so a later piece reads what the game
#	reads. Malformed entries are skipped, as everywhere here.
static func creature_definitions(doc) -> Dictionary:
	return _definitions_of(doc, "creatures", "creature_definitions")


#FUNCTION: A definitions section, by id
#Params: doc, the section's key and the key its list is under
#Returns: {id: definition}, empty where the section or the list is absent
#Notes: Both sections are read the same way - an id and the words that go with
#	it - so both are read by this.
static func _definitions_of(doc, section: String, key: String) -> Dictionary:
	var definitions = {}
	if typeof(doc) != TYPE_DICTIONARY:
		return definitions
	var part = doc.get(section)
	if typeof(part) != TYPE_DICTIONARY:
		return definitions
	var listed = part.get(key)
	if typeof(listed) != TYPE_ARRAY:
		return definitions
	for definition in listed:
		if typeof(definition) != TYPE_DICTIONARY:
			continue
		var id = str(definition.get("id", ""))
		if id != "":
			definitions[id] = definition.duplicate(true)
	return definitions


#FUNCTION: The spaces the module opens on
#Params: the regions the builder made
#Returns: the spaces of the last location flagged start, as the XML loader's
#	findStartingSpaceNode gives them, or [] when none is
static func starting_spaces(regions) -> Array:
	var starts = []
	if typeof(regions) != TYPE_ARRAY:
		return starts
	for region in regions:
		if typeof(region) != TYPE_OBJECT:
			continue
		for location in region.contained_subLocations:
			if typeof(location) != TYPE_OBJECT:
				continue
			if location.is_starting_locale:
				starts = location.contained_subLocations
	return starts