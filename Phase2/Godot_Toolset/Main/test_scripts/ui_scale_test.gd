#UI SCALE TEST:
#	Checks how large the app draws its type: the font is built from the font
#	file the app carries, at a size that follows the scale; the scale moves in
#	steps, stays at the ends, and takes any number to its nearest step; Ctrl
#	and the wheel walk it and Ctrl+0 goes back to the start; and it is
#	remembered in the app's own settings file beside the current module, with
#	neither section dropping the other.
#	Run: godot3 --no-window --path Main res://test_scripts/ui_scale_test.tscn

extends Node

var failures = 0
var home = ""
var settings = ""
var changes = []


func _ready() -> void:
	print("--- ui scale test ---")
	var dirs = Directory.new()
	dirs.make_dir_recursive("user://ui_scale_test/ashwood")
	home = ProjectSettings.globalize_path("user://ui_scale_test").rstrip("/")
	settings = "user://ui_scale_test/toolset.cfg"
	_check(UiScale != null, "the app has a text scale")

	# A run of the tests keeps its own remembered scale, so it never reads or
	# writes the size the author's app was left at.
	UiScale.settings_path = settings
	dirs.remove(settings)
	UiScale.start()
	_check(UiScale.scale == 1.0, "an app with no remembered scale draws at the size it was built at")
	_check(UiScale.scaled_size() == 14, "which is the 14px the default theme drew")
	_check(UiScale.STEPS.has(1.25) and UiScale.STEPS.has(1.5) and UiScale.STEPS.has(2.0),
		"and the steps out are declared with it")

	# The font is a DynamicFont built from the font file the app carries, drawn
	# fresh at the current step rather than stretched.
	var face = UiScale.font()
	_check(face is DynamicFont and face.font_data != null and face.font_data.font_path == UiScale.FONT_PATH,
		"the type is built from the font file the app carries")
	_check(face.size == 14 and face.get_height() > 0, "at the current step, and the file really draws")

	# The default font is all a theme needs: the engine falls back to it for
	# every control that asks for a font, including an embedded dialog's.
	var built = UiScale.make_theme()
	_check(built.default_font != null and built.default_font == built.get_default_font(),
		"the app's theme sets its default font - the only item it needs")
	var drawn = Label.new()
	drawn.theme = built
	_check(drawn.get_font("font") == built.default_font, "and a control in it draws with that font")
	# A default theme's icons keep the size they were drawn at however large the
	# type grows; a spin box's up-down arrows and a picker's arrow are redrawn at
	# the step instead, so they stay part of the field they sit in. The bitmap is
	# asked of a control, which is the only thing that has it: an empty theme hands
	# back a blank placeholder, which is the bug this holds shut.
	var built_spin = SpinBox.new()
	var default_arrows = built_spin.get_icon("updown")
	built_spin.free()
	var arrows = built.get_icon("updown", "SpinBox")
	_check(arrows != null and arrows.get_size() == default_arrows.get_size()
		and arrows.get_data().get_data() == default_arrows.get_data().get_data(),
		"a spin box's up-down arrows are the default theme's own bitmap at the built-in size")
	var built_picker = OptionButton.new()
	var default_arrow = built_picker.get_icon("arrow")
	built_picker.free()
	var picker_arrow = built.get_icon("arrow", "OptionButton")
	_check(picker_arrow != null and picker_arrow.get_size() == default_arrow.get_size()
		and picker_arrow.get_data().get_data() == default_arrow.get_data().get_data(),
		"and so is the arrow a picker draws")
	# The arrow sits in a frame of its own - a bitmap whose right-hand end is the
	# well the arrow is drawn in - and two constants place it against that well.
	# At the built size the theme hands back the default's own frame and gaps.
	var built_frame = built.get_stylebox("normal", "OptionButton")
	_check(built_frame is StyleBoxTexture and built_frame.get_margin(MARGIN_LEFT) == 6
		and built_frame.get_margin(MARGIN_RIGHT) == 9
		and built_frame.get_expand_margin_size(MARGIN_LEFT) == 2,
		"an option field's frame is the default theme's own at the built-in size")
	_check(built.get_constant("arrow_margin", "OptionButton") == 2
		and built.get_constant("hseparation", "OptionButton") == 2,
		"with the arrow placed against the well as the default theme places it")

	# Dialogs draw a title bar of their own, and its height, its title's font and
	# the close button's offset are theme items too, so they follow the type.
	_check(built.get_font("title_font", "WindowDialog") == built.default_font,
		"a dialog's title draws with the app's font")
	_check(built.get_constant("title_height", "WindowDialog") == 20,
		"its title bar is the built-in height at the built-in size")
	_check(built.get_constant("close_v_ofs", "WindowDialog") == 18,
		"and its close button sits where the default theme puts it")
	# The default frame is one bitmap whose band keeps one height; the app's theme
	# draws the frame instead, so the band can be as tall as the title asks.
	var frame = built.get_stylebox("panel", "WindowDialog")
	_check(frame is StyleBoxFlat and frame.border_width_top == 20 and frame.expand_margin_top == 20,
		"and the app draws the frame, with the title's band as tall as the title, above the dialog")
	_check(built.get_constant("margin", "Dialogs") == 8,
		"and the dialog's content keeps the frame's padding, the band being above its rect")
	_check(built.get_constant("scaleborder_size", "WindowDialog") == 8,
		"and the border a dialog is dragged out by is one worth aiming at, not the engine's four")
	# One line, drawn by windows and dialogs alike: the stylebox that draws it is
	# the app's, so a window and a dialog are outlined with the same pixel.
	var line = UiScale.window_edge_style()
	_check(not line.draw_center and line.border_width_left == 1 and line.border_width_top == 1
		and line.border_width_right == 1 and line.border_width_bottom == 1
		and line.border_color == UiScale.WINDOW_EDGE,
		"and the line a window or a dialog is outlined with is one pixel of the app's edge colour")

	# The scale moves in the declared steps and stays at the ends.
	UiScale.step_up()
	_check(UiScale.scale == 1.25, "a step out is the next step")
	UiScale.step_up()
	_check(UiScale.scale == 1.5, "and the one after")
	UiScale.step_up()
	_check(UiScale.scale == 2.0 and UiScale.scaled_size() == 28, "to the largest, drawn at the size it names")
	var large_title = UiScale.make_theme()
	_check(large_title.get_constant("title_height", "WindowDialog") == 40 and
		large_title.get_constant("close_v_ofs", "WindowDialog") == 36,
		"and a dialog's title bar and close button grow with more than the title's type")
	_check(large_title.get_stylebox("panel", "WindowDialog").border_width_top == 40 and
		large_title.get_stylebox("panel", "WindowDialog").expand_margin_top == 40,
		"and the band the frame draws is as tall as the title the type asks for")
	_check(large_title.get_constant("margin", "Dialogs") == 16,
		"and the content's padding follows the scale and is no wider for the band")
	var big_arrows = large_title.get_icon("updown", "SpinBox")
	_check(big_arrows.get_width() == 32 and big_arrows.get_height() == 32,
		"and the up-down arrows of a spin box are drawn as large as the doubled type")
	var spin = SpinBox.new()
	spin.theme = large_title
	_check(spin.get_icon("updown").get_height() == 32,
		"which is the arrows a spin box drawn with the theme takes")
	spin.free()
	var big_picker_arrow = large_title.get_icon("arrow", "OptionButton")
	_check(big_picker_arrow.get_width() == 24 and big_picker_arrow.get_height() == 24,
		"and a picker's arrow is drawn as large as the field that grew around it")
	var picker = OptionButton.new()
	picker.theme = large_title
	_check(picker.get_icon("arrow").get_height() == 24,
		"which is the arrow an option field drawn with the theme takes")
	# Drawn at the built size, the frame stays a narrow strip while the arrow grows
	# and the arrow spills out over the text: the frame is redrawn at the step - its
	# bitmap, the cuts that keep the well whole, the margins that place the text and
	# the arrow, and the gaps between them - so the well is the size the arrow needs.
	var big_frame = picker.get_stylebox("normal")
	_check(big_frame is StyleBoxTexture and big_frame.get_margin(MARGIN_LEFT) == 12
		and big_frame.get_margin(MARGIN_RIGHT) == 18
		and big_frame.get_margin_size(MARGIN_RIGHT) == 42
		and big_frame.get_expand_margin_size(MARGIN_LEFT) == 4
		and big_frame.texture.get_width() == 64 and big_frame.texture.get_height() == 32,
		"and the frame the arrow sits in is redrawn at the same step, well and all")
	_check(picker.get_constant("arrow_margin") == 4 and picker.get_constant("hseparation") == 4,
		"with the gaps that place the arrow against the well doubled with it")
	picker.free()
	UiScale.step_up()
	_check(UiScale.scale == 2.0, "and stays there")
	UiScale.step_down()
	_check(UiScale.scale == 1.5, "a step in goes back down the steps")
	UiScale.step_down()
	UiScale.step_down()
	UiScale.step_down()
	_check(UiScale.scale == 1.0, "and stays at the smallest")
	_check(UiScale.nearest_step(1.37) == 1.25 and UiScale.nearest_step(1.9) == 2.0 and
		UiScale.nearest_step(0.5) == 1.0 and UiScale.nearest_step(3.0) == 2.0,
		"a scale that is not a step is taken as the nearest")

	# A scale that does change says so once; one that does not changes nothing.
	changes.clear()
	UiScale.connect("scale_changed", self, "_on_scale_changed")
	UiScale.set_scale(1.5)
	UiScale.set_scale(1.5)
	_check(changes == [1.5], "a change is announced once, and a repeat of the same scale is not a change")

	# The scale is remembered in the app's own file, and the next run starts at
	# it. The remembered scale is a step, even one written by hand.
	_check(UiScale.load_scale(settings) == 1.5, "the scale is remembered where the app keeps its settings")
	UiScale.start()
	_check(UiScale.scale == 1.5, "and the next run starts at it")
	var config = ConfigFile.new()
	config.load(settings)
	_check(float(config.get_value("display", "scale", 0.0)) == 1.5, "kept as the display section's scale")

	# The current module is remembered in the same file, so saving either must
	# keep the other: a fresh ConfigFile would drop whatever the other section
	# says.
	var ashwood = home + "/ashwood.json"
	CurrentModule.save_remembered(settings, ashwood)
	_check(UiScale.load_scale(settings) == 1.5, "saving the module keeps the scale")
	UiScale.save_scale(settings, 2.0)
	_check(CurrentModule.remembered_module(settings) == ashwood,
		"and saving the scale keeps the module")
	_check(UiScale.load_scale(settings) == 2.0, "while the scale is the one that was saved")

	# The theme follows the scale: one built after a change is drawn at the new
	# size, which is what the app's own screen puts on when it hears of it.
	_check(UiScale.make_theme().default_font.size == UiScale.scaled_size(),
		"the theme built for a step draws the type at that step's size")

	var broken = ConfigFile.new()
	broken.set_value("display", "scale", 1.37)
	broken.save(settings)
	UiScale.start()
	_check(UiScale.scale == 1.25, "a scale written by hand is taken as its nearest step")

	# The keys go through the engine, which is what pins that the scale hears
	# them at all: they have to before a scroll container takes the wheel, so
	# the check is that rolling the wheel reached the scale.
	UiScale.set_scale(1.0)
	var wheel = InputEventMouseButton.new()
	wheel.button_index = BUTTON_WHEEL_UP
	wheel.pressed = true
	Input.parse_input_event(wheel)
	yield(get_tree(), "idle_frame")
	_check(UiScale.scale == 1.0, "a wheel rolled without Ctrl is not a zoom")

	wheel = InputEventMouseButton.new()
	wheel.button_index = BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.control = true
	Input.parse_input_event(wheel)
	yield(get_tree(), "idle_frame")
	_check(UiScale.scale == 1.25, "Ctrl and the wheel out is the next size")
	_check(UiScale.load_scale(settings) == 1.25, "and the size is remembered at once")

	wheel = InputEventMouseButton.new()
	wheel.button_index = BUTTON_WHEEL_DOWN
	wheel.pressed = true
	wheel.control = true
	Input.parse_input_event(wheel)
	yield(get_tree(), "idle_frame")
	_check(UiScale.scale == 1.0, "Ctrl and the wheel in is the one before")

	UiScale.set_scale(1.5)
	var zero = InputEventKey.new()
	zero.scancode = KEY_0
	zero.pressed = true
	zero.control = true
	Input.parse_input_event(zero)
	yield(get_tree(), "idle_frame")
	_check(UiScale.scale == 1.0, "Ctrl+0 goes back to the size the app was built at")
	_check(UiScale.load_scale(settings) == 1.0, "and is remembered there")

	# A scroll container under the pointer does not scroll when the wheel was a
	# zoom: the scale takes the wheel before the interface does. The same wheel
	# without Ctrl scrolls it, which shows the container could hear the wheel,
	# so the first check pins the zoom taking it rather than the container
	# being deaf to the pointer.
	var scroll = ScrollContainer.new()
	scroll.rect_position = Vector2(10, 10)
	scroll.rect_size = Vector2(200, 100)
	var tall = Control.new()
	tall.rect_min_size = Vector2(200, 1000)
	scroll.add_child(tall)
	add_child(scroll)
	yield(get_tree(), "idle_frame")

	var over = Vector2(50, 50)
	wheel = InputEventMouseButton.new()
	wheel.button_index = BUTTON_WHEEL_DOWN
	wheel.pressed = true
	wheel.control = true
	wheel.position = over
	Input.parse_input_event(wheel)
	yield(get_tree(), "idle_frame")
	_check(scroll.scroll_vertical == 0, "the wheel a zoom takes does not scroll what is under the pointer")

	wheel = InputEventMouseButton.new()
	wheel.button_index = BUTTON_WHEEL_DOWN
	wheel.pressed = true
	wheel.position = over
	Input.parse_input_event(wheel)
	yield(get_tree(), "idle_frame")
	_check(scroll.scroll_vertical > 0, "while a wheel without Ctrl scrolls it")
	scroll.queue_free()

	print("--- %d failure(s) ---" % failures)
	get_tree().quit(1 if failures > 0 else 0)


func _on_scale_changed(scale: float) -> void:
	changes.append(scale)


func _check(condition: bool, what: String) -> void:
	if condition:
		print("PASS  %s" % what)
	else:
		failures += 1
		print("FAIL  %s" % what)