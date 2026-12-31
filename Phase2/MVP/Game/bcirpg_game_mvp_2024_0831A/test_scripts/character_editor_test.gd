#CHARACTER EDITOR TEST:
#	Headless test for the game's character screen, driven the way a player drives
#	it: it opens a character document, saves it, opens the document back and reads
#	the sheet again. What it checks is that the editor and the
#	document agree — the schema (Documentation/CharacterSchema.md) is written by
#	one and read by the other, so a value typed into a row has to come back under
#	the same label — and that the screen edits a character of its own rather than
#	the one a game is playing.
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/character_editor_test.tscn
#	Exits non-zero on failure.

extends Node

const CharacterDocument = preload("res://gamePlay/CharacterDocument.gd")
const Editor_Scene = preload("res://Screens/CharacterEditor.tscn")
const Game_Layer := preload("res://globalScripts/GSP_Lookups.gd")

#The six attributes OpenD6's pool is dealt across, in the order the sheet shows.
const OD6_ABILITIES = ["AGILITY", "COORDINATION", "PHYSIQUE", "CHARISMA",
	"INTELLECT", "ACUMEN"]
const PLAYER_SETTING = "OPEND6"
const PERCENTILE = "BCIRPG_PERCENTILE"
const SHEET_DIR = "user://characters"
#Where this screen is opened from, and where it goes when nothing opened it.
const PICKER_PATH = "res://Screens/CharacterPicker.tscn"
const MENU_SCENE = "res://Screens/MenuScreen.tscn"
#The theme whose ground is the colour a white wash was, which is the one the bars
#	used to disappear into.
const LIGHT_THEME = "res://assets/Themes/Light Theme/ui_controlNode_light_theme.tres"

var failures = 0
var editor = null
var pc = null
var settings = null
var GSP = null


func _ready() -> void:
	yield(get_tree(), "idle_frame")
	yield(_run(), "completed")
	get_tree().quit(failures)


