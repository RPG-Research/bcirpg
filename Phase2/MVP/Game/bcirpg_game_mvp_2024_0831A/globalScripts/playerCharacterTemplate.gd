#PLAYER CHARACTER TEMPLATE:
#	Template for holding loaded/current character 

extends Resource

class_name playerCharacterTemplate

const Ability_Source := preload("res://globalScripts/Char_Ability.gd")
const Capability_Source := preload("res://globalScripts/Char_Capability.gd")
#Where the words a sheet is read by come from, as the character screen reads
#	them: the id a document stores is not the word a player reads. Named rather
#	than preloaded, and loaded on the first ask (_library): the library writes
#	this class' name in its own signatures, so a preload here would be two
#	scripts each needing the other to parse.
const GAME_LAYER_PATH := "res://globalScripts/GSP_Lookups.gd"
#The engine's own set: the fourteen values a sheet of any system is converted
#	into, and the whole of what a character of the engine's own system carries.
const BACKEND_ABILITIES = ["AG","APP", "CO","QU","MD","ST","CH","EM","IN","ME","MX","PR","RE","SD"]
#The set this character's document names as its own, and the set a document is
#	held to (CharacterDocument._validate_completeness). It is the fourteen above
#	for a character of the engine's own system, and for one read in from another
#	it is what the conversion could write of them -- fewer, where the sheet
#	states less than that system's rules read into (GSP_Lookups
#	._build_percentile_char). So it says what the sheet has rather than what the
#	engine has, and a document that names a value it does not carry is refused.
var source_backend_abilities = BACKEND_ABILITIES.duplicate()
#What the character is: every ability the system states, and the three the engine
#	derives from them (ensure_derived). A character and an opponent alike carry
#	the whole set, so a name asked for here is expected to be found.
var player_abilities = []
#What the character can do: powers, spells, skills and the like, made by the
#	character screen's panel form (UserInterface/Capability.tscn). This is the
#	optional half -- a sheet may carry none of them -- and the only part of a
#	character a document may find empty.
var player_capabilities = []

	
#FUNCTION: Every value the character carries, abilities first
#Params: None
#Returns: player_abilities and then player_capabilities, as one list
#Notes: For the readers that look a name up without caring which half it is in --
#	the conversion, a fight (PcConflictStats), an ability check -- and for the
#	sheet a player reads, which states both. The two lists are kept apart because
#	what a character *is* and what they *can do* are different things, and only
#	the second is optional; a reader that knows which it means asks for that list.
#	A name is looked up across all of it, so a character that writes its own
#	"health" is not given a second one beside it (ensure_derived).
func sheet_values() -> Array:
	return player_abilities + player_capabilities


func populate_default_character() -> void:
	for ability in source_backend_abilities:
		var current = Ability_Source.new()
		current.name = ability
		player_abilities.append(current)
	ensure_derived(true)

#FUNCTION: Give the sheet the values it derives, where it does not carry them
#Params: whether the sheet is the engine's own -- the native system's -- or a
#	system's notation written over it
#Returns: Nothing; Health, Defense and Vision are added where the sheet has no
#	value of that name, and what was added is derived from the sheet
#Notes: Health is what a conflict reads and refuses a character without
#	(PcConflictStats.find_start_problem), so every character has it whatever
#	system its sheet is written in. The conversion over a system sheet writes the
#	fourteen backend values and no derived one
#	(GSP_Lookups._build_percentile_char), so this is called after it, as it is
#	called after the sheet is read
#	(CharacterEditor._read_sheet_into_character) and after a document is applied
#	(CharacterDocument.apply).
#	A value the sheet already carries is left as it is rather than
#	recomputed: that number is the character's, and a Health below CO is a wound
#	a save written before the game kept hit points of its own wrote into the
#	sheet, which reading it back must not heal. What a play-through does to a
#	character is the save's state now and not the sheet's
#	(PcConflictStats.take_damage).
#	On a sheet that is not the engine's own, what is added is marked the way the
#	conversion marks the backend values it writes: Game_Name "NA", which says
#	engine-side rather than a row. So the sheet goes on showing the system's own
#	attributes -- the editor draws a row per ability whose Game_Name is not
#	"NA" -- and reading it back does not take these three for the system's.
func ensure_derived(engine_sheet: bool) -> void:
	if _add_ability("Health", engine_sheet):
		set_health()
	if _add_ability("Defense", engine_sheet):
		set_defense()
	_add_ability("Vision", engine_sheet)

