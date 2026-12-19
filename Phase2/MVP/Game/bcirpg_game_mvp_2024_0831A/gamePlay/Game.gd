#GAME: 
# Controls output space, loading descriptions and options for each locale and 
#	appending to the history array.

extends Control

#GAL is to hold instantiated Genre_Layer
const Genre_Layer := preload("res://globalScripts/GAL_Lookups.gd")
onready var GAL = Genre_Layer.new()
var generics_flag = "**"
var generics_word_header = "/"

#Reads and checks the module document the toolset writes (ModuleSchemas.md).
const ModuleDocument = preload("res://gamePlay/ModuleDocument.gd")
#Reads and checks the save document (#127, Documentation/SaveSchema.md).
const GameSave = preload("res://gamePlay/GameSave.gd")
#Reads and checks the character document (Documentation/CharacterSchema.md).
const CharacterDocument = preload("res://gamePlay/CharacterDocument.gd")
#Fills in the tokens a module names the character with, and the genre's words.
const ModuleText = preload("res://gamePlay/ModuleText.gd")

#Source for module file: the module document, as the toolset saves it.
#export(String, FILE, "*.json") var module_file_path:String
#DKM TEMP:
var module_file_path = "res://_userFiles/Module_Demo_003_Loc.json"
#DKM TEMP: the XML loader is kept as a fallback for modules written in that format.
var module_file_path_xml = "res://_userFiles/Module_Demo_003_Loc.xml"

onready var history_source = get_node("/root/History").historyScreensSingleton
onready var settings = get_node("/root/GlobalSaveInstance").settingsInstance

#Abstract class we instance when wanted in game as child of HistoryReference
const TextOutput = preload("res://UserInterface/Response.tscn")
const InputResponse = preload("res://UserInterface/InputResponse.tscn")
const OptionOutput = preload("res://UserInterface/Option.tscn")

onready var current_text = $Background/MarginContainer/Rows/GameInfo/CurrentText
onready var options_container = $Background/MarginContainer/Rows/InputArea/ScrollContainer/OptionsContainer
onready var pSingleton = get_node("/root/PlayerCharacter")
onready var charSheet = $Con_charSheet/MarginContainer/VBoxContainer/CharacterSheet

#Ability_Checker are used as passed by module and return Check_Results
const Ability_Checker_Source := preload("res://globalScripts/game_abilitychecks.gd")
onready var Ability_Checker = Ability_Checker_Source.new()

#Conflict system (d20; original design by Ning, PR #86). The session classes in
#	gamePlay/conflict/ own all conflict state. Game only starts a session for the
#	StartSimpleConflict / StartExtendedConflict module actions, forwards the
#	"CONFLICT:" option presses to it, and returns to the module when it finishes.
const Conflict_Rules_Source := preload("res://globalScripts/ConflictManagerD20.gd")
const Pc_Conflict_Stats_Source := preload("res://gamePlay/conflict/PcConflictStats.gd")
const Conflict_Session_Source := preload("res://gamePlay/conflict/ConflictSession.gd")
const Simple_Conflict_Source := preload("res://gamePlay/conflict/SimpleConflict.gd")
const Extended_Conflict_Source := preload("res://gamePlay/conflict/ExtendedConflict.gd")
#Name: active_conflict
#Use: the running ConflictSession, or null when no conflict is in progress.
var active_conflict = null

#Name: nodeArray
#Use: Contains Locales of type SPACE for current location of the party in the game.
#	Location instance, instantiated from the UserInterface/Location.gd script.
var nodeArray
#Name: regionsArray
#Use: Contains Locales of type REGION, outermost Location level in the hierarchy. 
#	Regions contain Locations, which contain Spaces.
#	Each array item is a Location instance, instantiated from the UserInterface/Location.gd script.
var regionsArray

#Name: current_region, current_location, current_space
#Use: Where the character is, for the save (#127). current_space is the space
#	whose text and options are on screen.
var current_region = null
var current_location = null
var current_space = null

#Name: instances
#Use: The item instances the save owns (#127), in the shape ItemSchemas.md §5
#	defines. Empty until #125 creates them; carried through save and load as-is.
var instances = []

#Name: loaded_module
#Use: {id, path, version} of the module document this game is playing, written
#	into every save so the save can name its module (#129).
var loaded_module = {}

#Name: game_genre
#Use: The genre this game is being played in, used by flags_fix() to substitute
#	the module's generics. It belongs to the game, not to the player: it is
#	chosen when the game starts (PlayerSelection) or restored from a save, so a
#	multiplayer session and a loaded game read the same way for everyone.
#	Player settings only supply the default for a new game.
var game_genre = ""

