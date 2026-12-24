#SHIPPED MODULES TEST:
#	Headless test that every module the game ships can be read, opened and
#	navigated. The game's own reader is the judge (ModuleDocument), so a module
#	that would half-load or leave a player in a dead end fails here rather than
#	at the load screen.
#	What it checks, per module in res://modules:
#	  * the document reads, and names itself the same as its file - the schema
#	    says the name the document claims and the name it is written under
#	    cannot drift apart
#	  * it builds at least one region, and at least one space is marked start,
#	    so the module can open
#	  * space ids are unique across the whole module, because ModuleDocument
#	    keeps one ids set for the document rather than one per location
#	  * every option's goto names a space that exists; a conversation reply that
#	    ends the talk instead lands on the loader's leave token, which is the way
#	    out rather than a space
#	  * every ChangeLocation names a region, a location and a space that exist,
#	    which is what manoeuvring between locations depends on
#	A goto that crosses locations is counted and printed: the document rules
#	allow it, and the game resolves it against the whole module, moving the
#	player to the destination location (Game.change_node) exactly as a
#	ChangeLocation action would. A module may still travel through a space whose
#	own ChangeLocation does it, which is why every one of those is checked too.
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    -s res://test_scripts/shipped_modules_test.gd
#	Exits non-zero on failure.

extends MainLoop

const ModuleDocument = preload("res://gamePlay/ModuleDocument.gd")
const ModuleLocations = preload("res://gamePlay/ModuleLocations.gd")


var failures = 0


func _initialize() -> void:
	_run()


func _iteration(_delta: float) -> bool:
	return true


func _run() -> void:
	print("--- shipped modules test ---")

	var paths = ModuleLocations.module_files(ModuleLocations.SHIPPED_DIR)
	_check(paths.size() > 0, "the game ships at least one module")

	for path in paths:
		_check_module(path)

	if failures == 0:
		print("all checks passed")
	else:
		print("%d check(s) failed" % failures)
	OS.exit_code = failures


#FUNCTION: Check one module document
#Params: the module's path
#Returns: Nothing; failures are counted and printed
#Notes: One module's problems never stop the next module being checked, so a
#	single broken document reports all of its own faults in one run.
func _check_module(path: String) -> void:
	var file_name = path.get_file().get_basename()

	var read = ModuleDocument.load_path(path)
	_check(read.ok, "%s reads" % file_name)
	if not read.ok:
		for problem in read.errors:
			print("        " + str(problem))
		return

	_check(ModuleLocations.module_id(read.doc, path) == file_name,
		"%s names itself as its file does" % file_name)

	var regions = ModuleDocument.build_regions(read.doc)
	_check(regions.size() > 0, "%s builds a region" % file_name)

	#One pass to gather what the second pass resolves against: the game checks
	#every space before any goto, so an option may name a space defined later.
	var ids = {}
	var holder = {}
	var locations = 0
	var spaces = 0
	var starts = 0
	var duplicate_ids = 0
	var gotos = []
	var change_targets = []
	# A reply that ends the talk is the loader's leave token rather than a space:
	# it is the way out of a conversation, and only an entry space may offer it.
	var leaves = 0
	var stray_leaves = 0

	for region in regions:
		for location in region.contained_subLocations:
			locations += 1
			var place = "%s / %s" % [region.locale_name, location.locale_name]
			for space in location.contained_subLocations:
				spaces += 1
				if ids.has(space.locale_name):
					duplicate_ids += 1
				ids[space.locale_name] = true
				holder[space.locale_name] = place
				if space.is_starting_locale:
					starts += 1
				for destination in space.destinations_array:
					if destination == ModuleDocument.LEAVE_TALK_TOKEN:
						leaves += 1
						if str(space.conversation) == "":
							stray_leaves += 1
						continue
					gotos.append({"from": place, "goto": destination})
				if space.locale_action == "ChangeLocation":
					change_targets.append({"from": place, "params": space.locale_action_params})

	_check(duplicate_ids == 0,
		"%s has %d space ids, all unique across the module" % [file_name, spaces])
	_check(starts > 0, "%s marks a start space, so it can open" % file_name)

	var unknown_gotos = 0
	var crossing = 0
	for entry in gotos:
		if not ids.has(entry["goto"]):
			unknown_gotos += 1
		elif holder[entry["goto"]] != entry["from"]:
			crossing += 1
	_check(unknown_gotos == 0,
		"%s resolves every goto (%d options)" % [file_name, gotos.size()])
	_check(stray_leaves == 0,
		"%s offers the talk's way out only from a conversation entry (%d)" % [file_name, leaves])

	#Manoeuvring: each ChangeLocation must name a place that exists, or the game
	#reports a module error on screen instead of moving the player.
	var bad_changes = 0
	for entry in change_targets:
		var params = entry["params"]
		if params.size() != 3:
			bad_changes += 1
			continue
		var found = false
		for region in regions:
			if region.locale_name.to_upper() != str(params[0]).strip_edges(true, true).to_upper():
				continue
			for location in region.contained_subLocations:
				if location.locale_name.to_upper() != str(params[1]).strip_edges(true, true).to_upper():
					continue
				for space in location.contained_subLocations:
					if space.locale_name.to_upper() == str(params[2]).strip_edges(true, true).to_upper():
						found = true
		if not found:
			bad_changes += 1
	_check(bad_changes == 0,
		"%s resolves every ChangeLocation (%d of them)" % [file_name, change_targets.size()])

	print("        %s: %d location(s), %d space(s), %d option(s)%s" % [
		file_name, locations, spaces, gotos.size(),
		", %d crossing a location" % crossing if crossing > 0 else ""])


func _check(condition: bool, what: String) -> void:
	if condition:
		print("PASS  " + what)
	else:
		failures = failures + 1
		print("FAIL  " + what)
