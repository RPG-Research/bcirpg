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
#	A conversation is a record of its own rather than a run of spaces: the
#	conversations section holds a definition per dialogue - its resref and its
#	entries, each an id, the text a player is shown, an optional action, and the
#	replies a player may give. A space's option may lead into one instead of into
#	a space, and the loader expands the entries into the location that offers the
#	conversation, so the engine plays a talk as a stretch of spaces while the
#	document records it as one thing (ModuleSchemas.md §3). The runtime side is
#	Game.talk_origin: the game remembers the space a talk was entered from, and a
#	reply that leads nowhere returns the player there.
#	The document is checked before it is built. It is tolerant about what it
#	does not need - version, module, system, notes and unknown keys ride along -
#	and strict about what the game consumes, so a malformed module says what is
#	wrong instead of half-loading and crashing later.
#	Nothing here touches the scene tree, the autoloads or a window, so the
#	reader can be exercised by a headless MainLoop (test_scripts/).

extends Reference

const Locale = preload("res://UserInterface/Locale.gd")

# The destination the loader gives a reply that ends a talk. It is not a space's
# id: no document spells it, so it meets no module's own id by accident, and the
# game reads it as the sentence "leave the talk" rather than looking it up in
# nodeArray (Game._leave_talk).
const LEAVE_TALK_TOKEN = "TALK:LEAVE"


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
	# a space defined later in the document. An option that leads into a
	# conversation is kept back too, for the conversations to be read first.
	var ids = {}
	var gotos = []
	var talks = []
	var offered = {}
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
				starts += _validate_space(spaces[s], space_path, ids, gotos, talks,
					offered, location_path, creature_ids, item_ids, errors)

	for goto in gotos:
		if not ids.has(goto["id"]):
			errors.append(goto["path"] + ".goto: unknown space '" + goto["id"] + "'")
	# The conversations are read after the spaces: an entry may not take a space's
	# id, and a space offers a conversation the dialog may be checked against, so
	# both sets of ids have to be known before either can be checked.
	var conversations = _validate_conversations(doc, ids, item_ids, errors)
	for talk in talks:
		_check_talk(talk, conversations, errors)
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
	# The ids first, and every one of them: a use may ask after a thing the
	# document defines below the one that asks (Game.show_verb), which is the
	# same order-independence a goto has.
	for i in range(definitions.size()):
		var definition = definitions[i]
		if typeof(definition) != TYPE_DICTIONARY:
			errors.append("items.item_definitions[%d]: not an object" % i)
			continue
		var id = definition.get("id")
		if typeof(id) != TYPE_STRING or id == "":
			errors.append("items.item_definitions[%d].id: missing or not a non-empty string" % i)
		elif ids.has(id):
			errors.append("items.item_definitions[%d].id: duplicate item id '%s'" % [i, id])
		else:
			ids[id] = true
	for i in range(definitions.size()):
		if typeof(definitions[i]) == TYPE_DICTIONARY:
			validate_item_definition(definitions[i], "items.item_definitions[%d]" % i, ids, errors)
	return ids


#FUNCTION: What a carried thing kept, as the definition it stands for
#Params: the snapshot - the record a thing took with it when it left a module
#Returns: the same record, with the two fields an older snapshot wrote as bare
#	strings read as the texts a definition states them in
#Notes: A snapshot written before a snapshot was the whole definition is the two
#	words alone, and as strings: that is what the game gave at the time
#	(Game._snapshot_of wrote {name: "a lantern"}). A definition states both as
#	{default, overrides?} (item_schema.json's `text` grammar), so nothing that
#	reads a definition can read that form - and it is what a save already on disk
#	carries, so it is read rather than refused. Both readers of a snapshot come
#	through here: the game, which lays it over the module's own definition of the
#	thing (Game._definition_of), and the character document's check of it
#	(CharacterDocument._validate_inventory).
static func kept_as_definition(kept: Dictionary) -> Dictionary:
	var definition = kept.duplicate(true)
	for field in ["name", "description"]:
		if typeof(definition.get(field)) == TYPE_STRING:
			definition[field] = {"default": definition[field]}
	return definition


# One item definition, read by both homes of one: the module's own items section,
# and the definition a thing carried off the module kept beside it (ItemSchemas.md
# §5's snapshot, Game._kept_definition).
# Params: the definition, the JSON path it is read at, {id: true} for every id a
#	use of it may ask after, and the errors array
# Returns: Nothing; a problem carries the path it is about
# Notes: The definition's own id is not read here: the module's ids are what its
#	own pass collects, and a thing the character carries is named by the entry's
#	`definition_id` (ItemInstance.validate) - whose snapshot, in a save written
#	before this rule, is words alone. Everything else a definition states is
#	checked here, so a thing a
#	character wrote for themselves is held to exactly what the module's own items
#	are held to.
static func validate_item_definition(definition: Dictionary, path: String,
		item_ids: Dictionary, errors: Array) -> void:
	_validate_definition_words(definition, path, errors)
	_validate_uses(definition, path, item_ids, errors)


