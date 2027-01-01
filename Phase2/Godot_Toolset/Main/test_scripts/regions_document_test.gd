#REGIONS DOCUMENT TEST:
#	Headless test for the regions side of the module document API.
#	Run: godot3 --no-window --path Main -s res://test_scripts/regions_document_test.gd
#	Exits non-zero on failure.

extends MainLoop

const Regions = preload("res://middleware/module/RegionsDocument.gd")
const ItemDocument = preload("res://middleware/items/ItemDocument.gd")
const Actions = preload("res://middleware/module/ModuleActions.gd")

const DIR = "user://regions_document_test"
const PATH = "user://regions_document_test/module.json"
const BROKEN = "user://regions_document_test/broken.json"
const GARBAGE = "user://regions_document_test/garbage.json"
const ABSENT = "user://regions_document_test/absent.json"
const REWRITTEN = "user://regions_document_test/rewritten.json"
const UNSOUND = "user://regions_document_test/unsound.json"
const GATE = "user://regions_document_test/gate.json"
const GATE_BROKEN = "user://regions_document_test/gate_broken.json"
const LISTED = "user://regions_document_test/listed.json"

var rd = Regions.new()
var items = ItemDocument.new()
var failures = 0


func _initialize() -> void:
	_run()


func _iteration(_delta: float) -> bool:
	return true


func _run() -> void:
	print("--- regions document test ---")
	_clean()
	_readers()
	_validator_rules()
	_validator_accepts()
	_warnings()
	_unreachable()
	_spaces()
	_spellings()
	_places()
	_files()
	_save_gate()
	print("--- %d failure(s) ---" % failures)
	if failures > 0:
		OS.exit_code = 1


func _clean() -> void:
	# Files of this test's own, in a folder of its own: the real user:// tree holds
	# the modules an author is working on.
	var dir = Directory.new()
	if not dir.dir_exists(DIR):
		dir.make_dir_recursive(DIR)
		return
	for path in [PATH, BROKEN, GARBAGE, REWRITTEN, UNSOUND, GATE, GATE_BROKEN, LISTED]:
		dir.remove(path)


# ============================================================
# The fixture
# ============================================================

# One module with the two reference shapes a regions editor has to survive: an
# option naming a space in another location - which is the way between
# locations, and what the game moves the player by - and a ChangeLocation naming
# a place by its three names (the hand-written way of travelling).
# Boat_orphan is the space nothing points at.
func _module() -> Dictionary:
	var doc = items.empty_document()
	doc["module"] = "regions_test"
	doc["regions"] = _regions()
	return doc


func _regions() -> Array:
	return [
		{
			"name": "Tempest",
			"description": "A sea",
			"locations": [
				{
					"name": "Boat",
					"description": "",
					"spaces": [
						{
							"id": "Boat_000",
							"start": true,
							"action": "ShowText",
							"action_params": [],
							"text": "The game has begun.",
							"options": [{"label": "Look around", "goto": "Boat_001"}],
						},
						{
							"id": "Boat_001",
							"action": "ShowText",
							"action_params": [],
							"text": "The boat rocks.",
							"options": [
								{"label": "Back", "goto": "Boat_000"},
								{"label": "Cross the sea", "goto": "Sea_000"},
							],
						},
						{
							"id": "Boat_orphan",
							"action": "ShowText",
							"action_params": [],
							"text": "Nobody comes here.",
							"options": [],
						},
					],
				},
				{
					"name": "Sea",
					"description": "",
					"spaces": [
						{
							"id": "Sea_000",
							"action": "ChangeLocation",
							"action_params": ["Harbour", "Dock", "Dock_000"],
							"text": "",
							"options": [],
						},
					],
				},
			],
		},
		{
			"name": "Harbour",
			"description": "",
			"locations": [
				{
					"name": "Dock",
					"description": "",
					"spaces": [
						{
							"id": "Dock_000",
							"action": "ShowText",
							"action_params": [],
							"text": "",
							"options": [],
						},
					],
				},
			],
		},
	]


# ============================================================
# Reading
# ============================================================

func _readers() -> void:
	var doc = _module()
	_check(rd.regions_of(doc).size() == 2, "the two regions come back in document order")
	_check(rd.locations_of(doc, 0).size() == 2, "a region's locations come back")
	_check(rd.spaces_of(doc, 0, 0).size() == 3, "a location's spaces come back")
	_check(rd.spaces_of(doc, 0, 1).size() == 1, "and each location its own")

	var bare = {"module": "no regions here"}
	_check(rd.regions_of(bare).empty(), "a document with no regions has none")
	_check(rd.locations_of(bare, 0).empty(), "no regions, no locations")
	_check(rd.spaces_of(bare, 0, 0).empty(), "no regions, no spaces")
	_check(rd.locations_of(doc, 9).empty(), "a region that is not there has no locations")
	_check(rd.spaces_of(doc, 0, 9).empty(), "a location that is not there has no spaces")
	var wrong_shape = {"regions": "not an array"}
	_check(rd.regions_of(wrong_shape).empty(), "a regions section that is not an array reads as none")

	var found = rd.find_space(doc, "Boat_001")
	_check(not found.empty(), "a space is found by its id")
	_check(_json(found["at"]) == _json({"region": 0, "location": 0, "space": 1}),
		"and found with the address a tree row would hand back")
	_check(str(found["region"].get("name", "")) == "Tempest", "with the region it sits in")
	_check(str(found["location"].get("name", "")) == "Boat", "and the location")
	_check(rd.find_space(doc, "Ghost_000").empty(), "an id nothing has is not found")

	# What the canvas draws its lines from and what a form shows beside a space.
	var middle = rd.links_of(doc, "Boat_001")
	_check(middle["outgoing"].size() == 2, "a space's own choices are its outgoing links, in order")
	_check(middle["outgoing"][0]["label"] == "Back" and middle["outgoing"][0]["goto"] == "Boat_000",
		"a choice carries its label and where it goes")
	_check(middle["incoming"].size() == 1, "and what points at it is its incoming links")
	_check(middle["incoming"][0]["id"] == "Boat_000" and middle["incoming"][0]["index"] == 0,
		"an incoming link names the space that offers it and the row it is")
	var start = rd.links_of(doc, "Boat_000")
	_check(start["outgoing"].size() == 1 and start["incoming"].size() == 1, "the first space is pointed at too")
	_check(start["incoming"][0]["id"] == "Boat_001", "by the space it leads to, so a cycle draws as two lines")
	var orphan = rd.links_of(doc, "Boat_orphan")
	_check(orphan["outgoing"].empty() and orphan["incoming"].empty(), "a space nothing reaches has neither")

	# Several parents: one space named by three choices elsewhere is three rows.
	var hub = _module()
	var spaces = hub["regions"][0]["locations"][0]["spaces"]
	spaces[2]["options"] = [
		{"label": "One", "goto": "Boat_001"},
		{"label": "Two", "goto": "Boat_001"},
		{"label": "Three", "goto": "Boat_001"},
	]
	var many = rd.links_of(hub, "Boat_001")
	_check(many["incoming"].size() == 4, "a space with four parents has four incoming rows")
	_check(many["incoming"][3]["id"] == "Boat_orphan" and many["incoming"][3]["index"] == 2,
		"the rows come in document order, one per choice")

	# The start is a fact about the document like any other: the walk behind
	# unreachable() begins at it, a tree marks its row, and a summary names it.
	var begins = rd.start_of(doc)
	_check(str(begins.get("id", "")) == "Boat_000", "the space the module starts at is read by its id")
	_check(_json(begins.get("at", {})) == _json({"region": 0, "location": 0, "space": 0}),
		"and read with the address a tree row hands back for it")
	var unflagged = _module()
	unflagged["regions"][0]["locations"][0]["spaces"][0].erase("start")
	_check(rd.start_of(unflagged).empty(), "a module that flags no start has none to read")
	var flagged_twice = _module()
	flagged_twice["regions"][0]["locations"][0]["spaces"][1]["start"] = true
	_check(str(rd.start_of(flagged_twice).get("id", "")) == "Boat_000",
		"and two starts read as the first in document order, which is where the walk begins")


# ============================================================
# The validator: one broken thing, one message
# ============================================================

