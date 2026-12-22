#MODULE TEXT:
#	Turning the text a module supplies into the text a player reads.
#	A module's line may name the character hearing it with a token from the
#	format it was written in: the NWN dialogues behind a converted module say
#	<FullName>, <FirstName>, <LastName> and <class>, and the original filled
#	those in when it built the line. A converted module carries them through as
#	written, so they are filled here - for any module that has them, not only a
#	converted one.
#	The character has one free-text display name (CharacterSchema.md) and a
#	profession, so a token asking for part of a name is given the whole name
#	when there is no part to take, and a token naming something the character
#	does not have is left exactly as it was written rather than quietly
#	emptied: a gap in the module is better seen in the line than read as a
#	blank, and the author can put words to it.
#	A token this game has never heard of is left as written too, so a module
#	from another format keeps its text instead of losing it to a name sweep.
#	Who stands in a space is the other half of the same work: a module records
#	the people it placed rather than writing them into its prose, so the lines
#	about them are built from those records when the space is shown.
#	What a thing says when it is looked at is that work again, one question on: a
#	module writes a description for a thing it means a player to be able to look
#	at, and which of the things in a space carry one is what decides whether the
#	space offers to look at them at all (examinable, ScriptsAndState.md §4 q9).
#	Nothing here touches the scene tree, the autoloads or a window, so the
#	filling can be exercised by a headless MainLoop (test_scripts/).

extends Reference

# The line a composed space's text ends with when there is a way on, written by
# the converter (`Phase2/Tools/nwn_to_module.py`). The people in a space are
# named before it, which is where the module's own text used to name them.
const WAYS_ON := "Ways on: "


#FUNCTION: Fill in the tokens a module names the character with
#Params: text - a line or an option label, as the module wrote it
#	character - who is being spoken to, a playerCharacterTemplate
#Returns: the same text with each token this game knows replaced
#Notes: Matching is case-insensitive, as the original's is. A "<" with no ">"
#	after it is left alone rather than treated as a token to the end of the
#	line, since that text may simply be a line of dialogue about an angle
#	bracket.
static func fill(text: String, character) -> String:
	if character == null or text.find("<") < 0:
		return text
	var values = _values(character)
	var out = ""
	var at = 0
	while at < text.length():
		var open_at = text.find("<", at)
		if open_at < 0:
			break
		var close_at = text.find(">", open_at + 1)
		if close_at < 0:
			break
		out += text.substr(at, open_at - at)
		var key = text.substr(open_at + 1, close_at - open_at - 1).to_lower()
		if values.has(key):
			out += values[key]
		else:
			out += text.substr(open_at, close_at - open_at + 1)
		at = close_at + 1
	return out + text.substr(at)


#FUNCTION: A space's text, with who and what is here built from the records
#Params: text - the space's prose, as the module wrote it
#	occupants - the records the space states, or null where it states none
#	provisions - the things it states, in the same way
#	creatures - {creature id: definition}, as ModuleDocument gives them
#	items - {item id: definition}, the same way
#Returns: the prose, with the lines about the people and the things in it put
#	where the module that wrote the prose put them: before the line saying where
#	the ways on lead, or at the end where there is no such line
#Notes: A module records who and what it placed in a space rather than writing
#	it out, so the words are built here, when the space is shown, and a name
#	stays true after something has moved (ScriptsAndState.md, pieces 2 and 5). A
#	space that states neither says exactly what its own text says: a hand-written
#	module's prose is left alone.
static func space_text(text: String, occupants, provisions, creatures, items) -> String:
	var lines = here_lines(occupants, creatures)
	lines += what_lines(provisions, items)
	if lines.empty():
		return text
	var said = PoolStringArray(lines).join("\n")
	var last = text.rfind("\n")
	if last >= 0 and text.substr(last + 1).begins_with(WAYS_ON):
		return text.substr(0, last + 1) + said + "\n" + text.substr(last + 1)
	return text + "\n" + said


#FUNCTION: What is here, as a space's own records say
#Params: provisions - the things the space states, or anything where it states
#	none
#	items - {item id: definition}
#Returns: the lines a space says about the things in it, or [] where it says
#	nothing about them
#Notes: One line, because a thing is not a person: each thing the space holds is
#	named by its definition, and a thing the module has no name for is shown by
#	its id rather than left out, so a room is never bare of something a player
#	could be shown (ScriptsAndState.md §4 q4). The converter names most of the
#	source's nameless things on the way in, so what lands here is what nobody
#	could read. What a container holds is the container's business and is not
#	read out with it.
static func what_lines(provisions, items) -> Array:
	if typeof(provisions) != TYPE_ARRAY:
		return []
	var held = []
	for thing in provisions:
		if typeof(thing) != TYPE_DICTIONARY:
			continue
		var shown = thing_name(thing, items)
		if shown != "":
			held.append(shown)
	if held.empty():
		return []
	return ["You can see: %s." % _and_list(held)]


