#REGIONS CANVAS:
#	The module's spaces drawn as a map: a card for every space, a line for every
#	choice that leads from one to another, and a line from a ChangeLocation's card
#	to the space it lands in. It is the graphical half of the regions editor the
#	XML editor had (View > Map; the XML editor itself is retired separately), drawn
#	from the JSON document rather than from XML: the cards and the wires are
#	RegionsMap's reading of the one session tree every window on the file edits.
#	The layout is a walk from the space the module flags as its start: a space's
#	destinations stack in the column to its right, and a space already drawn is not
#	drawn again, so a cycle draws its lines and ends. Spaces no walk reaches - or
#	every space, when the module flags no start - are drawn under a heading of
#	their own, since a space the author has written but nothing leads to is exactly
#	what the map is for. A card the author drags stays where it was put while the
#	window is open; the next reading lays new cards in the slots and leaves the
#	dragged ones alone.
#	A card is a door: a doubled click, or Enter while it has the focus, opens the
#	space's own window - PlaceEditor.open_place, the one door the Regions list and
#	the module tree use - so every way to a space raises one window. A click picks
#	a card and its lines brighten, which is how an author follows one thread
#	through a crowded map. Zooming and panning are the canvas's, with the wheel and
#	a drag on the background.
#	The window joins the file's session rather than reading the file over work
#	another window holds, and follows it: an edit made in a place window, a reload,
#	a save or a merge redraws the map. The map writes the choices and nothing else:
#	a row dragged up or down is the space's new order, a row dragged onto another
#	card is a choice pointed there, both written through the document's own rule.
#	A refusal leaves the tree as it was, so the redraw puts the rows back and the
#	bar carries the document's words. Everything else - the fields, the start,
#	adding and removing - is a place window's. Close asks nothing, since nothing is
#	ever left unwritten here.
#	The shape is the Regions window's: a heading, the pane that takes the rest of
#	the height, and the status bar that says what was read and what the document's
#	rules make of it. The pane is the canvas rather than a list; it scrolls - pans -
#	inside itself, never as one scrollbar around the window.

extends Control

const Regions = preload("res://middleware/module/RegionsDocument.gd")
const RegionsMap = preload("res://middleware/module/RegionsMap.gd")
const ItemSession = preload("res://middleware/items/ItemSession.gd")
const PlaceEditor = preload("res://screens/regions_editor/place_editor.gd")
const DialogLayout = preload("res://user_interface/dialog_layout.gd")
const CARD = preload("res://screens/regions_canvas/space_card.tscn")

const TITLE := "Map"
# What the panel would like to open at, the smallest it can be dragged to before
# the canvas pans instead, and the room the panel's chrome takes around its rect.
const OPEN_SIZE := Vector2(980, 660)
const MIN_SIZE := Vector2(460, 320)
const FRAME_ALLOWANCE := Vector2(30, 40)
# The status bar keeps 3px above and below its row, and the canvas above it stops
# 6px before the bar.
const STATUS_BAR_MARGIN := 3.0
const STATUS_BAR_GAP := 6.0
# How big a card is, how far apart cards stand in a column and between columns,
# and where the first one is put: a margin so the start card is not under the
# canvas edge.
const CARD_SIZE := Vector2(360, 250)
const COLUMN_GAP := 120.0
const ROW_GAP := 26.0
const ORIGIN := Vector2(40, 24)
# How far below the last drawn card the spaces nothing reaches start, and the
# room above them the heading takes.
const ORPHAN_GAP := 76.0
const HEADING_HEIGHT := 44.0
# The lines on the canvas: a choice, a flight of stairs a ChangeLocation's landing
# is (there is no row to draw from, so it comes from the card's edge), and either
# of them brightened while its card is picked.
const WIRE_COLOR := Color(0.35, 0.35, 0.37, 1)
const LANDING_COLOR := Color(0.3, 0.42, 0.6, 1)
const WIRE_HOT := Color(0.85, 0.45, 0.1, 1)

