#REGIONS CANVAS:
#	The module's spaces drawn as a map: a card for every space, a line for every
#	choice that leads from one to another, and a line from a ChangeLocation's card
#	to the space it lands in. It is the graphical half of the regions editor the
#	XML editor had (View > Space Map; the XML editor itself is retired separately),
#	drawn
#	from the JSON document rather than from XML: the cards and the wires are
#	RegionsMap's reading of the one session tree every window on the file edits.
#	The layout is a walk from the space the module flags as its start: a space's
#	destinations stack in the column to its right, and a space already drawn is not
#	drawn again, so a cycle draws its lines and ends. Spaces no walk reaches - or
#	every space, when the module flags no start - are drawn in a row of their own
#	below the walk, each wearing the NOT REACHED badge its unreachable flag earns,
#	since a space the author has written but nothing leads to is exactly what the
#	map is for. A card the author drags stays where it was put; so does the canvas's
#	zoom and pan, and the whole view is remembered between runs - in the settings
#	file rather than in the module, since where a card sits is the author's view of
#	the document and not something the game reads. The next reading lays new cards
#	in the slots and leaves the dragged ones alone, and Auto-arrange forgets the
#	dragged places and lays the map out from the start again. By place forgets
#	them too, but groups the cards by where they live instead of by the walk: a
#	location's spaces are one block of closeness, the location blocks of a region
#	stand in a grid of their own, and regions stack below one another. By place,
#	then walk groups them the same way and fills each location's block in the
#	order the walk reaches its spaces.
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
const ZoomAndDrag = preload("res://screens/regions_canvas/zoom_and_drag.gd")

const TITLE := "Space Map"
# The map's view - where the cards were dragged to, and how far the canvas is
# zoomed and panned - kept in the settings file the app owns, one entry per
# module under [map]. The module itself holds none of it: the game never reads a
# card's place, and the arrangement of a module is view state.
const VIEW_SECTION := "map"
const PLACES_KEY := "places"
const SCALE_KEY := "scale"
const PAN_KEY := "pan"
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
# How far below the last drawn card the spaces nothing reaches start.
const ORPHAN_GAP := 76.0
# How an arrangement by place is spaced: the spaces of one location are packed
# as one block of closeness, the location blocks of a region stand in a grid of
# their own with more room between them, and a region's grid starts below the
# region above it. The gaps grow with the group, so each reads as a group within
# the one above it.
const BLOCK_GAP := 40.0
const LOCATION_GAP := 180.0
const REGION_GAP := 260.0
# How far a choice that names its own card reaches out of it, and in how many
# steps its circle is drawn: a line to the card it is offered on has nowhere to
# go, so it is drawn as a loop out of the row's height and back into the card,
# and the circle says the choice returns here (_loop_points).
const LOOP_REACH := 26.0
const LOOP_STEPS := 16
# The lines on the canvas: a choice, a flight of stairs a ChangeLocation's landing
# is (there is no row to draw from, so it comes from the card's edge), and either
# of them brightened while its card is picked.
const WIRE_COLOR := Color(0.35, 0.35, 0.37, 1)
const LANDING_COLOR := Color(0.3, 0.42, 0.6, 1)
const WIRE_HOT := Color(0.85, 0.45, 0.1, 1)
# The caret that says which way a line runs: a triangle at the line's middle,
# turned to its direction and drawn in the line's own colour. A Line2D has no
# arrowhead of its own, in Godot 3.5 or in 4, so it is a polygon child of the line -
# a child, so it is hidden and freed with the line and needs no list of its own.
# The points are the caret at zoom one; zoomed out it is scaled up against the
# canvas so it keeps that size on the screen rather than shrinking to a speck with
# everything else, and zoomed in it grows with the line (_update_wires).
var _caret_points = PoolVector2Array([Vector2(-8, -7), Vector2(9, 0), Vector2(-8, 7)])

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
# The places the settings remember for this module, read when the session is
# joined and kept in step with every save, so a redraw lays the cards where the
# author last left them rather than where the walk would.
var _saved := {}
# Set between a view change and the write that keeps it, so a wheel turned ten
# notches in one frame is written once.
var _save_pending := false
# How an Auto-arrange button lays the map out: by the walk from the start, which
# is the map's own opening arrangement, by the place the card lives in, or by the
# place first with each location's spaces in the order the walk reaches them.
# Dragged and remembered places come first in all three, so this decides only
# where a new card or a forgotten one goes.
enum Arrange { WALK, PLACE, PLACE_WALK }
var arrange = Arrange.WALK

