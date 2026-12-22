#CONVERSATIONS TEST:
#	Headless test for the reader that finds a module's conversations in its space
#	ids (middleware/module/Conversations.gd): which resrefs the document holds, in
#	what order, which spaces are an entry, where a conversation starts, and which
#	ids name no conversation at all. The rule is the converter's naming of a
#	dialogue's entries, and the two doors that read it - the fields that pick a
#	conversation and the save gate that refuses one the document does not hold -
#	both come through here.
#	Run: godot3 --no-window --path Main -s res://test_scripts/conversations_test.gd
#	Exits non-zero on failure.

extends MainLoop

const Conversations = preload("res://middleware/module/Conversations.gd")

var failures = 0


func _initialize() -> void:
	_run()


func _iteration(_delta: float) -> bool:
	return true


func _run() -> void:
	print("--- conversations test ---")
	var doc = _doc()

	_check(_same(Conversations.resrefs(doc), ["guard_talk", "sea_breeze", "seb_dialog"]),
		"the conversations are read from the entry ids, in document order, each once")
	_check(Conversations.entries(doc, "guard_talk") == [
		"Boat_000__guard_talk_e00", "Boat_000__guard_talk_e01",
		"Shore_000__guard_talk_e00"],
		"a conversation is every space whose id names it, across locations")
	_check(Conversations.entries(doc, "nobody") == [],
		"and a resref the document does not hold has no entries")
	_check(Conversations.holds(doc, "sea_breeze") and not Conversations.holds(doc, "nobody"),
		"a document holds the conversations its spaces are entries of")
	_check(not Conversations.holds(doc, ""), "and holds no conversation called nothing")

	var at = Conversations.first_space(doc, "guard_talk")
	_check(at.size() == 3 and at["region"] == 0 and at["location"] == 0 and at["space"] == 1,
		"a conversation starts at its first entry in document order")
	at = Conversations.first_space(doc, "seb_dialog")
	_check(at.size() == 3 and at["region"] == 1 and at["location"] == 0 and at["space"] == 0,
		"including one no person carries, in the synthetic location the converter uses")
	_check(Conversations.first_space(doc, "nobody").empty(),
		"a conversation the document does not hold starts nowhere")

	# The convention: the resref is the text between the last `__` and the `_eNN`
	# that ends the id. An ordinary space, an id ending in something else, and an
	# entry number that is not all digits all name no conversation.
	_check(Conversations.resref_of("Boat_000") == "",
		"an ordinary space names no conversation")
	_check(Conversations.resref_of("Boat_000__guard_talk") == "",
		"an id with no entry number names none either")
	_check(Conversations.resref_of("Boat_000__guard_talk_e0x") == "",
		"and neither does an entry number that is not a number")
	_check(Conversations.resref_of("Boat_000__guard_talk_e00") == "guard_talk",
		"the resref is the part after the last double underscore")
	_check(Conversations.resref_of("Boat_000__sea_breeze_e00") == "sea_breeze",
		"the resref's own underscores are part of it")
	_check(Conversations.resref_of("unplaced__seb_dialog_e100") == "seb_dialog",
		"an entry past the ninety-ninth is still an entry")
	_check(Conversations.resref_of("Boat_000__talk_e00_extra") == "",
		"an id that does not end in the entry number names no conversation")
	_check(Conversations.resref_of("") == "", "and neither does an empty id")

	# A document that holds no regions, or a regions list that is not a list, has no
	# conversations rather than being an error to the reader.
	_check(Conversations.resrefs({}).empty() and Conversations.resrefs({"regions": 3}).empty(),
		"a document with no regions holds no conversations")
	_check(Conversations.resrefs({"regions": [{"locations": [{"spaces": [5, {"id": 7}]}]}]}).empty(),
		"a record that is not an object is passed over rather than read as an entry")

	print("--- %d failure(s) ---" % failures)
	if failures > 0:
		OS.exit_code = 1


# Two locations holding one conversation each and a second entry of one of them,
# an ordinary space beside them, and a conversation no person carries.
func _doc() -> Dictionary:
	return {"regions": [
		{"name": "Realm", "locations": [
			{"name": "Boat", "spaces": [
				{"id": "Boat_000"},
				{"id": "Boat_000__guard_talk_e00"},
				{"id": "Boat_000__guard_talk_e01"},
			]},
			{"name": "Shore", "spaces": [
				{"id": "Shore_000"},
				{"id": "Shore_000__sea_breeze_e00"},
				{"id": "Shore_000__guard_talk_e00"},
			]},
		]},
		{"name": "Elsewhere", "locations": [
			{"name": "Nowhere", "spaces": [
				{"id": "unplaced__seb_dialog_e00"},
				{"id": "unplaced__seb_dialog_e12"},
			]},
		]},
	]}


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
