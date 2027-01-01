#CREATURE EDITORS TEST:
#	The two windows the creature side is edited in: the list of a module's
#	creatures (screens/creatures_editor) and the window opened on one of them
#	(screens/creature_editor). Checks that a row is a door into the record rather
#	than a form, that add, edit and remove go through that door, that a creature's
#	own fields - tag, default name, genre overrides, conversation - are kept into
#	the tree rather than written by the node window when a section window holds it,
#	that the node window opened alone reads and writes the file itself, that one
#	Save writes the file the items window and this one share - and writes it even
#	when another section has faults, which are reported rather than refused - and
#	that an occupant placed from a creature keeps it from being removed or renamed
#	out from under itself.
#	Run: godot3 --no-window --path Main res://test_scripts/creature_editor_test.tscn

extends Node

const WIZARD = preload("res://screens/wizards/item_creation/item_creation_wizard.tscn")
const LIST = preload("res://screens/creatures_editor/creatures_editor.tscn")
const WINDOW = preload("res://screens/creature_editor/creature_editor.tscn")
const PANEL = preload("res://user_interface/PersistentWindow.tscn")
const ItemDocument = preload("res://middleware/items/ItemDocument.gd")
const ItemSession = preload("res://middleware/items/ItemSession.gd")
const WindowOpener = preload("res://user_interface/window_opener.gd")
const GameCapabilities = preload("res://middleware/capabilities/GameCapabilities.gd")

const CREATURE_SCENE := "res://screens/creature_editor/creature_editor.tscn"
const TALK_SCENE := "res://screens/conversations_editor/conversation_editor.tscn"
const ROWS := "Scroll/VBox/Form/Rows/"
const ID_EDIT := ROWS + "IdRow/IdEdit"
const NAME_EDIT := ROWS + "NameRow/NameEdit"
const DESC_EDIT := ROWS + "DescriptionRow/DescEdit"
const CONVERSATION_PICKER := ROWS + "ConversationRow/ConversationPicker"
const CONVERSATION_MARK := ROWS + "ConversationRow/ConversationMark"
const CONVERSATION_OPEN := ROWS + "ConversationRow/ConversationOpenButton"
const OVERRIDES := ROWS + "OverridesContainer"
# A genre card is the item form's own scene (genre_override_card.tscn), so its
# fields sit in the card's own rows.
const CARD_GENRE := "VBox/GenreRow/GenreOption"
const CARD_NAME := "VBox/NameRow/NameEdit"
const CARD_DESC := "VBox/DescRow/DescEdit"
const CARD_REMOVE := "VBox/GenreRow/RemoveButton"
const FIGHT_BUTTON := ROWS + "FightRow/FightButton"
const FIGHT_BOX := ROWS + "FightContainer"
const STATUS := "StatusBar/CommitRow/StatusLabel"
const MODIFIED := "StatusBar/CommitRow/ModifiedLabel"
const QUESTION := "CloseDialog"
const LIST_ITEMS := "Master/CreaturesList"
const LIST_STATUS := "StatusBar/CommitRow/StatusLabel"
const LIST_MODIFIED := "StatusBar/CommitRow/ModifiedLabel"

# The numbers the converter writes onto the demo module's one hostile creature
# (Module_Demo_004_Tempestia.json, nw_commale): the play's thirteen abilities
# restated from Prospero's own six, the play's hit points, the point at
# which he gives up, and the source's numbers kept beside them. Verbatim, because
# what the window does with a block the converter wrote is the thing being
# checked - a record typed by hand here would be a block of the test's own making.
const DEMO_FIGHT := {
	"caps": {"ST": 65, "CO": 65, "RE": 95, "ME": 95, "IN": 65, "EM": 65, "AG": 65,
		"MD": 65, "QU": 65, "CH": 65, "PR": 65, "MX": 65, "SD": 65},
	"hp": 18,
	"yields_at": 1,
	"as_written": {"hit_points": 288, "challenge_rating": 48.0,
		"abilities": {"Str": 15, "Dex": 15, "Con": 15, "Int": 20, "Wis": 15, "Cha": 15}},
}

var failures = 0
var api = ItemDocument.new()
var folder := ""
var path := ""


