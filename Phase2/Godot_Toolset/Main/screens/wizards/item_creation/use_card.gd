#USE:
#	One use of an item, in the order the schema states one (ItemSchemas.md §3):
#	the verb, the condition it asks for, the capability gate it wants, how the
#	attempt is decided, the three messages it can show, what it moves, and what it
#	costs - plus the button that removes this use.
#	The card authors all of it. The verb names the use; `requires` is the widget
#	every other guarded row draws (condition_field.gd); the gate is the same group
#	the item's own gate is (gate_group.gd); the resolution is a picker, and Auto
#	writes no `resolution` key at all, since a use that says nothing about how it
#	is decided is one that simply happens. The three messages are a default each
#	and, per genre, one card holding that genre's three (use_message_card.tscn).
#	What a use already had and the form still does not draw is held and written
#	back untouched, so editing a use never loses what the form cannot show: the
#	per-genre words behind a gate's refusal, an unknown key, an older file's own.
#
#	The fields that are out of reach while another field says otherwise grey rather
#	than vanish - that is gated_group.gd's one decision, made the same way here as on
#	the item form - and a field that is out of reach is written by nothing: the failure
#	message belongs to a use that can fail, a check's skill and its modifier to a
#	check, and the gates' rows to a gate that is asked for. The item-itself box and
#	the two pools beside it are one field's forms: the box ticked writes `consumes`
#	as true and leaves the pools as they stand but unread - the box is the whole of
#	what the use costs - and unticking it writes whichever of the charges and the
#	quantity the author entered.
#
#	Godot 3.5 note: a `CheckBox`'s `pressed` emits `toggled` when it is set from a
#	script, which is what lets this card follow its own box, and what the form's
#	checks rely on when they set one.

extends PanelContainer

const CardGroup = preload("res://user_interface/card_group.gd")
const ConditionField = preload("res://user_interface/condition_field.gd")
const GateGroup = preload("res://user_interface/gate_group.gd")
const ItemResolutions = preload("res://middleware/resolutions/ItemResolutions.gd")
const MessageCard = preload("res://screens/wizards/item_creation/use_message_card.tscn")
const RowState = preload("res://user_interface/row_state.gd")

# The three messages a use shows, in the order the schema states them.
const MESSAGES := ["success", "failure", "empty"]

# Said when a hand moves anything on the card. The form holding it is the one that
# decides what a change means; the card only says one happened.
signal changed
signal remove_requested(card)

onready var verb_edit = get_node("VBox/VerbRow/VerbEdit")
onready var gate_panel = get_node("VBox/GatePanel")
onready var gate_check = get_node("VBox/GatePanel/Box/Gate")
onready var gate_row = get_node("VBox/GatePanel/Box/Fields/GateRow")
onready var gate_skill_edit = get_node("VBox/GatePanel/Box/Fields/GateRow/GateSkillEdit")
onready var gate_level_row = get_node("VBox/GatePanel/Box/Fields/GateLevelRow")
onready var gate_level_edit = get_node("VBox/GatePanel/Box/Fields/GateLevelRow/GateLevelEdit")
onready var gate_level_spin = get_node("VBox/GatePanel/Box/Fields/GateLevelRow/GateLevelSpin")
onready var gate_refusal_row = get_node("VBox/GatePanel/Box/Fields/GateRefusalRow")
onready var gate_refusal_edit = get_node("VBox/GatePanel/Box/Fields/GateRefusalRow/GateRefusalEdit")
onready var resolution_option = get_node("VBox/ResolutionRow/ResolutionOption")
onready var resolution_skill_row = get_node("VBox/ResolutionSkillRow")
onready var resolution_skill_edit = get_node("VBox/ResolutionSkillRow/ResolutionSkillEdit")
onready var resolution_modifier_spin = get_node("VBox/ResolutionSkillRow/ResolutionModifierSpin")
onready var success_edit = get_node("VBox/SuccessRow/SuccessEdit")
onready var failure_row = get_node("VBox/FailureRow")
onready var failure_edit = get_node("VBox/FailureRow/FailureEdit")
onready var empty_edit = get_node("VBox/EmptyRow/EmptyEdit")
onready var add_message_button = get_node("VBox/MessagesHeader/AddMessageButton")
onready var messages_container = get_node("VBox/MessagesContainer")
onready var stat_edit = get_node("VBox/StatRow/StatEdit")
onready var amount_edit = get_node("VBox/AmountRow/AmountEdit")
onready var amount_backend_spin = get_node("VBox/AmountRow/AmountBackendSpin")
onready var duration_edit = get_node("VBox/DurationRow/DurationEdit")
onready var duration_backend_spin = get_node("VBox/DurationRow/DurationBackendSpin")
onready var itself_panel = get_node("VBox/ItselfPanel")
onready var charges_label = get_node("VBox/ItselfPanel/Box/Fields/ChargesRow/ChargesLabel")
onready var charges_spent_spin = get_node("VBox/ItselfPanel/Box/Fields/ChargesRow/ChargesSpentSpin")
onready var quantity_label = get_node("VBox/ItselfPanel/Box/Fields/ChargesRow/QuantityLabel")
onready var quantity_spin = get_node("VBox/ItselfPanel/Box/Fields/ChargesRow/QuantitySpin")
onready var itself_check = get_node("VBox/ItselfPanel/Box/Gate")
onready var remove_button = get_node("VBox/VerbRow/RemoveButton")
onready var vbox = get_node("VBox")

