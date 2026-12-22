#CHARACTER EDITOR TEST:
#	Headless test for the game's character screen, driven the way a player drives
#	it: it opens a csv sheet, saves it as a character document, opens the document
#	back and reads the sheet again. What it checks is that the editor and the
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

const OD6_SHEET = "res://_userFiles/characterFiles_2025_1123ABU/FalstaffOD6_data.csv"
const PLAYER_SETTING = "OPEND6"
const PERCENTILE = "BCIRPG_PERCENTILE"
const SHEET_DIR = "user://characters"
#Where this screen is opened from, and where it goes when nothing opened it.
const PICKER_PATH = "res://Screens/CharacterPicker.tscn"
const MENU_SCENE = "res://Screens/MenuScreen.tscn"

var failures = 0
var editor = null
var pc = null
var settings = null


func _ready() -> void:
	yield(get_tree(), "idle_frame")
	yield(_run(), "completed")
	get_tree().quit(failures)


func _run() -> void:
	print("--- character editor test ---")
	pc = get_node("/root/PlayerCharacter").pc
	settings = get_node("/root/GlobalSaveInstance").settingsInstance
	_empty_dir(SHEET_DIR)
	_check(settings.game_selection == PLAYER_SETTING,
		"the player's setting is the OpenD6 default this test assumes")

	editor = Editor_Scene.instance()
	add_child(editor)
	_check(editor.get_node("Header/SystemRow/SystemOption").get_item_count() == 3,
		"the picker lists the library's three systems")
	_check(_picker_system() == PLAYER_SETTING,
		"a character with no system of its own is edited in the player's setting")
	_check(_labels() == ["NAME", "PROFESSION", "QUOTE", "AGILITY", "COORDINATION",
		"PHYSIQUE", "CHARISMA", "INTELLECT", "ACUMEN"],
		"a blank OpenD6 sheet is the identity rows and the system's six abilities")

	#A csv is another table's sheet: its columns become the rows to read in.
	editor._on_FileDialog_file_selected(OD6_SHEET)
	_check(_labels() == ["NAME", "PROFESSION", "QUOTE", "COMEDY", "AGILITY",
		"COORDINATION", "PHYSIQUE", "CHARISMA", "INTELLECT", "ACUMEN"],
		"opening a csv shows the columns the file has, in its order")
	_check(_value_for("AGILITY") == "2D+1" and _value_for("ACUMEN") == "4D+0",
		"with the values the sheet gives")

	editor._on_Save_Button_pressed()
	var path = SHEET_DIR + "/falstaff.json"
	_check(File.new().file_exists(path), "Save writes the character's document")
	var read = CharacterDocument.load_path(path)
	_check(read.ok, "and the document it wrote validates")
	_check(read.doc.get("name") == "Falstaff" and read.doc.get("profession") == "Fool",
		"the document says who the character is")
	_check(read.doc.get("id") == "falstaff", "with an id derived from the display name")
	_check(read.doc.get("system") == PLAYER_SETTING,
		"and the system the sheet was edited in")
	_check(_has_cap(read.doc, "COMEDY") and _has_cap(read.doc, "AGILITY"),
		"the sheet's own rows are capabilities, foreign column and all")
	_check(_cap_score(read.doc, "AG") == 35 and _cap_score(read.doc, "APP") == 75,
		"with the backend values the conversion derives (AGILITY 2D+1, CHARISMA 4D+0)")
	_check(_displayed_caps(read.doc) == ["COMEDY", "AGILITY", "COORDINATION", "PHYSIQUE",
		"CHARISMA", "INTELLECT", "ACUMEN"],
		"and the converted backend values are marked as not the sheet the player sees")

	#A document opened is a character to edit: its sheet, its system, its rows.
	var first_save = _cap_summary(read.doc)
	editor._on_FileDialog_file_selected(path)
	_check(_picker_system() == PLAYER_SETTING,
		"opening a document points the picker at the system it was written in")
	_check(_labels() == ["NAME", "PROFESSION", "QUOTE", "COMEDY", "AGILITY",
		"COORDINATION", "PHYSIQUE", "CHARISMA", "INTELLECT", "ACUMEN"],
		"and the sheet comes back as the rows it was saved from")
	_check(_value_for("PHYSIQUE") == "2D+2" and _value_for("NAME") == "Falstaff",
		"with the values it was saved with")
	editor._on_Save_Button_pressed()
	_check(_cap_summary(CharacterDocument.load_path(path).doc) == first_save,
		"saving a character that was just opened writes the same document")

	#A percentile sheet keeps its numbers under their own labels.
	yield(_new_character(), "completed")
	_select_system(PERCENTILE)
	_check(_labels() == ["NAME", "PROFESSION", "QUOTE", "AG", "APP", "CO", "QU", "MD",
		"ST", "CH", "EM", "IN", "ME", "MX", "PR", "RE", "SD"],
		"a blank percentile sheet is the identity rows and the backend abilities")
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
	#A capacity is a panel rather than a row, and keeps its own fields.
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
	_check(_cap_score(perc.doc, "HEALTH") == 30,
		"with Health derived from CO, which the sheet does not have a row for")

	yield(_new_character(), "completed")
	editor._on_FileDialog_file_selected(percentile_path)
	_check(_picker_system() == PERCENTILE, "reopening it points the picker at percentile")
	_check(_value_for("SD") == "140" and _value_for("AG") == "10",
		"and the scores come back under their own labels")
	_check(_value_for("HEALTH") == "30", "with the derived value the document carries")
	panel = _panel_named("FIREBALL")
	_check(panel != null, "the capacity comes back as a panel, not as a row")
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

	#A document somebody else wrote: the sheet it describes is a row per
	#capability, and only a capability that carries a use's fields is a panel.
	var foreign_path = SHEET_DIR + "/foreign.json"
	_write_text(foreign_path, _foreign_document())
	yield(_new_character(), "completed")
	editor._on_FileDialog_file_selected(foreign_path)
	_check(_picker_system() == "BFRPG", "a document's own system is the one it is edited in")
	_check(_labels() == ["NAME", "PROFESSION", "QUOTE", "STR", "DEX", "LUCK"],
		"with a row for every capability the document names")
	_check(_value_for("DEX") == "12", "holding the score the document gives")
	panel = _panel_named("GREAT SWORD")
	_check(_value_for("STR") == "15" and panel != null,
		"a capability with a modifier is a row, while one with a use's fields is a panel")
	if panel != null:
		_check(panel.get_node(rows + "Uses_Max").text == "2" and
			panel.get_node(rows + "Impact_Amount").text == "8",
			"and the panel comes up with the use the document describes")
	#What the character carries is the character's, not the sheet's: it comes in
	#	with the document and goes out with the next save of it.
	editor._on_Save_Button_pressed()
	var kept = CharacterDocument.load_path(SHEET_DIR + "/foreigner.json")
	var inventory = kept.doc.get("inventory")
	_check(kept.ok and typeof(inventory) == TYPE_ARRAY and inventory.size() == 1 and
		inventory[0].get("id") == "ring_1" and
		int(inventory[0].get("charges_current")) == 2,
		"the character's inventory comes with the character it was opened from")

	#A file that is not a character document is refused, not read halfway.
	var bad_path = SHEET_DIR + "/not_a_character.json"
	_write_text(bad_path, "{\"character_version\": 1, \"id\": \"broken\"}")
	editor._on_FileDialog_file_selected(bad_path)
	_check(editor.get_node("Status").text.begins_with("Not a character document"),
		"a document that does not validate is refused with what is wrong with it")
	_check(_labels().size() > 0, "and the sheet that was open is left alone")

	#A new character, asked for the way the character picker asks for one. The
	#	character a game is playing is not this screen's to edit, and a new one is
	#	blank rather than an inheritance from whoever was made last.
	var session = get_node("/root/GameCurrent")
	pc.name = "In Play"
	pc.id = "in_play"
	pc.system = PERCENTILE
	pc.populate_default_character()
	pc.player_capabilities[0].score = "77"
	pc.inventory = [{"id": "in_play_ring", "definition_id": "one_ring",
		"source_module": "Module_Demo_003_Loc", "quantity": 1,
		"charges_current": 2, "equipped": true}]
	session.edit_character_path = ""
	session.return_path = PICKER_PATH
	yield(_reopen(), "completed")
	_check(_labels() == ["NAME", "PROFESSION", "QUOTE", "AGILITY", "COORDINATION",
		"PHYSIQUE", "CHARISMA", "INTELLECT", "ACUMEN"] and
		_value_for("NAME") == "" and _panel_named("") == null,
		"a new character starts blank, not as whoever was made last")
	_check(_picker_system() == PLAYER_SETTING,
		"and is edited in the player's setting, having no system of its own")
	_check(editor.get_node("Actions/But_Cancel").next_scene_path == PICKER_PATH,
		"Back goes where this screen was opened from")
	_check(session.edit_character_path == "" and session.return_path == "",
		"and both are read once, not left pending for the next screen")
	_check(str(pc.name) == "In Play" and str(pc.id) == "in_play" and
		pc.system == PERCENTILE and pc.inventory.size() == 1 and
		str(pc.player_capabilities[0].score) == "77",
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
	_check(editor.get_node("Actions/Save_Button").has_focus(),
		"with the keyboard on saving the change, which is what this door is for")
	_check(session.edit_character_path == "" and session.return_path == "",
		"and the hand-over is read once, not left pending for the next screen")
	_check(str(pc.name) == "In Play" and pc.system == PERCENTILE and
		pc.inventory.size() == 1 and str(pc.player_capabilities[0].score) == "77",
		"and the character a game is playing is still left as it was")

	yield(_reopen(), "completed")
	_check(editor.get_node("Actions/But_Cancel").next_scene_path == MENU_SCENE,
		"a screen nothing opened goes back to the menu")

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


#A character document as something outside this game would write it: no
#converted values, a modifier on an ordinary ability, one used capability, and an
#item the character is carrying.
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


#FUNCTION: The rows the sheet shows
#Params: None
#Returns: the sheet's children in order
func _sheet() -> Array:
	return editor.get_node("ScrollContainer/VBoxContainer").get_children()


func _labels() -> Array:
	var out = []
	for child in _sheet():
		if child.get_class() == "Label":
			out.append(child.text)
	return out


func _value_for(label: String) -> String:
	var children = _sheet()
	for i in range(children.size()):
		if children[i].get_class() == "Label" and children[i].text == label:
			if i + 1 < children.size() and children[i+1].get_class() == "LineEdit":
				return children[i+1].text
	return ""


func _set_value(label: String, value: String) -> void:
	var children = _sheet()
	for i in range(children.size()):
		if children[i].get_class() == "Label" and children[i].text == label:
			if i + 1 < children.size() and children[i+1].get_class() == "LineEdit":
				children[i+1].text = value
				return
	_check(false, "the sheet has a row for " + label)


#The first capacity panel whose name matches, upper case; "" matches a new one.
func _panel_named(cap_name: String):
	for child in _sheet():
		if child.get_class() == "PanelContainer":
			var named = child.get_node("MarginContainer/Rows/CapName").text
			if named.to_upper() == cap_name:
				return child
	return null


func _picker_system() -> String:
	var picker = editor.get_node("Header/SystemRow/SystemOption")
	if picker.get_selected() < 0:
		return ""
	return picker.get_item_text(picker.get_selected())


func _select_system(system: String) -> void:
	var picker = editor.get_node("Header/SystemRow/SystemOption")
	for i in range(picker.get_item_count()):
		if picker.get_item_text(i) == system:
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


func _has_cap(doc: Dictionary, cap_name: String) -> bool:
	for cap in doc.get("player_capabilities", []):
		if str(cap.get("name")) == cap_name:
			return true
	return false


func _cap_score(doc: Dictionary, cap_name: String):
	for cap in doc.get("player_capabilities", []):
		if str(cap.get("name")).to_upper() == cap_name.to_upper():
			return int(cap.get("score"))
	return -1


#The capabilities that are part of the sheet the player sees, in document order.
func _displayed_caps(doc: Dictionary) -> Array:
	var out = []
	for cap in doc.get("player_capabilities", []):
		if str(cap.get("Game_Name")) != "NA":
			out.append(str(cap.get("name")))
	return out


#Every capability, as one line each: what a document round trip has to preserve.
func _cap_summary(doc: Dictionary) -> Array:
	var out = []
	for cap in doc.get("player_capabilities", []):
		out.append("%s|%s|%s|%s|%s|%s" % [str(cap.get("name")), str(cap.get("score")),
			str(cap.get("Game_Name")), str(cap.get("Game_Raw")), str(cap.get("Game_Value")),
			str(cap.get("Game_toDisplay"))])
	return out


#The value the document holds for each label, so a sheet's numbers can be
#compared to what was typed under those labels.
func _label_values(doc: Dictionary, labels: Array) -> Dictionary:
	var out = {}
	for cap in doc.get("player_capabilities", []):
		if labels.has(str(cap.get("name"))):
			out[str(cap.get("name"))] = str(cap.get("score"))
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
