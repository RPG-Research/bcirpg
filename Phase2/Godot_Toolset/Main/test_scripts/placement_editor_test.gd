#PLACEMENT EDITOR TEST:
#	Checks the window one person or thing a space holds is typed in - the one a row
#	of a space's People or Things list opens, and the one a holdings row of the
#	module tree opens. A person is read into it by tag, creature, name, conversation
#	and kit; a thing by item, quantity, whether a player may pick it up, and
#	contents. The window edits the very record
#	the session's tree holds, in place, so keeping a draft is the tree's change and
#	File > Save writes it; what the document refuses is refused here in its own
#	words and the record is left as it was. What a record says is not found by its
#	index but by identity, so a sibling added or removed above it moves the path
#	without moving the window, and a record the tree no longer holds closes it.
#	A record just made by Add is taken out again when it is closed unwritten, and
#	File > Save's merge asks every window first for the same reason. The doors a
#	picker's Open raises - a conversation's first space, an item definition - are
#	followed to the windows they open. The window is opened here the way both doors
#	open it, with the session in hand and, for the module tree's door, with none.
#	Run: godot3 --no-window --path Main res://test_scripts/placement_editor_test.tscn

extends Node

const PLACEMENT = preload("res://screens/regions_editor/placement_editor.tscn")
const PlaceEditor = preload("res://screens/regions_editor/place_editor.gd")
const PANEL = preload("res://user_interface/PersistentWindow.tscn")
const ItemSession = preload("res://middleware/items/ItemSession.gd")
const WindowOpener = preload("res://user_interface/window_opener.gd")

const PLACE_SCENE := "res://screens/regions_editor/place_editor.tscn"
const PLACEMENT_SCENE := "res://screens/regions_editor/placement_editor.tscn"
const ITEM_SCENE := "res://screens/wizards/item_creation/item_description.tscn"
const TALK_SCENE := "res://screens/conversations_editor/conversation_editor.tscn"

var failures = 0

var home = ""
var path = ""
var bad = ""


