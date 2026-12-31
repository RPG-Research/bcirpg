#CHARACTER PICKER TEST:
#	Headless test for the screen a character is kept on. What it checks is what
#	that screen is for: the characters the player has are listed, one can be
#	chosen when a game is in hand, one can be made, changed and deleted, and a
#	character whose file will not read is shown rather than hidden - written dim,
#	the way a broken save is, and deletable, which is the one thing left to do
#	with it.
#	Which character the buttons act on is the row the player chose rather than
#	the list's selection (Screens/CharacterPicker.gd), so a check that wants a
#	button to mean something chooses a row first, the way a click or Enter on one
#	does.
#	It also checks the screen's two doors, which is what it says it is on: from
#	the menu it is the characters themselves, and from a new game it is the
#	character step, which offers Choose and returns to the screen it came from.
#	The door is a field this screen reads once and hands back when it opens the
#	editor, because the editor is the one way out that comes back here
#	(GameCurrent.characters_return_path).
#	Making one or changing one is a request the editor reads (which document to
#	open, and a way back here) rather than something this screen does itself.
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/character_picker_test.tscn
#	Exits non-zero on failure.

extends Node

const Screen = preload("res://Screens/CharacterPicker.tscn")
const CharacterDocument = preload("res://gamePlay/CharacterDocument.gd")
const CharacterTemplate = preload("res://globalScripts/playerCharacterTemplate.gd")

const PICKER_PATH = "res://Screens/CharacterPicker.tscn"
const MENU_SCENE = "res://Screens/MenuScreen.tscn"
const GAME_DOOR = "res://Screens/PlayerSelection.tscn"