func _ready() -> void:
	print("--- creature editors test ---")
	var dir = Directory.new()
	dir.make_dir_recursive("user://creature_editor_test")
	folder = ProjectSettings.globalize_path("user://creature_editor_test").rstrip("/")
	# A run keeps its own remembered module, scale and settings.
	CurrentModule.settings_path = "user://creature_editor_test/toolset.cfg"
	dir.remove(CurrentModule.settings_path)
	CurrentModule.start([])
	UiScale.settings_path = "user://creature_editor_test/ui_scale.cfg"
	dir.remove(UiScale.settings_path)
	UiScale.start()
	Settings.path = "user://creature_editor_test/settings.cfg"
	dir.remove(Settings.path)
	path = folder + "/Module_A.json"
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
	_check(session.path == path and session.creatures().size() == 3,
		"the creatures window reads the module's creature section")
	_check(_row_count(editor) == 3, "and lists one row per creature")
	var tree = editor.get_node(LIST_ITEMS)
	_check(tree.get_column_title(0) == "Template tag" and tree.get_column_title(1) == "Default name",
		"by tag and default name")
	_check(tree.selected_id() == "guard001", "the first row is the one the list opens on")
	_check(editor.get_node_or_null("Master/Form") == null
		and editor.get_node_or_null("Scroll") == null,
		"the list draws no form: a creature is typed in its own window")
	_check(editor.get_node_or_null("Master/PathRow") == null
		and editor.get_node_or_null("FileDialog") == null,
		"and the window carries no path field and no picker of its own")
	_check(not editor.get_node("Master/CreaturesHeader/EditCreatureButton").disabled,
		"Edit is there for the picked row")
	tree.select_none()
	_check(editor.get_node("Master/CreaturesHeader/EditCreatureButton").disabled
		and editor.get_node("Master/CreaturesHeader/RemoveCreatureButton").disabled,
		"with nothing picked, neither button is in reach")
	_select_row(tree, "crab")
	_check(not editor.get_node("Master/CreaturesHeader/EditCreatureButton").disabled,
		"and a pick puts them back")
	_check(editor.get_node(LIST_STATUS).text.find("press Edit") >= 0,
		"the line says where the record is edited: " + editor.get_node(LIST_STATUS).text)

	# The panel asks for the room the list wants, not the half its anchors span.
	_check(panel.rect_size == Vector2(700, 580),
		"the window opens at the size it asks for: " + str(panel.rect_size))
	_check(panel.rect_min_size == Vector2(430, 320),
		"with a floor it can be dragged down to")
	UiScale.set_scale(1.5)
	editor._size_window()
	_check(panel.rect_size == Vector2(1050, 870), "and asks for more room at a larger type")
	UiScale.set_scale(1.0)
	editor._fit_theme()

	# Edit and a double-click are the two ways into the record, and a second press
	# raises the window rather than stacking one.
	editor.get_node("Master/CreaturesHeader/EditCreatureButton").emit_signal("pressed")
	var crab_window = _creature_window(host, "crab")
	_check(crab_window != null and crab_window.get_parent().window_title() == "Creature template - crab",
		"Edit opens the picked creature template's own window")
	editor._on_edit_creature()
	_check(_creature_window(host, "crab") == crab_window,
		"and asking again raises that window rather than opening another")
	_select_row(tree, "guard001")
	tree.emit_signal("item_activated")
	_check(_creature_window(host, "guard001") != null
		and _creature_window(host, "guard001").get_parent().window_title() == "Creature template - guard001",
		"a double-click on a row opens that creature template's window")

	# Add makes the record and opens its window, since that window is the one place
	# a creature is typed.
	editor._on_add_creature()
	_check(session.creature_index_of("creature_1") >= 0, "Add makes a record the file can hold")
	_check(session.creature_for("creature_1")["name"]["default"] == "New creature",
		"with the default name a new creature starts with")
	var new_window = _creature_window(host, "creature_1")
	_check(new_window != null and new_window.get_parent().window_title() == "Creature template - creature_1",
		"Add opens the window on what it made")
	editor._on_add_creature()
	_check(session.creature_index_of("creature_2") >= 0, "a second Add takes the next tag")
	_check(_row_count(editor) == 5, "both records are in the list")
	_check(editor.get_node(LIST_MODIFIED).visible, "and the file is marked unwritten")

	# Save is the one writer: what a creature window holds is kept into the tree
	# first, so a record typed in its own window is in the file.
	_type(new_window, NAME_EDIT, "A Creature of the Deep")
	_check(editor._on_save(), "the creatures window saves with its creature windows open")
	var written = api.load_path(path)
	_check(written.ok, "and the file it writes can be read back")
	_check(_creature_name(written.doc, "creature_1") == "A Creature of the Deep",
		"with what the creature window held")
	_check(api.creatures_of(written.doc).size() == 5,
		"the file holds every creature the list showed")
	_check(not editor.get_node(LIST_MODIFIED).visible, "saving clears the modified mark")
	_check(editor.get_node(LIST_STATUS).text.find("Saved") >= 0,
		"and says so: " + editor.get_node(LIST_STATUS).text)

	# The windows go with the list that opened them.
	var followed = _creature_window(host, "guard001")
	editor._free_window()
	yield(get_tree(), "idle_frame")
	_check(not is_instance_valid(followed), "the creature windows go with the creatures window")

	# A second list window, on the file as it was just written: what the window on
	# one creature shows, and what keeping changes.
	var second_panel = PANEL.instance()
	host.add_child(second_panel)
	var second = LIST.instance()
	second_panel.add_child(second)
	_check(second.session.path == path and second.session.creatures().size() == 5,
		"a window opened later reads the file the save wrote")
	var window = _open_window(host, second.session, "guard001")
	_check(window.get_node(ID_EDIT).text == "guard001", "the window shows the creature's tag")
	_check(window.get_node(NAME_EDIT).text == "Sebastian", "and its default name")
	_check(window.get_node(CONVERSATION_PICKER).text == "seb_dialog",
		"and the conversation it starts, chosen from the document's conversations")
	_check(not window.get_node(CONVERSATION_MARK).visible,
		"which the document holds, so nothing is marked")
	var picks = window.get_node(CONVERSATION_PICKER).get_popup()
	_check(picks.get_item_count() == 2 and picks.get_item_text(0) == "(none)",
		"the picker offers the empty answer and the document's one conversation")
	var cards = window.get_node(OVERRIDES).get_children()
	_check(cards.size() == 2, "one card per genre the record overrides")
	_check(_row_genre(cards[0]) == "FANTASY" and _row_name(cards[0]) == "Sebastian the Bold",
		"the genre the file gives a name to is a card of its own")
	_check(_row_genre(cards[1]) == "MYSTERY" and _row_desc(cards[1]) == "A man who will not say.",
		"and the genre it gives a description to is a card beside it: " + _row_genre(cards[1]))
	_check(window.has_draft() == false, "a window just opened holds no change")
	_check(not window.get_node(MODIFIED).visible, "and marks nothing")

	# The conversation is a reference: Open follows it to the conversation's own
	# window, joined to the same session, and does not touch what the form holds.
	var key = "conversation:seb_dialog"
	window.get_node(CONVERSATION_OPEN).emit_signal("pressed")
	var talk_window = WindowOpener.find_scene(host, TALK_SCENE, key)
	_check(talk_window != null, "Open goes to the conversation's window")
	_check(talk_window != null
		and talk_window.window_title() == "Conversation - seb_dialog",
		"titled for the conversation it is on")
	_check(not window.has_draft(), "and following it is not an edit")
	if talk_window != null:
		talk_window.free()

	# The fields write the record, and what the form does not draw rides through.
	_type(window, NAME_EDIT, "Sebastian the Bold")
	_pick_conversation(window, "")
	_check(window.get_node(CONVERSATION_PICKER).text == "(none)",
		"a conversation answered with nothing reads as none")
	_check(window.has_draft(), "typing in the form leaves the window holding a change")
	_check(second.session.modified, "which is unwritten work in the file as well")
	_check(window.keep_draft().empty(), "the window keeps what it holds")
	var guard = second.session.creature_for("guard001")
	_check(guard["name"]["default"] == "Sebastian the Bold", "the name is in the tree")
	_check(not guard.has("conversation"), "a conversation cleared in the form comes out of the record")
	_check(guard.get("level") == 3, "a key the form does not draw is left as the file had it")
	_check(guard["name"].has("overrides"), "and the genre override is still there")

	# A record the list has not shown yet: the genre it names is offered again
	# rather than renamed, which is how a file written by hand keeps its own genres.
	second.session.merge_creature("seer", {"id": "seer", "name": {"default": "Seer",
		"overrides": [{"genre": "HOMEBREW", "value": "The Seer of Ash"}]}})
	var unknown = _open_window(host, second.session, "seer")
	var unknown_rows = unknown.get_node(OVERRIDES).get_children()
	_check(unknown_rows.size() == 1 and _row_genre(unknown_rows[0]) == "HOMEBREW",
		"a genre the toolset does not know is offered again: " + _row_genre(unknown_rows[0]))
	unknown.get_parent().free()

	# A conversation the document does not hold is kept and marked: the name the
	# file was written with is not rewritten behind the author's back, and Open has
	# nowhere to go until the spaces it names are there.
	second.session.merge_creature("ghost", {"id": "ghost", "name": {"default": "Ghost"},
		"conversation": "gone_talk"})
	var ghost = _open_window(host, second.session, "ghost")
	_check(ghost.get_node(CONVERSATION_PICKER).text == "gone_talk",
		"a conversation the document does not hold is shown as the file names it")
	_check(ghost.get_node(CONVERSATION_MARK).visible, "and marked beside the picker")
	_check(ghost.get_node(CONVERSATION_OPEN).disabled,
		"with Open disabled, since there is nowhere to go")
	ghost.get_parent().free()
	_check(second.session.remove_creature("ghost"),
		"and the record goes again once the window has shown it")

	# A person's own prose. The schema's creature record carries a description - the
	# converter writes one from the blueprint's own words where the blueprint has
	# any - and the window draws it as a passage: the default in a box that wraps in
	# the type the form is drawn with. The per-genre overrides the same text grammar
	# carries are drawn by the genre cards, so a genre's words are typed here rather
	# than kept behind the author's back.
	var writer = _open_window(host, second.session, "guard001")
	_check(writer.get_node(DESC_EDIT).text == "A tall man in a sailor's coat.",
		"the window shows the description the file states")
	_check(writer.get_node(DESC_EDIT).rect_min_size.y > 0.0,
		"in a box measured in the type it is drawn with: "
		+ str(writer.get_node(DESC_EDIT).rect_min_size.y))
	var writer_cards = writer.get_node(OVERRIDES).get_children()
	_check(writer_cards.size() == 2 and _row_desc(writer_cards[1]) == "A man who will not say.",
		"and the genre's own words are in the card for that genre")
	_type(writer, DESC_EDIT, "A sailor with a story to tell.")
	_check(writer.keep_draft().empty()
		and JSON.print(_description_of(second.session.doc, "guard001"))
			== JSON.print({"default": "A sailor with a story to tell.",
				"overrides": [{"genre": "MYSTERY", "value": "A man who will not say."}]}),
		"what is typed is written as the text grammar states it, the genre's words with it")
	_type(writer, DESC_EDIT, "  ")
	_check(writer.keep_draft().empty()
		and JSON.print(_description_of(second.session.doc, "guard001"))
			== JSON.print({"default": "",
				"overrides": [{"genre": "MYSTERY", "value": "A man who will not say."}]}),
		"and a box emptied leaves the genre's words standing: the form drops what it draws, and no more")
	# Keeping fills the form again from the tree, so the cards are read afresh
	# before one is typed into.
	writer_cards = writer.get_node(OVERRIDES).get_children()
	_type(writer_cards[1], CARD_DESC, "A man with nothing to say.")
	_check(writer.keep_draft().empty()
		and JSON.print(_description_of(second.session.doc, "guard001"))
			== JSON.print({"default": "",
				"overrides": [{"genre": "MYSTERY", "value": "A man with nothing to say."}]}),
		"while what is typed on the card is what the genre's array is written from")
	writer.get_parent().free()

	# A person the file says nothing about: an empty box, and no key until something
	# is typed in it. A description of nothing is the schema's `absent`, not a
	# description that says nothing.
	var undescribed = _open_window(host, second.session, "crab")
	_check(undescribed.get_node(DESC_EDIT).text == "",
		"a person the file says nothing about shows an empty box")
	_type(undescribed, DESC_EDIT, "")
	_check(undescribed.keep_draft().empty() and not _record_of(second.session.doc, "crab").has("description"),
		"which keeps no description at all rather than an empty one")
	_type(undescribed, DESC_EDIT, "A crab, and a large one.")
	_check(undescribed.keep_draft().empty()
		and JSON.print(_description_of(second.session.doc, "crab"))
			== JSON.print({"default": "A crab, and a large one."}),
		"and one typed in is the default alone, with no override to write beside it")
	undescribed.get_parent().free()

	# The numbers a person is worth in a fight. What is drawn is what the file
	# states, and nothing else: the ability rows the record carries in its own
	# order, the hit points it is worth, and the point at which it gives up. The
	# source's own numbers kept beside the play's (`as_written`) are drawn as a line
	# of their own - they are a reader's to compare the restatement against - and are
	# written by nothing: they come back as the file had them.
	second.session.merge_creature("prospero", {"id": "prospero",
		"name": {"default": "Prospero"}, "fight": DEMO_FIGHT.duplicate(true)})
	var fighter = _open_window(host, second.session, "prospero")
	_check(fighter.get_node(FIGHT_BUTTON).text == "Remove",
		"a person the module means a player to fight reads as one with numbers to lose: "
		+ fighter.get_node(FIGHT_BUTTON).text)
	_check(fighter.ability_rows.size() == 13 and _ability_ids(fighter) == GameCapabilities.IDS,
		"with a row per ability the record states, in the record's own order: "
		+ str(_ability_ids(fighter)))
	_check(fighter.hit_points_box.value == 18.0, "the hit points the file gives them")
	_check(fighter.gives_up_edit.text == "1", "and the point at which the file has them give up")
	var receipt = _fight_row_value(fighter, "As written")
	_check(receipt.find("hit points 288") >= 0 and receipt.find("challenge rating 48") >= 0,
		"and the converter's own numbers are shown as a line of their own: " + receipt)
	_check(receipt.find("Int 20") >= 0 and receipt.find("Cha 15") >= 0,
		"with the source's six abilities in it: " + receipt)
	_check(not _fight_row_has_field(fighter, "As written"),
		"which nothing types into: the line is words, and no field beside it")
	# An edit elsewhere in the form is what puts the block's writing to the test:
	# a record the form has not been touched in writes nothing at all.
	_type(fighter, DESC_EDIT, "Prospero, and no book with him.")
	_check(fighter.keep_draft().empty()
		and JSON.print(_fight_of(second.session.doc, "prospero")) == JSON.print(DEMO_FIGHT),
		"a block left as it stands is written back as the converter wrote it")

	# Editing the numbers the play reads off them.
	fighter.hit_points_box.value = 24.0
	fighter.hit_points_box.emit_signal("value_changed", 24.0)
	fighter.gives_up_edit.text = "6"
	fighter.gives_up_edit.emit_signal("text_changed", "6")
	_score(fighter, 0, 95)
	_check(fighter.has_draft(), "typing a score leaves the window holding a change")
	_check(fighter.keep_draft().empty(), "which keeps")
	var fight = _fight_of(second.session.doc, "prospero")
	_check(int(fight["hp"]) == 24 and int(fight["yields_at"]) == 6 and int(fight["caps"]["ST"]) == 95,
		"the hit points, the giving-up point and the score are the record's: " + JSON.print(fight))
	_check(JSON.print(fight["as_written"]) == JSON.print(DEMO_FIGHT["as_written"]),
		"with the source's own numbers left where the file had them")

	# An ability the form adds, names, and takes away again. A row the author has
	# added and not yet answered is written as nothing, which is what keeps a
	# half-made row out of the file; one naming an ability the record already
	# states is refused, the way two genre overrides of one genre are.
	fighter._on_add_ability()
	_check(fighter.ability_rows.size() == 14, "Add ability puts a row under the ones the record states")
	_pick_ability(fighter.ability_rows[13], "MX")
	var refused = fighter.keep_draft()
	_check(refused.has("two ability rows use MX"),
		"one naming an ability the record already has is refused: " + str(refused))
	fighter._on_remove_ability(fighter.ability_rows[13])
	_check(fighter.ability_rows.size() == 13, "and Remove takes the row away again")
	fighter._on_add_ability()
	_check(fighter.keep_draft().empty()
		and _fight_of(second.session.doc, "prospero")["caps"].size() == 13,
		"while one left unanswered is written as nothing at all")
	fighter._on_remove_ability(fighter.ability_rows[0])
	_pick_ability(fighter.ability_rows[0], "ST")
	_score(fighter, 0, 30)
	_check(fighter.keep_draft().empty(), "an ability taken out of the fight and put back keeps")
	_check(int(_fight_of(second.session.doc, "prospero")["caps"]["ST"]) == 30,
		"with the score it was given this time")

	# The giving-up point is the one field of the block a file may state nothing for,
	# so it is the one box that can hold something that is not a number.
	fighter.gives_up_edit.text = "six"
	fighter.gives_up_edit.emit_signal("text_changed", "six")
	refused = fighter.keep_draft()
	_check(refused.has("the gives-up point is a whole number of hit points, or blank"),
		"a giving-up point that is not a number is refused: " + str(refused))
	fighter.gives_up_edit.text = ""
	fighter.gives_up_edit.emit_signal("text_changed", "")
	_check(fighter.keep_draft().empty()
		and not _fight_of(second.session.doc, "prospero").has("yields_at"),
		"and a box left blank is a person who fights until they have none")
	fighter.get_parent().free()

	# A person the module says nothing about: no block at all, which is what the
	# game reads as the demo opponent standing in for them. Add presses the block
	# into being, and what it makes is refused until the author gives it a number.
	var bare = _open_window(host, second.session, "crab")
	_check(bare.get_node(FIGHT_BUTTON).text == "Add fight" and not bare._fight_drawn(),
		"a person the module says nothing about is drawn with no numbers")
	bare._on_fight_pressed()
	_check(bare._fight_drawn() and bare.get_node(FIGHT_BUTTON).text == "Remove",
		"and Add fight draws the block, with the button reading the other way")
	refused = bare.keep_draft()
	_check(refused.has("a fight needs at least one ability"),
		"which a keep asks for an ability of: " + str(refused))
	bare._on_add_ability()
	_pick_ability(bare.ability_rows[0], "ST")
	_score(bare, 0, 40)
	_check(bare.keep_draft().empty(), "and one named is kept with the hit points a fight starts from")
	_check(int(_fight_of(second.session.doc, "crab")["hp"]) == 1,
		"which is one, the least the schema states")
	bare._on_fight_pressed()
	_check(bare.keep_draft().empty() and not _record_of(second.session.doc, "crab").has("fight"),
		"Remove takes the numbers away, and the key with them")
	bare.get_parent().free()
	_check(second.session.remove_creature("prospero"),
		"and the record this section made goes again")

	# Problems are refused by the form's own rules, and a refused keep says so
	# without taking the window away.
	var bad = _open_window(host, second.session, "crab")
	_type(bad, ID_EDIT, "")
	var problems = bad.keep_draft()
	_check(problems.size() == 1 and problems[0] == "creature template tag is required",
		"a creature template with no tag keeps nothing: " + str(problems))
	_type(bad, ID_EDIT, "crab")
	_type(bad, NAME_EDIT, "")
	problems = bad.keep_draft()
	_check(problems.has("name is required"), "nor one with no name: " + str(problems))
	bad.confirm_close()
	bad._on_close_action("keep")
	_check(bad.get_node(STATUS).text.find("Not kept: name is required") >= 0,
		"a refused keep is on the bar: " + bad.get_node(STATUS).text)
	_check(not bad.get_parent().is_queued_for_deletion() and not bad.get_node(QUESTION).visible,
		"and the window stays with the question out of the way")
	_type(bad, NAME_EDIT, "Crab")
	bad._on_add_override()
	problems = bad.keep_draft()
	_check(problems.has("every genre override needs a genre"),
		"a genre card with no genre is refused: " + str(problems))
	var bad_cards = bad.get_node(OVERRIDES).get_children()
	_select_genre(bad_cards[0].get_node(CARD_GENRE), "FANTASY")
	problems = bad.keep_draft()
	_check(problems.has("the FANTASY override needs a name or a description"),
		"a genre card saying neither is refused: " + str(problems))
	# Either of a card's two fields is enough: a creature the file gives a genre a
	# description in and no name is an override like any other.
	_type(bad_cards[0], CARD_DESC, "A monster in the dark.")
	_check(bad.keep_draft().empty(), "a genre card with a description alone is kept")
	_check(JSON.print(_description_of(second.session.doc, "crab"))
		== JSON.print({"default": "A crab, and a large one.", "overrides": [
			{"genre": "FANTASY", "value": "A monster in the dark."}]}),
		"written into the description array, with no name override beside it")
	bad_cards = bad.get_node(OVERRIDES).get_children()
	bad_cards[0].get_node(CARD_REMOVE).emit_signal("pressed")
	_check(bad.get_node(OVERRIDES).get_child_count() == 0,
		"and the card's own Remove takes it out of the form")
	bad.get_parent().free()

	# Two overrides of one genre are two answers to one question.
	var twice = _open_window(host, second.session, "seer")
	twice._on_add_override()
	twice._on_add_override()
	for card in twice.get_node(OVERRIDES).get_children():
		_select_genre(card.get_node(CARD_GENRE), "FANTASY")
		_type(card, CARD_NAME, "A Name")
	problems = twice.keep_draft()
	_check(problems.has("two genre overrides use FANTASY"),
		"two overrides of one genre are refused: " + str(problems))
	twice.get_parent().free()

	# A creature an occupant was placed from is renamed with its occupant: the
	# session rewrites the person standing in the space, so the document still
	# loads under the new tag.
	var placed = _open_window(host, second.session, "guard001")
	_type(placed, ID_EDIT, "sebastian")
	_check(placed.keep_draft().empty(), "renaming a creature an occupant names keeps it")
	_check(second.session.creature_index_of("sebastian") >= 0
		and second.session.creature_index_of("guard001") < 0,
		"under the tag the window now holds")
	_check(str(second.session.doc["regions"][0]["locations"][0]["spaces"][0]["occupants"][0]["creature"])
		== "sebastian", "and the occupant that placed it follows the new tag")
	placed.get_parent().free()

	# The tag it came from is free again, so the fixture is put back for the checks
	# below, the occupant following a second time.
	var back = _open_window(host, second.session, "sebastian")
	_type(back, ID_EDIT, "guard001")
	_check(back.keep_draft().empty() and second.session.creature_index_of("guard001") >= 0,
		"and a rename back to the tag it came from is taken")
	back.get_parent().free()

	# The tag is checked as it is typed, so a blank or a tag another creature holds
	# shows beside the row before the window is kept: early news, the same rule the
	# session enforces when it is kept.
	var marked = _open_window(host, second.session, "guard001")
	_type(marked, ID_EDIT, "seer")
	_check(marked.id_mark.visible
		and marked.id_mark.text.find("already used by another creature template") >= 0,
		"the mark beside the tag says another creature template holds it: " + marked.id_mark.text)
	_type(marked, ID_EDIT, "  ")
	_check(marked.id_mark.visible and marked.id_mark.text.find("missing or empty") >= 0,
		"and that a blank tag is no tag at all")
	_type(marked, ID_EDIT, "guard001")
	_check(not marked.id_mark.visible, "while the record's own tag is not a duplicate of itself")
	marked.get_parent().free()

	# A creature nothing places may be renamed, and the window holds it under the
	# tag that was kept. A tag is read in lower case, so typing it back in capitals
	# is the same record.
	var renamed = _open_window(host, second.session, "crab")
	_type(renamed, ID_EDIT, "hermit_crab")
	_check(renamed.keep_draft().empty(), "a creature nothing places may be renamed")
	_check(second.session.creature_index_of("hermit_crab") >= 0
		and second.session.creature_index_of("crab") < 0,
		"the tag it was renamed to is the one the tree holds")
	_check(renamed.loaded_id == "hermit_crab"
		and renamed.get_parent().window_title() == "Creature template - hermit_crab",
		"and the window and its title follow the new tag")
	_type(renamed, ID_EDIT, "Hermit_Crab")
	_check(renamed.keep_draft().empty()
		and second.session.creature_index_of("hermit_crab") >= 0,
		"a tag typed back in capitals is the same record")
	_check(renamed.keep_draft().empty() and second.session.creature_index_of("hermit_crab") >= 0,
		"keeping again with nothing typed keeps the same record")

	# The list refuses to remove a creature an occupant still places.
	_select_row(second.get_node(LIST_ITEMS), "guard001")
	second._on_remove_creature()
	_check(second.session.creature_index_of("guard001") >= 0,
		"the list refuses to remove a creature an occupant places")
	_check(second.get_node(LIST_STATUS).text.find("still place it") >= 0,
		"and says why: " + second.get_node(LIST_STATUS).text)
	_select_row(second.get_node(LIST_ITEMS), "hermit_crab")
	second._on_remove_creature()
	_check(second.session.creature_index_of("hermit_crab") < 0, "one nothing places is removed")
	_check(second.get_node(LIST_STATUS).text.find("Removed") >= 0,
		"and the line says it is waiting for Save: " + second.get_node(LIST_STATUS).text)
	_check(_window_queued(renamed), "the window that was open on it goes with the record")

	# A node gone from the tree while the window holds typing is put back by
	# keeping; one gone with nothing typed simply goes.
	var held = _open_window(host, second.session, "seer")
	_type(held, NAME_EDIT, "The Seer of Ash")
	second.session.remove_creature("seer")
	_check(not held.get_parent().is_queued_for_deletion(), "a window holding a change stays")
	_check(held.get_node(STATUS).text.find("another window") >= 0,
		"and says the creature was changed elsewhere")
	_check(not held.confirm_close(), "it still refuses to close")
	_check(held.keep_button.text == "Put it back", "and the question offers to put it back")
	_check(held.get_node(QUESTION).dialog_text.find("not in the creature templates any more") >= 0,
		"saying what it is being asked about")
	held._on_close_action("keep")
	_check(second.session.creature_index_of("seer") >= 0, "keeping puts the removed creature back")
	_check(second.session.creature_for("seer")["name"]["default"] == "The Seer of Ash",
		"with the change the window was holding")
	yield(get_tree(), "idle_frame")
	_check(not is_instance_valid(held), "and the window goes once the record is back")

	var vacant = _open_window(host, second.session, "seer")
	second.session.remove_creature("seer")
	_check(vacant.get_parent().is_queued_for_deletion(),
		"a window whose record is removed with nothing typed in it goes")
	yield(get_tree(), "idle_frame")

	# A window opened on a creature with no section window holding the file reads
	# the file itself and can write it: the module tree opens a creature's window
	# alone, so this window is the one that holds the file's work then.
	var lone_path = folder + "/Lone.json"
	var lone_doc = api.empty_document()
	lone_doc["creatures"] = {"creature_definitions": [
		{"id": "loner", "name": {"default": "Loner"}}]}
	_write_json(lone_path, lone_doc)
	CurrentModule.open(lone_path)
	var lone_panel = PANEL.instance()
	host.add_child(lone_panel)
	var alone = WINDOW.instance()
	lone_panel.add_child(alone)
	_check(ItemSession.find(host, lone_path) == null, "no window holds the lone file yet")
	alone.show_node("loner")
	_check(alone.session != null and alone.session.path == lone_path,
		"a window with no session held for the file reads it itself")
	_check(ItemSession.find(host, lone_path) == alone.session,
		"and is the session a window opened later joins")
	_check(alone.get_node(ID_EDIT).text == "loner", "showing the record it was opened on")
	_check(alone.get_node(STATUS).text == "Editing loner",
		"the line says what is being edited: " + alone.get_node(STATUS).text)
	_check(alone.get_node("StatusBar/CommitRow/SaveButton") == null,
		"and the window carries no Save of its own: writing the module is the File menu's")
	_type(alone, NAME_EDIT, "The Lonely One")
	_check(alone._on_save(), "Save writes the section with no section window open")
	_check(_creature_name(api.load_path(lone_path).doc, "loner") == "The Lonely One",
		"with what its form held in the file")
	_check(not alone.get_node(MODIFIED).visible, "clearing the modified mark")
	_check(alone.get_node(STATUS).text.find("Saved") >= 0,
		"and saying so: " + alone.get_node(STATUS).text)
	# A close merges into the tree and never writes the file: the frame keeps the
	# session for the run, so the closed window's change is still there, and only
	# Save, a module change or quitting turns it into a file.
	_type(alone, NAME_EDIT, "The Lonely Two")
	_check(not alone.confirm_close(), "closing with a change asks")
	_check(alone.keep_button.text == "Keep changes",
		"and offers to merge it, not to save it: " + alone.keep_button.text)
	var lone_session = alone.session
	alone._on_close_action("keep")
	_check(alone.get_parent().is_queued_for_deletion(), "keeping closes the window")
	yield(get_tree(), "idle_frame")
	_check(_creature_name(api.load_path(lone_path).doc, "loner") == "The Lonely One",
		"without writing what was typed after the last Save")
	_check(ItemSession.find(host, lone_path) == lone_session,
		"the frame keeps the session the window merged into")
	var reopened = _open_window(host, null, "loner")
	_check(reopened.get_node(NAME_EDIT).text == "The Lonely Two",
		"a window opened later joins the merged tree")
	_check(reopened._on_save(), "and its Save writes what the closed window merged")
	_check(_creature_name(api.load_path(lone_path).doc, "loner") == "The Lonely Two",
		"into the file")
	reopened.get_parent().free()
	CurrentModule.open(path)
	yield(get_tree(), "idle_frame")

	# The close guard is the file's work, not the widget's.
	var closer = LIST.instance()
	add_child(closer)
	closer._open_current()
	_check(closer.confirm_close(), "a clean creatures window may close")
	closer._on_add_creature()
	_check(not closer.confirm_close(), "an edited one refuses")
	_check(closer.get_node(QUESTION).visible, "and puts the question up")
	_check(closer.get_node(QUESTION).get_ok().text == "Discard"
		and closer.get_node(QUESTION).get_cancel().text == "Stay",
		"offering to discard and to stay")
	closer.queue_free()

	# Clean up the windows this list opened before the file is read again. The
	# renamed creature's window went when the list removed the record.
	if is_instance_valid(window):
		window.get_parent().free()
	if is_instance_valid(renamed):
		renamed.get_parent().free()
	second_panel.free()
	yield(get_tree(), "idle_frame")

	# The creatures and items windows are two windows on one file: whichever
	# opened first owns the session, and either Save writes both sections.
	var pair_panel = PANEL.instance()
	host.add_child(pair_panel)
	var items = WIZARD.instance()
	pair_panel.add_child(items)
	var animal_panel = PANEL.instance()
	host.add_child(animal_panel)
	var creatures = LIST.instance()
	animal_panel.add_child(creatures)
	_check(creatures.session == items.session, "the two editors share the file's session")
	creatures.session.merge_creature("extra_person", {"id": "extra_person", "name": {"default": "Extra"}})
	_check(items.session.creature_index_of("extra_person") >= 0,
		"a creature written in one window is in the other's tree")
	# A Save is a save of the module in memory: typing still held in another open
	# window is merged into the tree before this window's write.
	var typing = _open_window(host, creatures.session, "creature_1")
	_type(typing, NAME_EDIT, "Newcomer")
	_check(creatures._on_save(), "either editor saves the file")
	var both = api.load_path(path).doc
	_check(_creature_name(both, "creature_1") == "Newcomer",
		"including what a window still held, merged by this window's Save")
	var held_ids = []
	for record in api.creatures_of(both):
		held_ids.append(str(record.get("id", "")))
	_check(held_ids == ["guard001", "creature_1", "creature_2", "extra_person"],
		"with the creatures the session held, in its order: " + str(held_ids))
	_check(api.definitions_of(both).size() == 1 and both["items"].has("item_definitions"),
		"and the items section beside them")
	creatures.session.merge_creature("extra_person_2", {"id": "extra_person_2", "name": {"default": "Other"}})
	_check(items._on_save(), "the items window saves the creature records too")
	var again = api.load_path(path).doc
	_check(_has_creature(again, "extra_person_2"), "with the creature written in this window's tree")
	animal_panel.free()
	pair_panel.free()
	yield(get_tree(), "idle_frame")

	# A module whose items already have a fault still has its creatures written:
	# the window owns the creatures section, gates on that section's rules, and
	# reports the rest rather than refusing the write (ModuleEditor.md §8 q12).
	var faulty_path = folder + "/Faulty.json"
	var faulty = api.empty_document()
	faulty["items"] = {"item_definitions": [
		{"id": "gem", "name": {"default": "Gem"},
			"aspects": {"container": {"slots": "four"}}}]}
	faulty["creatures"] = {"creature_definitions": [
		{"id": "guard", "name": {"default": "Guard"}}]}
	_write_json(faulty_path, faulty)
	CurrentModule.open(faulty_path)
	var fault_panel = PANEL.instance()
	host.add_child(fault_panel)
	var fault_editor = LIST.instance()
	fault_panel.add_child(fault_editor)
	_check(not api.validate(fault_editor.session.doc, true).empty(),
		"the fault in the items section is a problem the whole document has")
	_check(api.creature_errors(fault_editor.session.doc, true).empty(),
		"while the creatures section it owns is sound")
	fault_editor.session.merge_creature("scout", {"id": "scout", "name": {"default": "Scout"}})
	fault_editor._mark_modified()
	_check(fault_editor._on_save(), "Save writes the creatures beside the fault")
	_check(_has_creature(api.load_path(faulty_path).doc, "scout"),
		"and the creature is in the file")
	_check(fault_editor.get_node("StatusBar/CommitRow/ProblemsButton").visible,
		"while the rest of the document's problems are reported")
	_check(fault_editor.get_node(LIST_STATUS).text.find("elsewhere in the document") >= 0,
		"on the line that says what the save did: " + fault_editor.get_node(LIST_STATUS).text)
	fault_panel.free()
	yield(get_tree(), "idle_frame")

	# An empty module says there are no creatures; the first one defined makes the
	# section, and Save writes it.
	var empty_path = folder + "/Empty.json"
	_write_json(empty_path, api.empty_document())
	CurrentModule.open(empty_path)
	var empty_panel = PANEL.instance()
	host.add_child(empty_panel)
	var empty_editor = LIST.instance()
	empty_panel.add_child(empty_editor)
	_check(empty_editor.get_node("Master/EmptyLabel").visible,
		"a module with no creatures says so")
	_check(_row_count(empty_editor) == 0, "and has no rows")
	empty_editor._on_add_creature()
	_check(empty_editor.session.creature_index_of("creature_1") >= 0,
		"the first Add makes the section")
	_check(empty_editor._on_save(), "and Save writes a file that had no creatures section")
	var made = api.load_path(empty_path)
	_check(made.ok and made.doc.has("creatures") and api.creatures_of(made.doc).size() == 1,
		"the section is in the file after the save")

	# A corrupt file is reported as a load failure and Save refuses rather than
	# overwriting what it could not parse.
	var broken_path = folder + "/Broken.json"
	var broken_file = File.new()
	broken_file.open(broken_path, File.WRITE)
	broken_file.store_string("{ \"creatures\": ")
	broken_file.close()
	CurrentModule.open(broken_path)
	var broken_panel = PANEL.instance()
	host.add_child(broken_panel)
	var broken = LIST.instance()
	broken_panel.add_child(broken)
	_check(broken.get_node(LIST_STATUS).text.find("Not loaded") >= 0,
		"a corrupt file is reported as a load failure")
	_check(broken.get_node("Master/EmptyLabel").text.find("could not be read") >= 0,
		"and the list says it could not be read")
	_check(not broken._on_save(), "Save refuses over a corrupt file")

	# With no module there is nothing to edit.
	Directory.new().remove(CurrentModule.settings_path)
	CurrentModule.start([])
	var none_panel = PANEL.instance()
	host.add_child(none_panel)
	var none = LIST.instance()
	none_panel.add_child(none)
	_check(none.session.path == "" and none.get_node(LIST_STATUS).text.find("No module open") == 0,
		"with no module the window says to open one")
	_check(not none._on_save(), "and Save refuses")

	print("--- %d failure(s) ---" % failures)
	if failures > 0:
		OS.exit_code = 1
	get_tree().quit()


