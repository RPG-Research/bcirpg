#CHARACTER EDITOR:
#	The game's one character screen: build a character, open one, save it, or
#	export it. Starting a game is not this screen's job: the new game screen
#	chooses the module and the genre, and starts the game. What Save writes is
#	the character document
#	(Documentation/CharacterSchema.md) through CharacterDocument — the same
#	document a save embeds as its character block, and the one the game loads.
#	A character comes in as that document and no other way: a sheet another table
#	wrote is a document too, read through CharacterDocument and mapped by
#	GSP.char_sheet_converter, so nothing has to be turned into a character by
#	guessing what a column means. CSV is an export only -- Export CSV writes the
#	sheet out in the notation it is in, for handing to another table -- and is
#	never read back in (Documentation/CharacterSchema.md).
#	The system picker states the notation the sheet is written in, the way a
#	module states the system its items are written in. It drives how the sheet is
#	entered, displayed and converted; nothing at play reads it as a mode.
#	The character edited here is this screen's own, never the one in play: the
#	document is a character's home, and the game reads one when it starts. The
#	live character (/root/PlayerCharacter) is the character *in a play*, which
#	the game loads and hands back changed when a play ends; a screen that is not
#	the game does not edit it (Documentation/CharacterSchema.md).

extends Control

onready var settings = get_node("/root/GlobalSaveInstance").settingsInstance
onready var session = get_node("/root/GameCurrent")

#The character being edited: a blank one, or the document Open reads in. Held
#	here rather than read from /root/PlayerCharacter, so nothing this screen does
#	can change the character a game is playing.
var character = null

#Where Back goes when nothing opened this screen: the menu, which is where a
#	screen with no path back belongs.
const MENU_SCENE = "res://Screens/MenuScreen.tscn"

const Perc_Cap = preload("res://UserInterface/Capability.tscn")
const Cap_New_Button = preload("res://UserInterface/Option.tscn")
const Perc_Item = preload("res://UserInterface/ItemPanel.tscn")
const Item_New_Button = preload("res://UserInterface/Option.tscn")
const CharacterDocument = preload("res://gamePlay/CharacterDocument.gd")

#GSP is to hold instantiated GSP_Layer; needed for calling necessary conversion functionality
const Game_Layer := preload("res://globalScripts/GSP_Lookups.gd")
onready var GSP = Game_Layer.new()

#The dealing of a system's fixed pool: the other way a system generates its
#	values, where the library's per-row rule is the first. What the pool is,
#	belongs to the system and is in the library with its other facts; the dealing
#	is the same for any system that fixes one, and neither belongs to a screen.
const Roller_Source := preload("res://globalScripts/Character_Roller.gd")
onready var roller = Roller_Source.new()

#What a capability carries when its row has not been rolled, which is the default
#	its own record states (Char_Capability.NO_ROLLED): a row that has been rolled
#	shows the number its dice came to instead of the dice.
const NOT_ROLLED = -1

#What a capability panel and a thing's panel are made of, under the panel itself:
#	the head row that opens and closes it (the button, the words naming what it
#	holds, and the panel's own controls), and the button under the fields that
#	closes it again (UserInterface/Capability.tscn, UserInterface/ItemPanel.tscn).
#	Both panels are drawn to this shape, so one reading of it serves both.
const PANEL_HEAD = "MarginContainer/Rows/Head"
const PANEL_OPEN = "MarginContainer/Rows/Head/But_Open"
const PANEL_KEY = "MarginContainer/Rows/Head/PanelKey"
const PANEL_OPEN_END = "MarginContainer/Rows/But_OpenEnd"
#Where a panel's own name is written: a capability's row, or a thing's
#	(ItemPanel._build_form). What a panel with no name of its own is shown by is
#	the words its own scene draws on the panel's row, kept when the panel is
#	wired (_wire_panel).
const CAP_NAME = "MarginContainer/Rows/CapName"
const ITEM_NAME = "ItemName"

#The game system the sheet is edited in: the character's own system when it has
#one, else the player's setting. The picker changes it.
var editor_system = ""

#The "Add New Capability" button, so a capability made later lands where it belongs
var add_cap_button = null

#The "Add New Item" button, so a thing made later lands where it belongs
var add_item_button = null

#Browser builds write the sheet through this file to hand it over as a download,
#	and read an opened document through it, since the browser's dialog hands back
#	the text of a file rather than its path
const OPEN_TEMP_PATH = "user://open_temp.json"
const EXPORT_TEMP_PATH = "user://csv_temp.csv"

func _ready() -> void:
	#A character of this screen's own: a blank one, or the document the picker
	#	handed over when it opened this screen for Edit... (see the header).
	#	The path and the return path are read once, so neither is left pending for
	#	the next screen.
	var opening = str(session.edit_character_path)
	session.edit_character_path = ""
	character = playerCharacterTemplate.new()
	#Back goes where this screen was opened from. The picker is still its only
	#	door - the menu's Characters entry opens the picker, not this screen - and
	#	a character made or changed here is saved and then chosen there.
	$Actions/But_Cancel.next_scene_path = session.return_path if session.return_path != "" \
		else MENU_SCENE
	session.return_path = ""
	_fill_system_options()
	if opening == "":
		#A blank sheet, in the system the player's setting names, with the roll
		#	already made on it: this screen is where a character is made, and
		#	rolling is how one is made here, so the sheet opens as a character
		#	rather than as blanks to be filled. The keyboard starts on the button
		#	that made it, so a roll that did not please is replaced without
		#	hunting for the button. Starting a game is not something this screen
		#	does - it is done from the new game screen, which chooses the module
		#	and the genre first.
		_select_system(_starting_system())
		_populate_output_character_format()
		_on_But_RollCharacter_pressed()
	else:
		#A character to change: reading the document in is what Open does with a
		#	file chosen by hand, and the system and the sheet come from it. The
		#	keyboard starts on saving the change the player came here to make.
		_open_character_document(opening)
		$Actions/Save_Button.call_deferred("grab_focus")
	#The screen is drawn in the player's own theme, at the player's own text size,
	#	applied as it is shown (GlobalSaveInstance.apply_display): the chrome is
	#	fitted to it here, and again on every later theme change.
	_fit_the_chrome()

func _on_OpenFile_Button_pressed():
	_open_file_dialog()

#takes appropriate action when the custom hotkey is pressed
func _unhandled_input(event):
	if Input.is_action_pressed("open_file_hotkey"):
		#$FileDialog.popup()
		_open_file_dialog()

	if Input.is_action_pressed("save_character_file_hotkey"):
		_on_Save_Button_pressed()


#FUNCTION: The system this character is edited in
#Params: None
#Returns: the character's own system, or the player's setting when it has none
#	yet
func _starting_system() -> String:
	if str(character.system) != "":
		return str(character.system)
	return str(settings.game_selection)


#FUNCTION: Fill the system picker from the library
#Params: None
#Returns: Nothing; the systems come from the same place the conversion rules do
func _fill_system_options() -> void:
	var picker = $Header/SystemRow/SystemOption
	picker.clear()
	for option in GSP.get_game_options():
		#A row says the id and the English name together, because the id is the
		#	notation the sheet is written in and the name is what a player calls it.
		#	The id is what the picker answers back and what the document stores, so
		#	it rides along as the item's metadata rather than being read out of the
		#	text.
		picker.add_item(GSP.get_game_label(str(option)))
		picker.set_item_metadata(picker.get_item_count() - 1, str(option))


#FUNCTION: Point the picker at a system
#Params: the system's id
#Returns: Nothing; a system this build has no rules for is added to the list, so
#	a character keeps the notation it was written in rather than being silently
#	edited in another one (the way a module's items keep theirs)
#Notes: A row is matched by the id it carries as metadata, not by its text: the
#	text is the id and its English name together, and a system the library has no
#	name for has no name to match on either.
func _select_system(system: String) -> void:
	var picker = $Header/SystemRow/SystemOption
	editor_system = system
	var index = -1
	for i in range(picker.get_item_count()):
		if str(picker.get_item_metadata(i)) == system:
			index = i
	if index < 0 and system != "":
		#No rules for it, and so no name: the id is the whole row.
		picker.add_item(GSP.get_game_label(system))
		picker.set_item_metadata(picker.get_item_count() - 1, system)
		index = picker.get_item_count() - 1
	if index < 0 and picker.get_item_count() > 0:
		index = 0
		editor_system = str(picker.get_item_metadata(0))
	if index >= 0:
		picker.select(index)


