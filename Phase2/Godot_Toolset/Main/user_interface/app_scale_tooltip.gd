#APP SCALE TOOLTIP:
#	A tooltip that reads at the app's own type size inside a control drawn scaled
#	- the map's canvas, which zooms its cards, is the one place it is used.
#	Godot 3.5 draws a tooltip at the scale of the control the pointer is over
#	(viewport.cpp sets the popup's scale from it), so the map's tooltips shrink
#	with the cards when the map is zoomed out, until the prose they carry cannot
#	be read, and swell past their text when it is zoomed in. A control carrying
#	this script, or one that answers _make_custom_tooltip with build(), hands back
#	a tooltip drawn at the app's scale instead: the engine's tooltip frame with
#	the app's type on it, counter-scaled by whatever its control is scaled by, so
#	the engine's scale and this one cancel. The type is asked of the control, so
#	it is the size the app is set to, not the engine's built-in 14.
#	At scale one there is nothing to correct, so nothing is returned and the
#	engine's own tooltip is the one shown - this changes no tooltip outside a
#	zoom.
#	The counter-scale is only half the story: a tooltip that replaces another is
#	often left at scale one by the engine (it forgets which control it was about
#	to measure when it deletes the old one), and the words would then be drawn at
#	the zoom's share over again - the tooltip grown many times over. The popup
#	built here therefore carries app_scale_tooltip_popup.gd, which lays the words
#	against whatever scale the popup ends with.
#	(Godot 4 places a tooltip in the window's own space rather than scaling it
#	with its control, so the script would have nothing to do there.)

extends Label

const AppScaleTooltipPopup = preload("res://user_interface/app_scale_tooltip_popup.gd")


# The engine shows a tooltip the control it belongs to hands it; a label that
# carries this script hands back one drawn at the app's scale.
func _make_custom_tooltip(text: String) -> Control:
	return build(self, text)


#FUNCTION: The tooltip a scaled control draws
#Params: the control the tooltip belongs to, and the text to put on it
#Returns: a tooltip drawn at the app's scale, or null when the control is not
#	scaled - the engine's own tooltip is the one to show then
#Notes: What comes back is a place for the label rather than a box of its own:
#	the engine draws it at the control's scale, and the label inside is scaled
#	the other way, so the two cancel and the type is drawn at the app's size. The
#	background is the engine's own tooltip frame, which the label draws behind its
#	text, so a tooltip inside a zoom reads like every tooltip outside it. The
#	place is sized in the label's own units, since the engine measures it before
#	it scales it: the size it asks for is the size the label is drawn at. That is
#	what the place is built as, and the popup lays the words out again against
#	the scale it is finally given, since the engine does not always give it one.
static func build(owner: Control, text: String) -> Control:
	var drawn_scale = owner.get_global_transform().get_scale()
	if is_equal_approx(drawn_scale.x, 1.0) and is_equal_approx(drawn_scale.y, 1.0):
		return null
	var read = Label.new()
	read.text = text
	read.mouse_filter = Control.MOUSE_FILTER_IGNORE
	read.rect_scale = Vector2(1.0 / drawn_scale.x, 1.0 / drawn_scale.y)
	read.add_font_override("font", owner.get_font("font", "Label"))
	read.add_color_override("font_color", owner.get_color("font_color", "TooltipLabel"))
	read.add_stylebox_override("normal", owner.get_stylebox("panel", "TooltipPanel"))
	var popup = Control.new()
	popup.set_script(AppScaleTooltipPopup)
	popup.read = read
	popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	popup.add_child(read)
	read.rect_size = read.get_minimum_size()
	popup.rect_min_size = read.rect_size * read.rect_scale
	popup.set_notify_transform(true)
	return popup
