#ITEM DOCUMENT TEST:
#	Headless test for the items side of the module document API.
#	Run: godot3 --no-window --path Main -s res://test_scripts/item_document_test.gd
#	Exits non-zero on failure.

extends MainLoop

const ItemDocument = preload("res://middleware/items/ItemDocument.gd")

const DIR = "user://item_document_test"
const PATH = "user://item_document_test/example_items.json"
const LEGACY = "user://item_document_test/legacy_items.json"
const GAPPED = "user://item_document_test/gapped_items.json"

var failures = 0


func _initialize() -> void:
	_run()


func _iteration(_delta: float) -> bool:
	return true


func _run() -> void:
	print("--- item document test ---")
	var api = ItemDocument.new()

	# Clean slate
	var dir = Directory.new()
	if dir.dir_exists(DIR):
		dir.remove(PATH)
		dir.remove(LEGACY)
		dir.remove(GAPPED)

	# Absence is not an error, and what a new file would be is a module document
	var absent = api.load_path(PATH)
	_check(absent.ok, "absent items file loads as empty")
	_check(not absent.exists, "absent items file reports exists=false")
	_check(api.definitions_of(absent.doc).size() == 0, "absent items file has no definitions")
	_check(absent.doc.has("regions") and absent.doc.has("items")
		and absent.doc["items"].has("item_definitions"),
		"a file that is not there yet is a module document, with an empty items section")

	# First save
	var doc = api.empty_document()
	doc["module"] = "demo_003_loc"
	api.definitions_of(doc).append(_wand())
	var first = api.save_path(PATH, api.empty_document(), "", doc, ["items"])
	_check(first.ok, "first save accepted")
	if not first.ok:
		print(first.errors)

	var loaded = api.load_path(PATH)
	_check(loaded.ok, "saved items file loads")
	_check(api.definitions_of(loaded.doc).size() == 1, "one definition saved")
	_check(loaded.revision != "", "revision computed")
	_check(loaded.doc["items"].has("item_definitions")
		and not loaded.doc.has("item_definitions"),
		"the definitions are written in the items subsection")
	_check(loaded.doc.has("regions") and loaded.doc["regions"].empty(),
		"and the document carries a regions section, empty here")

	# The system is the module's, so the document carries one at the top and its
	# items need not. A document written before that says it on each item instead,
	# and it reads those rather than lifting one into the file on load: a lift
	# would make the next save see its own doing as another writer's change.
	_check(loaded.doc["system"] == "OPEND6", "the file says once which system its numbers are in")
	_check(absent.doc["system"] == "OPEND6",
		"a document for a file that is not there yet names the default")
	var legacy_doc = {
		"version": "item-schema-draft-1",
		"module": "",
		"system": "",
		"_notes": [],
		"item_definitions": [_wand(), _arrow()],
	}
	_check(api.system_of(legacy_doc) == "OPEND6", "items that each say one system are read as the module's")
	var mixed = legacy_doc.duplicate(true)
	mixed["item_definitions"][1]["system"] = "BFRPG"
	_check(api.system_of(mixed) == "", "items that disagree say nothing to fall back on")
	_check(api.system_of(loaded.doc) == "OPEND6", "the file's own system is what it says it is")
	var renamed = loaded.doc.duplicate(true)
	renamed["system"] = "BFRPG"
	_check(_same(api.changed_sections(loaded.doc, renamed), ["system"]),
		"a save declares only the sections it changed")

	# Two writers from the same revision, editing different sections: the items
	# wizard writes "items", a module editor writes "regions", and neither may
	# clobber the other.
	var base = loaded.doc.duplicate(true)
	var revision = loaded.revision
	var writer_a = base.duplicate(true)
	api.definitions_of(writer_a).append(_arrow())
	var save_a = api.save_path(PATH, base, revision, writer_a, ["items"])
	_check(save_a.ok, "writer A (items) saves")
	if not save_a.ok:
		print("A errors: ", save_a.errors)

	var writer_b = base.duplicate(true)
	writer_b["regions"] = [{
		"name": "Realm of Tempestia",
		"description": "",
		"locations": [{
			"name": "Island of Sorrows",
			"description": "",
			"spaces": [{
				"id": "River_001",
				"action": "ShowText",
				"text": "",
				"provisions": [{"id": "wand_of_sparking", "quantity": 1}]
			}]
		}]
	}]
	var save_b = api.save_path(PATH, base, revision, writer_b, ["regions"])
	_check(save_b.ok, "writer B (regions) merges on stale revision")
	if not save_b.ok:
		print("B errors: ", save_b.errors)
	_check(save_b.merged, "writer B save reports a merge")

	var merged = api.load_path(PATH)
	_check(merged.ok, "merged items file loads")
	_check(api.definitions_of(merged.doc).size() == 2, "writer A's definition survived")
	_check(merged.doc["regions"].size() == 1, "writer B's region landed")

	# Stale writer changing an already-changed section must be refused
	var writer_c = base.duplicate(true)
	writer_c["items"]["item_definitions"] = [_arrow()]
	var save_c = api.save_path(PATH, base, revision, writer_c, ["items"])
	_check(not save_c.ok, "conflicting section is refused")
	print("C errors: ", save_c.errors)
	_check(save_c.errors.size() > 0, "conflict is explained")
	_check(_contains(save_c.errors, "conflict"), "conflict error names the section")

	# The file half on its own. save_path is this half with this section's gate in
	# front of it, which is what the items wizard and the launcher want: they write
	# the section these rules are about, so a document they reject is not written.
	# A screen that owns another section - the regions editor - checks its own rules
	# and writes through write_path, because a gap in this section is not its to
	# refuse and refusing on it would leave the regions unwritable (module 004's
	# eight container slots). Same write, same merge, one gate fewer.
	var gapped = api.empty_document()
	api.definitions_of(gapped).append({"id": "chest", "name": {"default": "Chest"},
		"aspects": {"container": {}}})
	var gated = api.save_path(GAPPED, api.empty_document(), "", gapped, ["items"])
	_check(not gated.ok, "save_path refuses a document this section's rules reject")
	_check(_contains(gated.errors, "aspects.container.slots"), "naming the rule it broke")
	_check(not File.new().file_exists(GAPPED), "and leaves no file behind")
	var written = api.write_path(GAPPED, api.empty_document(), "", gapped, ["items"])
	_check(written.ok, "write_path writes the same document for a caller that did its own checking")
	_check(written.revision != "", "and reports the revision it wrote")
	_check(File.new().file_exists(GAPPED), "with the file there")
	var reread = api.load_path(GAPPED)
	_check(api.definitions_of(reread.doc).size() == 1, "holding what it was handed")
	_check(not api.validate(reread.doc, true).empty(),
		"which is still a document these rules refuse, since write_path does not overrule them")

	# Validation negatives
	var bad_quantity = api.empty_document()
	var potion = _wand()
	potion["id"] = "potion"
	potion["stackable"] = false
	potion["uses"][0]["consumes"] = {"quantity": 1}
	api.definitions_of(bad_quantity).append(potion)
	_check(not api.validate(bad_quantity, true).empty(), "quantity consumption requires stackable")

	var bad_charges = api.empty_document()
	var uncharged = _wand()
	uncharged["id"] = "uncharged"
	uncharged.erase("aspects")
	uncharged["uses"][0]["consumes"] = {"charges": 1}
	api.definitions_of(bad_charges).append(uncharged)
	_check(not api.validate(bad_charges, true).empty(), "charge consumption requires a charges aspect")

	# A genre is one genre: the shape the design note writes, and the only one
	# the wizard can author. A list of them is refused rather than half read.
	var listed = api.empty_document()
	var listed_wand = _wand()
	listed_wand["name"]["overrides"] = [{"genre": ["SCIENCE_FICTION"], "value": "Wand"}]
	api.definitions_of(listed).append(listed_wand)
	_check(not api.validate(listed, true).empty(), "a list of genres is refused")

	var empty_genre = api.empty_document()
	var unnamed_wand = _wand()
	unnamed_wand["name"]["overrides"] = [{"genre": "", "value": "Wand"}]
	api.definitions_of(empty_genre).append(unnamed_wand)
	_check(not api.validate(empty_genre, true).empty(), "an override with no genre is refused")

	var strung = api.empty_document()
	var strung_wand = _wand()
	strung_wand["name"]["overrides"] = [{"genre": "SCIENCE_FICTION", "value": "Wand"}]
	api.definitions_of(strung).append(strung_wand)
	_check(api.validate(strung, true).empty(), "one genre as a string validates")

	var duplicate = api.empty_document()
	api.definitions_of(duplicate).append(_wand())
	api.definitions_of(duplicate).append(_wand())
	_check(not api.validate(duplicate, true).empty(), "duplicate ids are rejected")

	var dangling = api.empty_document()
	api.definitions_of(dangling).append(_wand())
	dangling["provisions"] = [{"space": "River_001", "items": [{"id": "nowhere", "quantity": 1}]}]
	_check(not api.validate(dangling, false).empty(),
		"a placement list written before placement moved is still checked")

	# A placement sits on the space that holds it, and a placement may hold
	# placements of its own. What the validator says about a document full of them
	# is pinned here, word for word and in order: the editor's refusal to remove or
	# rename a placed tag is answered by the same walk, so this list is the
	# contract between the two rather than a detail free to drift.
	var wrong = {
		"version": "module-schema-draft-1",
		"module": "demo",
		"system": "OPEND6",
		"_notes": [],
		"regions": [{
			"name": "Realm of Tempestia",
			"description": "",
			"locations": [{
				"name": "Island of Sorrows",
				"description": "",
				"spaces": [
					{"id": "River_001", "action": "ShowText", "text": "", "provisions": [
						"not an object",
						{"id": "ghost", "quantity": 1.5},
						{"id": "sword", "contents": [
							{"id": "ghost2", "contents": "nope"},
							{"id": "sword", "quantity": 2},
						]},
						{"quantity": "two"},
						{"id": 7},
					]},
					{"id": "River_002", "action": "ShowText", "text": "", "provisions": [
						{"id": "sword", "contents": [{"id": "ghost3"}]},
					]},
				]
			}]
		}],
		"items": {"item_definitions": [{"id": "sword", "name": {"default": "Sword"}}]},
	}
	var expected = [
		"regions[0].locations[0].spaces[0].provisions[0]: not an object",
		"regions[0].locations[0].spaces[0].provisions[1].id: references unknown definition ghost",
		"regions[0].locations[0].spaces[0].provisions[1].quantity: not an int",
		"regions[0].locations[0].spaces[0].provisions[2].contents[0].id: references unknown definition ghost2",
		"regions[0].locations[0].spaces[0].provisions[2].contents[0].contents: not an array",
		"regions[0].locations[0].spaces[0].provisions[3].id: missing or not a string",
		"regions[0].locations[0].spaces[0].provisions[3].quantity: not an int",
		"regions[0].locations[0].spaces[0].provisions[4].id: missing or not a string",
		"regions[0].locations[0].spaces[1].provisions[0].contents[0].id: references unknown definition ghost3",
	]
	var reported = api.validate(wrong, true)
	_check(_same(reported, expected), "every placement problem is reported, in the order the walk finds them")
	if not _same(reported, expected):
		print("   expected: ", expected)
		print("   reported: ", reported)

	# What the editor asks before it refuses a removal or a rename.
	var placed = api.empty_document()
	api.definitions_of(placed).append(_wand())
	placed["regions"] = [{
		"name": "Realm of Tempestia",
		"description": "",
		"locations": [{
			"name": "Island of Sorrows",
			"description": "",
			"spaces": [{
				"id": "River_001",
				"action": "ShowText",
				"text": "",
				"provisions": [
					{"id": "wand_of_sparking", "quantity": 1},
					{"id": "wand_of_sparking", "contents": [
						{"id": "wand_of_sparking", "quantity": 3},
					]},
				],
			}],
		}],
	}]
	var found = api.placements_of(placed, "wand_of_sparking")
	_check(found.size() == 3, "a tag is counted as often as it is placed, nested ones included")
	_check(found[0].get("quantity") == 1 and found[2].get("quantity") == 3,
		"the placements come back in the order the document writes them, depth first")
	_check(api.placements_of(placed, "arrow").empty(), "a tag nothing places is not counted")
	_check(api.placements_of(api.empty_document(), "wand_of_sparking").empty(),
		"a document with no provisions places nothing")

	var legacy_placed = api.empty_document()
	api.definitions_of(legacy_placed).append(_wand())
	legacy_placed["provisions"] = [{"space": "River_001", "items": [
		{"id": "wand_of_sparking", "quantity": 2}]}]
	_check(api.placements_of(legacy_placed, "wand_of_sparking").size() == 1,
		"a file written before placement moved is still answered for")

	# Legal shapes still validate
	var legal = api.empty_document()
	api.definitions_of(legal).append(_wand())
	_check(api.validate(legal, true).empty(), "the worked definition validates")

	# The old companion file is not refused: it is lifted into the module document
	# on the way in, keeps its definitions, and is written back in the module shape.
	var legacy_writer = File.new()
	legacy_writer.open(LEGACY, File.WRITE)
	legacy_writer.store_string(JSON.print({
		"_notes": ["written before the module document held the items"],
		"version": "item-schema-draft-1",
		"module": "demo",
		"system": "OPEND6",
		"item_definitions": [_wand()],
		"provisions": [],
	}))
	legacy_writer.close()
	var lifted = api.load_path(LEGACY)
	_check(lifted.ok, "the old companion file still loads")
	_check(api.definitions_of(lifted.doc).size() == 1, "and its definitions come with it")
	_check(lifted.doc.has("items") and lifted.doc["regions"].empty(),
		"lifted into the module document, with no regions to carry")
	var lifted_save = api.save_path(LEGACY, lifted.doc, lifted.revision, lifted.doc, [])
	_check(lifted_save.ok, "saving it needs no section named")
	var rewritten = api.load_path(LEGACY)
	_check(rewritten.doc["items"].has("item_definitions") and not rewritten.doc.has("item_definitions"),
		"and the file it writes is a module document")

	print("--- %d failure(s) ---" % failures)
	if failures > 0:
		OS.exit_code = 1


