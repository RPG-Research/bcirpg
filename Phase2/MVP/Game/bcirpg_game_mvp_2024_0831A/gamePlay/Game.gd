#GAME:
# Controls output space, loading descriptions and options for each locale and
#	appending to the history array.
#	The header - the row of buttons at the top, which is the scene's
#	Screen/HeaderStrip/HeaderScroll/HeaderMargin/HeaderRow - is one line of five
#	across the full width of the window, in a ScrollContainer. Five buttons do not
#	fit the panel below at the larger text sizes (1168px of the 686 it has at the
#	largest), and a row wider than the panel pushes the panel itself past the
#	column beside it, which draws over the end of the row; across the window the
#	row has room for all five up to the 50pt step, where it scrolls instead of
#	being cut off. Godot 3.5 has no container that wraps its children onto another
#	line, which is why it is a scroller; HFlowContainer in Godot 4 does, and the
#	row is the thing to move to it when the port happens - the buttons would take
#	a second line instead of scrolling.

extends Control

#GAL is to hold instantiated Genre_Layer
const Genre_Layer := preload("res://globalScripts/GAL_Lookups.gd")
onready var GAL = Genre_Layer.new()
var generics_flag = "**"
var generics_word_header = "/"

#Reads and checks the module document the toolset writes.
const ModuleDocument = preload("res://gamePlay/ModuleDocument.gd")
#Reads and checks the save document (#127, Documentation/SaveSchema.md).
const GameSave = preload("res://gamePlay/GameSave.gd")
#Reads and checks the character document (Documentation/CharacterSchema.md).
const CharacterDocument = preload("res://gamePlay/CharacterDocument.gd")
#Where module documents live, and how a save's module is found again (#136).
const ModuleLocations = preload("res://gamePlay/ModuleLocations.gd")
#The shape one of the play-through's own things has, and the checks it is held
#	to (#125, #126; ItemSchemas.md §5). The same file the character document and
#	the save validate through, so what the game lays out is what they read.
const ItemInstance = preload("res://gamePlay/ItemInstance.gd")

#What a worn thing is worth to a fight, derived from the definitions this module
#	holds (ItemProjection).
const ItemProjection = preload("res://gamePlay/ItemProjection.gd")

#Fills in the tokens a module names the character with, and the genre's words.
const ModuleText = preload("res://gamePlay/ModuleText.gd")

#Source for module file: the module document, as the toolset saves it.
#export(String, FILE, "*.json") var module_file_path:String
#DKM TEMP:
var module_file_path = ModuleLocations.DEFAULT_PATH
#DKM TEMP: the XML loader is kept as a fallback for modules written in that format.
var module_file_path_xml = ModuleLocations.SHIPPED_DIR + "/Module_Demo_003_Loc.xml"

onready var history_source = get_node("/root/History").historyScreensSingleton
onready var settings = get_node("/root/GlobalSaveInstance").settingsInstance

#Abstract class we instance when wanted in game as child of HistoryReference
const TextOutput = preload("res://UserInterface/Response.tscn")
const InputResponse = preload("res://UserInterface/InputResponse.tscn")
const OptionOutput = preload("res://UserInterface/Option.tscn")

onready var current_text = $Screen/Columns/Background/Rows/GameInfo/ScrollContainer/CurrentText
#The pane the description scrolls in: a space's text can be longer than the room
#	it has, so the pane scrolls, and a new space starts it at the top.
onready var current_text_pane = $Screen/Columns/Background/Rows/GameInfo/ScrollContainer
#The pane the option buttons are built in. It stands 3px inside the scroller
#	(OptionsMargin) because a scroller clips its content at its own rect and a
#	focus ring is drawn outside the button it belongs to - 2px outside in the
#	Lantern theme, 1px in Light and Dark. Flush in the corner, the ring's top and
#	left were cut off, while its right and bottom had the scroller's own slack to
#	be drawn in.
onready var options_container = $Screen/Columns/Background/Rows/InputArea/ScrollContainer/OptionsMargin/OptionsContainer
onready var pSingleton = get_node("/root/PlayerCharacter")
onready var charSheet = $Screen/Columns/Con_SideColumn/Con_charSheet/MarginContainer/VBoxContainer/CharacterSheet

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

#Name: THING_TOKEN, VERB_TOKEN, BACK_TOKEN
#Use: the destinations the game makes for itself, off a room, for the things
#	standing in it: "THING:<item id>" is that thing's own page, "VERB:<item id>:
#	<verb id>" is that verb done to that thing, and "BACK:" - a token with
#	nothing after the colon - is the way back to the room behind either of them.
#	An option's destination is normally the id of a space the module wrote, so a
#	token the game makes is prefixed with a word no space id would begin with;
#	the conflict system's "CONFLICT:" is the same convention (and a module's own
#	gotos are checked against the spaces the document holds, so none of them can
#	be read as one of these).
#	Which things earn an option at all, and whether the room offers the thing
#	itself or one of its verbs, is the module's own answer: it is written by
#	what the thing's definition replies with (ModuleText.doable,
#	ScriptsAndState.md §5).
const THING_TOKEN := "THING:"
const VERB_TOKEN := "VERB:"
const BACK_TOKEN := "BACK:"
#The word on the way back. It leaves the thing and renders the room, whatever
#	depth the player reached inside it: the room is the module's answer for the
#	place, and a thing's pages are answers off it. A thing's option carries the
#	thing's name - "Examine a chest" - because that button is the only place
#	saying which thing it is about.
const BACK_LABEL := "Back"

#What a verb the module states and says nothing about is answered with: the
#	verb, the thing its own name calls it, and what came of it - which is
#	nothing, since the effect behind a converted use is what nothing resolves
#	yet (#128). Written here rather than put in the module, because the module
#	has no words for these verbs at all and the game is what has to answer.
const NOTHING_YET := "You %s %s. Nothing happens."

#What a container the module says nothing about is answered with when it is
#	opened and holds something: the thing, and then the line about what is inside
#	it, which the page builds the way a room builds its own (ModuleText.what_lines).
#	Written here rather than put in the module for the reason NOTHING_YET is: a
#	converted module states the verb and no words at all. It says the verb where
#	NOTHING_YET says that nothing came of it, because something does come of this
#	one - what the thing holds, which is on the page below it.
const OPENED := "You open %s."

#Name: TAKE_VERB, DROP_VERB, EQUIP_VERB, UNEQUIP_VERB
#Use: the verbs the game puts on a thing of its own, where the holder lets it be
#	asked to do them - as against the ones the module states, which are the
#	definition's own uses (ModuleText.uses_of). The module has no words for any
#	of these and no ids either, so they are named here as EXAMINE_VERB and
#	OPEN_VERB are, and the option that reaches them carries the id this names.
#	Which holder gives which: a thing standing in a room the module says is a
#	player's to carry off can be Taken, and a thing the character is carrying can
#	be Dropped and - where its definition states an `equip` aspect - Equipped or
#	put away again (ItemSchemas.md §5's placement, §12; _holder_verbs).
const TAKE_VERB := "take"
const DROP_VERB := "drop"
const EQUIP_VERB := "equip"
const UNEQUIP_VERB := "unequip"

#Name: INVENTORY_LABEL, INVENTORY_TOKEN
#Use: what the character is carrying, as one option in the room they are in and
#	the destination that opens it (show_inventory). A page in the room rather
#	than a second window, so the keyboard reaches it the way it reaches
#	everything else: Tab to it, Enter on it. The token follows the convention
#	THING_TOKEN states - a word no space id begins with, then nothing, because
#	there is nothing to say which character's inventory.
const INVENTORY_LABEL := "Inventory"
const INVENTORY_TOKEN := "INVENTORY:"

#What the game's own verbs are answered with: the verb, and the thing its name
#	calls it - "You take a potion." - as NOTHING_YET answers a use the module
#	wrote no words for. The module wrote neither the verb nor its answer, so the
#	game says both, in the room's own voice (ModuleText.thing_name).
const TAKEN := "You take %s."
const DROPPED := "You put %s down."
const EQUIPPED := "You ready %s."
const UNEQUIPPED := "You put %s away."

#What the page about what the character carries says, and the words its list is
#	built in: the same line a room's things are read out with, one noun over -
#	ModuleText.what_lines takes the opening and this is the character's
#	(Game.show_inventory).
const CARRYING_LINE := "You are carrying: %s."

#What a carried thing's use is answered with, where the module wrote nothing:
#	the verb and the thing, as NOTHING_YET reads, but saying only what happened
#	- the use came off - rather than that nothing did, which is no longer true of
#	a use whose effect the game resolves (Game._use).
const USED := "You %s %s."
#And where the pool the use draws on is spent: the thing, with the module's own
#	words for an empty use where it wrote any (ModuleText.use_text's "empty").
const NOTHING_LEFT := "There is nothing left of %s."
#And where the use asks for something the game does not work out: a resolution
#	that is a check or a contest rather than an automatic success, or an effect
#	on a stat nothing applies yet. Said plainly, because the alternative is
#	pretending the thing did something (#128's tail).
const NOT_RESOLVED := "You %s %s. Nothing is resolved yet."
#And where the use asks something the play does not meet: the chest that wants a
#	key the character is not carrying. A use states its condition and the game
#	reads it before anything else about the verb (Game.show_verb), so a gated use
#	is refused on the same terms whichever verb it is - and the verb is still
#	offered, because a locked chest a player is told about is better play than a
#	chest with no way to touch it, and it is what the original's engine said. The
#	module's own words for the refusal would be a field on a use the format does
#	not have, so the game says its line, as it does at every other use the module
#	wrote no words for.
const CANNOT := "You cannot %s %s."

#What the game adds to the room when the play-through's hit points are gone: the
#	state itself and nothing more, in the room's own voice and after the room's
#	own words, because the room still says what is here and what it offers and
#	the game's last word is what the play is in. The module never says this, so
#	it is the game's line, as the [Combat] ones are
#	(Documentation/ScriptsAndState.md §8, CharacterSchema.md q10).
#	It is deliberately the whole of being dead: no space moves the play, nothing
#	is taken off the screen and no new field is written, because another
#	character may raise the number again and the state has to be able to end
#	(multiplayer revival). Actions a dead character may take - "Pray", "Wait" -
#	are wanted later; today show_space() disables every option the room made,
#	and that one line is where such an action would be spared.
const DEAD_LINE := "You are dead."
#Why an option the room made is drawn disabled while dead, as the header's Chat
#	button states why it is (hint_tooltip).
const DEAD_HINT := "You are dead, so you cannot do this."

#What running one of a space's own actions did to the screen (Game._run_action).
#	A space states what arriving does as an ordered list (Locale.actions), and
#	most actions only change the play-through's state - a flag set, a person
#	moved - so the room is shown after them and says what the change made true.
#	The three answers are what the dispatch chain said before it was a list: the
#	conflict actions left the node, and the ones that rolled their own dice drew
#	their own screen and let the caller go on focusing.
const ACTION_SHOWS_ROOM := 0   # nothing was drawn; the room is shown next
const ACTION_TOOK_SCREEN := 1  # the action drew its own screen; the room is not
const ACTION_LEFT_NODE := 2    # the action owns the play from here; go no further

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

#Name: talk_origin
#Use: the space a talk was entered from, while the player is inside one, and
#	null otherwise. A conversation is expanded into entry spaces (ModuleDocument
#	.build_regions) that live in the room that offers it, so a talk is a stretch
#	of spaces the player is in: change_node records where they came from on
#	arriving at the first entry, and a reply that leads nowhere ends the talk
#	back there (_leave_talk). It travels in the save (GameSave's place.talk), so
#	a play saved mid-talk returns to the same room.
var talk_origin = null

#Name: instances
#Use: the things standing in the world this play-through is playing - one record
#	per thing, in the shape ItemSchemas.md §5 defines and ItemInstance.gd checks,
#	each carrying the placement it stands in. What a character carries is not
#	here: it is on the character's own inventory, which travels in the character
#	block of the save (ItemInstance.gd).
#	Laid out when a play-through begins, from what the module states is in each
#	space (_materialise_provisions), and the save's own list from then on: a game
#	that resumes believes its save rather than laying the module's provisions out
#	again, which is also what stops one provision materialising twice.
var instances = []

#Name: instance_counter
#Use: how many instances this play-through has made, which is the number a new
#	one's id ends in (_new_instance_id). A save addresses what is inside a
#	container by that id, so a name is only ever given to something once: a game
#	that resumes takes the count up past every id its save holds
#	(_resume_instance_counter).
var instance_counter = 0

#Name: current_holder
#Use: where the things on the page the player is looking at are held - the room
#	they are standing in, or one of its things, down to the container they opened
#	(_holder_of_room, _holder_with). The room is
#	{"holder": "space", "region": id, "location": id, "space": id, "path": []},
#	the chest inside the sack in that room is the same with
#	"path": ["sack", "chest"], and what the character carries is
#	{"holder": "inventory", "path": []} with the same reading of a path.
#	The path names each step by the id of the definition it was placed from, and
#	each step is read as ModuleText.holds_of reads a container's contents - the
#	first where two alike stand in one holder - so the holder a button was built
#	in is the holder the verb it reaches looks in, and a thing standing in a
#	container is asked about where it lies rather than in the room's own list.
#	A page that is not a holder's - a thing's own page, a conflict's screens -
#	leaves this as it was, so the verbs on it still act on the things of the page
#	the player came from.
var current_holder = {}

#Name: said_here
#Use: [{name, line}] for what somebody said as the play walked into the room it
#	is standing in, in the order they said it. A module states it as a Speak
#	action, which is a person the module places saying a line the author wrote
#	(Game._run_action), and the room's words end with it (ModuleText.said_lines).
#	The name is resolved when the line is spoken, so a line stays attributed to
#	whoever said it even after they have gone. Emptied by each arrival and read
#	out of once, because what was said was said at that moment and a room shown
#	again is not an arrival (Game.change_node, Game.show_space).
var said_here = []

#Name: loaded_module
#Use: {id, path, version} of the module document this game is playing, written
#	into every save so the save can name its module (#129).
var loaded_module = {}

#Name: loaded_creatures
#Use: {id: definition} for the module's creatures, the words a person's own
#	placement does not carry: what they are shown as, and the dialogue they
#	carry. Read with the regions, so a space's words about the people in it can
#	be built from its records (ModuleText.space_text). Empty for a module
#	without the section - a hand-written one - whose spaces say nothing about
#	who is here and are left to their own prose.
var loaded_creatures = {}

#Name: loaded_items
#Use: {id: definition} for the module's items, the words a thing's own
#	placement does not carry: what it is called, and the reason a space saying
#	what it holds is worth reading. Read with the regions, beside the creature
#	definitions (ModuleText.space_text). Empty for a module without the section
#	- a hand-written one - whose spaces say nothing about the things in them.
var loaded_items = {}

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

#Name: flags
#Use: What this play-through has marked, {name: number}, as the module's SetFlag
#	actions set it and its options' conditions read it - the original's
#	SetLocalInt/GetLocalInt on the player character, which the engine kept on the
#	object because a module has nowhere else to put it. A flag nothing has set is
#	absent rather than 0: the game reads an absent flag as 0 the way GetLocalInt
#	does, and writes only what was set, so a save says what happened.
#	The flags are the play-through's rather than the character's, and they ride
#	in the save beside `place` (GameSave.gd's `flags`) rather than in the
#	character document, which is a sheet and an inventory
#	(Documentation/ScriptsAndState.md §4 q1).
var flags = {}

#Name: people_moved
#Use: Who this play-through has taken out of the module, or put somewhere else,
#	in the order it happened: one {person, to} record per departure, `to` being
#	[region, location, space] or [] for a person who is gone. A person a
#	KillPerson action took away is the same kind of record with `dead` true
#	rather than a second list of who is not here: there is one way to be gone,
#	and what a record adds is how they went - somewhere else, out of the module,
#	or dead.
#	Carried in the save and replayed on load, because the module document is
#	initial state and would otherwise put a person the play-through has moved
#	back where they were (GameSave.gd's `moves`).
var people_moved = []

#Name: character_state
#Use: What this play-through has done to the character that is not on their
#	sheet: {hp: number}, the hit points a fight or a room's own prose has spent.
#	Health on the sheet is the character's own value - what their CO comes to,
#	and the most a fight may bring them back to - while a wound is the
#	play-through's, so it rides in the
#	save beside `place` and `flags` (GameSave.gd's `character_state`) rather than
#	in the character document, which is the player's and travels from game to game
#	(Documentation/CharacterSchema.md q10). A conflict spends it through
#	PcConflictStats, which is given this Dictionary rather than a copy of it, and
#	a space spends it through _spend_hit_points.
var character_state = {}