#Name: played_player
#Use: Who is at the keyboard for this play-through, {name, risk_threshold},
#	recorded in the session's history and in the save. Like the genre it follows
#	the save when one is loaded, so a play-through keeps the statement it began
#	under; the player's settings supply it for a new game. It changes no rule.
var played_player = {}

func _ready() -> void:
	theme=load(settings.themeFile)
	GlobalSaveInstance.load_fontSize(theme)
	played_player = player_settings()

	#Sets a default button to grab focus
	#Node Builders should override this by setting the focused button to the first selectable option
	$Background/MarginContainer/Rows/ItemList/But_MoreOptions.grab_focus()

	#DKM TEMP: note the JSON builder now reads the module document, and like the XML
	#	builder implements the hierarchy of regions, locations and spaces and returns
	#	the starting location's spaces. The XML loader and the XML file are kept as
	#	the fallback for modules written in XML.

	#A saved game names its module and its genre; a new game uses the ones
	#chosen on Player Selection, or the player's settings as defaults.
	var game_singleton = get_node("/root/GameCurrent")
	game_genre = settings.genre_selection
	if game_singleton.pending_genre != "":
		game_genre = game_singleton.pending_genre
	game_singleton.pending_genre = ""
	if game_singleton.pending_save_path != "":
		var save_path = game_singleton.pending_save_path
		game_singleton.pending_save_path = ""
		load_game_save(save_path)
	else:
		if game_singleton.pending_module_path != "":
			module_file_path = game_singleton.pending_module_path
			game_singleton.pending_module_path = ""
		nodeArray = runJSON_NodeBuilder(module_file_path)
		#nodeArray = runXML_NodeBuilder(module_file_path_xml)
	
	current_text.show()
	#Load character sheet: the character's own system says how the sheet is
	#	shown, not the player's setting (#127's rule for the genre's sibling
	#	axis). A character without one — made before the document existed, or a
	#	bare singleton — takes the setting here and keeps it, so the sheet it is
	#	displayed in is the sheet it will be saved in.
	if pSingleton.pc.system == "":
		pSingleton.pc.system = settings.game_selection
	if pSingleton.pc.id == "":
		pSingleton.pc.id = CharacterDocument.default_id(pSingleton.pc.name)
	if (pSingleton.pc.system == "BCIRPG_PERCENTILE"):
		pSingleton.pc.to_string_perc_PC()
	else:
		pSingleton.pc.to_string_output_PC()
	charSheet.text = pSingleton.pc.pcText
	_record_player_settings()

	#var testWords = GAL.genrify(settings.Genre_Option.keys()[settings.genre_selection],"boat")
	#print("Sent test word of boat," + " and genre of " + settings.Genre_Option.keys()[settings.genre_selection] + "and got back: " + testWords)
	


#Locales are Nodes that are never added to the tree, so they must be freed by
#	hand. PREDELETE rather than _exit_tree, because MoreOptions removes this
#	scene from the tree and adds it back later.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if regionsArray != null:
			for region in regionsArray:
				free_locale_tree(region)
		#Both builders keep their spaces in regionsArray; this covers a run
		#	that never built one.
		elif nodeArray != null:
			for space in nodeArray:
				free_locale_tree(space)

#FUNCTION: Free Locale Tree
#Params: a Locale
#Returns: Nothing
#Notes: Frees the Locale and every Locale it contains.
func free_locale_tree(locale: Locale) -> void:
	for sub_locale in locale.contained_subLocations:
		free_locale_tree(sub_locale)
	locale.free()


