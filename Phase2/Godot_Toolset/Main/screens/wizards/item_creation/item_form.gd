#ITEM FORM:
#	The detail pane of the item editor: one definition in a set of fields, drawn
#	in groups that stay in place and grey out rather than vanish.
#	The form draws part of a definition, so it keeps the record it was filled
#	from and merges the fields it owns onto it: every key the form has no widget
#	for survives an edit - an older file's own system key, the parts of a drawn
#	aspect the form does not show such as a refusal's per-genre words or a charge
#	pool's recharge - and a field the author clears comes out of the record. It
#	says when a field changes; the wizard owns the document, the list and the
#	file. The game system is not here: it belongs to the module, and the wizard
#	sets it once for the file.
#	What a level is drawn as, and why: the author's own notation in the text
#	field, and the number the game reads in the spin box beside it. The two are
#	one field, so both are written; a scale that is not decided yet (#122) leaves
#	the number null rather than 0, and 0 in a spin box means no number.

extends MarginContainer

# Emitted when a field or a switch changes, never while the form is being filled.
signal changed

const OverrideCard = preload("res://screens/wizards/item_creation/genre_override_card.tscn")
const UseCard = preload("res://screens/wizards/item_creation/use_card.tscn")
const CardGroup = preload("res://user_interface/card_group.gd")
# The genre names a card offers. The toolset's own list, kept beside the game
# systems rather than as a constant in this form: a list a widget holds is one no
# other reader of the same names can spell.
const GameGenres = preload("res://middleware/genres/GameGenres.gd")
# The slots an item can be worn in, for the same reason: the names are the
# toolset's, and a card that offers them does not get to spell them differently.
const EquipSlots = preload("res://middleware/slots/EquipSlots.gd")
# And how far a weapon reaches, for the same reason again.
const WeaponRanges = preload("res://middleware/ranges/WeaponRanges.gd")
const Ids = preload("res://middleware/module/Ids.gd")
const RowState = preload("res://user_interface/row_state.gd")

# What a picker offers above the ranges: a weapon that states none. Not a range
# of its own - a weapon whose reach is not written keeps no `range` key at all.
const NO_RANGE := "(none)"

# The three numbers the economy block holds. The schema registers each as an int
# and settles no unit for any of them yet (#120), so they are read and written as
# plain numbers here.
const ECONOMY_FIELDS := ["cost", "weight", "resale_value"]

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
# form's - and so is which genres a card offers, since the file's own are read
# with the record being filled.
var override_cards = null
var use_cards = null
# What the tag row is checked against as the author types: the tag the form was
# filled from (not a duplicate of itself) and the tags the section holds. The
# mark beside the row is early news; the document refuses the same tags when the
# window keeps it.
var id_own := ""
var id_taken := []
var id_mark = null

onready var id_edit = get_node("Rows/IdRow/IdEdit")
onready var stackable_check = get_node("Rows/StackableCheck")
onready var name_edit = get_node("Rows/NameRow/NameEdit")
onready var desc_edit = get_node("Rows/DescRow/DescEdit")

onready var overrides_container = get_node("Rows/OverridesContainer")
onready var add_override_button = get_node("Rows/OverridesHeader/AddOverrideButton")

onready var weapon_check = get_node("Rows/WeaponCheck")
onready var weapon_fields = get_node("Rows/WeaponFields")
onready var damage_edit = get_node("Rows/WeaponFields/DamageEdit")
onready var damage_backend_spin = get_node("Rows/WeaponFields/DamageBackendSpin")
onready var range_row = get_node("Rows/RangeRow")
onready var range_option = get_node("Rows/RangeRow/RangeOption")
onready var range_label = get_node("Rows/RangeRow/RangeLabel")
onready var max_range_spin = get_node("Rows/RangeRow/MaxRangeSpin")
onready var damage_mod_row = get_node("Rows/DamageModRow")
onready var damage_mod_spin = get_node("Rows/DamageModRow/DamageModSpin")

