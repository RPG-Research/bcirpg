#CONVERSATIONS TEST:
#	Headless test for the conversations section of a module document: the reader
#	every screen and validator asks what the document holds
#	(middleware/module/Conversations.gd), and the class that owns the section when
#	an author edits it (middleware/module/ConversationsDocument.gd) - creating a
#	conversation, renaming one with every reference that follows, removing one
#	nothing still names, writing an entry list, and the rules a save refuses.
#	Run: godot3 --no-window --path Main -s res://test_scripts/conversations_test.gd
#	Exits non-zero on failure.

extends MainLoop

const Conversations = preload("res://middleware/module/Conversations.gd")
const ConversationsDocument = preload("res://middleware/module/ConversationsDocument.gd")

var failures = 0


func _initialize() -> void:
	_run()


func _iteration(_delta: float) -> bool:
	return true


func _run() -> void:
	print("--- conversations test ---")
	_read()
	_write()
	_rules()
	print("--- %d failure(s) ---" % failures)
	if failures > 0:
		OS.exit_code = 1


# The reader: what the document holds and what an entry is called.
func _read() -> void:
	var doc = _doc()
	_check(_same(Conversations.resrefs(doc), ["dog_talk", "guard_talk"]),
		"the conversations are the section's definitions, in document order")
	_check(not Conversations.holds(doc, "") and not Conversations.holds(doc, "nobody"),
		"a document holds only conversations its section defines")
	var by_ref = {"conversations": {"conversation_definitions": []}}
	Conversations.definitions_of(by_ref).append({"id": "later", "entries": []})
	_check(Conversations.holds(by_ref, "later"),
		"definitions_of hands the array over by reference")
	_check(_same(Conversations.entry_ids(doc, "dog_talk"), ["e00", "e01", "e02"]),
		"a conversation's entries are read in document order")
	_check(str(Conversations.entry(doc, "dog_talk", "e01").get("text", ""))
		== "The dog is not saying.", "one entry is read by its id")
	_check(Conversations.entry(doc, "dog_talk", "nothing").empty()
		and Conversations.entry(doc, "nobody", "e00").empty(),
		"an entry the conversation does not hold is nothing")
	_check(str(Conversations.first_entry(doc, "dog_talk").get("id", "")) == "e00",
		"a conversation opens on its first entry")
	_check(Conversations.first_entry(doc, "nobody").empty(),
		"and one the document does not hold opens nowhere")
	_check(Conversations.entries(doc, "nobody").empty() and Conversations.resrefs({}).empty(),
		"a document with no conversations holds none")
	_check(Conversations.resrefs({"conversations": 3}).empty()
		and Conversations.resrefs({"conversations": {"conversation_definitions": [
			5, {"entries": []}]}}).empty(),
		"a section or record that is not what it should be is passed over, not read")

	_check(Conversations.entry_space_name("dog_talk", "e00") == "dog_talk_e00",
		"the name the game plays an entry under is the resref and the entry's own id")
	_check(Conversations.opening_line({"id": "e1", "text": "Woof.\nAnd a growl."}) == "Woof.",
		"an entry is called by its first line")
	_check(Conversations.opening_line({"id": "e1", "text": "  "}) == "e1",
		"an entry that says nothing is called by its id")
	_check(Conversations.opening_line({}) == "(no words)",
		"and one with no id either by a stand-in")
	var long = ""
	for i in range(70):
		long += "x"
	_check(Conversations.opening_line({"id": "e1", "text": long}).length() == 60
		and Conversations.opening_line({"id": "e1", "text": long}).ends_with("…"),
		"a line longer than the room a row has is cut, and says it was")
	_check(Conversations.opening_line({"id": "e1", "text": "Woof there"}, 6) == "Woof …",
		"against the longest line it is given")


