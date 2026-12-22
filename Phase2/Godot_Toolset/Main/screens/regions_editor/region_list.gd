#REGION LIST:
#	The regions editor's one pane: one row per region, the name and what it holds,
#	with Show JSON, Edit, Add and Remove beside the heading. The rows are the file
#	as it stands in memory, so a removal shows up here before it is written, and
#	the same list is what Save writes.
#	A row is a way into the region, not the region: Edit opens the selected record
#	in its own window, and a double-click on a row does the same - that window is
#	the one place a region is typed (place_editor.gd). The buttons stand and fall
#	with the selection, since both of them work on the row that is picked.
#	A region's locations and a location's spaces are not rows here: they are what
#	a place holds, and the window on the place adds, opens and removes them, the
#	way a creature's window is where a person is typed. This list is the file's
#	regions and nothing under them.
#	The list takes the room the window gives it and scrolls within itself; a new
#	theme re-measures the rows it is drawn with, since a larger type draws a taller
#	row. Its name column is a ruler rather than a share of the width: drawn at the
#	longest name on show, at that same type, with the room a cell leaves the text.
#	An empty file says so; a file that could not be read says that instead, because
#	it may well hold regions and Add is not the way to fix it. The list draws the
#	rows it is handed and reports what was pressed - the editor owns the document.

extends Tree

const FittingTree = preload("res://user_interface/fitting_tree.gd")

signal row_selected(index)
signal row_activated(index)
signal edit_requested
signal add_requested
signal remove_requested

const MAX_VISIBLE_ROWS := 5
const MIN_NAME_WIDTH := 160
const NAME_WIDTH_SHARE := 0.5
const EMPTY_HINT := "No regions yet - press Add to make one"
const UNREADABLE_HINT := "This module file could not be read - see the status line"

# The heights come from the tree's own measurements, taken once from the theme
# it is drawn with.
var fitting = FittingTree.new()
# Set while the list is being filled or cleared, so the selection a fill makes is
# not read as a pick.
var filling := false

onready var edit_button = get_node("../RegionsHeader/EditRegionButton")
onready var add_button = get_node("../RegionsHeader/AddRegionButton")
onready var remove_button = get_node("../RegionsHeader/RemoveRegionButton")
onready var empty_label = get_node("../EmptyLabel")


func _ready() -> void:
	hide_root = true
	columns = 2
	set_column_title(0, "Region name")
	set_column_title(1, "Contents")
	set_column_expand(0, false)
	set_column_min_width(0, MIN_NAME_WIDTH)
	fitting.measure(self)
	connect("resized", self, "_fit_name_column")
	_fit_name_column()
	connect("item_selected", self, "_on_item_selected")
	connect("item_activated", self, "_on_item_activated")
	edit_button.connect("pressed", self, "_on_edit_pressed")
	add_button.connect("pressed", self, "_on_add_pressed")
	remove_button.connect("pressed", self, "_on_remove_pressed")


#FUNCTION: Rows
#Params: one dictionary per region - {index, name, contents}, the index being the
#	region's own in the document's array - and the index to select, if any
#Notes: Shows every region, and selects the one asked for, or the first. Reports
#	nothing: the caller asks who ended up selected, so a fill never reads as a
#	pick.
func show_regions(rows: Array, select_index := -1) -> void:
	filling = true
	clear()
	var root = create_item()
	var chosen = null
	for row_data in rows:
		var index = int(row_data.get("index", -1))
		var row = create_item(root)
		row.set_text(0, str(row_data.get("name", "")))
		row.set_text(1, str(row_data.get("contents", "")))
		row.set_metadata(0, index)
		if index == select_index:
			chosen = row
	_size(rows.size())
	_fit_name_column()
	actions_enabled(not rows.empty())
	empty_label.text = EMPTY_HINT
	empty_label.visible = rows.empty()
	if not rows.empty():
		if chosen == null:
			chosen = root.get_children()
		chosen.select(0)
	filling = false


func show_unreadable() -> void:
	filling = true
	clear()
	_size(0)
	_fit_name_column()
	actions_enabled(false)
	empty_label.text = UNREADABLE_HINT
	empty_label.visible = true
	filling = false


func selected_index() -> int:
	var row = get_selected()
	if row == null:
		return -1
	return int(row.get_metadata(0))


#FUNCTION: The buttons that work on the picked row
#Notes: Edit and Remove are about one row, so they stand and fall together.
func actions_enabled(enabled: bool) -> void:
	edit_button.disabled = not enabled
	remove_button.disabled = not enabled


#FUNCTION: Following the type
#Notes: The type can be drawn larger under an open list, which draws a taller
#	row: the height it was sized for belongs to the old type. Measured on a tree
#	of its own that is never shown, so the rows on show are not disturbed.
func refit() -> void:
	var probe = Tree.new()
	probe.visible = false
	probe.hide_root = true
	add_child(probe)
	fitting.measure(probe)
	probe.queue_free()
	_size(_row_count())
	_fit_name_column()


func _row_count() -> int:
	var root = get_root()
	if root == null:
		return 0
	var count = 0
	var row = root.get_children()
	while row != null:
		count += 1
		row = row.get_next()
	return count


func _size(count: int) -> void:
	if count > MAX_VISIBLE_ROWS:
		rect_min_size = Vector2(0, fitting.window_height(MAX_VISIBLE_ROWS))
		return
	rect_min_size = Vector2(0, fitting.fit_height(count))


# The width the name column is drawn at: what it has to show, at the type the
# list is drawn with, held between MIN_NAME_WIDTH and NAME_WIDTH_SHARE of the
# list.
func _fit_name_column() -> void:
	var widest = _text_width(get_column_title(0))
	var root = get_root()
	if root != null:
		var row = root.get_children()
		while row != null:
			widest = max(widest, _text_width(row.get_text(0)))
			row = row.get_next()
	var width = int(max(MIN_NAME_WIDTH, widest + int(get_constant("item_margin")) * 2))
	if rect_size.x > 0.0:
		width = int(min(width, rect_size.x * NAME_WIDTH_SHARE))
	set_column_min_width(0, width)


func _text_width(text: String) -> int:
	var font = get_font("font")
	if font == null:
		return 0
	return int(font.get_string_size(text).x)


func _on_item_selected() -> void:
	if filling:
		return
	emit_signal("row_selected", selected_index())


func _on_item_activated() -> void:
	if filling:
		return
	var index = selected_index()
	if index >= 0:
		emit_signal("row_activated", index)


func _on_edit_pressed() -> void:
	emit_signal("edit_requested")


func _on_add_pressed() -> void:
	emit_signal("add_requested")


func _on_remove_pressed() -> void:
	emit_signal("remove_requested")
