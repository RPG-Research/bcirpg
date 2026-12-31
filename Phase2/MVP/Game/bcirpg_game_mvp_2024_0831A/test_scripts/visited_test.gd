#VISITED TEST:
#	Headless test for the record of where a play-through has been (#127): a
#	space is marked as the game arrives at it, the mark survives leaving the
#	space, the game's own save carries the set, and a game opened from a save
#	gets the set back - including a place it does not open on, which is the
#	only part of it the render could not have set by itself.
#	Driven by playing the game, because arriving at a space is what sets it.
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/visited_test.tscn
#	Exits non-zero on failure.

extends Node

const Game_Scene = preload("res://gamePlay/Game.tscn")
const GameSave = preload("res://gamePlay/GameSave.gd")
const ModuleLocations = preload("res://gamePlay/ModuleLocations.gd")
const CharacterDocument = preload("res://gamePlay/CharacterDocument.gd")
const CharacterTemplate = preload("res://globalScripts/playerCharacterTemplate.gd")

var failures = 0


func _ready() -> void:
	yield(get_tree(), "idle_frame")
	yield(_run(), "completed")
	get_tree().quit(failures)


func _run() -> void:
	print("--- visited test ---")
	var session = get_node("/root/GameCurrent")
	var autosave = GameSave.autosave_path()
	var slot = GameSave.save_file_path(GameSave.DEFAULT_DIR, "Visited Test")
	_remove(autosave)
	_remove(slot)

	var character_path = _write_character("Visited Probe")
	session.begin_new_game(ModuleLocations.DEFAULT_PATH, character_path)
	var game = yield(_start_game(session), "completed")

	#The space a game opens on is where the play-through has been, though no
	#	save is written for it yet: the record is of the play, not of the file.
	var opening = game.current_space
	_check(opening.visited, "the space a game opens on is a place it has been")
	_check(game.place_states().size() == 1,
		"and the only one, the play-through having just begun")

	#A move is a press on an option, which is how a player makes one. Leaving a
	#	space must not forget it: the record is a set, not a position.
	_press_first_option(game)
	yield(get_tree(), "idle_frame")
	var second = game.current_space
	_check(second != opening, "pressing an option moves the game to another space")
	_check(second.visited, "which is somewhere the play-through has been")
	_check(opening.visited, "while the space left behind still is")
	var reached = game.place_states()
	_check(reached.size() == 2, "so the record holds both places")
	_check(_named(reached, str(opening.locale_name)) != null and
			_named(reached, str(second.locale_name)) != null,
		"each named by region, location and space, the way a save's own place is")
	_check(_every_place_named(reached),
		"and every entry names all three, so a reader can find the space again")

	#The game's own save is written at the arrival, so it carries the record
	#	without anyone asking for it.
	var read = GameSave.load_path(autosave)
	_check(read.ok, "the game's own save, written at that arrival, reads")
	_check(read.doc.get("places", []).size() == 2,
		"and carries both places the play-through has been")

	#A further move adds to the record rather than replacing what is in it.
	_press_first_option(game)
	yield(get_tree(), "idle_frame")
	var third = game.current_space
	_check(third != second, "a further move reaches another space")
	_check(game.place_states().size() == 3,
		"and adds to the record, keeping what was already there")

	#A named save carries it too, and that is the half a load has to restore: the
	#	space the save is opened on is marked by the render, so only a place the
	#	game does not open on says the set came back from the file.
	var named = game.get_save_state("Visited Test")
	_check(GameSave.save_to(slot, named.doc).ok, "a named save carrying the record writes")
	var recorded = named.doc.get("places", [])
	_check(recorded.size() == 3, "holding the places the play-through has been")
	var elsewhere = _other(recorded, str(named.doc.place.space))
	_check(elsewhere != null, "including one the game will not open on")
	#The play goes on after the save, and the file does not: a save is what the
	#	play-through was when it was written, which is what makes the checks below
	#	about the file rather than about the game that is still running.
	_press_first_option(game)
	yield(get_tree(), "idle_frame")
	_check(_key(GameSave.load_path(slot).doc.places) == _key(recorded),
		"playing on after a save does not change what the save records")

	session.end_session()
	session.begin_from_save(slot)
	game = yield(_start_game(session), "completed")
	_check(str(game.current_space.locale_name) == str(named.doc.place.space),
		"a game opened from the save is on the space it recorded")
	var restored = game.place_states()
	_check(elsewhere != null and _holds(restored, elsewhere),
		"and a place the save recorded but does not open on is one it has been")
	_check(restored.size() == recorded.size(),
		"with the whole record back, not just where the play stopped")

	#A save written before the record was kept carries none, and opens: the record
	#	then holds the one space the render set, and nothing is invented for it.
	var early = GameSave.load_path(slot)
	early.doc.erase("places")
	_check(GameSave.save_to(slot, early.doc).ok,
		"a save written before the record was kept is still a save that writes")
	session.end_session()
	session.begin_from_save(slot)
	game = yield(_start_game(session), "completed")
	_check(game.current_space.visited and game.place_states().size() == 1,
		"and it opens with only the space it is on marked, having none to restore")

	#A save naming a place this module does not have still opens; the entry is
	#	passed over, because a play can go on without the record of a place that is
	#	no longer in the document.
	var stale = GameSave.load_path(slot)
	stale.doc["places"] = [{"region": "Nowhere", "location": "Nowhere",
		"space": "Nowhere", "visited": true}]
	_check(GameSave.save_to(slot, stale.doc).ok,
		"a save recording a place this module does not have is a save that writes")
	session.end_session()
	session.begin_from_save(slot)
	game = yield(_start_game(session), "completed")
	_check(game.current_space.visited and game.place_states().size() == 1,
		"and it opens, passing the unknown place over")

	session.end_session()
	_remove(autosave)
	_remove(slot)
	_remove(character_path)
	yield(get_tree(), "idle_frame")


