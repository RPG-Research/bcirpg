#MAIN MENU:
#	The toolset's entry screen. Its windows hold unsaved work, so a request to
#	close the app is turned into a request to close each window first: a window
#	whose content refuses keeps the app open. Godot accepts the window close on
#	its own by default, which would skip that question entirely.

extends Control


func _ready() -> void:
	get_tree().set_auto_accept_quit(false)


func _notification(what: int) -> void:
	if what == MainLoop.NOTIFICATION_WM_QUIT_REQUEST:
		quit_if_clear()


# Each open panel is asked to close. One that refuses has put up its own
# question, so the app stays to let it be answered; closing again after that
# runs this once more, over whatever windows are left.
func quit_if_clear() -> void:
	for child in get_children():
		if child is Control and child.has_method("request_close"):
			if not child.request_close():
				return
	get_tree().quit()