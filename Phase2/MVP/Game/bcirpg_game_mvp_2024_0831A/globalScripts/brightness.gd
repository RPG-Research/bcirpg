#BRIGHTNESS:
#	The player's brightness setting, put on the screen. The game draws in 2D and
#	has no lighting to turn down, so brightness is a dimming overlay over
#	everything: 5, the shipped default, leaves the screen as authored and each
#	step down lays a little more black over it. It is an autoload so one overlay
#	covers every screen, including the ones that are swapped in and out during
#	play, and it is listed last in project.godot's autoloads so that
#	GlobalSaveInstance has read the settings file before this reads it.

extends Node

#The slider's range (see Screens/SettingsMenuControl.tscn), and how dark the
#bottom of it is. The top of the range is the screen as authored.
const BRIGHTNESS_MAX = 5.0
const DIM_AT_LOWEST = 0.66
#Above anything the game itself draws.
const OVERLAY_LAYER = 128

var screen_dim: ColorRect


#FUNCTION: An overlay's opacity for a brightness setting
#Params: the setting, 1..5
#Returns: 0.0 at the top of the range, DIM_AT_LOWEST at the bottom, and evenly
#	between them
#Notes: Pure and static, so what a setting looks like can be checked without a
#	window.
static func dim_alpha(brightness: float) -> float:
	var steps_above_lowest = clamp(float(brightness), 1.0, BRIGHTNESS_MAX) - 1.0
	return (1.0 - steps_above_lowest / (BRIGHTNESS_MAX - 1.0)) * DIM_AT_LOWEST


func _ready() -> void:
	var overlay = CanvasLayer.new()
	overlay.name = "BrightnessOverlay"
	overlay.layer = OVERLAY_LAYER
	screen_dim = ColorRect.new()
	screen_dim.name = "Dim"
	screen_dim.color = Color(0.0, 0.0, 0.0, 0.0)
	#The overlay is to look at, not to click: everything under it stays reachable.
	screen_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen_dim.anchor_right = 1.0
	screen_dim.anchor_bottom = 1.0
	overlay.add_child(screen_dim)
	add_child(overlay)
	apply()


#FUNCTION: Put the player's brightness on the screen
#Params: None
#Returns: None
#Notes: Called when the settings file is read and each time the slider moves, so
#	the setting is in force before any screen is shown.
func apply() -> void:
	apply_brightness(float(GlobalSaveInstance.settingsInstance.brightness))


#FUNCTION: Dim the screen to a given brightness
#Params: the setting, 1..5
#Returns: None
#Notes: Takes the value rather than reading it, so a caller that already has it
#	can hand it over and a test can check the overlay without a settings file.
func apply_brightness(brightness: float) -> void:
	if screen_dim == null:
		return
	screen_dim.color = Color(0.0, 0.0, 0.0, dim_alpha(brightness))