# What a thing can be asked to do, as a use the game reads: an `id`, which is the
# verb, and an optional condition the play has to meet before the use is answered
# at all (ItemSchemas.md §8, Game.show_verb). The condition is the same one a
# choice and an action state, read by the same reader, so a thing asking to be
# opened by a key asks it the way a conversation asks whether the play has the
# journal.
static func _validate_uses(definition: Dictionary, path: String, item_ids: Dictionary,
		errors: Array) -> void:
	var uses = definition.get("uses")
	if typeof(uses) != TYPE_ARRAY:
		if definition.has("uses"):
			errors.append(path + ".uses: not an array")
		return
	for u in range(uses.size()):
		var upath = "%s.uses[%d]" % [path, u]
		var use = uses[u]
		if typeof(use) != TYPE_DICTIONARY:
			errors.append(upath + ": not an object")
			continue
		if use.has("requires"):
			_validate_requires(use["requires"], upath + ".requires", item_ids, errors)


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
	_validate_fight(definition, path, errors)


# The numbers a person fights with, where the module gives them: the capability
#	scores a conflict reads off them, the hit points they can take, and the point
#	at which they give up.
#	All three are the play's own values rather than the source's - percentiles
#	and the play's hit points - because that is what a conflict reads, and a
#	module that carries them is a module whose people fight as it says rather
#	than as the demo opponent does (Game._opponent_for). A person with no `fight`
#	block is not an error: a module need not say what anyone is worth in a
#	fight, and then the demo opponent stands in, which every module did before
#	this field existed.
#	The scores are checked as the fight reads them - a Dictionary of numbers,
#	named by the capabilities a conflict asks for - and `as_written` is left
#	alone: it is the source's own numbers kept beside the play's, for a reader,
#	and the game reads neither it nor anything else it does not know.
static func _validate_fight(definition: Dictionary, path: String, errors: Array) -> void:
	if not definition.has("fight"):
		return
	var fight = definition["fight"]
	var fight_path = path + ".fight"
	if typeof(fight) != TYPE_DICTIONARY:
		errors.append(fight_path + ": not an object")
		return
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
	# Whether the room says they are here: a person the module stands somewhere
	# and does not name, because the source's own script keeps them unseen
	# (EffectInvisibility). Everything else about them stands - their talk is
	# offered and a condition asking for them holds (ModuleText.here_lines).
	if person.has("hidden") and typeof(person["hidden"]) != TYPE_BOOL:
		errors.append(path + ".hidden: not a bool")
	# What the source says they look like, where it says more than a name: the
	# room names them by it, and a document that states it states something a
	# player is shown (ModuleText.here_lines).
	if person.has("appearance") and (typeof(person["appearance"]) != TYPE_STRING
			or person["appearance"].strip_edges() == ""):
		errors.append(path + ".appearance: not a non-empty string")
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
		talks: Array, offered: Dictionary, location_path: String,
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

	_validate_actions(space, path, space.get("options"), item_ids, errors, true)

	if typeof(space.get("text")) != TYPE_STRING:
		errors.append(path + ".text: missing or not a string")

	var options = space.get("options")
	if typeof(options) != TYPE_ARRAY:
		errors.append(path + ".options: missing or not an array")
	else:
		for o in range(options.size()):
			_validate_option(options[o], path + ".options[%d]" % o, gotos, talks,
				offered, location_path, item_ids, errors)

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

	var start = space.get("start", false)
	return 1 if typeof(start) == TYPE_BOOL and start else 0


# Where a choice leads: a space's goto, or into a conversation the module holds,
# on an entry it names or on its first. Exactly one of the two is stated - a row
# carrying both would leave the reader to pick - and `entry` names an entry of a
# conversation, so it is meaningless without one. What the choice asks of the
# play-through is the same either way.
static func _validate_option(option, path: String, gotos: Array, talks: Array,
		offered: Dictionary, location_path: String, item_ids: Dictionary,
		errors: Array) -> void:
	if typeof(option) != TYPE_DICTIONARY:
		errors.append(path + ": not an object")
		return
	var label = option.get("label")
	if typeof(label) != TYPE_STRING or label == "":
		errors.append(path + ".label: missing or not a non-empty string")
	if option.has("goto") and option.has("conversation"):
		errors.append(path + ": states both goto and conversation")
	elif option.has("conversation"):
		_validate_talk_destination(option, path, talks, offered, location_path, errors)
	else:
		var goto = option.get("goto")
		if typeof(goto) != TYPE_STRING or goto == "":
			errors.append(path + ".goto: missing or not a non-empty string")
		else:
			gotos.append({"path": path, "id": goto})
	if option.has("entry") and not option.has("conversation"):
		errors.append(path + ".entry: named without a conversation")
	if option.has("requires"):
		_validate_requires(option["requires"], path + ".requires", item_ids, errors)


# A choice's way into a conversation, in shape, kept for the conversations to be
# read first. A conversation may be offered from more than one location - a person
# a script sends into another area is spoken to where they arrive - and each of
# those rooms then holds its own copy of the talk's entries, named so that no two
# copies share an id (_build_location). What is kept here is only which
# conversations are offered at all, and each talk's own path, so the entries can
# be checked once the conversations have been read.
static func _validate_talk_destination(option: Dictionary, path: String, talks: Array,
		offered: Dictionary, location_path: String, errors: Array) -> void:
	var conversation = option["conversation"]
	if typeof(conversation) != TYPE_STRING or conversation == "":
		errors.append(path + ".conversation: missing or not a non-empty string")
		return
	var entry = ""
	if option.has("entry"):
		if typeof(option["entry"]) != TYPE_STRING or option["entry"] == "":
			errors.append(path + ".entry: missing or not a non-empty string")
		else:
			entry = option["entry"]
	talks.append({"path": path, "conversation": conversation, "entry": entry})
	if not offered.has(conversation):
		offered[conversation] = location_path


