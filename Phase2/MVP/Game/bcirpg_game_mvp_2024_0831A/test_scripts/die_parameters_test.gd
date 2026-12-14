#DIE PARAMETERS TEST:
#	Headless test for how the die roller reads a module's die parameters
#	(TestDieRollAction's, in Documentation/ModuleSchemas.md §2). A module's
#	parameters arrive as plain data, so the roller has to read them without
#	trusting them: this checks the forms an author may write, that junk in the
#	list is skipped instead of aborting the load, and that loading again replaces
#	the dice rather than adding to them.
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    -s res://test_scripts/die_parameters_test.gd
#	Exits non-zero on failure.

extends MainLoop

const DEMO_MODULE_DICE = ["4", "6"]
const VALID_FACES = [4, 6, 8, 10, 12, 20]

var failures = 0


func _initialize() -> void:
	print("--- die parameters test ---")

	#The forms a module author may write, all of which name the same dice.
	_check_faces(["4", "6"], [4, 6], "the demo module's own params (\"4\", \"6\")")
	_check_faces([4, 6], [4, 6], "numbers rather than text (4, 6)")
	_check_faces(["D6"], [6], "the sheet notation (\"D6\")")
	_check_faces(["1D6"], [6], "the sheet notation with a count (\"1D6\")")
	_check_faces(["1D6+2"], [6], "and the notation with a modifier (\"1D6+2\")")
	_check_faces(["1d20"], [20], "lower case, with spaces (\" 1d20 \")")

	#Two d10s are a percentile roll, however they are written.
	_check(DieManager.new([10, 10], 0.5).isPercentageRoll,
		"two d10s as numbers are a percentile roll")
	_check(DieManager.new(["1D10", "1D10"], 0.5).isPercentageRoll,
		"two d10s in notation are a percentile roll too")
	_check(not DieManager.new(["4", "6"], 0.5).isPercentageRoll,
		"a d4 and a d6 are not a percentile roll")

	#Junk is skipped, and the dice around it still load. Before this was checked,
	#a dictionary in the list raised and left the roll with the dice it had
	#reached, and "1D6" was read as 16 and so dropped.
	var junk = [{"value": "item1"}, null, [10], "", "D", "banana", 7, -4]
	for elem in junk:
		_check_faces([elem, "6"], [6], "a param that names no die is skipped (" + str(elem) + ")")

	#Loading is replacing, not adding.
	var roller = DieManager.new(["4"], 0.5)
	roller.setDieManager(["6", "8"], 0.5)
	_check(_faces(roller) == [6, 8],
		"setting dice again replaces them rather than adding a second set")
	_check(not roller.isPercentageRoll,
		"and the percentile flag follows the dice that are loaded now")

	#The dice a loaded roller will actually roll.
	var percentile = DieManager.new(["10", "10"], 0.5)
	var result = percentile.rollDice()
	_check(result[0].size() == 2 and result[1] >= 0.0 and result[1] <= 0.99,
		"a percentile roll rolls both d10s into a percentage below 100")
	var straight = DieManager.new(["4"], 0.5)
	var straight_result = straight.rollDice()
	_check(straight_result[0].size() == 1 and straight_result[0][0] >= 1 and straight_result[0][0] <= 4,
		"and a d4 rolls a value a d4 can show")

	print("--- " + str(failures) + " failures ---")
	OS.exit_code = failures


func _faces(roller) -> Array:
	var faces = []
	for die in roller.diceUsed:
		faces.append(die.numFaces)
	return faces


func _check_faces(params: Array, expected: Array, what: String) -> void:
	_check(_faces(DieManager.new(params, 0.5)) == expected, what + " rolls " + str(expected))


func _iteration(_delta: float) -> bool:
	return true


func _check(condition: bool, what: String) -> void:
	if condition:
		print("PASS  " + what)
	else:
		failures = failures + 1
		print("FAIL  " + what)