#FUNCTION: The player chose another system
#Params: the chosen item's index
#Returns: Nothing; the sheet is rebuilt in the chosen system's rows. What was
#	typed here is not carried across systems: the rows and what they mean differ.
func _on_SystemOption_item_selected(index: int) -> void:
	var picker = $Header/SystemRow/SystemOption
	_select_system(str(picker.get_item_metadata(index)))
	#What the character carries is no system's value - a sword is a sword in any
	#	notation - so it is read off the panels before the sheet is built again,
	#	and the things come back as they were while the rows do not.
	_read_items_into_character()
	character.clear_character()
	_clear_char_sheet()
	_populate_output_character_format()
	_say("Sheet rebuilt for " + GSP.get_game_label(editor_system) + ".")


#FUNCTION open file dialog
#Params: none
#Returns: Nothing; all work done in function
#Notes: decides how to open a file based on whether or not javascript is present (HTML5 build)
#	non-HTML5 versions continue in _on_FileDialog_file_selected
#	The browser's dialog hands back the text of the file rather than its path, so
#	the HTML5 build writes that text to a file of its own and opens it the same
#	way: a character document is JSON and reads from a path either way, so there
#	is one reader and not two.
func _open_file_dialog():
	if OS.has_feature('JavaScript'):
		var file_text = yield(JavaScriptFileManager.open_file_dialog_get_text(), "completed")
		var file = File.new()
		if file.open(OPEN_TEMP_PATH, File.WRITE) != OK:
			_say("Failed to open " + OPEN_TEMP_PATH + " for writing.")
			return
		file.store_string(file_text)
		file.close()
		_on_FileDialog_file_selected(OPEN_TEMP_PATH)
	else:
		$FileDialog.popup()


#FUNCTION: Build the sheet the player edits
#Params: None
#Returns: Nothing; all work done in function
#Notes: A character that already has a sheet shows its own rows, in the notation
#	it carries, so what was opened is what is edited. A character without any
#	shows the rows the chosen system expects.
#	The screen is two sections of one column, in the order the player reads them:
#	the sheet's rows (what the character is, player_abilities), then every
#	capability panel and the button that makes another (what they can do,
#	player_capabilities), then the things they carry. So all the capabilities are
#	together and the button that adds one is among them rather than after the
#	items, which is where the earlier version left it.
func _populate_output_character_format():
	var has_sheet = not character.player_abilities.empty()
	if editor_system == "BCIRPG_PERCENTILE":
		if not has_sheet:
			character.is_output_B = false
			character.output_A_label = ""
	elif not has_sheet && GSP.get_game_input_type(editor_system).strip_edges(true,true).to_upper() == "INT":
		character.is_output_B = false

	#Name, profession and quote are free text: they are no system's value, so they
	#	are plain rows (no word from the library, no rule to generate one), and the
	#	whole-character Roll fills the first two of them from the library's own
	#	lists.
	_add_text_row("NAME", str(character.name))
	_add_text_row("PROFESSION", str(character.profession))
	_add_text_row("QUOTE", str(character.quote))
	if has_sheet:
		for pc_ab in character.player_abilities:
			#A converted backend value: the conversion writes it again when the
			#sheet is read, so it is not a row the player edits
			if str(pc_ab.Game_Name) == "NA":
				continue
			_add_ability_row(_row_label(pc_ab), _row_value(pc_ab), _row_notation(pc_ab))
	else:
		for label in _system_labels():
			_add_ability_row(str(label), _blank_value())
	#Every capability the character has, and then the button that makes another:
	#	a capability is a panel and an ability is a row, so the two never mix and
	#	what is added lands beside the rest of them
	for pc_cap in character.player_capabilities:
		_add_capability_panel(pc_cap)
	_add_capability_button()
	#What the character carries, under the sheet and in the same column: one panel
	#	per thing, and the button that makes another. A thing a character carries
	#	is theirs and may be no module's at all
	#	(Documentation/CharacterSchema.md, the inventory), so it is authored where
	#	the character is.
	_add_items_heading()
	for record in character.inventory:
		if typeof(record) == TYPE_DICTIONARY:
			_add_item_panel(record)
	_add_item_button()
	_wire_row_focus()


#FUNCTION: The rows a system expects on a blank sheet
#Params: None
#Returns: the labels, upper case, in the system's own order
#Notes: Display values were decided by the lookup layer, so the setting no
#	longer chooses them: the picker does.
func _system_labels() -> Array:
	if editor_system == "BCIRPG_PERCENTILE":
		return character.source_backend_abilities
	var labels = []
	for label in GSP.get_game_abilities(editor_system):
		labels.append(str(label).strip_edges(true,true).to_upper())
	return labels


#FUNCTION: What a blank row starts at
#Params: None
#Returns: the placeholder the system's notation uses
func _blank_value() -> String:
	if editor_system == "BCIRPG_PERCENTILE":
		return "0"
	if GSP.get_game_input_type(editor_system) == "Int/D+/Int":
		return "0D+0"
	return "0"


#FUNCTION: A dealt number of dice as this system writes one
#Params: the dice the row was dealt
#Returns: the pool as the system writes it ("3D" in a #D+# system, "3" in a plain
#	one)
#Notes: A pool is dealt in whole dice and deals no pips, so a dealt pool carries
#	no bonus: a system that writes its values as #D+# writes "3D", which is what a
#	player writes at a table, and the sheet reads it back the way it reads a typed
#	"3D" -- as three dice and no bonus. What the sheet shows of a dealt row is the
#	number those dice come to, not the dice; this is the pool they are dealt as.
func _value_in_notation(dice: int) -> String:
	if GSP.get_game_input_type(editor_system) == "Int/D+/Int":
		return str(dice) + "D"
	return str(dice)


#FUNCTION: The label a value is edited under
#Params: the value, an ability of the sheet's own or a capability's
#Returns: its name, or the name it has in its system's notation when it was
#	entered as that system's number
func _row_label(pc_value) -> String:
	var label = str(pc_value.name) if pc_value.name != null else ""
	if label == "":
		label = str(pc_value.Game_Name) if pc_value.Game_Name != null else ""
	return label.strip_edges(true,true).to_upper()


#FUNCTION: The value a value is edited as
#Params: the value, an ability of the sheet's own or a capability's
#Returns: the number the value's dice came to when it has been rolled, else the
#	notation it came from when it has one ("3D+1"), else its score
#Notes: A rolled value reads as the number rather than as the dice: the dice are
#	how the character was made and are what the system's conversion reads, and the
#	number is what the sheet is for. So a sheet of a rolled OpenD6 character reads
#	as numbers, and a value typed in still reads as the system writes one.
func _row_value(pc_value) -> String:
	if pc_value.Game_Rolled != null && int(pc_value.Game_Rolled) > NOT_ROLLED:
		return str(int(pc_value.Game_Rolled))
	if pc_value.Game_Raw != null && str(pc_value.Game_Raw) != "":
		return str(pc_value.Game_Raw)
	if pc_value.Game_Extras != null:
		return str(int(pc_value.Game_Value)) + "D+" + str(pc_value.Game_Extras)
	return str(pc_value.score)


#FUNCTION: The value a row is written in, when it carries one
#Params: the value, an ability of the sheet's own or a capability's
#Returns: its value in the system's own notation ("3D+0"), or "" when the row is
#	not written in one
#Notes: The label states the system's format, which is what a value that has
#	still to be entered is written in; a row that already carries a value in that
#	notation states the value instead, so the sheet reads as the character rather
#	than as a blank form (see _add_ability_row, and Documentation/
#	CharacterSchema.md). What counts as that notation is the character's own
#	separator, which is what the sheet is read back by: a percentile sheet has
#	none (its scores are plain numbers and its format is 0-99), and a BFRPG row
#	is a plain number however the character was made.
func _row_notation(pc_value) -> String:
	if character.output_A_label == null || str(character.output_A_label) == "":
		return ""
	var notation = str(pc_value.Game_Raw) if pc_value.Game_Raw != null else ""
	if notation == "" or _two_parts(notation).empty():
		return ""
	return notation