# Whether the conversation a space's choice leads into is one the module holds,
# whether the entry it names is one of that conversation's, and whether a choice
# that names none has anything to open on: an absent entry opens the first, and
# a conversation with no entries has no first.
static func _check_talk(talk: Dictionary, conversations: Dictionary, errors: Array) -> void:
	if not conversations.has(talk["conversation"]):
		errors.append(talk["path"] + ".conversation: names no conversation in this module")
		return
	var entries = _entry_ids(conversations[talk["conversation"]])
	if talk["entry"] != "":
		if not entries.has(talk["entry"]):
			errors.append(talk["path"] + ".entry: names no entry of conversation '"
				+ talk["conversation"] + "'")
	elif entries.empty():
		errors.append(talk["path"] + ".conversation: opens a conversation with no entries")


# The ids of a conversation's entries, as written.
static func _entry_ids(definition: Dictionary) -> Dictionary:
	return _entry_ids_of(definition.get("entries", []))


# The ids an entries list holds. An entry's stored id is its own small thing -
# `e00` - and not a name a space of the module could have, so this is what tells
# a reply's goto naming one of them from one naming a space
# (_destination_of_a_reply).
static func _entry_ids_of(entries) -> Dictionary:
	var ids = {}
	if typeof(entries) != TYPE_ARRAY:
		return ids
	for entry in entries:
		if typeof(entry) == TYPE_DICTIONARY:
			var id = str(entry.get("id", ""))
			if id != "":
				ids[id] = true
	return ids


# The conversations section: a definition per dialogue, its entries, and each
# entry's replies (ModuleSchemas.md §3). Read after the spaces, because an
# entry may not take a space's id and a space's choice may name an entry; what
# it offers is resolved against what this returns.
# Returns: {resref: definition} for every definition the document holds, as
#	written - the same records the builder expands.
static func _validate_conversations(doc: Dictionary, space_ids: Dictionary,
		item_ids: Dictionary, errors: Array) -> Dictionary:
	var definitions = {}
	if not doc.has("conversations"):
		return definitions
	var section = doc["conversations"]
	if typeof(section) != TYPE_DICTIONARY:
		errors.append("conversations: not an object")
		return definitions
	var listed = section.get("conversation_definitions")
	if typeof(listed) != TYPE_ARRAY:
		errors.append("conversations.conversation_definitions: missing or not an array")
		return definitions
	# What every entry of the module is called when it is played, first, so a
	# duplicate can be told which conversation it already belongs to: the id an
	# entry is stored under is its own, so what may not be shared is the name the
	# loader builds from it (entry_space_name).
	var owners = {}
	for definition in listed:
		if typeof(definition) != TYPE_DICTIONARY:
			continue
		var resref = str(definition.get("id", ""))
		var entries = definition.get("entries")
		if typeof(entries) != TYPE_ARRAY:
			continue
		for entry in entries:
			if typeof(entry) == TYPE_DICTIONARY:
				var name = entry_space_name(resref, str(entry.get("id", "")))
				if str(entry.get("id", "")) != "" and not owners.has(name):
					owners[name] = resref
	for d in range(listed.size()):
		var path = "conversations.conversation_definitions[%d]" % d
		var definition = listed[d]
		if typeof(definition) != TYPE_DICTIONARY:
			errors.append(path + ": not an object")
			continue
		var id = definition.get("id")
		if typeof(id) != TYPE_STRING or id == "":
			errors.append(path + ".id: missing or not a non-empty string")
			id = ""
		elif definitions.has(id):
			errors.append(path + ".id: duplicate conversation id '" + id + "'")
		else:
			definitions[id] = definition
		var entries = definition.get("entries")
		if typeof(entries) != TYPE_ARRAY:
			errors.append(path + ".entries: missing or not an array")
			continue
		_validate_entries(entries, path + ".entries", str(id), space_ids, owners,
			item_ids, errors)
	return definitions


# One conversation's entries. Every entry becomes a space when the module is
# built, so the name it is given there may not be a space's or another
# conversation's entry's, and an id may not be its own conversation's twice; and
# what a player is shown is the entry's text, with an optional action the game
# dispatches in ShowText's place.
static func _validate_entries(entries: Array, path: String, resref: String,
		space_ids: Dictionary, owners: Dictionary, item_ids: Dictionary,
		errors: Array) -> void:
	var ids = {}
	var known = _entry_ids_of(entries)
	for e in range(entries.size()):
		var entry = entries[e]
		var epath = "%s[%d]" % [path, e]
		if typeof(entry) != TYPE_DICTIONARY:
			errors.append(epath + ": not an object")
			continue
		var id = entry.get("id")
		if typeof(id) != TYPE_STRING or id == "":
			errors.append(epath + ".id: missing or not a non-empty string")
		elif ids.has(id):
			errors.append(epath + ".id: duplicate entry id '" + id + "'")
		else:
			var name = entry_space_name(resref, id)
			if space_ids.has(name):
				errors.append(epath + ".id: '" + name + "' is already a space id")
			elif owners.has(name) and owners[name] != resref:
				errors.append(epath + ".id: '" + name
					+ "' is already another conversation's entry")
			else:
				ids[id] = true
		if entry.has("text") and typeof(entry["text"]) != TYPE_STRING:
			errors.append(epath + ".text: not a string")
		var options = entry.get("options")
		if typeof(options) != TYPE_ARRAY:
			errors.append(epath + ".options: missing or not an array")
			continue
		for o in range(options.size()):
			_validate_reply(options[o], "%s.options[%d]" % [epath, o], known,
				space_ids, item_ids, errors)
		# An entry that states no action at all says its words and nothing else,
		# which is ShowText - so one is not required of it the way it is of a
		# space (ModuleDocument._build_entry_space).
		_validate_actions(entry, epath, options, item_ids, errors, false)