var condition = null
var preserved = {}
var message_cards = null
# The genres a new message card offers: the toolset's, plus whatever else the file
# uses. The form holding this card is the one that knows them, so it hands them in.
var genres := []
var gate = null


func _ready() -> void:
	remove_button.connect("pressed", self, "_on_remove_pressed")
	add_message_button.connect("pressed", self, "_on_add_message")
	gate = GateGroup.new(gate_check, gate_skill_edit, gate_level_edit, gate_level_spin,
		gate_refusal_edit)
	message_cards = CardGroup.new(MessageCard, messages_container)
	message_cards.connect("removed", self, "_on_edited")
	_set_resolution("")
	for field in [verb_edit, success_edit, failure_edit, empty_edit, stat_edit, amount_edit,
			duration_edit, gate_skill_edit, gate_level_edit, gate_refusal_edit,
			resolution_skill_edit]:
		field.connect("text_changed", self, "_on_edited")
	for spin in [amount_backend_spin, duration_backend_spin, charges_spent_spin, quantity_spin,
			gate_level_spin, resolution_modifier_spin]:
		spin.connect("value_changed", self, "_on_edited")
	itself_check.connect("toggled", self, "_on_itself_toggled")
	gate_check.connect("toggled", self, "_on_gate_toggled")
	resolution_option.connect("item_selected", self, "_on_resolution_picked")
	#Made here and not in the scene: the widget is built from the record it is
	#	filled with, which this card has not been handed when the scene is
	#	instanced. Its name column is the form's own 120, so the words stand in
	#	the same column as the verb above them.
	condition = ConditionField.new(null, 120.0, "Condition")
	vbox.add_child(condition)
	# Second in the card, where the schema states it: what the use asks for comes
	#	before what it does.
	vbox.move_child(condition, 1)
	#Filled from what the card holds rather than from what it was last handed,
	#	so a card loaded before the tree ran its _ready is still drawn with its
	#	condition.
	condition.fill(ConditionField.condition_of(preserved))
	_refresh_rows()


#FUNCTION: The genres a message card offers
#Params: the names the screen holding this card offers its own genre cards
#Returns: nothing
func set_genres(names: Array) -> void:
	genres = names
	for card in message_cards.cards():
		card.set_genres(genres)


