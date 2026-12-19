#SAVE DELETE TEST:
#	Headless test for deleting a saved game, which is what the Load Game
#	screen's Delete button does: a save that will not open is still a file, and
#	getting rid of it is the one thing a player can do with one.
#	What it checks:
#	  * a file that cannot be read is listed with its error, so the screen can
#	    show it at all - a save no one can see is a save no one can delete
#	  * deleting it removes the file, and the listing no longer holds it
#	  * deleting one of two saves leaves the other alone
#	  * a path naming no file is refused, and says so
#	  * a path that is not a *.json is refused, so a mangled path cannot take
#	    something else with it
#	Everything is done in a directory of its own under user://, which the run
#	below points at a throwaway XDG_DATA_HOME, so no real save is touched:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    -s res://test_scripts/save_delete_test.gd
#	Exits non-zero on failure.

extends MainLoop

const GameSave = preload("res://gamePlay/GameSave.gd")

const TEST_DIR = "user://save_delete_test"

var failures = 0


func _initialize() -> void:
	_run()


func _iteration(_delta: float) -> bool:
	return true


func _run() -> void:
	print("--- save delete test ---")

	_clear_test_dir()
	var dir = Directory.new()
	_check(dir.make_dir_recursive(TEST_DIR) == OK, "a directory to test in")

	#A file that is not a save at all: it is what a damaged save looks like from
	#here, and the listing has to carry it rather than hide it. It is written as
	#JSON that says nothing rather than as something unparseable - a file that
	#will not parse is game_save_test's case, and it makes the engine complain.
	var broken = TEST_DIR + "/Module_Demo_004_Tempestia - broken.json"
	_write(broken, "{\"not\": \"a save\"}")
	var listed = GameSave.list_saves(TEST_DIR)
	_check(listed.size() == 1, "a file that cannot be read is listed")
	if listed.size() == 1:
		_check(not listed[0].ok, "and it is listed as one that cannot be read")
		_check(str(listed[0].error) != "", "with the reason it cannot be read")
		_check(listed[0].path == broken, "and the path a delete would need")

	#Two saves, so that removing one can be told from removing both.
	var other = TEST_DIR + "/Module_Demo_003_Loc - other.json"
	_write(other, "{\"nor\": \"is this one\"}")
	_check(GameSave.list_saves(TEST_DIR).size() == 2, "two saves are listed")

	var removed = GameSave.delete(broken)
	_check(removed.ok, "a save that cannot be read can still be deleted")
	_check(not File.new().file_exists(broken), "and the file is gone")
	_check(File.new().file_exists(other), "while the other save is left alone")
	var left = GameSave.list_saves(TEST_DIR)
	_check(left.size() == 1 and left[0].path == other, "and the listing holds only that one")

	#Nothing there to delete.
	var missing = GameSave.delete(broken)
	_check(not missing.ok, "deleting a save that is gone is refused")
	_check(str(missing.error) != "", "with a reason the screen can show")

	#A path that is not a save file: refused rather than removed.
	var not_a_save = TEST_DIR + "/notes.txt"
	_write(not_a_save, "not a save")
	_check(not GameSave.delete(not_a_save).ok, "a file that is not a .json is refused")
	_check(File.new().file_exists(not_a_save), "and is left where it is")
	_check(not GameSave.delete(TEST_DIR).ok, "and so is a directory")

	_clear_test_dir()

	if failures == 0:
		print("all checks passed")
	else:
		print("%d check(s) failed" % failures)
	OS.exit_code = failures


#FUNCTION: Put a file where the test can find it
#Params: the path, and what to write into it
#Returns: Nothing
func _write(path: String, text: String) -> void:
	var file = File.new()
	if file.open(path, File.WRITE) == OK:
		file.store_string(text)
		file.close()


#FUNCTION: Empty the test directory
#Params: None
#Returns: Nothing
#Notes: Each file is removed by name first: an empty directory can be removed
#	whole, one holding a file cannot.
func _clear_test_dir() -> void:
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
	dir.remove(TEST_DIR)


func _check(condition: bool, what: String) -> void:
	if condition:
		print("PASS  " + what)
	else:
		failures = failures + 1
		print("FAIL  " + what)
