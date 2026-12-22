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
#	The four buttons in the bottom row ask for their text and take no more: they
#	stand in an HBoxContainer, which gives each of them exactly what it asks for,
#	so their pinned rect_min_size in the scene is a floor for the shipped size
#	rather than a width. They carry no clip_text for that reason, and should keep
#	it that way: in Godot 3.5 a Button with clip_text set reports a minimum width
#	of 0 whatever its text, so the container keeps handing it the floor and the
#	text is cut off - which is what "New Game..." did at the largest text size.
#	A Button that fills its container's width - one down a VBoxContainer, like
#	Continue or those on the new game screen - cannot be cut that way.
#	Play and Delete are the one place in the game where a row is not the whole
#	answer - a save can be played or deleted - and for the two keys the game is
#	held to (Documentation/TwoKeyInterface.md) that cannot be "walk the list, then
#	Tab to the button": Tab walks the list *and* is the way off it, so leaving it
#	forward means walking to its last row, and a button reading the selection
#	would only ever act on that row. The row is chosen instead - Enter on it, or a
#	click - and the buttons act on the chosen one, which is drawn filled so a
#	player can see what they are about to play or delete. A mouse is not held to
#	the two keys, though, and the two buttons are one press each: a double click
#	on a row chooses it and plays it, which is what a mouse means by doubling.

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

#The save the buttons act on: the row the player chose, or -1 while nothing is
#	chosen. Not the list's selection - the keyboard's walk moves that, and it has
#	to walk to the last row to get past the list at all - see _mark().
var marked = -1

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
	#The screen rests on the save that reads and rests *choosing* it: a player who
	#	is reading the screen arrives with something to play, and the buttons say
	#	what they would act on rather than standing dimmed until the first Tab.
	#	select() is silent - it does not emit item_selected, so the mark is set
	#	here rather than left to the list to report.
	if first_readable >= 0:
		save_list.select(first_readable)
	_mark(first_readable)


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
	var path = marked_save_path()
	if path == "":
		return
	session.begin_from_save(path)
	var _err = get_tree().change_scene(GAME_SCENE)


#FUNCTION: The save the buttons act on
#Params: None
#Returns: its path, or "" when the chosen save cannot be played, or none is chosen
#Notes: The chosen row, not the list's selection: the selection is where the
#	keyboard's walk happens to be, and the walk has to reach the last row to
#	leave the list - see the note at the top of this file.
func marked_save_path() -> String:
	if marked < 0 or marked >= saves.size():
		return ""
	#Only a save that reads can be played, and the row no longer says so by
	#being disabled - it has to be selectable in order to be deleted - so the
	#record is what refuses it.
	if not saves[marked].ok:
		return ""
	return str(save_list.get_item_metadata(marked))


#FUNCTION: The keyboard walking over the saves
#Params: index - the row the walk has reached
#Returns: Nothing; the buttons and the chosen row are left where they were
#Notes: Not a choice: the walk moves the list's selection because in Godot 3.5
#	there is no cursor to move on its own, and every Tab that walks also carries
#	the focus nearer the buttons. Choosing is Enter on the row, or a click, and
#	ItemList_Controls.walked_by_keyboard is what says which of the two this is.
func _on_ItemList_item_selected(index: int) -> void:
	if save_list.walked_by_keyboard:
		return
	_mark(index)


#FUNCTION: Choose the save the buttons act on
#Params: index - the row that was chosen, or -1 for nothing
#Returns: Nothing; the row is drawn as chosen and the buttons follow it
#Notes: What choosing means is behind this: Enter on a row, a click, and a double
#	click all arrive here, Enter as the list's own item_activated. Nothing here
#	plays a save: a row can be played or deleted, so what happens to it is what
#	the button beside it says, and the row says which one that is by being drawn
#	filled. The one caller that goes on to do something does so by its own hand -
#	see _on_ItemList_item_activated().
func _mark(index: int) -> void:
	marked = index
	_draw_the_mark()
	#Play refuses a save that cannot be read; Delete is offered for any chosen
	#	row, because the one that will not open is the one worth being rid of.
	var plays = index >= 0 and index < saves.size() and saves[index].ok
	play_button.disabled = not plays
	delete_button.disabled = index < 0