# What arriving at a space does, as the document states it: `actions`, an ordered
# list of {action, action_params, requires?}, which the game runs one after the
# other (Game._run_actions). A space and a conversation entry state it the same
# way, because an entry is played as a space.
#
# The older spelling is one action in `action` and `action_params`, which reads
# as a one-element list asking nothing - so a document written before this field
# existed plays as it did. A record states one spelling or the other: two
# spellings of one thing, with no rule for which of them stands, is what `flag`
# and `flags` are refused for too.
#
# `required` is whether the record has to state an action at all: a space does -
# it is what a space is for - and an entry need not, since saying its words and
# nothing else is what a line of dialogue mostly does (ShowText).
static func _validate_actions(record: Dictionary, path: String, options,
		item_ids: Dictionary, errors: Array, required: bool) -> void:
	if record.has("actions"):
		if record.has("action") or record.has("action_params"):
			errors.append(path + ": actions is the list spelling of action and action_params")
			return
		var actions = record["actions"]
		if typeof(actions) != TYPE_ARRAY:
			errors.append(path + ".actions: not an array")
			return
		for a in range(actions.size()):
			var at = "%s.actions[%d]" % [path, a]
			var element = actions[a]
			if typeof(element) != TYPE_DICTIONARY:
				errors.append(at + ": not an object")
				continue
			var verb = element.get("action")
			if typeof(verb) != TYPE_STRING or verb == "":
				errors.append(at + ".action: missing or not a non-empty string")
				continue
			var params = element.get("action_params", [])
			if typeof(params) != TYPE_ARRAY:
				errors.append(at + ".action_params: not an array")
			else:
				for i in range(params.size()):
					if typeof(params[i]) != TYPE_STRING:
						errors.append(at + ".action_params[%d]: not a string" % i)
			if element.has("requires"):
				_validate_requires(element["requires"], at + ".requires", item_ids, errors)
			_check_action(verb, params, options, at, errors, path + ".options")
		return
	if not record.has("action") and not required:
		# An entry stating no action says its words and nothing else, which is
		#	ShowText (ModuleDocument._build_entry_space): the verb is not
		#	required of it. The parameters it does state are still read, because
		#	they are still a shape the game would have to make sense of.
		if not record.has("action_params"):
			return
		var lone = record["action_params"]
		if typeof(lone) != TYPE_ARRAY:
			errors.append(path + ".action_params: not an array")
		else:
			for i in range(lone.size()):
				if typeof(lone[i]) != TYPE_STRING:
					errors.append(path + ".action_params[%d]: not a string" % i)
		return
	var action = record.get("action")
	if typeof(action) != TYPE_STRING or action == "":
		errors.append(path + ".action: not a non-empty string")
	var params = record.get("action_params")
	if typeof(params) != TYPE_ARRAY:
		# A space's parameters are what its action runs on and are required of
		#	it; an entry's are read only where it states any. Both are refused,
		#	each in its own words - the two records have always said it so.
		if required:
			errors.append(path + ".action_params: missing or not an array")
		else:
			errors.append(path + ".action_params: not an array")
	else:
		for i in range(params.size()):
			if typeof(params[i]) != TYPE_STRING:
				errors.append(path + ".action_params[%d]: not a string" % i)
	_check_action(action, params, options, path, errors)


# One reply of an entry: what it says, whether it leads anywhere, and what it
# asks. An absent goto is the way out of the talk; a goto names an entry of the
# same conversation, or a space of the module - the same where a room's choice
# may name (_destination_of), and the way the words take the player along with
# whoever the line is about: naming a space ends the talk there and the play
# arrives at it, travelling if it is a space of another location
# (Game.change_node).
static func _validate_reply(option, path: String, known: Dictionary,
		space_ids: Dictionary, item_ids: Dictionary, errors: Array) -> void:
	if typeof(option) != TYPE_DICTIONARY:
		errors.append(path + ": not an object")
		return
	var label = option.get("label")
	if typeof(label) != TYPE_STRING or label == "":
		errors.append(path + ".label: missing or not a non-empty string")
	if option.has("goto"):
		var goto = option["goto"]
		if typeof(goto) != TYPE_STRING or goto == "":
			errors.append(path + ".goto: not a non-empty string")
		elif not known.has(goto) and not space_ids.has(goto):
			errors.append(path + ".goto: names no entry of this conversation and no"
				+ " space of this module '" + goto + "'")
	if option.has("requires"):
		_validate_requires(option["requires"], path + ".requires", item_ids, errors)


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
#
# One question is `flag` with `is`; several are `flags`, one test for each, and
# every one of them must hold - which is what lets a converted conversation
# carry its several openings as conditions rather than as an order
# (Game._option_offered). Asking the same question both ways at once is refused:
# two spellings of one condition, with no rule for which of them stands.
#
# `carries` asks about the play-through rather than about the world - what the
# character has in hand - which is what a converted guard script asking HasItem
# comes to. It names a thing definition, so the document the use is written in
# has to hold it: a condition asking after a thing nothing defines could never
# hold, and the player would be shown a room with a way through it missing.
# `item_ids` is the same self-containment rule an occupant's creature is read by
# - the module's own definitions where a module is being read, and what the
# character carries where it is a thing of theirs (ModuleDocument.
# validate_item_definition).
static func _validate_requires(requires, path: String, item_ids: Dictionary,
		errors: Array) -> void:
	if typeof(requires) != TYPE_DICTIONARY:
		errors.append(path + ": not an object")
		return
	if requires.has("occupant"):
		if typeof(requires["occupant"]) != TYPE_STRING or requires["occupant"] == "":
			errors.append(path + ".occupant: not a non-empty string")
	if requires.has("carries"):
		var carried = requires["carries"]
		if typeof(carried) != TYPE_STRING or carried == "":
			errors.append(path + ".carries: not a non-empty string")
		elif not item_ids.has(carried):
			errors.append(path + ".carries: '" + carried +
				"' is not a definition the document holds")
	# Whether the place has been shown before this arrival: what an action asks
	# about to happen once rather than every time the player walks in
	# (Game._requires_holds). A choice may ask it too - it is the same reader -
	# though a choice is only ever offered where its space has been shown, so
	# `visited: true` is the only answer a choice can get.
	if requires.has("visited") and typeof(requires["visited"]) != TYPE_BOOL:
		errors.append(path + ".visited: not a bool")
	if requires.has("flag") != requires.has("is"):
		errors.append(path + ": flag and is are asked together or not at all")
		return
	if requires.has("flag") and requires.has("flags"):
		errors.append(path + ": flags is the several-test spelling of flag and is")
		return
	if requires.has("flags"):
		if typeof(requires["flags"]) != TYPE_ARRAY or requires["flags"].empty():
			errors.append(path + ".flags: not a non-empty list of flag and is")
			return
		for at in range(requires["flags"].size()):
			_validate_flag_test(requires["flags"][at],
				"%s.flags[%d]" % [path, at], errors)
		return
	if requires.has("flag"):
		_validate_flag_test(requires, path, errors)