#FUNCTION Load XML Demo
#Params: File path to the location of the XML file
#Returns: Array of all game regions
#Notes: This is the XML version of the prior, JSON version to build the game provided source module material. 
#	Builds an array of Location of type REGION, the outermost layer on the location hierarchy, with all contained 
#	Locations and all contained Spaces. At this time there is no support for a separate layer of type of Scene, 
#	though this can be added as desired. 
func loadXMLDemo(filepath:String)->Array:
	
	#Array to hold all regions for the module (of type Location)
	var regions_XML = []
	#To hold our current Region node
	var newNode
	
	var parser_ext = XMLParser.new()
	var error = parser_ext.open(filepath)
	if error != OK:
		print("Error opening XML file ", error)
		return regions_XML

	#Region iterator
	var i=0

	while parser_ext.read() == OK:
		if parser_ext.get_node_type() == XMLParser.NODE_ELEMENT:
			var node_name = parser_ext.get_node_name()
		
			if node_name.strip_edges(true,true).to_upper() == "REGION":
				newNode = Locale.new()
				newNode.locale_type = node_name.strip_edges(true,true).to_upper()
				
				while parser_ext.read() == OK:
					if parser_ext.get_node_type() == XMLParser.NODE_ELEMENT:
						var child_node_name_raw = parser_ext.get_node_name().strip_edges(true,true).to_upper()
						var child_node_name = child_node_name_raw
						match child_node_name:
							"NAME":
								parser_ext.read()
								if parser_ext.get_node_type() == XMLParser.NODE_TEXT:	
									var id_node_data = parser_ext.get_node_data()							
									newNode.locale_name = id_node_data.strip_edges(true,true)
							"DESCRIPTION":
								parser_ext.read()
								if parser_ext.get_node_type() == XMLParser.NODE_TEXT:	
									var id_node_data = parser_ext.get_node_data()							
									newNode.locale_description = id_node_data.strip_edges(true,true)	
							"LOCATION":
								var locationNode = loadLocationNode(parser_ext)
								newNode.contained_subLocations.append(locationNode)		
					elif parser_ext.get_node_type() == XMLParser.NODE_ELEMENT_END && parser_ext.get_node_name().strip_edges(true,true).to_upper() == "REGION":
						#print ("End of region found")
						regions_XML.append(newNode)
						i = i+1
						break
				
	return regions_XML


#FUNCTION Load Location Node
#Params: Currently validated XML parser
#Returns: A new Locale of type LOCATION, with name and description and contained children
#Notes: This calls the space node creator as needed; also bubbles up starting location if found in the spaces contained
func loadLocationNode(parser:XMLParser)->Locale:
	var newLocationNode = Locale.new()
	#Our spaces per location node iterator
	var j=0
	while parser.read() == OK:
		if parser.get_node_type() == XMLParser.NODE_ELEMENT:
			var loc_child_node_name_raw = parser.get_node_name().strip_edges(true,true).to_upper()
			var loc_child_node_name = loc_child_node_name_raw
			match loc_child_node_name:
				"NAME":
					parser.read()
					if parser.get_node_type() == XMLParser.NODE_TEXT:	
						var loc_id_node_data = parser.get_node_data()							
						newLocationNode.locale_name = loc_id_node_data.strip_edges(true,true)
				"DESCRIPTION":
					parser.read()
					if parser.get_node_type() == XMLParser.NODE_TEXT:	
						var loc_id_node_data = parser.get_node_data()							
						newLocationNode.locale_description = loc_id_node_data.strip_edges(true,true)	
				"SPACE":
					var spaceNode = loadGameNode(parser)
					#Starting locale is set to the specific space node, but the location that holds this node will also be flagged.
					if spaceNode.is_starting_locale == true:
						newLocationNode.is_starting_locale = true
					newLocationNode.contained_subLocations.append(spaceNode)
				
		elif parser.get_node_type() == XMLParser.NODE_ELEMENT_END && parser.get_node_name().strip_edges(true,true).to_upper() == "LOCATION":
			#print ("End of location " + newLocationNode.locale_name + " found")
			break
			
	return newLocationNode


