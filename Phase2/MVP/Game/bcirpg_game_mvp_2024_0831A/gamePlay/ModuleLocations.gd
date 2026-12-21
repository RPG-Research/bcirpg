#MODULE LOCATIONS:
#	Where module documents live, and how the module a save names is found again.
#	There are two places, and a web build can read and write both: the modules the
#	game ships, inside the export's read-only res://, and the player's own, under
#	user:// - the browser's IndexedDB in a web build. Neither asks the player to
#	browse a filesystem, which a web build has none of: the screen lists what is
#	in these two places and nothing else.

extends Reference

const ModuleDocument = preload("res://gamePlay/ModuleDocument.gd")

#The modules this project ships: packed into the game, read-only in an export, and
#there on every platform the game runs on.
const SHIPPED_DIR = "res://modules"
#The modules the player brings: a toolset export dropped in, or a file imported
#through the browser's own picker.
const USER_DIR = "user://modules"
#What a new game plays when the player has not chosen a module.
const DEFAULT_PATH = SHIPPED_DIR + "/Module_Demo_003_Loc.json"


#FUNCTION: Every module the game can be played with
#Params: None
#Returns: one record per module, the shipped ones first: {path, name, id, error}
#Notes: A file is a module when ModuleDocument reads it as one. A module that will
#	not read is listed with its error, the way the load screen lists a save that
#	will not - a broken module is something the player should see.
static func list_modules() -> Array:
	var found = []
	for dir_path in [SHIPPED_DIR, USER_DIR]:
		for path in module_files(dir_path):
			var read = ModuleDocument.load_path(path)
			var record = {"path": path, "name": path.get_file().get_basename(),
				"id": "", "error": ""}
			if read.ok:
				record["id"] = module_id(read.doc, path)
			else:
				record["error"] = str(read.errors[0])
			found.append(record)
	return found


#FUNCTION: The id a module document names itself by
#Params: doc - the module document; path - where it was read from
#Returns: the id, or the file's name when the document names none
#Notes: The same answer the game builds its module reference with, so the id a
#	save records and the id this looks for agree.
static func module_id(doc: Dictionary, path: String) -> String:
	var id = str(doc.get("module", ""))
	if id == "":
		id = path.get_file().get_basename()
	return id


#FUNCTION: What to call the module at a path
#Params: path - the module document's path
#Returns: the id it names itself by, or the file's name when it will not read
static func module_name(path: String) -> String:
	var read = ModuleDocument.load_path(path)
	if read.ok:
		return module_id(read.doc, path)
	return path.get_file()


#FUNCTION: Where the module a save names can be found
#Params: recorded_path - the path the save carries; module_id - the id it names
#Returns: a path to load, or "" when the module is nowhere
#Notes: The recorded path is tried first, so a module that has not moved costs
#	nothing. One that has is looked for by file name in the two places modules
#	live, and then for the id it names - the id being what the save is really
#	about. A save therefore survives the game moving its own modules, or the
#	player keeping one somewhere else.
static func find_module(recorded_path: String, module_id: String) -> String:
	if recorded_path != "" and _names_module(recorded_path, module_id):
		return recorded_path
	var file_name = recorded_path.get_file()
	if file_name != "":
		for dir_path in [SHIPPED_DIR, USER_DIR]:
			var beside = dir_path + "/" + file_name
			if _names_module(beside, module_id):
				return beside
	for record in list_modules():
		if record["error"] == "" and record["id"] == module_id:
			return str(record["path"])
	return ""


#FUNCTION: The module files in a directory
#Params: dir_path - the directory
#Returns: the .json files in it, in name order; [] when the directory is not there
#Notes: A player who has brought no modules of their own simply has no user://
#	modules directory. The game's own modules are JSON; the XML a checkout carries
#	is what the toolset writes, and the game does not list it.
static func module_files(dir_path: String) -> Array:
	var files = []
	var dir = Directory.new()
	if not dir.dir_exists(dir_path) or dir.open(dir_path) != OK:
		return files
	dir.list_dir_begin()
	var entry = dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and entry.ends_with(".json"):
			files.append(dir_path + "/" + entry)
		entry = dir.get_next()
	dir.list_dir_end()
	files.sort()
	return files


#FUNCTION: Whether the document at a path is the module a save names
#Params: path - where to look; module_id - the id the save names
#Returns: true when it reads and names that module
static func _names_module(path: String, module_id: String) -> bool:
	if module_id == "" or not File.new().file_exists(path):
		return false
	var read = ModuleDocument.load_path(path)
	return read.ok and module_id(read.doc, path) == module_id
