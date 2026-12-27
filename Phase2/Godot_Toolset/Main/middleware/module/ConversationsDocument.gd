#CONVERSATIONS DOCUMENT:
#	The conversations side of a module document (JSON): the `conversations`
#	section beside `items` and `creatures`, one definition per dialogue
#	(Documentation/ModuleSchemas.md §3). It reads and writes only that section;
#	the header and the items section are the items side's
#	(middleware/items/ItemDocument.gd), which parses and saves the file, and the
#	regions are RegionsDocument's. So one writer still owns the file: a save from
#	here declares the conversations section, and a save from a stale revision
#	merges when another writer changed another section meanwhile.
#	A definition is `{id, entries}`: its id the dialogue's resref and its entries
#	what the player hears. An entry is `{id, text, options}` with an `actions`
#	list where the line does anything - a line stating none saying its words and
#	nothing else, which is what the game reads as ShowText; its id is the
#	conversation's own, `eNN`, unique among its entries and carrying no part of the
#	resref, and what reading it does is the same ordered list of actions a space
#	states (ModuleActions.list_of). An entry's option is `{label, goto?,
#	requires?}`, its `goto` naming another entry of the same conversation or a
#	space of the module - which is how a reply whose words take the player along
#	with somebody carries the play there - and its absence ending the talk. A
#	space offers a conversation with an option's
#	`conversation` and an optional `entry` naming which entry it opens on; a
#	person carries one by the same resref, on the placement or the definition.
#	The record is referred to by its resref everywhere, so renaming one rewrites
#	every reference: a talk option's `conversation` and a person's `conversation` -
#	the placements' and the creature definitions' alike. An entry's id is not one
#	of them: it is the conversation's own, it does not change when the resref does,
#	and every reference to it - a reply's goto, a choice's `entry` - is already
#	scoped to the conversation that holds it.
#	What this class refuses is what the game's validator refuses
#	(gamePlay/ModuleDocument.gd's conversation rules), rule for rule and message
#	for message; that copy is deliberate, the two projects being separate. Beyond
#	the game's rules it keeps what the editor needs: an entry id nothing else in
#	its conversation uses, a removal nothing still points at, and a rename that
#	leaves no reference behind.
#	A mutation refuses what it cannot express - a wrong type, an empty id, an id
#	already taken, an option row that is not a pair, a removal still pointed at -
#	while a document as a whole is report()'s business, and save_path refuses to
#	write one report() calls broken.

extends Reference

const ItemDocument = preload("res://middleware/items/ItemDocument.gd")
const Conversations = preload("res://middleware/module/Conversations.gd")
const Actions = preload("res://middleware/module/ModuleActions.gd")

# The one section this class owns, as ItemDocument.save_path wants it named.
const SECTION := "conversations"

# The keys an entry's option may carry: what it says, where it leads, and what it
# asks of the play-through before it is offered (ModuleDocument._validate_option).
const OPTION_FIELDS = ["label", "goto", "requires"]

# What a definition of this class's making carries: an id and one entry with one
# way out, so the conversation is playable the moment it exists rather than a
# room with no way on.
const NEW_CONVERSATION_REPLY := "Farewell."

# The document half: parsing, the file's revision, and the merge. One instance,
# because it holds nothing of its own.
var api = ItemDocument.new()


#FUNCTION: Add a conversation
#Params: the document and the resref it is to be known by
#Returns: {ok, errors}; the definition is appended to the section
#Notes: The id is the dialogue's name everywhere else - a talk option's
#	`conversation`, a person's - so one another definition already uses is
#	refused. The section is made when the document has none, and the entry's id is
#	one its own conversation does not use yet. The entry it starts with says
#	nothing: a line stating no action says its words and nothing else, which is
#	the game's ShowText, so none is written for it.
func add_conversation(doc: Dictionary, resref: String) -> Dictionary:
	if typeof(doc) != TYPE_DICTIONARY:
		return _refusal("document is not an object")
	var name = resref.strip_edges()
	if name == "":
		return _refusal("id: missing or empty")
	if Conversations.holds(doc, name):
		return _refusal("id: '" + name + "' is already used by another conversation")
	if doc.has("conversations") and typeof(doc["conversations"]) != TYPE_DICTIONARY:
		return _refusal("conversations: not an object")
	if not doc.has("conversations"):
		doc["conversations"] = {"conversation_definitions": []}
	var section = doc["conversations"]
	if section.has("conversation_definitions") \
			and typeof(section["conversation_definitions"]) != TYPE_ARRAY:
		return _refusal("conversation_definitions: not an array")
	if not section.has("conversation_definitions"):
		section["conversation_definitions"] = []
	section["conversation_definitions"].append({
		"id": name,
		"entries": [{
			"id": next_entry_id(doc, name),
			"text": "",
			"options": [{"label": NEW_CONVERSATION_REPLY}],
		}],
	})
	return {"ok": true, "errors": []}