var api = Regions.new()
var map = RegionsMap.new()
# The file's working state, held by whichever window opened the file first and
# joined here: the document and the mark are the session's.
var session = null
# The session's tree, kept here so the readings below need no null check.
var doc = {}
# Why a file this window tried to hold on its own could not be read.
var read_errors = []
# What the document's own rules have to say about it, read once per reading.
var findings = {"errors": [], "warnings": [], "unreachable": []}
# What the last refusal was about, so the list the button opens can be shown again.
var problems = []
var problems_title := "Problems"
# What is drawn: the card nodes, the line nodes, and the cards by address so a
# line can reach the two it joins.
var _cards := []
var _lines := []
var _by_key := {}
# The card the author picked, by address key, and the points the author dragged
# cards to: both are the view's, kept while the window is open.
var _selected := ""
var _moved := {}

onready var cards_holder = get_node("Master/Canvas/Zoom/Cards")
onready var wires_holder = get_node("Master/Canvas/Zoom/Wires")
onready var heading_label = get_node("Master/Canvas/Zoom/Heading")
onready var status_label = get_node("StatusBar/CommitRow/StatusLabel")
onready var problems_button = get_node("StatusBar/CommitRow/ProblemsButton")
onready var modified_label = get_node("StatusBar/CommitRow/ModifiedLabel")
onready var close_button = get_node("StatusBar/CommitRow/CloseButton")
onready var problems_dialog = get_node("ProblemsDialog")
onready var problems_list = get_node("ProblemsDialog/List")


func _ready() -> void:
	close_button.connect("pressed", self, "_on_close")
	problems_button.connect("pressed", self, "_on_problems_pressed")
	problems_dialog.get_ok().text = "Close"
	fit_dialogs()
	fit_status_bar()
	_set_window_title(TITLE)
	_size_window()
	# The lines are two card edges joined, and a card moves under the pointer while
	# it is dragged; the points are read again every frame so a line is never a
	# frame behind its card.
	set_process(true)
	_load()


#FUNCTION: Fit the status bar to the theme
#Notes: The bar is a band as tall as its row plus the 3px it keeps above and below,
#	and the canvas stops 6px before the band. A window standing alone - a test's -
#	draws with the default theme and keeps the layout it had.
func fit_status_bar() -> void:
	var height = close_button.get_combined_minimum_size().y
	var bar = get_node("StatusBar")
	bar.margin_top = bar.margin_bottom - (height + STATUS_BAR_MARGIN * 2.0)
	get_node("Master").margin_bottom = bar.margin_top - STATUS_BAR_GAP


func fit_dialogs() -> void:
	DialogLayout.fit_all(self)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and is_inside_tree():
		call_deferred("_fit_theme")


func _fit_theme() -> void:
	fit_dialogs()
	fit_status_bar()
	_update_wires()


# ============================================================
# Closing
# ============================================================

func _on_close() -> void:
	var window = get_parent()
	if window == null:
		return
	if window.has_method("request_close"):
		window.request_close()
	else:
		window.queue_free()


# The map writes nothing and owns no windows, so there is never anything held in
# it to throw away: the panel closes whenever it is asked to.
func confirm_close() -> bool:
	return true


# ============================================================
# Reading
# ============================================================

#FUNCTION: Read the current module again
func refresh() -> void:
	_clear_problems()
	if not CurrentModule.has_module():
		_show_no_module()
		return
	var found = _session_for_file()
	if found == null:
		_show_unreadable(read_errors)
		return
	_join_session(found)
	_show_map()
	_set_status("Read %s - %s" % [CurrentModule.display(session.path), _overview_text()])


# What the window does on opening: join the session another window holds and draw
# the map as it stands, reading the file itself only when no window holds one.
func _load() -> void:
	_clear_problems()
	if not CurrentModule.has_module():
		_show_no_module()
		return
	var found = _session_for_file()
	if found == null:
		_show_unreadable(read_errors)
		return
	_join_session(found)
	_show_map()
	_set_status("Read %s - %s" % [CurrentModule.display(session.path), _overview_text()])