#FUNCTION: What in a space can be looked at more closely
#Params: provisions - the things the space states, or anything where it states
#	none
#	items - {item id: definition}
#Returns: one {id, name, description} per thing the module wrote about, in the
#	order the space states them, or [] where the module wrote about none
#Notes: A thing earns an option of its own only when the module wrote words
#	about it that the room's own text does not say. What a space holds is read
#	out as one line - "You can see: a chest" - and for a thing with nothing
#	behind it that line is the whole of it, so the object stays prose and no
#	more; the words are the definition's own description, which is the field a
#	module writes for a thing a player is meant to be able to look at
#	(ItemSchemas.md §4: the wireframe's Base Desc, and the original's radial
#	menu before it, whose Examine read out the area manual's Description).
#	Two things placed from one definition are offered once, because the words
#	are the definition's and would be the same words twice: the three chests a
#	converted area named alike are one option here, which is the half of
#	ScriptsAndState.md §4 q10 that is still open - what tells two alike things
#	apart.
#	A container's contents are the container's business, here as in the line
#	about what is here: only what the space itself states is offered, so looking
#	at a chest is not also looking at what is inside it.
static func examinable(provisions, items) -> Array:
	if typeof(provisions) != TYPE_ARRAY:
		return []
	var offered = []
	var seen = {}
	for thing in provisions:
		if typeof(thing) != TYPE_DICTIONARY:
			continue
		var id = str(thing.get("id", "")).strip_edges()
		if id == "" or seen.has(id):
			continue
		var words = examine_text(id, items)
		if words == "":
			continue
		seen[id] = true
		offered.append({"id": id, "name": thing_name(thing, items), "description": words})
	return offered


#FUNCTION: What a thing says when it is looked at
#Params: item_id - the id of the definition the thing was placed from
#	items - {item id: definition}
#Returns: the words the module wrote about it, or "" where it wrote none
#Notes: The definition's own description, with nothing composed around it: the
#	option that reached the screen already named the thing, so no name is put to
#	it again, and a module whose prose is meant to read as an answer - "You
#	examine the chest and notice that it is locked with a golden lock that looks
#	like a heart." - writes it that way. That the words are the module's own is
#	the rule everywhere else a module supplies them, and the reason this screen
#	has no frame of the game's composing.
#	The genre overrides a description may carry beside its default are the
#	toolset's, as they are for a name: the default is what this game reads.
static func examine_text(item_id: String, items) -> String:
	if typeof(items) != TYPE_DICTIONARY or not items.has(item_id):
		return ""
	var definition = items[item_id]
	if typeof(definition) != TYPE_DICTIONARY:
		return ""
	var described = definition.get("description")
	if typeof(described) != TYPE_DICTIONARY:
		return ""
	return str(described.get("default", "")).strip_edges()


#FUNCTION: What a player is shown for a thing
#Params: thing - one provision the space states
#	items - {item id: definition}
#Returns: what the module calls it, or the id of the definition it was placed
#	from where the module has no name for it
#Notes: Public because the option offering to look at a thing names it the same
#	way the line about what is here does: one naming, two places that reach for
#	it.
static func thing_name(thing: Dictionary, items) -> String:
	var id = str(thing.get("id", "")).strip_edges()
	if typeof(items) == TYPE_DICTIONARY and items.has(id):
		var definition = items[id]
		if typeof(definition) == TYPE_DICTIONARY:
			var named = definition.get("name")
			if typeof(named) == TYPE_DICTIONARY:
				var shown = str(named.get("default", "")).strip_edges()
				if shown != "":
					return shown
	return id


