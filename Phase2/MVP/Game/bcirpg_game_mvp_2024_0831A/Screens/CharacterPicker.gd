#CHARACTERPICKER:
#	The characters the player has, and the way to make one. Choosing hands the
#	document to the new game screen, which starts the game with it: nothing is
#	read into the character here, so this screen only ever says *which*
#	character, never what is in one.
#	A character that will not read is listed with its error and written dim, the
#	way a save that will not read is - a broken file is something the player
#	should see rather than something that quietly went missing, and it is the
#	file worth being rid of, which is why the row is dimmed rather than disabled:
#	a disabled row cannot be selected at all (SinglePlayer.gd, the screen this
#	one was made like).
#	This is the editor's only door: New... opens it on a blank sheet and Edit...
#	opens it on the character selected, which is how one already made is changed;
#	both come back here, so what was just saved is in the list. New... is one
#	word for the reason the game header's Save and Menu are
#	(Documentation/GameFlow.md): the row carries five buttons and has to fit the
#	window at the largest text size the setting offers, where the two words are
#	wider than the window has room for beside the rest of the row.
#	The screen has two ways in, and says which it is on: from the menu's
#	Characters entry it is the characters themselves - kept, made, changed and
#	deleted, with no game in hand - and from the new game screen it is the
#	character step of starting one, which offers Choose as well. The path that
#	door leaves in GameCurrent.characters_return_path is both: it is what Back
#	returns to, and the difference between offering Choose and not, so the two
#	cannot be told apart differently in two places.
#	Deleting follows the saves list, which is the same shape: a character is a
#	file in user://characters, and a screen that lists files is where one is
#	taken away - with the question naming it first, and a file that will not
#	read still deletable, since that is the only thing left to do with it.
#	Which character the buttons act on is the row the player chose rather than
#	the list's selection, for the reason SinglePlayer.gd gives: Tab walks the
#	list - in Godot 3.5 a row's cursor and its selection are one thing, so the
#	walk moves the selection - and Tab is also the only way off the list, so a
#	player who wants the buttons past it has to walk to its last row. A button
#	reading the selection would therefore act on that row and no other. Enter on
#	a row, or a click, chooses it instead, and the chosen row is drawn filled so
#	the player can see what Choose, Edit and Delete are about to act on.

extends Control

const CharacterDocument = preload("res://gamePlay/CharacterDocument.gd")
const Game_Layer := preload("res://globalScripts/GSP_Lookups.gd")

const MENU_SCENE = "res://Screens/MenuScreen.tscn"
const NEW_GAME_SCENE = "res://Screens/PlayerSelection.tscn"
const EDITOR_SCENE = "res://Screens/CharacterEditor.tscn"

onready var session = get_node("/root/GameCurrent")
#The systems library, for what a row says about the sheet a character is written in
onready var GSP = Game_Layer.new()
onready var title = $Background/MarginContainer/Rows/Title
onready var character_list = $Background/MarginContainer/Rows/ItemList
onready var empty_label = $Background/MarginContainer/Rows/EmptyLabel
onready var choose_button = $Background/MarginContainer/Rows/Buttons/But_Choose
onready var edit_button = $Background/MarginContainer/Rows/Buttons/But_Edit
onready var delete_button = $Background/MarginContainer/Rows/Buttons/But_Delete
onready var delete_dialog = $DeleteDialog
onready var error_dialog = $ErrorDialog

var characters = []

#The row the buttons act on: the row the player chose, or -1 while nothing is
#	chosen. Not the list's selection - the keyboard's walk moves that, and it has
#	to reach the last row to get past the list at all - see _mark().
var marked = -1

#Where this screen was opened from, and therefore whether a game is in hand to
#	choose a character for. Read once in _ready, from the door itself.
var return_scene = MENU_SCENE
#Whether this screen is the character step of a new game rather than the
#	characters themselves.
var choosing = false
#The file the player agreed to delete, while the question is up.
var pending_delete = ""


