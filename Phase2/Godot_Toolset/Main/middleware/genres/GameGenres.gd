#GAME GENRES:
#	The genres the toolset knows by name, spelled once. An author tags an item's
#	name, description or use text with one, a reader of that file matches the tag
#	by name, and the game substitutes the text for every genre it knows - so the
#	genre is written in one place and spelled the same wherever it is offered.
#	A genre is a name and not a key: a file may use one this list has never heard
#	of, and a reader keeps what the file says rather than renaming it. The list is
#	the toolset's own copy of the game's - GENRES in _userFiles/GAL_test.json,
#	which the toolset has no copy of at run time - so it is the canonical list at
#	the time of writing. Issue #120's wizard is where it is offered; the schema is
#	in Documentation/GenreDatabaseSchemas.md.

extends Reference

# The ids, in the order a picker should offer them.
const IDS := ["FANTASY", "SCIENCE_FICTION", "MYSTERY"]


# The ids, as a caller may keep them: a copy, so a caller that sorts or trims the
# list it was handed does not rewrite the one everything else reads.
static func ids() -> Array:
	return IDS.duplicate()


static func has_id(id) -> bool:
	return IDS.has(str(id))


# The index of an id in the list, or -1: what a picker needs to select a value
# it was handed without knowing the list itself.
static func index_of(id) -> int:
	return IDS.find(str(id))
