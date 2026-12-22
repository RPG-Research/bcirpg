#CHARACTER EDITOR:
#	The game's one character screen: build a character, open one, save it, or
#	export it. Starting a game is not this screen's job: the new game screen
#	chooses the module and the genre, and starts the game. What Save writes is
#	the character document
#	(Documentation/CharacterSchema.md) through CharacterDocument — the same
#	document a save embeds as its character block, and the one the game loads.
#	CSV is the interchange format, not storage: a sheet written in another system
#	comes in through Open and is mapped by GSP.char_sheet_converter, the way the
#	sample sheets in _userFiles were meant to be brought in; Export CSV writes
#	the sheet back out in the notation it is in, for handing to another table.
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

const Perc_Cap = preload("res://UserInterface/Capacity.tscn")
const Cap_New_Button = preload("res://UserInterface/Option.tscn")
const CharacterDocument = preload("res://gamePlay/CharacterDocument.gd")

#GSP is to hold instantiated GSP_Layer; needed for calling necessary conversion functionality
const Game_Layer := preload("res://globalScripts/GSP_Lookups.gd")
onready var GSP = Game_Layer.new()

#The game system the sheet is edited in: the character's own system when it has
#one, else the player's setting. The picker changes it.
var editor_system = ""

#The "Add New Capacity" button, so a capacity made later lands where it belongs
var add_cap_button = null

#Browser builds pass csv text through this file to use the built-in csv functions
const CSV_TEMP_PATH = "user://csv_temp.csv"

func _ready() -> void:
	#A character of this screen's own: a blank one, or the document the picker
	#	handed over when it opened this screen for Edit... (see the header).
	#	The path and the return path are read once, so neither is left pending for
	#	the next screen.
	var opening = str(session.edit_character_path)
	session.edit_character_path = ""
	character = playerCharacterTemplate.new()
	#Back goes where this screen was opened from. The picker is the only door to
	#it now that the menu carries no Characters entry, and a character made or
	#changed here is saved and then chosen there.
	$Actions/But_Cancel.next_scene_path = session.return_path if session.return_path != "" \
		else MENU_SCENE
	session.return_path = ""
	_fill_system_options()
	if opening == "":
		#A blank sheet, in the system the player's setting names. The keyboard
		#	starts on the first thing this screen is for: opening a character.
		#	Starting a game is not something this screen does - it is done from the
		#	new game screen, which chooses the module and the genre first.
		_select_system(_starting_system())
		_populate_output_character_format()
		$Actions/But_OpenFile.call_deferred("grab_focus")
	else:
		#A character to change: reading the document in is what Open does with a
		#	file chosen by hand, and the system and the sheet come from it. The
		#	keyboard starts on saving the change the player came here to make.
		_open_character_document(opening)
		$Actions/Save_Button.call_deferred("grab_focus")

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
		picker.add_item(str(option))


#FUNCTION: Point the picker at a system
#Params: the system's name
#Returns: Nothing; a system this build has no rules for is added to the list, so
#	a character keeps the notation it was written in rather than being silently
#	edited in another one (the way a module's items keep theirs)
func _select_system(system: String) -> void:
	var picker = $Header/SystemRow/SystemOption
	editor_system = system
	var index = -1
	for i in range(picker.get_item_count()):
		if picker.get_item_text(i) == system:
			index = i
	if index < 0 and system != "":
		picker.add_item(system)
		index = picker.get_item_count() - 1
	if index < 0 and picker.get_item_count() > 0:
		index = 0
		editor_system = picker.get_item_text(0)
	if index >= 0:
		picker.select(index)


#FUNCTION: The player chose another system
#Params: the chosen item's index
#Returns: Nothing; the sheet is rebuilt in the chosen system's rows. What was
#	typed here is not carried across systems: the rows and what they mean differ.
func _on_SystemOption_item_selected(index: int) -> void:
	_select_system($Header/SystemRow/SystemOption.get_item_text(index))
	character.player_capabilities.clear()
	_clear_char_sheet()
	_populate_output_character_format()
	_say("Sheet rebuilt for " + editor_system + ".")