onready var canvas_area = get_node("Master/Canvas")
onready var zoom = get_node("Master/Canvas/Zoom")
onready var cards_holder = get_node("Master/Canvas/Zoom/Cards")
onready var wires_holder = get_node("Master/Canvas/Zoom/Wires")
onready var arrange_button = get_node("Master/Header/ArrangeButton")
onready var places_button = get_node("Master/Header/PlacesButton")
onready var place_walk_button = get_node("Master/Header/PlaceWalkButton")
onready var status_label = get_node("StatusBar/CommitRow/StatusLabel")
onready var problems_button = get_node("StatusBar/CommitRow/ProblemsButton")
onready var modified_label = get_node("StatusBar/CommitRow/ModifiedLabel")
onready var close_button = get_node("StatusBar/CommitRow/CloseButton")
onready var problems_dialog = get_node("ProblemsDialog")
onready var problems_list = get_node("ProblemsDialog/List")


func _ready() -> void:
	close_button.connect("pressed", self, "_on_close")
	problems_button.connect("pressed", self, "_on_problems_pressed")
	arrange_button.connect("pressed", self, "_on_arrange_pressed")
	places_button.connect("pressed", self, "_on_arrange_by_place_pressed")
	place_walk_button.connect("pressed", self, "_on_arrange_by_walk_pressed")
	canvas_area.connect("view_changed", self, "_on_view_changed")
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
# the map as it stands, reading the file itself only when no window holds one. The
# view the settings keep for this module - its zoom and pan, and the places the
# cards were dragged to - is put back once, on opening; a re-read of the file
# leaves the canvas where the author has it.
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
	_restore_view()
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
		# nothing there, and the view kept for it is its own.
		_selected = ""
		_moved.clear()
		_saved = _saved_places(session.path)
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
	var places = _arranged(cards)
	for key in _saved:
		if places.has(key):
			places[key] = _saved[key]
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


#FUNCTION: The cards a walk from the start arrives at, in the order it arrives
#Params: the cards RegionsMap read
#Returns: one [card, depth] pair per card the walk arrives at, in the order it
#	arrives at them; empty when no space is flagged the start
#Notes: Cycle-safe because a card already walked into is not walked into again:
#	the start is depth zero, what it leads to the next, and what that is the same.
#	A space reached twice is walked into once, and both wires point at it - which
#	is what the old canvas's one-connection-per-id could not do. The depth is the
#	column the walk's layout puts the card in; the order is what a location's
#	stack is ordered by when the map is arranged by place and walk.
func _walk(cards: Array) -> Array:
	var first_by_id = {}
	for card in cards:
		var id = str(card["id"])
		if id != "" and not first_by_id.has(id):
			first_by_id[id] = card
	var walked = []
	var seen = {}
	var queue = []
	for card in cards:
		if bool(card["start"]):
			queue.append([card, 0])
			break
	while not queue.empty():
		var item = queue.pop_front()
		var card = item[0]
		var depth = int(item[1])
		if seen.has(_key(card["at"])):
			continue
		seen[_key(card["at"])] = true
		walked.append([card, depth])
		for next_id in _nexts(card):
			if not first_by_id.has(next_id):
				continue
			var next_card = first_by_id[next_id]
			if not seen.has(_key(next_card["at"])):
				queue.append([next_card, depth + 1])
	return walked


