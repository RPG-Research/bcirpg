#REGIONS DOCUMENT:
#	The regions side of a module document (JSON): its regions, the locations
#	inside them, and the spaces inside those - what the player is in, what it
#	says, and the choices it offers (Documentation/ModuleSchemas.md §2).
#	It reads and writes only that section. The header and the items section are
#	the items side's (middleware/items/ItemDocument.gd), which is also what parses
#	and saves the file, so one writer still owns it: a save from here declares the
#	regions section, and a save from a stale revision merges when another writer
#	changed another section meanwhile (ItemSchemas.md §9).
#	Two references live in this section, and both are by name rather than by
#	containment:
#	  - an option's goto, a space id. The game resolves it against the whole
#	    module, moving the player to the destination's location when the space
#	    lives in another one; this reader resolves it the same way.
#	  - a ChangeLocation action's parameters, which are [region name, location
#	    name, space id], matched by the engine case-insensitively.
#	A space also carries what is in it (§4): the people standing there, each naming
#	a creature definition and keeping its own kit, and the things placed there, each
#	naming an item definition and holding nested contents. They are held by the
#	space rather than by their definitions, so set_placed writes the two lists onto
#	the space; whether the ids they name are defined is the items side's rule, and
#	the space window marks an id the module does not hold rather than erasing it.
#	A place is addressed with `at`, the shape a tree row and a canvas card both
#	have in hand: {"region": i}, or that plus "location": j, or that plus "space":
#	k. A level that is absent means that level, so one dictionary names a region,
#	a location or a space, and remove_place and rename_place need no three of
#	everything.
#	A mutation refuses what it cannot express - a wrong type, an empty id or name,
#	an unknown field, an id or name already taken, an option row that is not a
#	pair, a removal of something that is still pointed at or that the module
#	starts in. Whether the document as a whole is sound is report()'s business, and
#	save_path refuses to write one report() calls broken. So an author may leave a
#	space pointing at one they have not made yet, and is told when they save.
#	These rules are also in the game, in gamePlay/ModuleDocument.gd's validate().
#	The toolset and the game are separate Godot projects, so that is a deliberate
#	copy rather than a shared file: a rule changed in one belongs in the other.
#	What the schema wishes for beyond the game - one flagged start, ids unique
#	within their location, an action the engine knows, a die written in the
#	notation a sheet uses - are report()'s warnings rather than its errors: the
#	author is told, and the module is still one a save can carry.

extends Reference

const ItemDocument = preload("res://middleware/items/ItemDocument.gd")
const Conversations = preload("res://middleware/module/Conversations.gd")
const Actions = preload("res://middleware/module/ModuleActions.gd")

# The one section this class owns, as ItemDocument.save_path wants it named.
const SECTION := "regions"

# The actions the game dispatches, and what each makes of its parameters: the
# list and the rules are the ones every section stating an action shares
# (middleware/module/ModuleActions.gd).
const ACTIONS = Actions.ACTIONS

# The faces of the dice a TestDieRollAction may name, by face count; a parameter
# naming any other count rolls nothing (ModuleSchemas.md §2).
const DIE_FACES = [4, 6, 8, 10, 12, 20]

# What a space of this class's making carries: the fields the validator asks for,
# so a space added here is one the game can load. It says its words and does
# nothing else, which is ShowText: what arriving at a space does is a list of
# actions (spaces[].actions), and a space with one action is what almost every
# space is.
const NEW_SPACE_FIELDS = {
	"actions": [{"action": "ShowText", "action_params": []}],
	"text": "",
	"options": [],
}

# The fields set_space will set, one at a time. The id is rename_place's, because
# changing it rewrites the options that name it.
const SETTABLE_SPACE_FIELDS = ["text", "actions", "start"]

# What an option row is (module_schema.json: options[].label, options[].goto,
# options[].conversation, options[].entry), and what it asks of the play-through
# before it is offered, where it asks anything (options[].requires,
# ModuleDocument._validate_requires). A row states where it leads one way or the
# other: a `goto` names a space, and a `conversation` names a dialogue the module
# holds, with an optional `entry` naming the entry it opens on - absent, the
# conversation's first entry.
const OPTION_FIELDS = ["label", "goto", "conversation", "entry", "requires"]

# Where the place names sit in a ChangeLocation's parameters.
const DESTINATION_REGION := 0
const DESTINATION_LOCATION := 1
const DESTINATION_SPACE := 2

# The notation a character sheet writes a die in - "D6", "1D6", "1D6+2" - as
# well as the bare face count the module XML used.
const DIE_NOTATION := "^[0-9]*D[0-9]+([-+][0-9]+)?$"

# The document half: parsing, the file's revision, and the merge. One instance,
# because it holds nothing of its own.
var api = ItemDocument.new()

# The die-notation matcher, compiled the first time a parameter needs it.
var _die_notation = null


#FUNCTION: Load a module document
#Params: the path as the app spells it
#Returns: {ok, exists, doc, revision, errors}, as ItemDocument.load_path gives it,
#	with this section's own errors added
#Notes: A file that is not there is not an error: it is a module with no regions
#	yet. A file that exists but whose regions the engine could not load is an
#	error, and so is refused here rather than being handed to a screen that would
#	draw half of it - which is why the regions are checked after the parse and the
#	items check have passed, and not on top of their messages.
func load_path(path: String) -> Dictionary:
	var out = api.load_path(path)
	if not out.exists or not out.errors.empty():
		return out
	out.errors = _errors(out.doc)
	out.ok = out.errors.empty()
	return out


#FUNCTION: Read a module document
#Params: the path as the app spells it
#Returns: {ok, exists, doc, revision, errors}, as ItemDocument.load_path gives it
#Notes: The same read as load_path with the section's rules left out of the
#	verdict: a document is read if it can be read, and what is wrong with its
#	regions is asked for afterwards with report(). A screen that draws the
#	document wants it in front of the reader with its problems marked, not hidden
#	behind a refusal - and a document with errors still cannot be saved, because
#	save_path checks the rules itself rather than trusting its caller.
func read_path(path: String) -> Dictionary:
	return api.load_path(path)


#FUNCTION: Save a module document
#Params: the path, the document as it was loaded (base), the revision it was
#	loaded at, and the document to write
#Returns: {ok, revision, merged, errors, problems} - the first four as
#	ItemDocument.save_path gives them, and problems naming what the rest of the
#	document has to say for itself
#Notes: The regions section is what this class changed, so it is the only section
#	the save claims: another writer's items survive a merge, and a regions section
#	another writer changed meanwhile is a conflict rather than a silent overwrite.
#	A document whose regions would not load is refused before the file is touched.
#	What the rest of the document is missing does not refuse it: the items section
#	and the header belong to the items side, and a gap in one of them is not this
#	editor's to fix - the module the conversion produced once left eight container
#	counts to the items schema (they are given defaults now), and a document the
#	items side still refuses, such as one with a count that is not a number, must
#	not leave its regions unwritable. So this goes to ItemDocument.write_path,
#	the file half without that other section's gate, and what that gate would have
#	said comes back in problems for a screen to show.
func save_path(path: String, base: Dictionary, expected_revision: String, doc: Dictionary) -> Dictionary:
	var errors = _errors(doc)
	if not errors.empty():
		return {"ok": false, "revision": "", "merged": false, "errors": errors, "problems": []}
	var out = api.write_path(path, base, expected_revision, doc, [SECTION])
	out["problems"] = api.validate(doc, true)
	return out


#FUNCTION: The regions of a document
#Params: the document
#Returns: its regions array, by reference, or an empty array when it has none
#Notes: By reference because the editor edits what it is given, the way
#	definitions_of hands the items over.
func regions_of(doc: Dictionary) -> Array:
	var regions = doc.get("regions")
	return regions if typeof(regions) == TYPE_ARRAY else []


#FUNCTION: Problems with the records they name made readable
#Returns: ItemDocument.named_problems over this class's own reader, so a screen
#	holding a Regions needs no second reader to reach through.
func named_problems(errors: Array, doc: Dictionary) -> Array:
	return api.named_problems(errors, doc)


