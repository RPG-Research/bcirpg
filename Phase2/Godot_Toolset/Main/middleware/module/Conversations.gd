#CONVERSATIONS:
#	The conversations a module document holds (Documentation/ModuleSchemas.md
#	§3): a `conversations` section beside `items` and `creatures`, one definition
#	per dialogue. A definition is `{id, entries}`, its id the dialogue's resref; an
#	entry is `{id, text, options}` with an `actions` list where the line does
#	anything - a line stating none saying its words and nothing else, which is
#	what the game reads as ShowText; its id is the conversation's own, `eNN`,
#	unique among that conversation's entries, and what reading it does is the same
#	ordered list of actions a space states (ModuleActions.list_of); an entry's
#	option is `{label, goto?, requires?}`, its `goto` naming another
#	entry of the same conversation or a space of the module - a reply that names a
#	space ends the talk and the play travels there - and its absence ending the
#	talk. A space offers
#	a conversation with an option's `conversation` (a definition's id) and an
#	optional `entry` naming which entry it opens on.
#	This is the one reader of the section: the module tree draws it, the pickers
#	offer it, the section's editor checks a name against it, and both validators -
#	the game's and RegionsDocument's - ask it what the document holds. The game
#	expands a definition into the spaces the engine plays when it loads the module
#	(gamePlay/ModuleDocument.gd), which is why nothing here knows about spaces -
#	except the one name it builds for them (entry_space_name).
#	Read only. The document is the caller's, and nothing here writes to it.

extends Reference


#FUNCTION: The name the game gives one entry of a talk
#Params: the conversation's resref and the entry's own id
#Returns: the name of the space the entry is played as - `boat_talk_e00`
#Notes: An entry's stored id is the conversation's own and carries no part of it,
#	so the game builds the name of the space it plays the entry as out of the two
#	(the game's own copy of this rule is gamePlay/ModuleDocument.entry_space_name,
#	which also qualifies it where a room holds a second copy of the talk). The
#	toolset needs the same name to keep it off a space's id and to say what an
#	entry will be called; the copy is deliberate, the two projects being separate
#	(the class note above says the same of the game's validators).
static func entry_space_name(resref: String, id: String) -> String:
	return resref + "_" + id


#FUNCTION: The conversation definitions a document holds
#Params: the document
#Returns: its `conversation_definitions` array, by reference, or an empty array
#	when the document holds no conversations
#Notes: By reference because a reader may show the records as they are, the way
#	RegionsDocument.regions_of hands the regions over. The walk is tolerant: a
#	document may be hand-edited, and a level that is not what it should be is
#	stepped over here and refused by the validator.
static func definitions_of(doc: Dictionary) -> Array:
	if typeof(doc) != TYPE_DICTIONARY:
		return []
	var section = doc.get("conversations")
	if typeof(section) != TYPE_DICTIONARY:
		return []
	var definitions = section.get("conversation_definitions")
	return definitions if typeof(definitions) == TYPE_ARRAY else []


#FUNCTION: The conversations the document holds
#Params: the document
#Returns: the resrefs, in document order, each once
#Notes: A definition with no id names nothing and is not listed; the validator is
#	where it is refused.
static func resrefs(doc: Dictionary) -> Array:
	var out = []
	var seen = {}
	for definition in definitions_of(doc):
		if typeof(definition) != TYPE_DICTIONARY:
			continue
		var id = str(definition.get("id", ""))
		if id == "" or seen.has(id):
			continue
		seen[id] = true
		out.append(id)
	return out


#FUNCTION: The definition a resref names
#Params: the document and the resref
#Returns: the definition dictionary, by reference, or {} when the document holds
#	no conversation of that name
static func definition(doc: Dictionary, resref: String) -> Dictionary:
	if resref == "":
		return {}
	for definition in definitions_of(doc):
		if typeof(definition) == TYPE_DICTIONARY and str(definition.get("id", "")) == resref:
			return definition
	return {}


#FUNCTION: Whether the document holds a conversation
#Params: the document and the resref a field names
#Returns: whether a definition of that name is there
static func holds(doc: Dictionary, resref: String) -> bool:
	return not definition(doc, resref).empty()


#FUNCTION: A conversation's entries
#Params: the document and the conversation's resref
#Returns: the entries array, by reference, or [] when the document holds none
static func entries(doc: Dictionary, resref: String) -> Array:
	var found = definition(doc, resref)
	if found.empty():
		return []
	var entries = found.get("entries")
	return entries if typeof(entries) == TYPE_ARRAY else []


#FUNCTION: The ids of a conversation's entries
#Params: the document and the conversation's resref
#Returns: the entry ids, in document order
static func entry_ids(doc: Dictionary, resref: String) -> Array:
	var out = []
	for entry in entries(doc, resref):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var id = str(entry.get("id", ""))
		if id != "":
			out.append(id)
	return out


#FUNCTION: One entry of a conversation
#Params: the document, the conversation's resref and the entry's id
#Returns: the entry dictionary, by reference, or {} when it is not there
static func entry(doc: Dictionary, resref: String, id: String) -> Dictionary:
	for entry in entries(doc, resref):
		if typeof(entry) == TYPE_DICTIONARY and str(entry.get("id", "")) == id:
			return entry
	return {}


#FUNCTION: Where a conversation opens by default
#Params: the document and the conversation's resref
#Returns: its first entry, by reference, or {} when the conversation holds none
#Notes: A space option that offers a conversation without naming an `entry` opens
#	this one, which is what the game's loader resolves the choice to.
static func first_entry(doc: Dictionary, resref: String) -> Dictionary:
	for entry in entries(doc, resref):
		if typeof(entry) == TYPE_DICTIONARY:
			return entry
	return {}


#FUNCTION: What an entry is called in a list
#Params: the entry, and the longest line to show
#Returns: the first line of its text, shortened, or its id where it says nothing
#Notes: The words are what tells two entries apart, not their ids, so a list of
#	entries reads as the lines the player will hear. A line longer than the room
#	is cut with an ellipsis rather than wrapped, since a list row has one line.
static func opening_line(entry: Dictionary, longest := 60) -> String:
	var id = str(entry.get("id", ""))
	var text = str(entry.get("text", "")).strip_edges()
	if text == "":
		return id if id != "" else "(no words)"
	var cut = text.find("\n")
	if cut >= 0:
		text = text.substr(0, cut).strip_edges()
	if text.length() <= longest:
		return text
	return text.substr(0, longest - 1) + "…"
