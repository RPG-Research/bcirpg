#WORKSPACE:
#	The directory the app works in: the author's files - a module's items file
#	and whatever else a module holds - rather than the app's own res:// code or
#	the app's memory in user://. One directory is current at a time, which is
#	how the app works on one module without touching another.
#	It is chosen most specific first: the --workspace argument, then the
#	directory the last run worked in, then none - which leaves the app to ask.
#	A chosen directory is remembered under user://, so the next run starts
#	where the last one worked.
#	Paths resolve against it: one with a scheme of its own (res://, user://) or
#	a leading slash is taken as it is, and anything else is relative to the
#	workspace, so the app can hold "items.json" without holding the tree above
#	it. Godot's own --path names the project and is not this.

extends Node

const SETTINGS_PATH := "user://toolset.cfg"
const SETTINGS_SECTION := "workspace"
const SETTINGS_KEY := "root"
const ARGUMENT := "--workspace"

# Where the remembered workspace is kept. A test points this at a file of its
# own, so a run never rewrites the author's.
var settings_path = SETTINGS_PATH

# The workspace as a filesystem path, or "" before one is chosen.
var root_path = ""


func _ready() -> void:
	start(OS.get_cmdline_args())


#FUNCTION: Start
#Params: a command line, as OS.get_cmdline_args gives it
#Returns: nothing
#Notes: The argument is the author saying where to work now, so taking one also
#	remembers it. An argument naming a directory that is not there is not
#	taken, and the remembered directory is tried instead: a mistyped flag
#	should not leave the app with nowhere to work while it still knows a place
#	that exists.
func start(args: Array) -> void:
	root_path = ""
	if set_root(workspace_argument(args)):
		return
	var remembered = load_root(settings_path)
	if remembered != "" and set_root(remembered, false):
		return
	root_path = ""


#FUNCTION: Workspace argument
#Params: a command line, as OS.get_cmdline_args gives it
#Returns: the directory named after --workspace, or "" when it names none
#Notes: The engine does not take --workspace, so it hands it through wherever
#	it is written - before or after a -- separator - as "--workspace <dir>" or
#	"--workspace=<dir>". The first one wins.
static func workspace_argument(args: Array) -> String:
	for i in range(args.size()):
		var arg = str(args[i])
		if arg == ARGUMENT:
			if i + 1 < args.size():
				return str(args[i + 1])
			return ""
		if arg.begins_with(ARGUMENT + "="):
			return arg.substr((ARGUMENT + "=").length())
	return ""


# The directory the app works in, as a filesystem path, or "".
func root() -> String:
	return root_path


func has_root() -> bool:
	return root_path != ""


# Reports whether the app has to ask the author where to work.
func needs_choice() -> bool:
	return not has_root()


# Reports whether this directory is the workspace now. A directory that is not
# there is refused, so the app never works in a place that has been moved away.
func set_root(directory: String, remember := true) -> bool:
	var resolved = globalize(directory)
	if resolved == "" or not Directory.new().dir_exists(resolved):
		return false
	root_path = resolved
	if remember:
		save_root(settings_path, root_path)
	return true


#FUNCTION: Paths in and out of the workspace
#Params: a path as the app spells it, or as the filesystem spells it
#Returns: the one from the other
#Notes: A relative path is the author writing inside the module they are
#	working in; resolve puts the workspace in front of it. display goes the
#	other way, so a file inside the workspace reads as the short relative path
#	it was written as, the way a file in user:// reads as user://.
func resolve(path: String) -> String:
	var trimmed = path.strip_edges()
	if trimmed == "" or trimmed.begins_with("/") or trimmed.find("://") >= 0:
		return trimmed
	if not has_root():
		return trimmed
	return root_path.plus_file(trimmed)


func display(path: String) -> String:
	var resolved = globalize(path)
	if has_root() and resolved.begins_with(root_path + "/"):
		return resolved.substr(root_path.length() + 1)
	return path


#FUNCTION: The remembered workspace
#Params: where the app keeps it, and the directory to remember
#Returns: the remembered directory, or "" when there is none
#Notes: A small config file in the app's own directory, so remembering where
#	the author works never writes beside the author's files. The app keeps more
#	than the workspace in it, so saving reads the file first and writes it back
#	whole: a fresh ConfigFile would drop the other sections' settings.
static func load_root(path: String) -> String:
	var config = ConfigFile.new()
	if config.load(path) != OK:
		return ""
	return str(config.get_value(SETTINGS_SECTION, SETTINGS_KEY, ""))


static func save_root(path: String, directory: String) -> void:
	var config = ConfigFile.new()
	config.load(path)
	config.set_value(SETTINGS_SECTION, SETTINGS_KEY, directory)
	config.save(path)


# The filesystem path behind a user:// or res:// one; anything else, a picked
# directory among them, is already one. The file pickers spell the same pair in
# UserPath, kept out of here so that the workspace does not reach into the
# screens for it.
func globalize(path: String) -> String:
	var trimmed = path.strip_edges()
	if trimmed == "":
		return ""
	if trimmed.begins_with("user://") or trimmed.begins_with("res://"):
		trimmed = ProjectSettings.globalize_path(trimmed)
	return trimmed.rstrip("/") if trimmed != "/" else trimmed
