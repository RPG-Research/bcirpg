#ITEM CREATION WIZARD:
#	Authoring form for an item definition. Writes a per-module items file through
#	ItemDocument, so the record is validated and a stale revision cannot clobber
#	another writer's section.
#	An item has no genre field. It has a default name and description, plus any
#	number of genre overrides, each drawn in its own group.
#	Uses are a list too: one group per use, each with a verb and its success text.
#	An item and its uses keep the keys the form does not show - the system the
#	item was authored in, a gate, a plot or scripts aspect, a use's effect - so
#	editing one never loses them.
#	The commit row and the status line sit outside the scrolling form, so Save is
#	always reachable. The row is one line tall: the buttons keep the height the
#	theme gives them and the status is a single line that clips rather than
#	wrapping, with the whole message kept as its tooltip.
#	Aspect rows stay in place and grey out rather than vanish,
#	and the numeric fields are spin boxes of one fixed width, room for six
#	digits, so a bad number cannot be typed and the row does not stretch.
#	Max range is gated the same way one level down: it stays uneditable and
#	dimmed until Ranged? is on, because the value is ignored until then.
#	Above the form, every definition in the file is listed by tag and default
#	name, with Add and Remove beside the heading. Selecting a row fills the form
#	with that item; switching away keeps what was typed, in memory, so a session
#	can work through the whole file and Save writes all of it at once. The file
#	is read on open and when Reload is pressed, and a picked file becomes the
#	items file path. A file that cannot be read is not shown as an empty one:
#	the list says so, the form is cleared, and Save refuses rather than
#	overwriting what it could not parse. The list is as tall as the rows
#	it holds, up to five, and scrolls within itself beyond that; an empty one
#	says so. A line divides the list from the form and runs to the panel's edges,
#	and the status bar carries a "* Modified" mark while the edits held in memory
#	have not been written; Save and Reload clear it. Closing the wizard with
#	edits held in memory asks whether to save them, discard them or stay, and so
#	does closing the app. A Show JSON button opens a read-only window printed
#	the way Save writes the file, and refreshes it in place if pressed again.
#	Deliberately absent in v1: per-use gates, resolution beyond auto, failure and
#	empty texts, skill gates, economy, and placement.

extends Control

const ItemDocument = preload("res://middleware/items/ItemDocument.gd")
const OverrideCard = preload("res://screens/wizards/item_creation/genre_override_card.tscn")
const UseCard = preload("res://screens/wizards/item_creation/use_card.tscn")
const JsonPreview = preload("res://screens/wizards/item_creation/json_preview.tscn")
const PersistentWindow = preload("res://user_interface/PersistentWindow.tscn")

const SYSTEM := "OPEND6"
# The aspects the form draws and therefore owns: an edit replaces these and
# leaves any other aspect the record carries as it was.
const FORM_ASPECTS := ["weapon", "equip", "container", "charges"]
# What the panel would like to open at, the smallest it can be dragged to before
# the form starts scrolling instead, and the room the panel's own chrome (the
# title bar above its rect and the status bar over its bottom edge) takes up.
const OPEN_SIZE := Vector2(760, 620)
const MIN_SIZE := Vector2(430, 320)
const FRAME_ALLOWANCE := Vector2(30, 40)
# How many items the list shows before it starts scrolling on its own.
const MAX_VISIBLE_ITEMS := 5
# The room the tree reserves for its horizontal scrollbar, which it counts
# against its height even while that bar is hidden, plus the pixel its fit test
# wants before it hides the vertical bar: it hides only when the content is
# strictly smaller than the page, and an exact fit is not.
const LIST_SCROLLBAR_ROOM := 13
# Snapshot of GENRES in the game's _userFiles/GAL_test.json. The toolset has no
# copy of that file, so this is the canonical list at the time of writing.
const GENRES := ["FANTASY", "SCIENCE_FICTION", "MYSTERY"]