func _validator_rules() -> void:
	_check(_same(rd.report({})["errors"], ["regions: missing or not an array"]),
		"a document with no regions section is refused")
	var empty = items.empty_document()
	_check(_same(rd.report(empty)["errors"], ["regions: no regions"]),
		"and a module document with an empty regions section is refused")

	_refuses("_break_no_regions", "regions: missing or not an array", "the missing section is named")
	_refuses("_break_regions_empty", "regions: no regions", "an empty regions section is named")
	_refuses("_break_region_object", "regions[1]: not an object", "a region that is not an object")
	_refuses("_break_region_name", "regions[1].name: missing or not a non-empty string",
		"a region with no name")
	_refuses("_break_region_description", "regions[1].description: not a string",
		"a region description that is not text")
	_refuses("_break_locations", "regions[1].locations: missing or not an array",
		"a region with no locations array")
	_refuses("_break_location_object", "regions[1].locations[0]: not an object",
		"a location that is not an object")
	_refuses("_break_location_name", "regions[1].locations[0].name: missing or not a non-empty string",
		"a location with no name")
	_refuses("_break_spaces", "regions[1].locations[0].spaces: missing or not an array",
		"a location with no spaces array")
	_refuses("_break_space_object", "regions[0].locations[0].spaces[2]: not an object",
		"a space that is not an object")
	_refuses("_break_space_id", "regions[0].locations[0].spaces[2].id: missing or not a non-empty string",
		"a space with no id")
	_refuses("_break_duplicate_id", "regions[0].locations[0].spaces[2].id: duplicate space id 'Boat_000'",
		"an id another space already has")
	_refuses("_break_duplicate_person",
		"regions[0].locations[0].spaces[1].occupants[0].id: duplicate person id 'guard_1' (already in Boat_000)",
		"a tag another space's person already holds, since a tag names one person (ModuleSchemas.md §7 q10)")
	_refuses("_break_person_shape",
		"regions[0].locations[0].spaces[0].occupants[0].creature: missing or not a non-empty string",
		"a person with no creature, which the report now refuses in the space window's words")
	_refuses("_break_action", "regions[0].locations[0].spaces[2].action: missing or not a non-empty string",
		"a space with no action")
	_refuses("_break_params", "regions[0].locations[0].spaces[2].action_params: missing or not an array",
		"a space with no parameter list")
	_refuses("_break_param_type", "regions[0].locations[0].spaces[2].action_params[1]: not a string",
		"a parameter that is not text")
	_refuses("_break_text", "regions[0].locations[0].spaces[2].text: missing or not a string",
		"a space with nothing to say, not even an empty string")
	_refuses("_break_options", "regions[0].locations[0].spaces[2].options: missing or not an array",
		"a space with no option list")
	_refuses("_break_option_object", "regions[0].locations[0].spaces[2].options[0]: not an object",
		"an option row that is not an object")
	_refuses("_break_option_label",
		"regions[0].locations[0].spaces[2].options[0].label: missing or not a non-empty string",
		"an option with no label")
	_refuses("_break_option_goto", "regions[0].locations[0].spaces[2].options[0].goto: missing or not a non-empty string",
		"an option that goes nowhere")
	_refuses("_break_start_type", "regions[0].locations[0].spaces[2].start: not a bool",
		"a start flag that is not a bool")
	_refuses("_break_provisions", "regions[0].locations[0].spaces[2].provisions: not an array",
		"a provisions list that is not an array")
	_refuses("_break_goto", "regions[0].locations[0].spaces[0].options[0].goto: unknown space 'Nowhere'",
		"an option naming a space nothing defines")
	_refuses("_break_option_both",
		"regions[0].locations[0].spaces[2].options[0]: states both goto and conversation",
		"a choice that leads two ways at once")
	_refuses("_break_option_conversation_empty",
		"regions[0].locations[0].spaces[2].options[0].conversation: missing or not a non-empty string",
		"a choice naming an empty conversation")
	_refuses("_break_option_conversation_unknown",
		"regions[0].locations[0].spaces[2].options[0].conversation: names no conversation in this document",
		"a choice naming a conversation the document does not hold")
	_refuses("_break_option_conversation_silent",
		"regions[0].locations[0].spaces[2].options[0].conversation: opens a conversation with no entries",
		"a choice opening a conversation with nothing to say")
	_refuses("_break_option_entry_alone",
		"regions[0].locations[0].spaces[2].options[0].entry: named without a conversation",
		"an entry named without a conversation")
	_refuses("_break_option_entry_empty",
		"regions[0].locations[0].spaces[2].options[0].entry: missing or not a non-empty string",
		"an entry left empty")
	_refuses("_break_option_entry_unknown",
		"regions[0].locations[0].spaces[2].options[0].entry: names no entry of conversation 'boat_talk'",
		"an entry the conversation does not hold")
	# A conversation may be offered from more than one location: a person a script
	# sends into another area is spoken to where they arrive, and the game gives
	# each room offering the talk its own copy of the entries, named so that no
	# two copies share an id (ModuleDocument._build_location).
	var twice = _module()
	_break_offered_twice(twice)
	_check(rd.report(twice)["errors"].empty(),
		"a conversation offered from two locations is sound")
	if not rd.report(twice)["errors"].empty():
		print("   reported: ", rd.report(twice)["errors"])
	_refuses("_break_no_start", "no space is marked start",
		"a module with nowhere to begin")
	_refuses("_break_ability_check",
		"regions[0].locations[0].spaces[2].action_params: TestAbilityCheck requires 2 parameters",
		"a TestAbilityCheck with one parameter")
	_refuses("_break_conditional_params",
		"regions[0].locations[0].spaces[2].action_params: AbilityCheck_Conditional requires 2 parameters",
		"a conditional check with one parameter")
	_refuses("_break_conditional_options",
		"regions[0].locations[0].spaces[2].options: AbilityCheck_Conditional requires 2 options",
		"a conditional check with one option")
	_refuses("_break_requires_object",
		"regions[0].locations[0].spaces[2].options[0].requires: not an object",
		"a choice's condition that is not an object")
	_refuses("_break_requires_occupant",
		"regions[0].locations[0].spaces[2].options[0].requires.occupant: not a non-empty string",
		"a choice asking for a person by no name")
	_refuses("_break_requires_flag_alone",
		"regions[0].locations[0].spaces[2].options[0].requires: flag and is are asked together or not at all",
		"a choice asking about a flag with no number to compare it to")
	_refuses("_break_requires_both_ways",
		"regions[0].locations[0].spaces[2].options[0].requires: flags is the several-test spelling of flag and is",
		"a choice asking the same question both ways at once")
	_refuses("_break_requires_no_tests",
		"regions[0].locations[0].spaces[2].options[0].requires.flags: not a non-empty list of flag and is",
		"a choice asking several things and none of them")
	_refuses("_break_requires_bad_test",
		"regions[0].locations[0].spaces[2].options[0].requires.flags[1].flag: not a non-empty string",
		"and one of the tests it asks with no flag to ask about")
	_refuses("_break_set_flag_params",
		"regions[0].locations[0].spaces[2].action_params: SetFlag requires 2 parameters",
		"a SetFlag that does not say what to set")
	_refuses("_break_move_person_params",
		"regions[0].locations[0].spaces[2].action_params: MovePerson requires 1 parameter "
			+ "(and the person leaves) or 4 (region, location and space they move to)",
		"a MovePerson that says neither the person nor where to")
	_refuses("_break_kill_person_params",
		"regions[0].locations[0].spaces[2].action_params: KillPerson requires 1 parameter (the person)",
		"a KillPerson naming no person")
	_refuses("_break_damage_player_wound",
		"regions[0].locations[0].spaces[2].action_params[0]: a wound is 0 hit points or more",
		"a wound of fewer than no hit points")

	var no_objects = _module()
	no_objects["regions"][0] = 7
	_check(_contains(rd.report(no_objects)["errors"], "regions[0]: not an object"),
		"a broken region does not stop the walk of the rest")


func _refuses(mutator: String, expected: String, label: String) -> void:
	var doc = _module()
	call(mutator, doc)
	var errors = rd.report(doc)["errors"]
	_check(_same(errors, [expected]), label)
	if not _same(errors, [expected]):
		print("   expected: ", [expected])
		print("   reported: ", errors)


func _validator_accepts() -> void:
	var doc = _module()
	_check(rd.report(doc)["errors"].empty(), "the worked module loads")
	if not rd.report(doc)["errors"].empty():
		print("   reported: ", rd.report(doc)["errors"])

	# A tag names one person (ModuleSchemas.md §7 q10), not one name per space:
	# two people under two tags are two people, wherever they stand.
	var people = _module()
	var boat = people["regions"][0]["locations"][0]["spaces"]
	boat[0]["occupants"] = [{"id": "guard_1", "creature": "guardbody"}]
	boat[1]["occupants"] = [{"id": "guard_2", "creature": "guardbody"}]
	_check(rd.report(people)["errors"].empty(), "two people under two tags load")
	if not rd.report(people)["errors"].empty():
		print("   reported: ", rd.report(people)["errors"])

	# Two parameters and two options is what a conditional check asks for.
	var ok = _module()
	var space = ok["regions"][0]["locations"][0]["spaces"][2]
	space["action"] = "AbilityCheck_Conditional"
	space["action_params"] = ["Strength", "Charisma"]
	space["options"] = [
		{"label": "Pass", "goto": "Boat_000"},
		{"label": "Fail", "goto": "Boat_001"},
	]
	_check(rd.report(ok)["errors"].empty(), "a conditional check with two of each loads")

	var check = _module()
	var tested = check["regions"][0]["locations"][0]["spaces"][2]
	tested["action"] = "TestAbilityCheck"
	tested["action_params"] = ["Strength", "Charisma"]
	_check(rd.report(check)["errors"].empty(), "an ability check with two parameters loads")

	# The four actions the play-through's own state is changed by, in the shapes
	# the game dispatches them in (ModuleDocument._check_action).
	var flagging = _module()
	var flagged = flagging["regions"][0]["locations"][0]["spaces"][2]
	flagged["action"] = "SetFlag"
	flagged["action_params"] = ["took_the_seal", "1"]
	_check(rd.report(flagging)["errors"].empty(), "a space that sets a flag loads")
	var leaving = _module()
	var gone = leaving["regions"][0]["locations"][0]["spaces"][2]
	gone["action"] = "MovePerson"
	gone["action_params"] = ["Guard_01"]
	_check(rd.report(leaving)["errors"].empty(), "a person moved out of the module loads")
	var relocated = _module()
	var sent = relocated["regions"][0]["locations"][0]["spaces"][2]
	sent["action"] = "MovePerson"
	sent["action_params"] = ["Guard_01", "Sea", "Boat", "Boat_001"]
	_check(rd.report(relocated)["errors"].empty(), "a person moved to a named space loads")
	var dying = _module()
	var killed = dying["regions"][0]["locations"][0]["spaces"][2]
	killed["action"] = "KillPerson"
	killed["action_params"] = ["Guard_01"]
	_check(rd.report(dying)["errors"].empty(), "a person taken out by dying loads")
	var wounding = _module()
	var hurt = wounding["regions"][0]["locations"][0]["spaces"][2]
	hurt["action"] = "DamagePlayer"
	hurt["action_params"] = ["3"]
	_check(rd.report(wounding)["errors"].empty(), "a room that spends the player's hit points loads")

	# A choice may ask before it is offered, of a person standing there and of a
	# flag the play-through carries.
	var asked = _module()
	asked["regions"][0]["locations"][0]["spaces"][0]["options"] = [
		{"label": "Look around", "goto": "Boat_001",
			"requires": {"occupant": "guard_1", "flag": "took_the_seal", "is": 1}}]
	_check(rd.report(asked)["errors"].empty(), "a choice that asks for a person and a flag loads")
	var waiting = _module()
	waiting["regions"][0]["locations"][0]["spaces"][0]["options"] = [
		{"label": "Look around", "goto": "Boat_001", "requires": {"flag": "took_the_seal", "is": 0}}]
	_check(rd.report(waiting)["errors"].empty(),
		"and one asking a flag for 0 loads, which is what a flag nothing has set reads as")

	# The engine's loader needs no description anywhere and no provisions at all.
	_check(rd.report({"regions": [{"name": "R", "locations": [
		{"name": "L", "spaces": [{"id": "S", "action": "ShowText", "action_params": [],
			"text": "", "options": [], "start": true}]}]}]})["errors"].empty(),
		"the shortest module the engine loads validates")

	# A choice may lead into a conversation the document holds, opening its first
	# entry or one it names. The entries themselves are the conversations section's
	# business; here the choice only has to name something that is there.
	var talking = _module()
	_add_boat_talk(talking)
	talking["regions"][0]["locations"][0]["spaces"][2]["options"] = [
		{"label": "Speak", "conversation": "boat_talk"}]
	_check(rd.report(talking)["errors"].empty(), "a choice that opens a conversation loads")
	var on_entry = _module()
	_add_boat_talk(on_entry)
	on_entry["regions"][0]["locations"][0]["spaces"][2]["options"] = [
		{"label": "Ask", "conversation": "boat_talk", "entry": "e00"}]
	_check(rd.report(on_entry)["errors"].empty(), "and one that opens a named entry")
	var twice_here = _module()
	_add_boat_talk(twice_here)
	twice_here["regions"][0]["locations"][0]["spaces"][2]["options"] = [
		{"label": "Speak", "conversation": "boat_talk"}]
	twice_here["regions"][0]["locations"][0]["spaces"][1]["options"].append(
		{"label": "Speak", "conversation": "boat_talk"})
	_check(rd.report(twice_here)["errors"].empty(),
		"a conversation offered twice from one location loads, the entries in that one place")


