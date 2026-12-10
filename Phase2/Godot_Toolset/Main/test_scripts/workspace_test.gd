#WORKSPACE TEST:
#	Checks where the app works and how it is told: the --workspace argument
#	beats the remembered directory, a remembered one is used when no argument
#	is given, a directory that is not there is refused rather than worked in,
#	and paths resolve against the workspace and read back as the short spelling
#	they were written in.
#	Run: godot3 --no-window --path Main res://test_scripts/workspace_test.tscn

extends Node

var failures = 0
var home = ""
var ashwood = ""
var settings = ""


func _ready() -> void:
	print("--- workspace test ---")
	var dirs = Directory.new()
	dirs.make_dir_recursive("user://workspace_test/ashwood")
	home = ProjectSettings.globalize_path("user://workspace_test").rstrip("/")
	ashwood = home + "/ashwood"
	settings = "user://workspace_test/toolset.cfg"
	_check(Workspace != null, "the app has a workspace")

	# A run of the tests keeps its own remembered directory, so it never reads
	# or writes the one the author's app works in.
	Workspace.settings_path = settings
	dirs.remove(settings)

	# The engine does not take --workspace, so it hands it through wherever it
	# is written, as two words or as one.
	_check(Workspace.workspace_argument(["--workspace", ashwood]) == ashwood,
		"the workspace can be given as two words")
	_check(Workspace.workspace_argument(["-s", "res://x.gd", "--", "--workspace=" + ashwood]) == ashwood,
		"and as one word, after the separator")
	_check(Workspace.workspace_argument(["--workspace", ashwood, "-s", "res://x.gd"]) == ashwood,
		"and is found among the engine's own arguments")
	_check(Workspace.workspace_argument(["--workspace", ashwood, "--workspace", "/tmp/other"]) == ashwood,
		"the first workspace given wins")
	_check(Workspace.workspace_argument(["--workspace"]) == "",
		"an argument with no directory names none")
	_check(Workspace.workspace_argument(["-s", "res://x.gd"]) == "",
		"a command line with no argument names none")

	# The three ways in, most specific first.
	Workspace.start(["--workspace", ashwood])
	_check(Workspace.root() == ashwood, "the argument is where the app works")
	_check(Workspace.load_root(settings) == ashwood, "and is remembered for the next run")

	Workspace.start([])
	_check(Workspace.root() == ashwood, "a run with no argument works where the last one did")

	dirs.remove(settings)
	Workspace.start([])
	_check(not Workspace.has_root(), "with nothing remembered the app has no workspace")
	_check(Workspace.needs_choice(), "and has to ask where to work")

	Workspace.start(["--workspace", home + "/gone"])
	_check(not Workspace.has_root(), "a directory that is not there is not taken")

	Workspace.start(["--workspace", ashwood])
	Workspace.start(["--workspace", home + "/gone"])
	_check(Workspace.root() == ashwood,
		"a mistyped argument falls back to the remembered directory rather than leaving the app nowhere")

	# Directories arrive spelled the ways the app spells them.
	_check(Workspace.set_root("user://workspace_test/ashwood"), "a user:// directory is taken")
	_check(Workspace.root() == ashwood, "and is read as a filesystem path")
	_check(Workspace.set_root(ashwood + "/"), "a directory with a trailing slash is taken")
	_check(Workspace.root() == ashwood, "and reads without it")
	var was = Workspace.root()
	_check(not Workspace.set_root(home + "/gone"), "a directory that is not there is refused")
	_check(Workspace.root() == was, "and leaves the workspace where it was")

	# Paths in and out of it.
	_check(Workspace.resolve("items.json") == ashwood + "/items.json",
		"a relative path is inside the workspace")
	_check(Workspace.resolve("modules/items.json") == ashwood + "/modules/items.json",
		"a path below it is too")
	_check(Workspace.resolve("/tmp/other.json") == "/tmp/other.json",
		"an absolute path is taken as it is")
	_check(Workspace.resolve("user://items.json") == "user://items.json",
		"and so is one with a scheme of its own")
	_check(Workspace.display(ashwood + "/items.json") == "items.json",
		"a file in the workspace reads as the short path it was written as")
	_check(Workspace.display("/tmp/other.json") == "/tmp/other.json",
		"a file outside it reads as it is")
	_check(Workspace.display("user://items.json") == "user://items.json",
		"and a file in user:// keeps its scheme")

	print("--- %d failure(s) ---" % failures)
	if failures > 0:
		OS.exit_code = 1
	get_tree().quit()


func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  " + label)
	else:
		failures += 1
		print("FAIL  " + label)