func _ready() -> void:
	print("--- placement editor test ---")
	var dirs = Directory.new()
	dirs.make_dir_recursive("user://placement_editor_test")
	home = ProjectSettings.globalize_path("user://placement_editor_test").rstrip("/")
	# A run keeps its own remembered module and settings, so it never reads or
	# writes the author's.
	CurrentModule.settings_path = "user://placement_editor_test/toolset.cfg"
	dirs.remove(CurrentModule.settings_path)
	CurrentModule.start([])
	UiScale.settings_path = "user://placement_editor_test/ui_scale.cfg"
	dirs.remove(UiScale.settings_path)
	UiScale.start()

	path = home + "/Module_P.json"
	bad = home + "/Bad.json"
	_write_json(path, _placed_module())
	_write_text(bad, "{ not json")

	CurrentModule.open(path)
	var host = Control.new()
	host.rect_size = Vector2(1400, 900)
	add_child(host)
	var session = ItemSession.new()
	_check(session.open(path), "the fixture reads")
	var space = session.doc["regions"][0]["locations"][0]["spaces"][0]

	# ============================================================
	# Naming a placement
	# ============================================================
	var person_address = {"region": 0, "location": 0, "space": 0,
		"path": ["occupants", 0]}
	var kit_address = {"region": 0, "location": 0, "space": 0,
		"path": ["occupants", 0, "provisions", 0]}
	var quiver_address = {"region": 0, "location": 0, "space": 0,
		"path": ["provisions", 0]}
	_check(PlaceEditor.placement_key("person", person_address, session.doc)
		== "person:space:Realm/Island/Boat_000/Guard_01",
		"a person is keyed by the tag the module places them under")
	_check(PlaceEditor.placement_title("person", person_address, session.doc)
		== "Person - Guard_01", "and titled by it")
	_check(PlaceEditor.placement_key("thing", kit_address, session.doc)
		== "thing:space:Realm/Island/Boat_000/occupants.0.provisions.0",
		"a thing is keyed by its path, since two arrows are the same arrow")
	_check(PlaceEditor.placement_title("thing", kit_address, session.doc)
		== "Thing - sword", "and titled by the item it names")
	# A person with no tag is keyed by the path that stands in for one, and titled
	# as the blank it is, rather than by an empty string.
	var born_address = {"region": 0, "location": 0, "space": 0,
		"path": ["occupants", 0]}
	var unborn = _placed_module()
	unborn["regions"][0]["locations"][0]["spaces"][0]["occupants"] = [{}]
	unborn["regions"][0]["locations"][0]["spaces"][0]["provisions"] = [{}]
	_check(PlaceEditor.placement_key("person", born_address, unborn)
		== "person:space:Realm/Island/Boat_000/at.occupants.0",
		"a person not yet tagged is keyed by where they stand")
	_check(PlaceEditor.placement_title("person", born_address, unborn)
		== "Person - (no tag)", "and titled the blank they are")
	_check(PlaceEditor.placement_title("thing", quiver_address, unborn)
		== "Thing - (no item)", "as a thing naming nothing is")
	_check(PlaceEditor.open_placement(null, session, "person", person_address) == null,
		"a door with no host opens nothing")

	# ============================================================
	# Reading a person
	# ============================================================
	var person = _placement(host, "person", person_address, session)
	_check(person.get_parent().window_title() == "Person - Guard_01",
		"a person's window is titled by the tag")
	_check(person.status_label.text == "Editing Guard_01",
		"and its bar says what it is on, and nothing more")
	_check(not person.has_draft(), "a window just filled holds no draft")
	_check(not person.modified_label.visible, "and nothing modified")
	_check(person.get_meta(ItemSession.SESSION_META) == session,
		"the window holds the session it was handed")
	_check(person.get_meta(WindowOpener.KEY_META)
		== PlaceEditor.placement_key("person", person_address, session.doc),
		"and answers to the key its row asks it by")
	_check(_typed(person.form, "Tag") == "Guard_01", "the tag the module places them under")
	_check(person.form.creature_picker["picker"].text == "guardbody",
		"the creature definition they were placed from")
	_check(_typed(person.form, "Name") == "Guard", "the words the placement carries")
	_check(person.form.conversation_picker["picker"].text == "guardtalk",
		"and the conversation they carry")
	_check(not person.form.creature_picker["mark"].visible
		and not person.form.conversation_picker["mark"].visible,
		"with nothing marked for being outside the module")
	_check(not person.form.creature_picker["open"].disabled
		and not person.form.conversation_picker["open"].disabled,
		"and somewhere to go from each")
	var kit = person.form.placement_tables[0]
	_check(kit["kind"] == "thing" and kit["count"].text == "1",
		"their kit is a list of things, counting what it holds")
	_check(_table_texts(kit["table"]) == [["sword", "1"]],
		"with the thing they start holding, and how many")
	_check(not kit["empty"].visible and not kit["edit"].disabled,
		"and Edit standing ready with a row to edit")

	# ============================================================
	# Reading a thing
	# ============================================================
	var quiver = _placement(host, "thing", quiver_address, session)
	_check(quiver.get_parent().window_title() == "Thing - quiver",
		"a thing's window is titled by the item it names")
	_check(quiver.form.item_picker["picker"].text == "quiver", "showing that item")
	_check(_typed(quiver.form, "Quantity") == "",
		"and saying nothing where the file gives no quantity")
	var inside = quiver.form.placement_tables[0]
	_check(inside["kind"] == "thing" and inside["count"].text == "1",
		"with what it holds listed below it")
	_check(_table_texts(inside["table"]) == [["arrow", "10"]],
		"the arrow inside it, and how many")
	var arrow = _placement(host, "thing", {"region": 0, "location": 0, "space": 0,
		"path": ["provisions", 0, "contents", 0]}, session)
	_check(_typed(arrow.form, "Quantity") == "10",
		"a thing's own window shows the quantity the file gives it")
	arrow.close_now()
	yield(get_tree(), "idle_frame")

	# ============================================================
	# Typing, keeping and dropping
	# ============================================================
	_type(person.form, "Name", "The guard")
	_check(person.has_draft(), "typing holds a draft")
	_check(session.modified, "and marks the file's tree modified")
	_check(person.modified_label.visible, "with the mark on the window's own bar")
	_check(person.status_label.text == "Guard_01 - not kept yet",
		"and the bar saying it is not kept yet")
	_check(person.keep_draft().empty(), "keeping it takes the words")
	_check(str(space["occupants"][0]["name"]) == "The guard",
		"the tree holds what was typed")
	_check(str(space["occupants"][0]["creature"]) == "guardbody"
		and str(space["occupants"][0]["conversation"]) == "guardtalk",
		"with the fields the form did not change as they were")
	_check(not person.has_draft() and not person.status_label.text.ends_with("not kept yet"),
		"and the window holds no draft after keeping it")
	# A tag typed over is the record's new name, and the key follows it.
	_type(person.form, "Tag", "Guard_02")
	_check(person.keep_draft().empty(), "a tag typed over is kept")
	_check(str(space["occupants"][0]["id"]) == "Guard_02", "the person is placed under it")
	_check(person.get_parent().window_title() == "Person - Guard_02",
		"and the window is retitled")
	_check(person.get_meta(WindowOpener.KEY_META)
		== "person:space:Realm/Island/Boat_000/Guard_02",
		"and answers to the key the tag now makes")

	# A quantity that is not a whole number is refused where the document refuses
	# it, and the record is left as it was rather than half-written.
	_type(quiver.form, "Quantity", "many")
	_check(quiver.has_draft(), "a quantity typed in holds a draft")
	var refused = quiver.keep_draft()
	_check(not refused.empty(), "a quantity that is not a number is refused")
	_check(not refused.empty() and str(refused[0]).find("quantity") >= 0,
		"in the document's own words, naming the field")
	_check(not space["provisions"][0].has("quantity"),
		"and the record is left as the file had it")
	_check(quiver.has_draft(), "with the window still holding the typing to correct")
	quiver.close_now()
	yield(get_tree(), "idle_frame")
	_check(not space["provisions"][0].has("quantity"),
		"closing it without correcting drops the typing")

	# A draft dropped on close is the record put back, not the tree given what was
	# typed.
	var typed_arrow = _placement(host, "thing", {"region": 0, "location": 0, "space": 0,
		"path": ["provisions", 0, "contents", 0]}, session)
	_type(typed_arrow.form, "Quantity", "5")
	typed_arrow.close_now()
	yield(get_tree(), "idle_frame")
	_check(int(space["provisions"][0]["contents"][0]["quantity"]) == 10,
		"closing a window without keeping puts the record back as the file had it")

	# ============================================================
	# Whether a player may pick it up
	# ============================================================
	# The file says nothing, so the box stands unticked and the key is not in the
	# record: a module that states nothing says the thing stands where it is.
	var carryable = _placement(host, "thing", {"region": 0, "location": 0, "space": 0,
		"path": ["provisions", 0]}, session)
	_check(not _ticked(carryable.form, "Takeable"),
		"a thing the file says nothing about is not the player's to pick up")
	_tick(carryable.form, "Takeable", true)
	_check(carryable.has_draft(), "ticking the box holds a draft")
	_check(carryable.keep_draft().empty(), "keeping it is no refusal")
	_check(space["provisions"][0].get("takeable") == true,
		"and the record says the player may carry it off")
	_check(carryable.form.item_picker["picker"].text == "quiver",
		"with the item it names left as it was")
	_tick(carryable.form, "Takeable", false)
	_check(carryable.keep_draft().empty(), "unticking it is kept too")
	_check(not space["provisions"][0].has("takeable"),
		"and the key is taken out of the record rather than written false")
	_check(str(space["provisions"][0].get("note", "")) == "kept",
		"with the fields this form does not draw left as the file had them")
	carryable.close_now()
	yield(get_tree(), "idle_frame")

	# ============================================================
	# A record Add just made
	# ============================================================
	space["occupants"].append({})
	var unwritten = _placement(host, "person", {"region": 0, "location": 0, "space": 0,
		"path": ["occupants", 1]}, session, true)
	_check(not unwritten.has_draft(), "a record just made holds no draft until it is typed in")
	_check(unwritten.keep_draft().empty(), "and keeping it unwritten is no refusal")
	_check(space["occupants"].size() == 1,
		"the record is taken out again rather than written empty")
	unwritten.close_now()
	yield(get_tree(), "idle_frame")

	# A record the author did write in, but that the document refuses, stays in the
	# tree only while its window is open: closing it drops what Add made.
	space["occupants"].append({})
	var nameless = _placement(host, "person", {"region": 0, "location": 0, "space": 0,
		"path": ["occupants", 1]}, session, true)
	_type(nameless.form, "Tag", "Nameless")
	var no_creature = nameless.keep_draft()
	_check(not no_creature.empty() and str(no_creature[0]).find("creature") >= 0,
		"a person placed without a creature is refused")
	_check(nameless.has_draft(), "with the window still holding what was typed")
	_check(space["occupants"].size() == 2,
		"and the record still in the tree while its window corrects it")
	nameless.close_now()
	yield(get_tree(), "idle_frame")
	_check(space["occupants"].size() == 1,
		"closing it drops the record Add made, leaving the space as it was")

	# File > Save's merge asks every window first, so pressing Add person and
	# saving does not write a person nothing was written in.
	space["occupants"].append({})
	var waiting = _placement(host, "person", {"region": 0, "location": 0, "space": 0,
		"path": ["occupants", 1]}, session, true)
	var merged = ItemSession.merge_open_windows(host)
	_check(merged.empty(), "File > Save's merge finds nothing to refuse")
	_check(space["occupants"].size() == 1,
		"and takes the unwritten record out before the file is written")
	waiting.close_now()
	yield(get_tree(), "idle_frame")

	# ============================================================
	# A record the tree moves, or no longer holds
	# ============================================================
	var held_quiver = _placement(host, "thing", quiver_address, session)
	space["provisions"].insert(0, {"id": "shield"})
	session.emit_signal("regions_changed", "Boat_000")
	yield(get_tree(), "idle_frame")
	_check(held_quiver.path == ["provisions", 1],
		"a sibling added above moves the path, not the window")
	_check(held_quiver.form.item_picker["picker"].text == "quiver",
		"and the window still shows the record it was opened on")
	_check(held_quiver.get_meta(WindowOpener.KEY_META)
		== "thing:space:Realm/Island/Boat_000/provisions.1",
		"answering to the key where the record now stands")
	_check(held_quiver.status_label.text == "Editing quiver",
		"with nothing to settle, since it holds no draft")
	# A record removed in another window closes the one that was on it.
	space["provisions"].remove(1)
	session.emit_signal("regions_changed", "Boat_000")
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	_check(not is_instance_valid(held_quiver),
		"a record the tree no longer holds closes its window")
	space["provisions"].remove(0)
	session.emit_signal("regions_changed", "Boat_000")
	yield(get_tree(), "idle_frame")

	# A window asked for the record it already holds keeps the author's typing
	# rather than filling the form again over it.
	var standing = _placement(host, "person", person_address, session)
	_type(standing.form, "Name", "Typed")
	standing.show_placement("person", person_address, session)
	_check(_typed(standing.form, "Name") == "Typed",
		"asking for the record this window already holds leaves the typing as it is")
	_check(standing.has_draft(), "with the draft still the window's to keep")
	standing.close_now()
	yield(get_tree(), "idle_frame")

	# A path that names no record - a stale row - closes the window rather than
	# opening on nothing.
	space["provisions"].append({"id": "shield"})
	session.emit_signal("regions_changed", "Boat_000")
	yield(get_tree(), "idle_frame")
	var fresh = _placement(host, "thing", {"region": 0, "location": 0, "space": 0,
		"path": ["provisions", 0]}, session)
	_check(fresh.get_parent().window_title() == "Thing - shield",
		"an address that names a record opens the window on it")
	var stale = _placement(host, "thing", {"region": 0, "location": 0, "space": 0,
		"path": ["provisions", 99]}, session)
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	_check(not is_instance_valid(stale),
		"and an address that names none closes the window")
	fresh.close_now()
	_close_all(host)
	yield(get_tree(), "idle_frame")

	# ============================================================
	# What a placement holds
	# ============================================================
	person = _placement(host, "person", person_address, session)
	person.form.placement_tables[0]["add"].emit_signal("pressed")
	yield(get_tree(), "idle_frame")
	var kit_key = PlaceEditor.placement_key("thing",
		{"region": 0, "location": 0, "space": 0,
			"path": ["occupants", 0, "provisions", 1]}, session.doc)
	var kit_panel = WindowOpener.find_scene(host, PLACEMENT_SCENE, kit_key)
	_check(kit_panel != null, "Add thing in a person's kit opens the new thing's own window")
	var coin = kit_panel.get_node("placement_editor") if kit_panel != null else null
	_check(coin != null and coin.created, "with the record Add made marked as its own to drop")
	_pick(coin.form.item_picker, "coin")
	_check(coin.keep_draft().empty(), "the thing picked there is kept")
	_check(str(space["occupants"][0]["provisions"][1]["id"]) == "coin",
		"and the person's kit holds what was put in it")
	_check(str(space["occupants"][0]["provisions"][0]["id"]) == "sword",
		"beside what the kit already held")
	coin.close_now()
	yield(get_tree(), "idle_frame")
	person.close_now()
	yield(get_tree(), "idle_frame")

	# ============================================================
	# Doors to other records
	# ============================================================
	person = _placement(host, "person", person_address, session)
	person.form.conversation_picker["open"].emit_signal("pressed")
	var talk = WindowOpener.find_scene(host, TALK_SCENE, "conversation:guardtalk")
	_check(talk != null, "a conversation's Open raises the conversation's window")
	_check(talk != null and talk.window_title() == "Conversation - guardtalk",
		"titled for the conversation it is on")
	person.close_now()
	yield(get_tree(), "idle_frame")

	# The thing standing in the space now is the shield the section above left
	# there; its Open raises that definition's window.
	var standing_thing = _placement(host, "thing", quiver_address, session)
	standing_thing.form.item_picker["open"].emit_signal("pressed")
	var definition = WindowOpener.find_scene(host, ITEM_SCENE, "shield")
	_check(definition != null and definition.window_title() == "Item - shield",
		"a thing's Open raises the item window on the definition it names")
	_close_all(host)
	yield(get_tree(), "idle_frame")

	# ============================================================
	# No module, and a file that cannot be read
	# ============================================================
	var empty_host = Control.new()
	empty_host.rect_size = Vector2(1400, 900)
	add_child(empty_host)
	CurrentModule.close(false)
	var blank = _placement(empty_host, "person", person_address)
	_check(blank.status_label.text.find("No module open") == 0,
		"with no module the bar says no module is open")
	_check(blank.status_label.text.find("File > Open module") >= 0,
		"and where to open one")
	_check(_typed(blank.form, "Tag") == "", "with nothing drawn from one")
	blank.close_now()
	yield(get_tree(), "idle_frame")

	CurrentModule.open(bad)
	var unreadable = _placement(empty_host, "person", person_address)
	_check(unreadable.status_label.text.find("Not loaded:") == 0,
		"a file that cannot be read is refused in the reader's own words")
	unreadable.close_now()
	yield(get_tree(), "idle_frame")

	print("--- %d failure(s) ---" % failures)
	if failures > 0:
		OS.exit_code = 1
	get_tree().quit()


