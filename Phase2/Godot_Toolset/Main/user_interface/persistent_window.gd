#PERSISTENT WINDOW:
#	The panel every wizard is hosted in. It carries the chrome: a drag strip,
#	resize edges, the window buttons, and the one-pixel edge the whole window is
#	outlined with. That edge is the app's one line rather than a stylebox of this
#	scene's own, and the dialogs the content holds are outlined with it too, from
#	the same place that lays them out (DialogLayout).
#	Maximising is remembered, so the toggle restores where the panel was, and any
#	minimum size a hosted scene asked for is put back on restore.
#	The panel says when the state changes, so the window button's arrow turns over
#	however the panel was maximized - its own button, or a double-click on the
#	title bar.
#	The title bar's height follows the theme rather than a fixed number of pixels:
#	a bigger type makes taller window buttons, and a bar that stayed 26px would
#	cut them off. The bar, the panel's body, the window's edge and the top borders
#	are fitted to the buttons whenever the theme changes, and a maximised panel
#	keeps the bar's height above it.
#	A maximised panel fills the room below its host's header and no more: the
#	app's menu row is the header, the window was opened from it, and it stays
#	readable while a window fills the app. Maximising is also asking to be seen,
#	so the panel comes to the front as it fills the room, however the toggle was
#	reached.

extends Control

const DialogLayout = preload("res://user_interface/dialog_layout.gd")

# Emitted when the panel goes between its place and the whole app window.
signal maximize_changed(maximized)

# The drag strip and the window buttons are drawn outside this panel's rect, so a
# maximise flush against the app window would hide the controls needed to restore
# or close it. These keep a bezel for them.
const CHROME_BEZEL = 14.0
# The height of a window button under the default theme, and the strip's own
# numbers around it: the bar reaches 5px above the row, the row sits 2px above
# the bar's bottom, and a maximise keeps the same 3px above the bar as a panel
# standing alone does. The height is what follows the theme; the rest are fixed.
const CHROME_BUTTON_HEIGHT = 20.0
const CHROME_BAR_MARGIN = 5.0
const CHROME_ROW_MARGIN = 2.0
const CHROME_BEZEL_GAP = 3.0
# How much of the bar the top border takes. The bar is where the panel is moved
# from, so the border that resizes it is a slice of the bar rather than a number
# of pixels: a third, which is about what a raised window border amounts to, and
# well under the half of the bar the middle edge took and the whole bar height a
# corner took. The corners end where the middle edge ends, so a corner grip is no
# taller than the edge it joins and the bar is draggable across its width.
const CHROME_RESIZE_SHARE = 1.0 / 3.0
# The borders that resize the panel, as the scene names them.
const RESIZE_BORDERS = ["resize top left", "resize top right", "resize bottom left",
	"resize bottom right", "resize top", "resize bottom", "resize left", "resize right"]

# The room the title bar needs at the top when the panel is maximised, fitted to
# the theme with the rest of the chrome.
var chrome_bezel_top = CHROME_BUTTON_HEIGHT + CHROME_BAR_MARGIN + CHROME_BEZEL_GAP

var normal_state = null
# A title can be set before this panel enters the tree, when the label below is
# not resolved yet, so it is kept until _ready puts it up.
var pending_title = ""

onready var title_label = get_node("move/Title")


func _ready() -> void:
	# The outline the whole window wears comes with the panel that draws it
	# (window_edge.gd), which is the same line a dialog wears - one stylebox in one
	# colour for both (UiScale.window_edge_style), so a window and a dialog opened
	# over it are outlined alike.
	fit_chrome()
	if pending_title != "" and title_label != null:
		title_label.text = pending_title


# A theme put on this panel, or on a screen above it, changes the buttons' size,
# so the chrome is fitted again. The fitting waits for the frame to turn: the
# notification reaches the controls in tree order, and a control fitted while
# its neighbour has not had the news yet would measure the old size.
func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and is_inside_tree():
		call_deferred("fit_chrome")
		call_deferred("fit_dialogs")


