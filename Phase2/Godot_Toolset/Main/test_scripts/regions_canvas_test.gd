#REGIONS CANVAS TEST:
#	Checks the Space Map View > Space Map opens: the card per space with its
#	badges, names, action, prose and choice rows, the prose cut at a word with an
#	ellipsis when the card's lines cannot hold it and kept whole for a tooltip the
#	card and its prose hand back drawn at the app's scale rather than the canvas's
#	zoom; the walk from the start laying out the columns
#	and a cycle ending; the spaces nothing reaches in a row below the walk, saying
#	so on their cards; a module with no start drawing every space there; the
#	lines - one a choice, one a
#	landing, two choices to one space two lines, a choice that names its own card
#	drawn as a loop out of it and back into it, each leaving the side of its
#	card at the choice's height and carrying a caret that points the way it runs
#	and keeps its size when the canvas is zoomed out -
#	and the brightening a picked card gives them; the card's three gestures (a
#	click picks, a press on a choice row picks the card while the row and not the
#	box is what moves, a drag moves it and it stays where it was put, a doubled
#	click opens the space's one window); the
#	session the window joins; the redraw an edit in another window causes; the two
#	writes a gesture makes - a row let go reorders the space's choices, a row let
#	go on another card points the choice there - and the refusal a space the
#	document will not take is given, rows back where the document has them; the
#	zoom and pan, with a line keeping to its card and a row picked over all the
#	space it is drawn in while the canvas is zoomed; the view the settings keep -
#	a dragged card's place, the scale and the pan written as a gesture ends, a
#	window opened afterwards standing where the last one was left, auto-arrange
#	laying the map out from the walk again, the by-place button grouping the
#	cards in blocks with the third filling them by the walk, and a place for a
#	space the map no longer draws dropped; and the states with no module or a
#	file that cannot be read.
#	Everything is read off the window's own nodes and the document it holds, so
#	what is checked is what an author sees rather than a helper's report.
#	Run: godot3 --no-window --path Main res://test_scripts/regions_canvas_test.tscn

extends Node

const CANVAS = preload("res://screens/regions_canvas/regions_canvas.tscn")
const PANEL = preload("res://user_interface/PersistentWindow.tscn")
const ItemSession = preload("res://middleware/items/ItemSession.gd")
const Regions = preload("res://middleware/module/RegionsDocument.gd")
const WindowOpener = preload("res://user_interface/window_opener.gd")
const ZoomAndDrag = preload("res://screens/regions_canvas/zoom_and_drag.gd")
const PLACE_SCENE := "res://screens/regions_editor/place_editor.tscn"

const CARD_SIZE := Vector2(360, 250)
const ORIGIN := Vector2(40, 24)
# Prose longer than a card's few lines of room, for the excerpt the card shows.
const LONG_PROSE := "Nobody comes here. The water lies still under a broken moon, the wreck of a " \
	+ "boat rests half in the mud, its hatch open to the tide, and no one has walked the shore " \
	+ "since the storm came."
# Prose that wraps to one line more than the card draws: a fitting measured from
# the font's line height alone counts that line as room the card does not have.
const THREE_LINE_PROSE := "The dock smells of salt and old rope, and gulls wheel above the " \
	+ "pilings where the nets dry, waiting for the boats to come home."
const WIRE_COLOR := Color(0.35, 0.35, 0.37, 1)
const LANDING_COLOR := Color(0.3, 0.42, 0.6, 1)
const WIRE_HOT := Color(0.85, 0.45, 0.1, 1)