# The locations of one region, by index, or an empty array when there is no such
# region or it holds none.
func locations_of(doc: Dictionary, region_index: int) -> Array:
	var regions = regions_of(doc)
	if not _in_range(region_index, regions.size()):
		return []
	var region = regions[region_index]
	if typeof(region) != TYPE_DICTIONARY:
		return []
	var locations = region.get("locations")
	return locations if typeof(locations) == TYPE_ARRAY else []


# The spaces of one location, by index, or an empty array.
func spaces_of(doc: Dictionary, region_index: int, location_index: int) -> Array:
	var locations = locations_of(doc, region_index)
	if not _in_range(location_index, locations.size()):
		return []
	var location = locations[location_index]
	if typeof(location) != TYPE_DICTIONARY:
		return []
	var spaces = location.get("spaces")
	return spaces if typeof(spaces) == TYPE_ARRAY else []


#FUNCTION: One space, and where it sits
#Params: the document and a space id
#Returns: {space, region, location, at} - the records themselves, not copies - or
#	{} when no space has that id
#Notes: Space ids are unique in the document (the validator refuses a duplicate),
#	which is what a goto and a call both rely on. The first match wins, so a file
#	that has slipped a duplicate past the validator reads as its first space.
func find_space(doc: Dictionary, id: String) -> Dictionary:
	for placed in _placed(doc):
		if str(placed["space"].get("id", "")) == id:
			return placed
	return {}


#FUNCTION: The space the module starts at
#Params: the document
#Returns: {id, at} - the space flagged as the start and its address - or {} when
#	the module flags none
#Notes: The first space in document order carrying start: true, which is the space
#	the walk behind unreachable() starts from. Reading it here rather than in each
#	screen keeps the rule in one place: a tree marks this row and a summary names
#	it, and both are the same fact the walk uses.
func start_of(doc: Dictionary) -> Dictionary:
	var start = _start_space(doc)
	if start.empty():
		return {}
	return {"id": str(start["space"].get("id", "")), "at": start["at"]}


#FUNCTION: The options a space offers, and the spaces that offer it
#Params: the document and a space id
#Returns: {outgoing: [{index, label, goto}], incoming: [{index, id, label}]}
#Notes: What the canvas draws its lines from and what a form shows beside a
#	space: the outgoing list is the space's own options in order, and the incoming
#	list is every option anywhere that names it - one per option, so a space that
#	is the destination of two choices carries two rows. A goto resolves across the
#	whole document, which is how the engine and the validator read it.
func links_of(doc: Dictionary, id: String) -> Dictionary:
	var outgoing = []
	var incoming = []
	for placed in _placed(doc):
		var space = placed["space"]
		var here = str(space.get("id", ""))
		var options = space.get("options")
		if typeof(options) != TYPE_ARRAY:
			continue
		for o in range(options.size()):
			var option = options[o]
			if typeof(option) != TYPE_DICTIONARY:
				continue
			var goto = str(option.get("goto", ""))
			var label = str(option.get("label", ""))
			if here == id:
				outgoing.append({"index": o, "label": label, "goto": goto})
			if goto == id:
				incoming.append({"index": o, "id": here, "label": label})
	return {"outgoing": outgoing, "incoming": incoming}


#FUNCTION: Everything a document's regions have to say for themselves
#Params: the document
#Returns: {errors, warnings, unreachable}
#Notes: errors are what the game's validator refuses and what save_path will not
#	write; warnings are what the schema wishes for beyond the game, for the editor
#	to show rather than refuse; unreachable is the space ids no walk from the
#	start reaches, following an option and a ChangeLocation alike. A document that
#	is already broken gets errors alone: warnings about the rest of a file that
#	cannot be read would be guesswork.
func report(doc: Dictionary) -> Dictionary:
	var errors = _errors(doc)
	if not errors.empty():
		return {"errors": errors, "warnings": [], "unreachable": []}
	return {"errors": [], "warnings": _warnings(doc), "unreachable": _unreachable(doc)}


#FUNCTION: Add a region
#Params: the document and the region's name
#Returns: {ok, errors}; the region is appended to the document
#Notes: A region is created as the validator wants one: a name, and a locations
#	array holding nothing yet. A name another region already has is refused, where
#	report() only warns about one a file already holds: a ChangeLocation naming a
#	duplicated region could land in either, so the editor does not make another.
func add_region(doc: Dictionary, name: String) -> Dictionary:
	var errors = []
	if typeof(doc) != TYPE_DICTIONARY:
		return _refusal("document is not an object")
	if name.strip_edges() == "":
		errors.append("name: missing or empty")
	if doc.has("regions") and typeof(doc["regions"]) != TYPE_ARRAY:
		errors.append("regions: not an array")
	if _name_held(doc, regions_of(doc).size(), -1, name):
		errors.append("name: '" + name + "' is already used by another region")
	if not errors.empty():
		return {"ok": false, "errors": errors}
	if not doc.has("regions"):
		doc["regions"] = []
	doc["regions"].append({"name": name, "description": "", "locations": []})
	return {"ok": true, "errors": []}


#FUNCTION: Add a location to a region
#Params: the document, which region, and the location's name
#Returns: {ok, errors}; the location is appended to the region
#Notes: The name rule is add_region's, one level down: a ChangeLocation names a
#	location with its region, so a duplicate within the region is refused.
func add_location(doc: Dictionary, region_index: int, name: String) -> Dictionary:
	var regions = regions_of(doc)
	if not _in_range(region_index, regions.size()) or typeof(regions[region_index]) != TYPE_DICTIONARY:
		return _refusal("no such region in this document")
	if name.strip_edges() == "":
		return _refusal("name: missing or empty")
	var region = regions[region_index]
	if region.has("locations") and typeof(region["locations"]) != TYPE_ARRAY:
		return _refusal("locations: not an array")
	if _name_held(doc, region_index, locations_of(doc, region_index).size(), name):
		return _refusal("name: '" + name + "' is already used by another location")
	if not region.has("locations"):
		region["locations"] = []
	region["locations"].append({"name": name, "description": "", "spaces": []})
	return {"ok": true, "errors": []}


#FUNCTION: Add a space to a location
#Params: the document, an `at` naming the location, and the space's id
#Returns: {ok, errors}; the space is appended to the location
#Notes: A new space is ShowText with empty prose and no choices - what the module
#	editor's New Space made - so it is a space the game can load the moment it
#	exists rather than one the validator refuses until it is filled in. The first
#	space of a module is flagged start, because a module with none in it does not
#	load and there is nowhere else to begin.
func add_space(doc: Dictionary, at: Dictionary, id: String) -> Dictionary:
	var errors = []
	if id.strip_edges() == "":
		errors.append("id: missing or empty")
	elif not find_space(doc, id).empty():
		errors.append("id: '" + id + "' is already used by another space")
	var locations = locations_of(doc, _index(at.get("region", -1)))
	var l = _index(at.get("location", -1))
	if not _in_range(l, locations.size()) or typeof(locations[l]) != TYPE_DICTIONARY:
		errors.append("location: no such location in this document")
	if not errors.empty():
		return {"ok": false, "errors": errors}
	var location = locations[l]
	if location.has("spaces") and typeof(location["spaces"]) != TYPE_ARRAY:
		return _refusal("spaces: not an array")
	if not location.has("spaces"):
		location["spaces"] = []
	var space = NEW_SPACE_FIELDS.duplicate(true)
	space["id"] = id
	if _start_space(doc).empty():
		space["start"] = true
	location["spaces"].append(space)
	return {"ok": true, "errors": []}


