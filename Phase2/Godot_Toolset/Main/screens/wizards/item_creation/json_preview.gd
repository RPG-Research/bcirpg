#JSON PREVIEW:
#	Read-only view of the items file as it stands in memory, printed the way
#	ItemDocument writes it. A check on what Save would write, not a second
#	editor: the text can be selected and scrolled but never changed.

extends Control

var text_edit = null


func _ready() -> void:
	text_edit = get_node("Text")


#FUNCTION: Show a document
#Params: text to show, and the line under it
#Notes: The line changes when the document did not load, because then the text is
#	not what Save would write - Save refuses the file as it stands.
func show_json(text: String, note := "Read-only - this is what Save would write") -> void:
	if text_edit == null:
		text_edit = get_node("Text")
	text_edit.text = text
	text_edit.cursor_set_line(0)
	text_edit.cursor_set_column(0)
	get_node("StatusBar/Label").text = note