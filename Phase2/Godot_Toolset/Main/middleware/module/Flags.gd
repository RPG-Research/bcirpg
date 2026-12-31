#FLAGS:
#	The flags side of a module document (JSON), read: the `flags` section's
#	flag_definitions, one record for each flag whose state is somebody's
#	(Documentation/ModuleSchemas.md §3). A record is `{name, of?}` - the name a
#	SetFlag action gives a number and a condition asks about, and whose state the
#	flag is, spelled `<kind>:<name>`:
#	  - `character`, the play-through's own - the character the save keeps a
#	    character_state for;
#	  - `occupant:<tag>`, a person the module places, by the tag the placement is
#	    looked up under;
#	  - `space:<id>`, a place, by the space's id;
#	  - `world`, a fact nobody owns.
#	An absent `of` says `world`, and so does a flag the section does not name at
#	all. That is what every flag meant before the section existed, so a document
#	that declares nothing is read exactly as it was, and a name has to be declared
#	before it can be set only if it is somebody's.
#	The four kinds are stated here once, so the reader, the document's rules and
#	the editor's picker cannot come to disagree about what a subject may be. The
#	words a row says and the spelling a record writes are here too, so a list and
#	a dialog name a subject the same way.

extends Reference

const SECTION := "flags"
const KINDS := ["character", "occupant", "space", "world"]


#FUNCTION: The section's declarations
#Params: the document
#Returns: the flag_definitions array, by reference since the windows edit what
#	they are given, or an empty one where the document has none
#Notes: Tolerant the way every reader here is: a section or a list that is not
#	what it should be is passed over, and whether it is a fault is the
#	document's own errors() business.
static func declarations_of(doc: Dictionary) -> Array:
	if typeof(doc) != TYPE_DICTIONARY:
		return []
	var section = doc.get(SECTION)
	if typeof(section) != TYPE_DICTIONARY:
		return []
	var declarations = section.get("flag_definitions")
	return declarations if typeof(declarations) == TYPE_ARRAY else []


#FUNCTION: One declaration
#Params: the document and the flag's name
#Returns: the record the section states for the name, or {} where it states none
static func declaration(doc: Dictionary, name: String) -> Dictionary:
	for declaration in declarations_of(doc):
		if typeof(declaration) == TYPE_DICTIONARY \
				and str(declaration.get("name", "")) == name:
			return declaration
	return {}


#FUNCTION: Every name the section declares, in document order
static func names(doc: Dictionary) -> Array:
	var names = []
	for declaration in declarations_of(doc):
		if typeof(declaration) == TYPE_DICTIONARY:
			var name = str(declaration.get("name", ""))
			if name != "":
				names.append(name)
	return names


#FUNCTION: Whether the section names a flag
static func holds(doc: Dictionary, name: String) -> bool:
	return not declaration(doc, name).empty()


#FUNCTION: Whose state a flag is
#Params: the document and the flag's name
#Returns: the subject's spelling, or "" where nobody owns it
#Notes: "" is the one answer the three ways of saying the world's own share: a
#	flag the section does not name, a record whose `of` is absent, and a record
#	that spells it `world`. A spelling the reader does not know is answered as
#	written rather than as the world - a document that is wrong should read as
#	wrong, not as what it was probably meant to say.
static func subject_of(doc: Dictionary, name: String) -> String:
	var held = declaration(doc, name)
	if held.empty():
		return ""
	var spelling = held.get("of")
	if typeof(spelling) != TYPE_STRING:
		return ""
	if spelling == "" or spelling == "world":
		return ""
	return spelling


#FUNCTION: The kind a subject's spelling names
#Params: a spelling, as a record's `of` states it
#Returns: `character`, `occupant`, `space`, `world`, or "" for a spelling that
#	names no kind
#Notes: An absent `of` reads as the world. The kind is the word before the colon
#	and must be written exactly so: the document's spelling is what the game and
#	the save read, and a near miss is a fault to be told about rather than a
#	spelling to guess at.
static func kind_of(spelling) -> String:
	if typeof(spelling) != TYPE_STRING:
		return ""
	if spelling == "" or spelling == "world":
		return "world"
	if spelling == "character":
		return "character"
	if spelling.begins_with("occupant:"):
		return "occupant"
	if spelling.begins_with("space:"):
		return "space"
	return ""


#FUNCTION: The name a subject's spelling carries
#Params: a spelling
#Returns: the tag after `occupant:` or the id after `space:`; "" for the
#	character and the world, which carry none
static func holder_of(spelling) -> String:
	var kind = kind_of(spelling)
	if kind != "occupant" and kind != "space":
		return ""
	return spelling.substr(spelling.find(":") + 1)


#FUNCTION: A subject, spelled
#Params: the kind and the name it carries
#Returns: the spelling a record's `of` states, or "" for a kind the four do not
#	name
#Notes: `world` is spelled as well as absent, since a caller reading a record's
#	`of` back must be able to write it the way it was read; the editor writes
#	absence for the world, which is what a record means when it says nothing.
static func spelled(kind: String, holder := "") -> String:
	if kind == "character" or kind == "world":
		return kind
	if kind == "occupant" or kind == "space":
		return kind + ":" + holder.strip_edges()
	return ""


#FUNCTION: A subject in words
#Params: a spelling, as subject_of answers one
#Returns: what a row or a dialog says the subject is
static func words_of(spelling: String) -> String:
	if spelling == "" or spelling == "world":
		return "the world"
	if spelling == "character":
		return "the character"
	if spelling.begins_with("occupant:"):
		return "the person " + holder_of(spelling)
	if spelling.begins_with("space:"):
		return "the place " + holder_of(spelling)
	return "(" + spelling + ")"
