#MODULE TREE:
#	The current module's contents, read-only. The app works on one module at a time
#	(CurrentModule), and this window draws what that module holds: its items, by
#	tag and default name, and its regions, down to the spaces they have. The tree
#	is the module document as the file has it (ModuleSchemas.md); it is read when
#	the window opens and when Refresh is asked for, and nothing here writes.
#	The tree navigates rather than edits: double-clicking the Items or Regions
#	section opens that editor, bringing up the one that is already open rather
#	than stacking another, and every other row is there to be read. The editors
#	are the scenes the app already has - the items wizard, and the module editor
#	that is really a regions editor - so this window never changes them.
#	It opens with the module: the frame shows it when a module is opened, and
#	View > Module Tree brings it back. With no module, or a document that cannot
#	be read, the window says so in place of a tree of contents.

extends Control

const ItemDocument = preload("res://middleware/items/ItemDocument.gd")
const WindowOpener = preload("res://user_interface/window_opener.gd")

const TITLE := "Module Tree"
const ITEMS_SCENE := "res://screens/wizards/item_creation/item_creation_wizard.tscn"
const REGIONS_SCENE := "res://screens/wizards/module_creation/module_creation_wizard.tscn"
const ITEMS_TITLE := "Items"
const REGIONS_TITLE := "Module Editor"
# What a section row says it is, in its metadata. The rows under a section carry
# none: selecting them is navigation, double-clicking them opens nothing.
const SECTION_ITEMS := "items"
const SECTION_REGIONS := "regions"
const NO_MODULE_TEXT := "No module is open.\nOpen one from File > Open module..."

# The tree asks for the room it wants at the size the type is drawn, never more
# than the window has to give, and keeps a low floor so it can be dragged down to
# a working minimum. It opens down the left side, the way a module's contents
# sit beside the work: a gutter from the edge, and enough above the body for the
# panel's own title bar.
const OPEN_SIZE := Vector2(520, 620)
const MIN_SIZE := Vector2(280, 240)
const LEFT_GUTTER := 24.0
# The room above the window's body when the panel cannot say how tall its title
# bar is. A panel that can say - the app's own - uses twice that height: one for
# its title bar, which is drawn above the body, and one for the frame's menu row,
# which the title bar has to stay below.
const TOP_GUTTER := 64.0

var api = ItemDocument.new()

onready var contents = get_node("Contents")
onready var status = get_node("Status")


func _ready() -> void:
	contents.connect("item_activated", self, "_on_item_activated")
	_set_window_title(TITLE)
	_size_window()
	refresh()


#FUNCTION: Draw the current module
#Returns: nothing
#Notes: The one reading of the document, done on opening, on View > Module Tree
#	and when the frame opens another module. A document that cannot be read is
#	not drawn as an empty one: the window says what the file is and what went
#	wrong, rather than showing a module with nothing in it.
func refresh() -> void:
	if not CurrentModule.has_module():
		_show_status(NO_MODULE_TEXT)
		return
	var loaded = api.load_path(CurrentModule.path)
	if not loaded.ok:
		_show_status(_unreadable_text(loaded))
		return
	status.visible = false
	contents.visible = true
	_fill(loaded.doc)


# What the window says when the document could not be read: the file as the app
# spells it, and the first of the problems that stopped it.
func _unreadable_text(loaded: Dictionary) -> String:
	var reason = "the file could not be read"
	if not loaded.errors.empty():
		reason = str(loaded.errors[0])
	return "Could not read %s\n%s" % [CurrentModule.display(CurrentModule.path), reason]


func _show_status(text: String) -> void:
	contents.clear()
	contents.visible = false
	status.text = text
	status.visible = true


#FUNCTION: The tree
#Params: the module document
#Returns: nothing
#Notes: The root is the module's name, by the same rule the frame and the items
#	wizard read it - the file's name, which is what the document is written
#	under. Sections carry their count, so an empty one is visible as empty. The
#	regions walk guards every level: tolerant loading lets a hand-edited file
#	through, and the tree is not the place a malformed region should crash.
func _fill(doc: Dictionary) -> void:
	contents.clear()
	var root = contents.create_item()
	root.set_text(0, CurrentModule.name())
	_fill_items(root, api.definitions_of(doc))
	_fill_regions(root, _regions_of(doc))


func _fill_items(parent: TreeItem, definitions: Array) -> void:
	var section = _section(parent, "Items (%d)" % definitions.size(), SECTION_ITEMS)
	for definition in definitions:
		if typeof(definition) != TYPE_DICTIONARY:
			continue
		var tag = _text_of(definition, "id", "(no tag)")
		var row = contents.create_item(section)
		row.set_text(0, _item_text(definition, tag))


