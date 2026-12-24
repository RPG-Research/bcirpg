#ITEM INSTANCE:
#	One runtime item and where it is (ItemSchemas.md §5):
#	{ id, definition_id, source_module, quantity, charges_current, equipped,
#	takeable, container_contents, snapshot, placement }.
#	Instances are created by the game, never authored, so this file only checks
#	them — during the character's inventory (#126, the character is the
#	container, so an entry states no placement) and during a save's world
#	placements (a space or another instance holds it). Both the character
#	document and the save validate through here so the two cannot drift apart.
#	Nothing here touches the scene tree, so a headless MainLoop can exercise it.

extends Reference


#FUNCTION: Check one instance
#Params: the record, its JSON path, the ids seen so far (this instance's id is
#	recorded), the errors array, and whether it is a world placement
#Returns: Nothing
#Notes: A world placement must say where it is and may be held by a space or
#	another instance; the holder being an instance is recorded in `targets` for
#	the caller to resolve once every id is known. An inventory entry must state
#	no placement: the character is the container.
static func validate(record, path: String, ids: Dictionary, errors: Array,
		world: bool, targets: Array = []) -> void:
	if typeof(record) != TYPE_DICTIONARY:
		errors.append(path + ": not an object")
		return
	var id = record.get("id")
	if not non_empty_string(id):
		errors.append(path + ".id: missing or not a non-empty string")
	elif ids.has(id):
		errors.append(path + ".id: duplicate instance id '" + id + "'")
	else:
		ids[id] = true
	if not non_empty_string(record.get("definition_id")):
		errors.append(path + ".definition_id: missing or not a non-empty string")
	if not non_empty_string(record.get("source_module")):
		errors.append(path + ".source_module: missing or not a non-empty string")
	if record.has("quantity") and not is_number(record["quantity"]):
		errors.append(path + ".quantity: not a number")
	if record.has("charges_current") and not is_number(record["charges_current"]):
		errors.append(path + ".charges_current: not a number")
	if record.has("equipped") and typeof(record["equipped"]) != TYPE_BOOL:
		errors.append(path + ".equipped: not a bool")
	#Whether a player may carry this off where it stands. It is the placement's
	#	flag, not the definition's: what the module says about a placement is what
	#	a room reads (ModuleSchemas.md §4's `takeable`), and it travels onto the
	#	instance so a save remembers it and so a thing put down can be picked up
	#	again (Game._holder_verbs).
	if record.has("takeable") and typeof(record["takeable"]) != TYPE_BOOL:
		errors.append(path + ".takeable: not a bool")
	if record.has("snapshot") and typeof(record["snapshot"]) != TYPE_DICTIONARY:
		errors.append(path + ".snapshot: not an object")
	if record.has("container_contents"):
		_validate_contents(record["container_contents"],
			path + ".container_contents", errors)
	if world:
		_validate_placement(record.get("placement"), path + ".placement",
			targets, errors)
	elif record.has("placement"):
		errors.append(path + ".placement: an inventory entry states no placement; " +
			"the character holds it")


#FUNCTION: Check a container's contents
#Params: the list, its JSON path, the errors array
#Returns: Nothing
#Notes: Contents are inline records — nothing addresses them, so they need no
#	id and state no placement of their own. What one of them holds is the same
#	kind of list one level in (a chest's contents may hold a box of its own), so
#	this is checked the same way there as here.
static func _validate_contents(contents, path: String, errors: Array) -> void:
	if typeof(contents) != TYPE_ARRAY:
		errors.append(path + ": not an array")
		return
	for i in range(contents.size()):
		var record = contents[i]
		var item_path = path + "[%d]" % i
		if typeof(record) != TYPE_DICTIONARY:
			errors.append(item_path + ": not an object")
			continue
		if not non_empty_string(record.get("definition_id")):
			errors.append(item_path + ".definition_id: missing or not a non-empty string")
		if not non_empty_string(record.get("source_module")):
			errors.append(item_path + ".source_module: missing or not a non-empty string")
		for field in ["quantity", "charges_current"]:
			if record.has(field) and not is_number(record[field]):
				errors.append(item_path + ".%s: not a number" % field)
		if record.has("takeable") and typeof(record["takeable"]) != TYPE_BOOL:
			errors.append(item_path + ".takeable: not a bool")
		if record.has("container_contents"):
			_validate_contents(record["container_contents"],
				item_path + ".container_contents", errors)


static func _validate_placement(placement, path: String, targets: Array,
		errors: Array) -> void:
	if typeof(placement) != TYPE_DICTIONARY:
		errors.append(path + ": missing or not an object")
		return
	match placement.get("holder"):
		"space":
			for field in ["region", "location", "space"]:
				if not non_empty_string(placement.get(field)):
					errors.append(path + ".%s: missing or not a non-empty string" % field)
		"instance":
			if not non_empty_string(placement.get("instance")):
				errors.append(path + ".instance: missing or not a non-empty string")
			else:
				targets.append({"path": path, "id": placement["instance"]})
		_:
			errors.append(path + ".holder: missing or not 'space' or 'instance'; " +
				"a character's items are held by the character document")


static func non_empty_string(value) -> bool:
	return typeof(value) == TYPE_STRING and value != ""


static func is_number(value) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_REAL