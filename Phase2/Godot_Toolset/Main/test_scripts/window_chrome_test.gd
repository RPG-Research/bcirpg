#PERSISTENT WINDOW TEST:
#	Checks the panel chrome: the maximize button exists, toggling fills the app
#	window, and toggling again restores where it was.
#	Run: godot3 --no-window --path Main res://test_scripts/window_chrome_test.tscn

extends Node

const PANEL = preload("res://user_interface/PersistentWindow.tscn")

var failures = 0


func _ready() -> void:
	print("--- persistent window test ---")
	var panel = PANEL.instance()
	add_child(panel)

	_check(panel.has_node("maximize window"), "panel has a maximize button")
	_check(panel.has_node("close window"), "panel still has its close button")
	_check(panel.has_method("toggle_maximize"), "panel owns the maximize state")
	_check(not panel.is_maximized(), "panel starts unmaximized")
	_check(panel.has_node("move/Title"), "panel has a title label on the strip")
	panel.set_window_title("Items")
	_check(panel.window_title() == "Items", "panel shows the title it is given")
	_check(panel.get_node("move/Title").mouse_filter == 2, "the title does not block dragging")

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