#FUNCTION: Remove a conversation
#Params: the document and the resref
#Returns: {ok, errors}
#Notes: Refused while anything names it: a talk option that offers it, a person
#	who carries it, or a reply that leads into one of its entries. Removing it
#	would leave a door onto nothing, which is what the game's validator and this
#	one exist to keep out of a file.
func remove_conversation(doc: Dictionary, resref: String) -> Dictionary:
	if Conversations.definition(doc, resref).empty():
		return _refusal("no conversation '" + resref + "'")
	var named = _referenced_by(doc, resref)
	if not named.empty():
		return _refusal("id: '" + resref + "' is still named by " + named[0])
	var definitions = _definitions(doc)
	for i in range(definitions.size()):
		if typeof(definitions[i]) == TYPE_DICTIONARY \
				and str(definitions[i].get("id", "")) == resref:
			definitions.remove(i)
			return {"ok": true, "errors": []}
	return _refusal("no conversation '" + resref + "'")


#FUNCTION: Rename a conversation
#Params: the document, the resref it is known by, and the one it is to be known by
#Returns: {ok, errors}
#Notes: The entries' ids are their own and are left exactly as they were, so
#	neither a reply's goto nor a talk option's `entry` is looked at: every one of
#	them is already scoped to the conversation that holds it. What follows the
#	resref is what names the conversation itself - a space option's `conversation`
#	and a person's. A rename that would land an entry's played name on a space's or
#	on another conversation's is refused whole rather than half written.
func rename_conversation(doc: Dictionary, from: String, to: String) -> Dictionary:
	if typeof(doc) != TYPE_DICTIONARY:
		return _refusal("document is not an object")
	var found = Conversations.definition(doc, from)
	if found.empty():
		return _refusal("no conversation '" + from + "'")
	var name = to.strip_edges()
	if name == "":
		return _refusal("id: missing or empty")
	if name == from:
		return {"ok": true, "errors": []}
	if Conversations.holds(doc, name):
		return _refusal("id: '" + name + "' is already used by another conversation")
	var errors = _rename_clashes(doc, from, name)
	if not errors.empty():
		return {"ok": false, "errors": errors}
	_rename_references(doc, from, name)
	found["id"] = name
	return {"ok": true, "errors": []}


#FUNCTION: Write a conversation's entries
#Params: the document, the resref, and the entries as the window has them
#Returns: {ok, errors}
#Notes: The whole list at once, the way set_options writes a space's choices, so
#	the record cannot be caught between two edits. Every entry keeps the id it
#	came with - the ids are what replies name - and an entry a reply still leads to
#	cannot be taken out. A reply with an empty goto ends the talk, which is how the
#	game's own rule reads an option that leads nowhere inside a conversation.
func set_entries(doc: Dictionary, resref: String, entries: Array) -> Dictionary:
	var found = Conversations.definition(doc, resref)
	if found.empty():
		return _refusal("no conversation '" + resref + "'")
	var errors = _entries_errors(entries, "conversations.%s.entries" % resref, resref,
		space_ids_of(doc), _other_entry_names(doc, resref))
	if not errors.empty():
		return {"ok": false, "errors": errors}
	var gone = []
	for entry in Conversations.entries(doc, resref):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var id = str(entry.get("id", ""))
		if id != "" and not _holds_entry(entries, id):
			gone.append(id)
	for id in gone:
		var named = _entry_referenced_by(doc, id)
		if not named.empty():
			return _refusal("entries: '" + id + "' is still named by " + named[0])
	found["entries"] = entries.duplicate(true)
	return {"ok": true, "errors": []}