#FUNCTION: Fit the dialogs the content holds to the theme
#Params: nothing
#Returns: nothing
#Notes: What a window holds is a screen's scene, and the dialogs in it - a
#	question, a file picker - are drawn from the theme like everything else: their
#	text's place, and the line that has to be laid over the band the theme's type
#	asks for. The screen that owns a dialog fits it as well when it shows one, and
#	fitting it from the window too is what covers the wizards whose own scenes
#	were written before there was anything to fit.
func fit_dialogs() -> void:
	DialogLayout.fit_all(self)


#FUNCTION: Fit the chrome to the theme
#Params: nothing
#Returns: nothing
#Notes: The title bar is as tall as a window button under the theme in effect
#	plus the strip's own margin, and the panel's body, the strip and the top
#	borders all begin where the bar begins. The top borders end a third of the
#	way down the bar, which leaves the rest of it to the drag. A panel standing
#	alone - a test's - draws with the default theme's 20px buttons and keeps the
#	layout it had.
func fit_chrome() -> void:
	var height = _button_height()
	var strip = get_node("move")
	var top = -(height + CHROME_BAR_MARGIN)
	strip.margin_top = top
	# Where the top border's grip ends, measured from the bar it overlaps: the
	# bar's own bottom is the strip's far margin, which the scene sets.
	var grip_bottom = top + (strip.margin_bottom - top) * CHROME_RESIZE_SHARE
	for path in ["resize top left", "resize top right", "resize top"]:
		var grip = get_node(path)
		grip.margin_top = top
		grip.margin_bottom = grip_bottom
	get_node("Panel").margin_top = top
	# The window's edge is its outermost line and covers the same rect as the
	# body, so it starts where the body starts: at the top of the bar, which is
	# where the window's own top edge is at every size the themed type asks for.
	get_node("Edge").margin_top = top
	get_node("Row").margin_top = -(height + CHROME_ROW_MARGIN)
	chrome_bezel_top = height + CHROME_BAR_MARGIN + CHROME_BEZEL_GAP
	if is_maximized():
		margin_top = maximized_top()


# The room a maximised panel takes at the top: the title bar's own room below the
# host's header. The header is what the host keeps above its windows - the app's
# menu row - and no window reaches over it; a host that keeps nothing above its
# windows, as a test's does, leaves the bar's room alone.
func maximized_top() -> float:
	return _header_height() + chrome_bezel_top


# How far down the host's header reaches, as the host reports it: only a host
# that keeps something above its windows says.
func _header_height() -> float:
	var host = get_parent()
	if host != null and host.has_method("header_height"):
		return float(host.header_height())
	return 0.0


# The height of the window buttons under the theme in effect. The close button
# carries no icon of its own, so its height is the theme's alone rather than
# growing with the arrow drawn on the other one.
func _button_height() -> float:
	var row = get_node("Row")
	var surface = row.get_node_or_null("close window")
	if surface == null:
		return CHROME_BUTTON_HEIGHT
	return surface.get_combined_minimum_size().y


#FUNCTION: Put the edge over the content
#Params: nothing
#Returns: nothing
#Notes: A hosted scene draws to the window's own edge - the text and the band a
#	window holds reach the same rect the edge does - so the edge is drawn last or
#	the content covers the window's outline with its own. The opener calls this
#	once the content is in, and a window whose content is replaced calls it
#	again, which is why the dialogs the new content holds are fitted here as well.
#	The resize borders are raised with it: they stand outside the panel, and a
#	hosted scene's content can reach out there without being seen - the map's
#	cards are clipped by their canvas, and a control is picked wherever its rect
#	is - so a card off the canvas edge would take the press meant for the right
#	border and the resize arrow would never come up. The window buttons go over
#	the borders after them, since the top border is a slice of the bar they sit in.
func raise_edge() -> void:
	fit_dialogs()
	for border in RESIZE_BORDERS:
		get_node(border).raise()
	get_node("Row").raise()
	get_node("Edge").raise()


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
		margin_top = maximized_top()
		margin_right = -CHROME_BEZEL
		margin_bottom = -CHROME_BEZEL
		# The window the author maximised is the one they are working in, so the
		# window it was opened from does not stay over it.
		if get_parent() != null:
			raise()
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