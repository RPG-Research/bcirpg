#JSON PREVIEW:
#	Read-only view of the items file as it stands in memory, printed the way
#	ItemDocument writes it. A check on what Save would write, not a second
#	editor: the text can be selected and scrolled but never changed.

extends Control

# The band the note sits in is as tall as the note's own type plus the 3px it
# keeps above and below, and the text stops 6px above the band. A band fixed at
# the 26px the scene was drawn at cuts the note off at every size the app draws
# larger than the one it was built at, so both are set from the theme in effect
# - the same rule the wizard's own band follows.
const STATUS_BAR_MARGIN := 3.0
const STATUS_BAR_GAP := 6.0

var text_edit = null


func _ready() -> void:
	text_edit = get_node("Text")
	fit_status_bar()


# A theme put on this window, or on a screen above it, changes the type's size,
# so the band is fitted again. The fitting waits for the frame to turn, the way
# the window's chrome does: a control fitted while its neighbour has not had the
# news yet would measure the old size.
func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and is_inside_tree():
		call_deferred("fit_status_bar")


#FUNCTION: Fit the note's band to the type
#Params: nothing
#Returns: nothing
#Notes: The band's bottom is the window's own bottom edge and stays there; only
#	its top moves, so a bigger note grows the band upward into the text's room
#	rather than off the window.
func fit_status_bar() -> void:
	var bar = get_node("StatusBar")
	var height = get_node("StatusBar/Label").get_combined_minimum_size().y
	bar.margin_top = bar.margin_bottom - (height + STATUS_BAR_MARGIN * 2.0)
	get_node("Text").margin_bottom = bar.margin_top - STATUS_BAR_GAP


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