#ITEM PANEL:
#	One thing a character carries, as the character editor edits it
#	(Documentation/CharacterSchema.md, the inventory; ItemSchemas.md §5's
#	instances).
#	The panel is filled from a carried record and read back as one, so what Save
#	writes is what the panel shows:
#	{id, definition_id, snapshot, quantity?, charges_current?, equipped?}.
#	The snapshot IS the thing: a character's own item is a definition, written in
#	the shape a module's own items are written in and checked by the module's own
#	validator (ModuleDocument.validate_item_definition), so an item made here is
#	an item anywhere and nothing has to be kept in step by hand.
#	The panel draws the fields the game reads and holds the rest exactly as the
#	record had it - the item schema is the toolset's and this form is a
#	character's, so what it does not draw it does not touch (ItemSchemas.md q26,
#	the toolset's own item form and the merge it makes). Drawn: the words a
#	player reads (a name and a description, each with a row per genre the library
#	lists), the four aspects the game reads (equip, weapon, container, charges),
#	the uses, and the values an instance keeps of its own (whether this copy is
#	worn - drawn in the panel its switch heads - what is left in it, how many).
#	Held: everything else - a scripts aspect, a charge pool's
#	recharge, an economy, a skill gate, a genre this library does not list, a key
#	this form has never heard of.
#	A field is worth what is said in it: a box left empty states nothing, and an
#	aspect whose switch is off is not an aspect at all. A switch turned off
#	states nothing rather than stating false, so `equipped` is never written as
#	false - the schema reads absent and false alike.
#	Worn is a fact about a thing that can be worn: `equip` says the kind has a
#	place on the body, and `equipped` that this copy is in it. So Equippable?
#	heads one panel holding all three answers to that one question - the slot, the
#	defence, and "Worn now?" - and a thing that cannot be worn is written unworn
#	whatever that box says. The game asks the same two questions of the same two
#	records (ItemProjection, Game._can_equip), so a form cannot state a thing the
#	play will not do.
#	A defence is the one number this form derives rather than types. The box holds
#	the notation a defence is written in - the words a module's own items carry,
#	"+2" and "-1" - and the number the game reads is derived from it at
#	POINTS_PER_ROLL_POINT points a point (ItemSchemas.md §6; a shield whose
#	notation says "+2" is carried as 20). Every other box holds the play's own
#	number, and so does this one where the author types a number with no sign in
#	it, so a box that was right before this reading is read the same way after it.
#	What comes out of the notation is said beside the box rather than kept in it
#	(DefensePoints): a number no one typed is not a thing to type over, and the
#	author writing a shield up watches the row say what the fight will read.
#	Every switch on this form heads a panel of its own (GatedGroup): the rows
#	behind it are live exactly while it is on, and what "off" means is that
#	component's one word rather than this form's. This form never reaches a gated
#	row itself - it asks the group (GatedGroup.refresh).
#	Nothing outside itself is touched, so a headless run can instance the panel
#	and read back what it wrote (test_scripts/character_editor_test.gd).

extends PanelContainer

#The form has changed the shape of the screen - a use row was added or removed -
#	so the editor's focus chain is remade (CharacterEditor._wire_row_focus).
signal rows_changed

const CharacterDocument = preload("res://gamePlay/CharacterDocument.gd")
const ModuleDocument = preload("res://gamePlay/ModuleDocument.gd")
const ItemInstance = preload("res://gamePlay/ItemInstance.gd")
const Gated_Group := preload("res://UserInterface/GatedGroup.tscn")
const Genre_Layer := preload("res://globalScripts/GAL_Lookups.gd")
onready var GAL = Genre_Layer.new()

#What a use's `consumes` says, as this form draws it: nothing (the key is not
#	written), the thing itself (§8's `true`: the use spends the thing and the
#	thing goes), or some of the pool it holds ({charges: n}).
const SPENDS_NOTHING = 0
const SPENDS_THE_THING = 1
const SPENDS_CHARGES = 2

#The id an unnamed thing is read by: a name makes an id (CharacterDocument
#	.default_id), and a thing with no name at all is an item rather than a
#	character.
const UNNAMED_ID = "item"

#How many percentile points a defence's notation is worth by the point: the
#	play's own scale, and the reason a thing written "+2" is carried as the 20 a
#	fight reads (ItemSchemas.md §6: ten percentile points are one point of the
#	twenty-sided roll).
const POINTS_PER_ROLL_POINT := 10

#The record the panel was filled from: what it reads back is this, with the
#	fields it draws written onto it.
var entry = {}

#The panels this form's switches head, in the order they were drawn: each holds
#	its own rows and is asked for their state rather than told it (GatedGroup).
var groups = []

#How many use rows have been made, so each has a name of its own even after one
#	of them has been removed.
var use_rows_made = 0

#The genres the library lists, read once
var genres = null