func _ready() -> void:
	#The door: a path here is a screen that opened this one to choose a character
	#	with, and an empty one is the menu, which opened it to keep them.
	return_scene = str(session.characters_return_path)
	if return_scene == "":
		return_scene = MENU_SCENE
	choosing = return_scene != MENU_SCENE
	#Read once, like the editor's own fields: this instance has the door now. The
	#	editor comes back to a new instance of this screen, so begin_character()
	#	hands the door back on the way out - a picker that read nothing would be
	#	the menu's again, and the game that opened it would lose its Choose.
	session.characters_return_path = ""
	#What the screen is, said the same way the buttons are: Choose is what a game
	#	does with a character, and there is no game here when the menu opened it.
	title.text = "Choose a Character" if choosing else "Characters"
	choose_button.visible = choosing
	_refresh()


#FUNCTION: List the characters the player has
#Params: None
#Returns: Nothing; the character already chosen for the new game, if any, is
#	selected, so opening this screen twice does not lose the choice
func _refresh() -> void:
	characters = CharacterDocument.list_characters(CharacterDocument.DEFAULT_DIR)
	character_list.clear()
	var first_readable = -1
	var chosen_row = -1
	var chosen_path = str(session.pending_character_path)
	for record in characters:
		var text = ""
		if record.ok:
			var name_text = str(record.name)
			if name_text == "":
				name_text = str(record.id)
			text = "%s  —  %s" % [name_text, GSP.get_game_shown(str(record.system))]
		else:
			text = "%s  —  cannot be read: %s" % [record.id, record.error]
		character_list.add_item(text)
		var index = character_list.get_item_count() - 1
		character_list.set_item_metadata(index, record.path)
		#A character that cannot be read is written dim rather than disabled, for
		#	the reason the saves list gives: a disabled row cannot be selected at
		#	all, and this is a row the player has to be able to select - it is the
		#	one worth deleting, and nothing else can be done with it. Choose and
		#	Edit are what refuse it, not the row.
		if not record.ok:
			character_list.set_item_custom_fg_color(index, _dimmed())
		if record.ok and first_readable < 0:
			first_readable = index
		if str(record.path) == chosen_path:
			chosen_row = index
	empty_label.visible = characters.empty()
	#The screen rests on the character the new game was already told to use, and
	#	otherwise on the first one that reads - and rests *choosing* it, so the
	#	buttons say what they would act on rather than standing dimmed until the
	#	player points at something. select() is silent - it does not emit
	#	item_selected - so the mark is set here rather than left to the list to
	#	report. A character the new game was told to use is marked even when it no
	#	longer reads: the player has to see which one it was, and the buttons
	#	refuse it by themselves.
	var select = chosen_row if chosen_row >= 0 else first_readable
	if select >= 0:
		character_list.select(select)
	_mark(select)
	_focus_start()


#FUNCTION: Choose the character the buttons act on
#Params: index - the row that was chosen, or -1 for nothing
#Returns: Nothing; the row is drawn as chosen and the buttons follow it
#Notes: What choosing means is behind this: Enter on a row, a click and a double
#	click all arrive here, Enter as the list's own item_activated. Nothing here
#	does anything with a character: a row can be chosen, edited or deleted, so
#	what happens to it is what the button beside the list says, and the row says
#	which one that is by being drawn filled.
#	A row that will not read is not one Choose or Edit can act on - its file is
#	real, which is what Delete acts on, and its contents are not, which is what
#	the other two would act on. Delete is offered for any chosen row, because
#	the one that will not read is the one worth being rid of.
func _mark(index: int) -> void:
	marked = index
	_draw_the_mark()
	var reads = index >= 0 and index < characters.size() and characters[index].ok
	choose_button.disabled = not reads
	edit_button.disabled = not reads
	delete_button.disabled = index < 0


#FUNCTION: Draw which character is chosen
#Params: None
#Returns: Nothing; every row is given its colour again
#Notes: The walk's own highlight cannot say this - it is the same notion of a
#	current row - so the chosen row is painted instead, which is the one channel
#	the rows do not otherwise use (a character that cannot be read is dimmed, and
#	that is its text). A row that is both chosen and walked over is drawn as
#	chosen: measured, the row's own background goes over the selection's.
func _draw_the_mark() -> void:
	var colour = _chosen_colour()
	for index in character_list.get_item_count():
		character_list.set_item_custom_bg_color(index,
			colour if index == marked else Color(0, 0, 0, 0))


