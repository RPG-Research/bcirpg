#OPTION:
#	One thing the player may choose: an option a space carries, a thing's verb,
#	the Inventory page, the way back, a choice in a fight. Pressing it hands its
#	destination to the game (Game._on_option_pressed), which is the one place a
#	destination is read; what the words lead to is the screen's business and not
#	this control's.
#	The words wrap. Godot 3.5 draws a Button's text on one line and has no
#	autowrap to ask for - Godot 4 grew Button.autowrap_mode for it - so the words
#	are drawn by a Label inside the button and the button is given the room they
#	came to. It is the reading Game._fit_title_bars already makes for its two
#	title bars: the theme's stylebox says where its own box ends, the words are
#	placed inside that edge, and the row is as tall as the wrapped words need. A
#	short option is one line; a long one wraps to as many as the pane gives it,
#	which is what keeps a module's own long reply - Sebastian's hundred and
#	eighteen character answer at the shore - inside the pane, rather than running
#	off its right edge into a bar a two-key player has no way to reach.
#	The room comes from the pane, not from the row: how wide a row may be is the
#	options pane's own measure (_room_for_row), because a scrolling pane hands
#	its child no width to read - 3.5 sizes that child to the child's minimum, so
#	a row answering "how much room do I have" out of the containers around it
#	would be told its own width back.
#	The row is drawn shrunk to the width it asks for (Option.tscn,
#	size_flags_horizontal = 0, which Godot 4 names SIZE_SHRINK_BEGIN) rather than
#	filled to the pane's: a short option is a button the size of its words, as it
#	was when the button drew them itself.
#	The words are the Label's and are held nowhere else, so the button's own text
#	is left empty; Option.words() is how the game and its tests read them back.
extends Button

signal option_pressed(destinationLabel)

#A hair of room beside words that fit on one line. A Label shapes the words a
#	shade wider than the font measures them, so a row exactly as wide as the font
#	says wraps the last word onto a line of its own - which is a row one line
#	taller than the option it draws. Four pixels is not visible beside words of a
#	hundred, and it is room the row would have given them anyway.
const ONE_LINE_SLACK = 4.0

var destinationLabel

#The colour the words were last drawn in, so a redraw that changes nothing does not
#	write the Label's colour again. See _use_button_colour().
var words_colour = Color(0, 0, 0, 0)


func _ready() -> void:
	_use_button_font()
	_fit_words()
	#The row is laid out again whenever its width changes - the pane it is in is
	#	resized, or a scrollbar takes a share of it - and the words wrap again to
	#	the width they are given. The button and the Label are both listened to:
	#	which of the two is resized first is the engine's to decide, and the
	#	reading is right only once the Label has its width.
	connect("resized", self, "_fit_words")
	_words_label().connect("resized", self, "_fit_words")


#FUNCTION: Say something on this option
#Params: the words, as the game wrote them (already filled in by ModuleText)
#Returns: Nothing; the row is resized to what the words came to
func set_words(said: String) -> void:
	_words_label().text = said
	_fit_words()


#FUNCTION: What this option says
#Returns: the words this option shows
func words() -> String:
	return _words_label().text


func _on_Option_button_up() -> void:
	emit_signal("option_pressed", destinationLabel)


#FUNCTION: The Label the words are drawn on
#Returns: the Label, from the scene
#Notes: Asked for by name rather than held in an `onready` variable: Game's
#	create_option says what an option says before the option is added to the tree,
#	which is before an onready variable would have been filled.
func _words_label() -> Label:
	return get_node("Words") as Label


#FUNCTION: Draw the words in the font of the button they are on
#Params: None
#Returns: Nothing; the Label is told which font to draw with
#Notes: The theme gives a Label a font of its own - 20pt against the option's
#	30pt in the shipped themes - and an option is the size of every other option
#	whether or not its words wrapped. Written only when it differs, because this
#	is read again on a theme change: an override the Label already holds would
#	report a change of the Label's own and come back here.
func _use_button_font() -> void:
	var font = get_font("font")
	if font == null or _words_label().get_font("font") == font:
		return
	_words_label().add_font_override("font", font)