var api = ItemDocument.new()
var base = {}
var revision = ""
var loaded_path = ""
# Why the last load failed, if it did. The list and the JSON view say so, and
# Save is left to refuse the file rather than overwrite what it could not read.
var load_errors = []
var extra_genres = []
# The tag the form was filled from, so a changed tag can be treated as a rename,
# and a flag so rebuilding the list does not run the selection handler.
var loaded_id = ""
# The record the form was filled from, as loaded. The form only shows part of a
# record, so an edit is merged onto this rather than built from the widgets: the
# keys the form does not show, and the system the item was authored in, stay put.
# Empty while the form holds an item that is not in the file yet.
var loaded_record = {}
var filling = false
# Edits live in memory until Save, so the bar says so. The flag that keeps the
# list filling the form from reading as an edit is separate from filling: the
# form is also filled when a row is picked.
var modified = false
var populating = false
# The tree measures the parts its own fit test counts: the panel inset above
# the items, the row pitch, one row separation for the hidden root, and the
# height of its column-title row. The list is sized from them.
var list_row_pitch = 0
var list_bg_offset = 0
var list_vseparation = 0
var list_title_height = 0
# The preview window this wizard opened, so a second press refreshes that window
# instead of stacking another.
var json_preview = null

onready var items_list = get_node("Scroll/VBox/Master/Rows/ItemsList")
onready var empty_label = get_node("Scroll/VBox/Master/Rows/EmptyLabel")
onready var add_item_button = get_node("Scroll/VBox/Master/Rows/ItemsHeader/AddItemButton")
onready var remove_item_button = get_node("Scroll/VBox/Master/Rows/ItemsHeader/RemoveItemButton")
onready var reload_button = get_node("Scroll/VBox/Master/Rows/PathRow/ReloadButton")
onready var browse_button = get_node("Scroll/VBox/Master/Rows/PathRow/BrowseButton")
onready var view_json_button = get_node("Scroll/VBox/Master/Rows/PathRow/ViewJSONButton")
onready var path_edit = get_node("Scroll/VBox/Master/Rows/PathRow/PathEdit")
onready var file_dialog = get_node("FileDialog")
onready var close_dialog = get_node("CloseDialog")
onready var id_edit = get_node("Scroll/VBox/Form/Rows/IdRow/IdEdit")
onready var name_edit = get_node("Scroll/VBox/Form/Rows/NameRow/NameEdit")
onready var desc_edit = get_node("Scroll/VBox/Form/Rows/DescRow/DescEdit")

onready var overrides_container = get_node("Scroll/VBox/Form/Rows/OverridesContainer")
onready var add_override_button = get_node("Scroll/VBox/Form/Rows/OverridesHeader/AddOverrideButton")

onready var weapon_check = get_node("Scroll/VBox/Form/Rows/WeaponCheck")
onready var weapon_fields = get_node("Scroll/VBox/Form/Rows/WeaponFields")
onready var damage_edit = get_node("Scroll/VBox/Form/Rows/WeaponFields/DamageEdit")
onready var ranged_check = get_node("Scroll/VBox/Form/Rows/WeaponFields/RangedCheck")
onready var range_label = get_node("Scroll/VBox/Form/Rows/WeaponFields/RangeLabel")
onready var max_range_spin = get_node("Scroll/VBox/Form/Rows/WeaponFields/MaxRangeSpin")

onready var equip_check = get_node("Scroll/VBox/Form/Rows/EquipCheck")
onready var equip_fields = get_node("Scroll/VBox/Form/Rows/EquipFields")
onready var slot_option = get_node("Scroll/VBox/Form/Rows/EquipFields/SlotOption")

onready var container_check = get_node("Scroll/VBox/Form/Rows/ContainerCheck")
onready var container_fields = get_node("Scroll/VBox/Form/Rows/ContainerFields")
onready var slots_spin = get_node("Scroll/VBox/Form/Rows/ContainerFields/SlotsSpin")

onready var charges_check = get_node("Scroll/VBox/Form/Rows/ChargesCheck")
onready var charges_fields = get_node("Scroll/VBox/Form/Rows/ChargesFields")
onready var charges_spin = get_node("Scroll/VBox/Form/Rows/ChargesFields/ChargesSpin")

onready var uses_container = get_node("Scroll/VBox/Form/Rows/UsesContainer")
onready var add_use_button = get_node("Scroll/VBox/Form/Rows/UsesHeader/AddUseButton")

onready var status_label = get_node("StatusBar/CommitRow/StatusLabel")
onready var modified_label = get_node("StatusBar/CommitRow/ModifiedLabel")
onready var save_button = get_node("StatusBar/CommitRow/SaveButton")
onready var close_button = get_node("StatusBar/CommitRow/CloseButton")


