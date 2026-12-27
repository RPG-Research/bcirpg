#CONVERSATIONS EDITOR TEST:
#	The two windows a module's conversations are edited in: the list of them
#	(screens/conversations_editor/conversations_editor.gd) and the window on one
#	conversation (conversation_editor.gd). Checks that the list draws a row per
#	record from the conversations section, that Edit and a double-click are doors
#	into the record rather than forms, that Add makes a playable record and opens
#	it, that Rename moves every reference with the name - the replies inside the
#	conversation, a talk choice and a person - and that Remove is refused while
#	something still names the record; that the conversation window fills its form
#	from an entry, keeps what is typed into the tree (set_entries) rather than the
#	file, adds and removes entries and replies, refuses a reply that leads
#	nowhere, follows a rename onto its own key and title, and closes when the
#	record is taken away under it; and that the list's Save writes the entries its
#	conversation windows held, asks before closing with them, and refuses a file
#	whose conversations are broken.
#	Run: godot3 --no-window --path Main res://test_scripts/conversations_editor_test.tscn

extends Node

const LIST = preload("res://screens/conversations_editor/conversations_editor.tscn")
const ConversationEditor = preload("res://screens/conversations_editor/conversation_editor.gd")
const PANEL = preload("res://user_interface/PersistentWindow.tscn")
const ItemDocument = preload("res://middleware/items/ItemDocument.gd")
const ItemSession = preload("res://middleware/items/ItemSession.gd")
const Conversations = preload("res://middleware/module/Conversations.gd")
const WindowOpener = preload("res://user_interface/window_opener.gd")
const ConditionField = preload("res://user_interface/condition_field.gd")

const TALK_SCENE := "res://screens/conversations_editor/conversation_editor.tscn"
const LIST_ROWS := "Master/ConversationsList"
const LIST_STATUS := "StatusBar/CommitRow/StatusLabel"
const LIST_MODIFIED := "StatusBar/CommitRow/ModifiedLabel"
const TALK_STATUS := "StatusBar/CommitRow/StatusLabel"
const TALK_MODIFIED := "StatusBar/CommitRow/ModifiedLabel"
const NAME_EDIT := "Master/NameRow/NameEdit"
const RENAME_MARK := "Master/NameRow/NameMark"
const RENAME_BUTTON := "Master/NameRow/RenameButton"

var failures = 0
var api = ItemDocument.new()
var folder := ""
var path := ""