#FUNCTION: Add an ability the sheet does not carry
#Params: the ability's name, and whether the sheet is the engine's own
#Returns: true when one was added, false when the sheet already has that name
#Notes: Matched by name and case-insensitively, the way PcConflictStats finds
#	the values it needs, so a sheet that writes its own "health" is not given a
#	second one beside it -- and looked for across the whole sheet, because the
#	name is what a fight reads and it does not ask which half it came from
#	(sheet_values).
func _add_ability(cap_name: String, engine_sheet: bool) -> bool:
	for x in sheet_values():
		if str(x.name).to_upper() == cap_name.to_upper():
			return false
	var current = Ability_Source.new()
	current.name = cap_name
	if not engine_sheet:
		current.Game_Name = "NA"
	player_abilities.append(current)
	return true

#FUNCTION: Derive Health from CO and write it into the ability
#Params: None
#Returns: Nothing
#Notes: Writes what CO comes to (_co_from_sheet) rather than asking
#	health_max() for it: a sheet read into the editor recomputes the values the
#	system derives instead of trusting them, so a Health row left over from what
#	was on the screen -- the value a roll put there -- is replaced by the value
#	the CO that is there now comes to. health_max() answers a different
#	question, and the two differ only where the sheet's own Health is above what
#	its CO states, which is a character the model does not have.
func set_health () -> void:
	for x in sheet_values():
		if x.name == "Health":
			x.score = _co_from_sheet()

#FUNCTION: The Health the character's sheet carries
#Params: None
#Returns: the score of the value named Health, 0 when the sheet has none
#Notes: This is the number the sheet states: the whole value on a character that
#	was just made, and on a character read from a save written before the game
#	kept hit points of its own, the wound that was written into the sheet. It is
#	where a play-through starts the character's hit points
#	(Game._start_character_state). Once play has begun the hit points are the
#	save's and the game asks the state, not this (PcConflictStats).
#	Looked for across the whole sheet rather than in player_abilities alone:
#	Health is written by the engine whatever the character is, but it is a name
#	like any other, and a sheet that carries its own is read here.
func health() -> int:
	for x in sheet_values():
		if str(x.name).to_upper() == "HEALTH":
			return int(x.score)
	return 0

#FUNCTION: What the sheet's CO comes to
#Params: None
#Returns: the score plus the modifier of every value named CO
#Notes: The character's own value and what is active on it, summed -- a value's
#	score is the number the character was made with and its modifier is what an
#	item or an effect adds while it is active, and the modifier goes away with
#	its source. Nothing at play writes a modifier yet.
func _co_from_sheet() -> int:
	var total = 0
	for x in sheet_values():
		if x.name == "CO":
			total = total + int(x.score) + int(x.modifier)
	return total

#FUNCTION: The most Health this character's sheet gives them
#Params: None
#Returns: what the sheet's CO comes to, and never less than the Health the
#	character carries
#Notes: This is the most the character can be brought to, asked for at the
#	moment it is needed rather than kept: Health is one value whose score is
#	the number the sheet states and nothing holds a ceiling beside it. So a level
#	that raises CO raises the ceiling while a wound stays where it is, and "how
#	far can I be healed?" is asked at the moment it matters. A character with
#	10 CO, down to 7 Health, who is raised to 12 CO and drinks a potion of 10,
#	comes to min(12, 17) = 12, not 17.
#	Never less than the Health the character carries -- matched by name and
#	case-insensitively (health()) the way PcConflictStats finds the values it
#	needs -- so a clamp against this can never take Health away. A sheet
#	carrying its own Health and no CO has no headroom rather than a ceiling below
#	the number it holds; a converted sheet carries CO, so this is CO for every
#	character the game reads in, and 0 for a sheet with neither.
#	Nothing asks for this yet: no use's effect resolves at play, so nothing
#	heals, and the clamp itself belongs where that resolver lands.
func health_max() -> int:
	#int(), because Godot 3's max() is typed as returning a float even for two
	#	whole numbers; Godot 4's maxi() is the integer one.
	return int(max(_co_from_sheet(), health()))

