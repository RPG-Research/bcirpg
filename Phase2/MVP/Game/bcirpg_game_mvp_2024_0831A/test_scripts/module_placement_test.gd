#MODULE PLACEMENT TEST:
#	Headless test that a converted module says what the original placed in it,
#	and that its records and its words say the same thing. The module document
#	carries the same tree the loader builds (ModuleDocument), and what a space
#	holds is written beside its text: `occupants` for the people standing in it,
#	`provisions` for the things, each naming a definition - an item in the items
#	section, a person in the creatures section (ModuleSchemas.md §3 and §4,
#	Documentation/ScriptsAndState.md).
#	What it checks, of the converted module:
#	  * the document reads and validates with the game's own reader
#	  * every person and every placement is a record of the shape the schema
#	    states, and a definition's id is in the alphabet the item schema gives
#	  * a person's conversation is one the space actually offers, so a record
#	    cannot name a dialogue no option reaches
#	  * a container holds what was put in it, nested inside it, rather than the
#	    space listing the contents beside the container, and states how much it
#	    holds - the most any one placement of it holds, or one where nothing is
#	    placed in it - which the source says only by putting things inside
#	  * and the game's own reader reaches every one of them from the space the
#	    play is standing in, taking what each holds off the placement that names
#	    it (ModuleText.holds_of), so what the original left inside a chest is
#	    what opening it shows
#	  * the things the original left in its holders are the things the document
#	    holds, by name where the module named them
#	  * every occupant names the creature definition it was placed from, and the
#	    one the module defines is the authored Sebastian, whose name and dialogue
#	    are the definition's rather than the placement's
#	  * the six creature blueprints the module ships are defined, placed or not
#	  * the document is self-contained: every reference it makes resolves inside
#	    it. A thing placed from a stock NWN blueprint - which is all fourteen of
#	    the creatures an area places, and sixteen of the things - is a reference
#	    into NWN's palette, so the module keeps its own copy of the blueprint,
#	    carrying what the source says about it and, where the source says nothing,
#	    the words the converter's own table gives it
#	  * the words agree with the records: a space records who is here - whether
#	    or not anyone is standing in it - and the game's own line built from
#	    those records names every person the module names, so the words a player
#	    reads are the ones the module used to carry, written once
#	  * and nobody standing in a space is left nameless: a stock appearance the
#	    author renamed is named by the placement, the one area that names nobody
#	    is named by the definition the converter's table wrote, and no room is
#	    reduced to saying that something is here
#	  * and the same for what is here: every thing the original placed is named
#	    in the line built for its space, by the name the module carries for it
#	  * the author's own descriptions survive the conversion - a description is
#	    the definition's, and a room offers a player the things whose definitions
#	    carry one - including the two the source wrote about scenery: a thing the
#	    author described is a thing a space holds, whether or not it holds
#	    anything itself, so the stone door and the fruit tree are in the document
#	    and their rooms offer to look at them; and the scrub's orange tree, whose
#	    one sentence the author wrote in its Conversation box rather than in a
#	    description, is read the same way and joins them (ScriptsAndState.md §5)
#	  * and so do the verbs the original itself offered, on the same rule: a thing
#	    with a box ticked on it is a thing the module has a reply for, so the door
#	    is opened and bashed, each tree is bashed, and the eight containers are
#	    opened and bashed - each carried as a use and wordless, since the toolset's
#	    boxes are not the author's prose - except the tracks, the module's one
#	    `Useable` box whose script has nothing to say but the author's words about
#	    the tracks themselves: those words are the definition's own, so a room
#	    offers looking at the tracks and no verb at all (the converter's
#	    READ_AS_WORDS)
#	  * and the numbers a bash works through, which the area states on the same
#	    placement as the box: the thing's hit points, and the hardness a blow is
#	    blunted by first, carried onto its definition as the source wrote them
#	    (the converter's breakable_from_the_source) - on the eleven things that
#	    offer a bash, and on the tracks as well, which state theirs and offer
#	    none, being a plot no bash is offered on (ScriptsAndState.md §5, #128)
#	  * and what the source's conversation scripts did, which a document holds as
#	    state rather than as scripts: the flag a talk sets, the option a later one
#	    guards - Sebastian's boat line, and the second meetings the Great Hall's
#	    two talks and Trinculo's are each offered as - and the people it takes out
#	    of the module: the dog in the scrub, Stephano on the line his offer of the
#	    walk back leads on to, and Caliban, whose own escape scripts the module
#	    ships and carries nowhere
#	  * and the author's key chain, which the source never wired: the lock the
#	    placement states read as a condition on the verb that opens the chest, the
#	    four replies the journal's own script guards, the one guard whose script
#	    does not compile left unguarded and reported, the scene no resource names
#	    placed by its own words and the key those words hand the play, and the two
#	    lines the source's notice scripts have somebody say on arrival
#	The records are read at play: this is pieces 1 and 2 of
#	Documentation/ScriptsAndState.md, and the first half of piece 5 - the module
#	records what the original placed, and the words about it are built when a
#	space is shown - while nothing moves or takes a thing yet (piece 5 itself).
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    -s res://test_scripts/module_placement_test.gd
#	Exits non-zero on failure.

extends MainLoop

const ModuleDocument = preload("res://gamePlay/ModuleDocument.gd")
const ModuleLocations = preload("res://gamePlay/ModuleLocations.gd")
const ModuleText = preload("res://gamePlay/ModuleText.gd")

const MODULE = "Module_Demo_004_Tempestia"

# The words the author wrote, which are the definition's and what a room offers:
# where the converter's reading of a placement shows up in the game. The last two
# are the ones written on scenery, which the document holds as a thing a space
# offers all the same.
const SACK_WORDS = "The little sack is made of fine-spun cotton, tightly stitched. You think you may have seen Sebastian carrying this as he left the boat."
const BAG_WORDS = "Wonder what this is doing here?"
const DOOR_WORDS = "Bound in iron strips"
const TREE_WORDS = "Birds play in the branches above you"
# The one line the author wrote in the scrub's orange tree's `Conversation` box,
# which is the tree's description now and no conversation at all (§5).
const TREE_LINE = "There is fruit growing on the tree... Are those oranges?"

# The alphabet the item schema gives a definition's id: it is a machine key, and
# module text refers to items by it (**/id** flags).
const ID_ALPHABET = "abcdefghijklmnopqrstuvwxyz0123456789_"

# The dog, and the lines the source's own guards choose between: what a
#	conversation's scripts leave in the document is piece 3 and piece 4 of
#	Documentation/ScriptsAndState.md. Its scripts cover the whole of the
#	mechanism, and two more of the module's conversations are read for a
#	departure alone - Stephano's, whose reply script takes him off on a line
#	rather than at the conversation's end, and Caliban's, which names no script
#	at all and whose pair of escape scripts the module carries nowhere, so the
#	converter reads them by the conversation they were written for.
const DOG = "p1_F7_injured_animal"
const WHINES = "*whines*"
const BARK = "*Bark*"
const CALIBAN = "CALIBAN"
const STEPHANO = "Stephano"

# The flags a condition asks after and the document sets nowhere, with the
#	reason. It is empty now: Sebastian's boat line was the one, the flag being set
#	on a *reply* by p1d0seb_teleport, and a reply's own script is read for what a
#	player watched and for a person it takes away and for nothing else. The
#	source's send-him-to-the-boat script `p1d0seb_telenpc` sets the same flag on
#	an entry, and reading that one is what put the flag within reach - so the boat
#	line is a state a play-through can now be in, and nothing here is out of
#	reach. The list stays for the next one that is.
const UNREADABLE = []

var failures = 0


func _initialize() -> void:
	_run()


func _iteration(_delta: float) -> bool:
	return true


