#FLAGS TEST:
#	Headless test for the flags section of a module document: the reader every
#	screen asks whose a flag is (middleware/module/Flags.gd), and the class that
#	owns the section when an author edits it (middleware/module/FlagsDocument.gd) -
#	declaring a flag, saying whose it is, removing a declaration, and the rules a
#	save refuses. The section is the one that says whose state a flag is, not what
#	its value is: a name the section does not declare is the world's own, which is
#	what every flag meant before the section existed, so an empty one is sound and
#	a removal is never refused.
#	Run: godot3 --no-window --path Main -s res://test_scripts/flags_test.gd
#	Exits non-zero on failure.

extends MainLoop

const Flags = preload("res://middleware/module/Flags.gd")
const FlagsDocument = preload("res://middleware/module/FlagsDocument.gd")

var failures = 0


func _initialize() -> void:
	_run()


func _iteration(_delta: float) -> bool:
	return true


func _run() -> void:
	print("--- flags test ---")
	_read()
	_write()
	_rules()
	print("--- %d failure(s) ---" % failures)
	if failures > 0:
		OS.exit_code = 1


# The reader: the declarations, whose each flag is, and how a subject is spelled
# and said.
func _read() -> void:
	var doc = _doc()
	_check(_same(Flags.names(doc),
		["arrivedAtDock", "iTalkedToGuard", "torchesOut", "metTheDog"]),
		"the flags are the section's declarations, in document order")
	_check(Flags.holds(doc, "arrivedAtDock") and not Flags.holds(doc, "nobody"),
		"a document declares only the flags its section names")
	var by_ref = {"flags": {"flag_definitions": []}}
	Flags.declarations_of(by_ref).append({"name": "later"})
	_check(Flags.holds(by_ref, "later"),
		"declarations_of hands the array over by reference")
	_check(_same(Flags.declarations_of({}), []),
		"a document with no flags section declares none")
	_check(_same(Flags.declarations_of({"flags": 3}), [])
		and _same(Flags.declarations_of({"flags": {"flag_definitions": "none"}}), []),
		"a section or list that is not what it should be is passed over, not read")
	_check(Flags.declaration(doc, "nobody").empty(),
		"a flag the section does not name has no record")

	_check(Flags.subject_of(doc, "arrivedAtDock") == "",
		"a record with no `of` says the world's own")
	_check(Flags.subject_of(doc, "nobody") == "",
		"and so does a flag the section does not name at all")
	_check(Flags.subject_of(doc, "metTheDog") == "character",
		"the character's own is spelled as it is written")
	_check(Flags.subject_of(doc, "iTalkedToGuard") == "occupant:Boat_000_GUARD",
		"a person's state is named by the tag their placement carries")
	_check(Flags.subject_of(doc, "torchesOut") == "space:Boat_000",
		"a place's state is named by the space's id")
	var worlds = {"flags": {"flag_definitions": [{"name": "x", "of": "world"}]}}
	_check(Flags.subject_of(worlds, "x") == "",
		"and a record that spells `world` says what an absent `of` says")
	var wrong = {"flags": {"flag_definitions": [{"name": "x", "of": "person:Ann"}]}}
	_check(Flags.subject_of(wrong, "x") == "person:Ann",
		"a spelling the reader does not know is answered as written, not as the world")
	_check(Flags.subject_of({"flags": {"flag_definitions": [{"name": "y", "of": 3}]}},
		"y") == "", "and an `of` that is not a string reads as the world's own")

	_check(Flags.kind_of("") == "world" and Flags.kind_of("world") == "world",
		"an absence and the word `world` are the one kind")
	_check(Flags.kind_of("character") == "character"
		and Flags.kind_of("occupant:Ann") == "occupant"
		and Flags.kind_of("space:Dock_000") == "space",
		"the three spelled kinds are read before their colon")
	_check(Flags.kind_of("person:Ann") == "" and Flags.kind_of("WORLD") == ""
		and Flags.kind_of(3) == "",
		"and a near miss or a non-string names no kind")
	_check(_same(Flags.KINDS, ["character", "occupant", "space", "world"]),
		"the four kinds are stated in one place")

	_check(Flags.holder_of("occupant:Boat_000_GUARD") == "Boat_000_GUARD"
		and Flags.holder_of("space:Boat_000") == "Boat_000",
		"a subject that carries a name gives it back after the colon")
	_check(Flags.holder_of("character") == "" and Flags.holder_of("") == "",
		"and the character and the world carry none")

	_check(Flags.spelled("character") == "character"
		and Flags.spelled("world") == "world",
		"the kinds that carry no name are spelled as their word")
	_check(Flags.spelled("occupant", " Boat_000_GUARD ") == "occupant:Boat_000_GUARD"
		and Flags.spelled("space", "Boat_000") == "space:Boat_000",
		"and the kinds that do are spelled with it, trimmed")
	_check(Flags.spelled("person", "Ann") == "",
		"a kind that is not one of the four spells nothing")

	_check(Flags.words_of("") == "the world" and Flags.words_of("world") == "the world",
		"a row says the world's own")
	_check(Flags.words_of("character") == "the character",
		"and says the character's own")
	_check(Flags.words_of("occupant:Boat_000_GUARD") == "the person Boat_000_GUARD"
		and Flags.words_of("space:Boat_000") == "the place Boat_000",
		"a person and a place by the name the record carries")
	_check(Flags.words_of("person:Ann") == "(person:Ann)",
		"and a spelling nothing knows is shown as it stands, not as the world")