#FUNCTION: Add one editable row
#Params: the label the row is read back by, and its value
#Returns: Nothing; all work done in function
#Notes: Free text: it is no system's value, so the library has no word for it.
func _add_text_row(label: String, value: String) -> void:
	_add_row(label, label, value)


#FUNCTION: Add one ability row
#Params: the ability's id, as the library spells it, its value, and the value's
#	own notation when the row carries one
#Returns: Nothing; all work done in function
#Notes: The row the player asked for: the id a document keeps, what it means in
#	the system's own words, and the format its value is written in -- or, for a
#	row that is already written in that notation, the notation itself, so the
#	label and the box together say what the character is (its dice, and the number
#	they came to). There is no button on it: one Roll makes the whole character,
#	so a value is never generated one row at a time.
func _add_ability_row(key: String, value: String, notation: String = "") -> void:
	_add_row(key, GSP.get_ability_label(editor_system, key, notation), value)


#FUNCTION: Add one row of the sheet
#Params: the id the row is read back by, what the row says, and its value
#Returns: Nothing; all work done in function
#Notes: Every row of a sheet is this shape, whether it came from a character
#	document or from a blank sheet: a label carrying the id as
#	metadata, and a value box named "Row_Value". So a sheet is read back by what
#	each row is rather than by the words it shows, and the words are free to
#	change (the format beside an ability is the library's to state, not the
#	player's to type around).
func _add_row(key: String, text: String, value: String) -> void:
	var row = HBoxContainer.new()
	$ScrollContainer/VBoxContainer.add_child(row)
	var textLine = Label.new()
	textLine.name = "Row_Label"
	textLine.text = text
	textLine.set_meta("row_key", key)
	textLine.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(textLine)
	var textBox = LineEdit.new()
	textBox.name = "Row_Value"
	textBox.text = value
	textBox.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(textBox)


#FUNCTION: Generate the whole character
#Params: None
#Returns: Nothing; every value the system can generate is rolled, and the sheet
#	is built again from what was rolled
#Notes: This screen is the one a player with BCI equipment uses, where typing is
#	the worst part of it: this button is how a character is made. The sheet is not
#	patched row by row -- what was rolled is read back into the character and the
#	sheet is built again from it, the way Save reads it and the way Open builds
#	it, so a value this system derives (a percentile sheet's Health, read off CO)
#	follows the values it is derived from. The keyboard comes back here, so a
#	roll that did not please can be repeated without hunting for the button.
#	A system that fixes a pool is said differently from one that rolls each row:
#	what was spent is the whole character's dice, not a count of values.
func _on_But_RollCharacter_pressed() -> void:
	var made = []
	if _set_row_value("NAME", _roll_name()):
		made.append("a name")
	if _set_row_value("PROFESSION", _pick_from(GSP.get_professions(editor_system))):
		made.append("a profession")
	var rolled = _roll_abilities()
	if rolled["rows"] > 0 and rolled["pool"] > 0:
		#A pool is said as dice spent rather than as rows filled: the dice are the
		#	whole character's, and "18 dice across 6 abilities" is a line the
		#	shipped text size has no room for (see Documentation/CharacterSchema.md,
		#	the messages a bar cannot hold).
		made.append(str(rolled["dice"]) + " dice spent")
	elif rolled["rows"] > 0:
		made.append(str(rolled["rows"]) + " values")
	_read_sheet_into_character(rolled.get("dealt", {}))
	_clear_char_sheet()
	_populate_output_character_format()
	$Actions/But_RollCharacter.call_deferred("grab_focus")
	if made.empty():
		_say("This system has nothing to roll.")
		return
	var says = "Rolled " + PoolStringArray(made).join(", ") + "."
	if rolled["pool"] > 0 and rolled["rows"] == 0:
		#The library states a pool this sheet cannot take. Nothing was dealt, so
		#	the character is the name and the profession just rolled: the screen says
		#	the pool rather than leaving an empty sheet unexplained. Short, because
		#	a bar holds one line (Documentation/CharacterSchema.md, question 6).
		says = "No dice dealt: the pool of " + str(rolled["pool"]) + " does not fit."
	elif rolled["rule"] != "":
		says = says + " The rule (" + str(rolled["rule"]) + ") is not dice this game can roll."
	_say(says)


#FUNCTION: Roll every value the system has a rule for
#Params: None
#Returns: what the roll did, as {"rows": how many rows it filled, "dice": the dice
#	it dealt across them, "pool": the dice the system fixes (0 when it fixes none),
#	"rule": the rule that could not be read ("" when every rule was dice this game
#	can roll), "dealt": the pool each row was dealt, by row ({} when the system
#	deals none -- a roll of one rule per row has no pool behind it)}
#Notes: A system generates its values one of two ways, and the library says which.
#	A system that fixes a pool deals it across the sheet -- the dice are spent
#	once for the whole character, so a row's value is not its own to roll. A system
#	that states a rule per row rolls each row the same way, and a row is rolled
#	when the library names it and states a rule for it, which is the same test that
#	decides whether a value is this system's at all: a foreign column, and a value
#	a sheet derives rather than enters, are not rolled.
func _roll_abilities() -> Dictionary:
	var pool = GSP.get_attribute_pool(editor_system)
	if not pool.empty():
		return _deal_attribute_pool(pool)
	var rolled = 0
	var unreadable = ""
	for child in $ScrollContainer/VBoxContainer.get_children():
		var key = _row_key_of(child)
		var rule = GSP.get_ability_roll(editor_system, key)
		if rule == "":
			continue
		var value = _roll_rule(rule)
		if value == "":
			unreadable = rule
			continue
		child.get_node("Row_Value").text = value
		rolled = rolled + 1
	return {"rows": rolled, "dice": 0, "pool": 0, "rule": unreadable, "dealt": {}}


#FUNCTION: Deal the pool a system fixes across its own rows, and roll it
#Params: the pool, as the library states it
#Returns: as _roll_abilities does
#Notes: The rows dealt into are the ones the library names as this system's
#	abilities, in the order the sheet shows them: a pool is dealt across the
#	abilities a system has, so a free-text row the player fills in (NAME, QUOTE)
#	and a foreign column are not dealt into. A pool that does not fit the sheet is
#	refused rather than clamped, and the screen says so: what was dealt is the
#	character's, and a character short of its dice is not this system's. A pool the
#	library states no die for is refused the same way, since nothing can be rolled
#	with a die of no size.
#	Choosing the dice and rolling them are two steps, and both land in the same
#	press: the row the player reads shows the number the dice came to, and the dice
#	themselves are handed back with the roll so the sheet is read as the pool the
#	system's conversion needs (see _read_sheet_into_character).
func _deal_attribute_pool(pool: Dictionary) -> Dictionary:
	var keys = []
	var boxes = {}
	for child in $ScrollContainer/VBoxContainer.get_children():
		var key = _row_key_of(child)
		if key != "" and GSP.get_ability_name(editor_system, key) != "":
			keys.append(key)
			boxes[key] = child.get_node("Row_Value")
	var dealt = roller.deal_pool(pool, keys.size())
	var totals = roller.roll_totals(dealt, int(pool.get("die", 0)))
	if dealt.empty() or totals.empty():
		return {"rows": 0, "dice": 0, "pool": int(pool.get("dice", 0)), "rule": "", "dealt": {}}
	var placed = 0
	var dealt_by_row = {}
	for i in range(keys.size()):
		boxes[keys[i]].text = str(totals[i])
		dealt_by_row[keys[i]] = _value_in_notation(dealt[i])
		placed = placed + dealt[i]
	return {"rows": keys.size(), "dice": placed, "pool": int(pool.get("dice", 0)),
		"rule": "", "dealt": dealt_by_row}