#FUNCTION: The next entry id a conversation may give out
#Params: the document, the conversation's resref, and any ids the caller holds
#	that the document does not have yet (the window's draft)
#Returns: `e<NN>`, the first number this conversation does not already use
#Notes: An entry's id is its own, so another conversation's ids are not read:
#	only this one's are, and the caller's `taken` on top of them. The two digits
#	are the converter's least, not its most: the walk goes on past ninety-nine.
#	The name the game builds from a candidate is kept out of the spaces' way as
#	well, since an entry becomes a space when the module is loaded and two spaces
#	in one location cannot share an id (Conversations.entry_space_name).
func next_entry_id(doc: Dictionary, resref: String, taken := []) -> String:
	var used = {}
	for id in taken:
		used[str(id)] = true
	for id in Conversations.entry_ids(doc, resref):
		used[id] = true
	var space_ids = space_ids_of(doc)
	var n = 0
	var id = "e%02d" % n
	while used.has(id) or space_ids.has(Conversations.entry_space_name(resref, id)):
		n += 1
		id = "e%02d" % n
	return id


#FUNCTION: Everything the document's conversations have to say for themselves
#Params: the document
#Returns: the errors, in the game's words, in document order
#Notes: The game's validator's rules for this section (ModuleDocument's
#	_validate_conversations). An entry is refused a name that is already a space's
#	or another conversation's entry - the name the game builds for it, the
#	conversation's resref and its own id together - which is what keeps its space
#	apart from every other when the module is loaded, in whichever room offers the
#	talk.
func errors(doc: Dictionary) -> Array:
	var errors = []
	if typeof(doc) != TYPE_DICTIONARY:
		return ["document is not an object"]
	if not doc.has("conversations"):
		return errors
	if typeof(doc["conversations"]) != TYPE_DICTIONARY:
		return ["conversations: not an object"]
	var section = doc["conversations"]
	var definitions = section.get("conversation_definitions")
	if typeof(definitions) != TYPE_ARRAY:
		return ["conversations.conversation_definitions: missing or not an array"]
	var space_ids = space_ids_of(doc)
	var ids = {}
	for d in range(definitions.size()):
		var path = "conversations.conversation_definitions[%d]" % d
		var definition = definitions[d]
		if typeof(definition) != TYPE_DICTIONARY:
			errors.append(path + ": not an object")
			continue
		var id = definition.get("id")
		if typeof(id) != TYPE_STRING or id == "":
			errors.append(path + ".id: missing or not a non-empty string")
			id = ""
		elif ids.has(id):
			errors.append(path + ".id: duplicate conversation id '" + id + "'")
		else:
			ids[id] = true
		var entries = definition.get("entries")
		if typeof(entries) != TYPE_ARRAY:
			errors.append(path + ".entries: missing or not an array")
			continue
		errors.append_array(_entries_errors(entries, path + ".entries", str(id), space_ids,
			_other_entry_names(doc, str(id))))
	return errors


#FUNCTION: Problems and wishes for the conversations section
#Params: the document
#Returns: {errors, warnings}
#Notes: errors refuse a save; warnings are what the author is told and may
#	ignore - a reply nothing leads to, an entry with no way out, a conversation
#	nothing in the module offers.
func report(doc: Dictionary) -> Dictionary:
	var errors = errors(doc)
	if not errors.empty():
		return {"errors": errors, "warnings": []}
	return {"errors": [], "warnings": _warnings(doc)}


#FUNCTION: Save a module document
#Params: the path, the document as it was loaded (base), the revision it was
#	loaded at, and the document to write
#Returns: {ok, revision, merged, errors, problems} - as ItemDocument.save_path
#	gives them, problems naming what the items side has to say
#Notes: The conversations section is what this class changed, so it is the only
#	section the save claims: another writer's items survive a merge. A document
#	whose conversations would not load is refused before the file is touched; what
#	the items side is missing comes back in problems rather than refusing it, the
#	rule the creatures and regions windows follow (ModuleEditor.md §8 q12).
func save_path(path: String, base: Dictionary, expected_revision: String,
		doc: Dictionary) -> Dictionary:
	var problems = errors(doc)
	if not problems.empty():
		return {"ok": false, "revision": "", "merged": false, "errors": problems,
			"problems": []}
	var out = api.write_path(path, base, expected_revision, doc, [SECTION])
	out["problems"] = api.validate(doc, true)
	return out