#FUNCTION Load Game Node
#Params: currently validated XML parser
#Returns: A new Locale of type SPACE, with elements (ID, action, options and options labels) contained
#Notes:
func loadGameNode(parser:XMLParser)->Locale:
	var node_name = parser.get_node_name()
	var spaceNode = Locale.new()
	spaceNode.locale_type = "SPACE"

	while parser.read() == OK:
		if parser.get_node_type() == XMLParser.NODE_ELEMENT:
			var child_node_name_raw = parser.get_node_name().strip_edges(true,true).to_upper()
			var child_node_name = child_node_name_raw
			
			#print("TEMP: debug child name: " + child_node_name)
			
			#DKM TEMP/TODO: Note that the code currently expects an even number of labels and go-tos, 
			#		and in the correct order. Ideally we split on the underscore, match the numbers
			#		and handle cases of mismatches (by number mismatch or failure to match numbers of 
			#		labels with numbers of gotos. But for now works as JSON version did.
			#		I'm using the child_node_name_raw to preserve the full name with suffix number if we 
			#		want to use.
			#		NOTE: XMLParser throws errors on get node name and type if not within the expected
			#			type; these are being checked against in the match after read, but not output.
			#
			if "OPTION_LABELS" in child_node_name_raw:
				child_node_name = "OPTION_LABELS"
			elif "OPTION_GOTOS" in child_node_name_raw:
				child_node_name = "OPTION_GOTOS"
			match child_node_name:
				"ID":
					parser.read()
					if parser.get_node_type() == XMLParser.NODE_TEXT:								
						var id_node_data = parser.get_node_data()
						#print("Found Id named: " + id_node_data)
						spaceNode.locale_name = id_node_data.strip_edges(true,true)
				"START":
					parser.read()
					if (parser.get_node_type() == XMLParser.NODE_TEXT) && (parser.get_node_data().strip_edges(true,true).to_upper() == "TRUE"):								
						#print("Found Starting place!")
						spaceNode.is_starting_locale  = true					
				"ACTION":
					parser.read()
					if parser.get_node_type() == XMLParser.NODE_TEXT:								
						var action_node_data = parser.get_node_data()
						#print("Found Action named: " + action_node_data)
						spaceNode.locale_action  = action_node_data.strip_edges(true,true)
				"TEXT":
					parser.read()
					if parser.get_node_type() == XMLParser.NODE_TEXT:								
						var descr_node_data = parser.get_node_data()
						spaceNode.locale_description  = descr_node_data.strip_edges(true,true)
				"OPTION_LABELS":
					parser.read()
					if parser.get_node_type() == XMLParser.NODE_TEXT:								
						var action_node_data = parser.get_node_data()
						spaceNode.options_array.append(action_node_data.strip_edges(true,true))
					
				"OPTION_GOTOS":
					parser.read()
					if parser.get_node_type() == XMLParser.NODE_TEXT:								
						var action_node_data = parser.get_node_data()
						spaceNode.destinations_array.append(action_node_data.strip_edges(true,true))
						
				"A_PARAMS":
					parser.read()
					if parser.get_node_type() == XMLParser.NODE_TEXT:
						var action_node_data = parser.get_node_data()
						spaceNode.locale_action_params.append(action_node_data.strip_edges(true,true))
		elif parser.get_node_type() == XMLParser.NODE_ELEMENT_END && parser.get_node_name().strip_edges(true,true).to_upper() == "SPACE":
			#print ("End of space " + spaceNode.locale_name + " found")
			break

	return spaceNode

#FUNCTION Find Starting Space Node
#Params: regions XML array: array of all game regions (outermost location level)
#Returns: XML of the contained sublocations for a location holding the starting node
#Notes: This helper function iterates the built regions and returns the contained sublocations from the Location level 
#	area that contains the starting space flagged.
func findStartingSpaceNode(regions:Array)->Array:
	var startingSpaces_XML = []
	if regions.size() < 1:
		return startingSpaces_XML
	else:
		for x in regions:
			#Location level
			for y in x.contained_subLocations:
				if y.is_starting_locale == true:
					startingSpaces_XML = y.contained_subLocations
	
	return startingSpaces_XML
	
#FUNCTION: Run XML Node Builder
#Params: File path to the location of the XML file
#Returns: Array of Locales of type SPACE that contain the isStartingLocale node. 
#Notes: This is a wrapper function to load from the XML. It begins with initial
#	option loading, and finds the starting place, populating the global Regions 
#	Array so it may be accessed for changing regions.
func runXML_NodeBuilder(module_file_path:String)->Array:
	regionsArray = loadXMLDemo(module_file_path_xml) 
	var nodeArray_XML = findStartingSpaceNode(regionsArray)
	create_response(nodeArray_XML[0].locale_description)
	#DKM TEMP: another that needs to be broken out when ready:
	clear_prior_options()
	var i = 0
	for option in nodeArray_XML[0].options_array:
		var destArr = nodeArray_XML[0].destinations_array
		create_option(option, destArr[i])
		i = i+1
	focus_first_option()
	return nodeArray_XML


#FUNCTION: Run JSON Node Builder
#Params: File path to the module document
#Returns: Array of Locales of type SPACE for the starting location, or [] when
#	the document cannot be used
#Notes: The wrapper for loading a module document (ModuleSchemas.md). The reader
#	builds the same graph the XML loader builds, so nodeArray and regionsArray
#	mean the same thing whichever format the module came from. A document that is
#	missing or malformed says why, in the output and in the console, and loads
#	nothing: there is then no option to press, so play stops at the message.
func runJSON_NodeBuilder(module_file_path:String)->Array:
	var read = ModuleDocument.load_path(module_file_path)
	if not read.ok:
		return _module_load_failed(module_file_path, read.errors)
	regionsArray = ModuleDocument.build_regions(read.doc)
	loaded_module = _module_info(read.doc, module_file_path)
	var nodeArray_JSON = ModuleDocument.starting_spaces(regionsArray)
	if nodeArray_JSON.empty():
		return _module_load_failed(module_file_path, ["no location holds the starting space"])
	var start = nodeArray_JSON[0]
	var location = _location_holding(start)
	_set_place(_region_holding(location), location, nodeArray_JSON)
	show_space(start)
	return nodeArray_JSON


