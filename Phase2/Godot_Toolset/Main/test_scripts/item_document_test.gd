#ITEM DOCUMENT TEST:
#	Headless test for the item list document API.
#	Run: godot3 --no-window --path Main -s res://test_scripts/item_document_test.gd
#	Exits non-zero on failure.

extends MainLoop

const ItemDocument = preload("res://middleware/items/ItemDocument.gd")

const DIR = "user://item_document_test"
const PATH = "user://item_document_test/example_items.json"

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

	# Absence is not an error
	var absent = api.load_path(PATH)
	_check(absent.ok, "absent items file loads as empty")
	_check(not absent.exists, "absent items file reports exists=false")
	_check(absent.doc["definitions"].size() == 0, "absent items file has no definitions")

	# First save
	var doc = api.empty_document()
	doc["module"] = "demo_003_loc"
	doc["definitions"].append(_wand())
	var first = api.save_path(PATH, api.empty_document(), "", doc, ["definitions"])
	_check(first.ok, "first save accepted")
	if not first.ok:
		print(first.errors)

	var loaded = api.load_path(PATH)
	_check(loaded.ok, "saved items file loads")
	_check(loaded.doc["definitions"].size() == 1, "one definition saved")
	_check(loaded.revision != "", "revision computed")

	# Two writers from the same revision, editing different sections
	var base = loaded.doc.duplicate(true)
	var revision = loaded.revision
	var writer_a = base.duplicate(true)
	writer_a["definitions"].append(_arrow())
	var save_a = api.save_path(PATH, base, revision, writer_a, ["definitions"])
	_check(save_a.ok, "writer A (definitions) saves")
	if not save_a.ok:
		print("A errors: ", save_a.errors)

	var writer_b = base.duplicate(true)
	writer_b["provisions"] = [{
		"space": "River_001",
		"items": [{"id": "wand_of_sparking", "quantity": 1}]
	}]
	var save_b = api.save_path(PATH, base, revision, writer_b, ["provisions"])
	_check(save_b.ok, "writer B (provisions) merges on stale revision")
	if not save_b.ok:
		print("B errors: ", save_b.errors)
	_check(save_b.merged, "writer B save reports a merge")

	var merged = api.load_path(PATH)
	_check(merged.ok, "merged items file loads")
	_check(merged.doc["definitions"].size() == 2, "writer A's definition survived")
	_check(merged.doc["provisions"].size() == 1, "writer B's provision landed")

	# Stale writer changing an already-changed section must be refused
	var writer_c = base.duplicate(true)
	writer_c["definitions"] = [_arrow()]
	var save_c = api.save_path(PATH, base, revision, writer_c, ["definitions"])
	_check(not save_c.ok, "conflicting section is refused")
	print("C errors: ", save_c.errors)
	_check(save_c.errors.size() > 0, "conflict is explained")
	_check(_contains(save_c.errors, "conflict"), "conflict error names the section")

	# Validation negatives
	var bad_quantity = api.empty_document()
	var potion = _wand()
	potion["id"] = "potion"
	potion["stackable"] = false
	potion["uses"][0]["consumes"] = {"quantity": 1}
	bad_quantity["definitions"].append(potion)
	_check(not api.validate(bad_quantity, true).empty(), "quantity consumption requires stackable")

	var bad_charges = api.empty_document()
	var uncharged = _wand()
	uncharged["id"] = "uncharged"
	uncharged.erase("aspects")
	uncharged["uses"][0]["consumes"] = {"charges": 1}
	bad_charges["definitions"].append(uncharged)
	_check(not api.validate(bad_charges, true).empty(), "charge consumption requires a charges aspect")

	# A genre is one genre: the shape the design note writes, and the only one
	# the wizard can author. A list of them is refused rather than half read.
	var listed = api.empty_document()
	var listed_wand = _wand()
	listed_wand["name"]["overrides"] = [{"genre": ["SCIENCE_FICTION"], "value": "Wand"}]
	listed["definitions"].append(listed_wand)
	_check(not api.validate(listed, true).empty(), "a list of genres is refused")

	var empty_genre = api.empty_document()
	var unnamed_wand = _wand()
	unnamed_wand["name"]["overrides"] = [{"genre": "", "value": "Wand"}]
	empty_genre["definitions"].append(unnamed_wand)
	_check(not api.validate(empty_genre, true).empty(), "an override with no genre is refused")

	var strung = api.empty_document()
	var strung_wand = _wand()
	strung_wand["name"]["overrides"] = [{"genre": "SCIENCE_FICTION", "value": "Wand"}]
	strung["definitions"].append(strung_wand)
	_check(api.validate(strung, true).empty(), "one genre as a string validates")

	var duplicate = api.empty_document()
	duplicate["definitions"].append(_wand())
	duplicate["definitions"].append(_wand())
	_check(not api.validate(duplicate, true).empty(), "duplicate ids are rejected")

	var dangling = api.empty_document()
	dangling["definitions"].append(_wand())
	dangling["provisions"] = [{"space": "River_001", "items": [{"id": "nowhere", "quantity": 1}]}]
	_check(not api.validate(dangling, false).empty(), "dangling provision is rejected on load")

	# Legal shapes still validate
	var legal = api.empty_document()
	legal["definitions"].append(_wand())
	_check(api.validate(legal, true).empty(), "the worked definition validates")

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


func _contains(lines: Array, needle: String) -> bool:
	for line in lines:
		if str(line).find(needle) >= 0:
			return true
	return false