# ============================================================
# The section, read and written the one way
# ============================================================

func _definitions(doc: Dictionary) -> Array:
	var section = doc.get("conversations")
	if typeof(section) != TYPE_DICTIONARY:
		return []
	var definitions = section.get("conversation_definitions")
	return definitions if typeof(definitions) == TYPE_ARRAY else []


# Every space id in the document: an entry becomes a space when the game loads
# the module, so the two may not share a name - and a reply's goto may name one
# of them, which is where the reply that takes the player along with somebody
# carries the play.
func space_ids_of(doc: Dictionary) -> Array:
	var ids = []
	var regions = doc.get("regions")
	if typeof(regions) != TYPE_ARRAY:
		return ids
	for region in regions:
		if typeof(region) != TYPE_DICTIONARY:
			continue
		var locations = region.get("locations")
		if typeof(locations) != TYPE_ARRAY:
			continue
		for location in locations:
			if typeof(location) != TYPE_DICTIONARY:
				continue
			var spaces = location.get("spaces")
			if typeof(spaces) != TYPE_ARRAY:
				continue
			for space in spaces:
				if typeof(space) != TYPE_DICTIONARY:
					continue
				ids.append(str(space.get("id", "")))
	return ids


# The names the game builds for every other conversation's entries, which this
# one's may not take. An entry's own id is a small thing inside its conversation;
# what may not be shared is the name its id and its resref make together.
func _other_entry_names(doc: Dictionary, resref: String) -> Array:
	var names = []
	for definition in _definitions(doc):
		if typeof(definition) != TYPE_DICTIONARY:
			continue
		var other = str(definition.get("id", ""))
		if other == resref:
			continue
		var listed = definition.get("entries")
		if typeof(listed) != TYPE_ARRAY:
			continue
		for entry in listed:
			if typeof(entry) == TYPE_DICTIONARY:
				names.append(Conversations.entry_space_name(other, str(entry.get("id", ""))))
	return names


# The entries rules, over a list as it stands or as a window hands it over. The
# `known` names the ids a reply may lead to: the ids of the list being checked,
# which for a write is the list as it will stand rather than the one on file. Only
# an id is stored here, so a duplicate is the bare id's business while the two
# names an entry's id is played under - a space's and another conversation's
# entry's - are compared as the game builds them.
func _entries_errors(entries: Array, path: String, resref: String, space_ids: Array,
		other_entry_names: Array) -> Array:
	var errors = []
	var ids = {}
	var known = {}
	for entry in entries:
		if typeof(entry) == TYPE_DICTIONARY:
			var id = str(entry.get("id", ""))
			if id != "":
				known[id] = true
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
			var name = Conversations.entry_space_name(resref, id)
			if space_ids.has(name):
				errors.append(epath + ".id: '" + name + "' is already a space id")
			elif other_entry_names.has(name):
				errors.append(epath + ".id: '" + name
					+ "' is already another conversation's entry")
			else:
				ids[id] = true
		if entry.has("text") and typeof(entry["text"]) != TYPE_STRING:
			errors.append(epath + ".text: not a string")
		var options = entry.get("options")
		# What reading the line does, in the game's own words and in the same shape a
		#	space states it (RegionsDocument._actions_errors): an entry may state no
		#	action at all, which is saying its words and nothing else.
		errors.append_array(_actions_errors(entry, epath, options))
		if typeof(options) != TYPE_ARRAY:
			errors.append(epath + ".options: missing or not an array")
			continue
		for o in range(options.size()):
			_option_errors(options[o], "%s.options[%d]" % [epath, o], known, space_ids,
				errors)
	return errors