#FUNCTION: Give the row the room its words came to
#Params: None
#Returns: Nothing; the words are placed and the row is resized
#Notes: The words sit inside the stylebox the theme draws, where the button's own
#	text would have: get_margin takes the Margin enum here and falls back to the
#	border width where a stylebox sets no content margin, which Godot 4 spells
#	get_content_margin(SIDE_LEFT) and the like. The normal stylebox places them
#	rather than the one the row happens to be drawn in, so the words do not jump
#	up and down while the button is held.
#	The width is the one line the words take, cut down to the room the row is
#	given: what does not fit on that one line is wrapped by the Label inside it.
#	Both are written as the row's minimum size and not as its size, a container
#	being what sets a Control's size: a Button never asks its children how big it
#	should be (Control._get_minimum_size is not called on one), so this is the
#	one way a row can say how wide it wants to be. The height is the Label's own
#	minimum size, which is how tall the words are at the width they are drawn in.
#	Each is written only when it differs, because this runs on every resize and
#	the row's own size is part of what is being laid out.
func _fit_words() -> void:
	var box = get_stylebox("normal")
	if box == null:
		return
	var say = _words_label()
	var left = box.get_margin(MARGIN_LEFT)
	var right = box.get_margin(MARGIN_RIGHT)
	var top = box.get_margin(MARGIN_TOP)
	var bottom = box.get_margin(MARGIN_BOTTOM)
	say.margin_left = left
	say.margin_right = -right
	say.margin_top = top
	say.margin_bottom = -bottom
	var wide = _one_line_width(say) + left + right + ONE_LINE_SLACK
	var room = _room_for_row()
	if room > 0.0 and wide > room:
		wide = room
	if rect_min_size.x != wide:
		rect_min_size.x = wide
	var tall = say.get_minimum_size().y + top + bottom
	if rect_min_size.y != tall:
		rect_min_size.y = tall


#FUNCTION: How wide the words are on one line
#Params: the Label the words are drawn on
#Returns: the width those words take, unwrapped, in the font they are drawn in
#Notes: Asked of the font rather than of the Label: a Label that wraps reports the
#	width of its longest word, which is the narrowest it can be drawn in and not
#	the width it would take on one line.
func _one_line_width(say: Label) -> float:
	var font = say.get_font("font")
	if font == null:
		return 0.0
	return font.get_string_size(say.text).x


#FUNCTION: The room this row is given
#Returns: how wide this row may be drawn, or 0 before there is a pane
#Notes: The room belongs to the pane the options are drawn in, not to the
#	container the row happens to be in: 3.5 sizes a scrolling pane's child to that
#	child's own minimum width, so a row asking its own container how much room it
#	has would be told its own width back and would never wrap anything. What the
#	pane spends of its width is taken back out of the room - the vertical bar and
#	the margins of whatever container holds the row off the pane's edge - so a row
#	is as wide as what is left of the pane, and not a box edge wider.
#	The bar's width is kept back whether or not it is up: the options of a room
#	usually bring it up, and a row measured while it was down would be drawn with
#	its box edge under the bar once it comes - the row is measured on a resize,
#	and the bar coming up resizes nothing.
func _room_for_row() -> float:
	var pane = _options_pane()
	if pane == null:
		return 0.0
	var room = pane.rect_size.x
	var bar = pane.get_v_scrollbar()
	if bar != null:
		room -= bar.get_combined_minimum_size().x
	var holder = get_parent()
	while holder != null and holder != pane:
		if holder is MarginContainer:
			room -= (holder as MarginContainer).get_constant("margin_left") \
					+ (holder as MarginContainer).get_constant("margin_right")
		holder = holder.get_parent()
	return room


#FUNCTION: The pane the options are drawn in
#Returns: the ScrollContainer this row sits inside, or null where there is none
func _options_pane() -> ScrollContainer:
	var holder = get_parent()
	while holder != null and not (holder is ScrollContainer):
		holder = holder.get_parent()
	return holder as ScrollContainer


#FUNCTION: Give the words the colour the button would have drawn them in
#Params: None
#Returns: Nothing; the Label's colour is set
#Notes: Nothing in the game sets an option's colour: what it says is the words,
#	and everything about how it looks is the theme's. The Label is not the button,
#	though, and a Label has one colour, so the button's own reading of the state it
#	is drawn in (get_draw_mode) is passed on - DRAW_DISABLED for the options a dead
#	character may not press, and what a row is drawn in while it is held or
#	pointed at. A colour the words already carry is not written again: this comes
#	from the button's drawing, and writing is a change of the Label's.
func _use_button_colour() -> void:
	var name = "font_color"
	match get_draw_mode():
		DRAW_HOVER:
			name = "font_color_hover"
		DRAW_PRESSED, DRAW_HOVER_PRESSED:
			name = "font_color_pressed"
		DRAW_DISABLED:
			name = "font_color_disabled"
	var colour = get_color(name)
	if colour == words_colour:
		return
	words_colour = colour
	_words_label().add_color_override("font_color", colour)


#Every text size the player can choose, and every theme, arrives as the theme
#	under the row being swapped, so the font the words are drawn in, the edge they
#	sit inside and the room they take are all read again here. The colour is read
#	where the button's own drawing is, which a swapped theme asks for as well.
func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		_use_button_font()
		_fit_words()
	elif what == NOTIFICATION_DRAW:
		_use_button_colour()