#FUNCTION: Who is here, as a space's own records say
#Params: occupants - the records the space states, or null where it states none
#	definitions - {creature id: definition}
#Returns: the lines a space says about the people in it, or [] where it says
#	nothing about them
#Notes: One line names the people who can be talked to, and a second names
#	those standing there with nothing to say - apart from the first, so a name
#	is not read twice and it is clear who is a door and who is not. Somebody
#	the module never named is still somebody standing there, so a space holding
#	only such a person says something is here rather than reading out a machine
#	key; and a space holding only named people with nothing to say has the
#	second line to name them with, so it says nothing else - "nobody is here"
#	would be contradicted by the line under it, and "something is here" would
#	say what the name already says. A person is shown as the placement named
#	them, and as their definition names them where the area gave no name of its
#	own. The line about the silent ones is a sentence of the composer's own, so
#	it is begun with a capital, which is what a name of a kind needs and what a
#	person's own name already has.
static func here_lines(occupants, definitions) -> Array:
	if typeof(occupants) != TYPE_ARRAY:
		return []
	var speakable = []
	var silent = []
	var unnamed = 0
	for person in occupants:
		if typeof(person) != TYPE_DICTIONARY:
			continue
		var shown = _person_name(person, definitions)
		if shown == "":
			unnamed += 1
		elif _person_conversation(person, definitions) != "":
			speakable.append(shown)
		else:
			silent.append(shown)
	var lines = []
	if not speakable.empty():
		lines.append("Here: %s." % _and_list(speakable))
	elif unnamed > 0:
		lines.append("Something is here.")
	elif silent.empty():
		lines.append("Nobody is here.")
	if not silent.empty():
		lines.append(_sentence("%s %s here, and %s nothing to say."
			% [_and_list(silent), "are" if silent.size() > 1 else "is",
				"have" if silent.size() > 1 else "has"]))
	return lines


# A line the composer writes as a sentence, begun with a capital: this one starts
# with the name, and the name of a kind is lower case - "a seagull is here" is
# not how a sentence starts - while a person's own name already is ("King Alonso
# is here") and is left exactly as it stands.
static func _sentence(text: String) -> String:
	if text.empty():
		return text
	return text.substr(0, 1).to_upper() + text.substr(1)


# What a player is shown for a person: what the area typed over the blueprint,
# and the definition's words where the area typed none.
static func _person_name(person: Dictionary, definitions) -> String:
	if person.has("name"):
		return str(person["name"]).strip_edges()
	var definition = _definition(person, definitions)
	if definition == null:
		return ""
	#Read a step at a time rather than "x or {}": in Godot 3.5 that expression
	#is a bool, not the first of the two that is not empty.
	var named = definition.get("name")
	if typeof(named) != TYPE_DICTIONARY:
		return ""
	return str(named.get("default", "")).strip_edges()


# The dialogue a person carries, the placement's or the blueprint's: a person
# the module puts in a space by their blueprint carries no words of their own,
# so the definition is the only word on whether they can be spoken to.
static func _person_conversation(person: Dictionary, definitions) -> String:
	if person.has("conversation"):
		return str(person["conversation"]).strip_edges()
	var definition = _definition(person, definitions)
	if definition != null:
		return str(definition.get("conversation", "")).strip_edges()
	return ""


# The definition a person was placed from, or null where the game has none.
static func _definition(person: Dictionary, definitions):
	if typeof(definitions) != TYPE_DICTIONARY:
		return null
	var id = str(person.get("creature", ""))
	if id == "" or not definitions.has(id):
		return null
	var definition = definitions[id]
	return definition if typeof(definition) == TYPE_DICTIONARY else null


# Words joined the way a person lists them: "a", "a and b", "a, b and c" - the
# same list the converter writes its prose with, so a converted module's own
# words and these read alike.
static func _and_list(words: Array) -> String:
	var kept = []
	for word in words:
		if str(word) != "":
			kept.append(str(word))
	if kept.empty():
		return ""
	if kept.size() == 1:
		return kept[0]
	#Every name but the last, which follows the "and". Gathered a word at a time
	#rather than with Array.slice, whose end index is inclusive in Godot 3.5 and
	#exclusive in Godot 4, so the same call would say a name twice.
	var head = ""
	for i in range(kept.size() - 1):
		head += (", " if i > 0 else "") + kept[i]
	return head + " and " + kept[kept.size() - 1]


#FUNCTION: What each token stands for, for this character
#Params: character - a playerCharacterTemplate
#Returns: {token in lower case: what it says}, holding only what the character
#	actually has: an absent name or profession leaves its token out, and the
#	caller leaves that token as written
#Notes: The name is split on spaces for the two name parts. A name of one word
#	is its own surname, so "Ariel" answers to <FirstName> and <LastName> alike
#	rather than one of them coming out empty. A profession of "NA" is the
#	template's own way of saying it has none, and counts as absent.
static func _values(character) -> Dictionary:
	var values = {}
	var whole = str(character.name).strip_edges()
	if whole != "":
		#split() hands back a PoolStringArray, which has nothing to cut the
		#surname off with, so the tail is gathered a word at a time.
		var words = whole.split(" ", false)
		var surname = ""
		for i in range(1, words.size()):
			surname += (" " if surname != "" else "") + words[i]
		values["fullname"] = whole
		values["firstname"] = words[0]
		#A name of one word is its own surname, rather than leaving the reader
		#with nothing where the original expected a family name.
		values["lastname"] = surname if surname != "" else whole
	var profession = str(character.profession).strip_edges()
	if profession != "" and profession != "NA":
		values["class"] = profession
	return values