#FUNCTION: Show a space
#Params: the space's Locale
#Returns: Nothing
#Notes: The render-only path. Actions are dispatched by change_node() before
#	it calls this, so restoring a save on an action space (a die roll, a
#	conflict test) shows that space again instead of running the action.
func show_space(space: Locale) -> void:
	current_space = space
	create_response(space.locale_description)
	clear_prior_options()
	for i in range(space.options_array.size()):
		if i < space.destinations_array.size():
			create_option(space.options_array[i], space.destinations_array[i])
	focus_first_option()


#FUNCTION: Set the current place
#Params: the region, the location, and that location's spaces
#Returns: Nothing
#Notes: nodeArray is what the game addresses by id, so it must be the spaces of
#	the location the character is in: after a ChangeLocation, the destination's,
#	not the starting location's.
func _set_place(region, location, spaces: Array) -> void:
	current_region = region
	current_location = location
	nodeArray = spaces


#FUNCTION: The module reference a save carries
#Params: the parsed document and the path it came from
#Returns: {id, path, version}
#Notes: The id is the document's own `module` key (#129); a document without
#	one falls back to its file name, the way the toolset derives it.
func _module_info(doc: Dictionary, path: String) -> Dictionary:
	var id = str(doc.get("module", ""))
	if id == "":
		id = path.get_file().get_basename()
	return {"id": id, "path": path, "version": str(doc.get("version", ""))}


func _region_holding(location):
	for region in regionsArray:
		for loc in region.contained_subLocations:
			if loc == location:
				return region
	return null


func _location_holding(space):
	for region in regionsArray:
		for loc in region.contained_subLocations:
			for s in loc.contained_subLocations:
				if s == space:
					return loc
	return null


#FUNCTION: Module Load Failed
#Params: The path tried, and the problems the reader found
#Returns: An empty node array
#Notes: Every problem is shown, not just the first, because a module usually has
#	more than one thing to fix and the paths say where each is.
func _module_load_failed(path:String, errors:Array)->Array:
	var message = "Module error: " + path
	for problem in errors:
		message += "\n" + str(problem)
	push_error(message)
	create_response("[Module error] The module could not be loaded:\n" + PoolStringArray(errors).join("\n"))
	regionsArray = []
	loaded_module = {}
	game_genre = ""
	nodeArray = []
	current_region = null
	current_location = null
	current_space = null
	clear_prior_options()
	return []

#FUNCTION: Flags fix
#Params: Any string to be checked
#Returns: String with generics replaced
#Notes: This looks for generics flag, currently marked above, and if found, genrifies 
#	that word if possible, and if not, returns the string with flags removed
func flags_fix(input_text:String)->String:
	if(generics_flag in input_text):
		var output_text =""
		var output_source_arr = input_text.split(generics_flag, false)
		var output_arr =[]
		for section in output_source_arr:
			if(section.find(generics_word_header) == 0):
				#The genre is the game's; with none set, the word stands as written.
				if game_genre != "":
					output_arr.append(GAL.genrify(game_genre,section.substr(1,-1)))
				else:
					output_arr.append(section.substr(1,-1))
			else:
				output_arr.append(section)
		for section in output_arr:
			output_text = output_text + section
		return output_text
	else:
		return input_text

#FUNCTION: The text a player is shown
#Params: text - a line or an option label, as the module wrote it
#Returns: the same text with the character and the genre filled in
#Notes: The one place module text becomes screen text, so a pass added here
#	reaches both a line and an option button. ModuleText fills in the tokens a
#	module names the character by - <FullName>, <FirstName>, <LastName>,
#	<class> - and flags_fix genrifies a word written as a generic.
func display_text(text: String) -> String:
	return flags_fix(ModuleText.fill(text, pSingleton.pc))

#Handles input text
func create_response(response_text: String):
	var out_text = display_text(response_text)
	var response = TextOutput.instance()
	response.text = out_text
	add_response_to_game(response)	

