#REGIONS CANVAS TEST:
#	Checks the map View > Map opens: the card per space with its badges, names,
#	action, prose and choice rows; the walk from the start laying out the columns
#	and a cycle ending; the spaces nothing reaches under their heading; a module
#	with no start drawing every space there; the lines - one a choice, one a
#	landing, two choices to one space two lines - and the brightening a picked
#	card gives them; the card's three gestures (a click picks, a drag moves it and
#	it stays where it was put, a doubled click opens the space's one window); the
#	session the window joins; the redraw an edit in another window causes; the two
#	writes a gesture makes - a row let go reorders the space's choices, a row let
#	go on another card points the choice there - and the refusal a space the
#	document will not take is given, rows back where the document has them; the
#	zoom and pan; and the states with no module or a file that cannot be read.
#	Everything is read off the window's own nodes and the document it holds, so
#	what is checked is what an author sees rather than a helper's report.
#	Run: godot3 --no-window --path Main res://test_scripts/regions_canvas_test.tscn

extends Node

const CANVAS = preload("res://screens/regions_canvas/regions_canvas.tscn")
const PANEL = preload("res://user_interface/PersistentWindow.tscn")
const ItemSession = preload("res://middleware/items/ItemSession.gd")
const Regions = preload("res://middleware/module/RegionsDocument.gd")
const WindowOpener = preload("res://user_interface/window_opener.gd")
const PLACE_SCENE := "res://screens/regions_editor/place_editor.tscn"

const CARD_SIZE := Vector2(360, 250)
const ORIGIN := Vector2(40, 24)
const WIRE_COLOR := Color(0.35, 0.35, 0.37, 1)
const LANDING_COLOR := Color(0.3, 0.42, 0.6, 1)
const WIRE_HOT := Color(0.85, 0.45, 0.1, 1)

var failures = 0
var home = ""
var api = Regions.new()
var host = null
var panel = null
var canvas = null
var module_a = ""
var module_b = ""
var module_c = ""
var module_d = ""
var bad = ""


func _ready() -> void:
	print("--- regions canvas test ---")
	var dirs = Directory.new()
	dirs.make_dir_recursive("user://regions_canvas_test")
	home = ProjectSettings.globalize_path("user://regions_canvas_test").rstrip("/")
	CurrentModule.settings_path = "user://regions_canvas_test/toolset.cfg"
	dirs.remove(CurrentModule.settings_path)
	CurrentModule.start([])
	UiScale.settings_path = "user://regions_canvas_test/ui_scale.cfg"
	dirs.remove(UiScale.settings_path)
	UiScale.start()
	Settings.path = "user://regions_canvas_test/settings.cfg"
	dirs.remove(Settings.path)

	module_a = home + "/Module_A.json"
	module_b = home + "/Module_B.json"
	module_c = home + "/Module_C.json"
	module_d = home + "/Module_D.json"
	bad = home + "/Bad.json"
	_write_json(module_a, _module())
	_write_json(module_b, _no_start())
	_write_json(module_c, _fan_module())
	_write_json(module_d, _blank_goto())
	_write_text(bad, "{ not json")

	host = Control.new()
	host.rect_size = Vector2(1400, 900)
	add_child(host)
	panel = PANEL.instance()
	host.add_child(panel)
	CurrentModule.open(module_a)
	canvas = CANVAS.instance()
	panel.add_child(canvas)
	yield(get_tree(), "idle_frame")
	panel.rect_size = Vector2(1000, 700)
	yield(get_tree(), "idle_frame")

	_cards()
	_layout()
	_lines()
	yield(_gestures(), "completed")
	_session()
	yield(_redraws(), "completed")
	yield(_writes(), "completed")
	yield(_fan(), "completed")
	yield(_states(), "completed")
	print("--- %d failure(s) ---" % failures)
	get_tree().quit(1 if failures > 0 else 0)


# ============================================================
# The cards
# ============================================================

