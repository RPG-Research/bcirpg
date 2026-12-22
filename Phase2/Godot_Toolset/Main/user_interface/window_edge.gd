#WINDOW EDGE:
#	The panel a dialog is outlined with, and the place the line's offsets are
#	worked out. A dialog draws the frame the app's theme gives it - a light band
#	over the dark the body draws in - and a window draws a one-pixel line in the
#	darker edge colour around the whole of itself, band included. This is that line
#	for a dialog as well, the same stylebox in the same colour on both
#	(UiScale.window_edge_style): a dialog's band sits under the light of whatever it
#	was opened over, and without the line the two run together into one grey.
#
#	The panel is placed by the dialog rather than by a scene. 3.5's AcceptDialog
#	lays every control child out itself, from the margin the theme's Dialogs
#	section gives it, and what it gives this panel is the room the body holds -
#	which starts below the band and stops above the button row, and the line has to
#	reach past both. So the panel keeps the rect the dialog hands it, and the line
#	is drawn outside that rect by the stylebox's expand margins: the distances from
#	where the panel sits out to the dialog's outermost pixel.
#
#	Those distances are measured here rather than by whoever fits the dialog,
#	because the panel is placed after the dialog's own `resized` signal has gone
#	out - a fit made from the dialog can read the panel where it used to be, and
#	leave the line drawn around the wrong rect until something happens to fit it
#	again. Being placed is the panel's own news, so the panel fits the line then,
#	and again when a theme reaches it.
#
#	The app's own window is not one of these: its edge panel is placed by the
#	scene's anchors, already covering the band, so it has no offsets to carry and
#	the line is its own rect. It wears this script for the line itself and for the
#	stylebox that draws it, which is the one place either comes from.

extends Panel

# UiScale is the app's display singleton: the palette, the theme and the one way
# the line is drawn. Taken by path rather than through the autoload, which is not
# always up when a panel is made.
const UiScale = preload("res://middleware/display/UiScale.gd")

# How far outside the dialog's own rect the line is drawn: the line is the
# outermost thing there is, with the dialog's band and frame inside it, the way
# the app's own windows are drawn.
const EDGE_MARGIN := 1.0
# The mark the app's own line carries. The stylebox is made for a panel once and
# fitted again and again - a fit that put a new one on the panel every time would
# leave a caller holding a stylebox the panel no longer draws with - and the mark
# is how a fit tells the app's own line from a stylebox a scene arrived with.
const EDGE_META := "app_window_edge"


func _ready() -> void:
	# The line is on the panel before anything is drawn with it, and fitted again
	# from then on: a dialog places this panel whenever it is resized, and it
	# places it after its own `resized` signal has gone out, so the placement is
	# what the line follows rather than the dialog's news of it.
	fit_line()
	connect("item_rect_changed", self, "fit_line")


# A theme reaching this panel changes the band's height with everything else, and
# the panel may not have been placed with it yet: the fit waits for the frame to
# turn, once every control has had the news.
func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		call_deferred("fit_line")


#FUNCTION: Draw the line around the dialog this panel is on
#Params: nothing
#Returns: nothing
#Notes: The stylebox comes from UiScale, the app's one line, so a dialog is
#	outlined with the same pixel in the same colour the app's own windows are. It
#	is put on the panel rather than authored in a scene, which is what makes the
#	line one thing: a dialog anywhere in the app wears it, and no scene has to say
#	so, and a scene that does carry an edge of its own is drawn with it too. A
#	panel whose parent is not a dialog - the app's own window - takes the line and
#	nothing else, having no offsets to carry.
#
#	Only the offsets that moved are written, which is what keeps a fit from
#	answering itself: a stylebox put on a control is watched for changes, and 3.5
#	tells the control its theme has changed whenever that stylebox changes
#	(Control::_override_changed), so writing the same numbers again would be heard
#	as a theme change, and fit again, for as long as the app is up.
func fit_line() -> void:
	var style = get_stylebox("panel")
	if style == null or not style.has_meta(EDGE_META):
		style = UiScale.window_edge_style()
		style.set_meta(EDGE_META, true)
		add_stylebox_override("panel", style)
	var dialog = get_parent()
	if not (dialog is AcceptDialog):
		return
	var title = float(dialog.get_constant("title_height", "WindowDialog"))
	var frame = Rect2(Vector2(-EDGE_MARGIN, -title - EDGE_MARGIN),
		dialog.rect_size + Vector2(EDGE_MARGIN * 2.0, title + EDGE_MARGIN * 2.0))
	var placed = Rect2(rect_position, rect_size)
	var left = placed.position.x - frame.position.x
	var top = placed.position.y - frame.position.y
	var right = frame.end.x - placed.end.x
	var bottom = frame.end.y - placed.end.y
	if style.expand_margin_left == left and style.expand_margin_top == top \
			and style.expand_margin_right == right and style.expand_margin_bottom == bottom:
		return
	style.expand_margin_left = left
	style.expand_margin_top = top
	style.expand_margin_right = right
	style.expand_margin_bottom = bottom
