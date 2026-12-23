#CHARACTER ROLLER:
#	Making a character's values out of dice, for the rules that are the system's
#	own. A system generates its ability values in one of two ways, and the library
#	is where it says which:
#	  - a rule per row (SYSTEM_SHEETS[system].roll), which the sheet runs down its
#	    own rows -- BFRPG's three d6 for any of its six, the percentile sheet's two
#	    d10s for any of its fourteen. That one is a string the sheet's roller reads,
#	    so it is not here;
#	  - a pool (SYSTEM_SHEETS[system].generation.attribute_pool), which the system
#	    fixes once and deals across the sheet -- OpenD6 hands out eighteen dice for
#	    six attributes, no attribute below 1D or above 5D. That is the dealing this
#	    script holds.
#	The dealing knows no system by name: it reads the pool it was handed, so it is
#	the same dealing for every system that fixes one. What a system's pool is, is
#	data, and belongs in the library beside its professions and name parts.
#	Skills and templates are a system's other pools and are not built yet: a
#	character made here is abilities, a profession and a name.
#	(The game's DiceRoller is a play that has begun -- it rolls a module's dice on
#	the game screen. Nothing here touches it, and nothing here needs a tree.)

extends Reference

class_name Character_Roller

const Die_Source := preload("res://globalScripts/Die.gd")


#FUNCTION: Deal a pool across a sheet's rows
#Params: the pool the library states -- {"dice", "floor", "ceiling"} -- and how
#	many rows to deal it across
#Returns: one count per row, in row order, or [] when the pool does not fit the
#	sheet
#Notes: Every row starts at the floor and what is left over is dealt one die at a
#	time to a row that still has room. A table states this rule as "roll again if
#	that one is at its cap"; drawing among the rows that have room is the same set
#	of outcomes (a die over the rows with room), and unlike rolling until it lands
#	somewhere open it cannot spin when the pool is nearly full.
#	A pool that does not fit is refused rather than clamped: clamping would spend
#	only some of the dice the system hands out, and a character left holding dice
#	it was given but never dealt is not one this system can make.
func deal_pool(pool: Dictionary, rows: int) -> Array:
	var dice = int(pool.get("dice", 0))
	var floor_value = int(pool.get("floor", 0))
	var ceiling = int(pool.get("ceiling", 0))
	if rows <= 0 or dice < rows * floor_value or dice > rows * ceiling:
		return []
	var dealt = []
	for row in range(rows):
		dealt.append(floor_value)
	for die in range(dice - rows * floor_value):
		var room = []
		for row in range(rows):
			if dealt[row] < ceiling:
				room.append(row)
		if room.empty():
			return []
		var chosen = room[Die_Source.new(room.size()).rollDie() - 1]
		dealt[chosen] = dealt[chosen] + 1
	return dealt


#FUNCTION: Roll a dealt pool into the numbers it came to
#Params: the dealt dice counts, in row order, and the faces of the die the system
#	hands out
#Returns: one total per row, in that order, each the sum of that row's dice, or
#	[] when the die is not one that can be rolled
#Notes: Dealing chooses the dice; this is what a table does with them next, and
#	it is a separate step because a system that fixes a pool states its dice in
#	one place and rolls them in another. The faces come from the pool the library
#	states (OpenD6's D is a d6), so nothing here knows a system by name.
#	A pool dealt in dice the roller cannot read is refused rather than rolled
#	with a die of some other size: what the character came to would be a number
#	this system never handed out.
func roll_totals(dealt: Array, sides: int) -> Array:
	if sides < 2:
		return []
	var die = Die_Source.new(sides)
	var totals = []
	for count in dealt:
		var total = 0
		for roll in range(int(count)):
			total = total + die.rollDie()
		totals.append(total)
	return totals
