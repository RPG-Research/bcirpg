#TWO KEY LIST TEST:
#	Headless test for the keyboard a two-button player has on the controls that
#	list things: a list of rows, the saves, the modules in their dialog, the genre
#	dropdown and the file picker's tree. The rule is in
#	Documentation/TwoKeyInterface.md: the game is to be playable with Tab and
#	Enter alone. An ItemList walks its selection on the arrow keys and a
#	two-button interface has none, so UserInterface/ItemList_Controls.gd walks the
#	rows on Tab and gives the list back at its ends, UserInterface/
#	OptionBut_Controls.gd does the same inside an open dropdown, and
#	UserInterface/FileDialog_Controls.gd does it for the file tree.
#	What it checks, on a list built here and then on the screens themselves:
#	  * Tab into a list starts it at its first row, and says so, so the buttons
#	    beside it are in the state their screen expects
#	  * Tab walks the rows and, at the last one, leaves the list for the control
#	    past it - which is how a two-key player reaches Play, Delete or Choose
#	  * a list left on its last row starts at the top when it is entered again,
#	    which is what makes it walkable a second time
#	  * a focus that did not come from the keyboard - a click - does not reset the
#	    list; on the saves it is a choice, and the walk is not
#	  * Shift-Tab walks back up, for whoever does have a keyboard
#	  * Enter still takes the row: that is the list's own item_activated
#	  * a doubled click arrives as that same signal, and the press is what tells it
#	    apart from Enter - so a screen can send the mouse what doubling means: on
#	    the saves, playing one, where Enter goes on only choosing it
#	  * on the saves, taking a row chooses it, and the buttons beside the list act
#	    on the chosen row rather than on the row the walk had to end on to reach
#	    them - the one list in the game whose rows have two things to do with them
#	  * a list with no rows does not hold the keyboard
#	  * the module dialog, the genre dropdown and the file picker are worked the
#	    same way, the file picker opening at the top however it was left
#	The saves it makes live in a directory of the test's own and the screen is
#	pointed at it, so no real save is touched.
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/two_key_list_test.tscn
#	Exits non-zero on failure.

extends Node

const List_Controls = preload("res://UserInterface/ItemList_Controls.gd")
const SinglePlayer_Scene = preload("res://Screens/SinglePlayer.tscn")
const NewGame_Scene = preload("res://Screens/PlayerSelection.tscn")
const CharacterEditor_Scene = preload("res://Screens/CharacterEditor.tscn")
const GameSave = preload("res://gamePlay/GameSave.gd")
const ModuleLocations = preload("res://gamePlay/ModuleLocations.gd")
const CharacterDocument = preload("res://gamePlay/CharacterDocument.gd")
const CharacterTemplate = preload("res://globalScripts/playerCharacterTemplate.gd")

const SAVE_DIR = "user://two_key_list_test"
const PICK_DIR = "user://two_key_list_test_files"

var failures = 0

#What the list told its screen as the keyboard walked it, and what it handed over
#	when Enter was pressed. Listened to rather than read back from the list: it is
#	the signal the screens' own buttons follow.
var heard = []
var activated = []

#How many times the single player screen's Play button was pressed. Counted
#	rather than played: what that screen does with a press is change the scene.
var play_presses = 0


func _ready() -> void:
	yield(get_tree(), "idle_frame")
	yield(_run(), "completed")
	get_tree().quit(failures)


func _run() -> void:
	print("--- two key list test ---")
	yield(_one_list(), "completed")
	yield(_save_list(), "completed")
	yield(_module_dialog(), "completed")
	yield(_genre_dropdown(), "completed")
	yield(_file_picker(), "completed")