func _ready() -> void:
	for slot in ["hand", "body", "head", "finger"]:
		slot_option.add_item(slot)
	slot_option.select(0)
	save_button.connect("pressed", self, "_on_save")
	close_button.connect("pressed", self, "_on_close")
	reload_button.connect("pressed", self, "_reload_items")
	browse_button.connect("pressed", self, "_on_browse")
	view_json_button.connect("pressed", self, "_on_view_json")
	close_dialog.get_ok().text = "Discard"
	close_dialog.add_button("Save and close", true, "save")
	add_override_button.connect("pressed", self, "_on_add_override")
	add_use_button.connect("pressed", self, "_on_add_use")
	items_list.hide_root = true
	items_list.columns = 2
	items_list.set_column_title(0, "Item tag")
	items_list.set_column_title(1, "Default name")
	items_list.set_column_expand(0, false)
	items_list.set_column_min_width(0, 160)
	items_list.connect("item_selected", self, "_on_item_selected")
	add_item_button.connect("pressed", self, "_on_add_item")
	remove_item_button.connect("pressed", self, "_on_remove_item")
	path_edit.connect("text_entered", self, "_on_path_entered")
	_measure_items_list()
	for field in [id_edit, name_edit, desc_edit, damage_edit]:
		field.connect("text_changed", self, "_on_field_changed")
	ranged_check.connect("toggled", self, "_on_aspect_toggled")
	max_range_spin.connect("value_changed", self, "_on_field_changed")
	slot_option.connect("item_selected", self, "_on_field_changed")
	slots_spin.connect("value_changed", self, "_on_field_changed")
	charges_spin.connect("value_changed", self, "_on_field_changed")
	weapon_check.connect("toggled", self, "_on_aspect_toggled")
	equip_check.connect("toggled", self, "_on_aspect_toggled")
	container_check.connect("toggled", self, "_on_aspect_toggled")
	charges_check.connect("toggled", self, "_on_aspect_toggled")
	_size_window()
	_set_window_title("Items")
	_refresh_aspect_rows()
	_reload_items()


func _size_window() -> void:
	# The persistent window panel opens at half the app window, which leaves most
	# of this form below the fold. Ask for as much room as the form wants, but no
	# more than the app window has to give: a panel wider than the window puts its
	# own resize borders off the edge, where they cannot be grabbed to shrink it
	# back. Whatever it opens at, the floor stays low, so the panel can be dragged
	# down until the form scrolls rather than the panel refusing to shrink.
	var window = get_parent()
	if not (window is Control):
		return
	window.rect_min_size = MIN_SIZE
	var host = window.get_parent()
	if not (host is Control):
		return
	var room = Vector2(host.rect_size.x, host.rect_size.y)
	var share = Vector2(window.anchor_right - window.anchor_left, window.anchor_bottom - window.anchor_top)
	var fits = room - Vector2(window.anchor_left, window.anchor_top) * room - FRAME_ALLOWANCE
	window.margin_right = max(0.0, min(OPEN_SIZE.x, fits.x) - share.x * room.x)
	window.margin_bottom = max(0.0, min(OPEN_SIZE.y, fits.y) - share.y * room.y)


func _set_window_title(text: String) -> void:
	var window = get_parent()
	if window != null and window.has_method("set_window_title"):
		window.set_window_title(text)


func _on_close() -> void:
	var window = get_parent()
	if window == null:
		return
	if window.has_method("request_close"):
		window.request_close()
	else:
		window.queue_free()


#FUNCTION: Close guard
#Notes: The panel asks this before it goes, by either window button. With edits
#	held in memory, closing would throw them away unseen, so the wizard refuses
#	and puts up the question instead; the panel stays until the question is
#	answered. A clean wizard simply lets the panel close.
func confirm_close() -> bool:
	if not modified:
		return true
	close_dialog.popup_centered()
	return false


func _on_close_discard() -> void:
	_free_window()


func _on_close_action(action: String) -> void:
	if action != "save":
		return
	# A save that fails (bad form, or the path was retyped) keeps the window: the
	# errors are on the status bar, and the question is withdrawn.
	if _on_save():
		_free_window()
	else:
		close_dialog.hide()


func _free_window() -> void:
	var window = get_parent()
	if window != null:
		window.queue_free()


#FUNCTION: Aspect rows
#Notes: A row stays where it is and greys out when its checkbox is off, so the
#	form does not jump and the fields stay discoverable.
func _on_aspect_toggled(_pressed: bool) -> void:
	_refresh_aspect_rows()
	_mark_modified()


#FUNCTION: Modified mark
#Notes: The list fills the same fields the user types into, so the flag around
#	filling keeps a populate from reading as an edit. The mark stays up once an
#	edit has been made, even if it is typed back, which is what editors do.
func _on_field_changed(_value = null) -> void:
	_mark_modified()