# One flag question: the flag's name and the number it must hold, asked together
# or not at all, and a number a flag can be.
static func _validate_flag_test(test, path: String, errors: Array) -> void:
	if typeof(test) != TYPE_DICTIONARY:
		errors.append(path + ": not an object")
		return
	if test.has("flag") != test.has("is"):
		errors.append(path + ": flag and is are asked together or not at all")
		return
	if typeof(test["flag"]) != TYPE_STRING or test["flag"] == "":
		errors.append(path + ".flag: not a non-empty string")
	var value = test["is"]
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
# KillPerson names the one person it takes away, and DamagePlayer the one number
# of hit points it spends: neither can be run without it.
static func _check_action(action, params, options, path: String, errors: Array,
		options_at: String = "") -> void:
	if typeof(action) != TYPE_STRING:
		return
	if action == "TestAbilityCheck" and typeof(params) == TYPE_ARRAY and params.size() < 2:
		errors.append(path + ".action_params: TestAbilityCheck requires 2 parameters")
	elif action == "AbilityCheck_Conditional":
		if typeof(params) == TYPE_ARRAY and params.size() < 2:
			errors.append(path + ".action_params: AbilityCheck_Conditional requires 2 parameters")
		if typeof(options) == TYPE_ARRAY and options.size() < 2:
			var at = options_at if options_at != "" else path
			errors.append(at + ".options: AbilityCheck_Conditional requires 2 options")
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
	# The two the play-through's own state is changed by where no flag stands for
	# it: a person taken out of the module by dying, and the player's hit points
	# spent by a room's own prose (Game._kill_person, Game._spend_hit_points).
	# Both stand on the space that shows the words they make true, in MovePerson's
	# and SetFlag's place, and take the one parameter each needs to be runnable.
	elif action == "KillPerson":
		if typeof(params) != TYPE_ARRAY or params.size() != 1:
			errors.append(path + ".action_params: KillPerson requires 1 parameter (the person)")
		elif typeof(params[0]) != TYPE_STRING or params[0] == "":
			errors.append(path + ".action_params[0]: not a non-empty string")
	elif action == "DamagePlayer":
		if typeof(params) != TYPE_ARRAY or params.size() != 1:
			errors.append(path + ".action_params: DamagePlayer requires 1 parameter (how many hit points)")
		elif not _is_whole_number_text(params[0]):
			errors.append(path + ".action_params[0]: not a number of hit points")
		elif int(float(str(params[0]).strip_edges())) < 0:
			errors.append(path + ".action_params[0]: a wound is 0 hit points or more")
	# The two that bring something about rather than state something. SpawnPerson
	# names the person and the definition they are placed from - the tag an option
	# asks after and the blueprint the module holds - and StartConversation names
	# the conversation and the entry of it to open on, the two things a choice
	# that starts a talk states. A parameter neither can do without is refused
	# here rather than at the moment the room is walked into.
	elif action == "SpawnPerson":
		if typeof(params) != TYPE_ARRAY or params.size() != 2:
			errors.append(path +
				".action_params: SpawnPerson requires 2 parameters (the person and the definition)")
		else:
			for i in range(params.size()):
				if typeof(params[i]) != TYPE_STRING or params[i] == "":
					errors.append(path + ".action_params[%d]: not a non-empty string" % i)
	elif action == "StartConversation":
		if typeof(params) != TYPE_ARRAY or params.size() != 2:
			errors.append(path +
				".action_params: StartConversation requires 2 parameters (the conversation and its entry)")
		else:
			for i in range(params.size()):
				if typeof(params[i]) != TYPE_STRING or params[i] == "":
					errors.append(path + ".action_params[%d]: not a non-empty string" % i)
	# The two that are said rather than done. GiveThing names the thing definition
	# the play comes to carry - the id a `carries` condition asks after, and the
	# same one _take puts in the character's hands - and Speak names the person
	# who says the line and the line, which is the module's own words arriving
	# with the room rather than a state of it (Game._run_action, ModuleText).
	elif action == "GiveThing":
		if typeof(params) != TYPE_ARRAY or params.size() != 1:
			errors.append(path + ".action_params: GiveThing requires 1 parameter (the thing)")
		elif typeof(params[0]) != TYPE_STRING or params[0] == "":
			errors.append(path + ".action_params[0]: not a non-empty string")
	elif action == "Speak":
		if typeof(params) != TYPE_ARRAY or params.size() != 2:
			errors.append(path +
				".action_params: Speak requires 2 parameters (the person and the line)")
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
#	caller that skipped validation. The conversations' entries are expanded into
#	the spaces of the location that offers them, tagged with their conversation
#	and the space that offers it, so a talk plays as the spaces it already is.
static func build_regions(doc) -> Array:
	var regions = []
	if typeof(doc) != TYPE_DICTIONARY:
		return regions
	var region_dicts = doc.get("regions")
	if typeof(region_dicts) != TYPE_ARRAY:
		return regions
	var conversations = conversation_definitions(doc)
	# Which space each conversation calls home, before anything is built: the
	#	first space of the document that offers it. A talk is played in the room
	#	it happens in, and a conversation offered from more than one location -
	#	a person a script sends to another area is spoken to where they arrive -
	#	has a room in each of them (see _build_location).
	var homes = _conversation_homes(doc)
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
				region.contained_subLocations.append(
					_build_location(location_dict, conversations, homes))
		regions.append(region)
	return regions


