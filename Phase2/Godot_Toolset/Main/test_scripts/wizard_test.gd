#ITEM CREATION WIZARD TEST:
#	Instantiates the item wizard scene, fills the form, adds genre overrides
#	and uses, edits and removes them, and reopens a fresh wizard to check
#	what it shows.
#	Run: godot3 --no-window --path Main res://test_scripts/wizard_test.tscn

extends Node

const ItemDocument = preload("res://middleware/items/ItemDocument.gd")
const WIZARD = preload("res://screens/wizards/item_creation/item_creation_wizard.tscn")
const PANEL = preload("res://user_interface/PersistentWindow.tscn")
const FittingTree = preload("res://user_interface/fitting_tree.gd")

const PATH := "user://wizard_test/items.json"
# A file seeded with everything the form cannot draw, for the round trip.
const RICH_PATH := "user://wizard_test/rich.json"
# The node paths this test names over and over, as constants: a node renamed in
# the scene is then one line here instead of forty through the test. The paths
# used five times or more are named; the rest are used once or twice and read
# better where they stand, next to what they check.
const PATH_ROW := "Scroll/VBox/Master/Rows/PathRow"
const PATH_EDIT := PATH_ROW + "/PathEdit"
const ITEMS := "Scroll/VBox/Master/Rows/ItemsList"
const STATUS := "StatusBar/CommitRow/StatusLabel"
const MODIFIED := "StatusBar/CommitRow/ModifiedLabel"
const CARDS := "Scroll/VBox/Form/Rows/OverridesContainer"
const USES := "Scroll/VBox/Form/Rows/UsesContainer"
const ID_EDIT := "Scroll/VBox/Form/Rows/IdRow/IdEdit"
const NAME_EDIT := "Scroll/VBox/Form/Rows/NameRow/NameEdit"
const WEAPON_CHECK := "Scroll/VBox/Form/Rows/WeaponCheck"

var failures = 0