#Copies the response output to add to both current game output, and the 
#	history array. 
func add_response_to_game(response: Control):
	add_response_to_history(response)
	if(current_text.get_child_count() > 0):
		var prior_response = current_text.get_child(0)
		current_text.remove_child(prior_response)
		prior_response.queue_free()
	current_text.add_child(response)

func add_response_to_history(response: Control) -> void:
	#DKM TEMP: so here we
	#1. var response_history = response.duplicate()
	var response_for_history = response.duplicate()
	#2. get the history array from the singleton,
	#3. Add this to the history array
	history_source.output_history_array.append(response_for_history)

func clear_prior_options() -> void:
	for n in options_container.get_children():
		options_container.remove_child(n)
		n.queue_free()

func create_option(option: String, dest: String) -> void:
	#print("Received request to make option for label: " + option +"; and destination: " + dest)
	var optionNew = OptionOutput.instance()
	optionNew.destinationLabel = dest
	optionNew.text = display_text(option)
	add_option_to_game(optionNew)

func add_option_to_game(optionNew: Control) -> void:
	options_container.add_child(optionNew)
	var newOptNumber = options_container.get_child_count()
	if newOptNumber-1 >= 0:
		#print("New added opt is: " + str(newOptNumber-1))
		options_container.get_child(newOptNumber-1).connect("option_pressed", self, "_on_option_pressed")

#DKM TEMP: these need to be dynamically added with the options themselves

func _on_option_pressed(destinationSelected: String) -> void:
	#print("Destination node for pressed option is: " + destinationSelected)
	if destinationSelected.begins_with(Conflict_Session_Source.TOKEN_PREFIX):
		_forward_conflict_choice(destinationSelected)
		return
	change_node(destinationSelected)

#FUNCTION: Focus First Option
#Params: None
#Returns: Nothing
#Notes: Gives focus to the first option button (if there is one), so keyboard and
#	2-button navigation keep working after the options are rebuilt. Deferred,
#	because the old buttons are only queued for deletion when this runs.
func focus_first_option() -> void:
	if options_container.get_child_count() > 0:
		options_container.get_child(0).call_deferred("grab_focus")

#FUNCTION: Start Conflict
#Params: session script to use (SimpleConflict or ExtendedConflict), and the
#	module space that started it
#Returns: Nothing; the session draws its own screens from here on
#Notes: The space's first Option_GoTos is where the player goes once the conflict
#	ends. A space without one is a module error, and is reported on screen.
func _start_conflict(session_source: GDScript, start_locale: Locale) -> void:
	if start_locale.destinations_array.size() < 1:
		var msg = "Module space '%s' starts a conflict but has no Option_GoTos_001 to return to afterward." % start_locale.locale_name
		push_error(msg)
		create_response("[Conflict error] " + msg)
		return
	var rules = Conflict_Rules_Source.new()
	var pc_stats = Pc_Conflict_Stats_Source.new(pSingleton.pc)
	active_conflict = session_source.new(rules, pc_stats, self)
	active_conflict.connect("finished", self, "_on_conflict_finished")
	active_conflict.start(start_locale.locale_action_params, start_locale.destinations_array[0])

#FUNCTION: Forward Conflict Choice
#Params: the pressed option's destination ("CONFLICT:<kind>:<value>")
#Returns: Nothing
#Notes: The session is held in a local variable for the call, so it stays alive
#	even if it finishes (and active_conflict is cleared) during handle_token().
func _forward_conflict_choice(token: String) -> void:
	var session = active_conflict
	if session == null:
		var msg = "Conflict option '%s' was pressed, but no conflict is running." % token
		push_error(msg)
		create_response("[Conflict error] " + msg)
		return
	session.handle_token(token)

#FUNCTION: On Conflict Finished
#Params: the module space to return to
#Returns: Nothing; ends the conflict and goes back to the module
func _on_conflict_finished(return_node: String) -> void:
	active_conflict = null
	change_node(return_node)
	
func get_node_by_name(nodeName: String) -> Locale:
	for n in nodeArray:
		if n.locale_name == nodeName:
			return n
	return nodeArray[0]

