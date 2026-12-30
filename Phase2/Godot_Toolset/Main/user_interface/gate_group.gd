#GATE GROUP:
#	One capability gate's widgets: the switch saying a gate is wanted, the
#	capability, the threshold it is compared against, and the words said when it
#	falls short. Held as a group because the same four are drawn twice - on the
#	item and on a use - and a gate is one field, so both places read and write it
#	the same way. The switch and the rows it decides are drawn by gated_group.gd,
#	the same as every other aspect a form turns on and off.
#
#	A gate is a capability the character must have, a threshold they are compared
#	against - no roll - and what they are told when they fall short
#	(ItemSchemas.md §4). The threshold is a level like every other: the author's
#	notation and the number the game compares, written together, with the number
#	left null while nothing is entered (#120). The object the record already holds
#	is read first and merged onto, so a key no form draws - the per-genre words
#	behind a refusal - stays as the author wrote it, and a threshold or a refusal
#	cleared to nothing comes out.

extends Reference

var check = null
var skill_edit = null
var level_edit = null
var level_spin = null
var refusal_edit = null


func _init(gate_check, skill, level_raw, level_number, refusal) -> void:
	check = gate_check
	skill_edit = skill
	level_edit = level_raw
	level_spin = level_number
	refusal_edit = refusal


#FUNCTION: What the gate's widgets show
#Params: the gate object the record holds, or anything else for none
#Returns: nothing
func fill(gate) -> void:
	check.pressed = false
	skill_edit.text = ""
	level_edit.text = ""
	level_spin.value = 0
	refusal_edit.text = ""
	if typeof(gate) != TYPE_DICTIONARY or gate.empty():
		return
	check.pressed = true
	skill_edit.text = str(gate.get("skill", ""))
	var level = gate.get("required_level", {})
	if typeof(level) == TYPE_DICTIONARY:
		level_edit.text = str(level.get("raw", ""))
		# Godot 3.5's JSON parses every number as TYPE_REAL, so a number written
		# as 3 in the file arrives as 3.0 and a check for an int would miss it.
		var backend = level.get("backend")
		if typeof(backend) == TYPE_INT or typeof(backend) == TYPE_REAL:
			level_spin.value = int(backend)
	var refusal = gate.get("refusal", {})
	if typeof(refusal) == TYPE_DICTIONARY:
		refusal_edit.text = str(refusal.get("default", ""))


#FUNCTION: The gate to write, or an empty object when none is asked for
#Params: the object the record already holds, the message list to add a problem
#	to, and how the screen holding this group words "a gate needs a capability"
#Returns: the skill_gate object
func collect(held, errors: Array, missing: String) -> Dictionary:
	if not check.pressed:
		return {}
	var gate = held.duplicate(true) if typeof(held) == TYPE_DICTIONARY else {}
	var skill = skill_edit.text.strip_edges()
	if skill == "":
		errors.append(missing)
	gate["skill"] = skill
	var level_raw = level_edit.text.strip_edges()
	var level_backend = int(level_spin.value)
	if level_raw != "" or level_backend != 0:
		var level = gate.get("required_level", {})
		if typeof(level) != TYPE_DICTIONARY:
			level = {}
		level["raw"] = level_raw
		level["backend"] = level_backend if level_backend != 0 else null
		gate["required_level"] = level
	else:
		gate.erase("required_level")
	var refusal_text = refusal_edit.text.strip_edges()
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
