#REGIONS MAP TEST:
#	Headless test for what a canvas is handed: the cards and wires a module
#	document reads as (middleware/module/RegionsMap.gd). The document is not
#	touched by either reading, a choice is a wire per choice rather than per
#	destination, a landing is part of the walk but not a wire, reachability is
#	the validator's walk computed without the validator's error gate, and a
#	malformed level is stepped over rather than drawn as an empty space.
#	Run: godot3 --no-window --path Main -s res://test_scripts/regions_map_test.gd
#	Exits non-zero on failure.

extends MainLoop

const RegionsMap = preload("res://middleware/module/RegionsMap.gd")
const Regions = preload("res://middleware/module/RegionsDocument.gd")

var map = RegionsMap.new()
var rd = Regions.new()
var failures = 0


func _initialize() -> void:
	_run()


func _iteration(_delta: float) -> bool:
	return true


func _run() -> void:
	print("--- regions map test ---")
	_cards()
	_reachability()
	_wires()
	_conversation_choices()
	_odd_shapes()
	_read_only()
	print("--- %d failure(s) ---" % failures)
	if failures > 0:
		OS.exit_code = 1


# ============================================================
# The fixture
# ============================================================

# The module the Regions window's own suite draws: a cycle between two boat
# spaces, a third nothing points at, a space reached only by a ChangeLocation's
# landing, and a choice that crosses from one location into another.
func _module() -> Dictionary:
	return {
		"module": "Map_Test",
		"regions": [
			{"name": "Realm", "description": "", "locations": [
				{"name": "Island", "description": "", "spaces": [
					_space("Boat_000", "The game has begun.",
						[{"label": "Look around", "goto": "Boat_001"}], true),
					_space("Boat_001", "The boat rocks.", [
						{"label": "Back", "goto": "Boat_000"},
						{"label": "Cross the sea", "goto": "Sea_000"},
					]),
					_space("Boat_orphan", "Nobody comes here.", []),
				]},
				{"name": "Sea", "description": "", "spaces": [
					{"id": "Sea_000", "action": "ChangeLocation",
						"action_params": ["Harbour", "Dock", "Dock_000"], "text": "",
						"options": []},
				]},
			]},
			{"name": "Harbour", "description": "", "locations": [
				{"name": "Dock", "description": "", "spaces": [_space("Dock_000", "", [])]}]},
		],
	}


func _space(id: String, text: String, options: Array, start := false) -> Dictionary:
	var space = {"id": id, "action": "ShowText", "action_params": [], "text": text,
		"options": options}
	if start:
		space["start"] = true
	return space


# ============================================================
# The cards
# ============================================================

func _cards() -> void:
	var cards = map.cards(_module())
	_check_same(_ids(cards), ["Boat_000", "Boat_001", "Boat_orphan", "Sea_000", "Dock_000"],
		"a card per space, in document order")

	var start = _card(cards, "Boat_000")
	_check(start["start"], "the space the module flags is the start card")
	_check(not _card(cards, "Boat_001")["start"], "and no other card is")
	_check(start["region"] == "Realm" and start["location"] == "Island",
		"a card names the region and location holding it")
	_check(start["action"] == "ShowText" and start["text"] == "The game has begun.",
		"and the action and prose the space carries")
	_check(_card(cards, "Dock_000")["region"] == "Harbour", "across regions too")

	var at = start["at"]
	_check(int(at.get("region", -1)) == 0 and int(at.get("location", -1)) == 0 \
		and int(at.get("space", -1)) == 0, "the card carries the address the rest of the toolset uses")
	_check(int(_card(cards, "Dock_000")["at"].get("region", -1)) == 1,
		"and it is the address, not the names")

	var choices = start["choices"]
	_check(choices.size() == 1, "a card lists the choices its space offers")
	_check(int(choices[0]["index"]) == 0 and choices[0]["label"] == "Look around" \
		and choices[0]["goto"] == "Boat_001", "each a row in its space's own order")
	_check(choices[0]["connected"], "a choice naming a space of this document is connected")

	var boat = _card(cards, "Boat_001")
	_check(boat["choices"].size() == 2 and int(boat["choices"][1]["index"]) == 1,
		"the second choice keeps its place in the array")
	_check(_card(cards, "Boat_orphan")["choices"].empty(), "a space with no choices says so")

	var sea = _card(cards, "Sea_000")
	_check(sea["action"] == "ChangeLocation" and sea["landing"] == "Dock_000",
		"a ChangeLocation's card says where it lands")
	_check(start["landing"] == "", "a space that is not one lands nowhere")

	# What a space holds is counted, not listed, on a card.
	var held = _module()
	held["regions"][0]["locations"][0]["spaces"][1]["occupants"] = [
		{"id": "guard_1", "creature": "guard"}]
	held["regions"][0]["locations"][0]["spaces"][1]["provisions"] = [
		{"id": "chest", "contents": [{"id": "coin"}]}, {"id": "arrow"}]
	var with_held = _card(map.cards(held), "Boat_001")
	_check(with_held["people"] == 1 and with_held["things"] == 2,
		"the people and things a space holds are counted")
	_check(with_held["choices"].size() == 2, "and counting them does not disturb the choices")