#FUNCTION: A list of three rows, driven the way the game drives one
#Params: None
#Returns: Nothing; the checks are the output
#Notes: The list is built here rather than taken from a screen so the walk can be
#	watched row by row, with a button either side of it: one to enter it from, and
#	one to see where the keyboard goes when the list lets go.
func _one_list() -> void:
	print("  a list of three rows")
	var holder = Control.new()
	holder.anchor_right = 1.0
	holder.anchor_bottom = 1.0
	add_child(holder)
	var before = Button.new()
	before.text = "before the list"
	holder.add_child(before)
	var list = ItemList.new()
	list.script = List_Controls
	list.rect_min_size = Vector2(200, 120)
	holder.add_child(list)
	var past = Button.new()
	past.text = "past the list"
	holder.add_child(past)
	yield(get_tree(), "idle_frame")
	for i in 3:
		list.add_item("row " + str(i))
	list.connect("item_selected", self, "_on_heard")
	list.connect("item_activated", self, "_on_activated")

	heard = []
	yield(_enter(before), "completed")
	_check(list.get_focus_owner() == list, "Tab reaches the list")
	_check(_chosen(list) == 0, "and starts it at the first row")
	_check(heard == [0], "which the screen is told, so the buttons beside it agree")

	heard = []
	yield(_press("ui_focus_next"), "completed")
	_check(_chosen(list) == 1, "Tab then walks to the second row")
	_check(heard == [1], "and tells the screen as it walks")
	yield(_press("ui_focus_next"), "completed")
	_check(_chosen(list) == 2, "and on to the third")
	yield(_press("ui_focus_next"), "completed")
	_check(list.get_focus_owner() == past,
		"Tab at the last row leaves the list for what follows it")

	#Walked to the bottom and left: entering again starts the walk over, which is
	#	what the list resting on its last row could not do.
	yield(_enter(before), "completed")
	_check(_chosen(list) == 0, "and entering it again starts at the top, however it was left")

	#A click takes the focus along with the row it chose, so nothing is put back
	#	underneath it: entering without the keyboard leaves the row alone.
	list.select(2)
	yield(get_tree(), "idle_frame")
	list.grab_focus()
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	_check(_chosen(list) == 2, "a focus that did not come from the keyboard leaves the row alone")

	#Shift-Tab is for whoever has a keyboard; it walks the list the same way.
	yield(_press("ui_focus_prev"), "completed")
	_check(_chosen(list) == 1 and list.get_focus_owner() == list,
		"and Shift-Tab walks back up a row without leaving the list")
	yield(_press("ui_focus_prev"), "completed")
	_check(_chosen(list) == 0, "up to the first row")
	yield(_press("ui_focus_prev"), "completed")
	_check(list.get_focus_owner() == before, "and then off the list, the way it came")

	activated = []
	list.grab_focus()
	yield(get_tree(), "idle_frame")
	yield(_press("ui_accept"), "completed")
	_check(activated == [0], "Enter takes the row the keyboard is on")

	#The same signal from the mouse. In Godot 3.5 a doubled click and Enter are
	#	both item_activated and there is nothing in the signal to tell them apart,
	#	so the press is what carries it - and the list is where a screen is told
	#	which of the two just happened. Measured against a real window: a doubled
	#	press arrives with doubleclick set on it, and the list reports that.
	activated = []
	#Aimed at the second row through the list's own arithmetic for how tall one is
	#	rather than at a fixed offset: a row's height is the theme's, and the two
	#	themes the game does not start in draw them half as tall.
	var row_height = list._row_height()
	_double_click(list.get_global_rect().position
		+ Vector2(60, row_height + row_height * 0.5))
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	_check(activated == [1], "a doubled click takes the row under the pointer")
	_check(list.activated_by_mouse, "and the list says it was the mouse that took it")
	activated = []
	yield(_press("ui_accept"), "completed")
	_check(activated == [1], "Enter takes that row with the same signal")
	_check(not list.activated_by_mouse, "and is not read as the mouse")

	#No rows: nothing to walk, so the keyboard is not held there.
	list.clear()
	yield(get_tree(), "idle_frame")
	yield(_press("ui_focus_next"), "completed")
	_check(list.get_focus_owner() == past, "a list with no rows lets Tab leave it")
	holder.queue_free()
	yield(get_tree(), "idle_frame")


