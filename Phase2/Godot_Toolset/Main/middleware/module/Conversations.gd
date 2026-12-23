#CONVERSATIONS:
#	The conversations a module document holds, found by the spaces' own
#	`conversation` field. The schema still has no conversation record: a dialogue
#	is a group of spaces in the location where it happens, and each entry names
#	the resref of the dialogue it belongs to, so every entry of `p1_b12_final_ft`
#	in Prospero's abode says so, and an entry of a dialogue nothing carries is in
#	the synthetic location the converter keeps for them. The field is what a
#	reader trusts, because a resref may hold anything in it - the field carries
#	the name as data, where a space's id cannot be counted on to spell it.
#	A file written before the field is still read: there the dialogue is found by
#	the id convention instead - the branch the converter gives it, then `_e` and
#	the entry's number, so `Prospero's_abode__p1_b12_final_ft_e00` is the first
#	entry of `p1_b12_final_ft` in that location. The branch is the text before the
#	last `__` in the id and the resref is what follows it, up to the `_eNN`
#	suffix: a converter branch is `<location-slug>__<resref>`, and an unplaced
#	conversation's is `unplaced__<resref>`.
#	A creature definition and an occupant placement carry a conversation by the
#	same resref, so the two halves of the module have to be read together. This is
#	the one reader of it, the way the game reads a conversation through the choice
#	that offers it: the picker each field is chosen with, the check that a chosen
#	name is one the document holds, and the door that opens the conversation in
#	its own window all come here rather than each spelling the ids out.
#	Read only. The document is the caller's, and nothing here writes to it.

extends Reference


#FUNCTION: The conversations the document holds
#Params: the document
#Returns: the resrefs, in document order, each once
#Notes: A dialogue the converter wrote twice - once per area a person carrying it
#	stands in - is one conversation here, and the first of its groups is the one
#	first_space answers.
static func resrefs(doc: Dictionary) -> Array:
	var out = []
	var seen = {}
	for placed in _spaces(doc):
		var resref = str(placed["conversation"])
		if resref == "" or seen.has(resref):
			continue
		seen[resref] = true
		out.append(resref)
	return out


#FUNCTION: Whether the document holds a conversation
#Params: the document and the resref a field names
#Returns: whether any space is an entry of that conversation
static func holds(doc: Dictionary, resref: String) -> bool:
	return not first_space(doc, resref).empty()


#FUNCTION: The ids of a conversation's entry spaces
#Params: the document and the conversation's resref
#Returns: the space ids, in document order; empty when the document holds none
#Notes: What a conversation is made of: one space an entry, in the location it
#	happens in, with the branches an entry's choices lead on to.
static func entries(doc: Dictionary, resref: String) -> Array:
	var out = []
	for placed in _spaces(doc):
		if str(placed["conversation"]) == resref:
			out.append(str(placed["id"]))
	return out


#FUNCTION: Where a conversation starts
#Params: the document and the conversation's resref
#Returns: {region, location, space}, the address of its first entry in document
#	order, or {} when the document holds no such conversation
#Notes: What the window on a conversation opens on: a conversation is a tree of
#	spaces and its first entry is the root, so that space's own window is where its
#	choices are typed and followed.
static func first_space(doc: Dictionary, resref: String) -> Dictionary:
	if resref == "":
		return {}
	for placed in _spaces(doc):
		if str(placed["conversation"]) == resref:
			return {"region": placed["region"], "location": placed["location"],
				"space": placed["space"]}
	return {}


#FUNCTION: The conversation a space is an entry of
#Params: a space record
#Returns: the resref its `conversation` field names, or - for a file written
#	before the field - the resref its id is spelled with; "" for a space that is
#	no entry
#Notes: The field is the word: it says the dialogue whatever the id is called,
#	which is what a resref holding a double underscore needs. The id convention is
#	only the fallback, kept so a document written before the field still reads.
static func conversation_of(space: Dictionary) -> String:
	var named = str(space.get("conversation", ""))
	if named != "":
		return named
	return resref_of(str(space.get("id", "")))


#FUNCTION: The conversation a space id names
#Params: a space id
#Returns: the resref whose entry the id is, or "" for a space that is no entry
#Notes: The resref is the text between the last `__` and the `_eNN` suffix that
#	ends the id. A space id not ending in an entry number names no conversation: an
#	ordinary space, however its id is spelled, is not an entry. This is the
#	fallback conversation_of uses for a space written before the field; read a
#	space through that, not this, and this only through it.
static func resref_of(id: String) -> String:
	var end = _entry_start(id)
	if end < 0:
		return ""
	var cut = id.rfind("__", end)
	if cut < 0:
		return ""
	return id.substr(cut + 2, end - cut - 2)


# The index the `_eNN` suffix starts at, or -1 where the id ends in no entry
# number. Two digits is the converter's least, not its most: an entry past the
# ninety-ninth is `_e100` and still an entry.
static func _entry_start(id: String) -> int:
	var at = id.rfind("_e")
	if at < 0:
		return -1
	var digits = id.substr(at + 2)
	if digits == "":
		return -1
	for i in range(digits.length()):
		if "0123456789".find(digits[i]) < 0:
			return -1
	return at


# Every space the document holds, with the address it sits at, the id it is
# named by and the conversation it is an entry of ("" when it is none), in
# document order. A record that is not an object is passed over rather than
# drawn as a space of nothing.
static func _spaces(doc: Dictionary) -> Array:
	var out = []
	if typeof(doc) != TYPE_DICTIONARY:
		return out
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
				out.append({"region": r, "location": l, "space": s,
					"id": str(spaces[s].get("id", "")),
					"conversation": conversation_of(spaces[s])})
	return out