onready var definition_column = $MarginContainer/Rows/Columns/Definition
onready var carried_column = $MarginContainer/Rows/Columns/Carried
onready var uses_rows = $MarginContainer/Rows/UsesRows


func _ready() -> void:
	_build_form()


#FUNCTION: Build the rows the form is made of
#Params: None
#Returns: Nothing; the definition's rows are built down the left of the form and
#	the instance's down the right
#Notes: A row is a label and the box beside it, the shape a sheet's own rows
#	are (CharacterEditor._add_row), so what a row is comes from the box's name
#	and not from the words on it. The genres are the library's list and not this
#	panel's, so a genre added to the library is a row here without a line of code.
func _build_form() -> void:
	_add_field(definition_column, "ItemName", "Name:", "")
	for genre in _genres():
		_add_field(definition_column, _word_row("name", genre), _genre_label(genre) + ":", "")
	_add_field(definition_column, "ItemDesc", "Description:", "")
	for genre in _genres():
		_add_field(definition_column, _word_row("description", genre), _genre_label(genre) + ":", "")
	#Every aspect the game reads is one switch and the rows behind it, in a panel
	#	of its own (GatedGroup): an aspect is one fact rather than a switch and a
	#	number in two places, so the rows are live exactly while the switch is on.
	#	The word Equippable? is the toolset's own
	#	(Main/screens/wizards/item_creation/item_form.tscn, ItemSchemas.md §3),
	#	because the item schema is one and the two forms are its two homes: the
	#	switch says the kind has a place on the body, and the three rows under it
	#	say where, what it is worth there, and whether this copy is in it.
	var equip = _add_group(definition_column, "EquipBox", "Equippable?")
	_add_field(equip.fields, "EquipSlot", "Slot:", "")
	_add_field(equip.fields, "Defense", "Defence:", "")
	#What the box comes to is said in the box's own row, so the number stands
	#	beside the notation it is derived from rather than in a row of its own an
	#	author has to look away to find.
	_add_aside(_box("Defense"), "DefensePoints")
	_add_check(equip.fields, "EquippedBox", "Worn now?")
	var weapon = _add_group(definition_column, "WeaponBox", "A weapon?")
	_add_field(weapon.fields, "DamageMod", "Attack modifier:", "")
	var container = _add_group(definition_column, "ContainerBox", "Holds things?")
	_add_field(container.fields, "Slots", "Slots:", "")
	var charges = _add_group(definition_column, "ChargesBox", "Has charges?")
	_add_field(charges.fields, "ChargesMax", "Charges:", "")
	_add_field(carried_column, "ChargesLeft", "Charges left:", "")
	_add_field(carried_column, "Quantity", "How many:", "")
	#The Remove button and the button that adds a use are the scene's own
	#	connections: the first is handed back to the screen that removes the panel
	#	(CharacterEditor._wire_item), the way a capability's is (_wire_capability), and
	#	the second is this panel's own.
	_box("ItemName").connect("text_changed", self, "_on_name_typed")
	_box("Defense").connect("text_changed", self, "_on_defense_typed")


#FUNCTION: Fill the form from a record
#Params: the carried record - what a character document's inventory holds
#Returns: Nothing; every drawn box says what the record says, and what the form
#	holds rather than draws is kept for the reading
func set_entry(record: Dictionary) -> void:
	entry = record.duplicate(true)
	_fill()


#FUNCTION: What the form says, as the record it is kept in
#Params: None
#Returns: the carried record the panel shows: the record it was filled from with
#	the fields it draws written onto it, and the id the thing is read by
func read_entry() -> Dictionary:
	var kept = entry.duplicate(true)
	var definition = ModuleDocument.kept_as_definition(_kept_snapshot())
	_write_words(definition, "name", "ItemName")
	_write_words(definition, "description", "ItemDesc")
	_write_aspects(definition)
	_write_uses(definition)
	#A thing with nothing of its own is a thing the module still holds - a record
	#	read in with no snapshot, whose form was left as it was - so the copy is
	#	written only where the panel has something to write, the way a cleared
	#	field comes out of a record rather than being written empty.
	if definition.empty():
		kept.erase("snapshot")
	else:
		kept["snapshot"] = definition
	kept["definition_id"] = definition_id()
	kept["id"] = entry_id()
	_write_carried(kept)
	return kept


#FUNCTION: The id the thing is read by
#Params: None
#Returns: the id the record already had, or the one the name makes
#Notes: A thing picked up in play is read by the id its module gave it, and it
#	keeps that id through this screen however the author renames it: the id is
#	what a use asks after and the name is what a player reads. Only a thing the
#	author made here, with no id yet, is read by its name - made safe the way a
#	character's id is made from theirs.
func definition_id() -> String:
	var named = str(entry.get("definition_id", "")).strip_edges()
	if named != "":
		return named
	var said = str(_box("ItemName").text).strip_edges()
	if said == "":
		return UNNAMED_ID
	var made = CharacterDocument.default_id(said)
	return UNNAMED_ID if made == "character" else made