# The space each conversation is offered from first, in the order the document
#	states its locations: {resref: space id}. It is what tells a room whether it
#	is the room a talk is played in or a second one offering the same talk - and
#	so whether the entry spaces it holds take the ids every document has always
#	had, or ids of their own (see _build_location).
static func _conversation_homes(doc: Dictionary) -> Dictionary:
	var homes = {}
	var region_dicts = doc.get("regions")
	if typeof(region_dicts) != TYPE_ARRAY:
		return homes
	for region_dict in region_dicts:
		if typeof(region_dict) != TYPE_DICTIONARY:
			continue
		var location_dicts = region_dict.get("locations")
		if typeof(location_dicts) != TYPE_ARRAY:
			continue
		for location_dict in location_dicts:
			if typeof(location_dict) != TYPE_DICTIONARY:
				continue
			var space_dicts = location_dict.get("spaces")
			if typeof(space_dicts) != TYPE_ARRAY:
				continue
			for space_dict in space_dicts:
				if typeof(space_dict) != TYPE_DICTIONARY:
					continue
				var offered = {}
				_note_offerings(space_dict, str(space_dict.get("id", "")), offered)
				for resref in offered:
					if not homes.has(resref):
						homes[resref] = offered[resref]
	return homes


# The qualifier a second room's copy of a talk takes: the id of the space
#	offering it, then this. An entry space is named by its conversation and its
#	place in it, so two rooms offering one conversation would otherwise build two
#	spaces with one name - and the game finds a space by name across the whole
#	module, so the second would be unreachable and the first would be played from
#	the wrong room.
const ENTRY_OF_A_TALK := "@"

# What an entry's own id is joined to its conversation by, and so what the space
#	it is played as is called: the conversation's id, then this, then the entry's
#	(`boat_talk_e00`). The document stores the entry's id alone - `e00`, the
#	conversation's own - and the conversation half of the name is built here, which
#	is why renaming a conversation moves its entries' names without moving
#	anything the document spells (entry_space_name).
const ENTRY_NAME_DIVIDER := "_"


static func _build_location(location_dict: Dictionary, conversations: Dictionary,
		homes: Dictionary = {}):
	var location = Locale.new()
	location.locale_name = str(location_dict.get("name", ""))
	location.locale_description = str(location_dict.get("description", ""))
	var space_dicts = location_dict.get("spaces")
	# Which conversations this location offers, and from which of its spaces,
	#	noted before anything is built: a choice names its entry by the id the
	#	document gives it, and what that id is in this room depends on whether
	#	this room is the conversation's home (_conversation_homes).
	var offered = {}
	if typeof(space_dicts) == TYPE_ARRAY:
		for space_dict in space_dicts:
			if typeof(space_dict) != TYPE_DICTIONARY:
				continue
			_note_offerings(space_dict, str(space_dict.get("id", "")), offered)
	var prefixes = {}
	for resref in offered:
		prefixes[resref] = "" if str(homes.get(resref, offered[resref])) == offered[resref] \
			else offered[resref] + ENTRY_OF_A_TALK
	if typeof(space_dicts) == TYPE_ARRAY:
		for space_dict in space_dicts:
			if typeof(space_dict) != TYPE_DICTIONARY:
				continue
			var space = _build_space(space_dict, conversations, prefixes)
			# The game finds the starting location, not the starting space: the
			# location is flagged, and its first space is what opens the module.
			if space.is_starting_locale:
				location.is_starting_locale = true
			location.contained_subLocations.append(space)
	# The conversations this location offers, after its own spaces: the engine
	# addresses a location's spaces by id, and every entry of a talk has to be in
	# the room the talk happens in (Game.talk_origin's leave).
	for resref in offered:
		var definition = conversations.get(resref)
		if typeof(definition) != TYPE_DICTIONARY:
			continue
		var entries = definition.get("entries")
		if typeof(entries) != TYPE_ARRAY:
			continue
		# What this conversation calls its entries, so that a reply naming one of
		#	them is read as an entry of the talk and a reply naming a space is read
		#	as the place it carries the play to (_destination_of_a_reply).
		var entry_ids_of_the_talk = _entry_ids_of(entries)
		for entry in entries:
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			location.contained_subLocations.append(
				_build_entry_space(entry, resref, offered[resref], prefixes,
					entry_ids_of_the_talk))
	return location


