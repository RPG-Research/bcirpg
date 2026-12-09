#ITEM FORM:
#	The detail pane of the item editor: one definition in a set of fields, drawn
#	in groups that stay in place and grey out rather than vanish.
#	The form draws part of a definition, so it keeps the record it was filled
#	from and merges the fields it owns onto it: the system the item was authored
#	in and every key the form has no widget for survive an edit, and a field the
#	author clears comes out of the record. It says when a field changes; the
#	wizard owns the document, the list and the file.

extends MarginContainer

# Emitted when a field or a switch changes, never while the form is being filled.
signal changed

const OverrideCard = preload("res://screens/wizards/item_creation/genre_override_card.tscn")
const UseCard = preload("res://screens/wizards/item_creation/use_card.tscn")
const CardGroup = preload("res://user_interface/card_group.gd")

const SYSTEM := "OPEND6"
# The aspects the form draws and therefore owns: an edit replaces these and
# leaves any other aspect the record carries as it was.
const FORM_ASPECTS := ["weapon", "equip", "container", "charges"]
# Snapshot of GENRES in the game's _userFiles/GAL_test.json. The toolset has no
# copy of that file, so this is the canonical list at the time of writing.
const GENRES := ["FANTASY", "SCIENCE_FICTION", "MYSTERY"]
# The slots an item can be worn in, in the order the form offers them.
const SLOTS := ["hand", "body", "head", "finger"]

# Genres the file used that the built-in list does not know, kept so a card can
# offer them as well.
var extra_genres = []
# The record the form was filled from, as loaded. The form only shows part of a
# record, so an edit is merged onto this rather than built from the widgets.
# Empty while the form holds an item that is not in the file yet.
var loaded_record = {}
# Set while the form is being filled, so a fill is not read as an edit.
var populating = false
# The two columns of cards. Which cards are there, and what a card going does, is
# the group's; what one is filled with, and which of its fields is an edit, is the
# form's, because the genres it offers are the form's to know.
var override_cards = null
var use_cards = null

onready var id_edit = get_node("Rows/IdRow/IdEdit")
onready var name_edit = get_node("Rows/NameRow/NameEdit")
onready var desc_edit = get_node("Rows/DescRow/DescEdit")

onready var overrides_container = get_node("Rows/OverridesContainer")
onready var add_override_button = get_node("Rows/OverridesHeader/AddOverrideButton")

onready var weapon_check = get_node("Rows/WeaponCheck")
onready var weapon_fields = get_node("Rows/WeaponFields")
onready var damage_edit = get_node("Rows/WeaponFields/DamageEdit")
onready var ranged_check = get_node("Rows/WeaponFields/RangedCheck")
onready var range_label = get_node("Rows/WeaponFields/RangeLabel")
onready var max_range_spin = get_node("Rows/WeaponFields/MaxRangeSpin")

onready var equip_check = get_node("Rows/EquipCheck")
onready var equip_fields = get_node("Rows/EquipFields")
onready var slot_option = get_node("Rows/EquipFields/SlotOption")

onready var container_check = get_node("Rows/ContainerCheck")
onready var container_fields = get_node("Rows/ContainerFields")
onready var slots_spin = get_node("Rows/ContainerFields/SlotsSpin")

onready var charges_check = get_node("Rows/ChargesCheck")
onready var charges_fields = get_node("Rows/ChargesFields")
onready var charges_spin = get_node("Rows/ChargesFields/ChargesSpin")

onready var uses_container = get_node("Rows/UsesContainer")
onready var add_use_button = get_node("Rows/UsesHeader/AddUseButton")


func _ready() -> void:
	for slot in SLOTS:
		slot_option.add_item(slot)
	slot_option.select(0)
	add_override_button.connect("pressed", self, "_on_add_override")
	add_use_button.connect("pressed", self, "_on_add_use")
	override_cards = CardGroup.new(OverrideCard, overrides_container)
	override_cards.connect("removed", self, "_on_changed")
	use_cards = CardGroup.new(UseCard, uses_container)
	use_cards.connect("removed", self, "_on_changed")
	for field in [id_edit, name_edit, desc_edit, damage_edit]:
		field.connect("text_changed", self, "_on_changed")
	max_range_spin.connect("value_changed", self, "_on_changed")
	slot_option.connect("item_selected", self, "_on_changed")
	slots_spin.connect("value_changed", self, "_on_changed")
	charges_spin.connect("value_changed", self, "_on_changed")
	for switch in [weapon_check, equip_check, container_check, charges_check, ranged_check]:
		switch.connect("toggled", self, "_on_switch_toggled")
	_refresh_aspect_rows()