# A placement window in a panel of its own, opened the way both doors open it: a
# row of a space's list hands it the session, the module tree's row hands it none.
func _placement(host: Node, kind: String, address: Dictionary, held = null,
		added := false):
	var panel = PANEL.instance()
	host.add_child(panel)
	var content = PLACEMENT.instance()
	panel.add_child(content)
	content.show_placement(kind, address, held, added)
	return content


func _close_all(host: Node) -> void:
	for scene in [PLACE_SCENE, PLACEMENT_SCENE]:
		for content in WindowOpener.all_scenes(host, scene):
			if content.has_method("close_now"):
				content.close_now()


# Typing into a field the way a hand does: setting a widget's text from code says
# nothing to the form, so the signal the author's keystroke sends is sent too.
func _type(form: Node, name: String, text: String) -> void:
	var widget = _widget(form, name)
	if widget == null:
		return
	widget.text = text
	widget.emit_signal("text_changed", text)


# A definition picked in a placement's menu, the way its own menu picks one. The
# form keeps a picker's row rather than the button itself, so either is taken.
func _pick(picker_data, id: String) -> void:
	var picker = picker_data["picker"] if typeof(picker_data) == TYPE_DICTIONARY else picker_data
	var popup = picker.get_popup()
	for index in range(popup.get_item_count()):
		if str(popup.get_item_metadata(index)) == id:
			popup.emit_signal("id_pressed", index)
			return


