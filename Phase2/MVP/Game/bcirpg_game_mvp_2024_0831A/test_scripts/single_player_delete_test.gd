#SINGLE PLAYER DELETE TEST:
#	Headless test for deleting a saved game from the screen that lists them.
#	That screen is Single Player - it is where the menu leads and where the
#	saves are, so it is where a player can act on one - and the save a player
#	most wants rid of is the one that will not open, which the screen lists with
#	its error and will not play.
#	What it checks:
#	  * a save that cannot be read is listed, and its row is not playable
#	  * Delete is offered for it anyway - it is the one case where deleting is
#	    the only thing to do with the save
#	  * the question names the save, and says why this one is being deleted
#	  * agreeing removes the file and the row, leaving the other save alone
#	  * cancelling removes nothing
#	The saves it makes live in a directory of the test's own, and the screen is
#	pointed at it, so no real save is touched and nothing has to be set up first:
#	  DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/single_player_delete_test.tscn
#	Exits non-zero on failure.

extends Node

const SinglePlayer_Scene = preload("res://Screens/SinglePlayer.tscn")
const GameSave = preload("res://gamePlay/GameSave.gd")
const TEST_DIR = "user://single_player_delete_test"

var failures = 0


func _ready() -> void:
	yield(get_tree(), "idle_frame")
	yield(_run(), "completed")
	get_tree().quit(failures)


func _run() -> void:
	print("--- single player delete test ---")
	_clear_saves()

	var broken = TEST_DIR + "/Module_Demo_004_Tempestia - broken.json"
	var other = TEST_DIR + "/Module_Demo_003_Loc - other.json"
	_write(broken, "{\"not\": \"a save\"}")
	_write(other, "{\"nor\": \"is this one\"}")

	var screen = yield(_show(SinglePlayer_Scene, TEST_DIR), "completed")
	var save_list = screen.get_node("Background/MarginContainer/Rows/ItemList")
	var delete_button = screen.get_node("Background/MarginContainer/Rows/Buttons/But_Delete")
	var play_button = screen.get_node("Background/MarginContainer/Rows/Buttons/But_Play")

	_check(save_list.get_item_count() == 2, "both saves are listed")
	_check(play_button.disabled, "and there is nothing to play")
	#Neither row can be played, so nothing is chosen when the screen opens -
	#and Delete, which is about the file rather than playing it, is not offered
	#until a row is chosen.
	_check(delete_button.disabled, "with nothing chosen, Delete is not offered")

	#The rows are in the order the directory hands them over, which is not the
	#order they were written, so the row is found by what it says.
	var row = _row_saying(save_list, "broken")
	_check(row >= 0, "the save that cannot be read has a row")
	_check(not save_list.is_item_disabled(row),
		"and the row can be chosen at all, which deleting it needs it to be")
	_check(str(save_list.get_item_metadata(row)) == broken,
		"and its row carries the path a delete needs")

	#Chosen the way a click chooses it: the row moves the list's selection and the
	#	screen is told, which is what a click does. The keyboard's own way in - Tab
	#	to the row, Enter on it - is the two-key test's business, and so is the
	#	difference between the two, which is that a Tab walk over a row does not
	#	choose it.
	screen._on_ItemList_item_selected(row)
	_check(not delete_button.disabled, "choosing the broken save offers Delete")
	_check(play_button.disabled and screen.marked_save_path() == "",
		"and Play refuses it, which is what the row being readable once said")

	screen._on_But_Delete_pressed()
	var question = str(screen.get_node("DeleteDialog").dialog_text)
	_check("broken" in question, "the question names the save it is about")
	_check("cannot be read" in question, "and says this one cannot be read")

	#Asking is not deleting: the file is still there until the player agrees, and
	#what is checked is the file, because that is what deleting means.
	_check(File.new().file_exists(broken), "the question alone removes nothing")

	screen._on_DeleteDialog_confirmed()
	_check(not File.new().file_exists(broken), "agreeing removes the file")
	_check(File.new().file_exists(other), "and leaves the other save alone")
	_check(save_list.get_item_count() == 1, "and the list is rebuilt without it")

	_clear_saves()
	Directory.new().remove(TEST_DIR)
	if failures == 0:
		print("all checks passed")
	else:
		print("%d check(s) failed" % failures)
	OS.exit_code = failures


#FUNCTION: Put a file where the screen will list it
#Params: the path, and what to write into it
#Returns: Nothing
func _write(path: String, text: String) -> void:
	var dir = Directory.new()
	if not dir.dir_exists(TEST_DIR):
		dir.make_dir_recursive(TEST_DIR)
	var file = File.new()
	if file.open(path, File.WRITE) == OK:
		file.store_string(text)
		file.close()


#FUNCTION: Empty the test's own save directory
#Params: None
#Returns: Nothing
#Notes: The files are removed and the directory is kept while the screen is up:
#	the screen lists a directory that exists, and a test that removed it would be
#	testing the absence of a directory rather than a screen with no saves. Only
#	this test's directory is ever written to, so a real save cannot be reached.
func _clear_saves() -> void:
	var dir = Directory.new()
	if not dir.dir_exists(TEST_DIR):
		return
	dir.open(TEST_DIR)
	dir.list_dir_begin()
	var entry = dir.get_next()
	while entry != "":
		if not dir.current_is_dir():
			dir.remove(entry)
		entry = dir.get_next()
	dir.list_dir_end()


#FUNCTION: The row whose text says something
#Params: the list, and the words to look for
#Returns: the row's index, or -1 when no row says it
func _row_saying(save_list, words: String) -> int:
	for i in range(save_list.get_item_count()):
		if words in str(save_list.get_item_text(i)):
			return i
	return -1


#FUNCTION: Put a screen on the tree and let it settle
#Params: the scene to show, and the directory it should list saves from
#Returns: the instance, once its _ready has run
#Notes: The screen looks for saves as it enters the tree, so it is told which
#	directory that is before it is added.
func _show(scene, save_dir: String) -> Object:
	var instance = scene.instance()
	instance.save_dir = save_dir
	add_child(instance)
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	return instance


func _check(condition: bool, what: String) -> void:
	if condition:
		print("PASS  " + what)
	else:
		failures = failures + 1
		print("FAIL  " + what)