func _ready() -> void:
	print("--- conversations editor test ---")
	var dir = Directory.new()
	dir.make_dir_recursive("user://conversations_editor_test")
	folder = ProjectSettings.globalize_path("user://conversations_editor_test").rstrip("/")
	# A run keeps its own remembered module, scale and settings.
	CurrentModule.settings_path = "user://conversations_editor_test/toolset.cfg"
	dir.remove(CurrentModule.settings_path)
	CurrentModule.start([])
	UiScale.settings_path = "user://conversations_editor_test/ui_scale.cfg"
	dir.remove(UiScale.settings_path)
	UiScale.start()
	Settings.path = "user://conversations_editor_test/settings.cfg"
	dir.remove(Settings.path)
	path = folder + "/Module_C.json"
	dir.remove(path)
	_write_json(path, _module())
	CurrentModule.open(path)

	# The list, in a panel the way the frame puts it.
	var host = Control.new()
	host.rect_size = Vector2(1600, 1300)
	add_child(host)
	var panel = PANEL.instance()
	host.add_child(panel)
	var editor = LIST.instance()
	panel.add_child(editor)
	var session = editor.session
	_check(session.path == path and session.conversations().size() == 2,
		"the conversations window reads the module's conversations section")
	_check(_row_count(editor) == 2, "and lists one row per conversation")
	var tree = editor.get_node(LIST_ROWS)
	_check(tree.get_column_title(0) == "Conversation"
		and tree.get_column_title(1) == "What it holds",
		"by resref and what it holds")
	_check(_row_name(tree, "guardtalk").find("2 entries") == 0
		and _row_name(tree, "guardtalk").find("The guard looks up.") >= 0,
		"a row says how many entries the record has and the first line: "
			+ _row_name(tree, "guardtalk"))
	_check(_row_tooltip(tree, "guardtalk") == "The guard looks up.",
		"with the first entry's words kept as its tooltip")
	_check(edit_button(editor).disabled == false, "Edit is there for the picked row")
	tree.select_none()
	_check(edit_button(editor).disabled and remove_button(editor).disabled
		and rename_button(editor).disabled,
		"with nothing picked, no button that works on a row is in reach")
	_select_row(tree, "othertalk")
	_check(not edit_button(editor).disabled, "and a pick puts them back")
	_check(editor.get_node(LIST_STATUS).text.find("press Edit") >= 0,
		"the line says where the record is edited: " + editor.get_node(LIST_STATUS).text)

	# The panel asks for the room the list wants.
	_check(panel.rect_size == Vector2(660, 540),
		"the window opens at the size it asks for: " + str(panel.rect_size))
	_check(panel.rect_min_size == Vector2(430, 320),
		"with a floor it can be dragged down to")
	UiScale.set_scale(1.5)
	editor._size_window()
	_check(panel.rect_size == Vector2(990, 810), "and asks for more room at a larger type")
	UiScale.set_scale(1.0)
	editor._fit_theme()

	# Edit and a double-click are the two ways in, and a second press raises the
	# window rather than stacking one.
	editor.get_node("Master/ConversationsHeader/EditConversationButton").emit_signal("pressed")
	var talk = _talk_window(host, "othertalk")
	_check(talk != null and talk.get_parent().window_title() == "Conversation - othertalk",
		"Edit opens the picked conversation's own window")
	editor._on_edit()
	_check(_talk_window(host, "othertalk") == talk,
		"and asking again raises that window rather than opening another")
	_select_row(tree, "guardtalk")
	tree.emit_signal("item_activated")
	_check(_talk_window(host, "guardtalk") != null
		and _talk_window(host, "guardtalk").get_parent().window_title()
			== "Conversation - guardtalk",
		"a double-click on a row opens that conversation's window")
	if talk != null:
		talk.get_parent().free()
	var shown = _talk_window(host, "guardtalk")
	if shown != null:
		shown.get_parent().free()

	# Add makes a record the file holds, playable at once, and opens it.
	editor._on_add()
	_check(_resrefs(session).has("conversation_1"), "Add makes a conversation the file can hold")
	var made = Conversations.definition(session.doc, "conversation_1")
	_check(not made.empty() and made["entries"].size() == 1,
		"one entry, so the dialogue can be left")
	_check(str(made["entries"][0]["id"]) == "e00"
		and _same(made["entries"][0]["options"], [{"label": "Farewell."}]),
		"with an id the conversation minted for itself and one way out")
	_check(_talk_window(host, "conversation_1") != null, "and opens its window")
	editor._on_add()
	_check(_resrefs(session).has("conversation_2"), "a second Add takes the next name")
	_check(str(Conversations.first_entry(session.doc, "conversation_2").get("id", "")) == "e00",
		"and its entry is e00 as well: an id is the conversation's own, so two "
		+ "conversations each hold one")
	_check(_row_count(editor) == 4, "both records are in the list")
	_check(editor.get_node(LIST_MODIFIED).visible, "and the file is marked unwritten")

	# Rename moves the name and every reference to the conversation. A name the
	# document already holds is marked as it is typed and refused on Rename.
	_select_row(tree, "guardtalk")
	editor._on_rename()
	_check(editor.get_node("RenameDialog").visible, "Rename asks for the new name")
	_type(editor, "RenameDialog/Fields/NameRow/NameEdit", "othertalk")
	_check(editor.get_node("RenameDialog/Fields/NameMark").visible
		and editor.rename_dialog.get_ok().disabled,
		"a name another conversation holds is marked, and Rename is not offered")
	editor._confirm_rename()
	_check(_resrefs(session).has("guardtalk"), "and the refused rename wrote nothing")
	_type(editor, "RenameDialog/Fields/NameRow/NameEdit", "watchtalk")
	_check(not editor.rename_dialog.get_ok().disabled, "a free name is offered")
	editor._confirm_rename()
	_check(_resrefs(session).has("watchtalk") and not _resrefs(session).has("guardtalk"),
		"Rename moves the record to the new name")
	_check(session.doc["conversations"]["conversation_definitions"][0]["entries"][0]["id"]
		== "e00",
		"and the entries' ids left exactly as they were, the id being the "
		+ "conversation's own rather than spelled from its name")
	var inside = Conversations.entry(session.doc, "watchtalk", "e00")
	var goto = ""
	for option in inside.get("options", []):
		if str(option.get("goto", "")) != "":
			goto = str(option["goto"])
	_check(goto == "e01", "with the replies inside it naming the ids they named")
	var space_option = session.doc["regions"][0]["locations"][0]["spaces"][0]["options"][0]
	_check(str(space_option.get("conversation", "")) == "watchtalk"
		and str(space_option.get("entry", "")) == "e01",
		"a talk choice follows the name while the entry it opens on stays")
	var person = session.doc["regions"][0]["locations"][0]["spaces"][0]["occupants"][0]
	_check(str(person.get("conversation", "")) == "watchtalk", "and a person carrying it")
	_check(editor.get_node(LIST_STATUS).text.find("Renamed guardtalk to watchtalk") >= 0,
		"the line says what was renamed: " + editor.get_node(LIST_STATUS).text)
	editor.rename_dialog.hide()

	# Remove is refused while anything names the record.
	_select_row(tree, "watchtalk")
	editor._on_remove()
	_check(_resrefs(session).has("watchtalk"), "Remove is refused while a choice still offers it")
	_check(editor.get_node(LIST_STATUS).text.find("Not removed:") == 0,
		"and says so: " + editor.get_node(LIST_STATUS).text)
	_select_row(tree, "conversation_2")
	editor._on_remove()
	_check(not _resrefs(session).has("conversation_2"), "a record nothing names is removed")
	_check(_row_count(editor) == 3, "and its row is gone")
	_check(editor.get_node(LIST_STATUS).text.find("Removed conversation_2") >= 0,
		"the line says what was removed")

	# The conversation window: its form reads an entry and keeps what is typed into
	# the tree.
	var watch = _open_talk(host, session, "watchtalk")
	_check(watch != null, "the conversation's window is open")
	_check(watch.get_node(NAME_EDIT).text == "watchtalk", "with its name in the field")
	_check(watch.get_node("Master/Header/EntryCountLabel").text == "2 entries",
		"and how many entries it has")
	_check(watch.entries_table.row_count() == 2, "one row per entry")
	_check(watch.id_value.text == "e00", "the first entry is the one the form shows")
	_check(watch.id_value.hint_tooltip.find("watchtalk_e00") >= 0
		and watch.id_value.mouse_filter != Control.MOUSE_FILTER_IGNORE,
		"with the name the game plays it under said in the row's hint - a hint "
		+ "being drawn only for the control the pointer is over, and a label "
		+ "letting the pointer through unless it is told otherwise: "
		+ watch.id_value.hint_tooltip)
	_check(watch.text_edit.text == "The guard looks up.", "its words")
	_check(watch.reply_rows.size() == 2, "its two replies, one row each")
	_check(_destination(watch, 0) == "e01", "a reply says which entry it leads to")
	_check(_destination(watch, 1) == "", "and a reply with nowhere to go ends the talk")
	watch.entries_table.get_root().get_children().get_next().select(0)
	watch.entries_table.emit_signal("item_selected")
	_check(watch.id_value.text == "e01", "picking the second row fills the form from it")
	_check(watch.action_rows.size() == 1 and watch.action_rows[0]["action"].text == "SetFlag",
		"with its action, one row of the list")
	_check(watch.action_rows[0]["params"].text == "MetGuard\n1",
		"and the parameters the action reads")
	_check(not watch.has_draft(), "picking about is not an edit")

	watch.text_edit.text = "A guard of the night watch."
	watch.text_edit.emit_signal("text_changed")
	_check(watch.has_draft(), "typing is held as the window's draft")
	_check(watch.keep_draft().empty(), "and kept into the tree on asking")
	var kept = Conversations.entry(session.doc, "watchtalk", "e01")
	_check(str(kept.get("text", "")) == "A guard of the night watch.",
		"the tree holds what was typed")
	_check(not watch.has_draft(), "and the draft is spent")
	_check(_row_name(tree, "watchtalk").find("The guard looks up.") >= 0,
		"the list's row keeps the conversation's first line")

	# Add entry takes the next id the document does not use, and Add reply writes a
	# reply that ends the talk until it is given somewhere to go.
	watch._on_add_entry()
	_check(Conversations.entry(session.doc, "watchtalk", "e02").empty(),
		"Add entry makes no tree write of its own")
	_check(watch.selected == 2 and watch.id_value.text == "e02",
		"the new entry is the next id and the form is on it")
	_check(watch.entry_count.text == "3 entries", "the count follows")
	_check(watch.keep_draft().empty(), "and keeping the window writes it")
	_check(not Conversations.entry(session.doc, "watchtalk", "e02").empty(),
		"the tree holds the entry Add made")
	_check(watch.reply_rows.size() == 1, "an added entry opens with one reply")
	_check(str(watch.reply_rows[0]["label"].text) == "Farewell.",
		"the way out every new entry is given: " + str(watch.reply_rows[0]["label"].text))
	_check(watch.action_rows.empty()
		and not Conversations.entry(session.doc, "watchtalk", "e02").has("actions"),
		"an entry that does nothing but say its words states no action at all - the "
		+ "game reading a line stating none as ShowText, and the file saying nothing "
		+ "where nothing happens")
	watch._on_add_reply()
	_check(watch.reply_rows.size() == 2, "Add reply puts a row on the entry")
	watch.reply_rows[1]["label"].text = "Go on."
	watch.reply_rows[1]["label"].emit_signal("text_changed", "Go on.")
	_check(watch.keep_draft().empty(), "a reply with no destination is kept")
	var new_entry = Conversations.entry(session.doc, "watchtalk", "e02")
	_check(_same(new_entry.get("options", []),
		[{"label": "Farewell."}, {"label": "Go on."}]),
		"as a reply that ends the talk - no goto at all")
	_pick_destination(watch, 1, "e00")
	_check(watch.keep_draft().empty(), "and given a destination it leads there")
	new_entry = Conversations.entry(session.doc, "watchtalk", "e02")
	_check(str(new_entry["options"][1].get("goto", "")) == "e00",
		"the entry it was pointed at")

	# A reply may also name a space of the module, which ends the talk and takes
	#	the play there (ModuleSchemas.md §3), so the picker offers the module's
	#	places beside its own entries.
	_pick_destination(watch, 1, "Boat_000")
	_check(watch.keep_draft().empty(), "and a reply may be pointed at a place")
	new_entry = Conversations.entry(session.doc, "watchtalk", "e02")
	_check(str(new_entry["options"][1].get("goto", "")) == "Boat_000",
		"which is written as the space the module names it by")
	_pick_destination(watch, 1, "e00")
	_check(watch.keep_draft().empty(), "and pointed back at an entry of its own talk")
	# Read again once the window has kept the draft: keeping writes the entry back
	#	through the document, so a record read before it is one the file has replaced.
	new_entry = Conversations.entry(session.doc, "watchtalk", "e02")
	_check(str(new_entry["options"][1].get("goto", "")) == "e00",
		"which is written back as the entry it led to before")


	# What an action and a reply ask before they happen is drawn on their own rows,
	# by the one control that asks a condition wherever one is asked (a choice and
	# a converted room's arrival use the same one: place_editor_test), and written
	# from it: one test as `flag` with `is`, several as `flags`, which is the
	# spelling the file comes in.
	new_entry["actions"] = [{"action": "SetFlag", "action_params": ["iGoneToBoat", "0"],
		"requires": {"occupant": "p1D10Sebastian", "flags": [
			{"flag": "iGoneToBoat", "is": 0}, {"flag": "iTalkedToSebastian", "is": 0}]}}]
	new_entry["options"][1]["requires"] = {"flag": "the_boat_left", "is": 1, "visited": false}
	watch._refresh_from_tree()
	_check(watch.action_rows.size() == 1 and watch.reply_rows.size() == 2,
		"the entry states an action and two replies")
	_check(watch.action_rows[0]["condition"].summary()
		== "while p1D10Sebastian is here, if iGoneToBoat is 0 and iTalkedToSebastian is 0",
		"and what the action asks before it runs stands on its own row")
	_check(watch.reply_rows[1]["condition"].summary()
		== "on a first arrival, if the_boat_left is 1",
		"as does what a reply asks before it is offered")
	_check(watch.reply_rows[0]["condition"].summary() == "always",
		"a reply that asks nothing saying so rather than showing nothing")
	_ask(watch.action_rows[0]["condition"], "p1D10Sebastian", ConditionField.VISITED_FIRST,
		[{"flag": "iGoneToBoat", "is": 0}])
	_ask(watch.reply_rows[1]["condition"], "", ConditionField.VISITED_ANY, [])
	_check(watch.has_draft(), "asking something of either is a change the window holds")
	_check(watch.keep_draft().empty(), "and keeping the window takes it")
	new_entry = Conversations.entry(session.doc, "watchtalk", "e02")
	_check(_same(new_entry["actions"][0].get("requires"),
		{"occupant": "p1D10Sebastian", "flag": "iGoneToBoat", "is": 0, "visited": false}),
		"the action's condition written as the one test it now is")
	_check(not new_entry["options"][1].has("requires"),
		"and a reply asked nothing again has no condition in the record at all")
	_check(str(new_entry["options"][0].get("label", "")) == "Farewell."
		and str(new_entry["options"][1].get("goto", "")) == "e00",
		"with the replies in the order they were offered and the destination they were given")
	watch._on_remove_action(watch.action_rows[0])
	_check(watch.keep_draft().empty(), "the last action row taken out is kept")
	new_entry = Conversations.entry(session.doc, "watchtalk", "e02")
	_check(not new_entry.has("actions") and not new_entry.has("action"),
		"leaving the entry stating no action at all rather than an empty list: "
		+ str(new_entry.keys()))
	_check(editor.session.conversations_api.errors(session.doc).empty(),
		"which the section still reads as valid")

	# Remove entry takes it out, and a reply that led to it goes with it.
	watch.entries_table.get_root().get_children().select(0)
	watch.entries_table.emit_signal("item_selected")
	watch._on_remove_entry()
	_check(watch.entry_count.text == "2 entries", "Remove entry drops the row")
	_check(watch.keep_draft().empty(), "and the window is kept")
	_check(Conversations.entry(session.doc, "watchtalk", "e00").empty(),
		"the tree no longer holds the entry")
	var leads_to_gone = false
	for entry in Conversations.entries(session.doc, "watchtalk"):
		for option in entry.get("options", []):
			if str(option.get("goto", "")) == "e00":
				leads_to_gone = true
	_check(not leads_to_gone, "nor does any reply still lead to it")

	# A reply the document would refuse - one that names no entry - is refused by
	# the keep rather than written.
	watch.draft = true
	watch.working[0]["options"].append({"label": "Nowhere.", "goto": "nowhere_e99"})
	watch.selected = 1
	var refused = watch.keep_draft()
	_check(not refused.empty(), "a reply that leads nowhere is refused")
	_check(str(refused[0]).find("names no entry of this conversation") >= 0,
		"in the document's words: " + str(refused[0]))
	_check(watch.has_draft(), "and the draft stays to be fixed")
	watch._refresh_from_tree()

	# Rename from the window moves its own key and title.
	_type(watch, NAME_EDIT, "nightwatch")
	watch._on_rename()
	_check(watch.resref == "nightwatch", "Rename in the window moves the record")
	_check(str(watch.get_meta(WindowOpener.KEY_META, "")) == "conversation:nightwatch",
		"and the window's own key")
	_check(watch.get_parent().window_title() == "Conversation - nightwatch",
		"and its title")
	_check(watch.id_value.text == "e02"
		and watch.id_value.hint_tooltip.find("nightwatch_e02") >= 0,
		"the entries are read again under the new name, the form on the entry it was "
		+ "on and its id untouched - e02, played as nightwatch_e02: "
		+ watch.id_value.hint_tooltip)
	_check(_resrefs(session).has("nightwatch"), "the tree holds the new name")
	_check(watch.get_node(TALK_STATUS).text.find("Renamed") >= 0
		or watch.get_node(TALK_STATUS).text.find("Editing") >= 0,
		"and the line says where the window is")

	# The list's Save asks every open window for what it holds, and writes it.
	watch.entries_table.get_root().get_children().select(0)
	watch.entries_table.emit_signal("item_selected")
	watch.text_edit.text = "The night guard looks up."
	watch.text_edit.emit_signal("text_changed")
	_check(watch.has_draft(), "the window holds a change the tree has not been given")
	_select_row(tree, "nightwatch")
	_check(editor._on_save(), "Save writes with the conversation window open")
	var written = api.load_path(path)
	_check(written.ok, "and the file it writes can be read back")
	# e00 was the entry Remove entry took out, and a rename renumbers nothing, so
	# the conversation's first entry is the e01 that followed it out.
	var saved_entry = Conversations.entry(written.doc, "nightwatch", "e01")
	_check(str(saved_entry.get("text", "")) == "The night guard looks up.",
		"with what the conversation window held")
	_check(Conversations.holds(written.doc, "nightwatch"), "and the record it belongs to")
	_check(not editor.get_node(LIST_MODIFIED).visible, "saving clears the modified mark")
	_check(editor.get_node(LIST_STATUS).text.find("Saved") >= 0,
		"and says so: " + editor.get_node(LIST_STATUS).text)

	# A broken conversations section refuses the save rather than writing it.
	var broken = _clone(session.doc)
	broken["conversations"]["conversation_definitions"][0]["entries"][0]["options"] = [
		{"label": "Nowhere.", "goto": "missing_e99"}]
	_check(not editor.session.conversations_api.errors(broken).empty(),
		"a reply leading out of the conversation is what the section calls broken")
	editor.session.doc["conversations"]["conversation_definitions"][0]["entries"][0]["options"] = [
		{"label": "Nowhere.", "goto": "missing_e99"}]
	_check(not editor._on_save(), "and the window refuses to write it")
	_check(editor.get_node(LIST_STATUS).text.find("Not saved:") == 0,
		"in the section's words: " + editor.get_node(LIST_STATUS).text)
	var still = api.load_path(path)
	var still_entry = Conversations.entry(still.doc, "nightwatch", "e01")
	var still_options = still_entry.get("options", [])
	_check(still_options.size() == 1 and str(still_options[0].get("label", "")) != "Nowhere.",
		"the file keeps what was last written")
	# The broken tree was made here, not by the file; the window reads it again.
	editor._load_module(path, "nightwatch")

	# Show JSON prints the section as Save would write it.
	editor._on_view_json()
	_check(is_instance_valid(editor.json_preview), "Show JSON opens a view")
	_check(editor.json_preview.text_edit.text.find("conversation_definitions") >= 0,
		"of the conversations section")

	# Closing with edits asks; the answer keeps or drops them, and the windows go
	# with the list.
	editor.session.set_modified(true)
	_check(not editor.confirm_close(), "closing with edits asks first")
	_check(editor.get_node("CloseDialog").visible, "in the close dialog")
	editor._on_close_action("save")
	_check(_window_queued(editor),
		"Save and close writes and puts the window away: "
			+ editor.get_node(LIST_STATUS).text)
	yield(get_tree(), "idle_frame")
	_check(not is_instance_valid(editor), "and it is gone once the frame ends")

	# A conversation window closes when its record is taken away under it.
	var second = PANEL.instance()
	host.add_child(second)
	var lister = LIST.instance()
	second.add_child(lister)
	var held = lister.session
	var doomed = _open_talk(host, held, "othertalk")
	_check(doomed != null, "a conversation window is open")
	held.remove_conversation("othertalk")
	yield(get_tree(), "idle_frame")
	_check(not is_instance_valid(doomed) or _window_queued(doomed),
		"and it goes when the record it was on is removed")

	# With no module open there is nothing to edit.
	Directory.new().remove(CurrentModule.settings_path)
	CurrentModule.start([])
	var none_panel = PANEL.instance()
	host.add_child(none_panel)
	var none = LIST.instance()
	none_panel.add_child(none)
	_check(none.session.path == "" and none.get_node(LIST_STATUS).text.find("No module open") == 0,
		"with no module the window says to open one")
	_check(not none._on_save(), "and Save refuses")
	none._free_window()

	# A file that cannot be parsed is not shown as an empty one.
	var bad = folder + "/Broken.json"
	var file = File.new()
	file.open(bad, File.WRITE)
	file.store_string("{ not json")
	file.close()
	var bad_panel = PANEL.instance()
	host.add_child(bad_panel)
	var broken_list = LIST.instance()
	bad_panel.add_child(broken_list)
	broken_list._load_module(bad)
	_check(broken_list.get_node("Master/EmptyLabel").visible
		and broken_list.get_node("Master/EmptyLabel").text.find("could not be read") >= 0,
		"an unreadable file is said to be unreadable rather than shown empty")
	_check(broken_list.get_node(LIST_STATUS).text.find("Not loaded:") == 0,
		"with the reason on the line: " + broken_list.get_node(LIST_STATUS).text)

	dir.remove(path)

	print("--- %d failure(s) ---" % failures)
	if failures > 0:
		OS.exit_code = 1
	get_tree().quit()


