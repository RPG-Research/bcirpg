#ITEM DESCRIPTION WINDOW TEST:
#	Checks the window opened on one item of a module's items section: that it shows
#	the node it was opened on, that what it holds is kept in the tree the session
#	owns rather than written on a close, that closing asks about it - in other
#	words when the node is gone by then - that the window that owns the file asks
#	it to keep before it writes and puts it away when it goes, and that a window
#	opened with no items window beside it reads the file itself and its Save
#	writes the section.
#	Run: godot3 --no-window --path Main res://test_scripts/item_description_test.tscn

extends Node

const WIZARD = preload("res://screens/wizards/item_creation/item_creation_wizard.tscn")
const WINDOW = preload("res://screens/wizards/item_creation/item_description.tscn")
const FORM = preload("res://screens/wizards/item_creation/item_form.tscn")
const PANEL = preload("res://user_interface/PersistentWindow.tscn")
const ItemDocument = preload("res://middleware/items/ItemDocument.gd")
const ItemSession = preload("res://middleware/items/ItemSession.gd")

const ID_EDIT := "Scroll/VBox/Form/Rows/IdRow/IdEdit"
const NAME_EDIT := "Scroll/VBox/Form/Rows/NameRow/NameEdit"
const DESC_EDIT := "Scroll/VBox/Form/Rows/DescRow/DescEdit"
const STATUS := "StatusBar/CommitRow/StatusLabel"
const MODIFIED := "StatusBar/CommitRow/ModifiedLabel"
const QUESTION := "CloseDialog"

var failures = 0
var api = ItemDocument.new()
var path := ""
# How many times the form has said a field changed.
var changes = 0