#FUNCTION: Make one value from a rule
#Params: the rule, in the notation the roller takes -- one die per entry
#Returns: the value as the sheet writes it, or "" when the rule is not dice this
#	game can roll
#Notes: A percentile roll is read the way the game reads one: the two d10s are
#	tens and ones, and the outcome is 0-99, which is the BCI native range the
#	library states. Any other rule is the sum of the dice it names, which is what
#	a person rolling three d6 at a table gets.
func _roll_rule(rule: String) -> String:
	var dice = []
	for part in rule.split(","):
		if part.strip_edges() != "":
			dice.append(part.strip_edges())
	var manager = DieManager.new(dice, 0.0)
	if manager.diceUsed.empty():
		return ""
	var rolled = manager.rollDice()
	if manager.isPercentageRoll:
		return str(int(round(rolled[1] * 100)))
	var value = 0
	for die in rolled[0]:
		value = value + int(die)
	return str(value)


#FUNCTION: Take one of something
#Params: the list to take from, as the library keeps it
#Returns: one entry of it, or "" when there is nothing to take
#Notes: The die is the list's own length, so every entry is equally likely: this
#	is a draw from a list, and the list need not be a power of any die's faces.
func _pick_from(items: Array) -> String:
	if items.empty():
		return ""
	return str(items[Die.new(items.size()).rollDie() - 1])


#FUNCTION: Make a name for the character
#Params: None
#Returns: a given name and a family name, made of the system's own parts, or ""
#	when the library keeps none
#Notes: A name is assembled from parts rather than drawn from a list of names: the
#	four lists the system keeps are open at both ends (a first syllable, a last),
#	so the names a system can make are its own and are not exhausted by any list.
func _roll_name() -> String:
	var parts = GSP.get_name_parts(editor_system)
	if parts.empty():
		return ""
	var given = _pick_from(parts.get("given_start", [])) + _pick_from(parts.get("given_end", []))
	var family = _pick_from(parts.get("family_start", [])) + _pick_from(parts.get("family_end", []))
	if given == "":
		return family
	if family == "":
		return given
	return given + " " + family


#FUNCTION: The id a row is read back by
#Params: the row
#Returns: its key, upper case, or "" when it is not a labelled row
#Notes: One test for what a row is, for both reading the sheet and filling it in:
#	the label carries the id, and the words it shows are not the row's identity.
func _row_key_of(child) -> String:
	var label = child.get_node_or_null("Row_Label")
	if label == null || not label.has_meta("row_key"):
		return ""
	return str(label.get_meta("row_key")).strip_edges(true,true).to_upper()


#FUNCTION: Put a value in a row
#Params: the row's key and the value
#Returns: true when a value was written, false when there was nothing to write or
#	nowhere to write it
#Notes: A roll only ever fills a value in: an empty one is not written, so a
#	system with no list to draw from leaves what the player typed alone.
func _set_row_value(key: String, value: String) -> bool:
	if value == "":
		return false
	for child in $ScrollContainer/VBoxContainer.get_children():
		if _row_key_of(child) != key:
			continue
		child.get_node("Row_Value").text = value
		return true
	return false


#FUNCTION: Add one capability panel, filled in
#Params: the capability it describes
#Returns: Nothing; all work done in function
#Notes: The same panel "Add New Capability" makes, so a character's capabilities come
#	back the way they went in.
func _add_capability_panel(pc_cap) -> void:
	var rows = "MarginContainer/Rows/"
	var panel = Perc_Cap.instance()
	$ScrollContainer/VBoxContainer.add_child(panel)
	panel.get_node(rows + "CapName").text = str(pc_cap.name)
	panel.get_node(rows + "Score").text = _row_value(pc_cap)
	panel.get_node(rows + "AttackBox").pressed = pc_cap.attack
	panel.get_node(rows + "DefendBox").pressed = pc_cap.defend
	panel.get_node(rows + "Use_Range").text = str(pc_cap.use_range)
	panel.get_node(rows + "Duration").text = str(pc_cap.duration) if pc_cap.duration >= 0 else ""
	panel.get_node(rows + "Impact_Target").text = str(pc_cap.impact_target) if pc_cap.impact_target != null else ""
	panel.get_node(rows + "Impact_Amount").text = str(pc_cap.impact_amount)
	panel.get_node(rows + "Uses_Max").text = str(pc_cap.uses_max)
	panel.get_node(rows + "Uses_Current").text = str(pc_cap.uses_current)
	panel.get_node(rows + "Recharge").pressed = pc_cap.recharge
	panel.get_node(rows + "Reload").pressed = pc_cap.reload
	panel.get_node(rows + "Modifier").text = str(pc_cap.modifier)
	_wire_capability(panel)


#FUNCTION: Connect a capability's Remove button to this screen
#Params: the capability panel, and whether it is shown open
#Returns: Nothing; all work done in function
func _wire_capability(panel, open: bool = false) -> void:
	var remove_button = panel.get_node("MarginContainer/Rows/Head/But_RemCap")
	remove_button.cap_setting = panel
	remove_button.connect("rem_cap_pressed", self, "_on_rem_cap_pressed")
	_wire_panel(panel, open)


#FUNCTION: Give a panel the buttons that open and close it
#Params: the panel, and whether it is shown open
#Returns: Nothing; the panel is drawn shut or open, and named
#Notes: Both buttons are the same press - the one at the head of the panel and
#	the one under its fields - so a player who has walked to the bottom of a long
#	form closes it without walking back up. The words a panel with no name of its
#	own is shown by are the ones its own scene draws on the panel's row, read here
#	before the row is filled in from a name: the scene is where a panel's words
#	live, so a panel named differently there is named differently here.
func _wire_panel(panel, open: bool) -> void:
	panel.get_node(PANEL_OPEN).connect("pressed", self, "_on_open_pressed", [panel])
	panel.get_node(PANEL_OPEN_END).connect("pressed", self, "_on_open_pressed", [panel])
	var key = panel.get_node(PANEL_KEY)
	key.set_meta("unnamed", key.text)
	var named = _name_box(panel)
	if named != null:
		named.connect("text_changed", self, "_on_panel_named", [panel])
	#The room the panel takes on the screen is the room its fields need, and a
	#	closed panel has none: the size the scene gives it is kept, to be put back
	#	when it is opened again (_panel_open)
	panel.set_meta("open_room", panel.rect_min_size)
	_panel_open(panel, open)


#FUNCTION: A panel's own Open/Close button was pressed
#Params: the panel
#Returns: Nothing; the panel is shown open where it was shut and shut where it
#	was open, and the player is left on its head
#Notes: The player is put back on the button at the head of the panel, which is
#	where they are placed when it is opened and where it is closed to: the button
#	under the fields is gone by the time it has been pressed, so the focus must be
#	given somewhere, and the row the panel is shut to is that somewhere. Tab then
#	walks on past the panel rather than into it.
func _on_open_pressed(panel) -> void:
	_panel_open(panel, not panel.get_meta("open"))
	#What can be reached has changed, so the focus chain is remade
	_wire_row_focus()
	panel.get_node(PANEL_OPEN).grab_focus()


#FUNCTION: Show a panel open, or shut
#Params: the panel, and whether it is open
#Returns: Nothing; an open panel is the form it was made to be, and a shut one is
#	the button that opens it and the words saying what it holds
#Notes: What is shut is hidden rather than taken off: this screen is read off the
#	panels when it is saved (_read_sheet_into_character, _read_items_into_character),
#	so a panel the author never opened is written exactly as it came in. A shut
#	panel is one press of Tab, which is the point of it - a character with nine
#	capabilities is nine rows to walk past rather than a hundred fields - and the
#	room it takes is the room of the row it is shut to (_wire_panel).
func _panel_open(panel, on: bool) -> void:
	panel.set_meta("open", on)
	var rows = panel.get_node("MarginContainer/Rows")
	var head = panel.get_node(PANEL_HEAD)
	for row in rows.get_children():
		row.visible = on || row == head
	#The head keeps the button and the words, and puts its own controls away with
	#	the fields: Remove is not a thing to be pressed by a player walking past
	for child in head.get_children():
		child.visible = on || child.name == "But_Open" || child.name == "PanelKey"
	panel.get_node(PANEL_OPEN).text = "Close" if on else "Open"
	var room = panel.get_meta("open_room")
	panel.rect_min_size = room if on else Vector2(room.x, 0.0)
	_name_panel(panel)


