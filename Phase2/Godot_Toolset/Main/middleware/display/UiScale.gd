#UI SCALE:
#	How large the toolset draws its type. The app's own screen passes the
#	answer to everything in front of the author as one theme, so the menu, the
#	panels and the dialogs embedded in them all follow. Ctrl+wheel asks for
#	the next size out or in, and Ctrl+0 goes back to the size the app was
#	built at.
#	The type is drawn larger rather than stretched: the font is built at a
#	bigger pixel size, and the panels reflow around the type. Stretching what
#	was drawn small is what the app used to do when the window was resized, and
#	the type looked bad that way.
#	The size is a step from STEPS rather than any number, so the type is always
#	drawn at a size the font file draws cleanly, and it is remembered in
#	user://toolset.cfg with the app's other settings, so the next run starts at
#	the size the last one was left at.
#	The app carries no theme of its own; this built one is the app's. The
#	default font is all it needs: the engine falls back to it for every control
#	that asks for a font, embedded dialogs' own buttons and labels included. The
#	bitmaps it redraws are the ones the default theme keeps at the size the app was
#	built at however large the type grows: a spin box's up-down arrows, the arrow
#	that says a field is a picker, and the frame the arrow sits in.

extends Node

const Store = preload("res://middleware/settings/SettingsStore.gd")

# Emitted with the new scale whenever the scale changes.
signal scale_changed(scale)

# The sizes the app draws at, smallest first. The app was built around the
# default theme's 14px bitmap, and these keep the type crisp at every step.
const STEPS := [1.0, 1.25, 1.5, 2.0]
const BASE_SIZE := 14
const FONT_PATH := "res://assets/fonts/DejaVuSans.ttf"
const SETTINGS_PATH := "user://toolset.cfg"
const SETTINGS_SECTION := "display"
const SETTINGS_KEY := "scale"
# The title bar a dialog draws is the default theme's 20px at the size the app
# was built at, with the close button 18px in from the frame's corner. Both
# follow the scale with everything else.
const TITLE_HEIGHT := 20.0
const TITLE_CLOSE_OFFSET := 18.0
# An option field's arrow is placed by two constants of the default theme, both
# two pixels at the built size: the gap from the field's right edge, and the
# gap between the field's text and what it draws beside it. They follow the
# scale with the frame the arrow sits in.
const ARROW_MARGIN := 2.0
const ARROW_SEPARATION := 2.0
# The default theme's dialog frame is one bitmap: its band keeps one height
# whatever the type, which is what crowds a title drawn larger. The app's theme
# draws the frame instead - a light band over the dark the panels draw in - and
# its content margins follow the scale with the band.
const DIALOG_BODY := Color(0.24, 0.23, 0.27)
const DIALOG_EDGE := Color(0.85, 0.85, 0.85)
# The line the app outlines its windows with, and its dialogs as well. A window's
# body is the light its own band is made of, and a dialog's band sits under the
# menu bar it was opened from, which is that same light: without a line the two
# run together into one grey. Windows and dialogs both take it from
# window_edge_style(), so there is one line wherever one is drawn.
const WINDOW_EDGE := Color(0.13, 0.13, 0.15)
const DIALOG_MARGIN := 8.0
const DIALOG_BUTTON_MARGIN := 32.0
# The border a dialog that can be dragged out is grabbed by. The engine's own is
# four pixels of an otherwise invisible frame, which is a hard thing to land a
# pointer on; the app's own windows give their edges about this much, and this
# follows the type with everything else. A dialog that is not resizable is not
# listening for it at all, so nothing else about a dialog changes.
const RESIZE_BORDER := 8.0

# Where the remembered scale is kept. A test points this at a file of its own,
# so a run never reads or rewrites the author's.
var settings_path = SETTINGS_PATH

# The current step, 1.0 until a remembered one is found.
var scale = 1.0


func _ready() -> void:
	start()


# Reads the remembered scale. An app started without one draws at the size it
# was built at.
func start() -> void:
	scale = nearest_step(load_scale(settings_path))


# The pixel size the font is built at for the current step.
func scaled_size() -> int:
	return int(round(BASE_SIZE * scale))


# The type the app draws with, built fresh so nothing that is old is stretched.
func font() -> DynamicFont:
	var data = DynamicFontData.new()
	data.font_path = FONT_PATH
	var type_face = DynamicFont.new()
	type_face.font_data = data
	type_face.size = scaled_size()
	return type_face


