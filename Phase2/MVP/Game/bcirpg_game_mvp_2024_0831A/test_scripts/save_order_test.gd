#SAVE ORDER TEST:
#	Headless test for the order the saves come back in, which is the order the
#	load screens show. A directory hands its files over in the order it happens
#	to hold them, which is not the order they were written and is not the same
#	on every machine, so the listing sorts them: newest first, because the save
#	a player wants is the last one they played.
#	What a save is dated by, and what that means for one that cannot be read:
#	  * a save that reads is dated by its own saved_at, the game's record of
#	    when it was written
#	  * a save that cannot be read states no date, so the file's own time stands
#	    in for it - the only thing left to sort it by
#	What it checks:
#	  * three saves written in one order come back in the other
#	  * the save's own date decides, not the file's, and not the file name
#	  * a file that cannot be read is sorted in among them by its file time
#	Everything is done in a directory of its own under user://, which the run
#	below points at a throwaway XDG_DATA_HOME, so no real save is touched:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    -s res://test_scripts/save_order_test.gd
#	Exits non-zero on failure.
#	Written in Godot 3 names, as the rest of the project is: File and Directory
#	are FileAccess and DirAccess in 4, and OS.get_unix_time_from_datetime is
#	Time.get_unix_time_from_datetime_dict.

extends MainLoop

const GameSave = preload("res://gamePlay/GameSave.gd")
const CharacterSheet = preload("res://globalScripts/playerCharacterTemplate.gd")

const DIR = "user://save_order_test"

var failures = 0


func _initialize() -> void:
	_run()


func _iteration(_delta: float) -> bool:
	return true


func _run() -> void:
	print("--- save order test ---")

	_clear()
	#Written oldest first, so that the order the files land in the directory is
	#	the opposite of the order they should be listed in.
	_write_save("a written first, dated 2020", {"year": 2020, "month": 1, "day": 2,
		"hour": 3, "minute": 4, "second": 5})
	_write_save("b written second, dated 2030", {"year": 2030, "month": 1, "day": 2,
		"hour": 3, "minute": 4, "second": 5})
	#A file that cannot be read, written last: it has no date of its own, so its
	#	place in the list is its file's time, which is now - between the two.
	_write_broken("c broken, written now")

	var listed = GameSave.list_saves(DIR)
	_check(listed.size() == 3, "all three are listed")
	var names = []
	for record in listed:
		names.append(str(record.get("name", "")))
	print("        order: " + ", ".join(names))

	_check(names.size() == 3 and names[0].begins_with("b written second"),
		"the newest save is first")
	_check(names.size() == 3 and names[1].begins_with("c broken"),
		"a save that cannot be read sorts by its file's time")
	_check(names.size() == 3 and names[2].begins_with("a written first"),
		"and the oldest save is last")

	#The save's own date is what dates it, not the file's: the two saves were
	#	written one after the other, so their files are moments apart, and only
	#	the dates inside them put a decade between them.
	var first = GameSave.written_at(listed[0])
	_check(first == OS.get_unix_time_from_datetime({"year": 2030, "month": 1, "day": 2,
		"hour": 3, "minute": 4, "second": 5}),
		"a save that reads is dated by its own saved_at")
	_check(GameSave.written_at(listed[1]) < first, "and the broken one is dated by its file")
	_check(GameSave.written_at(listed[1]) > GameSave.written_at(listed[2]),
		"which is what puts it between the two")

	_clear()
	if failures == 0:
		print("all checks passed")
	else:
		print("%d check(s) failed" % failures)
	OS.exit_code = failures


#FUNCTION: Write a save the game would read
#Params: the slot name, and the date to give it
#Returns: Nothing
#Notes: GameSave.build dates a save with the clock at the time, which is the one
#	thing a test cannot use, so the date is set afterwards and the document is
#	written through save_to, which validates it on the way out.
func _write_save(slot_name: String, saved_at: Dictionary) -> void:
	var pc = CharacterSheet.new()
	pc.populate_default_character()
	pc.id = "tester"
	pc.name = "Tester"
	pc.profession = "Prover"
	pc.system = "BFRPG"
	var doc = GameSave.build(slot_name,
		{"id": "Module_Demo_004_Tempestia", "path": "res://modules/Module_Demo_004_Tempestia.json"},
		{"region": "Ilmatar", "location": "The ship", "space": "The_ship_hub"},
		"BFRPG", {"name": "Player", "risk_threshold": 2}, pc, [])
	doc["saved_at"] = saved_at
	var written = GameSave.save_to(GameSave.save_file_path(DIR, slot_name), doc)
	if not written.ok:
		print("        could not write the test save: " + str(written.errors))


#FUNCTION: Write a file that is not a save
#Params: the slot name to give it
#Returns: Nothing
func _write_broken(slot_name: String) -> void:
	var file = File.new()
	if file.open(GameSave.save_file_path(DIR, slot_name), File.WRITE) == OK:
		file.store_string("{\"not\": \"a save\"}")
		file.close()


#FUNCTION: Empty the test directory
#Params: None
#Returns: Nothing
func _clear() -> void:
	var dir = Directory.new()
	if not dir.dir_exists(DIR):
		return
	dir.open(DIR)
	dir.list_dir_begin()
	var entry = dir.get_next()
	while entry != "":
		if not dir.current_is_dir():
			dir.remove(entry)
		entry = dir.get_next()
	dir.list_dir_end()


func _check(condition: bool, what: String) -> void:
	if condition:
		print("PASS  " + what)
	else:
		failures = failures + 1
		print("FAIL  " + what)
