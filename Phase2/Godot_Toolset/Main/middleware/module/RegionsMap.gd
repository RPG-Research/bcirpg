#REGIONS MAP:
#	What a canvas draws of a module's regions: one card per space, and one wire
#	per choice a space offers. The document is the model - the canvas holds no
#	copy of it - so both readings are pure functions of what the session's tree
#	holds at the moment they are asked (ModuleSchemas.md §2; the same "the one
#	tree every window is a window on" rule the Regions list and the module tree
#	follow).
#	A card says what a box on the canvas shows: where the space sits, the id it is
#	addressed by, the names of the region and location holding it, its action and
#	prose, whether it is the start, whether any walk from the start arrives, the
#	choices it offers, the space its ChangeLocation lands in, and what it holds
#	counted. A wire says what a line is drawn from: the space that offers a
#	choice, the choice's index in that space's options, its label, the id it names
#	and where that id resolves to. There is one wire per choice rather than one
#	per destination, so two choices naming one space are two lines - which is the
#	thing the old canvas's dictionary of connections could not draw.
#	A ChangeLocation's landing is not a wire: there is no row to draw from, and the
#	canvas draws that line from the card's own edge. It is still part of the walk,
#	so a space only a landing reaches is a reached space - the same walk report()
#	runs, computed here again rather than read off report() because report() says
#	nothing about reachability for a file that has errors, and a canvas has to mark
#	its cards for a file the author is still repairing.
#	A choice that starts a conversation is no wire either: its entries are played
#	beside the offering space, in that space's own location, so there is no card to
#	point at. The card's row says "Talk: <resref>" and is marked when the document
#	holds no such conversation (the one-location rule keeps the entries in one
#	place; RegionsDocument._offered_from_errors).
#	This is its own file rather than two more methods on RegionsDocument, which is
#	at its public-method cap; it reads that class rather than the document shape,
#	so the rule for what a space holds and who a goto resolves to stays in one
#	place.

extends Reference

const Regions = preload("res://middleware/module/RegionsDocument.gd")
const Conversations = preload("res://middleware/module/Conversations.gd")
const Actions = preload("res://middleware/module/ModuleActions.gd")

# The document reader this class reads through: names, addresses, the start and
# how a goto resolves. One instance, because it holds nothing of its own.
var api = Regions.new()


#FUNCTION: The cards a canvas draws
#Params: the module document
#Returns: one dictionary per space, in document order: {at, id, region,
#	location, action, text, start, unreachable, choices, landing, people,
#	things}
#Notes: `at` is the address the rest of the toolset hands around - the region,
#	location and space indices. A choice is {index, label, goto, conversation,
#	entry, connected}, its index the row's place in the space's own options, so a
#	reorder can rebuild the array it came from. The choice leads one way or the
#	other: a `goto` naming a space, or a `conversation` naming a dialogue record
#	with the entry it opens on ("" on the first). `connected` says the id it names
#	is one this document holds - a space, or a conversation - which is what decides
#	whether the canvas can draw a line and whether a talk row reads as whole.
#	`unreachable` is true only when the module flags a start and no walk from it
#	arrives - a module with no start marks nothing, as report() says nothing. A
#	space the reader steps over - a malformed level - is not a card, rather than
#	being drawn as a space with nothing in it.
func cards(doc: Dictionary) -> Array:
	var start = api.start_of(doc)
	var reached = _reached(doc, start)
	var by_id = _by_id(doc)
	var cards = []
	for placed in _placed(doc):
		var space = placed["space"]
		var id = str(space.get("id", ""))
		var choices = []
		var options = space.get("options")
		if typeof(options) == TYPE_ARRAY:
			for o in range(options.size()):
				var option = options[o]
				if typeof(option) != TYPE_DICTIONARY:
					continue
				var goto = str(option.get("goto", ""))
				var conversation = str(option.get("conversation", ""))
				var connected
				if goto != "":
					connected = by_id.has(goto)
				else:
					connected = conversation != "" and Conversations.holds(doc, conversation)
				choices.append({"index": o, "label": str(option.get("label", "")),
					"goto": goto, "conversation": conversation,
					"entry": str(option.get("entry", "")), "connected": connected})
		cards.append({
			"at": placed["at"],
			"id": id,
			"region": str(placed["region"].get("name", "")),
			"location": str(placed["location"].get("name", "")),
			"action": _action_text(space),
			"text": str(space.get("text", "")),
			"start": not start.empty() and _same_at(start.get("at", {}), placed["at"]),
			"unreachable": not start.empty() and not reached.has(id),
			"choices": choices,
			"landing": _landing(space),
			"people": _count(space, "occupants"),
			"things": _count(space, "provisions"),
		})
	return cards