func _run() -> void:
	print("--- module placement test ---")

	var path = ModuleLocations.SHIPPED_DIR + "/" + MODULE + ".json"
	_check(File.new().file_exists(path),
		"the converted module is where the game keeps its own modules")

	var read = ModuleDocument.load_path(path)
	_check(read.ok, "%s reads, and validates" % MODULE)
	if not read.ok:
		for problem in read.errors:
			print("        " + str(problem))
		_finish()
		return

	var doc = read.doc
	var holdings = _holdings(doc)
	var people = _people(holdings)
	var placements = _placements(holdings)
	var definitions = _definitions(doc)
	var creatures = _creatures(doc)

	print("        %d space(s) record what is here: %d person(s), %d placement(s)" %
		[holdings.size(), people.size(), placements.size()])
	print("        definitions: %d item(s), %d creature(s)" % [definitions.size(), creatures.size()])

	_check(people.size() > 0, "the module says who is standing in its spaces")
	_check(placements.size() > 0, "and what they hold")

	# -- the records are the shape the schema states
	var bad_people = 0
	for whose in people:
		var person = whose["person"]
		if not _is_tag(str(person.get("id", ""))):
			bad_people += 1
		elif person.has("name") and str(person["name"]).strip_edges() == "":
			bad_people += 1
	_check(bad_people == 0, "every person is recorded with the tag they were placed under (%d)" % people.size())

	var bad_placements = 0
	var bad_quantities = 0
	for whose in placements:
		var placement = whose["placement"]
		if not _is_safe_id(str(placement.get("id", ""))):
			bad_placements += 1
		if placement.has("quantity") and typeof(placement["quantity"]) != TYPE_REAL and \
				typeof(placement["quantity"]) != TYPE_INT:
			bad_quantities += 1
	_check(bad_placements == 0,
		"every placement names a definition (%d, nesting included)" % placements.size())
	_check(bad_quantities == 0, "and states a whole number of anything it states a count of")

	var bad_definitions = 0
	var ids = {}
	var catalogue_holds_places = 0
	for definition in definitions:
		var id = str(definition.get("id", ""))
		if not _is_safe_id(id) or ids.has(id):
			bad_definitions += 1
		ids[id] = true
		# A definition is what a thing is, not a place one was put: the contents
		# and counts belong to the placement (ModuleSchemas.md §4).
		if definition.has("contents") or definition.has("quantity"):
			catalogue_holds_places += 1
	_check(bad_definitions == 0,
		"every definition an id in the item schema's alphabet, unique in the document (%d)" % definitions.size())
	_check(catalogue_holds_places == 0,
		"and the catalogue holds definitions rather than places")

	# -- a record cannot name a dialogue no option reaches
	#
	# A tag names one person across the module (ModuleSchemas.md §4, decided
	# 2026-12-31): the person is placed once, where they start, and a later room
	# is reached by a MovePerson the module authors rather than by a second
	# placement. So the talk a person carries is offered either by the room they
	# stand in or by a room the module sends them to; anywhere else it is a
	# dialogue no player can start.
	var talk_offered = {}  # space id -> {conversation: true}
	for whose in holdings:
		var talks = {}
		for option in whose["space"].get("options", []):
			if typeof(option) == TYPE_DICTIONARY and str(option.get("conversation", "")) != "":
				talks[str(option["conversation"])] = true
		talk_offered[str(whose["space"].get("id", ""))] = talks
	var sent_where = _people_sent(doc)
	var unreachable = 0
	for whose in people:
		var person = whose["person"]
		if not person.has("conversation"):
			continue
		var carries = str(person["conversation"])
		var rooms = [str(whose["space"].get("id", ""))]
		for to in sent_where:
			if sent_where[to].has(str(person.get("id", ""))) and not rooms.has(to):
				rooms.append(to)
		var names_it = false
		for room in rooms:
			if talk_offered.get(room, {}).has(carries):
				names_it = true
		if not names_it:
			unreachable += 1
			print("        %s: %s carries %s, which neither the room nor a room it is sent to offers"
				% [whose["space"].get("id"), person.get("id"), carries])
	_check(unreachable == 0,
		"every conversation a person carries is one their room offers, or one they are sent to")

	# -- who is here is the game's to say, from the records
	#
	# The module writes no sentence about the people in a space: the game builds
	# those lines from the records when it shows one, so the fact is written
	# once and a name stays true after someone has moved (ScriptsAndState.md,
	# piece 2). So a space that records what is here records who is here
	# whether or not anyone is standing in it - which is a fact about the record
	# and not about the words, a space holding nobody saying nothing about
	# anybody - and none of them writes the sentence itself.
	var stated = 0
	var quiet = 0
	var wrote_it = 0
	for whose in holdings:
		var space = whose["space"]
		if not space.has("occupants"):
			quiet += 1
			print("        %s: records what is here and says nothing about who is"
				% space.get("id"))
			continue
		stated += 1
		if _says_who_is_here(space["text"]):
			wrote_it += 1
			print("        %s: writes the sentence the game builds" % space.get("id"))
	_check(stated > 0 and quiet == 0,
		"every space that records what is here records who is here (%d)" % holdings.size())
	_check(wrote_it == 0, "and none of them writes the sentence itself")

	# The lines the game builds from those records are the lines the module used
	# to carry: every person the module names is named in the line built for
	# their space, and nobody is left nameless - the author typed a name over
	# every stock appearance but one, and the definitions the converter's table
	# named cover that one, so no space is reduced to saying that something is
	# here (which a hand-written module's space still would, and which
	# module_text_test exercises on its own fixtures). The prose around them is
	# untouched - followed from the document through the Locale the reader
	# builds, which is the way the game reads it.
	var creature_map = {}
	for definition in creatures:
		creature_map[str(definition.get("id", ""))] = definition
	var item_map = {}
	for definition in definitions:
		item_map[str(definition.get("id", ""))] = definition
	var regions = ModuleDocument.build_regions(doc)
	var unnamed_in_words = 0
	var named_in_words = 0
	var unseen_in_words = 0
	var unread_records = 0
	var prose_changed = 0
	var unnamed_people = 0
	for whose in holdings:
		var space_doc = whose["space"]
		if not space_doc.has("occupants"):
			continue
		var space = _space_locale(regions, str(space_doc.get("id", "")))
		if space == null or space.occupants == null:
			unread_records += 1
			print("        %s: the reader carries no occupants" % space_doc.get("id"))
			continue
		var built = ModuleText.space_text(space.locale_description, space.occupants,
			space.provisions, creature_map, item_map)
		var named = []
		var unseen = []
		for person in space.occupants:
			if typeof(person) != TYPE_DICTIONARY:
				continue
			var shown = _shown_name(person, creatures)
			if shown == "":
				unnamed_people += 1
				print("        %s: %s is here with no name at all"
					% [space_doc.get("id"), person.get("id")])
			elif bool(person.get("hidden", false)):
				# A person the source made invisible: the room does not name
				# them, so the line the composer builds must not either
				# (ModuleText.here_lines, and `occupants[].hidden` in
				# ModuleSchemas.md §4).
				unseen.append(shown)
			else:
				named.append(shown)
		for name in named:
			# Compared without case: a name of a kind that opens the line the
			# composer writes ("A seagull is here, and has nothing to say.") is
			# capitalized by the composer, and the name itself is lower case.
			if built.to_lower().find(name.to_lower()) < 0:
				named_in_words += 1
				print("        %s: the words built for it do not name %s"
					% [space_doc.get("id"), name])
		for name in unseen:
			if built.to_lower().find(name.to_lower()) >= 0:
				unseen_in_words += 1
				print("        %s: the words built for it name %s, who is not to be seen"
					% [space_doc.get("id"), name])
		if built.find("Something is here.") >= 0:
			unnamed_in_words += 1
			print("        %s: the words say only that something is here"
				% space_doc.get("id"))
		if _last_line(built) != _last_line(str(space_doc["text"])):
			prose_changed += 1
			print("        %s: the line the space ends with was changed"
				% space_doc.get("id"))
	_check(unread_records == 0, "the reader carries the people each space records")
	_check(named_in_words == 0, "every person the module names is named in the words built for their space")
	_check(unnamed_people == 0 and unnamed_in_words == 0,
		"and nobody is left nameless: the placement's name or the definition's, so no space is reduced to saying that something is here")
	_check(unseen_in_words == 0,
		"and a person the room is not to name is named by neither line the composer builds")
	_check(prose_changed == 0, "and the prose the module wrote is left as it is")

	# -- and what is here is the game's to say, from the same records
	#
	# A space's things are read the way its people are: the module places them,
	# and the game lists them when the space is shown, by the module's name for a
	# thing and by the id of the definition it was placed from where the module
	# has no name for it (ScriptsAndState.md, piece 5, and §4 q4). The converter
	# names what the source could not, out of its own table
	# (Phase2/Tools/nwn_to_module.py NAMES), so in this module every thing placed
	# in a room has a name to be shown by; the id is what is left for a thing
	# nobody could name, which module_text_test exercises on its own fixtures.
	var holding = 0
	var listed_in_words = 0
	var unread_placements = 0
	var by_name_things = 0
	var by_id_things = 0
	for whose in holdings:
		var space_doc = whose["space"]
		var placed = space_doc.get("provisions", [])
		if typeof(placed) != TYPE_ARRAY or placed.empty():
			continue
		holding += 1
		var space = _space_locale(regions, str(space_doc.get("id", "")))
		if space == null or typeof(space.provisions) != TYPE_ARRAY or space.provisions.empty():
			unread_placements += 1
			print("        %s: the reader carries no provisions" % space_doc.get("id"))
			continue
		var built = ModuleText.space_text(space.locale_description, space.occupants,
			space.provisions, creature_map, item_map)
		for thing in space.provisions:
			if typeof(thing) != TYPE_DICTIONARY:
				continue
			var shown = _shown_thing(thing, definitions)
			if shown == "":
				continue
			# Counted by whether the definition carries a name of its own, not by
			# whether the words for it differ from the id: the converter's table
			# names one of these things with the word the source's own resref
			# already said - the tracks - so a name and an id can be the same word
			# and the thing is shown by a name all the same.
			if _named_in_the_module(thing, definitions):
				by_name_things += 1
			else:
				by_id_things += 1
			if built.find(shown) < 0:
				listed_in_words += 1
				print("        %s: the words built for it do not show %s"
					% [space_doc.get("id"), shown])
	_check(holding > 0 and unread_placements == 0,
		"the reader carries what each space holds (%d space(s), %d thing(s))"
			% [holding, by_name_things + by_id_things])
	_check(listed_in_words == 0, "and every thing it holds is listed in the words built for it")
	_check(by_name_things > 0 and by_id_things == 0,
		"and every one of them is shown by a name the module carries (%d), so none by its id: the table names what the source could not"
			% by_name_things)

	# -- what the original left, by name where the module named it
	var by_name = {}
	for definition in definitions:
		if definition.has("name"):
			by_name[str(definition["name"]["default"])] = str(definition["id"])
	_check(by_name.has("Sebastian's Key") and by_name.has("Sebastian's Rage"),
		"the items the module renamed are defined under the names it gave them")
	_check(by_name.has("Odd Journal") and by_name.has("Sebastian's Items"),
		"and so is the journal the castle chest holds, and the sack that holds the key")

	var key = str(by_name.get("Sebastian's Key", ""))
	var hold = _holder_of(holdings, key)
	_check(key != "" and hold != "" and hold.find("a camp in the woods") >= 0,
		"the key is placed where the original put it: inside the sack in a camp in the woods")

	var jail = _provisions_named(holdings, "jailchest")
	_check(jail.size() == 1 and jail[0].get("contents", []).size() == 7,
		"the chest by the jail holds the seven things the original left in it")

	var sack = _provisions_named(holdings, "p1d10seb_loot")
	_check(sack.size() == 1 and sack[0].get("contents", []).size() == 4,
		"and the sack in a camp in the woods holds the four the original left in that")

	# A definition is written for a thing the module's own blueprints define, and
	# for a container it places - a container is a holder, and a holder has to be
	# a definition. It is written for a stock blueprint too, because the document
	# is self-contained: a reference out of the file would be a reference into
	# somebody else's catalogue (ModuleSchemas.md §3).
	var containers = 0
	var undefined_ids = {}
	for whose in placements:
		var id = str(whose["placement"].get("id", ""))
		var definition = _definition(definitions, id)
		if definition == null:
			undefined_ids[id] = true
		elif definition.has("aspects") and definition["aspects"].has("container"):
			containers += 1
	_check(containers == 8, "the eight containers the original placed are defined as containers")
	_check(undefined_ids.empty(),
		"and every placement names a definition this module holds (%d dangle)" % undefined_ids.size())

	# How much a container holds is nowhere in the source: NWN says only that a
	# placeable is one. The items schema asks the document for a count
	# (ItemSchemas.md, container.slots), the toolset fills it in when it reads and
	# writes a document, and the converter writes it as it writes the rest of the
	# file - the most things any one placement of the container holds, or 1 where
	# nothing is placed in it - so a run does not drop what the toolset wrote.
	# Read here off the placements rather than taken from the converter's word for
	# it: what a thing holds is the contents nested inside it.
	var holds = {}
	for whose in placements:
		var placement = whose["placement"]
		var inside = placement.get("contents", [])
		var held = inside.size() if typeof(inside) == TYPE_ARRAY else 0
		var held_id = str(placement.get("id", ""))
		if held_id != "" and int(holds.get(held_id, 0)) < held:
			holds[held_id] = held
	var counted = 0
	var uncounted = []
	var miscounted = []
	for definition in definitions:
		var aspects = definition.get("aspects", {})
		if typeof(aspects) != TYPE_DICTIONARY or not aspects.has("container"):
			continue
		var container = aspects["container"]
		var id = str(definition.get("id", ""))
		if typeof(container) != TYPE_DICTIONARY or not container.has("slots"):
			uncounted.append(id)
			continue
		counted += 1
		if int(container["slots"]) != max(1, int(holds.get(id, 0))):
			miscounted.append("%s: %d, not %d" % [id, int(container["slots"]),
				max(1, int(holds.get(id, 0)))])
	_check(counted == containers and uncounted.empty(),
		"every container states how much it holds, the source saying so only by putting things in it (%d, none without a count)" % counted)
	_check(miscounted.empty(),
		"and the count is the most things any one placement of it holds, or one where nothing is placed in it (%s)" % ", ".join(miscounted))

	# What a container holds is read at play as well as written down: the option
	# that opens one names the definition it was placed from, and the game takes
	# the contents off the placement the space states, wherever the record lies -
	# a container inside a container being found the way the one holding it was
	# (ModuleText.holds_of, Game.show_contents). Read here through the game's own
	# reader, so the nesting a run writes is what a player can reach.
	var reached = 0
	var unread = []
	for whose in _holdings(doc):
		var here = whose["space"].get("provisions", [])
		for container in _held_containers(here, definitions):
			reached += 1
			var found = ModuleText.holds_of(here, str(container.get("id", "")))
			if JSON.print(found) == JSON.print(container.get("contents", [])):
				continue
			unread.append("%s (%s)" % [str(container.get("id", "")), whose["place"]])
	_check(reached == containers,
		"and the game's own reader reaches every container a space states, none of them held by a person (%d of %d)" % [reached, containers])
	_check(unread.empty(),
		"taking what each holds off that placement, in the order it states it (%s)" % ", ".join(unread))

	# The stock blueprints are defined here rather than left dangling: NWN's
	# palette is not part of this module, so the module holds its own copy,
	# carrying whatever the source says about it and, where it says nothing, the
	# name the converter's table gives it (nwn_to_module.py NAMES). That covers
	# every one of them - the reader of a stock blueprint has no source to ask -
	# so no definition reaches a space as an id.
	var named = _definition(definitions, "it_mring035")
	_check(named != null and str(named.get("name", {}).get("default", "")) == "Wax Seal" and \
			str(named.get("description", {}).get("default", "")) == "A strange object",
		"a stock blueprint the source did name is defined with the name it gave it")
	var bare = _definition(definitions, "nw_it_gem012")
	_check(bare != null and \
			str(bare.get("name", {}).get("default", "")) == "a gem" and not bare.has("description"),
		"and one the source named nowhere is defined with the name the converter's table gives it, and nothing else")
	# A definition may stand unplaced: the module ships one item blueprint that no
	# placement names - the key a line of the author's own words hands the play
	# (figure2, e01) and the chest's lock asks after - and the blueprints nothing
	# reaches at all are left out of the catalogue (decided 2026-12-30, 066b2cb).
	var unplaced_items = 0
	for id in ["castlekey"]:
		if _definition(definitions, id) != null:
			unplaced_items += 1
	_check(unplaced_items == 1,
		"the one item blueprint the module ships and nothing places is defined all the same, the key the words give rather than a script")

	# A person the module never named is still here, and what they carry is
	# written on them rather than on the space.
	var carrying = 0
	for whose in people:
		var person = whose["person"]
		if not person.has("name") and not person.has("conversation") and person.has("provisions"):
			carrying += 1
	_check(carrying == 1, "someone the module never named is here, carrying what the original left on them")

	# -- the creatures section: what the module defines about a person
	#
	# The items section can hold a definition nothing places, and the creatures
	# section is the same section one noun over (ModuleSchemas.md §3). Its test is
	# the same test: a person is placed from a definition, the definition is
	# written when the module itself defines it, and an occupant carries only the
	# words its own placement supplies.
	var bad_creatures = 0
	var creature_ids = {}
	for creature in creatures:
		var cid = str(creature.get("id", ""))
		if not _is_safe_id(cid) or creature_ids.has(cid):
			bad_creatures += 1
		creature_ids[cid] = true
	_check(bad_creatures == 0,
		"every creature definition an id in the same alphabet, unique in the section (%d)"
		% creatures.size())
	_check(creatures.size() == 12,
		"the module's own creature blueprint is defined, the one the camp brings in, and the eleven stock ones its people are placed from")

	# The stock ones are named the way the stock things are: by the converter's
	# table, out of what the resref itself says, since a person's name is the
	# placement's word and these are what is left where an area gave none.
	var gull = _definition(creatures, "nw_seagullwalk")
	_check(gull != null and str(gull.get("name", {}).get("default", "")) == "a seagull",
		"a stock creature the source never named is shown as the kind its resref says it is")
	for id in ["nw_gypmale", "nw_gypsy007"]:
		var kind = _definition(creatures, id)
		_check(kind != null and str(kind.get("name", {}).get("default", "")) == "a traveller",
			"and %s, the appearance the source's own word for is a slur, is named the neutral word for the kind instead" % id)

	# A definition may stand unplaced, but none does now: the source's own creature
	# blueprints that no area names - the crab's among them - are left out with the
	# item blueprints nothing reaches (decided 2026-12-30, 066b2cb).
	var unplaced = 0
	for cid in ["mirrormirror", "p1h5crab", "sebastian", "stephano", "triculo"]:
		if creature_ids.has(cid):
			unplaced += 1
	_check(unplaced == 0, "and the five the source never puts in an area are left out of the section")

	var unlinked = 0
	for creature in creatures:
		if not creature.has("conversation"):
			continue
		if not _conversation_is_offered(doc, str(creature["conversation"])):
			unlinked += 1
			print("        %s carries %s, which no option reaches"
				% [creature.get("id"), creature.get("conversation")])
	_check(unlinked == 0, "every dialogue a creature definition carries is one the document holds")

	# Every occupant names the definition it was placed from, and this module holds
	# it: a person placed from a stock NWN blueprint is a reference into NWN's
	# palette, so the module keeps its own copy of the blueprint instead.
	var unnamed_creature = 0
	var dangling = 0
	for whose in people:
		var person = whose["person"]
		if not person.has("creature"):
			unnamed_creature += 1
		elif not creature_ids.has(str(person["creature"])):
			dangling += 1
			print("        %s: names %s, which no definition holds"
				% [person.get("id"), person.get("creature")])
	_check(unnamed_creature == 0, "every person names the definition they were placed from")
	_check(dangling == 0,
		"and every one of those definitions is one this module holds (%d of %d dangle)"
		% [dangling, people.size()])

	# The one it does define is the authored Sebastian: his blueprint, not the
	# walk-on of the same name on the tutorial ship. Nothing places him in an area
	# - the source spawns him as the player walks in, which is the camp's own
	# arrival action rather than an occupant - so the definition is where his name
	# and his dialogue live, and the one action that brings him in names it.
	var authored = _creature(creatures, "p1d10sebastian")
	_check(authored != null and str(authored.get("name", {}).get("default", "")) == "Sebastian" and \
			str(authored.get("conversation", "")) == "p1d10seb_dialog1",
		"the authored Sebastian is a definition of his own, and the definition is where his name and dialogue live")
	var spawned = 0
	for whose in holdings:
		if _does(whose["space"], "SpawnPerson", "p1D10Sebastian,p1d10sebastian"):
			spawned += 1
	_check(spawned == 1,
		"and the one place that brings him in names that definition rather than standing him in a room from the start")
	_check(_space_of_id(doc, "a_camp_in_the_woods_hub").get("occupants", []).empty(),
		"so a camp walked into for the first time holds nobody until he comes")

	# The words the author wrote about the things he placed, which are what a room
	# offers a player to look at (ScriptsAndState.md §5). Six descriptions are in
	# the source: two on items inside containers, two on the containers themselves
	# - read only once a placeable's Description was claimed the way an item's is
	# - and two on scenery: the stone door out of the scrub, which used to be a way
	# on and nothing else, and the fruit tree in Caliban's ground, which used to be
	# a thing holding nothing and so no record at all.
	var sack_words = _definition(definitions, "p1d10seb_loot")
	var bag_words = _definition(definitions, "p1h5lootbag")
	_check(_description_of(sack_words) == SACK_WORDS,
		"the sack the author described carries his own words")
	_check(_description_of(bag_words) == BAG_WORDS, "and so does the bag in the long grass")

	# A description is what makes a room offer a thing at all, so the two pieces
	# of scenery are things the document holds: defined by the source's own
	# resref, carrying the author's words, and named - the toolset typed no name
	# on either, so the converter's own table names them.
	var door = _definition(definitions, "nw_door_stone")
	var tree = _definition(definitions, "x3_plc_treem017")
	_check(_document_says(doc, DOOR_WORDS) and _document_says(doc, TREE_WORDS),
		"the words the author wrote on a stone door and on a fruit tree are in the document")
	_check(_description_of(door).find(DOOR_WORDS) == 0 and _name_of(door) == "a stone door",
		"the stone door is defined with the author's words and a name to show it by")
	_check(_description_of(tree).find(TREE_WORDS) == 0 and _name_of(tree) == "an orange tree",
		"and so is the fruit tree - named for the tree it is, appearances 547 and 546 both being NWN's orange tree")

	# Each stands where the author put it: the room records the thing, which is
	# what makes it something a player can be shown. The door is a way on as well
	# - the option that goes through it is untouched - and the tree is one of
	# seven of its resref in three areas, of which only the described one is
	# recorded, since only the described one is something a room offers.
	_check(_place_of(placements, "nw_door_stone") == "Ilmatar / The scrub",
		"the stone door is recorded in the room it stands in")
	_check(_place_of(placements, "x3_plc_treem017") == "Ilmatar / Caliban's ground",
		"and the fruit tree in the ground it grows in, though six more like it stand elsewhere")
	# The scrub's orange tree is recorded the same way and by the other box: the
	# author wrote his one sentence in its `Conversation` field, and the reading
	# follows the placement and not the resref - the tree is placed five times
	# over four areas, and only the one he wrote on is recorded
	# (ScriptsAndState.md §5, the converter's SPOKEN_AS_WORDS).
	var orange = _definition(definitions, "x3_plc_treel017")
	_check(_place_of(placements, "x3_plc_treel017") == "Ilmatar / The scrub" and \
			_description_of(orange) == TREE_LINE and _name_of(orange) == "an orange tree",
		"and the orange tree in the scrub, recorded with the one line its Conversation box held, and named")
	var scrub = _space_of(holdings, "Ilmatar / The scrub")
	var ways = 0
	for option in scrub.get("options", []):
		if str(option.get("label", "")).begins_with("Go "):
			ways += 1
	_check(ways == 2, "and the ways out of the scrub are offered beside it, as they were")

	# And a room holding one offers it: what a room offers is every thing the
	# module wrote a reply for - the description a player looks at it with, or a
	# verb the original itself offered on it, which the converter carries as a use
	# (nwn_to_module.py, _verbs_the_source_offers and WORDS, below). The verbs are
	# the toolset's own, the four of §8.3.1 of *The Aurora Toolset Manual* - use,
	# open, bash, examine, which ScriptsAndState.md §6 quotes - so the converted
	# module offers twelve things rather than the two it described: the eight
	# containers and the stone door, each opened and each bashed; each of the two
	# trees, bashed, being no container and not a plot; and the tracks, being a plot
	# with one box ticked on them and nothing else - the one box read as the author's
	# words about the thing itself rather than carried as a verb, so looking at
	# the tracks is the whole of what a room offers for them (READ_AS_WORDS).
	# What the containers hold is inside them and is offered by opening the
	# container rather than beside it, which is where taking one is offered too
	# (#126, ScriptsAndState.md §9).
	var offered = {}
	for whose in holdings:
		for thing in ModuleText.doable(whose["space"].get("provisions"), _item_index(definitions)):
			offered[str(thing["id"])] = _verb_ids(thing["verbs"])
	_check(offered.size() == 12 and offered.has("p1d10seb_loot") and offered.has("p1h5lootbag") \
			and offered.has("nw_door_stone") and offered.has("x3_plc_treem017") \
			and offered.has("x3_plc_treel017") and offered.has("tracks"),
		"so the rooms holding them are every thing the original gave a verb to (%d), not only the two it described"
			% offered.size())
	_check(str(offered.get("jailchest")) == str(["open", "bash"]) and \
			str(offered.get("nw_door_stone")) == str(["examine", "open", "bash"]) and \
			str(offered.get("x3_plc_treem017")) == str(["examine", "bash"]) and \
			str(offered.get("x3_plc_treel017")) == str(["examine", "bash"]) and \
			str(offered.get("tracks")) == str(["examine"]),
		"each with the verbs the original offered on it: opened or bashed as the toolset's boxes say, and looked at where words were written - the author's on the doors, the containers and the two trees, and the converter's on the tracks")

	# The numbers a bash works through are stated by the same area, on the same
	# placement, as the boxes: the thing's `HP`, and the `Hardness` a blow is
	# blunted by before any of it comes off, carried onto the definition beside the
	# verbs as the source wrote them (nwn_to_module.py, breakable_from_the_source).
	# Eleven of the twelve things that state them offer a bash; the tracks state
	# theirs and offer none, being a plot - which is how a plot is read, as no bash
	# rather than as a number. They are the author's to change, and read by nothing
	# at play yet (#128, ScriptsAndState.md §5).
	var toughness = []
	for definition in definitions:
		var aspects = definition.get("aspects", {})
		if typeof(aspects) == TYPE_DICTIONARY and aspects.has("breakable"):
			toughness.append("%s %d/%d" % [str(definition.get("id", "")),
				int(aspects["breakable"].get("hp", 0)),
				int(aspects["breakable"].get("hardness", 0))])
	toughness.sort()
	_check(str(toughness) == str([
			"bathchest 15/5", "dinnerchest 15/5", "jailchest 15/5", "nw_door_stone 60/8",
			"p1d10seb_loot 15/5", "p1h5lootbag 15/0", "tracks 15/5", "x0_tres_goldlow 15/5",
			"x3_plc_barrel1 15/5", "x3_plc_jars001 15/5", "x3_plc_treel017 15/5",
			"x3_plc_treem017 15/5"]),
		"hit points and hardness on every thing the source states them for, and on nothing else: "
			+ str(toughness))
	_check(toughness.has("tracks 15/5") and str(offered.get("tracks")) == str(["examine"]),
		"the tracks stating their numbers beside it and offering no bash: a plot the original kept whole")

	# The source's script for the tracks is not in the module to say what using
	# them comes to, so the converter says it from its words table instead
	# (nwn_to_module.py, WORDS) - as the thing's own words, since that script has
	# nothing else in it here: the definition's description, which is what a room
	# offers a player looking at the tracks, and no verb beside it
	# (READ_AS_WORDS). The two uses probed here are wordless, and the game answers
	# them in its own voice (Game.NOTHING_YET); the converted uses that do carry
	# words are a potion's drink, said as its success message (SAID_BY_SPELL).
	var items = _item_index(definitions)
	_check(ModuleText.examine_text("tracks", items) == \
			"The tracks are fresh, and small: a dog's, and a rope has dragged beside them. They run between here and the camp." \
			and ModuleText.use_text("tracks", "use", items) == "" \
			and ModuleText.use_text("jailchest", "open", items) == "",
		"and the one thing the converter gave words of its own offers them as looking at it, every use itself being the game's own to answer")

	# -- the three things inside the chests that neither the author nor the
	# converter's own tables said a word about
	#
	# The module ships no blueprint for them and no placement states a
	# description, and the original's own items are described by the base game,
	# in BioWare's words about BioWare's adventure - which the converter does not
	# read, since it reads the module and not the installation. So these three
	# would reach a player as a name and no more. They are described from the
	# converter's own words table instead (nwn_to_module.py, ITEM_TEXT, read out
	# of nwn_item_text.json beside it), which writes only where every earlier
	# reading left nothing, and the run names each one it wrote
	# (ScriptsAndState.md §5).
	var bath = _provisions_named(holdings, "bathchest")
	var in_bath = bath[0].get("contents", []) if bath.size() == 1 else []
	var jail_things = jail[0].get("contents", []) if jail.size() == 1 else []
	var in_bath_offered = {}
	for thing in ModuleText.doable(in_bath, items):
		in_bath_offered[str(thing["id"])] = _verb_ids(thing["verbs"])
	var in_jail_offered = {}
	for thing in ModuleText.doable(jail_things, items):
		in_jail_offered[str(thing["id"])] = _verb_ids(thing["verbs"])
	_check(str(in_bath_offered.get("nw_it_mring001")) == str(["examine"]) \
			and str(in_bath_offered.get("nw_it_mneck001")) == str(["examine"]),
		"the ring and the necklace in the bath chest are described by the converter, so they are offered to look at where they lie")
	_check(str(in_jail_offered.get("nw_it_mbracer007")) == str(["examine"]) \
			and str(in_jail_offered.get("nw_it_mpotion021")) == str(["examine", "drink"]) \
			and in_jail_offered.size() == 3,
		"and the bracers in the jail chest are looked at, the potions beside them looked at and drunk - what each looks like being the converter's own line about the bottle, never its effect (LOOK_BY_SPELL) - and the three gems left prose")
	_check(ModuleText.examine_text("nw_it_mring001", items) \
			== "A plain silver band, worn thin on the inside where a hand has turned it. It was made to turn a blow aside." \
			and ModuleText.examine_text("nw_it_mbracer007", items) \
			== "Two stiff leather bracers, tooled with a pattern worn nearly smooth. They were made to catch a blade." \
			and ModuleText.examine_text("nw_it_gem006", items) == "",
		"the words being the converter's own, written in the module's voice, and a thing it has none for being left as prose")
	_check(ModuleText.examine_text("nw_it_mpotion021", items) == "A foaming mug of dark ale." \
			and ModuleText.examine_text("nw_it_mpotion012", items) == "A golden draught, warm to the touch." \
			and ModuleText.use_text("nw_it_mpotion021", "drink", items) == "You feel woozy." \
			and ModuleText.use_text("nw_it_mpotion012", "drink", items) == "You feel whole again.",
		"a potion's bottle and its drinking line being the converter's own words too - so a player can tell the potions apart by looking, and learns what each does only by drinking it (LOOK_BY_SPELL, SAID_BY_SPELL)")

	# -- the dog: what a conversation's own scripts leave in the document
	#
	# A module document holds no scripts, so the converter writes down what the
	# source's own said (nwn_to_module.py, CONVERSATION_SCRIPTS): a space may set
	# a flag, a space a conversation can only end in may move a person out of the
	# module, and an option may ask for the state of one before it is offered.
	# The dog in the scrub is the conversation whose scripts cover the whole of
	# the mechanism - the only one that both sets a flag and takes somebody away:
	# `meetdog` sets WeMet on the player as the talk opens, `metdog` guards the
	# second of the source's two starting links, and `rundoggy` is the
	# conversation's own end script - EscapeArea, which runs the dog off to a
	# tagged waypoint, and is in this game a person out of the module.
	var scrub_hub = _space_of_id(doc, "The_scrub_hub")
	var talk = _options_labelled(scrub_hub, "Talk to Dog")
	_check(talk.size() == 2, "the room the dog is caught in offers talking to it")
	_check(talk.size() == 2 and \
			_condition(talk[0]) == "flag=WeMet,is=1,occupant=" + DOG and \
			_condition(talk[1]) == "flag=WeMet,is=0,occupant=" + DOG,
		"as the pair the source's two starting links are: the line for a play-through that has met it, and the line for one that has not")
	_check(talk.size() == 2 and \
			str(talk[0].get("conversation", "")) == "p1_f7_inj_dog" and \
			str(talk[0].get("entry", "")) == "e05" and \
			str(talk[1].get("conversation", "")) == "p1_f7_inj_dog" and \
			str(talk[1].get("entry", "")) == "e00",
		"each reaching the line the source's own guard chooses it for")
	_check(_entry_text(doc, "p1_f7_inj_dog", "e05") == BARK and \
			_entry_text(doc, "p1_f7_inj_dog", "e00") == WHINES,
		"and those being the two lines the source wrote for those groups")

	# The mark, and what it guards: the talk's opening entry sets the flag, which
	#	is where the source set it - on the player, when the conversation began,
	#	the engine having nowhere else to keep it (ScriptsAndState.md §4 q1).
	var whines = _entry_of(doc, "p1_f7_inj_dog", "e00")
	_check(_does(whines, "SetFlag", "WeMet,1"),
		"the space the talk opens in is where the mark is set, as the source's own script set it")

	# And the other half: the conversation's end script belongs to the
	#	conversation and not to one way through it, so every line the talk can end
	#	on takes the dog out. That is what the source did however the talk went -
	#	except the ending where the animal is killed, whose own `deaddog_f7` the
	#	table does read ("kills", CONVERSATION_SCRIPTS): the animal is dead as that
	#	line is read rather than walked off, and a death is what the document says
	#	there in place of the ending's own departure - the two are the same shape
	#	of record in a save and not the same thing, which is the whole reason the
	#	action exists (Game._kill_person).
	var moved = []
	var killed = []
	for ending in ["e02", "e03", "e04", "e05"]:
		var leave = _entry_of(doc, "p1_f7_inj_dog", ending)
		if _does(leave, "MovePerson", DOG):
			moved.append(ending)
		elif _does(leave, "KillPerson", DOG):
			killed.append(ending)
	_check(moved.size() == 3,
		"the three lines the talk can end on without killing the animal take it out of the module, which is what the source's end script did however the talk went")
	_check(killed.size() == 1 and killed[0] == "e02",
		"and the line that ends in its death says so instead, the source's own kill script being one the table reads")
	_check(_entry_text(doc, "p1_f7_inj_dog", "e02").begins_with("You kill the animal"),
		"the ending where the animal dies still says what the author wrote, the action standing beside the text rather than instead of it")

	# -- the other two who leave: a line of a conversation, and a pair of
	# scripts nothing carries
	#
	# Stephano goes on a *line* rather than at the conversation's end: his reply
	# `p1f4steph_exit` is EscapeArea(FALSE, WP_npcExit), the offer to walk him
	# back to the ship is one of the things a player can say on four lines of the
	# conversation, and the line he answers it on is the space the MovePerson
	# stands in - a reply's own line being its own, the space it leads on to is
	# where the person goes (`takes`, CONVERSATION_SCRIPTS).
	var offer = "You should come back to the ship with me, Stephano. (You will return to the ship in silence.)"
	var to_the_ship = _entry_of(doc, "p1f4shipstephano", "e05")
	_check(_does(to_the_ship, "MovePerson", STEPHANO),
		"the line the offer of the walk back leads on to is where Stephano goes, which is the space his reply's own script takes him away on")
	var lines_leading_there = 0
	for line in ["e01", "e02", "e03", "e04"]:
		for option in _options_labelled(_entry_of(doc, "p1f4shipstephano", line), offer):
			if str(option.get("goto", "")) == "e05":
				lines_leading_there += 1
	_check(lines_leading_there == 4,
		"each of the four lines the conversation offers it on reaches that one line, so taking the offer anywhere in the talk is what takes him away")

	# Caliban's is not in his conversation: the module ships the toolset's own
	# escape pair for him - `calibanfruitpath`, a walk, and `calibantreef6` - and
	# attaches neither to anything, and the waypoint they name is in no area. So
	# the reading is the converter's rather than the engine's
	# (LEAVING_CONVERSATIONS), keyed by the conversation, and it comes to what the
	# dog's comes to: every line his conversation can end on takes him out.
	var caliban_out = []
	for ending in ["e04", "e05", "e06"]:
		var leave = _entry_of(doc, "calibanf6", ending)
		if _does(leave, "MovePerson", CALIBAN):
			caliban_out.append(ending)
	_check(caliban_out.size() == 3,
		"every line Caliban's conversation can end on takes him out of the module, which is what the pair of escape scripts the module ships for him and carries nowhere says - the converter's reading of them, not the engine's word")
	_check(_entry_text(doc, "calibanf6", "e06").begins_with("Excellent, Master will be pleased."),
		"and each of those lines still says the author's own words, the action standing beside the text rather than instead of it")

	# -- a box holding one line is the author's words about the thing
	#
	# The scrub's tree carries `p1_f7_fruit_tree` in the same Conversation field a
	# creature and a door use, and every event slot on it is empty: the field is
	# only what the original's own ActionStartConversation plays, so nothing there
	# ever spoke the line. But the conversation is one line with no replies and no
	# script behind it - not a talk at all, but a sentence the author wrote about
	# the thing, in the one box he had to hand - so the line is the tree's
	# description and the tree is a thing the room holds (ScriptsAndState.md §5,
	# the converter's SPOKEN_AS_WORDS). The door out of Sebastian's camp is the
	# module's other object carrying a dialogue, and its box holds a talk with
	# replies in it, so that one is left where it was.
	var offered_lines = 0
	for whose in holdings:
		for option in whose["space"].get("options", []):
			if str(option.get("label", "")) == TREE_LINE:
				offered_lines += 1
	_check(offered_lines == 0,
		"the one line the scrub's tree carries is offered nowhere as something to say, nobody having anything to say it to")
	_check(_conversation(doc, "p1_f7_fruit_tree").empty() \
			and _entry_text(doc, "p1_f7_fruit_tree", "e00") == "",
		"and the conversation is not written out as one at all, since it never held a talk")
	_check(_description_of(_definition(definitions, "x3_plc_treel017")) == TREE_LINE,
		"the line standing instead as the tree's own words, which is what a room offers a player looking at it")
	# The door out of Sebastian's camp is the module's other object carrying a
	# dialogue, and its box holds a talk - replies, and a script that asks before
	# it sends a player through - so nothing about it is read as words about the
	# door: it stays a conversation, and stays in the bucket of conversations
	# nothing starts, which is where the tree's line no longer is.
	var bucket = 0
	for option in _space_of_id(doc, "Unplaced_conversations_hub").get("options", []):
		if str(option.get("conversation", "")) == "p1_f7_fruit_tree":
			bucket += 1
	_check(bucket == 0 and not _conversation(doc, "door").empty(),
		"while the door's own talk is still a talk, kept where the tree's one line no longer is")

	# -- the camp: a starting list of three, written as three whole states
	#
	# Sebastian's talk is the source's one dialogue offered in three states, and
	# it is what a condition asking several things at once is for
	# (ScriptsAndState.md §8): each of the three options states the whole state it
	# belongs to - the guard on its own link, and what the guards the source lists
	# before it come to - so whichever state a play-through is in it is offered
	# exactly one of the three, and which one does not depend on the order the
	# options are in. The state the boat line turns on is set by the source's own
	# send-him-to-the-boat script, which the converter reads as the two things it
	# does (ScriptsAndState.md §9) - so the line is reachable, and reachable only
	# where he is sent, which is why the beach offers the same three.
	var camp = _space_of_id(doc, "a_camp_in_the_woods_hub")
	var meets = _options_labelled(camp, "Talk to Sebastian")
	_check(meets.size() == 3,
		"the camp Sebastian waits in offers his talk as the three states the source's starting list picks between")
	_check(meets.size() == 3 and \
			_condition(meets[0]) == "flag=iGoneToBoat,is=1,occupant=p1D10Sebastian" and \
			_condition(meets[1]) == "flags=iTalkedToSebastian=1;iGoneToBoat=0,occupant=p1D10Sebastian" and \
			_condition(meets[2]) == "flags=iGoneToBoat=0;iTalkedToSebastian=0,occupant=p1D10Sebastian",
		"each asking for the whole state it belongs to: the boat line, the talk after him, and the talk that first time")
	_check(meets.size() == 3 and \
			str(meets[0].get("entry", "")) == "e18" and \
			str(meets[1].get("entry", "")) == "e17" and \
			str(meets[2].get("entry", "")) == "e00",
		"and each reaching the line the source's own guard chose it for, in the order it lists them")
	# And where a script sends him: `p1d0seb_telenpc` takes him to the beach, so
	#	the same three choices are written on the beach too - each already asking
	#	for him, so exactly one is ever offered, and only where he stands. Without
	#	them the flag would be set and nobody could act on it.
	var beach = _space_of_id(doc, "The_beach_hub")
	var there = _options_labelled(beach, "Talk to Sebastian")
	_check(there.size() == 3 and \
			str(there[0].get("entry", "")) == "e18" and \
			str(there[2].get("entry", "")) == "e00",
		"and the beach he is sent to offers the same three, so the boat line is reachable where he then stands")
	# The first talk is where the state changes: the source's own set-talk script
	#	runs on the entry he runs up on, and that is the line the third opening
	#	reaches, so the next time he is spoken to the second opening is the one on
	#	offer.
	var runs_up = _entry_of(doc, "p1d10seb_dialog1", "e00")
	_check(_does(runs_up, "SetFlag", "iTalkedToSebastian,1"),
		"and the line he first talks on being where the source's own script marks the talk as had")

	# -- the ambush: what the camp does as the player walks in
	#
	# The source spawns him on the player's entry and he comes at them, which a
	# room states as what happens on arrival (ScriptsAndState.md §9): he is
	# brought in, and then - the first time only - the talk opens on the line the
	# state he is in calls for. The once-ness is the room not having been seen,
	# not a flag, so the ambush happens once because it happened once, and on
	# every later walk-in the room is shown with the same three choices among its
	# own.
	_check(_does(camp, "SpawnPerson", "p1D10Sebastian,p1d10sebastian"),
		"the camp brings Sebastian in as the player arrives, rather than standing him there from the start")
	var opens = {}
	for action in _actions_of(camp):
		if action["action"] != "StartConversation":
			continue
		var once = action["requires"].get("visited", null)
		_check(typeof(once) == TYPE_BOOL and not once,
			"every opening it starts on arrival being for the first arrival only, which is what the room not having been seen is")
		_check(str(action["requires"].get("occupant", "")) == "p1D10Sebastian",
			"and being about him, who the same arrival is what brings in")
		opens[action["params"]] = true
	_check(opens.size() == 3 and \
			opens.has("p1d10seb_dialog1,e18") and \
			opens.has("p1d10seb_dialog1,e17") and \
			opens.has("p1d10seb_dialog1,e00"),
		"and the lines it opens on being the three the source's own starting list chooses between")
	_check(_does(camp, "ShowText", ""),
		"the room says its own words first, so what is read is walking in and then him coming at you")

	# -- the Great Hall: two conversations whose second meeting is the same shape
	#
	# Alonso's talk and the katana's are the source's ordered starting list again,
	#	with one flag between them: the opening for a player they have not spoken
	#	to yet asks nothing and the line it opens on sets `nFirstTimeTalked`, so
	#	the other opening is the second meeting. The kelp shore's Trinculo is the
	#	same with a number of his own - his first line sets `trinculoQuest` to 100,
	#	which is what his guard asks for - and the state is written the way it is
	#	because the converter reads the script that sets the flag, so the guard
	#	asking for a number other than 1 can be negated (ScriptsAndState.md §3).
	var hall = _space_of_id(doc, "The_Great_Hall_hub")
	var king = _options_labelled(hall, "Talk to King")
	_check(king.size() == 2 and \
			_condition(king[0]) == "flag=nFirstTimeTalked,is=1,occupant=KingAlonso" and \
			_condition(king[1]) == "flag=nFirstTimeTalked,is=0,occupant=KingAlonso",
		"the Great Hall offers Alonso's talk as the two states the source's starting list picks between")
	_check(king.size() == 2 and \
			str(king[0].get("entry", "")) == "e04" and \
			str(king[1].get("entry", "")) == "e00",
		"and each reaching the line the source's own guard chose it for: the greeting for a player he has met, and the first meeting")
	var katana = _options_labelled(hall, "Talk to Katana")
	_check(katana.size() == 2 and \
			str(katana[0].get("entry", "")) == "e02" and \
			str(katana[1].get("entry", "")) == "e00",
		"and the katana's the same two, the second meeting being the line it has for a player it has already pondered for")
	var first_meeting = _entry_of(doc, "fixed_alanso", "e00")
	_check(_does(first_meeting, "SetFlag", "nFirstTimeTalked,1"),
		"the first meeting being what puts the play-through in the state the other opening answers")
	var shore_again = _options_labelled(_space_of_id(doc, "The_kelp_shore_hub"), "Talk to Trinculo")
	_check(shore_again.size() == 2 and \
			_condition(shore_again[0]) == "flag=trinculoQuest,is=100,occupant=Trinculo" and \
			_condition(shore_again[1]) == "flag=trinculoQuest,is=0,occupant=Trinculo" and \
			str(shore_again[0].get("entry", "")) == "e06" and \
			str(shore_again[1].get("entry", "")) == "e00",
		"and Trinculo's the same again, on a flag the module gives the number 100 rather than 1")
	var quest_mark = _entry_of(doc, "p1i3conv_trnculo", "e00")
	_check(_does(quest_mark, "SetFlag", "trinculoQuest,100"),
		"his first line setting that number, which is what the guard asks after")

	# -- one person, one placement: the ship holds them, the beach sends them on
	#
	# A tag names one person across the module (ModuleSchemas.md §4, decided
	# 2026-12-31). The source placed three of them twice, as independent objects;
	# the document places each once, in the ship's hub where they start, and the
	# first arrival at the beach moves each to where the island keeps them - the
	# beach being the ship's only way out. The three moves come before the beach's
	# own words, so the room is read with the player already dispersed from it.
	var split = {"KingAlonso": "KingAlonso,Ilmatar,The Great Hall,The_Great_Hall_hub",
		"Trinculo": "Trinculo,Ilmatar,The kelp shore,The_kelp_shore_hub",
		"Stephano": "Stephano,Ilmatar,Stephano's camp,Stephano's_camp_hub"}
	var the_ship = _space_of_id(doc, "The_ship_hub")
	var aboard = {}
	for person in the_ship.get("occupants", []):
		if typeof(person) == TYPE_DICTIONARY:
			aboard[str(person.get("id", ""))] = true
	var the_beach = _space_of_id(doc, "The_beach_hub")
	var beach_actions = _actions_of(the_beach)
	var dispersing = 0
	var sent_first = 0
	for who in split.keys():
		if aboard.has(who):
			dispersing += 1
		for i in range(beach_actions.size()):
			var said = beach_actions[i]
			if said["action"] != "MovePerson" or said["params"] != split[who]:
				continue
			if typeof(said["requires"]) == TYPE_DICTIONARY and \
					said["requires"].get("visited", true) == false and i < 3:
				sent_first += 1
	_check(dispersing == 3,
		"the ship's hub is where the three the island keeps apart all start, one placement each")
	_check(sent_first == 3 and beach_actions.size() > 3 and \
			beach_actions[beach_actions.size() - 1]["action"] != "MovePerson",
		"and the beach sends each of them on as the first thing it does on arrival, its own words coming after")
	var later_rooms = {"The_Great_Hall_hub": "KingAlonso",
		"The_kelp_shore_hub": "Trinculo", "Stephano's_camp_hub": "Stephano"}
	var placed_twice = 0
	for room in later_rooms.keys():
		for person in _space_of_id(doc, room).get("occupants", []):
			if typeof(person) == TYPE_DICTIONARY and \
					str(person.get("id", "")) == later_rooms[room]:
				placed_twice += 1
	_check(placed_twice == 0,
		"while the rooms they are sent to place none of them again, which is what makes them one person rather than two")

	# -- the walk off the shore, which the source staged and a document can carry
	#
	# Three of the kelp shore's four staging scripts walk the sailor, or Trinculo
	#	himself, to `WP_locI3toI4v2`, and all three call that waypoint `oBeachWP` -
	#	the author's own name for it, three times over. His placement puts it at
	#	the shore's area transition to the hay field; the name he gave the thing,
	#	the two replies that send Trinculo off ("(Go back to the boat with
	#	Trinculo)", "Let's return to the ship."), and this module's own boat trips -
	#	WP_boatTeleportDest and WP_boatTeleportNPC stand in The beach, where
	#	Sebastian says "I am content back at the boat" - all say The beach
	#	(ScriptsAndState.md §8). Each narration space therefore carries the move
	#	beside its line, and the room the walker is sent to offers the talk they
	#	carried, because a person sent on is not placed in the room they arrive in
	#	and nothing else there would offer it.
	var walkers = {"p1i3s_s_pnch_wlk": "SAILOR", "p1i3s_s_wlk_away": "SAILOR",
		"p1i3s_t_wlk_away": "Trinculo"}
	var walked = 0
	for script in walkers.keys():
		var told = _entry_of(doc, "p1i3conv_trnculo", "shows_" + str(script))
		if _does(told, "MovePerson",
				"%s,Ilmatar,The beach,The_beach_hub" % walkers[script]):
			walked += 1
	_check(walked == 3,
		"each of the three scripts that walks somebody off the kelp shore carries the move beside its line, the waypoint they name being the beach they all name it for")
	var followed = _options_labelled(_space_of_id(doc, "The_beach_hub"), "Talk to Trinculo")
	_check(followed.size() == 2 and \
			_condition(followed[0]) == "flag=trinculoQuest,is=100,occupant=Trinculo" and \
			_condition(followed[1]) == "flag=trinculoQuest,is=0,occupant=Trinculo",
		"and the beach he is walked to offers the same two states of his talk, so a player who follows him can still speak to him")
	# The line the player chose by says they go along, so the narration's own way
	#	on names the room the walker is sent to: leaving the talk for it is what
	#	carries the play, and it is the one reply in the module that does (the
	#	other two lines that walk somebody off say nothing about the player).
	var along = _entry_of(doc, "p1i3conv_trnculo", "shows_p1i3s_t_wlk_away")
	var onward = along.get("options", [])
	_check(onward.size() == 1 and str(onward[0].get("goto", "")) == "The_beach_hub",
		"and Trinculo's own walk, the one a reply says the player goes with him on, carries the play to the beach as the narration's way on")
	var alone = _entry_of(doc, "p1i3conv_trnculo", "shows_p1i3s_s_wlk_away")
	var nowhere = alone.get("options", [])
	_check(nowhere.size() == 1 and str(nowhere[0].get("goto", "")) == "",
		"while the sailor's two walks, which no reply says the player went on, leave the play where it stands")

	# What the game reads, read here instead: a condition is about somebody the
	#	room it stands in holds, a flag it asks after is one the document sets
	#	somewhere (or one it cannot, which UNREADABLE names), and a flag is asked
	#	after on both sides - the state the source's guard asks for, and the state
	#	it does not - so a play-through in any one state is offered exactly one of
	#	the options, which is the ordered starting list the source had, written as
	#	a filter. A condition asking several things at once is read the same way
	#	one of them is: `flags` is the several-test spelling of `flag` with `is`.
	var gated = 0
	var homeless = 0
	var one_sided = 0
	var unset = {}
	var marks = _flags_set_in(doc)
	var sent = _people_sent(doc)
	for whose in holdings:
		var options = whose["space"].get("options", [])
		for option in options:
			if typeof(option) != TYPE_DICTIONARY or not option.has("requires"):
				continue
			gated += 1
			var who = str(option["requires"].get("occupant", ""))
			if who != "" and not _person_here(whose["space"], who, sent):
				homeless += 1
				print("        %s: '%s' asks for %s, who is not here"
					% [whose["space"].get("id"), option.get("label"), who])
			for test in _flags_asked(option["requires"]):
				var flag = str(test["flag"])
				if flag != "" and not marks.has(flag) and not UNREADABLE.has(flag):
					unset[flag] = true
					print("        %s: '%s' asks after %s, which nothing sets"
						% [whose["space"].get("id"), option.get("label"), flag])
				if flag != "" and not _aside_the_other(options, option, test):
					one_sided += 1
					print("        %s: '%s' asks after %s on one side only"
						% [whose["space"].get("id"), option.get("label"), flag])
	# One more than there are people asked after: Prospero's abode asks for him
	#	twice over - a talk with him, and a fight with him - and both are about the
	#	same person standing in the same room. Two more than the camp had while its
	#	conversation was offered as one opening: it is offered as the three states
	#	the source's starting list picks between, each with the whole condition it
	#	holds in (ScriptsAndState.md §8). Three more again for the conversations the
	#	module gives a second meeting to: the Great Hall's two people are each asked
	#	for twice, and Trinculo once more than he was - every one of them a state a
	#	play-through is in or is not, so exactly one of each pair is on offer. And
	#	three more for the beach, which offers the same three choices as the camp
	#	because that is where `p1d0seb_telenpc` sends him: he is asked after in the
	#	room he is brought to as well as the room he is brought in at. And two more
	#	for the beach again, which offers the two states of Trinculo's talk because
	#	that is where the kelp shore's walk sends him: the same shape as the camp's,
	#	in the room he is walked to.
	_check(gated == 24 and homeless == 0,
		"every option that asks for somebody asks about a room's own people (%d condition(s), none homeless)" % gated)
	_check(unset.empty(),
		"and every flag one asks after is one the document sets somewhere, or one the source sets where this tool cannot read it (%s)" % str(unset.keys()))
	_check(one_sided == 0,
		"and every flag is asked after on both sides: the state the source's guard asks for, and the state it does not")
	# The marks are the play-through's own: the source kept them on the player
	#	character because the engine had nowhere else, and here they are the save's
	#	(ScriptsAndState.md §4 q1), which is why the document names each and sets it
	#	in one place and nowhere else. Five scripts set one now: the dog's space
	#	action sets `WeMet`, the entry Sebastian runs up on sets
	#	`iTalkedToSebastian`, whose other two states the camp's other options ask
	#	after, and the line each of Alonso's and the katana's talks opens on sets
	#	`nFirstTimeTalked`, which the Great Hall's other openings ask after -
	#	Trinculo's sets `trinculoQuest` to 100, the number rather than the one - and
	#	`p1d0seb_telenpc`, the source's own send-him-to-the-boat script, sets
	#	`iGoneToBoat` on the line it also moves him on, which is what the boat line's
	#	condition asks after and what makes it reachable at all.
	_check(_flags_set_in(doc).size() == 5 and marks.has("WeMet") and \
			marks.has("iTalkedToSebastian") and marks.has("nFirstTimeTalked") and \
			marks.has("trinculoQuest") and marks.has("iGoneToBoat"),
		"the five flags the module's conditions turn on being the five its own scripts set")

	# -- the author's key chain: a lock read as a condition, and the words that
	#	hand the play the key
	#
	# The Great Hall's chest is locked with `castleKey` in the source, and what it
	#	holds is `b11PlotJournal` - the thing five of the source's own dialogue
	#	links ask the player to be carrying (`b11journalscript`) before they are
	#	offered. None of it is a script this tool can read as a statement, and the
	#	key is placed nowhere and given by no script, so every joint of the chain is
	#	a reading of this tool's rather than the engine's word: the lock becomes a
	#	condition on the verb that opens it, and the words of the scene the author
	#	wrote and no resource names - the trees where the figure was - hand the play
	#	the key. The run reports each of the three apart from anything the engine
	#	asked for, and the module's own `_notes` name them (nwn_to_module.py's
	#	`GIVEN_BY_THE_WORDS`, `CONVERSATIONS_THE_WORDS_PLACE`, and the lock read
	#	from the placement's own fields).
	var chest = _definition(_definitions(doc), "dinnerchest")
	var chest_uses = chest.get("uses", []) if chest != null else []
	_check(chest_uses.size() == 2 and _condition(chest_uses[0]) == "carries=castlekey" and \
			not chest_uses[1].has("requires"),
		"the chest the source locked opens only for a player carrying its key, and its bash asks nothing: the lock is the placement's own field, read as a condition on the verb that opens it")
	var journal_guards = {"b11convokingal": ["e00", "e05"], "fixed_alanso": ["e01", "e05"]}
	var guarded_replies = 0
	for resref in journal_guards:
		for entry_id in journal_guards[resref]:
			for option in _entry_of(doc, resref, entry_id).get("options", []):
				if _condition(option) == "carries=b11plotjournal":
					guarded_replies += 1
	_check(guarded_replies == 4,
		"and the replies the source's journal script guards are offered only to a player carrying the journal (%d of the four links it guards, two of them the same reply asked from both sides)" % guarded_replies)
	var caliban_gated = 0
	for entry in _conversation(doc, "calibanf6").get("entries", []):
		for option in entry.get("options", []):
			if option.has("requires"):
				caliban_gated += 1
	_check(caliban_gated == 0,
		"while the one guard whose script does not compile leaves its line offered and unguarded, which is what the run names rather than dropping the reply")
	_check(str(_carries_asked(doc)) == str(["b11convokingal/e00's option: b11plotjournal",
			"b11convokingal/e05's option: b11plotjournal",
			"fixed_alanso/e01's option: b11plotjournal",
			"fixed_alanso/e05's option: b11plotjournal",
			"the thing dinnerchest's use: castlekey"]),
		"and nothing else in the module asks what the play carries: four replies and one use, the whole of what the key and the journal were written for")

	# The scene, placed where its own words put it. `figure2` is the four-entry
	#	dialogue the author wrote about digging a key out of the mud, and no area
	#	field, blueprint or script in the source names it - so it is the words that
	#	place it, in the woods where the figure was, and the room offers it by its
	#	opening line, which is the label the bucket of dialogues nothing starts used
	#	to list it under.
	var woods = _space_of_id(doc, "The_woods_hub")
	var dug = _options_labelled(woods,
		"You approach the trees where the figure was. You decide to look...")
	_check(dug.size() == 1 and str(dug[0].get("conversation", "")) == "figure2" and \
			not dug[0].has("requires"),
		"the scene the author wrote and no resource names is placed where its own words put it - the trees where the figure was - and offered there by its opening line")
	_check(_does(_entry_of(doc, "figure2", "e01"), "GiveThing", "castlekey"),
		"and its line about digging a key out of the mud is what hands the play the key the chest opens for")
	var still_unplaced = 0
	for option in _space_of_id(doc, "Unplaced_conversations_hub").get("options", []):
		if str(option.get("conversation", "")) == "figure2":
			still_unplaced += 1
	_check(still_unplaced == 0,
		"and it is no longer one of the conversations nothing places, having somewhere to be")

	# And the two lines the source has a person say as the player arrives, which
	#	the engine fired from a notice script and a document states as an arrival
	#	action: the ship's Trinculo and the kelp shore's sailor, each written on the
	#	room the script stood on, said by the person it was on, and unguarded
	#	because noticing the player is every arrival (ScriptsAndState.md §9).
	_check(_does(_space_of_id(doc, "The_ship_hub"), "Speak", "Trinculo,Come talk to me!") and \
			_does(_space_of_id(doc, "The_kelp_shore_hub"), "Speak",
				"SAILOR,Choose your next words wisely, Trinculo.."),
		"the two lines the source's own notice scripts have somebody say are spoken where they were said, by the person each script stood on")
	var her_talk = []
	for action in _actions_of(woods):
		if action["action"] == "StartConversation":
			her_talk.append(action)
	_check(her_talk.size() == 1 and her_talk[0]["params"] == "figure1,e00" and \
			str(her_talk[0]["requires"].get("occupant", "")) == "ARIEL_E9" and \
			her_talk[0]["requires"].get("visited", null) == false,
		"and the woman the source made invisible is spoken to before she is seen: her own talk opens as the player first walks into the woods, where the room does not name her")

	_finish()