func _run() -> void:
	print("--- character editor test ---")
	pc = get_node("/root/PlayerCharacter").pc
	settings = get_node("/root/GlobalSaveInstance").settingsInstance
	GSP = Game_Layer.new()
	_empty_dir(SHEET_DIR)
	_check(settings.game_selection == PLAYER_SETTING,
		"the player's setting is the OpenD6 default this test assumes")

	editor = Editor_Scene.instance()
	add_child(editor)
	_check(editor.get_node("Header/SystemRow/SystemOption").get_item_count() == 3,
		"the picker lists the library's three systems")
	_check(_picker_system() == PLAYER_SETTING,
		"a character with no system of its own is edited in the player's setting")
	_check(_picker_row() == PLAYER_SETTING + "  —  OpenD6 System",
		"and the row it rests on says the id and the English name the library gives it")
	#What a screen shows about a system: the id is the notation a document stores
	#	and what the picker answers with, the name is what a player reads.
	_check(GSP.get_game_name(PERCENTILE) == "BCI Native System"
			and GSP.get_game_label(PERCENTILE) == PERCENTILE + "  —  BCI Native System",
		"a system the library names is shown with its name")
	_check(GSP.get_game_name("GURPS") == "" and GSP.get_game_shown("GURPS") == "GURPS"
			and GSP.get_game_label("GURPS") == "GURPS",
		"and one the library has no name for shows as its id, the notation it is written in")
	_check(_labels() == ["NAME", "PROFESSION", "QUOTE", "AGILITY", "COORDINATION",
		"PHYSIQUE", "CHARISMA", "INTELLECT", "ACUMEN"],
		"a blank OpenD6 sheet is the identity rows and the system's six abilities")

	#What a row says about itself comes from the library: the word an ability has
	#	in the BCI system, the format a value is written in, and the rule that
	#	generates one. The rule is the system's, so it is answered for the system
	#	rather than for each ability, and an id the library does not name has none.
	_check(GSP.get_ability_name(PERCENTILE, "ST") == "Strength" and
		GSP.get_ability_format(PERCENTILE) == "0-99" and
		GSP.get_ability_roll(PERCENTILE, "ST") == "D10,D10" and
		GSP.get_ability_roll(PERCENTILE, "HEALTH") == "" and
		GSP.get_ability_roll("GURPS", "ST") == "" and
		GSP.get_ability_format("GURPS") == "",
		"the library is where an ability's word, format and generation rule live")
	_check(GSP.get_ability_label("BFRPG", "STR") == "STR (Strength)  —  1-20" and
		GSP.get_ability_label("BFRPG", "LUCK") == "LUCK",
		"a row's words come from it too, and a row it does not name is its own id")
	#A row of a sheet that opens is a row of a character, not of a form: it says
	#	what the ability is, and the dice the roll dealt to it, in place of the
	#	format (#D+#) a value that has still to be entered is written in.
	_check(_says_for("AGILITY").begins_with("AGILITY (Agility)  —  ") and
		_notation_for("AGILITY").ends_with("D+0") and
		int(_notation_for("AGILITY").get_slice("D", 0)) >= 1,
		"a row says what the ability is, and the dice the roll dealt to it")
	#A system generates its values one of two ways. OpenD6 takes the other one: no
	#	rule runs down its rows, because the dice are the whole character's --
	#	eighteen of them, dealt across the six attributes.
	var od6_pool = GSP.get_attribute_pool(PLAYER_SETTING)
	_check(GSP.get_ability_roll(PLAYER_SETTING, "AGILITY") == "" and
		int(od6_pool.get("dice", 0)) == 18 and int(od6_pool.get("floor", -1)) == 1 and
		int(od6_pool.get("ceiling", -1)) == 5 and int(od6_pool.get("die", 0)) == 6,
		"OpenD6 states no rule for a row: the library fixes a pool of eighteen d6 for it, 1D to 5D")
	_check(GSP.get_attribute_pool("BFRPG").empty() and GSP.get_attribute_pool("GURPS").empty(),
		"and a system that rolls each row itself, or is not in the library at all, fixes no pool")
	_check(_roll_buttons() == [],
		"and no row of a sheet carries a button of its own: one button rolls the character")

	#One press fills a whole character in. This is the screen a player with BCI
	#	equipment uses, where typing is the worst part of it, so what a roll makes
	#	is what the system keeps: its own name parts, its own professions, and its
	#	own dice dealt across the sheet. What is checked of the deal is the property
	#	the pool promises rather than one particular spread, since dice cannot be
	#	seeded from outside the roller.
	_roll_character()
	_check(_status() == "Rolled a name, a profession, 18 dice spent.",
		"a roll says what the pool spent, not how many rows it filled in")
	_check(_value_for("PROFESSION") in GSP.get_professions(PLAYER_SETTING),
		"the profession it rolls is one of the system's own")
	_check(_name_made_of(_value_for("NAME"), GSP.get_name_parts(PLAYER_SETTING)),
		"and the name it rolls is assembled from the system's own parts")
	var dealt = _pool_per_row(OD6_ABILITIES)
	_check(dealt.size() == 6 and _dice_sum(dealt) == 18,
		"with all eighteen dice of the pool landing on the six attributes")
	_check(_every_within(dealt, 1, 5),
		"and nothing below the 1D an attribute starts at or above the 5D a human is capped at")
	#What the sheet shows of a rolled row is the number its dice came to rather than
	#	the dice: the dice are how the character was made, and a number is what every
	#	other sheet in this game shows. So a row dealt 3D reads 3 to 18, and never
	#	the notation it would be typed in.
	var totals = _totals_per_row(OD6_ABILITIES)
	_check(totals.size() == 6 and _within_its_dice(dealt, totals),
		"and each attribute reads the number its own dice came to, not the dice themselves")
	#What the row says beside that number is the dice it was dealt: a row that
	#	carries a value in the system's notation states the value where the format
	#	was, so the label and the box together are the character (3D, and the number
	#	those three dice came to) rather than a form with a number typed into it.
	var said = []
	var pools = []
	for i in range(OD6_ABILITIES.size()):
		said.append(_notation_for(OD6_ABILITIES[i]))
		pools.append(str(dealt[i]) + "D+0")
	_check(said == pools,
		"and each row says its own dice in place of the #D+# it would be typed in")
	#What was dealt reaches the numbers the game plays with: the conversion reads
	#	the pool rather than the number the sheet shows, so a dealt 3D is 50 on the
	#	backend scale the percentile system keeps, which is how any #D+# value is
	#	read. Nothing at play cares what dice a value came from: the character keeps
	#	its backend values as integers, and the dice are how they were arrived at.
	_check(dealt.size() == 6 and
		_value_score(CharacterDocument.document(editor.character), "AG") == (dealt[0] - 1) * 25,
		"and a dealt pool converts to the same backend value the hand-typed notation would")

	#A sheet the pool does not fit: eighteen dice across three abilities caps at
	#	fifteen, so nothing is dealt rather than the pool being clamped, and the
	#	screen says so instead of leaving the rows blank and unexplained.
	var short_path = SHEET_DIR + "/shorty.json"
	_write_text(short_path, _short_sheet_document())
	editor._on_FileDialog_file_selected(short_path)
	_roll_character()
	_check(_status() == "No dice dealt: the pool of 18 does not fit.",
		"a pool the sheet cannot take is refused, and the screen says which pool")
	_check(_dice_per_row(["AGILITY", "COORDINATION", "PHYSIQUE"]) == [1, 2, 1],
		"and nothing is dealt: what the sheet already held is what it holds")

	#A character comes in as a document and no other way, so a sheet another table
	#	wrote is a document too: its capabilities are the rows to read in, in its
	#	order, and a capability this system does not name -- a table's own, like this
	#	one's COMEDY -- is no value of the system's and comes in as it was written.
	var written_path = SHEET_DIR + "/falstaff.json"
	_write_text(written_path, _written_sheet_document())
	editor._on_FileDialog_file_selected(written_path)
	_check(_labels() == ["NAME", "PROFESSION", "QUOTE", "COMEDY", "AGILITY",
		"COORDINATION", "PHYSIQUE", "CHARISMA", "INTELLECT", "ACUMEN"],
		"opening a document shows a row for every capability it names, in its order")
	_check(_value_for("AGILITY") == "2D+1" and _value_for("ACUMEN") == "4D+0",
		"with the values the document gives")
	_check(_says_for("COMEDY") == "COMEDY" and _says_for("NAME") == "NAME",
		"a capability that is not this system's is its own id, with nothing to roll")
	_check(_says_for("AGILITY") == "AGILITY (Agility)  —  2D+1",
		"while one the picker's system names says its word and the value it carries")

	editor._on_Save_Button_pressed()
	var path = SHEET_DIR + "/falstaff.json"
	_check(File.new().file_exists(path), "Save writes the character's document")
	var read = CharacterDocument.load_path(path)
	_check(read.ok, "and the document it wrote validates")
	_check(read.doc.get("name") == "Falstaff" and read.doc.get("profession") == "Fool",
		"the document says who the character is")
	_check(read.doc.get("id") == "falstaff",
		"keeping the id the document came with, so a save replaces its own file")
	_check(read.doc.get("system") == PLAYER_SETTING,
		"and the system the sheet was edited in")
	_check(_has_value(read.doc, "COMEDY") and _has_value(read.doc, "AGILITY"),
		"the sheet's own rows are abilities, a foreign one among them")
	_check(_value_score(read.doc, "AG") == 35 and _value_score(read.doc, "APP") == 75,
		"with the backend values the conversion derives (AGILITY 2D+1, CHARISMA 4D+0)")
	_check(_displayed_values(read.doc) == ["COMEDY", "AGILITY", "COORDINATION", "PHYSIQUE",
		"CHARISMA", "INTELLECT", "ACUMEN"],
		"and the converted backend values are marked as not the sheet the player sees")

	#A document opened is a character to edit: its sheet, its system, its rows.
	var first_save = _values_summary(read.doc)
	editor._on_FileDialog_file_selected(path)
	_check(_picker_system() == PLAYER_SETTING,
		"opening a document points the picker at the system it was written in")
	_check(_labels() == ["NAME", "PROFESSION", "QUOTE", "COMEDY", "AGILITY",
		"COORDINATION", "PHYSIQUE", "CHARISMA", "INTELLECT", "ACUMEN"],
		"and the sheet comes back as the rows it was saved from")
	_check(_value_for("PHYSIQUE") == "2D+2" and _value_for("NAME") == "Falstaff",
		"with the values it was saved with")
	_check(_notation_for("AGILITY") == "2D+1" and _notation_for("PHYSIQUE") == "2D+2",
		"and a row that carries dice says them where the format to type in was")
	editor._on_Save_Button_pressed()
	_check(_values_summary(CharacterDocument.load_path(path).doc) == first_save,
		"saving a character that was just opened writes the same document")

	#A character that was rolled is kept as it was rolled: the sheet shows the
	#	numbers the dice came to, and the dice themselves are the character's own
	#	record of how it was made. So a roll survives a save and an open -- the
	#	numbers come back as they were, the dice behind them stay the same, and the
	#	values the game plays with convert from those dice and not from the numbers.
	yield(_new_character(), "completed")
	var rolled_dealt = _pool_per_row(OD6_ABILITIES)
	var rolled_totals = _totals_per_row(OD6_ABILITIES)
	_check(rolled_dealt.size() == 6 and rolled_totals.size() == 6,
		"a character opened as a new form arrives rolled, with six attributes dealt and rolled")
	var rolled_path = SHEET_DIR + "/" + \
		CharacterDocument.default_id(str(editor.character.name)) + ".json"
	editor._on_Save_Button_pressed()
	_check(File.new().file_exists(rolled_path),
		"and a rolled character is a character Save writes like any other")
	var rolled_doc = CharacterDocument.load_path(rolled_path)
	_check(rolled_doc.ok, "with a document that validates")
	_check(_value_pool(rolled_doc.doc, "AGILITY") == rolled_dealt[0] and
		_value_rolled(rolled_doc.doc, "AGILITY") == rolled_totals[0],
		"which carries both the dice the attribute was dealt and the number they came to")
	editor._on_FileDialog_file_selected(rolled_path)
	_check(_totals_per_row(OD6_ABILITIES) == rolled_totals,
		"opening it shows the numbers the dice came to, not the dice")
	_check(_pool_per_row(OD6_ABILITIES) == rolled_dealt,
		"and the dice it was made of come back with it")
	var said_back = []
	var pools_back = []
	for i in range(OD6_ABILITIES.size()):
		said_back.append(_notation_for(OD6_ABILITIES[i]))
		pools_back.append(str(rolled_dealt[i]) + "D+0")
	_check(said_back == pools_back,
		"and each row says those same dice beside the number, as it did when it was rolled")
	_check(_value_score(CharacterDocument.document(editor.character), "AG") ==
		(rolled_dealt[0] - 1) * 25,
		"so the values the game plays with are the same integers they were before the round trip")

	#A percentile sheet keeps its numbers under their own labels.
	yield(_new_character(), "completed")
	_select_system(PERCENTILE)
	_check(_status() == "Sheet rebuilt for " + PERCENTILE + "  —  BCI Native System.",
		"switching system says it by id and name, the way the picker offers it")
	_check(_labels() == ["NAME", "PROFESSION", "QUOTE", "AG", "APP", "CO", "QU", "MD",
		"ST", "CH", "EM", "IN", "ME", "MX", "PR", "RE", "SD"],
		"a blank percentile sheet is the identity rows and the backend abilities")
	_check(_says_for("ST") == "ST (Strength)  —  0-99",
		"a percentile row says the ability's word and the 0-99 its numbers are in")
	#The rule is the system's: any of the fourteen rolls the same way. Dice cannot
	#	be seeded from outside the roller, so what is checked is the range the
	#	library's rule promises, and that the name and the profession came out of
	#	the lists the system keeps.
	_roll_character()
	_check(_values_between(["AG", "APP", "CO", "QU", "MD", "ST", "CH", "EM", "IN", "ME",
		"MX", "PR", "RE", "SD"], 0, 99),
		"rolling a percentile character fills all fourteen abilities with 0 to 99")
	_check(_status() == "Rolled a name, a profession, 14 values.",
		"and the screen says how much of the character it filled in")
	_check(_value_for("PROFESSION") in GSP.get_professions(PERCENTILE) and
		_name_made_of(_value_for("NAME"), GSP.get_name_parts(PERCENTILE)),
		"with a profession and a name of this system's own")
	#The sheet is built again from what was rolled rather than patched row by row,
	#	so a value the system derives follows the value it is derived from.
	_check(_value_for("HEALTH") == _value_for("CO") and _value_for("CO") != "",
		"and Health, which a percentile sheet derives rather than enters, follows the rolled CO")
	yield(get_tree(), "idle_frame")
	_check(editor.get_node("Actions/But_RollCharacter").has_focus(),
		"with the keyboard back on the button, so a roll that did not please is one press away")
	_check(_tab_walks_the_screen(),
		"and Tab walks the buttons down the left and the sheet's own controls, and comes back round")
	_set_value("NAME", "Tester")
	_set_value("PROFESSION", "Prover")
	_set_value("QUOTE", "It works.")
	var expected = {}
	#The backend abilities, in the order a blank percentile sheet shows them.
	var scores = ["AG", "APP", "CO", "QU", "MD", "ST", "CH", "EM", "IN", "ME",
		"MX", "PR", "RE", "SD"]
	for i in range(scores.size()):
		_set_value(scores[i], str((i + 1) * 10))
		expected[scores[i]] = str((i + 1) * 10)
	#A capability is a panel rather than a row, and keeps its own fields.
	editor._on_new_cap_pressed("NA")
	var panel = _panel_named("")
	var rows = "MarginContainer/Rows/"
	panel.get_node(rows + "CapName").text = "Fireball"
	panel.get_node(rows + "Score").text = "55"
	panel.get_node(rows + "AttackBox").pressed = true
	panel.get_node(rows + "Use_Range").text = "3"
	panel.get_node(rows + "Duration").text = "2"
	panel.get_node(rows + "Impact_Target").text = "one target"
	panel.get_node(rows + "Impact_Amount").text = "4"
	panel.get_node(rows + "Uses_Max").text = "3"
	panel.get_node(rows + "Uses_Current").text = "1"
	panel.get_node(rows + "Recharge").pressed = true
	panel.get_node(rows + "Modifier").text = "1"
	editor._on_Save_Button_pressed()

	var percentile_path = SHEET_DIR + "/tester.json"
	var perc = CharacterDocument.load_path(percentile_path)
	_check(perc.ok and perc.doc.get("system") == PERCENTILE,
		"a percentile character is saved as a percentile document")
	#Pairs rather than a Dictionary: equality of Dictionaries is by reference.
	_check(_sorted_pairs(_label_values(perc.doc, expected.keys())) ==
		_sorted_pairs(expected),
		"every percentile score is under the label it was typed under")
	_check(_value_score(perc.doc, "HEALTH") == 30,
		"with Health derived from CO, which the sheet does not have a row for")

	yield(_new_character(), "completed")
	editor._on_FileDialog_file_selected(percentile_path)
	_check(_picker_system() == PERCENTILE, "reopening it points the picker at percentile")
	_check(_value_for("SD") == "140" and _value_for("AG") == "10",
		"and the scores come back under their own labels")
	_check(_value_for("HEALTH") == "30", "with the derived value the document carries")
	_check(GSP.get_ability_roll(PERCENTILE, "HEALTH") == "" and
		GSP.get_ability_roll(PERCENTILE, "SD") == "D10,D10" and
		_says_for("HEALTH") == "HEALTH",
		"a value the sheet derives is no ability of the system's, so no rule generates it")
	panel = _panel_named("FIREBALL")
	_check(panel != null, "the capability comes back as a panel, not as a row")
	if panel != null:
		_check(panel.get_node(rows + "Score").text == "55" and
			panel.get_node(rows + "Uses_Max").text == "3" and
			panel.get_node(rows + "Uses_Current").text == "1" and
			panel.get_node(rows + "Modifier").text == "1" and
			panel.get_node(rows + "AttackBox").pressed and
			panel.get_node(rows + "Recharge").pressed and
			not panel.get_node(rows + "Reload").pressed,
			"with its score, uses, attack and recharge")
		_check(panel.get_node(rows + "Use_Range").text == "3" and
			panel.get_node(rows + "Duration").text == "2" and
			panel.get_node(rows + "Impact_Amount").text == "4" and
			panel.get_node(rows + "Impact_Target").text == "one target",
			"and its range, duration and impact")
	#Rolling a character that was opened rolls the whole sheet again, and what the
	#	character carries is the character's: the sheet is rebuilt, so a capability
	#	has to come back as the panel it went in as.
	_roll_character()
	_check(_panel_named("FIREBALL") != null and _value_for("SD") != "140",
		"rolling an opened character rolls its sheet again and keeps its capabilities")
	#The row that adds a capability is an Option, and an Option draws its words on
	#	the Label inside it and leaves the button's own text empty
	#	(UserInterface/Option.gd): written on the button instead, the words and the
	#	scene's own "Option # " are drawn on one another.
	var add_cap = editor.add_cap_button
	_check(add_cap != null and add_cap.words() == "Add New Capability" and
			add_cap.text == "",
		"the row that adds a capability says its words on its own label, not on the button")

	#A document somebody else wrote: the sheet it describes is a row per
	#ability, and only a capability that carries a use's fields is a panel.
	var foreign_path = SHEET_DIR + "/foreign.json"
	_write_text(foreign_path, _foreign_document())
	yield(_new_character(), "completed")
	editor._on_FileDialog_file_selected(foreign_path)
	_check(_picker_system() == "BFRPG", "a document's own system is the one it is edited in")
	_check(_labels() == ["NAME", "PROFESSION", "QUOTE", "STR", "DEX", "CON", "INT",
			"WIS", "CHR", "LUCK"],
		"with a row for every ability the document names")
	_check(_value_for("DEX") == "12", "holding the score the document gives")
	panel = _panel_named("GREAT SWORD")
	_check(_value_for("STR") == "15" and panel != null,
		"a capability with a modifier is a row, while one with a use's fields is a panel")
	if panel != null:
		_check(panel.get_node(rows + "Uses_Max").text == "2" and
			panel.get_node(rows + "Impact_Amount").text == "8",
			"and the panel comes up with the use the document describes")
	#What a roll does with a row is the library's answer, not the sheet's: a BFRPG
	#	character's six abilities come off three d6, and a capability the system
	#	does not name -- a table's own, like this one's LUCK -- is no value of the
	#	system's and is left as it was.
	_check(GSP.get_ability_roll("BFRPG", "STR") == "D6,D6,D6" and
		GSP.get_ability_roll("BFRPG", "LUCK") == "",
		"a BFRPG character's abilities roll the system's three d6; a foreign one does not")
	#What the character carries is the character's, not the sheet's: it comes in
	#	with the document and goes out with the next save of it.
	editor._on_Save_Button_pressed()
	var kept = CharacterDocument.load_path(SHEET_DIR + "/foreigner.json")
	var inventory = kept.doc.get("inventory")
	_check(kept.ok and typeof(inventory) == TYPE_ARRAY and inventory.size() == 1 and
		inventory[0].get("id") == "ring_1" and
		int(inventory[0].get("charges_current")) == 2,
		"the character's inventory comes with the character it was opened from")
	#The set the saved document names is the set the conversion wrote, so a
	#	character of another system is held to what it carries rather than to the
	#	engine's whole fourteen (playerCharacterTemplate.source_backend_abilities,
	#	CharacterDocument._validate_completeness).
	var named = kept.doc.get("source_backend_abilities")
	_check(_not_named_but_carried(kept.doc),
		"the document names a set every name of which it carries")
	_check(typeof(named) == TYPE_ARRAY and named.has("AG") and named.has("SD"),
		"and it names the values a whole BFRPG sheet converts into")

	#A sheet that states only part of its system's attributes: what it is converted
	#	into is the part of the engine's set those attributes come to, and the
	#	document says so rather than naming fourteen values no one wrote. This is
	#	the whole point of the conversion naming its own set: the completeness rule
	#	asks a document for what it says it has, so a document that says what it
	#	has is a document that can be saved.
	_write_text(SHEET_DIR + "/partial.json", _partial_document())
	yield(_new_character(), "completed")
	editor._on_FileDialog_file_selected(SHEET_DIR + "/partial.json")
	_check(_labels() == ["NAME", "PROFESSION", "QUOTE", "STR", "DEX"],
		"a document stating two of BFRPG's six is edited as the two it states")
	editor._on_Save_Button_pressed()
	var part = CharacterDocument.load_path(SHEET_DIR + "/partialer.json")
	_check(part.ok, "and it saves, where naming the whole fourteen would refuse it")
	var part_named = part.doc.get("source_backend_abilities")
	_check(_not_named_but_carried(part.doc), "naming a set every name of which it carries")
	_check(typeof(part_named) == TYPE_ARRAY and part_named.size() == 4 and
		part_named.has("AG") and part_named.has("QU") and part_named.has("MD") and
		part_named.has("ST"),
		"which is exactly what STR and DEX convert into (Convert_BFRPG.ability_match)")

	#A thing the character carries is authored where the character is. What a
	#	panel holds is a definition of its own, written in the shape a module's
	#	items are written in and checked by the module's own validator
	#	(ItemSchemas.md §4), so a character can carry a thing no module ever held
	#	and the two editors make one kind of thing (CharacterSchema.md, the
	#	inventory).
	yield(_new_character(), "completed")
	_check(_item_panels().empty(),
		"a character the screen made carries nothing, so no thing's panel is shown")
	_check(editor.add_item_button != null and
		editor.add_item_button.words() == "Add New Item" and
		editor.add_item_button.text == "",
		"the row that adds a thing says its words on its own label, not on the button")
	editor._on_new_item_pressed("NA")
	var things = _item_panels()
	_check(things.size() == 1 and things.back().get_index() < editor.add_item_button.get_index(),
		"Add New Item makes one panel, and a new thing is made where the button that makes it is")
	#A thing with no id yet is read by the name it is given, made safe the way a
	#	character's id is made from theirs, and the row beside the Remove button
	#	says which id it is read by as the name is typed.
	var thing = things.back()
	_boxed(thing, "ItemName").text = "Sun Blade"
	_boxed(thing, "ItemName").emit_signal("text_changed", "Sun Blade")
	_check(_panel_key(thing) == "read as sun_blade",
		"a thing with no id yet is read by the name it is given, made safe the way a character is")
	#The fields the game reads: an aspect is one switch and the rows behind it,
	#	drawn as one panel (UserInterface/GatedGroup.tscn), because an aspect's
	#	presence is a fact of its own -- a weapon with no attack modifier is still a
	#	weapon -- and a row behind a switch that is off says nothing: it is faint,
	#	out of the author's reach, and no stop on the way through the screen.
	#Worn is a fact about a thing that can be worn, so Equippable? heads all three
	#	answers to that one question - the slot, the defence and "Worn now?" - and
	#	the word on it is the toolset's own (ItemSchemas.md §3), so an author meets
	#	one word for one question in either form.
	var equip_panel = _group_of(thing, "EquipBox")
	_check(_boxed(thing, "EquipBox").text == "Equippable?" and equip_panel != null and
		equip_panel.fields.get_child_count() == 3,
		"the switch over the equip aspect asks what the thing can do, in the toolset's own word, and heads the three rows that answer for it")
	_check(_out_of_reach(thing, "EquippedBox") and _out_of_reach(thing, "EquipSlot") and
		_out_of_reach(thing, "Defense"),
		"and a thing that cannot be worn is not worn now: the slot, the defence and that box are out of reach together")
	_check(_out_of_reach(thing, "DamageMod") and _out_of_reach(thing, "Slots") and
		_out_of_reach(thing, "ChargesMax"),
		"as is what every other switch on the form holds, each behind its own")
	_boxed(thing, "EquipSlot").text = "hand"
	_boxed(thing, "Defense").text = "3"
	_boxed(thing, "DamageMod").text = "2"
	_boxed(thing, "Quantity").text = "2"
	_boxed(thing, "ChargesLeft").text = "1"
	_boxed(thing, "EquipBox").pressed = true
	_boxed(thing, "WeaponBox").pressed = true
	_boxed(thing, "EquippedBox").pressed = true
	_check(_in_reach(thing, "Defense") and _in_reach(thing, "EquippedBox") and
		_in_reach(thing, "DamageMod") and _out_of_reach(thing, "Slots"),
		"the field of an aspect the thing has is live, and one it has not is faint")
	_check(_tab_walks_the_screen(),
		"and the screen is still walked with Tab once the switches have been turned")
	#A thing may be asked several things, so a use is a row of its own
	thing._on_But_AddUse_pressed()
	var use_rows = thing.uses_rows.get_children()
	_check(use_rows.size() == 1, "the panel makes a row for a use")
	var use_row = use_rows.back()
	_boxed(use_row, "UseId").text = "drink"
	_boxed(use_row, "Success").text = "The light goes down your throat."
	_boxed(use_row, "Stats").text = "health"
	_boxed(use_row, "Amount").text = "6"
	_boxed(use_row, "Consumes").select(2)
	_boxed(use_row, "ConsumesCharges").text = "1"
	#Save writes the character, and what the document carries is what the panels
	#	show: the thing the author made, on its own, with no module behind it.
	editor._on_Save_Button_pressed()
	var carried_path = CharacterDocument.file_path(SHEET_DIR,
		CharacterDocument.default_id(_value_for("NAME")))
	var carried = CharacterDocument.load_path(carried_path)
	_check(carried.ok, "a character carrying a thing of their own is saved")
	var kept_items = carried.doc.get("inventory")
	var kept_thing = _only_thing(carried)
	_check(typeof(kept_items) == TYPE_ARRAY and kept_items.size() == 1 and
		str(kept_thing.get("id", "")) == "sun_blade" and
		str(kept_thing.get("definition_id", "")) == "sun_blade" and
		not kept_thing.has("source_module"),
		"and the thing comes out read by the id its name makes, naming no module of its own")
	_check(_under(kept_thing, ["snapshot", "name", "default"]) == "Sun Blade",
		"with the name the form was given")
	_check(_under(kept_thing, ["snapshot", "aspects", "equip", "slot"]) == "hand" and
		int(_under(kept_thing, ["snapshot", "aspects", "equip", "defense", "backend"])) == 3 and
		kept_thing.has("snapshot") and
		typeof(kept_thing["snapshot"].get("aspects")) == TYPE_DICTIONARY and
		kept_thing["snapshot"]["aspects"].has("weapon") and
		int(_under(kept_thing, ["snapshot", "aspects", "weapon", "damage_modifier"])) == 2,
		"and the aspects the game reads, each as the form said it")
	_check(int(kept_thing.get("quantity", 0)) == 2 and kept_thing.get("equipped") == true and
		int(kept_thing.get("charges_current", 0)) == 1,
		"and how the character carries it: how many, worn, and what is left in it")
	var written_uses = _under_at(kept_thing, ["snapshot", "uses"])
	var kept_use = {}
	if typeof(written_uses) == TYPE_ARRAY and written_uses.size() == 1:
		kept_use = written_uses[0]
	_check(typeof(written_uses) == TYPE_ARRAY and written_uses.size() == 1 and
		str(kept_use.get("id", "")) == "drink" and
		PoolStringArray(kept_use.get("effect", {}).get("stats", [])).join(",") == "health" and
		int(_under(kept_use, ["effect", "amount", "backend"])) == 6 and
		int(_under(kept_use, ["consumes", "charges"])) == 1,
		"with its use: the verb, what it changes, by how much, and what of it the use spends")
	#The screen is the other half of the document: opening what it wrote shows the
	#	thing again, and writing that again writes the same thing.
	yield(_new_character(), "completed")
	editor._on_FileDialog_file_selected(carried_path)
	things = _item_panels()
	_check(things.size() == 1, "opening the document back shows the thing again")
	thing = things.back() if things.size() == 1 else null
	if thing != null:
		_check(_boxed(thing, "ItemName").text == "Sun Blade" and
			_boxed(thing, "EquipSlot").text == "hand" and
			_boxed(thing, "Defense").text == "3" and
			_boxed(thing, "EquipBox").pressed and _boxed(thing, "WeaponBox").pressed and
			_boxed(thing, "DamageMod").text == "2" and
			int(_boxed(thing, "Quantity").text) == 2 and
			int(_boxed(thing, "ChargesLeft").text) == 1 and
			_boxed(thing, "EquippedBox").pressed,
			"with what the thing is, and how the character carries it")
		_check(thing.uses_rows.get_child_count() == 1 and
			_boxed(thing, "UseId").text == "drink" and
			_boxed(thing, "Success").text == "The light goes down your throat." and
			_boxed(thing, "Stats").text == "health" and
			_boxed(thing, "Amount").text == "6" and
			_boxed(thing, "Consumes").get_selected() == 2 and
			_boxed(thing, "ConsumesCharges").text == "1",
			"and its use, as it was written")
		_check(_panel_key(thing) == "read as sun_blade",
			"and the row beside it says it is read by the id it had, not by a new one")
	editor._on_Save_Button_pressed()
	var again = CharacterDocument.load_path(carried_path)
	_check(again.ok and JSON.print(again.doc.get("inventory")) == JSON.print(kept_items),
		"and saving what was opened writes the same thing, so a round trip changes nothing")
	#A defence is the one number this form derives rather than types: the box holds
	#	the notation a defence is written in and the number the game reads comes out
	#	of it, at ten percentile points a point of the twenty-sided roll a fight
	#	makes (ItemSchemas.md §6 - the scale the module's own small shield puts its
	#	"+2" at 20 on). Every other box holds the play's number, and so does this one
	#	for a number with no sign in it, which is what the round trip above shows.
	_boxed(thing, "Defense").text = "+2"
	editor._on_Save_Button_pressed()
	var notated = CharacterDocument.load_path(carried_path)
	var notated_thing = _only_thing(notated)
	_check(notated.ok and
		_under(notated_thing, ["snapshot", "aspects", "equip", "defense", "raw"]) == "+2" and
		int(_under(notated_thing, ["snapshot", "aspects", "equip", "defense", "backend"])) == 20,
		"a defence written in the notation keeps the author's words and carries the number the game reads: \"+2\" is 20 points of the roll")
	#Words no scale here can read are held rather than dropped, and state no number
	#	rather than one nobody wrote - the place §6 leaves a level no converter
	#	reads, which is #122's, so a defence another system writes as dice is neither
	#	lost nor guessed at.
	_boxed(thing, "Defense").text = "+1D+2"
	editor._on_Save_Button_pressed()
	var unread = CharacterDocument.load_path(carried_path)
	var unread_thing = _only_thing(unread)
	_check(unread.ok and
		_under(unread_thing, ["snapshot", "aspects", "equip", "defense", "raw"]) == "+1D+2" and
		_under_at(unread_thing, ["snapshot", "aspects", "equip", "defense", "backend"]) == null,
		"and a notation this form cannot derive from is kept as the author wrote it, stating no number")
	thing.set_entry(unread_thing)
	_check(_boxed(thing, "Defense").text == "+1D+2",
		"which is what the box shows when the thing is opened back, rather than a blank")
	editor._on_Save_Button_pressed()
	var restated = CharacterDocument.load_path(carried_path)
	_check(restated.ok and JSON.print(restated.doc.get("inventory")) ==
		JSON.print(unread.doc.get("inventory")),
		"so a thing the form is only showing is written back as it stood, words and all")
	#What the notation comes to is said in the box's own row, so the number a fight
	#	will read is seen while the defence is written rather than saved and missed:
	#	the row follows the notation as it is typed, says nothing where the box says
	#	nothing, and says there is no number rather than falling silent where the
	#	words are ones no scale here can read.
	_check(_boxed(thing, "DefensePoints").text == "no number",
		"the row beside the defence says the game can read no number from the words that are there")
	_boxed(thing, "Defense").text = "+1"
	_boxed(thing, "Defense").emit_signal("text_changed", "+1")
	_check(_boxed(thing, "DefensePoints").text == "= 10",
		"and it follows the notation as it is typed: \"+1\" is 10")
	_boxed(thing, "Defense").text = "3"
	_boxed(thing, "Defense").emit_signal("text_changed", "3")
	_check(_boxed(thing, "DefensePoints").text == "= 3",
		"a number with no sign in it is the play's own number, so the row says it as it stands")
	_boxed(thing, "Defense").text = ""
	_boxed(thing, "Defense").emit_signal("text_changed", "")
	_check(_boxed(thing, "DefensePoints").text == "",
		"and a box with nothing in it states no number at all, in the row as on the thing")
	#A level a form has not been asked to change is kept as the record had it, words
	#	and number alike, so the row says the number the thing will be read by - the
	#	record's own - and not one this form would derive over it.
	thing.set_entry({
		"id": "sun_blade", "definition_id": "sun_blade",
		"snapshot": {"name": {"default": "Sun Blade"},
			"aspects": {"equip": {"slot": "hand",
					"defense": {"raw": "+2", "backend": 30}},
				"weapon": {"damage_modifier": 2}}}})
	_check(_boxed(thing, "Defense").text == "+2" and
		_boxed(thing, "DefensePoints").text == "= 30",
		"a record whose words and number disagree shows the number it will keep")
	editor._on_Save_Button_pressed()
	var kept_number = _only_thing(CharacterDocument.load_path(carried_path))
	_check(int(_under(kept_number,
		["snapshot", "aspects", "equip", "defense", "backend"])) == 30,
		"and saving a thing the form was only showing keeps that number, not the one the words would give")

	#Worn is a fact about a thing that can be worn, so the box under the switch is
	#	written only while the switch is on: a thing nothing can put on is written
	#	unworn, whatever the carried column says. The play asks the same question of
	#	the same two records (ItemProjection), so the form cannot state a thing the
	#	game will not do.
	_boxed(thing, "EquipBox").pressed = false
	_boxed(thing, "EquippedBox").pressed = true
	editor._on_Save_Button_pressed()
	var unwearable = CharacterDocument.load_path(carried_path)
	var unwearable_thing = _only_thing(unwearable)
	var unwearable_aspects = _under_at(unwearable_thing, ["snapshot", "aspects"])
	_check(unwearable.ok and not unwearable_thing.has("equipped") and
		typeof(unwearable_aspects) == TYPE_DICTIONARY and
		not unwearable_aspects.has("equip") and unwearable_aspects.has("weapon"),
		"a thing the author says cannot be worn is written unworn, with the weapon it still is")

	#A thing the character picked up in play is read by the id its module gave it,
	#	and the panel keeps that: the id is what a use asks after, and only a thing
	#	the author made here is read by its name. A record with no copy of its own
	#	is a thing the module still holds, so nothing is written for it.
	yield(_new_character(), "completed")
	editor._on_FileDialog_file_selected(SHEET_DIR + "/foreigner.json")
	things = _item_panels()
	_check(things.size() == 1 and
		_panel_key(things.back()) == "read as one_ring" and
		str(things.back().read_entry().get("definition_id", "")) == "one_ring" and
		str(things.back().read_entry().get("source_module", "")) == "Module_Demo_003_Loc",
		"a thing carried in from a module keeps the id its module gave it, and its module")
	_check(not things.back().read_entry().has("snapshot"),
		"and a thing the panel found nothing of its own to write writes no copy of itself")
	#What the character carries is no system's value, so it comes through a change
	#	of system as it was: the sheet is rebuilt and the things are not.
	_select_system("BFRPG")
	things = _item_panels()
	_check(things.size() == 1 and _panel_key(things.back()) == "read as one_ring" and
		int(_boxed(things.back(), "ChargesLeft").text) == 2,
		"and a thing comes through a change of system as it was, while the sheet does not")

	#A thing removed is a thing not written: what is read at Save is what the panels
	#	show, and there is no panel any more.
	yield(_new_character(), "completed")
	editor._on_new_item_pressed("NA")
	_check(_item_panels().size() == 1, "a new thing is on the screen to be removed again")
	#The button hands back the panel it belongs to, which is how the screen knows
	#	which thing to take off (CharacterEditor._wire_item).
	_item_panels().back().get_node("MarginContainer/Rows/Head/But_RemItem") \
		.emit_signal("button_up")
	_check(_item_panels().empty(), "Remove Item takes its panel off the screen")
	editor._on_Save_Button_pressed()
	var emptied = CharacterDocument.load_path(CharacterDocument.file_path(SHEET_DIR,
		CharacterDocument.default_id(_value_for("NAME"))))
	_check(emptied.ok and emptied.doc.get("inventory") == [],
		"and a thing taken off the screen is not written")
	#The screen is played with two keys, so the thing's own controls have to be in
	#	the chain Tab walks and not only in front of a mouse.
	editor._on_new_item_pressed("NA")
	_item_panels().back()._on_But_AddUse_pressed()
	_check(_tab_walks_the_screen(),
		"Tab still reaches every control of the screen with a thing's own on it")

	#A panel is a form the author opens, not a hundred fields to walk through: a
	#	character who came in with a capability and a thing opens as two rows, and
	#	the fields of each are reached only by opening it. This screen is played
	#	with two keys, so a form nobody wants is a form nobody has to walk.
	yield(_new_character(), "completed")
	editor._on_FileDialog_file_selected(SHEET_DIR + "/foreigner.json")
	#Opening a document puts the keyboard back on the button it was opened with,
	#	and it does so between frames
	yield(get_tree(), "idle_frame")
	panel = _panel_named("GREAT SWORD")
	thing = _item_panels().back()
	_check(panel != null and thing != null,
		"a character opened with a capability and a thing shows a panel for each")
	_check(panel != null and thing != null and _shut(panel) and _shut(thing),
		"and both come up shut, which is one press of Tab each and nothing more")
	_check(_panel_row(panel) == "Great Sword" and _panel_row(thing) == "Unnamed Item" and
		not panel.get_node(rows + "CapName").is_visible_in_tree() and
		not _boxed(thing, "ItemName").is_visible_in_tree(),
		"each row saying what it holds, with its fields away")
	#The row follows the name as it is typed, so a panel the author has just named
	#	is not still filed under the words it came in with
	panel.get_node(rows + "CapName").text = "Big Sword"
	panel.get_node(rows + "CapName").emit_signal("text_changed", "Big Sword")
	_check(_panel_row(panel) == "Big Sword",
		"and the row follows the name as it is typed into the panel it names")
	panel.get_node(rows + "CapName").text = "Great Sword"
	panel.get_node(rows + "CapName").emit_signal("text_changed", "Great Sword")
	#Opening a panel puts the player at its head, which is where the panel is shut
	#	to again: the button under the fields has gone by the time it is pressed.
	panel.get_node("MarginContainer/Rows/Head/But_Open").emit_signal("pressed")
	yield(get_tree(), "idle_frame")
	_check(not _shut(panel) and panel.get_node(rows + "CapName").is_visible_in_tree(),
		"pressing the button at the head of a panel opens it")
	_check(_reached_in(panel).has(panel.get_node(rows + "CapName")) and
		_reached_in(panel).has(panel.get_node("MarginContainer/Rows/But_OpenEnd")),
		"with every field of it, and the button under them, in the chain Tab walks")
	_check(panel.get_node("MarginContainer/Rows/Head/But_Open").has_focus(),
		"leaving the player at the head of the form they have just opened")
	panel.get_node("MarginContainer/Rows/But_OpenEnd").emit_signal("pressed")
	yield(get_tree(), "idle_frame")
	_check(_shut(panel) and panel.get_node("MarginContainer/Rows/Head/But_Open").has_focus(),
		"and the button under the fields shuts it, leaving the player on its own row")
	#What a shut panel holds it still holds: the screen is read off the panels when
	#	it is saved, so a form the author never opened is written as it came in.
	_check(panel.get_node(rows + "Uses_Max").text == "2" and
		panel.get_node(rows + "Uses_Current").text == "1",
		"a panel read while it is shut still holds what it was filled with")
	editor._on_Save_Button_pressed()
	var shut_saved = CharacterDocument.load_path(SHEET_DIR + "/foreigner.json")
	var shut_cap = {}
	for cap in shut_saved.doc.get("player_capabilities", []):
		if str(cap.get("name")).to_upper() == "GREAT SWORD":
			shut_cap = cap
	_check(shut_saved.ok and int(shut_cap.get("uses_max", -1)) == 2 and
		int(shut_cap.get("uses_current", -1)) == 1,
		"so a character saved with its panels shut writes what they hold")

	#A system whose rule is a handful of dice: six abilities off three d6, and
	#	nothing else on its sheet to generate. Dice cannot be seeded from outside
	#	the roller, so what is checked is the range the library's rule promises.
	yield(_new_character(), "completed")
	_select_system("BFRPG")
	_roll_character()
	_check(_values_between(["STR", "INT", "WIS", "DEX", "CON", "CHR"], 3, 18),
		"a BFRPG character's six abilities are rolled on three d6, 3 to 18")
	_check(_status() == "Rolled a name, a profession, 6 values.",
		"a roll says how many values of the sheet it filled in")
	_check(_says_for("STR") == "STR (Strength)  —  1-20",
		"and a row of a system whose values are plain numbers keeps the format to type in")
	_check(_value_for("PROFESSION") in GSP.get_professions("BFRPG") and
		_name_made_of(_value_for("NAME"), GSP.get_name_parts("BFRPG")),
		"and the name and profession it makes are this system's own")
	#What a conflict reads is written for every system, not for the engine's own
	#	sheet alone: the converted CO is what Health comes to, and the value is the
	#	engine's rather than one of the system's, so the sheet goes on showing the
	#	six attributes it rolled.
	var bfrpg_path = CharacterDocument.file_path(SHEET_DIR,
		CharacterDocument.default_id(_value_for("NAME")))
	editor._on_Save_Button_pressed()
	var bfrpg = CharacterDocument.load_path(bfrpg_path)
	_check(bfrpg.ok and _value_score(bfrpg.doc, "CO") > 0 and
		_value_score(bfrpg.doc, "HEALTH") == _value_score(bfrpg.doc, "CO"),
		"a BFRPG character is saved with the Health its converted CO comes to")
	_check(_value_score(bfrpg.doc, "DEFENSE") == 0,
		"and with a Defense of nothing, which is what its capabilities defend with")
	yield(_new_character(), "completed")
	editor._on_FileDialog_file_selected(bfrpg_path)
	_check(_labels() == ["NAME", "PROFESSION", "QUOTE", "STR", "INT", "WIS", "DEX",
		"CON", "CHR"],
		"opening it again shows the system's own attributes, not the engine's values")
	_check(_value_for("HEALTH") == "" and _value_for("CO") == "",
		"so a value the game derives is no row of this sheet")

	#A file that is not a character document is refused, not read halfway.
	var bad_path = SHEET_DIR + "/not_a_character.json"
	_write_text(bad_path, "{\"character_version\": 1, \"id\": \"broken\"}")
	editor._on_FileDialog_file_selected(bad_path)
	_check(editor.get_node("Status").text.begins_with("Not a character document"),
		"a document that does not validate is refused with what is wrong with it")
	_check(_labels().size() > 0, "and the sheet that was open is left alone")

	#A csv is no longer a way in: a character comes in as a document, so a sheet is
	#	refused by name rather than read as something it is not, and the dialog does
	#	not offer one to be picked by accident.
	var sheet_path = SHEET_DIR + "/not_a_character.csv"
	_write_text(sheet_path, "NAME,PROFESSION,AGILITY\nNobody,Nothing,2D+1\n")
	editor._on_FileDialog_file_selected(sheet_path)
	_check(_status() == "Not a character document: not_a_character.csv\n" +
		"A character is a .json document.",
		"a csv sheet is refused, not read as a character")
	_check(_labels().size() > 0, "and the sheet that was open is still left alone")
	_check(editor.get_node("FileDialog").filters.size() == 1 and
		not ("csv" in str(editor.get_node("FileDialog").filters[0]).to_lower()),
		"and Open offers character documents only, so a sheet is not picked by accident")

	#A new character, asked for the way the character picker asks for one. The
	#	character a game is playing is not this screen's to edit, and a new one
	#	arrives already rolled -- this screen is where a character is made, so the
	#	sheet it opens is a character rather than blanks to be filled -- rather
	#	than an inheritance from whoever was made last.
	var session = get_node("/root/GameCurrent")
	pc.name = "In Play"
	pc.id = "in_play"
	pc.system = PERCENTILE
	pc.populate_default_character()
	pc.player_abilities[0].score = "77"
	pc.inventory = [{"id": "in_play_ring", "definition_id": "one_ring",
		"source_module": "Module_Demo_003_Loc", "quantity": 1,
		"charges_current": 2, "equipped": true}]
	session.edit_character_path = ""
	session.return_path = PICKER_PATH
	yield(_reopen(), "completed")
	_check(_labels() == ["NAME", "PROFESSION", "QUOTE", "AGILITY", "COORDINATION",
		"PHYSIQUE", "CHARISMA", "INTELLECT", "ACUMEN"] and
		_name_made_of(_value_for("NAME"), GSP.get_name_parts(PLAYER_SETTING)) and
		_value_for("NAME") != "In Play" and _panel_named("") == null,
		"a new character arrives already rolled, and not as whoever was made last")
	var fresh = _pool_per_row(OD6_ABILITIES)
	var fresh_totals = _totals_per_row(OD6_ABILITIES)
	_check(fresh.size() == 6 and _dice_sum(fresh) == 18 and _every_within(fresh, 1, 5) and
		_within_its_dice(fresh, fresh_totals) and
		_value_for("PROFESSION") in GSP.get_professions(PLAYER_SETTING),
		"and the pool is dealt and rolled across it as it opens, as pressing the button once would")
	_check(_picker_system() == PLAYER_SETTING,
		"and is edited in the player's setting, having no system of its own")
	_check(editor.get_node("Actions/But_RollCharacter").has_focus(),
		"with the keyboard on rolling a character, which is how one is made here")
	_check(editor.get_node("Actions/But_Cancel").next_scene_path == PICKER_PATH,
		"Back goes where this screen was opened from")
	_check(session.edit_character_path == "" and session.return_path == "",
		"and both are read once, not left pending for the next screen")
	_check(str(pc.name) == "In Play" and str(pc.id) == "in_play" and
		pc.system == PERCENTILE and pc.inventory.size() == 1 and
		str(pc.player_abilities[0].score) == "77",
		"and the character a game is playing is left as it was")

	#A character to change, asked for the way the picker's Edit... asks for one:
	#	the document handed over is opened, so the screen arrives with the character
	#	already on it rather than blank.
	session.edit_character_path = percentile_path
	session.return_path = PICKER_PATH
	yield(_reopen(), "completed")
	_check(_value_for("NAME") == "Tester" and _value_for("SD") == "140",
		"a character handed over to edit is opened, not started blank")
	_check(_picker_system() == PERCENTILE, "in the system its document is written in")
	_check(_status() == "Opened Tester (" + PERCENTILE + "  —  BCI Native System).",
		"and the screen says which system it is, by id and name")
	_check(editor.get_node("Actions/Save_Button").has_focus(),
		"with the keyboard on saving the change, which is what this door is for")
	_check(session.edit_character_path == "" and session.return_path == "",
		"and the hand-over is read once, not left pending for the next screen")
	_check(str(pc.name) == "In Play" and pc.system == PERCENTILE and
		pc.inventory.size() == 1 and str(pc.player_abilities[0].score) == "77",
		"and the character a game is playing is still left as it was")

	yield(_reopen(), "completed")
	_check(editor.get_node("Actions/But_Cancel").next_scene_path == MENU_SCENE,
		"a screen nothing opened goes back to the menu")

	#The screen is shown in the player's own theme, and its chrome is drawn out of
	#	that theme rather than out of numbers written here. The bars were a white
	#	wash, which is no bar at all over a ground that is white - and they were one
	#	height, measured against one font at one text size.
	var title_bar = _bar_style("TitleBand")
	var status_bar = _bar_style("StatusBand")
	_check(title_bar == status_bar,
		"the title bar and the status bar are drawn in one and the same surface")
	_check(title_bar != _ground() and not _same_colour(title_bar.bg_color, _ground().bg_color),
		"and that surface is set off from the ground the sheet is drawn on")
	_check(_raised_from_the_ground(title_bar),
		"being that ground itself, raised a step toward the colour the theme writes text in")
	_check(editor.get_node("TitleBand").rect_size.y >= editor.get_node("Title").get_minimum_size().y
			and editor.get_node("StatusBand").rect_size.y >= editor.get_node("Status").get_minimum_size().y,
		"and each bar is tall enough for the one line of the theme's font it holds")

	#And it is the theme's answer rather than this screen's: the bars change with the
	#	theme the screen is put into, and come back with the one the player chose.
	var player_theme = editor.theme
	editor.theme = load(LIGHT_THEME)
	yield(get_tree(), "idle_frame")
	_check(_bar_style("TitleBand") != null and
			_bar_style("TitleBand").bg_color.r < _ground().bg_color.r,
		"a bar follows the theme: over the Light theme's white ground it is drawn darker")
	editor.theme = player_theme
	yield(get_tree(), "idle_frame")
	_check(_same_colour(_bar_style("TitleBand").bg_color, title_bar.bg_color),
		"and it comes back with the theme the player chose")

	#The action column is as wide as the words in it - the words are what a player
	#	with BCI equipment picks from - and the sheet begins where the column ends.
	var column = editor.get_node("Actions")
	var cut_off = []
	for button in editor._action_controls():
		if _words_width(button) > column.rect_size.x + 0.5:
			cut_off.append(str(button.text))
	_check(cut_off.empty(),
		"no button in the action column is wider than the column it is in")
	_check(_same_number(editor.get_node("Header").margin_left, column.margin_right + 16.0) and
			_same_number(editor.get_node("Status").margin_left, column.margin_right + 16.0) and
			_same_number(editor.get_node("ScrollContainer").margin_left, column.margin_right + 16.0),
		"and the header, the sheet and the status line all begin where the column ends")

	print("--- %d failure(s) ---" % failures)