#FUNCTION: Move a space to another location
#Params: the document, a space id, and an `at` naming where it goes
#Returns: {ok, errors}; the space is moved, with everything it holds
#Notes: An option names a space by id and a goto resolves across the document, so
#	the choices pointing at it follow of their own accord. A ChangeLocation does
#	not: it names its destination a place at a time - region, then location, then
#	space, and the game looks for the space inside the location it was given - so
#	the landings that meant this space have two of their three names rewritten
#	here. The canvas could not do this at all: it moved a card's pixels, not the
#	space.
func move_space(doc: Dictionary, id: String, at: Dictionary) -> Dictionary:
	var found = find_space(doc, id)
	if found.empty():
		return _refusal("no space '" + id + "'")
	var target = _place_at(doc, {"region": at.get("region", -1), "location": at.get("location", -1)})
	if target.empty() or not target.has("location"):
		return _refusal("location: no such location in this document")
	var location = target["location"]
	if location.has("spaces") and typeof(location["spaces"]) != TYPE_ARRAY:
		return _refusal("spaces: not an array")
	if found["at"]["region"] == target["at"]["region"] \
			and found["at"]["location"] == target["at"]["location"]:
		return {"ok": true, "errors": []}
	var stood = [str(found["region"].get("name", "")), str(found["location"].get("name", ""))]
	var stands = [str(target["region"].get("name", "")), str(target["location"].get("name", ""))]
	var from = found["location"].get("spaces")
	if typeof(from) == TYPE_ARRAY:
		from.remove(found["at"]["space"])
	if not location.has("spaces"):
		location["spaces"] = []
	location["spaces"].append(found["space"])
	_repoint_landings(doc, id, stood, stands)
	return {"ok": true, "errors": []}


#FUNCTION: Remove a place
#Params: the document and an `at` naming a region, a location or a space
#Returns: {ok, errors}; the place goes, with what it holds
#Notes: What a row in a tree cannot show is what is refused here: a choice
#	elsewhere that names a space being removed, a ChangeLocation that names a
#	region, location or space being removed, and a space the module starts in. A
#	location goes with its spaces and a region with its locations, because the
#	tree the author is looking at makes that visible; everything invisible that
#	would break is named in the errors instead.
func remove_place(doc: Dictionary, at: Dictionary) -> Dictionary:
	var resolved = _place_at(doc, at)
	if resolved.empty():
		return _refusal("no such place in this document")
	var gone = _contents_of(doc, resolved)
	var errors = _references_to(doc, resolved, gone)
	if not errors.empty():
		return {"ok": false, "errors": errors}
	if resolved.has("space"):
		spaces_of(doc, resolved["at"]["region"], resolved["at"]["location"]).remove(resolved["at"]["space"])
	elif resolved.has("location"):
		locations_of(doc, resolved["at"]["region"]).remove(resolved["at"]["location"])
	else:
		regions_of(doc).remove(resolved["at"]["region"])
	return {"ok": true, "errors": []}


#FUNCTION: Give a place its name, and a region or location its description
#Params: the document, an `at`, the name, and a description when this is a
#	region's or a location's window writing one (null leaves the note as it is)
#Returns: {ok, errors}
#Notes: A region or location is named by its name and a space by its id, and both
#	kinds of name are written elsewhere in the document: renaming a space rewrites
#	every option that names it and every ChangeLocation that lands on it, and
#	renaming a region or a location rewrites the ChangeLocation parameters that
#	name it. That is the whole of what the XML editor needed three walks and a
#	rewrite of the widgets for.
#	A name and a description are the two fields a region or a location owns; a
#	space's prose is its `text`, which set_space writes. A description passed for
#	a space is refused rather than quietly dropped, and so is one that is not a
#	string, so a caller's mistake is visible where it was made.
#	A place's name is a reference like a space id is: a ChangeLocation names a
#	region and a location by name, so a name another place at the same level holds
#	makes every destination written with it ambiguous. A rename onto one is refused
#	before anything is written, matched without case as the engine matches names;
#	a file that already holds duplicates still loads and is reported on rather than
#	refused, so an imported module can be repaired.
#	Names are matched exactly when the destinations are rewritten, and matched
#	case-insensitively by the engine: a destination written in another case than the
#	name it means is left as it is.
func rename_place(doc: Dictionary, at: Dictionary, name: String, description = null) -> Dictionary:
	var resolved = _place_at(doc, at)
	if resolved.empty():
		return _refusal("no such place in this document")
	if name.strip_edges() == "":
		return _refusal("name: missing or empty")
	if description != null and typeof(description) != TYPE_STRING:
		return _refusal("description: not a string")
	if resolved.has("space"):
		if description != null:
			return _refusal("description: not a space field")
		return _rename_space(doc, resolved, name)
	var key = "location" if resolved.has("location") else "region"
	var index = DESTINATION_LOCATION if resolved.has("location") else DESTINATION_REGION
	var record = resolved[key]
	if _name_held(doc, int(resolved["at"]["region"]),
			int(resolved["at"]["location"]) if resolved.has("location") else -1, name):
		return _refusal("name: '" + name + "' is already used by another "
			+ key)
	var old = str(record.get("name", ""))
	record["name"] = name
	if description != null:
		record["description"] = description
	_rewrite_destinations(doc, index, old, name)
	return {"ok": true, "errors": []}


#FUNCTION: Set the fields of a space
#Params: the document, a space id, and {field: value} to set
#Returns: {ok, errors}
#Notes: The fields a form edits: text, action, action_params and start. Flagging
#	a space unflags whatever was flagged, as one flagged space is what the schema
#	says and what the loader expects; unflagging leaves the key out rather than
#	writing a false, which is how the schema spells "not the start". A field this
#	does not know, or a value of the wrong type, is refused rather than written,
#	so a caller's mistake is visible where it was made.
func set_space(doc: Dictionary, id: String, fields: Dictionary) -> Dictionary:
	var found = find_space(doc, id)
	if found.empty():
		return _refusal("no space '" + id + "'")
	var errors = []
	for key in fields.keys():
		var field = str(key)
		if not SETTABLE_SPACE_FIELDS.has(field):
			errors.append(field + ": not a space field")
			continue
		errors.append_array(_field_errors(field, fields[key]))
	if not errors.empty():
		return {"ok": false, "errors": errors}
	var space = found["space"]
	for key in fields.keys():
		var field = str(key)
		if field == "start":
			_set_start(doc, space, fields[key] == true)
		elif field == "actions":
			space[field] = (fields[key] as Array).duplicate(true)
			# The older single action is the same thing said one way, and a record
			#	stating both is refused (Actions.with_list): what the form hands over
			#	replaces it rather than standing beside it.
			space.erase("action")
			space.erase("action_params")
		else:
			space[field] = fields[key]
	return {"ok": true, "errors": []}


#FUNCTION: Give a space its choices
#Params: the document, a space id, and the option rows
#Returns: {ok, errors}; the list replaces the one the space had
#Notes: The whole list at once, because the rows are what a form or a card adds
#	to, removes from and reorders - the old editor implemented a reorder as a
#	renumbering of the tags it kept the labels and gotos in. A row states where it
#	leads one way or the other - a `goto` or a `conversation` with an optional
#	`entry` - and a destination that names no space, or a conversation or entry the
#	document does not hold, is written: report() refuses the save until it names
#	one, so an author may work a space ahead of the space or the dialogue it leads
#	to. A row's `requires` is checked in the game's own
#	words and kept: the list replaces the space's, so what the form hands over is
#	the whole of what the space will offer.
func set_options(doc: Dictionary, id: String, options: Array) -> Dictionary:
	var found = find_space(doc, id)
	if found.empty():
		return _refusal("no space '" + id + "'")
	var errors = []
	for o in range(options.size()):
		var option = options[o]
		if typeof(option) != TYPE_DICTIONARY:
			errors.append("options[%d]: not an object" % o)
			continue
		for key in option.keys():
			if not OPTION_FIELDS.has(str(key)):
				errors.append("options[%d].%s: not an option field" % [o, str(key)])
		if str(option.get("label", "")) == "":
			errors.append("options[%d].label: missing or empty" % o)
		errors.append_array(_destination_shape_errors(option, "options[%d]" % o))
		# A condition is checked here as well as where the module is read: the form
		# hands the whole list over at once, so a malformed one would otherwise
		# reach the document and be refused only on the next read.
		if option.has("requires"):
			errors.append_array(_requires_errors(option["requires"], "options[%d].requires" % o))
	if not errors.empty():
		return {"ok": false, "errors": errors}
	found["space"]["options"] = options.duplicate(true)
	return {"ok": true, "errors": []}