# ============================================================
# The warnings: what the schema wishes for, which never refuses a save
# ============================================================

func _warnings() -> void:
	var doc = _module()
	_check_same(rd.report(doc)["warnings"], [],
		"a choice naming a space in another location is the way between locations, and no warning")
	_check(rd.report(doc)["errors"].empty(), "and it is not refused")

	var two_starts = _module()
	two_starts["regions"][0]["locations"][0]["spaces"][2]["start"] = true
	_check(_contains(rd.report(two_starts)["warnings"],
		"regions[0].locations[0].spaces[2].start: more than one space is flagged start"),
		"a second start is warned about")
	_check(rd.report(two_starts)["errors"].empty(), "a second start is not refused")

	# A person's conversation names a record in the conversations section; one the
	# document holds no record of is warned about rather than refused, because the
	# game's validator reads the field as a string and asks it for prose.
	var talkless = _module()
	talkless["regions"][0]["locations"][0]["spaces"][0]["occupants"] = [
		{"id": "guard_1", "creature": "guard", "conversation": "gone_talk"}]
	_check(_contains(rd.report(talkless)["warnings"],
		"regions[0].locations[0].spaces[0].occupants[0].conversation: names no conversation in this document"),
		"a conversation the document does not hold is warned about")
	_check(rd.report(talkless)["errors"].empty(), "and it is not refused")
	var carried = _module()
	carried["regions"][0]["locations"][0]["spaces"][0]["occupants"] = [
		{"id": "guard_1", "creature": "guard", "conversation": "guard_talk"}]
	carried["conversations"] = {"conversation_definitions": [
		{"id": "guard_talk", "entries": [
			{"id": "e00", "text": "", "options": [{"label": "Farewell."}]}]}]}
	_check(not _contains(rd.report(carried)["warnings"], "names no conversation"),
		"one the document holds is not warned about")

	var unknown = _module()
	unknown["regions"][0]["locations"][0]["spaces"][2]["action"] = "ShowMovies"
	_check(_contains(rd.report(unknown)["warnings"],
		"regions[0].locations[0].spaces[2].action: 'ShowMovies' is not an action the game dispatches"),
		"an action the engine does not dispatch is warned about")
	_check(rd.report(unknown)["errors"].empty(), "and is not refused")

	# The four the play-through's own state is changed by are the game's own, so
	# they stand beside ShowText without a word against them.
	for action_and_params in [["SetFlag", ["took_the_seal", "1"]], ["MovePerson", ["Guard_01"]],
			["KillPerson", ["Guard_01"]], ["DamagePlayer", ["1"]]]:
		var acting = _module()
		var acting_space = acting["regions"][0]["locations"][0]["spaces"][2]
		acting_space["action"] = action_and_params[0]
		acting_space["action_params"] = action_and_params[1]
		_check(not _contains(rd.report(acting)["warnings"], "is not an action the game dispatches"),
			"%s is an action the game dispatches" % action_and_params[0])

	var named = _module()
	named["regions"][1]["name"] = "Tempest"
	var named_warnings = rd.report(named)["warnings"]
	_check(_contains(named_warnings, "regions[1].name: duplicate region name 'Tempest'"),
		"two regions of one name are warned about")
	_check(_contains(named_warnings, "ChangeLocation names no region 'Harbour'"),
		"and the destination that named the old one is warned about too")

	var doubled = _module()
	doubled["regions"][0]["locations"].append({"name": "Boat", "description": "", "spaces": []})
	_check(_contains(rd.report(doubled)["warnings"],
		"regions[0].locations[2].name: duplicate location name 'Boat'"),
		"two locations of one name in a region are warned about")

	# A die the game can roll, in either notation the module XML used.
	var dice = _module()
	var roller = dice["regions"][0]["locations"][0]["spaces"][2]
	roller["action"] = "TestDieRollAction"
	roller["action_params"] = ["D6", "2D10", "1D20+3", "20"]
	_check(rd.report(dice)["errors"].empty(), "a die roll loads")
	_check(not _contains(rd.report(dice)["warnings"], "names no die type"),
		"and every way of naming a die it knows passes")
	if _contains(rd.report(dice)["warnings"], "names no die type"):
		print("   reported: ", rd.report(dice)["warnings"])
	for wrong_die in ["D7", "3D100", "d6x", ""]:
		var other = _module()
		var statue = other["regions"][0]["locations"][0]["spaces"][2]
		statue["action"] = "TestDieRollAction"
		statue["action_params"] = [wrong_die]
		_check(_contains(rd.report(other)["warnings"], "names no die type"),
			"a die roll naming '" + wrong_die + "' is warned about")
		_check(rd.report(other)["errors"].empty(), "and '" + wrong_die + "' is not refused")

	var nowhere = _module()
	nowhere["regions"][0]["locations"][1]["spaces"][0]["action_params"] = ["Atlantis", "Dock", "Dock_000"]
	_check(_contains(rd.report(nowhere)["warnings"], "ChangeLocation names no region 'Atlantis'"),
		"a journey to a region nothing has is warned about")
	var wrong_location = _module()
	wrong_location["regions"][0]["locations"][1]["spaces"][0]["action_params"] = ["Harbour", "Pier", "Dock_000"]
	_check(_contains(rd.report(wrong_location)["warnings"], "ChangeLocation names no location 'Pier'"),
		"a journey to a location nothing has is warned about")
	var wrong_space = _module()
	wrong_space["regions"][0]["locations"][1]["spaces"][0]["action_params"] = ["Harbour", "Dock", "Dock_999"]
	_check(_contains(rd.report(wrong_space)["warnings"], "ChangeLocation names no space 'Dock_999'"),
		"a journey ending in a space nothing has is warned about")
	var short_params = _module()
	short_params["regions"][0]["locations"][1]["spaces"][0]["action_params"] = ["Harbour"]
	_check(_contains(rd.report(short_params)["warnings"], "ChangeLocation names a place by three parameters"),
		"a journey naming one place of three is warned about")
	_check(rd.report(short_params)["unreachable"].has("Dock_000"),
		"and a journey that names one place of three lands nowhere")
	_check(rd.report(short_params)["errors"].empty(), "and none of the journeys is refused")


# ============================================================
# Reachability
# ============================================================

func _unreachable() -> void:
	_check(_same(rd.report(_module())["unreachable"], ["Boat_orphan"]),
		"the space nothing points at is the one no walk reaches, and the cycle the walk enters terminates")

	var island = _module()
	_island(island)
	_check_same(rd.report(island)["unreachable"], ["Boat_001", "Boat_orphan", "Sea_000", "Dock_000"],
		"two spaces pointing at each other, and everything only they led to, are all unreachable")
	_check(rd.report(island)["errors"].empty(), "and being unreachable is not an error")
	_check(rd.report(island)["warnings"].empty(), "nor is it a warning to be fixed")

	var nowhere_to_start = _module()
	nowhere_to_start["regions"][0]["locations"][0]["spaces"][0].erase("start")
	_check(rd.report(nowhere_to_start)["unreachable"].empty(),
		"a module with nowhere to begin says nothing about reachability rather than naming every space")

	# A journey is a walk too: the space a ChangeLocation lands in is reached.
	var landed = _module()
	_check(not rd.report(landed)["unreachable"].has("Dock_000"),
		"a space only a ChangeLocation lands in is reached")


# ============================================================
# Adding, moving, removing, renaming
# ============================================================

