#ITEM DOCUMENT:
#	Load, validate and save a per-module items file (JSON).
#	The document is data, not a file: this class takes paths from the caller so the
#	same document can later live inside a module JSON without changing the callers.
#	Ownership is by section. Every writer declares the sections it changed; a save
#	from a stale revision merges the changed sections when untouched elsewhere and
#	refuses when they were.
#	The file says which module it belongs to and which game system its numbers are
#	written in, both once at the top: the system belongs to the module rather than
#	to each item, so one file cannot hold items that disagree about it. Written
#	before this, the system sits on each item - read here, never rewritten on load.

extends Reference

const GameSystems = preload("res://middleware/systems/GameSystems.gd")

const VERSION = "item-schema-draft-1"

const SECTIONS = ["_notes", "version", "module", "system", "item_definitions", "provisions"]

const ASPECTS = ["weapon", "equip", "container", "charges", "plot", "scripts"]

const RESOLUTIONS = ["auto", "check", "contested"]

const RANGES = ["melee", "thrown", "ranged"]

const MESSAGES = ["success", "failure", "empty"]


#FUNCTION: The empty document
#Returns: a document for a file that is not there yet
#Notes: The system is the toolset's default rather than empty, because every
#	file states one: a document that saves is a document that names the system
#	its numbers are written in, and an author opening the wizard on a file that
#	does not exist yet is shown the one their items will be written in.
func empty_document() -> Dictionary:
	return {
		"_notes": [],
		"version": VERSION,
		"module": "",
		"system": GameSystems.DEFAULT,
		"item_definitions": [],
		"provisions": [],
	}


#FUNCTION: Load
#Params: path to an items file
#Returns: {ok, exists, doc, revision, errors}
#Notes: Absence is "no items", not an error. Parse failures and dangling
#	references are errors; unknown and deferred fields are tolerated.
func load_path(path: String) -> Dictionary:
	var out = {"ok": true, "exists": false, "doc": {}, "revision": "", "errors": []}
	var f = File.new()
	if not f.file_exists(path):
		out.doc = empty_document()
		return out
	out.exists = true
	var text = _read_text(path)
	if text == null:
		out.ok = false
		out.errors.append("cannot read: " + path)
		out.doc = empty_document()
		return out
	out.revision = text.md5_text()
	var parsed = JSON.parse(text)
	if parsed.error != OK:
		out.ok = false
		out.errors.append("parse error at line %d: %s" % [parsed.error_line, path])
		out.doc = empty_document()
		return out
	if typeof(parsed.result) != TYPE_DICTIONARY:
		out.ok = false
		out.errors.append("top level is not an object: " + path)
		out.doc = empty_document()
		return out
	out.doc = parsed.result
	out.errors = validate(out.doc, false)
	if not out.errors.empty():
		out.ok = false
	return out


#FUNCTION: Validate
#Params: document, strict (save) or tolerant (load)
#Returns: array of messages; empty means valid
#Notes: Tolerant mode checks identity, duplication and reference integrity only.
#	Strict mode adds the shapes and cross-field dependencies.
func validate(doc: Dictionary, strict: bool) -> Array:
	var errors = []
	if typeof(doc) != TYPE_DICTIONARY:
		errors.append("document is not an object")
		return errors
	if not doc.has("item_definitions") or typeof(doc["item_definitions"]) != TYPE_ARRAY:
		errors.append("item_definitions: missing or not an array")
		return errors
	if strict:
		if not doc.has("version") or typeof(doc["version"]) != TYPE_STRING:
			errors.append("version: missing or not a string")
		if doc.has("module") and typeof(doc["module"]) != TYPE_STRING:
			errors.append("module: not a string")
		if not doc.has("system") or typeof(doc["system"]) != TYPE_STRING or doc["system"] == "":
			errors.append("system: missing or empty")
		if doc.has("provisions") and typeof(doc["provisions"]) != TYPE_ARRAY:
			errors.append("provisions: not an array")

	var ids = {}
	for i in range(doc["item_definitions"].size()):
		var definition = doc["item_definitions"][i]
		var path = "item_definitions[%d]" % i
		if typeof(definition) != TYPE_DICTIONARY:
			errors.append(path + ": not an object")
			continue
		if not definition.has("id") or typeof(definition["id"]) != TYPE_STRING or definition["id"] == "":
			errors.append(path + ".id: missing or empty")
		elif ids.has(definition["id"]):
			errors.append(path + ".id: duplicate " + str(definition["id"]))
		else:
			ids[definition["id"]] = true
		if strict:
			errors.append_array(_validate_definition(definition, path))

	errors.append_array(_validate_provisions(doc, ids))
	return errors