#FUNCTION: Set what a space holds
#Params: the document, a space id, and {occupants, provisions} lists
#Returns: {ok, errors}
#Notes: The people standing in a space and the things placed in it, which are held
#	by the space rather than by the definitions they name (ModuleSchemas.md §4). The
#	two are written together because they are what a space window edits under the
#	space. The shape is checked the way the game checks it - a provision's id a
#	non-empty string, its quantity a number when present, its takeable a bool when
#	present, its contents a list of the same; an occupant's id and creature
#	non-empty strings, its name and conversation strings when present, its
#	provisions the same list - and an empty
#	list erases the key, because a space states what it holds only when it holds
#	something. A reference to a definition this module does not hold is not refused
#	here: the form marks it beside the id, and the save reports it in the items
#	side's own words, so an author may place a thing ahead of its definition.
func set_placed(doc: Dictionary, id: String, fields: Dictionary) -> Dictionary:
	var found = find_space(doc, id)
	if found.empty():
		return _refusal("no space '" + id + "'")
	var occupants = fields.get("occupants")
	var provisions = fields.get("provisions")
	var errors = []
	if occupants != null:
		errors.append_array(_occupant_errors(occupants, "occupants"))
	if provisions != null:
		errors.append_array(_provision_errors(provisions, "provisions"))
	if not errors.empty():
		return {"ok": false, "errors": errors}
	var space = found["space"]
	_write_placements(space, "occupants", occupants)
	_write_placements(space, "provisions", provisions)
	return {"ok": true, "errors": []}


# One list of things placed in something: recursive, since a container's contents
# are placements of their own.
func _provision_errors(items, path: String) -> Array:
	var errors = []
	if typeof(items) != TYPE_ARRAY:
		return [path + ": not an array"]
	for i in range(items.size()):
		var item = items[i]
		var ipath = path + ("[%d]" % i)
		if typeof(item) != TYPE_DICTIONARY:
			errors.append(ipath + ": not an object")
			continue
		var id = item.get("id")
		if typeof(id) != TYPE_STRING or id == "":
			errors.append(ipath + ".id: missing or not a non-empty string")
		if item.has("quantity") and not _is_number(item["quantity"]):
			errors.append(ipath + ".quantity: not a number")
		if item.has("takeable") and typeof(item["takeable"]) != TYPE_BOOL:
			errors.append(ipath + ".takeable: not a bool")
		if item.has("contents") and typeof(item["contents"]) != TYPE_ARRAY:
			errors.append(ipath + ".contents: not an array")
		elif item.has("contents"):
			errors.append_array(_provision_errors(item["contents"], ipath + ".contents"))
	return errors


# A space's people, against the module: the shape above, and the tag each stands
# under. A tag names one person across the module (ModuleSchemas.md §7 q10), who
# stands in one place and is moved by MovePerson rather than placed a second time,
# so a tag a space already holds is refused in the converter's own words
# (nwn_to_module.check_module, which gained the same rule). `people` carries the
# tags this walk has met and the space each stood in.
func _people_errors(space: Dictionary, path: String, people: Dictionary) -> Array:
	if not space.has("occupants"):
		return []
	var errors = _occupant_errors(space["occupants"], path + ".occupants")
	if typeof(space["occupants"]) != TYPE_ARRAY:
		return errors
	var here = str(space.get("id", path))
	for i in range(space["occupants"].size()):
		var person = space["occupants"][i]
		if typeof(person) != TYPE_DICTIONARY:
			continue
		var id = person.get("id")
		if typeof(id) != TYPE_STRING or id == "":
			continue
		if people.has(id):
			errors.append("%s.occupants[%d].id: duplicate person id '%s' (already in %s)"
				% [path, i, id, people[id]])
		else:
			people[id] = here
	return errors


# One list of people standing somewhere: the tag the module placed them under, the
# creature definition they were placed from, and the words and kit their placement
# carries over it. `hidden` is whether the room names them among the people here;
# they are standing here all the same, so it is a fact about the room's words and
# not about who is present (ModuleSchemas.md §4).
func _occupant_errors(people, path: String) -> Array:
	var errors = []
	if typeof(people) != TYPE_ARRAY:
		return [path + ": not an array"]
	for i in range(people.size()):
		var person = people[i]
		var ipath = path + ("[%d]" % i)
		if typeof(person) != TYPE_DICTIONARY:
			errors.append(ipath + ": not an object")
			continue
		var id = person.get("id")
		if typeof(id) != TYPE_STRING or id == "":
			errors.append(ipath + ".id: missing or not a non-empty string")
		var creature = person.get("creature")
		if typeof(creature) != TYPE_STRING or creature == "":
			errors.append(ipath + ".creature: missing or not a non-empty string")
		if person.has("name") and typeof(person["name"]) != TYPE_STRING:
			errors.append(ipath + ".name: not a string")
		if person.has("conversation") and typeof(person["conversation"]) != TYPE_STRING:
			errors.append(ipath + ".conversation: not a string")
		if person.has("hidden") and typeof(person["hidden"]) != TYPE_BOOL:
			errors.append(ipath + ".hidden: not a bool")
		if person.has("provisions"):
			errors.append_array(_provision_errors(person["provisions"], ipath + ".provisions"))
	return errors


# A list onto a holder, by the schema's rule: an empty one erases the key rather
# than leaving a holder saying it holds nothing, and a list not given at all
# leaves the key as the file wrote it.
func _write_placements(holder: Dictionary, key: String, value) -> void:
	if value == null:
		return
	if typeof(value) == TYPE_ARRAY and value.empty():
		holder.erase(key)
	else:
		holder[key] = value.duplicate(true)


func _is_number(value) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_REAL


#FUNCTION: The validator
#Params: the document
#Returns: the errors, each naming the document path it is about, in the order the
#	game's validator reports them
#Notes: gamePlay/ModuleDocument.gd's validate(), rule for rule and message for
#	message, because a document one of the two accepts and the other refuses is
#	worse than either. Every space is checked before any goto is resolved: a
#	choice may name a space defined later in the document. One rule is this
#	side's own and the game's does not hold it yet: a tag names one person across
#	the module (_people_errors), which the game's validator still lets a second
#	placement share (gamePlay/ModuleDocument.gd._validate_occupant).
func _errors(doc: Dictionary) -> Array:
	var errors = []
	if typeof(doc) != TYPE_DICTIONARY:
		return ["document is not an object"]
	var regions = doc.get("regions")
	if typeof(regions) != TYPE_ARRAY:
		return ["regions: missing or not an array"]
	if regions.empty():
		return ["regions: no regions"]

	var ids = {}
	var gotos = []
	var people = {}
	var starts = 0
	for r in range(regions.size()):
		var region = regions[r]
		var region_path = "regions[%d]" % r
		if typeof(region) != TYPE_DICTIONARY:
			errors.append(region_path + ": not an object")
			continue
		errors.append_array(_named_errors(region, region_path))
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
			errors.append_array(_named_errors(location, location_path))
			var spaces = location.get("spaces")
			if typeof(spaces) != TYPE_ARRAY:
				errors.append(location_path + ".spaces: missing or not an array")
				continue
			for s in range(spaces.size()):
				var path = location_path + ".spaces[%d]" % s
				starts += _space_errors(doc, spaces[s], path, ids, gotos, errors)
				if typeof(spaces[s]) == TYPE_DICTIONARY:
					errors.append_array(_people_errors(spaces[s], path, people))

	for goto in gotos:
		if not ids.has(goto["id"]):
			errors.append(goto["path"] + ".goto: unknown space '" + goto["id"] + "'")
	if starts == 0:
		errors.append("no space is marked start")
	return errors


# A region or a location: named, and described if it says so.
func _named_errors(record: Dictionary, path: String) -> Array:
	var errors = []
	if typeof(record.get("name")) != TYPE_STRING or record["name"] == "":
		errors.append(path + ".name: missing or not a non-empty string")
	if record.has("description") and typeof(record["description"]) != TYPE_STRING:
		errors.append(path + ".description: not a string")
	return errors