#FUNCTION: The file's work when no window holds it
#Returns: the session another window holds for this module, one read from the
#	file here, or null when no module is open or the file cannot be read
func _session_for_file() -> Reference:
	read_errors = []
	var held = ItemSession.find(_host(), CurrentModule.path)
	if held != null:
		return held
	if not CurrentModule.has_module():
		return null
	var opened = ItemSession.new()
	if not opened.open(CurrentModule.path):
		read_errors = opened.errors
		return null
	read_errors = []
	return opened


#FUNCTION: Hold a session and follow it
#Notes: The same rule the Regions list and the module tree follow, so one file has
#	one tree whichever door was opened first.
func _join_session(found: Reference) -> void:
	if session != found:
		session = found
		# Another file - or a reading of this one that replaced its session - is a
		# different set of places: the places picked and moved on this map mean
		# nothing there.
		_selected = ""
		_moved.clear()
		set_meta(ItemSession.SESSION_META, session)
		if not session.is_connected("changed", self, "_on_session_changed"):
			session.connect("changed", self, "_on_session_changed")
		if not session.is_connected("regions_changed", self, "_on_regions_changed"):
			session.connect("regions_changed", self, "_on_regions_changed")
		if not session.is_connected("modified_changed", self, "_on_modified_changed"):
			session.connect("modified_changed", self, "_on_modified_changed")
	ItemSession.hold(_host(), session)
	doc = session.doc
	modified_label.visible = session.modified


func _on_session_changed(id: String) -> void:
	if id != "" or session == null:
		return
	_show_map()


func _on_regions_changed(_id: String) -> void:
	if session == null:
		return
	_show_map()


func _on_modified_changed(mark: bool) -> void:
	modified_label.visible = mark


func _show_no_module() -> void:
	_forget()
	_show_map()
	_set_status("No module open - open one from File > Open module...")


func _show_unreadable(errors: Array) -> void:
	_forget()
	_show_map()
	_show_errors(errors, "Not loaded: ", "Problems - not loaded")


# Nothing is shown and nothing is held: a document drawn from a file that did not
# parse would read as a module with no spaces in it.
func _forget() -> void:
	doc = {}
	session = null
	findings = {"errors": [], "warnings": [], "unreachable": []}
	if has_meta(ItemSession.SESSION_META):
		remove_meta(ItemSession.SESSION_META)


# ============================================================
# The map
# ============================================================

#FUNCTION: Draw the map from the session
#Notes: What every reading and every edit ends with: the document is read again
#	through RegionsMap and the cards and lines are made afresh, which is what keeps
#	the canvas a view of the tree rather than a copy of it.
func _show_map() -> void:
	doc = session.doc if session != null else {}
	findings = api.report(doc)
	_clear_map()
	_by_key = {}
	var cards = map.cards(doc)
	var places = _layout(cards)
	for card in cards:
		_add_card(card, places)
	_build_lines(cards)
	_update_wires()


# Take the drawn cards and lines away. They are taken out of the tree as well as
# freed, so a redraw later in the same frame lays the new ones clean.
func _clear_map() -> void:
	for card in _cards:
		cards_holder.remove_child(card)
		card.queue_free()
	_cards = []
	for line in _lines:
		wires_holder.remove_child(line)
		line.queue_free()
	_lines = []
	_by_key = {}


#FUNCTION: Where each card goes
#Params: the cards RegionsMap read
#Returns: a dictionary of address key to position
#Notes: A walk from the start, cycle-safe because a card already given a place is
#	not walked into again: the start is the first column, what it leads to the
#	next, and what that is the same, each column a stack. A space reached twice is
#	drawn once and both wires point at it - which is what the old canvas's
#	one-connection-per-id could not do. Everything the walk does not arrive at is
#	given a row of its own under a heading; with no start flagged, that is every
#	space.
func _layout(cards: Array) -> Dictionary:
	var first_by_id = {}
	for card in cards:
		var id = str(card["id"])
		if id != "" and not first_by_id.has(id):
			first_by_id[id] = card
	var places = {}
	var columns = {}
	var queue = []
	var start = null
	for card in cards:
		if bool(card["start"]):
			start = card
			break
	if start != null:
		queue.append([start, 0])
	while not queue.empty():
		var item = queue.pop_front()
		var card = item[0]
		var depth = int(item[1])
		var key = _key(card["at"])
		if places.has(key):
			continue
		var row = int(columns.get(depth, 0))
		columns[depth] = row + 1
		places[key] = ORIGIN + Vector2(depth * (CARD_SIZE.x + COLUMN_GAP),
			row * (CARD_SIZE.y + ROW_GAP))
		for next_id in _nexts(card):
			if not first_by_id.has(next_id):
				continue
			var next_card = first_by_id[next_id]
			if not places.has(_key(next_card["at"])):
				queue.append([next_card, depth + 1])
	_lay_orphans(cards, places)
	return places