onready var equip_check = get_node("Rows/EquipCheck")
onready var equip_fields = get_node("Rows/EquipFields")
onready var slot_option = get_node("Rows/EquipFields/SlotOption")
onready var defense_row = get_node("Rows/DefenseRow")
onready var defense_edit = get_node("Rows/DefenseRow/DefenseEdit")
onready var defense_backend_spin = get_node("Rows/DefenseRow/DefenseBackendSpin")

onready var container_check = get_node("Rows/ContainerCheck")
onready var container_fields = get_node("Rows/ContainerFields")
onready var slots_spin = get_node("Rows/ContainerFields/SlotsSpin")

onready var charges_check = get_node("Rows/ChargesCheck")
onready var charges_fields = get_node("Rows/ChargesFields")
onready var charges_spin = get_node("Rows/ChargesFields/ChargesSpin")

onready var plot_check = get_node("Rows/PlotCheck")

onready var breakable_check = get_node("Rows/BreakableCheck")
onready var breakable_fields = get_node("Rows/BreakableFields")
onready var hit_points_spin = get_node("Rows/BreakableFields/HitPointsSpin")
onready var hardness_spin = get_node("Rows/BreakableFields/HardnessSpin")

onready var gate_check = get_node("Rows/GateCheck")
onready var gate_row = get_node("Rows/GateRow")
onready var gate_skill_edit = get_node("Rows/GateRow/GateSkillEdit")
onready var gate_level_row = get_node("Rows/GateLevelRow")
onready var gate_level_edit = get_node("Rows/GateLevelRow/GateLevelEdit")
onready var gate_level_spin = get_node("Rows/GateLevelRow/GateLevelSpin")
onready var gate_refusal_row = get_node("Rows/GateRefusalRow")
onready var gate_refusal_edit = get_node("Rows/GateRefusalRow/GateRefusalEdit")

onready var cost_spin = get_node("Rows/CostRow/CostSpin")
onready var weight_spin = get_node("Rows/WeightRow/WeightSpin")
onready var resale_spin = get_node("Rows/ResaleRow/ResaleSpin")

onready var uses_container = get_node("Rows/UsesContainer")
onready var add_use_button = get_node("Rows/UsesHeader/AddUseButton")


func _ready() -> void:
	_set_slots("")
	_set_range("")
	add_override_button.connect("pressed", self, "_on_add_override")
	add_use_button.connect("pressed", self, "_on_add_use")
	override_cards = CardGroup.new(OverrideCard, overrides_container)
	override_cards.connect("removed", self, "_on_changed")
	use_cards = CardGroup.new(UseCard, uses_container)
	use_cards.connect("removed", self, "_on_changed")
	# The tag row gets a mark beside it: what is typed is checked as it is
	# typed, so a blank or an item's tag shows before the window is kept.
	id_mark = Label.new()
	id_mark.visible = false
	id_edit.get_parent().add_child(id_mark)
	id_edit.connect("text_changed", self, "_on_id_typed")
	for field in [name_edit, desc_edit, damage_edit, defense_edit, gate_skill_edit,
			gate_level_edit, gate_refusal_edit]:
		field.connect("text_changed", self, "_on_changed")
	for spin in [max_range_spin, damage_backend_spin, damage_mod_spin, defense_backend_spin,
			slots_spin, charges_spin, hit_points_spin, hardness_spin, gate_level_spin,
			cost_spin, weight_spin, resale_spin]:
		spin.connect("value_changed", self, "_on_changed")
	slot_option.connect("item_selected", self, "_on_changed")
	range_option.connect("item_selected", self, "_on_range_picked")
	for switch in [weapon_check, equip_check, container_check, charges_check, breakable_check,
			stackable_check, plot_check, gate_check]:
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


# Picking a range decides whether a distance is asked for at all, so the row is
# redrawn the way a switch's is.
func _on_range_picked(_index: int) -> void:
	_refresh_aspect_rows()
	_on_changed()


# What the mark beside the tag says about what is typed: nothing when the tag is
# there and no other item holds it. The document refuses the same two when the
# window is kept, so the mark is early news rather than the rule. Tags are
# matched exactly: the form writes them lower case, and so do the documents.
func _check_id() -> void:
	if id_mark == null:
		return
	var typed = id_edit.text.strip_edges().to_lower()
	var problem = ""
	if typed == "":
		problem = "tag: missing or empty"
	elif Ids.held(typed, id_taken, id_own):
		problem = "tag: '%s' is already used by another item" % typed
	id_mark.text = problem
	id_mark.visible = problem != ""


