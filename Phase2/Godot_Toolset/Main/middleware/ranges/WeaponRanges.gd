#WEAPON RANGES:
#	How far a weapon reaches, spelled once: a weapon's `range.type` says which of
#	these it is, and the form offers them in this order.
#	The three are the game's own (Documentation/item_schema.json,
#	aspects.weapon.range.type), and only `ranged` and `thrown` may carry a
#	`max_range` - a melee weapon's reach is the space it is swung in, so a
#	distance for one would be a field nothing reads.
#	The list is not the source's: NWN writes a weapon's reach in its own
#	baseitems table, which the converter does not carry over. It is what the
#	document validates against, so the names are here rather than in the form
#	that offers them - a list a widget holds is one no other reader of the same
#	names can spell (ItemDocument.RANGES reads this).

extends Reference

# The ids, in the order a picker should offer them.
const IDS := ["melee", "thrown", "ranged"]

# What a picker offers above the three: no `range` key at all, which is a weapon
# that states no reach rather than one whose reach is melee.
const NONE := ""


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


# Whether a range of this type may state a maximum distance. A weapon that
# states none has no reach to bound, so nothing is asked of it.
static func allows_max_range(type) -> bool:
	return type == "ranged" or type == "thrown"