# What a table says, row by row at any depth, as [name, contents].
func _table_texts(table: Node) -> Array:
	var texts = []
	if table == null or table.get_root() == null:
		return texts
	var row = table.get_root().get_children()
	while row != null:
		_gather_table_texts(row, texts)
		row = row.get_next()
	return texts


func _gather_table_texts(row, texts: Array) -> void:
	texts.append([row.get_text(0), row.get_text(1)])
	var child = row.get_children()
	while child != null:
		_gather_table_texts(child, texts)
		child = child.get_next()


# The widget a field row holds, by the field's own name.
func _widget(form: Node, name: String):
	for row in form.get_children():
		if not (row is HBoxContainer):
			continue
		var children = row.get_children()
		if children.size() < 2 or not (children[0] is Label) or children[0].text != name:
			continue
		return children[1]
	return null


func _typed(form: Node, name: String) -> String:
	var widget = _widget(form, name)
	if widget == null:
		return ""
	var text = widget.get("text")
	return "" if text == null else str(text)


func _ticked(form: Node, name: String) -> bool:
	var widget = _widget(form, name)
	return widget != null and widget is CheckBox and widget.pressed


# Set a box the way a click would: Godot 3.5's set_pressed reports the change
# itself, so the form hears it without a signal being sent from here.
func _tick(form: Node, name: String, on: bool) -> void:
	var widget = _widget(form, name)
	if widget == null or not (widget is CheckBox):
		return
	widget.pressed = on