var failures = 0
var home = ""
var api = Regions.new()
var host = null
var panel = null
var canvas = null
# The addresses a card's `selected` signal carried, for the checks that listen.
var _picked_at = []
var module_a = ""
var module_b = ""
var module_c = ""
var module_d = ""
var module_e = ""
var module_f = ""
var module_g = ""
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
	module_e = home + "/Module_E.json"
	module_f = home + "/Module_F.json"
	module_g = home + "/Module_G.json"
	bad = home + "/Bad.json"
	_write_json(module_a, _module())
	_write_json(module_b, _no_start())
	_write_json(module_c, _fan_module())
	_write_json(module_d, _blank_goto())
	_write_json(module_e, _loop_module())
	_write_json(module_f, _walk_places())
	_write_json(module_g, _talk_module())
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
	yield(_tooltips(), "completed")
	_layout()
	yield(_lines(), "completed")
	yield(_gestures(), "completed")
	_session()
	yield(_redraws(), "completed")
	yield(_writes(), "completed")
	yield(_talks(), "completed")
	yield(_fan(), "completed")
	yield(_loop(), "completed")
	yield(_states(), "completed")
	yield(_view(), "completed")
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
	_check(cards["Boat_000"].text_label.hint_tooltip == cards["Boat_000"].hint_tooltip,
		"prose the card holds whole answers with the card's hint where it stands")
	_check(cards["Boat_000"].choice_list.get_child_count() == 1,
		"one row per choice")
	_check(cards["Boat_001"].choice_list.get_child_count() == 2, "however many a space offers")
	_check(cards["Boat_001"].choice_list.get_child(0).text == "Back  ->  Boat_000",
		"a row reads its label and where it goes")
	_check(cards["Boat_001"].choice_list.get_child(1).text == "Cross the sea  ->  Sea_000",
		"in the space's own order")
	_check(not cards["Boat_000"].counts_label.visible,
		"a space holding nothing counts nothing")
	_check(cards["Boat_orphan"].text_label.text.begins_with("Nobody comes here."),
		"prose longer than the card shows where it starts")
	_check(cards["Boat_orphan"].text_label.text.ends_with("…"),
		"and stops at a word with an ellipsis saying it goes on")
	_check(cards["Boat_orphan"].text_label.text.length() < LONG_PROSE.length(),
		"shorter than the whole of it")
	_check(cards["Boat_orphan"].text_label.hint_tooltip == LONG_PROSE,
		"the whole of it kept as the tooltip")
	_check(cards["Dock_000"].text_label.text.ends_with("…"),
		"prose wrapping to one line more than the card draws is cut as well")
	_check(cards["Dock_000"].text_label.text.length() < THREE_LINE_PROSE.length(),
		"shorter than that prose, too")


# ============================================================
# The tooltips
# ============================================================

# The engine draws a tooltip at the scale of the control under the pointer, which
# inside the map is the canvas's zoom: zoomed out, the prose a card cuts short
# cannot be read at all. The card and its prose answer with a tooltip scaled the
# other way, so the engine's scale and the tooltip's cancel and the type is drawn
# at the app's size whatever the map is zoomed to.
func _tooltips() -> void:
	var card = _by_id()["Boat_orphan"]
	# The prose is the tooltip's owner only if the pointer stops on it, and a stop
	# would keep the card from hearing the press: a pass goes on to the card, so the
	# prose answers a hover and a press is still the card's.
	_check(card.text_label.mouse_filter == Control.MOUSE_FILTER_PASS,
		"the prose takes the hover's tooltip without keeping the card's presses")
	_check(card._make_custom_tooltip("read me") == null,
		"at zoom one the card leaves its tooltip to the engine")
	_check(card.text_label._make_custom_tooltip(LONG_PROSE) == null,
		"and so does its prose")

	canvas.zoom.rect_scale = Vector2(0.5, 0.5)
	yield(get_tree(), "idle_frame")
	var popup = card._make_custom_tooltip("read me")
	var read = _tooltip_read(popup)
	_check(read != null, "zoomed out, the card hands back a tooltip of its own")
	_check(read != null and read.rect_scale == Vector2(2, 2),
		"drawn at twice the scale of the card, cancelling the canvas's half")
	_check(read != null and read.get_font("font") == card.get_font("font", "Label"),
		"in the type the app draws the card's words in, not the zoom's share of it")
	_check(popup != null and read != null \
		and popup.rect_min_size == read.rect_size * read.rect_scale,
		"its box is the label as drawn, not as the zoom would leave it")
	var prose = card.text_label._make_custom_tooltip(LONG_PROSE)
	var prose_read = _tooltip_read(prose)
	_check(prose_read != null and prose_read.text == LONG_PROSE,
		"the prose's tooltip is the whole of the prose")

	# What the engine does with the popup, without waiting for a hover: a tooltip
	# that replaces one already up is left at scale one (deleting the old tooltip
	# forgets the control the engine meant to measure), while one that has nothing
	# to replace is given the canvas's own scale. Either way the words come out at
	# the app's size, the box is the words as drawn, and the popup is placed by the
	# pointer - the engine places one left at scale one as if it were the huge
	# thing the scale makes of it.
	var shown = card._make_custom_tooltip("read me")
	card.add_child(shown)
	shown.set_as_toplevel(true)
	for drawn in [Vector2(0.5, 0.5), Vector2.ONE]:
		shown.rect_scale = drawn
		shown.rect_position = Vector2(-4000, -4000)
		yield(get_tree(), "idle_frame")
		yield(get_tree(), "idle_frame")
		var shown_read = _tooltip_read(shown)
		_check(shown_read.get_global_transform().get_scale() == Vector2.ONE,
			"a tooltip the engine gives %s scale still draws the app's type" % drawn.x)
		var box = shown.rect_size * drawn
		_check(is_equal_approx(box.x, shown_read.rect_size.x) \
			and is_equal_approx(box.y, shown_read.rect_size.y),
			"with the box drawn the size of the words")
		_check(shown.rect_position.x >= 0.0 and shown.rect_position.y >= 0.0 \
			and shown.rect_position.x + box.x <= shown.get_viewport_rect().size.x,
			"placed back on the screen from the size it is drawn at")
	card.remove_child(shown)
	shown.queue_free()
	yield(get_tree(), "idle_frame")

	canvas.zoom.rect_scale = Vector2(2, 2)
	yield(get_tree(), "idle_frame")
	var big = card._make_custom_tooltip("read me")
	var big_read = _tooltip_read(big)
	_check(big_read != null and big_read.rect_scale == Vector2(0.5, 0.5),
		"zoomed in, the tooltip is drawn at half the canvas's two")
	canvas.zoom.rect_scale = Vector2.ONE
	yield(get_tree(), "idle_frame")


