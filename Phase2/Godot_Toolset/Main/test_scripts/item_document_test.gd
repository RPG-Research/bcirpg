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
const STOCKED = "user://item_document_test/stocked_items.json"
const CREATURES_PATH = "user://item_document_test/creatures.json"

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
		dir.remove(STOCKED)
		dir.remove(CREATURES_PATH)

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
	# and writes through write_path. Same write, same merge, one gate fewer.
	# A container the file gives no slot count is not a gap: the read and the write
	# give it one (_with_container_slots), which is what module 004's eight
	# containers needed.
	var gapped = api.empty_document()
	api.definitions_of(gapped).append({"id": "chest", "name": {"default": "Chest"},
		"aspects": {"container": {}}})
	var gated = api.save_path(GAPPED, api.empty_document(), "", gapped, ["items"])
	_check(gated.ok and File.new().file_exists(GAPPED),
		"a container with no slot count is written with a default rather than refused")
	_check(int(api.definitions_of(api.load_path(GAPPED).doc)[0]["aspects"]["container"]["slots"]) == 1,
		"one slot when nothing is placed in it")

	# The default is a floor: a chest that holds three things has at least three
	# slots, and it is the most any one placement of it holds.
	var stocked = api.empty_document()
	for tag in ["gem", "ring", "key"]:
		api.definitions_of(stocked).append({"id": tag, "name": {"default": tag.capitalize()}})
	api.definitions_of(stocked).append({"id": "chest", "name": {"default": "Chest"},
		"aspects": {"container": {}}})
	stocked["regions"] = [{
		"name": "Hall", "description": "",
		"locations": [{"name": "Room", "description": "", "spaces": [{
			"id": "Hall_000", "action": "ShowText", "text": "",
			"provisions": [{"id": "chest", "contents": [
				{"id": "gem"}, {"id": "ring"}, {"id": "key"}]}]}]}]}]
	var stocked_save = api.save_path(STOCKED, api.empty_document(), "", stocked, ["items", "regions"])
	_check(stocked_save.ok, "a container the document places and stocks saves")
	_check(int(api.definitions_of(api.load_path(STOCKED).doc)[3]["aspects"]["container"]["slots"]) == 3,
		"with as many slots as the most anything holds in it")

	# A count that is there but not a number is still this section's to refuse.
	var miscounted = api.empty_document()
	api.definitions_of(miscounted).append({"id": "chest", "name": {"default": "Chest"},
		"aspects": {"container": {"slots": "four"}}})
	var refused = api.save_path(GAPPED, api.empty_document(), "", miscounted, ["items"])
	_check(not refused.ok, "save_path refuses a container count that is not a number")
	_check(_contains(refused.errors, "aspects.container.slots: not an int"),
		"naming the rule it broke")

	# A message's index is answered as the tag of the record it names, for a list
	# an author reads: the validator's own words still refuse and write.
	var named = api.named_problems(refused.errors, miscounted)
	_check(named.size() == refused.errors.size() and
		named[0].begins_with("items.item_definitions[0] (chest).aspects.container.slots"),
		"a problem is shown with the record named: " + str(named[0]))
	_check(api.named_problems(["items.item_definitions[9].id: duplicate x"], miscounted)[0]
		== "items.item_definitions[9].id: duplicate x",
		"and a place no record holds is left as it was")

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

	# The other form a cost is written in: `true` is a use that is the thing's own
	#	last, which spends the thing and not a pool or a stack
	#	(ItemSchemas.md §8). It is accepted where a definition states neither,
	#	because needing neither is the whole of what the form says; and the two
	#	shapes that are not a cost are refused rather than read as one.
	var its_own_last = api.empty_document()
	var flask = _wand()
	flask["id"] = "flask"
	flask.erase("aspects")
	flask["uses"][0]["consumes"] = true
	api.definitions_of(its_own_last).append(flask)
	_check(api.validate(its_own_last, true).empty(),
		"a use that is the thing's own last needs neither a pool nor a stack")

	var free_use = api.empty_document()
	var free_flask = _wand()
	free_flask["id"] = "flask"
	free_flask["uses"][0]["consumes"] = false
	api.definitions_of(free_use).append(free_flask)
	_check(_same(api.validate(free_use, true),
		["items.item_definitions[0].uses[0].consumes: false is not a cost; leave it out"]),
		"and a `false`, which states no cost at all, is refused rather than read as one")

	var odd_cost = api.empty_document()
	var odd_flask = _wand()
	odd_flask["id"] = "flask"
	odd_flask["uses"][0]["consumes"] = "charges"
	api.definitions_of(odd_cost).append(odd_flask)
	_check(_same(api.validate(odd_cost, true),
		["items.item_definitions[0].uses[0].consumes: not an object or true"]),
		"as is anything else, the message naming the two shapes it can be")

	# The two numbers a fight reads off what a character is wearing
	# (ItemProjection): a flat damage modifier, which is a number of the fight's
	# own scale rather than a notation, and a defence, which is a level like any
	# other. Both are shapes the wizard draws, so both are refused when they are
	# not the shape it writes.
	var bad_modifier = api.empty_document()
	var blunt_wand = _wand()
	blunt_wand["id"] = "blunt"
	blunt_wand["aspects"]["weapon"]["damage_modifier"] = "two"
	api.definitions_of(bad_modifier).append(blunt_wand)
	_check(_same(api.validate(bad_modifier, true),
		["items.item_definitions[0].aspects.weapon.damage_modifier: not an int"]),
		"a damage modifier that is not a number is refused")

	var bare_defense = api.empty_document()
	var plain_shield = _wand()
	plain_shield["id"] = "shield"
	plain_shield["aspects"]["equip"]["defense"] = 2
	api.definitions_of(bare_defense).append(plain_shield)
	_check(_same(api.validate(bare_defense, true),
		["items.item_definitions[0].aspects.equip.defense: not an object"]),
		"a defence written as a bare number is refused")

	var no_raw_defense = api.empty_document()
	var silent_shield = _wand()
	silent_shield["id"] = "shield"
	silent_shield["aspects"]["equip"]["defense"] = {"backend": 2}
	api.definitions_of(no_raw_defense).append(silent_shield)
	_check(_same(api.validate(no_raw_defense, true),
		["items.item_definitions[0].aspects.equip.defense.raw: missing or not a string"]),
		"and a defence with the number and no notation is refused")

	# What the thing is worth and what it weighs: three whole numbers with no unit
	#	settled for any of them yet (#120), so the shape is all that is read - and a
	#	shape the form cannot have written is refused rather than saved.
	var odd_economy = api.empty_document()
	var priced_wand = _wand()
	priced_wand["id"] = "priced"
	priced_wand["economy"] = {"cost": "a lot"}
	api.definitions_of(odd_economy).append(priced_wand)
	_check(_same(api.validate(odd_economy, true),
		["items.item_definitions[0].economy.cost: not an int"]),
		"a price that is not a whole number is refused")

	var flat_economy = api.empty_document()
	var free_wand = _wand()
	free_wand["id"] = "free"
	free_wand["economy"] = 25
	api.definitions_of(flat_economy).append(free_wand)
	_check(_same(api.validate(flat_economy, true),
		["items.item_definitions[0].economy: not an object"]),
		"and an economy written as a bare number")

	var priced = api.empty_document()
	var worth_wand = _wand()
	worth_wand["id"] = "worth"
	worth_wand["economy"] = {"cost": 25, "weight": 1, "resale_value": 10}
	api.definitions_of(priced).append(worth_wand)
	_check(api.validate(priced, true).empty(),
		"while the three numbers the form writes validate")

	# A piece of the place has none of the three: a chest, a barrel or a tree is
	#	not a thing in a hand, so an economy stated beside the absence of the kind
	#	is one rule's two halves disagreeing (ItemSchemas.md §3-4).
	var place_economy = api.empty_document()
	var priced_barrel = _wand()
	priced_barrel["id"] = "barrel"
	priced_barrel["aspects"].erase("takeable")
	priced_barrel["economy"] = {"cost": 25, "weight": 1, "resale_value": 10}
	api.definitions_of(place_economy).append(priced_barrel)
	_check(_same(api.validate(place_economy, true),
		["items.item_definitions[0].economy: a thing a player cannot pick up has no cost, "
			+ "weight or resale value"]),
		"and an economy on a kind a player cannot pick up is refused")

	# A check's own adjustment, in the fight's percentile scale the way a weapon's
	#	flat modifier is: a bare number, so one written as anything else is refused.
	var odd_modifier = api.empty_document()
	var uneven_wand = _wand()
	uneven_wand["id"] = "uneven"
	uneven_wand["uses"][0]["resolution"]["modifier"] = "a bit"
	api.definitions_of(odd_modifier).append(uneven_wand)
	_check(_same(api.validate(odd_modifier, true),
		["items.item_definitions[0].uses[0].resolution.modifier: not an int"]),
		"a check's adjustment that is not a number is refused")

	var even_modifier = api.empty_document()
	var tuned_wand = _wand()
	tuned_wand["id"] = "tuned"
	tuned_wand["uses"][0]["resolution"]["modifier"] = 5
	api.definitions_of(even_modifier).append(tuned_wand)
	_check(api.validate(even_modifier, true).empty(),
		"and the number the form writes for one validates")

	# How long an effect lasts, once the unit is settled: a level like the amount
	#	beside it, and optional the same way - a use whose effect is over at once
	#	states none, and one whose number is not decided yet states a null.
	var odd_duration = api.empty_document()
	var lasting_wand = _wand()
	lasting_wand["id"] = "lasting"
	lasting_wand["uses"][0]["effect"]["duration"] = "a while"
	api.definitions_of(odd_duration).append(lasting_wand)
	_check(_same(api.validate(odd_duration, true),
		["items.item_definitions[0].uses[0].effect.duration: not an object"]),
		"a duration written as a bare word is refused")

	var bare_duration = api.empty_document()
	var silent_wand = _wand()
	silent_wand["id"] = "silent"
	silent_wand["uses"][0]["effect"]["duration"] = {"backend": 3}
	api.definitions_of(bare_duration).append(silent_wand)
	_check(_same(api.validate(bare_duration, true),
		["items.item_definitions[0].uses[0].effect.duration.raw: missing or not a string"]),
		"and one with the number and no notation")

	var lasting = api.empty_document()
	var long_wand = _wand()
	long_wand["id"] = "long"
	long_wand["uses"][0]["effect"]["duration"] = {"raw": "one scene", "backend": null}
	api.definitions_of(lasting).append(long_wand)
	_check(api.validate(lasting, true).empty(),
		"while a duration with a notation and no number yet validates, like any level")

	var quick = api.empty_document()
	var quick_wand = _wand()
	quick_wand["id"] = "quick"
	api.definitions_of(quick).append(quick_wand)
	_check(api.validate(quick, true).empty(),
		"and a use whose effect is over at once states no duration at all")

	# What a bash works through, in the source's own numbers: the hit points, and
	# the hardness a blow is blunted by first. The block is the toolset's own rule -
	# the game has no list of aspects and rides an unknown key along - so it is
	# refused here the way the four aspects beside it are, and a name the tool has
	# never heard of is still refused, which is what makes adding "breakable" to
	# ASPECTS the one thing that had to change.
	var breakable_ok = api.empty_document()
	var chest = _wand()
	chest["id"] = "chest"
	chest["aspects"]["breakable"] = {"hp": 15, "hardness": 5}
	api.definitions_of(breakable_ok).append(chest)
	_check(api.validate(breakable_ok, true).empty(),
		"a thing stating its hit points and hardness validates")

	var unblunted = api.empty_document()
	var bag = _wand()
	bag["id"] = "bag"
	bag["aspects"]["breakable"] = {"hp": 3}
	api.definitions_of(unblunted).append(bag)
	_check(api.validate(unblunted, true).empty(),
		"and one whose damage is not blunted states no hardness rather than a 0")

	var no_hit_points = api.empty_document()
	var hollow = _wand()
	hollow["id"] = "hollow"
	hollow["aspects"]["breakable"] = {"hardness": 5}
	api.definitions_of(no_hit_points).append(hollow)
	_check(_same(api.validate(no_hit_points, true),
		["items.item_definitions[0].aspects.breakable.hp: missing or not an int"]),
		"a breakable thing with no hit points is refused")

	var none_left = api.empty_document()
	var worn_away = _wand()
	worn_away["id"] = "worn"
	worn_away["aspects"]["breakable"] = {"hp": 0, "hardness": 5}
	api.definitions_of(none_left).append(worn_away)
	_check(_same(api.validate(none_left, true),
		["items.item_definitions[0].aspects.breakable.hp: a thing has 1 hit point or more"]),
		"and one starting at none")

	var soft = api.empty_document()
	var sponge = _wand()
	sponge["id"] = "sponge"
	sponge["aspects"]["breakable"] = {"hp": 15, "hardness": "some"}
	api.definitions_of(soft).append(sponge)
	_check(_same(api.validate(soft, true),
		["items.item_definitions[0].aspects.breakable.hardness: not an int"]),
		"a hardness that is not a number is refused")

	var negative = api.empty_document()
	var springy = _wand()
	springy["id"] = "springy"
	springy["aspects"]["breakable"] = {"hp": 15, "hardness": -1}
	api.definitions_of(negative).append(springy)
	_check(_same(api.validate(negative, true),
		["items.item_definitions[0].aspects.breakable.hardness: not a hardness (0 or more)"]),
		"and one below none")

	var bare = api.empty_document()
	var tough_wand = _wand()
	tough_wand["id"] = "tough"
	tough_wand["aspects"]["breakable"] = 15
	api.definitions_of(bare).append(tough_wand)
	_check(_same(api.validate(bare, true),
		["items.item_definitions[0].aspects.breakable: not an object"]),
		"a breakable written as a bare number is refused")

	var strange = api.empty_document()
	var odd_wand = _wand()
	odd_wand["id"] = "odd"
	odd_wand["aspects"]["bendy"] = {"hp": 15}
	api.definitions_of(strange).append(odd_wand)
	_check(_contains(api.validate(strange, true), "aspects: unknown aspect bendy"),
		"and an aspect the tool has no rule for is still refused")

	# Whether the kind is a player's to pick up at all: a flag, so the only fault is
	#	not being one (ItemSchemas.md §4).
	var worded = api.empty_document()
	var perhaps_wand = _wand()
	perhaps_wand["id"] = "perhaps"
	perhaps_wand["aspects"]["takeable"] = "yes"
	api.definitions_of(worded).append(perhaps_wand)
	_check(_same(api.validate(worded, true),
		["items.item_definitions[0].aspects.takeable: not a bool"]),
		"a takeable written as anything but a flag is refused")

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

	# A person's kit is a placement too: the things a person carries are placed
	# from definitions the same way, so a rename has to sweep them as well.
	var kit_placed = placed.duplicate(true)
	kit_placed["regions"][0]["locations"][0]["spaces"][0]["occupants"] = [{
		"id": "guard_place", "creature": "guard001",
		"provisions": [{"id": "wand_of_sparking", "quantity": 1}],
	}]
	var with_kit = api.placements_of(kit_placed, "wand_of_sparking")
	_check(with_kit.size() == 4, "a person's kit counts as a placement")
	_check(with_kit[3].get("quantity") == 1, "and comes back as the record the kit holds")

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

	# The creatures section is the items section one noun over (ModuleSchemas.md
	# §3): a list of definitions under a key, and the occupants placed in spaces
	# name them. What the validator says about both is pinned here, word for word.
	var people = api.empty_document()
	_check(not people.has("creatures") and api.creatures_of(people).empty(),
		"a document written before the section existed reads as no creatures")
	people["creatures"] = {"creature_definitions": [
		{"id": "guard", "name": {"default": "Town Guard"},
			"overrides": [{"genre": "FANTASY", "value": "Sentry"}],
			"conversation": "guard_talk"},
		{"id": "crab", "name": {"default": ""}},
	]}
	people["conversations"] = {"conversation_definitions": [
		{"id": "guard_talk", "entries": [
			{"id": "e00", "text": "", "options": [{"label": "Farewell."}]}]},
	]}
	people["regions"] = [{
		"name": "Realm",
		"locations": [{
			"name": "Island",
			"spaces": [{
				"id": "Shore",
				"action": "ShowText",
				"text": "",
				"occupants": [
					{"id": "guard_1", "creature": "guard"},
					{"id": "crab_1", "creature": "crab"},
				],
			}],
		}],
	}]
	_check(api.validate(people, true).empty(), "a document whose people name their creatures validates")
	_check(api.creatures_of(people).size() == 2, "creatures_of reads the section's list")
	_check(api.occupants_of(people, "guard").size() == 1
		and api.occupants_of(people, "guard")[0]["id"] == "guard_1",
		"occupants_of answers who was placed from a creature")
	_check(api.occupants_of(people, "crab").size() == 1, "one creature's people are its own")
	_check(api.occupants_of(people, "ghost").empty(), "and a tag nothing places answers nobody")

	var wrong_people = people.duplicate(true)
	wrong_people["creatures"]["creature_definitions"][1]["id"] = "guard"
	wrong_people["creatures"]["creature_definitions"].append({"name": {"default": "No tag"}})
	wrong_people["regions"][0]["locations"][0]["spaces"][0]["occupants"][0]["creature"] = "ghost"
	var people_expected = [
		"creatures.creature_definitions[1].id: duplicate guard",
		"creatures.creature_definitions[2].id: missing or empty",
		"regions[0].locations[0].spaces[0].occupants[0].creature: references unknown creature definition ghost",
		"regions[0].locations[0].spaces[0].occupants[1].creature: references unknown creature definition crab",
	]
	var people_reported = api.validate(wrong_people, true)
	_check(_same(people_reported, people_expected),
		"duplicate and missing tags, and people naming nothing, are reported")
	if not _same(people_reported, people_expected):
		print("   expected: ", people_expected)
		print("   reported: ", people_reported)

	# A conversation is a reference too: the document holds a dialogue as a record
	# in its conversations section, and a save wants a name that section answers.
	var missing_talk = people.duplicate(true)
	missing_talk["creatures"]["creature_definitions"][0]["conversation"] = "gone_talk"
	_check(_contains(api.validate(missing_talk, true),
		"creatures.creature_definitions[0].conversation: names no conversation in this document"),
		"a definition naming no conversation the document holds is refused")
	_check(not _contains(api.validate(missing_talk, false), "names no conversation"),
		"while a load tolerates it, so the file can be opened and fixed")
	var carried_talk = people.duplicate(true)
	carried_talk["regions"][0]["locations"][0]["spaces"][0]["occupants"][0]["conversation"] = "gone_talk"
	_check(_contains(api.validate(carried_talk, true),
		"regions[0].locations[0].spaces[0].occupants[0].conversation: names no conversation in this document"),
		"and a person carrying a dialogue the spaces do not hold is refused too")
	carried_talk["regions"][0]["locations"][0]["spaces"][0]["occupants"][0]["conversation"] = "guard_talk"
	_check(api.validate(carried_talk, true).empty(),
		"one the document holds is accepted wherever it is named")

	# What a person is worth in a fight is checked as the fight reads it: caps named
	# by the play's capabilities, each a percentile score; hit points at 1 or more;
	# and a `yields_at` that is a number of them. The source's own numbers ride
	# beside them in `as_written`, out of which nothing is read.
	var fighting = people.duplicate(true)
	fighting["creatures"]["creature_definitions"][0]["fight"] = {
		"caps": {"ST": 60, "AG": 40},
		"hp": 18,
		"yields_at": 1,
		"as_written": {"hit_points": 20, "challenge_rating": 1, "abilities": {"ST": 14}},
	}
	_check(api.validate(fighting, true).empty(), "a person a module means a player to fight validates")
	_check(api.validate(people, true).empty(), "and a module that says what nobody is worth is no fault")

	var bad_fight = people.duplicate(true)
	bad_fight["creatures"]["creature_definitions"][0]["fight"] = "tough"
	_check(_same(api.validate(bad_fight, true),
		["creatures.creature_definitions[0].fight: not an object"]),
		"a fight that is not an object is refused")
	bad_fight["creatures"]["creature_definitions"][0]["fight"] = {"hp": 5}
	_check(_same(api.validate(bad_fight, true),
		["creatures.creature_definitions[0].fight.caps: missing or not a non-empty object"]),
		"and one that does not say what they are worth is refused")
	var scored = people.duplicate(true)
	scored["creatures"]["creature_definitions"][0]["fight"] = {"caps": {"ST": "high"}, "hp": 5}
	_check(_same(api.validate(scored, true),
		["creatures.creature_definitions[0].fight.caps.ST: not a number"]),
		"a capability that is not a number is refused")
	scored["creatures"]["creature_definitions"][0]["fight"] = {"caps": {"ST": 120}, "hp": 5}
	_check(_same(api.validate(scored, true),
		["creatures.creature_definitions[0].fight.caps.ST: 120 is not a percentile score (0 to 100)"]),
		"and one off the percentile scale says what it read")
	scored["creatures"]["creature_definitions"][0]["fight"] = {"caps": {"ST": 60}, "hp": 0}
	_check(_same(api.validate(scored, true),
		["creatures.creature_definitions[0].fight.hp: a fight starts at 1 hit point or more"]),
		"a fight starting at no hit points is refused")
	scored["creatures"]["creature_definitions"][0]["fight"] = {
		"caps": {"ST": 60}, "hp": 5, "yields_at": -1}
	_check(_same(api.validate(scored, true),
		["creatures.creature_definitions[0].fight.yields_at: not a number of hit points"]),
		"and giving up at fewer than no hit points")

	var shape = api.empty_document()
	shape["creatures"] = []
	_check(_same(api.validate(shape, true), ["creatures: not an object"]),
		"a creatures section that is not an object is refused")
	shape["creatures"] = {"creature_definitions": {}}
	_check(_same(api.validate(shape, true),
		["creatures.creature_definitions: missing or not an array"]),
		"and one whose list is not a list")
	shape["creatures"] = {"creature_definitions": [{"id": "x", "name": {"default": "X"}}]}
	shape["regions"] = [{"name": "Realm", "locations": [{"name": "Island",
		"spaces": [{"id": "Shore", "action": "ShowText", "text": "", "occupants": {}}]}]}]
	_check(_same(api.validate(shape, true),
		["regions[0].locations[0].spaces[0].occupants: not an array"]),
		"and a space whose people are not a list")
	shape["regions"][0]["locations"][0]["spaces"][0]["occupants"] = [
		"not an object",
		{"creature": "x"},
		{"id": "b", "creature": 7},
		{"id": "c", "creature": "ghost"},
	]
	var people_shape_expected = [
		"regions[0].locations[0].spaces[0].occupants[0]: not an object",
		"regions[0].locations[0].spaces[0].occupants[1].id: missing or empty",
		"regions[0].locations[0].spaces[0].occupants[2].creature: missing or not a string",
		"regions[0].locations[0].spaces[0].occupants[3].creature: references unknown creature definition ghost",
	]
	var people_shape_reported = api.validate(shape, true)
	_check(_same(people_shape_reported, people_shape_expected),
		"a person with no tag, no creature, or a creature nothing defines is reported")
	if not _same(people_shape_reported, people_shape_expected):
		print("   expected: ", people_shape_expected)
		print("   reported: ", people_shape_reported)

	# A load tolerates a record the editor has not finished filling; a save does
	# not, which is the shape of the items side's rule.
	var loose = api.empty_document()
	loose["creatures"] = {"creature_definitions": [{"id": "x"}]}
	_check(api.validate(loose, false).empty(), "a load tolerates a record with a tag alone")
	_check(_same(api.validate(loose, true),
		["creatures.creature_definitions[0].name: missing or not an object"]),
		"while a save wants the name it shows")
	loose["creatures"]["creature_definitions"][0]["name"] = {"default": "X"}
	loose["creatures"]["creature_definitions"][0]["conversation"] = 5
	_check(_same(api.validate(loose, true),
		["creatures.creature_definitions[0].conversation: missing or empty"]),
		"as it wants a conversation that is a name, not a number")

	# The section is written and read back like any other, and a save names it only
	# when this run changed it.
	var first_people = api.empty_document()
	first_people["creatures"] = {"creature_definitions": [
		{"id": "guard", "name": {"default": "Town Guard"}}]}
	# The conversation a later writer names is one this document holds: a dialogue
	# is a record in the conversations section, and this is guard_talk's one entry.
	first_people["conversations"] = {"conversation_definitions": [
		{"id": "guard_talk", "entries": [
			{"id": "e00", "text": "", "options": [{"label": "Farewell."}]}]}]}
	var people_save = api.save_path(CREATURES_PATH, api.empty_document(), "", first_people,
		["creatures"])
	_check(people_save.ok, "a document whose only change is a creature saves")
	var people_back = api.load_path(CREATURES_PATH)
	_check(people_back.ok and api.creatures_of(people_back.doc).size() == 1
		and api.creatures_of(people_back.doc)[0]["name"]["default"] == "Town Guard",
		"and the section comes back as it was written")
	_check(api.changed_sections(people_back.doc, people_back.doc.duplicate(true)).empty(),
		"re-reading it changes no section")
	var people_edit = people_back.doc.duplicate(true)
	api.creatures_of(people_edit)[0]["name"]["default"] = "Sentry"
	_check(api.changed_sections(people_back.doc, people_edit) == ["creatures"],
		"editing one names the creatures section, and nothing else")

	# Two writers on the stale revision: one changes the items, one a creature, and
	# neither overwrites the other.
	var item_writer = people_back.doc.duplicate(true)
	api.definitions_of(item_writer).append(_arrow())
	var item_save = api.save_path(CREATURES_PATH, people_back.doc, people_back.revision,
		item_writer, ["items"])
	_check(item_save.ok, "another window writes the items on the stale revision")
	var creature_writer = people_back.doc.duplicate(true)
	api.creatures_of(creature_writer)[0]["conversation"] = "guard_talk"
	var creature_save = api.save_path(CREATURES_PATH, people_back.doc, people_back.revision,
		creature_writer, ["creatures"])
	_check(creature_save.ok and creature_save.merged,
		"this window's creature edit merges beside it")
	var both_writers = api.load_path(CREATURES_PATH).doc
	_check(api.definitions_of(both_writers).size() == 1
		and api.creatures_of(both_writers)[0]["conversation"] == "guard_talk",
		"with both writers' work in the file")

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
			"takeable": true,
			"weapon": {
				"damage": {"raw": "2D", "backend": null},
				"damage_modifier": 2,
				"range": {"type": "ranged", "max_range": 30}
			},
			"equip": {"slot": "hand", "defense": {"raw": "+1", "backend": 1}},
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