func _on_id_typed(_value = null) -> void:
	_check_id()
	_on_changed()


# Puts the cursor on the tag, which is the first thing a new item needs.
func focus_tag() -> void:
	id_edit.grab_focus()


#FUNCTION: Fill the form
#Params: the definition to show, and the tags the section's other items hold
#Notes: The tag is checked against the others from the first fill onward, so a
#	rename onto one shows at once; as a new item, the form is filled with a tag
#	nobody holds and the check passes.
func populate(definition: Dictionary, taken := []) -> void:
	populating = true
	loaded_record = definition.duplicate(true)
	id_own = str(definition.get("id", ""))
	id_taken = taken
	id_edit.text = str(definition.get("id", ""))
	stackable_check.pressed = _is_true(definition.get("stackable"))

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
		if not GameGenres.has_id(record["genre"]) and not extra_genres.has(record["genre"]):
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
	damage_backend_spin.value = 0
	max_range_spin.value = 0
	if aspects.has("weapon"):
		var weapon = aspects["weapon"]
		var damage = weapon.get("damage", {})
		damage_edit.text = str(damage.get("raw", ""))
		if _is_number(damage.get("backend")):
			damage_backend_spin.value = int(damage["backend"])
		if _is_number(weapon.get("damage_modifier")):
			damage_mod_spin.value = int(weapon["damage_modifier"])
		else:
			damage_mod_spin.value = 0
		var reach = weapon.get("range", {})
		_set_range(str(reach.get("type", "")) if typeof(reach) == TYPE_DICTIONARY else "")
		if typeof(reach) == TYPE_DICTIONARY and reach.has("max_range"):
			max_range_spin.value = int(reach["max_range"])
	else:
		damage_mod_spin.value = 0
		_set_range("")

	equip_check.pressed = aspects.has("equip")
	var loaded_slot = ""
	defense_edit.text = ""
	defense_backend_spin.value = 0
	if aspects.has("equip"):
		loaded_slot = str(aspects["equip"].get("slot", ""))
		var defense = aspects["equip"].get("defense", {})
		if typeof(defense) == TYPE_DICTIONARY:
			defense_edit.text = str(defense.get("raw", ""))
			if _is_number(defense.get("backend")):
				defense_backend_spin.value = int(defense["backend"])
	_set_slots(loaded_slot)

	container_check.pressed = aspects.has("container")
	slots_spin.value = 1
	if aspects.has("container"):
		slots_spin.value = int(aspects["container"].get("slots", 1))

	charges_check.pressed = aspects.has("charges")
	charges_spin.value = 1
	if aspects.has("charges"):
		charges_spin.value = int(aspects["charges"].get("max", 1))

	plot_check.pressed = _is_true(aspects.get("plot"))

	breakable_check.pressed = aspects.has("breakable")
	hit_points_spin.value = 1
	hardness_spin.value = 0
	if aspects.has("breakable"):
		hit_points_spin.value = int(aspects["breakable"].get("hp", 1))
		hardness_spin.value = int(aspects["breakable"].get("hardness", 0))

	_fill_gate(definition.get("skill_gate", {}))
	_fill_economy(definition.get("economy", {}))

	_refresh_aspect_rows()
	_check_id()
	populating = false


func clear() -> void:
	populating = true
	loaded_record = {}
	id_own = ""
	id_taken = []
	id_edit.text = ""
	stackable_check.pressed = false
	name_edit.text = ""
	desc_edit.text = ""
	extra_genres = []
	override_cards.clear()
	use_cards.clear()
	weapon_check.pressed = false
	damage_edit.text = ""
	damage_backend_spin.value = 0
	damage_mod_spin.value = 0
	_set_range("")
	max_range_spin.value = 0
	equip_check.pressed = false
	defense_edit.text = ""
	defense_backend_spin.value = 0
	_set_slots("")
	container_check.pressed = false
	slots_spin.value = 1
	charges_check.pressed = false
	charges_spin.value = 1
	plot_check.pressed = false
	breakable_check.pressed = false
	hit_points_spin.value = 1
	hardness_spin.value = 0
	_fill_gate({})
	_fill_economy({})
	_refresh_aspect_rows()
	if id_mark != null:
		id_mark.text = ""
		id_mark.visible = false
	populating = false


