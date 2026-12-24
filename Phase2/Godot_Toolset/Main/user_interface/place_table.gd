#PLACE TABLE:
#	One table of places, drawn the same wherever a list of them is shown: the
#	module's regions, a region's locations or a location's spaces. Two columns -
#	the name the document gives the place, and what it holds - the first row picked
#	when the table is filled, and a double-click or Enter that asks for the row's
#	own window. The table takes the room its host gives it, shows its rows up to a
#	limit and scrolls within itself beyond that, and measures a row from the theme
#	it is drawn with.
#	Every list of places is this code - the Regions window's list derives from it
#	(region_list.gd) and a place window's child list is it - so what belongs to the
#	table rather than to the window it sits in is here once: the columns, the
#	selection, the fitting and the row order. Reordering by drag and drop is a
#	table's own business too, and when it is added it is added here: every table of
#	places will move a row the same way, the table will report the move, and the
#	window that owns the document will write it.
#	The table draws and reports - the host owns the document and decides what a
#	pick, an open, an add or a removal means.

extends Tree

const FittingTree = preload("res://user_interface/fitting_tree.gd")

signal row_selected(index)
signal row_activated(index)

const MAX_VISIBLE_ROWS := 5
const DEFAULT_MIN_NAME_WIDTH := 160
const DEFAULT_NAME_WIDTH_SHARE := 0.5

# The heights come from the tree's own measurements, taken once from the theme
# it is drawn with.
var fitting = FittingTree.new()
# Set while the table is being filled or cleared, so the selection a fill makes is
# not read as a pick.
var filling := false
# The words a host shows when the table has no rows, kept here so every table of
# places names its Add the same way.
var empty_hint := ""
# The bounds the name column is drawn between: what it has to show, at the type
# the table is drawn with, and a share of the table.
var min_name_width := DEFAULT_MIN_NAME_WIDTH
var name_width_share := DEFAULT_NAME_WIDTH_SHARE


func _ready() -> void:
	hide_root = true
	columns = 2
	# The Regions list's scene turns its column titles on; a child table is made in
	# code, so the titles are turned on here and both tables show them.
	column_titles_visible = true
	set_column_expand(0, false)
	set_column_min_width(0, min_name_width)
	fitting.measure(self)
	# A panel that is taken out of the app and put back is readied again, so the
	# wires are made once rather than once a visit.
	if not is_connected("resized", self, "_fit_name_column"):
		connect("resized", self, "_fit_name_column")
	_fit_name_column()
	if not is_connected("item_selected", self, "_on_item_selected"):
		connect("item_selected", self, "_on_item_selected")
	if not is_connected("item_activated", self, "_on_item_activated"):
		connect("item_activated", self, "_on_item_activated")


#FUNCTION: The table's headings and the words an empty one says
#Params: the column titles, the empty hint, and optionally the bounds of the name
#	column
#Notes: A host calls this before its first fill. The tree's columns are set here
#	as well as in _ready, so a table made in code and one given in a scene are
#	configured the same way whichever order they are added and filled in.
func configure(titles: Array, hint: String, min_width := DEFAULT_MIN_NAME_WIDTH,
		share := DEFAULT_NAME_WIDTH_SHARE) -> void:
	hide_root = true
	columns = 2
	column_titles_visible = true
	min_name_width = min_width
	name_width_share = share
	empty_hint = hint
	set_column_title(0, str(titles[0]))
	set_column_title(1, str(titles[1]))
	set_column_expand(0, false)
	set_column_min_width(0, min_name_width)
	_fit_name_column()


#FUNCTION: Rows
#Params: one dictionary per place - {index, name, contents}, the index being the
#	place's own in the document's array - and the index to select, if any
#Notes: Shows every place, and selects the one asked for, or the first. Reports
#	nothing: the caller asks who ended up selected, so a fill never reads as a
#	pick. A row may carry a `tooltip` - the whole of what a one-line cell clips -
#	which is shown over the name column.
func show_rows(rows: Array, select_index := -1) -> void:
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
		if row_data.has("tooltip"):
			row.set_tooltip(0, str(row_data["tooltip"]))
		if index == select_index:
			chosen = row
	_size(rows.size())
	_fit_name_column()
	if not rows.empty():
		if chosen == null:
			chosen = root.get_children()
		chosen.select(0)
	filling = false