#FUNCTION: The id the instance is kept under
#Params: None
#Returns: the id the record already had, or the one its definition makes
#Notes: Two things of one kind are two instances, and an instance's id is unique
#	where a definition's need not be: the editor makes them so when it reads the
#	panels (CharacterEditor._free_id).
func entry_id() -> String:
	var named = str(entry.get("id", "")).strip_edges()
	if named != "":
		return named
	return definition_id()


#FUNCTION: Fill every drawn box from the record the panel is holding
#Params: None
#Returns: Nothing; all work done in function
func _fill() -> void:
	var definition = ModuleDocument.kept_as_definition(_kept_snapshot())
	_fill_words("name", definition.get("name"), "ItemName")
	_fill_words("description", definition.get("description"), "ItemDesc")
	var aspects = _object_in(definition, "aspects")
	var equip = _object_in(aspects, "equip")
	_check("EquipBox").pressed = aspects.has("equip")
	_box("EquipSlot").text = str(equip.get("slot", ""))
	_box("Defense").text = _defense_text(equip.get("defense"))
	_show_defense_points()
	var weapon = _object_in(aspects, "weapon")
	_check("WeaponBox").pressed = aspects.has("weapon")
	_box("DamageMod").text = _number_text(weapon.get("damage_modifier"))
	var container = _object_in(aspects, "container")
	_check("ContainerBox").pressed = aspects.has("container")
	_box("Slots").text = _number_text(container.get("slots"))
	var charges = _object_in(aspects, "charges")
	_check("ChargesBox").pressed = aspects.has("charges")
	_box("ChargesMax").text = _number_text(charges.get("max"))
	#Worn is a fact about a thing that can be worn (_write_carried), so a record
	#	that says it is worn while the thing has no place to be worn in - a file
	#	written by hand, or one saved before the two were asked together - is shown
	#	the way the next Save will write it.
	_check("EquippedBox").pressed = \
		aspects.has("equip") and entry.get("equipped") == true
	_box("ChargesLeft").text = _number_text(entry.get("charges_current"))
	_box("Quantity").text = _number_text(entry.get("quantity"))
	_fill_uses(definition.get("uses"))
	_show_id()
	_refresh_aspects()


#FUNCTION: Fill the rows of one of the two texts
#Params: which text ("name" or "description"), the text as the record states it,
#	and the box its default is drawn in
#Returns: Nothing; the default and every genre row are filled
func _fill_words(part: String, written, box_name: String) -> void:
	_box(box_name).text = _text_of(written)
	for genre in _genres():
		_box(_word_row(part, genre)).text = _override_of(written, genre)


#FUNCTION: Write one of the two texts onto the definition
#Params: the definition, which text ("name" or "description"), and the box its
#	default is drawn in
#Returns: Nothing; the text is merged onto what the record had
#Notes: The toolset's merge, key by key: the default and every genre the library
#	lists are written, and an override of a genre it does not list - or a key of
#	the text this form has never heard of - stays as the author wrote it. A text
#	with nothing in it and no override comes out of the record, which is what
#	"cleared in the form" means (the toolset's own item form).
func _write_words(definition: Dictionary, part: String, box_name: String) -> void:
	var held = definition.get(part)
	if typeof(held) != TYPE_DICTIONARY:
		held = {}
	var overrides = []
	for genre in _genres():
		var said = str(_box(_word_row(part, genre)).text).strip_edges()
		if said != "":
			overrides.append({"genre": genre, "value": said})
	var kept_overrides = held.get("overrides")
	if typeof(kept_overrides) == TYPE_ARRAY:
		for one in kept_overrides:
			if typeof(one) == TYPE_DICTIONARY and not _listed(str(one.get("genre", ""))):
				overrides.append(one.duplicate(true))
	var said = str(_box(box_name).text).strip_edges()
	if said == "" and overrides.empty():
		definition.erase(part)
		return
	var written = {"default": said}
	for key in held:
		if key != "default" and key != "overrides":
			written[key] = held[key]
	if not overrides.empty():
		written["overrides"] = overrides
	definition[part] = written