func _mark_modified() -> void:
	if populating:
		return
	modified = true
	modified_label.visible = true


func _clear_modified() -> void:
	modified = false
	modified_label.visible = false


func _refresh_aspect_rows() -> void:
	var weapon_on = weapon_check.pressed
	_set_row_enabled(weapon_fields, weapon_on)
	_set_row_enabled(equip_fields, equip_check.pressed)
	_set_row_enabled(container_fields, container_check.pressed)
	_set_row_enabled(charges_fields, charges_check.pressed)
	# Max range is a second-level switch: it waits for Ranged? the way the
	# weapon fields wait for Weapon?. The row's own fade already covers the
	# weapon being off, so the range controls dim on their own only while the
	# weapon is on and Ranged? is off. The value is kept so ticking Ranged?
	# again restores it.
	var range_on = weapon_on and ranged_check.pressed
	var range_fade = Color(1, 1, 1, 1) if (range_on or not weapon_on) else Color(1, 1, 1, 0.45)
	range_label.modulate = range_fade
	max_range_spin.modulate = range_fade
	max_range_spin.editable = range_on


func _set_row_enabled(row: Control, enabled: bool) -> void:
	row.visible = true
	row.modulate = Color(1, 1, 1, 1) if enabled else Color(1, 1, 1, 0.45)
	for child in row.get_children():
		if child is LineEdit:
			child.editable = enabled
		elif child is SpinBox:
			child.editable = enabled
		elif child is OptionButton:
			child.disabled = not enabled
		elif child is CheckBox:
			child.disabled = not enabled


func _on_path_entered(_text: String) -> void:
	_reload_items()


#FUNCTION: Items file picker
#Notes: The dialog knows filesystem paths only, so the field's user:// path is
#	resolved before the dialog opens, and a pick inside the project's user
#	directory is shown back under user://, which is how it reads everywhere else.
#	Picking a file is an opening of it, so the list reloads.
func _on_browse() -> void:
	var path = _system_path(path_edit.text.strip_edges())
	if path != "":
		file_dialog.current_path = path
	file_dialog.popup_centered()


func _on_file_dialog_file_selected(path: String) -> void:
	path_edit.text = _display_path(path)
	_reload_items()


func _system_path(path: String) -> String:
	if path.begins_with("user://") or path.begins_with("res://"):
		return ProjectSettings.globalize_path(path)
	return path


func _display_path(path: String) -> String:
	var user_root = ProjectSettings.globalize_path("user://")
	if path.begins_with(user_root):
		return "user://" + path.substr(user_root.length())
	return path


#FUNCTION: JSON view
#Notes: Commit the form first, so the text is the whole file as Save would write
#	it, then show it read-only in a window of its own. Pressing the button again
#	refreshes that window instead of stacking another.
func _on_view_json() -> void:
	_commit_form(_form_definition([]))
	var text = JSON.print(base, "  ")
	var note = "Read-only - this is what Save would write"
	if not load_errors.empty():
		note = "Read-only - the file did not load; Save will refuse it"
	if is_instance_valid(json_preview):
		json_preview.show_json(text, note)
		return
	var preview = JsonPreview.instance()
	var panel = PersistentWindow.instance()
	panel.add_child(preview)
	panel.set_window_title("Items file - current JSON")
	# Sit off the wizard's own panel, so the form and its JSON can be read side
	# by side.
	panel.anchor_left = 0.45
	panel.anchor_top = 0.3
	panel.anchor_right = 0.95
	panel.anchor_bottom = 0.9
	get_tree().current_scene.add_child(panel)
	preview.show_json(text, note)
	json_preview = preview


func _reload_items(select_id = "") -> void:
	_clear_modified()
	var path = path_edit.text.strip_edges()
	if path == "":
		_set_status("")
		return
	var loaded = api.load_path(path)
	base = loaded.doc
	revision = loaded.revision
	loaded_path = path
	if not loaded.ok:
		load_errors = loaded.errors
		_clear_items_list()
		_clear_form()
		remove_item_button.disabled = true
		_size_items_list()
		_refresh_empty_hint()
		_show_errors(loaded.errors, "Not loaded: ")
		return
	load_errors = []
	_fill_list(select_id)
	_set_status("Loaded %d item(s) from %s" % [base["definitions"].size(), path])


