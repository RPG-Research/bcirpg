#gameCurrent:
#	The session: the game being played, and what a game needs before it can
#	start. One place holds it, so the menu, the screens that start a play and the
#	quit prompt all read the same state rather than each keeping their own idea
#	of whether a game is on.
#	The game scene is not destroyed when the player steps out of it: the screens
#	the game screen's header opens (But_SetGameAside) remove it from the tree and
#	keep it here, and their Back - or the single player screen's Continue, for the
#	menu, which has no Back - puts it back, so a game survives a trip to the
#	main menu (#127). Everything else that ends
#	a session - Save Game, and quitting - goes through end_session().
#	What the Game scene consumes in _ready() and clears: one of the paths a
#	screen hands it - a module for a new game, a save for a loaded one, a
#	character document for the new game's character - plus the genre. The save's
#	own module, genre and character override all of them.

extends Node

const GameSave = preload("res://gamePlay/GameSave.gd")
const QuitPrompt = preload("res://Screens/QuitPrompt.tscn")
const GameEnded = preload("res://Screens/GameEnded.tscn")

var gameCurrent_scene

#A module path for a new game (the module picker), a save path for a loaded one
#	(the single-player screen), or a character document for the character the
#	new game was given (the character picker).
var pending_module_path = ""
var pending_save_path = ""
var pending_character_path = ""
var pending_genre = ""

#The slot the running session came from, so the next save writes back to it
#	without asking for a name. Set when a save is loaded, and when one is written.
var current_save_path = ""

#Where the screen that is open returns to, when it has more than one way back -
#	the character editor is reached from the picker, and from nowhere else.
var return_path = ""

#The same for the character picker, which has two ways in: the menu's Characters
#	entry, and the character step of a new game. Its own field rather than the one
#	above, because the editor reads that one and clears it, and the picker is the
#	editor's way back: a picker with only that field to remember its door by would
#	have forgotten it by the time a character made in the editor came back to it.
#	An empty path means the menu, which is the door that sets nothing.
#	Read once by the picker, which clears it: the editor's return builds that
#	screen again, so the picker hands this back on the way out
#	(CharacterPicker.begin_character) and reads its own door a second time.
var characters_return_path = ""

#One-shot: the character document the editor opens on, when a screen hands it
#	one - the character picker's Edit... An empty path is a blank sheet, which is
#	what the picker's New... means. Cleared by the editor when it reads it.
var edit_character_path = ""

#The quit prompt, while one is up.
var quit_prompt = null


func _ready() -> void:
	#Closing the window while a game is set aside would otherwise take the game
	#	with it without asking, since this node is freed last.
	get_tree().set_auto_accept_quit(false)


#FUNCTION: Is a game being played?
#Params: None
#Returns: true when a game scene is held, on screen or set aside
func has_session() -> bool:
	return is_instance_valid(gameCurrent_scene)


#FUNCTION: Put the set-aside game back on screen
#Params: None
#Returns: true when a game was put back, false when there is nothing to resume
#Notes: The game becomes the current scene and takes the keyboard; the screen
#	that asked for this one frees itself, so the game is what is left.
func resume_session() -> bool:
	if not has_session() or gameCurrent_scene.is_inside_tree():
		return false
	get_node("/root").add_child(gameCurrent_scene)
	get_tree().current_scene = gameCurrent_scene
	if gameCurrent_scene.has_method("take_focus"):
		gameCurrent_scene.take_focus()
	return true


#FUNCTION: Take a screen down and put the set-aside game back on screen
#Params: screen - the screen to take down
#Returns: true when a game was there to go back to, false when there was none, in
#	which case the screen is left where it is
#Notes: What every way out of a screen opened over a play does - Game Options'
#	Resume, and the Back of History, Save Game and Settings - so taking the screen
#	out of the tree and freeing it is here, once, rather than in each of them.
func back_to_game(screen: Node) -> bool:
	if not resume_session():
		return false
	get_node("/root").remove_child(screen)
	screen.queue_free()
	return true


#FUNCTION: Leave the screen a node is on for another one
#Params: node - a node standing on the screen being left; path - the scene to
#	change to
#Returns: Nothing; the screen is taken down and the next scene put up
#Notes: change_scene takes down the scene that is current and nothing else, and
#	a screen opened over a play (But_SetGameAside) never became one - the play
#	leaving the tree cleared that, which is also how such a screen knows it was
#	opened there. Left to change_scene alone it stays in the tree and is drawn
#	under whatever comes next: the menu opened over a play was still in the tree,
#	and still drawn, under the play that Continue put back. So every way out of
#	such a screen comes through here rather than calling change_scene itself.
func leave_screen(node: Node, path: String) -> void:
	var screen = _screen_of(node)
	if screen != null and screen.get_parent() == get_node("/root") \
			and get_tree().current_scene != screen:
		get_node("/root").remove_child(screen)
		screen.queue_free()
	var _err = get_tree().change_scene(path)