func _cards() -> void:
	_check(canvas._cards.size() == 5, "a card for every space in the module")
	var cards = _by_id()
	_check(_ids_in_order() == ["Boat_000", "Boat_001", "Boat_orphan", "Sea_000", "Dock_000"],
		"drawn in the document's order")
	_check(cards["Boat_000"].start_badge.visible, "the start wears its badge")
	_check(not cards["Boat_001"].start_badge.visible, "and nothing else does")
	_check(cards["Boat_orphan"].unreached_badge.visible, "a space nothing reaches says so")
	_check(not cards["Boat_000"].unreached_badge.visible, "and a reached one does not")
	_check(not cards["Sea_000"].unreached_badge.visible \
		and not cards["Dock_000"].unreached_badge.visible,
		"a space reached only by a ChangeLocation's landing is reached")
	_check(cards["Boat_000"].where_label.text == "Realm / Island",
		"a card names the region and location it sits in")
	_check(cards["Dock_000"].where_label.text == "Harbour / Dock", "wherever in the module it is")
	_check(cards["Boat_000"].action_label.text == "ShowText", "and the action it runs")
	_check(cards["Boat_000"].text_label.text == "The game has begun.", "and its prose")
	_check(cards["Boat_000"].choice_list.get_child_count() == 1,
		"one row per choice")
	_check(cards["Boat_001"].choice_list.get_child_count() == 2, "however many a space offers")
	_check(cards["Boat_001"].choice_list.get_child(0).text == "Back  ->  Boat_000",
		"a row reads its label and where it goes")
	_check(cards["Boat_001"].choice_list.get_child(1).text == "Cross the sea  ->  Sea_000",
		"in the space's own order")
	_check(not cards["Boat_000"].counts_label.visible,
		"a space holding nothing counts nothing")


# ============================================================
# The layout
# ============================================================

func _layout() -> void:
	var cards = _by_id()
	var start = cards["Boat_000"]
	_check(start.rect_position == ORIGIN, "the start is the first card drawn")
	_check(start.rect_size.x >= CARD_SIZE.x and start.rect_size.y >= CARD_SIZE.y,
		"at the size the canvas gives a card")
	var one = cards["Boat_001"]
	_check(one.rect_position.x > start.rect_position.x \
		and one.rect_position.y == start.rect_position.y,
		"what the start leads to stands in the column beside it")
	_check(cards["Sea_000"].rect_position.x > one.rect_position.x,
		"and what that leads to the column beside that")
	_check(cards["Dock_000"].rect_position.x > cards["Sea_000"].rect_position.x,
		"a landing's space is laid out like any other the walk arrives at")
	_check(one.rect_position != cards["Boat_000"].rect_position,
		"the cycle back to the start does not draw the start twice")
	var orphan = cards["Boat_orphan"]
	_check(orphan.rect_position.y > start.rect_position.y + CARD_SIZE.y,
		"a space no walk reaches is drawn under the walk")
	_check(orphan.rect_position.x == ORIGIN.x, "at the head of its own row")
	_check(canvas.heading_label.visible, "under a heading")
	_check(canvas.heading_label.text == "1 space no walk from the start reaches",
		"that says what those spaces are")
	_check(canvas.heading_label.rect_position.y < orphan.rect_position.y,
		"and stands above them")


# ============================================================
# The lines
# ============================================================

func _lines() -> void:
	_check(canvas._lines.size() == 4,
		"a line for each choice and one for the landing, nothing for the space nothing points at")
	var choices = 0
	var landings = 0
	for line in canvas._lines:
		if str(line.get_meta("kind")) == "landing":
			landings += 1
			_check(line.default_color == LANDING_COLOR, "a landing is drawn in its own colour")
		else:
			choices += 1
			_check(line.default_color == WIRE_COLOR, "a choice is drawn plain until it is picked")
		_check(line.visible and line.points.size() == 2 and line.points[0] != line.points[1],
			"and joins two points on the canvas")
	_check(choices == 3 and landings == 1, "three choices and one landing")


# ============================================================
# The card's gestures
# ============================================================

