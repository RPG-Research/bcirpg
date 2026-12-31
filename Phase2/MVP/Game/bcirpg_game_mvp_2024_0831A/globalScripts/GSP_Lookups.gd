#DKM TEMP: placeholder for class related to game system lookups
#Methods here will take in player sheet and return the player sheet to output (string)
#Will handle going out and accessing the storage information

class_name Game_System_Layer

var game_dictionary
var library_path = "res://_userFiles/GSP_test.json"
var global_path_prefix = "res://globalScripts/"
var conversion_file_path = ""
#const Conversion_Source := preload("res://globalScripts/Convert_OPEND6.gd")
var game_options_label = "GAMES"
#The English name of each system in the options list, keyed by the same ids. An
#	id is what a document stores; a name is only what a screen shows.
var game_names_label = "SYSTEM_NAMES"
#Each system's abilities: the English word for each, the format a value is written
#	in, and the rule that generates one. Keyed by the same ids.
var system_sheets_label = "SYSTEM_SHEETS"
#Default is OpenD6
var game_system_used = "OPEND6"
var conversion_class = ""

#DKM TEMP: will search for Convert_{game_system_used} code in globals, and use percent if not found?
#	This will be used to get the output labels, output scores, and run ability conversions each way.
#func test() ->void:
#	Conversion_Source.print_HW()


#FUNCTION character sheet converter
#Params: the game we've selected, a char template (source char sheet), and if this is input. 
#	Otherwise output
#Returns: updated pc template, with either percentile abilities, or output fields set per this game system 
#	and the boolean direction indicated
func char_sheet_converter (game:String, source_char:playerCharacterTemplate, char_in:bool)->playerCharacterTemplate:
	if access_library() && game_dictionary[game_options_label].has(game):
		game_system_used = game
		if char_in:
			return _build_percentile_char(source_char)
		else:
			return _build_output_char(source_char) 
	else:
		return source_char

