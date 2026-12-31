#GAME OPTIONS TEST:
#	Headless test for what the game screen offers while a play is running: the
#	in-play options are one press away in the header, the two that are not about
#	playing sit after them in the same row, and every screen the header opens leaves
#	play set aside rather than destroying it, so the way back from each of them is
#	the play again. Settings has two ways in, and the test pins that Back goes to
#	the one it came through - into the game from a play, and to the menu from the
#	menu, with a play set aside behind it all the same.
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/game_options_test.tscn
#	Exits non-zero on failure.

extends Node

const Game_Scene = preload("res://gamePlay/Game.tscn")
const Settings_Scene = preload("res://Screens/SettingsMenuControl.tscn")
const GameSave = preload("res://gamePlay/GameSave.gd")
const ModuleLocations = preload("res://gamePlay/ModuleLocations.gd")
const CharacterDocument = preload("res://gamePlay/CharacterDocument.gd")
const CharacterTemplate = preload("res://globalScripts/playerCharacterTemplate.gd")

var failures = 0
var session = null
var game = null


func _ready() -> void:
	yield(get_tree(), "idle_frame")
	yield(_run(), "completed")
	get_tree().quit(failures)


func _run() -> void:
	print("--- game options test ---")
	session = get_node("/root/GameCurrent")
	session.end_session()
	session.pending_module_path = ""
	session.pending_save_path = ""
	session.pending_genre = ""
	session.pending_character_path = ""

	var character_path = _write_character("Probe Character")
	session.begin_new_game(ModuleLocations.DEFAULT_PATH, character_path)
	game = yield(_start_game(), "completed")

	#The header: one row of five, the play's own options first and the two that are
	#	not about playing after them. Chat has nothing behind it, so it is there but
	#	greyed out.
	var scroller = game.get_node("Screen/HeaderStrip/HeaderScroll")
	var header = scroller.get_node("HeaderMargin/HeaderRow")
	_check(str(_labels(header)) == str(["Save", "History", "Chat", "Settings", "Menu"]),
		"the header is one row, the play's own options first")
	var chat = header.get_node("But_Chat")
	_check(chat.disabled and str(chat.hint_tooltip) != "",
		"with chat greyed out, since there is nothing behind it")
	for child in header.get_children():
		if child is Button and child != chat:
			_check(str(child.next_scene_path) != ""
					and ResourceLoader.exists(str(child.next_scene_path)),
				str(child.name) + " opens a screen that exists")
	var room = scroller.rect_size.x
	_check(header.get_combined_minimum_size().x <= room,
		"and it fits the panel it is drawn in at the size the game ships with (" +
		str(int(header.get_combined_minimum_size().x)) + "px of " + str(int(room)) + ")")

	#History, opened from the header: the play is set aside, and its Back is the
	#	play again.
	var history = yield(_open(header.get_node("But_History"), "History"), "completed")
	yield(_back(history, "Background/MarginContainer/Rows/Header/But_Back", "History"), "completed")
	_check(_focus_is_an_option(), "and the keyboard is on the space's own options")

	#Save Game: Back writes nothing and goes back into the play. Saving - the
	#	button beside it - is what ends the session and goes to the menu.
	var saves_before = _save_files()
	var save_screen = yield(_open(header.get_node("But_Save"), "Save"), "completed")
	_check(str(save_screen.name_edit.text) != "",
		"the save screen offers a name for the slot")
	yield(_back(save_screen, "Background/MarginContainer/Rows/Buttons/But_Back", "Save"), "completed")
	_check(str(_save_files()) == str(saves_before), "and Back writes no save and ends nothing")

	#Settings, opened from a play: Back goes into the game.
	var settings = yield(_open(header.get_node("But_Settings"), "Settings"), "completed")
	yield(_back(settings, "Background/MarginContainer/Rows/Header/But_Back", "Settings"), "completed")

	#Main Menu, the last of them: the play is left set aside rather than ended,
	#	which is what Single player then offers to continue - the menu has no way
	#	back of its own, so the test puts the play back the way Continue does.
	var menu = yield(_open(header.get_node("But_Menu"), "Menu"), "completed")
	_check(session.back_to_game(menu),
		"and the play Menu left behind is what Continue puts back")
	yield(get_tree(), "idle_frame")
	_check(game.is_inside_tree() and get_tree().current_scene == game,
		"on screen again")

	#The menu's own entries are the other way out of it, and the walk a player
	#	makes back into a play: the header's Menu, the menu's Single player, then
	#	Continue. The menu is not the current scene - the play it was opened over
	#	left that empty - so change_scene alone does not take it down, and a menu
	#	left in the tree is drawn under whatever comes next: it showed through the
	#	play's own header strip, the strip being the one part of the play with no
	#	panel behind it.
	var left_by_itself = yield(_open(header.get_node("But_Menu"), "Menu"), "completed")
	left_by_itself.get_node("VBoxContainer/But_SinglePlayer").emit_signal("button_up")
	yield(get_tree(), "idle_frame")
	_check(_screen_up("res://Screens/MenuScreen.tscn") == null,
		"the menu is taken down when it leaves by its own entry, not left under it")
	var single_player = get_tree().current_scene
	_check(single_player != null
			and str(single_player.filename) == "res://Screens/SinglePlayer.tscn",
		"and the screen that entry names is the one that comes up")
	single_player._on_But_Continue_pressed()
	yield(get_tree(), "idle_frame")
	_check(game.is_inside_tree() and get_tree().current_scene == game,
		"so Continue puts the play back")
	_check(_screen_up("res://Screens/MenuScreen.tscn") == null
			and _screen_up("res://Screens/SinglePlayer.tscn") == null,
		"with neither screen it walked through left under it")

	#The row is in a scroller, and it sits in a strip across the window: five
	#	buttons do not fit the panel below at the larger text sizes (1168px of the
	#	686 it has at the largest), and a row wider than the panel pushes the panel
	#	itself past the column beside it, which draws over the end of the row. The
	#	strip has room the panel does not, so the row fits at every size the setting
	#	offers; the scroller is what carries a theme whose face is wider than this
	#	one's, and what brings the end of a row that long into view. The panel
	#	itself must stay where it is put either way.
	var saveObject = get_node("/root/GlobalSaveInstance")
	var chosen_size = saveObject.settingsInstance.fontSize
	var panel = game.get_node("Screen/Columns/Background")
	var panel_room = get_viewport().get_visible_rect().size.x - 274.0
	saveObject.settingsInstance.fontSize = 4.0
	saveObject.apply_display(game)
	yield(get_tree(), "idle_frame")
	_check(panel.get_combined_minimum_size().x <= panel_room + 0.5,
		"the game panel is not pushed past the column beside it at the largest text size")
	var wide = header.get_combined_minimum_size().x
	_check(wide <= room,
		"and the row of buttons still fits the strip it is drawn in (" +
		str(int(wide)) + "px of " + str(int(room)) + ")")
	_check(scroller.get_h_scrollbar().max_value <= scroller.rect_size.x + 0.5,
		"so nothing scrolls at any size the setting offers")

	#The two boxes beside the play: their titles are fitted to the bars they sit
	#	on, and the column they are in is a share of the window. A title's bar is
	#	an ItemList - the node that draws the theme's own bar - and an ItemList is
	#	not a container, so the bar does not take its height from the label the
	#	way a container would: at this size the title is 81px and the bar was
	#	pinned at 40, which cut the title off under the box below it.
	for path in ["Screen/Columns/Con_SideColumn/Con_charSheet/MarginContainer/VBoxContainer/IL_cs_label",
			"Screen/Columns/Con_SideColumn/Con_chatScreen/VBoxContainer/IL_cs_label"]:
		var bar = game.get_node(path)
		var title = bar.get_node("Label")
		_check(bar.rect_size.y + 0.5 >= title.get_minimum_size().y,
			"the \"" + str(title.text) + "\" bar is as tall as its title at the largest"
				+ " text size (" + str(int(bar.rect_size.y)) + "px of "
				+ str(int(title.get_minimum_size().y)) + ")")
		_check(title.get_global_rect().size.x <= bar.get_global_rect().size.x + 0.5,
			"and a title too wide for the column is cut at its bar's edge, not drawn over"
				+ " the play beside it")

	#The column is a fifth of the window, and the 294px the scene pins it to is
	#	the floor: a fifth of the shipped window is 205px, which is narrower than
	#	the boxes need to be readable, so the shipped window is what it was and a
	#	wider one gives them more room rather than leaving the panel to take it.
	var column = game.get_node("Screen/Columns/Con_SideColumn")
	var column_floor = column.rect_min_size.x
	_check(abs(column_floor - 294.0) < 0.5,
		"the boxes beside the play are no narrower than the 294px they were pinned to ("
			+ str(int(column_floor)) + "px on the shipped window)")
	var window_size = OS.window_size
	OS.window_size = Vector2(1600, 900)
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	_check(abs(column.rect_size.x - game.rect_size.x * 0.2) < 1.0,
		"and take a fifth of a wider window (" + str(int(column.rect_size.x)) + "px of "
			+ str(int(game.rect_size.x)) + ")")
	_check(column.rect_size.x > column_floor,
		"which is more room than the floor would have given them")
	OS.window_size = window_size
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	_check(abs(column.rect_size.x - column_floor) < 1.0,
		"and the shipped window is back to the floor")

	#What the scroller is for: a row wider than the strip scrolls instead of being
	#	drawn over, and the keyboard brings the end of it into view. One label
	#	stretched past the strip stands in for the wider face of another theme.
	header.get_node("But_Menu").text = "Menu, and a good deal more besides"
	yield(get_tree(), "idle_frame")
	_check(scroller.get_h_scrollbar().max_value > scroller.rect_size.x + 0.5,
		"a row wider than the strip scrolls rather than being drawn over")
	var last = header.get_node("But_Menu")
	last.grab_focus()
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	var scroller_rect = scroller.get_global_rect()
	var last_rect = last.get_global_rect()
	_check(last_rect.position.x >= scroller_rect.position.x - 0.5
			and last_rect.end.x <= scroller_rect.end.x + 0.5,
		"and the keyboard brings the last button of that row into view")
	header.get_node("But_Menu").text = "Menu"
	saveObject.settingsInstance.fontSize = chosen_size
	saveObject.apply_display(game)
	yield(get_tree(), "idle_frame")

	#Settings from the menu, with a play set aside behind it: the menu opened it
	#	with a scene change, so that is where Back goes - and the game stays set
	#	aside rather than being resumed underneath the menu.
	get_tree().root.remove_child(game)
	var from_menu = yield(_show(Settings_Scene), "completed")
	get_tree().current_scene = from_menu
	from_menu.get_node("Background/MarginContainer/Rows/Header/But_Back").emit_signal("button_up")
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	_check(session.has_session() and not game.is_inside_tree(),
		"settings opened from the menu leaves the play it was set aside with alone")
	_check(get_tree().current_scene != null
			and str(get_tree().current_scene.filename) == "res://Screens/MenuScreen.tscn",
		"and Back goes to the menu, which is where it came from")

	session.end_session()
	_remove(character_path)
	yield(get_tree(), "idle_frame")