func _ready() -> void:
	print("--- item description window test ---")
	var dir = Directory.new()
	dir.make_dir_recursive("user://item_description_test")
	path = ProjectSettings.globalize_path("user://item_description_test").rstrip("/") + "/Module_A.json"
	# A run keeps its own remembered module and settings, so it never reads or
	# writes the author's.
	CurrentModule.settings_path = "user://item_description_test/toolset.cfg"
	dir.remove(CurrentModule.settings_path)
	CurrentModule.start([])
	UiScale.settings_path = "user://item_description_test/ui_scale.cfg"
	dir.remove(UiScale.settings_path)
	UiScale.start()
	Settings.path = "user://item_description_test/settings.cfg"
	dir.remove(Settings.path)
	dir.remove(path)
	_write_json(path, _module())
	CurrentModule.open(path)

	# The window that owns the file, in a panel the way the frame puts it: the
	# window opened on one item joins the session it holds.
	var host = Control.new()
	host.rect_size = Vector2(1600, 1000)
	add_child(host)
	var owner_panel = PANEL.instance()
	host.add_child(owner_panel)
	var owner = WIZARD.instance()
	owner_panel.add_child(owner)
	var session = ItemSession.find(host, path)
	_check(session != null, "the items window holds the file's work")
	_check(session.path == path and session.doc.has("items"), "and holds the module it read")

	# What the window shows: the node it was opened on, and nothing else of the
	# file - the module's own fields belong to the window that owns the file.
	var first = _open_window(host, session, "sword")
	_check(first.get_node(ID_EDIT).text == "sword", "the window shows the item's tag")
	_check(first.get_node(NAME_EDIT).text == "Iron Sword", "and its default name")
	_check(first.get_node(DESC_EDIT).text == "A blade of the old realm",
		"and its description")
	_check(first.get_node_or_null("Scroll/VBox/Master") == null,
		"it carries none of the file's own fields")
	_check(first.get_node_or_null("StatusBar/CommitRow/SaveButton") == null,
		"and carries no Save of its own: writing the module is the File menu's")
	_check(first.get_parent().window_title() == "Item - sword",
		"and says which item it is in the window's title")
	_check(not first.has_draft(), "a window just opened holds no change")
	_check(not first.get_node(MODIFIED).visible, "and marks nothing")

	# The window opens down the right side, where the list its row is on stays
	# readable beside it, and no further than the app window reaches: a panel past
	# the edge would put its own resize borders out of reach. The floor is what it
	# can be dragged down to.
	var room = Control.new()
	room.rect_size = Vector2(1200, 900)
	add_child(room)
	var sized_panel = PANEL.instance()
	room.add_child(sized_panel)
	var sized = WINDOW.instance()
	sized_panel.add_child(sized)
	var across = sized_panel.rect_position.x + sized_panel.rect_size.x
	_check(sized_panel.rect_position.x > room.rect_size.x * 0.3 and across <= room.rect_size.x,
		"a window opens down the right side of the app window, and no further than it reaches")
	_check(sized_panel.rect_position.y > 0 and
		sized_panel.rect_position.y + sized_panel.rect_size.y <= room.rect_size.y,
		"clear of the frame's menu row and its own title bar, inside the bottom edge")
	_check(sized_panel.rect_min_size == Vector2(430, 320),
		"with a floor it can be dragged down to: " + str(sized_panel.rect_min_size))
	room.queue_free()

	# A change is held in the form and not in the tree: the window that owns the
	# file is the one that writes, and this one hands its node back when it closes.
	_type(first, NAME_EDIT, "Bright Sword")
	_check(first.has_draft(), "typing in the form leaves the window holding a change")
	_check(first.get_node(MODIFIED).visible, "which the bar marks")
	_check(session.modified, "and is unwritten work in the file as well")
	_check(str(session.definition_for("sword")["name"]["default"]) == "Iron Sword",
		"while the tree still holds what the file did")

	# Closing asks. The question is up while the window is holding a change, and the
	# window stays until it is answered.
	_check(not first.confirm_close(), "a window holding a change refuses to close")
	var question = first.get_node(QUESTION)
	_check(question.visible, "and puts the question up")
	_check(question.get_ok().text == "Discard", "offering to drop the change")
	_check(question.get_cancel().text == "Stay", "to stay instead")
	_check(first.keep_button.text == "Keep changes", "and to keep it")
	_check(not first.get_parent().is_queued_for_deletion(), "the window stays while it is asked")

	first._on_close_action("keep")
	_check(str(session.definition_for("sword")["name"]["default"]) == "Bright Sword",
		"keeping puts the change in the tree the items window owns")
	_check(not first.has_draft(), "and the window holds nothing more")
	_check(first.get_parent().is_queued_for_deletion(), "so the window goes")
	yield(get_tree(), "idle_frame")
	_check(not is_instance_valid(first), "the window and its panel are gone")

	# A changed tag is a rename: the old record goes with it, under the rule the
	# session states once for every window that keeps a record. The window goes on
	# holding the record under the tag that was kept, so a second keep is the same
	# record rather than a second one.
	var renamed = _open_window(host, session, "torch")
	_type(renamed, ID_EDIT, "lantern")
	_check(renamed.keep_draft().empty(), "a window keeps a renamed item")
	_check(session.index_of("lantern") >= 0 and session.index_of("torch") < 0,
		"the tag it was renamed to is the one the tree holds")
	_check(renamed.loaded_id == "lantern", "and the window holds it under its new tag")
	_check(renamed.get_parent().window_title() == "Item - lantern", "which the title follows")
	_check(not renamed.has_draft() and session.modified,
		"a window that has just kept its item holds nothing, while the file is marked unwritten")
	_check(renamed.get_node(MODIFIED).visible, "and the bar's mark is the file's, not the window's")
	_check(renamed.keep_draft().empty() and session.index_of("lantern") >= 0,
		"keeping again with nothing typed keeps the same record")

	# An item a placement names is renamed with what places it: the session rewrites
	# the provisions, so the document still loads under the new tag.
	var placed = _open_window(host, session, "sword")
	_type(placed, ID_EDIT, "bright_sword")
	var swept = placed.keep_draft()
	_check(swept.empty(), "renaming an item a placement names keeps it: " + str(swept))
	_check(session.index_of("bright_sword") >= 0 and session.index_of("sword") < 0,
		"under the tag the window now holds")
	_check(str(session.doc["regions"][0]["locations"][0]["spaces"][0]["provisions"][0]["id"])
		== "bright_sword", "and the provision that placed it follows the new tag")
	_check(not placed.has_draft(), "with the window holding nothing more")
	placed.get_parent().free()

	# A rename onto a tag another item holds is the one rename refused: the record
	# stays where the file defines it, and the author's other change is kept with it.
	var taken = _open_window(host, session, "bright_sword")
	_type(taken, ID_EDIT, "gem")
	_type(taken, NAME_EDIT, "Bright Sword of Ash")
	var refused = taken.keep_draft()
	_check(refused.size() == 1 and str(refused[0]).find("already used") >= 0,
		"renaming an item onto another's tag is refused: " + str(refused))
	_check(session.index_of("bright_sword") >= 0 and session.index_of("gem") >= 0,
		"and both records stay under the tags the document defines")
	_check(str(session.definition_for("bright_sword")["name"]["default"]) == "Bright Sword of Ash",
		"with the rest of the edit kept")
	taken.get_parent().free()

	# The tag it came from is free again, so the fixture is put back as it was for
	# the checks below, the provision following the name a second time.
	var restored = _open_window(host, session, "bright_sword")
	_type(restored, ID_EDIT, "sword")
	_check(restored.keep_draft().empty() and session.index_of("sword") >= 0,
		"and a rename back to the tag it came from is taken")
	restored.get_parent().free()

	# The tag is checked as it is typed, so a blank or a tag another item holds
	# shows beside the row before the window is kept: early news, the same rule the
	# session enforces when it is kept.
	var marked = _open_window(host, session, "sword")
	_type(marked, ID_EDIT, "gem")
	_check(marked.form.id_mark.visible
		and marked.form.id_mark.text.find("already used by another item") >= 0,
		"the mark beside the tag says another item holds it: " + marked.form.id_mark.text)
	_type(marked, ID_EDIT, "")
	_check(marked.form.id_mark.visible and marked.form.id_mark.text.find("missing or empty") >= 0,
		"and that a blank tag is no tag at all")
	_type(marked, ID_EDIT, "sword")
	_check(not marked.form.id_mark.visible, "while the record's own tag is not a duplicate of itself")
	marked.get_parent().free()

	# A form that is not ready keeps nothing: the window stays with the problems on
	# the bar, and the question comes down rather than covering the form to be fixed.
	var half = _open_window(host, session, "gem")
	_type(half, ID_EDIT, "")
	var problems = half.keep_draft()
	_check(problems.size() == 1 and problems[0] == "item tag is required",
		"a form with no tag keeps nothing: " + str(problems))
	half.confirm_close()
	half._on_close_action("keep")
	_check(half.get_node(STATUS).text.find("Not kept: item tag is required") >= 0,
		"a refused keep is on the bar: " + half.get_node(STATUS).text)
	_check(not half.get_parent().is_queued_for_deletion(), "and the window stays to be fixed")
	_check(not half.get_node(QUESTION).visible, "with the question out of the way")
	half.get_parent().free()

	# A node the tree no longer holds is a window with nothing left to be: with
	# nothing typed in it there is nothing to keep and nothing to lose, so it goes.
	var vacant = _open_window(host, session, "gem")
	session.remove("gem")
	_check(vacant.get_parent().is_queued_for_deletion(),
		"a window whose item is removed with nothing typed in it goes")
	yield(get_tree(), "idle_frame")

	# With a change held it stays, says what happened, and asks in the words of the
	# case: keeping puts the node back, which is the one way a removed node returns.
	var held = _open_window(host, session, "lantern")
	_type(held, NAME_EDIT, "Lantern of Ash")
	session.remove("lantern")
	_check(not held.get_parent().is_queued_for_deletion(), "a window holding a change stays")
	_check(held.get_node(STATUS).text.find("another window") >= 0,
		"and says the item was changed elsewhere: " + held.get_node(STATUS).text)
	_check(not held.confirm_close(), "it still refuses to close")
	_check(held.keep_button.text == "Put it back", "and the question offers to put the item back")
	_check(held.get_node(QUESTION).dialog_text.find("not in the items any more") >= 0,
		"saying what it is being asked about")
	held._on_close_action("keep")
	_check(session.index_of("lantern") >= 0, "keeping puts the removed item back")
	_check(str(session.definition_for("lantern")["name"]["default"]) == "Lantern of Ash",
		"with the change the window was holding")
	yield(get_tree(), "idle_frame")
	_check(not is_instance_valid(held), "and the window goes once the node is back")

	# The form follows the tree when it is not holding typing of its own, and a node
	# that was reloaded under it is filled from the file rather than kept.
	var following = _open_window(host, session, "sword")
	session.merge("sword", {"id": "sword", "name": {"default": "Bitter Sword"}})
	_check(following.get_node(NAME_EDIT).text == "Bitter Sword",
		"a window holding nothing is filled from the tree when its node moves")
	_type(following, NAME_EDIT, "Keen Sword")
	session.merge("sword", {"id": "sword", "name": {"default": "Blunt Sword"}})
	_check(following.get_node(NAME_EDIT).text == "Keen Sword",
		"while a window holding typing keeps it, and says so")
	_check(following.get_node(STATUS).text.find("another window") >= 0,
		"in the line that says a close will ask: " + following.get_node(STATUS).text)

	# The window that owns the file writes what every window holds: Save asks each
	# item window to keep first, so nothing typed in one is left out of the file.
	_check(owner._on_save(), "the items window saves with an item window open")
	var written = api.load_path(path)
	_check(written.ok, "and the file it writes can be read back")
	_check(_name_of(written.doc, "sword") == "Keen Sword",
		"with the change held in the item window in it")
	_check(_name_of(written.doc, "iron") == "Iron Shield",
		"and the rest of the section as the items window holds it")
	_check(following.get_node(NAME_EDIT).text == "Keen Sword",
		"the item window's form left as the author had it")

	# A window that cannot keep is a problem like any other, and the file is not
	# written: the message names the window the form to fix is in.
	_type(following, ID_EDIT, "")
	_check(not owner._on_save(), "Save is refused while an item window's form is not ready")
	_check(owner.get_node("StatusBar/CommitRow/StatusLabel").text.find("Item - sword") >= 0,
		"and the refusal names the window it is about: " +
			owner.get_node("StatusBar/CommitRow/StatusLabel").text)
	_check(owner.get_node("StatusBar/CommitRow/StatusLabel").text.find("item tag is required") >= 0,
		"with the form's own problem")
	following.get_parent().free()

	# The window is that tag's window: coming back to the item it already holds does
	# not fill the form again over what is typed in it.
	var again = _open_window(host, session, "sword")
	_type(again, DESC_EDIT, "A blade the author is still writing")
	again.show_node("sword", session)
	_check(again.get_node(DESC_EDIT).text == "A blade the author is still writing",
		"asking for the item a window already holds leaves what is typed in it")
	again.get_parent().free()

	# The form is the one place a record is typed, so the fields it draws are
	# checked here: the switches that grey a row rather than take it away, what a
	# cleared or switched-off field does to the record, the two kinds of card, the
	# two numbers a fight reads off what is worn (a weapon's flat modifier and an
	# equip's defence), the effect and cost a use carries, and the record the form
	# hands back - the fields it draws written, and everything it does not draw
	# left as the file had it.
	var form_host = Control.new()
	add_child(form_host)
	var form = FORM.instance()
	form_host.add_child(form)
	form.connect("changed", self, "_count_change")
	changes = 0
	form.populate(_wand())
	_check(changes == 0, "filling the form is not an edit")
	_check(form.weapon_check.pressed and form.damage_edit.text == "1d4",
		"the form shows the record's weapon and its damage")
	_check(form.damage_mod_spin.value == 2 and form.damage_mod_spin.editable,
		"and the flat modifier the fight adds while it is worn")
	_check(form.range_option.get_item_text(form.range_option.get_selected()) == "ranged"
		and form.max_range_spin.value == 30 and form.max_range_spin.editable,
		"and the range it was written with, the picker holding the distance open")
	_check(form.damage_backend_spin.value == 0,
		"a damage number the file wrote as words reads as no number yet")
	_check(form.damage_backend_spin.editable and form.damage_backend_spin.modulate.a == 1.0,
		"and the number's box is drawn live beside the notation")
	form.damage_backend_spin.value = 12
	_pick_range(form, "melee")
	_check(not form.max_range_spin.editable and form.max_range_spin.value == 30,
		"picking a melee range keeps the distance and takes the field out of reach")
	_check(form.max_range_spin.modulate.a < 1.0 and form.weapon_fields.modulate.a == 1.0,
		"the distance dims on its own while the rest of the weapon row stays lit")
	var ranged_off_errors = []
	var ranged_off = form.record(ranged_off_errors)
	_check(ranged_off_errors.empty(), "a record the form can build has no problems")
	_check(ranged_off["aspects"]["weapon"]["range"]["type"] == "melee"
		and not ranged_off["aspects"]["weapon"]["range"].has("max_range"),
		"a melee weapon keeps its range and states no distance: "
			+ str(ranged_off["aspects"]["weapon"]["range"]))
	_check(ranged_off["aspects"]["weapon"]["damage"]["backend"] == 12,
		"the damage number the author entered is written beside the notation")
	_check(ranged_off["aspects"]["weapon"]["damage_modifier"] == 2,
		"and the drawn modifier is written back as it came")
	_check(ranged_off["aspects"]["charges"]["recharge"] == "dawn",
		"while a key of an aspect the form does not draw is left as it was")
	form.damage_backend_spin.value = 0
	_check(form.record([])["aspects"]["weapon"]["damage"]["backend"] == null,
		"a damage number cleared to none is written as no number, not as 0")
	_pick_range(form, "(none)")
	_check(not form.record([])["aspects"]["weapon"].has("range"),
		"(none) takes the whole of the range out of the record")
	_pick_range(form, "thrown")
	_check(form.max_range_spin.editable
		and form.record([])["aspects"]["weapon"]["range"]["max_range"] == 30,
		"a thrown weapon reaches to a distance too, and the one it had comes back")
	_pick_range(form, "ranged")
	form.damage_mod_spin.value = 0
	_check(not form.record([])["aspects"]["weapon"].has("damage_modifier"),
		"a modifier cleared to nothing comes out of the record")
	form.damage_mod_spin.value = 2

	form.weapon_check.pressed = false
	_check(form.weapon_fields.visible and form.weapon_fields.modulate.a < 1.0
		and not form.damage_edit.editable and not form.damage_mod_spin.editable
		and form.range_row.modulate.a < 1.0 and not form.max_range_spin.editable,
		"turning Weapon? off greys its rows rather than taking them away")
	var without_weapon = form.record([])
	_check(not without_weapon["aspects"].has("weapon"),
		"and the aspect comes out of the record")
	_check(without_weapon["aspects"]["scripts"] == ["wand_equip"],
		"while an aspect the form still draws nothing of stays as it was")
	_check(without_weapon["aspects"].has("plot"),
		"and the plot switch is an aspect of its own, written while it is on")
	form.weapon_check.pressed = true
	form.damage_edit.text = ""
	var no_damage = []
	form.record(no_damage)
	_check(no_damage.has("a weapon needs damage dice"),
		"a weapon with no damage is refused: " + str(no_damage))
	form.damage_edit.text = "1d4"

	_check(form.equip_check.pressed
		and form.slot_option.get_item_text(form.slot_option.get_selected()) == "hand",
		"the form shows the slot the item is worn in")
	_check(form.defense_edit.text == "+2" and form.defense_backend_spin.value == 2,
		"and the defence it adds while it is worn, both halves of the level")
	var tail = _wand()
	tail["aspects"]["equip"]["slot"] = "tail"
	form.populate(tail)
	var last_slot = form.slot_option.get_item_count() - 1
	_check(form.slot_option.get_item_text(last_slot) == "tail"
		and form.slot_option.get_selected() == last_slot,
		"a slot the list does not name is offered as written and picked")
	_check(form.record([])["aspects"]["equip"]["slot"] == "tail",
		"and saved back unchanged")
	form.defense_edit.text = ""
	form.defense_backend_spin.value = 0
	_check(not form.record([])["aspects"]["equip"].has("defense"),
		"a defence cleared to nothing comes out of the record")
	form.defense_edit.text = "+2"
	form.defense_backend_spin.value = 0
	_check(form.record([])["aspects"]["equip"]["defense"]["backend"] == null,
		"and one with a notation and no number yet is written with a null backend")
	form.defense_backend_spin.value = 2

	form.equip_check.pressed = false
	_check(form.defense_row.modulate.a < 1.0 and not form.defense_edit.editable,
		"turning Equippable? off greys the defence row with the slot")
	var without_equip = form.record([])
	_check(not without_equip["aspects"].has("equip"),
		"and the whole aspect comes out, defence and all")
	form.equip_check.pressed = true
	_check(form.container_check.pressed and form.slots_spin.value == 4,
		"the form shows how many things a container holds")
	_check(form.charges_check.pressed and form.charges_spin.value == 3,
		"and how many charges it carries")
	_check(form.breakable_check.pressed and form.hit_points_spin.value == 15
		and form.hardness_spin.value == 5,
		"and what a bash takes off it, and what is blunted by first")
	_check(form.record([])["aspects"]["breakable"]["cracked"] == true,
		"with the part of the aspect the form does not draw left as it was")
	form.hit_points_spin.value = 20
	form.hardness_spin.value = 8
	var tougher = form.record([])["aspects"]["breakable"]
	_check(tougher["hp"] == 20 and tougher["hardness"] == 8,
		"an edit to either number is written onto the record")
	form.hardness_spin.value = 0
	_check(not form.record([])["aspects"]["breakable"].has("hardness"),
		"a hardness cleared to none comes out, the damage not being blunted")
	form.hardness_spin.value = 5
	form.breakable_check.pressed = false
	_check(form.breakable_fields.visible and form.breakable_fields.modulate.a < 1.0
		and not form.hit_points_spin.editable,
		"turning Breakable? off greys its row rather than taking it away")
	var unbreakable = form.record([])
	_check(not unbreakable["aspects"].has("breakable"),
		"and the whole aspect comes out of the record")
	form.breakable_check.pressed = true
	_check(form.hit_points_spin.value == 20 and form.hardness_spin.value == 5,
		"ticking it again brings the numbers back, held while the box was off")
	changes = 0
	form.breakable_check.emit_signal("toggled", true)
	_check(changes == 1, "and the switch says the form changed")

	# A definition's own switches: whether it stacks at all, and whether it is the
	#	story's to keep rather than the player's to trade. Both are written as true
	#	or left out, never as false (ItemSchemas.md §4).
	_check(form.stackable_check.pressed, "the form shows that the item stacks")
	form.stackable_check.pressed = false
	_check(not form.record([]).has("stackable"),
		"and unticking it leaves the key out rather than writing false")
	form.stackable_check.pressed = true
	_check(form.record([])["stackable"] == true, "ticking it writes it as true")
	_check(form.plot_check.pressed, "and shows a plot item's switch as on")
	form.plot_check.pressed = false
	_check(not form.record([])["aspects"].has("plot"),
		"turning it off takes the aspect out of the record")
	form.plot_check.pressed = true
	_check(form.record([])["aspects"]["plot"] == true, "and ticking it writes it as true")

	# The item's own pre-check: a capability the character must have, the
	#	threshold they are compared against, and what they are told when they fall
	#	short. The threshold is a level, so both halves are drawn.
	_check(form.gate_check.pressed and form.gate_skill_edit.text == "Lores"
		and form.gate_level_edit.text == "3" and form.gate_level_spin.value == 30
		and form.gate_refusal_edit.text == "You cannot read it.",
		"the form shows the pre-check whole: its capability, its threshold and its refusal")
	# An array of objects is not compared by value in 3.5 (a Dictionary is equal to
	#	itself and nothing else), so the words are read as the file would spell
	#	them.
	_check(JSON.print(form.record([])["skill_gate"]["refusal"]["overrides"])
		== JSON.print([{"genre": "WEIRD", "value": "It will not answer you."}]),
		"with the words behind the refusal the form does not draw left as they were: "
			+ JSON.print(form.record([])["skill_gate"]["refusal"]))
	form.gate_skill_edit.text = ""
	var no_skill = []
	form.record(no_skill)
	_check(no_skill.has("a capability gate needs the capability it checks"),
		"a gate with no capability is refused: " + str(no_skill))
	form.gate_skill_edit.text = "Lores"
	form.gate_level_edit.text = ""
	form.gate_level_spin.value = 0
	_check(not form.record([])["skill_gate"].has("required_level"),
		"a threshold cleared to nothing comes out of the gate")
	form.gate_level_edit.text = "3"
	_check(form.record([])["skill_gate"]["required_level"]["backend"] == null,
		"and one with a notation and no number yet is written with a null backend")
	form.gate_level_spin.value = 30
	form.gate_check.pressed = false
	_check(not form.record([]).has("skill_gate"),
		"turning the pre-check off takes the whole of it out")
	_check(form.gate_row.modulate.a < 1.0 and not form.gate_skill_edit.editable
		and form.gate_level_row.modulate.a < 1.0 and form.gate_refusal_row.modulate.a < 1.0,
		"and greys its rows rather than taking them away")
	form.gate_check.pressed = true

	# Whether the kind is a player's to pick up at all: the first thing said about
	#	what a thing is, because the three numbers below it are a thing in a hand's
	#	and nothing else's (ItemSchemas.md §3-4). A flag like plot, and the three
	#	rows greyed rather than taken away while it is off.
	_check(form.takeable_check.pressed, "the form shows that the kind is a player's to pick up")
	form.takeable_check.pressed = false
	_check(form.cost_row.modulate.a < 1.0 and not form.cost_spin.editable
		and form.weight_row.modulate.a < 1.0 and form.resale_row.modulate.a < 1.0,
		"unticking it greys the price, the weight and the resale rather than taking them away")
	var scenery = form.record([])
	_check(not scenery["aspects"].has("takeable") and not scenery.has("economy"),
		"and a piece of the place states neither the kind nor an economy: " + str(scenery))
	form.takeable_check.pressed = true
	_check(form.cost_spin.value == 25 and form.record([]).has("economy"),
		"ticking it again gives the numbers back, held while the box was off")
	_check(form.record([])["aspects"]["takeable"] == true,
		"and writes the kind as takeable when it is")

	# What the thing is worth: three plain numbers with no unit settled yet
	#	(#120), each written whole and each left out when it is 0.
	_check(form.cost_spin.value == 25 and form.weight_spin.value == 1
		and form.resale_spin.value == 10,
		"the form shows what the thing costs, weighs and is worth in resale")
	form.cost_spin.value = 0
	_check(not form.record([])["economy"].has("cost"),
		"a price cleared to none comes out, the other two staying")
	form.cost_spin.value = 0
	form.weight_spin.value = 0
	form.resale_spin.value = 0
	_check(not form.record([]).has("economy"),
		"and an economy cleared whole comes out of the record")
	form.cost_spin.value = 40
	_check(form.record([])["economy"]["cost"] == 40,
		"with a price the author enters written as a number")
	form.cost_spin.value = 25
	form.weight_spin.value = 1
	form.resale_spin.value = 10

	var cards = form.override_cards.cards()
	_check(cards.size() == 2, "one card per genre the record overrides: " + str(cards.size()))
	_check(cards[0].genre() == "FANTASY" and cards[0].name_edit.text == "Wand of Ash",
		"a name override is a card for its genre")
	_check(cards[1].genre() == "WEIRD" and cards[1].desc_edit.text == "A weird wand.",
		"and so is a description for a genre the toolset does not list")
	_check(form.extra_genres.has("WEIRD"), "the genre the file uses is offered again")
	form._on_add_override()
	var no_genre = []
	form.record(no_genre)
	_check(no_genre.has("every genre override needs a genre"),
		"a card with no genre is refused: " + str(no_genre))
	cards = form.override_cards.cards()
	cards[2].select_genre("FANTASY")
	var twice = []
	form.record(twice)
	_check(twice.has("two genre overrides use FANTASY"),
		"and two cards on one genre are refused: " + str(twice))
	cards[2].select_genre("SCIENCE_FICTION")
	cards[2].name_edit.text = "Wand of Embers"
	var with_override = form.record([])
	var written_override = ""
	for entry in with_override["name"]["overrides"]:
		if str(entry.get("genre", "")) == "SCIENCE_FICTION":
			written_override = str(entry.get("value", ""))
	_check(written_override == "Wand of Embers", "a card is written as an override of its genre")
	cards[2].name_edit.text = ""
	cards[2].desc_edit.text = ""
	var empty_override = []
	form.record(empty_override)
	_check(empty_override.has("the SCIENCE_FICTION override needs a name or a description"),
		"and a card with nothing on it is refused: " + str(empty_override))

	var uses = form.use_cards.cards()
	_check(uses.size() == 1 and uses[0].verb_edit.text == "wave"
		and uses[0].success_edit.text == "Sparkles.",
		"a use is a card for its verb and its message")
	_check(uses[0].stat_edit.text == "Health" and uses[0].amount_edit.text == "+5"
		and uses[0].amount_backend_spin.value == 5 and uses[0].charges_spent_spin.value == 1,
		"and for what it moves and what it costs")
	form._on_add_use()
	uses = form.use_cards.cards()
	var no_verb = []
	form.record(no_verb)
	_check(no_verb.has("every use needs a verb"), "a use with no verb is refused: " + str(no_verb))
	uses[1].verb_edit.text = "wave"
	var same_verb = []
	form.record(same_verb)
	_check(same_verb.has("two uses share the verb wave"),
		"and two uses on one verb are refused: " + str(same_verb))
	uses[1].verb_edit.text = "spark"
	var written_uses = form.record([])["uses"]
	_check(written_uses.size() == 2 and written_uses[1]["id"] == "spark",
		"a card is written as a use of its verb")
	_check(written_uses[0]["description"]["success"]["default"] == "Sparkles.",
		"with the message it shows kept")
	_check(written_uses[0]["effect"]["stats"] == ["Health"]
		and written_uses[0]["effect"]["amount"]["raw"] == "+5"
		and written_uses[0]["effect"]["amount"]["backend"] == 5,
		"and the effect it draws written as the record's list and level")
	_check(written_uses[0]["consumes"]["charges"] == 1, "and the charges it spends")
	_check(written_uses[0]["requires"]["carries"] == "key",
		"and the condition it asks before it happens")
	_check(written_uses[0]["effect"]["duration"]["raw"] == "one scene"
		and written_uses[0]["effect"]["duration"]["backend"] == null
		and written_uses[0]["resolution"]["kind"] == "check",
		"and the other level and the resolution it was written with read back")

	# The two forms a cost has are one field, and the card draws both: the box is
	#	the thing itself, the spinner the charges drawn off a pool
	#	(ItemSchemas.md §8, use_card.gd).
	var own_last = uses[0]
	_check(not own_last.itself_check.pressed,
		"a use that costs charges is drawn with the item-itself box unticked")
	own_last.itself_check.pressed = true
	_check(form.record([])["uses"][0]["consumes"] == true,
		"ticking it writes the other form: the use that is the thing's own last")
	_check(not own_last.charges_spent_spin.editable,
		"and puts the charges beside it out of reach, the two being one field")
	own_last.itself_check.pressed = false
	_check(form.record([])["uses"][0]["consumes"]["charges"] == 1,
		"unticking it brings the charges back, held while the box was ticked")
	uses[0].stat_edit.text = ""
	uses[0].amount_edit.text = ""
	uses[0].amount_backend_spin.value = 0
	uses[0].charges_spent_spin.value = 0
	var stripped_use = form.record([])["uses"][0]
	_check(not stripped_use["effect"].has("stats") and not stripped_use["effect"].has("amount")
		and not stripped_use.has("consumes"),
		"an effect and a cost cleared to nothing come out of the use")
	_check(stripped_use["effect"]["duration"]["raw"] == "one scene",
		"and the duration the file had comes back through the level it is drawn as")
	_check(stripped_use["description"]["success"]["default"] == "Sparkles.",
		"and the use the form still draws keeps the rest")

	# A use's own gate is the same group the item's is (gate_group.gd): the
	#	capability, the level it wants and the words of its refusal, with the
	#	per-genre words behind that refusal held as the record had them.
	_check(uses[0].gate_check.pressed and uses[0].gate_skill_edit.text == "Arcana"
		and uses[0].gate_level_edit.text == "2" and uses[0].gate_level_spin.value == 20
		and uses[0].gate_refusal_edit.text == "Not yours to wield.",
		"a use's own gate is drawn on its card")
	_check(JSON.print(form.record([])["uses"][0]["skill_gate"]["refusal"]["overrides"])
		== JSON.print([{"genre": "WEIRD", "value": "It will not answer you."}]),
		"with the words behind its refusal left as the file had them: "
			+ JSON.print(form.record([])["uses"][0]["skill_gate"]["refusal"]))
	_check(str(form.record([])["uses"][0]["notes"]) == "the author's own",
		"and a key no row registers riding through an edit")
	uses[0].gate_skill_edit.text = ""
	var use_gate_without_skill = []
	form.record(use_gate_without_skill)
	_check(use_gate_without_skill.has("a use's capability gate needs the capability it checks"),
		"a use's gate with no capability is refused: " + str(use_gate_without_skill))
	uses[0].gate_skill_edit.text = "Arcana"
	uses[0].gate_check.pressed = false
	_check(not form.record([])["uses"][0].has("skill_gate"),
		"and a use's gate switched off comes out of the use")
	uses[0].gate_check.pressed = true

	# How the attempt is decided, and what belongs to a decision: a check rolls a
	#	capability, so only it reads a skill and a modifier, and only a use that can
	#	fail has a failure to show (ItemSchemas.md §3's dependency table).
	var resolution_name = uses[0].resolution_option.get_item_text(
		uses[0].resolution_option.get_selected())
	_check(resolution_name == "check",
		"the resolution the use was written with is what the picker shows: " + resolution_name)
	_check(uses[0].resolution_skill_edit.text == "MX"
		and not form.record([])["uses"][0]["resolution"].has("modifier"),
		"and the capability it rolls against, with no number until one is entered")
	uses[0].resolution_modifier_spin.value = 2
	_check(form.record([])["uses"][0]["resolution"]["modifier"] == 2,
		"a number in the modifier box is written onto the check")
	uses[0].resolution_modifier_spin.value = 0
	uses[0].resolution_skill_edit.text = ""
	var check_without_skill = []
	form.record(check_without_skill)
	_check(check_without_skill.has("a use that rolls a check needs the skill it rolls against"),
		"a check with no capability is refused: " + str(check_without_skill))
	uses[0].resolution_skill_edit.text = "MX"
	_pick_resolution(uses[0], "auto")
	_check(not form.record([])["uses"][0].has("resolution"),
		"Auto writes no resolution at all: a use that says nothing simply happens")
	_check(uses[0].failure_row.modulate.a < 1.0 and not uses[0].failure_edit.editable,
		"and puts the failure message out of reach, an auto use having none to show")
	_pick_resolution(uses[0], "contested")
	var contested = form.record([])["uses"][0]["resolution"]
	_check(contested["kind"] == "contested" and not contested.has("skill"),
		"a contested use keeps its kind and gives up the capability a check alone rolls")
	_check(uses[0].failure_row.modulate.a == 1.0 and uses[0].failure_edit.editable,
		"while a use that can fail has its failure message back")
	_pick_resolution(uses[0], "check")
	_check(form.record([])["uses"][0]["resolution"]["skill"] == "MX",
		"and the capability comes back with the check, kept while it was out of reach")

	# The three messages a use shows, and the genre cards behind them: a card holds
	#	one genre's words for all three (use_message_card.tscn, ItemSchemas.md §7).
	uses[0].failure_edit.text = "It fizzles."
	uses[0].empty_edit.text = "The wand is spent."
	var messages = form.record([])["uses"][0]["description"]
	_check(messages["failure"]["default"] == "It fizzles."
		and messages["empty"]["default"] == "The wand is spent.",
		"a use's failure and spent messages are written beside its success")
	uses[0]._on_add_message()
	var message_cards = uses[0].message_cards.cards()
	_check(message_cards.size() == 1, "a use's per-genre words are one card per genre")
	message_cards[0].select_genre("FANTASY")
	message_cards[0].success_edit.text = "Sparks fly."
	message_cards[0].failure_edit.text = "Nothing happens."
	message_cards[0].empty_edit.text = "It is cold."
	var overwritten = form.record([])["uses"][0]["description"]
	# Compared as JSON: in Godot 3.5 an Array of Dictionaries compares its elements
	#	by reference, so two equal records are not equal arrays.
	_check(JSON.print(overwritten["success"]["overrides"])
		== JSON.print([{"genre": "FANTASY", "value": "Sparks fly."}]),
		"a genre card writes its words onto the message it answers for: "
			+ JSON.print(overwritten["success"]["overrides"]))
	_check(overwritten["failure"]["overrides"][0]["value"] == "Nothing happens."
		and overwritten["empty"]["overrides"][0]["value"] == "It is cold.",
		"and onto the other two messages the same card holds")
	message_cards[0].select_genre("")
	var message_without_genre = []
	form.record(message_without_genre)
	_check(message_without_genre.has("every genre message needs a genre"),
		"a message card with no genre is refused: " + str(message_without_genre))
	message_cards[0].select_genre("FANTASY")
	uses[0]._on_add_message()
	message_cards = uses[0].message_cards.cards()
	message_cards[1].select_genre("FANTASY")
	var message_twice = []
	form.record(message_twice)
	_check(message_twice.has("two genre messages use FANTASY"),
		"and two cards on one genre are refused: " + str(message_twice))
	message_cards[1].select_genre("WEIRD")
	var message_with_nothing = []
	form.record(message_with_nothing)
	_check(message_with_nothing.has("the WEIRD message needs text"),
		"and a card with nothing on it is refused: " + str(message_with_nothing))
	message_cards[1].empty_edit.text = "Nothing left."
	_check(form.record([])["uses"][0]["description"]["empty"]["overrides"].size() == 2,
		"a second genre's words are a second override of the same message")

	# The other level a use carries, and the second thing a cost can be: how long
	#	the effect lasts, and how many of a stackable thing the use consumes.
	uses[0].duration_edit.text = "1D4 rounds"
	uses[0].duration_backend_spin.value = 5
	var lasting = form.record([])["uses"][0]["effect"]["duration"]
	_check(lasting["raw"] == "1D4 rounds" and lasting["backend"] == 5,
		"how long the effect lasts is drawn as a level, both halves together")
	uses[0].duration_edit.text = ""
	uses[0].duration_backend_spin.value = 0
	_check(not form.record([])["uses"][0].has("effect"),
		"and cleared to nothing the effect it was the last of comes out of the use")
	uses[0].quantity_spin.value = 2
	_check(form.record([])["uses"][0]["consumes"]["quantity"] == 2,
		"a quantity consumed is written beside the charges")
	uses[0].itself_check.pressed = true
	_check(not uses[0].quantity_spin.editable,
		"while the box that spends the item takes the quantity out of reach with the charges")
	uses[0].itself_check.pressed = false
	_check(form.record([])["uses"][0]["consumes"]["quantity"] == 2,
		"and unticking it brings the quantity back, held while the box was ticked")
	uses[0].quantity_spin.value = 0

	# What a use asks before it happens is the same widget every other guarded row
	#	draws, filled from the record and written back through it
	#	(condition_field.gd, use_card.gd).
	_check(uses[0].condition.summary() == "carrying key",
		"a use's condition is read back in the widget's own words: "
			+ uses[0].condition.summary())
	uses[0].condition.carries_edit.text = ""
	uses[0].condition.emit_signal("changed")
	_check(not form.record([])["uses"][0].has("requires"),
		"and a condition cleared to nothing comes out of the use")
	uses[0].condition.carries_edit.text = "key"
	uses[0].stat_edit.text = "Health"
	uses[0].amount_edit.text = "1D6"
	_check(form.record([])["uses"][0]["effect"]["amount"]["backend"] == null,
		"a notation with no number yet is written with a null backend")
	uses[0].amount_backend_spin.value = 1
	uses[0].charges_spent_spin.value = 2
	form.charges_check.pressed = false
	var paying_nothing = []
	form.record(paying_nothing)
	_check(paying_nothing.has("a use that spends charges needs Consumable by charges?"),
		"a use spending charges from an item with no pool is refused: " + str(paying_nothing))
	form.charges_check.pressed = true

	form.desc_edit.text = ""
	_check(str(form.record([])["description"]["default"]) == "",
		"clearing the description clears its default")
	var rich = form.record([])
	_check(str(rich.get("system", "")) == "OPEND6" and rich.has("gates"),
		"keys the form does not draw are left as the file had them")
	changes = 0
	form.name_edit.text = "Wand of the Deep"
	form.name_edit.emit_signal("text_changed", "Wand of the Deep")
	_check(changes == 1, "a field typed in says the form changed")
	form_host.queue_free()

	# A window opened with nothing in hand reads the file itself: the module tree
	# opens an item's window with no items window beside it, so this window is the
	# one that holds the session for the run, and the save it drives (the File
	# menu's, when the app is running) writes the section.
	var alone = WINDOW.instance()
	add_child(alone)
	alone.show_node("sword")
	_check(alone.session != null and alone.session.path == path,
		"a window opened with no session in hand reads the file itself")
	_check(alone.get_node(ID_EDIT).text == "sword" and
		alone.get_node(NAME_EDIT).text == "Keen Sword",
		"and shows the record it was opened on")
	_check(alone.get_node(STATUS).text == "Editing sword",
		"saying it is editing it, and nothing more: " + alone.get_node(STATUS).text)

	alone.show_node("iron")
	_type(alone, NAME_EDIT, "Iron Wall")
	_check(alone.has_draft(), "typing here is a change the window holds")
	_check(alone._on_save(), "its Save writes the file with no items window open")
	var written_alone = api.load_path(path)
	_check(written_alone.ok and _name_of(written_alone.doc, "iron") == "Iron Wall",
		"with the change in it: " + _name_of(written_alone.doc, "iron"))
	_check(not alone.has_draft(), "and the window holds nothing more")
	_check(not alone.get_node(MODIFIED).visible, "with the bar's mark cleared")
	_check(alone.confirm_close(), "with nothing held, it lets the panel close")
	alone.queue_free()

	# The item windows are the file's windows: they go when the window that owns the
	# file goes, since one left behind would be editing a tree nothing writes.
	var following_owner = _open_window(host, session, "sword")
	owner._free_window()
	yield(get_tree(), "idle_frame")
	_check(not is_instance_valid(following_owner), "an item window goes with the items window")
	_check(not is_instance_valid(owner), "and the items window goes itself")

	print("--- %d failure(s) ---" % failures)
	if failures > 0:
		OS.exit_code = 1
	get_tree().quit()


