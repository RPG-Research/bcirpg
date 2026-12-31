#TRAVEL TEST:
#	Headless test for a choice that leaves its location. An option's goto names
#	a space anywhere in the module; when that space is in another location, the
#	game carries the player there - sets the place, makes the destination
#	location's spaces the ones it addresses, and renders the destination - so a
#	way between locations is one choice, with no space in between holding the
#	ChangeLocation.
#	What it checks:
#	  * the loader keeps a goto as the document states it, whether the space it
#	    names is in this location or another one
#	  * a choice naming a space in another location of the same region moves the
#	    player, and the destination location's spaces are what the game addresses
#	  * a choice naming a space in another region moves the player the same way,
#	    and a choice in the new location leads home
#	  * a space whose own ChangeLocation moves the player still does, which is
#	    the hand-written way of travelling and what the older modules carry
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/travel_test.tscn
#	Exits non-zero on failure.

extends Node

const Game_Scene = preload("res://gamePlay/Game.tscn")
const ModuleDocument = preload("res://gamePlay/ModuleDocument.gd")
const CharacterDocument = preload("res://gamePlay/CharacterDocument.gd")
const CharacterTemplate = preload("res://globalScripts/playerCharacterTemplate.gd")

const DIR = "user://travel_test"
const MODULE_PATH = DIR + "/Travel_Test.json"

const CAMP_TEXT = "The camp. Ways on: the far shore, the island."
const FAR_TEXT = "The far shore, across the bay."
const ISLE_TEXT = "A shore of the isles, a sea away."

var failures = 0


func _ready() -> void:
	yield(get_tree(), "idle_frame")
	yield(_run(), "completed")
	get_tree().quit(failures)


func _run() -> void:
	print("--- travel test ---")
	var session = get_node("/root/GameCurrent")
	session.end_session()
	session.pending_module_path = ""
	session.pending_save_path = ""
	session.pending_genre = ""
	session.pending_character_path = ""

	var module_path = _write_module()
	var read = ModuleDocument.load_path(module_path)
	_check(read.ok, "a module whose choices leave their location reads, and validates")
	if not read.ok:
		print("      (" + PoolStringArray(read.errors).join("; ") + ")")
		_cleanup(module_path, "")
		return

	var regions = ModuleDocument.build_regions(read.doc)
	var camp = _space(regions, "camp")
	_check(str(camp.destinations_array) == str(["far_shore", "island_shore", "boat_ride"]),
		"a goto is kept as the document states it, wherever the space it names lives")

	# -- the play: a choice into another location of the region
	var character_path = _write_character("Travel Probe")
	session.begin_new_game(module_path, character_path)
	var game = yield(_start_game(session), "completed")
	_check(str(game.current_space.locale_name) == "camp",
		"a new game opens on the start, in the camp")

	_press(game, "Cross the bay")
	yield(get_tree(), "idle_frame")
	_check(str(game.current_location.locale_name) == "The Far Shore" and
		str(game.current_space.locale_name) == "far_shore" and
		_text_of(game) == FAR_TEXT,
		"a choice naming a space in another location moves the player there")
	_check(game.nodeArray.size() == 1 and
		str(game.nodeArray[0].locale_name) == "far_shore",
		"and the destination location's spaces are the ones the game addresses")

	# -- and a choice in the new location leads home the same way
	_press(game, "Take the boat back")
	yield(get_tree(), "idle_frame")
	_check(str(game.current_location.locale_name) == "The Camp" and
		str(game.current_space.locale_name) == "camp",
		"a choice in the new location carries the player home again")

	# -- another region is no different
	_press(game, "Sail to the island")
	yield(get_tree(), "idle_frame")
	_check(str(game.current_region.locale_name) == "The Isles" and
		str(game.current_location.locale_name) == "The Isle" and
		str(game.current_space.locale_name) == "island_shore" and
		_text_of(game) == ISLE_TEXT,
		"a choice naming a space in another region moves the player there too")

	_press(game, "Return to the camp")
	yield(get_tree(), "idle_frame")
	_check(str(game.current_region.locale_name) == "Testland" and
		str(game.current_space.locale_name) == "camp",
		"and back across the regions")

	# -- the hand-written way still travels: a space whose own action moves
	_press(game, "Boat ride")
	yield(get_tree(), "idle_frame")
	_check(str(game.current_region.locale_name) == "The Isles" and
		str(game.current_space.locale_name) == "island_shore",
		"a space whose ChangeLocation moves the player still does")

	session.end_session()
	_cleanup(module_path, character_path)
	yield(get_tree(), "idle_frame")


