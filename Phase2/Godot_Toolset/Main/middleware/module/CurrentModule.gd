#CURRENT MODULE:
#	The module the app is working on, as the module document it is (one file per
#	module, ModuleSchemas.md): its path, the directory it is in, and the name it
#	is kept under. One module is current at a time, which is how the app works on
#	one module without touching another - the arrangement the Aurora toolset has.
#	It is chosen most specific first: the --module argument, then the module the
#	last run worked on, then none - which leaves the app to ask for one. A chosen
#	module is remembered under user://, so the next run starts where the last one
#	worked.
#	The workspace is the directory this module is in, not a place chosen on its
#	own: a module's files sit beside it, and a toolset that is working on a module
#	is working in its directory. Paths resolve against that directory: one with a
#	scheme of its own (res://, user://) or a leading slash is taken as it is, and
#	anything else is relative to it. Godot's own --path names the project and is
#	not this.

extends Node

signal module_changed(path)

const Store = preload("res://middleware/settings/SettingsStore.gd")

const SETTINGS_PATH := "user://toolset.cfg"
const SETTINGS_SECTION := "module"
const SETTINGS_KEY := "path"
const ARGUMENT := "--module"
# What a file named for a module's items ends in. An old companion file carries
# it; the module's name is what is left of it, which is the rule the items
# document used to derive its module by.
const ITEMS_SUFFIX := "_items.json"

# Where the remembered module is kept. A test points this at a file of its own,
# so a run never rewrites the author's.
var settings_path = SETTINGS_PATH

# The module document as a filesystem path, or "" before one is opened.
var path = ""


func _ready() -> void:
	start(OS.get_cmdline_args())


#FUNCTION: Start
#Params: a command line, as OS.get_cmdline_args gives it
#Returns: nothing
#Notes: The argument is the author saying what to work on now, so opening one
#	also remembers it. An argument naming a file that is not there is not taken,
#	and the remembered module is tried instead: a mistyped flag should not leave
#	the app with nothing open while it still knows a module that exists.
func start(args: Array) -> void:
	path = ""
	if open(module_argument(args)):
		return
	var remembered = remembered_module(settings_path)
	if remembered != "" and open(remembered, false):
		return
	path = ""


#FUNCTION: Module argument
#Params: a command line, as OS.get_cmdline_args gives it
#Returns: the module named after --module, or "" when it names none
#Notes: The engine does not take --module, so it hands it through wherever it is
#	written - before or after a -- separator - as "--module <file>" or
#	"--module=<file>". The first one wins.
static func module_argument(args: Array) -> String:
	for i in range(args.size()):
		var arg = str(args[i])
		if arg == ARGUMENT:
			if i + 1 < args.size():
				return str(args[i + 1])
			return ""
		if arg.begins_with(ARGUMENT + "="):
			return arg.substr((ARGUMENT + "=").length())
	return ""


#FUNCTION: Open a module
#Params: a path as the app spells it, and whether to remember it
#Returns: whether it is the current module now
#Notes: A file that is not there is refused, so the app never works on a module
#	that has been moved away. Opening one tells whoever is listening, so a screen
#	that draws the module can follow it.
func open(module_path: String, remember := true) -> bool:
	var resolved = globalize(module_path)
	if resolved == "" or not File.new().file_exists(resolved):
		return false
	if path == resolved:
		return true
	path = resolved
	if remember:
		save_remembered(settings_path, path)
	emit_signal("module_changed", path)
	return true


func close(remember := true) -> void:
	if path == "":
		return
	path = ""
	if remember:
		save_remembered(settings_path, "")
	emit_signal("module_changed", path)


func has_module() -> bool:
	return path != ""


# Reports whether the app has to ask the author what to work on.
func needs_choice() -> bool:
	return not has_module()


# The directory the current module is in, as a filesystem path, or "".
func directory() -> String:
	if path == "":
		return ""
	return path.get_base_dir()


# The module's name: its file's, without the extension and without the suffix an
# old items file carried.
func name() -> String:
	var base = path.get_file()
	if base.ends_with(".json"):
		base = base.substr(0, base.length() - ".json".length())
	if base.ends_with("_items"):
		base = base.substr(0, base.length() - "_items".length())
	return base


#FUNCTION: Paths in and out of the module's directory
#Params: a path as the app spells it, or as the filesystem spells it
#Returns: the one from the other
#Notes: A relative path is the author writing inside the module they are working
#	in; resolve puts the module's directory in front of it. display goes the other
#	way, so a file beside the module reads as the short relative path it was
#	written as, the way a file in user:// reads as user://.
func resolve(written: String) -> String:
	var trimmed = written.strip_edges()
	if trimmed == "" or trimmed.begins_with("/") or trimmed.find("://") >= 0:
		return trimmed
	if not has_module():
		return trimmed
	return directory().plus_file(trimmed)


func display(shown: String) -> String:
	var resolved = globalize(shown)
	if has_module() and resolved.begins_with(directory() + "/"):
		return resolved.substr(directory().length() + 1)
	return shown


#FUNCTION: The remembered module
#Params: where the app keeps it, and the path to remember
#Returns: the remembered path, or "" when there is none
#Notes: Kept in the app's settings file, which the one store owns and which
#	holds the other sections the app keeps too - so remembering the module never
#	writes beside the author's files, and never drops what another section keeps.
static func remembered_module(settings_file: String) -> String:
	return str(Store.load_value(settings_file, SETTINGS_SECTION, SETTINGS_KEY, ""))


static func save_remembered(settings_file: String, module_path: String) -> void:
	Store.save_value(settings_file, SETTINGS_SECTION, SETTINGS_KEY, module_path)


# The filesystem path behind a user:// or res:// one; anything else, a picked
# file among them, is already one. The file pickers spell the same pair in
# UserPath, kept out of here so that the module does not reach into the screens
# for it.
func globalize(shown: String) -> String:
	var trimmed = shown.strip_edges()
	if trimmed == "":
		return ""
	if trimmed.begins_with("user://") or trimmed.begins_with("res://"):
		trimmed = ProjectSettings.globalize_path(trimmed)
	return trimmed.rstrip("/") if trimmed != "/" else trimmed