# The theme the app's own screen hands to everything in it.
#	The default font reaches every control that asks for a font. Dialogs draw a
#	title bar of their own, and its height, its title's font and the close
#	button's offset are theme items too - the WindowDialog type's - so they are
#	set here with the same font, or the bar would stay the built-in 20px while
#	the type grew around it. The border a dialog is resized by is one of those
#	items as well, and the engine's own four pixels of it are too few to hit.
func make_theme() -> Theme:
	var built = Theme.new()
	var face = font()
	var title = int(round(TITLE_HEIGHT * scale))
	built.set_default_font(face)
	built.set_font("title_font", "WindowDialog", face)
	built.set_constant("title_height", "WindowDialog", title)
	built.set_constant("scaleborder_size", "WindowDialog", int(round(RESIZE_BORDER * scale)))
	var close_offset = round(TITLE_CLOSE_OFFSET * scale)
	built.set_constant("close_h_ofs", "WindowDialog", close_offset)
	built.set_constant("close_v_ofs", "WindowDialog", close_offset)
	built.set_constant("margin", "Dialogs", int(round(DIALOG_MARGIN * scale)))
	built.set_constant("button_margin", "Dialogs", int(round(DIALOG_BUTTON_MARGIN * scale)))
	built.set_stylebox("panel", "WindowDialog", make_dialog_frame(title))
	# The default theme's icons are bitmaps drawn for the 14px type the app was
	# built around and do not follow a type drawn larger: a spin box's up-down
	# arrows, and the arrow that says a field is a picker, stay a speck beside a
	# field that has grown around them. The two the app's forms use are redrawn at
	# the step, so they stay part of the line they sit in. The bitmap is asked of a
	# control of the kind that draws it: the theme built here is empty of icons, and
	# asking it would hand back the engine's placeholder - a blank square - instead.
	var spin = SpinBox.new()
	built.set_icon("updown", "SpinBox", scaled_icon(spin.get_icon("updown")))
	spin.free()
	var field = OptionButton.new()
	built.set_icon("arrow", "OptionButton", scaled_icon(field.get_icon("arrow")))
	# An option field's own frame is a bitmap as well, and its right-hand end is
	# the dark well the arrow sits in: drawn at the built size, it stays a narrow
	# strip while the arrow grows, so the arrow spills out over the text beside it.
	# The frame is redrawn at the step - its bitmap, its margins and the two
	# constants that place the arrow - so the well is the size the arrow needs.
	for name in ["normal", "hover", "pressed", "disabled", "focus"]:
		built.set_stylebox(name, "OptionButton", scaled_field_box(field.get_stylebox(name)))
	built.set_constant("arrow_margin", "OptionButton", int(round(ARROW_MARGIN * scale)))
	built.set_constant("hseparation", "OptionButton", int(round(ARROW_SEPARATION * scale)))
	field.free()
	return built


#FUNCTION: An option field's frame, drawn at the current step
#Params: the stylebox as a live option field hands it out
#Returns: the stylebox with its bitmap and margins redrawn at the scale
#Notes: The step the app was built at is the engine's own frame, handed back as it
#	is. A stylebox that is not a bitmap is left alone: none of the engine's are.
#	The copy is made before anything is changed, since what a control hands out is
#	the frame every option field draws from.
func scaled_field_box(base: StyleBox) -> StyleBox:
	if scale == 1.0 or not (base is StyleBoxTexture):
		return base
	var box = base.duplicate()
	var region = base.region_rect
	box.texture = scaled_icon(base.texture)
	box.region_rect = Rect2(region.position * scale, region.size * scale)
	# A bitmap frame keeps two sets of margins, and both have to follow: the
	# nine-patch's, which say where the bitmap is cut so the well is drawn whole
	# rather than stretched, and the content's, which place the field's text and
	# arrow. The content margins the theme sets are redrawn with the rest; one it
	# leaves unset (-1) is left so, and goes on following the nine-patch's.
	for side in [MARGIN_LEFT, MARGIN_TOP, MARGIN_RIGHT, MARGIN_BOTTOM]:
		box.set_margin_size(side, int(round(base.get_margin_size(side) * scale)))
		box.set_expand_margin_size(side, int(round(base.get_expand_margin_size(side) * scale)))
		if base.get_default_margin(side) >= 0.0:
			box.set_default_margin(side, int(round(base.get_default_margin(side) * scale)))
	return box


#FUNCTION: An icon of the default theme, drawn at the current step
#Params: the icon as the control that draws it hands it out
#Returns: the icon redrawn at the scale, or null when there was no icon
#Notes: The image is copied before it is resized: what a control hands out is the
#	one image every control draws from, and scaling it in place would scale the
#	default theme itself.
func scaled_icon(base: Texture) -> Texture:
	if base == null:
		return null
	var image = base.get_data().duplicate()
	image.resize(max(1, int(round(base.get_width() * scale))),
		max(1, int(round(base.get_height() * scale))), Image.INTERPOLATE_BILINEAR)
	var drawn = ImageTexture.new()
	drawn.create_from_image(image)
	return drawn