#Name: autosave_armed
#Use: Whether arriving at a space writes the game's own save (GameCurrent's
#	autosave slot). Armed at the end of _ready(), because the space a game opens
#	on is rendered while the character is still being settled onto the singleton:
#	a save written then would record a character with no id and no system.
var autosave_armed = false

func _ready() -> void:
	#This game is the session while it is on screen, as well as when More
	#	Options sets it aside: quitting and the menu both ask the singleton
	#	whether a game is running, and a game being played is one.
	get_node("/root/GameCurrent").gameCurrent_scene = self

	#A play-through starts with an empty history. The History singleton outlives
	#this scene - More Options leaves and resumes the same game, which does not
	#run this again - so what an earlier game or save left there is not this
	#game's history.
	get_node("/root/History").clear_history()

	played_player = player_settings()

	#Sets a default button to grab focus
	#Node Builders should override this by setting the focused button to the first selectable option
	take_focus()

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
		#The character the new game was given, before the sheet is built from it:
		#	the character's own system is what the sheet is drawn in.
		if game_singleton.pending_character_path != "":
			_apply_character_document(game_singleton.pending_character_path)
			game_singleton.pending_character_path = ""
		if game_singleton.pending_module_path != "":
			module_file_path = game_singleton.pending_module_path
			game_singleton.pending_module_path = ""
		nodeArray = runJSON_NodeBuilder(module_file_path)
		#nodeArray = runXML_NodeBuilder(module_file_path_xml)
		#A new play-through has no fight behind it: the character starts whole,
		#	at the Health their sheet carries. A loaded game's hit points come
		#	from the save instead (load_game_save).
		_start_character_state()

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
	_draw_character_sheet()
	_record_player_settings()

	#The game is up and the character is what the save would record, so from here
	#	each space the player arrives at is written to the game's own slot.
	autosave_armed = true

	_fit_side_column()
	_fit_title_bars()

	#var testWords = GAL.genrify(settings.Genre_Option.keys()[settings.genre_selection],"boat")
	#print("Sent test word of boat," + " and genre of " + settings.Genre_Option.keys()[settings.genre_selection] + "and got back: " + testWords)
	


#The two boxes beside the play - the character sheet and the chat - take a fifth
#	of the window's width, and never less than the 294px the scene pins their
#	column to. Their share of a window narrow enough that a fifth of it would be
#	narrower than the boxes need to be readable is that floor, so the shipped
#	window is what it was and a wider window gives them more room rather than
#	leaving the play's panel to take all of it. The scene pins the column at 294
#	as well, so the editor shows them at their floor; the two agree.
const SIDE_COLUMN_SHARE = 0.2
const SIDE_COLUMN_MIN = 294.0

#FUNCTION: Give the column beside the play its share of the window
#Params: None
#Returns: Nothing; the column's own minimum width is set
#Notes: The column does not expand in its own right, and it cannot: a share of
#	the window is not a ratio an HBoxContainer holds - it divides what is left
#	after every child's own minimum, not the whole - so the fifth is the column's
#	minimum width and the play's panel, which does expand, takes the rest.
func _fit_side_column() -> void:
	var column = get_node("Screen/Columns/Con_SideColumn")
	column.rect_min_size.x = max(SIDE_COLUMN_MIN, rect_size.x * SIDE_COLUMN_SHARE)


#FUNCTION: Whether the character in play is dead
#Params: None
#Returns: true when this play-through has hit points and they are all spent
#Notes: Death is the state and nothing else: no flag, no space and no field of
#	its own, so the save already says it (GameSave.gd's `character_state`) and
#	raising the number above 0 is what revival is - which is what a game needs
#	where another character may bring the play back. A game with no state at all
#	- a save that would not load, where character_state is {} - is not dead:
#	nobody has said anything about the character, and 0 hit points is the
#	statement (Documentation/CharacterSchema.md q10).
#	A character whose own sheet states no hit points has none to have spent, and
#	the game states no death for them. They are what a test's probe character and
#	a hand-written one are - the box beside the play reads "Health: 0/0" for them
#	- and freezing one of those where they stand would be the game saying a
#	character is dead over a Health row their sheet never had. A fight with them
#	is refused as it always was (PcConflictStats.find_start_problem).
#	0 here is dead rather than unconscious, and nothing regenerates hit points:
#	if a rule ever brought the number back to 1 or more the character plays on
#	as though nothing had happened, which is all "functioning again" is here.
func character_is_dead() -> bool:
	if not character_state.has("hp") or pSingleton.pc.health() <= 0:
		return false
	return int(character_state["hp"]) <= 0


#FUNCTION: Draw the character's sheet in the column beside the play
#Params: None
#Returns: Nothing; the sheet box's text is written from the character in play and
#	from what this play-through has done to them
#Notes: Written again rather than once, because a fight spends the character's hit
#	points while it runs and this box is where a player reads them: the sheet
#	itself is the character's and does not change at play, while the hit points
#	its head states are the play-through's (character_state). A game with no state
#	- a save that would not load - states no hit points at all rather than the
#	whole Health its sheet carries, which would be read as a character who has
#	taken no hurt in a play there is none of.
func _draw_character_sheet() -> void:
	if (pSingleton.pc.system == "BCIRPG_PERCENTILE"):
		pSingleton.pc.to_string_perc_PC(character_state.get("hp"))
	else:
		pSingleton.pc.to_string_output_PC(character_state.get("hp"))
	charSheet.text = pSingleton.pc.pcText


#The side boxes' title bars: "Character Sheet" and "Chat", each a Label on the
#	bar above its box. The bar is an ItemList because that is what draws the
#	theme's own bar - the bg stylebox ItemList carries - and an ItemList is not a
#	container, so the bar does not take its height from the label the way a
#	container's would. At the shipped text size the title is already taller than
#	the 40px the scene pinned it to (51px), and at the largest it is 81px, so the
#	title was cut off by the box below it. The two are fitted to each other here,
#	and again whenever the player changes the text size. Godot 4 would need none
#	of it: with no ItemList-as-bar trick left, the bar would be a PanelContainer
#	carrying the stylebox the theme gives the ItemList, and it would size itself.
const TITLE_BARS = [
	"Screen/Columns/Con_SideColumn/Con_charSheet/MarginContainer/VBoxContainer/IL_cs_label",
	"Screen/Columns/Con_SideColumn/Con_chatScreen/VBoxContainer/IL_cs_label",
]

#FUNCTION: Give each title bar the height of its own title
#Params: None
#Returns: Nothing; the bars and the labels on them are resized
#Notes: The label fills its bar (its anchors are both edges) and is clipped
#	horizontally, so a title too wide for the column is cut at the bar's content
#	edge rather than drawn over the column beside it - which is what a 384px
#	"Character Sheet" did in a 270px column. That edge is the one the theme's bar
#	draws for itself, so the title sits inside the border, as the stylebox
#	expects whatever it holds to. get_margin takes the Margin enum here, and
#	falls back to the border width where a stylebox sets no content margin;
#	Godot 4 spells the same reading get_content_margin(SIDE_LEFT) and the like.
func _fit_title_bars() -> void:
	for path in TITLE_BARS:
		var bar = get_node(path)
		var label = bar.get_node("Label")
		var bar_style = bar.get_stylebox("bg")
		if bar_style == null:
			continue
		label.margin_left = bar_style.get_margin(MARGIN_LEFT)
		label.margin_right = -bar_style.get_margin(MARGIN_RIGHT)
		label.margin_top = bar_style.get_margin(MARGIN_TOP)
		label.margin_bottom = -bar_style.get_margin(MARGIN_BOTTOM)
		bar.rect_min_size.y = label.get_minimum_size().y \
				+ bar_style.get_margin(MARGIN_TOP) + bar_style.get_margin(MARGIN_BOTTOM)


#Locales are Nodes that are never added to the tree, so they must be freed by
#	hand. PREDELETE rather than _exit_tree, because the header's screens
#	(But_SetGameAside) remove this scene from the tree and add it back later.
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
	#Every text size the player can choose is a font put into the theme the
	#	screen is drawn in, so a change of size arrives here rather than as a
	#	setting the game screen is told about.
	elif what == NOTIFICATION_THEME_CHANGED:
		_fit_title_bars()
	#And the side column's share is of the window, which the player can resize
	#	while the game is up.
	elif what == NOTIFICATION_RESIZED:
		_fit_side_column()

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
	create_response(space_text(nodeArray_XML[0]))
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
	#Reading a module is a play-through beginning: the flags a play-through sets,
	#	the people it moves and what it does to its character are its own, and a
	#	save restores them after this (GameSave.gd's `flags`, `moves` and
	#	`character_state`). Nothing from the last one is carried into this one, and
	#	the module document's own state is where each begins. The character's hit
	#	points are started by the caller, once the character is settled onto the
	#	singleton (Game._ready, _start_character_state).
	flags = {}
	people_moved = []
	character_state = {}
	var read = ModuleDocument.load_path(module_file_path)
	if not read.ok:
		return _module_load_failed(module_file_path, read.errors)
	regionsArray = ModuleDocument.build_regions(read.doc)
	loaded_module = _module_info(read.doc, module_file_path)
	loaded_creatures = ModuleDocument.creature_definitions(read.doc)
	loaded_items = ModuleDocument.item_definitions(read.doc)
	#What the module states is in each space becomes the play-through's own things
	#	before any space of it is shown, because a room says what is here out of
	#	those and not out of the document (_materialise_provisions).
	_materialise_provisions()
	var nodeArray_JSON = ModuleDocument.starting_spaces(regionsArray)
	if nodeArray_JSON.empty():
		return _module_load_failed(module_file_path, ["no location holds the starting space"])
	var start = nodeArray_JSON[0]
	var location = _location_holding(start)
	_set_place(_region_holding(location), location, nodeArray_JSON)
	#The space a play-through opens on is arrived at rather than merely drawn, so
	#	what its own actions do happens before the room is said - a module whose
	#	opening room has somebody greet the player says so. It is the same arrival
	#	every later one is (change_node), which is why it is that function here
	#	and not a second copy of it: the character's own state is started by the
	#	caller afterwards, and an opening space's actions are the play-through's
	#	(the flags it sets, the people it moves) rather than the character's.
	change_node(start.locale_name)
	return nodeArray_JSON


#FUNCTION: Lay the module's provisions out as the play-through's instances
#Params: None
#Returns: Nothing; Game.instances is what the module's spaces state is in them
#Notes: A provision is what may exist in a space; an instance is a thing that is
#	there, and this is where the second is made from the first - once, when a
#	play-through begins (ItemSchemas.md §5: "a room 'having' a quiver of ten
#	arrows means ten arrows can be found there, not that ten arrow objects exist
#	before play begins"). One instance per provision, the whole stack under
#	`quantity`, and what a container starts with kept inside the container's own
#	record (§5's container_contents - nothing addresses those, so they need no id
#	and state no placement of their own, ItemInstance._validate_contents).
#	A game that resumes does not come here: what its save lists is the truth for
#	it (load_game_save), and the module's provisions are where the play started
#	rather than where it is. That is also what stops a provision materialising
#	twice, and why this is the only caller of _instance_of.
func _materialise_provisions() -> void:
	instances = []
	instance_counter = 0
	for region in regionsArray:
		for location in region.contained_subLocations:
			for space in location.contained_subLocations:
				var placement = _placement_at(region, location, space)
				if placement.empty() or typeof(space.provisions) != TYPE_ARRAY:
					continue
				for provision in space.provisions:
					if typeof(provision) != TYPE_DICTIONARY:
						continue
					instances.append(_instance_of(provision, placement))


#FUNCTION: One provision as the instance the play-through holds
#Params: the provision - {id, quantity?, takeable?, contents?} - and the
#	placement of the room it stands in
#Returns: the record, in the shape ItemSchemas.md §5 defines and ItemInstance.gd
#	checks
#Notes: `id` is this play-through's own name for the thing, because a save
#	addresses what lies in a container by it and a module names one definition
#	many times over: the three potions of one chest are three things with a name
#	each. `charges_current` is the one value §5 says an instance keeps of its own
#	here - the pool its uses draw on, taken from the definition's `charges.max`.
#	What it is read by is not kept while it lies here: a thing standing where the
#	module put it is the module's, and it takes a copy of its definition with it
#	on the day it leaves (_carried_record, ItemSchemas.md §5's Portability).
func _instance_of(provision: Dictionary, placement: Dictionary) -> Dictionary:
	var definition_id = str(provision.get("id", "")).strip_edges()
	var instance = {"id": _new_instance_id(definition_id),
		"definition_id": definition_id,
		"source_module": _module_id(),
		"placement": placement.duplicate(true)}
	if provision.has("quantity"):
		instance["quantity"] = provision["quantity"]
	if _bool_field(provision, "takeable"):
		instance["takeable"] = true
	var charges = _definition_charges(definition_id)
	if charges != null:
		instance["charges_current"] = charges
	var inside = _contents_of(provision)
	if not inside.empty():
		instance["container_contents"] = inside
	return instance


#FUNCTION: What the module says a container holds, as its instance keeps it
#Params: the provision, whose own `contents` are the things the module puts
#	inside it
#Returns: the list an instance's `container_contents` holds, in the order the
#	module states them
#Notes: A record inside a container has no id: nothing addresses it while it
#	lies there, and it becomes a thing in its own right - with a name of the
#	play's making - only when the play takes it out (_carried_record). What it
#	keeps of its own is what the game reads: the definition it is, the module it
#	came from, how many of it there are, whether a player may carry it off, how
#	many charges it starts with, and what is inside it. A container inside a
#	container is the same work one provision in, which is as deep as the module's
#	own shape goes - what a chest holds is the chest's business (ModuleText.
#	holds_of).
func _contents_of(provision: Dictionary) -> Array:
	var contents = []
	var listed = provision.get("contents")
	if typeof(listed) != TYPE_ARRAY:
		return contents
	for nested in listed:
		if typeof(nested) != TYPE_DICTIONARY:
			continue
		var definition_id = str(nested.get("id", "")).strip_edges()
		var record = {"definition_id": definition_id, "source_module": _module_id()}
		if nested.has("quantity"):
			record["quantity"] = nested["quantity"]
		if _bool_field(nested, "takeable"):
			record["takeable"] = true
		var charges = _definition_charges(definition_id)
		if charges != null:
			record["charges_current"] = charges
		var inside = _contents_of(nested)
		if not inside.empty():
			record["container_contents"] = inside
		contents.append(record)
	return contents


#FUNCTION: How many uses a definition's instances start with
#Params: the id of the definition
#Returns: the number its `aspects.charges.max` states, or null where it states no
#	charges at all
#Notes: The pool every use of a thing draws on (ItemSchemas.md §8 - "the pool
#	all uses draw on"), which is a count and so the same in every system (§6). The
#	definition states how many there are and the instance holds how many are
#	left, because that is what a play spends (_spend_use). Null rather than 0 for
#	a definition without the aspect: that is not a thing with no charges, it is a
#	thing with nothing counted.
func _definition_charges(definition_id: String):
	var aspects = _item_definition(definition_id).get("aspects")
	if typeof(aspects) != TYPE_DICTIONARY:
		return null
	var charges = aspects.get("charges")
	if typeof(charges) != TYPE_DICTIONARY:
		return null
	if not ItemInstance.is_number(charges.get("max")):
		return null
	return int(charges["max"])


#FUNCTION: The definition a thing takes with it when it leaves the module
#Params: the id of the definition
#Returns: the module's own record for it, or {} where the module holds none
#Notes: §5's snapshot, taken whole: what the thing is - what it is called, what
#	it says, what it is worth, what it can be asked to do - copied off the module
#	at the moment the character picks it up, which is where the copy and the
#	module part company and are never reconciled afterwards (a copy is not a
#	reference). The whole record rather than a pair of words, because what a thing
#	is read by is the whole definition: a thing carried into a module that has
#	never heard of it has nothing else to be read by (_definition_of,
#	ItemProjection).
func _kept_definition(definition_id: String) -> Dictionary:
	return _item_definition(definition_id).duplicate(true)


#FUNCTION: A definition, as the module states it
#Params: the id of the item definition
#Returns: the record the module holds for it, or {} where it holds none
func _item_definition(definition_id: String) -> Dictionary:
	if typeof(loaded_items) != TYPE_DICTIONARY:
		return {}
	var definition = loaded_items.get(definition_id)
	return definition if typeof(definition) == TYPE_DICTIONARY else {}