#FUNCTION: Where each card goes
#Params: the cards RegionsMap read
#Returns: a dictionary of address key to position
#Notes: The walk's own layout: the start is the first column, what it leads to the
#	next, and what that is the same, each column a stack. Everything the walk does
#	not arrive at is given a row of its own below the walk; with no start flagged,
#	that is every space.
func _layout(cards: Array) -> Dictionary:
	var places = {}
	var columns = {}
	for item in _walk(cards):
		var card = item[0]
		var depth = int(item[1])
		var row = int(columns.get(depth, 0))
		columns[depth] = row + 1
		places[_key(card["at"])] = ORIGIN + Vector2(depth * (CARD_SIZE.x + COLUMN_GAP),
			row * (CARD_SIZE.y + ROW_GAP))
	_lay_orphans(cards, places)
	return places


# Everything the walk did not arrive at, in one row under the drawn cards. A module
# with no start has no walk to draw, so every space is in that row. The cards say
# for themselves that nothing reaches them - the badge - and the status bar counts
# them, so the row needs no heading of its own.
func _lay_orphans(cards: Array, places: Dictionary) -> void:
	var orphans = []
	for card in cards:
		if not places.has(_key(card["at"])):
			orphans.append(card)
	if orphans.empty():
		return
	var bottom = 0.0
	for key in places:
		bottom = max(bottom, float(places[key].y) + CARD_SIZE.y)
	var top = bottom + ORPHAN_GAP if not places.empty() else ORIGIN.y
	var x = ORIGIN.x
	for card in orphans:
		places[_key(card["at"])] = Vector2(x, top)
		x += CARD_SIZE.x + COLUMN_GAP / 2.0


# Where every card goes under the arrangement the header's buttons choose.
func _arranged(cards: Array) -> Dictionary:
	if arrange == Arrange.PLACE:
		return _layout_by_place(cards)
	if arrange == Arrange.PLACE_WALK:
		return _layout_by_place(cards, true)
	return _layout(cards)


#FUNCTION: Where each card goes, grouped by the place it lives in
#Params: the cards RegionsMap read, in document order, and whether a location's
#	spaces are to be ordered by the walk rather than by the document
#Returns: a dictionary of address key to position
#Notes: A location is one block of closeness: its spaces are packed in a grid as
#	square as their count allows - the first at the top left, then across and
#	down - rather than in a column, so a place reads as a group. The locations of
#	a region are blocks in a grid of their own, as square as their count allows,
#	in the document's order, and the next region's grid of blocks starts below
#	the one above it. The spaces within a block are the document's order, or -
#	when the walk is asked for - the order the walk arrives at them, a space
#	nothing reaches last, since the walk says nothing about it. The locations
#	keep the document's order either way: the place groups the cards, and the
#	walk only orders what is inside one. Nothing is pooled in a row of its own: a
#	space nothing reaches is in its block like any other, and its NOT REACHED
#	badge is what says so. The address's own indices group the cards, so where a
#	card sits does not change when its region or location is renamed.
func _layout_by_place(cards: Array, by_walk := false) -> Dictionary:
	var regions = []
	var region_places = {}
	for card in cards:
		var at = card["at"]
		var region = int(at.get("region", 0))
		var place = "%d/%d" % [region, int(at.get("location", 0))]
		if not region_places.has(region):
			region_places[region] = []
			regions.append(region)
		if not region_places[region].has(place):
			region_places[region].append(place)
	var blocks = {}
	for card in _block_order(cards, by_walk):
		var at = card["at"]
		var place = "%d/%d" % [int(at.get("region", 0)), int(at.get("location", 0))]
		if not blocks.has(place):
			blocks[place] = []
		blocks[place].append(card)
	var places = {}
	var top = ORIGIN.y
	for region in regions:
		var keys = region_places[region]
		var across = _block_side(keys.size())
		var x = ORIGIN.x
		var y = top
		var row_height = 0.0
		for i in range(keys.size()):
			var block = blocks[keys[i]]
			var cols = _block_side(block.size())
			var col = 0
			var row = 0
			var width = 0.0
			var height = 0.0
			for card in block:
				var at = Vector2(x + col * (CARD_SIZE.x + BLOCK_GAP),
					y + row * (CARD_SIZE.y + BLOCK_GAP))
				places[_key(card["at"])] = at
				width = max(width, at.x - x + CARD_SIZE.x)
				height = max(height, at.y - y + CARD_SIZE.y)
				col += 1
				if col == cols:
					col = 0
					row += 1
			x += width + LOCATION_GAP
			row_height = max(row_height, height)
			if (i + 1) % across == 0 and i + 1 < keys.size():
				x = ORIGIN.x
				y += row_height + LOCATION_GAP
				row_height = 0.0
		top = y + row_height + REGION_GAP
	return places


