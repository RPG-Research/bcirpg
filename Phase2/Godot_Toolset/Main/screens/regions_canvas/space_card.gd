#SPACE CARD:
#	One space of a module's regions as the map draws it: what the space calls
#	itself and where it sits in the document, the action it runs, its prose, what
#	it holds counted, and the choices it offers, one row each.
#	The card is the box and nothing else: the fields are not typed here. A doubled
#	click on the card, or Enter while it has the focus, opens the space's own
#	window - the one the Regions list and the module tree open, under the same key
#	- so every door to a space raises one window. The choices' order is the one
#	thing a gesture on the card edits: a row dragged up or down changes the order,
#	and a row dragged onto another card names that card's space (canvas).
#	It draws what RegionsMap cards say and reads its rows back for the canvas; it
#	holds no document of its own, so a redraw is the canvas handing it new content
#	rather than the card reading the tree.
#	The port of the XML editor's space_object, rebound: no XML field pairs and no
#	connection lines held here - the fields are read-only and the lines belong to
#	the canvas.

extends Panel

# The space was opened: doubled-clicked, or Enter on the focused card.
signal opened(at)
# The card was picked, by a press or by reaching it with Tab.
signal selected(at)
# The author dragged the card on the canvas; the canvas remembers where it is.
signal dragged(at)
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


func _ready() -> void:
	connect("focus_entered", self, "_on_focus_entered")
	choice_list.connect("row_dropped", self, "_on_row_dropped")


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
	text_label.text = str(card["text"])
	text_label.visible = str(card["text"]) != ""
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
	hint_tooltip = "%s - double-click it, or press Enter, to edit it" % id_label.text


#FUNCTION: Draw the card as picked or not
func set_selected(on: bool) -> void:
	highlight.visible = on


#FUNCTION: Where a choice row is on the screen
#Params: the choice's index in the space's options
#Returns: its rectangle, or an empty one when the card draws no such row
#Notes: Where the canvas starts a line for that choice.
func row_rect(option_index: int) -> Rect2:
	for row in choice_list.get_children():
		if int(row.get_meta("option", -1)) == option_index:
			return row.get_global_rect()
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
		rect_position += event.relative
		emit_signal("dragged", at)
	elif event is InputEventMouseButton and event.button_index == BUTTON_LEFT \
			and not event.pressed:
		_dragging = false


func _on_focus_entered() -> void:
	emit_signal("selected", at)


func _on_row_dropped(row, point: Vector2) -> void:
	emit_signal("choice_dropped", at, int(row.get_meta("option", -1)), point)


# What a choice's row says: the label the player reads, an arrow, and where it
# goes - or where it stops short, in the words the row would need to finish.
func _choice_text(choice: Dictionary) -> String:
	var label = str(choice["label"])
	if label == "":
		label = "(no label)"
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