#FUNCTION: System
#Params: a document
#Returns: the module's game system, or "" when the document says nothing usable
#Notes: The system belongs to the module, so the file carries it once, at the
#	top, beside the module it names. Files written before that carry it on each
#	item - the wizard stamped every one it made - so they are read here rather
#	than rewritten on load: a load that put a key into the document the file does
#	not have would make the next save read its own lift as another writer's
#	change to a section this run never touched. Items that disagree say nothing,
#	and the caller falls back the way it does for a file with no items yet.
func system_of(doc: Dictionary) -> String:
	if typeof(doc) != TYPE_DICTIONARY:
		return ""
	if doc.has("system") and typeof(doc["system"]) == TYPE_STRING and doc["system"] != "":
		return doc["system"]
	var agreed = ""
	for definition in doc.get("item_definitions", []):
		if typeof(definition) != TYPE_DICTIONARY:
			continue
		var each = str(definition.get("system", ""))
		if each == "":
			continue
		if agreed == "":
			agreed = each
		elif agreed != each:
			return ""
	return agreed


#FUNCTION: Changed sections
#Params: the document as it was loaded, and the document about to be written
#Returns: the sections whose value differs between the two
#Notes: What a save declares as its own: the merge hands a writer only the
#	sections it changed, so a section this run left alone must not be named
#	here. Naming one would make another writer's edit to it a conflict with a
#	change that never happened.
func changed_sections(base: Dictionary, doc: Dictionary) -> Array:
	var changed = []
	for section in SECTIONS:
		if not _deep_equal(_section(base, section), _section(doc, section)):
			changed.append(section)
	return changed


func _is_int(value) -> bool:
	# Godot 3.5 JSON parses every number as a float, so "int" means "integral".
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) == TYPE_REAL:
		return value == floor(value)
	return false


func _validate_definition(definition: Dictionary, path: String) -> Array:
	var errors = []
	# A definition's own "system" is not checked: the system belongs to the module
	# now, and a file written before that carries one on each item. system_of()
	# reads those; a save writes the module's, and leaves them where they are.
	if not definition.has("name") or typeof(definition["name"]) != TYPE_DICTIONARY:
		errors.append(path + ".name: missing or not an object")
	else:
		errors.append_array(_validate_text(definition["name"], path + ".name"))
	if definition.has("description"):
		if typeof(definition["description"]) != TYPE_DICTIONARY:
			errors.append(path + ".description: not an object")
		else:
			errors.append_array(_validate_text(definition["description"], path + ".description"))
	if definition.has("stackable") and typeof(definition["stackable"]) != TYPE_BOOL:
		errors.append(path + ".stackable: not a bool")
	if definition.has("skill_gate"):
		errors.append_array(_validate_gate(definition["skill_gate"], path + ".skill_gate"))
	if definition.has("aspects"):
		errors.append_array(_validate_aspects(definition["aspects"], path + ".aspects"))
	if definition.has("uses"):
		errors.append_array(_validate_uses(definition, path))
	return errors


func _validate_text(value, path: String) -> Array:
	var errors = []
	if not value.has("default") or typeof(value["default"]) != TYPE_STRING:
		errors.append(path + ".default: missing or not a string")
	if value.has("overrides"):
		if typeof(value["overrides"]) != TYPE_ARRAY:
			errors.append(path + ".overrides: not an array")
		else:
			for i in range(value["overrides"].size()):
				var override = value["overrides"][i]
				var opath = path + (".overrides[%d]" % i)
				if typeof(override) != TYPE_DICTIONARY:
					errors.append(opath + ": not an object")
					continue
				if not override.has("genre") or typeof(override["genre"]) != TYPE_STRING \
						or override["genre"] == "":
					errors.append(opath + ".genre: missing or empty")
				if not override.has("value") or typeof(override["value"]) != TYPE_STRING:
					errors.append(opath + ".value: missing or not a string")
	return errors