func _spaces() -> void:
	var doc = _module()
	var out = rd.add_region(doc, "Wilds")
	_check(out.ok and rd.regions_of(doc).size() == 3, "a region is added")
	_check(_json({"name": rd.regions_of(doc)[2]["name"], "locations": rd.regions_of(doc)[2]["locations"]})
		== _json({"name": "Wilds", "locations": []}),
		"a new region is a name and an empty locations array")
	_check(rd.report(doc)["errors"].empty(), "a document with a new region still loads")
	_check(_same(rd.add_region(_module(), "  ")["errors"], ["name: missing or empty"]),
		"a region with no name is refused")
	_check(_same(rd.add_region(_module(), "tempest")["errors"],
		["name: 'tempest' is already used by another region"]),
		"a region named the way another is spelled is refused, without case")
	var stringy = _module()
	stringy["regions"] = "none"
	_check(_same(rd.add_region(stringy, "Wilds")["errors"], ["regions: not an array"]),
		"adding to a regions section that is not an array is refused")

	doc = _module()
	out = rd.add_location(doc, 0, "Reef")
	_check(out.ok and rd.locations_of(doc, 0).size() == 3, "a location is added")
	_check(rd.locations_of(doc, 0)[2]["name"] == "Reef" and rd.locations_of(doc, 0)[2]["spaces"].empty(),
		"a new location is a name and an empty spaces array")
	_check(rd.report(doc)["errors"].empty(), "a document with a new location still loads")
	_check(_contains(rd.add_location(_module(), 9, "Reef")["errors"], "no such region"),
		"a location added to a region that is not there is refused")
	_check(_same(rd.add_location(_module(), 0, "")["errors"], ["name: missing or empty"]),
		"a location with no name is refused")
	_check(_same(rd.add_location(_module(), 0, "boat")["errors"],
		["name: 'boat' is already used by another location"]),
		"a location named the way another in its region is spelled is refused")

	# A new space is one the engine can load the moment it exists.
	doc = _module()
	out = rd.add_space(doc, {"region": 0, "location": 1}, "Sea_001")
	_check(out.ok, "a space is added")
	var found = rd.find_space(doc, "Sea_001")
	_check(_json(found["at"]) == _json({"region": 0, "location": 1, "space": 1}),
		"and it lands where it was asked for")
	var space = found["space"]
	_check(space.has("id") and space.has("actions") and space.has("text") and space.has("options"),
		"a new space carries every field the validator asks for")
	_check(space["actions"].size() == 1 and space["actions"][0]["action"] == "ShowText"
		and space["actions"][0]["action_params"].empty()
		and space["text"] == "" and space["options"].empty(),
		"and it is ShowText with nothing to say and no choices")
	_check(not space.has("start"), "a module that has a start does not gain a second one")
	_check(rd.report(doc)["errors"].empty(), "a document with a new space still loads")
	_check(_same(rd.add_space(_module(), {"region": 0, "location": 0}, "Boat_000")["errors"],
		["id: 'Boat_000' is already used by another space"]), "an id another space has is refused")
	_check(_same(rd.add_space(_module(), {"region": 0, "location": 0}, "")["errors"],
		["id: missing or empty"]), "a space with no id is refused")
	_check(_contains(rd.add_space(_module(), {"region": 0, "location": 9}, "New_000")["errors"],
		"no such location"), "a space added to a location that is not there is refused")

	# The first space of a module is its start: a module with none does not load.
	var fresh = items.empty_document()
	rd.add_region(fresh, "Only")
	rd.add_location(fresh, 0, "Here")
	out = rd.add_space(fresh, {"region": 0, "location": 0}, "First_000")
	_check(out.ok, "a space is added to a module that has nothing at all")
	_check(rd.find_space(fresh, "First_000")["space"].get("start", false) == true,
		"and the first space of a module is flagged start")
	var fresh_report = rd.report(fresh)
	_check(fresh_report["errors"].empty(), "a module built from nothing loads")
	_check(fresh_report["unreachable"].empty(), "with nothing stranded")
	_check(fresh_report["warnings"].empty(), "and nothing to warn about")


# ============================================================
# One thing said two ways
# ============================================================

# A space states what happens as the player arrives in `actions`: an ordered list
# of {action, action_params, requires?} which the game runs one after the other
# (Game._run_actions). The suite's own fixture says it the older way - one action
# in `action` and `action_params` beside the space's other fields - because that is
# what every module written before the list existed says, and a module that loads
# unchanged is the whole reason the older spelling is still read. This block is the
# other half: the list is read, judged and written the same way, and a record that
# says both is refused rather than guessed at.
func _spellings() -> void:
	var listed = _listed()
	_check(rd.report(listed)["errors"].empty(), "a module stating the list loads")
	var one = listed["regions"][0]["locations"][0]["spaces"][2]
	_check(not one.has("action") and not one.has("action_params") and one["actions"].size() == 1,
		"and a space in it says its one action in the list")

	# The list's own words, element by element. An element is reported at its own
	# place in the list, which is where the game reports it too.
	var nameless = _listed()
	nameless["regions"][0]["locations"][0]["spaces"][2]["actions"][0]["action"] = ""
	_check_same(rd.report(nameless)["errors"],
		["regions[0].locations[0].spaces[2].actions[0].action: missing or not a non-empty string"],
		"an element with no verb is refused where it sits in the list")
	var loose = _listed()
	loose["regions"][0]["locations"][0]["spaces"][2]["actions"] = "ShowText"
	_check_same(rd.report(loose)["errors"],
		["regions[0].locations[0].spaces[2].actions: not an array"],
		"a list that is not a list is refused")
	var not_objects = _listed()
	not_objects["regions"][0]["locations"][0]["spaces"][2]["actions"] = ["ShowText"]
	_check_same(rd.report(not_objects)["errors"],
		["regions[0].locations[0].spaces[2].actions[0]: not an object"],
		"an element that is not an object is refused")
	var no_params = _listed()
	no_params["regions"][0]["locations"][0]["spaces"][2]["actions"][0]["action_params"] = "D6"
	_check_same(rd.report(no_params)["errors"],
		["regions[0].locations[0].spaces[2].actions[0].action_params: not an array"],
		"an element whose parameters are not a list is refused")

	# Two spellings of one thing, with no rule for which stands, is what `flag` and
	# `flags` are refused for: a record stating both is refused rather than one of
	# them being picked, which would leave the other in the file to be read again.
	var both = _listed()
	both["regions"][0]["locations"][0]["spaces"][2]["action"] = "ShowText"
	_check_same(rd.report(both)["errors"],
		["regions[0].locations[0].spaces[2]: actions is the list spelling of action and action_params"],
		"a space stating both spellings is refused")

	# What the toolset reads and writes is the list: a file saying the older thing
	# comes back in the list spelling (Actions.with_list, ItemDocument.load_path) and
	# is written back as one, so a save never leaves a module stating the old
	# spelling beside the new.
	var writer = File.new()
	writer.open(LISTED, File.WRITE)
	writer.store_string(JSON.print(_module(), "  "))
	writer.close()
	var read = rd.load_path(LISTED)
	_check(read.ok, "a file stating the older single action is read")
	var read_space = read.doc["regions"][0]["locations"][0]["spaces"][0]
	_check(not read_space.has("action") and not read_space.has("action_params")
		and _json(read_space.get("actions")) == _json([{"action": "ShowText", "action_params": []}]),
		"and its space comes back saying the one action as a list")
	var saved = rd.save_path(LISTED, read.doc, read.revision, read.doc)
	_check(saved.ok, "and the module saves as it stands")
	var on_disk = rd.load_path(LISTED).doc["regions"][0]["locations"][0]["spaces"][0]
	_check(not on_disk.has("action") and not on_disk.has("action_params"),
		"with the file it wrote holding nothing of the old spelling")


# The same module with every record stating `actions`, built by the loader's own
# normaliser so the fixture is the spelling the toolset reads rather than a second
# hand-written copy of it that could drift.
func _listed() -> Dictionary:
	return Actions.with_list(_module())