#FUNCTION: List
#Notes: One row per definition, the tag and the default name, no detail. The
#	rows are the file as it stands in memory, so a removal shows up here before
#	it is written, and the same list is what Save writes.
func _fill_list(select_id = "") -> void:
	filling = true
	_clear_items_list()
	var root = items_list.create_item()
	var chosen = null
	for definition in base.get("definitions", []):
		var id = str(definition.get("id", ""))
		var row = items_list.create_item(root)
		row.set_text(0, id)
		row.set_text(1, str(definition.get("name", {}).get("default", "")))
		row.set_metadata(0, id)
		if id == select_id:
			chosen = row
	# The flag stays up while the row is selected: selecting one makes the Tree
	# fire item_selected, and the handler would otherwise commit the form that is
	# still showing the previous item into the document just loaded.
	if base.get("definitions", []).empty():
		_clear_form()
		remove_item_button.disabled = true
		_size_items_list()
		_refresh_empty_hint()
		filling = false
		return
	if chosen == null:
		chosen = root.get_children()
	chosen.select(0)
	_populate(_definition_for(str(chosen.get_metadata(0))))
	remove_item_button.disabled = false
	_size_items_list()
	_refresh_empty_hint()
	filling = false


func _clear_items_list() -> void:
	items_list.clear()


#FUNCTION: List sizing
#Notes: The tree's fit test measures its own content as the panel inset, one
#	row separation for the hidden root, and a pitch per row; the page it fits
#	against is the height less its column-title row and the room it reserves for
#	the horizontal scrollbar. Measure those pieces once, with throwaway items.
#	The list then shows as many rows as it holds, up to five; with more, the tree
#	scrolls on its own. An empty file shows just the header, with a line under it
#	saying so.
func _measure_items_list() -> void:
	var root = items_list.create_item()
	var first = items_list.create_item(root)
	var second = items_list.create_item(root)
	list_row_pitch = int(items_list.get_item_area_rect(second).position.y) - int(items_list.get_item_area_rect(first).position.y)
	list_bg_offset = int(items_list.get_stylebox("bg").get_offset().y)
	list_vseparation = int(items_list.get_constant("vseparation"))
	list_title_height = int(items_list.get_font("font").get_height())
	list_title_height += int(items_list.get_stylebox("title_button_normal").get_minimum_size().y)
	_clear_items_list()


func _size_items_list() -> void:
	var count = base.get("definitions", []).size()
	if count > MAX_VISIBLE_ITEMS:
		# Past five rows the list is a five row window: it stops at the boundary
		# where the sixth row would begin, so the tree scrolls for the rest. The
		# fit below would otherwise show that sixth row too, because the tree
		# draws to its rect while its fit test keeps room for the horizontal bar.
		var window_height = list_title_height + list_row_pitch * MAX_VISIBLE_ITEMS
		items_list.rect_min_size = Vector2(0, window_height)
		return
	var height = list_bg_offset + list_vseparation
	height += list_row_pitch * count + list_title_height + LIST_SCROLLBAR_ROOM
	items_list.rect_min_size = Vector2(0, height)


func _refresh_empty_hint() -> void:
	# A file that did not load says so here rather than counting as "no items":
	# it may well hold items, and Add is not the way to fix it.
	if not load_errors.empty():
		empty_label.text = "This items file could not be read - see the status line"
		empty_label.visible = true
		return
	empty_label.text = "No items yet - press Add to make one"
	empty_label.visible = base.get("definitions", []).empty()


func _definition_for(id: String) -> Dictionary:
	for definition in base.get("definitions", []):
		if str(definition.get("id", "")) == id:
			return definition
	return {}


func _on_item_selected() -> void:
	if filling:
		return
	var row = items_list.get_selected()
	if row == null:
		return
	_commit_form(_form_definition([]))
	_populate(_definition_for(str(row.get_metadata(0))))
	remove_item_button.disabled = false
	_set_status("Editing " + str(row.get_metadata(0)))


#FUNCTION: Add and remove
#Notes: Both work on the file held in memory; Save is what writes it, so an
#	item removed by mistake is still there until the commit row is used.
func _on_add_item() -> void:
	_commit_form(_form_definition([]))
	_clear_form()
	var selected = items_list.get_selected()
	if selected != null:
		selected.deselect(0)
	remove_item_button.disabled = true
	loaded_id = ""
	id_edit.grab_focus()
	_set_status("New item - give it a tag and a name, then Save")