#FUNCTION: The definition a thing is read by
#Params: the record of a thing in play - what stands in a room, or what the
#	character carries
#Returns: the module's definition of it, with what the record kept laid over it,
#	or {} where neither the module nor the record says anything about it
#Notes: One rule, and it degrades the way the records already written need it
#	to: a thing standing where the module put it kept nothing and is read by the
#	module exactly as it always was; a thing carried off kept a copy of the
#	definition it left (_kept_definition) and is read by that copy, so editing a
#	definition does not reach into a character's hands; and a thing the character
#	wrote for themselves, which the module never held at all, is read by the copy
#	alone. A save written before the copy was the whole definition kept the two
#	words and nothing else, which is the same rule read again: those two win over
#	the module's, everything else is the module's, and the form that older copy
#	was written in is read as the texts a definition states them in
#	(ModuleDocument.kept_as_definition).
func _definition_of(record) -> Dictionary:
	if typeof(record) != TYPE_DICTIONARY:
		return {}
	var id = str(record.get("definition_id", ""))
	var definition = _item_definition(id).duplicate(true)
	#The id the record names is the id the definition carries, whatever the module
	#	or the copy says: a thing is read as the definition it is addressed by
	#	everywhere else, and this is the one field a reader reads off the
	#	definition rather than off the map it was found in
	#	(ItemProjection.project names the capabilities it makes by it).
	if id != "":
		definition["id"] = id
	var kept = record.get("snapshot")
	if typeof(kept) == TYPE_DICTIONARY:
		var kept_definition = ModuleDocument.kept_as_definition(kept)
		for key in kept_definition:
			definition[key] = kept_definition[key]
	return definition


#FUNCTION: The definitions a holder's things are read by
#Params: the holder
#Returns: the module's own items, with what each thing lying there kept laid over
#	the definition of it
#Notes: The map handed to every reader of a thing - ModuleText's readers and
#	ItemProjection - built for the holder whose page is being drawn, so a page
#	reads the things on it by what each of them is rather than by what the loaded
#	module happens to hold. That is the whole of what carrying a thing between
#	modules needs, and why this is where the reading rule is applied rather than
#	in each reader: the readers take {id: definition} and know nothing else.
#	The module's map is the floor under it, for the reason a room's furniture has
#	never needed anything else: a thing still standing where the module put it
#	kept nothing and is the module's. Two of a definition read as one here, since
#	a holder is addressed by definition id (ItemSchemas.md §11 q10) - two things
#	of one definition are, to every reader of a holder's words, two the same.
func _definitions_for(holder: Dictionary) -> Dictionary:
	var definitions = loaded_items.duplicate(true) \
		if typeof(loaded_items) == TYPE_DICTIONARY else {}
	for record in _held_records(holder):
		if typeof(record) != TYPE_DICTIONARY or not record.has("snapshot"):
			continue
		var id = str(record.get("definition_id", ""))
		if id == "":
			continue
		definitions[id] = _definition_of(record)
	return definitions


#FUNCTION: Whether a module's record states a flag truly
#Params: the record, and the name of the field
#Returns: true only where the field is there and is the boolean true
#Notes: A field the module wrote as something else - a hand-written module's
#	"takeable": "yes" - is read as absent rather than converted, because bool() on
#	a string is not a reading of the module's meaning but a guess at it.
func _bool_field(record: Dictionary, field: String) -> bool:
	var value = record.get(field)
	return typeof(value) == TYPE_BOOL and bool(value)


#FUNCTION: The id of the module being played
#Params: None
#Returns: it, as the save names it (#129)
func _module_id() -> String:
	return str(loaded_module.get("id", ""))


#FUNCTION: A name for a new instance
#Params: the id of the definition it is made from
#Returns: a name no other instance of this play-through holds
#Notes: The definition's id and the count of the play's instances after it: a
#	name that says what the thing is, and that cannot be given twice while the
#	count only goes up (instance_counter). What carries it is a save, which
#	addresses what a container holds by it (_carried_record).
func _new_instance_id(definition_id: String) -> String:
	instance_counter = instance_counter + 1
	return "%s_%d" % [definition_id, instance_counter]


#FUNCTION: Take the count of instances up past what a save holds
#Params: None
#Returns: Nothing; instance_counter is set
#Notes: A game that resumes makes no instance of its own until something is
#	taken or put down, and then it must not name a new one what the save already
#	has. Every id in the file ends in the count of instances made before it, so
#	the largest number in it is where to go on from. Read of both lists a save
#	holds instances in: what is standing in the world and what the character
#	carries.
func _resume_instance_counter() -> void:
	instance_counter = max(_largest_instance_number(instances),
		_largest_instance_number(_inventory()))


#FUNCTION: The largest number the ids of a list of instances end in
#Params: the records
#Returns: that number, or 0 where none of them ends in one
func _largest_instance_number(records) -> int:
	var largest = 0
	if typeof(records) != TYPE_ARRAY:
		return largest
	for record in records:
		if typeof(record) != TYPE_DICTIONARY:
			continue
		var number = _trailing_number(str(record.get("id", "")))
		if number > largest:
			largest = number
	return largest


#FUNCTION: The number an instance id ends in
#Params: the id
#Returns: the digits after its last underscore, or 0 where there are none
#Notes: A save written by another writer may hold an id this game never made, so
#	an id with no number on the end is counted as 0 rather than refused: it takes
#	part in no instance's name.
func _trailing_number(id: String) -> int:
	var at = id.rfind("_")
	if at < 0 or at + 1 >= id.length():
		return 0
	var digits = id.substr(at + 1)
	if not digits.is_valid_integer():
		return 0
	return int(digits)


#FUNCTION: Where a space is, as a placement and as a holder
#Params: the region, the location, and the space those hold
#Returns: {"holder": "space", "region": id, "location": id, "space": id}
func _placement_at(region, location, space) -> Dictionary:
	if region == null or location == null or space == null:
		return {}
	return {"holder": "space", "region": region.locale_name,
		"location": location.locale_name, "space": space.locale_name}


#FUNCTION: The room the character is standing in, as a placement
#Params: None
#Returns: it, or {} where no place is loaded
#Notes: What a thing put down in the room carries, and what the room's own
#	instances carry: a placement, which is four keys and nothing more. The page
#	the player is looking at is this and a path, which is the game's own reading
#	of where a thing it offered was (current_holder).
func _placement_of_room() -> Dictionary:
	return _placement_at(current_region, current_location, current_space)


#FUNCTION: Where a space's things are, as the page reads it
#Params: the region, the location, and the space
#Returns: the room's placement with an empty path - the holder of its own things
func _holder_of_space(region, location, space) -> Dictionary:
	var holder = _placement_at(region, location, space)
	if holder.empty():
		return holder
	holder["path"] = []
	return holder


#FUNCTION: The holder of the room the character is standing in
#Params: the space's Locale
#Returns: its holder, or {} where no place is loaded
func _holder_of_room(space: Locale) -> Dictionary:
	return _holder_of_space(current_region, current_location, space)


#FUNCTION: The holder of what the character is carrying
#Params: None
#Returns: {"holder": "inventory", "path": []}, with a path in it for a container
#	they are carrying (_holder_with)
func _inventory_holder() -> Dictionary:
	return {"holder": "inventory", "path": []}


#FUNCTION: The holder one of a holder's things makes
#Params: the holder, and the id of the definition the thing was placed from
#Returns: the holder of what that thing holds
#Notes: The step names the definition rather than the instance, because that is
#	what a page offers and what every other search of a holder reads: two things
#	placed from one definition cannot be told apart by the definition, so the
#	first is the one meant (ModuleText.holds_of, ScriptsAndState.md §4 q10).
func _holder_with(holder: Dictionary, definition_id: String) -> Dictionary:
	var inner = holder.duplicate(true)
	var path = inner.get("path")
	if typeof(path) != TYPE_ARRAY:
		path = []
	inner["path"] = path + [definition_id]
	return inner


#FUNCTION: The holder the last step of a path was taken in
#Params: the holder
#Returns: the holder of the thing that path's last step names, or the same holder
#	where the path names no step
func _holder_parent(holder: Dictionary) -> Dictionary:
	var parent = holder.duplicate(true)
	var path = parent.get("path")
	if typeof(path) != TYPE_ARRAY or path.empty():
		return parent
	var shorter = []
	for i in range(path.size() - 1):
		shorter.append(path[i])
	parent["path"] = shorter
	return parent


#FUNCTION: The records a holder holds
#Params: the holder
#Returns: the instance records lying there, in the order they were made, or []
#	where the holder holds nothing
#Notes: A holder's things are kept in one of two places, and this is where the
#	two are told apart for reading. What stands in a room is the play-through's
#	own list of instances, read by the placement each record carries - a carried
#	instance carries none and is in nobody's room (ItemInstance.validate) - and
#	what lies inside something is that thing's own container_contents. A path is
#	walked the same way in either, so a chest inside a carried sack is read as
#	readily as one standing in a room.
#	The room's own list is built here rather than kept beside `instances`,
#	because a filter and a list kept in step by hand are two things that can come
#	apart. The records in it are the play's own - the same Dictionaries - so what
#	is read here is what is written there.
func _held_records(holder: Dictionary) -> Array:
	var records = []
	if str(holder.get("holder", "")) == "inventory":
		records = _inventory()
	elif typeof(instances) == TYPE_ARRAY:
		for record in instances:
			if typeof(record) != TYPE_DICTIONARY:
				continue
			if _placement_is(record.get("placement"), holder):
				records.append(record)
	var path = holder.get("path")
	if typeof(path) != TYPE_ARRAY:
		return records
	for step in path:
		records = _contents_named(records, str(step))
	return records


#FUNCTION: What the character carries
#Params: None
#Returns: their inventory - the list their document states (CharacterSchema.md,
#	ItemInstance.validate's world=false) - made here if the character has none
#Notes: One place the list is reached for, so a character that arrived without
#	one - a bare singleton, a document written before the field existed - gains
#	it once rather than at every use of it.
func _inventory() -> Array:
	if typeof(pSingleton.pc.inventory) != TYPE_ARRAY:
		pSingleton.pc.inventory = []
	return pSingleton.pc.inventory


#FUNCTION: Whether a placement is the place a holder names
#Params: the placement a record carries, or anything else where it carries none
#	holder - the holder
#Returns: true when the record stands in that room
func _placement_is(placement, holder: Dictionary) -> bool:
	if typeof(placement) != TYPE_DICTIONARY \
			or str(placement.get("holder", "")) != "space":
		return false
	if str(placement.get("region", "")) != str(holder.get("region", "")):
		return false
	if str(placement.get("location", "")) != str(holder.get("location", "")):
		return false
	return str(placement.get("space", "")) == str(holder.get("space", ""))


#FUNCTION: The first record in a list placed from a definition
#Params: the records, and the id of the definition
#Returns: the record, or {} where the list has none of that definition
#Notes: The first, for the reason every other search of a holder reads the first
#	(ScriptsAndState.md §4 q10).
func _record_named(records, definition_id: String) -> Dictionary:
	if typeof(records) != TYPE_ARRAY:
		return {}
	for record in records:
		if typeof(record) != TYPE_DICTIONARY:
			continue
		if str(record.get("definition_id", "")) == definition_id:
			return record
	return {}


#FUNCTION: What one thing in a holder holds
#Params: the records of a holder, and the id of the definition it was placed from
#Returns: that record's container_contents, or [] where nothing here is that
#	definition or it holds nothing
func _contents_named(records, definition_id: String) -> Array:
	var inside = _record_named(records, definition_id).get("container_contents")
	return inside if typeof(inside) == TYPE_ARRAY else []


#FUNCTION: The record a holder holds of a definition
#Params: the holder, and the id of the definition
#Returns: the record, or {} where the holder has none
#Notes: What every verb the player presses is looked up by, so a thing the page
#	offered and the thing the verb acts on are found the same way - and in the
#	holder the page was drawn in, so a thing inside a chest is acted on inside the
#	chest rather than in the room the chest stands in.
func _record_at(holder: Dictionary, definition_id: String) -> Dictionary:
	return _record_named(_held_records(holder), definition_id)


#FUNCTION: The row of a list one definition was placed at
#Params: the records, and the id of the definition
#Returns: {"list": records, "index": the row}, or {} where the list has none of
#	that definition
func _row_named(records, definition_id: String) -> Dictionary:
	if typeof(records) != TYPE_ARRAY:
		return {}
	for i in range(records.size()):
		var record = records[i]
		if typeof(record) != TYPE_DICTIONARY:
			continue
		if str(record.get("definition_id", "")) == definition_id:
			return {"list": records, "index": i}
	return {}


#FUNCTION: Where in the play one of a holder's things is held
#Params: the holder, and the id of the definition the player named
#Returns: {"list": the list the record is in, "index": its row}, or {} where the
#	holder has no such thing
#Notes: Where _held_records reads the two places a holder's things are kept
#	alike, this is where they are told apart for writing: a room's things are in
#	the play-through's own list, read by the placement each record carries, and a
#	container's contents are the array that record itself holds. Either way it is
#	the same record, so what is moved from one to the other is the thing itself
#	and not a copy of it (_take_record).
func _record_place(holder: Dictionary, definition_id: String) -> Dictionary:
	var path = holder.get("path")
	if typeof(path) == TYPE_ARRAY and not path.empty():
		var parent = _holder_parent(holder)
		var inside = _contents_named(_held_records(parent), str(path[path.size() - 1]))
		return _row_named(inside, definition_id)
	if str(holder.get("holder", "")) == "inventory":
		return _row_named(_inventory(), definition_id)
	if str(holder.get("holder", "")) == "space" and typeof(instances) == TYPE_ARRAY:
		for i in range(instances.size()):
			var record = instances[i]
			if typeof(record) != TYPE_DICTIONARY:
				continue
			if not _placement_is(record.get("placement"), holder):
				continue
			if str(record.get("definition_id", "")) == definition_id:
				return {"list": instances, "index": i}
	return {}


#FUNCTION: Take a thing out of the holder it lies in
#Params: the holder, and the id of the definition the player named
#Returns: the record, out of the list it was in, or {} where the holder has no
#	such thing
#Notes: The record travels - it is the Dictionary the page was drawn from, not a
#	copy - so whatever a container itself holds goes with it.
func _take_record(holder: Dictionary, definition_id: String) -> Dictionary:
	var place = _record_place(holder, definition_id)
	if place.empty():
		return {}
	var list = place["list"]
	var record = list[place["index"]]
	list.remove(place["index"])
	return record


#FUNCTION: A record as the character carries it
#Params: the record, from wherever it was
#Returns: the same record, moved onto the character's inventory
#Notes: A carried instance states no placement - ItemInstance.validate refuses
#	one, because the character is the container it lies in - so the placement the
#	record carried is taken off it. A record that stood inside a container has
#	neither an id nor a definition of its own yet, since nothing addressed it
#	where it lay, so it is given both here. This is the moment a thing stops
#	being the module's: it takes a copy of the definition it leaves with it
#	(_kept_definition), and the module it came from with that, so what it is does
#	not change under it afterwards (ItemSchemas.md §5's Portability) - and a
#	thing the character wrote for themselves has both already, and came from no
#	module, which is why the copy is what decides and not the id.
func _carried_record(record: Dictionary) -> Dictionary:
	record.erase("placement")
	if str(record.get("id", "")) == "":
		record["id"] = _new_instance_id(str(record.get("definition_id", "")))
	if not record.has("snapshot"):
		var kept = _kept_definition(str(record.get("definition_id", "")))
		if not kept.empty():
			record["snapshot"] = kept
			record["source_module"] = _module_id()
	return record


#FUNCTION: A record as a thing standing in a room
#Params: the record, and the placement of the room it is put down in
#Returns: the same record, standing there
#Notes: What is put down can be picked up again, so the flag the module writes
#	on the things a player may carry off is written here too, whatever the record
#	was before (ItemSchemas.md §4's takeable, §5's placement). A room a thing is
#	put down in is one the record is placed in, so it leaves the character's
#	inventory in the same breath.
#	A placement states the module it is a placement in (ItemInstance.validate),
#	which is the module a thing was placed from - and a thing the character wrote
#	for themselves was placed from no module at all, so it is the module it has
#	just been put down in that the record comes to state. What the thing *is* is
#	still its own copy, which wins over that module's map wherever the two
#	disagree (Game._definitions_for): the module named here is where it lies and
#	nothing about what it is.
func _placed_record(record: Dictionary, placement: Dictionary) -> Dictionary:
	record["placement"] = placement.duplicate(true)
	record["takeable"] = true
	if str(record.get("id", "")) == "":
		record["id"] = _new_instance_id(str(record.get("definition_id", "")))
	if str(record.get("source_module", "")) == "":
		record["source_module"] = _module_id()
	return record