#FUNCTION: Write the four aspects the game reads onto the definition
#Params: the definition
#Returns: Nothing; each aspect is merged onto what the record had, key by key
#Notes: A switch turned off takes the whole aspect out, which is the one thing
#	that does - a weapon with no attack modifier is still a weapon, so its
#	presence is its switch and not its number. Inside an aspect the form owns,
#	the parts it draws are written and the rest is left alone: a weapon's damage
#	and its reach, a charge pool's recharge, an equip's scripts are all still
#	there afterwards.
func _write_aspects(definition: Dictionary) -> void:
	var held = _object_in(definition, "aspects")
	var slots = _box("Slots").text
	var charges = _box("ChargesMax").text
	_write_aspect(definition, "equip", _check("EquipBox").pressed, {
		"slot": str(_box("EquipSlot").text).strip_edges(),
		"defense": _defense_field(_object_in(held, "equip").get("defense"),
			_box("Defense").text),
	})
	_write_aspect(definition, "weapon", _check("WeaponBox").pressed, {
		"damage_modifier": _number_in(_box("DamageMod").text),
	})
	_write_aspect(definition, "container", _check("ContainerBox").pressed, {
		"slots": _number_in(slots),
	})
	_write_aspect(definition, "charges", _check("ChargesBox").pressed, {
		"max": _number_in(charges),
	})


#FUNCTION: Write one aspect
#Params: the definition, the aspect's name, whether the form says the thing has
#	it, and the fields the form draws for it by key: a String, a number, a level,
#	or null for a box that is empty
#Returns: Nothing; the aspect is written, or taken out where the switch is off
func _write_aspect(definition: Dictionary, name: String, on: bool,
		fields: Dictionary) -> void:
	var aspects = _object_at(definition, "aspects")
	if not on:
		aspects.erase(name)
		if aspects.empty():
			definition.erase("aspects")
		return
	var aspect = _object_at(aspects, name)
	for key in fields:
		var said = fields[key]
		if typeof(said) == TYPE_NIL:
			aspect.erase(key)
		elif typeof(said) == TYPE_STRING and said == "":
			aspect.erase(key)
		else:
			aspect[key] = said


#FUNCTION: Write the three values the instance keeps of its own
#Params: the record being written
#Returns: Nothing; a value the form says nothing about comes out of the record
#Notes: Worn is written only for a thing that can be worn, because `equip` is
#	what says the kind has a place on the body: a thing with none is a thing
#	nothing can put on, and the game reads it exactly so (ItemProjection). The
#	switch over it is the gate, the way it is over the slot and the defence, so a
#	form cannot write a thing the play will not do.
func _write_carried(kept: Dictionary) -> void:
	if _check("EquipBox").pressed and _check("EquippedBox").pressed:
		kept["equipped"] = true
	else:
		kept.erase("equipped")
	_write_number(kept, "charges_current", _box("ChargesLeft").text)
	_write_number(kept, "quantity", _box("Quantity").text)


#FUNCTION: Write one number the instance keeps
#Params: the record, the key, and what the box says
#Returns: Nothing; a box left empty takes the key out
func _write_number(kept: Dictionary, key: String, said: String) -> void:
	var number = _number_in(said)
	if number == null:
		kept.erase(key)
	else:
		kept[key] = number


#FUNCTION: Fill the use rows from a definition's uses
#Params: the uses, as the record states them
#Returns: Nothing; the rows are made again from what the record holds
func _fill_uses(uses) -> void:
	for row in uses_rows.get_children():
		uses_rows.remove_child(row)
		row.queue_free()
	if typeof(uses) != TYPE_ARRAY:
		return
	for use in uses:
		if typeof(use) == TYPE_DICTIONARY:
			_add_use_row(use)


#FUNCTION: Add one use row, filled in
#Params: the use it describes
#Returns: Nothing; all work done in function
#Notes: A use is a row of its own rather than a field of the thing, because a
#	thing may be asked several things - a ring worn and rubbed, a staff struck
#	and drunk from. The record it was made from rides along on the row, so what
#	the form does not draw of it (a resolution, a skill gate, what it asks the
#	play to be carrying, a failure's per-genre words) is written back as it was.
func _add_use_row(use: Dictionary) -> void:
	var row = VBoxContainer.new()
	row.name = "Use_%d" % use_rows_made
	use_rows_made = use_rows_made + 1
	uses_rows.add_child(row)
	row.set_meta("use_record", use.duplicate(true))
	var head = HBoxContainer.new()
	row.add_child(head)
	var remove = Button.new()
	remove.name = "But_RemUse"
	remove.text = "Remove Use"
	head.add_child(remove)
	remove.connect("pressed", self, "_on_rem_use_pressed", [row])
	_add_field(row, "UseId", "Use:", "")
	_add_field(row, "Success", "It says:", "")
	_add_field(row, "Empty", "With nothing left:", "")
	_add_field(row, "Stats", "Changes:", "")
	_add_field(row, "Amount", "By:", "")
	_add_option(row, "Consumes", "Spends:",
		["Nothing", "The thing itself", "Some of its charges"])
	_add_field(row, "ConsumesCharges", "Charges:", "")
	_fill_use(row, use)