func _validate_gate(gate, path: String) -> Array:
	var errors = []
	if typeof(gate) != TYPE_DICTIONARY:
		errors.append(path + ": not an object")
		return errors
	if not gate.has("skill") or typeof(gate["skill"]) != TYPE_STRING or gate["skill"] == "":
		errors.append(path + ".skill: missing or empty")
	if gate.has("required_level"):
		if typeof(gate["required_level"]) != TYPE_DICTIONARY:
			errors.append(path + ".required_level: not an object")
		elif not gate["required_level"].has("raw") or typeof(gate["required_level"]["raw"]) != TYPE_STRING:
			errors.append(path + ".required_level.raw: missing or not a string")
	if gate.has("refusal"):
		if typeof(gate["refusal"]) != TYPE_DICTIONARY:
			errors.append(path + ".refusal: not an object")
		else:
			errors.append_array(_validate_text(gate["refusal"], path + ".refusal"))
	return errors


func _validate_aspects(aspects, path: String) -> Array:
	var errors = []
	if typeof(aspects) != TYPE_DICTIONARY:
		errors.append(path + ": not an object")
		return errors
	for key in aspects.keys():
		if not ASPECTS.has(key):
			errors.append(path + ": unknown aspect " + str(key))
	if aspects.has("weapon"):
		var weapon = aspects["weapon"]
		if typeof(weapon) != TYPE_DICTIONARY:
			errors.append(path + ".weapon: not an object")
		else:
			if not weapon.has("damage") or typeof(weapon["damage"]) != TYPE_DICTIONARY:
				errors.append(path + ".weapon.damage: missing or not an object")
			elif not weapon["damage"].has("raw") or typeof(weapon["damage"]["raw"]) != TYPE_STRING:
				errors.append(path + ".weapon.damage.raw: missing or not a string")
			if weapon.has("range"):
				var reach = weapon["range"]
				if typeof(reach) != TYPE_DICTIONARY:
					errors.append(path + ".weapon.range: not an object")
				else:
					if not reach.has("type") or not RANGES.has(reach["type"]):
						errors.append(path + ".weapon.range.type: missing or not " + str(RANGES))
					if reach.has("max_range") and not _is_int(reach["max_range"]):
						errors.append(path + ".weapon.range.max_range: not an int")
					if (reach.has("max_range") and not reach.has("type")):
						errors.append(path + ".weapon.range.max_range: requires range.type")
	if aspects.has("equip"):
		var equip = aspects["equip"]
		if typeof(equip) != TYPE_DICTIONARY:
			errors.append(path + ".equip: not an object")
		else:
			if not equip.has("slot") or typeof(equip["slot"]) != TYPE_STRING:
				errors.append(path + ".equip.slot: missing or not a string")
	if aspects.has("container"):
		var container = aspects["container"]
		if typeof(container) != TYPE_DICTIONARY:
			errors.append(path + ".container: not an object")
		elif not container.has("slots") or not _is_int(container["slots"]):
			errors.append(path + ".container.slots: missing or not an int")
	if aspects.has("charges"):
		var charges = aspects["charges"]
		if typeof(charges) != TYPE_DICTIONARY:
			errors.append(path + ".charges: not an object")
		elif not charges.has("max") or not _is_int(charges["max"]):
			errors.append(path + ".charges.max: missing or not an int")
	if aspects.has("plot") and typeof(aspects["plot"]) != TYPE_BOOL:
		errors.append(path + ".plot: not a bool")
	if aspects.has("scripts") and typeof(aspects["scripts"]) != TYPE_ARRAY:
		errors.append(path + ".scripts: not an array")
	return errors


