#SPACE CARD:
#	One space of a module's regions as the map draws it: what the space calls
#	itself and where it sits in the document, the action it runs, its prose, what
#	it holds counted, and the choices it offers, one row each.
#	The card is the box and nothing else: the fields are not typed here. A doubled
#	click on the card, or Enter while it has the focus, opens the space's own
#	window - the one the Regions list and the module tree open, under the same key
#	- so every door to a space raises one window. Any press picks the card, a
#	choice row's included; what the press then moves is the row when it landed on
#	one and the box otherwise. The choices' order is the one
#	thing a gesture on the card edits: a row dragged up or down changes the order,
#	and a row dragged onto another card names that card's space (canvas).
#	It draws what RegionsMap cards say and reads its rows back for the canvas; it
#	holds no document of its own, so a redraw is the canvas handing it new content
#	rather than the card reading the tree.
#	The port of the XML editor's space_object, rebound: no XML field pairs and no
#	connection lines held here - the fields are read-only and the lines belong to
#	the canvas.

extends Panel

const ZoomAndDrag = preload("res://screens/regions_canvas/zoom_and_drag.gd")
const AppScaleTooltip = preload("res://user_interface/app_scale_tooltip.gd")

# The space was opened: doubled-clicked, or Enter on the focused card.
signal opened(at)
# The card was picked, by a press anywhere on it - a choice row's press included -
# or by reaching it with Tab.
signal selected(at)
# The author dragged the card on the canvas; the canvas remembers where it is.
signal dragged(at)
# The drag ended, and the card is where it will stay: the canvas keeps the place
# as its own, so the map opens again with the cards where they were left.
signal moved(at)
# One of the card's choice rows was let go, at a point on the screen. Whether
# that was a reorder or a drop onto another card is the canvas's to tell.
signal choice_dropped(at, index, point)

# Where the space sits, as the rest of the toolset hands addresses around.
var at := {}

onready var id_label = get_node("Margin/Body/Head/IdLabel")
onready var start_badge = get_node("Margin/Body/Head/StartBadge")
onready var unreached_badge = get_node("Margin/Body/Head/UnreachedBadge")
onready var where_label = get_node("Margin/Body/Where")
onready var action_label = get_node("Margin/Body/Action")
onready var text_label = get_node("Margin/Body/Text")
onready var counts_label = get_node("Margin/Body/Counts")
onready var choice_list = get_node("Margin/Body/Scroll/ChoiceList")
onready var highlight = get_node("Highlight")

# Set between a press on the card and the button coming up, while the card is
# dragged. The motion is read through _input rather than from the card's own
# gui_input, since the pointer outruns a card being dragged under it.
var _dragging := false
# The space's prose, whole: the card shows the excerpt that fits, and this keeps
# the rest for the tooltip.
var _text := ""
# Set while the excerpt is being fitted: filling the label can size it again, and
# the resize must not start a second fitting inside the first.
var _fitting := false


func _ready() -> void:
	connect("focus_entered", self, "_on_focus_entered")
	choice_list.connect("row_dropped", self, "_on_row_dropped")
	choice_list.connect("row_pressed", self, "_on_row_pressed")
	# A card filled as it is laid out has not been given its width yet, so the
	# excerpt is fitted again when the label is sized.
	text_label.connect("resized", self, "_fit_text")


#FUNCTION: Fill the card from one RegionsMap card
#Params: the card dictionary (middleware/module/RegionsMap.gd)
#Notes: Each card is a fresh instance, so the rows are only ever added. A choice
#	with nothing written in it still reads as a row, saying where it stops short,
#	since a half-made choice is what the author is about to finish.
func show_card(card: Dictionary) -> void:
	at = card["at"].duplicate()
	var id = str(card["id"])
	id_label.text = id if id != "" else "(no id)"
	start_badge.visible = bool(card["start"])
	unreached_badge.visible = bool(card["unreachable"])
	where_label.text = "%s / %s" % [card["region"], card["location"]]
	var action = str(card["action"])
	action_label.text = action if action != "" else "(no action)"
	var prose = str(card["text"])
	_text = prose
	# The card's own hint is written before the prose is fitted: a prose the
	# card's lines hold answers with this hint where the prose stands, and a cut
	# one answers with the whole of itself instead (_fit_text).
	hint_tooltip = "%s - double-click it, or press Enter, to edit it" % id_label.text
	_fit_text()
	text_label.visible = prose != ""
	counts_label.text = _counts_text(int(card["people"]), int(card["things"]))
	counts_label.visible = counts_label.text != ""
	for choice in card["choices"]:
		var row = Label.new()
		row.text = _choice_text(choice)
		row.clip_text = true
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.set_meta("option", int(choice["index"]))
		row.hint_tooltip = "Drag to reorder, or onto another space to point there"
		choice_list.add_row(row)


#FUNCTION: Draw the card as picked or not
func set_selected(on: bool) -> void:
	highlight.visible = on


#FUNCTION: Where a choice row is on the screen
#Params: the choice's index in the space's options
#Returns: its rectangle as the canvas draws it, or an empty one when the card draws
#	no such row
#Notes: Where the canvas starts a line for that choice. The rectangle counts the
#	canvas's zoom, since Godot 3.5's get_global_rect() would report the row larger
#	or smaller than it draws.
func row_rect(option_index: int) -> Rect2:
	for row in choice_list.get_children():
		if int(row.get_meta("option", -1)) == option_index:
			return ZoomAndDrag.drawn_rect(row)
	return Rect2()