#FUNCTION: Say on a panel's row what the panel holds
#Params: the panel
#Returns: Nothing; the panel is shown by the name the author gave it, or by the
#	words of its own scene where it has none of its own here
func _name_panel(panel) -> void:
	var named = _name_box(panel)
	var said = str(named.text).strip_edges() if named != null else ""
	var key = panel.get_node(PANEL_KEY)
	key.text = said if said != "" else str(key.get_meta("unnamed"))


#FUNCTION: The box a panel's name is written in
#Params: the panel
#Returns: the box, or null where the panel holds no name of its own
func _name_box(panel):
	var named = panel.get_node_or_null(CAP_NAME)
	if named != null:
		return named
	return panel.find_node(ITEM_NAME, true, false)


#FUNCTION: A panel's name was typed in
#Params: the name, which is not read here, and the panel it was typed into
#Returns: Nothing; the row the panel is shown by follows the name as it is typed
func _on_panel_named(_said: String, panel) -> void:
	_name_panel(panel)


#FUNCTION clear the character sheet
#Params: None
#Returns: Nothing; all work done in function
#Notes: Clears the display so additional characters may be
#	loaded by releasing the queue and removing UI items.
func _clear_char_sheet() -> void:
	for n in $ScrollContainer/VBoxContainer.get_children():
		$ScrollContainer/VBoxContainer.remove_child(n)
		n.queue_free()
	add_cap_button = null
	add_item_button = null

#FUNCTION: Open the character file the player chose
#Params: the file's path
#Returns: Nothing; a character document is the only thing a character is read
#	from, so anything else is refused by name rather than read as something it is
#	not (a csv sheet was read here until 2026-12-29: see
#	Documentation/CharacterSchema.md)
func _on_FileDialog_file_selected(path):
	if path.get_extension().to_lower() == "json":
		_open_character_document(path)
	else:
		_say("Not a character document: " + path.get_file() +
			"\nA character is a .json document.")
	$Actions/But_OpenFile.call_deferred("grab_focus")


#FUNCTION: Open a character document
#Params: the document's path
#Returns: Nothing; the character in the document becomes the one being edited,
#	and the picker follows the system the document is written in
func _open_character_document(path: String) -> void:
	var read = CharacterDocument.load_path(path)
	if not read.ok:
		_say("Not a character document:\n" + PoolStringArray(read.errors).join("\n"))
		return
	CharacterDocument.apply(read.doc, character)
	_select_system(str(character.system))
	_clear_char_sheet()
	_populate_output_character_format()
	_say("Opened " + str(character.name) + " (" + GSP.get_game_label(editor_system) + ").")


#FUNCTION save character document
#Params: None
#Returns: Nothing; the sheet on screen is written to
#	user://characters/<id>.json
#Notes: The id comes from the display name and only once: a character that
#	already has one keeps it, so saving an edited character replaces its own file
#	instead of making a second one.
func _save_character_document() -> void:
	if str(character.name).strip_edges() == "":
		_say("A character needs a name before it can be saved.")
		return
	if str(character.id) == "":
		character.id = CharacterDocument.default_id(str(character.name))
	var path = CharacterDocument.file_path(CharacterDocument.DEFAULT_DIR, str(character.id))
	var saved = CharacterDocument.save_to(path, CharacterDocument.document(character))
	if saved.ok:
		_say("Saved " + path)
	else:
		_say("Not saved:\n" + PoolStringArray(saved.errors).join("\n"))


#FUNCTION read the sheet into the character being edited
#Params: the pool each row was dealt, by row, when the sheet on screen is the
#	character's own (Save, Export: the rows show numbers) or when a roll has just
#	chosen them; {} for a sheet that came from somewhere else (Open), whose rows
#	are written in a system's notation or are not a value of this system's
#Returns: Nothing; all work done in function
#Notes: One pass over the rows: a labelled row is an ability the label names, a
#	capability panel is a capability with a panel's own fields. A percentile sheet
#	is read straight into the backend values it is kept as; a system sheet is read
#	in its own notation and converted by GSP.char_sheet_converter, which is how a
#	document another table wrote becomes backend values too. Either way the
#	character is left with the values a game reads beside its sheet: the
#	conversion writes the backend values and no derived one, so the derived ones
#	are added after it (playerCharacterTemplate.ensure_derived).
#	A rolled row shows the number its dice came to, and the sheet has no column for
#	the dice behind it: the dice are the character's own record of how it was made,
#	and they are what the conversion reads. So the roll hands back what it dealt,
#	and a sheet that is the character's own is read with the pools it carries (see
#	_pools_on_character) rather than with none.
#	A thing the character carries is read here too, off the panel that holds it
#	(_read_items_into_character): the sheet is the sheet, and what the character
#	carries is the panel beside it. Together they are the whole character, which
#	is why a document read in comes back with both (CharacterDocument.document).
func _read_sheet_into_character(pools: Dictionary = {}) -> void:
	character.clear_character()
	character.system = editor_system
	var is_percentile = editor_system == "BCIRPG_PERCENTILE"
	if is_percentile:
		character.populate_default_character()
	var char_labels = []
	var char_values_A = []
	var char_values_B = []
	var char_values_C = []

	var rows = $ScrollContainer/VBoxContainer.get_children()
	for child_box in rows:
		if child_box.has_method("read_entry"):
			#A thing the character carries: read with the other things, below
			continue
		if child_box.get_class() == "PanelContainer":
			#A panel holds a capability, and a row holds an ability: which list a
			#	value belongs to is what shape the screen drew it in
			character.player_capabilities.append(_read_capability(child_box))
			continue
		#A row is read by what it is, not by the words it shows: its label carries
		#	the id and its value box holds the value. Anything else in the sheet --
		#	the button that adds a capability, the heading over the items -- is
		#	neither and is passed over.
		var row_value = child_box.get_node_or_null("Row_Value")
		var key = _row_key_of(child_box)
		if row_value == null || key == "":
			continue
		_read_row(key, str(row_value.text), is_percentile, char_labels, char_values_A,
			char_values_B, char_values_C, pools)
	_read_items_into_character()

	if is_percentile:
		#Derived values must be calculated before they are copied to output:
		character.set_health()
		character.set_defense()
		#A percentile sheet is single-valued: the score is the output
		character.is_output_B = false
		character.output_A_label = ""
		var char_labels_perc = []
		var char_scores_A = []
		for pc_ab in character.player_abilities:
			pc_ab.Game_Name = pc_ab.name
			pc_ab.Game_Value = pc_ab.score
			char_labels_perc.append(pc_ab.name)
			char_scores_A.append(pc_ab.score)
		character.output_labels = char_labels_perc
		character.output_scores_A = char_scores_A
	else:
		#The sheet's own values are created here, for general input. They are
		#	abilities: a row of a system's sheet is what the character is, and the
		#	conversion beside them writes the backend values in the same list
		#	(GSP_Lookups._build_percentile_char).
		var out_index = 0
		for named in char_labels:
			if char_values_A.size() >= out_index + 1:
				var current = character.Ability_Source.new()
				#The row's label names the ability as well as the notation it was
				#entered in; the conversion writes the backend values beside it
				current.name = named
				current.Game_Name = named
				current.Game_toDisplay = false
				current.Game_Value = char_values_A[out_index]
				if character.is_output_B && char_values_B.size() >= out_index + 1:
					current.Game_Extras = char_values_B[out_index]
					current.Game_Raw = str(char_values_A[out_index]) + "D+" + str(char_values_B[out_index])
				else:
					current.Game_Raw = str(current.Game_Value)
				if char_values_C.size() >= out_index + 1:
					#The number a rolled row came to, when it was rolled: the
					#sheet reads it back as that number and not as the dice
					current.Game_Rolled = char_values_C[out_index]
				character.player_abilities.append(current)
				out_index = out_index + 1
	#	Ref: char_sheet_converter (game:String, source_char:playerCharacterTemplate, char_in:bool)
		character = GSP.char_sheet_converter(editor_system, character, true)
		#The conversion writes the backend values and no derived one, so the
		#	values the game reads beside the sheet -- Health, Defense, Vision --
		#	are added here. They are the engine's, not the system's, so they are
		#	marked the way the conversion marks what it writes and the sheet goes
		#	on showing the system's own attributes.
		character.ensure_derived(false)