func _open_window(host: Node, session, id: String):
	var panel = PANEL.instance()
	host.add_child(panel)
	var window = WINDOW.instance()
	panel.add_child(window)
	window.show_node(id, session)
	return window


func _creature_window(host: Node, id: String):
	for content in WindowOpener.all_scenes(host, CREATURE_SCENE):
		if str(content.get_meta(WindowOpener.KEY_META, "")) == id:
			return content
	return null


func _row_genre(row: Node) -> String:
	var option = row.get_node(CARD_GENRE)
	var at = option.get_selected()
	return "" if at <= 0 else option.get_item_text(at)


func _window_queued(window) -> bool:
	return is_instance_valid(window) and window.get_parent().is_queued_for_deletion()


func _row_name(row: Node) -> String:
	return row.get_node(CARD_NAME).text


func _row_desc(row: Node) -> String:
	return row.get_node(CARD_DESC).text


# What is written beside one of the fight block's own row names, or "" where the
# block draws no such row. A row is a name and whatever the form put next to it,
# so the value is the first label after the name.
func _fight_row_value(window, name: String) -> String:
	for row in window.get_node(FIGHT_BOX).get_children():
		var label = row.get_child(0)
		if label is Label and label.text == name:
			for child in row.get_children():
				if child != label and child is Label:
					return child.text
	return ""


