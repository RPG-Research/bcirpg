#LOCALE CLASS:
# Template script for the Locale scene; allows for connecting exits, and also
#	maintains a visited bool and takes additional
#	options via the GUI:
#	1. Name
#	2. Description
#	3. The 3 option strings available at the location 
#


extends PanelContainer
#Allows Godot to handle autocomplete and 'register' class
class_name Locale

var locale_name = "Location Name"
var locale_type = "Space"
var locale_description = "This is the description of the location."
var locale_action = "Default action"
var locale_action_params = []
var options_array = []
var destinations_array = []
# What each option of the two arrays above asks of the play-through, by the same
# index, as the module document states it: {occupant?, flag?, is?}, or an empty
# object for an option that asks nothing. It is the third array of the row the
# other two make, so a label, where it goes and what it needs cannot land on
# different rows, and it is empty where the document states nothing - every
# space of a hand-written module, and the XML loader's.
#	A person's id has to be standing in the location the space is in, and a flag
#	has to equal the number the document asks for; a flag nothing has set reads
#	as 0, which is what the original's GetLocalInt answers for one. The game
#	reads it in show_space (Game._option_offered):
#	an option whose condition does not hold is not shown, which is how a
#	conversation follows the person who carries it and how a guarded opening of
#	the original's is offered (Documentation/ScriptsAndState.md §3, §4 q1).
var requires_array = []
var contained_subLocations = []
var is_starting_locale = false;
# What a space starts with, as the module document states it: a list of
# {id, quantity?, contents?} placements, what a container holds nested inside
# the container itself. Carried verbatim; the words a player reads about the
# things here are built from it when the space is shown
# (ModuleText.space_text), and nothing moves or takes one yet - the game has no
# instances and no inventory (#125, #126).
var provisions = []
# Who the module placed here, as the document states it: a list of
# {id, creature, name?, conversation?, provisions?}, the tag a person was
# placed under and the definition they were placed from. Carried verbatim, and
# null where the module says nothing about who is here - a document written
# before the records had a section of their own - and an empty list is a space
# whose records say it holds nobody. The two are told apart in the record and
# not in the words: a space holding nobody says nothing about anybody, so both
# leave the prose alone (ModuleText.here_lines).
var occupants = null
# The conversation this space is an entry of, as the loader expanded one
# (ModuleDocument.build_regions): the conversation's resref, and "" on every
# ordinary space. A talk is a stretch of spaces the player is in, so the game
# tells arriving at one from arriving at a room by this field: entering an
# entry records where the player came from (Game.talk_origin), and a reply
# that leads nowhere leaves by it (Game._leave_talk).
var conversation = ""
# The first space that offers this entry's conversation, as the loader recorded
# it on the entry: where a talk is left when the game no longer knows where the
# player came from - a save written before a talk recorded its origin. It is
# "" on every space that is not an entry.
var talk_home = ""

# Whether this play-through has been shown this space. Game.show_space() sets it
#	as the player arrives, and the place's record in a save carries it, so it is
#	the part of the record that says where the play-through has been (#127) - a
#	place's state is the world's, not the character's, and the record is where a
#	later piece puts the rest of it (GameSave.gd's `places`). It is about what was
#	shown rather than how it was reached: a space arrived at, relocated to or
#	restored onto is marked, and a portal space, which is never rendered, is not.
#	Nothing reads it to decide anything yet - what a space does the first time
#	and what it does after is the module document's to say
#	(Documentation/ScriptsAndState.md §4 q8).
var visited = false;

var exits: Dictionary = {}

#DKM TEMP: right now connects both directions, but can make an alt func that c
#	connects just one way for example (for one-way-doors)
#	currently not in use, but the override defaults false but if passed can let 
#	you apply custom direction
func connect_exit(direction: String, locale: Locale, override_direction: bool = false):
	if(!override_direction):
		match direction:
			"west":
				exits[direction] = locale
				locale.exits["east"] = self
			"east":
				exits[direction] = locale
				locale.exits["west"] = self
			"north":
				exits[direction] = locale
				locale.exits["south"] = self
			"south":
				exits[direction] = locale
				locale.exits["north"] = self
			_:	
				printerr("Tried to connect invalid direction: %s", direction)
	else:
		exits[direction] = locale
