#ITEM LIST:
#	The master half of the item editor: one row per definition, the tag and the
#	default name, with Add and Remove beside the heading. The rows are the file
#	as it stands in memory, so a removal shows up here before it is written, and
#	the same list is what Save writes.
#	The list is as tall as the rows it holds at the type it is drawn with, up to
#	a limit, and scrolls within itself beyond that; a new theme re-measures it,
#	since a larger type draws a taller row. Its tag column is a ruler rather than
#	a share of the width: drawn at the longest tag on show, at that same type,
#	with the room a cell leaves the text, so a longer tag or a larger type widens
#	it and the name column keeps the larger half. An empty file says so; a file
#	that could not be read says
#	that instead, because it may well hold items and Add is not the way to fix
#	it. The list draws the document and reports what was pressed - the wizard
#	owns the document itself.

extends Tree

const FittingTree = preload("res://user_interface/fitting_tree.gd")

signal row_selected(id)
signal add_requested
signal remove_requested

# How many rows the list shows before it starts scrolling on its own.
const MAX_VISIBLE_ROWS := 5
# The tag column is drawn at what it has to show - the longest tag on the list
# and the column's own title, with the margin a cell leaves around its text -
# held between these two: never narrower than the ruler the tags were read at,
# since a column that changed with every row is a target that never sits still,
# and never past this share of the list, since the name is the longer half of
# most rows.
const MIN_TAG_WIDTH := 160
const TAG_WIDTH_SHARE := 0.5
const EMPTY_HINT := "No items yet - press Add to make one"
const UNREADABLE_HINT := "This items file could not be read - see the status line"

# The heights come from the tree's own measurements, taken once from the theme
# it is drawn with.
var fitting = FittingTree.new()
# Set while the list is being filled or cleared. Selecting a row makes the Tree
# fire item_selected, and without this the wizard would read a selection it made
# itself as a pick and commit the form that is still showing the last item.
var filling = false

onready var add_button = get_node("../ItemsHeader/AddItemButton")
onready var remove_button = get_node("../ItemsHeader/RemoveItemButton")
onready var empty_label = get_node("../EmptyLabel")


func _ready() -> void:
	hide_root = true
	columns = 2
	set_column_title(0, "Item tag")
	set_column_title(1, "Default name")
	set_column_expand(0, false)
	set_column_min_width(0, MIN_TAG_WIDTH)
	fitting.measure(self)
	# The share of the width the tag column may take is of the width the list was
	# handed, so the column is measured again whenever that changes.
	connect("resized", self, "_fit_tag_column")
	_fit_tag_column()
	connect("item_selected", self, "_on_item_selected")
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
	remove_button.disabled = definitions.empty()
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
	remove_button.disabled = true
	empty_label.text = UNREADABLE_HINT
	empty_label.visible = true
	filling = false


func select_none() -> void:
	filling = true
	var row = get_selected()
	if row != null:
		row.deselect(0)
	filling = false


func selected_id() -> String:
	var row = get_selected()
	if row == null:
		return ""
	return str(row.get_metadata(0))


func remove_enabled(enabled: bool) -> void:
	remove_button.disabled = not enabled


#FUNCTION: Following the type
#Returns: nothing
#Notes: The type can be drawn larger under an open list, which redraws it with
#	another theme and a taller row: the height it was sized for belongs to the
#	old one, and the rows are then drawn past the box or behind a scrollbar that
#	has no business being there. Measured on a tree of its own that is never
#	shown, rather than on this one - measuring means adding rows of its own, and
#	the rows the list is showing are what this height is for. The probe is a
#	child of the list so it is drawn with the same theme, and hidden ones measure
#	the same as shown ones.
func refit() -> void:
	var probe = Tree.new()
	probe.visible = false
	probe.hide_root = true
	add_child(probe)
	fitting.measure(probe)
	probe.queue_free()
	_size(_row_count())
	_fit_tag_column()


# The rows the list is showing, asked of the tree itself, so a re-fit does not
# have to be told what is on screen. A tree walks its items as a list - the first
# child and then each next one - rather than holding an array of them.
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
		# Past the limit the list is a window that many rows tall, so the tree
		# scrolls for the rest rather than drawing over the row below it.
		rect_min_size = Vector2(0, fitting.window_height(MAX_VISIBLE_ROWS))
		return
	rect_min_size = Vector2(0, fitting.fit_height(count))


# The width the tag column is drawn at, which nothing else sets: what the column
# has to show - the longest tag on the list and the column's own title - at the
# type the list is drawn with, with the margin a cell leaves around its text,
# held between MIN_TAG_WIDTH and TAG_WIDTH_SHARE of the list. Called when the
# rows change, when the theme does, and when the list is resized, because the
# share is of the width the list was handed: the same rows in a narrower list
# take a narrower tag.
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


# The width a string is drawn at, in the font the list is drawn with. The app
# carries one font for everything - a built theme, at the size Ctrl+wheel asks
# for - so this is that font as the list is drawn with it now.
func _text_width(text: String) -> int:
	var font = get_font("font")
	if font == null:
		return 0
	return int(font.get_string_size(text).x)


func _on_item_selected() -> void:
	if filling:
		return
	emit_signal("row_selected", selected_id())


func _on_add_pressed() -> void:
	emit_signal("add_requested")


func _on_remove_pressed() -> void:
	emit_signal("remove_requested")