#FUNCTION: What a holder holds, in the shape a module states things in
#Params: the holder
#Returns: one {id, quantity?, contents?} per thing lying there, in the order they
#	stand
#Notes: The module states a thing as {id, quantity?, contents?} (ModuleSchemas.md
#	§4) and every reader of what a holder states reads that shape: the line about
#	what is here, which things earn a button, what a container is opened onto
#	(ModuleText.what_lines, doable, holds_of). The play's instances say the same
#	things in the format's own words for them (definition_id, container_contents),
#	so this is where one is read as the other - and then a room of the play's own
#	things, and a chest in it, are read with the module's own readers, one list
#	either way. The difference between the two lists is where each thing is now.
#	Asked for when it is wanted rather than kept beside the instances, so what is
#	on a screen cannot be a stale copy of what the play holds.
func _shown_provisions(holder: Dictionary) -> Array:
	return _provision_view(_held_records(holder))


#FUNCTION: Records as things a holder states
#Params: the records - instances, or the contents of one
#Returns: the same things in the shape a module states a provision in
func _provision_view(records) -> Array:
	var stated = []
	if typeof(records) != TYPE_ARRAY:
		return stated
	for record in records:
		if typeof(record) != TYPE_DICTIONARY:
			continue
		var thing = {"id": str(record.get("definition_id", ""))}
		if record.has("quantity"):
			thing["quantity"] = record["quantity"]
		var inside = record.get("container_contents")
		if typeof(inside) == TYPE_ARRAY and not inside.empty():
			thing["contents"] = _provision_view(inside)
		stated.append(thing)
	return stated


#FUNCTION: The verbs the holder itself gives a thing
#Params: the holder, and the record of the thing the player named
#Returns: [] or one {id, label} per verb the game puts on it there, after the
#	module's own
#Notes: The module states what a thing answers with; what can be done with it
#	where it lies is the game's own question, and the answer belongs to the holder
#	rather than to the definition - the same thing answers differently in a room
#	and in a hand:
#	  - what stands in a room the module marked `takeable` can be taken, and only
#	    that: a door, a tree and a chest standing in a room are things a room
#	    states it holds and are not things a player carries off
#	    (ModuleSchemas.md §4, ItemSchemas.md §12);
#	  - what the character carries can always be put down, and can be readied or
#	    put away where its definition states an `equip` aspect. The one thing
#	    about a thing that is the play's and not the definition's is whether it is
#	    being worn, so it is asked of the instance (§5).
#	The label is the game's word for the verb, as a module's verbs are labelled
#	by the module (ModuleText.verbs_of): the module has no word for taking a
#	thing, because what a player may carry off is a fact about a placement and
#	not prose.
func _holder_verbs(holder: Dictionary, record: Dictionary) -> Array:
	if record.empty():
		return []
	if str(holder.get("holder", "")) == "inventory":
		var verbs = []
		if _can_equip(record):
			if _bool_field(record, "equipped"):
				verbs.append({"id": UNEQUIP_VERB, "label": UNEQUIP_VERB.capitalize()})
			else:
				verbs.append({"id": EQUIP_VERB, "label": EQUIP_VERB.capitalize()})
		verbs.append({"id": DROP_VERB, "label": DROP_VERB.capitalize()})
		return verbs
	if _bool_field(record, "takeable"):
		return [{"id": TAKE_VERB, "label": TAKE_VERB.capitalize()}]
	return []


#FUNCTION: The game's own verbs, per thing a holder holds
#Params: the holder
#Returns: {definition id: [{id, label}]} for each thing the game puts a verb on
#	there, or {} where it puts one on nothing
#Notes: Handed to ModuleText.doable rather than added to the options after it,
#	because whether a thing earns a button at all is that function's question:
#	a thing the module wrote nothing about - most of what the source left in its
#	chests is a name and no more - would otherwise never be offered, and could
#	never be picked up. Per definition, because that is how a holder is addressed
#	and how its things are offered.
func _holder_verbs_for(holder: Dictionary) -> Dictionary:
	var added = {}
	for record in _held_records(holder):
		if typeof(record) != TYPE_DICTIONARY:
			continue
		var id = str(record.get("definition_id", ""))
		if added.has(id):
			continue
		var verbs = _holder_verbs(holder, record)
		if not verbs.empty():
			added[id] = verbs
	return added


#FUNCTION: Whether a thing in the character's hands states that it is worn
#Params: the record of the thing
#Returns: true where the definition it is read by carries an `equip` aspect
#Notes: The presence of the aspect is the whole of what can be equipped - "one
#	thing, one place to be worn" (ItemSchemas.md §5). The slot it names is which
#	place, and nothing enforces one thing to a place yet: two rings are both worn
#	on the fingers, which is a question about capacity and not about this.
#	Read off the definition the record is read by rather than off the module
#	(_definition_of), so a thing the character wrote for themselves is worn on
#	the same terms as one a module holds.
func _can_equip(record: Dictionary) -> bool:
	var aspects = _definition_of(record).get("aspects")
	if typeof(aspects) != TYPE_DICTIONARY:
		return false
	return typeof(aspects.get("equip")) == TYPE_DICTIONARY


#FUNCTION: Take a thing from where it lies into the character's hands
#Params: the holder the page is on, and the id of the definition the player named
#Returns: what to say, or "" where the holder has no such thing
#Notes: The whole stack moves: a thing's `quantity` is how many of it there are
#	and nothing here can want some of them (ItemSchemas.md §5, #126's tail). What
#	is taken is the record the page was drawn from, so it leaves the list it was
#	in - a container's own, if that is where it was - and arrives on the character
#	with no placement of its own (_carried_record, GameSave.gd's header).
func _take(holder: Dictionary, definition_id: String) -> String:
	if str(holder.get("holder", "")) != "space":
		return ""
	#The page's own words for the thing, read before it moves: what it is called
	#	where it lies is what the player just read on the button that took it,
	#	which is what a thing put down and picked up again is named by too.
	var definitions = _definitions_for(holder)
	var taken = _take_record(holder, definition_id)
	if taken.empty():
		return ""
	_inventory().append(_carried_record(taken))
	return TAKEN % ModuleText.thing_name(definition_id, definitions)


#FUNCTION: Put a thing the module holds into the character's hands
#Params: the id of the definition the thing is made from
#Returns: Nothing; a definition the module does not hold is reported and nothing
#	is given
#Notes: A thing handed over rather than picked up, which is what the original's
#	own scripts do with GiveItem and what a converted line the author wrote but
#	never scripted comes to (the converter's GIVEN_BY_THE_WORDS). The record is
#	made here and not taken from anywhere, so it arrives on the character the way
#	a thing taken off a floor does - the same carried record, the same id and
#	snapshot (Game._carried_record) - and what a save writes and what a `carries`
#	condition asks after do not depend on how the thing was come by. A thing the
#	character already has is given again: two of a thing is two records, which is
#	what two of a thing taken off a floor is too.
func _give_thing(definition_id: String) -> void:
	if _item_definition(definition_id).empty():
		push_warning("GiveThing: this module holds no definition '%s'." % definition_id)
		return
	_inventory().append(_carried_record({"definition_id": definition_id}))


#FUNCTION: Somebody says a line as the play walks into the room
#Params: who - the id the module placed the person under
#	line - the words, as the author wrote them
#	space - the room the play is arriving in
#Returns: Nothing; the line is recorded for the room's own words to end with
#Notes: The name is resolved now rather than when the room is drawn, so a line
#	stays attributed to whoever said it even after they have left: a person a
#	script moves out in the same breath as they speak is still named as the
#	speaker. The name is the one the room would have used for them
#	(ModuleText.person_name), and a speaker the room does not hold - which a
#	module may state, a person being somewhere the play has not been placed - is
#	named by the id the module placed them under, rather than left unattributed.
#	Read out by ModuleText.said_lines and emptied by the next arrival
#	(Game.change_node, Game.show_space).
func _say_line(who: String, line: String, space: Locale) -> void:
	var name_text = who
	var person = _occupant_record(space, who)
	if person != null:
		var shown = ModuleText.person_name(person, loaded_creatures)
		if shown != "":
			name_text = shown
	said_here.append({"name": name_text, "line": line})


#FUNCTION: Put down what the character is carrying
#Params: the holder the page is on, and the id of the definition the player named
#Returns: what to say, or "" where they carry no such thing
#Notes: It is put down in the room the character is standing in, which is not the
#	page when the page is a container of theirs: dropping a key out of a carried
#	sack leaves it on the floor of the room, not inside the sack. The record
#	leaves whichever list it was in - the sack's own, if that is where it was -
#	and is placed in the room, where it is the player's to pick up again
#	(_placed_record).
func _drop(holder: Dictionary, definition_id: String) -> String:
	if str(holder.get("holder", "")) != "inventory":
		return ""
	#The character's own words for the thing, read while it is still theirs.
	var definitions = _definitions_for(holder)
	var put_down = _take_record(holder, definition_id)
	if put_down.empty():
		return ""
	instances.append(_placed_record(put_down, _placement_of_room()))
	return DROPPED % ModuleText.thing_name(definition_id, definitions)


#FUNCTION: Ready what the character is carrying, or put it away again
#Params: the holder the page is on, the id of the definition, and whether it is to
#	be worn
#Returns: what to say, or "" where they carry no such thing, or the definition
#	states nothing to be worn in
#Notes: The flag is written on the instance and nowhere else. What the character
#	is wearing is a fact about the play-through and not about the character's
#	sheet: a bonus that reached player_capabilities would be written into the
#	character by the next save and would outlive the thing that gave it, which is
#	what §5's projection exists to avoid (ItemProjection). Putting a thing away
#	removes the flag rather than writing false, so a save says what is worn.
func _equip(holder: Dictionary, definition_id: String, worn: bool) -> String:
	if str(holder.get("holder", "")) != "inventory":
		return ""
	var record = _record_at(holder, definition_id)
	if record.empty() or not _can_equip(record):
		return ""
	if worn:
		record["equipped"] = true
	else:
		record.erase("equipped")
	var name_text = ModuleText.thing_name(definition_id, _definitions_for(holder))
	return (EQUIPPED if worn else UNEQUIPPED) % name_text


#FUNCTION: What the character is wearing, as capabilities
#Params: None
#Returns: an Array of Char_Capability, one or two per thing worn
#Notes: What a fight reads beside the sheet and never writes into it
#	(ItemProjection): the character is asked what they are carrying and what of it
#	is on them, and the definition each thing is read by - what it kept where it
#	was carried off a module, over what this module says (_definition_of) - says
#	what it is worth. So a thing carried in from another module, or one the
#	character wrote for themselves, is worn to the same effect here as the thing
#	the module holds: §5's portability is the copy's numerals, not a second
#	answer about what a thing of that name is worth.
func _worn_capabilities() -> Array:
	var caps = []
	for record in _inventory():
		if typeof(record) != TYPE_DICTIONARY:
			continue
		caps = caps + ItemProjection.project(_definition_of(record),
			record, pSingleton.pc)
	return caps


#FUNCTION: Whether a thing's use may be taken up at all
#Params: holder - the page's holder, which is where the thing the player named
#	lies
#	item_id - the id of the definition the thing was placed from
#	verb_id - which verb, the id the use is stated under
#Returns: true where the use states no condition, or the condition holds
#Notes: A use may ask something of the play before it is answered - the chest
#	that wants a key - and this is the one place that is read, at the top of
#	show_verb and before any verb is answered. Read once so a gated use is
#	refused on the same terms whichever verb it is, and read by the same reader a
#	choice and an arrival action are read by (_requires_holds), so a module
#	cannot come to disagree with itself about what it asks. A verb the definition
#	does not state is not a use and asks nothing: the game's own verbs - take,
#	drop, equip, look - are the game's and are never gated.
#	The use is the one the thing is read by, which for a thing carried off is the
#	copy it took with it (_definitions_for): a use a module wrote for a thing of
#	that name is not something a thing from elsewhere can be asked to do, and a
#	thing the character wrote for themselves asks what it says.
func _use_holds(holder: Dictionary, item_id: String, verb_id: String) -> bool:
	var use = ModuleText.use_of(item_id, verb_id, _definitions_for(holder))
	if use.empty():
		return true
	return _requires_holds(current_space, use.get("requires"), _here_was_visited())


#FUNCTION: Whether the room the play is standing in has been shown before
#Params: none
#Returns: the current space's own mark, or false where there is no room at all
#Notes: The mark an arrival's `visited` condition is read against, for the one
#	other reader that can ask it (Game._use_holds): a use is pressed from a room
#	the play is already standing in, so the answer is the room's own - and a
#	thing carried into a page that is not a room asks nothing about one.
func _here_was_visited() -> bool:
	if current_space == null:
		return false
	return bool(current_space.visited)


#FUNCTION: Ask a carried thing to do one of the things it can be asked to do
#Params: the holder the page is on, the id of the definition, and the verb - the
#	id of one of the definition's uses
#Returns: what to say, or "" where the holder is not the character's own
#Notes: A use is a verb with an effect behind it, and this is where the effect
#	comes off: a thing in the character's hands does what the module says it does,
#	which is where "use those items to do stuff" lands (ScriptsAndState.md §9).
#	A thing still lying in a room answers with the module's words and does
#	nothing, because what a use does is done to the character and the player has
#	not picked the thing up - the words are worth reading where it lies and the
#	effect is not theirs to have yet (show_verb).
#	The words are the module's own where it wrote them for the use coming off and
#	the game's where it did not, as at every other verb. What the use costs is
#	spent only where it came off, and a use asking for something nothing works
#	out yet is said rather than pretended (_use_can_resolve).
func _use(holder: Dictionary, definition_id: String, use_id: String) -> String:
	if str(holder.get("holder", "")) != "inventory":
		return ""
	var record = _record_at(holder, definition_id)
	if record.empty():
		return ""
	#What the thing is, as the character's own page reads it: the definition it
	#	took with it where it was carried off a module (ItemSchemas.md §5), over
	#	the module's where the module still holds one.
	var definitions = _definitions_for(holder)
	var name_text = ModuleText.thing_name(definition_id, definitions)
	var use = ModuleText.use_of(definition_id, use_id, definitions)
	if use.empty():
		return ""
	if not _use_can_resolve(use):
		return NOT_RESOLVED % [use_id, name_text]
	if _use_is_spent(record, use):
		var empty_words = ModuleText.use_text(definition_id, use_id, definitions, "empty")
		return empty_words if empty_words != "" else NOTHING_LEFT % name_text
	_apply_use(use)
	_spend_use(holder, record, definition_id, use)
	var words = ModuleText.use_text(definition_id, use_id, definitions)
	return words if words != "" else USED % [use_id, name_text]


#FUNCTION: Whether a use is one the game can work out
#Params: the use, as the module states it
#Returns: true when asking the thing for this use is something the game can carry
#	out
#Notes: Three things it cannot yet, and each is said rather than pretended
#	(#128's tail, #126's): a resolution that is a check against a capability or a
#	contest against somebody - both want a roll this game does not make - an
#	effect on a stat nothing applies, which is a capability of the character's the
#	sheet would have to be written to, and a cost in units of a stack, because
#	nothing spends part of a stack yet. A use that states none of these is worked
#	out: a thing asked to do something it says nothing about does it (the verb
#	came off, which is what USED says).
func _use_can_resolve(use: Dictionary) -> bool:
	var resolution = use.get("resolution")
	if typeof(resolution) == TYPE_DICTIONARY \
			and str(resolution.get("kind", "auto")).strip_edges() != "auto":
		return false
	var consumes = use.get("consumes")
	if typeof(consumes) == TYPE_DICTIONARY \
			and ItemInstance.is_number(consumes.get("quantity")):
		return false
	var effect = use.get("effect")
	if typeof(effect) != TYPE_DICTIONARY:
		return true
	var stats = effect.get("stats")
	if typeof(stats) != TYPE_ARRAY or stats.empty():
		return true
	for stat in stats:
		if str(stat).strip_edges().to_lower() != "health":
			return false
	#An effect has to say how much, and a level whose backend is not decided yet
	#	says nothing the game can apply (#122's open scale).
	return _amount_of(effect.get("amount")) != 0


#FUNCTION: Whether the pool a thing's uses draw on is spent
#Params: the record, and the use
#Returns: true when the record holds charges and fewer of them are left than the
#	use costs
#Notes: A thing with no charges of its own - a definition with no `charges`
#	aspect - is never spent: nothing counts it, so nothing can run out
#	(_definition_charges). Nor is a use that is the thing's own last: there is no
#	second use to refuse, because the first one took the thing off the character
#	(_use_is_the_thing).
func _use_is_spent(record: Dictionary, use: Dictionary) -> bool:
	if not ItemInstance.is_number(record.get("charges_current")):
		return false
	return int(record["charges_current"]) < _use_costs(use)