#FUNCTION: Derive Defense from everything the sheet says defends
#Params: None
#Returns: Nothing; the value named Defense is set to what they come to
#Notes: Summed over the whole sheet (sheet_values), which is what
#	PcConflictStats.defence_percent() does to find the same number: a character's
#	own defending values and a worn thing's are added together the same way,
#	whether the record sits in player_abilities or in player_capabilities. So a
#	sheet whose Defense box is filled in here reads the same as the number a
#	fight uses, rather than the two drifting apart. A character with no defending
#	value at all comes to 0, which is the Defense it then carries.
func set_defense () -> void:
	var def_calc = 0
	for x in sheet_values():
		if x.defend:
			def_calc = def_calc + int(x.score) + int(x.modifier)
	for x in sheet_values():
		if x.name == "Defense":
			x.score = def_calc
	
#DKM TEMP: these outputs will likely need to be expanded
#For output only:
#Defaulting to OpenD6, these can be updated via the GSP_Lookups and
#	Settings. In other settings, output B will often not be used.
var output_extras = ["Name","Profession","Quote"]
var output_labels = ["Agility","Coordination","Physique","Charisma","Intellect","Acumen"]
var output_scores_A = [0,0,0,0,0,0]
var output_A_label = "D"
#Used for multi-part game stats, like OpenD6 (default)'s #D+# format.
var is_output_B = true
var output_B_label = "+"
var output_scores_B = [0,0,0,0,0,0]


var pcText = ""

var name = ""
var profession = "NA"
var quote = "..."

#Name: id
#Use: The character's machine key and the name of its document file
#	(user://characters/<id>.json). Derived from the display name once, by the
#	editor (CharacterDocument.default_id()); the display name is free text and
#	is never a path.
var id = ""
#Name: system
#Use: The game system the sheet is defined in — the notation its numbers are
#	written in, as a module states the system its items are written in. It is
#	how the sheet is displayed and converted; nothing at play reads it as a
#	mode. Set by the editor from its system picker.
var system = ""
#Name: inventory
#Use: The item instances the character carries (ItemSchemas.md §5), owned by
#	the character. They state no placement: the character is the container.
#	What the character finds in the world is the save's (#125, #127).
var inventory = []


#The lookup layer this sheet asks for words, made once and kept: a Resource has
#	no onready, and asking per row would read the library's file once a row.
var _game_layer = null


#FUNCTION: The word a player reads for a value this sheet writes
#Params: the name the sheet writes it under -- the value's own name, or the
#	code its system's conversion gave it
#Returns: the word the character's system gives that name, or that name itself
#	when the system has none (a value the library does not name, or a system the
#	library knows nothing about)
#Notes: One reading for the sheet beside a play, the way the character screen
#	reads its rows: the name is what a document stores and what a character is
#	read back by, and the word is only what a sheet *shows*
#	(GSP_Lookups.get_ability_name). The fuller spelling -- the id, the word and
#	the format a value is written in -- is get_ability_label, which a screen with
#	a row to itself uses; a sheet states its values in one line each, so it has
#	the word alone.
func display_label(wrote) -> String:
	if wrote == null:
		return ""
	var written = str(wrote).strip_edges(true, true)
	var word = str(_library().get_ability_name(system, written)).strip_edges(true, true)
	if word == "":
		return written
	return word


#FUNCTION: The lookup layer this sheet reads its system's words from
#Params: None
#Returns: the layer, loaded on the first ask and kept after it
func _library():
	if _game_layer == null:
		_game_layer = load(GAME_LAYER_PATH).new()
	return _game_layer