#FUNCTION: Open the screen again
#Params: None
#Returns: Nothing; the editor under test is a new one
#Notes: A screen is changed to, not kept, so what it reads at the start is read
#	again here rather than poked at on the one already open. The keyboard it
#	takes and the focus it sets are deferred, so a frame is yielded here the way
#	opening a screen passes one: nothing the screen does at the start has
#	happened until a frame has.
func _reopen() -> void:
	editor.queue_free()
	editor = Editor_Scene.instance()
	add_child(editor)
	yield(get_tree(), "idle_frame")


#An OpenD6 sheet another table wrote, as a character document: the values in the
#	notation the system writes them in, and a capability of that table's own. What
#	Open reads is a document, whoever wrote it, so this is what a sheet from
#	elsewhere looks like now (Documentation/CharacterSchema.md).
func _written_sheet_document() -> String:
	return JSON.print({
		"character_version": 1,
		"id": "falstaff",
		"name": "Falstaff",
		"profession": "Fool",
		"quote": "What is honour? a word.",
		"system": PLAYER_SETTING,
		"is_output_B": true,
		"output_A_label": "D",
		"player_capabilities": [
			{"name": "Comedy", "Game_Name": "Comedy", "Game_Raw": "2D+1"},
			{"name": "AGILITY", "Game_Name": "AGILITY", "Game_Raw": "2D+1"},
			{"name": "COORDINATION", "Game_Name": "COORDINATION", "Game_Raw": "2D+0"},
			{"name": "PHYSIQUE", "Game_Name": "PHYSIQUE", "Game_Raw": "2D+2"},
			{"name": "CHARISMA", "Game_Name": "CHARISMA", "Game_Raw": "4D+0"},
			{"name": "INTELLECT", "Game_Name": "INTELLECT", "Game_Raw": "4D+0"},
			{"name": "ACUMEN", "Game_Name": "ACUMEN", "Game_Raw": "4D+0"}
		],
		"inventory": []
	}, "  ")