#FUNCTION: The colour a chosen character is painted in
#Params: None
#Returns: the theme's own selected row, made firm
#Notes: Taken from the theme rather than fixed here, so a theme that changes its
#	selected row changes this with it - the same reason _dimmed() reads the
#	list's text colour. The walk is drawn in that colour thinly, so the chosen
#	row is that colour filled: "the keyboard is here" against "this is the one".
func _chosen_colour() -> Color:
	var box = theme.get_stylebox("selected", "ItemList")
	var colour = theme.get_color("font_color", "ItemList")
	if box is StyleBoxFlat:
		colour = box.bg_color
	colour.a = min(1.0, max(0.35, colour.a * 4.0))
	return colour


#FUNCTION: The colour a character that cannot be read is written in
#Params: None
#Returns: the list's own text colour, faded
#Notes: Taken from the list rather than fixed here, so a theme that changes its
#	text colour changes this with it.
func _dimmed() -> Color:
	var colour = theme.get_color("font_color", "ItemList")
	colour.a = 0.5
	return colour


#FUNCTION: The character whose file Delete would remove
#Params: None
#Returns: the chosen row's path, whether or not it reads, or "" when no row is
#	chosen
#Notes: The chosen row rather than the list's selection: Delete is reached by
#	Tab, and a Tab past the list is what leaves it - the walk stops wherever it
#	stopped, not where the player meant - see _mark().
#	Nothing is asked about whether the character reads: a file that cannot be
#	read is exactly the file a player wants gone.
func _delete_path() -> String:
	if marked < 0 or marked >= characters.size():
		return ""
	return str(character_list.get_item_metadata(marked))


#FUNCTION: Where the keyboard starts
#Params: None
#Returns: Nothing
#Notes: Choosing is what the player came here to do when a game is in hand, so
#	that is where the keyboard starts; with no game, the keyboard starts on the
#	first thing that can be done with the chosen row, or on making one when that
#	row is not one the buttons can act on.
func _focus_start() -> void:
	if choosing and not choose_button.disabled:
		choose_button.call_deferred("grab_focus")
	elif not edit_button.disabled:
		edit_button.call_deferred("grab_focus")
	else:
		$Background/MarginContainer/Rows/Buttons/But_New.call_deferred("grab_focus")


#FUNCTION: The keyboard walking over the characters
#Params: index - the row the walk has reached
#Returns: Nothing; the buttons and the chosen row are left where they were
#Notes: Not a choice: the walk moves the list's selection because in Godot 3.5
#	there is no cursor to move on its own, and every Tab that walks also carries
#	the focus nearer the buttons. Choosing is Enter on the row, or a click, and
#	ItemList_Controls.walked_by_keyboard is what says which of the two this is.
func _on_ItemList_item_selected(index: int) -> void:
	if character_list.walked_by_keyboard:
		return
	_mark(index)


#FUNCTION: Enter on a row, or a double click on one
#Params: index - the row the keyboard is on
#Returns: Nothing; what opening a row means here
#Notes: The row is where a two-button player is standing when they mean it, so
#	Enter has to do something with it: the row is chosen first, and then it is
#	opened. With a game in hand that is choosing the character; with none it is
#	opening it in the editor, which is the one thing to do with a character that
#	is not being played. Both go through the same handlers the buttons use, and
#	both refuse a row that will not read there rather than here.
func _on_ItemList_item_activated(index: int) -> void:
	_mark(index)
	if choosing:
		_on_But_Choose_pressed()
	else:
		_on_But_Edit_pressed()


#FUNCTION: Play this character
#Params: None
#Returns: Nothing; the new game screen has the character and starts the game
func _on_But_Choose_pressed() -> void:
	var path = chosen_path()
	if path == "":
		return
	session.pending_character_path = path
	var _err = get_tree().change_scene(NEW_GAME_SCENE)