#FUNCTION build percentile character
#Params: the source char
#Returns: updated char sheet, with ability scores updated and the backend set it
#	was converted into named (source_backend_abilities)
#Notes: Assumes library can be accessed, game_dictionary has been
#	already written, and game system noted. Returns both ability score sets in the after/output char
func _build_percentile_char (source_char:playerCharacterTemplate)->playerCharacterTemplate:
	#Prior method
	#if source_char.output_labels.size() > 0 && source_char.output_labels.size() == source_char.output_scores_A.size():
	if source_char.player_abilities.size() > 0:
		get_conversion_rules()
		var ability_match_dict = conversion_class.get_ability_match()
		#The backend values this conversion writes, in the order its rules read
		#	them: what the character's document is left naming, so a sheet that
		#	states less than those rules read into it names the set it actually
		#	carries (playerCharacterTemplate.source_backend_abilities,
		#	CharacterDocument._validate_completeness).
		var backend_written = []
		for key_perc_ab in ability_match_dict:
			var target_ab_1 =""
			var target_ab_2 =""
			var target_ab = ability_match_dict[key_perc_ab].get_slice("|", 0)
			var funct = ability_match_dict[key_perc_ab].get_slice("|", 1)
			#print("TEMP: I'm looking for: " + target_ab + "; to convert to: " + key_perc_ab + "; using function: " + funct)
			#For complex conversions, split needed abilities:
			if "/" in target_ab:
					target_ab_1 = target_ab.get_slice("/", 0)
					target_ab_2 = target_ab.get_slice("/", 1)
			#Now iterate and find the abilities for conversion. The sheet's own
			#	rows and the backend values the conversion makes of them are both
			#	abilities -- what the character is -- so they are read from and
			#	written to player_abilities. A capability is not converted and is
			#	not read here: a spell is no notation of any system's, and a name
			#	one happened to share with a row of the sheet would otherwise be
			#	taken for it.
			for player_cap in source_char.player_abilities:
				#For abilities added as additional:
				if(player_cap.Game_Name == null):
					player_cap.Game_Name = player_cap.name
					if(player_cap.Game_Raw == null):
						player_cap.Game_Raw = str(player_cap.score)
					var backendCap = source_char.duplicate_core_ability(player_cap)
					backendCap.score = conversion_class.FUNC_1(player_cap.Game_Raw)
					backendCap.Game_Name = "NA"
					source_char.player_abilities.append(backendCap)
					player_cap.Game_toDisplay = false
				if(player_cap.Game_Name.length() >0 && player_cap.Game_Name.strip_edges(true,true).to_upper() == target_ab.strip_edges(true,true).to_upper()):
					if (funct.strip_edges(true,true).to_upper() == "FUNC_1"):
						var backendCap = source_char.Ability_Source.new()
						backendCap.score = conversion_class.FUNC_1(player_cap.Game_Raw)
						backendCap.name = key_perc_ab.strip_edges(true,true).to_upper()
						backendCap.Game_Name = "NA"
						source_char.player_abilities.append(backendCap)
						player_cap.Game_toDisplay = false
						if not backend_written.has(backendCap.name):
							backend_written.append(backendCap.name)
				#For 2 parters, preserve the first and go get the second:
				elif(player_cap.Game_Name.length() >0 && player_cap.Game_Name.strip_edges(true,true).to_upper() == target_ab_1.strip_edges(true,true).to_upper() && (funct.strip_edges(true,true).to_upper() == "FUNC_2")):
					var conversion_source1 = player_cap.Game_Raw
					for player_cap2 in source_char.player_abilities:
						if(player_cap2.Game_Name.length() >0 && player_cap2.Game_Name.strip_edges(true,true).to_upper() == target_ab_2.strip_edges(true,true).to_upper()):
							var backendCap = source_char.Ability_Source.new()
							backendCap.score = conversion_class.FUNC_2(conversion_source1, player_cap2.Game_Raw)
							backendCap.name = key_perc_ab.strip_edges(true,true).to_upper()
							backendCap.Game_Name = "NA"
							source_char.player_abilities.append(backendCap)
							player_cap2.Game_toDisplay = false
							if not backend_written.has(backendCap.name):
								backend_written.append(backendCap.name)
		#The set the character's document names is the set this conversion wrote.
		#	A character of another system is kept as the backend values its sheet
		#	was read as, and a sheet that states four of its system's attributes
		#	is four of the fourteen rather than fourteen it does not carry: the
		#	document would otherwise name values no one wrote, and be refused for
		#	them (CharacterDocument._validate_completeness).
		source_char.source_backend_abilities = backend_written
	return source_char
	
#FUNCTION build output character
#Params: the source (percentile)
#Returns: the updated char sheet, with output fields written as needed
#Notes: Assumes library can be accessed, game_dictionary has been
#	already written, and game system noted. As above, returns both ability score sets in the after/output char
func _build_output_char (source_char:playerCharacterTemplate)->playerCharacterTemplate:
	return source_char


#FUNCTION Access Library
#Params: None now
#Returns: Successful connection or not
#Notes: This is a placeholder for whatever we're going to need to establish connection to go to the 
#	library on the server. As we are temporarily working from a JSON test, this is a local file 
#	within our built-in "user files." These populate our member variable for lookups. 
func access_library() -> bool:
	var file = File.new()
	var error = file.open(library_path, file.READ)
	if error != OK:
		print("Error accessing genre library ", error)
		return false
	else:
		game_dictionary = parse_json(file.get_as_text())
		return true
		

#FUNCTION: Get Game Options
#Params: None 
#Returns: Array containing game systems from library or empty
#Notes: None
func get_game_options() ->Array:
	var games = [];
	if(access_library()):
		for g in game_dictionary[game_options_label]:
			games.append(g)
		return games
	else:
		return games
	
#FUNCTION: Get a Game System's Name
#Params: the system's id, as the library's options list spells it
#Returns: the English name the library gives it, or "" when it has none
#Notes: The id is what a document stores; this is only what a screen shows. A
#	system the library has no name for has no name, and its id stands in for one,
#	which is the notation a character written in it is written in.
func get_game_name(game:String) ->String:
	if(access_library() && game_dictionary.has(game_names_label)):
		return str(game_dictionary[game_names_label].get(game, ""))
	else:
		return ""