func _on_remove_item() -> void:
	var row = items_list.get_selected()
	if row == null:
		return
	var id = str(row.get_metadata(0))
	var placements = _placements_of(id)
	if not placements.empty():
		_set_status("Cannot remove %s: %d placement(s) still place it" % [id, placements.size()])
		return
	var definitions = base.get("definitions", [])
	for i in range(definitions.size()):
		if str(definitions[i].get("id", "")) == id:
			definitions.remove(i)
			break
	loaded_id = ""
	_clear_form()
	_fill_list()
	_mark_modified()
	_set_status("Removed %s - press Save to write it" % id)


#FUNCTION: Placements
#Notes: A provision places an item by tag, so removing or renaming the last
#	definition with that tag would leave the file unable to load. The list of
#	placements is walked first and the change is refused while any exist.
func _placements_of(id: String) -> Array:
	var found = []
	for provision in base.get("provisions", []):
		if typeof(provision) == TYPE_DICTIONARY:
			_collect_placements(provision.get("items", []), id, found)
	return found


func _collect_placements(items: Array, id: String, found: Array) -> void:
	for item in items:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		if str(item.get("id", "")) == id:
			found.append(item)
		_collect_placements(item.get("contents", []), id, found)


func _populate(definition: Dictionary) -> void:
	populating = true
	loaded_id = str(definition.get("id", ""))
	loaded_record = definition.duplicate(true)
	id_edit.text = loaded_id

	var name = definition.get("name", {})
	name_edit.text = str(name.get("default", ""))

	var description = definition.get("description", {})
	desc_edit.text = str(description.get("default", ""))

	# Fold the two override arrays into one record per genre, one record each.
	var records = []
	for entry in name.get("overrides", []):
		for genre in entry.get("genre", []):
			records.append({
				"genre": str(genre),
				"name": str(entry.get("value", "")),
				"description": ""
			})
	for entry in description.get("overrides", []):
		for genre in entry.get("genre", []):
			var found = false
			for record in records:
				if record["genre"] == str(genre):
					record["description"] = str(entry.get("value", ""))
					found = true
					break
			if not found:
				records.append({
					"genre": str(genre),
					"name": "",
					"description": str(entry.get("value", ""))
				})

	extra_genres = []
	for record in records:
		if not GENRES.has(record["genre"]) and not extra_genres.has(record["genre"]):
			extra_genres.append(record["genre"])

	_clear_cards()
	for record in records:
		_add_card(record)

	_clear_use_cards()
	for use in definition.get("uses", []):
		if typeof(use) == TYPE_DICTIONARY:
			_add_use_card(use)

	var aspects = definition.get("aspects", {})
	weapon_check.pressed = aspects.has("weapon")
	damage_edit.text = ""
	ranged_check.pressed = false
	max_range_spin.value = 0
	if aspects.has("weapon"):
		var weapon = aspects["weapon"]
		damage_edit.text = str(weapon.get("damage", {}).get("raw", ""))
		if weapon.has("range"):
			ranged_check.pressed = true
			if weapon["range"].has("max_range"):
				max_range_spin.value = int(weapon["range"]["max_range"])

	equip_check.pressed = aspects.has("equip")
	slot_option.select(0)
	if aspects.has("equip"):
		_select_slot(str(aspects["equip"].get("slot", "")))

	container_check.pressed = aspects.has("container")
	slots_spin.value = 1
	if aspects.has("container"):
		slots_spin.value = int(aspects["container"].get("slots", 1))

	charges_check.pressed = aspects.has("charges")
	charges_spin.value = 1
	if aspects.has("charges"):
		charges_spin.value = int(aspects["charges"].get("max", 1))

	_refresh_aspect_rows()
	populating = false


func _clear_form() -> void:
	populating = true
	loaded_record = {}
	id_edit.text = ""
	name_edit.text = ""
	desc_edit.text = ""
	extra_genres = []
	_clear_cards()
	_clear_use_cards()
	weapon_check.pressed = false
	damage_edit.text = ""
	ranged_check.pressed = false
	max_range_spin.value = 0
	equip_check.pressed = false
	slot_option.select(0)
	container_check.pressed = false
	slots_spin.value = 1
	charges_check.pressed = false
	charges_spin.value = 1
	_refresh_aspect_rows()
	populating = false


func _genre_names() -> Array:
	var names = []
	for genre in GENRES:
		names.append(genre)
	for genre in extra_genres:
		if not names.has(genre):
			names.append(genre)
	return names


func _clear_cards() -> void:
	for card in overrides_container.get_children():
		overrides_container.remove_child(card)
		card.queue_free()


