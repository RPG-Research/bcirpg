#QUITPROMPT:
#	The question quitting asks when a game is running: save it on the way out,
#	leave without saving, or stay and keep playing. It is a ConfirmationDialog
#	with a third answer, and it holds no policy of its own - GameCurrent owns it,
#	decides what each answer does, and can be exercised without a dialog at all.
#	It is exclusive (Godot 3.5: popup_exclusive, set in its own scene, as the
#	About dialog's is), so while it is up the screen behind it takes no input and
#	the question cannot be dismissed without an answer: a click or an Escape
#	outside a dialog that is only modal hides it, and a player who clicked the
#	game behind would be left with the question gone and nothing chosen. Tab is
#	what a two-key player has, and it walks the dialog's three answers and no
#	further.

extends ConfirmationDialog

#The third answer, as the custom button's action name.
signal discard_chosen

const DISCARD := "quit_without_saving"


func _ready() -> void:
	get_ok().text = "Save and quit"
	add_button("Quit without saving", true, DISCARD)
	connect("custom_action", self, "_on_custom_action")


#A custom button answers by its action name, and leaves the dialog up on its own:
#	the caller decides what happens next, which is quitting.
func _on_custom_action(action: String) -> void:
	if action == DISCARD:
		hide()
		emit_signal("discard_chosen")