#FUNCTION: Read one labelled row into the character
#Params: the row's label, its value, whether the sheet is percentile, the
#	collections a system sheet's values are gathered in (the dice, the bonus, and
#	the number a rolled row came to), and the pool each row was dealt, by row
#Returns: Nothing; all work done in function
#Notes: A row of a system sheet holds one of two things: the value written in the
#	system's own notation ("3D+0", which is the dice and the bonus it is worth) or,
#	once the sheet has been rolled, the number those dice came to. A bare number
#	is read as that number, and the dice behind it are the pool the row was dealt
#	-- the roll's own, or the character's record of it (see
#	_read_sheet_into_character) -- because the conversion reads the dice and not
#	the number. A row written in the notation replaces the pool with what it says.
func _read_row(row_label: String, row_value: String, is_percentile: bool,
		char_labels: Array, char_values_A: Array, char_values_B: Array,
		char_values_C: Array, pools: Dictionary) -> void:
	match row_label:
		"NAME":
			character.name = row_value
		"PROFESSION":
			character.profession = row_value
		"QUOTE":
			character.quote = row_value
		_:
			if is_percentile:
				var pc_ab = _ability_named(row_label)
				if pc_ab == null:
					pc_ab = character.Ability_Source.new()
					pc_ab.name = row_label
					character.player_abilities.append(pc_ab)
				#A percentile score is kept as it was typed; the callers int() it
				pc_ab.score = row_value
				return
			char_labels.append(row_label)
			if character.is_output_B:
				#Multi-part values, like OpenD6's #D+#: the dice, then the bonus
				var written = _two_parts(row_value)
				if not written.empty():
					char_values_A.append(written[0])
					char_values_B.append(written[1])
					char_values_C.append(NOT_ROLLED)
					return
				#A bare number is a row that has been rolled
				var was_dealt = _two_parts(str(pools.get(row_label, "")))
				if was_dealt.empty():
					char_values_A.append(int(row_value))
					char_values_B.append(0)
					char_values_C.append(NOT_ROLLED)
				else:
					char_values_A.append(was_dealt[0])
					char_values_B.append(was_dealt[1])
					char_values_C.append(int(row_value))
			else:
				char_values_A.append(int(row_value))


#FUNCTION: A two-part value split into its parts
#Params: the value as the system writes one ("3D+0")
#Returns: [the first part, the second part] -- [3, 0] for "3D+0", and 0 for a
#	part left out ("3D") -- or [] when the value is not written in that notation
#Notes: The notation is the character's own, not this screen's: the separator is
#	what the character says its values are written with (output_A_label), the way
#	a percentile sheet's scores have no parts at all.
func _two_parts(row_value: String) -> Array:
	var split_at = row_value.find(character.output_A_label)
	if split_at < 0:
		return []
	return [int(row_value.substr(0, split_at)),
		int(row_value.substr(split_at + 1, row_value.length() - 1))]


#FUNCTION: The pools the character is made of, by row
#Params: None
#Returns: the value each row was dealt, in the system's notation, by row label
#Notes: What a rolled row's dice are: the sheet shows the number they came to and
#	has no column for the pool, so a sheet read without a roll behind it takes the
#	pools from the character it is being read into.
func _pools_on_character() -> Dictionary:
	var pools = {}
	for pc_ab in character.player_abilities:
		var label = _row_label(pc_ab)
		if label != "" && pc_ab.Game_Raw != null && str(pc_ab.Game_Raw) != "":
			pools[label] = str(pc_ab.Game_Raw)
	return pools


#FUNCTION: The ability a row's label names
#Params: the label, upper case
#Returns: the ability, or null when the character does not have it
#Notes: A row is an ability and never a capability, so this asks the one list: a
#	capability is a panel, and a panel's own name is read off the panel rather
#	than looked up here.
func _ability_named(cap_name: String):
	for pc_ab in character.player_abilities:
		if str(pc_ab.name).strip_edges(true,true).to_upper() == cap_name:
			return pc_ab
	return null


#FUNCTION: Read one capability panel
#Params: the panel the player filled in
#Returns: the capability it describes
#Notes: A percentile panel's score is the backend value itself; a system panel's
#	score is written in that system's notation, and the conversion fills the
#	backend in (Game_toDisplay = false keeps it out of the sheet's own output).
func _read_capability(panel):
	var pc_cap = character.Capability_Source.new()
	for cap_item in panel.get_node("MarginContainer/Rows").get_children():
		#The panel's own furniture, which says nothing a capability is: a Label is
		#	a word beside a box, and the head row and the button that shuts the
		#	panel are the panel's rather than the capability's. Read while the panel
		#	is shut as well as while it is open: what a panel holds is read off it
		#	whether or not the author had it on the screen.
		if cap_item.get_class() == "Label" || cap_item.get_name() == "Head" \
				|| cap_item.get_name() == "But_OpenEnd":
			continue
		match cap_item.get_name():
			"CapName":
				pc_cap.name = str(cap_item.text)
			"Score":
				if editor_system == "BCIRPG_PERCENTILE":
					pc_cap.score = int(cap_item.text)
				else:
					pc_cap.Game_Raw = cap_item.text
			"AttackBox":
				pc_cap.attack = cap_item.is_pressed()
			"DefendBox":
				pc_cap.defend = cap_item.is_pressed()
			"Use_Range":
				pc_cap.use_range = int(cap_item.text)
			"Duration":
				pc_cap.duration = int(cap_item.text)
			"Impact_Target":
				pc_cap.impact_target = str(cap_item.text)
			"Impact_Amount":
				pc_cap.impact_amount = int(cap_item.text)
			"Uses_Max":
				pc_cap.uses_max = int(cap_item.text)
			"Uses_Current":
				pc_cap.uses_current = int(cap_item.text)
			"Recharge":
				pc_cap.recharge = cap_item.is_pressed()
			"Reload":
				pc_cap.reload = cap_item.is_pressed()
			"Modifier":
				pc_cap.modifier = int(cap_item.text)
	if editor_system != "BCIRPG_PERCENTILE":
		pc_cap.Game_toDisplay = false
	return pc_cap


func _on_Save_Button_pressed():
	_read_sheet_into_character(_pools_on_character())
	_save_character_document()


#FUNCTION export character csv
#Params: none
#Returns: Nothing; all work done in function
#Notes: This writes the sheet out in the notation it is in, for another table to
#	read. The character's own file is the document Save writes; a name that is
#	free text is made safe for a path here as it is there.
func _on_But_ExportCSV_pressed() -> void:
	_read_sheet_into_character(_pools_on_character())
	_save_data_to_csv()


func _save_data_to_csv() -> void:
	var file_name = ""
	if str(character.name) != "":
		file_name = CharacterDocument.default_id(str(character.name)) + "_data.csv"
	else:
		 file_name = "character_data.csv"

	# if not on the browser, we can save to the user directory
	# if we ARE in the browser, we write a temp file, then prompt the user where to save it
	var file_path = "user://" + file_name
	if OS.has_feature('JavaScript'):
		file_path = EXPORT_TEMP_PATH

	var file = File.new()
	if file.open(file_path, File.WRITE) == OK:
		var header_row = PoolStringArray(["Name","Profession","Quote"])
		var value_row = PoolStringArray([str(character.name), str(character.profession), str(character.quote)])
		for val in character.player_abilities:
			if val.Game_Name != null && val.Game_Name != "NA":
				header_row.append(str(val.Game_Name))
				if val.Game_Raw != null:
					value_row.append(str(val.Game_Raw))
				elif val.Game_Extras != null:
					value_row.append(str(int(val.Game_Value)) + "D+" + str(val.Game_Extras))
				else:
					value_row.append(str(int(val.Game_Value)))
		#store_csv_line quotes any field containing a comma, quote, or newline
		file.store_csv_line(header_row)
		file.store_csv_line(value_row)
		file.close()
		if OS.has_feature('JavaScript'):
			# for browser saving, read the temp file back and download it under the character's file name
			file.open(file_path, File.READ)
			JavaScript.download_buffer(file.get_buffer(file.get_len()), file_name) # may not be necessary to define MIME type
			file.close()
		_say("Sheet exported to " + file_name)
	else:
		_say("Failed to open " + file_path + " for writing.")