#FUNCTION: How many charges a use costs
#Params: the use
#Returns: what its `consumes.charges` states, or one where it states no cost
#Notes: One is the cost of a use that draws on a pool and says nothing more
#	(ItemSchemas.md §8 states `consumes.charges` for the uses that cost more). A
#	use that is the thing's own last costs no charges and is not asked for any
#	(_use_is_the_thing), so a thing with no pool is not refused it by arithmetic.
func _use_costs(use: Dictionary) -> int:
	var consumes = use.get("consumes")
	if typeof(consumes) != TYPE_DICTIONARY:
		return 1
	if not ItemInstance.is_number(consumes.get("charges")):
		return 1
	return int(consumes["charges"])


#FUNCTION: Whether a use is the thing's own last, rather than a draw on its pool
#Params: the use
#Returns: true where the use states `consumes` as true
#Notes: ItemSchemas.md §8's other form of a cost, and the one a potion is
#	written with: the use does not spend some of the thing, it spends the thing,
#	and the thing is taken off the character when the use comes off whether it
#	holds charges or none. Read as a real true rather than as whatever is
#	truthy, so a module that wrote a string or a number here is offered the use
#	and nothing is taken for it, which is the shape the schema refuses at all
#	(ItemDocument's own check).
func _use_is_the_thing(use: Dictionary) -> bool:
	var consumes = use.get("consumes")
	return typeof(consumes) == TYPE_BOOL and consumes


#FUNCTION: Apply what a use does to the play
#Params: the use, as the module states it
#Returns: Nothing; this play-through's own state is what changes
#Notes: The stats are named capabilities and the amount is written in the
#	system's notation (§6, §8), so what it comes to is read from the backend
#	number the author entered while the scale is undecided (#122). Health is the
#	one this resolves, because hit points are the one stat this play-through
#	keeps of its own; anything else the module asks for is turned into a refusal
#	before this is reached (_use_can_resolve).
func _apply_use(use: Dictionary) -> void:
	var effect = use.get("effect")
	if typeof(effect) != TYPE_DICTIONARY:
		return
	var stats = effect.get("stats")
	if typeof(stats) != TYPE_ARRAY:
		return
	var amount = _amount_of(effect.get("amount"))
	for stat in stats:
		if str(stat).strip_edges().to_lower() == "health":
			_heal(amount)


#FUNCTION: What an amount written in the system's notation comes to
#Params: the amount as the module writes it - a level, {raw, backend} (§6) - or a
#	bare number in a module that wrote one
#Returns: the number, or 0 where there is none the game can read
#Notes: §6's rule, read where every other one of the module's numbers is read as
#	a play value, so a use's effect and a worn thing's defence agree about what an
#	undecided scale means (ItemProjection.level_number).
func _amount_of(written) -> int:
	return ItemProjection.level_number(written)


#FUNCTION: Spend what a use costs
#Params: the holder the page is on, the record, the id of its definition, and the
#	use
#Returns: Nothing; something is spent - the record's pool, the thing itself, or
#	both - and the thing is taken off the character when it is gone
#Notes: The pool is the definition's `charges.max`, held on the instance as what
#	is left of it (charges_current), because what a play spends is the play's. A
#	thing whose last charge has just gone is gone: it is not a thing with no
#	charges left but a spent thing (ItemSchemas.md §8, §5's instance, which a
#	save does not keep for nothing).
#
#	A use that states `consumes` as true is the thing's own last, and that is the
#	whole of what it costs: a potion is drunk, and the potion goes. A thing the
#	module also gave a pool is gone with it, whatever the pool still held - the
#	use spent the thing rather than a charge of it, and what a gone thing holds
#	is not a number a save has any use for.
func _spend_use(holder: Dictionary, record: Dictionary, definition_id: String,
		use: Dictionary) -> void:
	if _use_is_the_thing(use):
		_take_record(holder, definition_id)
		return
	if not ItemInstance.is_number(record.get("charges_current")):
		return
	var left = int(record["charges_current"]) - _use_costs(use)
	record["charges_current"] = max(left, 0)
	if left <= 0:
		_take_record(holder, definition_id)


#FUNCTION: Give the play-through its hit points back
#Params: how many
#Returns: Nothing; character_state's hit points are raised, never past whole
#Notes: The most a character comes back to is their own Health - what their sheet
#	carries, and what a fight brings them to (playerCharacterTemplate.health_max,
#	_start_character_state) - so a use that heals past it is worth nothing more.
#	Asked at the moment it is spent, so a character whose sheet changed underneath
#	the play is healed in the sheet they have. The box beside the play is written
#	again, as it is when a fight spends them.
func _heal(amount: int) -> void:
	if amount <= 0:
		return
	character_state["hp"] = min(int(character_state.get("hp", 0)) + amount,
		int(pSingleton.pc.health_max()))
	_draw_character_sheet()


#FUNCTION: Show what the character is carrying
#Params: None
#Returns: Nothing; the page takes the place of the room's text
#Notes: A page in the room rather than a window of its own, drawn the way a
#	container's contents are (show_contents): a line naming what is carried and
#	then each thing offered by its own replies, which is what keeps the keyboard
#	working with nothing new - Tab reaches the Inventory option in the room, Enter
#	opens it, and from there each thing is reached the way a chest's contents are
#	(ScriptsAndState.md §9, the two-key rule).
#	The line is the construction the room's own line is, in the character's words
#	instead of the room's (ModuleText.what_lines, CARRYING_LINE), so a potion
#	reads as "a potion" here and where it was lying.
#	Nothing here is a place: nothing is marked and no save is written for it, and
#	the way back renders the room again through show_space, the one place a space
#	reaches the screen.
func show_inventory() -> void:
	current_holder = _inventory_holder()
	var words = CARRYING_LINE % "nothing"
	var listed = ModuleText.what_lines(_shown_provisions(current_holder),
		_definitions_for(current_holder), CARRYING_LINE)
	if not listed.empty():
		words = PoolStringArray(listed).join("\n")
	create_response(words)
	clear_prior_options()
	_add_thing_options(current_holder)
	create_option(BACK_LABEL, BACK_TOKEN)
	focus_first_option()


#FUNCTION: Show a space
#Params: the space's Locale
#Returns: Nothing
#Notes: The render-only path. Actions are dispatched by change_node() before
#	it calls this, so restoring a save on an action space (a die roll, a
#	conflict test) shows that space again instead of running the action.
#	It is also the one place a space reaches the screen, so it is where a
#	play-through's record of where it has been is kept (Locale.visited). The
#	mark is unconditional: the space a save records was arrived at too, and it
#	is set before the save below, so the arrival is in the file that records it.
#	A thing the module has replies for is offered after the space's own options
#	(_add_thing_options), which is the one other way a screen is reached from
#	here.
#	An option the play-through does not meet the condition of is not offered at
#	all (_option_offered): a person the module no longer has here is not
#	somebody to talk to, and a line the original guarded with a flag is the line
#	for a play-through in that state. The keyboard still lands on the first
#	option that is there, so what a space is for is unmoved.
func show_space(space: Locale) -> void:
	current_space = space
	space.visited = true
	#The page is this room's before anything is read out of it, because what is
	#	here and what can be done with it are read from the play's own things
	#	rather than from the document (current_holder, _shown_provisions).
	current_holder = _holder_of_room(space)
	#A dead play-through is told so in the room's own voice, after the room's own
	#	words: the room still says what is here and what it offers, and the game's
	#	last word is the state the play is in (DEAD_LINE).
	var words = space_text(space)
	#What was said as the play walked in belongs to that arrival and is said
	#	once: the room is read out of it here and the record emptied, so a room
	#	rendered again without an arrival - a talk ending, a save restored, the
	#	room shown over itself - does not say it a second time (said_here,
	#	change_node).
	said_here = []
	if character_is_dead():
		words = words + "\n" + DEAD_LINE
	create_response(words)
	clear_prior_options()
	for i in range(space.options_array.size()):
		if i < space.destinations_array.size() and _option_offered(space, i):
			create_option(space.options_array[i], space.destinations_array[i])
	#What the character carries comes after the ways on and before the things
	#	standing here. After them, because it is the character's own page rather
	#	than something in the place; before the things, because what is lying here
	#	is the last thing the room has to offer and is offered last. Only where
	#	they are carrying something: a room is not one option longer for a
	#	character with empty hands.
	if not _inventory().empty():
		create_option(INVENTORY_LABEL, INVENTORY_TOKEN)
	_add_thing_options(current_holder)
	#Everything the room offers is still listed and none of it can be done, so a
	#	player reads what the room is for and what being dead costs them. The
	#	disabling is said over the room and not over every option the game makes:
	#	a conflict's screens build their buttons through create_option too, and one
	#	of them is the way out of the fight that just killed the player, so it is
	#	here - after the room's own options and its things - and nowhere earlier.
	#	The day a module can ask for an action a dead character may take ("Pray",
	#	"Wait"), this is the line that spares that one.
	if character_is_dead():
		_disable_dead_options()
	focus_first_option()
	#A space is where the game writes its own save; the flag keeps the opening
	#	render out of it (see autosave_armed).
	if autosave_armed:
		_autosave()


#FUNCTION: Draw the room's options as things a dead character cannot do
#Params: None
#Returns: Nothing; every option on screen is disabled, with the reason on it
#Notes: Nothing comes off the screen, so what the room offers is still read; each
#	option also leaves the keyboard's path (focus_mode), because a button that
#	cannot be pressed should not be where Tab stops. The reason is the one the
#	header's own unbuilt Chat button states its own with (hint_tooltip).
func _disable_dead_options() -> void:
	for option in options_container.get_children():
		option.disabled = true
		option.hint_tooltip = DEAD_HINT
		option.focus_mode = Control.FOCUS_NONE


#FUNCTION: Whether a space offers one of its own options
#Params: the space, and the option's row in the space's three parallel arrays
#Returns: true when the option is shown, which is what an option that asks
#	nothing always is
#Notes: An option past the end of the array asks nothing: a space built by a
#	loader that states no conditions (the XML one) has no rows to read. What an
#	option does ask is read by the one reader a space's own actions are read by
#	(_requires_holds), so a choice and an action cannot come to disagree about
#	what the module means.
#	`visited` is answered true here without being asked: a choice is only ever
#	offered on a screen, and a screen is a space that has been shown, so the
#	place has been visited by the time any option of it is read
#	(ModuleDocument._validate_requires says the same of writing one).
func _option_offered(space: Locale, index: int) -> bool:
	if index >= space.requires_array.size():
		return true
	return _requires_holds(space, space.requires_array[index], true)


#FUNCTION: Whether a condition holds
#Params: the space the condition is read on, the condition as the module states
#	it (or null where it asks nothing), and whether that space had already been
#	shown before this arrival
#Returns: true when what the condition asks for is the case
#Notes: The one place a condition in the module is read, so an option asking for
#	somebody who is not here and an action asking for a state the play-through is
#	not in are answered the same way, and every screen answers alike.
#	A person has to be standing in this space, which is what the option is on: a
#	conversation is something done with somebody in the room, and a person the
#	play-through has seen leave is no longer offered. A flag has to be the number
#	the condition names, with a flag nothing has set reading as 0 - the way the
#	original's GetLocalInt answers for one. A condition asking several things -
#	`flags`, one test for each - asks all of them, and one that does not hold is
#	enough to leave the option out. That is what lets a converted conversation
#	offer its openings one at a time with nothing ordering them: each option
#	states the whole of the state its opening belongs to, so exactly one passes.
#	`visited` is the play-through's own record of where it has been, read for
#	this arrival and not for the screen: an action asking `{visited: false}` runs
#	the first time the room is walked into and never again, which is how a thing
#	that happens once happens once with no flag to say so, and one asking
#	`{visited: true}` is what a room does to somebody who has been here before.
#	A condition that is not an object, and a space whose options carry no
#	condition at all, ask nothing and always hold.
#	`carries` asks the other way about - not what is in the room but what the
#	character has in hand, which is what a converted script asking HasItem comes
#	to. It is read off the inventory by the same two readers everything else
#	finds a carried thing by, so a thing the play is carrying is one wherever it
#	is looked for, and a condition is answered the same way whether the thing was
#	taken from a room, out of a chest, or handed over by an action.
func _requires_holds(space: Locale, requires, was_visited: bool) -> bool:
	if typeof(requires) != TYPE_DICTIONARY:
		return true
	if requires.has("visited") and bool(requires["visited"]) != was_visited:
		return false
	if requires.has("occupant") and not _person_is_here(space, str(requires["occupant"])):
		return false
	if requires.has("carries") and _row_named(_inventory(), str(requires["carries"])).empty():
		return false
	if requires.has("flag"):
		return _flag_value(str(requires["flag"])) == int(requires.get("is", 0))
	var flags = requires.get("flags")
	if typeof(flags) != TYPE_ARRAY:
		return true
	for test in flags:
		if typeof(test) != TYPE_DICTIONARY:
			continue
		if _flag_value(str(test.get("flag", ""))) != int(test.get("is", 0)):
			return false
	return true


#FUNCTION: Whether a person is standing in a space
#Params: the space, and the id the module placed the person under
#Returns: true when the space's occupants hold that id
#Notes: The ids are the tags the module placed people under, which is what an
#	option's condition names and what a MovePerson action moves, so a record
#	carried from one space to another is still found by the id it was written
#	with. A space that states no occupants (null) has nobody in it.
func _person_is_here(space: Locale, id: String) -> bool:
	return _occupant_record(space, id) != null


#FUNCTION: A person's own record, as the space that holds them states it
#Params: the space, and the id the module placed the person under
#Returns: the {id, creature, ...} record, or null when nobody here has that id
#Notes: The one place a person's record is looked up in a space, so what a
#	condition asks and what a move moves cannot come to disagree.
func _occupant_record(space: Locale, id: String):
	#A room that is not there holds nobody: a condition can be read where the play
	#	is not standing in a space at all (Game._use_holds, a use pressed from a
	#	page that is not a room), and the answer for one is the answer for a room
	#	with nobody in it.
	if space == null or typeof(space.occupants) != TYPE_ARRAY:
		return null
	for person in space.occupants:
		if typeof(person) == TYPE_DICTIONARY and str(person.get("id", "")) == id:
			return person
	return null


#FUNCTION: The number a flag holds
#Params: the flag's name
#Returns: the number the play-through set it to, or 0 where nothing has set it
#Notes: Reading an absent flag as 0 is the original's own answer to reading one
#	(GetLocalInt on a local integer nothing ever set), and it is what makes the
#	two conditions a converted conversation's openings carry a pair: an option
#	asking for WeMet = 1 and one asking for WeMet = 0 are never both offered,
#	and one of them always is.
func _flag_value(name: String) -> int:
	if not flags.has(name):
		return 0
	return int(flags[name])


#FUNCTION: Mark what a play-through has done
#Params: the flag's name and the number to give it, as a SetFlag action states
#	them
#Returns: Nothing
#Notes: The only place a flag is written. A flag set twice keeps the last
#	number, the way SetLocalInt does, and the save writes the flags as they
#	stand rather than a history of them: what a play-through is in the state of
#	is the last word on it.
func _set_flag(name: String, value: int) -> void:
	flags[name] = value


#FUNCTION: Offer what the things a holder holds can be asked to do
#Params: holder - the room the character is standing in, what they carry, or a
#	container the play has opened (current_holder)
#Returns: Nothing; the options are added after whatever the screen already has
#Notes: After them, because the ways on and the people are what the space is
#	for and a thing's pages are side rooms off it - and the keyboard still lands
#	on the first option, so what a space is for is unmoved.
#	A holder is a space one noun over: the room hands this its own holder, a
#	container the holder the play opened it onto (show_contents), and the
#	character's page what they carry (show_inventory), so what is inside a chest
#	is offered by the same rule as what is in the room and what is in a hand, and
#	a thing inside one is looked at and asked to do things where it lies.
#	What the holder gives is what the game may do with a thing there - take it,
#	put it down, wear it - and it is handed to the same reading as the module's
#	own replies, so a thing the module wrote nothing about is offered as readily
#	as one that answers (ModuleText.doable, _holder_verbs_for).
#	One button is enough for a thing with one verb: "Examine a chest", and the
#	button says which thing. A thing with several is offered as itself, and its
#	own page lists them (show_thing) - the rule being that a list of buttons
#	reading "Examine a chest" and "Search a chest" says the thing's name twice,
#	while one button reading "a chest" says it once and opens the rest.
#	Which of the things a holder states reply at all is the module's own answer
#	(ModuleText.doable): a holder whose things have nothing worth asking about -
#	which is every space of a module that writes neither descriptions nor uses,
#	and a chest full of the ordinary - grows no options here at all.
func _add_thing_options(holder: Dictionary) -> void:
	for thing in ModuleText.doable(_shown_provisions(holder), _definitions_for(holder),
			_holder_verbs_for(holder)):
		var verbs = thing["verbs"]
		if verbs.size() == 1:
			create_option("%s %s" % [verbs[0]["label"], thing["name"]],
				VERB_TOKEN + str(thing["id"]) + ":" + str(verbs[0]["id"]))
		else:
			create_option(str(thing["name"]), THING_TOKEN + str(thing["id"]))