func _genre_of(override: Dictionary) -> String:
	var genre = override.get("genre", "")
	if typeof(genre) != TYPE_STRING:
		return ""
	return str(genre)


func _genre_names() -> Array:
	var names = []
	for genre in GameGenres.ids():
		names.append(genre)
	for genre in extra_genres:
		if not names.has(genre):
			names.append(genre)
	return names


#FUNCTION: The two kinds of card
#Notes: A card is made, cleared and taken out by its group; what one is filled
#	with, and which of its fields counts as an edit, is the form's to say. The
#	genre names a new card offers are the toolset's, read here and handed on.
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
	card.stat_edit.connect("text_changed", self, "_on_changed")
	card.amount_edit.connect("text_changed", self, "_on_changed")
	card.amount_backend_spin.connect("value_changed", self, "_on_changed")
	card.charges_spent_spin.connect("value_changed", self, "_on_changed")
	#The card's condition is made in its own _ready, which runs as the group adds
	#	it, so it is here by the time the card is wired.
	card.condition.connect("changed", self, "_on_changed")
	card.load_use(use)


func _on_add_override() -> void:
	_add_override_card({"genre": "", "name": "", "description": ""})
	_on_changed()


func _on_add_use() -> void:
	_add_use_card({})
	_on_changed()


#FUNCTION: The slot list
#Params: the slot the record was written with, or "" for a blank form
#Returns: nothing
#Notes: The list offers the slots the form knows plus the record's own, so an
#	item authored in a slot the list does not name is shown as it was written
#	and saved back unchanged, rather than quietly moved to the first slot.
func _set_slots(loaded_slot: String) -> void:
	var names = []
	for slot in EquipSlots.ids():
		names.append(slot)
	if loaded_slot != "" and not names.has(loaded_slot):
		names.append(loaded_slot)
	slot_option.clear()
	for slot in names:
		slot_option.add_item(slot)
	slot_option.select(names.find(loaded_slot) if loaded_slot != "" else 0)


#FUNCTION: The range list
#Params: the range type the record was written with, or "" for none
#Returns: nothing
#Notes: Read the way the slot list is, and for the same reason: a type the list
#	does not name is offered as it was written rather than quietly read as no
#	range at all. "(none)" is the first item, because a weapon that states no
#	reach keeps no `range` key - which is not a range of its own.
func _set_range(loaded_type: String) -> void:
	var names = [NO_RANGE]
	for type in WeaponRanges.ids():
		names.append(type)
	if loaded_type != "" and not names.has(loaded_type):
		names.append(loaded_type)
	range_option.clear()
	for type in names:
		range_option.add_item(type)
	range_option.select(names.find(loaded_type) if loaded_type != "" else 0)


# The range the picker is showing, or "" for none.
func _range_type() -> String:
	var picked = range_option.get_item_text(range_option.get_selected())
	return "" if picked == NO_RANGE else picked


