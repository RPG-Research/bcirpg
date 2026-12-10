#UI SCALE:
#	How large the toolset draws its type. The app's own screen passes the
#	answer to everything in front of the author as one theme, so the menu, the
#	panels and the dialogs embedded in them all follow.
#	The type is drawn larger rather than stretched: the font is built at a
#	bigger pixel size, and the panels reflow around the type. Stretching what
#	was drawn small is what the app used to do when the window was resized, and
#	the type looked bad that way.
#	The size is a step from STEPS rather than any number, so the type is always
#	drawn at a size the font file draws cleanly, and it is remembered in
#	user://toolset.cfg beside the workspace, so the next run starts at the size
#	the last one was left at.
#	The app carries no theme of its own; this built one is the app's. The
#	default font is all it needs: the engine falls back to it for every control
#	that asks for a font, embedded dialogs' own buttons and labels included.

extends Node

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
func make_theme() -> Theme:
	var built = Theme.new()
	built.set_default_font(font())
	return built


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
#Notes: Kept in the same file as the workspace, so the file is read before it
#	is written back: a fresh ConfigFile would drop the workspace directory.
static func load_scale(path: String) -> float:
	var config = ConfigFile.new()
	if config.load(path) != OK:
		return 1.0
	return float(config.get_value(SETTINGS_SECTION, SETTINGS_KEY, 1.0))


static func save_scale(path: String, value: float) -> void:
	var config = ConfigFile.new()
	config.load(path)
	config.set_value(SETTINGS_SECTION, SETTINGS_KEY, value)
	config.save(path)