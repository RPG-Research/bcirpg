#IDS:
#	The names the editor gives a record it makes before the author has named it:
#	`region_1`, `location_1`, `space_1`, `item_1`, `creature_1`. A place or a
#	definition is referred to elsewhere by that name - a choice's goto, a
#	ChangeLocation's parameters, a provision or an occupant - so a generated name
#	has to be one nothing else uses, and one no reference already writes. The
#	number is one past the highest the document uses anywhere, so a name a
#	dangling reference still writes is not given out again.
#	The scan counts the whole document as JSON rather than walking the shapes: an
#	id and the reference that names it are the same spelling, and a walk would
#	have to know every holder to find them all. Counting a `<kind>_<n>` that
#	happens to sit in prose only skips a number, which is harmless; missing one
#	would not be.
#	The field checks live here too, so a form marking a typed name and the
#	document refusing it agree about what "already used" means.

extends Reference


#FUNCTION: The next name of a kind
#Params: the document and the kind's noun (`space`, `item`, ...)
#Returns: `<kind>_<n>`, one past the highest the document writes anywhere
static func fresh(doc: Dictionary, kind: String) -> String:
	var highest = 0
	var regex = RegEx.new()
	if regex.compile("%s_(\\d+)" % kind) == OK:
		for found in regex.search_all(JSON.print(doc)):
			highest = max(highest, int(found.get_string(1)))
	return "%s_%d" % [kind, highest + 1]


#FUNCTION: Whether a typed name is one already in use
#Params: the typed name, the names in use, the record's own name, and whether the
#	names are matched without case
#Returns: whether another record already has it
#Notes: The record's own name is not a duplicate of itself. Region and location
#	names are matched without case because the engine matches them that way when
#	a ChangeLocation names them; a space id, an item tag and a creature tag are
#	matched as written, as the validator matches them.
static func held(typed: String, taken: Array, own: String, fold_case := false) -> bool:
	var wanted = typed.strip_edges()
	if fold_case:
		wanted = wanted.to_lower()
	for name in taken:
		var other = str(name)
		if other == own:
			continue
		if fold_case:
			other = other.to_lower()
		if other == wanted:
			return true
	return false