#FUNCTION: The character the buttons would choose
#Params: None
#Returns: its document's path, or "" when the chosen character does not read, or
#	none is chosen
func chosen_path() -> String:
	if marked < 0 or marked >= characters.size():
		return ""
	#Only a character that reads can be chosen, and the row no longer says so by
	#	being disabled - it has to be selectable in order to be deleted - so the
	#	record is what refuses it.
	if not characters[marked].ok:
		return ""
	return str(character_list.get_item_metadata(marked))


#FUNCTION: Ask the editor for a character
#Params: the document to open on, or "" for a blank sheet
#Returns: Nothing; the editor is told what to open on, and where to come back to
#Notes: The editor reads these when it starts, which is why they are set here
#	rather than passed: a screen is changed to by path, with no arguments.
#	Both of this screen's doors into the editor are this request - a blank sheet
#	for a new character, a document for one already made - so the editor needs no
#	notion of which door it came in by, only of what to open.
#	The editor's return is the one way out that comes back here, and what comes
#	back is a new instance of this screen, reading the door again: the door is
#	handed back with the request, or the picker would read an empty field and
#	take itself for the menu's, losing the Choose the game opened it for. The
#	menu's own door is that empty field, so only a game's is written back.
func begin_character(path: String) -> void:
	session.edit_character_path = path
	session.return_path = "res://Screens/CharacterPicker.tscn"
	session.characters_return_path = return_scene if choosing else ""


func _on_But_New_pressed() -> void:
	begin_character("")
	var _err = get_tree().change_scene(EDITOR_SCENE)


#FUNCTION: Change a character the player already has
#Params: None
#Returns: Nothing; the selected document is what the editor opens on, and it comes
#	back here, so what was just saved is in the list
#Notes: The editor is the file's one author (Documentation/CharacterSchema.md), so
#	this is the way a character is changed: no module in hand, and no game on.
func _on_But_Edit_pressed() -> void:
	var path = chosen_path()
	if path == "":
		return
	begin_character(path)
	var _err = get_tree().change_scene(EDITOR_SCENE)


#FUNCTION: Ask before deleting the chosen character
#Params: None
#Returns: Nothing; the question is put to the player
#Notes: The character is named in the question, because the row and the file are
#	the same thing and a player deleting one should see which. A file that cannot
#	be read says so: with nothing else to do with it, that is the reason to.
#	The chosen row rather than the selected one, for the reason SinglePlayer.gd
#	gives: Delete is reached by walking the list to its end, so the selection at
#	that moment is the last row whatever the player meant - see _mark().
func _on_But_Delete_pressed() -> void:
	if marked < 0 or marked >= characters.size():
		return
	var record = characters[marked]
	pending_delete = str(record.path)
	var name_text = str(record.get("name", ""))
	if name_text.strip_edges() == "":
		name_text = str(record.get("id", record.path))
	delete_dialog.dialog_text = ("Delete the character \"%s\"?\n\n"
		+ "The file is removed from user://characters, and a deleted character"
		+ " cannot be brought back."
		+ ("\n\nIt cannot be read, so this is the only thing to do with it."
			if not bool(record.get("ok", false)) else "")) % name_text
	delete_dialog.popup_centered_ratio(0.5)


#FUNCTION: Delete the character the player agreed to delete
#Params: None
#Returns: Nothing; the list is rebuilt without it
#Notes: The file is removed rather than the row, so what the screen shows after
#	this is what is actually on disk - the way SinglePlayer.gd deletes a save.
#	A file that will not go says why in its own dialog: a player who pressed
#	Delete has to be told when nothing happened.
func _on_DeleteDialog_confirmed() -> void:
	if pending_delete == "":
		return
	var path = pending_delete
	pending_delete = ""
	var removed = CharacterDocument.delete(path)
	if not removed.ok:
		error_dialog.dialog_text = str(removed.error)
		error_dialog.popup_centered_ratio(0.5)
		return
	#A character that was the one a new game was told to play is not one any
	#	more: the choice goes with the file, so the new game screen cannot be
	#	left holding a path that is gone.
	if str(session.pending_character_path) == path:
		session.pending_character_path = ""
	_refresh()


func _on_But_Back_pressed() -> void:
	var _err = get_tree().change_scene(return_scene)
