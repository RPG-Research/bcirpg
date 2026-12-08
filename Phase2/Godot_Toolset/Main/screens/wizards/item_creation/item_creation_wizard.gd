#ITEM CREATION WIZARD:
#	Authoring form for an item definition. Writes a per-module companion through
#	ItemDocument, so the record is validated and a stale revision cannot clobber
#	another writer's section.
#	An item has no genre field. It has a default name and description, plus any
#	number of genre overrides, each drawn as its own card.
#	Uses are a list too: one card per use, each with a verb and its success text.
#	A use card keeps the keys the form does not show, so editing never loses them.
#	The commit row and the status line sit outside the scrolling form, so Save is
#	always reachable. The row is one line tall: the buttons keep the height the
#	theme gives them and the status is a single line that clips rather than
#	wrapping, with the whole message kept as its tooltip.
#	Aspect rows stay in place and grey out rather than vanish,
#	and the numeric fields are spin boxes, so a bad number cannot be typed.
#	The file is read on open and when Reload is pressed.
#	Deliberately absent in v1: per-use gates, resolution beyond auto, failure and
#	empty texts, skill gates, economy, and placement.

extends Control

const ItemDocument = preload("res://middleware/items/ItemDocument.gd")
const OverrideCard = preload("res://screens/wizards/item_creation/genre_override_card.tscn")
const UseCard = preload("res://screens/wizards/item_creation/use_card.tscn")

const SYSTEM := "OPEND6"
# What the panel would like to open at, the smallest it can be dragged to before
# the form starts scrolling instead, and the room the panel's own chrome (the
# title bar above its rect and the status bar over its bottom edge) takes up.
const OPEN_SIZE := Vector2(760, 620)
const MIN_SIZE := Vector2(430, 320)
const FRAME_ALLOWANCE := Vector2(30, 40)
# Snapshot of GENRES in the game's _userFiles/GAL_test.json. The toolset has no
# copy of that file, so this is the canonical list at the time of writing.
const GENRES := ["FANTASY", "SCIENCE_FICTION", "MYSTERY"]

var api = ItemDocument.new()
var base = {}
var revision = ""
var loaded_path = ""
var extra_genres = []

onready var items_option = get_node("Scroll/VBox/ItemsRow/ItemsOption")
onready var reload_button = get_node("Scroll/VBox/ItemsRow/ReloadButton")
onready var path_edit = get_node("Scroll/VBox/PathRow/PathEdit")
onready var id_edit = get_node("Scroll/VBox/IdRow/IdEdit")
onready var name_edit = get_node("Scroll/VBox/NameRow/NameEdit")
onready var desc_edit = get_node("Scroll/VBox/DescRow/DescEdit")

onready var overrides_container = get_node("Scroll/VBox/OverridesContainer")
onready var add_override_button = get_node("Scroll/VBox/OverridesHeader/AddOverrideButton")

onready var weapon_check = get_node("Scroll/VBox/WeaponCheck")
onready var weapon_fields = get_node("Scroll/VBox/WeaponFields")
onready var damage_edit = get_node("Scroll/VBox/WeaponFields/DamageEdit")
onready var ranged_check = get_node("Scroll/VBox/WeaponFields/RangedCheck")
onready var max_range_spin = get_node("Scroll/VBox/WeaponFields/MaxRangeSpin")

onready var equip_check = get_node("Scroll/VBox/EquipCheck")
onready var equip_fields = get_node("Scroll/VBox/EquipFields")
onready var slot_option = get_node("Scroll/VBox/EquipFields/SlotOption")

onready var container_check = get_node("Scroll/VBox/ContainerCheck")
onready var container_fields = get_node("Scroll/VBox/ContainerFields")
onready var slots_spin = get_node("Scroll/VBox/ContainerFields/SlotsSpin")

onready var charges_check = get_node("Scroll/VBox/ChargesCheck")
onready var charges_fields = get_node("Scroll/VBox/ChargesFields")
onready var charges_spin = get_node("Scroll/VBox/ChargesFields/ChargesSpin")

onready var uses_container = get_node("Scroll/VBox/UsesContainer")
onready var add_use_button = get_node("Scroll/VBox/UsesHeader/AddUseButton")

onready var status_label = get_node("StatusBar/CommitRow/StatusLabel")
onready var save_button = get_node("StatusBar/CommitRow/SaveButton")
onready var close_button = get_node("StatusBar/CommitRow/CloseButton")


func _ready() -> void:
	for slot in ["hand", "body", "head", "finger"]:
		slot_option.add_item(slot)
	slot_option.select(0)
	save_button.connect("pressed", self, "_on_save")
	close_button.connect("pressed", self, "_on_close")
	reload_button.connect("pressed", self, "_reload_items")
	add_override_button.connect("pressed", self, "_on_add_override")
	add_use_button.connect("pressed", self, "_on_add_use")
	items_option.connect("item_selected", self, "_on_item_selected")
	path_edit.connect("text_entered", self, "_on_path_entered")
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
	if window != null:
		window.queue_free()


#FUNCTION: Aspect rows
#Notes: A row stays where it is and greys out when its checkbox is off, so the
#	form does not jump and the fields stay discoverable.
func _on_aspect_toggled(_pressed: bool) -> void:
	_refresh_aspect_rows()


func _refresh_aspect_rows() -> void:
	_set_row_enabled(weapon_fields, weapon_check.pressed)
	_set_row_enabled(equip_fields, equip_check.pressed)
	_set_row_enabled(container_fields, container_check.pressed)
	_set_row_enabled(charges_fields, charges_check.pressed)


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


