#ITEM PROJECTION:
#	What a thing a character is wearing is worth in a fight, as abilities
#	(ItemSchemas.md §5, the fifth layer; Char_Ability says why a projection is one
#	of those and not a capability). The item supplies damage, range, defence and
#	charges; the character supplies the score, from `skill_gate.skill`, so what a
#	thing comes to is a fact about the pair and not about either end. That is why
#	it is derived here and handed over rather than written anywhere: a shield's
#	bonus that reached the sheet's own lists would be written into the character
#	by the next save and would outlive the shield, and set_defense() sums into a
#	value a save persists (ItemSchemas.md §5's consequence of composition).
#	Two aspects project. `weapon` becomes the value a fight attacks with
#	(attack = true) and `equip.defense` the one a fight defends with (defend =
#	true, the flag set_defense() sums). One thing may carry both -- a shield that
#	is also a bash -- and it then projects onto two records rather than one,
#	because one number cannot be both a bash accuracy and a defence contribution;
#	§5 names the second with a suffix, so a small shield is `small_shield` and
#	`small_shield_defense`.
#	Only a thing that is worn and can be worn projects. The two halves are the two
#	records: `equip` names the place on the body the definition gives the kind,
#	and `equipped` is the instance's flag saying this copy is in it
#	(Game._can_equip, Game._equip). A definition with no place to be worn in is a
#	thing nothing can put on, so a record that says it is worn anyway - written by
#	hand, or by a form that let the two disagree - projects nothing: a kind says
#	what can be done with it, and one copy cannot state what its kind cannot.
#	The numbers a definition writes are read for the backend the author entered
#	(§6). The damage and defence scales are not decided yet (#122), so a level
#	with no backend contributes nothing rather than whatever int() makes of the
#	dice; `weapon.damage` itself is not read at all, because a fight's damage is
#	unchanged by this and an item changes whether you are hit, not how hard.
#	Nothing here touches the scene tree, so a headless MainLoop can exercise it.

extends Reference

const Ability := preload("res://globalScripts/Char_Ability.gd")
const ItemInstance := preload("res://gamePlay/ItemInstance.gd")

#The suffix §5 gives the second of the two records a thing projects onto.
const DEFENSE_SUFFIX := "_defense"

#The name a projected value is marked engine-side with, the way the
#	conversion marks the backend values it writes (playerCharacterTemplate
#	.ensure_derived): "NA" says this is not a row of the character's own, so a
#	projection cannot be read back as one of the system's values. The sheet is
#	never given one to show in any case (Game_toDisplay is false).
const NOT_A_ROW := "NA"


#FUNCTION: The values a worn thing projects
#Params: the definition the thing is an instance of, the instance record, and the
#	character wearing it
#Returns: an Array of Char_Ability, empty for a thing that is not worn and for
#	one whose definition states nothing to project
#Notes: New objects every time, so nothing can write one back into a character by
#	accident. The definition is the one the thing is read by, which for a thing
#	carried off a module is the copy it took with it rather than what the loaded
#	module says now (Game._definition_of): so a thing carried in from another
#	module - or one the character wrote for themselves - is worth what §5's
#	snapshot states, and what the module says only where the copy is silent.
static func project(definition: Dictionary, record: Dictionary, character) -> Array:
	var projected = []
	if typeof(definition) != TYPE_DICTIONARY or typeof(record) != TYPE_DICTIONARY:
		return projected
	var worn = record.get("equipped")
	if typeof(worn) != TYPE_BOOL or not worn:
		return projected
	var aspects = definition.get("aspects")
	if typeof(aspects) != TYPE_DICTIONARY:
		return projected
	#Worn is a place on the body, and `equip` is what names it: a thing with no
	#	place to be worn in is a thing nothing can put on (Game._can_equip), so a
	#	record that says it is worn projects nothing. Asked here and not left to
	#	whoever wrote the record, because a save and a hand-edited file both
	#	reach this without passing a form.
	var equip = aspects.get("equip")
	if typeof(equip) != TYPE_DICTIONARY:
		return projected
	var definition_id = str(definition.get("id", ""))
	var weapon = aspects.get("weapon")
	if typeof(weapon) == TYPE_DICTIONARY:
		projected.append(_weapon_ability(definition_id, definition, weapon, character))
	projected.append(_defense_ability(definition_id, equip))
	return projected