#The screen a node stands on: the child of /root it was put up in, or the node
#	itself when it is not in a screen at all.
func _screen_of(node: Node) -> Node:
	var root_node = get_node("/root")
	var screen = node
	while screen != null and screen.get_parent() != null \
			and screen.get_parent() != root_node:
		screen = screen.get_parent()
	return screen


#FUNCTION: End the session
#Params: None
#Returns: Nothing; the game scene is freed and the slot forgotten
#Notes: Called by Save Game (which has just written the save), and by quitting
#	without saving. The scene may be on screen or set aside, so it is removed
#	from the tree first when it is in it.
func end_session() -> void:
	if has_session():
		if gameCurrent_scene.is_inside_tree():
			get_node("/root").remove_child(gameCurrent_scene)
		gameCurrent_scene.free()
	gameCurrent_scene = null
	current_save_path = ""


#FUNCTION: What the running game is
#Params: None
#Returns: "<module> — <character>", or "" when no game is running
#Notes: Read off the game scene - the module it loaded and the character it is
#	playing - rather than stored, so it says what is actually running.
func session_name() -> String:
	if not has_session():
		return ""
	var module_name = str(gameCurrent_scene.loaded_module.get("id", ""))
	var character_name = str(get_node("/root/PlayerCharacter").pc.name)
	if character_name == "":
		character_name = "an unnamed character"
	return "%s — %s" % [module_name, character_name]


#FUNCTION: Write the running game where it belongs
#Params: None
#Returns: {ok, path, errors}
#Notes: A session that came from a save writes back to that slot; a new game
#	gets a slot named the way the save screen names one. The document is the
#	game's own state (Game.get_save_state), so this is the same write the save
#	screen makes, and the slot becomes the session's for the next save.
func save_session() -> Dictionary:
	if not has_session():
		return {"ok": false, "path": "", "errors": ["no game is running to save"]}
	var path = current_save_path
	var slot_name = ""
	if path == "":
		var blank = gameCurrent_scene.get_save_state("")
		if not blank.ok:
			return {"ok": false, "path": "", "errors": blank.errors}
		slot_name = GameSave.default_name(str(blank.doc.module.id))
		path = GameSave.save_file_path(GameSave.DEFAULT_DIR, slot_name)
	else:
		slot_name = path.get_file().get_basename()
	var state = gameCurrent_scene.get_save_state(slot_name)
	if not state.ok:
		return {"ok": false, "path": "", "errors": state.errors}
	var written = GameSave.save_to(path, state.doc)
	if not written.ok:
		return {"ok": false, "path": "", "errors": written.errors}
	current_save_path = path
	return {"ok": true, "path": path, "errors": []}


#FUNCTION: Write the running game to the game's own slot
#Params: None
#Returns: {ok, path, errors}
#Notes: One file with one name, rewritten each time, because the game writes it
#	as it goes rather than when the player asks. It is not the session's slot:
#	current_save_path is the player's own choice and the quit prompt writes
#	there, so a play-through that has never been named still has none after this,
#	and the next save goes where the player puts it.
#	Nothing here ends the session - a game goes on being played, which is the
#	point of it. A web build is why it exists: closing the tab is reported to the
#	game by nothing at all (no beforeunload or pagehide in the build, and a save
#	written then would not reach IndexedDB anyway), so a play-through there is
#	only ever as good as the last space it reached.
func autosave_session() -> Dictionary:
	if not has_session():
		return {"ok": false, "path": "", "errors": ["no game is running to save"]}
	var state = gameCurrent_scene.get_save_state(GameSave.AUTOSAVE_NAME)
	if not state.ok:
		return {"ok": false, "path": "", "errors": state.errors}
	var path = GameSave.autosave_path()
	var written = GameSave.save_to(path, state.doc)
	if not written.ok:
		return {"ok": false, "path": "", "errors": written.errors}
	return {"ok": true, "path": path, "errors": []}


#FUNCTION: Start playing a saved game
#Params: the save's path
#Returns: Nothing; the Game scene reads it when it starts
#Notes: The slot becomes the session's, so the next save writes back to it
#	rather than making a second file for the same play-through. Everything a
#	cancelled new game left pending is cleared, or the Game would read one of
#	those instead of the save.
#	Playing something else ends whatever was running: a session lives in memory
#	alone, so a game the player chose not to save is not kept for them.
func begin_from_save(path: String) -> void:
	end_session()
	pending_save_path = path
	current_save_path = path
	pending_module_path = ""
	pending_character_path = ""
	pending_genre = ""