func _gestures() -> void:
	var start = _by_id()["Boat_000"]
	var press = InputEventMouseButton.new()
	press.button_index = BUTTON_LEFT
	press.pressed = true
	start._gui_input(press)
	_check(start.highlight.visible, "a click picks the card")
	_check(not _by_id()["Boat_001"].highlight.visible, "and only that card")
	var status = canvas.get_node("StatusBar/CommitRow/StatusLabel")
	_check(status.text.find("Boat_000") >= 0, "the bar names what is picked")
	var hot = 0
	for line in canvas._lines:
		if line.default_color == WIRE_HOT:
			hot += 1
	_check(hot == 2, "and the lines at its ends brighten - one in, one out")
	_release(start)

	# A card dragged on the canvas moves with the pointer and keeps the place the
	# author put it in when the map is drawn again.
	var one = _by_id()["Boat_001"]
	press = InputEventMouseButton.new()
	press.button_index = BUTTON_LEFT
	press.pressed = true
	var held = one.rect_position
	one._gui_input(press)
	var motion = InputEventMouseMotion.new()
	motion.relative = Vector2(60, 30)
	one._input(motion)
	_check(one.rect_position == held + Vector2(60, 30), "a dragged card follows the pointer")
	_release(one)
	canvas.session.emit_signal("regions_changed", "Boat_001")
	yield(get_tree(), "idle_frame")
	_check(_by_id()["Boat_001"].rect_position == held + Vector2(60, 30),
		"and stays where it was put when the map is drawn again")
	_check(_by_id()["Boat_000"].rect_position == ORIGIN,
		"while the others keep their layout places")

	# The doubled click opens the space's own window, and asking again raises the
	# one window rather than stacking a second.
	var start_now = _by_id()["Boat_000"]
	var double = InputEventMouseButton.new()
	double.button_index = BUTTON_LEFT
	double.pressed = true
	double.doubleclick = true
	start_now._gui_input(double)
	yield(get_tree(), "idle_frame")
	var window = WindowOpener.find_scene(host, PLACE_SCENE)
	_check(window != null, "a doubled click opens the space's window")
	var content = null
	if window != null:
		for child in window.get_children():
			if child.has_method("show_place"):
				content = child
				break
	_check(content != null and content.kind == "space", "the place window, on that kind")
	if content != null:
		_check(int(content.at.get("space", -1)) == 0, "and on that space")
	start_now._gui_input(double)
	yield(get_tree(), "idle_frame")
	_check(WindowOpener.all_scenes(host, PLACE_SCENE).size() == 1,
		"and asking for it again raises the one window")
	if window != null:
		window.queue_free()
	yield(get_tree(), "idle_frame")


# The window of a place is closed for the checks that follow by taking its panel
# out; the place window's own guard is not what this suite is about.
func _release(card) -> void:
	var let_go = InputEventMouseButton.new()
	let_go.button_index = BUTTON_LEFT
	let_go.pressed = false
	card._input(let_go)


# ============================================================
# The session
# ============================================================

func _session() -> void:
	_check(canvas.session != null, "the window holds a session")
	_check(canvas.session == ItemSession.find(host, module_a),
		"the same one the file is found by, not a reading of its own")
	_check(canvas.get_meta(ItemSession.SESSION_META) == canvas.session,
		"and the meta every window finds the session by")
	_check(canvas.doc == canvas.session.doc, "the canvas draws the session's tree itself")
	var before = JSON.print(canvas.doc)
	var zoom = canvas.get_node("Master/Canvas/Zoom")
	var zoomer = canvas.get_node("Master/Canvas")
	var wheel = InputEventMouseButton.new()
	wheel.button_index = BUTTON_WHEEL_UP
	wheel.pressed = true
	zoomer._gui_input(wheel)
	_check(zoom.rect_scale.x > 1.0, "the wheel zooms the cards")
	var held = zoom.rect_position
	var press = InputEventMouseButton.new()
	press.button_index = BUTTON_LEFT
	press.pressed = true
	zoomer._gui_input(press)
	var motion = InputEventMouseMotion.new()
	motion.relative = Vector2(30, 20)
	zoomer._input(motion)
	_check(zoom.rect_position == held + Vector2(30, 20), "a drag on the background pans")
	_release(zoomer)
	_check(JSON.print(canvas.doc) == before, "and neither touches the document")
	zoom.rect_scale = Vector2.ONE
	zoom.rect_position = Vector2.ZERO


# ============================================================
# The redraw
# ============================================================