# The label inside a tooltip the app hands back, or null when there is none.
func _tooltip_read(tooltip):
	return tooltip.get_child(0) if tooltip != null and tooltip.get_child_count() > 0 else null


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

	# A line leaves the side of the offering card the target lies on - right or
	# left by which side of the card's middle the target's middle is - at the
	# choice's height, and reaches the nearest corner or side middle of the target.
	# The boat's cycle offers a choice back to the card on its left, so both sides
	# are read; the caret sits at the middle of the line, pointing the way it runs.
	var sides = {"left": 0, "right": 0}
	for line in canvas._lines:
		var from_card = canvas._by_key[str(line.get_meta("from"))]
		var to_card = canvas._by_key[str(line.get_meta("to"))]
		var from_rect = ZoomAndDrag.drawn_rect(from_card)
		var to_rect = ZoomAndDrag.drawn_rect(to_card)
		var from_at = canvas.wires_holder.get_global_transform().xform(line.points[0])
		var to_at = canvas.wires_holder.get_global_transform().xform(line.points[1])
		var right = to_rect.position.x + to_rect.size.x / 2.0 \
			>= from_rect.position.x + from_rect.size.x / 2.0
		sides["right" if right else "left"] += 1
		var side_x = from_rect.position.x + from_rect.size.x if right else from_rect.position.x
		_check(is_equal_approx(from_at.x, side_x),
			"a line leaves the side of the card the target lies on")
		_check(from_at.y >= from_rect.position.y and from_at.y <= from_rect.position.y + from_rect.size.y,
			"at a height on the card")
		var on_anchor = false
		var nearer = null
		for anchor in _anchors(to_rect):
			if to_at.distance_to(anchor) < 0.01:
				on_anchor = true
			if anchor.distance_squared_to(from_at) < to_at.distance_squared_to(from_at) - 0.5:
				nearer = anchor
		_check(on_anchor,
			"and reaches a corner or side middle of the target, not a point along its edge")
		_check(nearer == null, "the one nearest the card it came from")
		var caret = line.get_node_or_null("Caret")
		_check(caret != null and caret.color == line.default_color,
			"a caret in the line's own colour says which way it runs")
		if caret != null:
			_check(caret.position.distance_to((line.points[0] + line.points[1]) / 2.0) < 0.5,
				"drawn at the middle of the line")
			var aim = Vector2(cos(caret.rotation), sin(caret.rotation))
			_check(aim.distance_to((line.points[1] - line.points[0]).normalized()) < 0.01,
				"and turned to face where the line goes")
	_check(sides["left"] > 0 and sides["right"] > 0,
		"the cycle's way back leaves its card on the left, the walk's lines on the right")

	# A choice row whose middle is below the card - a row taller than the room the
	# card has for it - starts its line at the card's bottom, never outside the box.
	var one = _by_id()["Boat_001"]
	var tall = one.choice_list.get_child(0)
	tall.rect_min_size = Vector2(0, 600)
	yield(get_tree(), "idle_frame")
	var row = one.row_rect(int(tall.get_meta("option")))
	var rect = ZoomAndDrag.drawn_rect(one)
	var checked = 0
	for line in canvas._lines:
		if str(line.get_meta("from")) == canvas._key(one.at) \
				and int(line.get_meta("index")) == int(tall.get_meta("option")):
			var at = canvas.wires_holder.get_global_transform().xform(line.points[0])
			_check(is_equal_approx(at.y, rect.position.y + rect.size.y),
				"a row's middle below the card starts its line at the card's bottom")
			checked += 1
	_check(row.size.y > rect.size.y and checked == 1,
		"the row is taller than the card, and it is the line that was read")
	tall.rect_min_size = Vector2.ZERO
	yield(get_tree(), "idle_frame")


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

	# A press on a choice row is the author working on that card, so the card is
	# picked by it as a press anywhere else on the card picks it - and the row, not
	# the box, is what the press starts moving.
	var list = start.choice_list
	var row = list.get_child(0)
	var row_rect = ZoomAndDrag.drawn_rect(row)
	_picked_at = []
	start.connect("selected", self, "_on_card_picked")
	_check(list._press_at(row_rect.position + row_rect.size / 2.0) == row,
		"a press on a row starts that row's move")
	_check(_picked_at.size() == 1 and _picked_at[0] == start.at,
		"and picks the card the row belongs to")
	_check(not start._dragging, "while the box is not what the press grabbed")
	start.disconnect("selected", self, "_on_card_picked")
	list._row = null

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

	# A drag under the canvas's zoom moves the card with the pointer, not by the
	# zoom's share of it: one pixel of pointer is one pixel of the card as drawn.
	var zoom = canvas.get_node("Master/Canvas/Zoom")
	zoom.rect_scale = Vector2(2, 2)
	yield(get_tree(), "idle_frame")
	var one_now = _by_id()["Boat_001"]
	var drawn_before = ZoomAndDrag.drawn_rect(one_now).position
	press = InputEventMouseButton.new()
	press.button_index = BUTTON_LEFT
	press.pressed = true
	one_now._gui_input(press)
	motion = InputEventMouseMotion.new()
	motion.relative = Vector2(40, 20)
	one_now._input(motion)
	_check((ZoomAndDrag.drawn_rect(one_now).position - drawn_before).distance_to(Vector2(40, 20)) < 0.01,
		"a drag at the zoom moves the card as far as the pointer does")
	_release(one_now)
	zoom.rect_scale = Vector2.ONE
	one_now.rect_position = held + Vector2(60, 30)
	one_now.emit_signal("dragged", one_now.at)
	yield(get_tree(), "idle_frame")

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

	# Zoomed, the lines and the rows are read from the rectangles the cards are
	# drawn in: 3.5's get_global_rect() reports the size unscaled, which would put a
	# line inside or outside the card the moment the wheel was turned.
	canvas._update_wires()
	var off = 0
	for line in canvas._lines:
		var from_card = canvas._by_key[str(line.get_meta("from"))]
		var to_card = canvas._by_key[str(line.get_meta("to"))]
		var from_rect = ZoomAndDrag.drawn_rect(from_card)
		var to_rect = ZoomAndDrag.drawn_rect(to_card)
		var at = canvas.wires_holder.get_global_transform().xform(line.points[0])
		var right = to_rect.position.x + to_rect.size.x / 2.0 \
			>= from_rect.position.x + from_rect.size.x / 2.0
		if not is_equal_approx(at.x, from_rect.end.x if right else from_rect.position.x):
			off += 1
	_check(off == 0, "a line keeps to its card at the zoom, too")
	var first_row = _by_id()["Boat_000"].choice_list.get_child(0)
	var far_corner = ZoomAndDrag.drawn_rect(first_row)
	far_corner = far_corner.position + far_corner.size - Vector2(2, 2)
	_check(_by_id()["Boat_000"].choice_list._row_at(far_corner) == first_row,
		"and a row is picked over all the space it is drawn in")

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
	_check(_by_id()["Dock_001"].unreached_badge.visible,
		"and nothing leads to it, so the card says nothing reaches it")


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