#FUNCTION: Show a thing's own page
#Params: item_id - the id of the definition the thing was placed from
#Returns: Nothing; the page takes the place of the room's text
#Notes: For a thing with more than one verb, which is when one button cannot be
#	the whole of it. The page says what the thing is - its description where the
#	module wrote one, its name where it did not, a page having to say something -
#	and lists the rest of its verbs below, looking at the thing being what the
#	page *is* rather than one of the verbs on it. So the verbs listed here are
#	the definition's own uses, each a button showing what that use says
#	(show_verb).
#	It is not a place: nothing is marked and no save is written for it, and the
#	way back renders the room again through show_space, the one place a space
#	reaches the screen (ScriptsAndState.md §5).
func show_thing(item_id: String) -> void:
	#The thing's own page is the page's holder's own answer for it, which is the
	#	copy it kept where it was carried off a module (_definitions_for).
	var definitions = _definitions_for(current_holder)
	var words = ModuleText.examine_text(item_id, definitions)
	if words == "":
		words = ModuleText.thing_name(item_id, definitions)
	create_response(words)
	clear_prior_options()
	for verb in ModuleText.uses_of(item_id, definitions):
		create_option(str(verb["label"]), VERB_TOKEN + item_id + ":" + str(verb["id"]))
	#What the holder lets be done with it, below the module's own verbs: taking a
	#	thing, putting it down, wearing it. They are the game's, so they are
	#	labelled by the game, and they belong to the holder the page was reached
	#	from - which is what current_holder still is, a thing's page not being a
	#	holder of its own.
	for verb in _holder_verbs(current_holder, _record_at(current_holder, item_id)):
		create_option(str(verb["label"]), VERB_TOKEN + item_id + ":" + str(verb["id"]))
	create_option(BACK_LABEL, BACK_TOKEN)
	focus_first_option()


#FUNCTION: Do one of the things a thing can be asked to do
#Params: item_id - the id of the definition the thing was placed from
#	verb_id - which verb, the id ModuleText listed for it
#Returns: Nothing; the answer takes the place of the room's text
#Notes: A screen of its own rather than a line added to the room's: the room's
#	text is the module's answer for the place, and what a thing says when it is
#	asked is a second answer to it, which the player leaves by the way back
#	(ScriptsAndState.md §4 q9). The words are the module's own, with nothing
#	composed around them; the button that reached here named the thing.
#	Looking at a thing answers with its description and every other verb with
#	the use's own words (ModuleText.examine_text, ModuleText.use_text).
#	Opening a thing that holds something is the one verb whose answer is records
#	rather than words: what the thing holds is read off the record the page was
#	drawn from and shown with what can be asked of them (show_contents). A thing
#	that holds nothing - a chest with nothing in it, the stone door, which holds
#	nothing at all - is answered like any other verb, by the module's words for
#	the use or the game's line about what came of it.
#	The game's own verbs are answered here too, and by what the play holds rather
#	than by words: what was taken, put down or worn has changed, and the answer
#	is the game's own line about it with the way back to the room, where the
#	change is read - what is carried is on the Inventory page and what is here is
#	in the room's own text.
#	A use the module states and says nothing about is answered here instead,
#	because the module has no words for it to answer with: a converted module
#	carries the verbs the original offered on a thing - the toolset's boxes -
#	and no prose at all, so the game says what came of the verb and the thing,
#	which is nothing yet (ScriptsAndState.md §5, #128). The button that reached
#	here named both, so the line names them again and nothing else.
func show_verb(item_id: String, verb_id: String) -> void:
	#A use the module gated is read here, once, before the verb is answered at
	#	all: the same check the room makes before it offers a choice, so a thing
	#	that wants a key says so whichever verb was pressed and a container it
	#	cannot be opened is not opened into either. The verb was offered and is
	#	answered - with what the game says about not being able to (CANNOT).
	#The page's words for the thing the verb was pressed on, which is the
	#	definition it is read by here (Game._definitions_for).
	var definitions = _definitions_for(current_holder)
	if not _use_holds(current_holder, item_id, verb_id):
		create_response(CANNOT % [verb_id, ModuleText.thing_name(item_id, definitions)])
		clear_prior_options()
		create_option(BACK_LABEL, BACK_TOKEN)
		focus_first_option()
		return
	if verb_id == ModuleText.OPEN_VERB and _holds_something(item_id):
		show_contents(item_id)
		return
	var words = ""
	if verb_id == TAKE_VERB:
		words = _take(current_holder, item_id)
	elif verb_id == DROP_VERB:
		words = _drop(current_holder, item_id)
	elif verb_id == EQUIP_VERB:
		words = _equip(current_holder, item_id, true)
	elif verb_id == UNEQUIP_VERB:
		words = _equip(current_holder, item_id, false)
	elif verb_id == ModuleText.EXAMINE_VERB:
		words = ModuleText.examine_text(item_id, definitions)
	else:
		#A use of the module's. A thing in the character's hands does what the use
		#	says; a thing lying where it is answers with the module's words and
		#	does nothing, because what a use does is done to the character and the
		#	player has not picked the thing up (_use).
		words = _use(current_holder, item_id, verb_id)
		if words == "":
			words = ModuleText.use_text(item_id, verb_id, definitions)
			if words == "":
				words = NOTHING_YET % [verb_id, ModuleText.thing_name(item_id, definitions)]
	if words == "":
		#The option was built from words that were there when the room was shown,
		#	so this is a module that changed underneath the play, or a token no
		#	option of this game made. Say so rather than show a blank screen.
		var msg = "'%s' says nothing in '%s'." % [verb_id, item_id]
		push_error("Verb: " + msg)
		words = "[Module error] " + msg
	create_response(words)
	clear_prior_options()
	create_option(BACK_LABEL, BACK_TOKEN)
	focus_first_option()


#FUNCTION: Show what a container holds
#Params: item_id - the id of the definition the container was placed from
#Returns: Nothing; the page takes the place of the room's text
#Notes: Opening a thing that holds something is the one verb whose answer is
#	records rather than words, and the page is the room's own shape one noun
#	over: what the module says about opening it where it says anything, what is
#	inside it, and each of those things offered by its own replies, the way the
#	room offers the things in it (_add_thing_options). What is inside a chest is
#	a list a player acts on rather than a paragraph to read, which is why it is
#	this screen and not a longer line on the room's (ScriptsAndState.md §4 q9,
#	#126).
#	The line about the contents is built, not written: the module records what
#	it put in the chest and the words for it are built when the chest is opened,
#	the way a space's words are built when the space is shown - the same line, so
#	a holder reads alike whether it is a room or a chest (ModuleText.what_lines).
#	The sentence above it is the module's own where the module wrote one, and the
#	game's where it wrote none, as at every other verb.
#	The page the play is on becomes the container's own while it is open, so a
#	thing taken out of it is taken out of the chest and not out of the room the
#	chest stands in (current_holder): the same container opened twice is a
#	different list the second time if the first visit emptied it, which is the
#	point of the play's own things.
func show_contents(item_id: String) -> void:
	#Words, and then what is inside: both read by the page's own holder, the
	#	container being on it (_definitions_for, _shown_provisions).
	var words = ModuleText.use_text(item_id, ModuleText.OPEN_VERB,
		_definitions_for(current_holder))
	if words == "":
		words = OPENED % ModuleText.thing_name(item_id, _definitions_for(current_holder))
	current_holder = _holder_with(current_holder, item_id)
	var listed = ModuleText.what_lines(_shown_provisions(current_holder),
		_definitions_for(current_holder))
	if not listed.empty():
		words = words + "\n" + PoolStringArray(listed).join("\n")
	create_response(words)
	clear_prior_options()
	_add_thing_options(current_holder)
	create_option(BACK_LABEL, BACK_TOKEN)
	focus_first_option()


#FUNCTION: Whether the thing the player named holds anything where it lies
#Params: item_id - the id of the definition the thing was placed from
#Returns: true when the holder the page is on holds a record of it that has
#	contents
#Notes: Read from the page's own holder and not from the room's provisions, so a
#	container carried in the character's hands is opened as readily as one
#	standing in a room - what it holds is on it either way (ItemSchemas.md §5's
#	container_contents).
func _holds_something(item_id: String) -> bool:
	return not _contents_named(_held_records(current_holder), item_id).empty()


#FUNCTION: What a space says
#Params: the space's Locale
#Returns: its prose, with who and what is here built from the records it states
#Notes: The one place a space becomes words, so the people and the things in it
#	are read on every screen that shows one and not on some. A space that states
#	neither - every space of a hand-written module - says exactly what its text
#	says (ModuleText.space_text). What is in the space is what the play holds
#	there rather than what the document states there, so a thing taken off the
#	floor is not read out again and a thing put down is (_shown_provisions).
func space_text(space: Locale) -> String:
	var holder = _holder_of_room(space)
	return ModuleText.space_text(space.locale_description, space.occupants,
		_shown_provisions(holder), loaded_creatures, _definitions_for(holder),
		said_here)


#FUNCTION: Write the game's own save
#Params: None
#Returns: Nothing; a save that could not be written is logged and play goes on
#Notes: A browser tab closing is reported to the game by nothing, so a web build
#	has no last word to save on - what it has is this, written as play goes. The
#	desktop's quit prompt is unchanged and still asks.
#	Stopping a game over a save that would not write would cost more than the
#	save is worth, so the failure is said in the log and the space goes on showing.
func _autosave() -> void:
	var written = get_node("/root/GameCurrent").autosave_session()
	if not written.ok:
		push_warning("The autosave could not be written: " +
			PoolStringArray(written.errors).join("; "))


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
	loaded_creatures = {}
	loaded_items = {}
	game_genre = ""
	nodeArray = []
	current_region = null
	current_location = null
	current_space = null
	#The play-through's own things go with the module they were laid out from,
	#	for the reason the flags and the moves do below: there is no place to
	#	stand, so nothing is here and nothing can be done with it.
	instances = []
	instance_counter = 0
	current_holder = {}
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
	#Read a space's description from its beginning: the pane keeps the scroll the
	#	last one was left at, so a long description would show the next one part way
	#	down.
	current_text_pane.scroll_vertical = 0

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
	#The words, rather than the text: a 3.5 Button draws one line, so an option's
	#	words are drawn by a Label inside it and wrap to the pane they are given
	#	(UserInterface/Option.gd).
	optionNew.set_words(display_text(option))
	add_option_to_game(optionNew)

func add_option_to_game(optionNew: Control) -> void:
	options_container.add_child(optionNew)
	var newOptNumber = options_container.get_child_count()
	if newOptNumber-1 >= 0:
		#print("New added opt is: " + str(newOptNumber-1))
		options_container.get_child(newOptNumber-1).connect("option_pressed", self, "_on_option_pressed")

#DKM TEMP: these need to be dynamically added with the options themselves

#FUNCTION: An option was pressed
#Params: the pressed option's destination: the id of a space the module wrote,
#	or one of the tokens the game makes for itself
#Returns: Nothing
#Notes: The answers are told apart here and nowhere else: a token for a thing
#	opens that thing's own page, a token for a verb does that verb to that
#	thing, the token for what the character carries opens that page, the way back
#	renders the room the player is standing in, the leave token ends a talk by
#	returning the player to where it was entered, and anything else names a space
#	in the module.
func _on_option_pressed(destinationSelected: String) -> void:
	#print("Destination node for pressed option is: " + destinationSelected)
	if destinationSelected.begins_with(Conflict_Session_Source.TOKEN_PREFIX):
		_forward_conflict_choice(destinationSelected)
		return
	if destinationSelected.begins_with(THING_TOKEN):
		show_thing(destinationSelected.substr(THING_TOKEN.length()))
		return
	if destinationSelected.begins_with(VERB_TOKEN):
		_do_verb(destinationSelected.substr(VERB_TOKEN.length()))
		return
	if destinationSelected == INVENTORY_TOKEN:
		show_inventory()
		return
	if destinationSelected == BACK_TOKEN:
		_return_to_room()
		return
	if destinationSelected == ModuleDocument.LEAVE_TALK_TOKEN:
		_leave_talk()
		return
	change_node(destinationSelected)


#FUNCTION: Take a verb token apart and do what it says
#Params: the text after the token: "<item id>:<verb id>"
#Returns: Nothing
#Notes: The one place the token is taken apart, so the ids cannot be read back
#	out of step with the way the room wrote them. A token without both ids was
#	made by nothing in this game, so it is reported rather than guessed at.
func _do_verb(said: String) -> void:
	var parts = said.split(":")
	if parts.size() < 2:
		push_error("Verb: '%s' names no thing and no verb." % said)
		return
	show_verb(parts[0], parts[1])


#FUNCTION: Put the room back after asking something in it to do something
#Params: None
#Returns: Nothing; the room's text and options are on screen again
#Notes: The room is the one the player was standing in, so it is rendered by
#	show_space like any other arrival rather than by a second path to the
#	screen. That marks the space and writes the autosave, as arriving anywhere
#	does - both already true of the room being stood in, so what is on screen
#	changes and the file does not.
func _return_to_room() -> void:
	if current_space == null:
		return
	show_space(current_space)


#FUNCTION: End a talk and return to where it was entered
#Params: None
#Returns: Nothing; the room's text and options are on screen again
#Notes: The reply the player gave leads nowhere, so the talk is over and they
#	are back in the space they were standing in when it began (talk_origin),
#	rendered by show_space like any other arrival - the room is not entered
#	again, so no action of it is run and no choice of it is re-offered by this.
#	A talk whose origin is not known - a save written before the game recorded
#	one - leaves to the first space offering its conversation, which the loader
#	put on every entry (Locale.talk_home); an entry with neither ends on its own
#	words, because returning the play to the entry it is standing in would leave
#	the talk with no way out at all.
func _leave_talk() -> void:
	var origin = talk_origin
	talk_origin = null
	if origin != null:
		show_space(origin)
		return
	if current_space == null or current_space.talk_home == "":
		return
	show_space(get_node_by_name(current_space.talk_home))

#FUNCTION: Focus First Option
#Params: None
#Returns: Nothing
#Notes: Gives focus to the first option button (if there is one), so keyboard and
#	2-button navigation keep working after the options are rebuilt. Deferred,
#	because the old buttons are only queued for deletion when this runs - and
#	checked again when the call lands, because showing another space before then
#	has rebuilt the container and taken that button out of the tree.
#	A dead character's room holds no option the keyboard may stop on - every one
#	of them is disabled (_disable_dead_options) - so focus falls forward to the
#	header, whose buttons are the game's own and are still live. Tab needs a
#	focused control to start from, so without this the play would have no keyboard
#	path at all, and the header is the one thing a dead character may still use.
func focus_first_option() -> void:
	var target = _first_pressable_option()
	if target == null and character_is_dead():
		target = _first_header_button()
	if target != null:
		call_deferred("_focus_option", target)


#FUNCTION: The first option on screen the keyboard may stop on
#Params: None
#Returns: the first option that is not disabled, or null where every one is
func _first_pressable_option() -> Control:
	for option in options_container.get_children():
		if not option.disabled:
			return option
	return null


#FUNCTION: The first header button that can be pressed
#Params: None
#Returns: the header row's first button that is not disabled, or null
#Notes: The header's own buttons in the order the scene states them - Save,
#	History, Chat, Settings, Menu - with the unbuilt Chat skipped, which is what a
#	disabled button is everywhere.
func _first_header_button() -> Control:
	var row = get_node("Screen/HeaderStrip/HeaderScroll/HeaderMargin/HeaderRow")
	for button in row.get_children():
		if button is Control and not button.disabled:
			return button
	return null


func _focus_option(option: Control) -> void:
	if is_instance_valid(option) and option.is_inside_tree():
		option.grab_focus()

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
	#The character's hit points are handed over as the play-through's own state and
	#	not as part of the character: a conflict spends them in the Dictionary the
	#	game holds and the save carries, so the character document is not written to
	#	(PcConflictStats, Documentation/CharacterSchema.md q10). What the character
	#	is wearing is handed over beside them, derived here and never written there.
	var pc_stats = Pc_Conflict_Stats_Source.new(pSingleton.pc, character_state,
		_worn_capabilities())
	active_conflict = session_source.new(rules, pc_stats, self)
	active_conflict.connect("finished", self, "_on_conflict_finished")
	active_conflict.start(start_locale.locale_action_params, start_locale.destinations_array[0],
		_opponent_for(start_locale.locale_action_params))

