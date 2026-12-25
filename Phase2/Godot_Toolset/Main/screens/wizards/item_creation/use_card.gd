#USE:
#	One use of an item: the verb, the text shown when it works, what it moves and
#	what it costs, plus the button that removes this use.
#	The card authors part of a use: the verb, the default text of the success
#	message, the capabilities the use moves with the amount it moves them by, and
#	what it costs - the charges it spends, or the item itself, which is the other
#	form a cost is written in (ItemSchemas.md §8). The genre overrides that
#	message also carries, and anything else the use already had - resolution,
#	skill_gate, the failure and empty texts, an effect's duration, a quantity it
#	consumes - are held and written back untouched, so editing a use never loses
#	what the form cannot show.
#
#	The item-itself box and the charge spinner are one field's two forms: the box
#	ticked writes `consumes` as true and the spinner is left as it stands but
#	unread, and unticking it writes the charges back, or the held quantity where
#	the use had one and no charges are drawn.
#
#	The condition is the other half of what a use is: what the play-through has to
#	be carrying before it happens. A locked chest is written this way - its open
#	use asks for the key's own id - and the card draws the same widget every other
#	guarded row in the toolset draws (condition_field.gd), so a condition that came
#	out of a converted module goes back into the file unchanged. The widget is made
#	in code rather than laid out in the scene, because it is built from a record
#	the card has not read yet when the scene is instanced.

extends PanelContainer

const ConditionField = preload("res://user_interface/condition_field.gd")

signal remove_requested(card)

onready var verb_edit = get_node("VBox/VerbRow/VerbEdit")
onready var success_edit = get_node("VBox/SuccessRow/SuccessEdit")
onready var stat_edit = get_node("VBox/StatRow/StatEdit")
onready var amount_edit = get_node("VBox/AmountRow/AmountEdit")
onready var amount_backend_spin = get_node("VBox/AmountRow/AmountBackendSpin")
onready var charges_spent_spin = get_node("VBox/ChargesRow/ChargesSpentSpin")
onready var itself_check = get_node("VBox/ChargesRow/ItselfCheck")
onready var remove_button = get_node("VBox/VerbRow/RemoveButton")
onready var vbox = get_node("VBox")

var condition = null
var preserved = {}


func _ready() -> void:
	remove_button.connect("pressed", self, "_on_remove_pressed")
	itself_check.connect("toggled", self, "_on_itself_toggled")
	#Made here and not in the scene: the widget is built from the record it is
	#	filled with, which this card has not been handed when the scene is
	#	instanced. Its name column is the form's own 120, so the words stand in
	#	the same column as the verb and the charges above them.
	condition = ConditionField.new(null, 120.0, "Condition")
	vbox.add_child(condition)
	#Filled from what the card holds rather than from what it was last handed,
	#	so a card loaded before the tree ran its _ready is still drawn with its
	#	condition.
	condition.fill(ConditionField.condition_of(preserved))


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
	var success = description.get("success", {})
	success_edit.text = str(success.get("default", ""))

	stat_edit.text = ""
	amount_edit.text = ""
	amount_backend_spin.value = 0
	charges_spent_spin.value = 0
	itself_check.pressed = false
	var effect = preserved.get("effect", {})
	if typeof(effect) == TYPE_DICTIONARY:
		var stats = effect.get("stats", [])
		if typeof(stats) == TYPE_ARRAY:
			var names = []
			for stat in stats:
				names.append(str(stat))
			stat_edit.text = PoolStringArray(names).join(", ")
		var amount = effect.get("amount", {})
		if typeof(amount) == TYPE_DICTIONARY:
			amount_edit.text = str(amount.get("raw", ""))
			if _is_number(amount.get("backend")):
				amount_backend_spin.value = int(amount["backend"])
	var consumes = preserved.get("consumes")
	if typeof(consumes) == TYPE_BOOL:
		itself_check.pressed = consumes
	else:
		if typeof(consumes) == TYPE_DICTIONARY and _is_number(consumes.get("charges")):
			charges_spent_spin.value = int(consumes["charges"])
	#Called rather than signalled, so the spinner follows the box whether or not
	#	the tree has run this card's _ready yet.
	_on_itself_toggled(itself_check.pressed)
	if condition != null:
		condition.fill(ConditionField.condition_of(preserved))