# ============================================================
# Reachability
# ============================================================

func _reachability() -> void:
	var cards = map.cards(_module())
	_check(_card(cards, "Boat_orphan")["unreachable"],
		"a space nothing points at is marked not reached")
	for id in ["Boat_000", "Boat_001", "Sea_000", "Dock_000"]:
		_check(not _card(cards, id)["unreachable"],
			"%s is reached and not marked" % id)
	_check(not _card(cards, "Dock_000")["unreachable"],
		"a space only a ChangeLocation lands in is reached, as the validator walks it")

	var no_start = _module()
	no_start["regions"][0]["locations"][0]["spaces"][0].erase("start")
	var nowhere = map.cards(no_start)
	_check(not _card(nowhere, "Boat_000")["start"], "a module with no start marks no start card")
	for card in nowhere:
		_check(not card["unreachable"],
			"and marks nothing not reached - there is nowhere to walk from (%s)" % card["id"])

	# The validator says nothing about reachability for a file with errors, but a
	# canvas has to mark a file the author is still repairing.
	var unsound = _module()
	unsound["regions"][1]["locations"][0]["spaces"][0]["options"] = [
		{"label": "Sail back", "goto": "Ghost_000"}]
	_check(not rd.report(unsound)["errors"].empty(), "a dangling goto is an error to the validator")
	_check(rd.report(unsound)["unreachable"].empty(),
		"and it reports no reachability for a document with errors")
	_check(_card(map.cards(unsound), "Boat_orphan")["unreachable"],
		"the map marks the unreached card anyway")

	# A space that names itself is reached, and the walk still ends.
	var loop = _module()
	loop["regions"][0]["locations"][1]["spaces"][0]["options"] = [
		{"label": "Wait", "goto": "Sea_000"}]
	var looped = map.cards(loop)
	_check(_card(looped, "Sea_000")["choices"][0]["connected"],
		"a space naming itself is a connected choice")
	_check(not _card(looped, "Sea_000")["unreachable"], "and the walk through it terminates")


# ============================================================
# The wires
# ============================================================