# How many cards across a group of this many is as square as the count allows:
# the side of the smallest square grid that holds them, which is what a block
# and a grid of blocks are laid out by.
func _block_side(count: int) -> int:
	return int(ceil(sqrt(float(max(count, 1)))))


# The order a location's block is filled in: the document's own, or the walk's -
# the spaces it reaches in the order it reaches them, then the spaces nothing
# reaches in the document's order.
func _block_order(cards: Array, by_walk: bool) -> Array:
	if not by_walk:
		return cards
	var ordered = []
	var reached = {}
	for item in _walk(cards):
		var card = item[0]
		ordered.append(card)
		reached[_key(card["at"])] = true
	for card in cards:
		if not reached.has(_key(card["at"])):
			ordered.append(card)
	return ordered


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
	node.connect("moved", self, "_on_card_moved")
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
	var caret = Polygon2D.new()
	caret.name = "Caret"
	caret.polygon = _caret_points
	line.add_child(caret)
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
	var caret = line.get_node_or_null("Caret")
	if caret != null:
		caret.color = line.default_color


# The points of every line, read from the cards it joins: the offering card's edge
# on the side the target lies, at the choice's height, and the nearest corner or
# side middle of the target - or, for a choice that names its own card, a loop out
# of it and back. Read every frame so a dragged card's lines follow it, and hidden
# rather than drawn to nowhere when a card has gone. The caret is put at the middle
# of the line and turned to the way it runs, both in the line's own coordinates
# since it is the line's child.
func _update_wires() -> void:
	# Every point is put in the holder's own coordinates. Godot 3.5 has no
	# to_local on a canvas item; the item's inverse transform does the same work
	# (Godot 4 has CanvasItem.to_local, which would replace this). The inverse is
	# read once for all the lines: the holder does not move while the cards drag,
	# and a loop's sixteen steps would otherwise pay it sixteen times.
	var to_line = wires_holder.get_global_transform().affine_inverse()
	for line in _lines:
		var from_card = _by_key.get(str(line.get_meta("from")))
		var to_card = _by_key.get(str(line.get_meta("to")))
		if from_card == null or to_card == null:
			line.visible = false
			continue
		line.visible = true
		var points = _wire_points(from_card, to_card, line)
		for at in range(points.size()):
			points[at] = to_line.xform(points[at])
		line.points = points
		var caret = line.get_node_or_null("Caret")
		if caret != null:
			# Zoomed out, the caret keeps the size it is drawn at zoom one: the
			# canvas's own scale would otherwise shrink it with the cards and the
			# lines to a fifth of that at the smallest zoom, and it is the one mark
			# on the map that has to be read as a mark. Zoomed in past one it grows
			# with the line, as it did before.
			var read = max(1.0, 1.0 / zoom.rect_scale.x)
			caret.scale = Vector2(read, read)
			if points.size() > 2:
				# A loop's middle point is the far side of its circle, and the
				# caret is turned by the points either side of it.
				var middle = int(points.size() / 2)
				caret.position = points[middle]
				caret.rotation = (points[middle + 1] - points[middle - 1]).angle()
			else:
				caret.position = (points[0] + points[1]) / 2.0
				caret.rotation = (points[1] - points[0]).angle()


# The points a line is drawn through, on the canvas: two for a line between two
# cards, the arc for a choice that names the card it is offered on.
func _wire_points(from_card, to_card, line: Line2D) -> PoolVector2Array:
	if from_card == to_card:
		return _loop_points(from_card, line)
	var to_rect = ZoomAndDrag.drawn_rect(to_card)
	var start = _line_start(from_card, to_rect, line)
	return PoolVector2Array([start, _line_end(to_rect, start)])