func _add_card(record: Dictionary) -> void:
	var card = OverrideCard.instance()
	overrides_container.add_child(card)
	card.connect("remove_requested", self, "_on_card_remove")
	card.genre_option.connect("item_selected", self, "_on_field_changed")
	card.name_edit.connect("text_changed", self, "_on_field_changed")
	card.desc_edit.connect("text_changed", self, "_on_field_changed")
	card.set_genres(_genre_names())
	card.load_record(record)


func _on_add_override() -> void:
	_add_card({"genre": "", "name": "", "description": ""})
	_mark_modified()


#FUNCTION: Card removal
#Notes: A card asks to be removed from inside its own Remove button's signal, so
#	it is queued, not freed at once: Godot refuses to free the object that is
#	emitting, and a refused free leaves the card orphaned outside the tree.
func _on_card_remove(card) -> void:
	overrides_container.remove_child(card)
	card.queue_free()
	_mark_modified()


func _clear_use_cards() -> void:
	for card in uses_container.get_children():
		uses_container.remove_child(card)
		card.queue_free()


func _add_use_card(use: Dictionary) -> void:
	var card = UseCard.instance()
	uses_container.add_child(card)
	card.connect("remove_requested", self, "_on_use_card_remove")
	card.verb_edit.connect("text_changed", self, "_on_field_changed")
	card.success_edit.connect("text_changed", self, "_on_field_changed")
	card.load_use(use)


func _on_add_use() -> void:
	_add_use_card({})
	_mark_modified()


func _on_use_card_remove(card) -> void:
	uses_container.remove_child(card)
	card.queue_free()
	_mark_modified()


func _select_slot(slot: String) -> void:
	for i in range(slot_option.get_item_count()):
		if slot_option.get_item_text(i) == slot:
			slot_option.select(i)
			return


func _collect_overrides(errors: Array) -> Array:
	var records = []
	var seen = {}
	for card in overrides_container.get_children():
		var record = card.record()
		var genre = record["genre"]
		if genre == "":
			errors.append("every genre override needs a genre")
			continue
		if seen.has(genre):
			errors.append("two genre overrides use %s" % genre)
			continue
		seen[genre] = true
		if record["name"] == "" and record["description"] == "":
			errors.append("the %s override needs a name or a description" % genre)
			continue
		records.append(record)
	return records


func _collect_uses(errors: Array) -> Array:
	var uses = []
	var seen = {}
	for card in uses_container.get_children():
		var use = card.record()
		var verb = str(use.get("id", ""))
		if verb == "":
			errors.append("every use needs a verb")
			continue
		if seen.has(verb):
			errors.append("two uses share the verb %s" % verb)
			continue
		seen[verb] = true
		uses.append(use)
	return uses


func _on_save() -> bool:
	var errors = []

	var path = path_edit.text.strip_edges()
	if path == "":
		errors.append("the items file path is required")
	elif path != loaded_path:
		errors.append("the path changed - press Reload before saving")

	var definition = _form_definition(errors)
	var id = str(definition.get("id", ""))

	if not errors.empty():
		_show_errors(errors)
		return false

	_commit_form(definition)

	var doc = base.duplicate(true)
	var saved = api.save_path(loaded_path, base, revision, doc, ["definitions"])
	if not saved.ok:
		_show_errors(saved.errors)
		return false

	_reload_items(id)
	var note = " (merged with another writer)" if saved.merged else ""
	_set_status("Saved %s - %d definition(s)%s" % [loaded_path, base["definitions"].size(), note])
	return true


#FUNCTION: Form
#Notes: The form as one definition. Errors are collected into the caller's
#	array; the record is built anyway, so a form that is not ready to save can
#	still be kept in memory when the list moves on to another item.
func _form_definition(errors: Array) -> Dictionary:
	var id = id_edit.text.strip_edges().to_lower()
	if id == "":
		errors.append("item tag is required")
	var display_name = name_edit.text.strip_edges()
	if display_name == "":
		errors.append("name is required")
	var overrides = _collect_overrides(errors)
	var uses = _collect_uses(errors)
	if weapon_check.pressed and damage_edit.text.strip_edges() == "":
		errors.append("a weapon needs damage dice")
	var max_range = int(max_range_spin.value) if ranged_check.pressed else 0
	var slots = int(slots_spin.value) if container_check.pressed else 0
	var charges = int(charges_spin.value) if charges_check.pressed else 0
	return _build_definition(id, display_name, overrides, uses, max_range, slots, charges, loaded_record)