func _reload_items(select_id = "") -> void:
	var path = path_edit.text.strip_edges()
	if path == "":
		_set_status("")
		return
	var loaded = api.load_path(path)
	base = loaded.doc
	revision = loaded.revision
	loaded_path = path
	_clear_items_option()
	if not loaded.ok:
		_show_errors(loaded.errors)
		return
	var definitions = loaded.doc["definitions"]
	for definition in definitions:
		items_option.add_item(str(definition.get("id", "")))
	if definitions.size() == 0:
		_clear_form()
		_set_status("No items in %s" % path)
		return
	var chosen = 0
	for i in range(definitions.size()):
		if str(definitions[i].get("id", "")) == select_id:
			chosen = i
	items_option.select(chosen)
	_populate(definitions[chosen])
	_set_status("Loaded %d item(s) from %s" % [definitions.size(), path])


func _on_item_selected(index: int) -> void:
	var id = items_option.get_item_text(index)
	for definition in base.get("definitions", []):
		if str(definition.get("id", "")) == id:
			_populate(definition)
			return


func _populate(definition: Dictionary) -> void:
	id_edit.text = str(definition.get("id", ""))

	var name = definition.get("name", {})
	name_edit.text = str(name.get("default", ""))

	var description = definition.get("description", {})
	desc_edit.text = str(description.get("default", ""))

	# Fold the two override arrays into one record per genre, one card each.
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


func _clear_form() -> void:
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


func _clear_items_option() -> void:
	while items_option.get_item_count() > 0:
		items_option.remove_item(items_option.get_item_count() - 1)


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
		card.free()


func _add_card(record: Dictionary) -> void:
	var card = OverrideCard.instance()
	overrides_container.add_child(card)
	card.connect("remove_requested", self, "_on_card_remove")
	card.set_genres(_genre_names())
	card.load_record(record)


func _on_add_override() -> void:
	_add_card({"genre": "", "name": "", "description": ""})


func _on_card_remove(card) -> void:
	overrides_container.remove_child(card)
	card.free()


func _clear_use_cards() -> void:
	for card in uses_container.get_children():
		uses_container.remove_child(card)
		card.free()


func _add_use_card(use: Dictionary) -> void:
	var card = UseCard.instance()
	uses_container.add_child(card)
	card.connect("remove_requested", self, "_on_use_card_remove")
	card.load_use(use)


func _on_add_use() -> void:
	_add_use_card({})


func _on_use_card_remove(card) -> void:
	uses_container.remove_child(card)
	card.free()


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


func _on_save() -> void:
	var errors = []

	var path = path_edit.text.strip_edges()
	if path == "":
		errors.append("companion path is required")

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

	if not errors.empty():
		_show_errors(errors)
		return

	var max_range = int(max_range_spin.value) if ranged_check.pressed else 0
	var slots = int(slots_spin.value) if container_check.pressed else 0
	var charges = int(charges_spin.value) if charges_check.pressed else 0

	var loaded = api.load_path(path)
	if not loaded.ok:
		_show_errors(loaded.errors)
		return
	base = loaded.doc
	revision = loaded.revision
	loaded_path = path

	var doc = base.duplicate(true)
	var definition = _build_definition(id, display_name, overrides, uses, max_range, slots, charges)
	var definitions = doc["definitions"]
	var replaced = false
	for i in range(definitions.size()):
		if typeof(definitions[i]) == TYPE_DICTIONARY and definitions[i].get("id", "") == id:
			definitions[i] = definition
			replaced = true
			break
	if not replaced:
		definitions.append(definition)

	var saved = api.save_path(path, base, revision, doc, ["definitions"])
	if not saved.ok:
		_show_errors(saved.errors)
		return

	_reload_items(id)
	var note = " (merged with another writer)" if saved.merged else ""
	_set_status("Saved %s - %d definition(s)%s" % [path, base["definitions"].size(), note])


func _build_definition(id, display_name, overrides, uses, max_range, slots, charges) -> Dictionary:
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

	var definition = {
		"id": id,
		"system": SYSTEM,
		"name": name,
	}

	var desc_text = desc_edit.text.strip_edges()
	if desc_text != "" or not description_overrides.empty():
		var description = {"default": desc_text}
		if not description_overrides.empty():
			description["overrides"] = description_overrides
		definition["description"] = description

	var aspects = {}
	if weapon_check.pressed:
		var weapon = {
			"damage": {"raw": damage_edit.text.strip_edges(), "backend": null}
		}
		if ranged_check.pressed:
			var reach = {"type": "ranged"}
			if max_range > 0:
				reach["max_range"] = max_range
			weapon["range"] = reach
		aspects["weapon"] = weapon
	if equip_check.pressed:
		aspects["equip"] = {"slot": slot_option.get_item_text(slot_option.get_selected())}
	if container_check.pressed:
		aspects["container"] = {"slots": slots}
	if charges_check.pressed:
		aspects["charges"] = {"max": charges}
	if not aspects.empty():
		definition["aspects"] = aspects

	if not uses.empty():
		definition["uses"] = uses

	return definition


func _show_errors(errors: Array) -> void:
	var parts = []
	for line in errors:
		parts.append(str(line))
	_write_status("Not saved: " + PoolStringArray(parts).join(" | "))


func _set_status(text: String) -> void:
	_write_status(text)


#FUNCTION: Status line
#Notes: The bar is one line tall, so a long message is clipped at its edge. The
#	whole message is kept as a tooltip, so nothing becomes unreadable.
func _write_status(text: String) -> void:
	status_label.text = text
	status_label.hint_tooltip = text