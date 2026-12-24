#MODULE ACTIONS:
#	The actions a module document dispatches (gamePlay/Game.gd's change_node),
#	and the shape an action claims of the parameters and options beside it. A
#	space states them (Documentation/ModuleSchemas.md §2) and so does a
#	conversation entry (§3): an entry is shown with an action the way a room is,
#	which is what carries what a conversation's own scripts did into the document.
#	The list and the rules live here, rather than in the regions reader, because
#	both sections state an action and a rule one section keeps and the other does
#	not is a document half the toolset accepts.
#	The checks are the game's own (gamePlay/ModuleDocument.gd's _check_action),
#	rule for rule and message for message: the two projects are separate, so the
#	copy is deliberate and a change in one belongs in the other.

extends Reference

# The actions the game dispatches. An action that is not one of these is a warning
# rather than an error: the schema names two more (#125) that the engine does not
# carry yet, and a module may be written ahead of the engine. The last four are
# the ones the play-through's own state is changed by, which the engine dispatches
# with the rest (Game.change_node): a flag set, a person moved, a person taken out
# by dying and the player's hit points spent by a room's own prose
# (ScriptsAndState.md §8).
const ACTIONS = ["ShowText", "ChangeLocation", "AbilityCheck_Conditional", "TestAbilityCheck",
	"TestDieRollAction", "StartSimpleConflict", "StartExtendedConflict",
	"SetFlag", "MovePerson", "KillPerson", "DamagePlayer"]


#FUNCTION: What an action makes of its parameters and options
#Params: the action, its parameters, its options and the path to report at
#Returns: the errors, empty where the action asks nothing of them
#Notes: The checks the game indexes into before it knows the counts, so a module
#	that would run out of parameters or options is refused rather than failing in
#	the middle of play. An action that is not a string asks nothing: the caller has
#	already refused the field.
static func errors(action, params, options, path: String) -> Array:
	var errors = []
	if typeof(action) != TYPE_STRING:
		return errors
	if action == "TestAbilityCheck" and typeof(params) == TYPE_ARRAY and params.size() < 2:
		errors.append(path + ".action_params: TestAbilityCheck requires 2 parameters")
	elif action == "AbilityCheck_Conditional":
		if typeof(params) == TYPE_ARRAY and params.size() < 2:
			errors.append(path + ".action_params: AbilityCheck_Conditional requires 2 parameters")
		if typeof(options) == TYPE_ARRAY and options.size() < 2:
			errors.append(path + ".options: AbilityCheck_Conditional requires 2 options")
	elif action == "SetFlag":
		if typeof(params) != TYPE_ARRAY or params.size() != 2:
			errors.append(path + ".action_params: SetFlag requires 2 parameters")
		elif not whole_number_text(params[1]):
			errors.append(path + ".action_params[1]: SetFlag needs a whole number")
	elif action == "MovePerson":
		if typeof(params) != TYPE_ARRAY or (params.size() != 1 and params.size() != 4):
			errors.append(path +
				".action_params: MovePerson requires 1 parameter (and the person "
				+ "leaves) or 4 (region, location and space they move to)")
		else:
			for i in range(params.size()):
				if typeof(params[i]) != TYPE_STRING or params[i] == "":
					errors.append(path + ".action_params[%d]: not a non-empty string" % i)
	elif action == "KillPerson":
		if typeof(params) != TYPE_ARRAY or params.size() != 1:
			errors.append(path + ".action_params: KillPerson requires 1 parameter (the person)")
		elif typeof(params[0]) != TYPE_STRING or params[0] == "":
			errors.append(path + ".action_params[0]: not a non-empty string")
	elif action == "DamagePlayer":
		if typeof(params) != TYPE_ARRAY or params.size() != 1:
			errors.append(path + ".action_params: DamagePlayer requires 1 parameter (how many hit points)")
		elif not whole_number_text(params[0]):
			errors.append(path + ".action_params[0]: not a number of hit points")
		elif int(float(str(params[0]).strip_edges())) < 0:
			errors.append(path + ".action_params[0]: a wound is 0 hit points or more")
	return errors


# Whether a parameter states a whole number, which the game reads a flag as and
# which a wound has to be. A parameter is a string in the document (the schema)
# but a number is what the game keeps, and "1.5" is a flag this game has no answer
# for (ModuleDocument._is_whole_number_text).
static func whole_number_text(value) -> bool:
	var text = str(value).strip_edges()
	if text == "" or not text.is_valid_float():
		return false
	return int(float(text)) == float(text)