#FUNCTION: The saves on the single player screen
#Params: None
#Returns: Nothing; the checks are the output
#Notes: The screen is pointed at a directory of the test's own, and the saves in
#	it are written by the test - one that reads and two that do not. This is the
#	one list in the game whose rows have two things that can be done with them,
#	and the one where the walk and the choice have to be told apart: Tab reaching
#	Play or Delete means walking to the last row, so the buttons act on the row
#	Enter chose rather than on the row the walk ended on.
func _save_list() -> void:
	print("  the saves")
	var session = get_node("/root/GameCurrent")
	session.end_session()
	session.pending_save_path = ""
	_clear_saves()
	_write_save("First Save")
	_write_broken("Second Save")
	_write_broken("Third Save")

	var screen = yield(_show_single_player(), "completed")
	var list = screen.get_node("Background/MarginContainer/Rows/ItemList")
	var delete_button = screen.get_node("Background/MarginContainer/Rows/Buttons/But_Delete")
	var play_button = screen.get_node("Background/MarginContainer/Rows/Buttons/But_Play")
	var dialog = screen.get_node("DeleteDialog")
	_check(list.get_item_count() == 3, "the saves are listed")
	var readable = _row_saying(list, "First Save")
	_check(_chosen(list) == readable,
		"and the screen rests on the one that reads, for whoever is reading rather than walking")
	_check(screen.marked == readable, "and rests choosing it, so Play is offered")
	_check(not play_button.disabled, "which it is")

	#The keyboard comes in on a Tab, and the walk starts at the top whatever row the
	#	screen left the list on - and the walk is not a choice: the buttons go on
	#	acting on the save the screen rested on.
	yield(_enter(_back_button(screen)), "completed")
	_check(list.get_focus_owner() == list, "Tab reaches the saves")
	_check(_chosen(list) == 0, "and starts them at the first save")
	_check(screen.marked == readable, "without the walk choosing it")

	#Enter on a row is what chooses it, and the buttons follow the choice.
	var broken = _row_saying(list, "Third Save")
	var guard = 0
	while _chosen(list) < broken and guard < 8:
		yield(_press("ui_focus_next"), "completed")
		guard += 1
	_check(_chosen(list) == broken, "Tab walks down to the save that cannot be read")
	yield(_press("ui_accept"), "completed")
	_check(screen.marked == broken, "and Enter on it chooses it")
	_check(not delete_button.disabled, "which is what offers Delete for that file")
	_check(play_button.disabled and screen.marked_save_path() == "",
		"while Play refuses it, which is the one thing the row no longer says")

	#The trap this screen was fixed for: reaching Play or Delete means walking the
	#	list to its last row, so a button reading the list's selection would only
	#	ever act on that row. What the buttons act on is where Enter left the choice.
	guard = 0
	while list.get_focus_owner() == list and guard < 8:
		yield(_press("ui_focus_next"), "completed")
		guard += 1
	_check(list.get_focus_owner() != list,
		"and Tab at the last save reaches the buttons, Play and Delete among them")
	_check(_chosen(list) == list.get_item_count() - 1,
		"with the walk left on the last save, which is where it has to end")
	_check(screen.marked == broken, "and the choice where Enter put it, not there")

	#Delete asks about that save, not about the row the walk ended on.
	yield(_press("ui_focus_next"), "completed")
	_check(list.get_focus_owner() == delete_button, "Tab reaches Delete")
	yield(_press("ui_accept"), "completed")
	_check(dialog.visible, "and pressing it asks first")
	_check(_row_saying(list, "Third Save") >= 0
		and "Third Save" in str(dialog.dialog_text),
		"about the save that was chosen, wherever the walk ended")
	dialog.hide()
	yield(get_tree(), "idle_frame")

	#A click chooses as well, and it is a click rather than a walk: the same
	#	selection moving, and this time it is a choice. The row is found by where
	#	the list is rather than by measuring it - the first row starts at the
	#	list's own top edge.
	_click(list.get_global_rect().position + Vector2(60, 20))
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	_check(screen.marked == 0, "a click on a row chooses it")
	_check(not delete_button.disabled, "which offers Delete for that file too")

	#A click on the row the keyboard is already on. The engine reports a click by
	#	moving the selection, so this one moves nothing and says nothing - and it
	#	is still a click, which the list has to notice for itself.
	yield(_enter(_back_button(screen)), "completed")
	yield(_press("ui_focus_next"), "completed")
	_check(_chosen(list) == 1, "Tab walks onto the second row")
	_check(screen.marked == 0, "which does not choose it")
	_click(list.get_global_rect().position + Vector2(60, 90))
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	_check(_chosen(list) == 1, "clicking that row moves nothing, the row being the one selected")
	_check(screen.marked == 1, "and it is still heard as a choice")

	#Below the last row there is nothing to click, and a click there is not a
	#	choice: the row the keyboard is on is not what the player pointed at.
	_click(list.get_global_rect().position + Vector2(60, list.get_rect().size.y - 20))
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	_check(screen.marked == 1, "a click on the empty space below the saves chooses nothing")

	#A doubled click on a save plays it, which is the one thing on this screen the
	#	mouse does that the keyboard does not: Enter has to stay the key that
	#	chooses the row, or a two-button player cannot reach Delete. What is watched
	#	is the press the double click makes and not the play it starts - this
	#	screen's Play changes the scene, which a test of the screen cannot do - so
	#	the button is disconnected from the screen and heard here instead. The check
	#	is still about the screen's own wiring: the double click goes through the
	#	press of the button the player would press, the one time it is pressed.
	list.connect("item_activated", self, "_on_activated")
	play_button.disconnect("pressed", screen, "_on_But_Play_pressed")
	play_button.connect("pressed", self, "_on_play_pressed")

	#The two saves to double click, found by name rather than by row: the screen
	#	lists them in the order the saves' own listing puts them, which is not the
	#	order they were written in. The row is aimed at by the list's own arithmetic
	#	for how tall one is, since a row is the theme's height and two of the three
	#	themes the game ships draw them half as tall as the one it starts in.
	var unreadable = _row_saying(list, "Second Save")
	var rows_are = list._row_height()
	var top = list.get_global_rect().position
	var at_the_one_that_reads = top + Vector2(60, rows_are * (readable + 0.5))
	var at_the_one_that_does_not = top + Vector2(60, rows_are * (unreadable + 0.5))
	_check(readable != unreadable and screen.saves[readable].ok
		and not screen.saves[unreadable].ok,
		"the save checked as played reads, and the other one does not")

	#A save that cannot be read: doubling on it is not a play. Play is disabled for
	#	that file, and the press the double click makes is the one the button
	#	refuses - while the row is chosen all the same, which is what Delete needs.
	activated = []
	play_presses = 0
	_double_click(at_the_one_that_does_not)
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	_check(activated == [unreadable], "a doubled click takes the save it landed on")
	_check(list.activated_by_mouse, "and the list reports it as the mouse")
	_check(play_presses == 0, "which plays nothing, the file not being one that can be played")
	_check(screen.marked == unreadable, "though it chooses that save all the same")

	#The save that reads: doubling on it is a play.
	play_presses = 0
	_double_click(at_the_one_that_reads)
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	_check(activated == [unreadable, readable],
		"a doubled click on the save that reads takes that row")
	_check(play_presses == 1, "and plays it, pressing Play the once the button is pressed")
	_check(screen.marked == readable and screen.marked_save_path() != "",
		"the save played being the one the click landed on")

	#Enter is not the mouse, and is left as it was: it chooses, and what is done
	#	with the chosen save is what the button says. The list kept the focus the
	#	click gave it, so the key is heard - the row is taken, which is checked, so
	#	the signal arrived - and that is what makes the silence about playing mean
	#	something.
	activated = []
	play_presses = 0
	yield(_press("ui_accept"), "completed")
	_check(activated == [readable], "Enter takes the row the keyboard is on")
	_check(not list.activated_by_mouse, "and is not read as the mouse")
	_check(play_presses == 0, "so Enter goes on choosing a save rather than playing it")
	_check(screen.marked == readable, "and the buttons still act on the save it chose")
	_leave(screen)
	yield(get_tree(), "idle_frame")

	#Nothing in the list reads: the screen chooses nothing, and Delete is offered
	#	for a row the player has chosen rather than for one the walk passed over.
	_clear_saves()
	_write_broken("Broken One")
	_write_broken("Broken Two")
	screen = yield(_show_single_player(), "completed")
	list = screen.get_node("Background/MarginContainer/Rows/ItemList")
	delete_button = screen.get_node("Background/MarginContainer/Rows/Buttons/But_Delete")
	_check(screen.marked < 0, "a screen whose saves do not read chooses none of them")
	_check(delete_button.disabled, "so Delete is not offered")
	yield(_enter(_back_button(screen)), "completed")
	_check(_chosen(list) == 0, "and Tab into the list starts the walk at the first row")
	_check(delete_button.disabled, "which is the walk arriving, not a choice")
	_check(not _is_painted(list, 0), "so no row is drawn as chosen")
	yield(_press("ui_accept"), "completed")
	_check(screen.marked == 0, "Enter on that row is what chooses it")
	_check(not delete_button.disabled, "which is what offers Delete for that file")
	_check(_is_painted(list, 0), "and the chosen row is the one drawn as chosen")
	_check(not _is_painted(list, 1), "while the row that was not chosen is not")
	_leave(screen)
	_clear_saves()
	yield(get_tree(), "idle_frame")