#The buttons of the bottom row, in the order the screen shows them.
const BUTTONS = ["But_Choose", "But_Edit", "But_Delete", "But_New", "But_Back"]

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
	session.characters_return_path = ""

	#The menu's door, which is the one that leaves nothing behind: the characters
	#	themselves, with no game in hand to choose one for.
	var screen = yield(_show(), "completed")
	_check(_title(screen) == "Characters",
		"opened from the menu, the screen is the characters themselves")
	_check(screen.return_scene == MENU_SCENE, "and Back goes back to the menu")
	_check(screen.choosing == false, "with no game in hand")
	_check(not _node(screen, "Buttons/But_Choose").visible,
		"so there is no Choose to press")
	_check(_node(screen, "EmptyLabel").visible, "with no characters, the screen says so")
	_check(_node(screen, "Buttons/But_Edit").disabled, "and there is nothing to edit")
	_check(_node(screen, "Buttons/But_Delete").disabled, "and nothing to delete")
	_check(_node(screen, "Buttons/But_New").has_focus(), "so the keyboard starts on making one")
	_check(_row_fits(screen), "and the row of buttons fits the window it is in")
	#The editor comes back here, and what comes back is this screen built again,
	#	reading the door again - so the door goes back with the request. From this
	#	door it is the empty field, which is the menu's.
	screen.begin_character("")
	_check(session.characters_return_path == "",
		"and opening the editor from the menu's door hands back the menu's")
	_leave(screen)
	yield(get_tree(), "idle_frame")

	#The new game screen's door, which leaves its own path behind.
	screen = yield(_show(GAME_DOOR), "completed")
	_check(_title(screen) == "Choose a Character",
		"opened from a new game, it is the character step")
	_check(screen.choosing == true, "with a game in hand")
	_check(_node(screen, "Buttons/But_Choose").visible, "so Choose is offered")
	_check(screen.return_scene == GAME_DOOR, "and Back returns to the new game screen")
	_check(session.characters_return_path == "",
		"and the door is read once rather than left pending")
	#And the same door is what a trip to the editor leaves: the picker the editor
	#	returns to is this screen again, and reads the door again. An empty field
	#	would make it the menu's - the game that opened it would lose its Choose.
	screen.begin_character("")
	var after_editor = str(session.characters_return_path)
	_check(after_editor == GAME_DOOR,
		"and opening the editor hands this door back, for the editor's return")
	_leave(screen)
	yield(get_tree(), "idle_frame")
	screen = yield(_show(after_editor), "completed")
	_check(screen.choosing and _node(screen, "Buttons/But_Choose").visible,
		"so the picker the editor comes back to is still the game's, offering Choose")
	_leave(screen)
	yield(get_tree(), "idle_frame")

	#A character the player has: listed with its system, and both choosable and
	#	editable when a game is in hand.
	var path = _write_character("Probe Character")
	_check(path != "", "a character can be written")
	screen = yield(_show(GAME_DOOR), "completed")
	var characters = _node(screen, "ItemList")
	_check(characters.get_item_count() == 1, "and is the one the picker lists")
	#The row says the system's English name, which is what the library calls it;
	#	the id it is stored under is what the editor's picker offers beside it.
	_check(str(characters.get_item_text(0)) == "Probe Character  —  OpenD6 System",
		"under its name and the system it is written in")
	_check(not _node(screen, "Buttons/But_Choose").disabled, "and it can be chosen")
	_check(not _node(screen, "Buttons/But_Edit").disabled, "and it can be edited")
	_check(screen.chosen_path() == path,
		"and the character that would be chosen is the one the screen rests on")
	_check(_node(screen, "Buttons/But_Choose").has_focus(), "with the keyboard on it")
	_leave(screen)
	yield(get_tree(), "idle_frame")

	#The same character from the menu: nothing to choose it for, so the keyboard
	#	starts on what can be done with it instead.
	screen = yield(_show(), "completed")
	_check(not _node(screen, "Buttons/But_Choose").visible, "from the menu it is still the characters")
	_check(_node(screen, "Buttons/But_Edit").has_focus(),
		"and the keyboard starts on the one thing to do with one")
	_leave(screen)
	yield(get_tree(), "idle_frame")

	#A file that will not read is shown with its error, the way a broken save is.
	var broken = "user://characters/not_a_character.json"
	_write(broken, "{\"not\": \"a character\"}")
	screen = yield(_show(), "completed")
	characters = _node(screen, "ItemList")
	_check(characters.get_item_count() == 2, "a file that is not a character is listed too")
	var broken_row = _row_of(characters, broken)
	_check(broken_row >= 0 and not characters.is_item_disabled(broken_row),
		"written dim rather than disabled, so it can still be pointed at")
	_check(str(characters.get_item_text(broken_row)).find("cannot be read") != -1,
		"with the reason it cannot")
	#Nothing chosen is nothing to act on: choosing is Enter on a row or a click,
	#	and the keyboard's walk is neither (see the screen's _on_ItemList_item_selected).
	screen._mark(-1)
	_check(screen.chosen_path() == "", "and with nothing chosen there is nothing to choose")
	_check(screen._delete_path() == "", "and nothing to delete either")
	_check(_node(screen, "Buttons/But_Choose").disabled
			and _node(screen, "Buttons/But_Edit").disabled
			and _node(screen, "Buttons/But_Delete").disabled,
		"and every button is dimmed until a row is")
	#The keyboard's walk moves the selection without choosing: it is how a player
	#	reaches the buttons past the list, so it cannot mean "this one".
	characters.walked_by_keyboard = true
	characters.select(broken_row)
	screen._on_ItemList_item_selected(broken_row)
	_check(screen.chosen_path() == "" and screen._delete_path() == "",
		"and a row only walked over is not chosen")
	characters.walked_by_keyboard = false

	#The character already chosen for the new game is the one selected, so
	#	opening this screen twice does not lose the choice.
	session.pending_character_path = path
	screen._refresh()
	_check(screen.chosen_path() == path, "the character already chosen is the one selected")
	_check(_node(screen, "ItemList").get_item_custom_bg_color(
			_row_of(_node(screen, "ItemList"), path)).a > 0.0,
		"and its row is drawn filled, so what the buttons would act on can be seen")

	#And the same choice when that file has since gone bad: a row that will not read
	#	is nothing to choose or edit, even as the character the new game was told to
	#	use. chosen_path() answers "" for it, so an enabled button would do nothing.
	session.pending_character_path = broken
	screen._refresh()
	_check(screen.chosen_path() == "" and _node(screen, "Buttons/But_Choose").disabled
			and _node(screen, "Buttons/But_Edit").disabled,
		"a chosen character whose file will not read is neither choosable nor editable")
	#Deleting is not: the file is real, whatever is in it.
	_check(screen._delete_path() == broken, "but it can still be deleted, since the file is there")
	#And Enter on that row is the buttons' own handlers, so it is refused there too
	#	and not only by the buttons standing dim. This door came in from the menu,
	#	where Enter opens the editor.
	screen._on_ItemList_item_activated(_row_of(_node(screen, "ItemList"), broken))
	_check(session.edit_character_path == "" and screen.chosen_path() == "",
		"and Enter on it opens nothing")
	session.pending_character_path = ""

	#Delete: the question names the character, the file goes, and the list is
	#	rebuilt from what is left rather than from what was on screen.
	screen._refresh()
	_choose_row(screen, _row_of(_node(screen, "ItemList"), broken))
	_check(not _node(screen, "Buttons/But_Delete").disabled, "a row that will not read can be deleted")
	_check(_node(screen, "Buttons/But_Choose").disabled
			and _node(screen, "Buttons/But_Edit").disabled,
		"while choosing and editing it are still refused")
	screen._on_But_Delete_pressed()
	_check(screen.pending_delete == broken, "Delete asks about the character that is chosen")
	_check(str(screen.delete_dialog.dialog_text).find("not_a_character") != -1,
		"naming it in the question")
	_check(str(screen.delete_dialog.dialog_text).find("cannot be read") != -1,
		"and saying that it cannot be read, which is why it is being deleted")
	screen._on_DeleteDialog_confirmed()
	_check(not File.new().file_exists(broken), "and confirming it removes the file")
	_check(_node(screen, "ItemList").get_item_count() == 1, "leaving the list without it")

	#And the same for a character that reads: the question says the name the row
	#	says, and the choice the new game was holding goes with the file.
	session.pending_character_path = path
	screen._refresh()
	screen._on_But_Delete_pressed()
	_check(str(screen.delete_dialog.dialog_text).find("Probe Character") != -1,
		"a character that reads is named as its row names it")
	_check(str(screen.delete_dialog.dialog_text).find("cannot be read") == -1,
		"and the question does not say it cannot be read")
	screen._on_DeleteDialog_confirmed()
	_check(not File.new().file_exists(path), "confirming removes that file too")
	_check(session.pending_character_path == "",
		"and a new game is not left holding a character that is gone")
	_check(_node(screen, "EmptyLabel").visible, "and with none left the screen says so again")
	#The keyboard is moved with call_deferred, so it lands on the next pass.
	yield(get_tree(), "idle_frame")
	_check(_node(screen, "Buttons/But_New").has_focus(), "so the keyboard goes back to making one")

	#Both doors into the editor are one request: which document to open, and where
	#	to come back to. A blank sheet is a new character; a document is a change to
	#	one the player already has.
	screen.begin_character("user://characters/probe_character.json")
	_check(session.edit_character_path == "user://characters/probe_character.json",
		"editing a character hands its document to the editor")
	_check(session.return_path == PICKER_PATH, "and tells it to come back here")

	screen.begin_character("")
	_check(session.edit_character_path == "", "making a character asks the editor for a blank sheet")
	_check(session.return_path == PICKER_PATH, "and tells it to come back here the same way")

	_leave(screen)
	yield(get_tree(), "idle_frame")

	#The row of five buttons has to fit the window at the largest text size the
	#	setting offers: it is why New... is one word where Edit... beside it is
	#	(Documentation/GameFlow.md, the game header's Save and Menu).
	var saveObject = get_node("/root/GlobalSaveInstance")
	var was_size = saveObject.settingsInstance.fontSize
	saveObject.settingsInstance.fontSize = 4.0
	screen = yield(_show(GAME_DOOR), "completed")
	_check(_row_fits(screen, true),
		"and it still fits at the largest text size, which is why New... is one word")
	_check(_no_button_clips_its_text(screen), "with no button clipping the word on it")
	saveObject.settingsInstance.fontSize = was_size
	_leave(screen)
	yield(get_tree(), "idle_frame")