#FUNCTION: What reading a line does, as the document states it
#Params: the entry, its path, the replies it offers, and whether it has to state an
#	action at all
#Returns: the errors, in the game's words (ModuleDocument._validate_actions)
#Notes: The same rule RegionsDocument keeps for a space, since an entry is played as
#	a space: `actions` is an ordered list of {action, action_params, requires?} which
#	the game runs one after the other, and the older spelling is one action in
#	`action` and `action_params`, read as the one-element list it always meant
#	(Actions.list_of). An entry need not state one - a line saying its words and
#	nothing else is ShowText - so the verb is required of a space and not of it.
func _actions_errors(entry: Dictionary, path: String, options) -> Array:
	var errors = []
	if entry.has("actions") and (entry.has("action") or entry.has("action_params")):
		errors.append(path + ": actions is the list spelling of action and action_params")
		return errors
	if entry.has("actions"):
		var list = entry["actions"]
		if typeof(list) != TYPE_ARRAY:
			errors.append(path + ".actions: not an array")
			return errors
		for a in range(list.size()):
			var at = "%s.actions[%d]" % [path, a]
			var element = list[a]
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
				errors.append_array(_requires_errors(element["requires"], at + ".requires"))
			errors.append_array(Actions.errors(verb, params, options, at, path + ".options"))
		return errors
	# An entry stating no action says its words and nothing else, which is ShowText:
	#	the verb is not required of it. The parameters it does state are still read,
	#	because they are still a shape the game would have to make sense of.
	if not entry.has("action"):
		if not entry.has("action_params"):
			return errors
		var lone = entry["action_params"]
		if typeof(lone) != TYPE_ARRAY:
			errors.append(path + ".action_params: not an array")
		else:
			for i in range(lone.size()):
				if typeof(lone[i]) != TYPE_STRING:
					errors.append(path + ".action_params[%d]: not a string" % i)
		return errors
	var action = entry["action"]
	if typeof(action) != TYPE_STRING or action == "":
		errors.append(path + ".action: not a non-empty string")
	var params = entry.get("action_params")
	if typeof(params) != TYPE_ARRAY:
		errors.append(path + ".action_params: not an array")
	else:
		for i in range(params.size()):
			if typeof(params[i]) != TYPE_STRING:
				errors.append(path + ".action_params[%d]: not a string" % i)
	errors.append_array(Actions.errors(action, params, options, path))
	return errors


# One reply: what it says, whether it leads anywhere, and what it asks. Absent
# goto is the way out of the talk; a goto names an entry of the same
# conversation, or a space of the module - the same where a room's choice may
# name, which is how a reply whose words take the player along with somebody
# carries the play there (Game.change_node).
func _option_errors(option, path: String, known: Dictionary, space_ids: Array,
		errors: Array) -> void:
	if typeof(option) != TYPE_DICTIONARY:
		errors.append(path + ": not an object")
		return
	for key in option.keys():
		if not OPTION_FIELDS.has(str(key)):
			errors.append(path + "." + str(key) + ": not an option field")
	if typeof(option.get("label")) != TYPE_STRING or option["label"] == "":
		errors.append(path + ".label: missing or not a non-empty string")
	if option.has("goto"):
		var goto = option["goto"]
		if typeof(goto) != TYPE_STRING or goto == "":
			errors.append(path + ".goto: not a non-empty string")
		elif not known.has(goto) and not space_ids.has(goto):
			errors.append(path + ".goto: names no entry of this conversation and no"
				+ " space of this module '" + goto + "'")
	if option.has("requires"):
		errors.append_array(_requires_errors(option["requires"], path + ".requires"))


# A reply's condition, in the game's words (ModuleDocument._validate_requires),
# the same rule RegionsDocument keeps for a space's choice: a person standing
# here, what the play-through is carrying, the flags its own words have set, and
# whether the place has been shown before this arrival. Several questions are
# `flags`, one test for each, all of which must hold; asking the same thing both
# ways at once is refused.
func _requires_errors(requires, path: String) -> Array:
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
			errors.append_array(_flag_test_errors(requires["flags"][at],
				"%s.flags[%d]" % [path, at]))
		return errors
	if requires.has("flag"):
		return _flag_test_errors(requires, path)
	return errors


# One flag question a condition asks, in the game's words
# (ModuleDocument._validate_flag_test).
func _flag_test_errors(test, path: String) -> Array:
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
	elif int(value) != value:
		errors.append(path + ".is: not a whole number")
	return errors


# A conversation may be offered from more than one location, and there is no rule
# against it: a person a script sends into another area is spoken to where they
# arrive, and the game gives each room that offers a talk its own copy of the
# entries, named so that no two copies share an id
# (ModuleDocument._build_location). What this section checks is the entries
# themselves, and what RegionsDocument checks is where a choice leads.