#FUNCTION: Every space of the document that records who or what is here
#Params: the module document
#Returns: [{place, space}], one per space carrying occupants or provisions
func _holdings(doc) -> Array:
	var out = []
	for region in doc.get("regions", []):
		if typeof(region) != TYPE_DICTIONARY:
			continue
		for location in region.get("locations", []):
			if typeof(location) != TYPE_DICTIONARY:
				continue
			for space in location.get("spaces", []):
				if typeof(space) != TYPE_DICTIONARY:
					continue
				if space.has("occupants") or space.has("provisions"):
					out.append({
						"place": "%s / %s" % [region.get("name", ""), location.get("name", "")],
						"space": space})
	return out


#FUNCTION: Whether a space's text says who is here in its own words
#Notes: The sentences the game builds from the records and the converter used to
#	write into the text: a module that carries one is saying it twice.
func _says_who_is_here(text) -> bool:
	var written = str(text)
	for sentence in ["Here: ", "Something is here.", "nothing to say."]:
		if written.find(sentence) >= 0:
			return true
	return false


#FUNCTION: The line a text ends with
func _last_line(text: String) -> String:
	return text.substr(text.rfind("\n") + 1)


#FUNCTION: The Locale the reader builds for a space, by the id it was written under
#Returns: the space's Locale, or null where the reader did not build one
func _space_locale(regions, id: String):
	for region in regions:
		for location in region.contained_subLocations:
			for space in location.contained_subLocations:
				if str(space.locale_name) == id:
					return space
	return null


