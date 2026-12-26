#MODULE DOCUMENT TEST:
#	Headless test for the game-side reader of the module document: the Locale
#	graph the game builds, the fields change_node reads, the start selection,
#	the provisions carried on a space, the numbers a person fights with, the two
#	actions a play-through's own state is changed by, and the messages a
#	malformed document gets instead of a crash.
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    -s res://test_scripts/module_document_test.gd
#	Exits non-zero on failure.

extends MainLoop

const ModuleDocument = preload("res://gamePlay/ModuleDocument.gd")

const DOC_PATH = "res://modules/Module_Demo_003_Loc.json"
const DIR = "user://module_document_test"

var failures = 0
var base = {}


func _initialize() -> void:
	_run()


func _iteration(_delta: float) -> bool:
	return true


func _run() -> void:
	print("--- module document test ---")
	var dir = Directory.new()
	dir.make_dir_recursive(DIR)
	base = JSON.parse(_read_text(DOC_PATH)).result

	# The document the game ships loads, with the items section it reads what a
	# thing is from.
	var read = ModuleDocument.load_path(DOC_PATH)
	_check(read.ok and read.errors.empty(), "the tracked module document loads")
	_check(read.doc.has("items"), "with the items section the game reads things by")

	var regions = ModuleDocument.build_regions(read.doc)
	_check(regions.size() == 2 and regions[0].locale_name == "Realm of Tempestia" and
		regions[1].locale_name == "Faerun", "two regions, by name and in document order")
	_check(regions[0].locale_type == "REGION", "a region says what it is")
	_check(_count_spaces(regions) == 18, "eighteen spaces across the module")

	var locations = _locations(regions)
	_check(locations.size() == 5, "five locations")
	_check(locations[0].locale_name == "Island of Sorrows" and
		locations[1].locale_name == "Tempestuous Seas",
		"a location is named by its name")
	_check(locations[0].locale_type == "Space",
		"a location keeps the Locale's default type, as the XML loader leaves it")

	# Start: one space flags it, its location is flagged for the game, and the
	# starting location's spaces are what opens the module.
	var flagged = _flagged_spaces(regions)
	_check(flagged.size() == 1 and flagged[0].locale_name == "Boat_000",
		"Boat_000 is the only space flagged start")
	_check(_location_for(regions, "Boat_000").is_starting_locale,
		"and the location that holds it is flagged for the game")
	var starts = ModuleDocument.starting_spaces(regions)
	_check(starts.size() == 14 and starts.size() > 0 and starts[0].locale_name == "Boat_000",
		"the starting location's spaces are the ones the game opens on")
	_check(starts.size() > 0 and starts[0].locale_type == "SPACE", "a space says what it is")

	# The fields change_node reads, straight from the document.
	var boat = _find_space(regions, "Boat_000")
	var boat_dict = _space_dict(base, "Boat_000")
	_check(boat.locale_description == boat_dict["text"], "the space's text is the document's")
	_check(boat.locale_action == "ShowText", "its action is read")
	_check(boat.locale_action_params.empty(), "with no parameters where the document has none")
	_check(_same(boat.options_array, ["Examine **/boat**", "Exit through **/hatch**",
		"Play the fiddle!", "Rest", "Meditate"]), "its options are read in order")
	_check(_same(boat.destinations_array, ["Boat_002", "Shore_001", "Misc_001",
		"Misc_002", "Misc_003"]), "and paired with their destinations by row")
	_check(_same(_find_space(regions, "Test_000").locale_action_params, ["4", "6"]),
		"parameters keep their strings")
	_check(_same(_find_space(regions, "Test_001").locale_action_params,
		["Faerun", "Waterdeep", "The_Wits_End"]), "three names, in order")
	_check(_same(_find_space(regions, "Test_003").locale_action_params, ["IN", "+10"]),
		"a signed modifier keeps its text")

	# Provisions are carried verbatim on the space, and the things they name are
	# held by the document the way a person's definition is: this is the reader
	# the game says what is here from (ScriptsAndState.md, piece 5). The tracked
	# module places things in one space and no other — the shore, where looking at
	# a thing (ScriptsAndState.md §5) is demonstrable out of the box — so this is
	# also where a space with nothing on it is told from a space without the key.
	var placing = []
	for region in regions:
		for location in region.contained_subLocations:
			for space in location.contained_subLocations:
				if typeof(space.provisions) != TYPE_ARRAY:
					placing.append("%s: not an array" % space.locale_name)
				elif not space.provisions.empty():
					placing.append(space.locale_name)
	_check(_same(placing, ["Shore_001"]), "the module places things on the shore and nowhere else")
	var shore = _find_space(regions, "Shore_001")
	_check(shore.provisions.size() == 3 and shore.provisions[0]["id"] == "chest" and
		shore.provisions[1]["id"] == "driftwood" and shore.provisions[2]["id"] == "small_shield",
		"and the things it names are carried in the order it names them")
	_check(shore.provisions[2]["takeable"] == true and not shore.provisions[0].has("takeable"),
		"the shield being the module's one thing a player may pick up (§9, provisions[].takeable)")

	# The fixture adds its own definitions to the module's, rather than replacing
	# them: a document's placements are checked against the definitions it holds,
	# so a fixture that dropped the module's would fail on the module's own shore
	# instead of on what it came to test.
	var placed = base.duplicate(true)
	placed["items"]["item_definitions"].append({"id": "torch", "name": {"default": "a torch"}})
	placed["items"]["item_definitions"].append({"id": "oil"})
	_space_dict(placed, "Boat_000")["provisions"] = [{"id": "torch", "quantity": 2,
		"contents": [{"id": "oil", "quantity": 1}]}]
	var placed_read = ModuleDocument.load_path(_write("placed.json", placed))
	_check(placed_read.ok, "a document that places items loads")
	var placed_regions = ModuleDocument.build_regions(placed_read.doc)
	var placed_boat = _find_space(placed_regions, "Boat_000")
	_check(placed_boat.provisions.size() == 1 and placed_boat.provisions[0]["quantity"] == 2 and
		placed_boat.provisions[0]["contents"][0]["id"] == "oil",
		"and the placements, nesting included, are carried on the space")
	var item_definitions = ModuleDocument.item_definitions(placed_read.doc)
	_check(item_definitions.has("torch") and item_definitions.has("oil") and
		item_definitions["torch"]["name"]["default"] == "a torch",
		"and what a thing is, by the id its placement names")
	_check(ModuleDocument.item_definitions({}).empty(), "and nothing defines nothing")

	# A thing is placed from a definition its own document holds, the same rule a
	# person is placed under.
	var unknown_thing = base.duplicate(true)
	unknown_thing["items"]["item_definitions"].append({"id": "torch"})
	_space_dict(unknown_thing, "Boat_000")["provisions"] = [{"id": "lantern"}]
	var unknown_thing_read = ModuleDocument.load_path(_write("unknown_thing.json", unknown_thing))
	_check(not unknown_thing_read.ok and
		_mentions(unknown_thing_read, ".provisions[0].id: 'lantern' is not a definition this module holds"),
		"a thing placed from a definition the module does not hold is refused")
	var bad_nest = base.duplicate(true)
	bad_nest["items"]["item_definitions"].append({"id": "torch"})
	bad_nest["items"]["item_definitions"].append({"id": "oil"})
	_space_dict(bad_nest, "Boat_000")["provisions"] = [{"id": "torch",
		"contents": [{"id": "oil", "contents": [{"id": "lantern"}]}]}]
	var bad_nest_read = ModuleDocument.load_path(_write("bad_nest.json", bad_nest))
	_check(not bad_nest_read.ok and
		_mentions(bad_nest_read, ".provisions[0].contents[0].contents[0].id: 'lantern'"),
		"and a thing inside a thing inside a thing is checked the same way")

	# Who is here is carried the same way, and both shapes of a record about it
	# are kept: a space whose list holds nobody, and a hand-written module's
	# spaces, which carry nothing - the game leaves their own words alone either
	# way, since a space holding nobody says nothing about anybody
	# (ScriptsAndState.md, piece 2).
	var stated = base.duplicate(true)
	_space_dict(stated, "Boat_000")["occupants"] = [
		{"id": "TRINCULO", "creature": "nw_gypmale", "name": "Trinculo",
			"conversation": "p1_g1_tut2_trink"},
		{"id": "SAILOR", "creature": "nw_humsailor", "provisions": [{"id": "torch"}]}]
	stated["creatures"] = {"creature_definitions": [
		{"id": "nw_gypmale"}, {"id": "nw_humsailor", "name": {"default": "Sailor"}}]}
	stated["items"]["item_definitions"].append({"id": "torch"})
	var stated_read = ModuleDocument.load_path(_write("stated.json", stated))
	_check(stated_read.ok, "a document that records who is here loads")
	var stated_regions = ModuleDocument.build_regions(stated_read.doc)
	var stated_boat = _find_space(stated_regions, "Boat_000")
	_check(stated_boat.occupants != null and stated_boat.occupants.size() == 2 and
		stated_boat.occupants[0]["id"] == "TRINCULO" and
		stated_boat.occupants[1]["provisions"][0]["id"] == "torch",
		"and the people, their kit included, are carried on the space")
	_check(_find_space(stated_regions, "Boat_001").occupants == null,
		"while a space that says nothing about who is here carries nothing")
	var creature_definitions = ModuleDocument.creature_definitions(stated_read.doc)
	_check(creature_definitions.size() == 2 and
		creature_definitions["nw_humsailor"]["name"]["default"] == "Sailor",
		"and what a person is, by the id their placement names")

	var stranger = base.duplicate(true)
	_space_dict(stranger, "Boat_000")["occupants"] = [{"id": "TRINCULO", "creature": "nw_gypmale"}]
	var stranger_read = ModuleDocument.load_path(_write("stranger.json", stranger))
	_check(not stranger_read.ok and _mentions(stranger_read, "not a definition this module holds"),
		"a person placed from a blueprint the module does not hold is refused")

	var untagged = base.duplicate(true)
	untagged["creatures"] = {"creature_definitions": [{"id": "nw_gypmale"}]}
	_space_dict(untagged, "Boat_000")["occupants"] = [{"creature": "nw_gypmale"}]
	var untagged_read = ModuleDocument.load_path(_write("untagged.json", untagged))
	_check(not untagged_read.ok and _mentions(untagged_read, ".occupants[0].id: missing"),
		"a person with no tag to be known by is refused")

	# What the source says a person looks like travels with them, where it says
	# more than a name: NWN draws the model and never says it, so a record
	# stating one is stating something a player is shown
	# (ModuleSchemas.md §4, `appearance`).
	var seen = base.duplicate(true)
	seen["creatures"] = {"creature_definitions": [{"id": "nw_comfemale"}]}
	_space_dict(seen, "Boat_000")["occupants"] = [{"id": "plotMirror",
		"creature": "nw_comfemale", "name": "Katana", "appearance": "a black panther"}]
	var seen_read = ModuleDocument.load_path(_write("seen.json", seen))
	_check(seen_read.ok and _find_space(ModuleDocument.build_regions(seen_read.doc),
		"Boat_000").occupants[0]["appearance"] == "a black panther",
		"a person whose record says what they are is carried with it")

	var blank_look = base.duplicate(true)
	blank_look["creatures"] = {"creature_definitions": [{"id": "nw_comfemale"}]}
	_space_dict(blank_look, "Boat_000")["occupants"] = [{"id": "plotMirror",
		"creature": "nw_comfemale", "appearance": ""}]
	var blank_look_read = ModuleDocument.load_path(_write("blank_look.json", blank_look))
	_check(not blank_look_read.ok and _mentions(blank_look_read, ".occupants[0].appearance"),
		"and a record that says something empty about them is refused")

	var bad_words = base.duplicate(true)
	bad_words["creatures"] = {"creature_definitions": [{"id": "nw_gypmale", "name": "Trinculo"}]}
	var bad_words_read = ModuleDocument.load_path(_write("bad_words.json", bad_words))
	_check(not bad_words_read.ok and _mentions(bad_words_read, ".name: not {default: string}"),
		"and a definition whose name is not the shape the game reads is refused")

	# A person's own numbers, where the module gives them: the capability scores a
	# conflict reads off them, the hit points they can take, and the point at
	# which they give up. All three are the play's own values, checked as the
	# fight reads them - and the source's own numbers beside them in `as_written`
	# are for a reader, so the game asks nothing of them (Game._opponent_for).
	var fighting = base.duplicate(true)
	fighting["creatures"] = {"creature_definitions": [{"id": "nw_commale",
		"name": {"default": "Prospero"},
		"fight": {"caps": {"ST": 65, "RE": 95, "AG": 65}, "hp": 18, "yields_at": 1,
			"as_written": {"hit_points": 288, "challenge_rating": 48}}}]}
	var fighting_read = ModuleDocument.load_path(_write("fighting.json", fighting))
	_check(fighting_read.ok, "a person with a fight block loads")
	_check(ModuleDocument.creature_definitions(fighting_read.doc)["nw_commale"]["fight"]["hp"] == 18,
		"and their numbers ride on the definition a fight reads them from")

	var no_caps = ModuleDocument.load_path(_write("fight_no_caps.json", _fighting({"hp": 18})))
	_check(not no_caps.ok and _mentions(no_caps, ".fight.caps: missing or not a non-empty object"),
		"a fight with no capability scores is refused")
	var empty_caps = ModuleDocument.load_path(_write("fight_empty_caps.json",
		_fighting({"caps": {}, "hp": 18})))
	_check(not empty_caps.ok and _mentions(empty_caps, ".fight.caps: missing or not a non-empty object"),
		"and one whose scores are an empty object is refused too")
	var bad_cap = ModuleDocument.load_path(_write("fight_bad_cap.json",
		_fighting({"caps": {"ST": "strong"}, "hp": 18})))
	_check(not bad_cap.ok and _mentions(bad_cap, ".fight.caps.ST: not a number"),
		"a score that is not a number is named by its own capability")
	var mad_cap = ModuleDocument.load_path(_write("fight_mad_cap.json",
		_fighting({"caps": {"ST": 140}, "hp": 18})))
	_check(not mad_cap.ok and
		_mentions(mad_cap, ".fight.caps.ST: 140 is not a percentile score (0 to 100)"),
		"and one outside the range a conflict reads is refused with the number it read")
	var no_hp = ModuleDocument.load_path(_write("fight_no_hp.json", _fighting({"caps": {"ST": 65}})))
	_check(not no_hp.ok and _mentions(no_hp, ".fight.hp: missing or not a number"),
		"a fight with no hit points is refused")
	var no_blood = ModuleDocument.load_path(_write("fight_no_blood.json",
		_fighting({"caps": {"ST": 65}, "hp": 0})))
	_check(not no_blood.ok and _mentions(no_blood, ".fight.hp: a fight starts at 1 hit point or more"),
		"and one who starts at none is not a fight")
	var bad_yield = ModuleDocument.load_path(_write("fight_bad_yield.json",
		_fighting({"caps": {"ST": 65}, "hp": 18, "yields_at": -1})))
	_check(not bad_yield.ok and _mentions(bad_yield, ".fight.yields_at: not a number of hit points"),
		"a person cannot give up below no hit points")
	var shapeless = ModuleDocument.load_path(_write("fight_not_an_object.json", _fighting("brave")))
	_check(not shapeless.ok and _mentions(shapeless, ".fight: not an object"),
		"and a fight that is not an object is refused outright")

	# The two actions that change the play-through's own state, where no flag
	# stands for it: a person taken out of the module by dying, and the player's
	# hit points spent by the words of a room (Game._kill_person,
	# Game._spend_hit_points).
	var no_dying = base.duplicate(true)
	_space_dict(no_dying, "Boat_000")["action"] = "KillPerson"
	_space_dict(no_dying, "Boat_000")["action_params"] = []
	var no_dying_read = ModuleDocument.load_path(_write("kill_person.json", no_dying))
	_check(not no_dying_read.ok and
		_mentions(no_dying_read, ".action_params: KillPerson requires 1 parameter (the person)"),
		"a death names the one person it takes away")

	var wordy_wound = base.duplicate(true)
	_space_dict(wordy_wound, "Boat_000")["action"] = "DamagePlayer"
	_space_dict(wordy_wound, "Boat_000")["action_params"] = ["a scratch"]
	var wordy_wound_read = ModuleDocument.load_path(_write("damage_player.json", wordy_wound))
	_check(not wordy_wound_read.ok and
		_mentions(wordy_wound_read, ".action_params[0]: not a number of hit points"),
		"and a wound is told in hit points, not in words")
	var good_wound = base.duplicate(true)
	_space_dict(good_wound, "Boat_000")["action"] = "DamagePlayer"
	_space_dict(good_wound, "Boat_000")["action_params"] = ["1"]
	var good_wound_read = ModuleDocument.load_path(_write("damage_player_one.json", good_wound))
	_check(good_wound_read.ok, "one point of it is a wound a space can deal")

	# A condition's own shape, in the game's words (Game._option_offered): one
	#	question is `flag` with the number to compare it to, several at once are
	#	`flags`, and a list of tests is the several-test spelling of the pair - so
	#	the same question is never asked both ways at once, and a list is never
	#	empty. The Shore_001 room's own option is where each of these is hung.
	var wordless = base.duplicate(true)
	_space_dict(wordless, "Shore_001")["options"][0]["requires"] = {"flag": "met"}
	var wordless_read = ModuleDocument.load_path(_write("flag_no_number.json", wordless))
	_check(not wordless_read.ok and
		_mentions(wordless_read, ": flag and is are asked together or not at all"),
		"a flag is asked after with the number to compare it to, or not at all")

	var both_ways = base.duplicate(true)
	_space_dict(both_ways, "Shore_001")["options"][0]["requires"] = \
		{"flag": "met", "is": 1, "flags": [{"flag": "met", "is": 1}]}
	var both_ways_read = ModuleDocument.load_path(_write("flag_both_ways.json", both_ways))
	_check(not both_ways_read.ok and
		_mentions(both_ways_read, ": flags is the several-test spelling of flag and is"),
		"and the same question is not asked both ways at once")

	var no_tests = base.duplicate(true)
	_space_dict(no_tests, "Shore_001")["options"][0]["requires"] = {"flags": []}
	var no_tests_read = ModuleDocument.load_path(_write("flags_empty.json", no_tests))
	_check(not no_tests_read.ok and
		_mentions(no_tests_read, ".flags: not a non-empty list of flag and is"),
		"a condition asking several things asks at least one")

	var two_tests = base.duplicate(true)
	_space_dict(two_tests, "Shore_001")["options"][0]["requires"] = \
		{"flags": [{"flag": "met", "is": 1}, {"flag": "keys", "is": 0}]}
	var two_tests_read = ModuleDocument.load_path(_write("flags_two.json", two_tests))
	_check(two_tests_read.ok,
		"and asking several things at once, each with its own number, is a condition a module can carry")

	# A document that cannot be used says why.
	var missing = ModuleDocument.load_path(DIR + "/missing.json")
	_check(not missing.ok and str(missing.errors[0]).find("does not exist") >= 0,
		"a missing document says it is missing")
	var bad = ModuleDocument.load_path(_write_text("bad.json", "{ \"regions\": ["))
	_check(not bad.ok and _mentions(bad, "parse error"), "a document that is not JSON says where")
	var no_regions = ModuleDocument.load_path(_write("no_regions.json", {"version": "x"}))
	_check(not no_regions.ok and _mentions(no_regions, "regions"), "a document with no regions is refused")

	var without_start = base.duplicate(true)
	for r in without_start["regions"]:
		for l in r["locations"]:
			for s in l["spaces"]:
				s.erase("start")
	var no_start = ModuleDocument.load_path(_write("no_start.json", without_start))
	_check(not no_start.ok and _mentions(no_start, "no space is marked start"),
		"a document with no start space is refused")

	var no_goto = base.duplicate(true)
	_space_dict(no_goto, "Boat_000")["options"][0].erase("goto")
	var no_goto_read = ModuleDocument.load_path(_write("no_goto.json", no_goto))
	_check(not no_goto_read.ok and _mentions(no_goto_read, ".goto: missing"),
		"an option without a destination is refused")

	var nowhere = base.duplicate(true)
	_space_dict(nowhere, "Boat_000")["options"][0]["goto"] = "Nowhere"
	var nowhere_read = ModuleDocument.load_path(_write("nowhere.json", nowhere))
	_check(not nowhere_read.ok and _mentions(nowhere_read, "unknown space 'Nowhere'"),
		"an option to a space the module does not have is refused")

	var wrong_types = base.duplicate(true)
	_space_dict(wrong_types, "Boat_000")["action_params"] = "nope"
	_space_dict(wrong_types, "Boat_001")["start"] = "yes"
	var wrong_read = ModuleDocument.load_path(_write("wrong_types.json", wrong_types))
	_check(not wrong_read.ok and _mentions(wrong_read, ".action_params: missing or not an array") and
		_mentions(wrong_read, ".start: not a bool"), "wrong types are named field by field")

	var duplicate = base.duplicate(true)
	duplicate["regions"][0]["locations"][0]["spaces"][1]["id"] = "Boat_000"
	var duplicate_read = ModuleDocument.load_path(_write("duplicate.json", duplicate))
	_check(not duplicate_read.ok and _mentions(duplicate_read, "duplicate space id 'Boat_000'"),
		"a repeated space id is refused")

	_check(ModuleDocument.build_regions({}).empty(), "nothing builds from nothing")
	_check(ModuleDocument.starting_spaces([]).empty(), "and no regions open on no spaces")
	_check(ModuleDocument.creature_definitions({}).empty(), "and nothing defines nothing")

	# A Locale is a PanelContainer, held in the graph and not in a tree, so the
	# test frees what it built or Godot reports it leaking at exit.
	_free_regions(regions)
	_free_regions(placed_regions)
	_free_regions(stated_regions)

	print("--- %d failure(s) ---" % failures)
	if failures > 0:
		OS.exit_code = 1


