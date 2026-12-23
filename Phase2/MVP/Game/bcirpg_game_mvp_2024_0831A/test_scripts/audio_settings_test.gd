#AUDIO SETTINGS TEST:
#	Headless test for the volume setting. It checks the three places the setting
#	has to be right: the Master bus when the game starts (before any sound has
#	been played), the slider when the settings screen opens (it used to open on
#	its scene default, whatever the file said), and the sound while the slider
#	moves. Nothing here saves: the test reads the settings file before and after
#	to prove that opening the screen and dragging the slider leave the player's
#	file alone, because only Save writes it.
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/audio_settings_test.tscn
#	Exits non-zero on failure.

extends Node

const Settings_Scene = preload("res://Screens/SettingsMenuControl.tscn")
#The player's own settings file, and the one the project ships that stands in
#until they save their own (see the singleton for the two).
const SAVED_SETTINGS = "user://PlayerPreferences.cfg"
const SHIPPED_SETTINGS = "res://_userFiles/PlayerPreferencesDefault.cfg"
const VOLUME_SLIDER = "Background/MarginContainer/Rows/SettingsScroll/GroupColumns/ColumnLeft/RootVboxGeneralSettings/VBoxContainer/VolumeSlider"
const BRIGHTNESS_SLIDER = "Background/MarginContainer/Rows/SettingsScroll/GroupColumns/ColumnLeft/RootVboxVisualControls/VisualControlsVBox/BrightnessSlider"

#What the singleton applies the setting to: audio bus 0 is Master, and the
#slider's 10 is the full volume the player is asking for.
const MASTER_BUS = 0
const VOLUME_MAX = 10.0

var failures = 0
var saveObject = null
var settings = null
var screen = null
var shipped_before = ""
var saved_before = ""
var stored = 0.0


func _ready() -> void:
	yield(get_tree(), "idle_frame")
	_run()
	get_tree().quit(failures)


func _run() -> void:
	print("--- audio settings test ---")
	saveObject = get_node("/root/GlobalSaveInstance")
	settings = saveObject.settingsInstance
	shipped_before = _text_of(SHIPPED_SETTINGS)
	saved_before = _text_of(SAVED_SETTINGS)
	stored = float(settings.volume)

	#What is in effect is what the game read: the player's own file when there is
	#one, and the file the project ships when there is not.
	var config = ConfigFile.new()
	if config.load(SAVED_SETTINGS) != OK:
		config.load(SHIPPED_SETTINGS)
	_check(_close(float(config.get_value("general_settings", "volume")), stored),
		"the volume in the settings file in effect is the volume the game reads")

	#The setting is in force from the start of the game, so a sound played
	#before anyone opens the settings screen is already at the player's volume.
	_check(AudioServer.is_bus_mute(MASTER_BUS) == (stored <= 0.0),
		"the Master bus is muted exactly when the saved volume is silence")
	_check(_close(AudioServer.get_bus_volume_db(MASTER_BUS), linear2db(stored / VOLUME_MAX)),
		"and otherwise carries the saved volume as its own level")

	#Because the level lives on the bus, a sound the game plays goes through it
	#without the code that plays the sound having to ask for the setting.
	var player = AudioStreamPlayer.new()
	add_child(player)
	_check(player.bus == "Master" and AudioServer.get_bus_index(player.bus) == MASTER_BUS,
		"a sound the game plays goes through the bus the setting is on")

	#The settings screen draws what the file holds, not its own scene defaults.
	screen = Settings_Scene.instance()
	add_child(screen)
	var volume_slider = screen.get_node(VOLUME_SLIDER)
	_check(_close(volume_slider.value, stored),
		"the settings screen opens with the saved volume on the slider")
	_check(_close(screen.get_node(BRIGHTNESS_SLIDER).value, float(settings.brightness)),
		"and the saved brightness on its slider")

	#Moving the slider is heard as it moves, and Save then writes that value.
	volume_slider.value = 7.0
	_check(_close(float(settings.volume), 7.0),
		"moving the slider is the new setting")
	_check(_close(AudioServer.get_bus_volume_db(MASTER_BUS), linear2db(7.0 / VOLUME_MAX)),
		"and the sound follows it while the slider moves")
	_check(saveObject.preview_player != null and saveObject.preview_player.bus == "Master",
		"and the level being set is played, on the bus the setting is on")
	_check(saveObject._last_preview_ms > 0,
		"at the moment the slider moves")
	volume_slider.value = VOLUME_MAX
	_check(_close(AudioServer.get_bus_volume_db(MASTER_BUS), 0.0),
		"the top of the slider is the bus at full volume")
	volume_slider.value = 0.0
	_check(AudioServer.is_bus_mute(MASTER_BUS),
		"and the bottom of it is the bus muted")

	#The preview tone is made rather than shipped: the game has no sound files.
	var tone = saveObject.volume_tone()
	_check(tone != null and tone.format == AudioStreamSample.FORMAT_16_BITS
			and tone.mix_rate == saveObject.PREVIEW_SAMPLE_RATE,
		"the tone played is a 16-bit sample at the rate it was built for")
	_check(tone.data.size() == int(saveObject.PREVIEW_SAMPLE_RATE
			* saveObject.PREVIEW_TONE_MS / 1000.0) * 2,
		"and is as long as the tone should be, two bytes to a frame")
	#A tone of silence would pass everything above, so hear it: the loudest frame
	#is the scale it was built at, and never past it.
	var loudest = 0
	for i in range(tone.data.size() / 2):
		var frame = tone.data[i * 2] | (tone.data[i * 2 + 1] << 8)
		if frame >= 32768:
			frame = frame - 65536
		loudest = max(loudest, abs(frame))
	var full_scale = int(saveObject.PREVIEW_TONE_SCALE * 32767.0)
	_check(loudest > int(full_scale * 0.9) and loudest <= full_scale,
		"and it is a tone at the scale it was built at, not silence")

	#A drag moves the slider through every step, so a tone asked for again within
	#the gap is dropped rather than machine-gunned; one after the gap is played.
	var stamped = saveObject._last_preview_ms
	saveObject.preview_volume()
	_check(saveObject._last_preview_ms == stamped,
		"a second tone inside the gap is dropped")
	OS.delay_msec(saveObject.PREVIEW_MIN_GAP_MS + 40)
	saveObject.preview_volume()
	_check(saveObject._last_preview_ms > stamped,
		"and one after it is played")

	#Dragging a slider is not saving: neither the player's file nor the shipped one.
	_check(_text_of(SAVED_SETTINGS) == saved_before,
		"opening the screen and moving the slider did not write the player's settings file")
	_check(_text_of(SHIPPED_SETTINGS) == shipped_before,
		"and did not write the settings file the project ships")


func _text_of(path: String) -> String:
	var file = File.new()
	if not file.file_exists(path):
		return ""
	file.open(path, File.READ)
	var text = file.get_as_text()
	file.close()
	return text


func _close(a: float, b: float) -> bool:
	return abs(a - b) < 0.0001


func _check(condition: bool, what: String) -> void:
	if condition:
		print("PASS  " + what)
	else:
		failures = failures + 1
		print("FAIL  " + what)