# Everything the walk did not arrive at, in one row under the drawn cards, with
# the heading that says what they are. A module with no start has no walk to draw
# and says so instead of pretending its spaces are unreachable alone.
func _lay_orphans(cards: Array, places: Dictionary) -> void:
	var orphans = []
	for card in cards:
		if not places.has(_key(card["at"])):
			orphans.append(card)
	if orphans.empty():
		heading_label.visible = false
		return
	var bottom = 0.0
	for key in places:
		bottom = max(bottom, float(places[key].y) + CARD_SIZE.y)
	var top = bottom + ORPHAN_GAP if not places.empty() else ORIGIN.y
	heading_label.visible = true
	heading_label.rect_position = Vector2(ORIGIN.x, top - HEADING_HEIGHT)
	heading_label.text = _orphan_heading(places, orphans.size())
	var x = ORIGIN.x
	for card in orphans:
		places[_key(card["at"])] = Vector2(x, top)
		x += CARD_SIZE.x + COLUMN_GAP / 2.0


func _orphan_heading(drawn: Dictionary, count: int) -> String:
	if drawn.empty():
		return "No start space is flagged - every space is drawn here"
	return "%s no walk from the start reaches" % _plural(count, "space")


# The ids a card leads to as far as the layout is concerned: its choices'
# destinations and where its ChangeLocation lands, each once, in the order the
# space offers them.
func _nexts(card: Dictionary) -> Array:
	var next = []
	for choice in card["choices"]:
		var goto = str(choice["goto"])
		if goto != "" and not next.has(goto):
			next.append(goto)
	var landing = str(card["landing"])
	if landing != "" and not next.has(landing):
		next.append(landing)
	return next


# One card on the canvas, at its place in the layout or where the author dragged
# it, and picked if it was the picked one.
func _add_card(card: Dictionary, places: Dictionary) -> void:
	var node = CARD.instance()
	node.rect_size = CARD_SIZE
	cards_holder.add_child(node)
	node.connect("opened", self, "_on_card_opened")
	node.connect("selected", self, "_on_card_selected")
	node.connect("dragged", self, "_on_card_dragged")
	node.connect("choice_dropped", self, "_on_choice_dropped")
	node.show_card(card)
	var key = _key(card["at"])
	node.rect_position = _moved.get(key, places.get(key, ORIGIN))
	node.set_selected(key == _selected)
	_cards.append(node)
	_by_key[key] = node


# The lines the cards are joined by: one per choice that names a space this
# document holds, and one per ChangeLocation that lands in one. A choice that
# names nothing draws no line - the row on the card says where it stops short -
# and neither does one naming a space that is not drawn.
func _build_lines(cards: Array) -> void:
	for wire in map.wires(doc):
		if wire["to"].empty():
			continue
		var from_key = _key(wire["from"])
		var to_key = _key(wire["to"])
		if _by_key.has(from_key) and _by_key.has(to_key):
			_add_line(from_key, to_key, int(wire["index"]), "choice")
	for card in cards:
		var landing = str(card["landing"])
		if landing == "":
			continue
		var found = api.find_space(doc, landing)
		if found.empty():
			continue
		var from_key = _key(card["at"])
		var to_key = _key(found["at"])
		if _by_key.has(from_key) and _by_key.has(to_key):
			_add_line(from_key, to_key, -1, "landing")