#FUNCTION: Every person recorded in a space, and the space they are in
func _people(holdings) -> Array:
	var out = []
	for whose in holdings:
		for person in whose["space"].get("occupants", []):
			if typeof(person) == TYPE_DICTIONARY:
				out.append({"place": whose["place"], "space": whose["space"], "person": person})
	return out


#FUNCTION: Every placement recorded in a space or held by another placement or a
#	person, nesting included
func _placements(holdings) -> Array:
	var out = []
	for whose in holdings:
		for placement in whose["space"].get("provisions", []):
			_collect(placement, whose, out)
		for person in whose["space"].get("occupants", []):
			if typeof(person) != TYPE_DICTIONARY:
				continue
			for placement in person.get("provisions", []):
				_collect(placement, whose, out)
	return out


func _collect(placement, whose, out) -> void:
	if typeof(placement) != TYPE_DICTIONARY:
		return
	out.append({"place": whose["place"], "space": whose["space"], "placement": placement})
	for nested in placement.get("contents", []):
		_collect(nested, whose, out)


#FUNCTION: The definitions the module's items section holds, as a list
func _definitions(doc) -> Array:
	var items = doc.get("items", {})
	if typeof(items) != TYPE_DICTIONARY:
		return []
	var definitions = items.get("item_definitions", [])
	return definitions if typeof(definitions) == TYPE_ARRAY else []