# ============================================================
# A choice that starts a conversation
# ============================================================

# A talk has no card to point at: its entries are played beside the offering
# space, in that space's own location. The row says which conversation it starts,
# no line is drawn for it, and a row let go on another card is pointed there
# instead - the talk it named dropped, since a row leads one way or the other.
func _talks() -> void:
	CurrentModule.open(module_g)
	canvas.refresh()
	yield(get_tree(), "idle_frame")
	var boat = _by_id()["Boat_000"]
	_check(boat.choice_list.get_child(0).text == "Speak  ->  Talk: boat_talk",
		"a choice that starts a conversation says which one")
	_check(canvas._lines.size() == 3,
		"a conversation choice draws no line: the other choices and the landing, no more")
	for line in canvas._lines:
		_check(str(line.get_meta("from")) != canvas._key(boat.at),
			"and no line leaves the offering card for it")
	var dock = _by_id()["Dock_000"]
	var dock_point = dock.get_global_rect().position + dock.rect_size / 2.0
	boat._on_row_dropped(boat.choice_list.get_child(0), dock_point)
	yield(get_tree(), "idle_frame")
	var pointed = _options_of("Boat_000")
	_check(pointed.size() == 1 and str(pointed[0]["goto"]) == "Dock_000" \
		and not pointed[0].has("conversation") and not pointed[0].has("entry"),
		"a talk row let go on another card points there, with the talk it named dropped")
	_check(_by_id()["Boat_000"].choice_list.get_child(0).text == "Speak  ->  Dock_000",
		"and the row says where it goes now")

	# Back to the module the rest of the suite reads.
	CurrentModule.open(module_a)
	canvas.refresh()
	yield(get_tree(), "idle_frame")