# ============================================================
# Helpers
# ============================================================

func _talk_window(host: Node, resref: String):
	for content in WindowOpener.all_scenes(host, TALK_SCENE):
		if str(content.get_meta(WindowOpener.KEY_META, "")) == "conversation:" + resref:
			return content
	return null


func _open_talk(host: Node, session, resref: String):
	var panel = ConversationEditor.open_conversation(host, session, resref)
	if panel == null:
		return null
	for content in panel.get_children():
		if content.has_method("show_conversation"):
			return content
	return null


func _resrefs(session) -> Array:
	return Conversations.resrefs(session.doc)


func _destination(window, row: int) -> String:
	var picker = window.reply_rows[row]["destination"]
	if picker.selected < 0:
		return ""
	return str(picker.get_item_metadata(picker.selected))


func _pick_destination(window, row: int, entry_id: String) -> void:
	var picker = window.reply_rows[row]["destination"]
	for index in range(picker.get_item_count()):
		if str(picker.get_item_metadata(index)) == entry_id:
			picker.select(index)
			picker.emit_signal("item_selected", index)
			return


# A condition asked of a row the way the author asks it (condition_field.gd): who
# has to be here, whether the row is asked of a first arrival or a later one, and a
# test for each flag the play-through must be carrying. Each field is set the way
# its own signal sets it, so what is read back is what the fields say.
func _ask(condition, occupant: String, visited: int, tests: Array) -> void:
	condition.occupant_edit.text = occupant
	condition.occupant_edit.emit_signal("text_changed", occupant)
	condition.visited_picker.select(visited)
	condition.visited_picker.emit_signal("item_selected", visited)
	while condition.test_rows.size() > tests.size():
		var last = condition.test_rows[condition.test_rows.size() - 1]
		_button(last["line"], "Remove").emit_signal("pressed")
	while condition.test_rows.size() < tests.size():
		_button(condition, "Add test").emit_signal("pressed")
	for index in range(tests.size()):
		var row = condition.test_rows[index]
		row["flag"].text = tests[index]["flag"]
		row["flag"].emit_signal("text_changed", tests[index]["flag"])
		row["holds"].value = tests[index]["is"]


