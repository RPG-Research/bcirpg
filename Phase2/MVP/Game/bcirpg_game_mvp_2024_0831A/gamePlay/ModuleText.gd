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
#	What a thing answers when it is asked to do something is that work again, one
#	question on: a module writes a thing's replies - the description it is looked
#	at with, and a use for each other thing it can be asked to do - so which of
#	the things in a space carry any of them is what decides whether the space
#	offers the thing at all (doable, ScriptsAndState.md §5).
#	What a container holds is that work once more, and the last of it: the things
#	inside a thing are a list a player reads and acts on rather than prose, so
#	they are read when the container is opened (holds_of), and they are read with
#	the same two functions a space's own things are.
#	Nothing here touches the scene tree, the autoloads or a window, so the
#	filling can be exercised by a headless MainLoop (test_scripts/).

extends Reference

# The line a composed space's text ends with when there is a way on, written by
# the converter (`Phase2/Tools/nwn_to_module.py`). The people in a space are
# named before it, which is where the module's own text used to name them.
const WAYS_ON := "Ways on: "

# The id of the verb that reads a thing's description, as opposed to the verb of
# a use the module states. Named here rather than in Game.gd because this is
# where a thing's verbs are listed, and the game's option tokens carry the id
# this names.
const EXAMINE_VERB := "examine"

# The id of the verb that opens a container, as opposed to the verb of a use the
# module states: the game gives this one a meaning of its own - what a thing
# holds is shown when it is opened (Game.show_contents) - where every other use
# is answered with the module's words for it or with nothing. It is named here
# beside EXAMINE_VERB because this is where a thing's verbs are listed, and
# because it is the module's own word for the use: a container's `uses[]` states
# `open` (ItemSchemas.md §8, and the toolset's box of that name), so the game
# reads the id the module writes rather than teaching the format a vocabulary
# (ScriptsAndState.md §4 q9, #126).
const OPEN_VERB := "open"

# What a use's words call the thing being used, put to the thing's name where
# they are read: the format writes a use's messages with the thing's name left
# in them - "You heave the lid of your {Name} open" (ItemSchemas.md §8, "the
# text names the thing being used").
const NAME_TOKEN := "{Name}"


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
#	said - [{who, line}] for what somebody said as the play arrived, or [] where
#	nobody did (Game.said_lines)
#Returns: the prose, with the lines about the people and the things in it put
#	where the module that wrote the prose put them: before the line saying where
#	the ways on lead, or at the end where there is no such line
#Notes: A module records who and what it placed in a space rather than writing
#	it out, so the words are built here, when the space is shown, and a name
#	stays true after something has moved (ScriptsAndState.md, pieces 2 and 5). A
#	space that states neither says exactly what its own text says: a hand-written
#	module's prose is left alone.
#	What was said comes last, after what is here and what can be seen: a line
#	somebody speaks as the play walks in is the last thing to have happened, and
#	the room reads in the order it happened.
static func space_text(text: String, occupants, provisions, creatures, items,
		said = []) -> String:
	var lines = here_lines(occupants, creatures)
	lines += what_lines(provisions, items)
	lines += said_lines(said)
	if lines.empty():
		return text
	var spoken = PoolStringArray(lines).join("\n")
	var last = text.rfind("\n")
	if last >= 0 and text.substr(last + 1).begins_with(WAYS_ON):
		return text.substr(0, last + 1) + spoken + "\n" + text.substr(last + 1)
	return text + "\n" + spoken