#FUNCTION: A Game System as a Row Says It
#Params: the system's id
#Returns: the name the library gives it, or the id when it has none
#Notes: What a list row says about the sheet a character is written in. A row has
#	no room to say the id as well; the picker that offers the choice says both.
func get_game_shown(game:String) ->String:
	var name = get_game_name(game)
	if name == "":
		return str(game)
	return name


#FUNCTION: Get a Game System's Label
#Params: the system's id
#Returns: the id and its name together, or the id alone when it has no name
#Notes: One spelling for every screen that names a system, so that the notation a
#	sheet is written in and the thing a player calls it are never two answers
func get_game_label(game:String) ->String:
	var name = get_game_name(game)
	if name == "":
		return str(game)
	return str(game) + "  —  " + name


#FUNCTION: A System's Sheet Facts (internal)
#Params: the system's id
#Returns: the library's record for it, or {} when the library has none
#Notes: The per-system record a row is built from: the English word for each
#	ability, the format a value is written in, the rule that generates one, and
#	the makings of a character in that system -- its professions, and the parts a
#	name is assembled from.
func _system_sheet(game:String) ->Dictionary:
	if access_library() && game_dictionary.has(system_sheets_label):
		var sheet = game_dictionary[system_sheets_label].get(game)
		if typeof(sheet) == TYPE_DICTIONARY:
			return sheet
	return {}


#FUNCTION: Get an Ability's Name
#Params: the system's id and the ability's id, as the sheet spells it
#Returns: the English word the library gives it, or "" when it has none
#Notes: The id is what a document stores and what a sheet is read back by; the
#	word is only what a row shows, the same rule as a system's own name.
func get_ability_name(game:String, ability:String) ->String:
	var sheet = _system_sheet(game)
	if sheet.empty() || typeof(sheet.get("abilities")) != TYPE_DICTIONARY:
		return ""
	return str(sheet["abilities"].get(str(ability).strip_edges(true,true).to_upper(), ""))


#FUNCTION: Get the Format a System's Values Are Written In
#Params: the system's id
#Returns: the format the library states ("1-20", "#D+#", "0-99"), or ""
#Notes: What a value in this system looks like, which is the system's rather than
#	any one ability's: a BFRPG sheet's values are all plain numbers.
func get_ability_format(game:String) ->String:
	var sheet = _system_sheet(game)
	if sheet.empty():
		return ""
	return str(sheet.get("format", ""))


#FUNCTION: Get the Rule That Generates an Ability's Value
#Params: the system's id and the ability's id
#Returns: the rule in the notation the roller takes -- one die per entry, as a
#	module writes its dice ("D6,D6,D6", "D10,D10") -- or "" when there is none
#Notes: The rule is the system's, not the ability's: a BFRPG sheet rolls three d6
#	for any of its six, and a percentile sheet rolls its two d10s for any of its
#	fourteen. A row the library does not name is not rolled at all -- a foreign
#	column, or a value a sheet derives rather than enters (a percentile sheet's
#	Health, which is read off CO), has no rule to run.
func get_ability_roll(game:String, ability:String) ->String:
	var sheet = _system_sheet(game)
	if sheet.empty() || get_ability_name(game, ability) == "":
		return ""
	return str(sheet.get("roll", ""))


#FUNCTION: Get the Pool a System Deals Out for Its Abilities
#Params: the system's id
#Returns: {"dice", "floor", "ceiling", "die"} -- the dice the system fixes for
#	the whole sheet, the least and the most any one ability may take, and the
#	faces of the die it hands out -- or {} when the system fixes no pool
#Notes: The other kind of generation rule, and the character-level one: a system
#	that fixes a pool deals it across its abilities rather than rolling each row,
#	so the numbers are the system's the way a per-row rule is -- OpenD6 hands out
#	eighteen dice for six attributes, no attribute below 1D or above 5D, and its
#	dice are the d6 the D in "3D" means. The dealing is the same for any system
#	that fixes one (Character_Roller). A system that rolls each row itself has no
#	pool and no entry here: BFRPG rolls three d6 per ability, which is a rule and
#	not a pool.
func get_attribute_pool(game:String) ->Dictionary:
	var sheet = _system_sheet(game)
	if sheet.empty() || typeof(sheet.get("generation")) != TYPE_DICTIONARY:
		return {}
	var pool = sheet["generation"].get("attribute_pool")
	if typeof(pool) != TYPE_DICTIONARY:
		return {}
	return pool