# One space, with the fields the game reads. The ids it defines are recorded, its
# gotos are kept for a pass of their own, and whether it is the start is what the
# caller counts.
func _space_errors(doc: Dictionary, space, path: String, ids: Dictionary, gotos: Array,
		errors: Array) -> int:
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
	if typeof(space.get("text")) != TYPE_STRING:
		errors.append(path + ".text: missing or not a string")
	var options = space.get("options")
	if typeof(options) != TYPE_ARRAY:
		errors.append(path + ".options: missing or not an array")
	else:
		for o in range(options.size()):
			_option_errors(doc, options[o], "%s.options[%d]" % [path, o], gotos, errors)
	if space.has("start") and typeof(space["start"]) != TYPE_BOOL:
		errors.append(path + ".start: not a bool")
	if space.has("provisions") and typeof(space["provisions"]) != TYPE_ARRAY:
		errors.append(path + ".provisions: not an array")
	errors.append_array(_actions_errors(space, path, options, true))
	var start = space.get("start", false)
	return 1 if typeof(start) == TYPE_BOOL and start else 0


#FUNCTION: What arriving at a record does, as the document states it
#Params: the record, its path, the options it offers, and whether it has to state
#	an action at all
#Returns: the errors, in the game's words (ModuleDocument._validate_actions)
#Notes: `actions` is an ordered list of {action, action_params, requires?} which the
#	game runs one after the other as the player arrives (Game._run_actions), and a
#	conversation entry states it the same way because an entry is played as a space.
#	A space has to state one - it is what a space is for - and an entry need not,
#	since saying its words and nothing else is what a line of dialogue mostly does
#	(ShowText). The older spelling is one action in `action` and `action_params`,
#	read as the one-element list it always meant (Actions.list_of), and a record
#	stating both is refused: two spellings of one thing, with no rule for which
#	stands, is what `flag` and `flags` are refused for too.
func _actions_errors(record: Dictionary, path: String, options, required: bool) -> Array:
	var errors = []
	if record.has("actions") and (record.has("action") or record.has("action_params")):
		errors.append(path + ": actions is the list spelling of action and action_params")
		return errors
	if record.has("actions"):
		var list = record["actions"]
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
	# The older spelling. An entry stating no action says its words and nothing else,
	#	which is ShowText: the verb is not required of it, and the parameters it does
	#	state are still read, because they are still a shape the game would have to
	#	make sense of.
	if not record.has("action") and not required:
		if not record.has("action_params"):
			return errors
		var lone = record["action_params"]
		if typeof(lone) != TYPE_ARRAY:
			errors.append(path + ".action_params: not an array")
		else:
			for i in range(lone.size()):
				if typeof(lone[i]) != TYPE_STRING:
					errors.append(path + ".action_params[%d]: not a string" % i)
		return errors
	var action = record.get("action")
	if typeof(action) != TYPE_STRING or action == "":
		errors.append(path + ".action: missing or not a non-empty string")
	var params = record.get("action_params")
	if typeof(params) != TYPE_ARRAY:
		# A space's parameters are what its action runs on and are required of it; an
		#	entry's are read only where it states any. Both are refused, each in its
		#	own words - the two records have always said it so.
		errors.append(path + ".action_params: " + ("missing or not an array" if required else "not an array"))
	else:
		for i in range(params.size()):
			if typeof(params[i]) != TYPE_STRING:
				errors.append(path + ".action_params[%d]: not a string" % i)
	errors.append_array(Actions.errors(action, params, options, path))
	return errors


#FUNCTION: The first action of a record
#Params: a space or an entry
#Returns: {action, action_params, requires?}, or an empty dictionary when it states
#	none
#Notes: What reads a record's action to say something about it - a die that names no
#	die type, a ChangeLocation that names a place which is not there - reads this
#	one. A room that does several things as the player arrives states them in order
#	and this is the first of them; every other record has exactly one, and for those
#	the verb and its parameters are the whole story. The list is what the game runs
#	(Actions.list_of), so this is a reading of it and never a second place it is
#	kept.
func first_action(record: Dictionary) -> Dictionary:
	var list = Actions.list_of(record)
	if list.empty() or typeof(list[0]) != TYPE_DICTIONARY:
		return {}
	return list[0]


func _option_errors(doc: Dictionary, option, path: String, gotos: Array, errors: Array) -> void:
	if typeof(option) != TYPE_DICTIONARY:
		errors.append(path + ": not an object")
		return
	if typeof(option.get("label")) != TYPE_STRING or option["label"] == "":
		errors.append(path + ".label: missing or not a non-empty string")
	errors.append_array(_destination_shape_errors(option, path))
	# A row stating both is told that once, by its shape, rather than being chased
	# into the conversation's existence besides.
	if option.has("conversation") and not option.has("goto") \
			and typeof(option["conversation"]) == TYPE_STRING and option["conversation"] != "":
		errors.append_array(_conversation_option_errors(option, path, doc))
	elif typeof(option.get("goto")) == TYPE_STRING and option["goto"] != "":
		gotos.append({"path": path, "id": option["goto"]})
	if option.has("requires"):
		errors.append_array(_requires_errors(option["requires"], path + ".requires"))


# Where a choice leads, in shape: a space's `goto` or a conversation's resref with
# an optional entry id, one of the two and never both. The words are the ones
# set_options hands back, so an author typing a row into a form and a document
# read from a file are told the same thing.
func _destination_shape_errors(option: Dictionary, path: String) -> Array:
	var errors = []
	if option.has("goto") and option.has("conversation"):
		errors.append(path + ": states both goto and conversation")
		return errors
	if option.has("conversation"):
		if typeof(option["conversation"]) != TYPE_STRING or option["conversation"] == "":
			errors.append(path + ".conversation: missing or not a non-empty string")
		if option.has("entry") and (typeof(option["entry"]) != TYPE_STRING
				or option["entry"] == ""):
			errors.append(path + ".entry: missing or not a non-empty string")
		return errors
	if typeof(option.get("goto")) != TYPE_STRING or option["goto"] == "":
		errors.append(path + ".goto: missing or not a non-empty string")
	if option.has("entry"):
		errors.append(path + ".entry: named without a conversation")
	return errors


# What a conversation choice leads into: a definition this document holds, and an
# entry of that conversation when it names one - absent, it opens the first, so a
# conversation with no entries at all has nothing to lead into.
func _conversation_option_errors(option: Dictionary, path: String, doc: Dictionary) -> Array:
	var errors = []
	var resref = str(option["conversation"])
	if not Conversations.holds(doc, resref):
		errors.append(path + ".conversation: names no conversation in this document")
		return errors
	var entries = Conversations.entry_ids(doc, resref)
	if option.has("entry"):
		if typeof(option["entry"]) == TYPE_STRING and option["entry"] != "" \
				and not entries.has(option["entry"]):
			errors.append(path + ".entry: names no entry of conversation '" + resref + "'")
	elif entries.empty():
		errors.append(path + ".conversation: opens a conversation with no entries")
	return errors


# A conversation may be offered from more than one location, and there is no rule
# against it: a person a script sends into another area is spoken to where they
# arrive, and the game gives each room that offers a talk its own copy of the
# entries, named so that no two copies share an id
# (ModuleDocument._build_location). What this section checks about a choice is
# what it names and where it leads, not how many rooms offer the same talk.