func _ready() -> void:
	print("--- item creation wizard test ---")
	# The workspace is the author's directory, remembered in the author's app
	# directory. A run of the tests keeps its own, so what the wizard opens on
	# does not depend on which module the author happened to be working in.
	Workspace.settings_path = "user://wizard_test/toolset.cfg"
	var workspace_settings = Directory.new()
	workspace_settings.remove(Workspace.settings_path)
	Workspace.start([])
	# The text scale is remembered in a file too; a run keeps its own.
	UiScale.settings_path = "user://wizard_test/ui_scale.cfg"
	workspace_settings.remove(UiScale.settings_path)
	UiScale.start()
	# The items file the wizard was working on is remembered in the app's own
	# settings, which a run keeps to itself for the same reason: a wizard opened
	# here must not read the file the author left open.
	Settings.path = "user://wizard_test/settings.cfg"
	workspace_settings.remove(Settings.path)
	var dir = Directory.new()
	if dir.dir_exists("user://wizard_test"):
		dir.remove(PATH)
		# Left behind by an earlier run, it would be refused as a stale revision
		# rather than seeded, and the round trip below would test nothing.
		dir.remove(RICH_PATH)
		dir.remove("user://wizard_test/two.json")
		dir.remove("user://wizard_test/ruler.json")
		dir.remove("user://wizard_test/Module_Demo_003_Loc_items.json")
		# The files the wizard itself saves into below. Written by an earlier run,
		# they would be read back as a file this run did not write - and one written
		# before the sections were renamed is a file the wizard refuses to open.
		dir.remove("user://wizard_test/ashwood/items.json")
		dir.remove("user://wizard_test/ashwood/second.json")

	var wizard = WIZARD.instance()
	add_child(wizard)

	wizard.get_node(PATH_EDIT).text = PATH
	wizard._reload_items()
	_check(not wizard.get_node(MODIFIED).visible,
		"a freshly loaded file is not marked modified")

	# What the file says about the module rather than about any one item is edited
	# above the list. The module is read off the file's name rather than typed, so
	# the name it claims and the name it is written under cannot drift apart - the
	# suffix that says a file holds items is what is left off. A file that is not
	# there yet is a new one, written in the system the toolset hands a new file.
	_check(wizard.get_node("Scroll/VBox/Master/Rows/ModuleRow/ModuleValue").text == "items",
		"the module is the file's name without the suffix that says it holds items")
	var system_option = wizard.get_node("Scroll/VBox/Master/Rows/SystemRow/SystemOption")
	_check(system_option.get_item_count() == 3, "the picker offers the systems the toolset knows")
	_check(wizard._selected_system() == "OPEND6", "a file that says nothing is written in the default system")

	# The path row offers a picker, built on Godot's runtime FileDialog. A pick
	# comes back as a system path and is shown as user:// under the user dir.
	_check(wizard.get_node(PATH_ROW + "/BrowseButton") is Button, "the path row offers a file picker")
	var dialog = wizard.get_node("FileDialog")
	_check(dialog is FileDialog, "the picker is Godot's FileDialog")
	_check(dialog.mode == FileDialog.MODE_OPEN_FILE, "the picker opens existing files")
	_check(dialog.access == FileDialog.ACCESS_FILESYSTEM, "the picker browses the filesystem")
	_check(dialog.filters.size() == 1 and dialog.filters[0].find("*.json") >= 0, "the picker lists JSON item files")
	# FileDialog resets its title when mode is set, so the scene sets mode first
	# and the title after it.
	_check(dialog.window_title == "Open the items file", "the picker says which file it picks")
	# The dialog is sized from the app window rather than a fixed rectangle: the
	# app's type can be drawn larger, and the fixed 1024x600 would crowd itself.
	wizard._on_browse()
	_check(dialog.rect_size == (wizard.get_viewport().size * 0.9).floor(),
		"and is sized from the app window rather than a fixed rectangle")
	dialog.hide()

	# The panel a wizard opens in asks for the room the type wants: the built-in
	# size keeps the opening it always had, and a bigger type asks for a wider
	# panel, with the app window's room setting the cap.
	var host = Control.new()
	host.rect_size = Vector2(1400, 900)
	add_child(host)
	var sized_panel = PANEL.instance()
	host.add_child(sized_panel)
	var sized = WIZARD.instance()
	sized_panel.add_child(sized)
	_check(sized_panel.rect_size.x == 760, "a wizard opens its panel at the size it always did")
	UiScale.set_scale(1.5)
	sized._size_window()
	_check(sized_panel.rect_size.x == 1020, "and asks for a wider panel when the type is drawn larger")

	# The status bar follows the theme's buttons the way the panel's title bar
	# does: a bigger type gets a taller bar rather than the buttons overflowing a
	# fixed band, and the form stops above it.
	var tall_panel = PANEL.instance()
	tall_panel.theme = UiScale.make_theme()
	host.add_child(tall_panel)
	var tall = WIZARD.instance()
	tall_panel.add_child(tall)
	var tall_bar = tall.get_node("StatusBar")
	var tall_button = tall.get_node("StatusBar/CommitRow/SaveButton").get_combined_minimum_size().y
	_check(tall_button == 31, "a larger type makes the status buttons taller")
	_check(tall_bar.margin_top == tall_bar.margin_bottom - (tall_button + 6.0),
		"the status bar grows to hold them")
	_check(tall.get_node("Scroll").margin_bottom == tall_bar.margin_top - 6.0,
		"and the form stops above the taller bar")
	_check(tall.get_node("CloseDialog").get_label().margin_top == 42,
		"and the wizard's dialogs keep their text below the theme's title band")

	# And a theme put on the screen above a wizard refits the bar, one frame
	# later, the way the panel's chrome is refitted.
	UiScale.set_scale(2.0)
	tall_panel.theme = UiScale.make_theme()
	yield(get_tree(), "idle_frame")
	var tallest_button = tall.get_node("StatusBar/CommitRow/SaveButton").get_combined_minimum_size().y
	_check(tallest_button == 39 and tall_bar.margin_top == tall_bar.margin_bottom - (tallest_button + 6.0),
		"and a theme put on the screen above refits it")
	_check(tall.get_node("CloseDialog").get_label().margin_top == 56,
		"and its dialogs' text moves below the taller title band")

	# The list is sized to its rows at the type it is drawn with, so a theme with
	# a taller row gives it a taller box - and does so without disturbing the
	# rows, which are what the height is for. A list left at the height measured
	# for the smaller type draws them past the box, behind a scrollbar that has
	# no business being there.
	var two_file = File.new()
	two_file.open("user://wizard_test/two.json", File.WRITE)
	two_file.store_string(JSON.print({
		"version": "item-schema-draft-1",
		"module": "",
		"item_definitions": [
			{"id": "a_first", "name": {"default": "First"}, "description": {"default": ""}},
			{"id": "b_second", "name": {"default": "Second"}, "description": {"default": ""}}],
		"provisions": []}))
	two_file.close()
	var growing_panel = PANEL.instance()
	host.add_child(growing_panel)
	UiScale.set_scale(1.0)
	growing_panel.theme = UiScale.make_theme()
	var growing = WIZARD.instance()
	growing_panel.add_child(growing)
	growing.get_node(PATH_EDIT).text = "user://wizard_test/two.json"
	growing._reload_items()
	var growing_list = growing.get_node(ITEMS)
	var small_height = growing_list.rect_min_size.y
	UiScale.set_scale(2.0)
	growing_panel.theme = UiScale.make_theme()
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	_check(growing_list.rect_min_size.y > small_height,
		"the list is sized again when the type is drawn larger under it")
	_check(growing_list.rect_min_size.y == _list_height_for(growing_panel, 2),
		"and is as tall as its rows at that type")
	_check(_row_count(growing) == 2, "with the rows it was showing still there")
	_check(growing_list.get_column_width(0) == growing_list.MIN_TAG_WIDTH,
		"and the tag column keeps the ruler's floor while every tag is shorter than it")
	growing_panel.queue_free()

	# The tag column is the list's ruler rather than a share of the width: drawn
	# at the longest tag it is showing, at the type it is drawn with, with the
	# room a cell leaves its text. So a tag past the old fixed 160 widens it, a
	# larger type widens it again, and what it may take stops at half the list:
	# the name is the longer half of most rows and must keep its half. The checks
	# are of the width the list reports rather than of the panel's - a list made
	# narrower than the content of its own columns scrolls at the content's width
	# instead of narrowing, so the panel is not what the share is of.
	var ruler_file = File.new()
	ruler_file.open("user://wizard_test/ruler.json", File.WRITE)
	ruler_file.store_string(JSON.print({
		"version": "item-schema-draft-1",
		"module": "",
		"item_definitions": [
			{"id": "sword_cane_of_the_mystery_genre", "name": {"default": "Sword Cane"},
				"description": {"default": ""}}],
		"provisions": []}))
	ruler_file.close()
	var ruler_panel = PANEL.instance()
	host.add_child(ruler_panel)
	UiScale.set_scale(1.0)
	ruler_panel.theme = UiScale.make_theme()
	var ruler = WIZARD.instance()
	ruler_panel.add_child(ruler)
	ruler.get_node(PATH_EDIT).text = "user://wizard_test/ruler.json"
	ruler._reload_items()
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	var ruler_list = ruler.get_node(ITEMS)
	var cell_margin = int(ruler_list.get_constant("item_margin")) * 2
	var long_width = ruler_list.get_column_width(0)
	_check(long_width >= ruler_list.get_font("font").get_string_size(
			"sword_cane_of_the_mystery_genre").x + cell_margin,
		"the tag column is drawn wide enough for the longest tag on the list")
	UiScale.set_scale(2.0)
	ruler_panel.theme = UiScale.make_theme()
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	var large_width = ruler_list.get_column_width(0)
	_check(large_width > long_width,
		"a larger type widens the tag column the way it heightens the rows")
	_check(large_width == int(ruler_list.rect_size.x * 0.5),
		"and half the list is where a tag asking for more than that stops")
	ruler_panel.queue_free()

	tall_panel.queue_free()
	sized_panel.queue_free()
	host.queue_free()
	UiScale.set_scale(1.0)

	# A file written before the system belonged to the module carries it on each
	# of its items. The picker shows the one they agree on rather than quietly
	# rewriting the file to whatever it happens to hold, and choosing another one
	# is the author's edit: it is written on Save, and the keys the old records
	# still carry are left where they are.
	var legacy_path = "user://wizard_test/Module_Demo_003_Loc_items.json"
	var legacy_file = File.new()
	legacy_file.open(legacy_path, File.WRITE)
	legacy_file.store_string(JSON.print({
		"version": "item-schema-draft-1",
		"module": "",
		"_notes": ["Written before the module stated a system."],
		"item_definitions": [
			{"id": "a_first", "system": "D6POOL", "name": {"default": "First"}, "description": {"default": ""}},
			{"id": "b_second", "system": "D6POOL", "name": {"default": "Second"}, "description": {"default": ""}}],
		"provisions": []}))
	legacy_file.close()
	var legacy = WIZARD.instance()
	add_child(legacy)
	legacy.get_node(PATH_EDIT).text = legacy_path
	legacy._reload_items()
	_check(legacy.get_node("Scroll/VBox/Master/Rows/ModuleRow/ModuleValue").text == "Module_Demo_003_Loc",
		"the module is the file's name with the items suffix taken off")
	var legacy_system = legacy.get_node("Scroll/VBox/Master/Rows/SystemRow/SystemOption")
	_check(legacy_system.get_item_count() == 4,
		"a system the list does not carry is offered beside the ones it does")
	_check(legacy._selected_system() == "D6POOL",
		"showing the one an old file's items agree on rather than the default")
	_check(legacy._notes_lines() == ["Written before the module stated a system."],
		"the file's notes are shown, one per line")
	_check(not legacy.get_node(MODIFIED).visible, "and opening such a file is not an edit")

	# Choosing a system is an edit, and it is the file's - not the item's - that
	# is written: the field says so on the bar, the record keeps its own key, and
	# the notes are written a line at a time.
	legacy_system.select(0)
	legacy_system.emit_signal("item_selected", 0)
	_check(legacy.get_node(MODIFIED).visible, "choosing a system marks the file modified")
	legacy.notes_edit.text = "Written before the module stated a system.\nNow it states OPEND6."
	legacy._on_field_changed()
	_check(legacy._on_save(), "the file's own fields are written with its items")
	var legacy_written = legacy.api.load_path(legacy_path).doc
	_check(legacy_written["system"] == "OPEND6", "Save writes the system the picker was moved to")
	_check(legacy_written["module"] == "Module_Demo_003_Loc", "and the module the file's name claims")
	_check(legacy_written["_notes"] == [
			"Written before the module stated a system.", "Now it states OPEND6."],
		"and the notes, one line each")
	_check(legacy.api.definitions_of(legacy_written)[0]["system"] == "D6POOL",
		"while the system an old record still carries is left where it is")
	_check(legacy.api.definitions_of(legacy_written).size() == 2, "and the items are untouched")
	legacy.queue_free()

	wizard.get_node(PATH_EDIT).text = "user://somewhere_else.json"
	wizard._on_file_dialog_file_selected(ProjectSettings.globalize_path(PATH))
	_check(wizard.get_node(PATH_EDIT).text == PATH,
		"a picked file becomes the path, shown under user://")
	_check(wizard.loaded_path == PATH, "a pick reloads that file")
	wizard.get_node(ID_EDIT).text = "test_wand"
	wizard.get_node(NAME_EDIT).text = "Test Wand"
	wizard.get_node("Scroll/VBox/Form/Rows/DescRow/DescEdit").text = "A stub of ash."
	wizard.get_node(WEAPON_CHECK).pressed = true
	wizard.get_node("Scroll/VBox/Form/Rows/WeaponFields/DamageEdit").text = "2D"
	# Max range is a second-level gate: it stays uneditable and dimmed until
	# Ranged? is on, the way the weapon fields wait for Weapon?.
	var max_range = wizard.get_node("Scroll/VBox/Form/Rows/WeaponFields/MaxRangeSpin")
	var range_label = wizard.get_node("Scroll/VBox/Form/Rows/WeaponFields/RangeLabel")
	_check(not max_range.editable, "max range waits for Ranged?")
	_check(range_label.modulate.a < 1.0, "max range dims while Ranged? is off")
	wizard.get_node("Scroll/VBox/Form/Rows/WeaponFields/RangedCheck").pressed = true
	_check(max_range.editable, "Ranged? opens max range")
	_check(range_label.modulate.a == 1.0, "max range brightens with Ranged?")
	max_range.value = 30
	wizard.get_node("Scroll/VBox/Form/Rows/WeaponFields/RangedCheck").pressed = false
	_check(not max_range.editable, "unticking Ranged? closes max range again")
	_check(max_range.value == 30, "the max range value is kept while Ranged? is off")
	wizard.get_node("Scroll/VBox/Form/Rows/WeaponFields/RangedCheck").pressed = true
	# Number fields are spin boxes of one fixed width: room for six digits, not
	# the whole row, and no stretch.
	for spin_path in [
		"Scroll/VBox/Form/Rows/WeaponFields/MaxRangeSpin",
		"Scroll/VBox/Form/Rows/ContainerFields/SlotsSpin",
		"Scroll/VBox/Form/Rows/ChargesFields/ChargesSpin"
	]:
		var number_field = wizard.get_node(spin_path)
		_check(number_field.rect_min_size == Vector2(78, 0), "a number field is six digits wide")
		_check(not (number_field.size_flags_horizontal & Control.SIZE_EXPAND),
			"a number field does not stretch")
	wizard.get_node("Scroll/VBox/Form/Rows/EquipCheck").pressed = true
	# The slot names are the toolset's own list, kept in middleware rather than in
	# the form, and offered in the order it is written.
	_check(wizard.form.slot_option.get_item_count() == 10,
		"an equippable item offers the toolset's equip slots")
	_check(wizard.form.slot_option.get_item_text(0) == "hand"
		and wizard.form.slot_option.get_item_text(1) == "finger"
		and wizard.form.slot_option.get_item_text(9) == "foot",
		"in the order the toolset's list is written")
	# Programmatic text does not fire text_changed, so drive the handler the
	# field's signal drives.
	wizard._on_field_changed()
	_check(wizard.get_node(MODIFIED).visible,
		"an edit marks the file modified")

	# One genre override.
	wizard.form._on_add_override()
	_check(wizard.get_node(CARDS).get_child_count() == 1, "add creates a genre override")
	var card = wizard.get_node(CARDS).get_child(0)
	# The names are the toolset's own list, which lives beside the game systems
	# rather than in this form: a card offers them in the order it is written, and
	# a genre the file itself uses that the list does not know beside them.
	_check(card.genre_option.get_item_count() == 4,
		"a new card offers the toolset's genres past its (choose)")
	_check(card.genre_option.get_item_text(1) == "FANTASY"
		and card.genre_option.get_item_text(3) == "MYSTERY",
		"in the order the toolset's list is written")
	card.select_genre("SCIENCE_FICTION")
	card.name_edit.text = "Arc Pistol"
	card.desc_edit.text = "A pulsewand."

	# One use.
	wizard.form._on_add_use()
	_check(wizard.get_node(USES).get_child_count() == 1, "add creates a use")
	var use_card = wizard.get_node(USES).get_child(0)
	use_card.verb_edit.text = "zap"
	use_card.success_edit.text = "A bolt leaps from the coil."

	# Removing a card goes through its own Remove button, which emits while the
	# card is still in the signal call. The card has to be queued, not freed at
	# once: Godot refuses to free the emitting object, and a refused free leaves
	# the whole card orphaned outside the tree.
	wizard.form._on_add_override()
	var spare_override = wizard.get_node(CARDS).get_child(wizard.get_node(CARDS).get_child_count() - 1)
	spare_override.get_node("VBox/GenreRow/RemoveButton").emit_signal("pressed")
	_check(wizard.get_node(CARDS).get_child_count() == 1, "a removed override leaves the form")
	_check(spare_override.is_queued_for_deletion(), "a removed override is freed, not orphaned")
	wizard.form._on_add_use()
	var spare_use = wizard.get_node(USES).get_child(wizard.get_node(USES).get_child_count() - 1)
	spare_use.get_node("VBox/VerbRow/RemoveButton").emit_signal("pressed")
	_check(wizard.get_node(USES).get_child_count() == 1, "a removed use leaves the form")
	_check(spare_use.is_queued_for_deletion(), "a removed use is freed, not orphaned")

	# Help lives on the labels, never on the fields: a popup over an input would
	# cover the text being read or typed. Some run to two lines; Godot's tooltip
	# draws a \n as a real line break.
	_check(wizard.get_node("Scroll/VBox/Form/Rows/IdRow/Label").hint_tooltip != "",
		"a label carries its explanation")
	_check(wizard.get_node(WEAPON_CHECK).hint_tooltip != "",
		"a checkbox carries its explanation")
	_check(wizard.get_node(WEAPON_CHECK).hint_tooltip.find("\n") >= 0,
		"a checkbox tooltip may run to two lines")
	_check(wizard.get_node("Scroll/VBox/Form/Rows/ChargesFields/ChargesLabel").hint_tooltip != "",
		"a field's label carries its explanation")
	_check(wizard.get_node("Scroll/VBox/Form/Rows/OverridesHeader/Label").hint_tooltip.find("\n") >= 0,
		"a tooltip may run to two lines")
	_check(wizard.get_node("Scroll/VBox/Form/Rows/OverridesHeader/Label").mouse_filter == Control.MOUSE_FILTER_STOP,
		"the label takes the mouse so its tooltip can appear")
	var first_override = wizard.get_node("Scroll/VBox/Form/Rows/OverridesContainer").get_child(0)
	_check(first_override.get_node("VBox/GenreRow/Label").hint_tooltip != "",
		"a genre card's label carries its explanation")
	var first_use = wizard.get_node("Scroll/VBox/Form/Rows/UsesContainer").get_child(0)
	_check(first_use.get_node("VBox/VerbRow/Label").hint_tooltip != "",
		"a use card's label carries its explanation")
	for field in [
		wizard.get_node(ID_EDIT),
		wizard.get_node(NAME_EDIT),
		wizard.get_node("Scroll/VBox/Form/Rows/WeaponFields/DamageEdit"),
		wizard.get_node("Scroll/VBox/Form/Rows/EquipFields/SlotOption"),
		wizard.get_node("Scroll/VBox/Form/Rows/ChargesFields/ChargesSpin")
	]:
		_check(field.hint_tooltip == "", "a field carries no hover text over its value")

	var first_saved = wizard._on_save()
	var status = wizard.get_node(STATUS).text
	_check(status.find("Saved") >= 0, "wizard reports saved: " + status)
	_check(first_saved, "save reports that it saved")
	_check(not wizard.get_node(MODIFIED).visible,
		"saving clears the modified mark")

	# The commit row is one line tall, whatever the status says.
	var commit_row = wizard.get_node("StatusBar/CommitRow")
	var save_button = wizard.get_node("StatusBar/CommitRow/SaveButton")
	var status_label = wizard.get_node(STATUS)
	_check(commit_row.margin_bottom - commit_row.margin_top <= save_button.get_combined_minimum_size().y,
		"the commit row is no taller than a button")
	_check(save_button.size_flags_vertical == Control.SIZE_SHRINK_CENTER, "Save keeps the theme's height")
	_check(wizard.get_node("StatusBar/CommitRow/CloseButton").size_flags_vertical == Control.SIZE_SHRINK_CENTER,
		"Close keeps the theme's height")
	_check(not status_label.autowrap, "the status does not wrap")
	_check(status_label.clip_text, "a long status clips at the bar")
	_check(status_label.hint_tooltip == status, "the whole status is readable on hover")

	# The status sits on a bar of its own, one line tall and flush with the
	# panel's bottom edge, so it does not read as empty space under the form.
	var bar = wizard.get_node("StatusBar")
	var bar_style = bar.get_stylebox("panel")
	_check(bar.margin_bottom - bar.margin_top <= save_button.get_combined_minimum_size().y + 8,
		"the status bar is one line tall")
	_check(bar_style.border_width_top == 1, "the bar is set off from the form above it")
	_check(bar_style.bg_color.get_luminance() > 0.5 and status_label.get_color("font_color").get_luminance() < 0.5,
		"the status reads dark on a light bar")

	# A line divides the list above from the form below, so the two parts do not
	# run together. The list and the form keep their own inset inside it, and the
	# line itself runs to the panel's frame, the way the bars do.
	var divider = wizard.get_node("Scroll/VBox/Divider")
	_check(divider is HSeparator, "a divider separates the list from the form")
	_check(divider.get_index() > wizard.get_node("Scroll/VBox/Master").get_index()
		and divider.get_index() < wizard.get_node("Scroll/VBox/Form").get_index(),
		"the divider sits between the list and the form")
	_check(divider.get_stylebox("separator") is StyleBoxLine, "the divider is a line element, not a filled bar")
	_check(wizard.get_node("Scroll").margin_left == -10.0 and wizard.get_node("Scroll").margin_right == 10.0,
		"the scroll reaches the panel's frame, so the line runs edge to edge")
	_check(wizard.get_node("Scroll/VBox/Master").get_constant("margin_left") == 16
		and wizard.get_node("Scroll/VBox/Form").get_constant("margin_left") == 16,
		"the list and the form keep an inset inside the line")

	# The bars a form sits between are built the same way and share one fill, so
	# they read as a pair rather than as two different ideas.
	var chrome = PANEL.instance()
	add_child(chrome)
	var title_style = chrome.get_node("move/Bar").get_stylebox("panel")
	_check(title_style is StyleBoxFlat, "the title bar is the same kind of element")
	_check(title_style.bg_color == bar_style.bg_color, "both bars share one fill")
	_check(title_style.border_width_bottom == 1 and bar_style.border_width_top == 1,
		"each bar carries its edge on the side facing the form")
	# Each reaches the edge of the panel it faces, so neither floats inside it.
	var frame = chrome.get_node("Panel")
	_check(bar.margin_bottom >= frame.margin_bottom, "the status bar reaches the panel's bottom edge")
	_check(bar.margin_left <= frame.margin_left and bar.margin_right >= frame.margin_right,
		"the status bar spans the panel's width")
	# Its own insets, measured from the bar rather than from the panel: the text
	# sits about one character in from the left, and the room past the buttons is
	# the room the container leaves between them, the same as on the title bar.
	_check(commit_row.margin_left <= 12, "the status text sits about a character in from the bar's edge")
	_check(-commit_row.margin_right == commit_row.get_constant("separation"),
		"the space past the status buttons matches the space between them")
	chrome.queue_free()

	# The panel opens big enough for the whole form but with a low floor, so it can
	# be shrunk a long way before the form starts scrolling.
	var hosted = PANEL.instance()
	add_child(hosted)
	hosted.add_child(WIZARD.instance())
	_check(hosted.rect_min_size == Vector2(430, 320), "the panel opens able to shrink well below its opening size")
	hosted.queue_free()

	# Clipping is what keeps a long message from pushing Save out of the row.
	wizard._show_errors(["a problem that goes on and on " + "and on ".repeat(40)])
	_check(status_label.get_combined_minimum_size().x < 100, "a long status cannot widen the row")
	wizard._reload_items()

	var api = ItemDocument.new()
	var loaded = api.load_path(PATH)
	_check(loaded.ok, "wizard output loads")
	_check(api.definitions_of(loaded.doc).size() == 1, "one definition written")
	var definition = api.definitions_of(loaded.doc)[0]
	_check(not definition.has("genre"), "no genre field on the item")
	_check(definition["id"] == "test_wand", "id written")
	_check(definition["name"]["default"] == "Test Wand", "default name written")
	_check(definition["description"]["default"] == "A stub of ash.", "default description written")
	_check(definition["name"]["overrides"].size() == 1, "one genre name written")
	_check(definition["name"]["overrides"][0]["genre"] == "SCIENCE_FICTION", "override genre written")
	_check(definition["name"]["overrides"][0]["value"] == "Arc Pistol", "override name written")
	_check(definition["description"]["overrides"].size() == 1, "one genre description written")
	_check(definition["aspects"]["weapon"]["damage"]["raw"] == "2D", "damage written")
	_check(definition["aspects"]["weapon"]["range"]["max_range"] == 30, "range written")
	_check(definition["aspects"]["equip"]["slot"] == "hand", "slot written")
	_check(definition["uses"].size() == 1, "one use written")
	_check(definition["uses"][0]["id"] == "zap", "use verb written")
	_check(definition["uses"][0]["description"]["success"]["default"].find("bolt") >= 0, "use success text written")

	# Saving the same id again updates in place and keeps the cards' contents.
	wizard.get_node(NAME_EDIT).text = "Test Wand II"
	wizard._on_save()
	var reloaded = api.load_path(PATH)
	_check(api.definitions_of(reloaded.doc).size() == 1, "second save updates by id")
	_check(api.definitions_of(reloaded.doc)[0]["name"]["default"] == "Test Wand II", "updated name lands")
	_check(api.definitions_of(reloaded.doc)[0]["name"]["overrides"].size() == 1, "override survives the update")
	_check(api.definitions_of(reloaded.doc)[0]["uses"].size() == 1, "use survives the update")

	# A fresh wizard must draw the cards.
	var reopened = WIZARD.instance()
	add_child(reopened)
	reopened.get_node(PATH_EDIT).text = PATH
	reopened._reload_items()
	_check(_row_count(reopened) == 1, "reopened list shows the item")
	var list_root = reopened.get_node(ITEMS).get_root()
	_check(list_root.get_children().get_text(0) == "test_wand", "the list shows the item's tag")
	_check(list_root.get_children().get_text(1).find("Test Wand") >= 0, "the list shows its default name")
	# The list is as tall as the rows it holds, not a fixed strip.
	var reopened_list = reopened.get_node(ITEMS)
	_check(reopened_list.rect_min_size.y == reopened.list.fitting.fit_height(1),
		"the list is exactly as tall as its header and one row")
	_check(not reopened.get_node("Scroll/VBox/Master/Rows/EmptyLabel").visible,
		"a file with items shows no empty hint")

	# Add clears the form for a new item, and Save writes every item in memory.
	reopened._on_add_item()
	_check(reopened.get_node(ID_EDIT).text == "", "add clears the form for a new item")
	_check(_row_count(reopened) == 1, "a new item is not listed until it is saved")
	reopened.get_node(ID_EDIT).text = "second_wand"
	reopened.get_node(NAME_EDIT).text = "Second Wand"
	reopened._on_save()
	var add_status = reopened.get_node(STATUS).text
	_check(add_status.find("Saved") >= 0, "adding an item saves: " + add_status)
	_check(_row_count(reopened) == 2, "the list shows both items")
	_check(api.definitions_of(api.load_path(PATH).doc).size() == 2, "both items are written")
	# The file started here is the module document, not a document of its own: its
	# items are the subsection this wizard owns, and the sections it does not own
	# are carried for whoever does.
	var written_file = api.load_path(PATH).doc
	_check(written_file.has("items") and not written_file.has("item_definitions")
		and written_file["items"]["item_definitions"].size() == 2,
		"a file started in the items wizard is a module document")
	_check(written_file.has("regions") and written_file["regions"].empty(),
		"with an empty regions section, waiting for the module editor")

	# Remove works on the file in memory; Save is what takes it away.
	reopened.get_node(ITEMS).get_root().get_children().get_next().select(0)
	# TreeItem.select() does not fire item_selected the way a click does, so call
	# the handler the list's signal lands on.
	reopened._on_row_selected("second_wand")
	var edit_status = reopened.get_node(STATUS).text
	_check(edit_status == "Editing second_wand",
		"selecting an item says which one is being edited: " + edit_status)
	reopened._on_remove_item()
	_check(_row_count(reopened) == 1, "the removed item leaves the list")
	_check(reopened.get_node(MODIFIED).visible,
		"a removal marks the file modified")
	_check(api.definitions_of(api.load_path(PATH).doc).size() == 2, "the file still holds it until Save")
	reopened._on_save()
	_check(not reopened.get_node(MODIFIED).visible,
		"the removal's Save clears the mark")
	var kept = api.load_path(PATH)
	_check(api.definitions_of(kept.doc).size() == 1, "Save writes the removal")
	_check(api.definitions_of(kept.doc)[0]["id"] == "test_wand",
		"the item that stays is the right one: " + str(api.definitions_of(kept.doc)[0].get("id", "")))
	_check(reopened.get_node(CARDS).get_child_count() == 1, "reopened form draws one genre override")
	var reopened_card = reopened.get_node(CARDS).get_child(0)
	_check(reopened_card.genre() == "SCIENCE_FICTION", "reopened genre card shows the genre")
	_check(reopened_card.name_edit.text == "Arc Pistol", "reopened genre card shows the name")
	_check(reopened.get_node(USES).get_child_count() == 1, "reopened form draws one use")
	var reopened_use = reopened.get_node(USES).get_child(0)
	_check(reopened_use.verb_edit.text == "zap", "reopened use card shows the verb")
	_check(reopened_use.success_edit.text.find("bolt") >= 0, "reopened use card shows the success text")
	_check(reopened.get_node(WEAPON_CHECK).pressed, "reopened form shows the weapon aspect")
	var reopened_range = reopened.get_node("Scroll/VBox/Form/Rows/WeaponFields/MaxRangeSpin")
	_check(reopened_range.value == 30, "reopened form shows the range")

	# A second use.
	reopened.form._on_add_use()
	_check(reopened.get_node(USES).get_child_count() == 2, "second use added")
	var second_use = reopened.get_node(USES).get_child(1)
	second_use.verb_edit.text = "fire"
	second_use.success_edit.text = "The coil spits flame."
	reopened._on_save()
	var two = api.load_path(PATH)
	_check(api.definitions_of(two.doc)[0]["uses"].size() == 2, "second use saved")
	_check(api.definitions_of(two.doc)[0]["uses"][0]["id"] == "zap", "first use kept")
	_check(api.definitions_of(two.doc)[0]["uses"][1]["id"] == "fire", "second use stored")

	# Two uses with the same verb are refused.
	var clash_card = reopened.get_node(USES).get_child(1)
	clash_card.verb_edit.text = "zap"
	var clash_saved = reopened._on_save()
	var clash_status = reopened.get_node(STATUS).text
	_check(not clash_saved, "a refused save reports that it failed")
	_check(clash_status.find("Not saved") >= 0, "duplicate verb is refused: " + clash_status.replace("\n", " / "))
	_check(reopened.get_node(STATUS).hint_tooltip == clash_status,
		"a refused save keeps its whole message for the tooltip")
	clash_card.verb_edit.text = "fire"

	# A use key the form does not show must survive an edit.
	var seeded = api.load_path(PATH)
	var seeded_doc = seeded.doc.duplicate(true)
	seeded_doc["items"]["item_definitions"][0]["uses"][1]["effect"] = {
		"stats": ["Health"],
		"amount": {"raw": "-1D", "backend": null}
	}
	var seeded_save = api.save_path(PATH, seeded.doc, seeded.revision, seeded_doc, ["items"])
	_check(seeded_save.ok, "use effect seeded")

	var preserver = WIZARD.instance()
	add_child(preserver)
	preserver.get_node(PATH_EDIT).text = PATH
	preserver._reload_items()
	var preserve_use = preserver.get_node(USES).get_child(1)
	preserve_use.success_edit.text = "The coil spits flame and sparks."
	preserver._on_save()
	var after = api.load_path(PATH)
	var uses = api.definitions_of(after.doc)[0]["uses"]
	_check(uses.size() == 2, "both uses still there after the edit")
	_check(uses[1].has("effect"), "unshown use key survives")
	_check(uses[1]["effect"]["amount"]["raw"] == "-1D", "unshown use key is intact")
	_check(uses[1]["description"]["success"]["default"].find("sparks") >= 0, "edited text landed")

	# The same rule for a definition: an item keeps the key it was authored with
	# and every key the form does not draw, the system among them now that the
	# file states it once for the module. The editor merges onto the record it
	# loaded rather than rebuilding one from the widgets, so a field the form
	# cannot show is not dropped by opening the item and pressing Save.
	var rt_path = RICH_PATH
	var rt_doc = {
		"_notes": ["seeded by the wizard test"],
		"version": "item-schema-draft-1",
		"module": "Module_Demo_003_Loc",
		"system": "D6POOL",
		"item_definitions": [{
			"id": "runed_sword",
			# Written before the file stated the system once for the module: a
			# record may still carry one, and the form must not lose it.
			"system": "D6POOL",
			"name": {
				"default": "Runed Sword",
				"overrides": [{"genre": "MYSTERY", "value": "Cipher Blade"}]
			},
			"description": {
				"default": "A blade with a script.",
				"overrides": [{"genre": "MYSTERY", "value": "Marks in the dark."}]
			},
			"economy": {"cost": 15, "weight": 3, "resale_value": 7},
			"stackable": true,
			"skill_gate": {"skill": "Lore", "required_level": {"raw": "2"}},
			# Every key inside the aspects the form draws that the form has no
			# widget for, plus a range type and a slot the toolset's list does not
			# name - a bracer's wrist: the design note's promise is that none of
			# them is rewritten by an edit.
			"aspects": {
				"weapon": {
					"damage": {"raw": "2D+1", "backend": 1},
					"damage_modifier": 0,
					"range": {"type": "thrown", "max_range": 12}
				},
				"equip": {"slot": "wrist", "defense": {"raw": "+1", "backend": 1}},
				"charges": {"max": 5, "recharge": "at dawn"},
				"plot": true,
				"scripts": ["on_use_zap"]
			},
			"uses": [{
				"id": "zap",
				"resolution": {"kind": "check", "skill": "Athletics"},
				"description": {"success": {
					"default": "It crackles.",
					"overrides": [{"genre": "MYSTERY", "value": "It hums with a secret."}]
				}},
				"effect": {"stats": ["Health"], "amount": {"raw": "-1D"}}
			}]
		}],
		"provisions": [{"space": "Shore_001", "items": [{"id": "runed_sword", "quantity": 2}]}]
	}
	_check(api.save_path(rt_path, rt_doc, "", rt_doc, ["items"]).ok,
		"a rich item is seeded")
	var rt_editor = WIZARD.instance()
	add_child(rt_editor)
	rt_editor.get_node(PATH_EDIT).text = rt_path
	rt_editor._reload_items()
	_check(rt_editor.form.slot_option.get_item_text(rt_editor.form.slot_option.get_selected()) == "wrist",
		"the form offers the slot the record was written with")
	# Edit something the form draws, so the save has work to do.
	rt_editor.get_node(NAME_EDIT).text = "Runed Blade"
	rt_editor._on_save()
	var rt_loaded = api.load_path(rt_path)
	_check(rt_loaded.ok, "the edited item loads back")
	var rt_definition = api.definitions_of(rt_loaded.doc)[0]
	_check(rt_definition["name"]["default"] == "Runed Blade", "the edited field is written")
	_check(rt_definition["name"]["overrides"][0]["value"] == "Cipher Blade", "the genre name override survives")
	_check(rt_definition["name"]["overrides"][0]["genre"] == "MYSTERY",
		"the override still names one genre, as a string")
	_check(rt_definition["description"]["overrides"][0]["value"] == "Marks in the dark.",
		"the genre description override survives")
	_check(rt_definition["system"] == "D6POOL", "the system the item was authored in survives")
	_check(rt_definition.has("stackable") and rt_definition["stackable"], "a field the form does not draw survives")
	_check(rt_definition.has("skill_gate") and rt_definition["skill_gate"]["skill"] == "Lore", "a gate survives")
	_check(rt_definition["aspects"].has("plot") and rt_definition["aspects"]["plot"], "a plot aspect survives")
	_check(rt_definition["aspects"].has("scripts"), "a scripts aspect survives")
	_check(rt_definition["aspects"]["weapon"]["range"]["max_range"] == 12, "an aspect the form draws is kept")
	_check(rt_definition["uses"][0]["effect"]["amount"]["raw"] == "-1D", "the use keeps its effect")
	_check(rt_loaded.doc["provisions"][0]["items"][0]["id"] == "runed_sword",
		"the provision still places the item")
	_check(rt_loaded.doc["_notes"] == ["seeded by the wizard test"], "the file's own notes stay")
	# The keys inside the aspects the form draws, which have no widget:
	_check(rt_definition["aspects"]["weapon"]["damage"].has("backend")
		and rt_definition["aspects"]["weapon"]["damage"]["backend"] == 1,
		"a damage backend the form cannot show survives")
	_check(rt_definition["aspects"]["weapon"].has("damage_modifier")
		and rt_definition["aspects"]["weapon"]["damage_modifier"] == 0,
		"the damage modifier survives")
	_check(rt_definition["aspects"]["weapon"]["range"]["type"] == "thrown",
		"a range type the form cannot choose stays what it was")
	_check(rt_definition["aspects"]["equip"]["slot"] == "wrist",
		"an equip slot the form's list does not know is kept")
	_check(rt_definition["aspects"]["equip"].has("defense")
		and rt_definition["aspects"]["equip"]["defense"]["raw"] == "+1",
		"a defence the form cannot show survives")
	_check(rt_definition["aspects"]["charges"].has("recharge")
		and rt_definition["aspects"]["charges"]["recharge"] == "at dawn",
		"a recharge the form cannot show survives")
	_check(rt_definition.has("economy") and rt_definition["economy"]["cost"] == 15,
		"an economy the form cannot show survives")
	var rt_success = rt_definition["uses"][0]["description"]["success"]
	_check(rt_success["default"] == "It crackles.", "the use's success text is written")
	_check(rt_success.has("overrides") and rt_success["overrides"][0]["value"] == "It hums with a secret.",
		"the use's success text keeps its genre overrides")

	# The form's Ranged? switch is the drawn part of the range, so switching it
	# off takes the range and nothing else: the rest of the weapon stays.
	rt_editor.get_node("Scroll/VBox/Form/Rows/WeaponFields/RangedCheck").pressed = false
	rt_editor._on_save()
	var rt_ranged = api.definitions_of(api.load_path(rt_path).doc)[0]
	_check(not rt_ranged["aspects"]["weapon"].has("range"),
		"switching the range off takes the range out of the record")
	_check(rt_ranged["aspects"]["weapon"].has("damage_modifier")
		and rt_ranged["aspects"]["weapon"]["damage_modifier"] == 0,
		"and leaves the rest of the weapon alone")
	rt_editor.get_node("Scroll/VBox/Form/Rows/WeaponFields/RangedCheck").pressed = true

	# A field the form draws but has been cleared comes out of the record, and
	# takes nothing else with it.
	rt_editor.get_node(WEAPON_CHECK).pressed = false
	rt_editor._on_save()
	var rt_cleared = api.definitions_of(api.load_path(rt_path).doc)[0]
	_check(not rt_cleared["aspects"].has("weapon"), "clearing a drawn field takes it out of the record")
	_check(rt_cleared["aspects"].has("plot"), "clearing one aspect leaves the others")
	_check(rt_cleared.has("stackable"), "clearing a drawn field leaves the undrawn ones")

	# A definition a provision places can be neither removed nor renamed: either
	# one leaves the file pointing at a tag nothing defines, which is a file that
	# will not load. Both are refused, in the same sentence, and both are answered
	# by the walk the validator itself uses - so the author is told what the
	# validator would have said, in the author's words instead of in paths.
	rt_editor._on_remove_item()
	var placed_status = rt_editor.get_node(STATUS).text
	_check(placed_status == "Cannot remove runed_sword: 1 placement(s) still place it",
		"removing a placed item is refused: " + placed_status)
	_check(_row_count(rt_editor) == 1, "the refused removal leaves the item in the list")
	_check(api.definitions_of(api.load_path(rt_path).doc).size() == 1, "the refused removal wrote nothing")

	rt_editor.get_node(ID_EDIT).text = "runed_blade"
	rt_editor.get_node(NAME_EDIT).text = "Runed Blade Renamed"
	_check(not rt_editor._on_save(), "renaming a placed item is refused")
	var rename_status = rt_editor.get_node(STATUS).text
	_check(rename_status.find("Cannot rename runed_sword: 1 placement(s) still place it") >= 0,
		"the rename is refused in the same words as the removal: " + rename_status)
	_check(rename_status.find("references unknown definition") < 0,
		"the refusal is the author's sentence, not the validator's raw path")
	_check(rt_editor.api.definitions_of(rt_editor.base)[0]["id"] == "runed_sword",
		"the refused rename keeps the record under the tag the file defines")
	_check(rt_editor.api.definitions_of(rt_editor.base)[0]["name"]["default"] == "Runed Blade Renamed",
		"and keeps the rest of the edit, so only the tag is held back")
	_check(rt_editor.get_node(ID_EDIT).text == "runed_blade",
		"the typed tag stays in the form, where it can be seen and changed back")
	_check(api.definitions_of(api.load_path(rt_path).doc)[0]["id"] == "runed_sword",
		"the refused rename wrote nothing")

	# Held back, not lost: the same edit goes through once the tag matches the
	# file again, so the refusal is not a dead end.
	rt_editor.get_node(ID_EDIT).text = "runed_sword"
	_check(rt_editor._on_save(), "the same edit saves once the tag matches the file")
	_check(api.definitions_of(api.load_path(rt_path).doc)[0]["name"]["default"] == "Runed Blade Renamed",
		"the edit that was held back is written")

	# A file from before the shape changed lists its genres. The override comes
	# in with no genre rather than a genre named after the list, so Save is
	# refused and the author picks one: nothing is silently renamed on the way
	# through.
	var old_shape_path = "user://wizard_test/old_shape.json"
	var old_shape_doc = {
		"_notes": [], "version": "item-schema-draft-1", "module": "",
		"item_definitions": [{
			"id": "old_wand", "system": "OPEND6",
			"name": {"default": "Old Wand",
				"overrides": [{"genre": ["SCIENCE_FICTION"], "value": "Wand"}]}
		}],
		"provisions": []
	}
	var old_writer = File.new()
	old_writer.open(old_shape_path, File.WRITE)
	old_writer.store_string(JSON.print(old_shape_doc, "  "))
	old_writer.close()
	var shaped = WIZARD.instance()
	add_child(shaped)
	shaped.get_node(PATH_EDIT).text = old_shape_path
	shaped._reload_items()
	var shaped_card = shaped.get_node(CARDS).get_child(0)
	_check(shaped.form.overrides_container.get_child_count() == 1, "the old override is shown")
	_check(shaped.form.overrides_container.get_child(0).genre() == "",
		"a list of genres comes in as no genre")
	_check(not shaped._on_save(), "the old shape is refused rather than renamed")
	_check(shaped.get_node(STATUS).text.find("genre") >= 0,
		"the refusal names the genre")

	# The list grows with its rows, stops at five, and says so when empty.
	var sizer = WIZARD.instance()
	add_child(sizer)
	sizer.get_node(PATH_EDIT).text = PATH
	sizer._reload_items()
	var sizer_list = sizer.get_node(ITEMS)
	var definitions = sizer.api.definitions_of(sizer.base)
	while definitions.size() < 7:
		definitions.append(definitions[0].duplicate(true))
	sizer.list.show_definitions(definitions, "")
	_check(sizer_list.rect_min_size.y == sizer.list.fitting.window_height(5),
		"the list stops growing after five rows")
	_check(not sizer.get_node("Scroll/VBox/Master/Rows/EmptyLabel").visible,
		"a full list shows no empty hint")

	var blank = WIZARD.instance()
	add_child(blank)
	blank.get_node(PATH_EDIT).text = "user://wizard_test/none.json"
	blank._reload_items()
	var blank_list = blank.get_node(ITEMS)
	_check(blank.get_node("Scroll/VBox/Master/Rows/EmptyLabel").visible,
		"an empty file says there are no items")
	_check(blank_list.rect_min_size.y == blank.list.fitting.fit_height(0),
		"an empty file's list shrinks to its header")
	_check(blank_list.rect_min_size.y < sizer_list.rect_min_size.y, "an empty list is shorter than a full one")

	# Show JSON prints the file as Save would write it, pretty-printed, in a
	# read-only window of its own. A second press refreshes that window instead
	# of stacking another.
	var viewer = WIZARD.instance()
	add_child(viewer)
	viewer.get_node(PATH_EDIT).text = PATH
	viewer._reload_items()
	var json_button = viewer.get_node("Scroll/VBox/Master/Rows/PathRow/ViewJSONButton")
	_check(json_button is Button and json_button.text == "Show JSON", "the path row offers the JSON view")
	viewer._on_view_json()
	_check(is_instance_valid(viewer.json_preview), "the JSON view opens in a window of its own")
	var preview_panel = viewer.json_preview.get_parent()
	_check(preview_panel.window_title() == "Items file - current JSON",
		"the JSON window says what it shows")
	var preview_text = viewer.json_preview.get_node("Text")
	_check(preview_text.readonly, "the JSON view cannot be edited")
	_check(preview_text.text.begins_with("{\n") and preview_text.text.find("\n  \"") >= 0,
		"the JSON is pretty-printed")
	_check(preview_text.text.find("test_wand") >= 0, "the view shows the current file")
	viewer._on_view_json()
	_check(preview_panel == viewer.json_preview.get_parent(), "a second press refreshes the same window")
	preview_panel.free()
	viewer.json_preview = null

	# The window the wizard opens is the wizard's own. It is a sibling of the panel
	# the wizard sits in rather than a child of it - the title bar drags the panel
	# it belongs to - so it does not ride the panel down, and it is closed when the
	# wizard goes. Driven through the panel's own close button, because that is one
	# of the ways the panel goes.
	var owner_panel = PANEL.instance()
	add_child(owner_panel)
	var owner_wizard = WIZARD.instance()
	owner_panel.add_child(owner_wizard)
	owner_wizard.get_node(PATH_EDIT).text = PATH
	owner_wizard._reload_items()
	owner_wizard._on_view_json()
	var owned_window = owner_wizard.json_window
	_check(owned_window != null and owned_window.get_parent() == get_tree().current_scene,
		"the JSON window lands in the app's scene, beside the wizard's panel")
	_check(owned_window.is_a_parent_of(owner_wizard.json_preview) and owned_window.get_child_count() > 1,
		"the window it opened holds the view it fills, past the panel's own chrome")
	owner_panel.get_node("Row/close window").emit_signal("button_up")
	_check(owner_panel.is_queued_for_deletion(), "the panel's close button closes the panel")
	yield(get_tree(), "idle_frame")
	_check(not is_instance_valid(owner_wizard), "the wizard goes with its panel")
	_check(not is_instance_valid(owned_window) or owned_window.is_queued_for_deletion(),
		"and the JSON window goes with the wizard")

	# A file that cannot be read is reported, not mistaken for an empty one, and
	# Save refuses rather than overwriting it. The form is cleared, so the
	# previous file's item cannot be carried into this one.
	var broken_path = "user://wizard_test/broken.json"
	var broken_file = File.new()
	broken_file.open(broken_path, File.WRITE)
	broken_file.store_string("{ \"item_definitions\": [")
	broken_file.close()
	var broken = WIZARD.instance()
	add_child(broken)
	broken.get_node(PATH_EDIT).text = broken_path
	broken._reload_items()
	var broken_status = broken.get_node(STATUS).text
	_check(broken_status.find("Not loaded") >= 0, "a corrupt file is reported as a load failure: " + broken_status)
	var broken_hint = broken.get_node("Scroll/VBox/Master/Rows/EmptyLabel")
	_check(broken_hint.visible and broken_hint.text.find("could not be read") >= 0,
		"the list says the file could not be read")
	_check(broken.get_node(ID_EDIT).text == "", "a failed load clears the form")
	_check(broken.get_node("Scroll/VBox/Master/Rows/ItemsHeader/RemoveItemButton").disabled,
		"a failed load disables Remove")
	broken._on_view_json()
	_check(is_instance_valid(broken.json_preview), "the JSON view opens on a failed load")
	var broken_view = JSON.parse(broken.json_preview.get_node("Text").text)
	_check(broken_view.error == OK and broken_view.result["items"]["item_definitions"].empty(),
		"the JSON view shows the empty document, not the previous item")
	_check(broken.json_preview.get_node("StatusBar/Label").text.find("did not load") >= 0,
		"the JSON view says the file did not load")
	broken.json_preview.get_parent().free()
	broken.json_preview = null
	broken.get_node(ID_EDIT).text = "rescue"
	broken.get_node(NAME_EDIT).text = "Rescue"
	_check(not broken._on_save(), "Save refuses over a corrupt file")
	_check(broken.get_node(STATUS).text.find("Not saved") >= 0,
		"the refusal is reported as not saved")
	var broken_check = File.new()
	broken_check.open(broken_path, File.READ)
	var broken_text = broken_check.get_as_text()
	broken_check.close()
	_check(broken_text == "{ \"item_definitions\": [", "the corrupt file is left as it was")

	# A refusal that is a list and not a sentence: the line carries the first
	# problem and says how many there are, and the button opens the rest, because
	# a file with four problems is not read in a line that clips.
	var many_path = "user://wizard_test/many_problems.json"
	var many_doc = {
		"_notes": [],
		"version": "item-schema-draft-1",
		"module": "",
		"item_definitions": [
			{"id": "sword", "system": "OPEND6", "name": {"default": "Sword"}},
			{"id": "sword", "system": "OPEND6", "name": {"default": "Twice"}},
			{"system": "OPEND6", "name": {"default": "No tag"}},
			{"id": "no_name", "system": "OPEND6"},
		],
		"provisions": [{"space": "Shore_001", "items": [
			{"id": "nowhere", "quantity": 1},
			{"id": "sword", "contents": [{"id": "also_nowhere"}]},
		]}],
	}
	var many_writer = File.new()
	many_writer.open(many_path, File.WRITE)
	many_writer.store_string(JSON.print(many_doc, "  "))
	many_writer.close()
	var listed = WIZARD.instance()
	add_child(listed)
	listed.get_node(PATH_EDIT).text = many_path
	listed._reload_items()
	var listed_status = listed.get_node(STATUS).text
	_check(listed_status == "Not loaded: items.item_definitions[1].id: duplicate sword",
		"the line carries the first problem only: " + listed_status)
	var problems_button = listed.get_node("StatusBar/CommitRow/ProblemsButton")
	_check(problems_button.visible, "more than one problem puts the button up")
	_check(problems_button.text == "4 problems",
		"the button says how many there are: " + problems_button.text)
	_check(listed.get_node(STATUS).hint_tooltip.split("\n").size() == 4,
		"the tooltip keeps the whole list")
	problems_button.emit_signal("pressed")
	var problems_dialog = listed.get_node("ProblemsDialog")
	_check(problems_dialog.visible, "the button opens the problems list")
	_check(problems_dialog.window_title == "Problems - not loaded",
		"the list says what it is a list of: " + problems_dialog.window_title)
	var problems = problems_dialog.get_node("List").text.split("\n")
	_check(problems.size() == 4, "the dialog lists every problem: " + str(problems.size()))
	_check(problems[0] == "items.item_definitions[1].id: duplicate sword" and problems[3].find("also_nowhere") >= 0,
		"the list is the line's problem and the rest, in the order they were found")
	_check(problems_dialog.get_node("List").readonly, "the list cannot be edited")
	problems_dialog.get_ok().emit_signal("pressed")
	_check(not problems_dialog.visible, "the list can be dismissed")

	# One problem is not a list, and a status that is not a refusal - Editing,
	# Loaded, Saved - takes the button and the list away with it.
	listed._show_errors(["one thing is wrong"])
	_check(not problems_button.visible, "one problem needs no button")
	_check(listed.get_node(STATUS).hint_tooltip == listed.get_node(STATUS).text,
		"one problem is the whole message")
	_check(listed.get_node(STATUS).text == "Not saved: one thing is wrong",
		"a single problem is written out in full")
	listed._set_status("Editing test_wand")
	_check(not problems_button.visible and listed.problems.empty(),
		"a status that is not a refusal forgets the list")

	# The panel asks the wizard before it goes. A clean wizard lets it close; one
	# holding edits refuses and puts the question up instead.
	var closer = WIZARD.instance()
	add_child(closer)
	closer.get_node(PATH_EDIT).text = PATH
	closer._reload_items()
	_check(closer.confirm_close(), "a clean wizard may close")
	closer._on_field_changed()
	_check(not closer.confirm_close(), "an edited wizard refuses to close")
	_check(closer.get_node("CloseDialog").visible, "the close question is put up")
	_check(closer.get_node("CloseDialog").get_ok().text == "Discard", "the question offers to discard")

	# The workspace is what the wizard opens on: the field reads the short way
	# inside it, a relative path is a file in it, and a file picked inside it
	# reads back short. The picker itself is not driven here - it hands its
	# choice to the wizard, and that is what these call.
	var workspace_dirs = Directory.new()
	workspace_dirs.make_dir_recursive("user://wizard_test/ashwood")
	var ashwood = ProjectSettings.globalize_path("user://wizard_test/ashwood").rstrip("/")
	Workspace.set_root(ashwood)
	var in_workspace = WIZARD.instance()
	add_child(in_workspace)
	_check(in_workspace.get_node(PATH_EDIT).text == "items.json",
		"the field opens on the workspace's own items file")
	_check(in_workspace.loaded_path == ashwood + "/items.json",
		"and the file the wizard works on is inside the workspace")
	in_workspace.get_node(ID_EDIT).text = "first_relic"
	in_workspace.get_node(NAME_EDIT).text = "First Relic"
	_check(in_workspace._on_save(), "a first item saves into the workspace")
	_check(workspace_dirs.file_exists(ashwood + "/items.json"), "which writes the module's items file")
	_check(api.definitions_of(api.load_path(ashwood + "/items.json").doc).size() == 1,
		"and what it writes is an items file")
	var saved_status = in_workspace.get_node(STATUS).text
	_check(saved_status.find("Saved items.json") >= 0,
		"the status says so in the spelling the field uses: " + saved_status)

	in_workspace._on_file_dialog_file_selected(ashwood + "/other.json")
	_check(in_workspace.get_node(PATH_EDIT).text == "other.json",
		"a file picked inside the workspace reads back short")
	in_workspace._on_file_dialog_file_selected("user://wizard_test/elsewhere.json")
	_check(in_workspace.get_node(PATH_EDIT).text == "user://wizard_test/elsewhere.json",
		"a file in the app's own directory reads as user://")
	in_workspace.queue_free()

	# The file the author is working on is remembered, so the next wizard opens
	# the module's items file rather than a name that was only ever a
	# placeholder. A path that names no file is not remembered - there is
	# nothing to come back to - which is why the two picks above left nothing.
	var second_file = File.new()
	second_file.open(ashwood + "/second.json", File.WRITE)
	second_file.store_string(JSON.print(api.empty_document()))
	second_file.close()
	var second_wizard = WIZARD.instance()
	add_child(second_wizard)
	second_wizard.get_node(PATH_EDIT).text = "second.json"
	second_wizard._reload_items()
	var reopening = WIZARD.instance()
	add_child(reopening)
	_check(reopening.get_node(PATH_EDIT).text == "second.json",
		"a wizard opens on the items file the last one was working on here")
	_check(reopening.loaded_path == ashwood + "/second.json",
		"which is the file it was left on, inside this workspace")
	second_wizard.queue_free()
	reopening.queue_free()

	# The memory is kept with the workspace it was made in: a name written for
	# the files of one project names nothing in another.
	workspace_dirs.make_dir_recursive("user://wizard_test/oakwood")
	var oakwood = ProjectSettings.globalize_path("user://wizard_test/oakwood").rstrip("/")
	Workspace.set_root(oakwood)
	var elsewhere = WIZARD.instance()
	add_child(elsewhere)
	_check(elsewhere.get_node(PATH_EDIT).text == "items.json",
		"and another workspace opens on its own items.json, not that name")
	elsewhere.queue_free()
	Workspace.set_root(ashwood)

	# With no workspace the field keeps the app's own default, which is where it
	# opened before there was a workspace at all.
	workspace_dirs.remove(Workspace.settings_path)
	Workspace.start([])
	var no_workspace = WIZARD.instance()
	add_child(no_workspace)
	_check(no_workspace.get_node(PATH_EDIT).text == "user://items.json",
		"with no workspace the field keeps the app's own default")
	no_workspace.queue_free()

	print("--- %d failure(s) ---" % failures)
	if failures > 0:
		OS.exit_code = 1
	get_tree().quit()


# What a list holding `rows` should be as tall as, measured here from the same
# theme on a tree of the test's own: the check is then of the list's size rather
# than of the list's own arithmetic.
func _list_height_for(host: Control, rows: int) -> int:
	var peer = Tree.new()
	peer.visible = false
	peer.hide_root = true
	host.add_child(peer)
	var fitting = FittingTree.new()
	fitting.measure(peer)
	var height = fitting.fit_height(rows)
	peer.queue_free()
	return height


# how many rows the item list is showing
func _row_count(wizard) -> int:
	var tree = wizard.get_node(ITEMS)
	var root = tree.get_root()
	if root == null:
		return 0
	var count = 0
	var row = root.get_children()
	while row != null:
		count += 1
		row = row.get_next()
	return count


func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  " + label)
	else:
		failures += 1
		print("FAIL  " + label)