#The same system's sheet with fewer abilities than its pool needs: eighteen dice
#	do not fit three attributes, which is what the screen has to refuse.
func _short_sheet_document() -> String:
	return JSON.print({
		"character_version": 1,
		"id": "shorty",
		"name": "Shorty",
		"profession": "",
		"quote": "",
		"system": PLAYER_SETTING,
		"is_output_B": true,
		"output_A_label": "D",
		"player_capabilities": [
			{"name": "AGILITY", "Game_Name": "AGILITY", "Game_Raw": "1D+0"},
			{"name": "COORDINATION", "Game_Name": "COORDINATION", "Game_Raw": "2D+0"},
			{"name": "PHYSIQUE", "Game_Name": "PHYSIQUE", "Game_Raw": "1D+0"}
		],
		"inventory": []
	}, "  ")


#A character document as something outside this game would write it: no
#converted values, a modifier on an ordinary ability, one used capability, and an
#item the character is carrying. The sheet is a whole one -- the six abilities
#BFRPG states, so the conversion beside them can write every backend value the
#document is kept as (Convert_BFRPG.ability_match) -- with a row of the table's
#own (LUCK) among them, which no system's rule generates.
func _foreign_document() -> String:
	return JSON.print({
		"character_version": 1,
		"id": "foreigner",
		"name": "Foreigner",
		"profession": "Sellsword",
		"quote": "Nothing personal.",
		"system": "BFRPG",
		"player_capabilities": [
			{"name": "STR", "score": 15, "modifier": 2},
			{"name": "DEX", "score": 12},
			{"name": "CON", "score": 14},
			{"name": "INT", "score": 13},
			{"name": "WIS", "score": 11},
			{"name": "CHR", "score": 10},
			{"name": "LUCK", "score": "1", "Game_Raw": "1"},
			{"name": "Great Sword", "score": 0, "uses_max": 2, "uses_current": 1,
				"impact_amount": 8, "equipped": true}
		],
		"inventory": [
			{"id": "ring_1", "definition_id": "one_ring",
				"source_module": "Module_Demo_003_Loc", "quantity": 1,
				"charges_current": 2, "equipped": true}
		]
	}, "  ")