func _places() -> void:
	# Moving a space is a move of the space, not of a card: its id stops changing.
	var doc = _module()
	var out = rd.move_space(doc, "Boat_orphan", {"region": 0, "location": 1})
	_check(out.ok, "a space is moved to another location")
	_check(rd.spaces_of(doc, 0, 0).size() == 2 and rd.spaces_of(doc, 0, 1).size() == 2,
		"it leaves the one and joins the other")
	_check(str(rd.find_space(doc, "Boat_orphan")["at"]["location"]) == "1", "and is found where it went")
	_check(rd.report(doc)["errors"].empty(), "a moved space keeps the module loadable")
	_check(_same(rd.report(doc)["unreachable"], ["Boat_orphan"]), "moving a space does not reach it")
	_check(rd.move_space(_module(), "Boat_orphan", {"region": 0, "location": 0}).ok,
		"moving a space to where it already is is allowed")
	_check(_contains(rd.move_space(_module(), "Boat_orphan", {"region": 9, "location": 0})["errors"],
		"no such location"), "moving to a location that is not there is refused")
	_check(_contains(rd.move_space(_module(), "Ghost_000", {"region": 0, "location": 0})["errors"],
		"no space 'Ghost_000'"), "moving a space that is not there is refused")

	# A landing comes with the space it lands on: a ChangeLocation names a place at
	# a time, and the game looks for the space inside the location it was given, so
	# two of its three names are wrong the moment the space stands elsewhere.
	doc = _module()
	rd.set_space(doc, "Sea_000", {"actions": [{"action": "ChangeLocation",
		"action_params": ["Tempest", "Boat", "Boat_orphan"]}]})
	_check(rd.move_space(doc, "Boat_orphan", {"region": 0, "location": 1}).ok,
		"a space a ChangeLocation lands on is moved")
	_check(_same(rd.find_space(doc, "Sea_000")["space"]["actions"][0]["action_params"],
		["Tempest", "Sea", "Boat_orphan"]), "and the landing follows it to where it stands now")
	_check(rd.report(doc)["errors"].empty(), "the module still loads")
	_check(not _contains(rd.report(doc)["warnings"], "ChangeLocation names no"),
		"and nothing is left saying a landing names no place")
	# A landing that named the space somewhere else was a journey the module could
	# not make already, and is left as the file wrote it.
	doc = _module()
	rd.set_space(doc, "Sea_000", {"actions": [{"action": "ChangeLocation",
		"action_params": ["Harbour", "Dock", "Boat_orphan"]}]})
	rd.move_space(doc, "Boat_orphan", {"region": 0, "location": 1})
	_check(_same(rd.find_space(doc, "Sea_000")["space"]["actions"][0]["action_params"],
		["Harbour", "Dock", "Boat_orphan"]), "a landing that named another place is left alone")

	# A space nothing points at goes without a word.
	doc = _module()
	out = rd.remove_place(doc, {"region": 0, "location": 0, "space": 2})
	_check(out.ok and rd.find_space(doc, "Boat_orphan").empty(), "a space nothing points at is removed")
	_check(rd.report(doc)["errors"].empty(), "and the module still loads")

	# A space something points at does not.
	doc = _module()
	var refused = rd.remove_place(doc, {"region": 0, "location": 0, "space": 1})
	_check(not refused.ok, "a space a choice names is not removed")
	_check(_contains(refused["errors"], "regions[0].locations[0].spaces[0].options[0].goto: 'Boat_001' is being removed"),
		"the choice left dangling is named")
	_check(not rd.find_space(doc, "Boat_001").empty(), "and the space is still there")

	# The start flag is a reference too.
	doc = _module()
	rd.set_space(doc, "Boat_orphan", {"start": true})
	refused = rd.remove_place(doc, {"region": 0, "location": 0, "space": 2})
	_check(not refused.ok, "the space the module starts in is not removed")
	_check(_contains(refused["errors"], "regions[0].locations[0].spaces[2].start: the module starts in this space"),
		"the flag that stopped it is named")

	# A location goes with its spaces, and what is outside and points in stops it.
	doc = _module()
	var complained = rd.remove_place(doc, {"region": 1, "location": 0})
	_check(not complained.ok, "a location a journey names is not removed")
	_check_same(complained["errors"], [
		"regions[0].locations[1].spaces[0].action_params: names the location 'Dock', which is being removed",
		"regions[0].locations[1].spaces[0].action_params: names the space 'Dock_000', which is being removed",
	], "both names the journey writes are reported, in the order the parameters are in")

	var loose = _module()
	rd.add_location(loose, 1, "Loose")
	out = rd.remove_place(loose, {"region": 1, "location": 1})
	_check(out.ok and rd.locations_of(loose, 1).size() == 1, "a location nothing names is removed")
	_check(rd.report(loose)["errors"].empty(), "and the module still loads")

	# A choice inside a place that is going goes with it; it is what is outside
	# that refuses a removal, and nothing else.
	var together = items.empty_document()
	together["regions"] = [{
		"name": "R",
		"description": "",
		"locations": [
			{"name": "L", "description": "", "spaces": [
				{"id": "S_000", "action": "ShowText", "action_params": [], "text": "", "options": []},
				{"id": "S_001", "action": "ShowText", "action_params": [], "text": "",
					"options": [{"label": "Back", "goto": "S_000"}]},
			]},
			{"name": "M", "description": "", "spaces": [
				{"id": "M_000", "start": true, "action": "ShowText", "action_params": [],
					"text": "", "options": []},
			]},
		],
	}]
	_check(rd.report(together)["errors"].empty(), "a module in which two spaces name each other loads")
	var left = rd.remove_place(together, {"region": 0, "location": 0})
	_check(left.ok, "a location is removed with the choices inside it, not because of them")
	_check(rd.find_space(together, "S_000").empty() and rd.find_space(together, "S_001").empty(),
		"and the spaces that named each other went with it")
	_check(str(rd.spaces_of(together, 0, 0)[0]["id"]) == "M_000",
		"and the location that stayed is the only one left")
	_check(rd.report(together)["errors"].empty(), "and the module still loads")

	# A region goes with its locations and their spaces.
	doc = _module()
	complained = rd.remove_place(doc, {"region": 0})
	_check(not complained.ok, "the region the module starts in is not removed")
	_check(_same(complained["errors"], ["regions[0].locations[0].spaces[0].start: the module starts in this space"]),
		"and the only thing that stopped it is the start")
	var harbour = rd.remove_place(_module(), {"region": 1})
	_check(not harbour.ok, "a region a journey names is not removed")
	_check(harbour["errors"].size() == 3, "each of the three names the journey writes is reported")
	_check(_same(rd.remove_place(_module(), {"region": 9})["errors"], ["no such place in this document"]),
		"removing a place that is not there is refused")

	# Renaming: one place, with what names it following along.
	doc = _module()
	out = rd.rename_place(doc, {"region": 0, "location": 0, "space": 1}, "Boat_One")
	_check(out.ok, "a space is renamed")
	_check(rd.find_space(doc, "Boat_001").empty() and not rd.find_space(doc, "Boat_One").empty(),
		"under its new id")
	_check(str(rd.spaces_of(doc, 0, 0)[0]["options"][0]["goto"]) == "Boat_One",
		"and the choice that named it was rewritten")
	_check(rd.report(doc)["errors"].empty(), "a renamed space keeps the module loadable")
	_check(rd.rename_place(_module(), {"region": 0, "location": 0, "space": 1}, "Boat_001").ok,
		"renaming a space to the id it already has is allowed")
	_check(_same(rd.rename_place(_module(), {"region": 0, "location": 0, "space": 1}, "Boat_000")["errors"],
		["id: 'Boat_000' is already used by another space"]), "renaming a space onto another's id is refused")
	doc = _module()
	refused = rd.rename_place(doc, {"region": 0, "location": 0, "space": 1}, "Boat_000")
	_check(str(rd.spaces_of(doc, 0, 0)[1]["id"]) == "Boat_001", "and the space keeps the id it had")

	# A space is written in two places: as the destination of a choice, and as the
	# third name a journey lands on. Both follow the id.
	doc = _module()
	out = rd.rename_place(doc, {"region": 1, "location": 0, "space": 0}, "Dock_One")
	_check(out.ok, "a space a journey lands on is renamed")
	_check(_json(rd.spaces_of(doc, 0, 1)[0]["action_params"]) == _json(["Harbour", "Dock", "Dock_One"]),
		"and the journey that landed on it was rewritten, at the parameter the space sits at")
	_check(not _contains(rd.report(doc)["warnings"], "names no space"),
		"so the journey still lands on a space that is there")

	# A region and a location are named, and a journey writes those names.
	doc = _module()
	out = rd.rename_place(doc, {"region": 1, "location": 0}, "Pier")
	_check(out.ok and str(rd.locations_of(doc, 1)[0]["name"]) == "Pier", "a location is renamed")
	_check(_json(rd.spaces_of(doc, 0, 1)[0]["action_params"]) == _json(["Harbour", "Pier", "Dock_000"]),
		"and the journey that named it was rewritten, at the parameter the name sits at")
	_check(rd.report(doc)["errors"].empty(), "a renamed location keeps the module loadable")
	_check(not _contains(rd.report(doc)["warnings"], "ChangeLocation names no"),
		"and the journey that named it names a place that is still there")

	doc = _module()
	out = rd.rename_place(doc, {"region": 1}, "Haven")
	_check(out.ok and rd.regions_of(doc)[1]["name"] == "Haven", "a region is renamed")
	_check(_json(rd.spaces_of(doc, 0, 1)[0]["action_params"]) == _json(["Haven", "Dock", "Dock_000"]),
		"and the journey that named it was rewritten")
	_check(rd.report(doc)["errors"].empty(), "a renamed region keeps the module loadable")
	_check(_same(rd.rename_place(_module(), {"region": 1}, "tempest")["errors"],
		["name: 'tempest' is already used by another region"]),
		"renaming a region onto another's name is refused, without case")
	_check(_same(rd.rename_place(_module(), {"region": 0, "location": 1}, "boat")["errors"],
		["name: 'boat' is already used by another location"]),
		"renaming a location onto another's in the same region is refused")
	_check(rd.rename_place(_module(), {"region": 0, "location": 1}, "Sea").ok,
		"while a location's own name is not a duplicate of itself")

	# A region's and a location's description is written with the name: the two
	# are the record's own fields. A space's prose is its `text`, so a
	# description passed for one is a caller's mistake, and so is a non-string.
	doc = _module()
	out = rd.rename_place(doc, {"region": 0}, "Realm", "A sea and its islands.")
	_check(out.ok and rd.regions_of(doc)[0]["description"] == "A sea and its islands.",
		"a region's description is written with its name")
	_check(rd.rename_place(doc, {"region": 0}, "Realm").ok and
		rd.regions_of(doc)[0]["description"] == "A sea and its islands.",
		"and a rename with no description leaves the prose as it was")
	doc = _module()
	_check(rd.rename_place(doc, {"region": 0, "location": 0}, "Island", "A quiet island.").ok and
		rd.locations_of(doc, 0)[0]["description"] == "A quiet island.",
		"a location's description is written the same way")
	_check(_same(rd.rename_place(_module(), {"region": 0, "location": 0, "space": 0},
		"Boat_000", "Not a space's field")["errors"], ["description: not a space field"]),
		"a space has no description to write")
	_check(_same(rd.rename_place(_module(), {"region": 0}, "Realm", 7)["errors"],
		["description: not a string"]), "a description that is not a string is refused")

	# A rename rewrites what names the place, not every name in the document.
	doc = _module()
	rd.rename_place(doc, {"region": 0, "location": 0, "space": 0}, "Boat_Nought")
	_check(str(rd.spaces_of(doc, 0, 0)[1]["options"][0]["goto"]) == "Boat_Nought",
		"the choice that named the renamed space was rewritten")
	_check(str(rd.spaces_of(doc, 0, 0)[1]["options"][1]["goto"]) == "Sea_000",
		"and a choice naming another space was left alone")
	# The choice that crosses to another location is the way between locations,
	# so renaming the space it names rewrites it like any other.
	doc = _module()
	rd.rename_place(doc, {"region": 0, "location": 1, "space": 0}, "Sea_One")
	_check(str(rd.spaces_of(doc, 0, 0)[1]["options"][1]["goto"]) == "Sea_One",
		"a choice in another location that names the renamed space is rewritten")
	_check(str(rd.spaces_of(doc, 0, 0)[1]["options"][0]["goto"]) == "Boat_000",
		"and the choice beside it still names what it did")
	_check(rd.report(doc)["errors"].empty(),
		"so the module still loads after a rename across locations")
	_check(_same(rd.rename_place(_module(), {"region": 0, "location": 0, "space": 0}, "")["errors"],
		["name: missing or empty"]), "renaming a place to nothing is refused")
	_check(_same(rd.rename_place(_module(), {"region": 9}, "Haven")["errors"],
		["no such place in this document"]), "renaming a place that is not there is refused")

	# set_space: one field at a time, and a mistake is refused where it is made.
	doc = _module()
	_check(rd.set_space(doc, "Boat_000", {"text": "It begins."}).ok, "a space's text is set")
	_check(rd.find_space(doc, "Boat_000")["space"]["text"] == "It begins.", "and the space says it")
	_check(rd.set_space(doc, "Boat_orphan", {"actions": [{"action": "ChangeLocation"}]}).ok,
		"a space's action is set")
	_check(rd.find_space(doc, "Boat_orphan")["space"]["actions"][0]["action"] == "ChangeLocation",
		"and the space carries it")
	var params = ["Harbour", "Dock", "Dock_000"]
	_check(rd.set_space(doc, "Boat_orphan",
		{"actions": [{"action": "ChangeLocation", "action_params": params}]}).ok,
		"a space's parameters are set")
	params.append("a change the caller made afterwards")
	_check(rd.find_space(doc, "Boat_orphan")["space"]["actions"][0]["action_params"].size() == 3,
		"and they are a copy rather than the caller's array")
	_check(_same(rd.set_space(_module(), "Boat_000", {"nonsense": 1})["errors"], ["nonsense: not a space field"]),
		"a field that is not a space field is refused")
	_check(_same(rd.set_space(_module(), "Boat_000", {"actions": [{"action": ""}]})["errors"],
		["actions[0].action: missing or not a non-empty string"]), "an empty action is refused")
	_check(_same(rd.set_space(_module(), "Boat_000", {"text": 4})["errors"], ["text: not a string"]),
		"text that is not text is refused")
	_check(_same(rd.set_space(_module(), "Boat_000", {"actions": "D6"})["errors"],
		["actions: not an array"]), "actions that are not a list are refused")
	_check(_same(rd.set_space(_module(), "Boat_000",
		{"actions": [{"action": "ShowText", "action_params": "D6"}]})["errors"],
		["actions[0].action_params: not an array"]), "parameters that are not a list are refused")
	_check(_same(rd.set_space(_module(), "Boat_000",
		{"actions": [{"action": "ShowText", "action_params": ["ok", 2]}]})["errors"],
		["actions[0].action_params[1]: not a string"]), "a parameter that is not text is refused")
	_check(_same(rd.set_space(_module(), "Boat_000", {"start": "True"})["errors"],
		["start: not a bool"]), "a start flag that is not a bool is refused")
	_check(_contains(rd.set_space(_module(), "Ghost_000", {"text": "x"})["errors"], "no space 'Ghost_000'"),
		"setting a field on a space that is not there is refused")
	_check(rd.set_space(_module(), "Boat_001", {"text": "The boat rocks."}).ok,
		"setting a field to what it already is is allowed")

	# One flagged space, and unflagging leaves no key behind rather than a false.
	doc = _module()
	rd.set_space(doc, "Boat_orphan", {"start": true})
	_check(not rd.find_space(doc, "Boat_000")["space"].has("start"),
		"flagging a space unflags the one that was flagged")
	_check(rd.report(doc)["errors"].empty(), "with exactly one start, the module still loads")
	_check(not _contains(rd.report(doc)["warnings"], "flagged start"), "and nothing to warn about")
	rd.set_space(doc, "Boat_orphan", {"start": false})
	_check(not rd.find_space(doc, "Boat_orphan")["space"].has("start"),
		"unflagging erases the key")
	_check(_contains(rd.report(doc)["errors"], "no space is marked start"),
		"and a module with nothing flagged does not load")

	# set_options: the whole list, which is what the card's rows are.
	doc = _module()
	var rows = [
		{"label": "Forward", "goto": "Boat_000"},
		{"label": "Back", "goto": "Boat_001"},
	]
	_check(rd.set_options(doc, "Boat_orphan", rows).ok, "a space is given choices")
	_check(_json(rd.find_space(doc, "Boat_orphan")["space"]["options"]) == _json(rows),
		"and it offers them in the order they were given")
	rows.append({"label": "A change the caller made afterwards", "goto": "Boat_000"})
	_check(rd.find_space(doc, "Boat_orphan")["space"]["options"].size() == 2,
		"which are a copy rather than the caller's array")
	_check(rd.set_options(doc, "Boat_orphan", []).ok, "a space's choices are cleared")
	_check(rd.find_space(doc, "Boat_orphan")["space"]["options"].empty(), "and it offers none")
	_check(_contains(rd.set_options(_module(), "Boat_000", ["Back"])["errors"], "options[0]: not an object"),
		"a choice that is not an object is refused")
	_check(_contains(rd.set_options(_module(), "Boat_000", [{"label": "a", "goto": "Boat_001", "tag": "x"}])["errors"],
		"options[0].tag: not an option field"), "a choice field the schema does not have is refused")
	_check(_contains(rd.set_options(_module(), "Boat_000", [{"label": "", "goto": "Boat_001"}])["errors"],
		"options[0].label: missing or empty"), "a choice with no label is refused")
	_check(_contains(rd.set_options(_module(), "Boat_000", [{"label": "a", "goto": ""}])["errors"],
		"options[0].goto: missing or not a non-empty string"), "a choice that goes nowhere is refused")

	# A choice may lead into a conversation, naming the entry it opens on or letting
	# the talk open on its first; the row is written one way, never with a goto too.
	# Whether the document holds the conversation is report()'s to say, as a space a
	# goto names is.
	var talk_row = {"label": "Speak", "conversation": "boat_talk"}
	_check(rd.set_options(_module(), "Boat_orphan", [talk_row]).ok,
		"a choice may lead into a conversation")
	_check(rd.set_options(_module(), "Boat_orphan",
		[{"label": "Ask", "conversation": "boat_talk", "entry": "e00"}]).ok,
		"and name the entry it opens on")
	_check(_contains(rd.set_options(_module(), "Boat_000",
		[{"label": "Speak", "conversation": "boat_talk", "goto": "Boat_001"}])["errors"],
		"options[0]: states both goto and conversation"), "a choice leads one way or the other")
	var spoken = _module()
	rd.set_options(spoken, "Boat_orphan", [talk_row])
	_check(_json(rd.find_space(spoken, "Boat_orphan")["space"]["options"][0])
		== _json(talk_row), "with the row written as it was given")

	# A choice may ask before it is offered, and the condition is kept like the rest
	# of the row: the form hands the whole list over, so what is written is the whole
	# of what the space will offer.
	doc = _module()
	var asked_row = {"label": "Look around", "goto": "Boat_001",
		"requires": {"occupant": "guard_1", "flag": "took_the_seal", "is": 1}}
	_check(rd.set_options(doc, "Boat_orphan", [asked_row]).ok, "a choice may ask before it is offered")
	_check(_json(rd.find_space(doc, "Boat_orphan")["space"]["options"][0]["requires"])
		== _json({"occupant": "guard_1", "flag": "took_the_seal", "is": 1}),
		"with the condition it asks kept as it was given")
	_check(_contains(rd.set_options(_module(), "Boat_000",
		[{"label": "a", "goto": "Boat_001", "requires": "took_the_seal"}])["errors"],
		"options[0].requires: not an object"),
		"a condition that is not an object is refused in the game's words")
	_check(_contains(rd.set_options(_module(), "Boat_000",
		[{"label": "a", "goto": "Boat_001", "requires": {"flag": "took_the_seal"}}])["errors"],
		"options[0].requires: flag and is are asked together or not at all"),
		"and so is a flag with no number to compare it to")

	# set_placed: what a space holds - who is standing there and what is placed
	# there, each held by the space rather than by the definitions they name.
	doc = _module()
	var occupants = [{"id": "Guard_01", "creature": "guardbody", "name": "Guard",
		"conversation": "guardtalk", "provisions": [{"id": "sword", "quantity": 1}]}]
	var provisions = [
		{"id": "quiver", "contents": [{"id": "arrow", "quantity": 10}]},
		{"id": "chest", "quantity": 2, "contents": [{"id": "coin"}]},
	]
	_check(rd.set_placed(doc, "Boat_orphan", {"occupants": occupants, "provisions": provisions}).ok,
		"a space is given the people standing in it and the things placed in it")
	var held = rd.find_space(doc, "Boat_orphan")["space"]
	_check(_json(held["occupants"]) == _json(occupants), "with the people as they were given")
	_check(_json(held["provisions"]) == _json(provisions), "and the things, nested contents and all")
	occupants[0]["name"] = "Changed after the call"
	_check(str(held["occupants"][0]["name"]) == "Guard", "which are copies rather than the caller's lists")
	_check(rd.set_placed(doc, "Boat_orphan", {"occupants": [], "provisions": []}).ok,
		"empty lists are written as nothing")
	_check(not held.has("occupants") and not held.has("provisions"),
		"which erases the keys rather than leaving a space saying it holds nothing")
	_check(rd.set_placed(doc, "Boat_orphan", {"provisions": [{"id": "lamp"}]}).ok
		and not held.has("occupants"), "a list not given leaves the other key as the file wrote it")
	# The shapes the game refuses are refused here in its own words.
	_check(_contains(rd.set_placed(_module(), "Boat_000", {"provisions": "lamp"})["errors"],
		"provisions: not an array"), "a provision list that is not a list is refused")
	_check(_contains(rd.set_placed(_module(), "Boat_000", {"provisions": [{"id": ""}]})["errors"],
		"provisions[0].id: missing or not a non-empty string"), "a thing with no definition is refused")
	_check(_contains(rd.set_placed(_module(), "Boat_000",
		{"provisions": [{"id": "a", "quantity": "ten"}]})["errors"],
		"provisions[0].quantity: not a number"), "a quantity that is not a number is refused")
	_check(_contains(rd.set_placed(_module(), "Boat_000",
		{"provisions": [{"id": "a", "contents": {}}]})["errors"],
		"provisions[0].contents: not an array"), "contents that are not a list are refused")
	_check(_contains(rd.set_placed(_module(), "Boat_000", {"occupants": [{"id": "G"}]})["errors"],
		"occupants[0].creature: missing or not a non-empty string"), "a person with no creature is refused")
	_check(_contains(rd.set_placed(_module(), "Boat_000",
		{"occupants": [{"id": "G", "creature": "g", "name": 4}]})["errors"],
		"occupants[0].name: not a string"), "a person's name that is not a string is refused")
	_check(_contains(rd.set_placed(_module(), "Ghost_000", {"provisions": []})["errors"],
		"no space 'Ghost_000'"), "and a space the document does not hold is refused")
	# A definition the module does not hold is the items side's to report, so the
	# space holds it and the regions themselves still load.
	doc = _module()
	_check(rd.set_placed(doc, "Boat_000", {"provisions": [{"id": "no_such_thing"}]}).ok,
		"a placement naming a definition the module does not hold is written")
	_check(rd.report(doc)["errors"].empty(), "with the regions themselves still loadable")

	# A choice may be written before the space it leads to exists, and the save is
	# what refuses it - which is how an author works a space ahead of itself.
	doc = _module()
	rd.set_options(doc, "Boat_orphan", [{"label": "Onward", "goto": "Boat_002"}])
	_check(not rd.report(doc)["errors"].empty(), "a choice naming a space that does not exist yet is not valid")
	_check(_contains(rd.report(doc)["errors"], "unknown space 'Boat_002'"), "and saying so is what the report is for")
	_check(rd.add_space(doc, {"region": 0, "location": 0}, "Boat_002").ok, "the space it names is then made")
	_check(rd.report(doc)["errors"].empty(), "and the module loads")