#FUNCTION: The definitions the module's creatures section holds, as a list
func _creatures(doc) -> Array:
	var section = doc.get("creatures", {})
	if typeof(section) != TYPE_DICTIONARY:
		return []
	var creatures = section.get("creature_definitions", [])
	return creatures if typeof(creatures) == TYPE_ARRAY else []


#FUNCTION: What a player is shown for a person: their placement's name, or the
#	definition's, or "" where the module named them nowhere
func _shown_name(person, creatures) -> String:
	if person.has("name"):
		return str(person["name"]).strip_edges()
	var creature = _creature(creatures, str(person.get("creature", "")))
	if creature != null and creature.has("name"):
		return str(creature["name"].get("default", "")).strip_edges()
	return ""


#FUNCTION: What a player is shown for a thing: the module's name for it, or the
#	id of the definition it was placed from
func _shown_thing(thing, items) -> String:
	var id = str(thing.get("id", ""))
	for item in items:
		if typeof(item) == TYPE_DICTIONARY and str(item.get("id", "")) == id:
			if item.has("name"):
				return str(item["name"].get("default", "")).strip_edges()
			return id
	return id


#FUNCTION: Whether the definition a thing was placed from carries a name of its
#	own
#Params: thing - a record a space states
#	definitions - the items section, as the document holds it
#Returns: true where that definition has a name with words in it
#Notes: A definition with no name is what a room shows by the id of the
#	definition, so this is what tells the two apart - not whether the words for a
#	thing happen to read the same as its id.
func _named_in_the_module(thing, definitions) -> bool:
	var id = str(thing.get("id", ""))
	for item in definitions:
		if typeof(item) != TYPE_DICTIONARY or str(item.get("id", "")) != id:
			continue
		var named = item.get("name")
		if typeof(named) != TYPE_DICTIONARY:
			return false
		return str(named.get("default", "")).strip_edges() != ""
	return false