#FUNCTION: Commit
#Notes: Keeps the form's record in the document held in memory, replacing by
#	tag. A tag that was changed on a loaded item is a rename: the old record
#	goes with it. Nothing here touches the file; that is Save's job.
func _commit_form(definition: Dictionary) -> void:
	var id = str(definition.get("id", ""))
	if id == "" or str(definition.get("name", {}).get("default", "")) == "":
		return
	var definitions = base.get("definitions", [])
	if typeof(definitions) != TYPE_ARRAY:
		return
	for i in range(definitions.size()):
		if typeof(definitions[i]) == TYPE_DICTIONARY and str(definitions[i].get("id", "")) == id:
			definitions[i] = definition
			loaded_id = id
			return
	if loaded_id != "" and loaded_id != id:
		for i in range(definitions.size()):
			if str(definitions[i].get("id", "")) == loaded_id:
				definitions.remove(i)
				break
	definitions.append(definition)
	loaded_id = id


#FUNCTION: Definition
#Params: the form's values, and the record the form was filled from
#Returns: the record to keep in the file
#Notes: The form draws part of a definition, so an edit is merged onto the record
#	it was filled from rather than built from the widgets. The tag, the default
#	name and description, the four aspects the form owns and the use groups are
#	replaced; the system the item was authored in and every key the form does not
#	draw are left as they were, so editing an item cannot quietly drop them. A
#	field the form shows but has been cleared comes out of the record, and a new
#	item, which has nothing to merge onto, starts from the toolset's system.
func _build_definition(id, display_name, overrides, uses, max_range, slots, charges, base_record: Dictionary) -> Dictionary:
	var definition = base_record.duplicate(true)
	if not definition.has("system"):
		definition["system"] = SYSTEM
	definition["id"] = id

	# No genre field: a default plus one override per genre card.
	var name_overrides = []
	var description_overrides = []
	for record in overrides:
		var genre = str(record.get("genre", ""))
		if str(record.get("name", "")) != "":
			name_overrides.append({"genre": [genre], "value": str(record.get("name", ""))})
		if str(record.get("description", "")) != "":
			description_overrides.append({"genre": [genre], "value": str(record.get("description", ""))})

	var name = {"default": display_name}
	if not name_overrides.empty():
		name["overrides"] = name_overrides
	definition["name"] = name

	var desc_text = desc_edit.text.strip_edges()
	if desc_text != "" or not description_overrides.empty():
		var description = {"default": desc_text}
		if not description_overrides.empty():
			description["overrides"] = description_overrides
		definition["description"] = description
	else:
		# Cleared in the form, so it does not stay behind in the record.
		definition.erase("description")

	# The form owns these four. Replacing them in place keeps the order the
	# record had, and any other aspect - plot, scripts - is untouched.
	var aspect_values = {}
	if weapon_check.pressed:
		var weapon = {
			"damage": {"raw": damage_edit.text.strip_edges(), "backend": null}
		}
		if ranged_check.pressed:
			var reach = {"type": "ranged"}
			if max_range > 0:
				reach["max_range"] = max_range
			weapon["range"] = reach
		aspect_values["weapon"] = weapon
	if equip_check.pressed:
		aspect_values["equip"] = {"slot": slot_option.get_item_text(slot_option.get_selected())}
	if container_check.pressed:
		aspect_values["container"] = {"slots": slots}
	if charges_check.pressed:
		aspect_values["charges"] = {"max": charges}

	var aspects = definition.get("aspects", {})
	if typeof(aspects) != TYPE_DICTIONARY:
		aspects = {}
	for key in FORM_ASPECTS:
		if aspect_values.has(key):
			aspects[key] = aspect_values[key]
		else:
			aspects.erase(key)
	if aspects.empty():
		definition.erase("aspects")
	else:
		definition["aspects"] = aspects

	if uses.empty():
		definition.erase("uses")
	else:
		definition["uses"] = uses

	return definition


func _show_errors(errors: Array, prefix := "Not saved: ") -> void:
	var parts = []
	for line in errors:
		parts.append(str(line))
	_write_status(prefix + PoolStringArray(parts).join(" | "))


func _set_status(text: String) -> void:
	_write_status(text)


#FUNCTION: Status line
#Notes: The bar is one line tall, so a long message is clipped at its edge. The
#	whole message is kept as a tooltip, so nothing becomes unreadable.
func _write_status(text: String) -> void:
	status_label.text = text
	status_label.hint_tooltip = text