# Whether the row a name heads holds a field a hand could type into, which the
# converter's receipt must not: it is shown, never written.
func _fight_row_has_field(window, name: String) -> bool:
	for row in window.get_node(FIGHT_BOX).get_children():
		var label = row.get_child(0)
		if label is Label and label.text == name:
			for child in row.get_children():
				if child is LineEdit or child is SpinBox:
					return true
	return false


func _select_genre(option: OptionButton, genre: String) -> void:
	for i in range(option.get_item_count()):
		if option.get_item_text(i) == genre:
			option.select(i)
			return


# Types into a field: the value, and the signal a hand on it would send.
func _type(window, node_path: String, text: String) -> void:
	var field = window.get_node(node_path)
	field.text = text
	field.emit_signal("text_changed", text)


# Picks a conversation the way the popup does: the item's press carries the id the
# item was added with, and the metadata beside it is the resref.
func _pick_conversation(window, resref: String) -> void:
	var popup = window.get_node(CONVERSATION_PICKER).get_popup()
	for index in range(popup.get_item_count()):
		if str(popup.get_item_metadata(index)) == resref:
			popup.emit_signal("id_pressed", index)
			return


# Picks a row the way a hand does: selecting it in the tree is what the list
# reads as a pick, and the signal is what a tree says when one is picked.
func _select_row(tree: Tree, id: String) -> void:
	var row = tree.get_root().get_children()
	while row != null:
		if str(row.get_metadata(0)) == id:
			row.select(0)
			tree.emit_signal("item_selected")
			return
		row = row.get_next()


