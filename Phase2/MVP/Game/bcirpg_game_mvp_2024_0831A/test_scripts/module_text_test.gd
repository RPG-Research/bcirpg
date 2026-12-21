#MODULE TEXT TEST:
#	Headless test for the two things this game says in a module's own words:
#	filling in the tokens a module names the character with, and naming the
#	people a module placed in a space from the records it states.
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
#	    space that states nobody, or states nothing at all, is told apart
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
	var definitions = {"nw_gypmale": {"id": "nw_gypmale"}}
	_check(ModuleText.space_text(prose, [trinculo, alonso], definitions) ==
		"You are in the ship.\nBelow decks, at night.\nHere: Trinculo.\n" +
		"King Alonso is here, and has nothing to say.\nWays on: the beach.",
		"the people in a space are named from the records, before the ways on")

	var by_blueprint = {"p1d10sebastian": {"id": "p1d10sebastian",
		"name": {"default": "Sebastian"}, "conversation": "p1d10seb_dialog1"}}
	_check(ModuleText.space_text(prose, [{"id": "p1D10Sebastian", "creature": "p1d10sebastian"}],
		by_blueprint).find("Here: Sebastian.") >= 0,
		"a person put in a space by their blueprint is named, and spoken to, by the definition")

	_check(ModuleText.space_text(prose, [], definitions).find("Nobody is here.") >= 0,
		"a space that says nobody is here says it")
	_check(ModuleText.space_text(prose, [{"id": "nw_seagullwalk", "creature": "nw_seagullwalk"}],
		definitions).find("Something is here.") >= 0,
		"and a space holding only someone the module never named says something is")

	var two_silent = [alonso, {"id": "SAILOR", "creature": "nw_humsailor", "name": "Sailor"}]
	_check(ModuleText.space_text(prose, two_silent, definitions).find(
		"King Alonso and Sailor are here, and have nothing to say.") >= 0,
		"people with nothing to say are named, and left at that")

	_check(ModuleText.space_text("You are in the woods.", [trinculo], definitions) ==
		"You are in the woods.\nHere: Trinculo.",
		"with no way on, the people are said after the prose the module wrote")
	_check(ModuleText.space_text(prose, null, definitions) == prose,
		"a space that says nothing about who is here says exactly what it wrote")
	_check(ModuleText.here_lines(null, definitions).empty(), "and gives no lines to build from")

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