#FUNCTION: The list of modules in its dialog
#Params: None
#Returns: Nothing; the checks are the output
#Notes: The list is filled by the screen, from the modules the game can see, so
#	the rows are real ones. The keyboard is on the dialog's own button when it
#	opens, which is where a two-key player starts: one Tab puts it on the list.
func _module_dialog() -> void:
	print("  the modules")
	var session = get_node("/root/GameCurrent")
	session.pending_module_path = ""
	var screen = NewGame_Scene.instance()
	add_child(screen)
	yield(get_tree(), "idle_frame")
	var dialog = screen.get_node("ModuleDialog")
	var list = screen.get_node("ModuleDialog/ModulesList")
	screen._on_But_ChooseModule_pressed()
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	_check(dialog.is_visible(), "choosing a module opens the list of them")
	_check(list.get_item_count() > 1, "with the modules the game can see listed")

	yield(_press("ui_focus_next"), "completed")
	_check(list.get_focus_owner() == list, "Tab reaches the list")
	var first = _chosen(list)
	_check(first >= 0, "with a module chosen")
	yield(_press("ui_focus_next"), "completed")
	var stepped = _chosen(list)
	_check(stepped != first, "Tab walks to another module")
	var path = str(list.get_item_metadata(stepped))
	yield(_press("ui_accept"), "completed")
	yield(get_tree(), "idle_frame")
	_check(not dialog.is_visible(), "Enter takes it and closes the dialog")
	_check(str(session.pending_module_path) == path,
		"and the game is given the module the keyboard walked to")
	screen.queue_free()
	yield(get_tree(), "idle_frame")