#FUNCTION: Press a header entry, and check the play it opens over
#Params: button - the header button to press; label - what it is called
#Returns: the screen it opened, once the screen is up
func _open(button, label: String) -> Node:
	var path = str(button.next_scene_path)
	button.emit_signal("button_up")
	yield(get_tree(), "idle_frame")
	_check(session.has_session() and not game.is_inside_tree(),
		label + " leaves the play set aside rather than ending it")
	var screen = _screen_up(path)
	_check(screen != null, "and puts its screen up")
	_check(screen != get_tree().current_scene,
		"beside the game rather than in its place")
	return screen


#FUNCTION: Press a screen's way back, and check the play is what is left
#Params: screen - the screen to leave; back_path - where its way back is on it;
#	label - what the screen is called
#Returns: Nothing
func _back(screen: Node, back_path: String, label: String) -> void:
	var back = screen.get_node(back_path)
	back.emit_signal("button_up")
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	_check(game.is_inside_tree() and get_tree().current_scene == game,
		label + "'s way back puts the play on screen again")
	_check(not is_instance_valid(screen) or not screen.is_inside_tree(),
		"and takes the screen down")


#FUNCTION: The screen that is up, found by the scene it came from
#Params: path - the scene path
#Returns: the screen, or null when nothing on the root came from there
#Notes: The settings screen's root node is called Control, so the screens are
#	found by their scene rather than by their node names.
func _screen_up(path: String) -> Node:
	for child in get_tree().root.get_children():
		if str(child.filename) == path:
			return child
	return null


