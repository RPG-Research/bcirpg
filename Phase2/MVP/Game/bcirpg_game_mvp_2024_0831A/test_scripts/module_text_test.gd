#MODULE TEXT TEST:
#	Headless test for what this game says in a module's own words: filling in
#	the tokens a module names the character with, and naming the people and the
#	things a module placed in a space from the records it states.
#	A converted module carries the original's tokens through as written - the
#	Tempest module says "Hello <FullName>!" and "against so potent a <class>" -
#	and what a player should read is the name of the character they made.
#	What it checks:
#	  * each token this game knows is replaced by the character's own
#	  * a name of one word answers to both name parts, so neither comes out
#	    empty for a character called "Ariel"
#	  * a character with no name, or none to be a class, has the token left for
#	    the author to see rather than blanked out in the middle of a line
#	  * a token from another format is left as written, so a module loses
#	    nothing to a sweep that does not know its words
#	  * a "<" with no ">" is text, not a token, and a line with no "<" is not
#	    touched at all
#	  * who is here is built from the records the module states rather than read
#	    out of its prose: the names go where the converter's own words went, a
#	    person is named by the placement and then by their blueprint, and a
#	    space that states nobody says nothing about anybody, the same as one that
#	    states nothing at all
#	  * a person the module shows as a kind rather than by name - "a seagull",
#	    the word the converter's table gives a stock creature an area never
#	    named - is named the same way, and a line that begins with one begins as
#	    a sentence does
#	  * what is here the same way: every thing the space holds is listed by the
#	    module's name for it, and by the id of the definition it was placed from
#	    where the module has no name for it
#	  * and which of those things can be asked to do something: one the module
#	    wrote replies for is offered - with the verbs it has, looking first and
#	    then its own uses in the order it states them - one it wrote nothing
#	    about is prose and nothing more, two placed from one definition are
#	    offered once, and the words shown are the definition's own, a use's with
#	    the thing's name put where the module left it
#	  * a use is a verb by what it is and not by what it says: a module may state
#	    one and write no words for it - a converted module's verbs are the boxes
#	    the original ticked rather than the author's prose - so one is offered all
#	    the same, and the words a screen with none of the module's shows are the
#	    game's own to give (Game.show_verb)
#	  * what a container holds is read when it is opened, by the definition an
#	    option names and wherever the record lies: a container inside a container
#	    is found the way the one holding it was, and one holding nothing, one the
#	    holder does not state and a holder that states nothing all read as nothing
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    -s res://test_scripts/module_text_test.gd
#	Exits non-zero on failure.

extends MainLoop

const ModuleText = preload("res://gamePlay/ModuleText.gd")
const CharacterTemplate = preload("res://globalScripts/playerCharacterTemplate.gd")

var failures = 0


func _initialize() -> void:
	_run()


func _iteration(_delta: float) -> bool:
	return true


