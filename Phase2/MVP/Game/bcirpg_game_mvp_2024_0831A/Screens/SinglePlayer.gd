#SINGLEPLAYER:
#	The one door into a game. What is on screen is what can be played: the game
#	that is running (More Options leaves it set aside, so it is still there when
#	the player comes back to the menu), and the saves the player has written.
#	The saves are listed by name and by the character in them, and a file that
#	cannot be read is listed with its error and disabled, so a broken save is
#	visible rather than missing - and, since a save that will not open is the
#	one a player wants gone, it can be deleted from here. Deleting asks first,
#	and says so if the file cannot be removed.
#	Loading does not consume a save: the slot it came from becomes the session's
#	(GameCurrent.current_save_path), so the next save replaces it rather than
#	piling up a second file. What a new game needs - module, genre, character -
#	is asked on the new game screen this sends the player to.

extends Control

const GameSave = preload("res://gamePlay/GameSave.gd")

const NEW_GAME_SCENE = "res://Screens/PlayerSelection.tscn"
const MENU_SCENE = "res://Screens/MenuScreen.tscn"
const GAME_SCENE = "res://gamePlay/Game.tscn"

onready var session = get_node("/root/GameCurrent")
onready var continue_button = $Background/MarginContainer/Rows/But_Continue
onready var save_list = $Background/MarginContainer/Rows/ItemList
onready var empty_label = $Background/MarginContainer/Rows/EmptyLabel
onready var play_button = $Background/MarginContainer/Rows/Buttons/But_Play
onready var delete_button = $Background/MarginContainer/Rows/Buttons/But_Delete
onready var delete_dialog = $DeleteDialog
onready var error_dialog = $ErrorDialog

var saves = []
var pending_delete = ""

#Where the screen looks for saved games. It is the game's own save directory, and
#it is a field rather than a constant so a test can point the screen at a
#throwaway directory of its own: driving this screen must never touch a real save.
var save_dir = GameSave.DEFAULT_DIR


func _ready() -> void:
	_refresh()


func _refresh() -> void:
	_show_continue()
	_list_saves()
	_focus_start()


#FUNCTION: Offer the game that is running
#Params: None
#Returns: Nothing; the row is hidden when there is no game to continue
#Notes: The keyboard starts here when there is one: coming back to the menu with
#	a game set aside, continuing it is what the player almost always means.
func _show_continue() -> void:
	var running = session.has_session()
	continue_button.visible = running
	if not running:
		return
	continue_button.text = "Continue: " + session.session_name()
	continue_button.hint_tooltip = continue_button.text


#FUNCTION: List the saves
#Params: None
#Returns: Nothing; the Play button follows what is selected
#Notes: A row is the save's name and the character in it. The module the save
#	plays is not a field of its own: the name a save is given by default is the
#	module and the date, and a player who named the slot named it after what they
#	would call it. Four fields ran off the side of the window at the shipped text
#	size, which is the one setting this screen cannot assume is small.
func _list_saves() -> void:
	saves = GameSave.list_saves(save_dir)
	save_list.clear()
	var first_readable = -1
	for record in saves:
		var text = ""
		if record.ok:
			text = "%s  —  %s" % [record.name, record.character]
		else:
			text = "%s  —  cannot be read: %s" % [record.name, record.error]
		save_list.add_item(text)
		var index = save_list.get_item_count() - 1
		save_list.set_item_metadata(index, record.path)
		#A save that cannot be read is written dim rather than disabled. A
		#disabled row cannot be selected at all, and this is the one row a
		#player has to be able to select: it is the save worth deleting, and
		#nothing else can be done with it. Play is what refuses it, not the row.
		if not record.ok:
			save_list.set_item_custom_fg_color(index, _dimmed())
		if record.ok and first_readable < 0:
			first_readable = index
	empty_label.visible = saves.empty()
	#select() does not emit item_selected, so the buttons have to be set here too.
	play_button.disabled = first_readable < 0
	if first_readable >= 0:
		save_list.select(first_readable)
	#Delete does not care whether the save reads - the one that will not open is
	#the one worth being rid of - so it only needs a row to be chosen.
	delete_button.disabled = save_list.get_selected_items().empty()