# ============================================================
# A choice that names its own card
# ============================================================

# The shipped module offers a choice back to its own space (Water_001's "NA").
# A line to the card it is offered on has nowhere to go, so it is drawn as a loop
# out of the card's edge and back into it, beside the row, with the caret on the
# far side of the circle - not a line of no length with a caret standing on the
# card's edge, which is what it read as.
func _loop() -> void:
	CurrentModule.open(module_e)
	canvas.refresh()
	yield(get_tree(), "idle_frame")
	var water = _by_id()["Water_000"]
	var rect = ZoomAndDrag.drawn_rect(water)
	var key = canvas._key(water.at)
	var loop = null
	var plain = null
	for line in canvas._lines:
		if str(line.get_meta("from")) == key and str(line.get_meta("to")) == key:
			loop = line
		elif plain == null:
			plain = line
	_check(loop != null, "a choice that names its own card draws a line")
	_check(plain != null and plain.points.size() == 2,
		"and a choice that names another space is still a line of two points")
	if loop == null:
		return
	var xform = canvas.wires_holder.get_global_transform()
	var middle = int(loop.points.size() / 2)
	var from_at = xform.xform(loop.points[0])
	var to_at = xform.xform(loop.points[loop.points.size() - 1])
	var far_at = xform.xform(loop.points[middle])
	_check(loop.points.size() > 2,
		"the one that names its own card is drawn as a loop, not a sliver")
	_check(is_equal_approx(from_at.x, rect.end.x) and is_equal_approx(to_at.x, rect.end.x),
		"both of its ends are on the card's edge")
	var row = water.row_rect(int(water.choice_list.get_child(0).get_meta("option")))
	_check(is_equal_approx(from_at.y, row.position.y + row.size.y / 2.0),
		"it leaves the card at the height of the choice's row")
	_check(to_at.y > from_at.y and to_at.y <= rect.end.y,
		"and comes back into the card below it")
	_check(far_at.x > rect.end.x + 20.0,
		"reaching out past the edge before it turns back")
	_check(is_equal_approx(far_at.y, (from_at.y + to_at.y) / 2.0),
		"on a circle whose far point is level with the middle of the two ends")
	var caret = loop.get_node_or_null("Caret")
	_check(caret != null and caret.position.distance_to(loop.points[middle]) < 0.5,
		"the caret sits on the far point of the circle")
	_check(caret != null and sin(caret.rotation) > 0.9,
		"and is turned the way the circle runs - it comes back down into the card")

	# A row near the bottom of the card has no room below it, so the loop goes
	# above instead of running off the box: it is still drawn on the card.
	var first = water.choice_list.get_child(0)
	first.rect_min_size = Vector2(0, 600)
	yield(get_tree(), "idle_frame")
	from_at = xform.xform(loop.points[0])
	to_at = xform.xform(loop.points[loop.points.size() - 1])
	_check(from_at.y >= rect.position.y and to_at.y <= rect.end.y \
		and from_at.y < to_at.y,
		"a row too low for the loop under it draws the loop above, still on the card")
	first.rect_min_size = Vector2.ZERO
	yield(get_tree(), "idle_frame")


func _states() -> void:
	CurrentModule.open(module_b)
	canvas.refresh()
	yield(get_tree(), "idle_frame")
	_check(canvas._cards.size() == 5, "a module with no start still draws its spaces")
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
	_check(canvas._cards.empty(), "with no module the map says there is nothing to read")
	_check(status.text.find("No module open") >= 0, "and the bar says where to open one")

	CurrentModule.open(bad)
	canvas.refresh()
	yield(get_tree(), "idle_frame")
	_check(canvas._cards.empty(), "a file that cannot be read is not drawn as an empty module")
	_check(status.text.find("Not loaded:") >= 0, "and the refusal is the reader's own words")


