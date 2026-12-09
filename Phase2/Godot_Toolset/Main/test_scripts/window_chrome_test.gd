#PERSISTENT WINDOW TEST:
#	Checks the panel chrome: the maximize button exists, toggling fills the app
#	window, and toggling again restores where it was.
#	Run: godot3 --no-window --path Main res://test_scripts/window_chrome_test.tscn

extends Node

const PANEL = preload("res://user_interface/PersistentWindow.tscn")
const RefusingContent = preload("res://test_scripts/close_refusing_content.gd")
const MENU = preload("res://screens/main_menu.tscn")

var failures = 0


func _ready() -> void:
	print("--- persistent window test ---")
	var panel = PANEL.instance()
	add_child(panel)

	_check(panel.has_node("Row/maximize window"), "panel has a maximize button in its title bar")
	_check(panel.has_node("Row/close window"), "panel still has its close button")
	_check(panel.has_method("toggle_maximize"), "panel owns the maximize state")
	_check(not panel.is_maximized(), "panel starts unmaximized")
	_check(panel.has_node("move/Title"), "panel has a title label on the strip")
	panel.set_window_title("Items")
	_check(panel.window_title() == "Items", "panel shows the title it is given")
	_check(panel.get_node("move/Title").mouse_filter == 2, "the title does not block dragging")

	# The strip has to be tall enough for a theme-sized window button, and both
	# buttons have to be theme-sized: scaling one is how the bar came up short.
	# They sit in a row, the way the form's status bar holds Save and Close, so
	# the spacing between them comes from the container rather than from margins
	# set by hand on each button.
	var strip = panel.get_node("move")
	var strip_height = strip.margin_bottom - strip.margin_top
	var theme_height = panel.get_node("Row/maximize window").get_combined_minimum_size().y
	_check(strip_height >= theme_height, "the strip fits a theme-sized window button")
	var row = panel.get_node("Row")
	var row_height = (row.anchor_bottom * strip_height + row.margin_bottom) - (row.anchor_top * strip_height + row.margin_top)
	_check(row_height == theme_height, "the window buttons' row is exactly one button tall")
	for button_name in ["Row/maximize window", "Row/close window"]:
		_check(panel.get_node(button_name).rect_scale == Vector2(1, 1), "%s is not scaled" % button_name)

	# The strip is a stylebox panel, outside the theme, so it carries its own
	# contrast and its own edge rather than borrowing one: dark title, light bar,
	# and a border along the side that meets the form.
	var strip_bar = strip.get_node("Bar")
	_check(strip_bar is Panel, "the title bar is a stylebox panel")
	var bar_style = strip_bar.get_stylebox("panel")
	var title = panel.get_node("move/Title").get_color("font_color")
	_check(bar_style.border_width_bottom == 1, "the title bar has an edge along its bottom")
	_check(bar_style.bg_color.get_luminance() > 0.5 and title.get_luminance() < 0.5, "the title reads dark on a light bar")

	# It has to reach the panel's edges the way the form's status bar does, or it
	# reads as a stripe floating inside the panel rather than as its title bar.
	var frame = panel.get_node("Panel")
	_check(strip.margin_top <= frame.margin_top, "the title bar reaches the panel's top edge")
	_check(strip.margin_left <= frame.margin_left and strip.margin_right >= frame.margin_right,
		"the title bar spans the panel's width")
	_check(panel.get_node("move/Title").align == Label.ALIGN_CENTER, "the title is centered on the bar")

	# The room past the window buttons is the room the container leaves between
	# them, so the two read as the same gap. The bar reaches 10px past this
	# panel's rect and the row holding the buttons reaches 6px, leaving the same
	# 4px the container puts between the buttons.
	_check(panel.get_node("Panel").margin_right - row.margin_right == row.get_constant("separation"),
		"the space past the buttons matches the space between them")

	# The button's face is an arrow, drawn by the script because the built-in font
	# carries no arrow glyphs, and it turns over with the panel's state.
	var max_button = panel.get_node("Row/maximize window")
	_check(max_button.icon != null and max_button.text == "", "the maximize button shows an arrow rather than a word")
	var up_face = max_button.icon
	max_button._on_maximize_button_up()
	_check(max_button.icon != up_face, "the arrow turns over when the panel is maximized")
	max_button._on_maximize_button_up()
	_check(not panel.is_maximized() and max_button.icon == up_face, "and turns back when it is restored")

	# The buttons have to be drawn above the resize borders. A border reaching over
	# the title bar takes the pointer with it, which is how the close button ended
	# up unable to light up or be clicked: the top right corner sat on top of it.
	_check(panel.get_node("Row").get_index() > panel.get_node("resize top right").get_index(),
		"the window buttons are drawn above the resize borders")

	# The opener sets the title before the panel joins the tree, so that order
	# has to work too.
	var early = PANEL.instance()
	early.set_window_title("Items")
	add_child(early)
	_check(early.get_node("move/Title").text == "Items", "a title set before the panel is ready still shows")

	panel.rect_min_size = Vector2(760, 620)
	var maximized = panel.toggle_maximize()
	_check(maximized, "toggle reports maximized")
	_check(panel.anchor_left == 0.0 and panel.anchor_top == 0.0, "panel anchored to the top left")
	_check(panel.anchor_right == 1.0 and panel.anchor_bottom == 1.0, "panel anchored to the bottom right")
	_check(panel.margin_top >= 16.0, "chrome above the panel stays visible")
	_check(panel.margin_right <= -10.0, "chrome right of the panel stays visible")
	_check(panel.rect_min_size == Vector2(0, 0), "minimum size is cleared so it fits the window")

	var restored = panel.toggle_maximize()
	_check(not restored, "toggle reports restored")
	_check(abs(panel.anchor_left - 0.25) < 0.001, "left anchor restored")
	_check(abs(panel.anchor_right - 0.75) < 0.001, "right anchor restored")
	_check(panel.rect_min_size == Vector2(760, 620), "minimum size restored")

	# A panel asks whatever content it holds before it goes, so content holding
	# unsaved work can refuse. Without such content the panel closes as before.
	var guarded = PANEL.instance()
	add_child(guarded)
	var content = RefusingContent.new()
	guarded.add_child(content)
	_check(not guarded.request_close(), "a panel stays when its content refuses to close")
	_check(not guarded.is_queued_for_deletion(), "the refusing panel is still here")
	content.may_close = true
	_check(guarded.request_close(), "a panel closes once its content agrees")
	_check(guarded.is_queued_for_deletion(), "the agreed panel frees itself")

	# Closing the app asks the open windows first: one that refuses keeps it open.
	var menu = MENU.instance()
	add_child(menu)
	# The menu reaches the module editor through the same panel opener as the
	# other wizards. The editor itself is still a fixed-size full-window scene;
	# this checks the wiring, not that it is laid out for a panel.
	var module_button = menu.get_node("VBoxContainer/ButtonModuleCreation")
	_check(module_button.text == "Module Creation", "the menu offers the module editor")
	_check(module_button.scene_path == "res://screens/wizards/module_creation/module_creation_wizard.tscn",
		"the module button opens the module editor")
	_check(module_button.has_method("_on_button_up"), "the module button opens in a panel")
	# And it opens through the app's one window opener: a panel in the app's scene,
	# holding the scene the button names, with the title the button gives it.
	var opener_host = get_tree().current_scene
	var windows_before = opener_host.get_child_count()
	module_button.emit_signal("button_up")
	_check(opener_host.get_child_count() == windows_before + 1, "pressing the button opens a window")
	var opened = opener_host.get_child(opener_host.get_child_count() - 1)
	_check(opened.has_method("window_title") and opened.window_title() == "Module Editor",
		"the window carries the title the menu gives it")
	_check(opened.get_node_or_null("module_creation_wizard") != null,
		"the window holds the scene the button opens, past the panel's own chrome")
	opened.queue_free()
	var quit_panel = PANEL.instance()
	menu.add_child(quit_panel)
	var quit_content = RefusingContent.new()
	quit_panel.add_child(quit_content)
	menu.quit_if_clear()
	_check(menu.is_inside_tree() and quit_panel.is_inside_tree(), "a window holding work keeps the app open")

	print("--- %d failure(s) ---" % failures)
	if failures > 0:
		OS.exit_code = 1
	get_tree().quit()


func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  " + label)
	else:
		failures += 1
		print("FAIL  " + label)