# The writer: the ids it gives out, and the four moves the windows make.
func _write() -> void:
	var document = ConversationsDocument.new()
	var doc = _doc()

	_check(document.next_entry_id(doc, "dog_talk") == "e03",
		"the next entry id is one past the highest the conversation uses")
	_check(document.next_entry_id(doc, "untold") == "e00",
		"and starts at nothing for a conversation with no entries yet, an id "
		+ "another conversation holds being that conversation's own business")
	_check(document.next_entry_id(doc, "untold", ["e00", "e02"]) == "e01",
		"an id the window is still holding as a draft is passed over too")
	var taken = _doc()
	taken["regions"][0]["locations"][0]["spaces"].append({"id": "untold_e00"})
	_check(document.next_entry_id(taken, "untold") == "e01",
		"skipping one the game would play as a space's name, which an entry may not take")

	var fresh = {}
	_check(document.add_conversation(fresh, "brand_new")["ok"],
		"a conversation is added to a document that has none")
	_check(Conversations.holds(fresh, "brand_new")
		and _same(Conversations.entry_ids(fresh, "brand_new"), ["e00"]),
		"with one entry the moment it exists")
	var replies = Conversations.entries(fresh, "brand_new")[0].get("options")
	_check(typeof(replies) == TYPE_ARRAY and replies.size() == 1
		and str(replies[0].get("label", "")) != "" and not replies[0].has("goto"),
		"whose one reply ends the talk, so the dialogue can be left")
	_check(not Conversations.entries(fresh, "brand_new")[0].has("actions"),
		"and which states no action, a line saying its words and nothing else being "
		+ "what the game reads as ShowText")
	_check(document.errors(fresh).empty(), "the section the write made is a valid one")
	_check(not document.add_conversation(doc, "dog_talk")["ok"],
		"an id another conversation uses is refused")
	_check(not document.add_conversation(doc, "  ")["ok"], "and so is an empty one")

	var written = _doc()
	_check(document.set_entries(written, "dog_talk", _entries())["ok"],
		"a conversation's entries are written whole")
	_check(str(Conversations.entry(written, "dog_talk", "e01").get("text", ""))
		== "The dog is still not saying." and Conversations.entry(written, "dog_talk",
		"e02").empty(),
		"the document holds what was written, an entry nothing leads to taken out with it")

	var wrong = _entries()
	wrong[0]["options"].append({"label": "Into the guard's talk.",
		"goto": "guard_talk_e00"})
	_check(not document.set_entries(_doc(), "dog_talk", wrong)["ok"],
		"a reply leading into another conversation is refused: a reply names an id "
		+ "of its own talk, and the resref another talk would need is not one of them")

	var opened = _doc()
	opened["regions"][0]["locations"][0]["spaces"][0]["options"][0]["entry"] = "e02"
	_check(not document.set_entries(opened, "dog_talk", _entries())["ok"],
		"an entry a talk option opens on cannot be taken out")

	var doubled = _entries()
	doubled.append({"id": "e00", "text": "", "options": [{"label": "Farewell."}]})
	_check(not document.set_entries(_doc(), "dog_talk", doubled)["ok"],
		"two entries may not share an id")

	var on_space = _doc()
	on_space["regions"][0]["locations"][0]["spaces"].append({"id": "dog_talk_e03"})
	var played_there = _entries()
	played_there.append({"id": "e03", "text": "", "options": [{"label": "Farewell."}]})
	_check(not document.set_entries(on_space, "dog_talk", played_there)["ok"],
		"nor may an entry be played under a name one of the module's spaces has")

	var looks_like_one = _entries()
	looks_like_one.append({"id": "Scrub_001", "text": "", "options": [{"label": "Farewell."}]})
	_check(document.set_entries(_doc(), "dog_talk", looks_like_one)["ok"],
		"while an id that is a space's own is nothing to a conversation, the game "
		+ "playing it as dog_talk_Scrub_001")

	var removals = _doc()
	_check(not document.remove_conversation(removals, "dog_talk")["ok"],
		"a conversation a talk option offers cannot be removed")
	removals["regions"][0]["locations"][0]["spaces"][0]["options"].pop_front()
	removals["regions"][0]["locations"][0]["spaces"][2]["occupants"].pop_front()
	removals["creatures"]["creature_definitions"].pop_front()
	_check(document.remove_conversation(removals, "dog_talk")["ok"]
		and not Conversations.holds(removals, "dog_talk"),
		"and once nothing names it - no option, no person, no definition - it goes")
	_check(not document.remove_conversation(removals, "dog_talk")["ok"],
		"a second removal finds nothing")
	_check(document.remove_conversation(_doc(), "guard_talk")["ok"],
		"a conversation nothing names is removed")

	var renamed = _doc()
	_check(document.rename_conversation(renamed, "dog_talk", "bark_talk")["ok"],
		"a conversation is renamed")
	_check(Conversations.holds(renamed, "bark_talk")
		and not Conversations.holds(renamed, "dog_talk"), "under the new name")
	_check(_same(Conversations.entry_ids(renamed, "bark_talk"), ["e00", "e01", "e02"]),
		"with every entry id left exactly as it was, the ids being the "
		+ "conversation's own")
	var reply = Conversations.entry(renamed, "bark_talk", "e00")["options"][0]
	_check(str(reply.get("goto", "")) == "e01",
		"and a reply inside it untouched, its goto naming an id nothing moved")
	var talk = renamed["regions"][0]["locations"][0]["spaces"][0]["options"][0]
	_check(str(talk.get("conversation", "")) == "bark_talk"
		and str(talk.get("entry", "")) == "e01",
		"a talk option follows the resref it offers while the entry it opens on stays")
	var person = renamed["regions"][0]["locations"][0]["spaces"][2]["occupants"][0]
	_check(str(person.get("conversation", "")) == "bark_talk",
		"and so does the person who carries it")
	_check(str(renamed["creatures"]["creature_definitions"][0].get("conversation", ""))
		== "bark_talk", "and the creature definition behind the person")
	_check(not document.rename_conversation(_doc(), "dog_talk", "guard_talk")["ok"],
		"a name another conversation uses is refused")
	var clash = _doc()
	clash["regions"][0]["locations"][0]["spaces"].append({"id": "clash_e00"})
	_check(not document.rename_conversation(clash, "dog_talk", "clash")["ok"],
		"and so is one that would play an entry under a name a space already has")
	_check(Conversations.holds(clash, "dog_talk") and not Conversations.holds(clash, "clash"),
		"the document left as it was rather than half renamed")
	var twinned = _doc()
	twinned["conversations"]["conversation_definitions"].append(
		{"id": "bark", "entries": [{"id": "talk_e00", "text": "", "options": []}]})
	_check(not document.rename_conversation(twinned, "dog_talk", "bark_talk")["ok"],
		"nor one that would play an entry under another conversation's entry's name")
	_check(document.rename_conversation(_doc(), "dog_talk", "dog_talk")["ok"],
		"renaming to the name it has is no change")


