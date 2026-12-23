#APP SCALE TOOLTIP POPUP:
#	The place an app-scale tooltip's words are drawn in: the control the engine
#	shows as the tooltip, holding the label the words are on.
#	Godot 3.5 scales a tooltip by the control the pointer is over, but a tooltip
#	that replaces another is often left at scale one: the engine deletes the old
#	tooltip before it measures, and that deletion runs _gui_cancel_tooltip, which
#	forgets the control the engine armed on - so its own check, "if there is a
#	control, set the scale from it", is given nothing (viewport.cpp's
#	_gui_show_tooltip and _gui_remove_control). The label's counter-scale is then
#	the only scale there is, and the tooltip is drawn at the zoom's share of the
#	app's size the wrong way round - over the map, one grown many times over is
#	what the reader sees. It is placed wrong too: the engine lays it out from a
#	size measured before the scale was known, so a popup left at scale one is
#	placed as if it were that huge thing, and is pulled far off the screen.
#	So the words are laid against the scale the tooltip actually ends with, not
#	the one it was built for: whenever the popup is scaled or moved, it reads its
#	own scale, counter-scales the label to it, and places itself by the pointer
#	with the size it is drawn at - right whether the engine set a scale or left
#	it at one.
#	(Godot 4 lays a tooltip out in the window's own space rather than scaling it,
#	so none of this has a place there.)

extends Control


# The label the tooltip's words are on, and the control scaled to draw them at
# the app's type size whatever scale the popup is given.
var read: Label


func _notification(what: int) -> void:
	if what != NOTIFICATION_TRANSFORM_CHANGED or read == null or not is_inside_tree():
		return
	_fit()


#FUNCTION: Lay the words out against the scale the popup was given
#Notes: The engine scales the popup, and a tooltip replacing another may never
#	have been told which scale that is, so the label cancels whatever scale the
#	popup ends with. The box is then the label as drawn, and the popup is placed
#	again - the engine's own position came from a size it had not yet scaled.
func _fit() -> void:
	var drawn = get_global_transform().get_scale()
	if drawn.x <= 0.0 or drawn.y <= 0.0:
		return
	var against = Vector2(1.0 / drawn.x, 1.0 / drawn.y)
	read.rect_scale = against
	read.rect_size = read.get_minimum_size()
	rect_min_size = read.rect_size * against
	rect_size = rect_min_size
	var fit = _beside_pointer(rect_size * drawn)
	if fit != rect_position:
		rect_position = fit


#FUNCTION: Where the tooltip is drawn, beside the pointer it was asked for at
#Params: the size the tooltip is drawn at on the screen
#Returns: the top left corner it is drawn from
#Notes: This is the engine's own rule (viewport.cpp places the tooltip at the
#	pointer plus the tooltip offset and pulls it back inside the screen), run on
#	the size the tooltip is actually drawn at rather than the size before its
#	scale. A tooltip too big for the screen is drawn from the top left corner.
func _beside_pointer(on_screen: Vector2) -> Vector2:
	var offset = Vector2(10, 10)
	if ProjectSettings.has_setting("display/mouse_cursor/tooltip_position_offset"):
		offset = ProjectSettings.get_setting("display/mouse_cursor/tooltip_position_offset")
	var at = get_global_mouse_position() + offset
	var room = get_viewport_rect().size - on_screen
	return Vector2(clamp(at.x, 0.0, max(room.x, 0.0)), clamp(at.y, 0.0, max(room.y, 0.0)))