# ============================================================
# The fixture
# ============================================================

# A module holding the definitions a placement may name: a person standing in the
# first space holding a sword, a quiver with an arrow inside it standing beside
# them, and the conversation the person's dialogue is defined by.
func _placed_module() -> Dictionary:
	return {
		"version": "module-schema-draft-1",
		"module": "Module_P",
		"system": "OPEND6",
		"_notes": [],
		"conversations": {"conversation_definitions": [
			{"id": "guardtalk", "entries": [
				{"id": "guardtalk_e00", "text": "The guard looks up.",
					"options": [{"label": "Farewell."}]},
			]},
		]},
		"regions": [
			{"name": "Realm", "description": "A sea", "locations": [
				{"name": "Island", "description": "", "spaces": [
					{
						"id": "Boat_000", "action": "ShowText", "action_params": [],
						"text": "The game begins.", "options": [],
						"start": true,
						"occupants": [
							{"id": "Guard_01", "creature": "guardbody", "name": "Guard",
								"conversation": "guardtalk",
								"provisions": [{"id": "sword", "quantity": 1}]}],
						"provisions": [
							{"id": "quiver", "note": "kept",
								"contents": [{"id": "arrow", "quantity": 10}]}],
					},
				]},
			]},
		],
		"items": {"item_definitions": [
			{"id": "sword", "name": {"default": "Sword"}},
			{"id": "quiver", "name": {"default": "Quiver"}},
			{"id": "arrow", "name": {"default": "Arrow"}},
			{"id": "coin", "name": {"default": "Coin"}},
			{"id": "shield", "name": {"default": "Shield"}},
		]},
		"creatures": {"creature_definitions": [
			{"id": "guardbody", "name": {"default": "Guard"}},
		]},
	}


func _write_json(path: String, doc: Dictionary) -> void:
	_write_text(path, JSON.print(doc, "  "))


func _write_text(path: String, text: String) -> void:
	var file = File.new()
	file.open(path, File.WRITE)
	file.store_string(text)
	file.close()


func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  " + label)
	else:
		failures += 1
		print("FAIL  " + label)