func _row_count(window) -> int:
	var tree = window.get_node(LIST_ITEMS)
	var root = tree.get_root()
	if root == null:
		return 0
	var count = 0
	var row = root.get_children()
	while row != null:
		count += 1
		row = row.get_next()
	return count


func _creature_name(doc: Dictionary, id: String) -> String:
	for definition in api.creatures_of(doc):
		if typeof(definition) == TYPE_DICTIONARY and str(definition.get("id", "")) == id:
			return str(definition.get("name", {}).get("default", ""))
	return ""


func _has_creature(doc: Dictionary, id: String) -> bool:
	for definition in api.creatures_of(doc):
		if typeof(definition) == TYPE_DICTIONARY and str(definition.get("id", "")) == id:
			return true
	return false


func _record_of(doc: Dictionary, id: String) -> Dictionary:
	for definition in api.creatures_of(doc):
		if typeof(definition) == TYPE_DICTIONARY and str(definition.get("id", "")) == id:
			return definition
	return {}


# The words the record states as the ones a player is shown, as they stand: {}
# where it states none, which is how the schema spells "no description".
func _description_of(doc: Dictionary, id: String):
	var words = _record_of(doc, id).get("description", {})
	return words if typeof(words) == TYPE_DICTIONARY else {}


func _fight_of(doc: Dictionary, id: String) -> Dictionary:
	var block = _record_of(doc, id).get("fight", {})
	return block if typeof(block) == TYPE_DICTIONARY else {}


