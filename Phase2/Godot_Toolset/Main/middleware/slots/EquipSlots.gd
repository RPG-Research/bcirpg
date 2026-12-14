#EQUIP SLOTS:
#	The slots an item can be equipped in, named once: the equip aspect's "slot"
#	says which of these the item is worn in, and the form offers them in this
#	order. A slot is a category of place, not a piece of anatomy.
#	A slot says where an item goes, never how many go there. Two hands, ten
#	fingers, two feet, one head: those counts are the wearer's - what a body has,
#	and what a creature with none of it has none of - so they belong to the
#	character or to the game system and not to an item every module shares. An
#	item that fills two places, a two-handed sword or a robe, is one item in one
#	slot with a later field for what it takes; a list of left- and right-hand
#	slots would write the anatomy into every record in every file.
#	The wireframe drew Is Equippable? and Is Wearable? as flags and named no list,
#	so this is the conventional paper doll of a humanoid: the places an item is
#	commonly put, each named for the place and not for the pair it comes in. The
#	hand and the finger come first - what is held, and what is worn on the hand,
#	are what a new equippable record most often is - and the rest run down the
#	body from the head. The set stays open - a creature's own places are its
#	system's - and whether a slot replaces both flags is §11 question 3 of
#	Documentation/ItemSchemas.md (#120), while how many of each a wearer has, and
#	what an item taking two places says, is §11 question 24 (#126).

extends Reference

# The slots, in the order a picker should offer them.
const IDS := ["hand", "finger", "head", "neck", "ear", "body", "back", "waist", "leg", "foot"]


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