# An item reads as its tag and its default name, the two things the list in the
# items wizard shows.
func _item_text(definition: Dictionary, tag: String) -> String:
	var name = definition.get("name")
	if typeof(name) != TYPE_DICTIONARY:
		return tag
	var shown = _text_of(name, "default", "")
	return tag if shown == "" else "%s - %s" % [tag, shown]


func _fill_regions(parent: TreeItem, regions: Array) -> void:
	var section = _section(parent, "Regions (%d)" % regions.size(), SECTION_REGIONS)
	for region in regions:
		if typeof(region) != TYPE_DICTIONARY:
			continue
		var region_row = contents.create_item(section)
		region_row.set_text(0, _named(region, "(unnamed region)"))
		var locations = region.get("locations")
		if typeof(locations) != TYPE_ARRAY:
			continue
		for location in locations:
			if typeof(location) != TYPE_DICTIONARY:
				continue
			var location_row = contents.create_item(region_row)
			location_row.set_text(0, _named(location, "(unnamed location)"))
			var spaces = location.get("spaces")
			if typeof(spaces) != TYPE_ARRAY:
				continue
			for space in spaces:
				if typeof(space) != TYPE_DICTIONARY:
					continue
				var space_row = contents.create_item(location_row)
				space_row.set_text(0, _text_of(space, "id", "(no id)"))


func _section(parent: TreeItem, text: String, section: String) -> TreeItem:
	var row = contents.create_item(parent)
	row.set_text(0, text)
	row.set_metadata(0, section)
	return row


# A region or location is named by its name; one written without a name still
# needs a row, so it says what it is instead.
func _named(record: Dictionary, fallback: String) -> String:
	var name = record.get("name")
	if typeof(name) != TYPE_STRING or name == "":
		return fallback
	return name


# A string field, or the fallback when the record does not carry one.
func _text_of(record: Dictionary, key: String, fallback: String) -> String:
	var value = record.get(key)
	if typeof(value) != TYPE_STRING or value == "":
		return fallback
	return value


# The regions are the document's own section; the tree reads them here rather
# than through ItemDocument, which owns the items side of the document. A file
# that says nothing usable about regions has none to draw.
func _regions_of(doc: Dictionary) -> Array:
	var regions = doc.get("regions")
	return regions if typeof(regions) == TYPE_ARRAY else []


#FUNCTION: A section was opened
#Notes: Double-clicking a section is the tree's one action. The rows below it
#	carry no section, so their activation does nothing: the tree shows the
#	module, and its editors are the scenes that edit it.
func _on_item_activated() -> void:
	var section = _selected_section()
	if section == SECTION_ITEMS:
		_open_editor(ITEMS_SCENE, ITEMS_TITLE)
	elif section == SECTION_REGIONS:
		_open_editor(REGIONS_SCENE, REGIONS_TITLE)


func _selected_section() -> String:
	var row = contents.get_selected()
	if row == null:
		return ""
	var value = row.get_metadata(0)
	return "" if value == null else str(value)


func _open_editor(scene_path: String, title: String) -> Control:
	return WindowOpener.open_or_raise(_host(), scene_path, title)


# The windows live in the app's scene, beside the panel that holds this tree:
# a window inside a window would be dragged by the wrong title bar. The panel
# itself is not the host - its parent is.
func _host() -> Node:
	var parent = get_parent()
	if parent != null and parent.has_method("set_window_title") and parent.get_parent() != null:
		return parent.get_parent()
	return parent


func _set_window_title(text: String) -> void:
	var window = get_parent()
	if window != null and window.has_method("set_window_title"):
		window.set_window_title(text)


func _size_window() -> void:
	var window = get_parent()
	if not (window is Control):
		return
	window.rect_min_size = MIN_SIZE
	var host = window.get_parent()
	if not (host is Control):
		return
	# The tree is a contents pane rather than a dialog: it opens down the left
	# side, beside the launchers, at the size the tree wants at the size the type
	# is drawn - no larger than the room there is. The top leaves the panel's
	# title bar and the frame's menu row above it, and the floor keeps it usable
	# when the app's window is small.
	var room = Vector2(host.rect_size.x, host.rect_size.y)
	var top = TOP_GUTTER
	var chrome = window.get("chrome_bezel_top")
	if typeof(chrome) == TYPE_REAL or typeof(chrome) == TYPE_INT:
		top = float(chrome) * 2.0
	var wanted = OPEN_SIZE * UiScale.scale
	var width = max(MIN_SIZE.x, min(wanted.x, room.x - LEFT_GUTTER * 2))
	var height = max(MIN_SIZE.y, min(wanted.y, room.y - top - LEFT_GUTTER))
	window.anchor_left = 0.0
	window.anchor_top = 0.0
	window.anchor_right = 0.0
	window.anchor_bottom = 0.0
	window.margin_left = LEFT_GUTTER
	window.margin_top = top
	window.margin_right = LEFT_GUTTER + width
	window.margin_bottom = top + height