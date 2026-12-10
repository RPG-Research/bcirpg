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

extends Button

const ARROW_SIZE := Vector2(9, 5)
const ARROW_COLOR := Color(0.87, 0.87, 0.88, 1)

var up_arrow = null
var down_arrow = null


func _ready():
	connect("button_up", self, "_on_maximize_button_up")
	up_arrow = _triangle(true)
	down_arrow = _triangle(false)
	text = ""
	var panel = _find_panel()
	if panel != null and panel.has_signal("maximize_changed"):
		panel.connect("maximize_changed", self, "_on_maximize_changed")
		_on_maximize_changed(panel.is_maximized())


func _on_maximize_button_up():
	var panel = _find_panel()
	if panel == null:
		return
	panel.toggle_maximize()


func _on_maximize_changed(maximized: bool) -> void:
	icon = down_arrow if maximized else up_arrow


func _find_panel():
	var node = get_parent()
	while node != null:
		if node.has_method("toggle_maximize"):
			return node
		node = node.get_parent()
	return null


#FUNCTION: Arrow
#Notes: One solid triangle, widest at its base, drawn a pixel at a time because
#	there is nothing in the default theme to borrow for it.
func _triangle(points_up: bool) -> ImageTexture:
	var image = Image.new()
	image.create(int(ARROW_SIZE.x), int(ARROW_SIZE.y), false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	for row in range(int(ARROW_SIZE.y)):
		var width = 1 + row * 2
		var left = (int(ARROW_SIZE.x) - width) / 2
		var y = row if points_up else int(ARROW_SIZE.y) - 1 - row
		image.fill_rect(Rect2(left, y, width, 1), ARROW_COLOR)
	var texture = ImageTexture.new()
	texture.create_from_image(image)
	return texture
