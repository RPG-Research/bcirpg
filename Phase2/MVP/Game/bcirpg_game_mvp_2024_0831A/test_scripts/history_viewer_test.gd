#HISTORY VIEWER TEST:
#	Headless test for the page the player reads back: every response the game
#	shows is recorded, the viewer shows one page at a time, and its two buttons
#	step one page and stop at the ends rather than wrapping round. A play-through
#	that has recorded nothing says so instead of indexing element 0 of nothing -
#	which is what opening History from a game the player has just started used to
#	do.
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/history_viewer_test.tscn
#	Exits non-zero on failure.

extends Node

const History_Scene = preload("res://Screens/HistoryViewer.tscn")
const HistoryResponse = preload("res://UserInterface/Response.tscn")

var failures = 0


func _ready() -> void:
	yield(get_tree(), "idle_frame")
	yield(_run(), "completed")
	get_tree().quit(failures)


func _run() -> void:
	print("--- history viewer test ---")
	var history = get_node("/root/History")

	#A play-through that has recorded nothing: the viewer says so rather than
	#reading the first entry of an empty array.
	history.clear_history()
	var empty_viewer = yield(_show(), "completed")
	var current = empty_viewer.get_node(
		"Background/MarginContainer/Rows/GameInfo/CurrentHistory")
	var page_label = empty_viewer.get_node(
		"Background/MarginContainer/Rows/Pager/Label_Page")
	var prev_button = empty_viewer.get_node(
		"Background/MarginContainer/Rows/Pager/But_PrevPage")
	var next_button = empty_viewer.get_node(
		"Background/MarginContainer/Rows/Pager/But_NextPage")
	_check(current.get_child_count() == 1 and current.get_child(0) is Label
			and str(current.get_child(0).text) == "No history yet.",
		"an empty history says there is none, instead of failing")
	_check(str(page_label.text) == "History Page: 0 of 0",
		"and the pager says there are no pages")
	_check(prev_button.disabled and next_button.disabled,
		"with neither button offering to page to one")
	#Paging it does not fail either.
	next_button.emit_signal("pressed")
	_check(current.get_child_count() == 1 and str(current.get_child(0).text) == "No history yet.",
		"and paging an empty history keeps saying so")
	yield(_end(empty_viewer), "completed")

	#Two recorded responses are two pages: the buttons step between them, and each
	#	stops at its end rather than wrapping round.
	for turn in ["A recorded turn.", "A second turn."]:
		var recorded = HistoryResponse.instance()
		recorded.text = turn
		history.historyScreensSingleton.output_history_array.append(recorded)
	var viewer = yield(_show(), "completed")
	current = viewer.get_node("Background/MarginContainer/Rows/GameInfo/CurrentHistory")
	page_label = viewer.get_node("Background/MarginContainer/Rows/Pager/Label_Page")
	prev_button = viewer.get_node("Background/MarginContainer/Rows/Pager/But_PrevPage")
	next_button = viewer.get_node("Background/MarginContainer/Rows/Pager/But_NextPage")
	_check(current.get_child_count() == 1
			and str(current.get_child(0).text) == "A recorded turn.",
		"a recorded response is shown as its page")
	_check(str(page_label.text) == "History Page: 1 of 2", "and the pager counts the pages")
	_check(prev_button.disabled and not next_button.disabled,
		"with nothing before the first page to go back to")
	next_button.emit_signal("pressed")
	_check(current.get_child_count() == 1
			and str(current.get_child(0).text) == "A second turn."
			and str(page_label.text) == "History Page: 2 of 2",
		"and Next shows the page after it")
	_check(not prev_button.disabled and next_button.disabled,
		"with nothing after the last page to go on to")
	prev_button.emit_signal("pressed")
	_check(str(page_label.text) == "History Page: 1 of 2",
		"and Prev comes back to the page before it")
	yield(_end(viewer), "completed")
	history.clear_history()
	yield(get_tree(), "idle_frame")


#FUNCTION: Show the viewer the way the game does
#Params: None
#Returns: the screen, once it is in the tree
func _show():
	var screen = History_Scene.instance()
	get_tree().root.add_child(screen)
	yield(get_tree(), "idle_frame")
	return screen


func _end(screen) -> void:
	screen.queue_free()
	yield(get_tree(), "idle_frame")


func _check(condition: bool, what: String) -> void:
	if condition:
		print("PASS  " + what)
	else:
		failures = failures + 1
		print("FAIL  " + what)