# The writer: declaring, moving a subject and removing a declaration.
func _write() -> void:
	var document = FlagsDocument.new()
	_check(FlagsDocument.SECTION == "flags", "the section it owns is spelled once")

	var fresh = {}
	_check(document.add_flag(fresh, "firstFlag")["ok"],
		"a flag is declared in a document with no flags section")
	_check(_same(fresh["flags"]["flag_definitions"], [{"name": "firstFlag"}]),
		"whose record says the world's own by saying no `of` at all")
	_check(document.errors(fresh).empty(), "the section the write made is a valid one")
	_check(document.add_flag(fresh, "spelledWorld", "world")["ok"],
		"the world's own is accepted however it is spelled")
	_check(not fresh["flags"]["flag_definitions"][1].has("of"),
		"and written as the absence a record's `of` should be")
	_check(document.add_flag(fresh, "  spacedOut  ")["ok"]
		and Flags.holds(fresh, "spacedOut"),
		"a name is trimmed of the room around it")
	_check(document.add_flag(fresh, "guardFlag", "occupant:Boat_000_GUARD")["ok"],
		"a person's flag is declared by the tag the module places them under")
	_check(_same(Flags.names(fresh),
		["firstFlag", "spelledWorld", "spacedOut", "guardFlag"]),
		"each declaration is appended in the order it was made")
	_check(str(Flags.declaration(fresh, "guardFlag").get("of", ""))
		== "occupant:Boat_000_GUARD", "with its subject written into the record")

	_check(not document.add_flag(fresh, "firstFlag")["ok"],
		"a name another record declares is refused")
	_check(_has(document.add_flag(fresh, "firstFlag")["errors"], "already declared"),
		"and told as already declared")
	_check(not document.add_flag(fresh, "  ")["ok"],
		"an empty name is refused")
	_check(not document.add_flag(fresh, "x", "person:Ann")["ok"]
		and _has(document.add_flag(fresh, "x", "person:Ann")["errors"], "names no kind"),
		"a subject that names no kind is refused, and the kinds are offered")
	_check(not document.add_flag(fresh, "x", "occupant:")["ok"]
		and _has(document.add_flag(fresh, "x", "occupant:")["errors"], "names nobody"),
		"and one that names nobody after occupant:")

	var broken = {"flags": 3}
	_check(not document.add_flag(broken, "x")["ok"]
		and _has(document.add_flag(broken, "x")["errors"], "flags: not an object"),
		"a section that is not an object is refused rather than written over")
	var listed = {"flags": {"flag_definitions": "none"}}
	_check(not document.add_flag(listed, "x")["ok"]
		and _has(document.add_flag(listed, "x")["errors"], "not an array"),
		"and so is a list that is not an array")

	var doc = _doc()
	_check(document.remove_flag(doc, "arrivedAtDock")["ok"],
		"a declaration is removed")
	_check(not Flags.holds(doc, "arrivedAtDock")
		and doc["flags"]["flag_definitions"].size() == 3,
		"and the record is gone from the section")
	_check(document.remove_flag(doc, "arrivedAtDock")["ok"] == false
		and _has(document.remove_flag(doc, "arrivedAtDock")["errors"], "no flag"),
		"a name the section no longer declares is refused")
	_check(document.remove_flag(_doc(), "iTalkedToGuard")["ok"],
		"removing a declaration some use elsewhere names is never refused: the "
		+ "flag is simply the world's own again")

	var moved = _doc()
	_check(document.set_subject(moved, "arrivedAtDock", "character")["ok"],
		"a declared flag's subject is changed")
	_check(str(Flags.declaration(moved, "arrivedAtDock").get("of", "")) == "character",
		"and the record states it")
	_check(document.set_subject(moved, "arrivedAtDock", "space:Dock_000")["ok"]
		and str(Flags.declaration(moved, "arrivedAtDock").get("of", ""))
			== "space:Dock_000", "to a place as well as to the character")
	_check(document.set_subject(moved, "arrivedAtDock", "")["ok"]
		and not Flags.declaration(moved, "arrivedAtDock").has("of"),
		"and back to the world's own, by leaving `of` out rather than writing it")
	_check(document.set_subject(moved, "arrivedAtDock", "world")["ok"]
		and not Flags.declaration(moved, "arrivedAtDock").has("of"),
		"which `world` means too")
	_check(not document.set_subject(moved, "nobody", "character")["ok"]
		and _has(document.set_subject(moved, "nobody", "character")["errors"], "no flag"),
		"a flag the section does not name has no subject to move")
	_check(not document.set_subject(moved, "arrivedAtDock", "person:Ann")["ok"],
		"a subject that names no kind is refused")
	_check(not document.set_subject(moved, "arrivedAtDock", "space:")["ok"],
		"and one that names nobody")

	_check(Flags.spelled("occupant", document.occupant_tags(_doc())[0])
		== "occupant:Boat_000_GUARD",
		"the occupant tags the picker offers are the tags a record is written with")
	_check(_same(document.space_ids(_doc()), ["Boat_000", "Dock_000"]),
		"and the space ids are the module's spaces, in document order")