#FUNCTION: The ids of the verbs ModuleText listed for a thing
#Params: verbs - the [{id, label}] ModuleText.doable put on a thing
#Returns: their ids, in the order it listed them
func _verb_ids(verbs) -> Array:
	var ids = []
	for verb in verbs:
		if typeof(verb) == TYPE_DICTIONARY:
			ids.append(str(verb.get("id", "")))
	return ids


#FUNCTION: One creature definition by id, or null
func _creature(creatures, id: String):
	for creature in creatures:
		if typeof(creature) == TYPE_DICTIONARY and str(creature.get("id", "")) == id:
			return creature
	return null


#FUNCTION: The definitions the module's items section holds, by id, which is the
#	shape ModuleText reads them in
func _item_index(definitions) -> Dictionary:
	var index = {}
	for definition in definitions:
		if typeof(definition) == TYPE_DICTIONARY:
			index[str(definition.get("id", ""))] = definition
	return index


#FUNCTION: Where a placement by that id is recorded, or "" where none is
func _place_of(placements, id: String) -> String:
	for placed in placements:
		if str(placed["placement"].get("id", "")) == id:
			return str(placed["place"])
	return ""


#FUNCTION: The space recorded at one place, or {} where the document holds none
#Notes: A place is written "region / location", which is how _holdings names one.
func _space_of(holdings, place: String):
	for whose in holdings:
		if str(whose["place"]) == place:
			return whose["space"]
	return {}