# The ability each row of the block states, in the order the form drew them:
# "" for a row the author has not answered, which is the menu's own first item.
func _ability_ids(window) -> Array:
	var ids = []
	for row in window.ability_rows:
		var option = row["ability"]
		var at = option.get_selected()
		ids.append("" if at <= 0 else option.get_item_text(at))
	return ids


# Picks an ability the way a hand does: the menu's own signal, which is what
# the form reads as an edit.
func _pick_ability(row: Dictionary, ability: String) -> void:
	var option = row["ability"]
	for i in range(option.get_item_count()):
		if option.get_item_text(i) == ability:
			option.select(i)
			option.emit_signal("item_selected", i)
			return


func _score(window, at: int, value: int) -> void:
	var box = window.ability_rows[at]["score"]
	box.value = value
	box.emit_signal("value_changed", value)


func _module() -> Dictionary:
	var doc = api.empty_document()
	doc["items"] = {"item_definitions": [{"id": "potion", "name": {"default": "Potion"}}]}
	doc["creatures"] = {"creature_definitions": [
		{"id": "guard001", "name": {"default": "Sebastian",
			"overrides": [{"genre": "FANTASY", "value": "Sebastian the Bold"}]},
			"description": {"default": "A tall man in a sailor's coat.",
				"overrides": [{"genre": "MYSTERY", "value": "A man who will not say."}]},
			"conversation": "seb_dialog", "level": 3},
		{"id": "crab", "name": {"default": "Crab"}},
		{"id": "seer", "name": {"default": "Seer"}},
	]}
	doc["conversations"] = {"conversation_definitions": [
		{"id": "seb_dialog", "entries": [
			{"id": "e00", "text": "Well met, traveller.",
				"options": [{"label": "Farewell."}]},
		]},
	]}
	doc["regions"] = [{
		"name": "Realm",
		"description": "",
		"locations": [{
			"name": "Island",
			"description": "",
			"spaces": [{
				"id": "Shore_001",
				"action": "ShowText",
				"action_params": [],
				"text": "",
				"options": [],
				"occupants": [{"id": "guard_place", "creature": "guard001"}],
			}],
		}],
	}]
	return doc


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