#FUNCTION: Fill one use row
#Params: the row, and the use it describes
#Returns: Nothing; all work done in function
func _fill_use(row: Node, use: Dictionary) -> void:
	_box_in(row, "UseId").text = str(use.get("id", ""))
	var words = _object_in(use, "description")
	_box_in(row, "Success").text = _text_of(words.get("success"))
	_box_in(row, "Empty").text = _text_of(words.get("empty"))
	var effect = _object_in(use, "effect")
	var stats = effect.get("stats")
	_box_in(row, "Stats").text = PoolStringArray(stats).join(", ") \
		if typeof(stats) == TYPE_ARRAY else ""
	_box_in(row, "Amount").text = _number_text(effect.get("amount"))
	var consumes = use.get("consumes")
	var spends = SPENDS_NOTHING
	if typeof(consumes) == TYPE_BOOL and consumes:
		spends = SPENDS_THE_THING
	elif typeof(consumes) == TYPE_DICTIONARY:
		spends = SPENDS_CHARGES
	_option_in(row, "Consumes").select(spends)
	_box_in(row, "ConsumesCharges").text = _number_text(consumes.get("charges")) \
		if typeof(consumes) == TYPE_DICTIONARY else ""


#FUNCTION: The uses the form is showing
#Params: None
#Returns: the uses, in the order the rows are in
#Notes: A use is its verb: a row with none names nothing to ask a thing and is
#	not written at all, so a row the player added and did not finish says
#	nothing rather than writing a use no one can call.
func _read_uses() -> Array:
	var uses = []
	for row in uses_rows.get_children():
		var use = _read_use(row)
		if not use.empty():
			uses.append(use)
	return uses


#FUNCTION: Read one use row
#Params: the row
#Returns: the use it describes, or {} when the row names no verb
func _read_use(row: Node) -> Dictionary:
	var verb = str(_box_in(row, "UseId").text).strip_edges()
	if verb == "":
		return {}
	var held = row.get_meta("use_record")
	var use = held.duplicate(true) if typeof(held) == TYPE_DICTIONARY else {}
	use["id"] = verb
	var words = _object_at(use, "description")
	_write_text(words, "success", _box_in(row, "Success").text)
	_write_text(words, "empty", _box_in(row, "Empty").text)
	if words.empty():
		use.erase("description")
	var effect = _object_at(use, "effect")
	var stats = _stat_list(_box_in(row, "Stats").text)
	if stats.empty():
		effect.erase("stats")
	else:
		effect["stats"] = stats
	var amount = _level_field(effect.get("amount"), _box_in(row, "Amount").text)
	if amount == null:
		effect.erase("amount")
	else:
		effect["amount"] = amount
	if effect.empty():
		use.erase("effect")
	match _option_in(row, "Consumes").get_selected():
		SPENDS_THE_THING:
			use["consumes"] = true
		SPENDS_CHARGES:
			var spends = _object_at(use, "consumes")
			spends["charges"] = _number_in(_box_in(row, "ConsumesCharges").text, 1)
			use["consumes"] = spends
		_:
			use.erase("consumes")
	return use


#FUNCTION: Write the uses the form is showing onto the definition
#Params: the definition
#Returns: Nothing; a definition with no uses states none
func _write_uses(definition: Dictionary) -> void:
	var uses = _read_uses()
	if uses.empty():
		definition.erase("uses")
	else:
		definition["uses"] = uses


#FUNCTION: Say which id the thing is read by
#Params: None
#Returns: Nothing; the id is shown beside the Remove button
func _show_id() -> void:
	$MarginContainer/Rows/Head/ItemKey.text = "read as " + definition_id()


#FUNCTION: Show the rows of every aspect as its switch says (internal)
#Params: None
#Returns: Nothing; every group is asked to read itself
#Notes: The form asks the group and never a row inside it (GatedGroup.refresh):
#	which rows a switch decides, and what being off does to them, is the
#	component's one reading, so a row cannot be left live under a switch that is
#	off or out of reach under one that is on. Called once the form is filled from
#	a record, whichever way each switch's state arrived there - and by the group
#	itself when a switch is turned.
func _refresh_aspects() -> void:
	for group in groups:
		group.refresh()


#FUNCTION: The name was typed in
#Params: the name, which is not read here
#Returns: Nothing; a thing with no id yet is read by the name, so the row that
#	says which id it is read by follows the name as it is typed
func _on_name_typed(_said: String) -> void:
	if str(entry.get("definition_id", "")).strip_edges() == "":
		_show_id()


#FUNCTION: The defence was typed in
#Params: what the box says, which is read from the box and not from here
#Returns: Nothing; the number beside the box follows the notation as it is
#	written, so an author sees what the game will read while writing it
func _on_defense_typed(_said: String) -> void:
	_show_defense_points()


func _on_group_changed() -> void:
	emit_signal("rows_changed")


func _on_But_AddUse_pressed() -> void:
	_add_use_row({})
	emit_signal("rows_changed")


