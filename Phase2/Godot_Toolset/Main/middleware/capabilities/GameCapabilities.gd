#GAME ABILITIES:
#	The play's own abilities a conflict reads, spelled once. A creature's fight is
#	written as a score for each of them, a conflict reads the score off the person's
#	sheet, and an item's use moves one by an amount - so the id is written in one
#	place and spelled the same wherever it is offered.
#	These are thirteen of the play's fourteen abilities: the engine's own set
#	(playerCharacterTemplate.BACKEND_ABILITIES) also carries Appearance, which a
#	conflict never reads, so a fight has no score for it.
#	A module converted into this game has the source's own six abilities restated
#	as these percentiles (Phase2/Tools/nwn_to_module.py's CREATURE_ABILITIES and
#	_restated_caps, which is D20_Converter.ability_match read backwards), and the
#	game reads one as a d20 modifier from there (ConflictManagerD20). The schema
#	names the same thirteen wherever a number is keyed by one of them
#	(Documentation/module_schema.json, creatures.creature_definitions[].fight.caps).
#	The order here is the schema's. It is a picker's order and nothing more: a
#	record's own order is the order it was written in, and a score for an ability
#	this list has never heard of is kept rather than renamed.

extends Reference

# The ids, in the order a picker should offer them.
const IDS := ["ST", "CO", "RE", "ME", "IN", "EM", "AG", "MD", "QU", "CH", "PR", "MX", "SD"]


# The ids, as a caller may keep them: a copy, so a caller that sorts or trims the
# list it was handed does not rewrite the one everything else reads.
static func ids() -> Array:
	return IDS.duplicate()


static func has_id(id) -> bool:
	return IDS.has(str(id))