#FUNCTION: What is here, as a space's own records say
#Params: provisions - the things the space states, or anything where it states
#	none
#	items - {item id: definition}
#	opening - the words the line is built in, with one %s for the list
#Returns: the lines a space says about the things in it, or [] where it says
#	nothing about them
#Notes: One line, because a thing is not a person: each thing the space holds is
#	named by its definition, and a thing the module has no name for is shown by
#	its id rather than left out, so a room is never bare of something a player
#	could be shown (ScriptsAndState.md §4 q4). The converter names most of the
#	source's nameless things on the way in, so what lands here is what nobody
#	could read. What a container holds is the container's business and is not
#	read out with it: it is read when the container is opened, and this is the
#	line that screen builds its own with (holds_of, Game.show_contents).
#	The opening words are the caller's, because the same list is read two ways: a
#	room says what is here and a character says what they carry, and the list of
#	names is the same construction either way (Game.CARRYING_LINE).
static func what_lines(provisions, items, opening := "You can see: %s.") -> Array:
	if typeof(provisions) != TYPE_ARRAY:
		return []
	var held = []
	for thing in provisions:
		if typeof(thing) != TYPE_DICTIONARY:
			continue
		var shown = thing_name(str(thing.get("id", "")).strip_edges(), items)
		if shown != "":
			held.append(shown)
	if held.empty():
		return []
	return [opening % _and_list(held)]


#FUNCTION: What in a space can be asked to do something
#Params: provisions - the things the space states, or anything where it states
#	none
#	items - {item id: definition}
#	extra_verbs - {definition id: [{id, label}]} for the verbs the game itself
#	puts on a thing where the holder gives them one, or {} where it gives none
#Returns: one {id, name, verbs} per thing the module wrote replies for, in the
#	order the space states them, or [] where it wrote none
#Notes: A thing earns an option of its own only when the module wrote it
#	something to answer with that the room's own text does not already say. What
#	a space holds is read out as one line - "You can see: a chest" - and for a
#	thing with nothing behind it that line is the whole of it, so the object
#	stays prose and no more. What is behind it is the definition's own replies:
#	the description a player looks at it with, and a use for each other thing it
#	can be asked to do (ItemSchemas.md §4 and §8 - the wireframe's Base Desc and
#	its Use(s), and the original's radial menu before them, which is where both
#	came from).
#	A verb the module states and says nothing about is still a verb: a converted
#	module carries what the original offered on a thing, and the answer a use
#	with no words gets is the game's to give (uses_of).
#	Two things placed from one definition are offered once, because the replies
#	are the definition's and would be the same replies twice: the three chests a
#	converted area named alike are one option here, which is the half of
#	ScriptsAndState.md §4 q10 that is still open - what tells two alike things
#	apart.
#	A container's contents are the container's business, here as in the line
#	about what is here: only what the space itself states is offered, so looking
#	at a chest is not also looking at what is inside it. Opening it is what looks
#	inside (holds_of, Game.show_contents), and what is offered there is this same
#	reading of the contents, one holder in.
#	The game's own verbs are counted here rather than the callers adding a button
#	of their own, because whether a thing earns a button at all is the question
#	this function answers: a thing the module wrote nothing about can still be
#	asked to do something where the holder lets it be - a thing in a room the
#	module says is a player's to carry off, a thing the character is carrying -
#	and it earns its button on the same rule as any other, out of the one list of
#	its verbs (Game._holder_verbs, ScriptsAndState.md §5). They come after the
#	module's own, the definition's replies read first and what can be done with
#	the thing where it lies after them.
static func doable(provisions, items, extra_verbs = {}) -> Array:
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
		var verbs = verbs_of(id, items)
		var added = extra_verbs.get(id) if typeof(extra_verbs) == TYPE_DICTIONARY else null
		if typeof(added) == TYPE_ARRAY:
			verbs = verbs + added
		if verbs.empty():
			continue
		seen[id] = true
		offered.append({"id": id, "name": thing_name(id, items), "verbs": verbs})
	return offered