# Opens a window on one item the way the module tree does: the panel first, then
# the window in it, then the node it is to hold.
func _open_window(host: Node, session, id: String):
	var panel = PANEL.instance()
	host.add_child(panel)
	var window = WINDOW.instance()
	panel.add_child(window)
	window.show_node(id, session)
	return window


# Types into a field: the value, and the signal a hand on it would send, since
# setting the text of a line edit says nothing.
func _type(window, node_path: String, text: String) -> void:
	var field = window.get_node(node_path)
	field.text = text
	field.emit_signal("text_changed", text)


# Picks an item out of a form's option button by its text: the selection, and the
# signal a hand on it would send, since selecting from a script says nothing.
func _pick_range(form, range_type: String) -> void:
	var index = 0
	for i in range(form.range_option.get_item_count()):
		if form.range_option.get_item_text(i) == range_type:
			index = i
	form.range_option.select(index)
	form.range_option.emit_signal("item_selected", index)


# Picks a resolution on a use card by its text: the selection, and the signal a
# hand on it would send, since selecting from a script says nothing.
func _pick_resolution(card, kind: String) -> void:
	var index = 0
	for i in range(card.resolution_option.get_item_count()):
		if card.resolution_option.get_item_text(i) == kind:
			index = i
	card.resolution_option.select(index)
	card.resolution_option.emit_signal("item_selected", index)