#FUNCTION: The option indexes of the rows, top to bottom
#Returns: the order the author left the rows in
#Notes: What the canvas reads after a reorder to rebuild the space's options.
func row_order() -> Array:
	return choice_list.row_order()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == BUTTON_LEFT and event.pressed:
		emit_signal("selected", at)
		if event.doubleclick:
			emit_signal("opened", at)
			return
		_dragging = true
	elif event is InputEventKey and event.pressed and not event.echo \
			and event.is_action_pressed("ui_accept"):
		emit_signal("opened", at)


# The press that starts a drag is the card's; the motion and the release are read
# here so the card keeps up with a pointer that has run off its edge.
func _input(event: InputEvent) -> void:
	if not _dragging:
		return
	if event is InputEventMouseMotion:
		# The pointer moves in screen pixels and the card is laid out in the canvas's
		# own units: under the canvas's zoom the two differ, so the motion is divided
		# by the scale. The card then moves as far as the pointer does, as drawn,
		# instead of by the zoom's share of it.
		rect_position += event.relative / get_global_transform().get_scale()
		emit_signal("dragged", at)
	elif event is InputEventMouseButton and event.button_index == BUTTON_LEFT \
			and not event.pressed:
		_dragging = false
		emit_signal("moved", at)


func _on_focus_entered() -> void:
	emit_signal("selected", at)


# A press on a choice row is the list's and never reaches the card - what it moves
# is the row - but it is still a press on this card, so the card picks itself.
func _on_row_pressed(_row) -> void:
	emit_signal("selected", at)


func _on_row_dropped(row, point: Vector2) -> void:
	emit_signal("choice_dropped", at, int(row.get_meta("option", -1)), point)


# The card is inside the canvas's zoom, and the engine would draw the card's
# tooltip at whatever the map is zoomed to; it is handed one drawn at the app's
# scale instead (user_interface/app_scale_tooltip.gd).
func _make_custom_tooltip(text: String) -> Control:
	return AppScaleTooltip.build(self, text)


#FUNCTION: Show as much of the space's prose as the card's lines hold
#Notes: Called as the card is filled and again whenever the label is sized: a
#	card filled as it is laid out has not been given its width yet, so the excerpt
#	worked out then is fitted again. The fitting reads the label's own wrapped line
#	count against the lines it draws, not a font measurement: the two disagree by
#	the theme's line spacing, which is enough to leave a last line undrawn.
func _fit_text() -> void:
	if _fitting:
		return
	_fitting = true
	var shown = _excerpt(_text)
	if text_label.text != shown:
		text_label.text = shown
	# The prose is the label's tooltip only as far as the excerpt stops short: the
	# text the card holds is then the useful thing to read over it. A prose that
	# fits answers with the card's own hint instead, so the spot says what the rest
	# of the card says rather than nothing.
	text_label.hint_tooltip = _text if shown != _text else hint_tooltip
	_fitting = false


#FUNCTION: The card's share of a space's prose
#Params: the text the document holds
#Returns: the text as it fits the card's few lines, its last word whole and an
#	ellipsis saying that it goes on; prose that fits comes back unchanged
#Notes: A Label told to clip stops at the edge of its box without an ellipsis -
#	in Godot 3.5 and in Godot 4 alike - so a long space's prose would read as a
#	sentence cut mid-word with nothing saying it goes on. The words are taken one
#	at a time, the label filled with them and asked how many lines it wraps to,
#	while that stays within the lines it draws.
func _excerpt(text: String) -> String:
	if text == "" or text_label.rect_size.x <= 1.0:
		return text
	var drawn = text_label.get_visible_line_count()
	if _lines_of(text) <= drawn:
		return text
	var shown = ""
	for word in text.split(" ", false):
		var candidate = word if shown == "" else shown + " " + word
		if _lines_of(candidate + "…") > drawn:
			break
		shown = candidate
	return shown + "…" if shown != "" else ""


# How many lines the label wraps a text to, as it stands.
func _lines_of(text: String) -> int:
	text_label.text = text
	return text_label.get_line_count()


# What a choice's row says: the label the player reads, an arrow, and where it
# goes - a space's id, or the conversation it starts - or where it stops short,
# in the words the row would need to finish.
func _choice_text(choice: Dictionary) -> String:
	var label = str(choice["label"])
	if label == "":
		label = "(no label)"
	var conversation = str(choice.get("conversation", ""))
	if conversation != "":
		if not bool(choice["connected"]):
			return "%s  ->  Talk: %s (no such conversation)" % [label, conversation]
		return "%s  ->  Talk: %s" % [label, conversation]
	var goto = str(choice["goto"])
	if goto == "":
		return "%s  ->  (nowhere yet)" % label
	if not bool(choice["connected"]):
		return "%s  ->  %s (no such space)" % [label, goto]
	return "%s  ->  %s" % [label, goto]


# What the space holds, said the way a reader asks it: "2 people, 1 thing". A
# space holding nothing says nothing rather than reading as a zero.
func _counts_text(people: int, things: int) -> String:
	var parts = PoolStringArray()
	if people > 0:
		parts.append("%d %s" % [people, "person" if people == 1 else "people"])
	if things > 0:
		parts.append("%d %s" % [things, "thing" if things == 1 else "things"])
	return parts.join(", ")