#FUNCTION: Changed
#Notes: One place for the form to say a field was touched, so a fill can be kept
#	from reading as an edit.
func _on_changed(_value = null) -> void:
	if populating:
		return
	emit_signal("changed")


func _on_switch_toggled(_pressed: bool) -> void:
	_refresh_aspect_rows()
	_on_changed()


# Puts the cursor on the tag, which is the first thing a new item needs.
func focus_tag() -> void:
	id_edit.grab_focus()


func populate(definition: Dictionary) -> void:
	populating = true
	loaded_record = definition.duplicate(true)
	id_edit.text = str(definition.get("id", ""))

	var name = definition.get("name", {})
	name_edit.text = str(name.get("default", ""))

	var description = definition.get("description", {})
	desc_edit.text = str(description.get("default", ""))

	# Fold the two override arrays into one record per genre, one record each.
	# A genre is a string. A file written before that was settled has a list of
	# them, and reading that as a name would write the list back as a genre
	# called "[SCIENCE_FICTION]": the override comes in with no genre instead, so
	# the author picks one and Save refuses until then.
	var records = []
	for entry in name.get("overrides", []):
		records.append({
			"genre": _genre_of(entry),
			"name": str(entry.get("value", "")),
			"description": ""
		})
	for entry in description.get("overrides", []):
		var genre = _genre_of(entry)
		var found = false
		for record in records:
			if record["genre"] == genre:
				record["description"] = str(entry.get("value", ""))
				found = true
				break
		if not found:
			records.append({
				"genre": genre,
				"name": "",
				"description": str(entry.get("value", ""))
			})

	extra_genres = []
	for record in records:
		if not GENRES.has(record["genre"]) and not extra_genres.has(record["genre"]):
			extra_genres.append(record["genre"])

	override_cards.clear()
	for record in records:
		_add_override_card(record)

	use_cards.clear()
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


func clear() -> void:
	populating = true
	loaded_record = {}
	id_edit.text = ""
	name_edit.text = ""
	desc_edit.text = ""
	extra_genres = []
	override_cards.clear()
	use_cards.clear()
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


func _genre_of(override: Dictionary) -> String:
	var genre = override.get("genre", "")
	if typeof(genre) != TYPE_STRING:
		return ""
	return str(genre)


func _genre_names() -> Array:
	var names = []
	for genre in GENRES:
		names.append(genre)
	for genre in extra_genres:
		if not names.has(genre):
			names.append(genre)
	return names


#FUNCTION: The two kinds of card
#Notes: A card is made, cleared and taken out by its group; what one is filled
#	with, and which of its fields counts as an edit, is the form's to say. The
#	genre list is the form's too, so a new override card offers it.
func _add_override_card(record: Dictionary) -> void:
	var card = override_cards.add()
	card.genre_option.connect("item_selected", self, "_on_changed")
	card.name_edit.connect("text_changed", self, "_on_changed")
	card.desc_edit.connect("text_changed", self, "_on_changed")
	card.set_genres(_genre_names())
	card.load_record(record)


func _add_use_card(use: Dictionary) -> void:
	var card = use_cards.add()
	card.verb_edit.connect("text_changed", self, "_on_changed")
	card.success_edit.connect("text_changed", self, "_on_changed")
	card.load_use(use)


func _on_add_override() -> void:
	_add_override_card({"genre": "", "name": "", "description": ""})
	_on_changed()


func _on_add_use() -> void:
	_add_use_card({})
	_on_changed()


func _select_slot(slot: String) -> void:
	for i in range(slot_option.get_item_count()):
		if slot_option.get_item_text(i) == slot:
			slot_option.select(i)
			return


func _collect_overrides(errors: Array) -> Array:
	var records = []
	var seen = {}
	for card in override_cards.cards():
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
	for card in use_cards.cards():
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


func record(errors: Array) -> Dictionary:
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
			name_overrides.append({"genre": genre, "value": str(record.get("name", ""))})
		if str(record.get("description", "")) != "":
			description_overrides.append({"genre": genre, "value": str(record.get("description", ""))})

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
