#ITEM RESOLUTIONS:
#	How a use is decided, spelled once: a use's `resolution.kind` says which of
#	these it is, and the form offers them in this order.
#	`auto` is the absence of the key rather than a value written into it
#	(Documentation/ItemSchemas.md §4): a use that says nothing about how it is
#	decided is one that simply happens, so it is the picker's default and the one
#	choice that writes no `resolution` at all. `check` rolls a capability, which
#	is why only it reads a `skill` and a `modifier`, and `contested` sets the
#	person's roll against another's.
#	The names are here rather than in the form that offers them, for the reason
#	the other lists are: a list a widget holds is one no other reader of the same
#	names can spell (ItemDocument.RESOLUTIONS reads this).

extends Reference

# The ids, in the order a picker should offer them. "auto" first, because it is
# what a use states by saying nothing.
const IDS := ["auto", "check", "contested"]

# The kind that is written by writing nothing at all: a picker showing it and a
# record holding no `resolution` mean the same thing, and both are written back
# the same way.
const AUTO := "auto"

# The one kind that reads a skill and a modifier off the use: the others are
# decided without a roll of the author's choosing.
const ROLLED := "check"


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