#FUNCTION: Start a new game
#Params: the module to play, and the character who plays it
#Returns: Nothing; the Game scene reads them when it starts
#Notes: The genre is already pending - it is chosen on the same screen - and a
#	save path from a game played earlier is cleared, since this is not that game.
#	Like playing a save, this ends the game that was running.
func begin_new_game(module_path: String, character_path: String) -> void:
	end_session()
	pending_module_path = module_path
	pending_character_path = character_path
	pending_save_path = ""
	current_save_path = ""


#FUNCTION: Whether quitting has anything to ask about
#Params: None
#Returns: true when a game is running, so quitting would lose it
func needs_save_offer() -> bool:
	return has_session()


#FUNCTION: Quit, asking first when there is a game to lose
#Params: None
#Returns: Nothing; the app ends, or the prompt is shown
#Notes: The menu's Quit, the window's close box and Ctrl+Q all come here: none
#	of them should be the one that silently discards a play-through.
func ask_to_quit() -> void:
	if not needs_save_offer():
		_quit_now()
		return
	_show_quit_prompt()


#FUNCTION: Stop the app
#Params: None
#Returns: Nothing; the app stops, and a web build says so before it does
#Notes: Everything that ends the app comes through here, so a web build has one
#	place to say what is happening.
#	A web build stops being drawn rather than closing: the page keeps the last
#	frame the engine drew, and a page cannot close its own tab, so a player who
#	quit was left looking at a frozen menu with every button on it dead. The
#	sentence is put up and the app stops a frame later, so the frame carrying it
#	is the one the canvas keeps. The desktop is unchanged: its window closes, and
#	nothing is drawn for it.
func _quit_now() -> void:
	if OS.has_feature("JavaScript"):
		_show_the_end()
		yield(get_tree(), "idle_frame")
	get_tree().quit()


#FUNCTION: Put the last sentence on screen
#Params: None
#Returns: Nothing; the panel goes up over whatever is being looked at
#Notes: On the root rather than on the screen, because it covers the whole
#	window and the screens are not all the same size - the game screen leaves a
#	column beside it. A Control out on the root is not inside the screen that is
#	wearing the player's theme, so the theme is handed to it.
func _show_the_end() -> void:
	var ended = GameEnded.instance()
	var host = _prompt_host()
	if host is Control and host.theme != null:
		ended.theme = host.theme
	get_tree().root.call_deferred("add_child", ended)


#The prompt is built when it is first needed and kept, so a second answer says
#	what happened without building a second dialog. Two things about where it
#	goes: it is added deferred, because this runs from the window manager's quit
#	request and the tree is being walked when that arrives; and it is added to
#	the screen on top, because an embedded subwindow draws in the screen it
#	belongs to - a dialog parented to this singleton, which is no Control at all,
#	is never drawn.
func _show_quit_prompt() -> void:
	if quit_prompt == null or not is_instance_valid(quit_prompt):
		quit_prompt = QuitPrompt.instance()
		quit_prompt.connect("confirmed", self, "_on_quit_save_chosen")
		quit_prompt.connect("discard_chosen", self, "_on_quit_discard_chosen")
		_prompt_host().call_deferred("add_child", quit_prompt)
	quit_prompt.dialog_text = "Save this game before quitting?"
	quit_prompt.window_title = "Quit"
	#A question and three answers, so the prompt is the size of what it asks rather
	#than half the window with an empty middle (Godot 3.5: popup_centered_minsize
	#takes no argument here; Godot 4 spells it popup_centered).
	quit_prompt.call_deferred("popup_centered_minsize")


#Where the prompt goes: the screen the player is looking at, or the root when
#	there is none (a test, or the moment before the first screen is up).
func _prompt_host() -> Node:
	var scene = get_tree().current_scene
	if scene != null and scene.is_inside_tree():
		return scene
	return get_tree().root


func _on_quit_save_chosen() -> void:
	var written = save_session()
	if written.ok:
		_quit_now()
		return
	#A save that could not be written is said in the prompt rather than quitting
	#	over it, or the answer would be lost with the game.
	quit_prompt.dialog_text = "The game could not be saved:\n" + \
		PoolStringArray(written.errors).join("\n") + "\n\nQuit anyway, or Cancel?"
	quit_prompt.popup_centered_minsize()


func _on_quit_discard_chosen() -> void:
	_quit_now()


func _notification(what: int) -> void:
	if what == MainLoop.NOTIFICATION_WM_QUIT_REQUEST:
		ask_to_quit()


#A game set aside is not in the tree, so quitting is what would leave it to leak.
#	It is only one with no parent at all: during the tree's own teardown a node
#	is out of the tree while still being a child of one, and freeing that is an
#	error rather than a tidy-up.
func _exit_tree() -> void:
	if is_instance_valid(gameCurrent_scene) and not gameCurrent_scene.is_inside_tree() \
			and gameCurrent_scene.get_parent() == null:
		gameCurrent_scene.free()