#FUNCTION: Get the Professions a System's Characters Take
#Params: the system's id
#Returns: the list the library keeps for it, or [] when it keeps none
#Notes: What a character of this system is -- a BFRPG one is a Fighter or a
#	Cleric. The game writes the value; the library is where the set of them
#	lives, so a rolled character takes one of the system's own.
func get_professions(game:String) ->Array:
	var sheet = _system_sheet(game)
	if sheet.empty() || typeof(sheet.get("professions")) != TYPE_ARRAY:
		return []
	return sheet["professions"]


#FUNCTION: Get the Parts a System's Names Are Made Of
#Params: the system's id
#Returns: {"given_start": [...], "given_end": [...], "family_start": [...],
#	"family_end": [...]}, or {} when the library keeps none
#Notes: A name is assembled rather than listed: one part from each of the four
#	lists, given name first. The parts are the system's own -- a percentile
#	character is named from a different well than a BFRPG one, even where the
#	two lists happen to agree today.
func get_name_parts(game:String) ->Dictionary:
	var sheet = _system_sheet(game)
	if sheet.empty() || typeof(sheet.get("name_parts")) != TYPE_DICTIONARY:
		return {}
	return sheet["name_parts"]


#FUNCTION: An Ability as a Row Says It
#Params: the system's id, the ability's id, and the value this row is written in
#	when it has one ("3D+0"), or "" for a row that shows the format instead
#Returns: "STR (Strength)  —  1-20", or the id alone when the library has no word
#	for it
#Notes: One spelling for every screen that shows an ability, as get_game_label is
#	for a system: the id a document stores, the word a player reads, and the
#	format a value is written in. An id the library does not name is the whole
#	row: a foreign column another table's sheet carries, or a value a sheet
#	derives rather than enters, is not written in this system's format.
#	A row that already carries its own value in that notation states the value
#	rather than the format (the third parameter): the format is what a value that
#	has still to be entered is written in, and "3D+0" is what this row's dice are.
func get_ability_label(game:String, ability:String, notation:String = "") ->String:
	var id = str(ability).strip_edges(true,true).to_upper()
	var word = get_ability_name(game, id)
	if word == "":
		return id
	var says = id + " (" + word + ")"
	var written = notation if notation != "" else get_ability_format(game)
	if written != "":
		says = says + "  —  " + written
	return says


#FUNCTION: Get Conversion Rules
#Params: None
#Returns: Makes connection to conversion (TBD)
#Notes: None
func get_conversion_rules() ->void:
	var rules_test = "";
	conversion_file_path = global_path_prefix + "Convert_" + game_system_used + ".gd"
	
	# unfortunately, the check below breaks on browser, so we'll skip it
	if OS.has_feature('JavaScript'):
		var Conversion_Class := load(conversion_file_path)
		conversion_class = Conversion_Class.new()
	else:
		var file = File.new()
		var error = file.open(conversion_file_path, file.READ)
		if error != OK:
			print("Error finding conversion rules in library ", error)
		else:
			var Conversion_Class := load(conversion_file_path)
			conversion_class = Conversion_Class.new()
		
#FUNCTION: Get Ability Scores
#Params: None 
#Returns: Makes connection to conversion (TBD)
#Notes: None
func get_game_abilities(game:String) ->Array:
	if access_library() && game_dictionary[game_options_label].has(game):
		game_system_used = game
	get_conversion_rules()
	return (conversion_class.get_system_abilities())
	
func get_game_input_type(game:String) ->String:
	if access_library() && game_dictionary[game_options_label].has(game):
		game_system_used = game
	get_conversion_rules()
	return (conversion_class.get_system_input_type())
	