func _on_rem_use_pressed(row: Node) -> void:
	uses_rows.remove_child(row)
	row.queue_free()
	emit_signal("rows_changed")


#FUNCTION: A switch and the rows it decides, added to a column of the form
#Params: the column, the name the switch is read back by, and the words on it
#Returns: the group, whose `fields` are where its rows are added
#Notes: The panel is a scene of its own (UserInterface/GatedGroup.tscn), so what
#	being off does is stated in one place for every switch on every form that has
#	one. The group holds its rows and hands them their state; the form reads them
#	back by name and never reaches in to set them.
func _add_group(parent: Node, gate_name: String, gate_words: String):
	var group = Gated_Group.instance()
	group.name = gate_name + "Panel"
	parent.add_child(group)
	group.gate.name = gate_name
	group.gate.text = gate_words
	group.connect("rows_changed", self, "_on_group_changed")
	groups.append(group)
	return group


#FUNCTION: A labelled box, added to a column of the form
#Params: the column, the name the box is read back by, the label beside it, and
#	what it says
#Returns: the box
func _add_field(parent: Node, box_name: String, label: String, said: String) -> LineEdit:
	var row = HBoxContainer.new()
	parent.add_child(row)
	var words = Label.new()
	words.text = label
	words.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(words)
	var box = LineEdit.new()
	box.name = box_name
	box.text = said
	box.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(box)
	return box


#FUNCTION: The words a row says about its own box, added to that box's row
#Params: the box, and the name the words are read back by
#Returns: the label
#Notes: In the box's own row rather than a row of its own, so what is derived
#	from a box stands beside it and the author reads the two together. The row is
#	what a group fades and what a group's walk over its controls meets
#	(GatedGroup._set_row_live), and a Label is the one kind that walk leaves
#	alone, which is what a row that says something rather than asks for something
#	wants: it is not a stop on the way through the screen.
func _add_aside(box: LineEdit, label_name: String) -> Label:
	var words = Label.new()
	words.name = label_name
	words.size_flags_vertical = SIZE_SHRINK_CENTER
	box.get_parent().add_child(words)
	return words


#FUNCTION: A switch, added to a column of the form
#Params: the column, the name it is read back by, and the words on it
#Returns: the switch
#Notes: In a row of its own, the shape a field is drawn in, because a switch
#	behind another switch is a row of a group like any other: it is faded and put
#	out of reach with the fields beside it (GatedGroup).
func _add_check(parent: Node, box_name: String, label: String) -> CheckBox:
	var row = HBoxContainer.new()
	parent.add_child(row)
	var box = CheckBox.new()
	box.name = box_name
	box.text = label
	row.add_child(box)
	return box


#FUNCTION: A choice of a few things, added to a column of the form
#Params: the column, the name it is read back by, the label beside it, and the
#	words of each choice
#Returns: the choice
func _add_option(parent: Node, box_name: String, label: String, choices: Array) -> OptionButton:
	var row = HBoxContainer.new()
	parent.add_child(row)
	var words = Label.new()
	words.text = label
	words.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(words)
	var box = OptionButton.new()
	box.name = box_name
	for choice in choices:
		box.add_item(str(choice))
	row.add_child(box)
	return box


func _box(box_name: String) -> LineEdit:
	return find_node(box_name, true, false) as LineEdit


func _box_in(row: Node, box_name: String) -> LineEdit:
	return row.find_node(box_name, true, false) as LineEdit


func _check(box_name: String) -> CheckBox:
	return find_node(box_name, true, false) as CheckBox


#The words a row says about its box, by the name they are read back by
func _label(label_name: String) -> Label:
	return find_node(label_name, true, false) as Label


func _option_in(row: Node, box_name: String) -> OptionButton:
	return row.find_node(box_name, true, false) as OptionButton


func _kept_snapshot() -> Dictionary:
	var kept = entry.get("snapshot")
	if typeof(kept) == TYPE_DICTIONARY:
		return kept
	return {}


func _genres() -> Array:
	if genres == null:
		genres = []
		for genre in GAL.get_genre_options():
			genres.append(str(genre))
	return genres


func _listed(genre: String) -> bool:
	return _genres().has(genre)


#FUNCTION: What a genre's own row is labelled
#Params: the genre's id
#Returns: the name the library gives it, or the id where it has none
#Notes: `get_genre_shown`, not `get_genre_label`: a row that names a value says
#	the id and the name together, and this is a row an author types in, whose
#	label is a word beside a box (the sheet's own rows, CharacterEditor._add_row,
#	say "PROFESSION" and not an id). The id-and-name form is half again as wide,
#	and a form is two columns wide already.
func _genre_label(genre: String) -> String:
	return str(GAL.get_genre_shown(genre))


#FUNCTION: The name of the box a genre's override of one text is drawn in
func _word_row(part: String, genre: String) -> String:
	return ("NameOf_" if part == "name" else "DescOf_") + genre