#FUNCTION: What a thing holds, as the space it stands in states it
#Params: provisions - the things a holder states: a space's own, or the contents
#	of a container the play has opened
#	item_id - the id of the definition the thing was placed from
#Returns: the contents that placement states, in the order it states them, or []
#	where the holder has no such placement or that placement holds nothing
#Notes: A container's contents are a record the room's own line does not read
#	out (what_lines) and the room's own options do not offer (doable): what is
#	inside a chest is what the chest answers with when it is opened, so they are
#	read here, by the search this file makes of every record a space states
#	(Game._occupant_record is the same one for a person).
#	The search is depth-first, so a container inside a container is found the way
#	the one holding it was: what a chest in a sack holds is the sack's business
#	until the chest itself is opened, and the option that opens it names the
#	definition it was placed from, which the search finds wherever it lies.
#	Two placements of one definition cannot be told apart here any more than they
#	can in the room's options, so the first is the one read
#	(ScriptsAndState.md §4 q10). No container of the converted module is placed
#	twice in one space, so this reads nothing of today's module wrongly.
static func holds_of(provisions, item_id: String) -> Array:
	if typeof(provisions) != TYPE_ARRAY:
		return []
	for thing in provisions:
		if typeof(thing) != TYPE_DICTIONARY:
			continue
		var inside = thing.get("contents")
		if typeof(inside) != TYPE_ARRAY:
			inside = []
		if str(thing.get("id", "")).strip_edges() == item_id:
			return inside
		var found = holds_of(inside, item_id)
		if not found.empty():
			return found
	return []


#FUNCTION: The verbs a thing has
#Params: item_id - the id of the definition the thing was placed from
#	items - {item id: definition}
#Returns: one {id, label} per thing it can be asked to do, in the order a player
#	meets them - looking first, then the definition's own uses as it states them
#	- or [] where it answers nothing
#Notes: One list, whether the thing has one verb or several: the room's own list
#	reads the single case and the thing's own page reads the rest, and neither
#	has an order of its own to keep (Game._add_thing_options, Game.show_thing).
#	The label is the module's own word for the verb, so a module that says
#	"search" is offered as Search and not translated into the game's vocabulary.
static func verbs_of(item_id: String, items) -> Array:
	var verbs = []
	if examine_text(item_id, items) != "":
		verbs.append({"id": EXAMINE_VERB, "label": EXAMINE_VERB.capitalize()})
	verbs.append_array(uses_of(item_id, items))
	return verbs


#FUNCTION: The uses a thing has, as verbs
#Params: item_id - the id of the definition the thing was placed from
#	items - {item id: definition}
#Returns: one {id, label} per use the definition states, in the order it states
#	them
#Notes: A use is a verb of the thing's own, so its id is the verb - "search",
#	"drink", "open" - and the format states each one with the words it answers
#	with (ItemSchemas.md §8). A module may state a verb and no words at all, and
#	a converted module does: the verbs it carries are the ones the original
#	offered on a thing, which are the toolset's boxes rather than the author's
#	prose. So a use is offered by what it is and not by what it says - the effect
#	behind it is what nothing here resolves yet (#128) - and a screen with no
#	words of the module's to show is answered in the game's own (Game.show_verb).
static func uses_of(item_id: String, items) -> Array:
	var uses = _item_definition(item_id, items).get("uses")
	if typeof(uses) != TYPE_ARRAY:
		return []
	var verbs = []
	for use in uses:
		if typeof(use) != TYPE_DICTIONARY:
			continue
		var id = str(use.get("id", "")).strip_edges()
		if id == "":
			continue
		verbs.append({"id": id, "label": id.capitalize()})
	return verbs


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
	return _default_text(_item_definition(item_id, items).get("description"))


#FUNCTION: One of a thing's uses, as the module states it
#Params: item_id - the id of the definition the thing was placed from
#	use_id - the verb, which is the id of one of the definition's uses
#	items - {item id: definition}
#Returns: the use's own record - {id, description?, resolution?, effect?,
#	consumes?, ...} as the format states it (ItemSchemas.md §8) - or {} where the
#	definition has no such use
#Notes: The record itself, for the caller that has to act on what the use says
#	rather than read it out: a use is a verb with an effect behind it, and what
#	the effect is (resolution, effect.stats, effect.amount, consumes) is the
#	game's business where the words are this file's (use_text, Game._use).
static func use_of(item_id: String, use_id: String, items) -> Dictionary:
	var uses = _item_definition(item_id, items).get("uses")
	if typeof(uses) != TYPE_ARRAY:
		return {}
	for use in uses:
		if typeof(use) != TYPE_DICTIONARY:
			continue
		if str(use.get("id", "")).strip_edges() == use_id:
			return use
	return {}


