extends Node

# Declare new settings template object
var settingsInstance =  PlayerSettingsTemplate.new()
#The player's own settings. They live in user:// because that is the only place a
#running game may write: res:// is the project or the exported package, and is
#read-only in an export, which is why saving settings used to work in the editor
#and do nothing in the web build.
var settings_file = "user://PlayerPreferences.cfg"
#The settings this project ships, read and never written. A player who has never
#saved anything starts from these, so the game opens on the theme, genre and game
#this checkout was built with rather than on the template's own values.
var default_settings_file = "res://_userFiles/PlayerPreferencesDefault.cfg"

#The volume slider runs 0..10 (see Screens/SettingsMenuControl.tscn), and its
#value is the fraction of full volume the player asked for.
const VOLUME_MAX = 10.0
#AudioServer's bus 0 is Master; every sound the game plays goes through it.
const MASTER_BUS = 0
#The tone played while the volume slider moves: what it sounds like, and how
#often a drag may start it.
const PREVIEW_TONE_HZ = 880.0
const PREVIEW_TONE_MS = 90
const PREVIEW_TONE_FADE_MS = 5
const PREVIEW_TONE_SCALE = 0.4
const PREVIEW_SAMPLE_RATE = 22050
const PREVIEW_MIN_GAP_MS = 120

#The player the preview tone is played on, made the first time it is needed.
var preview_player: AudioStreamPlayer = null
var _last_preview_ms = -10000

func _ready() -> void:
	load_settings_file()
	apply_volume()

	#Config/ini:
func load_settings_file():
	#The player's saved settings, over the ones this project ships. Either file
	#may be missing: a game that has never been saved into, or a build that ships
	#no defaults.
	var saved = ConfigFile.new()
	var defaults = ConfigFile.new()
	var saved_found = saved.load(settings_file) == OK
	var defaults_found = defaults.load(default_settings_file) == OK
	if not saved_found && not defaults_found:
		#Neither file is there, so the template's own values are the settings.
		return
	#Preferences:
	settingsInstance.inputName = _setting(saved, defaults, "player_preferences", "player_name")
	settingsInstance.riskFactor = _setting(saved, defaults, "player_preferences", "risk_threshold")
	#Genre and game system; the template's values stand in for files without these keys:
	settingsInstance.genre_selection = _setting(saved, defaults, "player_preferences", "genre_selection", settingsInstance.genre_selection)
	settingsInstance.game_selection = _setting(saved, defaults, "player_preferences", "game_selection", settingsInstance.game_selection)
	#Controls:
	settingsInstance.fontSize = _setting(saved, defaults, "visual_controls", "font_size")
	settingsInstance.brightness = _setting(saved, defaults, "visual_controls", "brightness")
	#General Settings:
	settingsInstance.volume = _setting(saved, defaults, "general_settings", "volume", settingsInstance.volume)
	settingsInstance.bClosedCaptions = _setting(saved, defaults, "general_settings", "closed_captions")
	#Theme:
	#settingsInstance.themeChoice = config.get_value("theme", "theme_selection")
	#Every screen loads settingsInstance.themeFile and styles itself with what it
	#gets back, so a settings file naming a theme this checkout does not have
	#leaves the template's own theme in place rather than handing screens nothing.
	var chosen_theme = str(_setting(saved, defaults, "theme", "theme_selection", ""))
	if chosen_theme != "" && ResourceLoader.exists(chosen_theme):
		settingsInstance.themeFile = chosen_theme
	elif chosen_theme != "":
		print("Theme not found: " + chosen_theme + "; using " + settingsInstance.themeFile)

	#load_themeFile()

#FUNCTION: Read one setting
#Returns: the player's own value for it when they have saved one, the value this
#	project ships when they have not, and the template's value when neither file
#	carries it.
func _setting(saved: ConfigFile, defaults: ConfigFile, section: String, key: String, fallback = null):
	if saved.has_section_key(section, key):
		return saved.get_value(section, key)
	if defaults.has_section_key(section, key):
		return defaults.get_value(section, key)
	return fallback

#Put the player's volume on the Master bus, which every sound the game plays
#goes through. Called when the settings file is read and each time the volume
#slider moves, so the setting is in force before any sound has been played and
#the code that plays a sound never has to ask for it.
func apply_volume() -> void:
	var wanted = float(settingsInstance.volume)
	#0 on the slider means silence: mute the bus rather than ask it for the
	#-inf dB that linear2db(0) would give it.
	AudioServer.set_bus_mute(MASTER_BUS, wanted <= 0.0)
	if wanted > 0.0:
		AudioServer.set_bus_volume_db(MASTER_BUS, linear2db(wanted / VOLUME_MAX))