func _run() -> void:
	print("--- module text test ---")

	#A character as the editor makes one: a display name and a profession.
	var cady = CharacterTemplate.new()
	cady.name = "C. Conrad Cady"
	cady.profession = "Fool"

	_check(ModuleText.fill("Hello <FullName>!", cady) == "Hello C. Conrad Cady!",
		"<FullName> is the whole name")
	_check(ModuleText.fill("Greetings <FirstName>!", cady) == "Greetings C.!",
		"<FirstName> is the first word of it")
	_check(ModuleText.fill("What? <LastName> you...", cady) == "What? Conrad Cady you...",
		"<LastName> is the rest of it")
	_check(ModuleText.fill("so potent a <class>", cady) == "so potent a Fool",
		"<class> is the character's profession")

	#The original's own lines, which is what this is for.
	_check(ModuleText.fill("It is me, <FullName>! And you, <FirstName>, are <class>.",
			cady) == "It is me, C. Conrad Cady! And you, C., are Fool.",
		"every token in one line is filled")

	#One word is its own surname: neither name token comes out empty.
	var ariel = CharacterTemplate.new()
	ariel.name = "Ariel"
	ariel.profession = "Spirit"
	_check(ModuleText.fill("<FirstName> and <LastName>", ariel) == "Ariel and Ariel",
		"a one-word name answers to both name parts")

	#Nothing to say the token with: the token stands, so the gap is visible.
	var bare = CharacterTemplate.new()
	_check(ModuleText.fill("Hello <FullName>!", bare) == "Hello <FullName>!",
		"a character with no name leaves the name token as written")
	_check(ModuleText.fill("a potent <class>", bare) == "a potent <class>",
		"a character with no profession leaves the class token as written")
	_check(ModuleText.fill("a potent <class>", ariel) == "a potent Spirit",
		"and the template's own 'NA' profession counts as none")
	var named = CharacterTemplate.new()
	named.name = "Trinculo"
	named.profession = "NA"
	_check(ModuleText.fill("<class>", named) == "<class>",
		"a profession of NA is not a class to name")

	#Another format's token, and text that only looks like a token.
	_check(ModuleText.fill("Hello <PlayerName>!", cady) == "Hello <PlayerName>!",
		"a token this game does not know is left as written")
	_check(ModuleText.fill("Hello <fullname>!", cady) == "Hello C. Conrad Cady!",
		"a token is matched whatever its case")
	_check(ModuleText.fill("The sign says <keep left", cady) == "The sign says <keep left",
		"a '<' with no '>' after it is left alone")
	_check(ModuleText.fill("An empty <> token", cady) == "An empty <> token",
		"an empty <> is left as written")
	_check(ModuleText.fill("Nothing to fill here.", cady) == "Nothing to fill here.",
		"a line with no tokens is not touched")
	_check(ModuleText.fill("<FullName>", null) == "<FullName>",
		"a line with no character listening is left as written")

	#Who stands in a space is built from the records the module states, so a
	#name stays true after someone has moved and the fact is written once: the
	#module records the people it placed rather than writing a sentence about
	#them (ScriptsAndState.md, piece 2).
	var prose = "You are in the ship.\nBelow decks, at night.\nWays on: the beach."
	var trinculo = {"id": "TRINCULO", "creature": "nw_gypmale", "name": "Trinculo",
		"conversation": "p1_g1_tut2_trink"}
	var alonso = {"id": "KingAlonso", "creature": "nw_noblmale", "name": "King Alonso"}
	var people = {"nw_gypmale": {"id": "nw_gypmale"}}
	_check(ModuleText.space_text(prose, [trinculo, alonso], null, people, {}) ==
		"You are in the ship.\nBelow decks, at night.\nHere: Trinculo.\n" +
		"King Alonso is here, and has nothing to say.\nWays on: the beach.",
		"the people in a space are named from the records, before the ways on")

	var by_blueprint = {"p1d10sebastian": {"id": "p1d10sebastian",
		"name": {"default": "Sebastian"}, "conversation": "p1d10seb_dialog1"}}
	var placed_by_blueprint = ModuleText.space_text(prose,
		[{"id": "p1D10Sebastian", "creature": "p1d10sebastian"}], null, by_blueprint, {})
	_check(placed_by_blueprint.find("Here: Sebastian.") >= 0,
		"a person put in a space by their blueprint is named, and spoken to, by the definition")

	_check(ModuleText.space_text(prose, [], null, people, {}) == prose,
		"a space whose records say it holds nobody says nothing about anybody")
	_check(ModuleText.space_text(prose, null, null, people, {}) == prose,
		"which reads the same as a space that states nothing about who is here at all")
	_check(ModuleText.space_text(prose, [{"id": "nw_seagullwalk", "creature": "nw_seagullwalk"}],
		null, people, {}).find("Something is here.") >= 0,
		"and a space holding only someone the module never named says something is")

	var two_silent = [alonso, {"id": "SAILOR", "creature": "nw_humsailor", "name": "Sailor"}]
	_check(ModuleText.space_text(prose, two_silent, null, people, {}).find(
		"King Alonso and Sailor are here, and have nothing to say.") >= 0,
		"people with nothing to say are named, and left at that")

	#What the converter names a stock creature is a kind rather than a person's
	#own name, so the line the composer starts with one is a sentence and begins
	#with a capital - while a name that already has one is left exactly as it
	#stands (nwn_to_module.py NAMES, ScriptsAndState.md §2).
	var kinds = {"nw_seagullwalk": {"id": "nw_seagullwalk", "name": {"default": "a seagull"}},
		"nw_humsailor": {"id": "nw_humsailor", "name": {"default": "a sailor"},
			"conversation": "p1i3conv_trnculo"}}
	var gull = {"id": "nw_seagullwalk", "creature": "nw_seagullwalk"}
	_check(ModuleText.here_lines([gull], kinds) ==
		["A seagull is here, and has nothing to say."],
		"a person the module shows as a kind is named by their definition, in a sentence that begins as one")
	_check(ModuleText.here_lines([gull, {"id": "SAILOR", "creature": "nw_humsailor"}], kinds) ==
		["Here: a sailor.", "A seagull is here, and has nothing to say."],
		"and a kind that can be spoken to is named the way any other person is")

	#What the source says a person is, where that is more than a name: NWN draws a
	#creature and never says what it is, so the one thing the author chose that a
	#player would have seen is written on the record and said here (nwn_to_module.py
	#APPEARANCES, ModuleSchemas.md §4).
	var katana = {"id": "plotMirror", "creature": "nw_comfemale", "name": "Katana",
		"conversation": "fixed_katana", "appearance": "a black panther"}
	_check(ModuleText.here_lines([katana], kinds) == ["Here: Katana, a black panther."],
		"a person whose record says what they are is named, and then what they are")
	var stray = {"id": "stray", "creature": "nw_comfemale", "appearance": "a black panther"}
	_check(ModuleText.here_lines([stray], kinds) ==
		["A black panther is here, and has nothing to say."],
		"and where the record names them nothing, what they are is all the room has to go on")

	#What a space holds is said the same way and from the same kind of records:
	#the module places things rather than writing them into its prose, and a
	#thing it has no name for is shown by the id of the definition it was placed
	#from, so a room is never bare of something a player could be shown
	#(ScriptsAndState.md, piece 5).
	var things = {"sebastianskey": {"id": "sebastianskey", "name": {"default": "Sebastian's Key"}},
		"jailchest": {"id": "jailchest"}, "nw_it_gem012": {"id": "nw_it_gem012"}}
	var key = {"id": "sebastianskey"}
	var chest = {"id": "jailchest", "contents": [{"id": "nw_it_gem012"}]}
	_check(ModuleText.what_lines([key], things) == ["You can see: Sebastian's Key."],
		"a thing with a name in the module is shown by it")
	_check(ModuleText.what_lines([chest], things) == ["You can see: jailchest."],
		"a thing the module has no name for is shown by its id, and what it holds is its own business")

	#What a container holds is read when it is opened rather than when the room is
	#	shown: the contents are the placement's, found by the definition an option
	#	names, and a container inside a container is found the way the one holding
	#	it was (ScriptsAndState.md §5, Game.show_contents).
	var nested = {"id": "satchel",
		"contents": [{"id": "jailchest", "contents": [{"id": "nw_it_gem012"}]}]}
	_check(_same(ModuleText.holds_of([chest], "jailchest"), [{"id": "nw_it_gem012"}]),
		"opening a container reads what the record of it holds")
	_check(ModuleText.holds_of([chest], "dinnerchest").empty() and
			ModuleText.holds_of([{"id": "barrel"}], "barrel").empty() and
			ModuleText.holds_of(null, "jailchest").empty(),
		"and a container holding nothing, one the holder does not state, and a holder that states nothing all read as nothing")
	_check(_same(ModuleText.holds_of([nested], "jailchest"), [{"id": "nw_it_gem012"}]),
		"a container inside one is found the way the one holding it was")

	#A thing earns an option of its own only when the module wrote it something
	#	to answer with that the room's own text does not say: what a space holds is
	#	one line, and for a thing with nothing behind it that line is the whole of
	#	it (ScriptsAndState.md §5).
	var described = {
		"dinnerchest": {"id": "dinnerchest", "name": {"default": "a chest"},
			"description": {"default": "You examine the chest and notice that it is locked with a golden lock that looks like a heart."}},
		"jailchest": {"id": "jailchest"}}
	_check(ModuleText.examine_text("dinnerchest", described) ==
		"You examine the chest and notice that it is locked with a golden lock that looks like a heart.",
		"what a thing says when it is looked at is the description the module wrote for it")
	_check(ModuleText.examine_text("jailchest", described).empty(),
		"a definition the module wrote no description for says nothing")
	_check(ModuleText.examine_text("nw_it_gem012", described).empty() and
			ModuleText.examine_text("dinnerchest", {}).empty(),
		"as does one this module does not hold, and every one of a module that holds none")

	var listed = ModuleText.doable([{"id": "dinnerchest"}, {"id": "jailchest"}], described)
	_check(listed.size() == 1 and listed[0]["id"] == "dinnerchest",
		"only the things with replies behind them are offered")
	_check(listed[0]["name"] == "a chest",
		"offered by the name the room's own line uses for them")
	_check(ModuleText.doable([{"id": "dinnerchest"}, chest, {"id": "dinnerchest"}],
			described).size() == 1,
		"and two things placed from one definition are offered once, the replies being its own")
	_check(ModuleText.doable([{"id": "jailchest"}, key], things).empty(),
		"a thing with nothing said about it is prose in the room's text and no more")
	_check(ModuleText.doable([{"id": "blank"}],
			{"blank": {"id": "blank", "description": {"default": "   "}}}).empty(),
		"a description with nothing in it is not words to show")
	_check(ModuleText.doable(null, things).empty(),
		"and a space that states nothing has nothing to offer")

	#A thing's verbs are what its definition answers with: looking at it where the
	#	module wrote a description, and a use for each other thing it can be asked
	#	to do, each use carrying the words it answers with and the thing's name
	#	written into them as {Name} (ItemSchemas.md §8, ScriptsAndState.md §5).
	var replying = {
		"dinnerchest": described["dinnerchest"],
		"barrel": {"id": "barrel", "name": {"default": "barrel"},
			"uses": [
				{"id": "search", "description": {"success": {"default": "You rummage in the {Name}."}}},
				{"id": "break", "description": {"success": {"default": "You break the {Name} open."}}}]},
		"lantern": {"id": "lantern", "name": {"default": "a lantern"},
			"uses": [{"id": "light", "description": {"failure": {"default": "It will not catch."}}}]},
		"hatch": {"id": "hatch", "name": {"default": "a hatch"},
			"uses": [{"id": "open"}]},
		"keyed": {"id": "keyed",
			"uses": [{"id": "turn", "description": {"success": {"default": "The {Name} turns."}}}]}}

	_check(ModuleText.use_text("barrel", "search", replying) == "You rummage in the barrel.",
		"a use answers with the module's own words, the thing's name put where it wrote {Name}")
	_check(ModuleText.use_text("keyed", "turn", replying) == "The keyed turns.",
		"and a thing the module never named is called by the id of the definition it was placed from")
	_check(ModuleText.use_text("lantern", "light", replying).empty(),
		"a use with no success message answers with nothing")
	_check(ModuleText.use_text("barrel", "drink", replying).empty() and
			ModuleText.use_text("jailchest", "search", replying).empty(),
		"as does a use the definition does not state, and every use of a thing that states none")

	#A list of records is compared as text: in Godot 3 two Dictionaries are equal
	#	only by reference, so == would be false for two that read the same.
	_check(_same(ModuleText.uses_of("barrel", replying),
			[{"id": "search", "label": "Search"}, {"id": "break", "label": "Break"}]),
		"a thing's uses are its verbs, in the order it states them, each named by its own word")
	_check(_same(ModuleText.uses_of("lantern", replying),
			[{"id": "light", "label": "Light"}]),
		"a use whose only message is the one this game cannot reach is still a verb: a use is offered by what it is and not by what it says")
	_check(_same(ModuleText.uses_of("hatch", replying), [{"id": "open", "label": "Open"}]) and
			ModuleText.use_text("hatch", "open", replying).empty(),
		"and so is one the module states with no words at all, which is what a converted module carries for the original's boxes: the verb, and no prose")
	_check(_same(ModuleText.verbs_of("hatch", replying), [{"id": "open", "label": "Open"}]),
		"the one verb being the whole of such a thing's, so a room offers it as the one thing it can be asked to do")
	_check(_same(ModuleText.verbs_of("barrel", replying), ModuleText.uses_of("barrel", replying)),
		"a thing the module wrote no description for is looked at no way at all, having no words to be looked at with")
	_check(_same(ModuleText.verbs_of("dinnerchest", described),
			[{"id": "examine", "label": "Examine"}]),
		"and a thing it wrote a description for can be looked at, which is its one verb")
	_check(ModuleText.verbs_of("nw_it_gem012", described).empty(),
		"a thing the module wrote nothing about has no verbs, so the room offers nothing for it")

	_check(ModuleText.space_text("You are in the hall.", null, [chest, key], people, things) ==
		"You are in the hall.\nYou can see: jailchest and Sebastian's Key.",
		"the things in a space are listed, in the order the module placed them")
	_check(ModuleText.space_text("You are in the ship.", [trinculo], [chest], people, things) ==
		"You are in the ship.\nHere: Trinculo.\nYou can see: jailchest.",
		"and after the people, since a person is not a thing")

	_check(ModuleText.space_text(prose, null, null, people, things) == prose,
		"a space that says nothing about what it holds says exactly what it wrote")
	_check(ModuleText.space_text(prose, null, [], people, things) == prose,
		"and one that states an empty list is the same, as every hand-written space is")
	_check(ModuleText.what_lines(null, things).empty(), "and gives no lines to build from")

	_check(ModuleText.space_text(prose, null, [{"id": "nw_it_gem012"}], people, {}) ==
		"You are in the ship.\nBelow decks, at night.\nYou can see: nw_it_gem012.\nWays on: the beach.",
		"a module holding no definitions for its things still has them read out by id")

	_check(ModuleText.space_text("You are in the woods.", [trinculo], null, people, {}) ==
		"You are in the woods.\nHere: Trinculo.",
		"with no way on, the people are said after the prose the module wrote")
	_check(ModuleText.space_text(prose, null, null, people, {}) == prose,
		"a space that says nothing about who is here says exactly what it wrote")
	_check(ModuleText.here_lines(null, people).empty(), "and gives no lines to build from")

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


# Two lists of records, as the same words: in Godot 3 two Dictionaries are equal
# only when they are the same object, so comparing a list of them with == is
# false for two that read alike. Sorted, so the order the keys were written in
# is not what is being compared.
func _same(a, b) -> bool:
	return JSON.print(a, "", true) == JSON.print(b, "", true)