# The module's own document with one person defined in it, carrying whatever
#	fight block the caller wrote - including none the validator will accept, which
#	is the point of most of what uses this.
func _fighting(fight) -> Dictionary:
	var doc = base.duplicate(true)
	doc["creatures"] = {"creature_definitions": [{"id": "nw_commale", "fight": fight}]}
	return doc


# The dictionary of a space in a document, by id, or {} when it is not there.
func _space_dict(doc: Dictionary, id: String) -> Dictionary:
	if typeof(doc.get("regions")) != TYPE_ARRAY:
		return {}
	for region in doc["regions"]:
		for location in region.get("locations", []):
			for space in location.get("spaces", []):
				if str(space.get("id", "")) == id:
					return space
	return {}


func _find_space(regions: Array, id: String):
	for region in regions:
		for location in region.contained_subLocations:
			for space in location.contained_subLocations:
				if space.locale_name == id:
					return space
	return null


func _location_for(regions: Array, id: String):
	for region in regions:
		for location in region.contained_subLocations:
			for space in location.contained_subLocations:
				if space.locale_name == id:
					return location
	return null


func _locations(regions: Array) -> Array:
	var locations = []
	for region in regions:
		locations.append_array(region.contained_subLocations)
	return locations


func _count_spaces(regions: Array) -> int:
	var count = 0
	for location in _locations(regions):
		count += location.contained_subLocations.size()
	return count


func _flagged_spaces(regions: Array) -> Array:
	var flagged = []
	for location in _locations(regions):
		for space in location.contained_subLocations:
			if space.is_starting_locale:
				flagged.append(space)
	return flagged


func _free_regions(regions: Array) -> void:
	for region in regions:
		for location in region.contained_subLocations:
			for space in location.contained_subLocations:
				space.free()
			location.free()
		region.free()


func _mentions(result: Dictionary, message: String) -> bool:
	for error in result["errors"]:
		if str(error).find(message) >= 0:
			return true
	return false


func _same(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in range(a.size()):
		if str(a[i]) != str(b[i]):
			return false
	return true


func _write(name: String, doc: Dictionary) -> String:
	return _write_text(name, JSON.print(doc, "  "))


func _write_text(name: String, text: String) -> String:
	var path = DIR + "/" + name
	var file = File.new()
	file.open(path, File.WRITE)
	file.store_string(text)
	file.close()
	return path


func _read_text(path: String) -> String:
	var file = File.new()
	file.open(path, File.READ)
	var text = file.get_as_text()
	file.close()
	return text


func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  " + label)
	else:
		failures += 1
		print("FAIL  " + label)