#FUNCTION open file dialog
#Params: none
#Returns: Nothing; all work done in function
#Notes: decides how to open a file based on whether or not javascript is present (HTML5 build)
#	non-HTML5 versions continue in _on_FileDialog_file_selected
#	HTML5 continues in _js_populate_preset_character_format, which reads a csv
#	sheet: the browser's dialog hands back the text of the file, not its path
func _open_file_dialog():
	if OS.has_feature('JavaScript'):
		var file_text = yield(JavaScriptFileManager.open_file_dialog_get_text(), "completed")
		_clear_char_sheet()
		_js_populate_preset_character_format(file_text)
	else:
		$FileDialog.popup()


#FUNCTION: Build the sheet the player edits
#Params: None
#Returns: Nothing; all work done in function
#Notes: A character that already has capabilities shows its own rows, in the
#	notation it carries, so what was opened is what is edited. A character
#	without any shows the rows the chosen system expects.
func _populate_output_character_format():
	var has_caps = not character.player_capabilities.empty()
	if editor_system == "BCIRPG_PERCENTILE":
		if not has_caps:
			character.is_output_B = false
			character.output_A_label = ""
	elif not has_caps && GSP.get_game_input_type(editor_system).strip_edges(true,true).to_upper() == "INT":
		character.is_output_B = false

	_add_text_row("NAME", str(character.name))
	_add_text_row("PROFESSION", str(character.profession))
	_add_text_row("QUOTE", str(character.quote))
	if has_caps:
		for pc_cap in character.player_capabilities:
			#A converted backend value: the conversion writes it again when the
			#sheet is read, so it is not a row the player edits
			if str(pc_cap.Game_Name) == "NA":
				continue
			if _is_capacity(pc_cap):
				_add_capacity_panel(pc_cap)
			else:
				_add_text_row(_row_label(pc_cap), _row_value(pc_cap))
	else:
		for label in _system_labels():
			_add_text_row(label, _blank_value())
	_add_capability_button()


#FUNCTION: The rows a system expects on a blank sheet
#Params: None
#Returns: the labels, upper case, in the system's own order
#Notes: Display values were decided by the lookup layer, so the setting no
#	longer chooses them: the picker does.
func _system_labels() -> Array:
	if editor_system == "BCIRPG_PERCENTILE":
		return character.source_backend_capabilities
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


#FUNCTION: The label a capability is edited under
#Params: the capability
#Returns: its name, or the name it has in its system's notation when it was
#	entered as that system's number
func _row_label(pc_cap) -> String:
	var label = str(pc_cap.name) if pc_cap.name != null else ""
	if label == "":
		label = str(pc_cap.Game_Name) if pc_cap.Game_Name != null else ""
	return label.strip_edges(true,true).to_upper()


#FUNCTION: The value a capability is edited as
#Params: the capability
#Returns: the notation it came from when it has one ("3D+1"), else its score
func _row_value(pc_cap) -> String:
	if pc_cap.Game_Raw != null && str(pc_cap.Game_Raw) != "":
		return str(pc_cap.Game_Raw)
	if pc_cap.Game_Extras != null:
		return str(int(pc_cap.Game_Value)) + "D+" + str(pc_cap.Game_Extras)
	return str(pc_cap.score)


#FUNCTION: Is this capability one a capacity panel holds?
#Params: the capability
#Returns: true when it carries a field only a panel writes
#Notes: A row writes none of these and the panel writes all of them, starting
#	with a duration the template leaves at -1. `score`, `modifier`, `defend` and
#	`attack` are ordinary capability fields that play reads, so they do not
#	decide this: a character's ability with a modifier is still a row.
func _is_capacity(pc_cap) -> bool:
	return pc_cap.recharge || pc_cap.reload || pc_cap.use_range != 0 || \
		pc_cap.duration != -1 || pc_cap.impact_amount != 0 || \
		pc_cap.uses_max != 0 || pc_cap.uses_current != 0 || \
		(pc_cap.impact_target != null && str(pc_cap.impact_target) != "")