#FUNCTION: Rows nested under their parents
#Params: one dictionary per row - {index, name, contents, depth}, the depth being
#	how far under the table's first level the row sits (1 for a row of its own) -
#	and the index to select, if any
#Notes: A container's contents are shown under it, as a tree shows what a thing
#	holds, so a list of things reads as what is placed and what each one holds
#	rather than as one flat run of indented rows. The table is the same code every
#	list uses; only where a row sits differs.
func show_nested_rows(rows: Array, select_index := -1) -> void:
	filling = true
	clear()
	var root = create_item()
	var parents = [root]
	var chosen = null
	for row_data in rows:
		var depth = int(row_data.get("depth", 1))
		while parents.size() > depth:
			parents.pop_back()
		var parent = parents[parents.size() - 1]
		var index = int(row_data.get("index", -1))
		var row = create_item(parent)
		row.set_text(0, str(row_data.get("name", "")))
		row.set_text(1, str(row_data.get("contents", "")))
		row.set_metadata(0, index)
		parents.append(row)
		if index == select_index:
			chosen = row
	_size(rows.size())
	_fit_name_column()
	if not rows.empty():
		if chosen == null:
			chosen = root.get_children()
		chosen.select(0)
	filling = false


#FUNCTION: No rows
#Notes: For a host that has something to say instead of rows - a file it could not
#	read - so the table is cleared and sized to nothing the same way a fill does it.
func show_nothing() -> void:
	filling = true
	clear()
	_size(0)
	_fit_name_column()
	filling = false


func selected_index() -> int:
	var row = get_selected()
	if row == null:
		return -1
	return int(row.get_metadata(0))


#FUNCTION: One row's words
#Params: the row's index, what the name column says and what the contents column
#	says
#Notes: For a host whose fields are shown under the table: the row says what its
#	fields now hold while the author types, without a fill that would move the pick
#	off the row being worked on.
func set_row_texts(index: int, name: String, contents: String) -> void:
	var row = _row_with_index(get_root(), index)
	if row == null:
		return
	row.set_text(0, name)
	row.set_text(1, contents)
	_fit_name_column()


# The row a fill gave this index, at any depth. The root is the tree's hidden one
# and carries no index, so a row is what has a parent.
func _row_with_index(item: TreeItem, index: int) -> TreeItem:
	if item == null:
		return null
	if item.get_parent() != null and item.get_metadata(0) != null \
			and int(item.get_metadata(0)) == index:
		return item
	var child = item.get_children()
	while child != null:
		var found = _row_with_index(child, index)
		if found != null:
			return found
		child = child.get_next()
	return null


# Every row, at any depth: what a container holds is as much a row of the table as
# what is placed, and the table has to make room for both.
func row_count() -> int:
	var root = get_root()
	if root == null:
		return 0
	var count = 0
	var row = root.get_children()
	while row != null:
		count += 1 + _rows_under(row)
		row = row.get_next()
	return count


func _rows_under(item: TreeItem) -> int:
	var count = 0
	var child = item.get_children()
	while child != null:
		count += 1 + _rows_under(child)
		child = child.get_next()
	return count


#FUNCTION: Following the type
#Notes: The type can be drawn larger under an open table, which draws a taller
#	row: the height it was sized for belongs to the old type. Measured on a tree
#	of its own that is never shown, so the rows on show are not disturbed.
func refit() -> void:
	var probe = Tree.new()
	probe.visible = false
	probe.hide_root = true
	add_child(probe)
	fitting.measure(probe)
	probe.queue_free()
	_size(row_count())
	_fit_name_column()


func _size(count: int) -> void:
	if count > MAX_VISIBLE_ROWS:
		rect_min_size = Vector2(0, fitting.window_height(MAX_VISIBLE_ROWS))
		return
	rect_min_size = Vector2(0, fitting.fit_height(count))


# The width the name column is drawn at: what it has to show, at the type the
# table is drawn with, held between min_name_width and name_width_share of the
# table.
func _fit_name_column() -> void:
	var widest = _text_width(get_column_title(0))
	var root = get_root()
	if root != null:
		var row = root.get_children()
		while row != null:
			widest = max(widest, _widest_name(row))
			row = row.get_next()
	var width = int(max(min_name_width, widest + int(get_constant("item_margin")) * 2))
	if rect_size.x > 0.0:
		width = int(min(width, rect_size.x * name_width_share))
	set_column_min_width(0, width)


# The widest name at or under a row: a container's contents are rows too, and the
# column has to show what they say as well.
func _widest_name(item: TreeItem) -> int:
	var widest = _text_width(item.get_text(0))
	var child = item.get_children()
	while child != null:
		widest = max(widest, _widest_name(child))
		child = child.get_next()
	return widest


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
