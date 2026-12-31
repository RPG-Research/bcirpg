#SESSION TEST:
#	Headless test for the thing the menu and the screens that start a play all
#	read: the running game, kept by the GameCurrent singleton. It covers what
#	starting a game hands over (a new game's module and character, or a save),
#	what the session says about itself, what resuming and ending it do, what a
#	save writes and where a game that came from one writes back to, and both
#	halves of the quit prompt: the rule it rests on - quitting asks only when
#	there is a game to lose - and the hold it has once it is up, which is that
#	the question is answered rather than clicked or Escaped away, and that its
#	own answers are the only things Tab can reach.
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/session_test.tscn
#	Exits non-zero on failure.

extends Node

const Game_Scene = preload("res://gamePlay/Game.tscn")
const Save_Scene = preload("res://Screens/SaveGame.tscn")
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
	print("--- session test ---")
	var session = get_node("/root/GameCurrent")
	session.end_session()
	session.pending_module_path = ""
	session.pending_save_path = ""
	session.pending_genre = ""
	session.pending_character_path = ""

	#Nothing happening.
	_check(not session.has_session(), "an app with no game started has no session")
	_check(not session.needs_save_offer(), "so quitting has nothing to ask about")
	_check(session.session_name() == "", "and there is nothing to continue")
	_check(session.save_session().ok == false, "and nothing to save")

	#A new game, the way the new game screen hands one over.
	var character_path = _write_character("Probe Character")
	session.begin_new_game(ModuleLocations.DEFAULT_PATH, character_path)
	_check(session.pending_module_path == ModuleLocations.DEFAULT_PATH
			and session.pending_character_path == character_path,
		"starting a new game hands over the module and the character")
	_check(session.pending_save_path == "" and session.current_save_path == "",
		"and does not carry a save from a game played earlier")

	var game = yield(_start_game(session), "completed")
	_check(session.has_session(), "the game that was started is the session")
	_check(session.needs_save_offer(), "so quitting would ask about it")
	var module_id = str(game.loaded_module.get("id", ""))
	_check(session.session_name() == module_id + " — Probe Character",
		"and the session says what it is playing and with whom")
	_check(session.pending_character_path == "",
		"the character it was given is consumed, not kept pending")

	#The question it asks is asked until it is answered. A dialog that is only
	#	modal hides when the mouse is clicked past it or Escape is pressed, and the
	#	question would be gone with nothing chosen; a click that reached the screen
	#	behind it would play the game instead of answering. What the click is aimed
	#	at here is a control of the test's own, laid over everything the game is
	#	drawing: a click that gets through is counted rather than acted on, so a
	#	dialog that has lost its hold is a failure and not a screen change.
	var got_through = []
	var behind = ColorRect.new()
	behind.color = Color(0, 0, 0, 0)
	behind.rect_position = Vector2(4, 4)
	behind.rect_size = Vector2(120, 40)
	behind.mouse_filter = Control.MOUSE_FILTER_STOP
	behind.connect("gui_input", self, "_on_behind_input", [got_through])
	get_tree().root.add_child(behind)

	session.ask_to_quit()
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	var prompt = session.quit_prompt
	_check(prompt != null and prompt.visible,
		"quitting a game that is running asks before it takes the game with it")
	if prompt != null:
		_check(prompt.is_exclusive(),
			"and the question is modal, so the screen behind it takes no input")
		var spot = behind.get_global_rect().position + behind.get_global_rect().size / 2.0
		_check(not prompt.get_global_rect().has_point(spot),
			"the click below is aimed behind the question rather than at it")
		_click(spot)
		yield(get_tree(), "idle_frame")
		_click(spot)
		yield(get_tree(), "idle_frame")
		yield(get_tree(), "idle_frame")
		_check(got_through.empty(), "and a click past it does not reach the screen behind it")
		_check(prompt.visible, "and does not answer the question either")
		_press("ui_cancel")
		yield(get_tree(), "idle_frame")
		_check(prompt.visible, "nor does Escape")
		#Tab is what a two-key player has, and the question's own answers have to be
		#	what it walks: a focus that left them would be on a control behind the
		#	dialog, where the next Enter presses something nobody can see.
		var on_the_answers = true
		for i in 6:
			_press("ui_focus_next")
			yield(get_tree(), "idle_frame")
			var owner = prompt.get_focus_owner()
			if owner == null or not prompt.is_a_parent_of(owner):
				on_the_answers = false
		_check(on_the_answers, "and Tab walks the question's own answers, and no further")
		prompt.hide()
	behind.queue_free()
	yield(get_tree(), "idle_frame")

	#A game set aside is still the session, and resuming puts it back.
	get_tree().root.remove_child(game)
	_check(session.has_session(), "a game set aside is still the session")
	_check(session.resume_session(), "and resuming puts it back on screen")
	_check(game.is_inside_tree() and session.has_session(),
		"where it is a game being played again")

	#Saving a game ends the session it came from: the file is what is left.
	var save_screen = Save_Scene.instance()
	add_child(save_screen)
	yield(get_tree(), "idle_frame")
	_check(str(save_screen.name_edit.text) == GameSave.default_name(module_id),
		"a game that has not been saved offers the module and the date as its name")
	save_screen.name_edit.text = "Session Test"
	var written = save_screen.save_and_end_session()
	_check(written.ok and File.new().file_exists(written.path),
		"and saving it writes the file")
	_check(not session.has_session(), "and the session it came from has ended")
	_check(session.current_save_path == "", "with its slot forgotten")
	_check(not session.needs_save_offer(), "so quitting no longer asks about it")
	save_screen.queue_free()
	yield(get_tree(), "idle_frame")

	#A game started from a save belongs to that save's slot, and saves back to it.
	session.begin_from_save(written.path)
	_check(session.pending_save_path == written.path
			and session.current_save_path == written.path,
		"starting from a save makes that save the session's slot")
	_check(session.pending_module_path == "" and session.pending_character_path == "",
		"and clears everything a new game would have pending")
	game = yield(_start_game(session), "completed")
	_check(session.session_name() == module_id + " — Probe Character",
		"the save's own module and character are the ones played")
	var again = session.save_session()
	_check(again.ok and again.path == written.path,
		"saving that game writes back to the slot it came from, not a second file")
	session.end_session()
	_remove(written.path)
	_remove(character_path)
	yield(get_tree(), "idle_frame")


# Start a game the way the screen does: the session holds the pending choices
# and the Game scene the singleton points at reads them in _ready().
func _start_game(session):
	var game = Game_Scene.instance()
	get_tree().root.add_child(game)
	yield(get_tree(), "idle_frame")
	session.gameCurrent_scene = game
	return game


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


#What the control behind the dialog heard, when a click got past it.
func _on_behind_input(event, got_through) -> void:
	if event is InputEventMouseButton and event.pressed:
		got_through.append(event.position)


#A key, delivered the way the engine delivers one. It arrives on the frame after
#	it is parsed, so the caller waits one before reading anything back.
func _press(action: String) -> void:
	var event = InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)


#A click, both halves of it: the button the GUI picks up is the one it was
#	pressed on, and a press with no release behind it leaves the mouse held.
func _click(spot: Vector2) -> void:
	for pressed in [true, false]:
		var event = InputEventMouseButton.new()
		event.button_index = BUTTON_LEFT
		event.pressed = pressed
		event.position = spot
		event.global_position = spot
		Input.parse_input_event(event)


func _check(condition: bool, what: String) -> void:
	if condition:
		print("PASS  " + what)
	else:
		failures = failures + 1
		print("FAIL  " + what)
