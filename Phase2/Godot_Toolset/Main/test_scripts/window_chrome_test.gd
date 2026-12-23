#PERSISTENT WINDOW TEST:
#	Checks the panel chrome: the maximize button exists, toggling fills the app
#	window, and toggling again restores where it was. It also drives the strip
#	and the borders with mouse events, because the press that starts a drag is
#	the only thing that says whether the window should have moved.
#	Run: godot3 --no-window --path Main res://test_scripts/window_chrome_test.tscn

extends Node

const PANEL = preload("res://user_interface/PersistentWindow.tscn")
const RefusingContent = preload("res://test_scripts/close_refusing_content.gd")
const MENU = preload("res://screens/main_menu.tscn")
const OPENER = preload("res://user_interface/window_opener.gd")

var failures = 0
# The pointer's place and the buttons held down, so each synthetic event carries
# the movement and the button state the engine takes from a real one.
var pointer = Vector2()
var pointer_buttons = 0


func _ready() -> void:
	print("--- persistent window test ---")
	# The chrome is checked at the app's built-in size and at a larger one; a run
	# keeps its own remembered scale, so the author's is never read or written.
	var dirs = Directory.new()
	dirs.make_dir_recursive("user://window_chrome_test")
	UiScale.settings_path = "user://window_chrome_test/toolset.cfg"
	dirs.remove(UiScale.settings_path)
	UiScale.start()
	# The chrome's own input, first, while this is the only panel in the scene:
	# the events are fed to the engine rather than set on the flags, because the
	# flags are what went wrong - every press, whatever the button, armed a grab,
	# and where the press landed was never asked, so a right press anywhere on
	# the title bar armed the same drag the left button is for.
	var drag_panel = PANEL.instance()
	drag_panel.anchor_left = 0.0
	drag_panel.anchor_top = 0.0
	drag_panel.anchor_right = 0.0
	drag_panel.anchor_bottom = 0.0
	drag_panel.margin_left = 200.0
	drag_panel.margin_top = 150.0
	drag_panel.margin_right = 600.0
	drag_panel.margin_bottom = 450.0
	add_child(drag_panel)
	yield(get_tree(), "idle_frame")
	var home = drag_panel.rect_position
	var rect = drag_panel.get_global_rect()
	var body = rect.position + rect.size / 2
	var strip_point = rect.position + Vector2(rect.size.x / 2, -12)
	var border_point = rect.position + Vector2(-10, rect.size.y / 2)
	var drag_move = drag_panel.get_node("move")
	var drag_border = drag_panel.get_node("resize left")

	# The strip and the borders overlap, and the hover flag is what tells them
	# apart, so the pointer over the title bar has to read as hovering it.
	yield(_move_to(body), "completed")
	yield(_move_to(strip_point), "completed")
	_check(drag_move.mouse_in_move_area, "the pointer over the title bar reads as hovering it")

	# What the press lands on is what arms a drag, so a press in the form arms
	# nothing, however the pointer got there.
	yield(_press_at(body), "completed")
	_check(not drag_move.is_dragging, "a press in the form does not arm the title bar")
	_check(not drag_border.is_dragging, "a press in the form does not arm the border")
	yield(_release_at(body), "completed")

	# The drag the strip is for: a left press on it moves the panel by the drag,
	# and stops when the button comes up.
	yield(_move_to(strip_point), "completed")
	yield(_press_at(strip_point), "completed")
	_check(drag_move.is_dragging, "a left press on the title bar arms the drag")
	yield(_move_to(strip_point + Vector2(12, 9)), "completed")
	_check(drag_panel.rect_position == home + Vector2(12, 9), "the strip follows the pointer while it is held")
	yield(_release_at(strip_point + Vector2(12, 9)), "completed")
	yield(_move_to(strip_point + Vector2(24, 18)), "completed")
	_check(drag_panel.rect_position == home + Vector2(12, 9), "the drag ends when the button comes up")

	# The buttons that are not the left one are not drags: right-dragging the
	# title bar used to move the window, because the right press armed the grab.
	var dragged_to = drag_panel.rect_position
	yield(_move_to(body), "completed")
	yield(_move_to(strip_point), "completed")
	yield(_press_at(strip_point, BUTTON_RIGHT), "completed")
	_check(not drag_move.is_dragging, "the right button does not arm the title bar")
	yield(_move_to(strip_point + Vector2(12, 9)), "completed")
	_check(drag_panel.rect_position == dragged_to, "and right-dragging it does not move the panel")
	yield(_release_at(strip_point + Vector2(12, 9), BUTTON_RIGHT), "completed")

	# The borders are the same rule, one strip at a time.
	rect = drag_panel.get_global_rect()
	border_point = rect.position + Vector2(-10, rect.size.y / 2)
	var border_before = drag_panel.margin_left
	yield(_move_to(border_point), "completed")
	yield(_press_at(border_point, BUTTON_RIGHT), "completed")
	_check(not drag_border.is_dragging, "the right button does not arm the border")
	yield(_move_to(border_point + Vector2(-12, 0)), "completed")
	_check(drag_panel.margin_left == border_before, "and right-dragging it does not resize the panel")
	yield(_release_at(border_point + Vector2(-12, 0), BUTTON_RIGHT), "completed")

	rect = drag_panel.get_global_rect()
	border_point = rect.position + Vector2(-10, rect.size.y / 2)
	border_before = drag_panel.margin_left
	yield(_move_to(border_point), "completed")
	yield(_press_at(border_point), "completed")
	_check(drag_border.is_dragging, "a left press on the border arms the resize")
	yield(_move_to(border_point + Vector2(-12, 0)), "completed")
	_check(abs(drag_panel.margin_left - (border_before - 12)) < 0.001, "and dragging it resizes the panel")
	yield(_release_at(border_point + Vector2(-12, 0)), "completed")

	# A double-click on the title bar maximizes the panel, and the window button's
	# arrow follows the panel rather than the button that last showed it.
	rect = drag_panel.get_global_rect()
	strip_point = rect.position + Vector2(rect.size.x / 2, -12)
	var strip_max = drag_panel.get_node("Row/maximize window")
	var strip_up_face = strip_max.icon
	yield(_move_to(strip_point), "completed")
	yield(_press_at(strip_point), "completed")
	yield(_release_at(strip_point), "completed")
	yield(_press_at(strip_point, BUTTON_LEFT, true), "completed")
	_check(drag_panel.is_maximized(), "a double-click on the strip maximizes the panel")
	_check(strip_max.icon != strip_up_face, "and the window button's arrow turns over with it")
	yield(_release_at(strip_point), "completed")
	drag_panel.queue_free()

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
	var row_top = row.anchor_top * strip_height + row.margin_top
	var row_bottom = row.anchor_bottom * strip_height + row.margin_bottom
	var row_height = row_bottom - row_top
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

	# The window is outlined: a window standing over a band of the same grey its
	# own title bar is made of is otherwise a form with no edge to it. The app's
	# dialogs are outlined with the same line, from the same place -
	# UiScale.window_edge_style, which the edge panel takes wherever one is drawn
	# (user_interface/window_edge.gd) - so a window set down over one reads as the
	# same kind of thing. The outline
	# covers the rect the body does, because that rect is the window's own
	# silhouette - the chrome is drawn outside this panel's rect - and it is the
	# same edge the title bar draws along its bottom, closed round the rest.
	var edge = panel.get_node("Edge")
	var edge_style = edge.get_stylebox("panel")
	_check(edge is Panel, "the window's edge is a stylebox panel")
	_check(edge_style.border_width_left == 1 and edge_style.border_width_right == 1
		and edge_style.border_width_top == 1 and edge_style.border_width_bottom == 1,
		"the window is outlined on all four sides")
	_check(not edge_style.draw_center, "the outline is a line rather than a panel")
	_check(edge_style.border_color == bar_style.border_color,
		"the outline is the edge the title bar draws along its bottom")
	_check(edge.margin_top == frame.margin_top and edge.margin_left == frame.margin_left
		and edge.margin_right == frame.margin_right and edge.margin_bottom == frame.margin_bottom,
		"the outline covers the window's own rect")
	_check(edge.mouse_filter == 2, "the outline does not take the pointer")
	_check(edge.get_index() > panel.get_node("Row").get_index(),
		"the outline is drawn above the window's buttons")

	# Content a hosted scene draws reaches the window's own edge, so the outline
	# has to come after it: what the opener hands back holds a scene whose own
	# edge would otherwise be the last thing drawn over the window's outline.
	var held_scene = Control.new()
	var outlined_window = OPENER.open(self, held_scene, "Outlined")
	_check(outlined_window.get_node("Edge").get_index() > held_scene.get_index(),
		"a window the opener builds draws its outline over the content")
	outlined_window.free()

	# The dialogs the content holds are outlined with it. What a window holds is a
	# screen's scene, and the window lays out the dialogs in that scene from the
	# theme as well, so a wizard whose own scene was written before there was
	# anything to fit is drawn the app's way regardless.
	var held_content = Control.new()
	var held_dialog = AcceptDialog.new()
	held_dialog.name = "HeldDialog"
	held_content.add_child(held_dialog)
	var dialog_window = OPENER.open(self, held_content, "Held")
	_check(held_dialog.has_node("Edge"), "and the dialogs the content holds are outlined with it")
	# A hosted scene can reach out past the panel - the map's cards are clipped by
	# their canvas, and a control is picked wherever its rect is - so the resize
	# borders are raised above the content, or a card off the canvas edge takes
	# the press meant for the window's right border and its arrow never comes up.
	_check(dialog_window.get_node("resize right").get_index() > held_content.get_index() \
		and dialog_window.get_node("resize bottom right").get_index() > held_content.get_index(),
		"and the resize borders are drawn above the content the window holds")
	dialog_window.free()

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

	# The top border is a slice of the bar rather than as much of it as it can
	# reach: the bar is where the panel is moved from, and a border that reached
	# the bar's own bottom took the pointer from all of it - at the corners it
	# took the bar's whole height. The bar below the slice has to drag, and the
	# top of the bar has to still resize.
	var top_grip = panel.get_node("resize top")
	var corner_grip = panel.get_node("resize top left")
	var grip_height = top_grip.margin_bottom - top_grip.margin_top
	_check(abs(grip_height - strip_height / 3.0) < 1.5, "the top border is a third of the title bar")
	_check(corner_grip.margin_bottom == top_grip.margin_bottom, "and the corners stop where it stops")
	var corner_mid = panel.get_global_rect().position + Vector2(5, -10)
	yield(_move_to(corner_mid), "completed")
	_check(panel.get_node("move").mouse_in_move_area, "the bar under a corner border reads as a drag strip")
	yield(_press_at(corner_mid), "completed")
	_check(not corner_grip.is_dragging, "so a press there does not resize the panel")
	_check(panel.get_node("move").is_dragging, "it drags the panel instead")
	yield(_release_at(corner_mid), "completed")
	var corner_top = panel.get_global_rect().position + Vector2(5, -22)
	yield(_move_to(corner_top), "completed")
	yield(_press_at(corner_top), "completed")
	_check(corner_grip.is_dragging, "while a press on the top of the bar still resizes")
	yield(_release_at(corner_top), "completed")

	# The chrome follows the theme: the app's type can be drawn larger, and the
	# bar a panel had at the default size would cut the window buttons off. A
	# panel drawing with a larger type gets a taller bar, the row stays exactly
	# one button tall, and the arrow is drawn bigger rather than staying nine
	# pixels wide in a button half again as large.
	UiScale.set_scale(1.5)
	var large = PANEL.instance()
	large.theme = UiScale.make_theme()
	add_child(large)
	yield(get_tree(), "idle_frame")
	var large_button_height = large.get_node("Row/close window").get_combined_minimum_size().y
	_check(large_button_height == 31, "a larger type makes the window buttons taller")
	var large_strip = large.get_node("move")
	var large_strip_height = large_strip.margin_bottom - large_strip.margin_top
	_check(large_strip_height >= large_button_height, "the title bar grows to fit them")
	var large_grip = large.get_node("resize top")
	_check(abs((large_grip.margin_bottom - large_grip.margin_top) - large_strip_height / 3.0) < 1.5,
		"and the top border is a third of the taller bar too")
	var large_row = large.get_node("Row")
	var large_row_top = large_row.anchor_top * large_strip_height + large_row.margin_top
	var large_row_bottom = large_row.anchor_bottom * large_strip_height + large_row.margin_bottom
	_check(large_row_bottom - large_row_top == large_button_height,
		"and the buttons' row is still exactly one button tall")
	_check(large.get_node("Panel").margin_top == large_strip.margin_top,
		"and the form begins where the bar begins")
	_check(large.get_node("Edge").margin_top == large_strip.margin_top,
		"and the window's outline begins where the bar begins")
	var large_arrow = large.get_node("Row/maximize window").icon
	_check(large_arrow.get_width() == 15 and large_arrow.get_height() == 8,
		"and the arrow is drawn bigger to fit the button")
	large.rect_min_size = Vector2(760, 620)
	large.toggle_maximize()
	_check(large.margin_top == 39, "a maximised panel keeps the taller bar's room above it")
	large.queue_free()
	UiScale.set_scale(1.0)

	# A theme put on a screen above a panel reaches it, and the chrome is fitted
	# again: this is what happens when the app's own screen puts on the theme for
	# a new text size while a window is open.
	var host = Control.new()
	host.theme = UiScale.make_theme()
	add_child(host)
	var live = PANEL.instance()
	host.add_child(live)
	yield(get_tree(), "idle_frame")
	var live_strip = live.get_node("move")
	var live_before = live_strip.margin_top
	UiScale.set_scale(1.5)
	host.theme = UiScale.make_theme()
	yield(get_tree(), "idle_frame")
	_check(live_strip.margin_top < live_before, "a theme put on the screen above a panel refits its chrome")
	_check(live.get_node("Row/maximize window").icon.get_width() == 15,
		"and the arrow is drawn again for the larger button")
	UiScale.set_scale(1.0)
	host.queue_free()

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
	# other wizards, and the row is where it is asked for: no button on the form.
	# The editor itself is still a fixed-size full-window scene; this checks the
	# wiring, not that it is laid out for a panel.
	var tools_items = menu.get_node("MenuBar/MenuRow/Tools").get_popup()
	_check(tools_items.get_item_text(1) == "Module Creation", "the Tools menu offers the module editor")
	_check(tools_items.get_item_id(1) == menu.ACTION_MODULE_CREATION,
		"and its item is the module editor's action")
	var windows_before = menu.get_child_count()
	tools_items.emit_signal("id_pressed", menu.ACTION_MODULE_CREATION)
	_check(menu.get_child_count() == windows_before + 1, "pressing the item opens a window")
	var opened = menu.get_child(menu.get_child_count() - 1)
	_check(opened.has_method("window_title") and opened.window_title() == "Module Editor",
		"the window carries the title the menu gives it")
	_check(opened.get_node_or_null("module_creation_wizard") != null,
		"the window holds the scene the item opens, past the panel's own chrome")
	opened.queue_free()
	var quit_panel = PANEL.instance()
	menu.add_child(quit_panel)
	var quit_content = RefusingContent.new()
	quit_panel.add_child(quit_content)
	menu.quit_if_clear()
	_check(menu.is_inside_tree() and quit_panel.is_inside_tree(), "a window holding work keeps the app open")

	# A press brings the window it lands on to the front, wherever on it the
	# press lands: the windows are the host's children and draw in that order,
	# and a window behind another heard nothing of the press that was meant for
	# it. The window to the left opens first, so the one to the right draws over
	# it and stays over it until the left window's own room is pressed.
	var left_panel = OPENER.open(menu, Control.new(), "Left")
	left_panel.anchor_left = 0.0
	left_panel.anchor_top = 0.0
	left_panel.anchor_right = 0.5
	left_panel.anchor_bottom = 1.0
	left_panel.margin_left = 20.0
	left_panel.margin_top = 80.0
	left_panel.margin_right = -20.0
	left_panel.margin_bottom = -80.0
	var right_panel = OPENER.open(menu, Control.new(), "Right")
	right_panel.anchor_left = 0.5
	right_panel.anchor_top = 0.0
	right_panel.anchor_right = 1.0
	right_panel.anchor_bottom = 1.0
	right_panel.margin_left = 20.0
	right_panel.margin_top = 80.0
	right_panel.margin_right = -20.0
	right_panel.margin_bottom = -80.0
	yield(get_tree(), "idle_frame")
	_check(left_panel.get_index() < right_panel.get_index(), "the window opened later draws in front")
	var left_rect = left_panel.get_global_rect()
	var left_body = left_rect.position + left_rect.size / 2
	var right_rect = right_panel.get_global_rect()
	var right_body = right_rect.position + right_rect.size / 2
	yield(_move_to(left_body), "completed")
	yield(_press_at(left_body), "completed")
	_check(left_panel.get_index() > right_panel.get_index(),
		"a press on a window brings it in front of the ones over it")
	yield(_release_at(left_body), "completed")
	yield(_move_to(left_body), "completed")
	yield(_press_at(left_body), "completed")
	_check(left_panel.get_index() > right_panel.get_index(), "and a press already on the front window leaves it there")
	yield(_release_at(left_body), "completed")

	# The chrome is the window too: the title bar above the rect is where a
	# window is usually taken hold of, and a press there brings it forward.
	var left_bar = left_rect.position + Vector2(left_rect.size.x / 2, -5)
	yield(_move_to(right_body), "completed")
	yield(_press_at(right_body), "completed")
	yield(_release_at(right_body), "completed")
	_check(right_panel.get_index() > left_panel.get_index(), "a press on the other window puts it back in front")
	yield(_move_to(left_bar), "completed")
	yield(_press_at(left_bar), "completed")
	_check(left_panel.get_index() > right_panel.get_index(), "a press on a window's title bar brings it forward")
	yield(_release_at(left_bar), "completed")

	# A dialog keeps the front: the question the author is answering is drawn
	# over the windows, and a press beside it must not put a window over it.
	yield(_move_to(right_body), "completed")
	yield(_press_at(right_body), "completed")
	yield(_release_at(right_body), "completed")
	var asking = AcceptDialog.new()
	menu.add_child(asking)
	asking.show()
	var front_before = right_panel.get_index()
	yield(_move_to(left_body), "completed")
	yield(_press_at(left_body), "completed")
	_check(right_panel.get_index() == front_before and left_panel.get_index() < right_panel.get_index(),
		"a press while a dialog is up leaves the windows as they were")
	yield(_release_at(left_body), "completed")
	asking.hide()
	asking.queue_free()
	# With the dialog gone the same press reaches the window again.
	yield(_move_to(left_body), "completed")
	yield(_press_at(left_body), "completed")
	_check(left_panel.get_index() > right_panel.get_index(), "and the press reaches the window again once it is gone")
	yield(_release_at(left_body), "completed")

	# A window is maximised by its title bar, and maximising is a command on that
	# window: it fills the room below the app's header and comes to the front of
	# the windows in it. The menu row is the header - where the window was opened
	# from - so a maximised window starts under it and never draws over the menus.
	yield(_move_to(right_body), "completed")
	yield(_press_at(right_body), "completed")
	yield(_release_at(right_body), "completed")
	_check(right_panel.get_index() > left_panel.get_index(), "the other window is in front to begin with")
	yield(_move_to(left_bar), "completed")
	yield(_press_at(left_bar), "completed")
	yield(_release_at(left_bar), "completed")
	yield(_press_at(left_bar, BUTTON_LEFT, true), "completed")
	_check(left_panel.is_maximized(), "a double-click on the title bar maximises the window")
	yield(_release_at(left_bar), "completed")
	var menu_bottom = menu.get_node("MenuBar").get_global_rect().end.y
	_check(left_panel.get_node("move").get_global_rect().position.y >= menu_bottom,
		"and the maximised window starts below the menu row")
	_check(left_panel.margin_left >= 10.0 and left_panel.margin_bottom <= -10.0,
		"while the chrome's bezel is kept on the other sides")

	# The toggle brings the panel forward by itself rather than relying on a press
	# having raised it already: the window button and a screen's own call reach the
	# same toggle, and the window the author just filled the app with is the one
	# they are working in.
	left_panel.toggle_maximize()
	_check(not left_panel.is_maximized(), "the maximised window toggles back to its place")
	yield(_move_to(right_body), "completed")
	yield(_press_at(right_body), "completed")
	yield(_release_at(right_body), "completed")
	_check(right_panel.get_index() > left_panel.get_index(), "with the other window in front")
	left_panel.toggle_maximize()
	_check(left_panel.is_maximized() and left_panel.get_index() > right_panel.get_index(),
		"and maximising it brings it to the front")
	left_panel.toggle_maximize()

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


# The engine takes the movement and the button state from the event itself, so a
# synthetic one has to carry them; one frame between events lets the hover and
# the input pass reach where they are going.
func _move_to(point: Vector2) -> void:
	var event = InputEventMouseMotion.new()
	event.position = point
	event.relative = point - pointer
	pointer = point
	event.button_mask = pointer_buttons
	Input.parse_input_event(event)
	yield(get_tree(), "idle_frame")


func _press_at(point: Vector2, button := BUTTON_LEFT, doubleclick := false) -> void:
	pointer = point
	pointer_buttons |= button
	var event = InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	event.doubleclick = doubleclick
	event.position = point
	event.button_mask = pointer_buttons
	Input.parse_input_event(event)
	yield(get_tree(), "idle_frame")


func _release_at(point: Vector2, button := BUTTON_LEFT) -> void:
	pointer = point
	pointer_buttons &= ~button
	var event = InputEventMouseButton.new()
	event.button_index = button
	event.pressed = false
	event.position = point
	event.button_mask = pointer_buttons
	Input.parse_input_event(event)
	yield(get_tree(), "idle_frame")