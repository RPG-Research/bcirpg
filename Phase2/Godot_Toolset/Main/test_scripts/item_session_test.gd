#ITEM SESSION TEST:
#	Headless test for the session one items window works on: what it holds with
#	no file open, what reading a file leaves it holding, the node operations a
#	window goes through - find, read, merge, remove - the mark, and the one
#	writer the file has when another section moved under it.
#	Run: godot3 --no-window --path Main -s res://test_scripts/item_session_test.gd
#	Exits non-zero on failure.

extends MainLoop

const ItemDocument = preload("res://middleware/items/ItemDocument.gd")
const ItemSession = preload("res://middleware/items/ItemSession.gd")

const DIR = "user://item_session_test"
const PATH = "user://item_session_test/items.json"
const PLACED = "user://item_session_test/placed.json"
const FAULTY = "user://item_session_test/faulty.json"
const PLACES = "user://item_session_test/places.json"

var api = ItemDocument.new()
var failures = 0
# What the session's mark said, in the order the signal reported it: the mark is
# said once per change, and a caller that sets it to what it already was is not
# told again.
var marks = []


func _initialize() -> void:
	_run()


func _iteration(_delta: float) -> bool:
	return true


func _run() -> void:
	print("--- item session test ---")
	var dir = Directory.new()
	if dir.dir_exists(DIR):
		dir.remove(PATH)
		dir.remove(PLACED)
		dir.remove(FAULTY)
		dir.remove(PLACES)

	var session = ItemSession.new()
	session.connect("modified_changed", self, "_on_modified_changed")

	# With no file open there is nothing to edit and nothing to write
	_check(session.path == "", "a session that has read nothing holds no path")
	_check(session.definitions().empty(), "and holds the empty document rather than no document")
	_check(session.errors.empty(), "with nothing to report")
	_check(not session.modified, "and nothing marked as edited")
	var refused = session.save()
	_check(not refused.ok, "a session with no file refuses to save")
	_check(refused.errors[0].find("no module is open") == 0,
		"in the frame's own words: " + str(refused.errors[0]))

	# A file that is not there yet is the empty document, not an error
	_check(session.open(PATH), "a file that is not there yet opens as empty")
	_check(session.path == PATH, "and the session holds the path it was handed")
	_check(session.definitions().empty(), "with the empty document")
	_check(session.errors.empty(), "and nothing to report")

	# A file with two records in it
	var doc = api.empty_document()
	doc["module"] = "demo_003_loc"
	doc["system"] = "OPEND6"
	api.definitions_of(doc).append(_wand())
	api.definitions_of(doc).append(_arrow())
	_check(api.save_path(PATH, api.empty_document(), "", doc, ["items"]).ok, "a two-item file is written")

	_check(session.open(PATH), "reading it is a read that worked")
	_check(session.definitions().size() == 2, "and the tree holds both records")
	_check(session.revision != "", "with the revision the read was taken at")
	_check(ItemSession.system_of(session.doc) == "OPEND6", "the system the file states is read from the file")
	_check(session.errors.empty(), "and no problems are held")
	_check(not session.modified, "a file just read is not an edit")

	# Records are addressed by id
	_check(session.index_of("arrow") == 1, "a record is found by its id")
	_check(session.index_of("nothing") == -1, "and an id nothing defines is nowhere")
	_check(session.definition_for("arrow").get("name", {}).get("default") == "Arrow",
		"a record is read by its id")
	_check(session.definition_for("nothing").empty(), "and an id nothing defines reads as nothing")

	# Merge replaces by id, or appends
	var renamed = session.definition_for("arrow").duplicate(true)
	renamed["name"]["default"] = "Fletched Arrow"
	session.merge("arrow", renamed)
	_check(session.definitions().size() == 2, "merging an id already there replaces it rather than adding one")
	_check(session.definitions()[1]["name"]["default"] == "Fletched Arrow", "in the place it held")
	session.merge("torch", _torch())
	_check(session.definitions().size() == 3 and session.index_of("torch") == 2,
		"merging an id that is not there appends it")
	_check(api.definitions_of(session.doc).size() == 3, "the document the session holds is the one that changed")

	# Remove says whether there was one
	_check(session.remove("torch"), "a record in the tree is removed")
	_check(session.definitions().size() == 2, "and the tree is one shorter")
	_check(not session.remove("torch"), "removing one that is not there says so")

	# What still places a record, which the editor asks before a removal or a
	# rename. A file of its own rather than a region written into this session's
	# tree: a session that has edited a section is a writer of that section, and
	# the checks below are about the sections a session did not touch.
	var placed_doc = api.empty_document()
	api.definitions_of(placed_doc).append(_wand())
	api.definitions_of(placed_doc).append(_arrow())
	placed_doc["regions"] = [_region()]
	_check(api.save_path(PLACED, api.empty_document(), "", placed_doc, ["items", "regions"]).ok,
		"a file that holds a space placing an item is written")
	var placed = ItemSession.new()
	_check(placed.open(PLACED), "and a session reads it")
	_check(api.placements_of(placed.doc, "wand_of_sparking").size() == 1,
		"what still places a record is counted from the document")
	_check(api.placements_of(placed.doc, "arrow").empty(), "and a record nothing places is not counted")
	# A person's kit places its things the same way a space's provisions do.
	placed.doc["regions"][0]["locations"][0]["spaces"][0]["occupants"] = [{
		"id": "islander", "creature": "guard001",
		"provisions": [{"id": "wand_of_sparking", "quantity": 2}],
	}]
	_check(api.placements_of(placed.doc, "wand_of_sparking").size() == 2,
		"with the kit a person carries counted too")
	var renamed_placed = placed.keep("wand_of_sparking",
		{"id": "wand_of_stars", "name": {"default": "Wand of Stars"}})
	_check(renamed_placed["kept"] == "wand_of_stars" and renamed_placed["refusal"] == "",
		"renaming a record a place holds renames it")
	_check(str(placed.doc["regions"][0]["locations"][0]["spaces"][0]["provisions"][0]["id"])
		== "wand_of_stars", "and the provision that placed it follows the new tag")
	var kit = placed.doc["regions"][0]["locations"][0]["spaces"][0]["occupants"][0]
	_check(str(kit["provisions"][0]["id"]) == "wand_of_stars", "the person's kit among them")
	_check(placed.index_of("wand_of_sparking") < 0, "with nothing left under the old tag")
	var held_name = placed.keep("wand_of_stars",
		{"id": "arrow", "name": {"default": "Arrow"}})
	_check(held_name["refusal"].find("already used") >= 0
		and held_name["kept"] == "wand_of_stars",
		"and a rename onto a tag another record holds is refused")

	# The mark is said once per change
	marks = []
	session.set_modified(true)
	_check(marks == [true], "the mark is said when it is set")
	session.set_modified(true)
	_check(marks == [true], "and not said again when it is what it already was")
	session.set_modified(false)
	_check(marks == [true, false], "and said again when it is cleared")

	# Writing. The file's own fields are the tree's like everything else - the
	# module editor puts them there - so the test puts them where it would.
	session.doc["_notes"] = ["A note."]
	_check(session.save().ok, "the tree saves with the file's own fields")
	var written = api.load_path(PATH).doc
	_check(written["module"] == "items", "the module is the file's own name, made from it on the read")
	_check(written["_notes"] == ["A note."], "and its notes, one line each")
	_check(api.definitions_of(written).size() == 2, "and the records the tree held")
	_check(api.definitions_of(written)[1]["name"]["default"] == "Fletched Arrow",
		"including the edit, which is what the tree and not the file carried")

	# A caller reads the file back after a save - the wizard does, before it goes
	# on editing - because the revision and the document as read are then the
	# written file's rather than what this session remembered writing.
	_check(session.open(PATH), "the file reads back")
	_check(not session.modified, "and a file just read is not an edit")

	# A tree the document refuses is not written
	session.merge("broken", {"id": "broken", "name": {"default": "Broken"}, "stackable": "yes"})
	session.doc["_notes"] = ["A note."]
	var invalid = session.save()
	_check(not invalid.ok, "a tree the validator refuses is not written")
	_check(invalid.errors[0].find("stackable: not a bool") >= 0, "and the complaint is the validator's: "
		+ str(invalid.errors[0]))
	_check(api.definitions_of(api.load_path(PATH).doc).size() == 2, "with the file left as it was")
	session.remove("broken")

	# Another writer takes another section: both saves land, and the one that
	# names only what it changed is the one that can
	var other_regions = api.load_path(PATH).doc
	other_regions["regions"] = [_region()]
	_check(api.save_path(PATH, api.load_path(PATH).doc, api.revision_of(PATH), other_regions, ["regions"]).ok,
		"another writer writes the regions section")
	var mine = session.definition_for("wand_of_sparking").duplicate(true)
	mine["name"]["default"] = "Wand of Sparks"
	session.merge("wand_of_sparking", mine)
	session.doc["_notes"] = ["A note."]
	var merged_save = session.save()
	_check(merged_save.ok, "a save is not refused by another writer's section")
	_check(merged_save.merged, "and it reports that the file had moved")
	var both = api.load_path(PATH).doc
	_check(api.definitions_of(both)[0]["name"]["default"] == "Wand of Sparks",
		"this run's edit is written")
	_check(both["regions"].size() == 1, "and the other writer's section is kept")

	# The same section changed on both sides is a conflict, never a silent overwrite
	var other_items = api.load_path(PATH).doc
	api.definitions_of(other_items)[1]["name"]["default"] = "Their Arrow"
	_check(api.save_path(PATH, api.load_path(PATH).doc, api.revision_of(PATH), other_items, ["items"]).ok,
		"another writer writes the items section")
	session.merge("wand_of_sparking", mine)
	session.doc["_notes"] = ["A note."]
	var conflicted = session.save()
	_check(not conflicted.ok, "a save is refused when the section it edits changed under it")
	_check(conflicted.errors[0] == "conflict: section changed by another writer: items",
		"and the refusal names the section: " + str(conflicted.errors[0]))
	_check(api.definitions_of(api.load_path(PATH).doc)[1]["name"]["default"] == "Their Arrow",
		"the file keeps the other writer's record rather than being half written")

	# No document again
	session.clear()
	_check(session.path == "" and session.definitions().empty(), "clearing leaves the session with no file")
	_check(session.errors.empty() and not session.modified, "and nothing to report and nothing marked")

	# The creatures are the definitions one noun over: the same tree, the same
	# merge, removal and keep, and the same refusal when an occupant is placed from
	# one.
	var creature_doc = api.load_path(PATH).doc
	creature_doc["creatures"] = {"creature_definitions": [
		{"id": "guard", "name": {"default": "Town Guard"}}]}
	creature_doc["regions"] = [_creature_region()]
	_check(api.save_path(PATH, api.load_path(PATH).doc, api.revision_of(PATH), creature_doc,
		["creatures", "regions"]).ok, "a document with people and a place to stand saves")
	var folk = ItemSession.new()
	_check(folk.open(PATH), "a session reads a document with people")
	_check(folk.creatures().size() == 1 and folk.creature_index_of("guard") == 0,
		"and finds one by its tag")
	folk.merge_creature("guard", {"id": "guard", "name": {"default": "Sentry"}})
	_check(folk.creature_for("guard")["name"]["default"] == "Sentry",
		"merging a creature edits the tree")
	_check(folk.creature_place_refusal("guard", "remove").find("still place it") >= 0,
		"a creature an occupant places is refused to the caller")
	_check(folk.creature_place_refusal("ghost", "remove") == "", "and one nothing places is not")
	var kept_creature = folk.keep_creature("guard", {"id": "guard", "name": {"default": "Sentry"}})
	_check(kept_creature["kept"] == "guard" and kept_creature["refusal"] == "",
		"keeping a record under its own tag is that record")
	var renamed_creature = folk.keep_creature("guard",
		{"id": "sentinel", "name": {"default": "Sentry"}})
	_check(renamed_creature["kept"] == "sentinel" and renamed_creature["refusal"] == "",
		"renaming one an occupant places renames it")
	_check(str(folk.doc["regions"][0]["locations"][0]["spaces"][0]["occupants"][0]["creature"])
		== "sentinel", "and the occupant that placed it follows the new tag")
	var held_creature = folk.keep_creature("sentinel",
		{"id": "guard", "name": {"default": "Sentry"}})
	_check(held_creature["kept"] == "guard", "with the old tag free to be taken again")
	folk.merge_creature("crab", {"id": "crab", "name": {"default": "Crab"}})
	_check(folk.remove_creature("crab"), "a creature nothing places is removed")
	_check(not folk.remove_creature("crab"), "and removing it again says it was not there")

	# A document written before the section existed gains one at its first creature.
	_check(api.save_path(PATH, api.load_path(PATH).doc, api.revision_of(PATH),
		api.empty_document(), []).ok, "a document with no creatures is written")
	var bare = ItemSession.new()
	_check(bare.open(PATH) and not bare.doc.has("creatures"),
		"and reads back with no section")
	bare.merge_creature("first", {"id": "first", "name": {"default": "First"}})
	_check(bare.doc.has("creatures") and bare.creatures().size() == 1,
		"which the first creature makes")
	_check(bare.save().ok and api.creatures_of(api.load_path(PATH).doc).size() == 1,
		"and the save writes it")

	# The regions are the third section this class writes, with a gate of their
	# own: the regions window's save claims that section alone, so a fault in the
	# items is reported beside the write rather than refusing it, and a choice that
	# goes nowhere is refused in the document's own words.
	var places_doc = api.empty_document()
	api.definitions_of(places_doc).append(_wand())
	places_doc["regions"] = [_region()]
	_check(api.save_path(PLACES, api.empty_document(), "", places_doc,
		ItemDocument.SECTIONS).ok, "a document with a place is written")
	var region_session = ItemSession.new()
	_check(region_session.open(PLACES), "a session reads it")
	region_session.places_api.rename_place(region_session.doc, {"region": 0}, "Renamed Realm")
	var region_save = region_session.save_regions()
	_check(region_save.ok, "the regions save writes the section it owns")
	_check(api.load_path(PLACES).doc["regions"][0]["name"] == "Renamed Realm",
		"with the tree's edit read back from the file")
	_check(not region_session.modified, "and a written file is not an edit")
	region_session.places_api.set_options(region_session.doc, "River_001",
		[{"label": "Leave", "goto": "Ghost_000"}])
	var refused_regions = region_session.save_regions()
	_check(not refused_regions.ok, "a choice that goes nowhere refuses the regions save")
	_check(str(refused_regions.errors[0]).find("unknown space 'Ghost_000'") >= 0,
		"in the document's own words: " + str(refused_regions.errors[0]))
	_check(api.load_path(PLACES).doc["regions"][0]["locations"][0]["spaces"][0]["options"].empty(),
		"and the file is left with the choices it had")

	# The frame's own write - File > Save, a module change, quitting - is what
	# refuses a region fault this run introduced: the document as it was read is
	# compared with the tree as it stands, so a problem the file already had is
	# tolerated and one this run added is not. The regions window's own save is the
	# section's gate; this is the file's.
	var places_host = Node.new()
	ItemSession.hold(places_host, region_session)
	var fresh = ItemSession.flush(places_host, PLACES)
	_check(not fresh.empty(), "a run's own fault in the regions refuses the frame's write")
	_check(str(fresh[0]).find("unknown space 'Ghost_000'") >= 0,
		"naming the choice that goes nowhere")
	region_session.places_api.set_options(region_session.doc, "River_001", [])
	_check(ItemSession.flush(places_host, PLACES).empty(),
		"and with the fault taken out the write goes through")
	_check(api.load_path(PLACES).doc["regions"][0]["locations"][0]["spaces"][0]["options"].empty(),
		"leaving the file's choices as the tree has them")

	# A placement names a definition, and the reference is the items side's rule:
	# set_placed keeps it - the space window marks it rather than refusing it - and
	# the frame's write refuses it once this run is the one that put it there.
	region_session.places_api.set_placed(region_session.doc, "River_001",
		{"provisions": [{"id": "no_such_thing"}]})
	var placed_fresh = ItemSession.flush(places_host, PLACES)
	_check(not placed_fresh.empty(), "a placement this run broke refuses the frame's write too")
	_check(str(placed_fresh[0]).find("no_such_thing") >= 0,
		"naming the definition the module does not hold")
	_check(api.load_path(PLACES).doc["regions"][0]["locations"][0]["spaces"][0]["provisions"][0]["id"]
		== "wand_of_sparking", "and the file is left with the placements it had")
	places_host.free()

	# The frame keeps one session per file for the run: a window's merged work
	# outlives the window, and a module change or quitting writes every held file.
	var host = Node.new()
	var held_session = ItemSession.new()
	_check(held_session.open(PATH), "a file opens into a session the frame will hold")
	_check(ItemSession.find(host, PATH) == null, "a frame holding nothing finds no session")
	ItemSession.hold(host, held_session)
	_check(ItemSession.find(host, PATH) == held_session, "a held session is found by its path")
	held_session.clear()
	_check(ItemSession.find(host, PATH) == null,
		"a session that moved off the path stops answering for it")
	_check(held_session.open(PATH), "and the file opens again")
	ItemSession.hold(host, held_session)
	var before_flush = api.definitions_of(api.load_path(PATH).doc).size()
	held_session.merge("torch", _torch())
	_check(api.definitions_of(api.load_path(PATH).doc).size() == before_flush,
		"a merged record is not in the file until it is written")
	_check(ItemSession.flush(host).empty(), "a flush writes every held file")
	_check(api.definitions_of(api.load_path(PATH).doc).size() == before_flush + 1,
		"with the record the frame held")
	# A flush named for one file writes that one only: the app's File > Save is
	# aimed at the module the author is in, not at every file the run has read and
	# left, which the run's transition write is for.
	var other = ItemSession.new()
	_check(other.open(PLACED), "a second file opens into a session the run holds")
	other.doc["_notes"] = ["Not this file."]
	ItemSession.hold(host, other)
	_check(ItemSession.flush(host, PATH).empty(), "a flush named for one file writes it")
	_check(api.load_path(PLACED).doc["_notes"].empty(),
		"and leaves a file the run is not working in as it was")
	# A fault the file already had does not hold the run in it: the transition
	# writes this run's change and leaves the file's own problem reported.
	var faulty = api.empty_document()
	faulty["items"] = {"item_definitions": [
		{"id": "gem", "name": {"default": "Gem"},
			"aspects": {"container": {"slots": "four"}}}]}
	faulty["creatures"] = {"creature_definitions": [
		{"id": "guard", "name": {"default": "Guard"}}]}
	_check(api.write_path(FAULTY, {}, "", faulty, ["items", "creatures"]).ok,
		"a document with a fault in its items is written")
	var leaving = ItemSession.new()
	_check(leaving.open(FAULTY), "a session opens it")
	leaving.merge_creature("scout", {"id": "scout", "name": {"default": "Scout"}})
	ItemSession.hold(host, leaving)
	_check(ItemSession.flush(host).empty(),
		"a flush writes past the fault the file already had")
	var left = api.load_path(FAULTY).doc
	_check(left.has("creatures") and left["creatures"]["creature_definitions"].size() == 2,
		"including this run's creature")
	_check(not api.validate(left, true).empty(),
		"with the file's own fault still there rather than written away")
	host.free()

	print("--- %d failure(s) ---" % failures)
	if failures > 0:
		OS.exit_code = 1