#FUNCTION: The genre dropdown on the new game screen
#Params: None
#Returns: Nothing; the checks are the output
#Notes: A dropdown is opened with Enter and closed with Enter; Tab is what walks
#	the genres in between, which OptionBut_Controls.gd is what makes work.
func _genre_dropdown() -> void:
	print("  the genre dropdown")
	var session = get_node("/root/GameCurrent")
	var screen = NewGame_Scene.instance()
	add_child(screen)
	yield(get_tree(), "idle_frame")
	var option = screen.get_node("VBoxContainer/GenreRow/GenreOption")
	var popup = option.get_popup()
	_check(option.get_item_count() > 1, "the new game screen offers the genres")
	option.grab_focus()
	yield(get_tree(), "idle_frame")
	var chosen = option.get_selected()
	yield(_press("ui_accept"), "completed")
	_check(popup.is_visible(), "Enter opens the dropdown")
	yield(_press("ui_focus_next"), "completed")
	var stepped = popup.get_current_index()
	_check(stepped != chosen, "Tab walks the genres in it")
	yield(_press("ui_accept"), "completed")
	yield(get_tree(), "idle_frame")
	_check(not popup.is_visible(), "and Enter closes it again")
	_check(option.get_selected() == stepped, "having chosen the genre it walked to")
	_check(str(session.pending_genre) == str(option.get_item_metadata(stepped)),
		"which is the genre the game is given")
	screen.queue_free()
	yield(get_tree(), "idle_frame")


