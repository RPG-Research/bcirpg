#PASSAGE BOX:
#	One box of prose on a form: what it shows, how tall it stands, and the two
#	things a form has to do about that in Godot 3.5.
#	A passage is not a value on a line. A region's or a location's description, a
#	space's text, an action's parameters - and the words a form types prose into
#	where the record has none yet - are paragraphs, so they want a box that wraps
#	them and scrolls within itself rather than one that runs off the side of the
#	row. The box stands a few lines of the type it is drawn with, so a form is read
#	down without a wall of prose standing in it.
#	The measuring is here rather than in each form because both halves of it are
#	easy to get wrong the same way. The height of a line is the drawn font's, which
#	the box only knows once it is in the tree - a box asked before that measures in
#	the default theme, where the app's own type is not. And Godot 3.5 measures a
#	line the first time it is asked how wide it is and keeps that number when the
#	font changes underneath it, so a box given its text before it joins the tree
#	believes its lines fit: the prose runs off the right edge, the box never wraps,
#	and neither scroll bar comes up. So the text goes in once the box is in the
#	tree, and in again whenever the font it is drawn with changes. (Godot 4 has no
#	such cache; a form there would be one `rect_min_size` and no more.)

extends Reference

# How many lines of its own type a box stands before it scrolls within itself.
const LINES := 3

# What a box asks for outside a tree, where there is no theme to measure a font
# in: the same three lines at the type the toolset is drawn at by default.
const FALLBACK_HEIGHT := 72.0


#FUNCTION: Put a passage in its box
#Params: the box, and what it shows
#Returns: nothing
#Notes: The box is given its text once it has joined the tree, and its height is
#	taken from the font it is drawn with there. A control's `text_changed` goes out
#	from this, so a caller filling a box from a record guards the fill the way it
#	guards every other field: a fill is not the author's change.
static func fill(edit: TextEdit, text: String) -> void:
	edit.text = text
	measure(edit)


#FUNCTION: Measure a box again in the font it is drawn with now
#Params: the box
#Returns: nothing
#Notes: The text is put in again, which is what makes the engine measure its lines
#	anew, and the box stands its own lines of the new font; the caret is put back
#	where it was, since putting the text in moves it.
static func remeasure(edit: TextEdit) -> void:
	var caret_line = edit.cursor_get_line()
	var caret_column = edit.cursor_get_column()
	edit.text = edit.text
	edit.cursor_set_line(caret_line)
	edit.cursor_set_column(caret_column)
	measure(edit)


#FUNCTION: The height a box of this type wants
#Params: the box, and how many lines it stands, which most callers leave alone
#Returns: the height in pixels
#Notes: The font's own height, the space the box puts between its lines, and the
#	frame it draws them in - so a box drawn at a larger type asks for a taller box
#	rather than standing at a fixed number of pixels.
static func height(edit: TextEdit, lines := LINES) -> float:
	var font = edit.get_font("font")
	if font == null:
		return FALLBACK_HEIGHT
	var line = font.get_height() + edit.get_constant("line_spacing")
	return float(line * lines) + edit.get_stylebox("normal").get_minimum_size().y


# The height, put on the box: what a form holds a passage at.
static func measure(edit: TextEdit, lines := LINES) -> void:
	edit.rect_min_size = Vector2(0, height(edit, lines))