#FUNCTION: The person a fight is about, as the module defines them
#Params: the starting space's action parameters: params[0] names the person, by
#	the id the module placed them under
#Returns: an opponent Dictionary for ConflictSession.start(), or {} where the
#	module does not define one
#Notes: The name a fight passes is a *person* here where the module has one -
#	"Prospero", the tag the area placed him under, which is also what an option's
#	`requires` and a MovePerson action name - and their definition's own `fight`
#	block is what they are worth: their capability scores and hit points instead
#	of the demo opponent's for every fight alike. A person the module says
#	nothing about, and a name that is nobody at all (the demo's own conflict
#	spaces, which pass "Bandit"), leave this empty and the session builds the
#	demo's opponent from the name as it always did.
#	The person is looked for wherever they stand rather than in the starting
#	space: a fight happens on a space of its own, so the person the fight is
#	about is the one the module placed, wherever that was (the same whole-module
#	lookup a move makes, _space_holding).
func _opponent_for(params: Array) -> Dictionary:
	if params.size() < 1:
		return {}
	var id = str(params[0]).strip_edges()
	if id == "":
		return {}
	var space = _space_holding(id)
	if space == null:
		return {}
	var person = _occupant_record(space, id)
	if person == null:
		return {}
	var definition = loaded_creatures.get(str(person.get("creature", "")), {})
	if typeof(definition) != TYPE_DICTIONARY:
		return {}
	var fight = definition.get("fight")
	if typeof(fight) != TYPE_DICTIONARY:
		return {}
	var named = ModuleText.person_name(person, loaded_creatures)
	#Written the way rules.make_default_npc() writes the demo opponent - name,
	#	caps, hp, status - so a session reads one kind of Dictionary either way,
	#	with the module's own word for when they give up carried beside it.
	return {
		"name": id if named == "" else named,
		"caps": fight.get("caps", {}),
		"hp": int(fight.get("hp", 0)),
		"status": {"hidden": false, "dodging": false},
		"yields_at": int(fight.get("yields_at", 0)),
	}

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
	#The turn draws its own screen; the hit points it spent are written beside it
	#	in the same breath. This is the one thing at play that changes what the
	#	sheet box says, and it changes it while the fight is still running, so the
	#	box cannot be written once and left (_draw_character_sheet).
	_draw_character_sheet()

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

#FUNCTION: The place a space lives in
#Params: a space id, as the module names it
#Returns: {region, location, space} for the one space with that id, or {} where
#	the document holds none
#Notes: nodeArray is only the current location's spaces, so a choice naming a
#	space elsewhere cannot be resolved against it. The document keeps space ids
#	unique across the module (ModuleDocument.validate), and regionsArray was
#	built from every location, so this walk is unambiguous. It is what lets a
#	choice lead straight to another location rather than to a space whose own
#	ChangeLocation does the travelling.
func _place_of_space(spaceName: String) -> Dictionary:
	if regionsArray == null:
		return {}
	for region in regionsArray:
		for location in region.contained_subLocations:
			for space in location.contained_subLocations:
				if space.locale_name == spaceName:
					return {"region": region, "location": location, "space": space}
	return {}

#FUNCTION: Arrive at a space
#Params: the destination's id, as a choice of the module names it
#Returns: Nothing; the destination is rendered and its action run
#Notes: A destination may be a space of another location: the player then
#	travels, exactly as a ChangeLocation action moves them - the place is set
#	before anything is rendered, because nodeArray and the screen are the
#	destination location's from then on. A dead character goes nowhere and is
#	not carried across (they can still be shown a space of the location they are
#	in, which is the way back from a fight they died in).
func change_node(destinationNode: String, _destinationParams: Array = []) -> void:
	var destination = _place_of_space(destinationNode)
	var arrived_elsewhere = false
	if not destination.empty() and destination["location"] != current_location:
		if character_is_dead():
			return
		_set_place(destination["region"], destination["location"],
			destination["location"].contained_subLocations)
		talk_origin = null
		arrived_elsewhere = true
	var target_Locale = destination["space"] if not destination.empty() \
		else get_node_by_name(destinationNode)
	#A talk is a stretch of spaces: arriving at an entry from a space that is not
	#	of that conversation is entering it, and the space left is where a reply
	#	that leads nowhere returns the player (_leave_talk). Arriving anywhere
	#	else is out of any talk. The origin is kept here and not in show_space,
	#	because it is arriving by a choice that enters a talk: a save's own
	#	restoration renders the space without moving anyone (_restore_talk).
	#	A talk arrived at from another location has no room of that location to
	#	return to, so it is left back to the space offering it there
	#	(Locale.talk_home) rather than to the room the player travelled from.
	if target_Locale.conversation != "":
		if not arrived_elsewhere and (current_space == null \
				or current_space.conversation != target_Locale.conversation):
			talk_origin = current_space
	else:
		talk_origin = null
	current_space = target_Locale

	#A dead character goes nowhere and does nothing, so the arriving space is
	#	rendered and its own action is not run: no flag is set, nobody is moved,
	#	killed or wounded, nothing is rolled and no fight begins. A room whose
	#	options are all disabled can be arrived at this way anyway - the way back
	#	from a fight the player died in comes through here
	#	(_on_conflict_finished) - and a space whose own option returns the play to
	#	itself would otherwise be refused by the fight, answered with an error and
	#	arrived at again, for as long as the player pressed anything.
	if character_is_dead():
		show_space(target_Locale)
		return

	#Run provided actions:
	#	What arriving here does, in the order the module states it. The mark a
	#	`visited` condition is read against is taken before anything runs,
	#	because showing the room is what sets it (show_space): an action asking
	#	for the first arrival sees false, and one asking for a later arrival sees
	#	true. A dead character never reaches this - the guard above shows the room
	#	and returns - so no action of a space is run for them.
	var was_visited = target_Locale.visited
	#What was said in the room the play is leaving is not this arrival's, so the
	#	record starts empty: an arrival whose own action takes the screen - a talk
	#	begun as the player walks in - leaves nothing behind for the room to say
	#	later, when it is shown again without an arrival.
	said_here = []
	var done = _run_actions(target_Locale, was_visited)
	#The room is shown only where the actions left the screen to it: an action
	#	that drew its own screen has already said what the arrival is, and showing
	#	the room over it would say the arrival twice. An action that owns the play
	#	from here - a conflict, which draws its own screens - is not drawn over
	#	either, and the keyboard is left where it put it.
	if done == ACTION_SHOWS_ROOM:
		show_space(target_Locale)
	if done != ACTION_LEFT_NODE:
		focus_first_option()


#FUNCTION: What arriving at a space does
#Params: the space, and whether it had already been shown before this arrival
#Returns: ACTION_SHOWS_ROOM when the screen is left to the room,
#	ACTION_TOOK_SCREEN when an action drew its own, ACTION_LEFT_NODE when an
#	action owns the play from here
#Notes: The module's own list, in its own order (Locale.actions). What was one
#	action run on every arrival is now as many as the module states, each running
#	only where the condition it carries holds (_requires_holds) - so the three
#	arrivals an author means are written rather than named (nothing asked is
#	every arrival, `{visited: false}` the first, `{visited: true}` every one
#	after it), and an action that brings somebody into the room and one that
#	begins a talk are two entries of one list rather than a verb that does both.
#	The walk stops at the first action that takes the screen: an action drawing
#	its own screen has said what the arrival is, and one after it would be said
#	over the top of it. Actions that only change the play-through's state (a flag
#	set, a move, a wound, a person arriving) leave the screen to the room and are
#	all run, so a space may set a flag and bring somebody in on the same walk-in.
#	A space stating no actions at all is a room and nothing else, and is shown.
func _run_actions(space: Locale, was_visited: bool) -> int:
	var done = ACTION_SHOWS_ROOM
	for one in space.actions:
		if typeof(one) != TYPE_DICTIONARY:
			continue
		if not _requires_holds(space, one.get("requires"), was_visited):
			continue
		done = _run_action(space, str(one.get("action", "")),
			one.get("action_params", []))
		if done != ACTION_SHOWS_ROOM:
			return done
	return done


#FUNCTION: One action of a space's own
#Params: the space, the verb, and its parameters
#Returns: whether the action took the screen for itself, left the play to
#	another node, or left the screen to the room
#Notes: The play-through's own state, changed by the action and then shown: a
#	space that sets a flag or moves a person still says its own words, and the
#	screen it says them on is the one the change is read from - a room whose
#	people have changed says so in the same breath. SetFlag stands where ShowText
#	would, and MovePerson stands on the space the conversation ends in, so
#	neither is ever run beside a text of its own. A death and a wound stand in
#	the same place, for the same reason.
#	The three that draw their own screen - a relocation, an ability check and a
#	die roll - are the ones the room is not rendered over. A conflict goes
#	further and owns the play: it builds its own screens and its own way back
#	(_on_conflict_finished), so nothing after it is run and the room is not
#	rendered at all.
#	A verb nothing here knows, or one the module states in a shape this game
#	cannot run it in (a ChangeLocation with no destination), leaves the screen to
#	the room: the play goes on and the reader still sees where they are, which is
#	better than a screen with nothing on it. The loader's validator refuses
#	these, so this is the second line and not the only one.
func _run_action(space: Locale, action: String, params: Array) -> int:
	if action == "ShowText":
		return ACTION_SHOWS_ROOM
	elif action == "SetFlag" && params.size() == 2:
		_set_flag(params[0], int(params[1]))
		return ACTION_SHOWS_ROOM
	elif action == "MovePerson" && params.size() >= 1:
		_move_person(params)
		return ACTION_SHOWS_ROOM
	elif action == "KillPerson" && params.size() >= 1:
		_kill_person(params)
		return ACTION_SHOWS_ROOM
	elif action == "DamagePlayer" && params.size() >= 1:
		_spend_hit_points(int(params[0]))
		return ACTION_SHOWS_ROOM
	elif action == "SpawnPerson" && params.size() >= 2:
		_spawn_person(params, space)
		return ACTION_SHOWS_ROOM
	elif action == "ChangeLocation" && space.destinations_array.size() == 1:
		if (params.size() == 3):
			_relocate_to(params)
		return ACTION_TOOK_SCREEN
	#DKM TEMP: This is a test of the new ability check class and check result.
	elif action == "TestAbilityCheck" && space.destinations_array.size() == 1:
		var nodeParameters = []
		var ability_to_use = params[0]
		var modifier_to_check = params[1]
		var outputText = "Ability to be checked: " + str(ability_to_use) + "; at mod of " + str(modifier_to_check)

		var results_of_check = Ability_Checker.make_player_check(str(ability_to_use),int(modifier_to_check))

		outputText = outputText + "; with result (true pass; false fail) of check being: " + str(results_of_check.check_pass) +"; on a roll of: " + str(results_of_check.rolled)
		create_response(outputText)
		return ACTION_TOOK_SCREEN

	elif action == "AbilityCheck_Conditional" && space.destinations_array.size() == 2:
		create_response(space_text(space))
		var nodeParameters = []
		var ability_to_use = params[0]
		var modifier_to_check = params[1]
		var results_of_check = Ability_Checker.make_player_check(str(ability_to_use),int(modifier_to_check))
		clear_prior_options()

		if !(results_of_check.check_pass):
			create_option(space.options_array[0], space.destinations_array[0])
		else:
			create_option(space.options_array[1], space.destinations_array[1])
		return ACTION_TOOK_SCREEN

	elif action == "TestDieRollAction" && space.destinations_array.size() == 1:
		var nodeParameters = []
		var outputText = "Die types to be rolled: "
		for param in params:
			outputText = outputText + str(param) + " sided; "
			nodeParameters.append(param)
		#DKM TEST: testing the die roller with Andrew's code; randomly assigning percentage to pass.
		#	Should this param be optional if you purely want to roll dice?
		var dieParams = nodeParameters
		DiceRoller.dieManager.clearData()
		DiceRoller.dieManager.setDieManager(dieParams, 0.5)
		var result = DiceRoller.dieManager.rollDice()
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

		#change_node(space.destinations_array[0])
		return ACTION_TOOK_SCREEN
	#The room says its own words first and the talk begins after them, so the
	#	words read in History in the order they happened and the room is marked
	#	seen before the entry is arrived at (_start_conversation).
	elif action == "StartConversation" && params.size() >= 2:
		_start_conversation(params, space)
		return ACTION_TOOK_SCREEN
	#The two that are said rather than done, and both stand where ShowText would:
	#	what the play carries and what was said are read on the screen the room
	#	draws next, which is where the change is seen. Giving a thing is the one
	#	action whose effect is on the character rather than on the room, and it is
	#	put in the character's hands the way a thing taken off a floor is.
	elif action == "GiveThing" && params.size() >= 1:
		_give_thing(str(params[0]))
		return ACTION_SHOWS_ROOM
	elif action == "Speak" && params.size() >= 2:
		_say_line(str(params[0]), str(params[1]), space)
		return ACTION_SHOWS_ROOM
	#Conflict actions (d20 conflict system, see gamePlay/conflict/):
	elif action == "StartSimpleConflict":
		_start_conflict(Simple_Conflict_Source, space)
		return ACTION_LEFT_NODE
	elif action == "StartExtendedConflict":
		_start_conflict(Extended_Conflict_Source, space)
		return ACTION_LEFT_NODE
	push_warning("Action '%s' could not be run as the module states it." % action)
	return ACTION_SHOWS_ROOM


#FUNCTION: Move a person out of the module, or to another space
#Params: the action's parameters: the person's id, and then either nothing -
#	they are out of the module, which is what the original's EscapeArea does -
#	or the region, location and space they now stand in
#Returns: Nothing; an id the module does not have, or a place it does not have,
#	is reported and nothing moves
#Notes: The record travels with the person rather than being written again, so
#	who they are - the definition they were placed from, their name, the
#	conversation they carry - is what the module said about them wherever they
#	end up. A person not in the module is one whose record is in no space at all:
#	there is one way to be here, and that is to stand in a space, and an option
#	asking after somebody finds them there or not at all (_person_is_here).
#	Every move is recorded (people_moved) so a save can restore a play-through
#	onto a module document, which is initial state and would otherwise have the
#	person back where the document placed them.
func _move_person(params: Array) -> void:
	var id = str(params[0])
	var where = []
	if params.size() >= 4:
		where = [str(params[1]), str(params[2]), str(params[3])]
	var from = _space_holding(id)
	if from == null:
		push_warning("MovePerson: %s is not in this module." % id)
		return
	var person = _occupant_record(from, id)
	#Where they are going is settled before they are taken out of where they are:
	#	a move the module cannot make leaves the person standing, which is what
	#	this function promises, and the erase below is the move itself.
	var to = null
	if not where.empty():
		var found = findRelocationLocation(where)
		if found["space"] == null:
			push_warning("MovePerson: there is no place %s in this module." % str(where))
			return
		to = found["space"]
	from.occupants.erase(person)
	if to == null:
		people_moved.append({"person": id, "to": []})
		return
	if typeof(to.occupants) != TYPE_ARRAY:
		to.occupants = []
	to.occupants.append(person)
	people_moved.append({"person": id, "to": where})


#FUNCTION: Stand a person in a space who the module placed nowhere
#Params: the action's parameters - the id the module knows them by (the tag an
#	option asks after) and the definition they are built from - and the space
#	they arrive in
#Returns: Nothing; a definition the module does not hold is reported and nobody
#	arrives
#Notes: The one way somebody comes into the module after it has started, which
#	is what the original's area OnEnter scripts did with CreateObject. The record
#	is written exactly as the document writes one (id and creature), so a person
#	who arrived this way is who the document's own person would have been: the
#	name and the conversation come from the definition either way
#	(ModuleText.person_name).
#	A person already standing somewhere in the module is not placed again - a
#	person who is here is here. That is what stops a second walk-in duplicating
#	them, and what keeps somebody a script moved away moved.
#	The arrival is recorded the way a move is (people_moved), because the module
#	document is initial state and holds this person nowhere at all: without the
#	record a save taken after the arrival would lose them (_replay_moves). The
#	record says `spawned` so the replay makes the same arrival rather than
#	looking for somebody to move.
func _spawn_person(params: Array, into) -> void:
	var id = str(params[0])
	var definition = str(params[1])
	if into == null:
		return
	if _space_holding(id) != null:
		return
	if not loaded_creatures.has(definition):
		push_warning("SpawnPerson: the module holds no definition '%s'." % definition)
		return
	if typeof(into.occupants) != TYPE_ARRAY:
		into.occupants = []
	into.occupants.append({"id": id, "creature": definition})
	#Where they arrived is read off the space itself rather than off where the
	#	player is, so the record is the same one a move would have written and a
	#	replay can find the place without knowing who was looking at it.
	var location = _location_holding(into)
	var region = _region_holding(location) if location != null else null
	people_moved.append({"person": id, "creature": definition, "spawned": true,
		"to": [region.locale_name if region != null else "",
			location.locale_name if location != null else "",
			into.locale_name]})