# ============================================================
# The file: one writer of the section, and a merge when another writes another
# ============================================================

func _files() -> void:
	var absent = rd.load_path(ABSENT)
	_check(absent.ok and not absent.exists, "a module file that is not there yet is not an error")
	_check(rd.regions_of(absent.doc).empty(), "and reads as a module with no regions")
	_check(_same(rd.report(absent.doc)["errors"], ["regions: no regions"]),
		"which is what an editor would then say about it")

	var writer = File.new()
	writer.open(GARBAGE, File.WRITE)
	writer.store_string("this is not a module document at all")
	writer.close()
	var garbage = rd.load_path(GARBAGE)
	_check(not garbage.ok, "a file that does not parse is an error")
	_check(_contains(garbage.errors, "parse error"), "and the parse error is reported")

	# A document the items side refuses is reported as the items side reports it:
	# nothing is added to a file that could not be read.
	writer = File.new()
	writer.open(GARBAGE, File.WRITE)
	var broken_items = _module()
	broken_items["items"]["item_definitions"] = [{"id": ""}]
	writer.store_string(JSON.print(broken_items, "  "))
	writer.close()
	var items_broken = rd.load_path(GARBAGE)
	_check(not items_broken.ok, "a file the items side refuses is an error")
	_check(not _contains(items_broken.errors, "regions["), "and no region message is piled onto it")

	var doc = _module()
	var first = rd.save_path(PATH, items.empty_document(), "", doc)
	_check(first.ok, "a module is saved")
	if not first.ok:
		print("   errors: ", first.errors)
	_check(first.problems.empty(), "with no other section answering for it")

	var loaded = rd.load_path(PATH)
	_check(loaded.ok, "and loads through the regions side")
	_check(loaded.exists, "as a file that is there")
	_check(_json(loaded.doc) == _json(doc), "what loads is what was saved")
	if _json(loaded.doc) != _json(doc):
		print("   saved:  ", _json(doc))
		print("   loaded: ", _json(loaded.doc))
	_check(loaded.revision != "", "with a revision to hand back on the next save")

	# A document that would not load is not written, and the file it would have
	# been written to is not even created.
	var invalid = _module()
	invalid["regions"][0]["name"] = ""
	var refused = rd.save_path(BROKEN, items.empty_document(), "", invalid)
	_check(not refused.ok, "a document whose regions are broken is not saved")
	_check(_contains(refused.errors, "regions[0].name: missing or not a non-empty string"),
		"and the refusal is the validator's own message")
	_check(not File.new().file_exists(BROKEN), "and no file was created for it")

	# Two writers from one revision, each changing the section it owns: the items
	# side adds an item while the regions side moves a space, and neither clobbers
	# the other. This is what the save declaring ["regions"] is for.
	var base = loaded.doc.duplicate(true)
	var revision = loaded.revision
	var items_writer = base.duplicate(true)
	items.definitions_of(items_writer).append({"id": "lantern", "system": "OPEND6",
		"name": {"default": "Lantern"}})
	var save_a = items.save_path(PATH, base, revision, items_writer, ["items"])
	_check(save_a.ok, "the items side saves from the same revision")
	if not save_a.ok:
		print("   errors: ", save_a.errors)

	var regions_writer = base.duplicate(true)
	rd.move_space(regions_writer, "Boat_orphan", {"region": 0, "location": 1})
	var save_b = rd.save_path(PATH, base, revision, regions_writer)
	_check(save_b.ok, "the regions side saves from the stale revision")
	_check(save_b.merged, "and reports that it merged")
	if not save_b.ok:
		print("   errors: ", save_b.errors)

	var merged = rd.load_path(PATH)
	_check(merged.ok, "the merged module loads")
	_check(items.definitions_of(merged.doc).size() == 1, "the item the other writer added survived")
	_check(rd.spaces_of(merged.doc, 0, 1).size() == 2, "the move this one made landed")

	# Both changing the regions section is a conflict, never a silent overwrite.
	var revision_now = merged.revision
	var settled = merged.doc.duplicate(true)
	rd.set_space(settled, "Boat_000", {"text": "It begins."})
	var save_c = rd.save_path(PATH, merged.doc, revision_now, settled)
	_check(save_c.ok, "the first writer of the section saves")
	var stale = merged.doc.duplicate(true)
	rd.set_space(stale, "Boat_000", {"text": "Something else."})
	var save_d = rd.save_path(PATH, merged.doc, revision_now, stale)
	_check(not save_d.ok, "a second write of the section from the stale revision is refused")
	_check(_contains(save_d.errors, "conflict: section changed by another writer: regions"),
		"and the conflict names the section")
	_check(str(rd.load_path(PATH).doc["regions"][0]["locations"][0]["spaces"][0]["text"]) == "It begins.",
		"and the file keeps what the first writer wrote")

	# A document in the old shape is still a module document: the regions side
	# writes it as one, the way the items side does.
	writer = File.new()
	writer.open(REWRITTEN, File.WRITE)
	writer.store_string(JSON.print({
		"version": "item-schema-draft-1",
		"module": "regions_test",
		"system": "OPEND6",
		"_notes": [],
		"item_definitions": [],
		"provisions": [],
		"regions": _regions(),
	}, "  "))
	writer.close()
	var legacy = rd.load_path(REWRITTEN)
	_check(legacy.ok, "a module written before its items moved into a subsection still loads")
	_check(rd.regions_of(legacy.doc).size() == 2, "and its regions come with it")
	var rewritten = rd.save_path(REWRITTEN, legacy.doc, legacy.revision, legacy.doc)
	_check(rewritten.ok, "and it can be saved as it stands")
	var reread = rd.load_path(REWRITTEN)
	_check(reread.doc.has("items") and not reread.doc.has("item_definitions"),
		"and the file it writes is a module document")

	# Reading and judging are two questions, and a screen needs them apart: a
	# document whose regions break a rule is still put in front of the reader with
	# its problems marked, while load_path is where a caller asks whether the
	# document is sound and save_path is where an unsound one stops.
	var unsound = _module()
	unsound["regions"][0]["name"] = ""
	var unsound_writer = File.new()
	unsound_writer.open(UNSOUND, File.WRITE)
	unsound_writer.store_string(JSON.print(unsound, "  "))
	unsound_writer.close()
	var read_anyway = rd.read_path(UNSOUND)
	_check(read_anyway.ok, "a document whose regions break a rule is still read")
	_check(rd.regions_of(read_anyway.doc).size() == 2, "with its regions in hand for a screen to draw")
	_check(not rd.load_path(UNSOUND).ok, "while the strict read refuses the same file")
	_check(_contains(rd.report(read_anyway.doc)["errors"], "regions[0].name"),
		"and report is where the rule it broke is read")