func change_node(destinationNode: String, _destinationParams: Array = []) -> void:
	var target_Locale = get_node_by_name(destinationNode)
	current_space = target_Locale

	#Run provided action:
	if target_Locale.locale_action == "ShowText":
		show_space(target_Locale)
	elif target_Locale.locale_action == "ChangeLocation" && target_Locale.destinations_array.size() == 1:
		if (target_Locale.locale_action_params.size() == 3):
			_relocate_to(target_Locale.locale_action_params)
	#DKM TEMP: This is a test of the new ability check class and check result.
	elif target_Locale.locale_action == "TestAbilityCheck" && target_Locale.destinations_array.size() == 1:
		print("Running test action " + target_Locale.locale_action)
		var nodeParameters = []
		var ability_to_use = target_Locale.locale_action_params[0]
		var modifier_to_check = target_Locale.locale_action_params[1]
		var outputText = "Ability to be checked: " + str(ability_to_use) + "; at mod of " + str(modifier_to_check)

		var results_of_check = Ability_Checker.make_player_check(str(ability_to_use),int(modifier_to_check))

		outputText = outputText + "; with result (true pass; false fail) of check being: " + str(results_of_check.check_pass) +"; on a roll of: " + str(results_of_check.rolled)
		create_response(outputText)

	elif target_Locale.locale_action == "AbilityCheck_Conditional" && target_Locale.destinations_array.size() == 2:
		print("Running conditional ability check " + target_Locale.locale_action)
		create_response(target_Locale.locale_description)
		var nodeParameters = []
		var ability_to_use = target_Locale.locale_action_params[0]
		var modifier_to_check = target_Locale.locale_action_params[1]
		var results_of_check = Ability_Checker.make_player_check(str(ability_to_use),int(modifier_to_check))
		clear_prior_options()

		if !(results_of_check.check_pass):
			create_option(target_Locale.options_array[0], target_Locale.destinations_array[0])
		else:
			create_option(target_Locale.options_array[1], target_Locale.destinations_array[1])



	elif target_Locale.locale_action == "TestDieRollAction" && target_Locale.destinations_array.size() == 1:
		print("Running test action " + target_Locale.locale_action + "; with parameters of: ")
		var nodeParameters = []
		var outputText = "Die types to be rolled: "
		for param in target_Locale.locale_action_params:
			print(param)
			outputText = outputText + str(param) + " sided; "
			nodeParameters.append(param)
		#DKM TEST: testing the die roller with Andrew's code; randomly assigning percentage to pass.
		#	Should this param be optional if you purely want to roll dice?
		var dieParams = nodeParameters
		DiceRoller.dieManager.clearData()
		DiceRoller.dieManager.setDieManager(dieParams, 0.5)
		var result = DiceRoller.dieManager.rollDice()
		print("Rolled values: " + str(result[0]))
		outputText = outputText + "with values: " + str(result[0])
		create_response(outputText)
		#DKM TEMP: Andrew's code for ref:
		#assigning variable names to each of them for better clarity
#		var rolledValues = result[0]
#		var percentRolled = result[1]
#		var passResult = result[2]
#		var neededPercent = result[3]
#		var degreeOfSuccess = result[4]
#		var dice = result[5]

		#change_node(target_Locale.destinations_array[0])
	#Conflict actions (d20 conflict system, see gamePlay/conflict/):
	elif target_Locale.locale_action == "StartSimpleConflict":
		_start_conflict(Simple_Conflict_Source, target_Locale)
		return
	elif target_Locale.locale_action == "StartExtendedConflict":
		_start_conflict(Extended_Conflict_Source, target_Locale)
		return
	focus_first_option()


#FUNCTION: Move to another location
#Params: region, location and space names, as a ChangeLocation action gives them
#Returns: Nothing
#Notes: The destination's spaces become nodeArray, so the game addresses that
#	location from then on: an option in the destination (Resume, for example)
#	resolves there instead of falling back to the starting location's first space.
func _relocate_to(locNames: Array) -> void:
	var found = findRelocationLocation(locNames)
	if found["space"] == null:
		var msg = "ChangeLocation: %s is not in this module" % str(locNames)
		push_error(msg)
		create_response("[Module error] " + msg)
		clear_prior_options()
		return
	_set_place(found["region"], found["location"], found["location"].contained_subLocations)
	show_space(found["space"])


#FUNCTION: Find a place
#Params: array of names: 0.region, 1.location, 2.space (the space by id)
#Returns: {region, location, space}; a part is null when it is not found
#Notes: Regions and locations are matched by display name, case-insensitively,
#	and spaces by id, the way the module addresses them (#129 would give the
#	places ids too).
func findRelocationLocation(locNames:Array)->Dictionary:
	var found = {"region": null, "location": null, "space": null}
	if locNames.size() < 3:
		return found
	for region in regionsArray:
		if region.locale_name.strip_edges(true,true).to_upper() != locNames[0].strip_edges(true,true).to_upper():
			continue
		found["region"] = region
		for loc in region.contained_subLocations:
			if loc.locale_name.strip_edges(true,true).to_upper() != locNames[1].strip_edges(true,true).to_upper():
				continue
			found["location"] = loc
			for space in loc.contained_subLocations:
				if space.locale_name.strip_edges(true,true).to_upper() == locNames[2].strip_edges(true,true).to_upper():
					found["space"] = space
	return found