#FUNCTION: The first lines of the sheet, and the play-through's own number
#Params: the hit points the character has left, or null when the character is not
#	being played (a play-through that has spent none, or no play-through at all)
#Returns: the name and profession, with the hit points under them and above the
#	values that do not change at play
#Notes: Where the play-through's hit points are stated: under the character's
#	name, so the one number a fight moves is read without hunting for it. The word
#	for them goes through display_label like every other name on the sheet, which
#	is the value a fight reads and refuses a character without ("Health",
#	playerCharacterTemplate.health()); a system that ever names it is followed.
#	The ceiling is health_max(), asked for at the moment it is written rather than
#	kept, because it is what the sheet's CO comes to: it moves with the sheet and
#	not with the play.
func _sheet_head(hit_points) -> String:
	var head = "NAME: " + str(name) + "\nPROF: " + str(profession) + "\n"
	if hit_points != null:
		head = head + display_label("Health") + ": " + str(int(hit_points)) \
			+ "/" + str(health_max()) + "\n"
	return head


#Simple print from backend percentile stats; saved to template's PC text field.
#Params: the play-through's hit points, or null when there is none to state (see
#	_sheet_head)
func to_string_perc_PC(hit_points = null) -> String:
	pcText = _sheet_head(hit_points)
	for cap in sheet_values():
		if (cap.name != null && cap.Game_toDisplay != false):
			#The Health row is the head's own line while the character is being
			#	played: the score is the whole value the hit points are read out
			#	of, so stating it beside "health/max" would say it twice.
			if hit_points != null and str(cap.name).to_upper() == "HEALTH":
				continue
			pcText = pcText + display_label(cap.name) + ": " + str(int(cap.score) + int(cap.modifier)) + "\n"
	pcText = pcText + "QUOTE: " + str(quote)
	return pcText


#Params: the play-through's hit points, or null when there is none to state (see
#	_sheet_head)
func to_string_output_PC(hit_points = null) -> String:
	pcText = _sheet_head(hit_points)
	for cap in sheet_values():
		if cap.Game_Name != null && cap.Game_Name != "NA":
			pcText = pcText + display_label(cap.Game_Name) + ": "
			if cap.Game_Raw != null:
				pcText = pcText + cap.Game_Raw
			else:
				pcText = pcText + str(int(cap.Game_Value))
				if cap.Game_Extras != null:
					pcText = pcText + "D+" + str(cap.Game_Extras)
			pcText = pcText + "\n"
	pcText = pcText + "QUOTE: " + str(quote)
	return pcText
	
#FUNCTION: A copy of one of the sheet's own values
#Params: the ability to copy
#Returns: a new Char_Ability carrying that ability's numbers
#Notes: An ability and not a capability: this is the copy the conversion makes
#	of a character's own values when it reads a system's sheet into the engine's
#	own (GSP_Lookups._build_percentile_char), and what it copies is the name and
#	the numbers -- a panel's fields (uses, recharge, a duration) belong to
#	Char_Capability and are not carried by an ability, so copying them here would
#	be setting a field this record does not have.
func duplicate_core_ability (source_ability:Char_Ability) -> Char_Ability:
	var new_ability = Ability_Source.new()
	new_ability.name = source_ability.name
	new_ability.score = source_ability.score
	new_ability.attack = source_ability.attack
	new_ability.defend = source_ability.defend
	new_ability.modifier = source_ability.modifier
	return new_ability

#FUNCTION: Empty the character of its sheet
#Params: None
#Returns: Nothing; the two lists are emptied and the named set is the engine's own
#Notes: The set goes back to the whole fourteen here rather than with the lists
#	in _clear_values, which from_dict() also calls: a document's own set is read
#	after that and must survive it. Clearing a sheet is a sheet that carries the
#	engine's set, so the narrowing a conversion makes
#	(GSP_Lookups._build_percentile_char) is undone with it -- one character's
#	conversion cannot decide what the next one is made of.
func clear_character():
	_clear_values()
	source_backend_abilities = BACKEND_ABILITIES.duplicate()