func _focus_start() -> void:
	if session.has_session():
		continue_button.call_deferred("grab_focus")
	elif play_button.disabled:
		$Background/MarginContainer/Rows/Buttons/But_NewGame.call_deferred("grab_focus")
	else:
		play_button.call_deferred("grab_focus")


#FUNCTION: Play the game that is running
#Params: None
#Returns: Nothing; the game goes back on screen and this screen goes away
func _on_But_Continue_pressed() -> void:
	if not session.resume_session():
		_refresh()
		return
	get_node("/root").remove_child(self)
	queue_free()


#FUNCTION: Play the save that is selected
#Params: None
#Returns: Nothing; changes to the Game scene
#Notes: What "playing a save" means is GameCurrent's - the slot becomes the
#	session's, so the next save writes back to it - and this only hands it over.
func _on_But_Play_pressed() -> void:
	var path = selected_save_path()
	if path == "":
		return
	session.begin_from_save(path)
	var _err = get_tree().change_scene(GAME_SCENE)


#FUNCTION: The save the player has selected
#Params: None
#Returns: its path, or "" when nothing readable is selected
func selected_save_path() -> String:
	var selected = save_list.get_selected_items()
	if selected.empty():
		return ""
	var index = selected[0]
	#Only a save that reads can be played, and the row no longer says so by
	#being disabled - it has to be selectable in order to be deleted - so the
	#record is what refuses it.
	if not saves[index].ok:
		return ""
	return str(save_list.get_item_metadata(index))


func _on_ItemList_item_selected(index: int) -> void:
	play_button.disabled = not saves[index].ok
	delete_button.disabled = false


#FUNCTION: The colour a save that cannot be read is written in
#Params: None
#Returns: the list's own text colour, faded
#Notes: Taken from the list rather than fixed here, so a theme that changes its
#	text colour changes this with it.
func _dimmed() -> Color:
	var colour = theme.get_color("font_color", "ItemList")
	colour.a = 0.5
	return colour


#FUNCTION: Ask before deleting the selected save
#Params: None
#Returns: Nothing; the question is put to the player
#Notes: The save is named in the question, because the row and the file are the
#	same thing and a player deleting one should see which. A save that cannot be
#	read says so: with nothing else to do with it, that is the reason to delete.
func _on_But_Delete_pressed() -> void:
	var selected = save_list.get_selected_items()
	if selected.empty():
		return
	var index = selected[0]
	pending_delete = str(save_list.get_item_metadata(index))
	delete_dialog.dialog_text = ("Delete the saved game \"%s\"?\n\n"
		+ "The file is removed, and a deleted game cannot be brought back."
		+ ("\n\nIt cannot be read, so this is the only thing to do with it."
			if not saves[index].ok else "")) % saves[index].name
	delete_dialog.popup_centered_ratio(0.5)


#FUNCTION: Delete the save the player agreed to delete
#Params: None
#Returns: Nothing; the list is rebuilt without it
#Notes: The file is removed rather than the row, so what the screen shows after
#	this is what is actually on disk. A file that will not go says why in its own
#	dialog: a player who pressed Delete has to be told when nothing happened.
func _on_DeleteDialog_confirmed() -> void:
	if pending_delete == "":
		return
	var removed = GameSave.delete(pending_delete)
	pending_delete = ""
	if not removed.ok:
		error_dialog.dialog_text = str(removed.error)
		error_dialog.popup_centered_ratio(0.5)
		return
	_refresh()


func _on_ItemList_item_activated(index: int) -> void:
	_on_But_Play_pressed()


#FUNCTION: Set up a new game
#Params: None
#Returns: Nothing; changes to the screen that asks what a new game needs
func _on_But_NewGame_pressed() -> void:
	var _err = get_tree().change_scene(NEW_GAME_SCENE)


func _on_But_Back_pressed() -> void:
	var _err = get_tree().change_scene(MENU_SCENE)
