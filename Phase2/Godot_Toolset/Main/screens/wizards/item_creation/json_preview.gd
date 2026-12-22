#JSON PREVIEW:
#	Read-only view of a section of the module as it stands in memory, printed the
#	way ItemDocument writes it. A check on what Save would write for the window
#	that opened it - its own subtree, not a second editor: the text can be selected
#	and scrolled but never changed.
#	It is the text and nothing else. The frame it is shown in - the app's own
#	window when the items or creatures window opens it, a dialog when the regions
#	editor does - draws the title, the edge and the padding, so the same view is
#	drawn the same way in both and neither carries a band of its own. What would
#	stop Save is said where the rest of the news is: in the title of the thing
#	showing this and in the status bar behind it, never in a strip under the text.

extends Control

var text_edit = null


func _ready() -> void:
	text_edit = get_node("Text")


#FUNCTION: Show a document
#Params: the text to show
#Returns: nothing
#Notes: The text is put back to its first line and column, so a second showing of
#	a document the author had scrolled through starts at the top of it.
func show_json(text: String) -> void:
	if text_edit == null:
		text_edit = get_node("Text")
	text_edit.text = text
	text_edit.cursor_set_line(0)
	text_edit.cursor_set_column(0)