func load_use(use: Dictionary) -> void:
	preserved = {}
	for key in use.keys():
		if key == "id":
			continue
		preserved[key] = (
			use[key].duplicate(true)
			if typeof(use[key]) == TYPE_DICTIONARY or typeof(use[key]) == TYPE_ARRAY
			else use[key])
	verb_edit.text = str(use.get("id", ""))
	var description = preserved.get("description", {})
	if typeof(description) != TYPE_DICTIONARY:
		description = {}
	_fill_messages(description)
	for key in MESSAGES:
		_message_field(key).text = _message_default(description, key)
	gate.fill(preserved.get("skill_gate"))
	_fill_resolution(preserved.get("resolution"))
	stat_edit.text = ""
	amount_edit.text = ""
	amount_backend_spin.value = 0
	duration_edit.text = ""
	duration_backend_spin.value = 0
	var effect = preserved.get("effect", {})
	if typeof(effect) == TYPE_DICTIONARY:
		var stats = effect.get("stats", [])
		if typeof(stats) == TYPE_ARRAY:
			var names = []
			for stat in stats:
				names.append(str(stat))
			stat_edit.text = PoolStringArray(names).join(", ")
		_fill_level(effect.get("amount", {}), amount_edit, amount_backend_spin)
		_fill_level(effect.get("duration", {}), duration_edit, duration_backend_spin)
	_fill_consumes(preserved.get("consumes"))
	#Called rather than signalled, so the row follows the box whether or not the
	#	tree has run this card's _ready yet.
	_on_itself_toggled(itself_check.pressed)
	if condition != null:
		condition.fill(ConditionField.condition_of(preserved))
	_refresh_rows()


func record(errors: Array) -> Dictionary:
	var use = preserved.duplicate(true)
	var verb = verb_edit.text.strip_edges().to_lower()
	if verb != "":
		use["id"] = verb
	_write_gate(use, errors)
	_write_resolution(use)
	_write_description(use, errors)
	_write_effect(use)
	_write_consumes(use)
	if condition != null:
		ConditionField.set_condition(use, condition.value())
	return use


#FUNCTION: The use's own pre-check, written back (internal)
#Params: the use being recorded and the message list to add a problem to
#Notes: The same group the item's gate is, so a use's gate and an item's read and
#	write the same way; the record's own object is read first and merged onto.
func _write_gate(use: Dictionary, errors: Array) -> void:
	var gate_object = gate.collect(use.get("skill_gate"), errors,
		"a use's capability gate needs the capability it checks")
	if gate_object.empty():
		use.erase("skill_gate")
	else:
		use["skill_gate"] = gate_object


#FUNCTION: How the attempt is decided, written back (internal)
#Params: the use being recorded
#Notes: Auto writes no resolution at all: it is what a use states by saying
#	nothing, so the key comes out rather than being written as a default
#	(ItemSchemas.md §4). The skill and the modifier belong to a check, so for the
#	other kinds - where they are out of reach - they come out of the record too,
#	the way a melee weapon's distance does. Anything else the resolution object
#	held is left as the author wrote it.
func _write_resolution(use: Dictionary) -> void:
	var kind = _resolution_kind()
	if kind == ItemResolutions.AUTO:
		use.erase("resolution")
		return
	var held = use.get("resolution", {})
	var resolution = held.duplicate(true) if typeof(held) == TYPE_DICTIONARY else {}
	resolution["kind"] = kind
	if kind != ItemResolutions.ROLLED:
		resolution.erase("skill")
		resolution.erase("modifier")
	else:
		var skill = resolution_skill_edit.text.strip_edges()
		if skill != "":
			resolution["skill"] = skill
		else:
			resolution.erase("skill")
		var modifier = int(resolution_modifier_spin.value)
		if modifier != 0:
			resolution["modifier"] = modifier
		else:
			resolution.erase("modifier")
	use["resolution"] = resolution


#FUNCTION: The use's three messages, written back (internal)
#Params: the use being recorded and the message list to add a problem to
#Notes: Each message is `{default, overrides[]}` like a name (§7): the drawn field
#	is its default and the genre cards are its overrides, so both are written here
#	and a message nothing is left of comes out of the description. The failure
#	belongs to a use that can fail, so a use that always succeeds writes none -
#	and the text the author had typed for one is left on screen to come back if the
#	resolution is switched again.
func _write_description(use: Dictionary, errors: Array) -> void:
	var held = use.get("description", {})
	var description = held.duplicate(true) if typeof(held) == TYPE_DICTIONARY else {}
	var per_genre = _collect_messages(errors)
	_write_message(description, "success", success_edit, _values_of(per_genre, "success"))
	if _failure_reachable():
		_write_message(description, "failure", failure_edit, _values_of(per_genre, "failure"))
	else:
		description.erase("failure")
	_write_message(description, "empty", empty_edit, _values_of(per_genre, "empty"))
	if description.empty():
		use.erase("description")
	else:
		use["description"] = description


