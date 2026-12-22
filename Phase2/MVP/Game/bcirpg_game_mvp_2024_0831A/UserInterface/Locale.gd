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
# before the records had a section of their own - while an empty list is a
# space that says nobody is. The words a player reads are built from it when
# the space is shown (ModuleText.space_text).
var occupants = null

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