# ============================================================
# The view the settings keep
# ============================================================

# Where the cards were dragged to and how far the canvas is zoomed and panned are
# the author's view of the module: they are written to the settings file as a
# gesture ends, not to the module, and a window opened on the module afterwards
# puts them back. Auto-arrange forgets them and lays the map out from the start
# again, By place forgets them and groups the cards by where they live in blocks
# of closeness, By place, then walk fills each location's block in the order the
# walk reaches its spaces, and a place kept for a space the map no longer draws is
# dropped.
func _view() -> void:
	CurrentModule.open(module_a)
	canvas.refresh()
	yield(get_tree(), "idle_frame")
	_check(not canvas.doc.has(canvas.VIEW_SECTION),
		"the map's view is not written into the module")

	var one = _by_id()["Boat_001"]
	var press = InputEventMouseButton.new()
	press.button_index = BUTTON_LEFT
	press.pressed = true
	one._gui_input(press)
	var motion = InputEventMouseMotion.new()
	motion.relative = Vector2(25, 15)
	one._input(motion)
	var left_at = one.rect_position
	_release(one)
	yield(get_tree(), "idle_frame")
	var stored = Settings.get_value(canvas.VIEW_SECTION, module_a, {})
	_check(typeof(stored) == TYPE_DICTIONARY,
		"letting a card go writes the map's view into the settings")
	var places = stored.get(canvas.PLACES_KEY, {}) if typeof(stored) == TYPE_DICTIONARY else {}
	_check(typeof(places) == TYPE_DICTIONARY and places.get(canvas._key(one.at)) == left_at,
		"with the place the card was left at")

	# The wheel and the pan are the view as well, and are kept with it.
	var wheel = InputEventMouseButton.new()
	wheel.button_index = BUTTON_WHEEL_UP
	wheel.pressed = true
	canvas.canvas_area._gui_input(wheel)
	yield(get_tree(), "idle_frame")
	_check(canvas.zoom.rect_scale.x > 1.0, "the wheel zooms the map")

	# A second window opened on the module stands where this one was left: the
	# dragged card, the scale and the pan are all read back out of the settings.
	var panel_two = PANEL.instance()
	host.add_child(panel_two)
	var canvas_two = CANVAS.instance()
	panel_two.add_child(canvas_two)
	yield(get_tree(), "idle_frame")
	var one_two = null
	for card in canvas_two._cards:
		if str(card.at.get("space", -1)) == str(one.at.get("space", -1)):
			one_two = card
			break
	_check(one_two != null and one_two.rect_position == left_at,
		"a window opened on the module puts the dragged card where it was left")
	_check(is_equal_approx(canvas_two.zoom.rect_scale.x, canvas.zoom.rect_scale.x),
		"and opens at the scale the map was left at")

	# Auto-arrange forgets the dragged places and lays the map out from the walk
	# again, and the settings keep the arrangement it made.
	var expected = canvas._layout(canvas.map.cards(canvas.doc))
	canvas.arrange_button.emit_signal("pressed")
	yield(get_tree(), "idle_frame")
	_check(canvas.zoom.rect_scale == Vector2.ONE,
		"auto-arrange puts the canvas back at the scale it opens at")
	_check(canvas.zoom.rect_position == Vector2.ZERO, "and back at its corner")
	var arranged = _by_id()["Boat_001"]
	_check(arranged.rect_position == expected[canvas._key(arranged.at)],
		"and the cards are where the walk lays them")
	stored = Settings.get_value(canvas.VIEW_SECTION, module_a, {})
	places = stored.get(canvas.PLACES_KEY, {}) if typeof(stored) == TYPE_DICTIONARY else {}
	_check(places.get(canvas._key(arranged.at)) == expected[canvas._key(arranged.at)],
		"the settings hold the arrangement auto-arrange made")

	# A place kept for a space the map no longer draws is dropped as the view is
	# written again, rather than left to sit in the settings.
	places["9/9/9"] = Vector2(5, 5)
	Settings.set_value(canvas.VIEW_SECTION, module_a, stored)
	panel_two.queue_free()
	yield(get_tree(), "idle_frame")
	panel_two = PANEL.instance()
	host.add_child(panel_two)
	canvas_two = CANVAS.instance()
	panel_two.add_child(canvas_two)
	yield(get_tree(), "idle_frame")
	var kept_card = canvas_two._cards[0] if not canvas_two._cards.empty() else null
	if kept_card != null:
		canvas_two.arrange_button.emit_signal("pressed")
		yield(get_tree(), "idle_frame")
	stored = Settings.get_value(canvas.VIEW_SECTION, module_a, {})
	places = stored.get(canvas.PLACES_KEY, {}) if typeof(stored) == TYPE_DICTIONARY else {}
	_check(not places.has("9/9/9"),
		"a place kept for a space the map does not draw is dropped when the view is written")
	panel_two.queue_free()
	yield(get_tree(), "idle_frame")

	# A caret is the one mark on the map that is read as a mark, so it is not drawn
	# at whatever size the canvas's zoom leaves it: zoomed out, it keeps the size it
	# has at zoom one rather than shrinking to a speck with the cards.
	canvas.zoom.rect_scale = Vector2(0.25, 0.25)
	yield(get_tree(), "idle_frame")
	var line = canvas._lines[0] if not canvas._lines.empty() else null
	var caret = line.get_node_or_null("Caret") if line != null else null
	_check(caret != null and is_equal_approx(caret.scale.x * canvas.zoom.rect_scale.x, 1.0),
		"zoomed out, a caret is drawn at the size it has at zoom one, not smaller")
	canvas.zoom.rect_scale = Vector2.ONE

	# By place forgets the dragged places as well, and groups the cards by where
	# they live: a location's spaces are one block packed as square as they make,
	# in the document's order, the location blocks of a region are a grid of their
	# own, and a region's grid starts below the one above it.
	var grouped = canvas._layout_by_place(canvas.map.cards(canvas.doc))
	canvas.places_button.emit_signal("pressed")
	yield(get_tree(), "idle_frame")
	_check(canvas.zoom.rect_scale == Vector2.ONE and canvas.zoom.rect_position == Vector2.ZERO,
		"by place puts the canvas back at its scale and corner")
	var grouped_cards = _by_id()
	var boat = grouped_cards["Boat_000"]
	var rocks = grouped_cards["Boat_001"]
	var orphan = grouped_cards["Boat_orphan"]
	var sea = grouped_cards["Sea_000"]
	var dock = grouped_cards["Dock_000"]
	_check(boat.rect_position == grouped[canvas._key(boat.at)],
		"a card stands where its place says")
	_check(rocks.rect_position.y == boat.rect_position.y \
			and rocks.rect_position.x > boat.rect_position.x,
		"one location's spaces are packed in a block, two across")
	_check(orphan.rect_position.x == boat.rect_position.x \
			and orphan.rect_position.y > boat.rect_position.y,
		"and the third below them")
	_check(sea.rect_position.y == boat.rect_position.y \
			and sea.rect_position.x > orphan.rect_position.x,
		"the next location of the region is a block beside the first")
	_check(dock.rect_position.y > orphan.rect_position.y \
			and dock.rect_position.x == boat.rect_position.x,
		"and the next region's blocks start below the one above")
	stored = Settings.get_value(canvas.VIEW_SECTION, module_a, {})
	places = stored.get(canvas.PLACES_KEY, {}) if typeof(stored) == TYPE_DICTIONARY else {}
	_check(places.get(canvas._key(boat.at)) == boat.rect_position,
		"the settings hold the arrangement by place")

	# The walk's arrangement is still its own: the other button lays the cards by
	# the walk from the start again.
	canvas.arrange_button.emit_signal("pressed")
	yield(get_tree(), "idle_frame")
	var walked = _by_id()["Boat_001"]
	_check(walked.rect_position == expected[canvas._key(walked.at)],
		"the walk's auto-arrange still lays the spaces by the walk")

	# By place, then walk: the same blocks, filled in the order the walk reaches
	# each location's spaces rather than the document's - here the start "Second"
	# is written after "First", and "Unreached" is pointed at by nothing - with
	# the locations themselves still in the document's order.
	CurrentModule.open(module_f)
	canvas.refresh()
	yield(get_tree(), "idle_frame")
	canvas.place_walk_button.emit_signal("pressed")
	yield(get_tree(), "idle_frame")
	var in_walk = _by_id()
	_check(in_walk["Second"].rect_position.y == in_walk["First"].rect_position.y \
			and in_walk["Second"].rect_position.x < in_walk["First"].rect_position.x,
		"by place, then walk fills the block in the order the walk reaches it")
	_check(in_walk["Unreached"].rect_position.x == in_walk["Second"].rect_position.x \
			and in_walk["Unreached"].rect_position.y > in_walk["Second"].rect_position.y,
		"with a space nothing reaches last")
	_check(in_walk["Hall_000"].rect_position.y == in_walk["Second"].rect_position.y \
			and in_walk["Hall_000"].rect_position.x > in_walk["First"].rect_position.x,
		"and the locations of the region beside one another, in the document's order")
	_check(in_walk["Field_000"].rect_position.x == in_walk["Second"].rect_position.x \
			and in_walk["Field_000"].rect_position.y > in_walk["Hall_000"].rect_position.y,
		"with the next row of the region's grid starting back at the left")
	canvas.places_button.emit_signal("pressed")
	yield(get_tree(), "idle_frame")
	var by_document = _by_id()
	_check(by_document["First"].rect_position.x < by_document["Second"].rect_position.x,
		"by place alone keeps the document's order in the block")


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
					_space("Boat_orphan", LONG_PROSE, []),
				]},
				{"name": "Sea", "description": "", "spaces": [
					{"id": "Sea_000", "action": "ChangeLocation",
						"action_params": ["Harbour", "Dock", "Dock_000"], "text": "",
						"options": []},
				]},
			]},
			{"name": "Harbour", "description": "", "locations": [
				{"name": "Dock", "description": "", "spaces": [_space("Dock_000", THREE_LINE_PROSE, [])]}]},
		],
		"items": {"item_definitions": []},
		"creatures": {"creature_definitions": []},
	}