func _wires() -> void:
	var wires = map.wires(_module())
	_check(wires.size() == 3, "a wire per choice")
	_check(wires[0]["label"] == "Look around" and wires[0]["goto"] == "Boat_001",
		"a wire carries the label and the id it names")
	_check(int(wires[0]["from"].get("space", -1)) == 0 and int(wires[0]["to"].get("space", -1)) == 1,
		"and the addresses at both ends")
	_check(int(wires[0]["index"]) == 0, "and the choice's place in the array")
	_check(wires[2]["label"] == "Cross the sea" \
		and int(wires[2]["to"].get("location", -1)) == 1,
		"a wire across locations resolves to the space in the other one")

	# Two choices naming one space are two lines: the old canvas kept one
	# connection per destination id and lost the other.
	var twice = _module()
	twice["regions"][0]["locations"][0]["spaces"][0]["options"] = [
		{"label": "Look", "goto": "Boat_001"}, {"label": "Look again", "goto": "Boat_001"}]
	var doubled = map.wires(twice)
	_check(doubled.size() == 4, "two choices to one space are two wires")
	_check(int(doubled[0]["to"].get("space", -1)) == 1 and int(doubled[1]["to"].get("space", -1)) == 1,
		"and both resolve to it")

	# A row the author has started but not finished is still a row.
	var blank = _module()
	blank["regions"][0]["locations"][0]["spaces"][2]["options"] = [
		{"label": "Wait", "goto": ""}]
	_check(map.wires(blank)[-1]["to"].empty(), "a blank goto is a wire that resolves to nowhere")
	_check(not _card(map.cards(blank), "Boat_orphan")["choices"][0]["connected"],
		"and its choice is not connected")

	# Nor does a blank goto resolve to a space that happens to have no id: nothing
	# written in a row is nothing, not the first unnamed space in the file.
	var unnamed = _module()
	unnamed["regions"][0]["locations"][0]["spaces"][0]["id"] = ""
	unnamed["regions"][0]["locations"][0]["spaces"][2]["options"] = [
		{"label": "Wait", "goto": ""}]
	_check(map.wires(unnamed)[-1]["to"].empty(),
		"a blank goto does not resolve to a space with no id")

	var dangling = _module()
	dangling["regions"][0]["locations"][0]["spaces"][0]["options"] = [
		{"label": "Sail", "goto": "Ghost_000"}]
	_check(map.wires(dangling)[0]["to"].empty(), "a goto naming no space resolves to nowhere")
	_check(not _card(map.cards(dangling), "Boat_000")["choices"][0]["connected"],
		"and the card says so beside the choice")

	# A file that slipped a duplicate past the validator reads as its first space,
	# the rule find_space keeps.
	var duplicate = _module()
	duplicate["regions"][1]["locations"][0]["spaces"].append(_space("Boat_001", "", []))
	var duped = map.cards(duplicate)
	_check(duped.size() == 6, "a duplicate id is still a card of its own")
	_check(int(map.wires(duplicate)[0]["to"].get("region", -1)) == 0 \
		and int(map.wires(duplicate)[0]["to"].get("space", -1)) == 1,
		"and a goto naming it resolves to the first space with that id")


# ============================================================
# A choice that starts a conversation
# ============================================================

# A talk is no wire: its entries are played beside the offering space, in that
# space's own location, so there is no card to point at. The choice carries the
# resref and the entry it opens on, and is connected when the document holds the
# conversation.
func _conversation_choices() -> void:
	var doc = _module()
	doc["conversations"] = {"conversation_definitions": [
		{"id": "boat_talk", "entries": [
			{"id": "boat_talk_e00", "text": "The boat speaks.",
				"options": [{"label": "Goodbye."}]}]}]}
	doc["regions"][0]["locations"][0]["spaces"][0]["options"] = [
		{"label": "Speak", "conversation": "boat_talk"}]
	var card = _card(map.cards(doc), "Boat_000")
	_check(card["choices"].size() == 1, "a conversation choice is a row on the card")
	_check(str(card["choices"][0]["conversation"]) == "boat_talk",
		"carrying the resref of the talk it starts")
	_check(str(card["choices"][0]["goto"]) == "" and str(card["choices"][0]["entry"]) == "",
		"and no space or entry it opens on")
	_check(card["choices"][0]["connected"], "a conversation the document holds is connected")
	_check(map.wires(doc).size() == 2, "a conversation choice casts no wire")
	_check(not _card(map.cards(doc), "Boat_000")["unreachable"],
		"and leaves the offering space reached")

	var unknown = _module()
	unknown["regions"][0]["locations"][0]["spaces"][0]["options"] = [
		{"label": "Speak", "conversation": "ghost_talk"}]
	_check(not _card(map.cards(unknown), "Boat_000")["choices"][0]["connected"],
		"a conversation the document does not hold is not connected")
	_check(map.wires(unknown).size() == 2, "and casts no wire either")

	var on_entry = _module()
	on_entry["conversations"] = doc["conversations"]
	on_entry["regions"][0]["locations"][0]["spaces"][0]["options"] = [
		{"label": "Ask", "conversation": "boat_talk", "entry": "boat_talk_e00"}]
	_check(_card(map.cards(on_entry), "Boat_000")["choices"][0]["entry"] == "boat_talk_e00",
		"a choice naming the entry it opens on carries it")