#FUNCTION: The tree of files in the file picker
#Params: None
#Returns: Nothing; the checks are the output
#Notes: The directory is one of the test's own, under the throwaway user:// the
#	suite is run with, and it is a real path because the picker browses the real
#	filesystem. What is checked here is the row the picker opens on: it used to
#	open on the row the last visit ended on, which left Tab with nowhere to walk
#	to and the rest of the files out of reach.
func _file_picker() -> void:
	print("  the file picker")
	_clear_pick_files()
	for i in 4:
		_write_pick_file("file_" + str(i) + ".json")
	var screen = CharacterEditor_Scene.instance()
	add_child(screen)
	yield(get_tree(), "idle_frame")
	var dialog = screen.get_node("FileDialog")
	dialog.current_dir = _pick_dir_path()
	dialog.popup()
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	var tree = _tree_of(dialog)
	_check(tree != null, "the picker has its tree of files")
	if tree == null:
		screen.queue_free()
		return
	tree.grab_focus()
	yield(get_tree(), "idle_frame")
	var rows = _tree_rows(tree)
	_check(rows.size() == 4, "with the files in the directory listed")
	_check(_tree_index(tree) == 0, "and opening it starts on the first row")

	yield(_press("ui_focus_next"), "completed")
	_check(_tree_index(tree) == 1, "Tab walks down its rows")
	yield(_press("ui_focus_next"), "completed")
	_check(_tree_index(tree) == 2, "and on down")

	#Closed on the third row and opened again: the row it was left on is not where
	#	the next visit starts.
	dialog.hide()
	yield(get_tree(), "idle_frame")
	dialog.popup()
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	_check(_tree_index(tree) == 0, "and opening it again starts at the top, not where it was left")
	screen.queue_free()
	_clear_pick_files()
	yield(get_tree(), "idle_frame")


#FUNCTION: Bring the keyboard into a list the way a player does
#Params: before - the control the list follows, which the keyboard starts on
#Returns: Nothing; the control after it - the list - has the focus
#Notes: Not grab_focus(): a list starts at its first row when the keyboard walks
#	into it, and the point of these checks is that walk. A programmatic focus is
#	the other case, checked separately.
func _enter(before) -> void:
	before.grab_focus()
	yield(get_tree(), "idle_frame")
	yield(_press("ui_focus_next"), "completed")


