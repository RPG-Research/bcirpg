#CREATURE LIST:
#	The creature templates editor's one pane: one row per creature template, the
#	tag and the default name, with Edit, Add and Remove beside the heading. The rows are
#	the file as it stands in memory, so a removal shows up here before it is
#	written, and the same list is what Save writes.
#	A row is a way into the person, not the person: Edit opens the selected record
#	in its own window, and a double-click on a row does the same - that window is
#	the one place a creature template is typed (creature_editor.gd). The buttons stand and
#	fall with the selection, since both of them work on the row that is picked.
#	The list takes the room the window gives it and scrolls within itself; a new
#	theme re-measures the rows it is drawn with, since a larger type draws a taller
#	row. Its tag column is a ruler rather than a share of the width: drawn at the
#	longest tag on show, at that same type, with the room a cell leaves the text.
#	An empty file says so; a file that could not be read says that instead,
#	because it may well hold people and Add is not the way to fix it. The list
#	draws the document and reports what was pressed - the editor owns the document.

extends Tree

const FittingTree = preload("res://user_interface/fitting_tree.gd")

signal row_selected(id)
signal row_activated(id)
signal edit_requested
signal add_requested
signal remove_requested

const MAX_VISIBLE_ROWS := 5
const MIN_TAG_WIDTH := 160
const TAG_WIDTH_SHARE := 0.5
const EMPTY_HINT := "No creature templates yet - press Add to define one"
const UNREADABLE_HINT := "This module file could not be read - see the status line"

# The heights come from the tree's own measurements, taken once from the theme
# it is drawn with.
var fitting = FittingTree.new()
# Set while the list is being filled or cleared, so the selection a fill makes is
# not read as a pick.
var filling = false

onready var edit_button = get_node("../CreaturesHeader/EditCreatureButton")
onready var add_button = get_node("../CreaturesHeader/AddCreatureButton")
onready var remove_button = get_node("../CreaturesHeader/RemoveCreatureButton")
onready var empty_label = get_node("../EmptyLabel")


func _ready() -> void:
	hide_root = true
	columns = 2
	set_column_title(0, "Template tag")
	set_column_title(1, "Default name")
	set_column_expand(0, false)
	set_column_min_width(0, MIN_TAG_WIDTH)
	fitting.measure(self)
	connect("resized", self, "_fit_tag_column")
	_fit_tag_column()
	connect("item_selected", self, "_on_item_selected")
	connect("item_activated", self, "_on_item_activated")
	edit_button.connect("pressed", self, "_on_edit_pressed")
	add_button.connect("pressed", self, "_on_add_pressed")
	remove_button.connect("pressed", self, "_on_remove_pressed")


#FUNCTION: Rows
#Notes: Shows every definition, and selects the one asked for, or the first.
#	Reports nothing: the caller asks who ended up selected, so a fill never reads
#	as a pick.
func show_definitions(definitions: Array, select_id := "") -> void:
	filling = true
	clear()
	var root = create_item()
	var chosen = null
	for definition in definitions:
		var id = str(definition.get("id", ""))
		var row = create_item(root)
		row.set_text(0, id)
		row.set_text(1, str(definition.get("name", {}).get("default", "")))
		row.set_metadata(0, id)
		if id == select_id:
			chosen = row
	_size(definitions.size())
	_fit_tag_column()
	actions_enabled(not definitions.empty())
	empty_label.text = EMPTY_HINT
	empty_label.visible = definitions.empty()
	if not definitions.empty():
		if chosen == null:
			chosen = root.get_children()
		chosen.select(0)
	filling = false


func show_unreadable() -> void:
	filling = true
	clear()
	_size(0)
	_fit_tag_column()
	actions_enabled(false)
	empty_label.text = UNREADABLE_HINT
	empty_label.visible = true
	filling = false


func select_none() -> void:
	filling = true
	var row = get_selected()
	if row != null:
		row.deselect(0)
	filling = false
	actions_enabled(false)


func selected_id() -> String:
	var row = get_selected()
	if row == null:
		return ""
	return str(row.get_metadata(0))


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
	_fit_tag_column()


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


# The width the tag column is drawn at: what it has to show, at the type the
# list is drawn with, held between MIN_TAG_WIDTH and TAG_WIDTH_SHARE of the list.
func _fit_tag_column() -> void:
	var widest = _text_width(get_column_title(0))
	var root = get_root()
	if root != null:
		var row = root.get_children()
		while row != null:
			widest = max(widest, _text_width(row.get_text(0)))
			row = row.get_next()
	var width = int(max(MIN_TAG_WIDTH, widest + int(get_constant("item_margin")) * 2))
	if rect_size.x > 0.0:
		width = int(min(width, rect_size.x * TAG_WIDTH_SHARE))
	set_column_min_width(0, width)


func _text_width(text: String) -> int:
	var font = get_font("font")
	if font == null:
		return 0
	return int(font.get_string_size(text).x)


func _on_item_selected() -> void:
	if filling:
		return
	emit_signal("row_selected", selected_id())


func _on_item_activated() -> void:
	if filling:
		return
	var id = selected_id()
	if id != "":
		emit_signal("row_activated", id)


func _on_edit_pressed() -> void:
	emit_signal("edit_requested")


func _on_add_pressed() -> void:
	emit_signal("add_requested")


func _on_remove_pressed() -> void:
	emit_signal("remove_requested")