#FUNCTION: The wires a canvas draws
#Params: the module document
#Returns: one dictionary per choice, in document order: {from, index, label,
#	goto, to}
#Notes: `from` is the offering space's address and `to` the address the goto
#	resolves to, or {} when it names nothing this document holds - a blank goto
#	and a dangling one alike, since this reading is not the place to tell an
#	unfinished row from a broken one. A conversation choice is no wire: its
#	entries are played in the offering space's own location, and the card's row
#	says which talk it starts. A choice whose space is malformed is no wire, as it
#	is no choice on its card.
func wires(doc: Dictionary) -> Array:
	var by_id = _by_id(doc)
	var wires = []
	for placed in _placed(doc):
		var options = placed["space"].get("options")
		if typeof(options) != TYPE_ARRAY:
			continue
		for o in range(options.size()):
			var option = options[o]
			if typeof(option) != TYPE_DICTIONARY:
				continue
			var goto = str(option.get("goto", ""))
			if goto == "" and str(option.get("conversation", "")) != "":
				continue
			wires.append({
				"from": placed["at"],
				"index": o,
				"label": str(option.get("label", "")),
				"goto": goto,
				"to": by_id[goto]["at"] if by_id.has(goto) else {},
			})
	return wires


# ============================================================
# The document, read the one way
# ============================================================

# Every space in a document, and where it sits: the tolerant walk _by_id and the
# two readings share. A level that is not what it should be is stepped over, as
# RegionsDocument._placed steps over it.
func _placed(doc: Dictionary) -> Array:
	var placed = []
	var regions = api.regions_of(doc)
	for r in range(regions.size()):
		if typeof(regions[r]) != TYPE_DICTIONARY:
			continue
		var locations = api.locations_of(doc, r)
		for l in range(locations.size()):
			if typeof(locations[l]) != TYPE_DICTIONARY:
				continue
			var spaces = api.spaces_of(doc, r, l)
			for s in range(spaces.size()):
				if typeof(spaces[s]) != TYPE_DICTIONARY:
					continue
				placed.append({"space": spaces[s], "region": regions[r],
					"location": locations[l],
					"at": {"region": r, "location": l, "space": s}})
	return placed


# The first space each id names, with where it sits: what a goto resolves to,
# the rule find_space keeps - a file that slipped a duplicate past the validator
# reads as its first space. A space with no id is not a destination: an empty id
# is how a choice with nothing written in it reads, and it must not resolve to
# the first space that happens to have no id either.
func _by_id(doc: Dictionary) -> Dictionary:
	var by_id = {}
	for placed in _placed(doc):
		var id = str(placed["space"].get("id", ""))
		if id != "" and not by_id.has(id):
			by_id[id] = {"space": placed["space"], "at": placed["at"]}
	return by_id


# The ids a walk from the start reaches: a choice's goto and a ChangeLocation's
# landing, the two things a player can follow. Empty when the module flags no
# start. A cycle ends because an id already reached is not walked again.
func _reached(doc: Dictionary, start: Dictionary) -> Dictionary:
	var reached = {}
	if start.empty():
		return reached
	var by_id = _by_id(doc)
	var todo = [str(start.get("id", ""))]
	reached[todo[0]] = true
	while not todo.empty():
		var id = todo.pop_front()
		if not by_id.has(id):
			continue
		for next_id in _next(by_id[id]["space"]):
			if not reached.has(next_id):
				reached[next_id] = true
				todo.append(next_id)
	return reached


# Where a space leads: the space of every choice it offers, and where its
# ChangeLocation lands, if it is one (RegionsDocument._neighbours' rule).
func _next(space: Dictionary) -> Array:
	var next = []
	var options = space.get("options")
	if typeof(options) == TYPE_ARRAY:
		for option in options:
			if typeof(option) == TYPE_DICTIONARY and str(option.get("goto", "")) != "":
				next.append(str(option["goto"]))
	var landing = _landing(space)
	if landing != "":
		next.append(landing)
	return next


# What a card says a space does: the verb of its first action, and how many more
# the space states after it. A space that does several things as the player arrives
# is one card, and a card that named only the first would read as a space that does
# one thing.
func _action_text(space: Dictionary) -> String:
	var said = []
	for element in Actions.list_of(space):
		if typeof(element) == TYPE_DICTIONARY and str(element.get("action", "")) != "":
			said.append(str(element["action"]))
	if said.empty():
		return ""
	if said.size() == 1:
		return said[0]
	return "%s +%d" % [said[0], said.size() - 1]


# The space a ChangeLocation lands in, or "" when the space has no such action or
# none of them is written far enough to say. A space may state several actions and
# the first that lands is the one the wire is drawn to: a room that does several
# things as the player arrives has one wire out of it on the canvas.
func _landing(space: Dictionary) -> String:
	for element in Actions.list_of(space):
		if typeof(element) != TYPE_DICTIONARY or str(element.get("action", "")) != "ChangeLocation":
			continue
		var params = element.get("action_params")
		if typeof(params) == TYPE_ARRAY and params.size() > Regions.DESTINATION_SPACE:
			return str(params[Regions.DESTINATION_SPACE])
	return ""


# How many records a space holds under a key - the people standing in it, the
# things placed in it - counted as the document writes them.
func _count(space: Dictionary, key: String) -> int:
	var list = space.get(key)
	return list.size() if typeof(list) == TYPE_ARRAY else 0


# Whether two addresses name the same place. Godot 3.5 compares two dictionaries
# by identity, so the levels are compared one by one: a start read before a walk
# is not the same dictionary object as the address the walk hands back.
func _same_at(a: Dictionary, b: Dictionary) -> bool:
	return int(a.get("region", -1)) == int(b.get("region", -1)) \
		and int(a.get("location", -1)) == int(b.get("location", -1)) \
		and int(a.get("space", -1)) == int(b.get("space", -1))