#A sheet stating two of BFRPG's six attributes, which is what the character is
#	converted from: STR and DEX are the four backend values AG, QU, MD and ST
#	(Convert_BFRPG.ability_match), so this is a document whose system reads more
#	into it than its sheet states.
func _partial_document() -> String:
	return JSON.print({
		"character_version": 1,
		"id": "partialer",
		"name": "Partial",
		"profession": "Sellsword",
		"quote": "Half a sheet is still a character.",
		"system": "BFRPG",
		"player_capabilities": [
			{"name": "STR", "score": 15},
			{"name": "DEX", "score": 12}
		],
		"inventory": []
	}, "  ")


#Whether a document names a set it carries: every name in source_backend_abilities
#	is a name of one of its abilities
#Params: the parsed document
#Returns: true when nothing it names is missing, and when it names a set at all
func _not_named_but_carried(doc: Dictionary) -> bool:
	var named = doc.get("source_backend_abilities")
	if typeof(named) != TYPE_ARRAY or named.empty():
		return false
	var carried = []
	for record in doc.get("player_abilities", []):
		if typeof(record) == TYPE_DICTIONARY:
			carried.append(str(record.get("name", "")))
	for value_name in named:
		if not carried.has(str(value_name)):
			return false
	return true


#FUNCTION: The rows the sheet shows
#Params: None
#Returns: the sheet's children in order
func _sheet() -> Array:
	return editor.get_node("ScrollContainer/VBoxContainer").get_children()