#FUNCTION helper rem cap pressed
#Params: the parent node of the remove button being pressed
#Returns: Nothing; all work done in function
#Notes: Connecting to a capability's internal button signal, this function's goal is
#	to remove the capability on the button pressed from the character sheet.
func _on_rem_cap_pressed(cap_par: Node) -> void:
	$ScrollContainer/VBoxContainer.remove_child(cap_par)
	cap_par.queue_free()
	#The controls around it point at each other, and one of them has just gone
	_wire_row_focus()

#FUNCTION helper add cap pressed
#Params: NA, this is currently un-used. Retained to salvage the options button
#Returns: Nothing; all work done in function
#Notes: Adds a new capability at the bottom of the character sheet, saving the parent node
#	so it can be removed regardless of order. It is shown open, where a capability
#	read in from a document is shown shut: a panel the author has just asked for
#	is a panel they have asked to fill in.
func _on_new_cap_pressed(NA: String) -> void:
	var new_cap = Perc_Cap.instance()
	$ScrollContainer/VBoxContainer.add_child(new_cap)
	_wire_capability(new_cap, true)
	#Capabilities are made where the button that makes them is
	if add_cap_button != null:
		$ScrollContainer/VBoxContainer.move_child(new_cap, add_cap_button.get_index())
	#A new panel brings new controls into the sheet, so the focus chain is remade
	_wire_row_focus()


#FUNCTION helper rem item pressed
#Params: the item panel whose Remove button was pressed
#Returns: Nothing; all work done in function
#Notes: The thing the panel holds goes with it, so a character who carries three
#	things carries two once one of them is removed - and they are read off the
#	panels at Save, so what is removed here is not written.
func _on_rem_item_pressed(item_par: Node) -> void:
	$ScrollContainer/VBoxContainer.remove_child(item_par)
	item_par.queue_free()
	#The controls around it point at each other, and one of them has just gone
	_wire_row_focus()


#FUNCTION helper add item pressed
#Params: NA, as the button that makes a capability (see _on_new_cap_pressed)
#Returns: Nothing; all work done in function
#Notes: A new thing is a blank one: no name, no aspect and no use, because a
#	thing the author has to fill in is a thing they get to say. It is read by
#	the name it is given once it has one, which is why the row saying its id
#	waits for the name to be typed (ItemPanel.definition_id).
func _on_new_item_pressed(NA: String) -> void:
	#Shown open, where a thing read in from a document is shown shut: a panel the
	#	author has just asked for is a panel they have asked to fill in
	_add_item_panel({"id": "", "definition_id": "", "snapshot": {}}, true)
	#Items are made where the button that makes them is
	if add_item_button != null:
		$ScrollContainer/VBoxContainer.move_child(_item_panels().back(),
			add_item_button.get_index())
	#A new panel brings new controls into the sheet, so the focus chain is remade
	_wire_row_focus()


func _add_capability_button() -> void:
	#Add a button to add new capabilities at the bottom:
	var add_cap_but = Cap_New_Button.instance()
	#The words, not the text: this row is an Option, and an Option draws its words
	#	on the Label inside it and leaves the button's own text empty
	#	(UserInterface/Option.gd) - so a button whose text is set instead draws
	#	those words over the scene's own "Option # " and the row reads as two
	#	labels on one another.
	add_cap_but.set_words("Add New Capability")
	add_cap_but.destinationLabel = "NA"
	$ScrollContainer/VBoxContainer.add_child(add_cap_but)
	add_cap_but.connect("option_pressed", self, "_on_new_cap_pressed")
	add_cap_button = add_cap_but


#FUNCTION: Head the section of the sheet that holds what the character carries
#Params: None
#Returns: Nothing; a line of words, and nothing else: it is no row of the sheet
#	and no thing, so reading the screen passes over it
#Notes: What a character starts a game carrying is a thing a player asked for and
#	the sheet does not say: a name and a score are who the character is, and a
#	sword is what they have.
func _add_items_heading() -> void:
	var heading = Label.new()
	heading.name = "ItemsLabel"
	heading.text = "Items - what this character starts a game carrying"
	$ScrollContainer/VBoxContainer.add_child(heading)


#FUNCTION: Add the button that makes a new thing
#Params: None
#Returns: Nothing; all work done in function
#Notes: Built the way the button that adds a capability is (see _add_capability_button
#	for why these rows are Options and why the words are set rather than typed).
func _add_item_button() -> void:
	var add_item_but = Item_New_Button.instance()
	add_item_but.set_words("Add New Item")
	add_item_but.destinationLabel = "NA"
	$ScrollContainer/VBoxContainer.add_child(add_item_but)
	add_item_but.connect("option_pressed", self, "_on_new_item_pressed")
	add_item_button = add_item_but


#FUNCTION: Add one item panel, filled in
#Params: the record the character carries it as
#Returns: Nothing; all work done in function
#Notes: The same panel "Add New Item" makes, so what a character opened from a
#	document carries comes back the way it went in.
func _add_item_panel(record: Dictionary, open: bool = false) -> void:
	var panel = Perc_Item.instance()
	$ScrollContainer/VBoxContainer.add_child(panel)
	panel.set_entry(record)
	panel.connect("rows_changed", self, "_wire_row_focus")
	_wire_item(panel, open)


#FUNCTION: Connect a thing's Remove button to this screen
#Params: the item panel, and whether it is shown open
#Returns: Nothing; all work done in function
#Notes: The capability panel's own wiring, one panel over (_wire_capability): the
#	button hands back the panel it belongs to, so the screen is told which thing
#	to take off rather than having to find it. The panel's own head is wired the
#	same way again (_wire_panel), so both panels are opened and closed alike.
func _wire_item(panel, open: bool = false) -> void:
	var remove_button = panel.get_node("MarginContainer/Rows/Head/But_RemItem")
	remove_button.item_setting = panel
	remove_button.connect("rem_item_pressed", self, "_on_rem_item_pressed")
	_wire_panel(panel, open)


#FUNCTION: Read what the character carries off the panels
#Params: None
#Returns: Nothing; the character's inventory becomes what the panels show
#Notes: An instance's id is unique where a definition's need not be, and two
#	things of one kind are read by one id - so an id already taken is moved on a
#	number (a_sword, a_sword_2), which is the same rule the game's own ids came
#	from. The definition is the thing itself here (ItemPanel.read_entry): a
#	character's own item is a definition and no module's.
func _read_items_into_character() -> void:
	character.inventory = []
	var taken = {}
	for panel in _item_panels():
		var record = panel.read_entry()
		var id = _free_id(str(record.get("id", "")), taken)
		taken[id] = true
		record["id"] = id
		character.inventory.append(record)


#FUNCTION: Every panel holding a thing the character carries
#Params: None
#Returns: the panels, in the order they are shown
#Notes: An item panel is asked for by what it is - it reads a record back - and
#	not by what it is made of: the capability panel beside it is a PanelContainer
#	too, and the one that holds a thing is the one that answers for it.
func _item_panels() -> Array:
	var panels = []
	for child in $ScrollContainer/VBoxContainer.get_children():
		if child.has_method("read_entry"):
			panels.append(child)
	return panels


#FUNCTION: An id nothing on this screen has taken
#Params: the id asked for, and {id: true} for the ones already taken
#Returns: the id, or that id with a number after it
func _free_id(base: String, taken: Dictionary) -> String:
	var root = base if base != "" else "item"
	var id = root
	var count = 2
	while taken.has(id):
		id = root + "_" + str(count)
		count = count + 1
	return id