#FUNCTION: What a choice asks of the play-through
#Params: an option's `requires`, and the path to report it at
#Returns: the errors, in the game's words (ModuleDocument._validate_requires)
#Notes: A person standing in the place, and a flag the play-through carries with
#	the number it must equal. Both are optional and an option stating neither is
#	offered always. The two flag fields are asked together or not at all: a flag
#	with nothing to compare it to would be a condition the reader has to invent an
#	answer for. Nothing here asks the module to define the flag - a flag is the
#	play-through's own, set as it goes by the SetFlag action, and one nothing has
#	set reads as 0.
#	Several questions are `flags`, one test for each, all of which must hold; a
#	condition asking the same thing both ways at once is refused, having two
#	spellings and no rule for which stands.
#	One question is `visited`, which is what an action on a space is written with
#	to happen once - on the first arrival - rather than every time the player walks
#	in. It is asked of the arrival rather than of the play-through's flags, so it
#	stands beside them and not among them.
func _requires_errors(requires, path: String) -> Array:
	var errors = []
	if typeof(requires) != TYPE_DICTIONARY:
		errors.append(path + ": not an object")
		return errors
	if requires.has("occupant"):
		if typeof(requires["occupant"]) != TYPE_STRING or requires["occupant"] == "":
			errors.append(path + ".occupant: not a non-empty string")
	# What the play-through has to be carrying: the id of a thing definition the
	#	module holds. It is what a lock is written with - a chest's open use asks for
	#	the key's own id - and the same reader answers it wherever it is asked.
	if requires.has("carries"):
		if typeof(requires["carries"]) != TYPE_STRING or requires["carries"] == "":
			errors.append(path + ".carries: not a non-empty string")
	# Whether the place has been shown before this arrival: what an action asks about
	# to happen once rather than every time the player walks in (Game._requires_holds).
	# A choice may ask it too - it is the same reader - though a choice is only ever
	# offered where its space has been shown, so `visited: true` is the only answer a
	# choice can get.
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


#FUNCTION: One flag question a condition asks
#Params: a `flag` with `is`, and the path to report it at
#Returns: the errors, in the game's words (ModuleDocument._validate_flag_test)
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


#FUNCTION: What the schema wishes for beyond the validator
#Params: the document
#Returns: the warnings, in document order
#Notes: Nothing here refuses a save: it is what an author is told and may ignore.
func _warnings(doc: Dictionary) -> Array:
	var warnings = []
	warnings.append_array(_name_warnings(doc))
	warnings.append_array(_space_warnings(doc))
	warnings.append_array(_conversation_warnings(doc))
	warnings.append_array(_destination_warnings(doc))
	return warnings


# The names the engine matches case-insensitively and takes the first of.
func _name_warnings(doc: Dictionary) -> Array:
	var warnings = []
	var seen_regions = {}
	var regions = regions_of(doc)
	for r in range(regions.size()):
		if typeof(regions[r]) != TYPE_DICTIONARY:
			continue
		var region_name = str(regions[r].get("name", ""))
		if seen_regions.has(region_name.to_lower()):
			warnings.append("regions[%d].name: duplicate region name '%s'" % [r, region_name])
		seen_regions[region_name.to_lower()] = true
		var seen_locations = {}
		var locations = locations_of(doc, r)
		for l in range(locations.size()):
			if typeof(locations[l]) != TYPE_DICTIONARY:
				continue
			var location_name = str(locations[l].get("name", ""))
			if seen_locations.has(location_name.to_lower()):
				warnings.append("regions[%d].locations[%d].name: duplicate location name '%s'" % [r, l, location_name])
			seen_locations[location_name.to_lower()] = true
	return warnings


# What one space says about itself: more than one start, an action the engine does
# not dispatch, and a die that names no die type. A space stating several actions
# is told about each of them, at its own place in the list.
func _space_warnings(doc: Dictionary) -> Array:
	var warnings = []
	var flagged = 0
	for placed in _placed(doc):
		var space = placed["space"]
		var path = _path_of(placed["at"])
		if space.get("start", false) == true:
			flagged += 1
			if flagged > 1:
				warnings.append(path + ".start: more than one space is flagged start")
		var list = Actions.list_of(space)
		for a in range(list.size()):
			var element = list[a]
			if typeof(element) != TYPE_DICTIONARY:
				continue
			var at = _action_path(space, path, a)
			var action = str(element.get("action", ""))
			if action != "" and not ACTIONS.has(action):
				warnings.append(at + ".action: '" + action + "' is not an action the game dispatches")
			if action == "TestDieRollAction":
				warnings.append_array(_die_warnings(element, at))
	return warnings


func _die_warnings(element: Dictionary, path: String) -> Array:
	var warnings = []
	var params = element.get("action_params")
	if typeof(params) != TYPE_ARRAY:
		return warnings
	for i in range(params.size()):
		if not _names_a_die(str(params[i])):
			warnings.append("%s.action_params[%d]: '%s' names no die type" % [path, i, str(params[i])])
	return warnings


# Where one action of a record sits, for the messages that name it: the address the
# verb and its parameters hang under. A record stating the older single action says
# it in `action` and `action_params` beside the rest of its own fields, so the
# address is the record's own; one stating the list says each at its own place in
# it, which is where the game says it too (ModuleDocument._validate_actions).
func _action_path(record: Dictionary, path: String, index: int) -> String:
	if typeof(record.get("actions")) == TYPE_ARRAY:
		return "%s.actions[%d]" % [path, index]
	return path


# A person carrying a conversation the document does not hold. The field is the
# dialogue's resref and a dialogue is now a record of the conversations section
# (ModuleSchemas.md §3), so a name nothing answers is a door onto nothing. A
# warning rather than an error: the game's validator reads the field only when a
# save is written and this side mirrors it, and the items side's save gate
# (ItemDocument._validate_occupants_in) is what refuses a name that dangles.
func _conversation_warnings(doc: Dictionary) -> Array:
	var warnings = []
	for placed in _placed(doc):
		var people = placed["space"].get("occupants")
		if typeof(people) != TYPE_ARRAY:
			continue
		for i in range(people.size()):
			if typeof(people[i]) != TYPE_DICTIONARY:
				continue
			var conversation = people[i].get("conversation")
			if typeof(conversation) != TYPE_STRING or conversation == "":
				continue
			if not Conversations.holds(doc, conversation):
				warnings.append("%s.occupants[%d].conversation: names no conversation in this document"
					% [_path_of(placed["at"]), i])
	return warnings


# A ChangeLocation that names a place which is not there, or does not name three
# places at all.
func _destination_warnings(doc: Dictionary) -> Array:
	var warnings = []
	var known = _known_places(doc)
	for placed in _placed(doc):
		var space = placed["space"]
		var path = _path_of(placed["at"])
		var list = Actions.list_of(space)
		for a in range(list.size()):
			var element = list[a]
			if typeof(element) != TYPE_DICTIONARY or str(element.get("action", "")) != "ChangeLocation":
				continue
			var at = _action_path(space, path, a)
			var params = element.get("action_params")
			if typeof(params) != TYPE_ARRAY or params.size() < 3:
				warnings.append(at + ".action_params: ChangeLocation names a place by three parameters")
				continue
			var region_name = str(params[DESTINATION_REGION])
			var location_name = str(params[DESTINATION_LOCATION])
			var space_id = str(params[DESTINATION_SPACE])
			if not known["regions"].has(region_name.to_lower()):
				warnings.append("%s.action_params: ChangeLocation names no region '%s'" % [at, region_name])
			elif not known["locations"].has(region_name.to_lower() + "/" + location_name.to_lower()):
				warnings.append("%s.action_params: ChangeLocation names no location '%s'" % [at, location_name])
			if not known["spaces"].has(space_id):
				warnings.append("%s.action_params: ChangeLocation names no space '%s'" % [at, space_id])
	return warnings


# Every name a ChangeLocation may write: region names, locations under the region
# they are in, and space ids. The two names are matched the way the engine matches
# them - case-insensitively - and a space id as it is written.
func _known_places(doc: Dictionary) -> Dictionary:
	var regions = {}
	var locations = {}
	var spaces = {}
	var region_dicts = regions_of(doc)
	for r in range(region_dicts.size()):
		if typeof(region_dicts[r]) != TYPE_DICTIONARY:
			continue
		var region_name = str(region_dicts[r].get("name", ""))
		regions[region_name.to_lower()] = true
		var location_dicts = locations_of(doc, r)
		for l in range(location_dicts.size()):
			if typeof(location_dicts[l]) != TYPE_DICTIONARY:
				continue
			var location_name = str(location_dicts[l].get("name", ""))
			locations[region_name.to_lower() + "/" + location_name.to_lower()] = true
			for space in spaces_of(doc, r, l):
				if typeof(space) == TYPE_DICTIONARY:
					spaces[str(space.get("id", ""))] = true
	return {"regions": regions, "locations": locations, "spaces": spaces}