#The id a row is read back by: what its label carries, not the words it shows.
func _row_key(child) -> String:
	var label = child.get_node_or_null("Row_Label")
	if label == null || not label.has_meta("row_key"):
		return ""
	return str(label.get_meta("row_key"))


func _labels() -> Array:
	var out = []
	for child in _sheet():
		var key = _row_key(child)
		if key != "":
			out.append(key)
	return out


func _value_for(key: String) -> String:
	for child in _sheet():
		if _row_key(child) == key:
			return str(child.get_node("Row_Value").text)
	return ""


func _set_value(key: String, value: String) -> void:
	for child in _sheet():
		if _row_key(child) == key:
			child.get_node("Row_Value").text = value
			return
	_check(false, "the sheet has a row for " + key)


#What a row says beside its value: the word the library gives the ability and the
#	format a value is written in.
func _says_for(key: String) -> String:
	for child in _sheet():
		if _row_key(child) == key:
			return str(child.get_node("Row_Label").text)
	return ""


#What a row says its dice are: the value the row carries in the system's notation
#	("3D+0"), which is what a label states in place of the format, or "" when the
#	row says a format instead (#D+#, 1-20, 0-99).
func _notation_for(key: String) -> String:
	var says = _says_for(key)
	if not ("—" in says):
		return ""
	return says.get_slice("—", 1).strip_edges()