# ============================================================
# What the save's gate is
# ============================================================

# Two questions, two answers: what this section's rules refuse, and what the rest
# of the document has to say. Only the first stops a write, because the items
# section and the header belong to the items side. Module 004 is why: its items
# carried eight container slot counts the items schema wanted and the file did
# not, and a gate on those would have left the regions of the module the
# conversion produced unwritable from the editor that owns them. That gap is
# given a default now, so this fixture uses a count that is there and is not a
# number - still the items side's to refuse, still not the regions side's.
func _save_gate() -> void:
	# A document whose regions are sound and whose items are not, written small
	# enough to read.
	var doc = _module()
	items.definitions_of(doc).append({"id": "harbour_chest", "name": {"default": "Chest"},
		"aspects": {"container": {"slots": "four"}}})
	var items_says = items.validate(doc, true)
	_check(_contains(items_says, "items.item_definitions[0].aspects.container.slots: not an int"),
		"the items side has something to say about a document whose regions are sound")

	var saved = rd.save_path(GATE, items.empty_document(), "", doc)
	_check(saved.ok, "the regions side saves it, since the items are not this section's to refuse")
	_check(saved.errors.empty(), "with nothing refused")
	_check_same(saved.problems, items_says, "and what the items side makes of it comes back as a problem")
	var written = rd.read_path(GATE)
	_check(written.ok, "and the file it wrote reads back")
	_check(_json(written.doc) == _json(doc), "holding the document the save was handed")

	# The other way round: broken regions are refused by the section's own rule, and
	# the rest of the document is not asked about at all - nothing is written, so
	# there is no file for a problem elsewhere in it to be about.
	var unsound = _module()
	unsound["regions"][0]["name"] = ""
	var refused = rd.save_path(GATE_BROKEN, items.empty_document(), "", unsound)
	_check(not refused.ok, "a document whose regions are broken is refused")
	_check(_contains(refused.errors, "regions[0].name: missing or not a non-empty string"),
		"by the section's own rule")
	_check(refused.problems.empty(), "with the rest of the document not asked about")
	_check(not File.new().file_exists(GATE_BROKEN), "and nothing written")


# ============================================================
# The broken fixtures
# ============================================================

func _break_no_regions(doc: Dictionary) -> void:
	doc.erase("regions")


func _break_regions_empty(doc: Dictionary) -> void:
	doc["regions"] = []


func _break_region_object(doc: Dictionary) -> void:
	doc["regions"][1] = "Harbour"


func _break_region_name(doc: Dictionary) -> void:
	doc["regions"][1]["name"] = ""


func _break_region_description(doc: Dictionary) -> void:
	doc["regions"][1]["description"] = 5


func _break_locations(doc: Dictionary) -> void:
	doc["regions"][1].erase("locations")


func _break_location_object(doc: Dictionary) -> void:
	doc["regions"][1]["locations"][0] = 5


