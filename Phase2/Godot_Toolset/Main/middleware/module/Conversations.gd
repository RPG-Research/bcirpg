#CONVERSATIONS:
#	The conversations a module document holds, found by the ids of the spaces
#	their entries are. The schema has no conversation record: a dialogue is a group
#	of spaces in the location where it happens, and the group is named by a
#	convention - the branch the converter gives it, then `_e` and the entry's
#	number, so `Prospero's_abode__p1_b12_final_ft_e00` is the first entry of
#	`p1_b12_final_ft` in that location, and an entry of a dialogue nothing carries
#	is `unplaced__p1d10seb_dialog1_e00` in the synthetic location the converter
#	keeps for them. The branch is the text before the last `__` in the id and the
#	resref is what follows it, up to the `_eNN` suffix: a converter branch is
#	`<location-slug>__<resref>`, and an unplaced conversation's is
#	`unplaced__<resref>`.
#	A creature definition and an occupant placement carry a conversation by that
#	resref, so the two halves of the module have to be read together. This is the
#	one reader of the convention, the way the game reads a conversation through the
#	choice that offers it: the picker each field is chosen with, the check that a
#	chosen name is one the document holds, and the door that opens the conversation
#	in its own window all come here rather than each spelling the ids out.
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
		var resref = resref_of(placed["id"])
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
		if resref_of(placed["id"]) == resref:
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
		if resref_of(placed["id"]) == resref:
			return {"region": placed["region"], "location": placed["location"],
				"space": placed["space"]}
	return {}


#FUNCTION: The conversation a space id names
#Params: a space id
#Returns: the resref whose entry the id is, or "" for a space that is no entry
#Notes: The resref is the text between the last `__` and the `_eNN` suffix that
#	ends the id. A space id not ending in an entry number names no conversation: an
#	ordinary space, however its id is spelled, is not an entry.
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


# Every space the document holds, with the address it sits at and the id it is
# named by, in document order. A record that is not an object is passed over
# rather than drawn as a space of nothing.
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
					"id": str(spaces[s].get("id", ""))})
	return out
