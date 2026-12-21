#MODULE LOCATIONS TEST:
#	Headless test for where a module lives and how a save finds it again. A save
#	records the path its module was played from, so a module the game moves - or a
#	player keeps somewhere else - would make the save unloadable without the lookup
#	this checks: the recorded path first, then the same file name in the two places
#	modules live, then the id the save names.
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    -s res://test_scripts/module_locations_test.gd
#	Exits non-zero on failure.

extends MainLoop

const ModuleLocations = preload("res://gamePlay/ModuleLocations.gd")

const DEFAULT_ID = "Module_Demo_003_Loc"

var failures = 0


func _initialize() -> void:
	_run()


func _iteration(_delta: float) -> bool:
	return true


func _run() -> void:
	print("--- module locations test ---")

	#What a new game plays, and what it is called.
	_check(File.new().file_exists(ModuleLocations.DEFAULT_PATH),
		"the module a new game plays is where the game looks for it")
	_check(ModuleLocations.module_name(ModuleLocations.DEFAULT_PATH) == DEFAULT_ID,
		"and it is called by the id it names itself by")

	#Every module the game can play, which is what the screen lists.
	var default_record = null
	var listed = []
	for record in ModuleLocations.list_modules():
		listed.append(str(record["path"]))
		if str(record["path"]) == ModuleLocations.DEFAULT_PATH:
			default_record = record
	_check(default_record != null and str(default_record["error"]) == "",
		"the module a new game plays reads as a module")
	_check(listed.has(ModuleLocations.DEFAULT_PATH), "and the list includes it")

	#A save's own path is used as it stands while it still holds the module.
	_check(ModuleLocations.find_module(ModuleLocations.DEFAULT_PATH, DEFAULT_ID)
			== ModuleLocations.DEFAULT_PATH,
		"a save's recorded path is used while it still holds the module")

	#A module that has moved is found by the name the save records...
	_check(ModuleLocations.find_module("res://somewhere/" + DEFAULT_ID + ".json", DEFAULT_ID)
			== ModuleLocations.DEFAULT_PATH,
		"and a module that has moved is found where the game keeps its own")
	#...and one the player keeps elsewhere is found by the id the save names, even
	#when the file it was played from has been renamed.
	_check(ModuleLocations.find_module("user://nowhere/" + DEFAULT_ID + ".json", DEFAULT_ID)
			== ModuleLocations.DEFAULT_PATH,
		"and a path that no longer exists is matched by the file name it records")
	_check(ModuleLocations.find_module("user://nowhere/Old_Name.json", DEFAULT_ID)
			== ModuleLocations.DEFAULT_PATH,
		"and a module file that has been renamed is found by the id the save names")

	#Nothing is guessed when the module is nowhere: the save is refused, not loaded
	#into something else.
	_check(ModuleLocations.find_module("res://somewhere/Old.json", "No_Such_Module") == "",
		"a save naming a module that is nowhere finds nothing")
	_check(ModuleLocations.find_module(ModuleLocations.DEFAULT_PATH, "Some_Other_Module") == "",
		"and a path holding another module is not taken for it")

	#A module the player brings is one of the two places, so it is listed as well.
	var player_dir = ModuleLocations.USER_DIR
	Directory.new().make_dir_recursive(player_dir)
	var player_module = player_dir + "/A_Players_Module.json"
	_check(_write(player_module, _default_text()), "a test can put a module in the player's folder")
	listed = []
	for record in ModuleLocations.list_modules():
		listed.append(str(record["path"]))
	_check(listed.has(player_module), "and the game lists the module the player brought")
	_check(ModuleLocations.find_module("res://gone/A_Players_Module.json", DEFAULT_ID)
			== player_module,
		"and finds it by name when a save records it")
	_remove(player_module)

	#A file that will not read is listed with its problem rather than hidden: it is
	#something the player should see.
	var broken = player_dir + "/broken.json"
	_write(broken, "{ not a module")
	var broken_record = null
	for record in ModuleLocations.list_modules():
		if str(record["path"]) == broken:
			broken_record = record
	_check(broken_record != null and str(broken_record["error"]) != "",
		"a module that will not read is listed with what is wrong with it")
	_remove(broken)


func _default_text() -> String:
	var file = File.new()
	if file.open(ModuleLocations.DEFAULT_PATH, File.READ) != OK:
		return ""
	var text = file.get_as_text()
	file.close()
	return text


func _write(path: String, text: String) -> bool:
	var file = File.new()
	if file.open(path, File.WRITE) != OK:
		return false
	file.store_string(text)
	file.close()
	return true


func _remove(path: String) -> void:
	if File.new().file_exists(path):
		Directory.new().remove(path)


func _check(condition: bool, what: String) -> void:
	if condition:
		print("PASS  " + what)
	else:
		failures = failures + 1
		print("FAIL  " + what)
