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
#	The line a dialog is outlined with belongs to a panel of its own in the same
#	scene, and to the same place a window's line comes from, so a dialog and a
#	window are outlined alike. What is done with that panel here is only to make
#	sure the dialog has one, and to keep it over the content: the line itself is
#	fitted where it is drawn from (window_edge.gd), on the panel rather than from
#	the dialog above it, because the engine places a dialog's panel after the
#	dialog's own resize news has gone out.

extends Reference

# The panel a dialog's line is drawn with. Its script is what gives the dialog the
# app's line and fits it, so a dialog is outlined whether its scene carries an edge
# of its own or not - the app's dialogs are drawn from one theme, so they are
# outlined with one line, from one place.
const EdgePanel = preload("res://user_interface/window_edge.gd")

# What a dialog's edge panel is called, so a scene that carries one of its own is
# used rather than a second one being made beside it.
const EDGE_NODE := "Edge"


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


#FUNCTION: Give a dialog the line the app outlines its windows with
#Params: the dialog
#Returns: nothing
#Notes: A dialog draws the frame the app's theme gives it - a light band over the
#	body, edged in the band's own grey - which is not what the app's own windows
#	draw around themselves: those carry a one-pixel line in the darker edge colour
#	around the whole of them, with the light band and frame inside it. A dialog
#	needs that line for the same reason a window does, and one more of its own: its
#	band is the light of whatever it was opened over, so the two run together with
#	nothing between them. A scene therefore does not have to remember to carry an
#	edge - every dialog fitted here is given one, and drawn the windows' way.
#
#	The line is not the panel's own rect: that is the room the dialog's body holds,
#	which starts below the band and stops above the button row, and the line has to
#	reach past both. The fitting of it belongs to the panel, which knows when the
#	engine has placed it; what is asked of it here is that fit, and the raise that
#	keeps the content below it - a hosted scene draws to the window's own edge - from
#	covering the outline.
static func fit_edge(dialog: AcceptDialog) -> void:
	var edge = _edge_panel(dialog)
	if edge == null:
		return
	edge.fit_line()
	edge.raise()


#FUNCTION: The panel a dialog's line is drawn with
#Params: the dialog
#Returns: the edge panel the dialog carries, making it one where the scene has none
#Notes: Made rather than authored, because the line belongs to the app's way of
#	drawing a dialog rather than to any one scene: a dialog anywhere in the app is
#	outlined without its scene having to say so, and a scene that does carry an
#	edge of its own is drawn with that panel rather than with a second one beside
#	it. A Panel child is placed by the dialog the way its own body is, and it takes
#	no pointer events, so nothing the dialog holds moves for it.
static func _edge_panel(dialog: AcceptDialog) -> Panel:
	var edge = dialog.get_node_or_null(EDGE_NODE)
	if edge is Panel:
		if edge.get_script() == null:
			edge.set_script(EdgePanel)
		return edge
	var made = Panel.new()
	made.name = EDGE_NODE
	made.anchor_right = 1.0
	made.anchor_bottom = 1.0
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.set_script(EdgePanel)
	dialog.add_child(made)
	return made


#FUNCTION: Fit every dialog a node holds
#Params: the node to walk
#Returns: nothing
#Notes: A screen fits the dialogs in its own scene, and a window fits the ones the
#	scene it was handed carries - which is how the wizards that predate this fit
#	get their dialogs drawn the app's way without their own scenes saying anything.
#	The walk goes down the whole tree, so a dialog inside a window inside a screen
#	is found wherever it sits.
static func fit_all(node: Node) -> void:
	for child in node.get_children():
		if child is AcceptDialog:
			fit(child)
		else:
			fit_all(child)