# The same module with nothing flagged as the start.
func _no_start() -> Dictionary:
	var doc = _module()
	doc["regions"][0]["locations"][0]["spaces"][0].erase("start")
	return doc


# The same module with a choice that starts a conversation instead of naming a
# space, and the conversation it names.
func _talk_module() -> Dictionary:
	var doc = _module()
	doc["module"] = "Module_G"
	doc["regions"][0]["locations"][0]["spaces"][0]["options"] = [
		{"label": "Speak", "conversation": "boat_talk"}]
	doc["conversations"] = {"conversation_definitions": [
		{"id": "boat_talk", "entries": [
			{"id": "boat_talk_e00", "text": "The boat speaks.",
				"options": [{"label": "Goodbye."}]}]}]}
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


# A space offering a choice back to itself, as the shipped module's water does
# (Water_001's "NA"), and one leading elsewhere so a plain line is read beside it.
func _loop_module() -> Dictionary:
	return {
		"version": "module-schema-draft-1",
		"module": "Module_E",
		"system": "OPEND6",
		"regions": [
			{"name": "Realm", "description": "", "locations": [
				{"name": "Sea", "description": "", "spaces": [
					_space("Water_000", "You try to survive but cannot.", [
						{"label": "NA", "goto": "Water_000"},
						{"label": "Leave", "goto": "Shore_000"},
					], true),
					_space("Shore_000", "The shore.", []),
				]}]},
		],
		"items": {"item_definitions": []},
		"creatures": {"creature_definitions": []},
	}