#FUNCTION: One of a text's two words, as a record states them
#Params: the text as the record states it - {default, overrides?} - or nothing
#Returns: the default, or "" when the record has none
func _text_of(written) -> String:
	if typeof(written) != TYPE_DICTIONARY:
		return ""
	return str(written.get("default", ""))


#FUNCTION: What one genre says a text is, where it says something
#Params: the text as the record states it, and the genre
#Returns: the override's words, or "" when the genre says nothing
func _override_of(written, genre: String) -> String:
	if typeof(written) != TYPE_DICTIONARY:
		return ""
	var overrides = written.get("overrides")
	if typeof(overrides) != TYPE_ARRAY:
		return ""
	for one in overrides:
		if typeof(one) == TYPE_DICTIONARY and str(one.get("genre", "")) == genre:
			return str(one.get("value", ""))
	return ""


#FUNCTION: A number box, as a record states it
#Params: what the record holds under the key - a number, a level, or nothing
#Returns: the number written out, or "" where there is none to read
#Notes: A level is read for its backend, which is the number the game reads
#	while the scale is undecided (#122); what it was written as is what the row
#	beside it is for, and a level this form does not change keeps its own words.
func _number_text(written) -> String:
	if ItemInstance.is_number(written):
		return str(int(written))
	var number = _level_number(written)
	if number == null:
		return ""
	return str(number)


#FUNCTION: The number a definition's level comes to
#Params: the level as the record states it - {raw, backend} - or a bare number
#Returns: the number, or null where there is none the game can read
func _level_number(written):
	if ItemInstance.is_number(written):
		return int(written)
	if typeof(written) == TYPE_DICTIONARY and ItemInstance.is_number(written.get("backend")):
		return int(written["backend"])
	return null


#FUNCTION: A level, as this form writes one
#Params: what the record had under the key, and what the box says
#Returns: the level, or null where the box is empty
#Notes: The number is the one the game reads, and the words are the number as
#	it was typed; a level that already said the same number is kept exactly as it
#	was, so a notation this form has no row for (+1D, waiting on the damage scale
#	of #122) is held rather than overwritten with a number the author did not
#	type.
func _level_field(had, said: String):
	var number = _number_in(said)
	if number == null:
		return null
	if typeof(had) == TYPE_DICTIONARY and ItemInstance.is_number(had.get("backend")) \
			and int(had["backend"]) == number:
		return had.duplicate(true)
	var level = {"raw": str(number).strip_edges(), "backend": number}
	if typeof(had) == TYPE_DICTIONARY:
		for key in had:
			if key != "raw" and key != "backend":
				level[key] = had[key]
	return level


#FUNCTION: A defence, as a record states it, in the words this form shows it in
#Params: what the record holds under the key - a level, a number, or nothing
#Returns: the notation the record carries, or the play's number where it carries
#	no words of its own, or "" where it says nothing at all
#Notes: The author's own words win over the number, so a thing a module wrote
#	shows as it was written - "+2", or a notation this form cannot derive a
#	number from - rather than being restated in this form's own terms, and a
#	notation that states no number still reads back to the author instead of
#	disappearing. Every other box on this form holds the play's number, which is
#	what a record with no words of its own is shown as.
func _defense_text(written) -> String:
	if typeof(written) == TYPE_DICTIONARY:
		var said = str(written.get("raw", "")).strip_edges()
		if said != "":
			return said
	return _number_text(written)


#FUNCTION: The number a defence written in the notation comes to
#Params: what the box says
#Returns: the number the game reads, or null where the box says what no scale
#	here can read
#Notes: A defence is written in the notation and the sign is what says so: "+2"
#	and "-1" are the words a module's own items carry, and a point of that
#	notation is POINTS_PER_ROLL_POINT points of the play's own scale - §6's
#	arithmetic and not this form's invention, §6 putting a shield's "+2" at 20 and
#	calling the scale the one the fight rolls against.
#	A number with no sign in it is left as the play's number, the way every other
#	box on this form holds one, so a defence that was entered here before this
#	reading is read the same way after it.
#	Anything else is words no scale here can read - a defence another system
#	writes as dice, "+1D+2", which is #122's converter to read and nothing does
#	yet - and comes to null rather than to whatever int() makes of the dice, the
#	rule ItemProjection.level_number follows for a level it cannot read.
func _points_of_notation(said: String):
	var text = said.strip_edges()
	if text == "":
		return null
	if not text.begins_with("+") and not text.begins_with("-"):
		return _number_in(text)
	var points = _number_in(text.substr(1, text.length() - 1))
	return null if points == null else points * POINTS_PER_ROLL_POINT