#FUNCTION: Give the screen's controls one focus order
#Params: None
#Returns: Nothing; Tab walks the buttons down the left, then the sheet's own
#	controls, then back to the first button
#Notes: Every control on this screen that takes focus, in a closed cycle: the
#	button that rolls a character, the file buttons under it, then every row and
#	every capability panel of the sheet, then round to the roll again. This screen
#	is played with two keys (Tab and Enter), so nothing in it may be reachable
#	only by mouse, and a player who rolls a character they do not like is one
#	press from rolling another. It is wired as a chain by hand rather than left
#	to control order, so the order is the same for a blank sheet and an opened
#	document alike. Re-run whenever rows are added or removed, so
#	no control is left pointing at one that is gone.
func _wire_row_focus() -> void:
	var cycle = _action_controls()
	cycle.append_array(_focusables_in($ScrollContainer/VBoxContainer))
	var last = cycle.size() - 1
	for i in range(cycle.size()):
		cycle[i].focus_next = cycle[0 if i == last else i + 1].get_path()
		cycle[i].focus_previous = cycle[last if i == 0 else i - 1].get_path()


#FUNCTION: The buttons down the left, in the order they are shown
#Params: None
#Returns: the controls
#Notes: The sheet's own controls are wired between them: the file buttons are the
#	way in and out of a character, and the sheet is what is being edited.
func _action_controls() -> Array:
	return [$Actions/But_RollCharacter, $Actions/But_OpenFile, $Actions/Save_Button,
		$Actions/But_ExportCSV, $Actions/But_Cancel]


#The chrome around the sheet is drawn in the theme the screen is shown in, so none
#	of it is a number written here: the bars take the theme's own surface and the
#	height of one line of its own font, and the column takes the width of the words
#	in it. Each of them was a number measured once, against one theme at one text
#	size, which is not what a screen shown in three themes at seven sizes can be.

#The air above and below the one line a bar holds: what the bars were drawn with at
#	the size the game ships its text at, so a bar looks the same there and grows
#	with the player's text size rather than cutting its own title off.
const BAR_AIR = 5.0

#How far a bar's surface is raised from the ground the sheet is drawn on, toward
#	the colour the theme writes its text in.
const BAR_LIFT = 0.08

#What separates the chrome from the sheet, and the narrowest the action column is
#	allowed to be whatever its own words measure.
const CHROME_GAP = 8.0
const ACTION_COLUMN_MIN = 240.0


#FUNCTION: Fit the screen's chrome to the theme it is being shown in
#Params: None
#Returns: Nothing; the two bars and the action column are fitted
#Notes: A text size is not a setting a screen is told about: it is a font put into
#	the theme the screen draws in, so the player changing it arrives here as a
#	theme change (GlobalSaveInstance.load_fontSize), the way it does on the game
#	screen. Godot raises it oftener than the player changes anything: the editor's
#	own test hears it some 36 times per editor, measured with the stylebox write
#	below switched off, so it is not the fit hearing itself. Fitting often costs
#	nothing (the write is guarded, the margins are the same numbers), and the
#	guard is only so that a change arriving before the nodes exist cannot fault it.
func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and has_node("TitleBand"):
		_fit_the_chrome()


func _fit_the_chrome() -> void:
	_fit_the_bars()
	_fit_the_action_column()


#FUNCTION: Set the two bars off from the sheet, in the theme's own colours
#Params: None
#Returns: Nothing; the title bar and the status bar are drawn in one surface, and
#	the title and the status line are one line of the theme's font inside it
#Notes: A bar is the ground the sheet is drawn on, raised a step: the theme's own
#	panel, its colour moved toward the colour that theme writes its text in, and
#	whatever shape the theme gave a panel kept (its border, its corners). A colour
#	written here would be a bar only in the themes it happened to suit - the bars
#	were a white wash once, which is no bar at all over the Light theme's white
#	ground, and less a step over the Dark theme's black one than over Lantern's
#	dark blue.
#	Both bars take the one surface, so what a bar looks like is answered once. The
#	height is one line of the theme's font and the air above and below it: a bar
#	holds a single line and has to hold all of it, which a fixed 56px did not at
#	the largest text size the player can choose (see the open questions in
#	Documentation/CharacterSchema.md).
func _fit_the_bars() -> void:
	var drawing = _bar_style()
	if drawing != null:
		for name in ["TitleBand", "StatusBand"]:
			var bar = get_node(name)
			#Written once: a stylebox a control draws with is heard as a theme
			#	change of its own, so a pass that wrote it again every time would
			#	never finish.
			if bar.get_stylebox("panel") != drawing:
				bar.add_stylebox_override("panel", drawing)
	#The bar's rect is the box its text is drawn in, so the bars and the boxes on
	#	them are given the one height, and the header, the sheet and the status line
	#	are placed off the bars rather than off numbers of their own.
	var line = max($Title.get_minimum_size().y, $Status.get_minimum_size().y)
	var bar_height = line + BAR_AIR
	var top = bar_height + CHROME_GAP
	$TitleBand.margin_bottom = bar_height
	$Title.margin_bottom = bar_height
	$StatusBand.margin_top = -bar_height
	$Status.margin_top = -bar_height
	$Header.margin_top = top
	$ScrollContainer.margin_top = top + $Header.get_combined_minimum_size().y + CHROME_GAP
	$ScrollContainer.margin_bottom = -top


#FUNCTION: The surface both bars are drawn in
#Params: None
#Returns: the theme's own panel, raised, or null when the theme draws no panel to
#	raise (a bar is then left as the ground, rather than drawn in a colour of this
#	screen's own)
func _bar_style():
	var ground = get_stylebox("panel", "Panel")
	if not (ground is StyleBoxFlat):
		return null
	var bar = ground.duplicate()
	#Godot 4 calls this Color.lerp.
	bar.bg_color = ground.bg_color.linear_interpolate(
		get_color("font_color", "Label"), BAR_LIFT)
	return bar


#FUNCTION: Make the action column as wide as the words in it
#Params: None
#Returns: Nothing; the buttons down the left are given a column that holds them, and
#	the header, the sheet and the status line begin where it ends
#Notes: The column was a width measured once, against one theme's font at one text
#	size, and a button whose words are wider than the column it is in is cut off
#	silently - the longest of them ("Roll Character") needs 230px of the 240 it has
#	at the size the game ships with, and half again as much at the largest size the
#	player can choose. A button answers with the width of its arrow while clip_text
#	is on and with the width of its own text while it is off, so its words are
#	measured with it off; it stays on, so a column is never pulled wider than this
#	by a word the scene is not laid out for.
func _fit_the_action_column() -> void:
	var widest = ACTION_COLUMN_MIN
	for button in _action_controls():
		button.clip_text = false
		widest = max(widest, button.get_combined_minimum_size().x)
		button.clip_text = true
	$Actions.rect_min_size.x = widest
	$Actions.margin_right = $Actions.margin_left + widest
	var sheet_starts = $Actions.margin_left + widest + CHROME_GAP * 2.0
	for node in [$Header, $Status, $ScrollContainer]:
		node.margin_left = sheet_starts


#FUNCTION: The focusable controls under a node
#Params: the node
#Returns: the controls beneath it that can take focus, depth first, in the order
#	they are shown
#Notes: What cannot be seen cannot be reached: a control that is put away is not
#	on the screen to be walked to, and neither is anything under it. This is what
#	makes a shut panel one press of Tab - the fields it holds still take focus,
#	they are simply not part of the order while the panel is shut - so the chain
#	must be remade whenever a panel is opened or shut (_on_open_pressed).
func _focusables_in(node: Node) -> Array:
	var found = []
	for child in node.get_children():
		if child is Control && not child.visible:
			continue
		if child is Control && child.focus_mode != Control.FOCUS_NONE:
			found.append(child)
		found.append_array(_focusables_in(child))
	return found


#FUNCTION: Tell the player what happened
#Params: the message
#Returns: Nothing; the screen says what it did beside the buttons rather than in
#	a popup over the sheet, so a save can be repeated without dismissing one. The
#	line is the screen's alone: what the screen says is read off the screen.
func _say(message: String) -> void:
	$Status.text = message
