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
#	Nothing here touches the scene tree, the autoloads or a window, so the
#	filling can be exercised by a headless MainLoop (test_scripts/).

extends Reference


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