#FUNCTION: The state this game would save
#Params: the slot name
#Returns: {ok, doc, errors}; the doc is what GameSave.save_to() writes
#Notes: Refused when no module or place is loaded, because a save that cannot
#	name where the character is could not be restored.
func get_save_state(save_name: String) -> Dictionary:
	if loaded_module.empty() or current_region == null or current_location == null \
			or current_space == null:
		return {"ok": false, "doc": {}, "errors": ["no module and place is loaded"]}
	var doc_place = {"region": current_region.locale_name,
		"location": current_location.locale_name,
		"space": current_space.locale_name}
	return {"ok": true, "errors": [],
		"doc": GameSave.build(save_name, loaded_module, doc_place, game_genre,
			played_player, pSingleton.pc, instances)}


#FUNCTION: Who is at the keyboard, as the settings screen has it
#Params: None
#Returns: {name, risk_threshold}
#Notes: The risk threshold is the player's own statement of how much risk they
#	will take. It changes no rule - it is recorded so a play-through carries it.
func player_settings() -> Dictionary:
	return {"name": str(settings.inputName),
		"risk_threshold": float(settings.riskFactor)}


#FUNCTION: Record who is playing in the session's history
#Params: None
#Returns: None
#Notes: A history entry rather than a line on screen, because the game's first
#	text is the module's own; it is readable in the History screen. The history
#	holds a duplicate, so this one is freed rather than added to the display.
func _record_player_settings() -> void:
	var note_text = "Risk threshold: " + str(played_player.get("risk_threshold"))
	if str(played_player.get("name")) != "":
		note_text = "Player: " + str(played_player.get("name")) + "; " + note_text
	var note = TextOutput.instance()
	note.text = note_text
	add_response_to_history(note)
	note.free()


#FUNCTION: Load a saved game
#Params: the save's path
#Returns: Nothing
#Notes: The save names its module; the module document must be found at the
#	path it records and must still be the module the save named. The place and
#	the character are then restored, and the space is rendered without running
#	its action.
func load_game_save(path: String) -> void:
	var read = GameSave.load_path(path)
	if not read.ok:
		_show_save_error(path, read.errors)
		return
	var save = read.doc
	var module_path = str(save.module.path)
	var module_read = ModuleDocument.load_path(module_path)
	if not module_read.ok:
		_show_save_error(path, module_read.errors)
		return
	var module_info = _module_info(module_read.doc, module_path)
	if module_info["id"] != str(save.module.id):
		_show_save_error(path, ["the save names module '%s' but %s holds '%s'" %
			[str(save.module.id), module_path, module_info["id"]]])
		return
	regionsArray = ModuleDocument.build_regions(module_read.doc)
	loaded_module = module_info
	var found = findRelocationLocation([save.place.region, save.place.location,
		save.place.space])
	if found["space"] == null:
		_show_save_error(path, ["the place %s is not in %s" %
			[str(save.place), module_path]])
		return
	instances = save.instances.duplicate(true)
	game_genre = str(save.genre)
	#The save's own record of who was playing wins, the way its genre does; a save
	#written before that record existed keeps the settings' answer.
	if typeof(save.get("player")) == TYPE_DICTIONARY:
		played_player = save.get("player").duplicate(true)
	pSingleton.pc.from_dict(save.character)
	_set_place(found["region"], found["location"], found["location"].contained_subLocations)
	show_space(found["space"])


#FUNCTION: A save that cannot be loaded
#Params: the path tried, and the problems found
#Returns: Nothing; play stops at the message, with no options to press
func _show_save_error(path: String, errors: Array) -> void:
	var message = "Save error: " + path
	for problem in errors:
		message += "\n" + str(problem)
	push_error(message)
	create_response("[Save error] The saved game could not be loaded:\n" +
		PoolStringArray(errors).join("\n"))
	#A module may have been built before the save was found unusable; free it
	#	rather than drop the only reference to it.
	if regionsArray != null:
		for region in regionsArray:
			free_locale_tree(region)
	regionsArray = []
	loaded_module = {}
	game_genre = ""
	nodeArray = []
	current_region = null
	current_location = null
	current_space = null
	clear_prior_options()
