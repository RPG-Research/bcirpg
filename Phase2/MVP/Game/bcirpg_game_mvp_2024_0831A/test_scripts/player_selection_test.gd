#PLAYER SELECTION TEST:
#	Headless test for the screen a new game is set up on. What it checks is what
#	that screen is for: the module it will play, the genres to choose from, the
#	character who plays it, and the one rule the screen carries - a game is
#	started only once there is a module and a character, and a character whose
#	file is gone is not a character.
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/player_selection_test.tscn
#	Exits non-zero on failure.

extends Node

const Selection_Scene = preload("res://Screens/PlayerSelection.tscn")
const ModuleLocations = preload("res://gamePlay/ModuleLocations.gd")
const CharacterDocument = preload("res://gamePlay/CharacterDocument.gd")
const CharacterTemplate = preload("res://globalScripts/playerCharacterTemplate.gd")
const Genre_Layer := preload("res://globalScripts/GAL_Lookups.gd")

var failures = 0


func _ready() -> void:
	yield(get_tree(), "idle_frame")
	yield(_run(), "completed")
	get_tree().quit(failures)


func _run() -> void:
	print("--- player selection test ---")
	var session = get_node("/root/GameCurrent")
	#The screen is opened for a new game, which is what the game itself does
	#	before it hands the module and the genre over.
	session.pending_module_path = ""
	session.pending_character_path = ""
	var screen = Selection_Scene.instance()
	add_child(screen)
	yield(get_tree(), "idle_frame")

	#The keyboard starts on what the screen is still missing: the module the game
	#	ships is a module, so the character is what it has to ask for.
	var choose_character = screen.get_node("VBoxContainer/CharacterRow/But_ChooseCharacter")
	_check(choose_character.has_focus(),
		"with no character chosen, the keyboard starts on choosing one")

	#What the screen hands the game it is about to start.
	var module_label = screen.get_node("VBoxContainer/ModuleRow/ModuleLabel")
	_check(str(module_label.text).begins_with("Module: "),
		"the module it will play is named")
	_check(str(module_label.hint_tooltip) == str(module_label.text),
		"with the whole name in the tooltip, since the label is clipped")
	_check(screen._module_path() == ModuleLocations.DEFAULT_PATH,
		"and that is the module the game ships when the player chooses none")

	#The module is chosen from a list of the modules the game can see - the game's
	#own and the player's - rather than from a file browser, which a web build has
	#no filesystem behind.
	screen._on_But_ChooseModule_pressed()
	var module_list = screen.get_node("ModuleDialog/ModulesList")
	_check(module_list.get_item_count() > 0, "choosing a module lists the modules the game can see")
	var default_row = -1
	for row in range(module_list.get_item_count()):
		if str(module_list.get_item_metadata(row)) == ModuleLocations.DEFAULT_PATH:
			default_row = row
	_check(default_row >= 0 and not module_list.is_item_disabled(default_row),
		"including the one a new game plays by default")

	#A module the player has put in user://modules is listed beside it, and
	#choosing it is what this game plays.
	var player_module = ModuleLocations.USER_DIR + "/Selection_Test.json"
	Directory.new().make_dir_recursive(ModuleLocations.USER_DIR)
	_write(player_module, _read(ModuleLocations.DEFAULT_PATH))
	screen._on_But_ChooseModule_pressed()
	var player_row = -1
	for row in range(module_list.get_item_count()):
		if str(module_list.get_item_metadata(row)) == player_module:
			player_row = row
	_check(player_row >= 0, "and a module the player brought is listed too")
	if player_row >= 0:
		module_list.select(player_row)
		screen._on_ModuleDialog_confirmed()
		_check(session.pending_module_path == player_module,
			"choosing one is what this game would play")
		_check(screen._module_path() == player_module, "and the screen says so")
	_remove(player_module)

	var genre_option = screen.get_node("VBoxContainer/GenreRow/GenreOption")
	_check(genre_option.get_item_count() > 0, "the genres to choose from are listed")
	var chosen = get_node("/root/GlobalSaveInstance").settingsInstance.genre_selection
	var found = false
	for i in range(genre_option.get_item_count()):
		if str(genre_option.get_item_metadata(i)) == chosen:
			found = true
	_check(found, "including the player's own genre, which is where the list starts")
	_check(genre_option.get_item_count() > 0
			and str(genre_option.get_item_metadata(genre_option.get_selected())) == chosen,
		"and it is the one selected")
	_check(str(genre_option.get_item_metadata(0)) == "FANTASY"
			and str(genre_option.get_item_text(0)) == "FANTASY  —  Fantasy",
		"and each is shown as the library spells its id, with the name it gives it")
	_check(session.pending_genre == chosen,
		"and the choice is put where the game will read it")

	#The character the game will play, and the rule this screen carries: Start is
	#	offered only once there is one. (The module half of the rule is satisfied
	#	by the module the game ships, which is why the character is what is asked
	#	for here.)
	var character_label = screen.get_node("VBoxContainer/CharacterRow/CharacterLabel")
	var start_button = screen.get_node("VBoxContainer/But_StartGame")
	_check(str(character_label.text) == "Character: not chosen yet",
		"a new game says it has no character yet")
	_check(start_button.disabled, "and cannot be started without one")

	var path = _write_character("Probe Character")
	session.pending_character_path = path
	screen._show_current_character()
	screen._update_start()
	_check(str(character_label.text) == "Character: Probe Character  (OpenD6 System)",
		"choosing a character names it on the row, with the system its sheet is in")
	#The genre a row shows is the name; a genre the library has no name for is
	#	shown as its id, which is what a game stores and a module tags its text with.
	var GAL_Library = Genre_Layer.new()
	_check(GAL_Library.get_genre_name("SCIENCE_FICTION") == "Science Fiction"
			and GAL_Library.get_genre_label("SCIENCE_FICTION") == "SCIENCE_FICTION  —  Science Fiction",
		"a genre the library names is shown with its name")
	_check(GAL_Library.get_genre_name("WESTERN") == "" and GAL_Library.get_genre_shown("WESTERN") == "WESTERN"
			and GAL_Library.get_genre_label("WESTERN") == "WESTERN",
		"and one it has no name for shows as its id")
	_check(not start_button.disabled, "and the game can then be started")

	#The picker's door: this screen tells it, before opening it, that it is the
	#	character step of a new game rather than the characters themselves, which
	#	is the difference the picker offers Choose on (CharacterPicker.gd). Said
	#	by a call of its own so it can be checked without a screen changing under
	#	the test.
	session.characters_return_path = ""
	screen.begin_character_picker()
	_check(session.characters_return_path == "res://Screens/PlayerSelection.tscn",
		"opening the character picker says it is this game's character step")

	#A file that is not there is not a character, whatever the row was told.
	session.pending_character_path = "user://characters/not_there.json"
	screen._update_start()
	_check(start_button.disabled, "a character whose file is gone leaves Start refused")
	session.pending_character_path = ""
	_remove(path)
	screen.queue_free()
	yield(get_tree(), "idle_frame")


