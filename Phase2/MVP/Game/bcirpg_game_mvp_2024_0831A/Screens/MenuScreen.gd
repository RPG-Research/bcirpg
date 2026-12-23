#MENUSCREEN:
#	The game's entry screen: play, the characters the player has, the multiplayer
#	screen, the settings screen, what this is, and quitting. What a game needs
#	before it can start - a module, a genre, a character - is asked by the screen
#	that starts one (Screens/SinglePlayer and Screens/PlayerSelection), not here:
#	this screen only says where to go.
#	Characters is the one entry that is not about starting a game: it opens the
#	picker with no game in hand, so a character can be made or changed without
#	one being started - the picker says which it is by the door it came in by.
#	Quit is the one entry that can end something: a game left set aside by More
#	Options is still running, so quitting goes through GameCurrent's question.
#	The entries stand in the area the title leaves - the column is anchored from
#	the title's own bottom, 140, down to the bottom of the window - rather than
#	centered on the whole window: six entries ask 572 of the 580 that area has at
#	the largest text size the setting offers, and a column centered on the window
#	was drawn from 74, over the title's text (test_scripts/display_test.gd).

extends Control

#About is the one entry with nothing to go to: it puts a dialog up over this
#	screen rather than opening another.
const AboutDialog = preload("res://Screens/AboutDialog.tscn")

#The one dialog this screen puts up, kept so a second press reuses it.
var about_dialog = null

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	$VBoxContainer/But_SinglePlayer.call_deferred("grab_focus")


#FUNCTION: Say what this is and which version of it
#Params: None
#Returns: Nothing; the About dialog is put up over this screen
#Notes: The dialog is a child of this screen rather than of the root, which is
#	what gives it the player's theme: a Control under a screen inherits the theme
#	the screen is drawing in, and the singleton only hands a theme to the Controls
#	on the root (see Screens/QuitPrompt, which is shown from the root and is
#	handed one). The version is written once, in that dialog - it used to sit in
#	the corner of this screen and two others, at a different size in each.
#	The dialog is exclusive (Godot 3.5: popup_exclusive, set in its own scene),
#	so while it is up the menu behind it takes no input. Tab is what a two-key
#	player has, and without that Tab walks straight out of an open dialog and
#	onto a menu button nobody can see the focus on.
func _on_But_About_button_up() -> void:
	if about_dialog == null or not is_instance_valid(about_dialog):
		about_dialog = AboutDialog.instance()
		add_child(about_dialog)
	about_dialog.popup_centered_minsize()