#FUNCTION: As a dictionary
#Params: None
#Returns: the sheet a save carries: this template's own values, its abilities and
#	its capabilities, each with its own fields
#Notes: Both lists are emptied by from_dict() before they are filled, so loading
#	a save onto the live singleton does not leave the old rows behind. The two are
#	written under their own keys and never merged: what a character is and what
#	they can do are read back separately (sheet_values() is for the readers that
#	do not care, and a document is not one of them).
func to_dict() -> Dictionary:
	var abilities = []
	for ability in player_abilities:
		abilities.append(ability.to_dict())
	var caps = []
	for cap in player_capabilities:
		caps.append(cap.to_dict())
	return {
		"id": id,
		"name": name,
		"profession": profession,
		"quote": quote,
		"system": system,
		"is_output_B": is_output_B,
		"output_A_label": output_A_label,
		"output_B_label": output_B_label,
		"output_extras": output_extras.duplicate(),
		"output_labels": output_labels.duplicate(),
		"output_scores_A": output_scores_A.duplicate(),
		"output_scores_B": output_scores_B.duplicate(),
		"source_backend_abilities": source_backend_abilities.duplicate(),
		"player_abilities": abilities,
		"player_capabilities": caps,
		"inventory": inventory.duplicate(true)
	}


#FUNCTION: Load a dictionary into this character
#Params: the sheet to_dict() wrote, or one like it
#Returns: Nothing; keys it does not know are ignored, absent keys keep their
#	current value
func from_dict(data: Dictionary) -> void:
	for field in ["id", "name", "profession", "quote", "system", "is_output_B",
			"output_A_label", "output_B_label"]:
		if data.has(field):
			set(field, data[field])
	for field in ["output_extras", "output_labels", "output_scores_A",
			"output_scores_B"]:
		if typeof(data.get(field)) == TYPE_ARRAY:
			set(field, data[field].duplicate())
	#The set this document names, and the engine's own where it names none -- a
	#	document written before the set meant anything here, or one written by
	#	hand. Reset rather than left, so that the narrowing a previous character's
	#	conversion made (clear_character) cannot be inherited by a document that
	#	did not ask for it.
	source_backend_abilities = BACKEND_ABILITIES.duplicate()
	if typeof(data.get("source_backend_abilities")) == TYPE_ARRAY:
		source_backend_abilities = data["source_backend_abilities"].duplicate()
	if typeof(data.get("inventory")) == TYPE_ARRAY:
		inventory = data["inventory"].duplicate(true)
	else:
		inventory = []
	_clear_values()
	var abilities = data.get("player_abilities")
	if typeof(abilities) == TYPE_ARRAY:
		for record in abilities:
			if typeof(record) != TYPE_DICTIONARY:
				continue
			var ability = Ability_Source.new()
			ability.from_dict(record)
			player_abilities.append(ability)
	var caps = data.get("player_capabilities")
	if typeof(caps) == TYPE_ARRAY:
		for record in caps:
			if typeof(record) != TYPE_DICTIONARY:
				continue
			var cap = Capability_Source.new()
			cap.from_dict(record)
			player_capabilities.append(cap)


#FUNCTION: Empty both lists of values (internal)
#Params: None
#Returns: Nothing
#Notes: What from_dict() and clear_character() both do before a sheet is read in,
#	so the two spell it once. Only the lists: a character's name, system and
#	carried things are the sheet's own and are set by what reads them.
func _clear_values() -> void:
	player_abilities.clear()
	player_capabilities.clear()

#Simple print the values in output; saved to template's PC text field.
#func to_string_output_PC() -> String:
#	pcText = "NAME: " + name + "\nPROF: " + profession + "\nQUOTE: " + quote + "\n"
#	var i = 0
#	for out_label in output_labels:
#		if output_scores_A.size() > i:
#			pcText = pcText + out_label + str(output_scores_A[i])
#		if is_output_B:
#			pcText = pcText + output_A_label
#			if(output_scores_B.size() > i && output_scores_B[i] != 0):
#				pcText = pcText + " " + output_B_label + str(output_scores_B[i])
#		pcText = pcText + "\n" 
#		i = i+1
#	return pcText