#FUNCTION: One message, written back (internal)
#Params: the description object, the message's name, the field holding its
#	default, and the per-genre values the cards hold for it
#Notes: The message stays in the record when anything is left of it: the drawn
#	default, a per-genre value, or a key the card does not draw.
func _write_message(description: Dictionary, key: String, field: LineEdit,
		overrides: Array) -> void:
	var message = description.get(key, {})
	var held_more = false
	if typeof(message) == TYPE_DICTIONARY:
		message = message.duplicate(true)
		for held_key in message.keys():
			if held_key != "default" and held_key != "overrides":
				held_more = true
	else:
		message = {}
	var text = field.text.strip_edges()
	if text != "" or held_more or not overrides.empty():
		message["default"] = text
		if overrides.empty():
			message.erase("overrides")
		else:
			message["overrides"] = overrides
		description[key] = message
	else:
		description.erase(key)


#FUNCTION: What the use moves, written back (internal)
#Params: the use being recorded
#Notes: The capabilities are typed as a list of names, comma-separated, because
#	the record's is a list even where it holds one. The amount and the duration are
#	levels, so both halves of each are drawn: the notation the author wrote and the
#	number the game reads. A backend is left null while nothing is entered, the way
#	a weapon damage's is, so a scale that is not settled (#120) reads as "no number
#	yet" rather than as 0. An effect nothing is left of comes out of the use.
func _write_effect(use: Dictionary) -> void:
	var effect = _object(use, "effect")
	var stats = []
	for name in stat_edit.text.split(",", false):
		var stat = name.strip_edges()
		if stat != "" and not stats.has(stat):
			stats.append(stat)
	if stats.empty():
		effect.erase("stats")
	else:
		effect["stats"] = stats
	_write_level(effect, "amount", amount_edit, amount_backend_spin)
	_write_level(effect, "duration", duration_edit, duration_backend_spin)
	if effect.empty():
		use.erase("effect")
	else:
		use["effect"] = effect


#FUNCTION: What the use costs, written back (internal)
#Params: the use being recorded
#Notes: The forms a cost has, and the card draws all of them: the item itself,
#	which is `consumes` stated as true and what a potion is written with, and the
#	two pools drawn from what the thing holds - the charges of an item with a
#	pool, and the quantity of a stackable one. The box ticked is the card's own
#	statement about the whole of what the use costs, so whatever the pools hold
#	goes with it. A quantity needs a stackable item, which this card cannot see:
#	the document refuses the pair when the window is kept, in its own words.
func _write_consumes(use: Dictionary) -> void:
	if itself_check.pressed:
		use["consumes"] = true
		return
	var consumes = _object(use, "consumes")
	for pair in [["charges", int(charges_spent_spin.value)], ["quantity", int(quantity_spin.value)]]:
		if pair[1] != 0:
			consumes[pair[0]] = pair[1]
		else:
			consumes.erase(pair[0])
	if consumes.empty():
		use.erase("consumes")
	else:
		use["consumes"] = consumes


#FUNCTION: The charges and the quantity, following the item-itself box (internal)
#Notes: The box and the two pools are one field's forms, so the charges row lives
#	in the box's panel and is out of reach while the box is ticked rather than
#	being allowed to say two things at once (gated_group.gd's inverted group). The
#	numbers are kept, so unticking brings back what the author last entered.
func _on_itself_toggled(_pressed: bool) -> void:
	itself_panel.refresh()
	emit_signal("changed")


#FUNCTION: The fields that follow the resolution (internal)
#Notes: A check's skill and its modifier are out of reach for the other kinds, and
#	a failure message belongs to a use that can fail, so a use that always succeeds
#	has one on screen that cannot be reached - the same reading a melee weapon's
#	distance gets (ItemSchemas.md §3's dependency table). The genre cards follow: a
#	genre's failure words are no more reachable than the default's.
func _on_gate_toggled(_pressed: bool) -> void:
	_refresh_rows()
	emit_signal("changed")