# Every space option in the document that offers a conversation, with the
# location it is offered in and the path it is found at.
func _offerings(doc: Dictionary) -> Array:
	var out = []
	var regions = doc.get("regions")
	if typeof(regions) != TYPE_ARRAY:
		return out
	for r in range(regions.size()):
		if typeof(regions[r]) != TYPE_DICTIONARY:
			continue
		var locations = regions[r].get("locations")
		if typeof(locations) != TYPE_ARRAY:
			continue
		for l in range(locations.size()):
			if typeof(locations[l]) != TYPE_DICTIONARY:
				continue
			var spaces = locations[l].get("spaces")
			if typeof(spaces) != TYPE_ARRAY:
				continue
			for s in range(spaces.size()):
				if typeof(spaces[s]) != TYPE_DICTIONARY:
					continue
				var options = spaces[s].get("options")
				if typeof(options) != TYPE_ARRAY:
					continue
				for o in range(options.size()):
					if typeof(options[o]) != TYPE_DICTIONARY:
						continue
					var conversation = str(options[o].get("conversation", ""))
					if conversation == "":
						continue
					out.append({
						"conversation": conversation,
						"entry": str(options[o].get("entry", "")),
						"region": str(regions[r].get("name", "")),
						"location": str(locations[l].get("name", "")),
						"path": "regions[%d].locations[%d].spaces[%d].options[%d]" % [r, l, s, o],
					})
	return out


# Everything that names a conversation by its resref: a talk option, a person's
# placement and a person's definition. Empty where nothing does.
func _referenced_by(doc: Dictionary, resref: String) -> Array:
	var out = []
	for offered in _offerings(doc):
		if str(offered["conversation"]) == resref:
			out.append(offered["path"] + ".conversation")
	var regions = doc.get("regions")
	var regions_list = regions if typeof(regions) == TYPE_ARRAY else []
	for r in range(regions_list.size()):
		if typeof(regions_list[r]) != TYPE_DICTIONARY:
			continue
		var locations = regions_list[r].get("locations")
		if typeof(locations) != TYPE_ARRAY:
			continue
		for l in range(locations.size()):
			if typeof(locations[l]) != TYPE_DICTIONARY:
				continue
			var spaces = locations[l].get("spaces")
			if typeof(spaces) != TYPE_ARRAY:
				continue
			for s in range(spaces.size()):
				if typeof(spaces[s]) != TYPE_DICTIONARY:
					continue
				var people = spaces[s].get("occupants")
				if typeof(people) != TYPE_ARRAY:
					continue
				for p in range(people.size()):
					if typeof(people[p]) == TYPE_DICTIONARY \
							and str(people[p].get("conversation", "")) == resref:
						out.append("regions[%d].locations[%d].spaces[%d].occupants[%d].conversation"
							% [r, l, s, p])
	var creatures = doc.get("creatures")
	if typeof(creatures) == TYPE_DICTIONARY:
		var definitions = creatures.get("creature_definitions")
		if typeof(definitions) == TYPE_ARRAY:
			for c in range(definitions.size()):
				if typeof(definitions[c]) == TYPE_DICTIONARY \
						and str(definitions[c].get("conversation", "")) == resref:
					out.append("creatures.creature_definitions[%d].conversation" % c)
	return out


# A talk option that opens on one entry, which keeps the entry from being taken
# out. Replies are not read here: a reply that names the entry keeps it too, and a
# list that keeps that reply is refused before this is asked, its goto naming
# nothing.
func _entry_referenced_by(doc: Dictionary, id: String) -> Array:
	var out = []
	for offered in _offerings(doc):
		if str(offered["entry"]) == id:
			out.append(offered["path"] + ".entry")
	return out


# A rename may not land the name an entry is played under on a space or on another
# conversation's entry. The ids do not move with the resref, so nothing here can
# collide with a duplicate of its own: the resref is half of every one of their
# names, which is the one thing renaming a conversation moves.
func _rename_clashes(doc: Dictionary, from: String, to: String) -> Array:
	var errors = []
	var space_ids = space_ids_of(doc)
	var others = _other_entry_names(doc, from)
	for id in Conversations.entry_ids(doc, from):
		var id_name = Conversations.entry_space_name(to, id)
		if space_ids.has(id_name):
			errors.append("id: '" + id_name + "' is already a space id")
		elif others.has(id_name):
			errors.append("id: '" + id_name + "' is already another conversation's entry")
	return errors