#FUNCTION: What a use says when the thing is asked to do it
#Params: item_id - the id of the definition the thing was placed from
#	use_id - the verb, which is the id of one of the definition's uses
#	items - {item id: definition}
#	which - the message to read: "success", "failure" or "empty"
#Returns: the words the module wrote for that use and that message, or "" where
#	it wrote none, or where the definition has no such use
#Notes: A use carries up to three messages - success, failure, empty - each
#	genre-mapped on its own (ItemSchemas.md §8). Two of them are the game's to
#	reach: a use of a carried thing resolves its effect and answers with what the
#	module wrote for it coming off - success - or, where the pool it draws on is
#	spent, with the words for there being nothing left - empty. Nothing here
#	rolls, so failure has no way to arrive (#128's tail). A use with no message
#	answers with nothing here, which is not the same as the use going unoffered:
#	a module may state a verb and no words, and the game answers for the gap
#	itself (uses_of, Game.show_verb).
#	{Name} is written where the module wants the thing's name said, since the
#	words are the definition's and the name is too, so it is put to the name
#	here - the one place a use's words are read.
static func use_text(item_id: String, use_id: String, items, which := "success") -> String:
	var described = use_of(item_id, use_id, items).get("description")
	if typeof(described) != TYPE_DICTIONARY:
		return ""
	var said = _default_text(described.get(which))
	if said == "":
		return ""
	return said.replace(NAME_TOKEN, thing_name(item_id, items))


#FUNCTION: The words a module wrote in one field
#Params: written - a name, a description, or one of a use's messages, as the
#	definition states it
#Returns: its default text, or "" where there is no such field, or where what it
#	holds is empty
#Notes: Everything a module writes about a thing is {default, overrides[]} -
#	the name, the description, and each of a use's three messages alike - and the
#	genre overrides beside the default are the toolset's, as they are for a name:
#	the default is what this game reads.
static func _default_text(written) -> String:
	if typeof(written) != TYPE_DICTIONARY:
		return ""
	return str(written.get("default", "")).strip_edges()


#FUNCTION: An item definition, by the id its placements name
#Params: item_id - the id a provision states
#	items - {item id: definition}
#Returns: the definition, or {} where the document holds none by that id
static func _item_definition(item_id: String, items) -> Dictionary:
	if typeof(items) != TYPE_DICTIONARY or not items.has(item_id):
		return {}
	var definition = items[item_id]
	if typeof(definition) != TYPE_DICTIONARY:
		return {}
	return definition