# ============================================================
# Shapes the reader steps over
# ============================================================

func _odd_shapes() -> void:
	_check(map.cards({}).empty(), "a document with no regions reads as no cards")
	_check(map.wires({}).empty(), "and no wires")

	var not_array = {"regions": "none"}
	_check(map.cards(not_array).empty(), "a regions key that is not a list reads as no cards")

	var odd = _module()
	odd["regions"][0]["locations"].append("not a location")
	odd["regions"][0]["locations"][1]["spaces"].append(42)
	_check(map.cards(odd).size() == 5,
		"a location or a space that is not a record is stepped over, not drawn")

	var no_options = _module()
	no_options["regions"][0]["locations"][0]["spaces"][0]["options"] = "look"
	var bare = _card(map.cards(no_options), "Boat_000")
	_check(bare["choices"].empty(), "options that are not a list are no choices")
	_check(map.wires(no_options).size() == 2, "and no wires from that space")

	var junk = _module()
	junk["regions"][0]["locations"][0]["spaces"][0]["options"] = [
		{"label": "Look around", "goto": "Boat_001"}, "the sun"]
	_check(_card(map.cards(junk), "Boat_000")["choices"].size() == 1,
		"an option that is not a record is stepped over")
	_check(map.wires(junk).size() == 3, "and casts no wire")

	var short = _module()
	short["regions"][0]["locations"][1]["spaces"][0]["action_params"] = ["Harbour", "Dock"]
	_check(_card(map.cards(short), "Sea_000")["landing"] == "",
		"a ChangeLocation whose parameters stop short lands nowhere")

	var twice_start = _module()
	twice_start["regions"][0]["locations"][0]["spaces"][1]["start"] = true
	var two = map.cards(twice_start)
	_check(_card(two, "Boat_000")["start"] and not _card(two, "Boat_001")["start"],
		"with two starts flagged, the first in document order is the start, as start_of says")


# ============================================================
# Readings, not writes
# ============================================================

func _read_only() -> void:
	var doc = _module()
	var before = JSON.print(doc)
	map.cards(doc)
	map.wires(doc)
	_check(JSON.print(doc) == before, "reading the cards and the wires leaves the document as it was")

	var cards = map.cards(doc)
	cards[0]["at"]["space"] = 99
	cards[0]["choices"].clear()
	_check(JSON.print(doc) == before, "and changing what a reading handed back does not reach it")


# ============================================================
# The helpers
# ============================================================

func _card(cards: Array, id: String) -> Dictionary:
	for card in cards:
		if card["id"] == id:
			return card
	return {}


func _ids(cards: Array) -> Array:
	var ids = []
	for card in cards:
		ids.append(card["id"])
	return ids


func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  " + label)
	else:
		failures += 1
		print("FAIL  " + label)


func _check_same(lines: Array, expected: Array, label: String) -> void:
	_check(_same(lines, expected), label)
	if not _same(lines, expected):
		print("   expected: ", expected)
		print("   reported: ", lines)


func _same(lines: Array, expected: Array) -> bool:
	if lines.size() != expected.size():
		return false
	for i in range(lines.size()):
		if str(lines[i]) != str(expected[i]):
			return false
	return true