#The Roll button a row would carry, if rows still carried their own: there is one
#	button for the whole character now, so nothing should be found.
func _roll_buttons() -> Array:
	var found = []
	for child in _sheet():
		if child.get_node_or_null("Roll_Button") != null:
			found.append(str(_row_key(child)))
	return found


#Roll the whole character the way a player does, by pressing the button that is
#	there for it. The sheet is built again by the press, so what lands in the rows
#	is read back from the sheet after it.
func _roll_character() -> void:
	editor.get_node("Actions/But_RollCharacter").emit_signal("pressed")


#FUNCTION: The surface a bar is drawn in
#Params: the bar's name
#Returns: the stylebox it draws itself with, which is the theme's own where the
#	screen has not put one of its own on it
func _bar_style(name: String):
	return editor.get_node(name).get_stylebox("panel")


#FUNCTION: The ground the sheet is drawn on
#Params: None
#Returns: the theme's own panel - what the screen's background is, and what a bar
#	has to be set off from
func _ground():
	return editor.get_stylebox("panel", "Panel")


#FUNCTION: Whether a bar is the ground raised a step toward the theme's text
#Params: the bar's stylebox
#Returns: true when it has moved off the ground, and by a small part of the way to
#	the colour the theme writes text in - which is what "subtle" means here, and
#	what a wash of one theme's colour would not be in another theme
func _raised_from_the_ground(bar) -> bool:
	var ground = _ground().bg_color
	var ink = editor.get_color("font_color", "Label")
	var step = abs(bar.bg_color.r - ground.r) + abs(bar.bg_color.g - ground.g) \
		+ abs(bar.bg_color.b - ground.b)
	var span = abs(ink.r - ground.r) + abs(ink.g - ground.g) + abs(ink.b - ground.b)
	return step > 0.0 and step < span * 0.25


#FUNCTION: How wide a button's own words are
#Params: the button
#Returns: the width it needs to draw them, measured with clip_text off, since a
#	button that clips answers with the width of its arrow instead
func _words_width(button) -> float:
	button.clip_text = false
	var width = button.get_combined_minimum_size().x
	button.clip_text = true
	return width


func _same_colour(one: Color, other: Color) -> bool:
	return abs(one.r - other.r) < 0.02 and abs(one.g - other.g) < 0.02 \
		and abs(one.b - other.b) < 0.02


func _same_number(one: float, other: float) -> bool:
	return abs(one - other) < 0.5


#Whether every named row holds a whole number in a range. Dice cannot be seeded
#	from outside the roller, so a range is what a rule promises and all a test can
#	ask for.
func _values_between(keys: Array, low: int, high: int) -> bool:
	for key in keys:
		var value = _value_for(key)
		if not value.is_valid_integer() or int(value) < low or int(value) > high:
			_check(false, "the row for " + key + " holds " + str(low) + " to " + str(high) +
				", not " + value)
			return false
	return true


#The dice each named row holds. The sheet is built again from the character after
#	a roll, so a row shows the notation the character keeps ("3D+0" in a #D+#
#	system) rather than the value as it was dealt ("3D"): the dice are what stands
#	before the plus.
func _dice_per_row(keys: Array) -> Array:
	var dice = []
	for key in keys:
		var value = _value_for(key)
		var count = value.get_slice("D", 0) if "D" in value else value
		if not count.is_valid_integer():
			_check(false, "the row for " + key + " holds dice dealt from a pool, not " + value)
			return []
		dice.append(int(count))
	return dice


#The dice each row was dealt, read from the character rather than from the sheet:
#	a rolled row shows the number its dice came to, and the dice are the record the
#	character keeps of how it was made.
func _pool_per_row(keys: Array) -> Array:
	var dice = []
	for key in keys:
		var dealt = -1
		for cap in editor.character.sheet_values():
			if str(cap.name).to_upper() == key:
				dealt = int(cap.Game_Value)
		if dealt < 0:
			_check(false, "the character keeps dice for " + key)
			return []
		dice.append(dealt)
	return dice


#The number each row's dice came to, read the way a player reads the sheet: every
#	row of a rolled sheet is a number, and a row dealt 3D reads 3 to 18.
func _totals_per_row(keys: Array) -> Array:
	var totals = []
	for key in keys:
		var value = _value_for(key)
		if not value.is_valid_integer():
			_check(false, "the row for " + key + " reads as the number its dice came to, not " + value)
			return []
		totals.append(int(value))
	return totals


#Whether every total is one its own dice could have come to.
func _within_its_dice(dice: Array, totals: Array) -> bool:
	if dice.size() != totals.size():
		return false
	for i in range(dice.size()):
		if totals[i] < dice[i] or totals[i] > dice[i] * 6:
			return false
	return true


func _dice_sum(dice: Array) -> int:
	var total = 0
	for count in dice:
		total = total + count
	return total


func _every_within(dice: Array, low: int, high: int) -> bool:
	for count in dice:
		if count < low or count > high:
			return false
	return true


#Whether a name is one the system's parts can make: a given name and a family
#	name, each a first syllable and a last. A name is assembled rather than drawn
#	from a list of names, so this is exactly the set of names the system has.
func _name_made_of(name: String, parts: Dictionary) -> bool:
	if parts.empty():
		return false
	var words = name.split(" ")
	if words.size() != 2:
		return false
	return _assembled(str(words[0]), parts.get("given_start", []), parts.get("given_end", [])) \
		and _assembled(str(words[1]), parts.get("family_start", []), parts.get("family_end", []))