# The rules: what errors refuses, what report wishes, and what a save writes.
func _rules() -> void:
	var document = FlagsDocument.new()
	var doc = _doc()
	_check(document.errors(doc).empty(),
		"a document whose flags are sound has nothing to refuse")
	_check(document.errors({}).empty(),
		"and a document with no flags section is sound: every flag it uses is the "
		+ "world's own")

	_check(_has(document.errors({"flags": 3}), "flags: not an object"),
		"a section that is not an object is refused")
	_check(_has(document.errors({"flags": {"flag_definitions": 3}}),
		"missing or not an array"),
		"and a list that is not an array")
	_check(_has(document.errors({"flags": {}}), "missing or not an array"),
		"as is a section that states no list at all")
	_check(_has(document.errors({"flags": {"flag_definitions": [3]}}),
		"[0]: not an object"), "and a record that is not an object")
	_check(_has(document.errors({"flags": {"flag_definitions": [{}]}}),
		".name: missing or not a non-empty string"),
		"a record with no name is refused")
	var named = _doc()
	named["flags"]["flag_definitions"][0]["name"] = ""
	_check(_has(document.errors(named), "missing or not a non-empty string"),
		"as is one with an empty name")
	var typed = _doc()
	typed["flags"]["flag_definitions"][0]["name"] = 3
	_check(_has(document.errors(typed), "not a non-empty string"),
		"and one whose name is not a string")
	var doubled = _doc()
	doubled["flags"]["flag_definitions"].append({"name": "arrivedAtDock"})
	_check(_has(document.errors(doubled), "duplicate flag name 'arrivedAtDock'"),
		"two records may not declare the same name")

	var empty_of = _doc()
	empty_of["flags"]["flag_definitions"][0]["of"] = ""
	_check(_has(document.errors(empty_of), "empty - leave it out"),
		"an `of` that is present and empty is refused rather than read as absence")
	var wrong_of = _doc()
	wrong_of["flags"]["flag_definitions"][0]["of"] = "person:Ann"
	_check(_has(document.errors(wrong_of), "names no kind"),
		"an `of` that names no kind is refused")
	var bare_of = _doc()
	bare_of["flags"]["flag_definitions"][0]["of"] = "occupant:"
	_check(_has(document.errors(bare_of), "names nobody"),
		"as is one that names nobody after its colon")
	var number_of = _doc()
	number_of["flags"]["flag_definitions"][0]["of"] = 3
	_check(_has(document.errors(number_of), ".of: not a string"),
		"and one that is not a string")
	var spelled = _doc()
	spelled["flags"]["flag_definitions"][0]["of"] = "world"
	spelled["flags"]["flag_definitions"][1]["of"] = "character"
	_check(document.errors(spelled).empty(),
		"`world` and `character` are the two kinds that stand as their word")

	var problems = document.report(doc)
	_check(problems["errors"].empty() and problems["warnings"].empty(),
		"a sound document reports no errors and no wishes")

	var unplaced = _doc()
	unplaced["flags"]["flag_definitions"].append(
		{"name": "ghostFlag", "of": "occupant:Ghost_000"})
	_check(_has(document.report(unplaced)["warnings"], "no person is placed under 'Ghost_000'"),
		"a declaration naming a person the module places nowhere is a wish, not a fault")
	var nowhere = _doc()
	nowhere["flags"]["flag_definitions"].append(
		{"name": "lostFlag", "of": "space:Nowhere_000"})
	_check(_has(document.report(nowhere)["warnings"], "names no space 'Nowhere_000'"),
		"and so is one naming a space the module does not have")
	_check(document.report(nowhere)["errors"].empty(),
		"either way the save is not refused")
	_check(document.report(empty_of)["warnings"].empty(),
		"and a document with errors is told its errors, not its wishes")

	var path = "user://flags_test_module.json"
	var dir = Directory.new()
	if dir.file_exists(path):
		dir.remove(path)
	var refused = document.save_path(path, {}, "", empty_of)
	_check(not refused["ok"] and not dir.file_exists(path),
		"a document whose flags would not load is not written")

	var base = _doc()
	var text = JSON.print(base, "  ")
	var file = File.new()
	file.open(path, File.WRITE)
	file.store_string(text)
	file.close()
	var revision = text.md5_text()
	var edited = base.duplicate(true)
	document.add_flag(edited, "extraFlag", "character")
	var saved = document.save_path(path, base, revision, edited)
	_check(saved["ok"] and not saved["merged"],
		"a document is saved at the revision it was read at")
	_check(typeof(saved["problems"]) == TYPE_ARRAY,
		"with the rest of the module's problems told separately")
	file.open(path, File.READ)
	var held = JSON.parse(file.get_as_text()).result
	file.close()
	_check(Flags.subject_of(held, "extraFlag") == "character",
		"and the file holds the flag as it was declared")

	var other = base.duplicate(true)
	other["items"]["item_definitions"].append({"id": "rope"})
	file.open(path, File.WRITE)
	file.store_string(JSON.print(other, "  "))
	file.close()
	var merge_doc = base.duplicate(true)
	document.add_flag(merge_doc, "extraFlag", "character")
	var merged = document.save_path(path, base, revision, merge_doc)
	_check(merged["ok"] and merged["merged"],
		"a save from a stale revision merges when the other writer changed another section")
	file.open(path, File.READ)
	held = JSON.parse(file.get_as_text()).result
	file.close()
	_check(Flags.holds(held, "extraFlag")
		and held["items"]["item_definitions"].size() == 1,
		"keeping the other writer's items and this writer's flags")
	dir.remove(path)


# A module with a person the flags can be about, a place they can be about, and
# one declaration of each kind: the world's by absence, the character's, a
# person's and a place's.
func _doc() -> Dictionary:
	return {
		"items": {"item_definitions": []},
		"regions": [
			{"name": "Realm", "locations": [
				{"name": "Island", "spaces": [
					{"id": "Boat_000", "occupants": [
						{"id": "Boat_000_GUARD", "creature": "guard"}]},
					{"id": "Dock_000"},
				]},
			]},
		],
		"flags": {"flag_definitions": [
			{"name": "arrivedAtDock"},
			{"name": "iTalkedToGuard", "of": "occupant:Boat_000_GUARD"},
			{"name": "torchesOut", "of": "space:Boat_000"},
			{"name": "metTheDog", "of": "character"},
		]},
	}


func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  " + label)
	else:
		failures += 1
		print("FAIL  " + label)


func _same(lines: Array, expected: Array) -> bool:
	if lines.size() != expected.size():
		return false
	for i in range(lines.size()):
		if str(lines[i]) != str(expected[i]):
			return false
	return true


func _has(lines: Array, needle: String) -> bool:
	for line in lines:
		if str(line).find(needle) >= 0:
			return true
	return false