# The frame a dialog draws around itself: a light band above the dialog's rect,
# as tall as the title asks, over the dark the app's panels draw in, with the
# one-pixel edge the default frame has around the body. The band is drawn above
# the rect because that is where the engine draws the title - the default
# frame's own band is there the same way, drawn with its expand margin. The
# dialog's own content is placed from the "Dialogs" margin, which is that same
# padding and nothing more: the band is above the dialog's rect rather than
# inside it, so content at the top of the rect is already below the band, and
# adding the band's height to the margin would only stand the content off the
# frame by a hand's width of empty body.
func make_dialog_frame(title: int) -> StyleBoxFlat:
	var frame = StyleBoxFlat.new()
	frame.bg_color = DIALOG_BODY
	frame.border_color = DIALOG_EDGE
	frame.border_width_top = title
	frame.border_width_left = 1
	frame.border_width_right = 1
	frame.border_width_bottom = 1
	frame.expand_margin_top = float(title)
	frame.content_margin_top = DIALOG_MARGIN
	frame.content_margin_left = DIALOG_MARGIN
	frame.content_margin_right = DIALOG_MARGIN
	frame.content_margin_bottom = DIALOG_MARGIN
	return frame


#FUNCTION: The line a window or a dialog is outlined with
#Params: nothing
#Returns: a stylebox that draws the line and nothing else - one pixel on every
#	side, in the colour the app's windows have always been outlined in
#Notes: A stylebox for the caller alone rather than one shared around: a dialog's
#	line is drawn at the offsets DialogLayout.fit_edge writes into the stylebox it
#	is given, so two dialogs sharing one would drag each other's offsets about.
#	The line is one pixel whatever the type is drawn at, so nothing here follows
#	the scale.
static func window_edge_style() -> StyleBoxFlat:
	var line = StyleBoxFlat.new()
	line.draw_center = false
	line.border_width_left = 1
	line.border_width_top = 1
	line.border_width_right = 1
	line.border_width_bottom = 1
	line.border_color = WINDOW_EDGE
	return line


#FUNCTION: The keys
#Params: an input event
#Returns: nothing
#Notes: Ctrl+wheel asks for the next size, and Ctrl+0 for the size the app was
#	built at. Both are taken here rather than in _unhandled_input: a scroll
#	container or a text box handles the wheel before unhandled input sees it,
#	so zooming with the pointer over one would never be heard. _input runs
#	before the interface handles anything, and a wheel the zoom did take is
#	marked handled, so the thing under the pointer does not scroll as well.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		_zoom_with_wheel(event)
	elif event is InputEventKey:
		_reset_with_key(event)


func _zoom_with_wheel(event: InputEventMouseButton) -> void:
	if not event.pressed or not event.control:
		return
	if event.button_index == BUTTON_WHEEL_UP:
		get_tree().set_input_as_handled()
		step_up()
	elif event.button_index == BUTTON_WHEEL_DOWN:
		get_tree().set_input_as_handled()
		step_down()


func _reset_with_key(event: InputEventKey) -> void:
	if not event.pressed or event.echo or not event.control or event.scancode != KEY_0:
		return
	get_tree().set_input_as_handled()
	set_scale(1.0)


#FUNCTION: The scale
#Params: any number, or a direction to step
#Returns: nothing
#Notes: A scale that is not a step of the app's own is taken as the nearest
#	one, and a scale that is already the current one changes nothing - so a
#	key held down does not save the file or put the theme on again once per
#	event. A scale that does change is remembered at once.
func set_scale(value: float) -> void:
	var stepped = nearest_step(value)
	if stepped == scale:
		return
	scale = stepped
	save_scale(settings_path, scale)
	emit_signal("scale_changed", scale)


func step_up() -> void:
	set_scale(step_at(1))


func step_down() -> void:
	set_scale(step_at(-1))


# The step one further along the list, staying at the end it runs into.
func step_at(direction: int) -> float:
	var index = STEPS.find(scale)
	if index < 0:
		index = STEPS.find(nearest_step(scale))
	return STEPS[clamp(index + direction, 0, STEPS.size() - 1)]


# The step nearest a value, so a file written by hand still lands on a size
# the font was chosen to draw cleanly.
static func nearest_step(value: float) -> float:
	var nearest = STEPS[0]
	for step in STEPS:
		if abs(value - step) < abs(value - nearest):
			nearest = step
	return nearest


#FUNCTION: The remembered scale
#Params: where the app keeps it, and the scale to remember
#Returns: the remembered scale, or 1.0 when there is none
#Notes: Kept in the app's settings file, which the one store owns and which
#	holds the other sections the app keeps too, so saving the scale never
#	drops the current module.
static func load_scale(path: String) -> float:
	return float(Store.load_value(path, SETTINGS_SECTION, SETTINGS_KEY, 1.0))


static func save_scale(path: String, value: float) -> void:
	Store.save_value(path, SETTINGS_SECTION, SETTINGS_KEY, value)