func _on_modified_changed(mark: bool) -> void:
	marks.append(mark)


# A space that places the wand, for what the editor asks before a removal.
func _region() -> Dictionary:
	return {
		"name": "Realm of Tempestia",
		"description": "",
		"locations": [{
			"name": "Island of Sorrows",
			"description": "",
			"spaces": [{
				"id": "River_001",
				"action": "ShowText",
				"action_params": [],
				"text": "",
				"options": [],
				"start": true,
				"provisions": [{"id": "wand_of_sparking", "quantity": 1}],
			}],
		}],
	}


# A space with a person in it, for what the creature side asks before a removal
# or a rename.
func _creature_region() -> Dictionary:
	return {
		"name": "Realm",
		"locations": [{
			"name": "Island",
			"spaces": [{
				"id": "Shore",
				"action": "ShowText",
				"text": "",
				"occupants": [{"id": "guard_1", "creature": "guard"}],
			}],
		}],
	}


func _wand() -> Dictionary:
	return {
		"id": "wand_of_sparking",
		"system": "OPEND6",
		"name": {"default": "Wand of Sparking"},
		"stackable": false,
	}


func _arrow() -> Dictionary:
	return {
		"id": "arrow",
		"system": "OPEND6",
		"name": {"default": "Arrow"},
		"stackable": true,
	}


func _torch() -> Dictionary:
	return {
		"id": "torch",
		"system": "OPEND6",
		"name": {"default": "Torch"},
		"stackable": true,
	}


func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  " + label)
	else:
		failures += 1
		print("FAIL  " + label)