# A choice that names its own card has nowhere to go, so it is drawn as a circle
# out of the card's right edge and back into it, beside the row it is offered on:
# a line of no length with a caret standing on the card's edge reads as nothing.
# The circle hangs below the row when the card has the room and above it when it
# has not, and is kept on the card; it is scaled with the card, since it is an
# edge between cards rather than a mark of its own.
func _loop_points(card, line: Line2D) -> PoolVector2Array:
	var rect = ZoomAndDrag.drawn_rect(card)
	var scale = card.get_global_transform().get_scale().y
	var reach = min(LOOP_REACH * scale, rect.size.y / 2.0)
	var y = _line_height(card, rect, line)
	var below = y + 2.0 * reach <= rect.end.y
	var middle = y + reach if below else y - reach
	var centre = Vector2(rect.end.x,
		clamp(middle, rect.position.y + reach, rect.end.y - reach))
	var points = PoolVector2Array()
	for step in range(LOOP_STEPS + 1):
		var angle = -PI / 2.0 + PI * step / LOOP_STEPS
		points.append(Vector2(centre.x + reach * cos(angle), centre.y + reach * sin(angle)))
	return points


func _process(_delta: float) -> void:
	_update_wires()


# Where a line leaves the card that offers it: the card's edge on the side the card
# it names lies - its right when the target's middle is right of the offering
# card's middle, its left otherwise, which turns the one line of a cycle around -
# at the height of the choice's row, so a line starts at the side of the box that
# faces where it goes rather than always its right. The height is kept on the card,
# so a row scrolled partly out of view still starts its line at the card's bottom
# rather than below it. A landing has no row of its own and leaves at a fixed
# height. The rectangles are the ones the cards are drawn in, so both edges follow
# the canvas's zoom.
func _line_start(card, to_rect: Rect2, line: Line2D) -> Vector2:
	var rect = ZoomAndDrag.drawn_rect(card)
	var right = to_rect.position.x + to_rect.size.x / 2.0 \
		>= rect.position.x + rect.size.x / 2.0
	return Vector2(rect.end.x if right else rect.position.x, _line_height(card, rect, line))


# The height on its card a line leaves at: the middle of the choice's row, or a
# fixed height for a landing, kept on the card so a row scrolled partly out of
# view still starts its line at the card's bottom rather than below it.
func _line_height(card, rect: Rect2, line: Line2D) -> float:
	var y = rect.position.y + 48.0 * card.get_global_transform().get_scale().y
	if str(line.get_meta("kind")) == "choice":
		var row = card.row_rect(int(line.get_meta("index")))
		if row.size != Vector2.ZERO:
			y = row.position.y + row.size.y / 2.0
	return clamp(y, rect.position.y, rect.end.y)


# The point on the target card a line reaches: the nearest of its four corners and
# four side middles to where the line starts, so a line into a card on the right
# lands on that card's left side - a corner when it comes from above or below the
# card's middle, else the middle of the side - rather than always at the upper-left
# corner. A tie goes to a side middle, since a line into the middle of an edge reads
# better than one into a corner.
func _line_end(rect: Rect2, from: Vector2) -> Vector2:
	var middle = rect.position + rect.size / 2.0
	var anchors = [
		Vector2(rect.position.x, middle.y), Vector2(rect.end.x, middle.y),
		Vector2(middle.x, rect.position.y), Vector2(middle.x, rect.end.y),
		rect.position, Vector2(rect.end.x, rect.position.y),
		rect.end, Vector2(rect.position.x, rect.end.y),
	]
	var best = anchors[0]
	for anchor in anchors:
		if anchor.distance_squared_to(from) < best.distance_squared_to(from):
			best = anchor
	return best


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


func _on_card_moved(at: Dictionary) -> void:
	_on_card_dragged(at)
	_save_view_soon()


func _on_view_changed() -> void:
	_save_view_soon()


# ============================================================
# The view the settings keep
# ============================================================

# The saved view for a module, as the settings hold it. A file the settings have
# nothing for, or something that is not a dictionary, reads as nothing kept.
func _saved_view(path: String) -> Dictionary:
	var stored = Settings.get_value(VIEW_SECTION, path, {})
	return stored if typeof(stored) == TYPE_DICTIONARY else {}


