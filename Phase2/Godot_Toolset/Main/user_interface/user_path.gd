#USER PATH:
#	The two spellings of the same file: the user:// or res:// path a wizard shows
#	in its path field, and the filesystem path a FileDialog speaks. Paths are
#	plain strings, so this is a pair of functions rather than something to hold.

extends Reference


# The filesystem path behind a user:// or res:// one. Anything else is already a
# filesystem path, which is what a picker hands back.
static func globalize(path: String) -> String:
	if path.begins_with("user://") or path.begins_with("res://"):
		return ProjectSettings.globalize_path(path)
	return path


# The path as it reads everywhere else when it is inside the project's user
# directory, so a picked file comes back as user:// rather than a long home path.
static func display(path: String) -> String:
	var user_root = ProjectSettings.globalize_path("user://")
	if path.begins_with(user_root):
		return "user://" + path.substr(user_root.length())
	return path