#FUNCTION: Press a key, the way the game is configured to see it
#Params: action - an input action, e.g. "ui_focus_next"
#Returns: Nothing; the key goes down and comes up over the next two frames
#Notes: Headless there is no keyboard to press, so the event is handed to the
#	input queue the way a window hands one over. It does arrive: a parsed Tab is
#	what moves the focus from a button to the next control, which is the whole of
#	what this test rests on.
func _press(action: String) -> void:
	var pressed = InputEventAction.new()
	pressed.action = action
	pressed.pressed = true
	Input.parse_input_event(pressed)
	yield(get_tree(), "idle_frame")
	var released = InputEventAction.new()
	released.action = action
	released.pressed = false
	Input.parse_input_event(released)
	yield(get_tree(), "idle_frame")


func _on_heard(index: int) -> void:
	heard.append(index)


func _on_activated(index: int) -> void:
	activated.append(index)


#The single player screen's Play button, heard in place of the screen: what the
#	screen does with a press is change the scene, and a test of the screen cannot
#	let that happen - see _save_list().
func _on_play_pressed() -> void:
	play_presses += 1


#FUNCTION: The row a list has chosen
#Params: list - the list
#Returns: its index, or -1 when it has chosen nothing
func _chosen(list) -> int:
	var rows = list.get_selected_items()
	return -1 if rows.empty() else int(rows[0])


func _row_saying(list, words: String) -> int:
	for i in list.get_item_count():
		if str(list.get_item_text(i)).find(words) >= 0:
			return i
	return -1


#FUNCTION: Click a point, the way a mouse does
#Params: at - a position, in the space the controls' global rects are in
#Returns: Nothing; the press and the release are handed over
#Notes: The pair, not just the press: a button left down is a button the engine
#	still thinks is held, and the next thing drawn can be a Control left hovering.
#	Headless there is no mouse, so this is the only way to say what a click does
#	rather than what the screen does when it is told about one.
func _click(at: Vector2) -> void:
	for pressed in [true, false]:
		var event = InputEventMouseButton.new()
		event.button_index = BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		Input.parse_input_event(event)


#FUNCTION: Double click a point, the way a mouse does
#Params: at - a position, in the space the controls' global rects are in
#Returns: Nothing; two clicks are handed over, the second press marked as the
#	second of a pair
#Notes: Two clicks, because that is what the engine reacts to - measured with a
#	real double click in a real window on Godot 3.5: the second press is what
#	arrives with doubleclick set, and that flag is the whole of what a list reads.
#	It has to be set by hand here, and that is measured too: two presses handed to
#	the queue one after the other arrive with doubleclick false, because
#	Input.parse_input_event does not pair them - the pairing is the window's. A
#	helper that clicked twice and set nothing would be testing two single clicks.
func _double_click(at: Vector2) -> void:
	for click in 2:
		for pressed in [true, false]:
			var event = InputEventMouseButton.new()
			event.button_index = BUTTON_LEFT
			event.pressed = pressed
			event.position = at
			event.global_position = at
			event.doubleclick = pressed and click == 1
			Input.parse_input_event(event)


#FUNCTION: Whether a row is drawn as chosen
#Params: list - the list; index - the row
#Returns: true when the row has a colour of its own painted behind it
#Notes: What the player sees of the choice: the chosen row is painted, and the
#	rows that are not chosen are painted nothing (Godot 3.5 has no way to take a
#	row's colour back, so the screen sets it clear - see SinglePlayer._draw_the_mark).
func _is_painted(list, index: int) -> bool:
	return list.get_item_custom_bg_color(index).a > 0


#FUNCTION: The file picker's tree, which the dialog builds rather than the scene
#Params: dialog - the file dialog
#Returns: its Tree, or null
func _tree_of(dialog):
	for child in dialog.get_vbox().get_children():
		if child is MarginContainer:
			for grandchild in child.get_children():
				if grandchild is Tree:
					return grandchild
	return null