func _wand() -> Dictionary:
	return {
		"id": "wand_of_sparking",
		"system": "OPEND6",
		"name": {"default": "Wand of Sparking"},
		"stackable": false,
		"aspects": {
			"weapon": {
				"damage": {"raw": "2D", "backend": null},
				"range": {"type": "ranged", "max_range": 30}
			},
			"equip": {"slot": "hand"},
			"charges": {"max": 5}
		},
		"uses": [{
			"id": "zap",
			"resolution": {"kind": "check", "skill": "Arcana"},
			"description": {"success": {"default": "A bolt leaps from the coil."}},
			"consumes": {"charges": 1},
			"effect": {"stats": ["Health"], "amount": {"raw": "-1D", "backend": null}}
		}]
	}


func _arrow() -> Dictionary:
	return {
		"id": "arrow",
		"system": "OPEND6",
		"name": {"default": "Arrow"},
		"stackable": true
	}


func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  " + label)
	else:
		failures += 1
		print("FAIL  " + label)


# Element by element and in order: the validator's messages are a sequence, and
# two lists that hold the same lines in a different order are a different report.
func _same(lines: Array, expected: Array) -> bool:
	if lines.size() != expected.size():
		return false
	for i in range(lines.size()):
		if str(lines[i]) != str(expected[i]):
			return false
	return true


func _contains(lines: Array, needle: String) -> bool:
	for line in lines:
		if str(line).find(needle) >= 0:
			return true
	return false