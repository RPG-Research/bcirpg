#FILEDIALOG_CONTROLS:
#	The file picker, for a player who has two keys (Documentation/TwoKeyInterface.md).
#	The tree of files walks on Tab rather than the focus leaving it, and it opens
#	on its first row however it was left.

extends FileDialog

var directory
var filetree_node

var input_pressed

#Whether the focus is arriving on a Tab, which is one of the two ways the tree is
#	entered - the other is the dialog opening - and whether the tree is waiting to
#	be put back on its first row.
var arrived_by_tab = false
var start_at_the_top_pending = false

func _ready():
	input_pressed =  InputEventAction.new()
	filetree_node = get_filetree_node()
	filetree_node.focus_mode = Control.FOCUS_ALL
	directory = Directory.new()
	filetree_node.connect("focus_entered", self, "_on_filetree_focus_entered")
	#A dialog that is opened again opens on the row the last visit ended on, which
	#	is what _start_at_the_top() is for.
	connect("visibility_changed", self, "_on_visibility_changed")

func _input(event):
	arrived_by_tab = (event.is_action_pressed("ui_focus_next")
		or event.is_action_pressed("ui_focus_prev"))
	if is_visible():
		if (event.is_action("ui_focus_next") || event.is_action("ui_focus_prev")):
			var in_filetree = false
			var focused_node = get_focus_owner()
			
			if filetree_node == focused_node:
				in_filetree = true
			
			#Here, we're emulating the ui_up and ui_down inputs because those already work with file dialogs.
			if in_filetree:
				if event.is_action_pressed("ui_focus_prev"):
					input_pressed.action = "ui_up"
					input_pressed.pressed = true
					Input.parse_input_event(input_pressed)
					accept_event()
				elif event.is_action_released("ui_focus_prev"):
					input_pressed.action = "ui_up"
					input_pressed.pressed = false
					Input.parse_input_event(input_pressed)
					accept_event()
				elif event.is_action_pressed("ui_focus_next"):
					input_pressed.action = "ui_down"
					input_pressed.pressed = true
					Input.parse_input_event(input_pressed)
					accept_event()
				elif event.is_action_released("ui_focus_next"):
					input_pressed.action = "ui_down"
					input_pressed.pressed = false
					Input.parse_input_event(input_pressed)
					accept_event()

#FUNCTION: Put the tree back on its first row, when it is entered
#Params: None
#Returns: Nothing; the top row is chosen, or nothing is done if there is no row
#Notes: The tree keeps the row it was left on, so a dialog opened again opened on
#	the file the last visit ended on. Tab then had no row below to walk to, and
#	every other file in the list was out of reach - where a list is entered is
#	where it starts. Only an entry does this: a click on a row takes the focus
#	with it, and the row that was clicked is the row the player asked for.
func _on_filetree_focus_entered():
	if arrived_by_tab:
		arrived_by_tab = false
		start_at_the_top_pending = true
	_start_at_the_top_if_pending()


func _on_visibility_changed():
	if is_visible():
		start_at_the_top_pending = true
		#The dialog fills its tree as it opens, so the top row is chosen once the
		#	rows are there rather than in the middle of building them.
		call_deferred("_start_at_the_top_if_pending")


func _start_at_the_top_if_pending():
	if not start_at_the_top_pending:
		return
	var first = _first_row()
	if first == null:
		return
	#Godot 3.5: selecting a row takes the tree's cursor with it and lets go of the
	#	row that was selected. The cursor is what the engine's own arrow handling
	#	steps from, and what it keeps on screen, so both follow.
	first.select(0)
	filetree_node.ensure_cursor_is_visible()
	start_at_the_top_pending = false


func _first_row():
	if filetree_node == null or filetree_node.get_root() == null:
		return null
	#Godot 3.5: TreeItem.get_children() is the first child itself, not an array of
	#	them (Godot 4 returns an array of them).
	return filetree_node.get_root().get_children()


# very hacky code
func get_filetree_node():
	for vbox_child in get_vbox().get_children():
		if vbox_child is MarginContainer:
			for margincontainer_child in vbox_child.get_children():
				if margincontainer_child is Tree:
					return margincontainer_child