#FUNCTION: Add one editable row
#Params: the label the row is read back by, and its value
#Returns: Nothing; all work done in function
func _add_text_row(label: String, value: String) -> void:
	var textLine = Label.new()
	$ScrollContainer/VBoxContainer.add_child(textLine)
	textLine.text = label
	var textBox = LineEdit.new()
	$ScrollContainer/VBoxContainer.add_child(textBox)
	textBox.text = value


#FUNCTION: Add one capacity panel, filled in
#Params: the capability it describes
#Returns: Nothing; all work done in function
#Notes: The same panel "Add New Capacity" makes, so a character's capacities come
#	back the way they went in.
func _add_capacity_panel(pc_cap) -> void:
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
	_wire_capacity(panel)


#FUNCTION: Connect a capacity's Remove button to this screen
#Params: the capacity panel
#Returns: Nothing; all work done in function
func _wire_capacity(panel) -> void:
	var remove_button = panel.get_node("MarginContainer/Rows/But_RemCap")
	remove_button.cap_setting = panel
	remove_button.connect("rem_cap_pressed", self, "_on_rem_cap_pressed")


#FUNCTION populate preset character format
#Params: file we have opened and are reading
#Returns: Nothing; all work done in function
#Notes: This adjusts  output using what we know, that is: set character sheet format, and a csv that
#	has all headers in the top line, and all values in the next line
#	NOTE: this assumes we have matching lines, and our csv matches
#	The sheet is not read into the character until it is saved: a csv is another
#	table's sheet, and the picker says which system's notation it is written in.
func _populate_preset_character_format(file:File):
	#Character files are one header line and one value line; get_csv_line handles quoted fields
	var csvStrHeaderArray = file.get_csv_line()
	var csvStrContentsArray = file.get_csv_line()
	for i in csvStrHeaderArray.size():
		#Skip empty headers, e.g. from a trailing comma in older saves
		if csvStrHeaderArray[i].strip_edges() == "":
			continue
		#make a new textbox for each header piece
		var textLine = Label.new()
		$ScrollContainer/VBoxContainer.add_child(textLine)
		textLine.text = csvStrHeaderArray[i].to_upper()

		#match to content, assuming it exists and aligns
		if(csvStrContentsArray.size() > i):
			var textBox = LineEdit.new()
			$ScrollContainer/VBoxContainer.add_child(textBox)
			textBox.text = csvStrContentsArray[i]

	_add_capability_button()

	# Set focus order for dynamically created LineEdit fields
	var previous_control = $Actions/Save_Button
	for child in $ScrollContainer/VBoxContainer.get_children():
		if child is LineEdit:
			child.focus_previous = previous_control.get_path()
			previous_control.focus_next = child.get_path()
			previous_control = child

	# Connect the last LineEdit back to the first button
	if previous_control != $Actions/Save_Button:
		previous_control.focus_next = $Actions/But_OpenFile.get_path()

#FUNCTION populate preset character format (javascript version)
#Params: string containing the text of the file we read with javascript
#Returns: Nothing; all work done in function
#Notes: writes the text to a temp file so the browser uses the same built-in csv parsing as desktop
func _js_populate_preset_character_format(file_text: String):
	var file = File.new()
	if file.open(CSV_TEMP_PATH, File.WRITE) != OK:
		print("Failed to open ", CSV_TEMP_PATH, " for writing.")
		return
	file.store_string(file_text)
	file.close()
	file.open(CSV_TEMP_PATH, File.READ)
	_populate_preset_character_format(file)
	file.close()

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