func _show(door: String = ""):
	get_node("/root/GameCurrent").characters_return_path = door
	var screen = Screen.instance()
	get_tree().root.add_child(screen)
	yield(get_tree(), "idle_frame")
	return screen


func _leave(screen) -> void:
	screen.queue_free()


func _title(screen) -> String:
	return str(screen.get_node("Background/MarginContainer/Rows/Title").text)


func _node(screen, path: String) -> Node:
	return screen.get_node("Background/MarginContainer/Rows/" + path)


#FUNCTION: Choose a row, the way a click or Enter on one does
#Params: the screen, and the row to choose
#Returns: Nothing
#Notes: Both halves of what a click does: the engine moves the list's selection,
#	and the screen is told which row was pointed at. select() is silent - it does
#	not emit item_selected - so the screen is told here, the way its own
#	_refresh() tells it, and walked_by_keyboard is cleared because a click is not
#	the keyboard's walk.
func _choose_row(screen, row: int) -> void:
	var character_list = screen.get_node("Background/MarginContainer/Rows/ItemList")
	character_list.walked_by_keyboard = false
	character_list.select(row)
	screen._on_ItemList_item_selected(row)


#FUNCTION: The row a document is listed on
#Params: the list, and the path a row carries
#Returns: its index, or -1 when the list has no such row
#Notes: Found by path rather than remembered: the list is the directory, and a
#	_refresh may order it differently than the last time it was read.
func _row_of(character_list, path: String) -> int:
	for row in range(character_list.get_item_count()):
		if str(character_list.get_item_metadata(row)) == path:
			return row
	return -1