func _assembled(word: String, starts: Array, ends: Array) -> bool:
	for head in starts:
		for tail in ends:
			if word == str(head) + str(tail):
				return true
	return false


#Whether Tab reaches every control of the screen and comes back to where it
#	started. This screen is played with two keys, so the chain is the interface:
#	the buttons down the left first, then the sheet's own controls, then round.
func _tab_walks_the_screen() -> bool:
	var first = editor.get_node("Actions/But_RollCharacter")
	var buttons = ["Actions/But_RollCharacter", "Actions/But_OpenFile", "Actions/Save_Button",
		"Actions/But_ExportCSV", "Actions/But_Cancel"]
	var walked = []
	var here = first
	while here != null and not walked.has(here):
		walked.append(here)
		here = null if here.focus_next.is_empty() else editor.get_node(here.focus_next)
	for i in range(buttons.size()):
		if walked.size() <= i or walked[i] != editor.get_node(buttons[i]):
			_check(false, "Tab reaches " + buttons[i] + " at step " + str(i + 1))
			return false
	if here != first or walked.size() <= buttons.size():
		_check(false, "Tab comes back round to the roll after the sheet's own controls")
		return false
	return true


#The first capability panel whose name matches, upper case; "" matches a new one.
#	A capability panel is asked for by the name it carries: the panel that holds a
#	thing the character carries is a PanelContainer too, and is not one of these
#	(_item_panels).
func _panel_named(cap_name: String):
	for child in _sheet():
		if child.has_method("read_entry"):
			continue
		if child.get_class() == "PanelContainer":
			var named = child.get_node("MarginContainer/Rows/CapName").text
			if named.to_upper() == cap_name:
				return child
	return null


#Every panel holding a thing the character carries, in the order the screen shows
#	them: the one thing a panel answers for is the record it reads back.
func _item_panels() -> Array:
	var out = []
	for child in _sheet():
		if child.has_method("read_entry"):
			out.append(child)
	return out


#A box of a panel, or of one of its use rows, by the name the panel reads it by
func _boxed(panel, box_name: String):
	return panel.find_node(box_name, true, false)


#The group a switch heads: the nearest ancestor holding both the switch and the
#	rows it decides (UserInterface/GatedGroup.gd)
func _group_of(panel, gate_name: String):
	var at = _boxed(panel, gate_name)
	while at != null and at.get("fields") == null:
		at = at.get_parent()
	return at


#Whether a row of a panel takes input at all: the box can be typed in, or the
#	switch can be pressed
func _takes_input(panel, box_name: String) -> bool:
	var box = _boxed(panel, box_name)
	if box is BaseButton:
		return not box.disabled
	return box.editable


#Whether a row of a panel is out of the author's reach, asked the way a player
#	meets it: what is on the row takes no input, the row is drawn faint, and it is
#	no stop on the way through the screen (UserInterface/GatedGroup.gd)
func _out_of_reach(panel, box_name: String) -> bool:
	var box = _boxed(panel, box_name)
	return not _takes_input(panel, box_name) and \
		box.focus_mode == Control.FOCUS_NONE and box.get_parent().modulate.a < 1.0


#Whether a row is live: the other half of the same question
func _in_reach(panel, box_name: String) -> bool:
	var box = _boxed(panel, box_name)
	return _takes_input(panel, box_name) and \
		box.focus_mode != Control.FOCUS_NONE and box.get_parent().modulate.a == 1.0


#What the row beside a thing's Remove button says: which id it is read by
func _panel_key(panel) -> String:
	return str(panel.get_node("MarginContainer/Rows/Head/ItemKey").text)


#What a panel's own row says the panel holds: the words a shut panel is shown by
func _panel_row(panel) -> String:
	return str(panel.get_node("MarginContainer/Rows/Head/PanelKey").text)


#Whether a panel is shown shut, asked the way a player meets it: one press of Tab.
#	A shut panel is the button that opens it and the words saying what it holds,
#	and nothing else of the panel is reached.
func _shut(panel) -> bool:
	var reached = _reached_in(panel)
	return reached.size() == 1 and \
		reached.back() == panel.get_node("MarginContainer/Rows/Head/But_Open")


#Every control of a panel that Tab reaches, in order
func _reached_in(panel) -> Array:
	return editor._focusables_in(panel)


#The value a document holds under a path, or null where the way there is not
#	walked: a document read off disk is a dictionary of dictionaries, and a check
#	on one of them is worth more than a check on the whole.
func _under_at(record: Dictionary, path: Array):
	var here = record
	for step in path:
		if typeof(here) != TYPE_DICTIONARY or not here.has(step):
			return null
		here = here[step]
	return here


#The one thing a character document carries: what every reading of a saved
#	inventory asks for, and {} where it carries none or more than one
func _only_thing(loaded: Dictionary) -> Dictionary:
	var items = loaded.doc.get("inventory")
	if typeof(items) == TYPE_ARRAY and items.size() == 1:
		return items[0]
	return {}


#The same, as the words a check can compare: "" where the way there is not walked
func _under(record: Dictionary, path: Array) -> String:
	var found = _under_at(record, path)
	return "" if found == null else str(found)


#The system the picker is on. It is the row's metadata, not its text: a row says
#	the id and the English name together, and what the screen acts on is the id.
func _picker_system() -> String:
	var picker = editor.get_node("Header/SystemRow/SystemOption")
	if picker.get_selected() < 0:
		return ""
	return str(picker.get_item_metadata(picker.get_selected()))


func _picker_row() -> String:
	var picker = editor.get_node("Header/SystemRow/SystemOption")
	if picker.get_selected() < 0:
		return ""
	return picker.get_item_text(picker.get_selected())


#What the screen says back to the player about the sheet it is showing
func _status() -> String:
	return str(editor.get_node("Status").text)


func _select_system(system: String) -> void:
	var picker = editor.get_node("Header/SystemRow/SystemOption")
	for i in range(picker.get_item_count()):
		if str(picker.get_item_metadata(i)) == system:
			picker.select(i)
			editor._on_SystemOption_item_selected(i)
			return
	_check(false, "the picker lists " + system)


#A character with nothing on it yet, the way a new one arrives at the screen: the
#	picker asks for one and the screen is opened on it. This screen keeps no
#	character of its own between visits, so it is reached again rather than cleared.
func _new_character() -> void:
	get_node("/root/GameCurrent").edit_character_path = ""
	yield(_reopen(), "completed")


#Every value a document holds, both halves of the sheet in one list -- what the
#	character is and what they can do (Documentation/CharacterSchema.md), which is
#	the order a sheet states them in (playerCharacterTemplate.sheet_values).
func _rows(doc: Dictionary) -> Array:
	var out = []
	for key in ["player_abilities", "player_capabilities"]:
		for record in doc.get(key, []):
			out.append(record)
	return out


func _has_value(doc: Dictionary, value_name: String) -> bool:
	for record in _rows(doc):
		if str(record.get("name")) == value_name:
			return true
	return false


func _value_score(doc: Dictionary, value_name: String):
	for record in _rows(doc):
		if str(record.get("name")).to_upper() == value_name.to_upper():
			return int(record.get("score"))
	return -1


#The dice a value was dealt, as the document carries them: the pool the system's
#	conversion reads, which the sheet itself does not show.
func _value_pool(doc: Dictionary, value_name: String) -> int:
	for record in _rows(doc):
		if str(record.get("name")).to_upper() == value_name.to_upper():
			return int(record.get("Game_Value", -1))
	return -1


#The number a rolled value's dice came to, as the document carries it.
func _value_rolled(doc: Dictionary, value_name: String) -> int:
	for record in _rows(doc):
		if str(record.get("name")).to_upper() == value_name.to_upper():
			return int(record.get("Game_Rolled", -1))
	return -1


#The values that are part of the sheet the player sees, in document order.
func _displayed_values(doc: Dictionary) -> Array:
	var out = []
	for record in _rows(doc):
		if str(record.get("Game_Name")) != "NA":
			out.append(str(record.get("name")))
	return out


#Every value, as one line each: what a document round trip has to preserve.
func _values_summary(doc: Dictionary) -> Array:
	var out = []
	for record in _rows(doc):
		out.append("%s|%s|%s|%s|%s|%s" % [str(record.get("name")), str(record.get("score")),
			str(record.get("Game_Name")), str(record.get("Game_Raw")),
			str(record.get("Game_Value")), str(record.get("Game_toDisplay"))])
	return out


#The value the document holds for each label, so a sheet's numbers can be
#compared to what was typed under those labels.
func _label_values(doc: Dictionary, labels: Array) -> Dictionary:
	var out = {}
	for record in _rows(doc):
		if labels.has(str(record.get("name"))):
			out[str(record.get("name"))] = str(record.get("score"))
	return out


#A dictionary as "name=value" pairs in a fixed order, so two of them compare.
func _sorted_pairs(values: Dictionary) -> PoolStringArray:
	var out = PoolStringArray([])
	for key in values:
		out.append(str(key) + "=" + str(values[key]))
	out.sort()
	return out


func _empty_dir(path: String) -> void:
	var dir = Directory.new()
	dir.make_dir_recursive(path)
	dir.open(path)
	dir.list_dir_begin()
	var entry = dir.get_next()
	while entry != "":
		if not dir.current_is_dir():
			dir.remove(entry)
		entry = dir.get_next()
	dir.list_dir_end()


func _write_text(path: String, text: String) -> void:
	var file = File.new()
	file.open(path, File.WRITE)
	file.store_string(text)
	file.close()


func _check(condition: bool, what: String) -> void:
	if condition:
		print("PASS  " + what)
	else:
		failures = failures + 1
		print("FAIL  " + what)
