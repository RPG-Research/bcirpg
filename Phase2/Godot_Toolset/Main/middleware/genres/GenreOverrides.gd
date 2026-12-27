#GENRE OVERRIDES:
#	One genre override, and the two shapes it is written in. The schema's text
#	grammar states a word as a default plus the overrides a genre substitutes
#	(ModuleSchemas.md §3), so a file holds two arrays of {genre, value} - one
#	behind `name` and one behind `description` - while a form draws one card per
#	genre, holding that genre's name and its description side by side, because the
#	genre is what the two arrays have in common. The fold between the two shapes
#	is here rather than in each form, so the item wizard and the creature window
#	read and write an override the same way: the creature's own comment used to say
#	a creature's override was a name only, which stopped being true the moment the
#	description beside it could be written per genre too.
#	A genre is a string. A file written before that was settled has a list of them,
#	and reading that as a name would write the list back as a genre called
#	"[SCIENCE_FICTION]": such an override comes in with no genre instead, so the
#	author picks one and Save refuses until then.

extends Reference

const GameGenres = preload("res://middleware/genres/GameGenres.gd")


#FUNCTION: The genre one override names
#Params: one entry of a text object's overrides, or anything else at all
#Returns: the genre, or "" where there is not one to read
static func genre_of(entry) -> String:
	if typeof(entry) != TYPE_DICTIONARY:
		return ""
	var genre = entry.get("genre", "")
	if typeof(genre) != TYPE_STRING:
		return ""
	return str(genre)


#FUNCTION: One record per genre, out of the two the file holds
#Params: the two text objects the record states - `name` and `description` - in
#	whatever shape they were read
#Returns: the cards' own records, {genre, name, description}, in the order the
#	name array states them and then whatever the description names alone
#Notes: A genre both arrays name is one record with both values on it, which is
#	the whole reason a form draws cards rather than two lists.
static func records(name, description) -> Array:
	var records = []
	for entry in _overrides_of(name):
		records.append({
			"genre": genre_of(entry),
			"name": str(entry.get("value", "")),
			"description": ""
		})
	for entry in _overrides_of(description):
		var genre = genre_of(entry)
		var found = false
		for record in records:
			if record["genre"] == genre:
				record["description"] = str(entry.get("value", ""))
				found = true
				break
		if not found:
			records.append({
				"genre": genre,
				"name": "",
				"description": str(entry.get("value", ""))
			})
	return records


#FUNCTION: The two arrays those records are written as
#Params: the records a form's cards hold
#Returns: {name, description}, each an array of {genre, value}, each holding only
#	the genres that say something there
#Notes: A genre card that leaves one of its two fields blank writes nothing into
#	that array rather than an empty value: an override of nothing is not an
#	override, it is the default.
static func split(records: Array) -> Dictionary:
	var names = []
	var descriptions = []
	for record in records:
		var genre = str(record.get("genre", ""))
		var name = str(record.get("name", ""))
		var description = str(record.get("description", ""))
		if name != "":
			names.append({"genre": genre, "value": name})
		if description != "":
			descriptions.append({"genre": genre, "value": description})
	return {"name": names, "description": descriptions}


#FUNCTION: The records a form's cards hold, checked
#Params: the cards, in the order the form shows them, and the list to report into
#Returns: the records of the cards that can be written, in that order
#Notes: A card is anything that states itself with `record()`: the item form's
#	genre card and the creature window's are the same scene. A card with no genre
#	has nowhere to be written, two cards naming one genre would write one of them
#	over the other, and a card saying nothing at all is not an override. Either
#	field is enough - a genre the toolset has a name for but not a description of
#	is an override like any other - which is the rule the document's own
#	`_validate_text` keeps from the other end.
static func collect(cards: Array, errors: Array) -> Array:
	var records = []
	var seen = {}
	for card in cards:
		var record = card.record()
		var genre = str(record.get("genre", ""))
		if genre == "":
			errors.append("every genre override needs a genre")
			continue
		if seen.has(genre):
			errors.append("two genre overrides use %s" % genre)
			continue
		seen[genre] = true
		if str(record.get("name", "")) == "" and str(record.get("description", "")) == "":
			errors.append("the %s override needs a name or a description" % genre)
			continue
		records.append(record)
	return records


#FUNCTION: The genres a card's picker offers
#Params: the genres the file used that the toolset's list does not name
#Returns: the toolset's own list, in its order, then those
#Notes: Read here so that a window filling its cards does not each spell the rule:
#	a file written against a system this toolset has never heard of keeps its own
#	genres offered rather than being renamed into one of ours.
static func names(extra: Array) -> Array:
	var names = []
	for genre in GameGenres.ids():
		names.append(str(genre))
	for genre in extra:
		if not names.has(genre):
			names.append(genre)
	return names


static func _overrides_of(words) -> Array:
	if typeof(words) != TYPE_DICTIONARY:
		return []
	var overrides = words.get("overrides", [])
	return overrides if typeof(overrides) == TYPE_ARRAY else []