#FUNCTION: Whether the bottom row fits the screen it is on
#Params: the screen, and whether it is being measured at the largest text size
#Returns: false, with a line saying how wide the row asks to be, when it does not
#Notes: The row is inside a margin of 20 on each side, so what it has to fit is
#	the window less those two. Measured from the row's own minimum size rather
#	than from where it was drawn: a container draws a row too wide for it at the
#	same width, which is the defect this is here to catch.
func _row_fits(screen, largest: bool = false) -> bool:
	var across = screen.get_viewport().get_visible_rect().size.x - 40.0
	var asked = _node(screen, "Buttons").get_combined_minimum_size().x
	if asked <= across:
		return true
	print("      (the row asks for " + str(int(asked)) + " where it has "
		+ str(int(across)) + ")"
		+ ("" if largest else " - and this is not the largest text size"))
	return false


#FUNCTION: Whether every button asks for as much width as its word needs
#Params: screen - the screen, in the tree
#Returns: true when each visible button asks for its own text, false with a line
#	saying which one asks for less
#Notes: A button with clip_text set asks for nothing - Godot 3.5 gives it a
#	minimum width of 0 whatever its text - so the width pinned in the scene
#	becomes the most it can ever be, and at a larger text size the word runs off
#	the end of it. This is how the saves list's row is checked
#	(test_scripts/single_player_test.gd), which is the row this one was made like.
func _no_button_clips_its_text(screen) -> bool:
	for button_name in BUTTONS:
		var button = _node(screen, "Buttons/" + button_name)
		if not button.visible:
			continue
		var text_width = button.get_font("font").get_string_size(button.text).x
		if button.get_minimum_size().x + 0.5 < text_width:
			print("      (" + button.text + " asks for "
				+ str(int(button.get_minimum_size().x)) + " where its text needs "
				+ str(int(text_width)) + ")")
			return false
	return true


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


func _write(path: String, text: String) -> void:
	var file = File.new()
	if file.open(path, File.WRITE) == OK:
		file.store_string(text)
		file.close()


func _check(condition: bool, what: String) -> void:
	if condition:
		print("PASS  " + what)
	else:
		failures = failures + 1
		print("FAIL  " + what)
