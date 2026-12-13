#WORKSPACE:
#	The directory the app works in: the directory the current module is in.
#	A module's files sit together - its items, its regions, whatever else lives
#	beside the document - and a toolset working on one module works in that
#	directory, so the workspace is no longer chosen on its own. CurrentModule
#	owns the module; the workspace is derived from it. Without a module there is
#	no workspace, and the app asks for a module rather than for a directory.
#	Paths resolve against it: one with a scheme of its own (res://, user://) or
#	a leading slash is taken as it is, and anything else is relative to the
#	workspace, so a screen can hold "items.json" without holding the tree above
#	it. Godot's own --path names the project and is not this.

extends Node


# The directory the app works in, as a filesystem path, or "" when no module is
# current.
func root() -> String:
	return CurrentModule.directory()


func has_root() -> bool:
	return CurrentModule.has_module()


func resolve(path: String) -> String:
	return CurrentModule.resolve(path)


func display(path: String) -> String:
	return CurrentModule.display(path)


# The filesystem path behind a user:// or res:// one; anything else, a picked
# file among them, is already one. The one spelling lives in CurrentModule; it
# is kept here because the screens ask the workspace for it.
func globalize(path: String) -> String:
	return CurrentModule.globalize(path)