#FUNCTION: The rows of a tree
#Params: tree - the tree
#Returns: its top-level rows, in order
#Notes: Godot 3.5: TreeItem.get_children() is the first child itself rather than
#	an array of them (Godot 4 returns an array), and siblings are followed with
#	get_next().
func _tree_rows(tree):
	var rows = []
	var row = tree.get_root().get_children()
	while row != null:
		rows.append(row)
		row = row.get_next()
	return rows


#FUNCTION: The row a tree is resting on
#Params: tree - the tree
#Returns: its index among the top-level rows, or -1 when it rests on none
func _tree_index(tree) -> int:
	var rows = _tree_rows(tree)
	var cursor = tree.get_selected()
	for i in rows.size():
		if rows[i] == cursor:
			return i
	return -1


func _back_button(screen) -> Node:
	return screen.get_node("Background/MarginContainer/Rows/Buttons/But_Back")


func _show_single_player():
	var screen = SinglePlayer_Scene.instance()
	screen.save_dir = SAVE_DIR
	add_child(screen)
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	return screen


func _leave(screen) -> void:
	screen.queue_free()


func _clear_saves() -> void:
	_clear_dir(SAVE_DIR)


func _clear_pick_files() -> void:
	_clear_dir(PICK_DIR)


func _clear_dir(path: String) -> void:
	var dir = Directory.new()
	if not dir.dir_exists(path):
		return
	dir.open(path)
	dir.list_dir_begin()
	var entry = dir.get_next()
	while entry != "":
		if not dir.current_is_dir():
			dir.remove(entry)
		entry = dir.get_next()
	dir.list_dir_end()


#FUNCTION: A real path for a directory under the throwaway user://
#Params: None
#Returns: the directory's path in the filesystem
#Notes: The file picker lists the real filesystem, so the files it is given have
#	to be found there - user:// is only the suite's own corner of it.
#	What the picker lists is also what its filters allow, and the character
#	editor's dialog is filtered to the character documents and sheets, so the
#	files written here are .json ones.
func _pick_dir_path() -> String:
	return OS.get_user_data_dir() + "/two_key_list_test_files"


func _write_pick_file(name_text: String) -> void:
	var made = Directory.new()
	if not made.dir_exists(PICK_DIR):
		made.make_dir_recursive(PICK_DIR)
	var file = File.new()
	if file.open(PICK_DIR + "/" + name_text, File.WRITE) != OK:
		print("      (the file for the picker would not write)")
		return
	file.store_string("a file for the picker to list")
	file.close()


# A save with a character in it, written the way the game writes one: the screen
# about to be checked only ever lists them.
func _write_save(slot_name: String) -> String:
	var template = CharacterTemplate.new()
	template.id = CharacterDocument.default_id("Probe Character")
	template.name = "Probe Character"
	template.system = "OPEND6"
	#Every character carries all of the abilities, and a document names the backend
	#	set it was converted into (CharacterDocument.validate), so this one has them.
	template.populate_default_character()
	var doc = GameSave.build(slot_name,
		{"id": "Module_Demo_003_Loc", "path": ModuleLocations.DEFAULT_PATH},
		{"region": "Realm", "location": "Island", "space": "Boat"},
		"FANTASY", {"name": "Probe Player", "risk_threshold": 2.0}, template, [])
	var path = GameSave.save_file_path(SAVE_DIR, slot_name)
	var written = GameSave.save_to(path, doc)
	if not written.ok:
		print("      (the save would not write: " + str(written.errors) + ")")
		return ""
	return path


# A file where a save would be, which is what a save that cannot be read looks
# like to the screen listing them.
func _write_broken(slot_name: String) -> void:
	var file = File.new()
	if file.open(SAVE_DIR + "/" + slot_name + ".json", File.WRITE) != OK:
		print("      (the broken save would not write)")
		return
	file.store_string("{\"not\": \"a save\"}")
	file.close()


func _check(condition: bool, what: String) -> void:
	if condition:
		print("PASS  " + what)
	else:
		failures = failures + 1
		print("FAIL  " + what)