# Which conversations a location's spaces offer, and the first space offering
# each - the space a talk entered from here is left back to.
static func _note_offerings(space_dict: Dictionary, space_id: String,
		offered: Dictionary) -> void:
	var options = space_dict.get("options")
	if typeof(options) != TYPE_ARRAY:
		return
	for option in options:
		if typeof(option) != TYPE_DICTIONARY or option.has("goto"):
			continue
		var conversation = option.get("conversation")
		if typeof(conversation) == TYPE_STRING and conversation != "" \
				and not offered.has(conversation):
			offered[conversation] = space_id


static func _build_space(space_dict: Dictionary, conversations: Dictionary = {},
		prefixes: Dictionary = {}):
	var space = Locale.new()
	space.locale_type = "SPACE"
	space.locale_name = str(space_dict.get("id", ""))
	space.locale_description = str(space_dict.get("text", ""))
	space.actions = _build_actions(space_dict, "")
	_say_the_first_action(space)
	# What a talk begun in this room is entered by: the entry ids this room holds
	#	a copy of the conversation under (see _build_location). An action naming a
	#	conversation - StartConversation, which is how a script that walked the
	#	player into a talk is written - resolves its entry the same way a choice
	#	does, so the room it is run in decides which copy is meant.
	space.talk_prefixes = prefixes.duplicate()
	# One option object fills all three arrays, so a label, its destination and
	# what it asks of the play-through cannot land on different rows.
	var options = space_dict.get("options")
	if typeof(options) == TYPE_ARRAY:
		for option in options:
			if typeof(option) != TYPE_DICTIONARY:
				continue
			space.options_array.append(str(option.get("label", "")))
			space.destinations_array.append(_destination_of(option, conversations, prefixes))
			var requires = option.get("requires")
			if typeof(requires) != TYPE_DICTIONARY:
				space.requires_array.append({})
			else:
				# Carried as the document states it: the game reads the fields
				# it knows (Game._option_offered) rather than this reader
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


# What arriving at a space does, as Locale.actions holds it: the document's own
# list, or the older single action read as a one-element list asking nothing.
#	`default_action` is the verb a record stating no action at all is taken to
#	mean. A space states one - it is what a space is for - and an entry may state
#	none, which is ShowText: the line says its words and does nothing else.
static func _build_actions(record: Dictionary, default_action: String) -> Array:
	var out = []
	var list = record.get("actions")
	if typeof(list) == TYPE_ARRAY:
		for element in list:
			if typeof(element) != TYPE_DICTIONARY:
				continue
			out.append(_one_action(element.get("action", default_action),
				element.get("action_params"), element.get("requires")))
		return out
	# A record stating nothing at all takes the default where there is one: an
	#	entry says its words and does nothing else (ShowText), and a space states
	#	its own action or is refused by the validator, so the default is "".
	if record.has("action") or default_action != "":
		out.append(_one_action(record.get("action", default_action),
			record.get("action_params"), null))
	return out


# One element of the list above, in the one shape the game reads: the verb, its
# parameters as strings, and the condition it runs under - carried as the
# document states it, because the game reads the fields it knows
# (Game._requires_holds) rather than this reader inventing a shape for them.
static func _one_action(action, params, requires) -> Dictionary:
	var one = {"action": str(action), "action_params": []}
	if typeof(params) == TYPE_ARRAY:
		for param in params:
			one["action_params"].append(str(param))
	if typeof(requires) == TYPE_DICTIONARY:
		one["requires"] = requires.duplicate(true)
	return one


# The first action, said again in the two fields a reader of one thing looks at.
# Every space but a room that does several things as the player walks in has
# exactly one, and for those the verb and its parameters are the whole story;
# the list is what the game runs, so these are a reading of it and never a
# second place it is kept (Locale.locale_action).
static func _say_the_first_action(space) -> void:
	if space.actions.empty():
		space.locale_action = ""
		return
	space.locale_action = str(space.actions[0]["action"])
	space.locale_action_params = space.actions[0]["action_params"].duplicate()


# Where one choice of a space leads: its goto's space, or the entry of the
# conversation it opens. `prefixes` is which copy of a conversation this room
# holds ({resref: prefix}, _build_location): the entry is named by its
# conversation and its own id, and the room it is offered from says which copy of
# that name is meant.
static func _destination_of(option: Dictionary, conversations: Dictionary,
		prefixes: Dictionary = {}) -> String:
	var conversation = option.get("conversation")
	if typeof(conversation) == TYPE_STRING and conversation != "" and not option.has("goto"):
		return entry_space_name(conversation,
			_entry_the_talk_opens_on(conversation, option, conversations),
			_entry_prefix(conversation, prefixes))
	return str(option.get("goto", ""))