# A record with more in it than the form draws: aspects it only partly shows, a
# genre the toolset's list does not name, a use with a gate, a resolution, three
# messages and an effect, and keys no field of the form is about. The keys it
# holds that the form does not draw are here on purpose: a charge pool's recharge,
# a scripts aspect and the per-genre words behind a refusal are kept rather than
# drawn (ItemSchemas.md §11), a use's own `notes` is a key no row registers, and a
# damage number written as words is one the notation's box cannot read, so the
# checks can see what the form does with each. The switches and the two gates are
# drawn, so they are filled here the way a file would hold them.
func _wand() -> Dictionary:
	return {
		"id": "wand",
		"stackable": true,
		"name": {"default": "Wand", "overrides": [{"genre": "FANTASY", "value": "Wand of Ash"}]},
		"description": {"default": "A wand.", "overrides": [{"genre": "WEIRD", "value": "A weird wand."}]},
		"economy": {"cost": 25, "weight": 1, "resale_value": 10},
		"skill_gate": {
			"skill": "Lores",
			"required_level": {"raw": "3", "backend": 30},
			"refusal": {"default": "You cannot read it.",
				"overrides": [{"genre": "WEIRD", "value": "It will not answer you."}]},
		},
		"aspects": {
			"weapon": {
				"damage": {"raw": "1d4", "backend": "legacy"},
				"damage_modifier": 2,
				"range": {"type": "ranged", "max_range": 30},
			},
			"equip": {"slot": "hand", "defense": {"raw": "+2", "backend": 2}},
			"container": {"slots": 4},
			"charges": {"max": 3, "recharge": "dawn"},
			"breakable": {"hp": 15, "hardness": 5, "cracked": true},
			"takeable": true,
			"plot": true,
			"scripts": ["wand_equip"],
		},
		"uses": [{
			"id": "wave",
			"skill_gate": {
				"skill": "Arcana",
				"required_level": {"raw": "2", "backend": 20},
				"refusal": {"default": "Not yours to wield.",
					"overrides": [{"genre": "WEIRD", "value": "It will not answer you."}]},
			},
			"resolution": {"kind": "check", "skill": "MX"},
			"description": {"success": {"default": "Sparkles."}},
			"effect": {"stats": ["Health"], "amount": {"raw": "+5", "backend": 5},
				"duration": {"raw": "one scene", "backend": null}},
			"consumes": {"charges": 1},
			"requires": {"carries": "key"},
			"notes": "the author's own",
		}],
		"system": "OPEND6",
		"gates": {"plot": ["wand_found"]},
	}