func _add_line(from_key: String, to_key: String, index: int, kind: String) -> void:
	var line = Line2D.new()
	line.width = 2
	line.antialiased = true
	line.set_meta("from", from_key)
	line.set_meta("to", to_key)
	line.set_meta("index", index)
	line.set_meta("kind", kind)
	wires_holder.add_child(line)
	_lines.append(line)
	_paint_line(line)


# A line is hot while the card at either end is the picked one, which is how the
# author follows one thread; a landing is drawn a different colour, since it is
# not a choice the player makes.
func _paint_line(line: Line2D) -> void:
	var hot = str(line.get_meta("from")) == _selected or str(line.get_meta("to")) == _selected
	var landing = str(line.get_meta("kind")) == "landing"
	line.default_color = WIRE_HOT if hot else (LANDING_COLOR if landing else WIRE_COLOR)
	line.width = 3 if hot or landing else 2


# The points of every line, read from the cards it joins: the choice's row on the
# offering card and the target's left edge. Read every frame so a dragged card's
# lines follow it, and hidden rather than drawn to nowhere when a card has gone.
func _update_wires() -> void:
	for line in _lines:
		var from_card = _by_key.get(str(line.get_meta("from")))
		var to_card = _by_key.get(str(line.get_meta("to")))
		if from_card == null or to_card == null:
			line.visible = false
			continue
		line.visible = true
		line.points = PoolVector2Array([
			_local(wires_holder, _line_start(from_card, line)),
			_local(wires_holder, _line_end(to_card))])


# A point on the canvas in a control's own coordinates. Godot 3.5 has no
# to_local on a canvas item; the item's transform does the same work. (Godot 4
# has CanvasItem.to_local, which would replace this.)
func _local(control: Control, point: Vector2) -> Vector2:
	return control.get_global_transform().affine_inverse().xform(point)


func _process(_delta: float) -> void:
	_update_wires()


func _line_start(card, line: Line2D) -> Vector2:
	var rect = card.get_global_rect()
	if str(line.get_meta("kind")) == "choice":
		var row = card.row_rect(int(line.get_meta("index")))
		if row.size != Vector2.ZERO:
			return Vector2(row.position.x + row.size.x, row.position.y + row.size.y / 2.0)
	return Vector2(rect.position.x + rect.size.x, rect.position.y + 48.0)


func _line_end(card) -> Vector2:
	var rect = card.get_global_rect()
	return Vector2(rect.position.x, rect.position.y + 44.0)


# ============================================================
# The cards' gestures
# ============================================================

func _on_card_opened(at: Dictionary) -> void:
	# One door to a space, whichever window asked for it: the place window is keyed
	# by PlaceEditor, so a space already open is raised rather than stacked.
	PlaceEditor.open_place(_host(), session, "space", at)


func _on_card_selected(at: Dictionary) -> void:
	var key = _key(at)
	if key == _selected:
		return
	_selected = key
	for card in _cards:
		card.set_selected(_key(card.at) == _selected)
	for line in _lines:
		_paint_line(line)
	_set_status("%s - double-click it, or press Enter, to edit it" % _label_at(at))


func _on_card_dragged(at: Dictionary) -> void:
	var card = _by_key.get(_key(at))
	if card != null:
		_moved[_key(at)] = card.rect_position


# A choice row was let go. Let go anywhere that is not another card - over its own
# card, or the room around them - it is a reorder, and the rows' order becomes the
# space's. Let go over another card, the choice is pointed at that card's space.
# Either is written through set_options, the rule a place window writes by.
func _on_choice_dropped(at: Dictionary, index: int, point: Vector2) -> void:
	var card = _by_key.get(_key(at))
	var space = _space_at(at)
	if card == null or space.empty():
		return
	var id = str(space.get("id", ""))
	if id == "":
		_show_map()
		_set_status(_label_at(at) + " - a space with no id cannot keep its choices")
		return
	var options = space.get("options", [])
	if typeof(options) != TYPE_ARRAY:
		options = []
	var target = _card_under(point, card)
	if target == null:
		_keep_order(card, id, options)
	else:
		_keep_goto(id, index, options, target)