func _break_location_name(doc: Dictionary) -> void:
	doc["regions"][1]["locations"][0]["name"] = ""


func _break_spaces(doc: Dictionary) -> void:
	doc["regions"][1]["locations"][0].erase("spaces")


func _break_space_object(doc: Dictionary) -> void:
	doc["regions"][0]["locations"][0]["spaces"][2] = 5


func _break_space_id(doc: Dictionary) -> void:
	doc["regions"][0]["locations"][0]["spaces"][2]["id"] = ""


func _break_duplicate_id(doc: Dictionary) -> void:
	doc["regions"][0]["locations"][0]["spaces"][2]["id"] = "Boat_000"


func _break_duplicate_person(doc: Dictionary) -> void:
	var boat = doc["regions"][0]["locations"][0]["spaces"]
	boat[0]["occupants"] = [{"id": "guard_1", "creature": "guardbody"}]
	boat[1]["occupants"] = [{"id": "guard_1", "creature": "guardbody"}]


func _break_person_shape(doc: Dictionary) -> void:
	doc["regions"][0]["locations"][0]["spaces"][0]["occupants"] = [{"id": "guard_1"}]


func _break_action(doc: Dictionary) -> void:
	doc["regions"][0]["locations"][0]["spaces"][2]["action"] = ""


func _break_params(doc: Dictionary) -> void:
	doc["regions"][0]["locations"][0]["spaces"][2]["action_params"] = "none"


func _break_param_type(doc: Dictionary) -> void:
	doc["regions"][0]["locations"][0]["spaces"][2]["action_params"] = ["a", 2]


func _break_text(doc: Dictionary) -> void:
	doc["regions"][0]["locations"][0]["spaces"][2].erase("text")


func _break_options(doc: Dictionary) -> void:
	doc["regions"][0]["locations"][0]["spaces"][2].erase("options")


func _break_option_object(doc: Dictionary) -> void:
	doc["regions"][0]["locations"][0]["spaces"][2]["options"] = ["Back"]


func _break_option_label(doc: Dictionary) -> void:
	doc["regions"][0]["locations"][0]["spaces"][2]["options"] = [{"label": "", "goto": "Boat_000"}]


func _break_option_goto(doc: Dictionary) -> void:
	doc["regions"][0]["locations"][0]["spaces"][2]["options"] = [{"label": "Onward", "goto": ""}]


func _break_start_type(doc: Dictionary) -> void:
	doc["regions"][0]["locations"][0]["spaces"][2]["start"] = "True"


func _break_provisions(doc: Dictionary) -> void:
	doc["regions"][0]["locations"][0]["spaces"][2]["provisions"] = "a lantern"


func _break_goto(doc: Dictionary) -> void:
	doc["regions"][0]["locations"][0]["spaces"][0]["options"][0]["goto"] = "Nowhere"


# A conversation the fixture's spaces may offer: one entry, and a reply that ends
# the talk. Only the id and the entry ids matter to the regions rules.
func _add_boat_talk(doc: Dictionary) -> void:
	doc["conversations"] = {"conversation_definitions": [
		{"id": "boat_talk", "entries": [
			{"id": "e00", "text": "The boat speaks.",
				"options": [{"label": "Goodbye."}]}]}]}


# A choice leading into a conversation, in the shapes the rules refuse.
func _break_option_both(doc: Dictionary) -> void:
	doc["regions"][0]["locations"][0]["spaces"][2]["options"] = [
		{"label": "Speak", "goto": "Boat_000", "conversation": "boat_talk"}]


func _break_option_conversation_empty(doc: Dictionary) -> void:
	doc["regions"][0]["locations"][0]["spaces"][2]["options"] = [
		{"label": "Speak", "conversation": ""}]


func _break_option_conversation_unknown(doc: Dictionary) -> void:
	doc["regions"][0]["locations"][0]["spaces"][2]["options"] = [
		{"label": "Speak", "conversation": "no_talk"}]


func _break_option_conversation_silent(doc: Dictionary) -> void:
	doc["conversations"] = {"conversation_definitions": [{"id": "boat_talk", "entries": []}]}
	doc["regions"][0]["locations"][0]["spaces"][2]["options"] = [
		{"label": "Speak", "conversation": "boat_talk"}]


func _break_option_entry_alone(doc: Dictionary) -> void:
	doc["regions"][0]["locations"][0]["spaces"][2]["options"] = [
		{"label": "Speak", "goto": "Boat_000", "entry": "e00"}]


func _break_option_entry_empty(doc: Dictionary) -> void:
	_add_boat_talk(doc)
	doc["regions"][0]["locations"][0]["spaces"][2]["options"] = [
		{"label": "Speak", "conversation": "boat_talk", "entry": ""}]


func _break_option_entry_unknown(doc: Dictionary) -> void:
	_add_boat_talk(doc)
	doc["regions"][0]["locations"][0]["spaces"][2]["options"] = [
		{"label": "Speak", "conversation": "boat_talk", "entry": "e99"}]


func _break_offered_twice(doc: Dictionary) -> void:
	_add_boat_talk(doc)
	doc["regions"][0]["locations"][0]["spaces"][2]["options"] = [
		{"label": "Speak", "conversation": "boat_talk"}]
	doc["regions"][1]["locations"][0]["spaces"][0]["options"] = [
		{"label": "Speak", "conversation": "boat_talk"}]


func _break_no_start(doc: Dictionary) -> void:
	doc["regions"][0]["locations"][0]["spaces"][0].erase("start")


func _break_ability_check(doc: Dictionary) -> void:
	var space = doc["regions"][0]["locations"][0]["spaces"][2]
	space["action"] = "TestAbilityCheck"
	space["action_params"] = ["Strength"]


func _break_conditional_params(doc: Dictionary) -> void:
	var space = doc["regions"][0]["locations"][0]["spaces"][2]
	space["action"] = "AbilityCheck_Conditional"
	space["action_params"] = ["Strength"]
	space["options"] = [
		{"label": "Pass", "goto": "Boat_000"},
		{"label": "Fail", "goto": "Boat_001"},
	]


func _break_conditional_options(doc: Dictionary) -> void:
	var space = doc["regions"][0]["locations"][0]["spaces"][2]
	space["action"] = "AbilityCheck_Conditional"
	space["action_params"] = ["Strength", "Charisma"]
	space["options"] = [{"label": "Pass", "goto": "Boat_000"}]


# A choice's condition, asked in the shapes the game refuses.
func _break_requires_object(doc: Dictionary) -> void:
	doc["regions"][0]["locations"][0]["spaces"][2]["options"] = [
		{"label": "Onward", "goto": "Boat_000", "requires": "took_the_seal"}]


func _break_requires_occupant(doc: Dictionary) -> void:
	doc["regions"][0]["locations"][0]["spaces"][2]["options"] = [
		{"label": "Onward", "goto": "Boat_000", "requires": {"occupant": ""}}]


func _break_requires_flag_alone(doc: Dictionary) -> void:
	doc["regions"][0]["locations"][0]["spaces"][2]["options"] = [
		{"label": "Onward", "goto": "Boat_000", "requires": {"flag": "took_the_seal"}}]


# The several-test spelling of that pair: one question is `flag` with `is`, and
#	the three ways a list of them is not one - asked beside the pair, empty, and
#	a list whose own test says nothing about a flag.
func _break_requires_both_ways(doc: Dictionary) -> void:
	doc["regions"][0]["locations"][0]["spaces"][2]["options"] = [
		{"label": "Onward", "goto": "Boat_000",
			"requires": {"flag": "took_the_seal", "is": 1,
				"flags": [{"flag": "took_the_seal", "is": 1}]}}]


func _break_requires_no_tests(doc: Dictionary) -> void:
	doc["regions"][0]["locations"][0]["spaces"][2]["options"] = [
		{"label": "Onward", "goto": "Boat_000", "requires": {"flags": []}}]


func _break_requires_bad_test(doc: Dictionary) -> void:
	doc["regions"][0]["locations"][0]["spaces"][2]["options"] = [
		{"label": "Onward", "goto": "Boat_000",
			"requires": {"flags": [{"flag": "took_the_seal", "is": 1},
				{"flag": "", "is": 0}]}}]


# The four actions the play-through's own state is changed by, without the one
# thing each needs to be runnable.
func _break_set_flag_params(doc: Dictionary) -> void:
	var space = doc["regions"][0]["locations"][0]["spaces"][2]
	space["action"] = "SetFlag"
	space["action_params"] = ["took_the_seal"]


func _break_move_person_params(doc: Dictionary) -> void:
	var space = doc["regions"][0]["locations"][0]["spaces"][2]
	space["action"] = "MovePerson"
	space["action_params"] = ["Guard_01", "Sea"]


func _break_kill_person_params(doc: Dictionary) -> void:
	var space = doc["regions"][0]["locations"][0]["spaces"][2]
	space["action"] = "KillPerson"
	space["action_params"] = []


func _break_damage_player_wound(doc: Dictionary) -> void:
	var space = doc["regions"][0]["locations"][0]["spaces"][2]
	space["action"] = "DamagePlayer"
	space["action_params"] = ["-1"]


# Two spaces pointing at each other with nothing pointing at them, and the start
# space leading only to itself: the walk enters one cycle and never the other.
func _island(doc: Dictionary) -> void:
	var spaces = doc["regions"][0]["locations"][0]["spaces"]
	spaces[0]["options"] = [{"label": "Again", "goto": "Boat_000"}]
	spaces[1]["options"] = [{"label": "Out", "goto": "Boat_orphan"}]
	spaces[2]["options"] = [{"label": "Back", "goto": "Boat_001"}]


# ============================================================
# Harness
# ============================================================

func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  " + label)
	else:
		failures += 1
		print("FAIL  " + label)


# The same check, saying what it saw when it saw the wrong thing.
func _check_same(lines: Array, expected: Array, label: String) -> void:
	_check(_same(lines, expected), label)
	if not _same(lines, expected):
		print("   expected: ", expected)
		print("   reported: ", lines)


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


# Godot 3.5 compares two dictionaries by identity, so comparing what two documents
# hold means comparing what they would be written as.
func _json(value) -> String:
	return JSON.print(value)