#FUNCTION: What a player is shown for a thing, or "" where the module named it
#	nowhere
func _name_of(definition) -> String:
	if definition == null or not definition.has("name"):
		return ""
	var written = definition["name"]
	return str(written.get("default", "")).strip_edges() if typeof(written) == TYPE_DICTIONARY else ""


#FUNCTION: What the module wrote about a thing, or "" where it wrote nothing
func _description_of(definition) -> String:
	if definition == null or not definition.has("description"):
		return ""
	var written = definition["description"]
	if typeof(written) != TYPE_DICTIONARY:
		return ""
	return str(written.get("default", "")).strip_edges()


#FUNCTION: Whether the document says these words anywhere at all, in a definition
#	or in a space's own prose
func _document_says(doc, words: String) -> bool:
	return JSON.print(doc).find(words) >= 0


#FUNCTION: The conversations section, as the document holds it
func _conversations(doc) -> Array:
	var section = doc.get("conversations", {})
	if typeof(section) != TYPE_DICTIONARY:
		return []
	var definitions = section.get("conversation_definitions", [])
	return definitions if typeof(definitions) == TYPE_ARRAY else []


#FUNCTION: One conversation by its resref, or {} where the document holds none
func _conversation(doc, resref: String) -> Dictionary:
	for definition in _conversations(doc):
		if typeof(definition) == TYPE_DICTIONARY and str(definition.get("id", "")) == resref:
			return definition
	return {}


#FUNCTION: One conversation entry, by its conversation and its own id, or {}
#Notes: An entry's id is the conversation's own - `e00` stands in every
#	conversation the module holds - so the conversation is named along with it.
func _entry_of(doc, resref: String, entry_id: String) -> Dictionary:
	for entry in _conversation(doc, resref).get("entries", []):
		if typeof(entry) == TYPE_DICTIONARY and str(entry.get("id", "")) == entry_id:
			return entry
	return {}


#FUNCTION: What a conversation entry says, as the document writes it
func _entry_text(doc, resref: String, entry_id: String) -> String:
	return str(_entry_of(doc, resref, entry_id).get("text", ""))


#FUNCTION: Whether some space's option starts a conversation, by its resref
#Notes: A conversation is a record of its own; the space that offers it names it
#	with `conversation`, and the game lays its entries into that location's
#	spaces when the module is read.
func _conversation_is_offered(doc, conversation: String) -> bool:
	for region in doc.get("regions", []):
		if typeof(region) != TYPE_DICTIONARY:
			continue
		for location in region.get("locations", []):
			if typeof(location) != TYPE_DICTIONARY:
				continue
			for space in location.get("spaces", []):
				if typeof(space) != TYPE_DICTIONARY:
					continue
				for option in space.get("options", []):
					if typeof(option) == TYPE_DICTIONARY and \
							str(option.get("conversation", "")) == conversation:
						return true
	return false


#FUNCTION: One space of the document, by the id it is written under
#Returns: the space record, or {} where the document holds none
func _space_of_id(doc, id: String) -> Dictionary:
	for region in doc.get("regions", []):
		if typeof(region) != TYPE_DICTIONARY:
			continue
		for location in region.get("locations", []):
			if typeof(location) != TYPE_DICTIONARY:
				continue
			for space in location.get("spaces", []):
				if typeof(space) == TYPE_DICTIONARY and str(space.get("id", "")) == id:
					return space
	return {}


#FUNCTION: What a space says, as the document writes it
func _space_text(doc, id: String) -> String:
	return str(_space_of_id(doc, id).get("text", ""))


#FUNCTION: A space's options under one label
func _options_labelled(space, label: String) -> Array:
	var out = []
	for option in space.get("options", []):
		if typeof(option) == TYPE_DICTIONARY and str(option.get("label", "")) == label:
			out.append(option)
	return out