func _redraws() -> void:
	# An edit made in another window reaches the map through the session.
	var edited = api.set_space(canvas.doc, "Boat_001", {"text": "The boat moans."})
	_check(edited["ok"], "a space's prose is written into the tree")
	canvas.session.set_modified(true)
	canvas.session.emit_signal("regions_changed", "Boat_001")
	yield(get_tree(), "idle_frame")
	_check(canvas._cards.size() == 5, "the map is drawn again with the same cards")
	_check(_by_id()["Boat_001"].text_label.text == "The boat moans.",
		"and a card says what the tree says now")
	_check(canvas.get_node("StatusBar/CommitRow/ModifiedLabel").visible,
		"the modified mark follows the session's own")

	# A space added in the Regions window is a card the map has not drawn before.
	api.add_space(canvas.doc, {"region": 1, "location": 0}, "Dock_001")
	canvas.session.emit_signal("regions_changed", "")
	yield(get_tree(), "idle_frame")
	_check(canvas._cards.size() == 6, "a space added to the document is a card added to the map")
	_check(canvas.heading_label.text == "2 spaces no walk from the start reaches",
		"and nothing leads to it, so the heading counts it")


# ============================================================
# Reordering and pointing, through the card's own drop handler
# ============================================================

# The two writes a gesture makes. A row dragged up or down is the space's new
# order; a row dragged onto another card points that choice there. Both are what
# the document holds afterwards, written through the rule a place window writes
# by. A space the rule will not take is refused here as well: the rows go back
# where the document has them, and the bar carries the document's words.
func _writes() -> void:
	# A reorder: the rows are moved in the list, then let go over the room around
	# the cards, which is what a drop that is not on a card means.
	var one = _by_id()["Boat_001"]
	var list = one.choice_list
	_check(list.get_child(0).text == "Back  ->  Boat_000",
		"the space's choices begin in the document's order")
	canvas.session.set_modified(false)
	yield(get_tree(), "idle_frame")
	var moved = list.get_child(0)
	list.move_child(moved, 1)
	one._on_row_dropped(moved, Vector2(-1000, -1000))
	yield(get_tree(), "idle_frame")
	var reordered = _options_of("Boat_001")
	_check(reordered.size() == 2 and str(reordered[0]["label"]) == "Cross the sea" \
		and str(reordered[1]["label"]) == "Back",
		"a row let go on the canvas is the space's new order, in the document")
	_check(_by_id()["Boat_001"].choice_list.get_child(0).text == "Cross the sea  ->  Sea_000",
		"and the card is drawn again in that order")
	_check(canvas.get_node("StatusBar/CommitRow/ModifiedLabel").visible,
		"the drop marks the session modified")

	# Pointing one: the choice is let go on the card it should lead to, and the
	# line follows it there.
	var zero = _by_id()["Boat_000"]
	var dock = _by_id()["Dock_000"]
	var dock_key = canvas._key(dock.at)
	var dock_point = dock.get_global_rect().position + dock.rect_size / 2.0
	zero._on_row_dropped(zero.choice_list.get_child(0), dock_point)
	yield(get_tree(), "idle_frame")
	var pointed = _options_of("Boat_000")
	_check(pointed.size() == 1 and str(pointed[0]["goto"]) == "Dock_000",
		"a row let go on another card points the choice at that space")
	_check(_by_id()["Boat_000"].choice_list.get_child(0).text == "Look around  ->  Dock_000",
		"and the row says where it goes now")
	_check(canvas.get_node("StatusBar/CommitRow/StatusLabel").text.find("now goes to Dock_000") >= 0,
		"the bar says what the drop did")
	var lines_to_dock = 0
	for line in canvas._lines:
		if str(line.get_meta("to")) == dock_key:
			lines_to_dock += 1
	_check(lines_to_dock == 2, "a line follows the choice to the card it now names")

	# A refusal: this space's choice has nothing written as its goto, which the
	# document will not take however the rows are ordered.
	CurrentModule.open(module_d)
	canvas.refresh()
	yield(get_tree(), "idle_frame")
	var next = _by_id()["Next"]
	var unfinished = next.choice_list.get_child(0)
	_check(unfinished.text == "Unfinished  ->  (nowhere yet)",
		"the half-made choice draws as one")
	next.choice_list.move_child(unfinished, 1)
	next._on_row_dropped(unfinished, Vector2(-1000, -1000))
	yield(get_tree(), "idle_frame")
	var kept = _options_of("Next")
	_check(kept.size() == 2 and str(kept[0]["label"]) == "Unfinished",
		"a refused reorder leaves the document's order alone")
	_check(_by_id()["Next"].choice_list.get_child(0).text == "Unfinished  ->  (nowhere yet)",
		"and the rows are drawn back where the document has them")
	var status = canvas.get_node("StatusBar/CommitRow/StatusLabel")
	_check(status.text.find("Not kept:") >= 0, "the bar carries the refusal")
	_check(status.hint_tooltip.find("goto") >= 0, "in the document's own words")

	# The same row let go on another card is written, since naming a space is what
	# makes the choice whole.
	var start_card = _by_id()["Start"]
	var start_point = start_card.get_global_rect().position + start_card.rect_size / 2.0
	_by_id()["Next"]._on_row_dropped(_by_id()["Next"].choice_list.get_child(0), start_point)
	yield(get_tree(), "idle_frame")
	var whole = _options_of("Next")
	_check(whole.size() == 2 and str(whole[0]["goto"]) == "Start",
		"a drop on a card finishes a choice that named nowhere")

	# Back to the module the rest of the suite reads.
	CurrentModule.open(module_a)
	canvas.refresh()
	yield(get_tree(), "idle_frame")