#FUNCTION: The item's own pre-check
#Params: the message list to add a problem to
#Returns: the skill_gate object to write, or an empty one when none is being asked
#Notes: A gate is a capability the character must have, a threshold they are
#	compared against - no roll - and what they are told when they fall short. All
#	three are drawn, and the record's own object is read first, so a key the form
#	does not draw - the per-genre words behind a refusal - stays as the author
#	wrote it. The threshold is a level like every other: the author's notation and
#	the number the game compares, written together.
func _collect_gate(errors: Array) -> Dictionary:
	if not gate_check.pressed:
		return {}
	var held = loaded_record.get("skill_gate", {})
	var gate = held.duplicate(true) if typeof(held) == TYPE_DICTIONARY else {}
	var skill = gate_skill_edit.text.strip_edges()
	if skill == "":
		errors.append("a capability gate needs the capability it checks")
	gate["skill"] = skill
	var level_raw = gate_level_edit.text.strip_edges()
	var level_backend = int(gate_level_spin.value)
	if level_raw != "" or level_backend != 0:
		var level = gate.get("required_level", {})
		if typeof(level) != TYPE_DICTIONARY:
			level = {}
		level["raw"] = level_raw
		level["backend"] = level_backend if level_backend != 0 else null
		gate["required_level"] = level
	else:
		gate.erase("required_level")
	var refusal_text = gate_refusal_edit.text.strip_edges()
	var refusal = gate.get("refusal", {})
	if typeof(refusal) != TYPE_DICTIONARY:
		refusal = {}
	var words = refusal.get("overrides", [])
	var held_overrides = words if typeof(words) == TYPE_ARRAY else []
	if refusal_text != "" or not held_overrides.empty():
		var refusal_text_object = {"default": refusal_text}
		if not held_overrides.empty():
			refusal_text_object["overrides"] = held_overrides
		gate["refusal"] = refusal_text_object
	else:
		gate.erase("refusal")
	return gate


#FUNCTION: What the thing is worth
#Returns: the three numbers the economy block holds, in the schema's own names
#Notes: Three plain numbers with no unit settled yet (#120). 0 is the form's
#	"none", the way a 0 hardness is: a thing whose price nobody has written states
#	no price rather than a 0 the author did not write.
func _collect_economy() -> Dictionary:
	return {
		"cost": int(cost_spin.value),
		"weight": int(weight_spin.value),
		"resale_value": int(resale_spin.value),
	}


func _fill_gate(gate) -> void:
	gate_skill_edit.text = ""
	gate_level_edit.text = ""
	gate_level_spin.value = 0
	gate_refusal_edit.text = ""
	gate_check.pressed = false
	if typeof(gate) != TYPE_DICTIONARY or gate.empty():
		return
	gate_check.pressed = true
	gate_skill_edit.text = str(gate.get("skill", ""))
	var level = gate.get("required_level", {})
	if typeof(level) == TYPE_DICTIONARY:
		gate_level_edit.text = str(level.get("raw", ""))
		if _is_number(level.get("backend")):
			gate_level_spin.value = int(level["backend"])
	var refusal = gate.get("refusal", {})
	if typeof(refusal) == TYPE_DICTIONARY:
		gate_refusal_edit.text = str(refusal.get("default", ""))


func _fill_economy(economy) -> void:
	if typeof(economy) != TYPE_DICTIONARY:
		economy = {}
	cost_spin.value = int(economy.get("cost", 0))
	weight_spin.value = int(economy.get("weight", 0))
	resale_spin.value = int(economy.get("resale_value", 0))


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
	if not charges_check.pressed:
		# A use that spends charges draws on a pool the item has to have. The
		# document refuses the same pair when the window is kept, so this is the
		# form's own early word rather than the rule.
		for use in uses:
			var consumes = use.get("consumes", {})
			if typeof(consumes) == TYPE_DICTIONARY and consumes.has("charges"):
				errors.append("a use that spends charges needs Consumable by charges?")
				break
	if weapon_check.pressed and damage_edit.text.strip_edges() == "":
		errors.append("a weapon needs damage dice")
	# What the form draws, gathered in one place: the definition is built from
	#	this and the record it was filled from, rather than from one argument per
	#	field.
	var values = {
		"stackable": stackable_check.pressed,
		"plot": plot_check.pressed,
		"range_type": _range_type(),
		"max_range": int(max_range_spin.value),
		"damage_backend": int(damage_backend_spin.value),
		"slots": int(slots_spin.value) if container_check.pressed else 0,
		"charges": int(charges_spin.value) if charges_check.pressed else 0,
		"gate": _collect_gate(errors),
		"economy": _collect_economy(),
	}
	return _build_definition(id, display_name, overrides, uses, values, loaded_record)