# A character document in user://characters, the way the character screen writes
# one: the screen about to be checked only ever holds its path.
func _write_character(name_text: String) -> String:
	var template = CharacterTemplate.new()
	template.id = CharacterDocument.default_id(name_text)
	template.name = name_text
	template.system = "OPEND6"
	#Every character carries all of the abilities, and a document names the backend
	#	set it was converted into (CharacterDocument.validate), so this one has them.
	template.populate_default_character()
	var path = CharacterDocument.file_path(CharacterDocument.DEFAULT_DIR, template.id)
	var written = CharacterDocument.save_to(path, CharacterDocument.document(template))
	if not written.ok:
		print("      (the character would not write: " + str(written.errors) + ")")
		return ""
	return path


func _read(path: String) -> String:
	var file = File.new()
	if file.open(path, File.READ) != OK:
		return ""
	var text = file.get_as_text()
	file.close()
	return text


func _write(path: String, text: String) -> void:
	var file = File.new()
	if file.open(path, File.WRITE) == OK:
		file.store_string(text)
		file.close()


func _remove(path: String) -> void:
	if File.new().file_exists(path):
		Directory.new().remove(path)


func _check(condition: bool, what: String) -> void:
	if condition:
		print("PASS  " + what)
	else:
		failures = failures + 1
		print("FAIL  " + what)