# The card a point was let go on, if any: the topmost one drawn there, and never
# the card the row came from - a row let go on its own card stays a reorder.
func _card_under(point: Vector2, source) -> Control:
	for i in range(_cards.size() - 1, -1, -1):
		var card = _cards[i]
		if card == source:
			continue
		if card.get_global_rect().has_point(point):
			return card
	return null


# The rows as the author left them, written as the space's new order of options.
func _keep_order(card, id: String, options: Array) -> void:
	var rows = []
	for index in card.row_order():
		var i = int(index)
		if i >= 0 and i < options.size():
			rows.append(options[i])
	if JSON.print(rows) == JSON.print(options):
		_set_status("%s - the choices are in the order they were" % id)
		return
	_write_choices(id, rows, "%s - choices reordered" % id)


# One choice pointed at the space of the card it was let go on, the space's other
# choices as the document has them: a drop is not also a reorder, so however the
# rows were pulled about on the way is let go of here.
func _keep_goto(id: String, index: int, options: Array, target) -> void:
	var to_id = str(_space_at(target.at).get("id", ""))
	if to_id == "":
		_show_map()
		_set_status("%s - the space it was let go on has no id to point at" % id)
		return
	if index < 0 or index >= options.size() or typeof(options[index]) != TYPE_DICTIONARY:
		_show_map()
		return
	var label = str(options[index].get("label", ""))
	if str(options[index].get("goto", "")) == to_id:
		_show_map()
		_set_status("%s - \"%s\" already goes to %s" % [id, label, to_id])
		return
	var rows = _copied(options)
	rows[index]["goto"] = to_id
	_write_choices(id, rows, "%s - \"%s\" now goes to %s" % [id, label, to_id])


# A copy of a space's options deep enough to edit one without touching the tree.
# An option that is not an object is kept as it is, for the document to refuse in
# its own words rather than by a crash here.
func _copied(options: Array) -> Array:
	var rows = []
	for option in options:
		rows.append(option.duplicate(true) if typeof(option) == TYPE_DICTIONARY else option)
	return rows


# Write a space's choices through the document's own rule, then say so: the
# session is marked and every window on the file is told the space moved, which
# draws this map again from the tree. A refusal changes nothing in the tree, so
# that redraw is what puts the rows back, and the bar carries the document's words.
func _write_choices(id: String, rows: Array, said: String) -> void:
	var kept = api.set_options(doc, id, rows)
	if not bool(kept["ok"]):
		_show_map()
		_show_errors(kept["errors"], "Not kept: ", "Problems - not kept")
		return
	session.set_modified(true)
	session.emit_signal("regions_changed", id)
	_set_status(said)


# ============================================================
# Readings off the document
# ============================================================

# The space an address names, walked the way the cards were drawn.
func _space_at(at: Dictionary) -> Dictionary:
	var regions = api.regions_of(doc)
	var r = int(at.get("region", -1))
	if r < 0 or r >= regions.size() or typeof(regions[r]) != TYPE_DICTIONARY:
		return {}
	var locations = api.locations_of(doc, r)
	var l = int(at.get("location", -1))
	if l < 0 or l >= locations.size() or typeof(locations[l]) != TYPE_DICTIONARY:
		return {}
	var spaces = api.spaces_of(doc, r, l)
	var s = int(at.get("space", -1))
	if s < 0 or s >= spaces.size() or typeof(spaces[s]) != TYPE_DICTIONARY:
		return {}
	return spaces[s]


func _label_at(at: Dictionary) -> String:
	var id = str(_space_at(at).get("id", ""))
	return id if id != "" else "(no id)"


# What the document holds and what its own rules have to say, in one line.
func _overview_text() -> String:
	var parts = PoolStringArray()
	parts.append(_counts_text_for_document())
	var start = api.start_of(doc)
	parts.append("no start" if start.empty() else "starts at " + str(start["id"]))
	parts.append(_findings_text())
	return parts.join(", ")


func _counts_text_for_document() -> String:
	return "%s, %s, %s" % [
		_plural(api.regions_of(doc).size(), "region"),
		_plural(_location_count(), "location"),
		_plural(_space_count(), "space")]