# Start a game the way a screen does: the session holds the pending choices and
#	the Game scene the singleton points at reads them in _ready().
func _start_game(session):
	var game = Game_Scene.instance()
	get_tree().root.add_child(game)
	yield(get_tree(), "idle_frame")
	session.gameCurrent_scene = game
	return game


# Press the first option, as the button's own button_up handler does.
func _press_first_option(game) -> void:
	var option = game.options_container.get_child(0)
	option.emit_signal("option_pressed", option.destinationLabel)


# The entry naming a space, or null when the record has none.
func _named(places: Array, space_name: String):
	for place in places:
		if str(place.get("space", "")) == space_name:
			return place
	return null


func _holds(places: Array, entry) -> bool:
	var wanted = _names(entry)
	for place in places:
		if _names(place) == wanted:
			return true
	return false


# An entry naming a space other than this one - a place a game opened at that
#	space could only have got from the file.
func _other(places: Array, space_name: String):
	for place in places:
		if str(place.get("space", "")) != space_name:
			return place
	return null


func _every_place_named(places: Array) -> bool:
	for place in places:
		for field in ["region", "location", "space"]:
			if str(place.get(field, "")) == "":
				return false
	return true


# A record as one string, order aside, so two of them can be compared. Godot 3
#	joins through a PoolStringArray; 4's Array has join() of its own.
func _key(places: Array) -> String:
	var names = []
	for place in places:
		names.append(_names(place))
	names.sort()
	return PoolStringArray(names).join("|")


func _names(entry) -> String:
	return "%s/%s/%s" % [str(entry.get("region", "")), str(entry.get("location", "")),
		str(entry.get("space", ""))]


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


func _remove(path: String) -> void:
	if File.new().file_exists(path):
		Directory.new().remove(path)


func _check(condition: bool, what: String) -> void:
	if condition:
		print("PASS  " + what)
	else:
		failures = failures + 1
		print("FAIL  " + what)