# The rules: what errors refuses and what report wishes.
func _rules() -> void:
	var document = ConversationsDocument.new()
	var doc = _doc()
	_check(document.errors(doc).empty(),
		"a document whose conversations are sound has nothing to refuse, two "
		+ "conversations holding an entry id of the same name and all")

	var named = _doc()
	named["regions"][0]["locations"][0]["spaces"].append({"id": "dog_talk_e00"})
	_check(_has(document.errors(named), "'dog_talk_e00' is already a space id"),
		"an entry the game would play under a space's name is refused, and told "
		+ "the name it would have taken")
	var twinned = _doc()
	twinned["conversations"]["conversation_definitions"].append(
		{"id": "dog", "entries": [{"id": "talk_e00", "text": "", "options": []}]})
	_check(_has(document.errors(twinned), "already another conversation's entry"),
		"and so is one whose played name is another conversation's entry's")

	var doubled = _doc()
	doubled["conversations"]["conversation_definitions"].append({"id": "dog_talk", "entries": []})
	_check(_has(document.errors(doubled), "duplicate conversation id"),
		"two conversations may not share an id")

	var field = _doc()
	field["conversations"]["conversation_definitions"][0]["entries"][0]["options"].append(
		{"label": "Nowhere.", "destination": "Scrub_001"})
	_check(_has(document.errors(field), "not an option field"),
		"a reply knows only a label, a goto and a requires")

	var wound = _doc()
	wound["conversations"]["conversation_definitions"][0]["entries"][0]["action_params"] = ["MetDog"]
	_check(_has(document.errors(wound), "SetFlag requires 2 parameters"),
		"an entry's action is held to the rules a space's is")

	var missed = _doc()
	var missed_entry = missed["conversations"]["conversation_definitions"][0]["entries"][0]
	missed_entry["options"][0]["goto"] = "guard_talk_e00"
	_check(_has(document.errors(missed), "names no entry of this conversation"),
		"a reply leads only within its own conversation or to a space of the module, "
		+ "the spelling another talk's entry has in an older document naming nothing here")

	# A reply may name a space of the module as well as an entry of its own talk:
	#	naming a space ends the talk and the play arrives there, which is how a
	#	reply whose words take the player along with somebody is written
	#	(ModuleSchemas.md §3).
	var away = _doc()
	away["conversations"]["conversation_definitions"][0]["entries"][1]["options"].append(
		{"label": "Follow the dog.", "goto": "Scrub_001"})
	_check(not _has(document.errors(away), "names no entry of this conversation"),
		"a reply may name a space of the module, wherever in it the space stands")

	# A conversation may be offered from more than one location: the game gives
	# each room offering it its own copy of the entries, named so that no two
	# copies share an id (ModuleDocument._build_location).
	var twice = _doc()
	twice["regions"][0]["locations"].append({"name": "Camp", "spaces": [
		{"id": "Camp_000", "options": [
			{"label": "The dog again.", "conversation": "dog_talk"}]}]})
	_check(not _has(document.errors(twice), "offered from another location"),
		"a conversation offered from two locations is sound")

	var shape = {"conversations": {"conversation_definitions": 3}}
	_check(_has(document.errors(shape), "missing or not an array"),
		"a section that is not the schema's is refused")

	var problems = document.report(doc)
	_check(problems["errors"].empty() and problems["warnings"].size() == 3,
		"a sound document reports no errors and the three wishes it has")
	_check(_has(problems["warnings"], "no reply leads here")
		and _has(problems["warnings"], "no way out")
		and _has(problems["warnings"], "nothing in the module offers this conversation"),
		"each said in its own words")

	var path = "user://conversations_test_module.json"
	var dir = Directory.new()
	if dir.file_exists(path):
		dir.remove(path)
	var refused = document.save_path(path, {}, "", field)
	_check(not refused["ok"] and not dir.file_exists(path),
		"a document whose conversations would not load is not written")

	var base = _doc()
	var text = JSON.print(base, "  ")
	var file = File.new()
	file.open(path, File.WRITE)
	file.store_string(text)
	file.close()
	var revision = text.md5_text()
	var edited = base.duplicate(true)
	document.add_conversation(edited, "extra_talk")
	var saved = document.save_path(path, base, revision, edited)
	_check(saved["ok"] and not saved["merged"],
		"a document is saved at the revision it was read at")
	_check(typeof(saved["problems"]) == TYPE_ARRAY,
		"with the rest of the module's problems told separately")
	file.open(path, File.READ)
	var held = JSON.parse(file.get_as_text()).result
	file.close()
	_check(Conversations.holds(held, "extra_talk"), "and the file holds the conversation")

	var other = base.duplicate(true)
	other["items"]["item_definitions"].append({"id": "rope", "name": "Rope"})
	file.open(path, File.WRITE)
	file.store_string(JSON.print(other, "  "))
	file.close()
	var merge_doc = base.duplicate(true)
	document.add_conversation(merge_doc, "extra_talk")
	var merged = document.save_path(path, base, revision, merge_doc)
	_check(merged["ok"] and merged["merged"],
		"a save from a stale revision merges when the other writer changed another section")
	file.open(path, File.READ)
	held = JSON.parse(file.get_as_text()).result
	file.close()
	_check(Conversations.holds(held, "extra_talk")
		and held["items"]["item_definitions"].size() == 1,
		"keeping the other writer's items and this writer's conversations")
	dir.remove(path)


