#PERSISTENT WINDOW:
#	The panel every wizard is hosted in. It carries the chrome: a drag strip,
#	resize edges and the window buttons.
#	Maximising is remembered, so the toggle restores where the panel was, and any
#	minimum size a hosted scene asked for is put back on restore.
#	The panel says when the state changes, so the window button's arrow turns over
#	however the panel was maximized - its own button, or a double-click on the
#	title bar.

extends Control

# Emitted when the panel goes between its place and the whole app window.
signal maximize_changed(maximized)

# The drag strip and the window buttons are drawn outside this panel's rect, so a
# maximise flush against the app window would hide the controls needed to restore
# or close it. These keep a bezel for them.
const CHROME_BEZEL = 14.0
# The title bar is 26px and reaches 25px above this panel's rect, so the bezel
# has to clear that or a maximise cuts the top off the bar.
const CHROME_BEZEL_TOP = 28.0

var normal_state = null
# A title can be set before this panel enters the tree, when the label below is
# not resolved yet, so it is kept until _ready puts it up.
var pending_title = ""

onready var title_label = get_node("move/Title")


func _ready() -> void:
	if pending_title != "" and title_label != null:
		title_label.text = pending_title


# The panel asks whatever content it holds before it goes, the way a document
# asks before a closing program: content that keeps unsaved work can refuse and
# put up its own question, and the panel stays. Reports whether it closed.
func request_close() -> bool:
	for child in get_children():
		if child is Control and child.has_method("confirm_close"):
			if not child.confirm_close():
				return false
	queue_free()
	return true


func set_window_title(text: String) -> void:
	pending_title = text
	if title_label != null:
		title_label.text = text


func window_title() -> String:
	if title_label == null:
		return pending_title
	return title_label.text


func is_maximized() -> bool:
	return normal_state != null


func toggle_maximize() -> bool:
	if normal_state == null:
		normal_state = {
			"anchor_left": anchor_left,
			"anchor_top": anchor_top,
			"anchor_right": anchor_right,
			"anchor_bottom": anchor_bottom,
			"margin_left": margin_left,
			"margin_top": margin_top,
			"margin_right": margin_right,
			"margin_bottom": margin_bottom,
			"min_size": rect_min_size
		}
		rect_min_size = Vector2(0, 0)
		anchor_left = 0.0
		anchor_top = 0.0
		anchor_right = 1.0
		anchor_bottom = 1.0
		margin_left = CHROME_BEZEL
		margin_top = CHROME_BEZEL_TOP
		margin_right = -CHROME_BEZEL
		margin_bottom = -CHROME_BEZEL
	else:
		anchor_left = normal_state["anchor_left"]
		anchor_top = normal_state["anchor_top"]
		anchor_right = normal_state["anchor_right"]
		anchor_bottom = normal_state["anchor_bottom"]
		margin_left = normal_state["margin_left"]
		margin_top = normal_state["margin_top"]
		margin_right = normal_state["margin_right"]
		margin_bottom = normal_state["margin_bottom"]
		rect_min_size = normal_state["min_size"]
		normal_state = null
	var maximized = is_maximized()
	emit_signal("maximize_changed", maximized)
	return maximized