# Where one reply of an entry leads: the entry of this conversation it names, or
# the space of the module it names. A reply with no goto is the way out of the
# talk (LEAVE_TALK_TOKEN); one naming a space is the same where a room's choice
# states (_destination_of) and carries the play there, which is how a choice that
# says the player goes along with somebody is written - the words are the line's
# and the travel is the room it names.
#
# `entry_ids_of_the_talk` is what tells the two apart ({id: true}, _entry_ids_of): a
# goto that is one of this conversation's entry ids is that entry, whose space's
# name is built here, and anything else is a name of the module's own.
static func _destination_of_a_reply(goto: String, resref: String, prefix: String,
		entry_ids_of_the_talk: Dictionary) -> String:
	if goto == "":
		return LEAVE_TALK_TOKEN
	if entry_ids_of_the_talk.has(goto):
		return entry_space_name(resref, goto, prefix)
	return goto


# How a room's own copy of a conversation's entries is qualified, given the copies
#	this room holds: "" where this room is the conversation's home, which is every
#	room of every module written before a conversation could be offered from two.
static func _entry_prefix(conversation: String, prefixes: Dictionary) -> String:
	return str(prefixes.get(conversation, ""))


#FUNCTION: The name of the space one entry of a talk is played as
#Params: the conversation's resref, the entry's own id, and what this room's copy
#	of the talk is qualified by ("" at the conversation's home)
#Returns: the name - `boat_talk_e00`, or `banks@boat_talk_e00` in a second room
#Notes: An entry's stored id is its own - unique in its conversation and carrying
#	no part of it - so the conversation half of the name is counted here instead,
#	and this is the one place that says how. It is what the loader calls the
#	entry's space (_build_entry_space), where a choice that starts a talk leads
#	(_destination_of), and what StartConversation arrives at
#	(Game._start_conversation). The spelling is the one every document has always
#	carried, so a space's name and a save's record of one are what they were.
static func entry_space_name(resref: String, entry_id: String, prefix: String = "") -> String:
	return prefix + resref + ENTRY_NAME_DIVIDER + entry_id


# The entry a conversation choice opens on: the one it names, or the first the
# definition holds when it names none.
static func _entry_the_talk_opens_on(conversation: String, option: Dictionary,
		conversations: Dictionary) -> String:
	var entry = str(option.get("entry", ""))
	if entry != "":
		return entry
	var definition = conversations.get(conversation)
	if typeof(definition) != TYPE_DICTIONARY:
		return ""
	var entries = definition.get("entries")
	if typeof(entries) == TYPE_ARRAY and not entries.empty() \
			and typeof(entries[0]) == TYPE_DICTIONARY:
		return str(entries[0].get("id", ""))
	return ""


# One entry of a conversation, played as a space: the words it has, the action it
# runs in ShowText's place, and its replies as options - a reply with no goto
# leads to the leave token, which the game reads as ending the talk and
# returning the player to where it began. The two conversation fields are what
# tells the game this space is an entry rather than a room.
#
# `prefixes` is what this room's copies of the conversations it offers are
#	qualified by ({resref: prefix}, _build_location): "" in the room the
#	conversation calls home, and the offering space's id otherwise, so that two
#	rooms offering one conversation do not build two spaces with one name. The id
#	the document stores for an entry is the entry's own, so the space's name and
#	every reply's goto naming an entry are built from the conversation and that id
#	(entry_space_name), qualified the same way - a reply leads to the copy in the
#	room the player is in. A reply naming a space of the module is that space, and
#	`entry_ids_of_the_talk` is what tells the two apart (_destination_of_a_reply).
static func _build_entry_space(entry: Dictionary, resref: String, home: String,
		prefixes: Dictionary = {}, entry_ids_of_the_talk: Dictionary = {}):
	var space = Locale.new()
	var prefix = _entry_prefix(resref, prefixes)
	space.locale_type = "SPACE"
	space.locale_name = entry_space_name(resref, str(entry.get("id", "")), prefix)
	space.locale_description = str(entry.get("text", ""))
	space.actions = _build_actions(entry, "ShowText")
	_say_the_first_action(space)
	# An entry is a space the game may be standing in when an action of it names
	#	a conversation, so it holds the same reading of the room's copies a room
	#	does (Locale.talk_prefixes).
	space.talk_prefixes = prefixes.duplicate()
	var options = entry.get("options")
	if typeof(options) == TYPE_ARRAY:
		for option in options:
			if typeof(option) != TYPE_DICTIONARY:
				continue
			space.options_array.append(str(option.get("label", "")))
			space.destinations_array.append(_destination_of_a_reply(
				str(option.get("goto", "")), resref, prefix, entry_ids_of_the_talk))
			var requires = option.get("requires")
			if typeof(requires) != TYPE_DICTIONARY:
				space.requires_array.append({})
			else:
				space.requires_array.append(requires.duplicate(true))
	space.conversation = resref
	space.talk_home = home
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


#FUNCTION: The module's conversations, by resref
#Params: a document that validated
#Returns: {resref: definition} for the module's dialogues, empty where it holds
#	none
#Notes: Each definition is an id and its entries - what a player is shown, what
#	the entry does, and the replies they may give - carried as the document
#	states them. The builder expands the entries into the spaces of the location
#	that offers the conversation (build_regions), so the game plays a talk as the
#	stretch of spaces it already is.
static func conversation_definitions(doc) -> Dictionary:
	return _definitions_of(doc, "conversations", "conversation_definitions")


#FUNCTION: A definitions section, by id
#Params: doc, the section's key and the key its list is under
#Returns: {id: definition}, empty where the section or the list is absent
#Notes: Every definitions section is read the same way - an id and what goes
#	with it - so every one is read by this.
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