#FUNCTION: What a definition's level comes to
#Params: the level as the module writes it - {raw, backend}, §6 - or a bare
#	number in a field the schema states as one
#Returns: the backend number, or 0 where there is none to read
#Notes: §6's rule for a scale that is not decided: the raw notation is what the
#	author wrote and the backend is the number the game reads, entered by hand
#	until #122 settles the scales. A level with no backend yet - "+1D" written
#	before there is a scale to read it in - comes to nothing, rather than to
#	whatever int() makes of the dice: int("+1D") skips the junk and keeps the 1,
#	which is a number the author never wrote. The same reading is the one a use's
#	effect amount gets (Game._amount_of), so a definition's numbers are read one
#	way wherever the game reads them.
static func level_number(written) -> int:
	if ItemInstance.is_number(written):
		return int(written)
	if typeof(written) != TYPE_DICTIONARY:
		return 0
	if ItemInstance.is_number(written.get("backend")):
		return int(written["backend"])
	return 0


#FUNCTION: The value a weapon projects (internal)
#Params: the definition's id, the definition (for its skill_gate), the weapon
#	aspect, and the character
#Returns: a Char_Ability carrying attack
#Notes: Named by the definition's own id, which is the first of the pair §5's
#	suffix convention marks the second of.
static func _weapon_ability(definition_id: String, definition: Dictionary,
		weapon: Dictionary, character):
	var ability = Ability.new()
	ability.name = definition_id
	ability.attack = true
	ability.Game_toDisplay = false
	ability.Game_Name = NOT_A_ROW
	ability.score = _skill_score(definition, character)
	ability.modifier = level_number(weapon.get("damage_modifier"))
	return ability


#FUNCTION: The value a worn thing defends with (internal)
#Params: the definition's id, and its equip aspect
#Returns: a Char_Ability carrying defend
#Notes: score 0 and the whole of it in the modifier, because nothing about the
#	character supplies a defence: what a shield is worth is the definition's
#	number alone (§5). A thing whose equip states no readable defence is still
#	projected, contributing 0, so that what is worn answers to its name either
#	way.
static func _defense_ability(definition_id: String, equip: Dictionary):
	var ability = Ability.new()
	ability.name = definition_id + DEFENSE_SUFFIX
	ability.defend = true
	ability.Game_toDisplay = false
	ability.Game_Name = NOT_A_ROW
	ability.modifier = level_number(equip.get("defense"))
	return ability


#FUNCTION: What the character brings to a weapon (internal)
#Params: the definition (for its skill_gate), and the character
#Returns: the score of the value the gate names, or 0 where it names none or
#	names something this character has not got
#Notes: §5 - "the character supplies score, from skill_gate.skill" - so a
#	character with no such value attacks with the weapon alone, which is what a
#	thing whose module asks no skill of means. The gate's own required_level is
#	the threshold that decides whether the character may use the thing at all,
#	which is a pre-check this game does not make yet (#120); what is read here is
#	only which value the author said the thing is used with.
#	Matched by name and case-insensitively, the way PcConflictStats finds the
#	values it needs, and the value's score alone: its modifier is what an effect
#	active on the character adds, and that belongs to the effect.
#	Looked for across the whole sheet (sheet_values) rather than in
#	player_capabilities, where a learned skill would sit: a gate names a name, and
#	nothing here decides which half of a character it came from.
static func _skill_score(definition: Dictionary, character) -> int:
	if character == null:
		return 0
	var gate = definition.get("skill_gate")
	if typeof(gate) != TYPE_DICTIONARY:
		return 0
	var skill = str(gate.get("skill", "")).strip_edges()
	if skill == "":
		return 0
	for cap in character.sheet_values():
		if cap != null and str(cap.name).to_upper() == skill.to_upper():
			return int(cap.score)
	return 0