#FUNCTION: Definition
#Params: the form's values, and the record the form was filled from
#Returns: the record to keep in the file
#Notes: The form draws part of a definition, so an edit is merged onto the record
#	it was filled from rather than built from the widgets. The tag, the default
#	name and description, the fields the form owns and the use groups are written
#	onto it; inside a drawn object the merge is by key, so the parts of it the
#	form does not draw - a refusal's per-genre words, a charge pool's recharge -
#	stay as they were. Every key the form does not draw is left alone, a file's own
#	system key among them: the game system is the module's, so the form neither
#	writes one nor takes one away. A field the form shows but has been cleared
#	comes out of the record.
func _build_definition(id, display_name, overrides, uses, values: Dictionary,
		base_record: Dictionary) -> Dictionary:
	var definition = base_record.duplicate(true)
	definition["id"] = id

	# A switch turned off states nothing rather than stating false, the way a
	# cleared field comes out: the schema reads both as absent.
	if values["stackable"]:
		definition["stackable"] = true
	else:
		definition.erase("stackable")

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

	# The form owns these aspects, and only part of each: a weapon's damage and
	# its reach are drawn, but a scripts aspect is not, and a charge pool's
	# recharge is not. Each owned aspect is merged key by key onto the record, so
	# a drawn field is written and the rest of the aspect is left as the author
	# wrote it. Turning an aspect off is the one thing that takes the whole of it
	# out.
	var aspects = definition.get("aspects", {})
	if typeof(aspects) != TYPE_DICTIONARY:
		aspects = {}
	if weapon_check.pressed:
		var weapon = _object_at(aspects, "weapon")
		var damage = _object_at(weapon, "damage")
		damage["raw"] = damage_edit.text.strip_edges()
		# A level's two halves are drawn together, so the number is written as
		# the box has it: null while nothing is entered, the way a defence with a
		# notation and no number yet is written (#122).
		damage["backend"] = int(values["damage_backend"]) if int(values["damage_backend"]) != 0 \
			else null
		# The flat adjustment the fight adds while the thing is worn. 0 is the
		# form's "none", the way a 0 max range leaves the range out, so a number
		# cleared to nothing comes out of the record rather than staying as a 0
		# the author did not write.
		var modifier = int(damage_mod_spin.value)
		if modifier != 0:
			weapon["damage_modifier"] = modifier
		else:
			weapon.erase("damage_modifier")
		# How far it reaches, and - for the two that reach to a distance - how
		# far that is. The picker is the drawn part of the range: (none) takes the
		# whole of it out, and a melee weapon states no distance because its reach
		# is the space it is swung in.
		var range_type = str(values["range_type"])
		if range_type != "":
			var reach = _object_at(weapon, "range")
			reach["type"] = range_type
			if WeaponRanges.allows_max_range(range_type) and int(values["max_range"]) > 0:
				reach["max_range"] = int(values["max_range"])
			else:
				reach.erase("max_range")
		else:
			weapon.erase("range")
		aspects["weapon"] = weapon
	else:
		aspects.erase("weapon")
	if equip_check.pressed:
		var equip = _object_at(aspects, "equip")
		equip["slot"] = slot_option.get_item_text(slot_option.get_selected())
		# A level, so both halves are drawn: the notation the author wrote and
		# the number the game reads while it is worn. The backend is left null
		# while nothing is entered, the way damage's is, so a scale that is not
		# settled (#122) reads as "no number yet" rather than as 0.
		var defense_raw = defense_edit.text.strip_edges()
		var defense_backend = int(defense_backend_spin.value)
		if defense_raw != "" or defense_backend != 0:
			var defense = _object_at(equip, "defense")
			defense["raw"] = defense_raw
			defense["backend"] = defense_backend if defense_backend != 0 else null
		else:
			equip.erase("defense")
		aspects["equip"] = equip
	else:
		aspects.erase("equip")
	if container_check.pressed:
		var container = _object_at(aspects, "container")
		container["slots"] = int(values["slots"])
		aspects["container"] = container
	else:
		aspects.erase("container")
	if charges_check.pressed:
		var charges_aspect = _object_at(aspects, "charges")
		charges_aspect["max"] = int(values["charges"])
		aspects["charges"] = charges_aspect
	else:
		aspects.erase("charges")
	if plot_check.pressed:
		aspects["plot"] = true
	else:
		aspects.erase("plot")
	if breakable_check.pressed:
		var breakable = _object_at(aspects, "breakable")
		breakable["hp"] = int(hit_points_spin.value)
		# 0 is the form's "none", the way a 0 damage modifier is: a thing whose
		# damage is not blunted states no hardness rather than a 0 the author did
		# not write, and the document reads the two the same.
		var hardness = int(hardness_spin.value)
		if hardness != 0:
			breakable["hardness"] = hardness
		else:
			breakable.erase("hardness")
		aspects["breakable"] = breakable
	else:
		aspects.erase("breakable")
	if aspects.empty():
		definition.erase("aspects")
	else:
		definition["aspects"] = aspects

	var gate = values["gate"]
	if typeof(gate) == TYPE_DICTIONARY and not gate.empty():
		definition["skill_gate"] = gate
	else:
		definition.erase("skill_gate")

	# The three numbers, merged the way an aspect is so that a key this form does
	# not know is not thrown away, and each 0 left out.
	var economy = definition.get("economy", {})
	if typeof(economy) != TYPE_DICTIONARY:
		economy = {}
	var prices = values["economy"]
	for field in ECONOMY_FIELDS:
		if int(prices[field]) != 0:
			economy[field] = int(prices[field])
		else:
			economy.erase(field)
	if economy.empty():
		definition.erase("economy")
	else:
		definition["economy"] = economy

	if uses.empty():
		definition.erase("uses")
	else:
		definition["uses"] = uses

	return definition