func _on_resolution_picked(_index: int) -> void:
	_refresh_rows()
	emit_signal("changed")


func _refresh_rows() -> void:
	var kind = _resolution_kind()
	# The capability gate is one panel holding its switch and its three rows, and
	# it reads itself (gated_group.gd): the card asks the group, never a row
	# inside it, so "off" means the same here as on the item's own gate.
	gate_panel.refresh()
	RowState.enabled(resolution_skill_row, kind == ItemResolutions.ROLLED)
	RowState.enabled(failure_row, _failure_reachable())
	for card in message_cards.cards():
		card.set_failure_live(_failure_reachable())


func _on_add_message() -> void:
	_add_message_card({"genre": "", "success": "", "failure": "", "empty": ""})
	emit_signal("changed")


# The message field a name belongs to.
func _message_field(key: String) -> LineEdit:
	match key:
		"failure":
			return failure_edit
		"empty":
			return empty_edit
	return success_edit


#FUNCTION: The per-genre message cards
#Notes: A card is made, cleared and taken out by its group; what one is filled with
#	is this card's to say. The genre names a new card offers are the toolset's plus
#	the ones the file uses, handed in by the form.
func _add_message_card(record: Dictionary) -> void:
	var card = message_cards.add()
	card.genre_option.connect("item_selected", self, "_on_edited")
	card.success_edit.connect("text_changed", self, "_on_edited")
	card.failure_edit.connect("text_changed", self, "_on_edited")
	card.empty_edit.connect("text_changed", self, "_on_edited")
	card.set_genres(genres)
	card.load_record(record)
	card.set_failure_live(_failure_reachable())


#FUNCTION: The genre cards' records, checked
#Params: the message list to add a problem to
#Returns: one record per genre that says something
#Notes: The card's own words, the way the item form's genre overrides are checked:
#	a card speaks for a genre, and a genre speaks once.
func _collect_messages(errors: Array) -> Array:
	var records = []
	var seen = {}
	for card in message_cards.cards():
		var record = card.record()
		var genre = str(record.get("genre", ""))
		if genre == "":
			errors.append("every genre message needs a genre")
			continue
		if seen.has(genre):
			errors.append("two genre messages use %s" % genre)
			continue
		seen[genre] = true
		if not _says_anything(record):
			errors.append("the %s message needs text" % genre)
			continue
		records.append(record)
	return records


func _says_anything(record: Dictionary) -> bool:
	for key in MESSAGES:
		if str(record.get(key, "")) != "":
			return true
	return false


# The per-genre values one message is overridden with, as the record spells them.
func _values_of(records: Array, key: String) -> Array:
	var values = []
	for record in records:
		var text = str(record.get(key, ""))
		if text != "":
			values.append({"genre": str(record.get("genre", "")), "value": text})
	return values


#FUNCTION: The three messages read off the record, as one card per genre
#Notes: A genre is a string. A file written before that was settled has a list of
#	them, and reading that as a name would write the list back as a genre called
#	"[SCIENCE_FICTION]": the card comes in with no genre instead, so the author
#	picks one and Save refuses until then. A genre the file uses in one message and
#	not another is one card, since a card holds all three.
func _fill_messages(description: Dictionary) -> void:
	var records = {}
	var order = []
	for key in MESSAGES:
		var message = description.get(key, {})
		if typeof(message) != TYPE_DICTIONARY:
			continue
		var overrides = message.get("overrides", [])
		if typeof(overrides) != TYPE_ARRAY:
			continue
		for entry in overrides:
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			var genre = _genre_of(entry)
			if not records.has(genre):
				records[genre] = {"genre": genre, "success": "", "failure": "", "empty": ""}
				order.append(genre)
			records[genre][key] = str(entry.get("value", ""))
	message_cards.clear()
	for genre in order:
		_add_message_card(records[genre])