# A location whose spaces the walk reaches in a different order than the document
# holds them - the start is written second - with a space nothing reaches after
# them, and two more locations, which the walk never arrives at, so the region's
# grid of blocks has a second row, for the arrangement that fills a block by the
# walk and leaves the locations in the document's order.
func _walk_places() -> Dictionary:
	return {
		"version": "module-schema-draft-1",
		"module": "Module_F",
		"system": "OPEND6",
		"regions": [
			{"name": "Realm", "description": "", "locations": [
				{"name": "Yard", "description": "", "spaces": [
					_space("First", "", [{"label": "Back", "goto": "Second"}]),
					_space("Second", "The start.", [{"label": "On", "goto": "First"}], true),
					_space("Unreached", "", []),
				]},
				{"name": "Hall", "description": "", "spaces": [
					_space("Hall_000", "", []),
				]},
				{"name": "Field", "description": "", "spaces": [
					_space("Field_000", "", []),
				]},
			]},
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


# The eight places a line can land on a card: its four corners and four side
# middles.
func _anchors(rect: Rect2) -> Array:
	var middle = rect.position + rect.size / 2.0
	return [
		Vector2(rect.position.x, middle.y), Vector2(rect.end.x, middle.y),
		Vector2(middle.x, rect.position.y), Vector2(middle.x, rect.end.y),
		rect.position, Vector2(rect.end.x, rect.position.y),
		rect.end, Vector2(rect.position.x, rect.end.y),
	]


func _write_json(path: String, doc: Dictionary) -> void:
	_write_text(path, JSON.print(doc, "  "))


func _write_text(path: String, text: String) -> void:
	var file = File.new()
	file.open(path, File.WRITE)
	file.store_string(text)
	file.close()


# What a card's `selected` signal carried, for the checks that listen to it.
func _on_card_picked(at: Dictionary) -> void:
	_picked_at.append(at)


func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  " + label)
	else:
		failures += 1
		print("FAIL  " + label)