#FUNCTION: Whether a value read out of a record is a number (internal)
#Notes: Godot 3.5's JSON parses every number as TYPE_REAL, so a number written as
#	2 in the file arrives as 2.0 and a check for an int would miss it. A spin box
#	is filled from either kind, and left at 0 for anything else.
func _is_number(value) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_REAL


# Whether a value read out of a record is the boolean true and nothing else. A
# file may have written anything under a switch's key, and only true ticks the
# box: a string, a number or a missing key is a thing the author has not said yes
# to, and the form writes the key out for all of them.
func _is_true(value) -> bool:
	return typeof(value) == TYPE_BOOL and value


#FUNCTION: Object at
#Params: a dictionary, and a key it may hold
#Returns: the object under that key, made and stored if the key is missing or
#	holds something that is not an object
#Notes: The aspect merge reads the record's own object before writing to it, so
#	a key the form does not draw keeps its value. Merging onto a value that is
#	not an object is not possible, so a record shaped that way is replaced.
func _object_at(parent: Dictionary, key: String) -> Dictionary:
	if not parent.has(key) or typeof(parent[key]) != TYPE_DICTIONARY:
		parent[key] = {}
	return parent[key]


func _refresh_aspect_rows() -> void:
	var weapon_on = weapon_check.pressed
	RowState.enabled(weapon_fields, weapon_on)
	RowState.enabled(range_row, weapon_on)
	RowState.enabled(damage_mod_row, weapon_on)
	RowState.enabled(equip_fields, equip_check.pressed)
	RowState.enabled(defense_row, equip_check.pressed)
	RowState.enabled(container_fields, container_check.pressed)
	RowState.enabled(charges_fields, charges_check.pressed)
	RowState.enabled(breakable_fields, breakable_check.pressed)
	RowState.enabled(gate_row, gate_check.pressed)
	RowState.enabled(gate_level_row, gate_check.pressed)
	RowState.enabled(gate_refusal_row, gate_check.pressed)
	# Max range is a second-level question: it waits for a weapon and for a range
	# that reaches to a distance. The row's own fade already covers the weapon
	# being off, so the distance dims on its own only while the weapon is on and
	# the range is melee or none. The value is kept, so picking a distance range
	# again restores it.
	var range_live = weapon_on and WeaponRanges.allows_max_range(_range_type())
	RowState.faded(range_label, range_live or not weapon_on)
	RowState.faded(max_range_spin, range_live or not weapon_on)
	RowState.editable(max_range_spin, range_live)
