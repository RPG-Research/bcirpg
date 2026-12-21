#DIALOG LAYOUT:
#	Godot 3.5 places a dialog's text from the "Dialogs" margin read once, when
#	the dialog is built - before it has a theme, so it is the default theme's
#	8px whatever theme the app puts on later. The app draws a title band whose
#	height follows the type, so the text is moved below the band here, from the
#	theme in effect, whenever the theme changes. The engine re-places the rest
#	of the dialog itself on a theme change; only the text's place is fixed at
#	construction, and only that is set here.
#
#	The margin the app's theme sets is the padding the frame keeps, and the text's
#	top is that margin as it stands: the band is drawn above the dialog's rect, so
#	the text at the margin is already below it. Commands that show a dialog call
#	fit with the dialog they are about to show, as the app's own screen does with
#	the dialogs in its scene.
#
#	The edge a dialog may carry is fitted here too, because it is the same kind
#	of thing: a band whose height follows the type, and a line that has to be
#	laid over it again every time that height changes.

extends Reference

# How far outside the dialog's own rect the window's edge is drawn: the line is
# the outermost thing there is, with the dialog's band and frame inside it, the
# way the app's own windows are drawn.
const EDGE_MARGIN := 1.0


static func fit(dialog: AcceptDialog) -> void:
	if dialog == null:
		return
	fit_edge(dialog)
	var label = dialog.get_label()
	if label == null:
		return
	var margin = float(dialog.get_constant("margin", "Dialogs"))
	var button_margin = float(dialog.get_constant("button_margin", "Dialogs"))
	label.margin_left = margin
	label.margin_top = margin
	label.margin_right = -margin
	label.margin_bottom = -button_margin - 10


#FUNCTION: Lay the window's own edge over a dialog's frame
#Params: the dialog
#Returns: nothing
#Notes: A dialog draws the frame the app's theme gives it - a light band over the
#	body, edged in the band's own grey - which is not what the app's own windows
#	draw around themselves: those carry a one-pixel line in the darker edge colour
#	around the whole of them, with the light band and frame inside it. A dialog
#	that holds an Edge panel of its own is drawn the windows' way instead, so a
#	view shown in one reads as the same kind of thing as the view beside it.
#
#	The line cannot simply be the panel's own rect: 3.5's AcceptDialog places every
#	control child itself, from the margin the theme's Dialogs section gives it, and
#	what it gives the edge is the room its body holds - which stops above the
#	button row and starts below the band, where the edge has to reach. So the panel
#	keeps the rect the dialog hands it and draws the line outside that rect with
#	the stylebox's expand margins: one pixel out for the frame, and the band's own
#	height above it, since the band is drawn above the dialog's rect rather than in
#	it. The dialog re-places the panel at every size, so the line follows a window
#	being dragged out with nothing to refit; only the distances to the frame's
#	outermost pixel are theme work, and they are set again whenever the theme is.
static func fit_edge(dialog: AcceptDialog) -> void:
	var edge = dialog.get_node_or_null("Edge")
	if edge == null:
		return
	var style = edge.get_stylebox("panel")
	if style == null:
		return
	var title = float(dialog.get_constant("title_height", "WindowDialog"))
	var frame = Rect2(Vector2(-EDGE_MARGIN, -title - EDGE_MARGIN),
		dialog.rect_size + Vector2(EDGE_MARGIN * 2.0, title + EDGE_MARGIN * 2.0))
	var placed = Rect2(edge.rect_position, edge.rect_size)
	style.expand_margin_left = placed.position.x - frame.position.x
	style.expand_margin_top = placed.position.y - frame.position.y
	style.expand_margin_right = frame.end.x - placed.end.x
	style.expand_margin_bottom = frame.end.y - placed.end.y
	edge.raise()
