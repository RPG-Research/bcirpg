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
# carry yet, and a module may be written ahead of the engine. The last four of the
# middle group are the ones the play-through's own state is changed by, which the
# engine dispatches with the rest (Game.change_node): a flag set, a person moved, a
# person taken out by dying and the player's hit points spent by a room's own prose
# (ScriptsAndState.md §8). The last two bring something about rather than state
# something: a person the module holds a definition for and has placed nowhere
# stands in the room, and a talk begins where the player walked in - the two things
# the source's area OnEnter scripts did as the player arrived (ScriptsAndState.md
# §9).
const ACTIONS = ["ShowText", "ChangeLocation", "AbilityCheck_Conditional", "TestAbilityCheck",
	"TestDieRollAction", "StartSimpleConflict", "StartExtendedConflict",
	"SetFlag", "MovePerson", "KillPerson", "DamagePlayer",
	"SpawnPerson", "StartConversation"]


#FUNCTION: What an action makes of its parameters and options
#Params: the action, its parameters, its options, the path to report at, and where
#	the options sit when that is not beside the action
#Returns: the errors, empty where the action asks nothing of them
#Notes: The checks the game indexes into before it knows the counts, so a module
#	that would run out of parameters or options is refused rather than failing in
#	the middle of play. An action that is not a string asks nothing: the caller has
#	already refused the field. `options_at` is the space's own options where the
#	action is one of several: an element of a list is reported at
#	spaces[0].actions[1], and the options it names are the space's, not the
#	element's (ModuleDocument._check_action).
static func errors(action, params, options, path: String, options_at := "") -> Array:
	var errors = []
	if typeof(action) != TYPE_STRING:
		return errors
	if action == "TestAbilityCheck" and typeof(params) == TYPE_ARRAY and params.size() < 2:
		errors.append(path + ".action_params: TestAbilityCheck requires 2 parameters")
	elif action == "AbilityCheck_Conditional":
		if typeof(params) == TYPE_ARRAY and params.size() < 2:
			errors.append(path + ".action_params: AbilityCheck_Conditional requires 2 parameters")
		if typeof(options) == TYPE_ARRAY and options.size() < 2:
			var at = options_at if options_at != "" else path
			errors.append(at + ".options: AbilityCheck_Conditional requires 2 options")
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
	# The two that bring something about rather than state something. SpawnPerson
	# names the person and the definition they are placed from - the tag an option
	# asks after and the blueprint the module holds - and StartConversation names
	# the conversation and the entry of it to open on, the two things a choice that
	# starts a talk states. A parameter neither can do without is refused here
	# rather than at the moment the room is walked into.
	elif action == "SpawnPerson":
		if typeof(params) != TYPE_ARRAY or params.size() != 2:
			errors.append(path +
				".action_params: SpawnPerson requires 2 parameters (the person and the definition)")
		else:
			for i in range(params.size()):
				if typeof(params[i]) != TYPE_STRING or params[i] == "":
					errors.append(path + ".action_params[%d]: not a non-empty string" % i)
	elif action == "StartConversation":
		if typeof(params) != TYPE_ARRAY or params.size() != 2:
			errors.append(path +
				".action_params: StartConversation requires 2 parameters (the conversation and its entry)")
		else:
			for i in range(params.size()):
				if typeof(params[i]) != TYPE_STRING or params[i] == "":
					errors.append(path + ".action_params[%d]: not a non-empty string" % i)
	return errors


#FUNCTION: A record's arrival actions, as the document states them
#Params: a space or a conversation entry
#Returns: the actions, each a dictionary, in the list spelling
#Notes: What arriving at a space does is `actions`, an ordered list of
#	{action, action_params, requires?} which the game runs one after the other
#	(Game._run_actions), and a conversation entry states it the same way because an
#	entry is played as a space. The older spelling is one action in `action` and
#	`action_params`, which reads as a one-element list asking nothing - so a module
#	written before this field existed reads as it always did. The list is returned
#	by reference, since a form edits what it is given.
static func list_of(record: Dictionary) -> Array:
	var list = record.get("actions")
	if typeof(list) == TYPE_ARRAY:
		return list
	# A record stating no action states no actions. Parameters with no action beside
	#	them are read by the validator and run by nothing (ModuleDocument.
	#	_validate_actions), so they are left where they are rather than being turned
	#	into an element with no verb - which is what the game would refuse.
	if typeof(record.get("action")) != TYPE_STRING or record["action"] == "":
		return []
	var one = {"action": record["action"]}
	if record.has("action_params"):
		one["action_params"] = record["action_params"]
	return [one]


#FUNCTION: A document with every record's actions in the list spelling
#Params: the document
#Returns: the same document, each space and entry stating `actions`
#Notes: Called on the way in and on the way out, the way a container's slot count
#	is (ItemDocument._with_container_slots), so one spelling is what the toolset
#	reads, draws and writes: the two spellings of one thing, with no rule for which
#	stands, is what a document stating both is refused for. A record that already
#	states the list is left alone, and one stating neither is left alone too - a
#	space is refused for having no action by the validator, in its own words, and an
#	entry saying nothing says its words and nothing else (ShowText).
static func with_list(doc: Dictionary) -> Dictionary:
	if typeof(doc) != TYPE_DICTIONARY:
		return doc
	var regions = doc.get("regions")
	if typeof(regions) == TYPE_ARRAY:
		for region in regions:
			if typeof(region) != TYPE_DICTIONARY:
				continue
			var locations = region.get("locations")
			for location in locations if typeof(locations) == TYPE_ARRAY else []:
				if typeof(location) != TYPE_DICTIONARY:
					continue
				var spaces = location.get("spaces")
				for space in spaces if typeof(spaces) == TYPE_ARRAY else []:
					_as_list(space)
	var conversations = doc.get("conversations")
	var definitions = conversations.get("conversation_definitions") \
		if typeof(conversations) == TYPE_DICTIONARY else null
	for definition in definitions if typeof(definitions) == TYPE_ARRAY else []:
		if typeof(definition) != TYPE_DICTIONARY:
			continue
		var entries = definition.get("entries")
		for entry in entries if typeof(entries) == TYPE_ARRAY else []:
			_as_list(entry)
	return doc


# One record put into the list spelling, in place: the older single action becomes
# the one-element list it always meant, and a record already stating the list is
# left as it is.
static func _as_list(record) -> void:
	if typeof(record) != TYPE_DICTIONARY:
		return
	if typeof(record.get("actions")) == TYPE_ARRAY:
		return
	if list_of(record).empty():
		return
	record["actions"] = list_of(record)
	record.erase("action")
	record.erase("action_params")


# Whether a parameter states a whole number, which the game reads a flag as and
# which a wound has to be. A parameter is a string in the document (the schema)
# but a number is what the game keeps, and "1.5" is a flag this game has no answer
# for (ModuleDocument._is_whole_number_text).
static func whole_number_text(value) -> bool:
	var text = str(value).strip_edges()
	if text == "" or not text.is_valid_float():
		return false
	return int(float(text)) == float(text)