#FUNCTION: A defence, as this form writes one
#Params: what the record had under the key, and what the box says
#Returns: the level, or null where the box is empty
#Notes: A level the box has not changed is kept exactly as it was, words and
#	number alike, so opening a thing and saving it restates no notation and takes
#	no number away from one this form cannot derive: the number a record already
#	carried is never replaced by a number nobody wrote. What the author types
#	instead is the notation, kept as `raw`, with the number the game reads derived
#	from it (_points_of_notation).
func _defense_field(had, said: String):
	var text = said.strip_edges()
	if text == "":
		return null
	if typeof(had) == TYPE_DICTIONARY and text == _defense_text(had):
		return had.duplicate(true)
	var level = {"raw": text, "backend": _points_of_notation(text)}
	if typeof(had) == TYPE_DICTIONARY:
		for key in had:
			if key != "raw" and key != "backend":
				level[key] = had[key]
	return level


#FUNCTION: The defence the record the panel is holding carries
#Params: None
#Returns: what the record holds under the key - a level, a number, or nothing
func _kept_defense():
	var definition = ModuleDocument.kept_as_definition(_kept_snapshot())
	return _object_in(_object_in(definition, "aspects"), "equip").get("defense")


#FUNCTION: The number a defence will be read as
#Params: what the record holds now, and what the box says
#Returns: the number the game reads after this form is saved, or null where
#	there is no number to read
#Notes: A box the author has changed is read as the notation it now holds
#	(_points_of_notation). A box still saying what the record said is the record's
#	own level, which is kept exactly as it stands (_defense_field), so the number
#	shown is the number that will be kept: where a record's words and its number
#	disagree from the start, the row says the number the thing is actually read
#	by rather than one this form would derive over it.
func _defense_points(had, said: String):
	if typeof(had) == TYPE_DICTIONARY and said.strip_edges() == _defense_text(had):
		return _level_number(had)
	return _points_of_notation(said)


#FUNCTION: What the row beside a defence's box says
#Params: what the record holds now, and what the box says
#Returns: the number the game will read, "no number" where the box holds words
#	no scale here can read, or "" where the box says nothing at all
#Notes: "no number" is a thing said rather than a blank: a defence written as
#	dice is a defence the author meant and the game cannot yet read (#122), and a
#	row that said nothing there would read as a box nothing was typed in.
func _defense_points_text(had, said: String) -> String:
	var points = _defense_points(had, said)
	if points != null:
		return "= " + str(points)
	return "" if said.strip_edges() == "" else "no number"


#FUNCTION: Say the number the defence box comes to
#Params: None
#Returns: Nothing; the words beside the box follow the record and the box
func _show_defense_points() -> void:
	_label("DefensePoints").text = _defense_points_text(_kept_defense(),
		_box("Defense").text)


#FUNCTION: The whole number a box says
#Params: what the box says, and the number an empty box is worth
#Returns: the number, or null where the box says nothing or says what is not a
#	number
#Notes: Godot 3.5's int() reads the digits out of whatever it is given - "3D6+3"
#	comes to 363 and "abc" to 0 - so it never says whether a box held a number.
#	This is the check that does, in the panel's own words rather than the
#	engine's: a whole number, with a sign, and nothing else.
func _number_in(said: String, when_empty = null):
	var text = said.strip_edges()
	if text == "":
		return when_empty
	if text.begins_with("-"):
		text = text.substr(1, text.length() - 1)
	if text == "":
		return when_empty
	for i in range(text.length()):
		if text[i] < "0" or text[i] > "9":
			return when_empty
	return int(said.strip_edges())


#FUNCTION: The names a box lists, as the array a use's effect states them
#Params: what the box says, one name after another with commas between
#Returns: the names, with nothing left in them but the names
func _stat_list(said: String) -> Array:
	var stats = []
	for name in said.split(",", true):
		var trimmed = str(name).strip_edges()
		if trimmed != "" and not stats.has(trimmed):
			stats.append(trimmed)
	return stats


#FUNCTION: Write one of a use's words
#Params: the words object, the key, and what the box says
#Returns: Nothing; the key comes out where the box says nothing
func _write_text(words: Dictionary, key: String, said: String) -> void:
	var trimmed = said.strip_edges()
	if trimmed == "":
		words.erase(key)
	else:
		words[key] = {"default": trimmed}


#FUNCTION: The object under a key, made where there is none (internal)
#Notes: The merge reads the record's own object before writing to it, so a key
#	this form does not draw keeps its value; merging onto something that is not
#	an object is not possible, so a record shaped that way is replaced.
func _object_at(parent: Dictionary, key: String) -> Dictionary:
	if not parent.has(key) or typeof(parent[key]) != TYPE_DICTIONARY:
		parent[key] = {}
	return parent[key]


func _object_in(parent: Dictionary, key: String) -> Dictionary:
	if typeof(parent.get(key)) == TYPE_DICTIONARY:
		return parent[key]
	return {}