func _validate_uses(definition: Dictionary, path: String) -> Array:
	var errors = []
	var uses = definition["uses"]
	if typeof(uses) != TYPE_ARRAY:
		errors.append(path + ".uses: not an array")
		return errors
	for i in range(uses.size()):
		var use = uses[i]
		var upath = path + (".uses[%d]" % i)
		if typeof(use) != TYPE_DICTIONARY:
			errors.append(upath + ": not an object")
			continue
		if not use.has("id") or typeof(use["id"]) != TYPE_STRING or use["id"] == "":
			errors.append(upath + ".id: missing or empty")
		if use.has("skill_gate"):
			errors.append_array(_validate_gate(use["skill_gate"], upath + ".skill_gate"))
		if use.has("resolution"):
			var resolution = use["resolution"]
			if typeof(resolution) != TYPE_DICTIONARY:
				errors.append(upath + ".resolution: not an object")
			else:
				if not resolution.has("kind") or not RESOLUTIONS.has(resolution["kind"]):
					errors.append(upath + ".resolution.kind: missing or not " + str(RESOLUTIONS))
				if resolution.has("kind") and resolution["kind"] == "check":
					if not resolution.has("skill") or typeof(resolution["skill"]) != TYPE_STRING:
						errors.append(upath + ".resolution.skill: a check requires a skill")
		if use.has("description"):
			var description = use["description"]
			if typeof(description) != TYPE_DICTIONARY:
				errors.append(upath + ".description: not an object")
			else:
				for key in description.keys():
					if not MESSAGES.has(key):
						errors.append(upath + ".description: unknown message " + str(key))
					else:
						errors.append_array(_validate_text(description[key], upath + ".description." + key))
		if use.has("consumes"):
			var consumes = use["consumes"]
			if typeof(consumes) != TYPE_DICTIONARY:
				errors.append(upath + ".consumes: not an object")
			else:
				if consumes.has("charges") and not _is_int(consumes["charges"]):
					errors.append(upath + ".consumes.charges: not an int")
				if consumes.has("charges") and not _has_charges(definition):
					errors.append(upath + ".consumes.charges: requires aspects.charges")
				if consumes.has("quantity"):
					if not _is_int(consumes["quantity"]):
						errors.append(upath + ".consumes.quantity: not an int")
					elif not definition.get("stackable", false):
						errors.append(upath + ".consumes.quantity: requires stackable")
		if use.has("effect"):
			var effect = use["effect"]
			if typeof(effect) != TYPE_DICTIONARY:
				errors.append(upath + ".effect: not an object")
			else:
				if effect.has("stats") and typeof(effect["stats"]) != TYPE_ARRAY:
					errors.append(upath + ".effect.stats: not an array")
				if effect.has("amount"):
					if typeof(effect["amount"]) != TYPE_DICTIONARY:
						errors.append(upath + ".effect.amount: not an object")
					elif not effect["amount"].has("raw") or typeof(effect["amount"]["raw"]) != TYPE_STRING:
						errors.append(upath + ".effect.amount.raw: missing or not a string")
	return errors


func _has_charges(definition: Dictionary) -> bool:
	if not definition.has("aspects") or typeof(definition["aspects"]) != TYPE_DICTIONARY:
		return false
	return definition["aspects"].has("charges")


func _validate_provisions(doc: Dictionary, ids: Dictionary) -> Array:
	var errors = []
	if not doc.has("provisions") or typeof(doc["provisions"]) != TYPE_ARRAY:
		return errors
	for i in range(doc["provisions"].size()):
		var provision = doc["provisions"][i]
		var path = "provisions[%d]" % i
		if typeof(provision) != TYPE_DICTIONARY:
			errors.append(path + ": not an object")
			continue
		if not provision.has("space") or typeof(provision["space"]) != TYPE_STRING:
			errors.append(path + ".space: missing or not a string")
		if not provision.has("items") or typeof(provision["items"]) != TYPE_ARRAY:
			errors.append(path + ".items: missing or not an array")
			continue
		errors.append_array(_validate_placements(provision["items"], path + ".items", ids))
	return errors


#FUNCTION: Placements
#Params: a document, and the tag a definition is known by
#Returns: the placement objects that name that tag, in the order they are written
#Notes: The editor refuses a removal or a rename that would leave a placement
#	pointing at a tag nothing defines, so it asks the document rather than
#	walking the provisions itself. The walk is the one the validator uses, so
#	the refusal and the validator's complaint about the same tag cannot end up
#	disagreeing about what the document places.
func placements_of(doc: Dictionary, id: String) -> Array:
	var found = []
	if not doc.has("provisions") or typeof(doc["provisions"]) != TYPE_ARRAY:
		return found
	var walk = []
	for i in range(doc["provisions"].size()):
		var provision = doc["provisions"][i]
		if typeof(provision) != TYPE_DICTIONARY:
			continue
		if not provision.has("items") or typeof(provision["items"]) != TYPE_ARRAY:
			continue
		_walk_placements(provision["items"], "provisions[%d].items" % i, walk)
	for entry in walk:
		if entry["node"] != null and str(entry["node"].get("id", "")) == id:
			found.append(entry["node"])
	return found