#FUNCTION: Play a tone at the volume being set
#Params: None
#Returns: None
#Notes: The tone goes on the Master bus, which is where the setting itself goes,
#	so it comes out at the level the player just moved to without this having to
#	work it out. A drag sends a change for every step it passes, so a call within
#	PREVIEW_MIN_GAP_MS of the last one is dropped rather than machine-gunning the
#	tone; a drag slow enough to hear is heard all the way.
func preview_volume() -> void:
	var now = OS.get_ticks_msec()
	if now - _last_preview_ms < PREVIEW_MIN_GAP_MS:
		return
	_last_preview_ms = now
	if preview_player == null:
		preview_player = AudioStreamPlayer.new()
		preview_player.name = "VolumePreview"
		#Master: the bus apply_volume() just set, so the tone is at the new level.
		preview_player.bus = "Master"
		preview_player.stream = volume_tone()
		add_child(preview_player)
	preview_player.play()


#FUNCTION: The tone the volume preview plays
#Params: None
#Returns: a short tone
#Notes: The game ships no sound files and this needs one sound, so it is made
#	here: a sine with its ends faded, which is what keeps it from clicking, at
#	well under full scale so a tone at full volume still has headroom.
static func volume_tone() -> AudioStreamSample:
	var frames = int(PREVIEW_SAMPLE_RATE * PREVIEW_TONE_MS / 1000.0)
	var fade_frames = int(PREVIEW_SAMPLE_RATE * PREVIEW_TONE_FADE_MS / 1000.0)
	var data = PoolByteArray()
	data.resize(frames * 2)
	for i in range(frames):
		var fade = min(1.0, float(min(i, frames - 1 - i)) / float(fade_frames))
		var wave = sin(TAU * PREVIEW_TONE_HZ * float(i) / float(PREVIEW_SAMPLE_RATE))
		var value = int(wave * fade * PREVIEW_TONE_SCALE * 32767.0)
		#A 16-bit sample is two bytes, little end first.
		data[i * 2] = value & 0xFF
		data[i * 2 + 1] = (value >> 8) & 0xFF
	var tone = AudioStreamSample.new()
	tone.format = AudioStreamSample.FORMAT_16_BITS
	tone.mix_rate = PREVIEW_SAMPLE_RATE
	tone.stereo = false
	tone.data = data
	return tone

func load_themeFile() -> void:
	#DKM TEMP: this shouldn't be hard-coded:
#	if(settingsInstance.themeChoice == 1):
#		settingsInstance.themeFile = "res://assets/ui_controlNode_light_theme.tres"
#	else:
#		settingsInstance.themeFile = "res://assets/ui_controlNode_dark_theme.tres"

	#settingsInstance.themeFile =  "res://assets/Themes/" + settingsInstance.themeChoice
	pass

func load_fontSize(theme):
	if theme == null:
		return
	var fontToUse
	match settingsInstance.fontSize:
		1.0:
			fontToUse = load("res://assets/liberation_serif.tres")
		2.0:
			fontToUse = load("res://assets/liberation_serif_20pt.tres")
		3.0:
			fontToUse = load("res://assets/liberation_serif_30pt.tres")
		4.0:
			fontToUse = load("res://assets/liberation_serif_40pt.tres")
		_:
			fontToUse = load("res://assets/liberation_serif_50pt.tres")
			
	#The theme's default covers any control type this list misses; the types named
	#here are the ones the themes define a font for, which wins over the default.
	#OptionButton and PopupMenu are the two that were missing: the settings
	#screen's three dropdowns and the list they open kept the theme's own size
	#while everything around them read at the chosen one.
	theme.default_font = fontToUse
	theme.set_font("font","font", fontToUse)
	theme.set_font("font","Button", fontToUse)
	theme.set_font("font","CheckBox", fontToUse)
	theme.set_font("font","ItemList", fontToUse)
	theme.set_font("font","Label", fontToUse)
	theme.set_font("font","LineEdit", fontToUse)
	theme.set_font("font","OptionButton", fontToUse)
	theme.set_font("font","PopupMenu", fontToUse)
	theme.set_font("font","Tabs", fontToUse)
	theme.set_font("font","TextEdit", fontToUse)