#FUNCTION: Open the character file the player chose
#Params: the file's path
#Returns: Nothing; a .json is a character document, anything else is read as a
#	csv sheet
func _on_FileDialog_file_selected(path):
	if path.get_extension().to_lower() == "json":
		_open_character_document(path)
	else:
		_clear_char_sheet()
		var file = File.new()
		#read the text in the file, save it in the variable a
		file.open(path, File.READ)
		_populate_preset_character_format(file)
		file.close()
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
	_say("Opened " + str(character.name) + " (" + editor_system + ").")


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
#Params: None
#Returns: Nothing; all work done in function
#Notes: One pass over the rows: a labelled row is a capability the label names, a
#	capacity panel is a capability with a panel's own fields. A percentile sheet
#	is read straight into the backend values it is kept as; a system sheet is read
#	in its own notation and converted by GSP.char_sheet_converter, which is how an
#	imported sheet becomes backend values too.
#	The character's inventory is not touched: the sheet is the sheet. A character
#	opened from a document keeps what it carries through a save of it.
func _read_sheet_into_character() -> void:
	character.clear_character()
	character.system = editor_system
	var is_percentile = editor_system == "BCIRPG_PERCENTILE"
	if is_percentile:
		character.populate_default_character()
	var char_labels = []
	var char_values_A = []
	var char_values_B = []

	var rows = $ScrollContainer/VBoxContainer.get_children()
	var i = 0
	while i < rows.size():
		var child_box = rows[i]
		if child_box.get_class() == "Label":
			var row_label = child_box.text.strip_edges(true,true).to_upper()
			var row_value = ""
			#The value box follows its label; a label for a capacity panel does not
			if i + 1 < rows.size() && rows[i+1].get_class() == "LineEdit":
				row_value = rows[i+1].text
				i = i + 1
			if row_label != "":
				_read_row(row_label, row_value, is_percentile, char_labels, char_values_A, char_values_B)
		elif child_box.get_class() == "PanelContainer":
			character.player_capabilities.append(_read_capacity(child_box))
		i = i + 1

	if is_percentile:
		#Derived values must be calculated before they are copied to output:
		character.set_health()
		character.set_defense()
		#A percentile sheet is single-valued: the score is the output
		character.is_output_B = false
		character.output_A_label = ""
		var char_labels_perc = []
		var char_scores_A = []
		for pc_cap in character.player_capabilities:
			pc_cap.Game_Name = pc_cap.name
			pc_cap.Game_Value = pc_cap.score
			char_labels_perc.append(pc_cap.name)
			char_scores_A.append(pc_cap.score)
		character.output_labels = char_labels_perc
		character.output_scores_A = char_scores_A
	else:
		#Output capabilities are created here, for general input.
		var out_index = 0
		for named in char_labels:
			if char_values_A.size() >= out_index + 1:
				var current = character.Capability_Source.new()
				#The row's label names the capability as well as the notation it
				#was entered in; the conversion writes the backend values beside it
				current.name = named
				current.Game_Name = named
				current.Game_toDisplay = false
				current.Game_Value = char_values_A[out_index]
				if character.is_output_B && char_values_B.size() >= out_index + 1:
					current.Game_Extras = char_values_B[out_index]
					current.Game_Raw = str(char_values_A[out_index]) + "D+" + str(char_values_B[out_index])
				else:
					current.Game_Raw = str(current.Game_Value)
				character.player_capabilities.append(current)
				out_index = out_index + 1
	#	Ref: char_sheet_converter (game:String, source_char:playerCharacterTemplate, char_in:bool)
		character = GSP.char_sheet_converter(editor_system, character, true)


#FUNCTION: Read one labelled row into the character
#Params: the row's label, its value, whether the sheet is percentile, and the
#	collections a system sheet's values are gathered in
#Returns: Nothing; all work done in function
func _read_row(row_label: String, row_value: String, is_percentile: bool,
		char_labels: Array, char_values_A: Array, char_values_B: Array) -> void:
	match row_label:
		"NAME":
			character.name = row_value
		"PROFESSION":
			character.profession = row_value
		"QUOTE":
			character.quote = row_value
		_:
			if is_percentile:
				var pc_cap = _capability_named(row_label)
				if pc_cap == null:
					pc_cap = character.Capability_Source.new()
					pc_cap.name = row_label
					character.player_capabilities.append(pc_cap)
				#A percentile score is kept as it was typed; the callers int() it
				pc_cap.score = row_value
				return
			char_labels.append(row_label)
			if character.is_output_B:
				#Multi-part values, like OpenD6's #D+#: score, label, bonus
				var split_at = row_value.find(character.output_A_label)
				if split_at >= 0:
					char_values_A.append(int(row_value.substr(0, split_at)))
					char_values_B.append(int(row_value.substr(split_at + 1, row_value.length() - 1)))
				else:
					char_values_A.append(int(row_value))
					char_values_B.append(0)
			else:
				char_values_A.append(int(row_value))