# ============================================================
# No start, and a fan
# ============================================================

func _fan() -> void:
	CurrentModule.open(module_c)
	canvas.refresh()
	yield(get_tree(), "idle_frame")
	var cards = _by_id()
	_check(canvas._cards.size() == 4, "the fan module's four spaces are drawn")
	var spring = cards["Leaf_a"].rect_position
	_check(spring.x == cards["Leaf_b"].rect_position.x \
		and spring.x == cards["Leaf_c"].rect_position.x,
		"the spaces one space leads to share the column beside it")
	_check(spring.y < cards["Leaf_b"].rect_position.y \
		and cards["Leaf_b"].rect_position.y < cards["Leaf_c"].rect_position.y,
		"stacked in the order their choices are written")
	_check(cards["Leaf_a"].rect_position.x > cards["Hub"].rect_position.x,
		"beside the space that leads there")
	_check(canvas._lines.size() == 5, "every choice is a line, the one back to the hub too")
	var leaf_key = canvas._key(cards["Leaf_a"].at)
	var at_a = 0
	for line in canvas._lines:
		if str(line.get_meta("to")) == leaf_key:
			at_a += 1
	_check(at_a == 2, "two choices to one space are two lines")


func _states() -> void:
	CurrentModule.open(module_b)
	canvas.refresh()
	yield(get_tree(), "idle_frame")
	_check(canvas._cards.size() == 5, "a module with no start still draws its spaces")
	_check(canvas.heading_label.visible, "under a heading")
	_check(canvas.heading_label.text.find("No start space is flagged") >= 0,
		"that says the module flags no start")
	var start_badges = 0
	var x = ORIGIN.x
	for card in canvas._cards:
		if card.start_badge.visible:
			start_badges += 1
		_check(card.rect_position.y == ORIGIN.y, "with every space in the one row")
		_check(card.rect_position.x == x, "drawn left to right")
		x += CARD_SIZE.x + 60.0
	_check(start_badges == 0, "and none of them wearing a start badge")
	var status = canvas.get_node("StatusBar/CommitRow/StatusLabel")
	_check(status.text.find("no start") >= 0, "the bar says the module flags no start")

	CurrentModule.close(false)
	canvas.refresh()
	yield(get_tree(), "idle_frame")
	_check(canvas._cards.empty() and not canvas.heading_label.visible,
		"with no module the map says there is nothing to read")
	_check(status.text.find("No module open") >= 0, "and the bar says where to open one")

	CurrentModule.open(bad)
	canvas.refresh()
	yield(get_tree(), "idle_frame")
	_check(canvas._cards.empty(), "a file that cannot be read is not drawn as an empty module")
	_check(status.text.find("Not loaded:") >= 0, "and the refusal is the reader's own words")