# A button by the text it carries: a condition's rows nest, so the walk goes down
# through them rather than only over the node it was given.
func _button(node: Node, text: String) -> Button:
	for child in node.get_children():
		if child is Button and child.text == text:
			return child as Button
		var found = _button(child, text)
		if found != null:
			return found
	return null


func _row_name(tree: Tree, resref: String) -> String:
	var row = tree.get_root().get_children()
	while row != null:
		if str(row.get_text(0)) == resref:
			return str(row.get_text(1))
		row = row.get_next()
	return ""


func _row_tooltip(tree: Tree, resref: String) -> String:
	var row = tree.get_root().get_children()
	while row != null:
		if str(row.get_text(0)) == resref:
			return str(row.get_tooltip(0))
		row = row.get_next()
	return ""


func _row_count(window) -> int:
	var tree = window.get_node(LIST_ROWS)
	var root = tree.get_root()
	if root == null:
		return 0
	var count = 0
	var row = root.get_children()
	while row != null:
		count += 1
		row = row.get_next()
	return count


func edit_button(window) -> Button:
	return window.get_node("Master/ConversationsHeader/EditConversationButton")


func rename_button(window) -> Button:
	return window.get_node("Master/ConversationsHeader/RenameConversationButton")


func remove_button(window) -> Button:
	return window.get_node("Master/ConversationsHeader/RemoveConversationButton")