# One location holding a talk option, an ordinary space, and a person who carries
# the conversation; a creature definition behind the person; two dialogues, one of
# them offered, one nothing offers and whose one entry has no reply. The two
# conversations' entries share the id `e00`: an entry's id is its conversation's
# own, and what may not be shared is the name the game builds from it.
func _doc() -> Dictionary:
	return {
		"items": {"item_definitions": []},
		"creatures": {"creature_definitions": [
			{"id": "dog", "name": "Dog", "conversation": "dog_talk"},
			{"id": "guard", "name": "Guard"},
		]},
		"conversations": {"conversation_definitions": [
			{"id": "dog_talk", "entries": [
				{"id": "e00", "text": "Woof.\nAnd a growl.", "action": "SetFlag",
					"action_params": ["MetDog", "1"], "options": [
						{"label": "Who are you?", "goto": "e01"},
						{"label": "Farewell."}]},
				{"id": "e01", "text": "The dog is not saying.",
					"options": [{"label": "Farewell."}]},
				{"id": "e02", "text": "An orphan entry.",
					"options": [{"label": "Farewell."}]},
			]},
			{"id": "guard_talk", "entries": [
				{"id": "e00", "text": "", "options": []},
			]},
		]},
		"regions": [
			{"name": "Realm", "locations": [
				{"name": "Scrub", "spaces": [
					{"id": "Scrub_000", "options": [
						{"label": "Talk to the dog.", "conversation": "dog_talk",
							"entry": "e01"},
						{"label": "Walk on.", "goto": "Scrub_001"},
					]},
					{"id": "Scrub_001", "options": [{"label": "Back.", "goto": "Scrub_000"}]},
					{"id": "Scrub_002", "occupants": [
						{"creature": "dog", "conversation": "dog_talk"}]},
				]},
			]},
		],
	}


# dog_talk's entries with a line changed and its orphan taken out: what a window
# hands set_entries.
func _entries() -> Array:
	return [
		{"id": "e00", "text": "Woof.", "action": "SetFlag",
			"action_params": ["MetDog", "1"], "options": [
				{"label": "Who are you?", "goto": "e01"},
				{"label": "Farewell."}]},
		{"id": "e01", "text": "The dog is still not saying.",
			"options": [{"label": "Farewell."}]},
	]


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