func _start_game(session):
	var game = Game_Scene.instance()
	get_tree().root.add_child(game)
	yield(get_tree(), "idle_frame")
	session.gameCurrent_scene = game
	return game


# Press an option by its label, as the button's own button_up handler does.
func _press(game, label: String) -> void:
	for option in game.options_container.get_children():
		if str(option.words()) == label:
			option.emit_signal("option_pressed", option.destinationLabel)
			return
	print("      (there is no option '%s' on this screen: %s)" % [label, str(_labels(game))])


func _labels(game) -> Array:
	var labels = []
	for option in game.options_container.get_children():
		labels.append(str(option.words()))
	return labels


func _text_of(game) -> String:
	return str(game.current_text.get_child(0).text)


# The space by id, in the graph the reader built.
func _space(regions, id: String):
	for region in regions:
		for location in region.contained_subLocations:
			for space in location.contained_subLocations:
				if space.locale_name == id:
					return space
	return null


# A module written for the test: a camp with a way to the far shore (another
#	location of its region), a way to the isle (another region), and a boat
#	whose own ChangeLocation is the hand-written way of travelling.
func _write_module() -> String:
	Directory.new().make_dir_recursive(DIR)
	var file = File.new()
	file.open(MODULE_PATH, File.WRITE)
	file.store_string(JSON.print(_base_doc(), "  "))
	file.close()
	return MODULE_PATH


func _base_doc() -> Dictionary:
	return {
		"version": "1.0",
		"module": "TravelTest",
		"system": "OPEND6",
		"regions": [
			{
				"name": "Testland",
				"description": "A region written for the travel test.",
				"locations": [
					{
						"name": "The Camp",
						"spaces": [
							{"id": "camp", "action": "ShowText", "action_params": [],
								"start": true, "text": CAMP_TEXT,
								"options": [
									{"label": "Cross the bay", "goto": "far_shore"},
									{"label": "Sail to the island", "goto": "island_shore"},
									{"label": "Boat ride", "goto": "boat_ride"}]},
							{"id": "boat_ride", "action": "ChangeLocation",
								"action_params": ["The Isles", "The Isle", "island_shore"],
								"text": "The boat carries you across.",
								"options": [{"label": "Go", "goto": "camp"}]},
						],
					},
					{
						"name": "The Far Shore",
						"spaces": [
							{"id": "far_shore", "action": "ShowText", "action_params": [],
								"text": FAR_TEXT,
								"options": [{"label": "Take the boat back", "goto": "camp"}]},
						],
					},
				],
			},
			{
				"name": "The Isles",
				"description": "Another region.",
				"locations": [
					{
						"name": "The Isle",
						"spaces": [
							{"id": "island_shore", "action": "ShowText", "action_params": [],
								"text": ISLE_TEXT,
								"options": [{"label": "Return to the camp", "goto": "camp"}]},
						],
					},
				],
			},
		],
	}


func _write_character(name_text: String) -> String:
	var template = CharacterTemplate.new()
	template.id = CharacterDocument.default_id(name_text)
	template.name = name_text
	template.system = "OPEND6"
	#Every character carries all of the abilities, and a document names the backend
	#	set it was converted into (CharacterDocument.validate), so this one has them.
	template.populate_default_character()
	var path = CharacterDocument.file_path(CharacterDocument.DEFAULT_DIR, template.id)
	var written = CharacterDocument.save_to(path, CharacterDocument.document(template))
	if not written.ok:
		print("      (the character would not write: " + str(written.errors) + ")")
		return ""
	return path


func _cleanup(module_path: String, character_path: String) -> void:
	_remove(module_path)
	_remove(character_path)


func _remove(path: String) -> void:
	if path != "" and File.new().file_exists(path):
		Directory.new().remove(path)


func _check(condition: bool, what: String) -> void:
	if condition:
		print("PASS  " + what)
	else:
		failures = failures + 1
		print("FAIL  " + what)