# Every reference to the conversation, followed by the rename: a talk option's
# `conversation` and a person's. The entries are not followed - their ids stay what
# they were - and neither is a reply's goto or a choice's entry, which name those
# ids and so name nothing that moved.
func _rename_references(doc: Dictionary, from: String, to: String) -> void:
	var regions = doc.get("regions")
	if typeof(regions) == TYPE_ARRAY:
		for region in regions:
			if typeof(region) != TYPE_DICTIONARY:
				continue
			var locations = region.get("locations")
			if typeof(locations) != TYPE_ARRAY:
				continue
			for location in locations:
				if typeof(location) != TYPE_DICTIONARY:
					continue
				var spaces = location.get("spaces")
				if typeof(spaces) != TYPE_ARRAY:
					continue
				for space in spaces:
					if typeof(space) != TYPE_DICTIONARY:
						continue
					_rename_in_options(space.get("options"), from, to)
					_rename_in_people(space.get("occupants"), from, to)
	var creatures = doc.get("creatures")
	if typeof(creatures) == TYPE_DICTIONARY:
		var definitions = creatures.get("creature_definitions")
		if typeof(definitions) == TYPE_ARRAY:
			_rename_in_people(definitions, from, to)


func _rename_in_options(options, from: String, to: String) -> void:
	if typeof(options) != TYPE_ARRAY:
		return
	for option in options:
		if typeof(option) == TYPE_DICTIONARY and str(option.get("conversation", "")) == from:
			option["conversation"] = to


func _rename_in_people(people, from: String, to: String) -> void:
	if typeof(people) != TYPE_ARRAY:
		return
	for person in people:
		if typeof(person) == TYPE_DICTIONARY and str(person.get("conversation", "")) == from:
			person["conversation"] = to


# What the schema wishes for beyond the validator: a conversation nothing offers,
# an entry with no way out, and an entry nothing leads to. An entry is reached by
# a reply, opened by a talk option, or is the conversation's first - which a talk
# option that names no entry opens.
func _warnings(doc: Dictionary) -> Array:
	var warnings = []
	for definition in _definitions(doc):
		if typeof(definition) != TYPE_DICTIONARY:
			continue
		var resref = str(definition.get("id", ""))
		if resref == "":
			continue
		var opened = {}
		var offered = false
		for offering in _offerings(doc):
			if str(offering["conversation"]) != resref:
				continue
			offered = true
			if str(offering["entry"]) != "":
				opened[str(offering["entry"])] = true
		if not offered:
			warnings.append("conversations." + resref
				+ ": nothing in the module offers this conversation")
		var first = Conversations.first_entry(doc, resref)
		if not first.empty():
			opened[str(first.get("id", ""))] = true
		var entries = definition.get("entries")
		var listed = entries if typeof(entries) == TYPE_ARRAY else []
		var led_to = {}
		for entry in listed:
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			var options = entry.get("options")
			if typeof(options) != TYPE_ARRAY:
				continue
			for option in options:
				if typeof(option) == TYPE_DICTIONARY:
					led_to[str(option.get("goto", ""))] = true
		for i in range(listed.size()):
			if typeof(listed[i]) != TYPE_DICTIONARY:
				continue
			var id = str(listed[i].get("id", ""))
			var path = "conversations.%s.entries[%d]" % [resref, i]
			var options = listed[i].get("options")
			if typeof(options) == TYPE_ARRAY and options.empty():
				warnings.append(path + ".options: no reply, so the talk has no way out")
			if not led_to.has(id) and not opened.has(id) and i > 0:
				warnings.append(path + ": no reply leads here")
	return warnings


func _holds_entry(entries: Array, id: String) -> bool:
	for entry in entries:
		if typeof(entry) == TYPE_DICTIONARY and str(entry.get("id", "")) == id:
			return true
	return false


func _refusal(message: String) -> Dictionary:
	return {"ok": false, "errors": [message]}