#FUNCTION: Placement walk
#Params: one items array, its path, and the list to add to
#Returns: nothing; `found` gains a {path, node} entry per placement, depth first
#Notes: A placement may hold placements of its own, so the walk is the recursion
#	both callers need: the validator reports the path, the editor counts the
#	nodes. An entry that is not an object is kept with a null node, so the walk
#	covers the whole shape of the document and a caller can tell the two apart.
func _walk_placements(items: Array, path: String, found: Array) -> void:
	for i in range(items.size()):
		var item = items[i]
		var ipath = path + ("[%d]" % i)
		if typeof(item) != TYPE_DICTIONARY:
			found.append({"path": ipath, "node": null})
			continue
		found.append({"path": ipath, "node": item})
		if item.has("contents") and typeof(item["contents"]) == TYPE_ARRAY:
			_walk_placements(item["contents"], ipath + ".contents", found)


func _validate_placements(items: Array, path: String, ids: Dictionary) -> Array:
	var errors = []
	var found = []
	_walk_placements(items, path, found)
	for entry in found:
		var ipath = entry["path"]
		var item = entry["node"]
		if item == null:
			errors.append(ipath + ": not an object")
			continue
		if not item.has("id") or typeof(item["id"]) != TYPE_STRING:
			errors.append(ipath + ".id: missing or not a string")
		elif not ids.has(item["id"]):
			errors.append(ipath + ".id: references unknown definition " + str(item["id"]))
		if item.has("quantity") and not _is_int(item["quantity"]):
			errors.append(ipath + ".quantity: not an int")
		if item.has("contents") and typeof(item["contents"]) != TYPE_ARRAY:
			errors.append(ipath + ".contents: not an array")
	return errors


#FUNCTION: Save
#Params: path, the document as loaded (base), the revision it was loaded at,
#	the modified document, and the sections the caller changed
#Returns: {ok, revision, merged, errors}
#Notes: If the file changed since the base was loaded, only sections untouched
#	by the other writer are taken from the caller. A section changed on both
#	sides is a conflict, never a silent overwrite.
func save_path(path: String, base: Dictionary, expected_revision: String, doc: Dictionary,
		changed_sections: Array) -> Dictionary:
	var out = {"ok": true, "revision": "", "merged": false, "errors": []}
	var errors = validate(doc, true)
	if not errors.empty():
		out.ok = false
		out.errors = errors
		return out

	var current = empty_document()
	var current_revision = ""
	var f = File.new()
	if f.file_exists(path):
		var text = _read_text(path)
		if text == null:
			out.ok = false
			out.errors.append("cannot read: " + path)
			return out
		current_revision = text.md5_text()
		var parsed = JSON.parse(text)
		if parsed.error != OK or typeof(parsed.result) != TYPE_DICTIONARY:
			out.ok = false
			out.errors.append("existing file does not parse: " + path)
			return out
		current = parsed.result

	var to_write = doc
	if current_revision != expected_revision:
		to_write = current.duplicate(true)
		for section in changed_sections:
			if _deep_equal(_section(current, section), _section(base, section)):
				to_write[section] = doc.get(section)
			else:
				out.ok = false
				out.errors.append("conflict: section changed by another writer: " + str(section))
		if not out.ok:
			return out
		out.merged = true

	var dir = Directory.new()
	var base_dir = path.get_base_dir()
	if base_dir != "" and not dir.dir_exists(base_dir):
		dir.make_dir_recursive(base_dir)
	var text_out = JSON.print(to_write, "  ")
	var writer = File.new()
	if writer.open(path, File.WRITE) != OK:
		out.ok = false
		out.errors.append("cannot write: " + path)
		return out
	writer.store_string(text_out)
	writer.close()
	out.revision = text_out.md5_text()
	return out


func revision_of(path: String) -> String:
	var f = File.new()
	if not f.file_exists(path):
		return ""
	var text = _read_text(path)
	if text == null:
		return ""
	return text.md5_text()


func _section(doc: Dictionary, section: String):
	if doc.has(section):
		return doc[section]
	return null


func _read_text(path: String):
	var f = File.new()
	if f.open(path, File.READ) != OK:
		return null
	var text = f.get_as_text()
	f.close()
	return text


func _deep_equal(a, b) -> bool:
	if typeof(a) != typeof(b):
		return false
	match typeof(a):
		TYPE_DICTIONARY:
			if a.size() != b.size():
				return false
			for key in a.keys():
				if not b.has(key):
					return false
				if not _deep_equal(a[key], b[key]):
					return false
			return true
		TYPE_ARRAY:
			if a.size() != b.size():
				return false
			for i in range(a.size()):
				if not _deep_equal(a[i], b[i]):
					return false
			return true
		_:
			return a == b