#FUNCTION: The spaces no walk from the start reaches
#Params: the document
#Returns: their ids, in document order; empty when the module flags no start
#Notes: A walk follows what a player can follow: the choice they pick, and where a
#	ChangeLocation lands them. A space nothing points at is not broken - it is
#	simply somewhere no one can get to, which is worth being told rather than
#	having to see on a canvas.
func _unreachable(doc: Dictionary) -> Array:
	var start = _start_space(doc)
	if start.empty():
		return []
	var by_id = {}
	for placed in _placed(doc):
		by_id[str(placed["space"].get("id", ""))] = placed["space"]
	var reached = {}
	var todo = [str(start["space"].get("id", ""))]
	reached[todo[0]] = true
	while not todo.empty():
		var id = todo.pop_front()
		if not by_id.has(id):
			continue
		for next_id in _neighbours(by_id[id]):
			if not reached.has(next_id):
				reached[next_id] = true
				todo.append(next_id)
	var unreachable = []
	for placed in _placed(doc):
		var id = str(placed["space"].get("id", ""))
		if not reached.has(id):
			unreachable.append(id)
	return unreachable


# Where a space leads: the space of every choice it offers, and where each of its
# ChangeLocations lands, if any of its actions is one. A conversation choice is not a step to
# another space of this walk: each room that offers the talk gets its entries played as
# spaces of their own beside it, and the talk is left where it was entered, so it neither
# hides a space from the walk nor reaches one.
func _neighbours(space: Dictionary) -> Array:
	var next = []
	var options = space.get("options")
	if typeof(options) == TYPE_ARRAY:
		for option in options:
			if typeof(option) == TYPE_DICTIONARY and str(option.get("goto", "")) != "":
				next.append(str(option["goto"]))
	for element in Actions.list_of(space):
		if typeof(element) != TYPE_DICTIONARY or str(element.get("action", "")) != "ChangeLocation":
			continue
		var params = element.get("action_params")
		if typeof(params) == TYPE_ARRAY and params.size() > DESTINATION_SPACE:
			next.append(str(params[DESTINATION_SPACE]))
	return next


#FUNCTION: Every space in a document, and where it sits
#Params: the document
#Returns: an array of {space, region, location, at}, in document order
#Notes: The one walk the readers share. Tolerant, because a reader may be pointed
#	at a hand-edited file: a level that is not what it should be is stepped over,
#	and what is wrong with it is _errors' to say.
func _placed(doc: Dictionary) -> Array:
	var placed = []
	var regions = regions_of(doc)
	for r in range(regions.size()):
		if typeof(regions[r]) != TYPE_DICTIONARY:
			continue
		var locations = locations_of(doc, r)
		for l in range(locations.size()):
			if typeof(locations[l]) != TYPE_DICTIONARY:
				continue
			var spaces = spaces_of(doc, r, l)
			for s in range(spaces.size()):
				if typeof(spaces[s]) != TYPE_DICTIONARY:
					continue
				placed.append({"space": spaces[s], "region": regions[r], "location": locations[l],
					"at": {"region": r, "location": l, "space": s}})
	return placed


#FUNCTION: The place one `at` names
#Params: the document and an address
#Returns: {region, location, space, at}, with an entry for each level the address
#	named, or {} when the document has no such place
#Notes: The one resolver every mutation starts with, so an address out of range is
#	refused the same way wherever it arrived from.
func _place_at(doc: Dictionary, at: Dictionary) -> Dictionary:
	var regions = regions_of(doc)
	var r = _index(at.get("region", -1))
	if not _in_range(r, regions.size()) or typeof(regions[r]) != TYPE_DICTIONARY:
		return {}
	var out = {"region": regions[r], "at": {"region": r}}
	if not at.has("location"):
		return out
	var locations = locations_of(doc, r)
	var l = _index(at.get("location", -1))
	if not _in_range(l, locations.size()) or typeof(locations[l]) != TYPE_DICTIONARY:
		return {}
	out["location"] = locations[l]
	out["at"]["location"] = l
	if not at.has("space"):
		return out
	var spaces = spaces_of(doc, r, l)
	var s = _index(at.get("space", -1))
	if not _in_range(s, spaces.size()) or typeof(spaces[s]) != TYPE_DICTIONARY:
		return {}
	out["space"] = spaces[s]
	out["at"]["space"] = s
	return out


# The first space flagged start, or {} when the module flags none.
func _start_space(doc: Dictionary) -> Dictionary:
	for placed in _placed(doc):
		if placed["space"].get("start", false) == true:
			return placed
	return {}


# The space id of a place, for the messages that name one.
func _id_of(space: Dictionary) -> String:
	return str(space.get("id", ""))


#FUNCTION: A space renamed
#Params: the document, the resolved space, and its new id
#Returns: {ok, errors}, and every option and every journey that named it renamed
#	with it
#Notes: The id is what a choice writes and what a ChangeLocation lands on, so a
#	rename is those and the space together or neither: a collision with another
#	space's id is refused before anything is written.
func _rename_space(doc: Dictionary, resolved: Dictionary, name: String) -> Dictionary:
	var old = _id_of(resolved["space"])
	if old != name and not find_space(doc, name).empty():
		return _refusal("id: '" + name + "' is already used by another space")
	resolved["space"]["id"] = name
	for placed in _placed(doc):
		var options = placed["space"].get("options")
		if typeof(options) != TYPE_ARRAY:
			continue
		for option in options:
			if typeof(option) == TYPE_DICTIONARY and str(option.get("goto", "")) == old:
				option["goto"] = name
	_rewrite_destinations(doc, DESTINATION_SPACE, old, name)
	return {"ok": true, "errors": []}


# Every ChangeLocation that names the old name of a renamed region or location,
# at the parameter that place sits at. A space states its actions in a list, so
# each element is read where it sits: one space may both land somewhere by a
# ChangeLocation and do something else beside it.
func _rewrite_destinations(doc: Dictionary, index: int, old: String, new: String) -> void:
	for placed in _placed(doc):
		var list = Actions.list_of(placed["space"])
		for a in range(list.size()):
			var element = list[a]
			if typeof(element) != TYPE_DICTIONARY:
				continue
			if str(element.get("action", "")) != "ChangeLocation":
				continue
			var params = element.get("action_params")
			if typeof(params) != TYPE_ARRAY or params.size() <= index:
				continue
			if str(params[index]) == old:
				params[index] = new


# Every ChangeLocation that landed on a space where it stood, re-pointed at the
# place it stands in now.
#Params: the document, the space's id, the region and location names it stood in
#	as [region, location], and the pair it stands in now
#Returns: nothing
#Notes: A landing is a reference of the same kind a rename sweeps, with two more
#	names in it: the game finds the region, then the location under it, then the
#	space inside that location, so a space that changes location makes two of the
#	three parameters wrong and nothing says so - the names all still resolve. Only
#	a landing that named the space where it stood is re-pointed: one that named it
#	somewhere else was a journey the module could not make already, and a move is
#	not the place to quietly repair it.
func _repoint_landings(doc: Dictionary, id: String, stood: Array, stands: Array) -> void:
	for placed in _placed(doc):
		for element in Actions.list_of(placed["space"]):
			if typeof(element) != TYPE_DICTIONARY:
				continue
			if str(element.get("action", "")) != "ChangeLocation":
				continue
			var params = element.get("action_params")
			if typeof(params) != TYPE_ARRAY or params.size() <= DESTINATION_SPACE:
				continue
			if str(params[DESTINATION_SPACE]) != id:
				continue
			if str(params[DESTINATION_REGION]) != stood[0] \
					or str(params[DESTINATION_LOCATION]) != stood[1]:
				continue
			params[DESTINATION_REGION] = stands[0]
			params[DESTINATION_LOCATION] = stands[1]


