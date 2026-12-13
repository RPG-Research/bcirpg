#CURRENT MODULE TEST:
#	Checks which module the app is working on and how it is told: the --module
#	argument beats the remembered module, a remembered one is used when no
#	argument is given, a module that is not there is refused rather than worked
#	on, and the name and directory read off it. The workspace is the directory
#	the current module is in, so the paths that resolve against it are checked
#	here too, and read back as the short spelling they were written in.
#	Run: godot3 --no-window --path Main res://test_scripts/current_module_test.tscn

extends Node

var failures = 0
var home = ""
var ashwood = ""
var module = ""
var settings = ""


func _ready() -> void:
	print("--- current module test ---")
	var dirs = Directory.new()
	dirs.make_dir_recursive("user://current_module_test/ashwood")
	home = ProjectSettings.globalize_path("user://current_module_test").rstrip("/")
	ashwood = home + "/ashwood"
	module = ashwood + "/Module_A.json"
	settings = "user://current_module_test/toolset.cfg"
	_write(module, "{}")
	_check(CurrentModule != null, "the app has a current module")
	_check(Workspace != null, "and a workspace derived from it")

	# A run of the tests keeps its own remembered module, so it never reads or
	# writes the one the author's app works on.
	CurrentModule.settings_path = settings
	dirs.remove(settings)

	# The engine does not take --module, so it hands it through wherever it is
	# written, as two words or as one.
	_check(CurrentModule.module_argument(["--module", module]) == module,
		"the module can be given as two words")
	_check(CurrentModule.module_argument(["-s", "res://x.gd", "--", "--module=" + module]) == module,
		"and as one word, after the separator")
	_check(CurrentModule.module_argument(["--module", module, "-s", "res://x.gd"]) == module,
		"and is found among the engine's own arguments")
	_check(CurrentModule.module_argument(["--module", module, "--module", "/tmp/other.json"]) == module,
		"the first module given wins")
	_check(CurrentModule.module_argument(["--module"]) == "",
		"an argument with no module names none")
	_check(CurrentModule.module_argument(["-s", "res://x.gd"]) == "",
		"a command line with no argument names none")

	# The three ways in, most specific first.
	CurrentModule.start(["--module", module])
	_check(CurrentModule.path == module, "the argument is the module the app works on")
	_check(CurrentModule.remembered_module(settings) == module, "and is remembered for the next run")

	CurrentModule.start([])
	_check(CurrentModule.path == module, "a run with no argument works on the module the last one did")

	dirs.remove(settings)
	CurrentModule.start([])
	_check(not CurrentModule.has_module(), "with nothing remembered the app has no module")
	_check(CurrentModule.needs_choice(), "and has to ask which one to work on")

	CurrentModule.start(["--module", ashwood + "/gone.json"])
	_check(not CurrentModule.has_module(), "a module that is not there is not taken")

	CurrentModule.start(["--module", module])
	CurrentModule.start(["--module", ashwood + "/gone.json"])
	_check(CurrentModule.path == module,
		"a mistyped argument falls back to the remembered module rather than leaving the app with none")

	# Modules arrive spelled the ways the app spells them.
	_check(CurrentModule.open("user://current_module_test/ashwood/Module_A.json"), "a user:// module is taken")
	_check(CurrentModule.path == module, "and is read as a filesystem path")
	var was = CurrentModule.path
	_check(not CurrentModule.open(ashwood + "/gone.json"), "a module that is not there is refused")
	_check(CurrentModule.path == was, "and leaves the current module where it was")
	_check(not CurrentModule.open(ashwood + "/"), "a directory is not a module")

	# The name and the directory read off the module.
	_check(CurrentModule.name() == "Module_A", "the module is named for its file")
	_check(CurrentModule.directory() == ashwood, "and the workspace is the directory it is in")
	_write(ashwood + "/Module_B_items.json", "{}")
	CurrentModule.open(ashwood + "/Module_B_items.json")
	_check(CurrentModule.name() == "Module_B", "an old items file names the module it belongs to")

	# The workspace is derived from the module, not chosen on its own.
	CurrentModule.open(module)
	_check(Workspace.root() == ashwood, "the workspace is the current module's directory")
	_check(Workspace.has_root(), "and there is one while a module is current")
	_check(Workspace.globalize("user://current_module_test/ashwood/Module_A.json") == module,
		"a user:// path reads as its filesystem path")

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

	# With no module there is no workspace, and a relative path is left alone
	# rather than being put in front of a directory that is not there.
	CurrentModule.close(false)
	_check(not CurrentModule.has_module(), "closing leaves the app with no module")
	_check(not Workspace.has_root(), "and so with no workspace")
	_check(Workspace.resolve("items.json") == "items.json",
		"and a relative path is not resolved against nothing")
	_check(Workspace.root() == "", "a workspace with no module has no directory")

	print("--- %d failure(s) ---" % failures)
	if failures > 0:
		OS.exit_code = 1
	get_tree().quit()


func _write(path: String, text: String) -> void:
	var file = File.new()
	file.open(path, File.WRITE)
	file.store_string(text)
	file.close()


func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  " + label)
	else:
		failures += 1
		print("FAIL  " + label)