func record() -> Dictionary:
	var use = preserved.duplicate(true)
	var verb = verb_edit.text.strip_edges().to_lower()
	if verb != "":
		use["id"] = verb
	_write_description(use)
	_write_effect(use)
	_write_consumes(use)
	if condition != null:
		ConditionField.set_condition(use, condition.value())
	return use


#FUNCTION: The success message, written back (internal)
#Params: the use being recorded
#Notes: The drawn field is the message's default, so only that is written; a
#	message that also carries text the form does not show stays in the record
#	even when the default is left empty.
func _write_description(use: Dictionary) -> void:
	var description = use.get("description", {})
	if typeof(description) != TYPE_DICTIONARY:
		description = {}
	else:
		description = description.duplicate(true)
	var message = description.get("success", {})
	var held_more = false
	if typeof(message) == TYPE_DICTIONARY:
		for key in message.keys():
			if key != "default":
				held_more = true
	else:
		message = {}
	var success = success_edit.text.strip_edges()
	if success != "" or held_more:
		message["default"] = success
		description["success"] = message
	elif description.has("success"):
		description.erase("success")
	if description.empty():
		use.erase("description")
	else:
		use["description"] = description


#FUNCTION: What the use moves, written back (internal)
#Params: the use being recorded
#Notes: The capabilities are typed as a list of names, comma-separated, because
#	the record's is a list even where it holds one. The amount is a level, so both
#	halves are drawn: the notation the author wrote and the number the game reads.
#	The backend is left null while nothing is entered, the way a weapon damage's
#	is, so a scale that is not settled (#122) reads as "no number yet" rather than
#	as 0. The parts of an effect the card does not draw - a duration - stay as the
#	file had them, and an effect nothing is left of comes out of the use.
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
	var amount_raw = amount_edit.text.strip_edges()
	var amount_backend = int(amount_backend_spin.value)
	if amount_raw != "" or amount_backend != 0:
		var amount = _object(effect, "amount")
		amount["raw"] = amount_raw
		amount["backend"] = amount_backend if amount_backend != 0 else null
	else:
		effect.erase("amount")
	if effect.empty():
		use.erase("effect")
	else:
		use["effect"] = effect


#FUNCTION: What the use costs, written back (internal)
#Params: the use being recorded
#Notes: The two forms a cost has, and the card draws both: the item itself, which
#	is `consumes` stated as true and what a potion is written with, and the charges
#	drawn from a pool. A quantity consumed needs a stackable item, which is a field
#	no form draws yet, so it is held as the file had it and the form refuses a use
#	that spends charges from an item with no pool - and the box ticked over it is
#	the card's own statement about the whole of what the use costs, so the held
#	quantity goes with it.
func _write_consumes(use: Dictionary) -> void:
	if itself_check.pressed:
		use["consumes"] = true
		return
	var consumes = _object(use, "consumes")
	var charges = int(charges_spent_spin.value)
	if charges != 0:
		consumes["charges"] = charges
	else:
		consumes.erase("charges")
	if consumes.empty():
		use.erase("consumes")
	else:
		use["consumes"] = consumes


#FUNCTION: The charges field, following the item-itself box (internal)
#Notes: The two are one field's forms, so the spinner is left out of reach while
#	the box is ticked rather than being allowed to say two things at once. Its
#	number is kept, so unticking brings back what the author last entered.
func _on_itself_toggled(pressed: bool) -> void:
	charges_spent_spin.editable = not pressed


#FUNCTION: The object under a key, made if it is missing (internal)
func _object(parent: Dictionary, key: String) -> Dictionary:
	if not parent.has(key) or typeof(parent[key]) != TYPE_DICTIONARY:
		parent[key] = {}
	return parent[key]


#FUNCTION: Whether a value read out of a record is a number (internal)
#Notes: Godot 3.5's JSON parses every number as TYPE_REAL, so a number written as
#	5 in the file arrives as 5.0 and a check for an int would miss it.
func _is_number(value) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_REAL


func _on_remove_pressed() -> void:
	emit_signal("remove_requested", self)