func _genre_of(override: Dictionary) -> String:
	var genre = override.get("genre", "")
	if typeof(genre) != TYPE_STRING:
		return ""
	return str(genre)


func _message_default(description: Dictionary, key: String) -> String:
	var message = description.get(key, {})
	if typeof(message) != TYPE_DICTIONARY:
		return ""
	return str(message.get("default", ""))


# The resolution the picker is showing: always one of the three, or a kind the
# file used that the list does not name.
func _resolution_kind() -> String:
	var index = resolution_option.get_selected()
	if index < 0:
		return ItemResolutions.AUTO
	return resolution_option.get_item_text(index)


func _failure_reachable() -> bool:
	return _resolution_kind() != ItemResolutions.AUTO


#FUNCTION: The resolution list
#Params: the kind the record was written with, or "" for none
#Returns: nothing
#Notes: Read the way the slot list is: a kind the list does not name is offered as
#	it was written rather than quietly read as auto, so the author sees what the
#	file says. "auto" is the first item, because a use that states no resolution is
#	one that simply happens - which is not a fourth kind.
func _set_resolution(loaded_kind: String) -> void:
	var names = ItemResolutions.ids()
	if loaded_kind != "" and not names.has(loaded_kind):
		names.append(loaded_kind)
	resolution_option.clear()
	for name in names:
		resolution_option.add_item(name)
	resolution_option.select(names.find(loaded_kind) if loaded_kind != "" else 0)


func _fill_resolution(resolution) -> void:
	resolution_skill_edit.text = ""
	resolution_modifier_spin.value = 0
	var kind = ""
	if typeof(resolution) == TYPE_DICTIONARY:
		kind = str(resolution.get("kind", ""))
		resolution_skill_edit.text = str(resolution.get("skill", ""))
		if _is_number(resolution.get("modifier")):
			resolution_modifier_spin.value = int(resolution["modifier"])
	_set_resolution(kind)


#FUNCTION: One half of what a use costs, read off the record
#Params: the cost object, true, or anything else for none
#Notes: The box is the one form that says everything; the two spinners are drawn
#	from the object, and each holds its own number.
func _fill_consumes(consumes) -> void:
	itself_check.pressed = false
	charges_spent_spin.value = 0
	quantity_spin.value = 0
	if typeof(consumes) == TYPE_BOOL:
		itself_check.pressed = consumes
	elif typeof(consumes) == TYPE_DICTIONARY:
		if _is_number(consumes.get("charges")):
			charges_spent_spin.value = int(consumes["charges"])
		if _is_number(consumes.get("quantity")):
			quantity_spin.value = int(consumes["quantity"])


func _fill_level(level, raw_field: LineEdit, backend_spin: SpinBox) -> void:
	if typeof(level) != TYPE_DICTIONARY:
		return
	raw_field.text = str(level.get("raw", ""))
	if _is_number(level.get("backend")):
		backend_spin.value = int(level["backend"])


#FUNCTION: One half of a level, written back (internal)
#Notes: Both halves are drawn, so both are written; a level nothing is left of
#	comes out of the effect rather than standing there empty.
func _write_level(effect: Dictionary, key: String, raw_field: LineEdit,
		backend_spin: SpinBox) -> void:
	var raw = raw_field.text.strip_edges()
	var backend = int(backend_spin.value)
	if raw != "" or backend != 0:
		var level = _object(effect, key)
		level["raw"] = raw
		level["backend"] = backend if backend != 0 else null
	else:
		effect.erase(key)


# The object under a key, made if it is missing.
func _object(parent: Dictionary, key: String) -> Dictionary:
	if not parent.has(key) or typeof(parent[key]) != TYPE_DICTIONARY:
		parent[key] = {}
	return parent[key]


# Whether a value read out of a record is a number. Godot 3.5's JSON parses every
# number as TYPE_REAL, so a number written as 5 in the file arrives as 5.0 and a
# check for an int would miss it.
func _is_number(value) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_REAL


# Something on the card moved. The form holding it is the one that says what that
# means, so the card only passes it on.
func _on_edited(_value = null) -> void:
	emit_signal("changed")


func _on_remove_pressed() -> void:
	emit_signal("remove_requested", self)