#FUNCTION: The capability a row's label names
#Params: the label, upper case
#Returns: the capability, or null when the character does not have it
func _capability_named(cap_name: String):
	for pc_cap in character.player_capabilities:
		if str(pc_cap.name).strip_edges(true,true).to_upper() == cap_name:
			return pc_cap
	return null


#FUNCTION: Read one capacity panel
#Params: the panel the player filled in
#Returns: the capability it describes
#Notes: A percentile panel's score is the backend value itself; a system panel's
#	score is written in that system's notation, and the conversion fills the
#	backend in (Game_toDisplay = false keeps it out of the sheet's own output).
func _read_capacity(panel):
	var pc_cap = character.Capability_Source.new()
	for cap_item in panel.get_node("MarginContainer/Rows").get_children():
		if cap_item.get_class() == "Label" || cap_item.get_name() == "But_RemCap":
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
	print ("Cap values saved as: " + pc_cap.to_string())
	return pc_cap


func _on_Save_Button_pressed():
	_read_sheet_into_character()
	_save_character_document()


#FUNCTION export character csv
#Params: none
#Returns: Nothing; all work done in function
#Notes: This writes the sheet out in the notation it is in, for another table to
#	read. The character's own file is the document Save writes; a name that is
#	free text is made safe for a path here as it is there.
func _on_But_ExportCSV_pressed() -> void:
	_read_sheet_into_character()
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
		file_path = CSV_TEMP_PATH

	var file = File.new()
	if file.open(file_path, File.WRITE) == OK:
		var header_row = PoolStringArray(["Name","Profession","Quote"])
		var value_row = PoolStringArray([str(character.name), str(character.profession), str(character.quote)])
		for val in character.player_capabilities:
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
#Notes: Connecting to a capacity's internal button signal, this function's goal is
#	to remove the capacity on the button pressed from the character sheet.
func _on_rem_cap_pressed(cap_par: Node) -> void:
	$ScrollContainer/VBoxContainer.remove_child(cap_par)
	cap_par.queue_free()

#FUNCTION helper add cap pressed
#Params: NA, this is currently un-used. Retained to salvage the options button
#Returns: Nothing; all work done in function
#Notes: Adds a new capacity at the bottom of the character sheet, saving the parent node
#	so it can be removed regardless of order
func _on_new_cap_pressed(NA: String) -> void:
	var new_cap = Perc_Cap.instance()
	$ScrollContainer/VBoxContainer.add_child(new_cap)
	_wire_capacity(new_cap)
	#Capacities are made where the button that makes them is
	if add_cap_button != null:
		$ScrollContainer/VBoxContainer.move_child(new_cap, add_cap_button.get_index())

func _add_capability_button() -> void:
	#Add a button to add new capacities at the bottom:
	var add_cap_but = Cap_New_Button.instance()
	add_cap_but.text = "Add New Capacity"
	add_cap_but.destinationLabel = "NA"
	$ScrollContainer/VBoxContainer.add_child(add_cap_but)
	add_cap_but.connect("option_pressed", self, "_on_new_cap_pressed")
	add_cap_button = add_cap_but


#FUNCTION: Tell the player what happened
#Params: the message
#Returns: Nothing; the screen says what it did beside the buttons rather than in
#	a popup over the sheet, so a save can be repeated without dismissing one. It
#	is printed, too, so a driven run can read it back.
func _say(message: String) -> void:
	print(message)
	$Status.text = message