# Whether another place at the same level already holds this name: regions in the
# document, or locations under the same region, matched without case the way the
# engine matches a ChangeLocation's parameters. The place being renamed is not a
# duplicate of itself, which is what its own index in `at_location` (a location)
# or `region_index` (a region) is for: -1 names a place that is being made.
func _name_held(doc: Dictionary, region_index: int, at_location: int, name: String) -> bool:
	var wanted = name.to_lower()
	if at_location >= 0:
		var locations = locations_of(doc, region_index)
		for l in range(locations.size()):
			if l != at_location and typeof(locations[l]) == TYPE_DICTIONARY \
					and str(locations[l].get("name", "")).to_lower() == wanted:
				return true
		return false
	var regions = regions_of(doc)
	for i in range(regions.size()):
		if i != region_index and typeof(regions[i]) == TYPE_DICTIONARY \
				and str(regions[i].get("name", "")).to_lower() == wanted:
			return true
	return false


# Flag or unflag a space as the one the module starts in: one at a time, and an
# unflagged space carries no key rather than a false.
func _set_start(doc: Dictionary, space: Dictionary, start: bool) -> void:
	if start:
		for placed in _placed(doc):
			if placed["space"] != space:
				placed["space"].erase("start")
		space["start"] = true
	else:
		space.erase("start")


# What a check of one settable field says about the value it was given. The shape
# is what is checked here: whether an action's own rule is satisfied is asked of
# the space as a whole, where the module is read and where a save is written
# (_space_errors), in the game's own words.
func _field_errors(field: String, value) -> Array:
	if field == "text":
		return [] if typeof(value) == TYPE_STRING else ["text: not a string"]
	if field == "actions":
		if typeof(value) != TYPE_ARRAY:
			return ["actions: not an array"]
		var errors = []
		for a in range(value.size()):
			var element = value[a]
			if typeof(element) != TYPE_DICTIONARY:
				errors.append("actions[%d]: not an object" % a)
				continue
			if typeof(element.get("action")) != TYPE_STRING or element["action"] == "":
				errors.append("actions[%d].action: missing or not a non-empty string" % a)
			var params = element.get("action_params", [])
			if typeof(params) != TYPE_ARRAY:
				errors.append("actions[%d].action_params: not an array" % a)
			else:
				for i in range(params.size()):
					if typeof(params[i]) != TYPE_STRING:
						errors.append("actions[%d].action_params[%d]: not a string" % [a, i])
			# A condition is checked here as well as where the module is read: the
			#	form hands the whole list over at once, so a malformed one would
			#	otherwise reach the document and be refused only on the next read.
			if element.has("requires"):
				errors.append_array(_requires_errors(element["requires"],
					"actions[%d].requires" % a))
		return errors
	if field == "start":
		return [] if typeof(value) == TYPE_BOOL else ["start: not a bool"]
	return []


# Everything the place `at` names takes with it: the ids, region names and
# location names that a reference from elsewhere would be left dangling by.
func _contents_of(doc: Dictionary, resolved: Dictionary) -> Dictionary:
	var gone = {"ids": [], "regions": [], "locations": []}
	var r = resolved["at"]["region"]
	if resolved.has("space"):
		gone["ids"].append(_id_of(resolved["space"]))
		return gone
	var locations = locations_of(doc, r)
	if resolved.has("location"):
		gone["locations"].append(str(resolved["location"].get("name", "")))
		for space in spaces_of(doc, r, resolved["at"]["location"]):
			if typeof(space) == TYPE_DICTIONARY:
				gone["ids"].append(_id_of(space))
		return gone
	gone["regions"].append(str(resolved["region"].get("name", "")))
	for l in range(locations.size()):
		if typeof(locations[l]) != TYPE_DICTIONARY:
			continue
		gone["locations"].append(str(locations[l].get("name", "")))
		for space in spaces_of(doc, r, l):
			if typeof(space) == TYPE_DICTIONARY:
				gone["ids"].append(_id_of(space))
	return gone


#FUNCTION: What would be left pointing at a place that is going
#Params: the document, the resolved place, and what goes with it
#Returns: the refusals, or an empty array when nothing outside points in
#Notes: Only what is outside is asked about: a choice inside a location that is
#	being removed goes with it, and so does a ChangeLocation from inside the same
#	region. The start flag counts as a reference too - a module that begins
#	nowhere does not load.
func _references_to(doc: Dictionary, resolved: Dictionary, gone: Dictionary) -> Array:
	var errors = []
	for placed in _placed(doc):
		var path = _path_of(placed["at"])
		if _within(placed["at"], resolved["at"]):
			if placed["space"].get("start", false) == true:
				errors.append(path + ".start: the module starts in this space")
			continue
		var space = placed["space"]
		var options = space.get("options")
		if typeof(options) == TYPE_ARRAY:
			for o in range(options.size()):
				if typeof(options[o]) != TYPE_DICTIONARY:
					continue
				var goto = str(options[o].get("goto", ""))
				if gone["ids"].has(goto):
					errors.append("%s.options[%d].goto: '%s' is being removed" % [path, o, goto])
		var list = Actions.list_of(space)
		for a in range(list.size()):
			var element = list[a]
			if typeof(element) != TYPE_DICTIONARY:
				continue
			if str(element.get("action", "")) == "ChangeLocation":
				errors.append_array(_references_in_destination(element, _action_path(space, path, a), gone))
	return errors


# The three names a ChangeLocation writes, each against what is going.
func _references_in_destination(element: Dictionary, path: String, gone: Dictionary) -> Array:
	var params = element.get("action_params")
	if typeof(params) != TYPE_ARRAY:
		return []
	var errors = []
	var named = [
		{"at": DESTINATION_REGION, "kind": "regions", "says": "region"},
		{"at": DESTINATION_LOCATION, "kind": "locations", "says": "location"},
		{"at": DESTINATION_SPACE, "kind": "ids", "says": "space"},
	]
	for name in named:
		var index = name["at"]
		if params.size() > index and gone[name["kind"]].has(str(params[index])):
			errors.append("%s.action_params: names the %s '%s', which is being removed"
				% [path, name["says"], str(params[index])])
	return errors


# Whether an address is the place another address names, or inside it.
func _within(at: Dictionary, container: Dictionary) -> bool:
	if _index(at.get("region", -1)) != _index(container.get("region", -2)):
		return false
	if not container.has("location"):
		return true
	if _index(at.get("location", -1)) != _index(container["location"]):
		return false
	if not container.has("space"):
		return true
	return _index(at.get("space", -1)) == _index(container["space"])


# The document path of an address, as the messages spell it.
func _path_of(at: Dictionary) -> String:
	var path = "regions[%d]" % _index(at.get("region", 0))
	if at.has("location"):
		path += ".locations[%d]" % _index(at["location"])
	if at.has("space"):
		path += ".spaces[%d]" % _index(at["space"])
	return path


# Whether a parameter names a die the game can roll: a face count it knows, or a
# die in the notation a character sheet uses - "D6", "1D6", "1D6+2".
func _names_a_die(value: String) -> bool:
	var text = value.strip_edges().to_upper()
	if text.is_valid_integer():
		return int(text) in DIE_FACES
	if _die_notation == null:
		_die_notation = RegEx.new()
		_die_notation.compile(DIE_NOTATION)
	if _die_notation.search(text) == null:
		return false
	var faces = _leading_digits(text.split("D")[1])
	return faces.is_valid_integer() and int(faces) in DIE_FACES


# The digits a string begins with, or "" when it begins with something else.
func _leading_digits(text: String) -> String:
	for i in range(text.length()):
		if not text.substr(i, 1).is_valid_integer():
			return text.substr(0, i)
	return text


# An index from whatever an address was written with, or -1 for anything that is
# not one: an absent level, a string, a null.
func _index(value) -> int:
	if typeof(value) == TYPE_INT:
		return value
	if typeof(value) == TYPE_REAL:
		return int(value)
	return -1


func _in_range(index: int, size: int) -> bool:
	return index >= 0 and index < size


func _refusal(message: String) -> Dictionary:
	return {"ok": false, "errors": [message]}
