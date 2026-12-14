extends Reference

class_name PlayerSettingsTemplate

#Actual in-game genre options are now taken from the library via the GAL scripts.
#enum Genre_Option {FANTASY}

# Declare Setting Options, to be used inside of the settings menu
#These are what a setting is when neither the player's file nor the one this
#project ships carries it, so they are kept the same as
#_userFiles/PlayerPreferencesDefault.cfg: a build with no defaults file behaves
#like one with it.
#A player has no name until they give one: the character they make is named in
#the character editor, and an unnamed one is filed as "character".
var inputName = ""
var riskFactor = 2
var brightness = 5
var fontSize = 3.0
var volume = 5
#No sound has been made in this game yet, so nothing is captioned; the setting is
#kept here for the first sound effect.
var bClosedCaptions = false
#var genre_selection = Genre_Option.FANTASY
var genre_options = ["FANTASY"]
var genre_selection = genre_options[0]
var game_options = ["OPEND6"]
var game_selection = game_options[0]

#What a screen loads when no settings named a theme: the game's own look, so the
#Dark and Light themes in assets/Themes stay a choice rather than a fallback.
var themeFile = "res://assets/Themes/Lantern Theme/ui_controlNode_lantern_theme.tres"

func _ready():
	pass
	

