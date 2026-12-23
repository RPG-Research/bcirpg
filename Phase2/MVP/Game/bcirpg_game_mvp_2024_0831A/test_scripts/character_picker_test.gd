#CHARACTER PICKER TEST:
#	Headless test for the screen a character is chosen on. What it checks is
#	what that screen is for: the characters the player has are listed and one can
#	be chosen, a character whose file will not read is shown rather than hidden,
#	and making one or changing one is a request the editor reads (which document
#	to open, and a way back here) rather than something this screen does itself.
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/character_picker_test.tscn
#	Exits non-zero on failure.

extends Node

const Screen = preload("res://Screens/CharacterPicker.tscn")
const CharacterDocument = preload("res://gamePlay/CharacterDocument.gd")
const CharacterTemplate = preload("res://globalScripts/playerCharacterTemplate.gd")

const PICKER_PATH = "res://Screens/CharacterPicker.tscn"

var failures = 0


func _ready() -> void:
	yield(get_tree(), "idle_frame")
	yield(_run(), "completed")
	get_tree().quit(failures)


func _run() -> void:
	print("--- character picker test ---")
	var session = get_node("/root/GameCurrent")
	session.pending_character_path = ""
	session.edit_character_path = ""
	session.return_path = ""

	#No characters yet.
	var screen = yield(_show(), "completed")
	_check(_node(screen, "EmptyLabel").visible, "with no characters, the screen says so")
	_check(_node(screen, "Buttons/But_Choose").disabled, "and there is nothing to choose")
	_check(_node(screen, "Buttons/But_Edit").disabled, "and nothing to edit")
	_check(_node(screen, "Buttons/But_New").has_focus(),
		"so the keyboard starts on making one")
	_leave(screen)
	yield(get_tree(), "idle_frame")

	#A character the player has: listed with its system, and choosable.
	var path = _write_character("Probe Character")
	_check(path != "", "a character can be written")
	screen = yield(_show(), "completed")
	var characters = _node(screen, "ItemList")
	_check(characters.get_item_count() == 1, "and is the one the picker lists")
	#The row says the system's English name, which is what the library calls it;
	#	the id it is stored under is what the editor's picker offers beside it.
	_check(str(characters.get_item_text(0)) == "Probe Character  —  OpenD6 System",
		"under its name and the system it is written in")
	_check(not _node(screen, "Buttons/But_Choose").disabled, "and it can be chosen")
	_check(not _node(screen, "Buttons/But_Edit").disabled, "and it can be edited")
	_check(screen.chosen_path() == path, "and the character that would be chosen is the one selected")
	_check(_node(screen, "Buttons/But_Choose").has_focus(), "with the keyboard on it")

	#A file that will not read is shown with its error, the way a broken save is.
	var broken = "user://characters/not_a_character.json"
	_write(broken, "{\"not\": \"a character\"}")
	screen._refresh()
	_check(characters.get_item_count() == 2, "a file that is not a character is listed too")
	var broken_row = -1
	for row in range(characters.get_item_count()):
		if str(characters.get_item_metadata(row)) == broken:
			broken_row = row
	_check(broken_row >= 0 and characters.is_item_disabled(broken_row),
		"disabled, so it cannot be chosen")
	_check(str(characters.get_item_text(broken_row)).find("cannot be read") != -1,
		"with the reason it cannot")
	#Nothing selected is nothing to choose: a disabled row cannot be selected, so
	#	this is the state Choose has to answer for.
	characters.unselect_all()
	_check(screen.chosen_path() == "", "and with nothing selected there is nothing to choose")

	#The character already chosen for the new game is the one selected, so
	#	opening this screen twice does not lose the choice.
	session.pending_character_path = path
	screen._refresh()
	_check(screen.chosen_path() == path, "the character already chosen is the one selected")

	#And the same choice when that file has since gone bad: a row that will not read
	#	is nothing to choose or edit, even as the character the new game was told to
	#	use. chosen_path() answers "" for it, so an enabled button would do nothing.
	session.pending_character_path = broken
	screen._refresh()
	_check(screen.chosen_path() == "" and _node(screen, "Buttons/But_Choose").disabled
			and _node(screen, "Buttons/But_Edit").disabled,
		"a chosen character whose file will not read is neither choosable nor editable")

	#Both doors into the editor are one request: which document to open, and where
	#	to come back to. A blank sheet is a new character; a document is a change to
	#	one the player already has.
	screen.begin_character(path)
	_check(session.edit_character_path == path,
		"editing a character hands its document to the editor")
	_check(session.return_path == PICKER_PATH, "and tells it to come back here")

	screen.begin_character("")
	_check(session.edit_character_path == "", "making a character asks the editor for a blank sheet")
	_check(session.return_path == PICKER_PATH, "and tells it to come back here the same way")

	session.pending_character_path = ""
	_leave(screen)
	_remove(path)
	_remove(broken)
	yield(get_tree(), "idle_frame")


func _show():
	var screen = Screen.instance()
	get_tree().root.add_child(screen)
	yield(get_tree(), "idle_frame")
	return screen


func _leave(screen) -> void:
	screen.queue_free()


func _node(screen, path: String) -> Node:
	return screen.get_node("Background/MarginContainer/Rows/" + path)


func _write_character(name_text: String) -> String:
	var template = CharacterTemplate.new()
	template.id = CharacterDocument.default_id(name_text)
	template.name = name_text
	template.system = "OPEND6"
	var path = CharacterDocument.file_path(CharacterDocument.DEFAULT_DIR, template.id)
	var written = CharacterDocument.save_to(path, CharacterDocument.document(template))
	if not written.ok:
		print("      (the character would not write: " + str(written.errors) + ")")
		return ""
	return path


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