#FUNCTION: The parameters of one action, as one string
func _params(action) -> String:
	var params = action.get("action_params", [])
	var said = []
	for param in params:
		said.append(str(param))
	return PoolStringArray(said).join(",")


#FUNCTION: A record's arrival actions as the document writes them, each a dict
#Notes: A space and a conversation entry both say what happens as the player
#	arrives, as an ordered list - a script with two effects is two elements. The
#	singular `action`/`action_params` is the one-element spelling of the same
#	thing, and is read here the way the game reads it, so a module written either
#	way is read the same.
func _action_lists(record) -> Array:
	var said = []
	var listed = record.get("actions")
	if typeof(listed) == TYPE_ARRAY:
		for element in listed:
			if typeof(element) == TYPE_DICTIONARY:
				said.append(element)
		return said
	if record.has("action"):
		said.append(record)
	return said


#FUNCTION: A record's arrival actions, each as {"action", "params", "requires"}
func _actions_of(record) -> Array:
	var said = []
	for element in _action_lists(record):
		said.append({"action": str(element.get("action", "")),
			"params": _params(element),
			"requires": element.get("requires", {})})
	return said


#FUNCTION: Whether a record does this one thing, with these parameters
func _does(record, action: String, params: String) -> bool:
	for said in _actions_of(record):
		if said["action"] == action and said["params"] == params:
			return true
	return false


#FUNCTION: A condition as one string, its parts sorted, so two can be compared
#Notes: Godot 3's Dictionary == is reference equality, and a document's key order
#	is the order it was written in, so a condition is compared by its parts. The
#	number is compared as it prints, which is how a JSON round trip leaves it:
#	"is": 1 is read back as a float and prints as 1.
func _condition(option) -> String:
	var requires = option.get("requires", {})
	if typeof(requires) != TYPE_DICTIONARY:
		return "<none>"
	var said = []
	for key in requires.keys():
		if str(key) == "flags" and typeof(requires[key]) == TYPE_ARRAY:
			said.append("flags=" + _flags_said(requires[key]))
			continue
		said.append("%s=%s" % [str(key), str(requires[key])])
	said.sort()
	return PoolStringArray(said).join(",")


#FUNCTION: The several tests of a `flags` list, each told as one test is
func _flags_said(tests) -> String:
	var said = []
	for test in tests:
		if typeof(test) == TYPE_DICTIONARY:
			said.append("%s=%s" % [str(test.get("flag", "")), str(test.get("is", 0))])
	return PoolStringArray(said).join(";")


#FUNCTION: Every condition in the document that asks what the play carries
#Params: the module document
#Returns: ["<where>: <what>"], one per option, action or use that asks it
#Notes: The one test that is about the player's own inventory rather than about
#	the room they are in or the flags the play-through has set
#	(`requires.carries`, ModuleSchemas.md §2) - walked over the same three
#	records a condition is written on, so what it finds is every place the
#	converted module asks the play to be carrying something, and nothing is left
#	out by looking in only one of them.
func _carries_asked(doc) -> Array:
	var out = []
	for whose in _holdings(doc):
		_note_carries(whose["space"], str(whose["space"].get("id", "")), out)
	for definition in _conversations(doc):
		if typeof(definition) != TYPE_DICTIONARY:
			continue
		for entry in definition.get("entries", []):
			if typeof(entry) == TYPE_DICTIONARY:
				_note_carries(entry, "%s/%s" % [definition.get("id"), entry.get("id")], out)
	for definition in _definitions(doc):
		if typeof(definition) == TYPE_DICTIONARY:
			_note_carries(definition, "the thing %s" % definition.get("id"), out)
	return out


#FUNCTION: Add what one record's own choices, actions and uses ask to be carried
func _note_carries(record, where: String, out: Array) -> void:
	for option in record.get("options", []):
		_note_carries_one(option, where + "'s option", out)
	for action in _actions_of(record):
		_note_carries_one(action, where + "'s action", out)
	for use in record.get("uses", []):
		_note_carries_one(use, where + "'s use", out)


#FUNCTION: Add one record's own condition to the list, where it asks what is carried
func _note_carries_one(record, where: String, out: Array) -> void:
	if typeof(record) != TYPE_DICTIONARY:
		return
	var requires = record.get("requires", {})
	if typeof(requires) == TYPE_DICTIONARY and requires.has("carries"):
		out.append("%s: %s" % [where, str(requires["carries"])])


#FUNCTION: Whether a space holds a person by that id, brings them in, or is sent them
#Notes: A room's people are its occupants; a person the source spawns where the
#	player walks in is one of its arrival actions instead (ScriptsAndState.md §9);
#	and a room a script sends somebody to holds them once it has run - the beach
#	offers Sebastian's talk because `p1d0seb_telenpc` takes him there. A choice
#	asking after somebody is asking about a room that has them one way or another,
#	so all three are read here. `sent` is _people_sent's map.
func _person_here(space, id: String, sent = {}) -> bool:
	for person in space.get("occupants", []):
		if typeof(person) == TYPE_DICTIONARY and str(person.get("id", "")) == id:
			return true
	for action in _action_lists(space):
		if str(action.get("action", "")) != "SpawnPerson":
			continue
		var params = action.get("action_params", [])
		if typeof(params) == TYPE_ARRAY and params.size() == 2 and str(params[0]) == id:
			return true
	var here = sent.get(str(space.get("id", "")), {})
	return here.has(id)


#FUNCTION: Where the document's moves send people, {space id: {person id: true}}
#Notes: A move out of the module names the person alone, so only the four-part
#	spelling is a place; the rest are people the document takes away.
func _people_sent(doc) -> Dictionary:
	var sent = {}
	for whose in _holdings(doc):
		_note_moves(sent, whose["space"])
	for definition in _conversations(doc):
		if typeof(definition) != TYPE_DICTIONARY:
			continue
		for entry in definition.get("entries", []):
			if typeof(entry) == TYPE_DICTIONARY:
				_note_moves(sent, entry)
	return sent


#FUNCTION: One record's MovePerson actions, by the place each sends to, into `sent`
func _note_moves(sent, record) -> void:
	for action in _action_lists(record):
		if str(action.get("action", "")) != "MovePerson":
			continue
		var params = action.get("action_params", [])
		if typeof(params) != TYPE_ARRAY or params.size() < 4:
			continue
		var to = str(params[3])
		if not sent.has(to):
			sent[to] = {}
		sent[to][str(params[0])] = true


#FUNCTION: Every flag a condition asks after, each with the number it asks for
#Notes: One question is `flag` with `is`; several at once are `flags`, where every
#	test must hold. Both spellings are read here: what is under test is the
#	document's conditions, not which spelling one of them is written in.
func _flags_asked(requires) -> Array:
	var asked = []
	if typeof(requires) != TYPE_DICTIONARY:
		return asked
	if requires.has("flag"):
		asked.append({"flag": str(requires["flag"]), "is": int(requires.get("is", 0))})
	var tests = requires.get("flags")
	if typeof(tests) == TYPE_ARRAY:
		for test in tests:
			if typeof(test) == TYPE_DICTIONARY:
				asked.append({"flag": str(test.get("flag", "")), "is": int(test.get("is", 0))})
	return asked


#FUNCTION: Whether another option in the same space asks after this flag with
#	the other number
#Notes: The two are the same record compared by identity, which is what Godot 3's
#	Dictionary == gives: the one option is not another option.
func _aside_the_other(options, option, test) -> bool:
	for other in options:
		if typeof(other) != TYPE_DICTIONARY or other == option:
			continue
		for theirs in _flags_asked(other.get("requires", {})):
			if theirs["flag"] == str(test["flag"]) and theirs["is"] != int(test["is"]):
				return true
	return false


#FUNCTION: Every flag the document sets, by name
#Notes: A flag is set by a space's action or by a conversation entry's, the
#	converter writing the mark on the line the source's own script ran on. A
#	conversation's entries are records rather than spaces until the game reads
#	the module, so both kinds are looked at here.
func _flags_set_in(doc) -> Dictionary:
	var marks = {}
	for region in doc.get("regions", []):
		for location in region.get("locations", []):
			for space in location.get("spaces", []):
				if typeof(space) == TYPE_DICTIONARY:
					_mark(marks, space)
	for definition in _conversations(doc):
		if typeof(definition) != TYPE_DICTIONARY:
			continue
		for entry in definition.get("entries", []):
			if typeof(entry) == TYPE_DICTIONARY:
				_mark(marks, entry)
	return marks


#FUNCTION: One record's SetFlag actions, by each flag's name, into `marks`
func _mark(marks, record) -> void:
	for action in _action_lists(record):
		if str(action.get("action", "")) != "SetFlag":
			continue
		var params = action.get("action_params", [])
		if typeof(params) == TYPE_ARRAY and params.size() == 2:
			marks[str(params[0])] = true


#FUNCTION: One definition by id, or null
func _definition(definitions, id: String):
	for definition in definitions:
		if typeof(definition) == TYPE_DICTIONARY and str(definition.get("id", "")) == id:
			return definition
	return null


#FUNCTION: The space a placement naming a definition is in
func _holder_of(holdings, id: String) -> String:
	for whose in _placements(holdings):
		if str(whose["placement"].get("id", "")) == id:
			return whose["place"]
	return ""


#FUNCTION: The placements naming a definition, wherever they are held
func _provisions_named(holdings, id: String) -> Array:
	var out = []
	for whose in _placements(holdings):
		if str(whose["placement"].get("id", "")) == id:
			out.append(whose["placement"])
	return out


#FUNCTION: Every container among the things a holder states, nesting included
#Params: provisions - the things a space states
#	definitions - the module's item definitions
#Returns: the placements that name a container definition: the space's own, and
#	the ones inside those
#Notes: Walked from the space's own records rather than from _placements, which
#	also collects what a person carries: the game offers what a space states and
#	what a container holds (Game._add_thing_options), and a container in
#	somebody's keeping is reachable by neither.
func _held_containers(provisions, definitions) -> Array:
	var out = []
	if typeof(provisions) != TYPE_ARRAY:
		return out
	for thing in provisions:
		if typeof(thing) != TYPE_DICTIONARY:
			continue
		var definition = _definition(definitions, str(thing.get("id", "")))
		if definition != null and definition.has("aspects") and \
				definition["aspects"].has("container"):
			out.append(thing)
		out.append_array(_held_containers(thing.get("contents", []), definitions))
	return out


#FUNCTION: Whether a definition's id is in the alphabet the item schema gives
func _is_safe_id(id: String) -> bool:
	if id == "":
		return false
	for i in range(id.length()):
		if ID_ALPHABET.find(id.substr(i, 1)) < 0:
			return false
	return true


#FUNCTION: Whether a person's id is the tag they were placed under
#Notes: Kept as the module writes it, because that is what the original's own
#	scripts look a person up by, so only the shape a tag has is checked here.
func _is_tag(id: String) -> bool:
	return id != "" and id.strip_edges() == id and id.find(" ") < 0


func _finish() -> void:
	if failures == 0:
		print("all checks passed")
	else:
		print("%d check(s) failed" % failures)
	OS.exit_code = failures


func _check(condition: bool, what: String) -> void:
	if condition:
		print("PASS  " + what)
	else:
		failures = failures + 1
		print("FAIL  " + what)