#FUNCTION: Begin a talk as the player walks in
#Params: the action's parameters - the conversation and the entry of it to open
#	on, the two things a choice that starts a talk states - and the space the
#	player is arriving at
#Returns: Nothing; the room is said, then the talk's entry is arrived at
#Notes: The room says its own words before the talk begins, which is also what
#	marks it seen (show_space) - so an action guarded on `visited` and the words
#	the player reads are in step, and the room's words read in History in the
#	order they happened: you walked in, then somebody came at you.
#	The talk is entered by the same path a choice takes (change_node), so where
#	it returns to is the room the player is standing in (talk_origin, which
#	change_node sets for any talk entered from a space that is not of it) and
#	every entry of it behaves as it does anywhere else.
#	A conversation offered from more than one location has a room in each, and
#	the room this is run in decides which copy of the entries is meant: the entry
#	the module states is its conversation's own, and what this room holds
#	qualifies the name the loader built from it (ModuleDocument.entry_space_name,
#	Locale.talk_prefixes) - the way a choice's entry is. In the room the
#	conversation calls home the qualifier is "".
func _start_conversation(params: Array, space: Locale) -> void:
	var conversation = str(params[0])
	var entry = str(params[1])
	if entry == "":
		push_warning("StartConversation: '%s' names no entry." % conversation)
		return
	var prefix = ""
	if space != null:
		prefix = str(space.talk_prefixes.get(conversation, ""))
	show_space(space)
	change_node(ModuleDocument.entry_space_name(conversation, entry, prefix))


#FUNCTION: Take a person out of the module by their death
#Params: the action's parameters: the person's id
#Returns: Nothing; an id the module does not have is reported and nothing is
#	recorded
#Notes: A death departs the module the way a move with no place does - the
#	person is out of it either way - and the record says how (people_moved), so
#	the play-through knows a dead dog from one that trotted off and a load can
#	put the death back instead of a plain departure (_replay_moves). The source's
#	deaths are scripts on a conversation entry (deaddog_f7's EffectDeath() on
#	OBJECT_SELF), which a module document cannot run, so the action is what the
#	converter writes in their place.
func _kill_person(params: Array) -> void:
	var id = str(params[0])
	var from = _space_holding(id)
	if from == null:
		push_warning("KillPerson: %s is not in this module." % id)
		return
	from.occupants.erase(_occupant_record(from, id))
	people_moved.append({"person": id, "to": [], "dead": true})


#FUNCTION: Spend hit points from this play-through
#Params: how many
#Returns: Nothing; character_state is changed and the sheet box written beside it
#Notes: Where a space's own prose says the player was hurt, this makes it true -
#	the original's EffectDamage(1) on GetPCSpeaker() in Sebastian's camp, whose
#	words the module kept and whose wound was a script's. Hit points stop at 0:
#	the play-through has no death of its own yet, and a wound lower than none is
#	not a number a save could state. The sheet box is written in the same breath
#	because this is not a conflict turn, which draws its own screen
#	(_draw_character_sheet). The character document is not written to: a wound is
#	the play-through's (character_state, Documentation/CharacterSchema.md q10).
func _spend_hit_points(amount: int) -> void:
	character_state["hp"] = max(0, int(character_state.get("hp", 0)) - amount)
	_draw_character_sheet()


#FUNCTION: The space a person stands in
#Params: the id the module placed them under
#Returns: the Locale whose occupants hold that id, or null when none does
#Notes: Every space of the module is asked, not the location the player is in: a
#	move names the person and not where they are, the way the original's scripts
#	look a person up by tag, and a conversation that leaves somebody in another
#	area is a move like any other.
func _space_holding(id: String):
	for region in regionsArray:
		for location in region.contained_subLocations:
			for space in location.contained_subLocations:
				if _occupant_record(space, id) != null:
					return space
	return null


#FUNCTION: Move to another location
#Params: region, location and space names, as a ChangeLocation action gives them
#Returns: Nothing
#Notes: The destination's spaces become nodeArray, so the game addresses that
#	location from then on: an option in the destination (Resume, for example)
#	resolves there instead of falling back to the starting location's first space.
#	A relocation leaves any talk behind: a ChangeLocation stands on a room, not on
#	an entry, and the play is in another location, so where a talk was entered
#	from is no longer a place it can return to.
func _relocate_to(locNames: Array) -> void:
	var found = findRelocationLocation(locNames)
	if found["space"] == null:
		var msg = "ChangeLocation: %s is not in this module" % str(locNames)
		push_error(msg)
		create_response("[Module error] " + msg)
		clear_prior_options()
		return
	_set_place(found["region"], found["location"], found["location"].contained_subLocations)
	talk_origin = null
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
	#A save taken inside a talk says where the talk was entered from, so the play
	#	leaves it into the same room after a reload (_restore_talk).
	if talk_origin != null:
		doc_place["talk"] = {"region": current_region.locale_name,
			"location": current_location.locale_name,
			"space": talk_origin.locale_name}
	return {"ok": true, "errors": [],
		"doc": GameSave.build(save_name, loaded_module, doc_place, game_genre,
			played_player, pSingleton.pc, instances, place_states(), flags,
			people_moved, character_state)}


#FUNCTION: The state of the places this play-through has been in
#Params: None
#Returns: one {region, location, space, ...} record per space shown so far, in
#	the module's own order
#Notes: The record is the flag on each space (Locale.visited), so there is no
#	second list to keep in step with what the player has seen; this collects it
#	by walking the module, which is complete because the whole tree is built when
#	the module is read. The fields are named the way `place` names them, so a
#	reader compares an entry with a space the same way. A later piece adds its own
#	field to the record it makes here - who has been met in a space, what has been
#	taken from it - rather than collecting a list of its own beside this one.
func place_states() -> Array:
	var states = []
	for region in regionsArray:
		for location in region.contained_subLocations:
			for space in location.contained_subLocations:
				if space.visited:
					states.append({"region": region.locale_name,
						"location": location.locale_name,
						"space": space.locale_name,
						"visited": true})
	return states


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
#Notes: The save names its module, and the module is found by the path the save
#	records - or, when the module has moved since the save was written, by its
#	name or its id among the game's own modules and the player's. The place and
#	the character are then restored, and the space is rendered without running
#	its action.
func load_game_save(path: String) -> void:
	var read = GameSave.load_path(path)
	if not read.ok:
		_show_save_error(path, read.errors)
		return
	var save = read.doc
	var recorded_path = str(save.module.path)
	var module_path = ModuleLocations.find_module(recorded_path, str(save.module.id))
	if module_path == "":
		_show_save_error(path, ["the module it names is not at " + recorded_path +
			", nor among the game's own modules, nor among the player's"])
		return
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
	loaded_creatures = ModuleDocument.creature_definitions(module_read.doc)
	loaded_items = ModuleDocument.item_definitions(module_read.doc)
	var found = findRelocationLocation([save.place.region, save.place.location,
		save.place.space])
	if found["space"] == null:
		_show_save_error(path, ["the place %s is not in %s" %
			[str(save.place), module_path]])
		return
	instances = save.instances.duplicate(true)
	_restore_place_states(save.get("places"))
	#The play-through's own state, put back onto the module document the game has
	#	just read: what it marked (flags) and who its actions took out of the
	#	module or put somewhere else (people_moved, replayed in the order it
	#	happened, which is the move itself and not a second way of making one).
	#	Both blocks are optional, the way the player's is: a save written before
	#	the game kept them holds no flags and no moves, and loads with the module
	#	as its document states it.
	var recorded = save.get("flags")
	flags = recorded.duplicate(true) if typeof(recorded) == TYPE_DICTIONARY else {}
	people_moved = []
	_replay_moves(save.get("moves"))
	game_genre = str(save.genre)
	#The save's own record of who was playing wins, the way its genre does; a save
	#written before that record existed keeps the settings' answer.
	if typeof(save.get("player")) == TYPE_DICTIONARY:
		played_player = save.get("player").duplicate(true)
	#The save's character block is a character document, so it comes in through
	#	the one way a document becomes a character: this gives the character the
	#	values the game reads beside its sheet, which a save written before they
	#	were derived for its system does not carry. See CharacterDocument.apply.
	CharacterDocument.apply(save.character, pSingleton.pc)
	#The names a new instance may be given come after the character does, because
	#	the ids to go on from are the ones both lists hold - what is standing in
	#	the world and what the character carries (_resume_instance_counter).
	_resume_instance_counter()
	#The hit points come after the character does: a save written before the game
	#	kept them of its own has none, and the wound it wrote into the character's
	#	sheet has only just been applied, so starting from the sheet's Health is
	#	what resumes that play-through. See _start_character_state.
	_start_character_state(save.get("character_state"))
	_set_place(found["region"], found["location"], found["location"].contained_subLocations)
	_restore_talk(save.place.get("talk"))
	show_space(found["space"])


#FUNCTION: Put back the room a saved talk was entered from
#Params: the save's `place.talk`, or null in a save taken in a room or written
#	before the game kept one
#Returns: Nothing; talk_origin is the room, or null where the save names none
#Notes: The room is found the way the save's own place is, so a room the module
#	has dropped since the save was written leaves the talk with no origin; the
#	play then leaves it to the space that offers it (Locale.talk_home), which
#	the loader recorded on the entry, rather than trapping the player in the
#	talk. Restoring does not render anything: the space the save was taken in is
#	shown next, and that is the one the player reads (Game.load_game_save).
func _restore_talk(talk) -> void:
	talk_origin = null
	if typeof(talk) != TYPE_DICTIONARY:
		return
	var found = findRelocationLocation([str(talk.get("region", "")),
		str(talk.get("location", "")), str(talk.get("space", ""))])
	talk_origin = found["space"]


#FUNCTION: Put back the state of the places a save recorded
#Params: the save's list of place records, or null in a save written before the
#	game kept one
#Returns: Nothing
#Notes: Today a record carries one field, `visited`, and this marks the space it
#	names; a later piece reads its own field here as it is added.
#	A place the module no longer has - a location dropped from the document since
#	the save was written - is passed over rather than refused, because a play can
#	go on without the record of a place that is no longer there. The space the
#	game opens on is not marked by being in this list: it is marked by being
#	shown, so this is about the places the play is not at.
func _restore_place_states(places) -> void:
	if typeof(places) != TYPE_ARRAY:
		return
	for entry in places:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var found = findRelocationLocation([str(entry.get("region", "")),
			str(entry.get("location", "")), str(entry.get("space", ""))])
		if found["space"] != null and bool(entry.get("visited", false)):
			found["space"].visited = true


#FUNCTION: Put back the people a save's play-through moved
#Params: the save's list of move records, or null in a save written before the
#	game kept one
#Returns: Nothing; a move the module cannot make is reported and passed over
#Notes: Every move is replayed through _move_person, the function the action
#	itself runs, rather than being read into a state of its own: a move is a
#	thing that happened and the module document is where the play-through
#	started from, so putting the people back is making the same moves again -
#	one way of moving a person stands in the game, and not two. A record that
#	says the person died is replayed through _kill_person for the same reason:
#	the play-through is made the same way again, and a death reloaded is a death
#	and not a person who merely walked off. A record that says the person was
#	brought into the module - somebody the document places nowhere, who an
#	arrival put here (_spawn_person) - is replayed through _spawn_person, which
#	is the one way they can be here at all.
#	A record the module can no longer make - a person the document has stopped
#	placing, a space it has dropped - is passed over the way a place record is,
#	and the play goes on: what is restored is what can be.
func _replay_moves(moves) -> void:
	if typeof(moves) != TYPE_ARRAY:
		return
	for entry in moves:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var id = str(entry.get("person", ""))
		if id == "":
			continue
		var where = entry.get("to")
		#A person the play-through brought into the module was never in the
		#	document to be moved, so they are made again where they arrived
		#	rather than looked for (_spawn_person). A record naming a place the
		#	module no longer has is passed over, the way a move's is.
		if bool(entry.get("spawned", false)):
			var into = null
			if typeof(where) == TYPE_ARRAY and where.size() >= 3:
				into = findRelocationLocation([str(where[0]), str(where[1]),
					str(where[2])])["space"]
			_spawn_person([id, str(entry.get("creature", ""))], into)
		elif bool(entry.get("dead", false)):
			_kill_person([id])
		elif typeof(where) != TYPE_ARRAY or where.empty():
			_move_person([id])
		elif where.size() >= 3:
			_move_person([id, str(where[0]), str(where[1]), str(where[2])])


#FUNCTION: The keyboard starts here
#Params: None
#Returns: Nothing
#Notes: The game is put back on screen by another screen - Game Options' Resume,
#	or the single player screen's Continue - so where the keyboard starts is
#	said here rather than by each of them. It starts on the space's own options,
#	the same place a change of space leaves it (focus_first_option): the play is
#	what the player came back to, and a header button would put leaving it one
#	press away from them instead. The header is one Shift+Tab from there.
func take_focus() -> void:
	focus_first_option()


#FUNCTION: Start this play-through's state for the character
#Params: the character_state block a save carries, or null for a new game
#Returns: Nothing; character_state is set
#Notes: Every door onto a character comes through here, so the hit points a
#	conflict reads are always this play-through's. Health on the sheet is the
#	character's own value - what their CO comes to, and the most a fight may bring
#	them back to - and it is also where a new play-through starts them: whole,
#	unless a save written before the game kept hit points of its own wrote a wound
#	into the sheet, which reading the character back must not heal
#	(playerCharacterTemplate.health).
func _start_character_state(recorded = null) -> void:
	if typeof(recorded) == TYPE_DICTIONARY and recorded.has("hp"):
		character_state = {"hp": int(recorded["hp"])}
	else:
		character_state = {"hp": pSingleton.pc.health()}


#FUNCTION: Give a new game the character it was started with
#Params: the character document's path
#Returns: Nothing; the character replaces what the singleton was holding
#Notes: The picker lists only files that read, so a document that will not read
#	here is one that changed underneath the game. Saying so beats playing on with
#	whoever the singleton happened to be holding.
#	The character's hit points are started by the caller, once the document is on
#	the singleton (Game._ready), because they are the play-through's and not the
#	document's.
func _apply_character_document(path: String) -> void:
	var read = CharacterDocument.load_path(path)
	if not read.ok:
		_show_load_error("Character error", path,
			"The character could not be read", read.errors)
		return
	CharacterDocument.apply(read.doc, pSingleton.pc)


#FUNCTION: A save that cannot be loaded
#Params: the path tried, and the problems found
#Returns: Nothing; play stops at the message, with no options to press
func _show_save_error(path: String, errors: Array) -> void:
	_show_load_error("Save error", path, "The saved game could not be loaded", errors)


#FUNCTION: A file the game cannot use
#Params: what kind of error it is, the path, what could not be done, and the
#	problems found
#Returns: Nothing; the message takes the place of the module's text
#Notes: A module may have been built before the file was found unusable; free it
#	rather than drop the only reference to it.
func _show_load_error(kind: String, path: String, what: String, errors: Array) -> void:
	var message = kind + ": " + path
	for problem in errors:
		message += "\n" + str(problem)
	push_error(message)
	create_response("[" + kind + "] " + what + ":\n" +
		PoolStringArray(errors).join("\n"))
	if regionsArray != null:
		for region in regionsArray:
			free_locale_tree(region)
	regionsArray = []
	loaded_module = {}
	loaded_creatures = {}
	loaded_items = {}
	game_genre = ""
	nodeArray = []
	current_region = null
	current_location = null
	current_space = null
	#The play-through goes with the module it was being played on: a flag set and
	#	a person moved are answers about a document that is no longer loaded, and
	#	what is left on screen is the message, with no options to press. The
	#	things it had laid out go with it for the same reason. The character's own
	#	inventory stays: it is the character's and not this module's, and the
	#	document that was refused is not the character's own.
	flags = {}
	people_moved = []
	character_state = {}
	instances = []
	instance_counter = 0
	current_holder = {}
	clear_prior_options()