func _select_row(tree: Tree, resref: String) -> void:
	var row = tree.get_root().get_children()
	while row != null:
		if str(row.get_text(0)) == resref:
			row.select(0)
			tree.emit_signal("item_selected")
			return
		row = row.get_next()


func _window_queued(window) -> bool:
	return is_instance_valid(window) and window.get_parent().is_queued_for_deletion()


func _type(window, node_path: String, text: String) -> void:
	var field = window.get_node(node_path)
	field.text = text
	field.emit_signal("text_changed", text)


func _clone(doc: Dictionary) -> Dictionary:
	return parse_json(JSON.print(doc))


# Two records as the file would spell them: in 3.5 a Dictionary compares by
# reference, so JSON is what says whether two are the same record.
func _same(a, b) -> bool:
	return JSON.print(a) == JSON.print(b)


func _write_json(p: String, doc: Dictionary) -> void:
	var file = File.new()
	file.open(p, File.WRITE)
	file.store_string(JSON.print(doc, "  "))
	file.close()


func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  " + label)
	else:
		failures += 1
		print("FAIL  " + label)


# A module with two conversations offered and carried from one place: guardtalk
# has a branch that leads to a scripted entry, othertalk is one line long.
func _module() -> Dictionary:
	var doc = api.empty_document()
	doc["module"] = "Module_C"
	doc["conversations"] = {"conversation_definitions": [
		{"id": "guardtalk", "entries": [
			{"id": "e00", "text": "The guard looks up.",
				"action": "ShowText", "action_params": [],
				"options": [
					{"label": "Who are you?", "goto": "e01"},
					{"label": "Farewell."},
				]},
			{"id": "e01", "text": "A guard of the watch.",
				"action": "SetFlag", "action_params": ["MetGuard", "1"],
				"options": [{"label": "Good day."}]},
		]},
		{"id": "othertalk", "entries": [
			{"id": "e00", "text": "The harbourmaster nods.",
				"options": [{"label": "Farewell."}]},
		]},
	]}
	doc["regions"] = [{
		"name": "Realm", "description": "", "locations": [{
			"name": "Island", "description": "", "spaces": [{
				"id": "Boat_000", "action": "ShowText", "action_params": [],
				"text": "The pier.", "start": true,
				"options": [{"label": "Talk to the guard",
					"conversation": "guardtalk", "entry": "e01"}],
				"occupants": [{"id": "Guard_01", "creature": "guardbody",
					"conversation": "guardtalk"}],
			}],
		}],
	}]
	doc["creatures"] = {"creature_definitions": [
		{"id": "guardbody", "name": {"default": "Guard"}},
	]}
	return doc
