#MAXIMIZE WINDOW BUTTON:
#	Toggles the panel it sits in between its normal place and the whole app
#	window. The panel owns the state; this only asks it and shows the result, and
#	the panel says when the state changes, so the arrow turns over whatever
#	maximized it. Keeping the face here instead left the arrow lying whenever the
#	title bar's double-click did the work.
#	The button sits in the title bar's row rather than directly in the panel, so
#	the panel is found by walking up rather than by taking the parent.
#	The face is an arrow rather than a word: up to fill the app window, down to
#	go back. Godot's built-in font carries no arrow glyphs, so the two triangles
#	are drawn here instead of being typed.
#	The arrow is drawn to the window button the theme draws - a bigger type makes
#	a taller button - so it is drawn again when the theme changes rather than
#	staying nine pixels wide in a button twice the size.

extends Button

# The arrow the default theme's 20px button is given. The theme's height scales
# the triangle from these; its width is kept to the same shape, two rows wide
# for every row tall.
const ARROW_REFERENCE = Vector2(9, 5)
const BUTTON_REFERENCE_HEIGHT = 20.0
const ARROW_COLOR := Color(0.87, 0.87, 0.88, 1)

var up_arrow = null
var down_arrow = null
# The panel's state as this last heard it, so the face can be redrawn when the
# theme changes without the panel having to say again.
var maximized_state = false


func _ready():
	connect("button_up", self, "_on_maximize_button_up")
	_fit_arrow()
	text = ""
	var panel = _find_panel()
	if panel != null and panel.has_signal("maximize_changed"):
		panel.connect("maximize_changed", self, "_on_maximize_changed")
		_on_maximize_changed(panel.is_maximized())


# A theme put on the button, or on a screen above it, changes the button's size,
# so the arrow is drawn again. The drawing waits for the frame to turn: the
# notification reaches the controls in tree order, and the close button beside
# this one has not measured its new size when this one is told.
func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		call_deferred("_fit_arrow")


func _on_maximize_button_up():
	var panel = _find_panel()
	if panel == null:
		return
	panel.toggle_maximize()


func _on_maximize_changed(maximized: bool) -> void:
	maximized_state = maximized
	icon = down_arrow if maximized else up_arrow


#FUNCTION: Arrow
#Notes: One solid triangle, widest at its base, drawn a pixel at a time because
#	there is nothing in the default theme to borrow for it. Both faces are drawn
#	for the height the theme gives the button, so the width always fits the
#	longest row exactly.
func _fit_arrow() -> void:
	var height = max(1, int(round(ARROW_REFERENCE.y * _button_height() / BUTTON_REFERENCE_HEIGHT)))
	var size = Vector2(2 * height - 1, height)
	up_arrow = _triangle(true, size)
	down_arrow = _triangle(false, size)
	_on_maximize_changed(maximized_state)


# The height of the window buttons under the theme in effect, read from the
# close button beside this one: it carries no icon of its own, so its height is
# the theme's alone rather than growing with the arrow.
func _button_height() -> float:
	var row = get_parent()
	var surface = row.get_node_or_null("close window") if row != null else null
	if surface == null:
		return BUTTON_REFERENCE_HEIGHT
	return surface.get_combined_minimum_size().y


func _find_panel():
	var node = get_parent()
	while node != null:
		if node.has_method("toggle_maximize"):
			return node
		node = node.get_parent()
	return null


func _triangle(points_up: bool, size: Vector2) -> ImageTexture:
	var image = Image.new()
	image.create(int(size.x), int(size.y), false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	for row in range(int(size.y)):
		var width = 1 + row * 2
		var left = (int(size.x) - width) / 2
		var y = row if points_up else int(size.y) - 1 - row
		image.fill_rect(Rect2(left, y, width, 1), ARROW_COLOR)
	var texture = ImageTexture.new()
	texture.create_from_image(image)
	return texture
