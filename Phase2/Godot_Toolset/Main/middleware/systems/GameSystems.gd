#GAME SYSTEMS:
#	The game systems the toolset knows by name, spelled once. An author picks one
#	for a module, the items file records it, and every reader of that file takes
#	the id from there - so the id is written in one place and spelled the same
#	wherever it is offered.
#	An id here is a name, not an implementation. What a system means - the dice
#	it rolls, the scale its numbers are written in, what a damage expression may
#	say - belongs to the system itself, which the toolset does not carry yet:
#	the game has one converter per system (Convert_<id>.gd) built from the id by
#	string, and the toolset has middleware/GSAL's modules, which hold dice types
#	and no ids at all. Until an id resolves to something that answers for it,
#	this list is what a picker can offer and the only thing that says which
#	spellings exist. See issue #124.
#	The ids match the game's GAMES list in _userFiles/GSP_test.json, and
#	BCIRPG_PERCENTILE is the backend the others convert through.

extends Reference

const IDS := ["OPEND6", "BFRPG", "BCIRPG_PERCENTILE"]

# The system a new file is written with when nothing says otherwise.
const DEFAULT := "OPEND6"


# The ids, in the order a picker should offer them.
# Static, because a caller holds the list itself, not an implementation of a
# system: there is nothing here to instantiate, and an instance method could not
# be called on the script a preload hands back.
static func ids() -> Array:
	return IDS.duplicate()


static func has_id(id) -> bool:
	return IDS.has(str(id))


# The index of an id in the list, or -1: what a picker needs to select a value
# it was handed without knowing the list itself.
static func index_of(id) -> int:
	return IDS.find(str(id))