# ============================================================
# The fixture
# ============================================================

# The module the Regions window's own suite draws: a cycle between two boat
# spaces, a third nothing points at, a space reached only by a ChangeLocation's
# landing, and a choice that crosses from one location into another.
func _module() -> Dictionary:
	return {
		"version": "module-schema-draft-1",
		"module": "Module_A",
		"system": "OPEND6",
		"regions": [
			{"name": "Realm", "description": "", "locations": [
				{"name": "Island", "description": "", "spaces": [
					_space("Boat_000", "The game has begun.",
						[{"label": "Look around", "goto": "Boat_001"}], true),
					_space("Boat_001", "The boat rocks.", [
						{"label": "Back", "goto": "Boat_000"},
						{"label": "Cross the sea", "goto": "Sea_000"},
					]),
					_space("Boat_orphan", "Nobody comes here.", []),
				]},
				{"name": "Sea", "description": "", "spaces": [
					{"id": "Sea_000", "action": "ChangeLocation",
						"action_params": ["Harbour", "Dock", "Dock_000"], "text": "",
						"options": []},
				]},
			]},
			{"name": "Harbour", "description": "", "locations": [
				{"name": "Dock", "description": "", "spaces": [_space("Dock_000", "", [])]}]},
		],
		"items": {"item_definitions": []},
		"creatures": {"creature_definitions": []},
	}


# The same module with nothing flagged as the start.
func _no_start() -> Dictionary:
	var doc = _module()
	doc["regions"][0]["locations"][0]["spaces"][0].erase("start")
	return doc


# One space leading to three, one of them twice, and a way back to itself: the
# fan a canvas exists to draw.
func _fan_module() -> Dictionary:
	return {
		"version": "module-schema-draft-1",
		"module": "Module_C",
		"system": "OPEND6",
		"regions": [
			{"name": "Wood", "description": "", "locations": [
				{"name": "Clearing", "description": "", "spaces": [
					_space("Hub", "Paths lead out.", [
						{"label": "A", "goto": "Leaf_a"},
						{"label": "B", "goto": "Leaf_b"},
						{"label": "C", "goto": "Leaf_c"},
						{"label": "Again", "goto": "Hub"},
						{"label": "A again", "goto": "Leaf_a"},
					], true),
					_space("Leaf_a", "", []),
					_space("Leaf_b", "", []),
					_space("Leaf_c", "", []),
				]}]},
		],
		"items": {"item_definitions": []},
		"creatures": {"creature_definitions": []},
	}


# A space whose choice names nowhere: the document refuses a space whose choices
# are not whole, which is the refusal a reorder on the canvas must not smuggle
# past it - and naming a space is what a drop on a card can finish.
func _blank_goto() -> Dictionary:
	return {
		"version": "module-schema-draft-1",
		"module": "Module_D",
		"system": "OPEND6",
		"regions": [
			{"name": "Realm", "description": "", "locations": [
				{"name": "Island", "description": "", "spaces": [
					_space("Start", "Begin.", [{"label": "Go", "goto": "Next"}], true),
					_space("Next", "The end.", [
						{"label": "Unfinished", "goto": ""},
						{"label": "Back", "goto": "Start"},
					]),
				]}]},
		],
		"items": {"item_definitions": []},
		"creatures": {"creature_definitions": []},
	}


func _space(id: String, text: String, options: Array, start := false) -> Dictionary:
	var space = {"id": id, "action": "ShowText", "action_params": [], "text": text,
		"options": options}
	if start:
		space["start"] = true
	return space


# ============================================================
# Readings off what is drawn
# ============================================================

func _by_id() -> Dictionary:
	var found = {}
	for card in canvas._cards:
		found[card.id_label.text] = card
	return found


# What the document holds as one space's choices, read the way a window reads it
# rather than off a card: the check is what was written, not what was drawn.
func _options_of(id: String) -> Array:
	var found = api.find_space(canvas.doc, id)
	if found.empty():
		return []
	var options = found["space"].get("options", [])
	return options if typeof(options) == TYPE_ARRAY else []


func _ids_in_order() -> Array:
	var ids = []
	for card in canvas._cards:
		ids.append(card.id_label.text)
	return ids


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