#FUNCTION: Draw which save is chosen
#Params: None
#Returns: Nothing; every row is given its colour again
#Notes: The walk's own highlight cannot say this - it is the same notion of a
#	current row - so the chosen row is painted instead, which is the one channel
#	the rows do not otherwise use (a save that cannot be read is dimmed, and that
#	is its text). A row that is both chosen and walked over is drawn as chosen:
#	measured, the row's own background goes over the selection's.
func _draw_the_mark() -> void:
	var colour = _chosen_colour()
	for index in save_list.get_item_count():
		save_list.set_item_custom_bg_color(index,
			colour if index == marked else Color(0, 0, 0, 0))


#FUNCTION: The colour a chosen save is painted in
#Params: None
#Returns: the theme's own selected row, made firm
#Notes: Taken from the theme rather than fixed here, so a theme that changes its
#	selected row changes this with it - the same reason _dimmed() reads the
#	list's text colour. The walk is drawn in that colour thinly, so the chosen row
#	is that colour filled: "the keyboard is here" against "this is the one".
func _chosen_colour() -> Color:
	var box = theme.get_stylebox("selected", "ItemList")
	var colour = theme.get_color("font_color", "ItemList")
	if box is StyleBoxFlat:
		colour = box.bg_color
	colour.a = min(1.0, max(0.35, colour.a * 4.0))
	return colour


#FUNCTION: The colour a save that cannot be read is written in
#Params: None
#Returns: the list's own text colour, faded
#Notes: Taken from the list rather than fixed here, so a theme that changes its
#	text colour changes this with it.
func _dimmed() -> Color:
	var colour = theme.get_color("font_color", "ItemList")
	colour.a = 0.5
	return colour


#FUNCTION: Ask before deleting the chosen save
#Params: None
#Returns: Nothing; the question is put to the player
#Notes: The save is named in the question, because the row and the file are the
#	same thing and a player deleting one should see which. A save that cannot be
#	read says so: with nothing else to do with it, that is the reason to delete.
#	The chosen row rather than the selected one: Delete is reached by walking the
#	list to its end, so the selection at that moment is the last row whatever the
#	player meant - see _mark().
func _on_But_Delete_pressed() -> void:
	if marked < 0 or marked >= saves.size():
		return
	pending_delete = str(save_list.get_item_metadata(marked))
	delete_dialog.dialog_text = ("Delete the saved game \"%s\"?\n\n"
		+ "The file is removed, and a deleted game cannot be brought back."
		+ ("\n\nIt cannot be read, so this is the only thing to do with it."
			if not saves[marked].ok else "")) % saves[marked].name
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


#FUNCTION: Enter on a save, or a double click on one
#Params: index - the row the keyboard is on
#Returns: Nothing; that save is chosen, and the buttons beside the list say what
#	can be done with it - and a double click plays it
#Notes: Enter chooses rather than plays. Playing is what the Play button is for,
#	and the row it acts on has to be chosen somewhere the keyboard can reach:
#	Enter is the only key a two-button player has left, and the row is where they
#	are standing when they mean it.
#	A double click is the mouse saying something else - it is not a key a
#	two-button player has, and it is what a mouse does when it means "open this"
#	- so it takes the row *and* presses Play, which is the same one press the
#	button itself makes and goes through the same handler. The two arrive here as
#	the same signal in Godot 3.5 (measured: a doubled click emits item_selected
#	and then item_activated, and Enter emits item_activated alone), and
#	ItemList_Controls.activated_by_mouse is what tells them apart. Nothing is
#	done here that Play would refuse: a save that cannot be read is still
#	refused, by marked_save_path(), in the handler this calls.
func _on_ItemList_item_activated(index: int) -> void:
	_mark(index)
	if save_list.activated_by_mouse and not play_button.disabled:
		play_button.emit_signal("pressed")


#FUNCTION: Set up a new game
#Params: None
#Returns: Nothing; changes to the screen that asks what a new game needs
func _on_But_NewGame_pressed() -> void:
	var _err = get_tree().change_scene(NEW_GAME_SCENE)


func _on_But_Back_pressed() -> void:
	var _err = get_tree().change_scene(MENU_SCENE)
