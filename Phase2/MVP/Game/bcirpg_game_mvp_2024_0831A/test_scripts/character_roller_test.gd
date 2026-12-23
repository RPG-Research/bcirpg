#CHARACTER ROLLER TEST:
#	Headless test for dealing a system's fixed pool: the generation rule OpenD6
#	states, which no sheet can roll row by row (eighteen dice for six attributes,
#	no attribute below 1D or above 5D, and every die of the pool spent).
#	Dice cannot be seeded from outside the roller, so what is checked is the
#	property the pool promises rather than any one deal: the same questions are
#	asked of every deal, many times over, and the set of them is checked for being
#	a deal rather than an even split. What a system's pool is, is data and is
#	checked where the library is read (character_editor_test).
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    -s res://test_scripts/character_roller_test.gd
#	Exits non-zero on failure.

extends MainLoop

#Loaded by path rather than by its class name: Godot keeps the global script
#	classes in project.godot, and the list is written when the editor scans the
#	project, so a class_name added since the last scan is not in it yet.
const Roller_Source := preload("res://globalScripts/Character_Roller.gd")

#How many deals the questions are asked over: enough that a row that never moved,
#	or an end of the range never reached, would be seen.
const DEALS = 400

var failures = 0


func _initialize() -> void:
	print("--- character roller test ---")
	var roller = Roller_Source.new()

	#The pool OpenD6 states, dealt across the six attributes the way the sheet
	#	deals it.
	var od6 = {"dice": 18, "floor": 1, "ceiling": 5}
	var placed_all = true
	var within = true
	var seen_per_row = []
	for row in range(6):
		seen_per_row.append({})
	for deal in range(DEALS):
		var dealt = roller.deal_pool(od6, 6)
		var total = 0
		for row in range(dealt.size()):
			total = total + dealt[row]
			seen_per_row[row][dealt[row]] = true
			if dealt[row] < 1 or dealt[row] > 5:
				within = false
		if dealt.size() != 6 or total != 18:
			placed_all = false
	_check(placed_all,
		"every deal puts six values on the sheet and spends all eighteen dice of the pool")
	_check(within, "with no attribute below its 1D floor or above its 5D cap")

	#A deal is not an even split: the dice are scattered, so over many deals every
	#	attribute takes more than one value and both ends of the range are reached.
	var every_row_moved = true
	var reached_floor = false
	var reached_cap = false
	for row in range(6):
		if seen_per_row[row].size() < 2:
			every_row_moved = false
		if seen_per_row[row].has(1):
			reached_floor = true
		if seen_per_row[row].has(5):
			reached_cap = true
	_check(every_row_moved,
		"and every attribute takes more than one value over many deals: what is dealt is not shared out evenly")
	_check(reached_floor and reached_cap,
		"with attributes dealt as little as 1D and as much as the 5D cap")

	#The pools a sheet exactly fills, and the ones it cannot take. A pool that
	#	does not fit is refused rather than clamped: clamping would spend only some
	#	of the dice the system hands out.
	_check(_counts(roller.deal_pool({"dice": 6, "floor": 1, "ceiling": 5}, 6)) == "1,1,1,1,1,1",
		"a pool of exactly the floor for every row is dealt, and every row is left at the floor")
	_check(_counts(roller.deal_pool({"dice": 30, "floor": 1, "ceiling": 5}, 6)) == "5,5,5,5,5,5",
		"and a pool of exactly the cap for every row fills the whole sheet")
	_check(roller.deal_pool({"dice": 5, "floor": 1, "ceiling": 5}, 6).empty(),
		"a pool too small to give every row its floor is refused")
	_check(roller.deal_pool({"dice": 31, "floor": 1, "ceiling": 5}, 6).empty(),
		"and so is one more than the sheet can hold")
	_check(roller.deal_pool(od6, 0).empty(),
		"a pool with no row to deal it across is refused")
	#Untrained is a floor of zero, which a system with skills would state: the
	#	floor is the pool's, not the roller's idea of a value.
	_check(_counts(roller.deal_pool({"dice": 0, "floor": 0, "ceiling": 3}, 6)) == "0,0,0,0,0,0",
		"a pool of nothing leaves every row at a floor of zero")
	_check(_counts(roller.deal_pool({"dice": 3, "floor": 0, "ceiling": 3}, 1)) == "3",
		"and a floor of zero does not stop a row from being filled")

	#A pool that only just fits rather than a roomy one: twelve dice into three
	#	rows caps at five each, so every die has to find room and a deal that
	#	clamped, or one that stopped early, would come up short.
	var tight_ok = true
	for deal in range(DEALS):
		var dealt = roller.deal_pool({"dice": 12, "floor": 1, "ceiling": 5}, 3)
		var total = 0
		for row in range(dealt.size()):
			total = total + dealt[row]
			if dealt[row] < 1 or dealt[row] > 5:
				tight_ok = false
		if dealt.size() != 3 or total != 12:
			tight_ok = false
	_check(tight_ok,
		"a pool that only just fits is dealt in full every time, with no row over its cap")

	#What a table does with the dice next: each row's dice are rolled into one
	#	number, and that number is one that many d6 could have come to (n to 6n).
	#	Like the dealing, the property is what is checked rather than one result,
	#	since dice cannot be seeded from outside.
	var rolled_ok = true
	var seen_total = []
	for row in range(6):
		seen_total.append({})
	for deal in range(DEALS):
		var dealt = roller.deal_pool(od6, 6)
		var totals = roller.roll_totals(dealt, 6)
		if totals.size() != 6:
			rolled_ok = false
			continue
		for row in range(6):
			seen_total[row][totals[row]] = true
			if totals[row] < dealt[row] or totals[row] > dealt[row] * 6:
				rolled_ok = false
	_check(rolled_ok,
		"and the dice each row was dealt roll into a number those dice could have come to")

	#A roll is not a formula: over many deals every row takes more than one number.
	var every_row_rolled = true
	for row in range(6):
		if seen_total[row].size() < 2:
			every_row_rolled = false
	_check(every_row_rolled,
		"with every attribute coming to more than one number over many rolls")

	#A pool the library states no die for has nothing this game can roll with, and
	#	one face is not a die: both are refused rather than rolled as something the
	#	system never handed out.
	_check(roller.roll_totals([2, 3], 6).size() == 2 and
		roller.roll_totals([1, 1, 1, 1, 1, 1], 6).size() == 6,
		"a deal rolls one number per row, however many rows it was dealt across")
	_check(roller.roll_totals([2, 3], 0).empty() and roller.roll_totals([2, 3], 1).empty(),
		"and a die the pool does not state, or one with a single face, is refused rather than rolled")
	var one_die = int(roller.roll_totals([1], 6)[0])
	_check(one_die >= 1 and one_die <= 6,
		"a row dealt one die rolls one to six")

	print("--- " + str(failures) + " failures ---")
	OS.exit_code = failures


func _iteration(_delta: float) -> bool:
	return true


#A deal as a reader sees it: one count per row, in row order. Godot 4 could
#	compare the arrays; a test that says what it compared is clearer either way.
func _counts(dealt: Array) -> String:
	var parts = PoolStringArray()
	for count in dealt:
		parts.append(str(count))
	return parts.join(",")


func _check(condition: bool, what: String) -> void:
	if condition:
		print("PASS  " + what)
	else:
		failures = failures + 1
		print("FAIL  " + what)