func _count_change() -> void:
	changes += 1


func _name_of(doc: Dictionary, id: String) -> String:
	for definition in api.definitions_of(doc):
		if typeof(definition) == TYPE_DICTIONARY and str(definition.get("id", "")) == id:
			return str(definition.get("name", {}).get("default", ""))
	return ""


func _module() -> Dictionary:
	var doc = api.empty_document()
	doc["items"]["item_definitions"] = [
		{"id": "sword", "name": {"default": "Iron Sword"},
			"description": {"default": "A blade of the old realm"}},
		{"id": "torch", "name": {"default": "Torch"}},
		{"id": "gem", "name": {"default": "Gem"}},
		{"id": "iron", "name": {"default": "Iron Shield"}},
		_wand(),
	]
	# A provision places the sword, so a rename of it is refused the way a removal
	# is: the document would not load with a placement naming nothing.
	doc["regions"] = [{"name": "Realm", "description": "", "locations": [
		{"name": "Island", "description": "", "spaces": [
			{"id": "Shore_001", "action": "ShowText", "action_params": [], "text": "",
				"options": [], "provisions": [{"id": "sword", "quantity": 1}]},
		]},
	]}]
	return doc


func _write_json(path: String, doc: Dictionary) -> void:
	var file = File.new()
	file.open(path, File.WRITE)
	file.store_string(JSON.print(doc, "  "))
	file.close()


func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  " + label)
	else:
		failures += 1
		print("FAIL  " + label)