#FUNCTION: Is the keyboard on one of the space's own options?
#Params: None
#Returns: true when it is
func _focus_is_an_option() -> bool:
	var owner = game.get_focus_owner()
	return owner != null and game.options_container.get_children().has(owner)


#FUNCTION: The button labels under a node, in the order they are in
#Params: node - where to look
#Returns: an array of the texts
func _labels(node) -> Array:
	var texts = []
	for child in node.get_children():
		if child is Button and not (child is OptionButton):
			texts.append(str(child.text))
	return texts


#FUNCTION: What is in the saves directory
#Params: None
#Returns: the file names, sorted
func _save_files() -> Array:
	var names = []
	var dir = Directory.new()
	if dir.open(GameSave.DEFAULT_DIR) == OK:
		dir.list_dir_begin()
		var entry = dir.get_next()
		while entry != "":
			if not dir.current_is_dir():
				names.append(entry)
			entry = dir.get_next()
		dir.list_dir_end()
	names.sort()
	return names


# Start a game the way the screen does: the session holds the pending choices
# and the Game scene the singleton points at reads them in _ready().
func _start_game():
	var started = Game_Scene.instance()
	get_tree().root.add_child(started)
	yield(get_tree(), "idle_frame")
	session.gameCurrent_scene = started
	get_tree().current_scene = started
	return started


#FUNCTION: Show a screen the way a scene change would
#Params: scene - the packed scene to instance
#Returns: the screen, once it is in the tree
func _show(scene):
	var screen = scene.instance()
	get_tree().root.add_child(screen)
	yield(get_tree(), "idle_frame")
	return screen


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