#FUNCTION: What a player is shown for a thing
#Params: thing_id - the id of the definition it was placed from
#	items - {item id: definition}
#Returns: what the module calls it, or the id of the definition where the module
#	has no name for it
#Notes: Public because three places reach for one naming: the line about what is
#	here, the option offering to do something with a thing, and the name left in
#	a use's own words ({Name}).
static func thing_name(thing_id: String, items) -> String:
	var named = _item_definition(thing_id, items).get("name")
	var shown = _default_text(named)
	return shown if shown != "" else thing_id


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
#	second line to name them with, so it says nothing else - "something is here"
#	would say what the name already says. A space holding nobody says nothing
#	about anybody, and an empty list of occupants builds the same lines an
#	absent one does: the list is the module's record of who it placed here,
#	which a condition asks about (Game._occupant_record), and not a sentence
#	about what a player is looking at. The line an empty list used to build -
#	"Nobody is here." - presumed somebody was expected: a room that never held
#	anyone would be telling a player who asked nothing that there is nothing
#	there, and a room somebody has just left has already told them so, in the
#	words that sent them off and in the options that went with it. A person is
#	shown as the placement named them, and as their definition names them where
#	the area gave no name of its own. The line about the silent ones is a
#	sentence of the composer's own, so it is begun with a capital, which is what
#	a name of a kind needs and what a person's own name already has.
static func here_lines(occupants, definitions) -> Array:
	if typeof(occupants) != TYPE_ARRAY:
		return []
	var speakable = []
	var silent = []
	var unnamed = 0
	for person in occupants:
		if typeof(person) != TYPE_DICTIONARY:
			continue
		#A person the module keeps unseen is named in neither line: they are
		#	standing here and the room does not say so. Everything else about them
		#	stands - their talk is still offered, and a condition asking for them
		#	still holds (Game._person_is_here) - so this is the one place their
		#	being unseen is read.
		if bool(person.get("hidden", false)):
			continue
		var shown = _named_with_what_they_are(person, person_name(person, definitions))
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
	if not silent.empty():
		lines.append(_sentence("%s %s here, and %s nothing to say."
			% [_and_list(silent), "are" if silent.size() > 1 else "is",
				"have" if silent.size() > 1 else "has"]))
	return lines


#FUNCTION: What somebody said as the play arrived, as lines
#Params: said - [{name, line}] for each line spoken, in the order they were said,
#	or anything where nobody said anything
#Returns: one line per thing said, or [] where nobody said anything
#Notes: The words are the module's own - a line the author wrote, carried as a
#	Speak action - and the only thing composed around them is who said them, which
#	is the name the room would have used for them had it named them
#	(person_name). The name is put on the record when the line is spoken rather
#	than looked up here, so a line stays attributed to whoever said it after they
#	have gone (Game._say_line). A person the room keeps unseen is named here all
#	the same: what was said was said, and a room that kept quiet about it because
#	the speaker could not be seen would be dropping the author's words
#	(ScriptsAndState.md §11).
static func said_lines(said) -> Array:
	if typeof(said) != TYPE_ARRAY:
		return []
	var lines = []
	for one in said:
		if typeof(one) != TYPE_DICTIONARY:
			continue
		var line = str(one.get("line", "")).strip_edges()
		if line == "":
			continue
		var who = str(one.get("name", "")).strip_edges()
		lines.append('"%s"' % line if who == "" else '%s says, "%s"' % [who, line])
	return lines


# A line the composer writes as a sentence, begun with a capital: this one starts
# with the name, and the name of a kind is lower case - "a seagull is here" is
# not how a sentence starts - while a person's own name already is ("King Alonso
# is here") and is left exactly as it stands.
static func _sentence(text: String) -> String:
	if text.empty():
		return text
	return text.substr(0, 1).to_upper() + text.substr(1)


# What the room calls a person, with what the source says they are where it says
# more than a name: "Katana, a black panther" (ModuleSchemas.md §4, `appearance`).
# The source states this as a model and never as a word - the original draws the
# creature and the recreation cannot - so the one thing the author typed over the
# blueprint that a player would have seen is said here instead.
#	Where the room has no name for them at all, this is what it has to go on, so
#	it stands alone rather than after a comma: "Something is here." would be the
#	worse answer to a player looking at a panther.
#	The name of a kind is lower case and a person's own name is not, so a list of
#	people is joined as it stands and this is left as written (see _sentence).
static func _named_with_what_they_are(person: Dictionary, shown: String) -> String:
	var look = str(person.get("appearance", "")).strip_edges()
	if look == "":
		return shown
	return look if shown == "" else "%s, %s" % [shown, look]


# What a player is shown for a person: what the area typed over the blueprint,
# and the definition's words where the area typed none.
#	Public because the name is not only a room's business: a fight says who is
#	facing the player, and it must be the same name the room's own line uses
#	(Game._opponent_for), so there is one answer to what a person is called.
static func person_name(person: Dictionary, definitions) -> String:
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