func _findings_text() -> String:
	var parts = PoolStringArray()
	if not findings["errors"].empty():
		parts.append(_plural(findings["errors"].size(), "problem"))
	if not findings["warnings"].empty():
		parts.append(_plural(findings["warnings"].size(), "warning"))
	if not findings["unreachable"].empty():
		parts.append("%s nothing reaches" % _plural(findings["unreachable"].size(), "space"))
	if parts.empty():
		return "no problems"
	return parts.join(", ")


func _location_count() -> int:
	var count = 0
	for r in range(api.regions_of(doc).size()):
		count += api.locations_of(doc, r).size()
	return count


func _space_count() -> int:
	var count = 0
	for r in range(api.regions_of(doc).size()):
		for l in range(api.locations_of(doc, r).size()):
			count += api.spaces_of(doc, r, l).size()
	return count


# ============================================================
# The status bar
# ============================================================

func _show_errors(errors: Array, prefix := "Not saved: ", title := "Problems - not saved") -> void:
	var parts = []
	for line in errors:
		parts.append(str(line))
	var text = prefix
	if not parts.empty():
		text += parts[0]
	_write_status(text)
	status_label.hint_tooltip = PoolStringArray(parts).join("\n")
	_set_problems(parts, title)


func _set_problems(parts: Array, title: String, in_bar := true) -> void:
	parts = api.named_problems(parts, doc)
	problems = parts
	problems_title = title
	problems_button.visible = not parts.empty() and (parts.size() > 1 or not in_bar)
	problems_button.text = "%d problems" % parts.size()
	problems_button.hint_tooltip = PoolStringArray(parts).join("\n")
	if problems_dialog.visible:
		_fill_problems()


func _set_status(text: String) -> void:
	_write_status(text)
	_clear_problems()


func _on_problems_pressed() -> void:
	_fill_problems()
	problems_dialog.popup_centered()


func _fill_problems() -> void:
	problems_dialog.window_title = problems_title
	problems_list.text = PoolStringArray(problems).join("\n")


func _clear_problems() -> void:
	problems = []
	if is_instance_valid(problems_button):
		problems_button.visible = false
	if is_instance_valid(problems_dialog) and problems_dialog.visible:
		problems_dialog.hide()


func _write_status(text: String) -> void:
	status_label.text = text
	status_label.hint_tooltip = text


# ============================================================
# Small readings
# ============================================================

# The address a card (or a line's end) is known by: the levels of the document's
# arrays, which stay the same while nothing above the space moves.
func _key(at: Dictionary) -> String:
	return "%d/%d/%d" % [int(at.get("region", -1)), int(at.get("location", -1)),
		int(at.get("space", -1))]


func _plural(count: int, noun: String) -> String:
	return "%d %s" % [count, noun if count == 1 else noun + "s"]


# The panel a screen is put in draws the title; a window standing alone - a
# test's - has no title to set.
func _set_window_title(text: String) -> void:
	var window = get_parent()
	if window != null and window.has_method("set_window_title"):
		window.set_window_title(text)


# Open at the size the canvas asks for, no bigger than the app window has room
# for, with the floor low enough that the panel can be dragged down and the canvas
# pans rather than the panel refusing to shrink.
func _size_window() -> void:
	var window = get_parent()
	if not (window is Control):
		return
	window.rect_min_size = MIN_SIZE
	var host = window.get_parent()
	if not (host is Control):
		return
	var room = Vector2(host.rect_size.x, host.rect_size.y)
	var share = Vector2(window.anchor_right - window.anchor_left,
		window.anchor_bottom - window.anchor_top)
	var fits = room - Vector2(window.anchor_left, window.anchor_top) * room - FRAME_ALLOWANCE
	var wanted = OPEN_SIZE * UiScale.scale
	window.margin_right = max(0.0, min(wanted.x, fits.x) - share.x * room.x)
	window.margin_bottom = max(0.0, min(wanted.y, fits.y) - share.y * room.y)


func _host() -> Node:
	var window = get_parent()
	return window.get_parent() if window != null else null