# The places the settings remember for a module, by address key. Only points the
# settings really hold are kept; a value written by hand as something else is left
# to the layout.
func _saved_places(path: String) -> Dictionary:
	var stored = _saved_view(path).get(PLACES_KEY, {})
	if typeof(stored) != TYPE_DICTIONARY:
		return {}
	var kept = {}
	for key in stored:
		if typeof(stored[key]) == TYPE_VECTOR2:
			kept[str(key)] = stored[key]
	return kept


# Put the view the settings keep for the module back: the scale and the pan, no
# further than the wheel's own limits. Where the cards go is the layout's - the
# saved places are merged as the map is drawn - so this is only the canvas.
func _restore_view() -> void:
	if session == null:
		return
	var stored = _saved_view(session.path)
	var scale = stored.get(SCALE_KEY, 1.0)
	if typeof(scale) == TYPE_REAL or typeof(scale) == TYPE_INT:
		var s = clamp(float(scale), ZoomAndDrag.MIN_ZOOM, ZoomAndDrag.MAX_ZOOM)
		zoom.rect_scale = Vector2(s, s)
	var pan = stored.get(PAN_KEY, Vector2.ZERO)
	if typeof(pan) == TYPE_VECTOR2:
		zoom.rect_position = pan


# The view is written when a gesture finishes - a card let go, the pan's button
# coming up, the wheel's last notch - so a drag never writes a frame.
func _save_view_soon() -> void:
	if _save_pending:
		return
	_save_pending = true
	call_deferred("_save_view")


# Keep the view as the settings' own: the place of every card the map draws, and
# the canvas's zoom and pan, under the module's path. Only the spaces the map
# draws are written, so a place kept for a space a rename or a delete took away is
# dropped rather than left to sit in the file.
func _save_view() -> void:
	_save_pending = false
	if session == null:
		return
	var places = {}
	for key in _by_key:
		var card = _by_key[key]
		if is_instance_valid(card):
			places[key] = card.rect_position
	Settings.set_value(VIEW_SECTION, session.path, {
		PLACES_KEY: places,
		SCALE_KEY: zoom.rect_scale.x,
		PAN_KEY: zoom.rect_position,
	})
	_saved = places


# Put the map back as it was read: the places the cards were dragged to are
# forgotten, the walk lays them out again, and the canvas goes back to the scale
# and the corner it opens at. The settings are rewritten with the new view, so the
# next window opened on the module stands as this one does.
func _on_arrange_pressed() -> void:
	arrange = Arrange.WALK
	_arrange()
	if session != null:
		_set_status("Arranged %s - the spaces are where the walk lays them"
			% CurrentModule.display(session.path))


# The same, with the cards grouped by the place they live in rather than by the
# walk: the arrangement is the same click on the same view, and the status bar says
# which one it made.
func _on_arrange_by_place_pressed() -> void:
	arrange = Arrange.PLACE
	_arrange()
	if session != null:
		_set_status("Arranged %s - the spaces are grouped by the place they live in"
			% CurrentModule.display(session.path))


# The place's grouping again, with each location's spaces in the order the walk
# reaches them: a location then reads as the stretch of the play-through that
# goes through it, and a space nothing reaches is at the end of its stack.
func _on_arrange_by_walk_pressed() -> void:
	arrange = Arrange.PLACE_WALK
	_arrange()
	if session != null:
		_set_status("Arranged %s - grouped by place, in the order the walk reaches them"
			% CurrentModule.display(session.path))


# What all three arrangements start from: the dragged places and the zoom and pan
# are forgotten, the map is drawn again with the arrangement chosen, and the view
# it made is written where the next window reads it.
func _arrange() -> void:
	_saved = {}
	_moved.clear()
	zoom.rect_scale = Vector2(1, 1)
	zoom.rect_position = Vector2.ZERO
	_show_map()
	_save_view()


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
		if ZoomAndDrag.drawn_rect(card).has_point(point):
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
# rows were pulled about on the way is let go of here. A row that started a
# conversation is pointed at a space instead, so the talk it named is dropped:
# a row leads one way or the other (RegionsDocument._destination_shape_errors).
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
	rows[index].erase("conversation")
	rows[index].erase("entry")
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
