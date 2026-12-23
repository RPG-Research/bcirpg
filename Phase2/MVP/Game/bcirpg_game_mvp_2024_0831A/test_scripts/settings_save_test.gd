#SETTINGS SAVE TEST:
#	Headless test for the settings screen's Save button: that it writes the
#	player's own settings file, the one under user:// that an export can write,
#	and never the copy the project ships in res:// (writing to res:// is what made
#	Save do nothing in the web build). The singleton is pointed at a test file for
#	the save, so a run never touches the player's real settings.
#	It holds the rest of the screen to the two-key rule as well
#	(Documentation/TwoKeyInterface.md): that the four sliders show where the
#	keyboard is, and that Enter - the second of the two keys - steps each of them
#	and wraps it round at the top rather than stopping there, which is the only
#	way a slider is set by a player who has no arrow keys.
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/settings_save_test.tscn
#	Exits non-zero on failure.

extends Node

const Settings_Scene = preload("res://Screens/SettingsMenuControl.tscn")
const TEST_SETTINGS = "user://test_saved_settings.cfg"
const SHIPPED_SETTINGS = "res://_userFiles/PlayerPreferencesDefault.cfg"
const NAME_EDIT = "Background/MarginContainer/Rows/SettingsScroll/GroupColumns/ColumnRight/RootVboxPlayerPreferences/VBoxPlayerPreferances/DisplayNameLineEdit"
const FONT_SLIDER = "Background/MarginContainer/Rows/SettingsScroll/GroupColumns/ColumnLeft/RootVboxVisualControls/VisualControlsVBox/FontSizeSlider"
const FONT_SIZE_LABEL = "Background/MarginContainer/Rows/SettingsScroll/GroupColumns/ColumnLeft/RootVboxVisualControls/VisualControlsVBox/HBoxFontSize/FontLabel"
const NOTICE = "Background/MarginContainer/Rows/Notice"

var failures = 0
var saveObject = null
var screen = null
var shipped_before = ""


func _ready() -> void:
	yield(get_tree(), "idle_frame")
	yield(_run(), "completed")
	get_tree().quit(failures)


func _run() -> void:
	print("--- settings save test ---")
	saveObject = get_node("/root/GlobalSaveInstance")
	shipped_before = _text_of(SHIPPED_SETTINGS)
	_remove(TEST_SETTINGS)
	#The screen saves to the singleton's file, which is where a test may point it.
	saveObject.settings_file = TEST_SETTINGS

	screen = Settings_Scene.instance()
	add_child(screen)
	#The screen puts the keyboard on Back a frame after it is shown: the grab is
	#	deferred in its _ready (SettingsMenuConfig), and a deferred call is flushed
	#	at the end of the next frame. Waited out here, because a key sent in the
	#	frame the screen was added would be delivered after that grab had taken the
	#	keyboard back - landing on Back, whose button_up leaves the screen.
	yield(get_tree(), "idle_frame")
	var name_edit = screen.get_node(NAME_EDIT)

	#The screen opens in the player's own theme and text size, rather than the
	#theme its own scene carries, which is what it used to show until Save.
	_check(screen.theme != null and screen.theme.resource_path == saveObject.settingsInstance.themeFile,
		"the screen opens in the theme the player has chosen")
	#The theme's own font, at the size the player chose: the theme picks the face
	#and the setting says how big to draw it.
	var labels_font = screen.theme.get_font("font", "Label")
	var chosen_size = float(saveObject.settingsInstance.fontSize)
	_check(_reads_in_theme_face(labels_font, chosen_size),
		"and reads in the theme's own font, at the size the player has chosen")
	#The dropdowns are controls of their own types, and the size has to name them
	#or they keep the theme's own size while everything around them grows.
	var dropdown_font = screen.theme.get_font("font", "OptionButton")
	var popup_font = screen.theme.get_font("font", "PopupMenu")
	_check(_reads_in_theme_face(dropdown_font, chosen_size)
			and _reads_in_theme_face(popup_font, chosen_size),
		"and the dropdowns, and the list they open, read at it too")

	#The setting is a step, not a size: what each step asks for is the game's own
	#ladder, and its ends are the sizes the setting offered before it had halves.
	_check(saveObject.text_size_for(1.0) == 16 and saveObject.text_size_for(4.0) == 50,
		"the steps of the setting ask for sizes from 16pt to 50pt")
	_check(saveObject.text_size_for(2.5) != saveObject.text_size_for(3.0),
		"with a size of its own at each half step")
	_check(saveObject.text_size_for(0.0) == 16 and saveObject.text_size_for(9.0) == 50,
		"and a setting from outside the range clamped to the ends of it")

	#What the dropdowns show is the library's own id, as the library spells it,
	#	with the English name it gives it after: the values were never lower-cased,
	#	and the id is still what the row leads with and what the setting stores.
	for dropdown in [screen.genre_dropdown, screen.game_dropdown]:
		var ids_as_spelled = true
		for i in range(dropdown.get_item_count()):
			var text = dropdown.get_item_text(i)
			if text.get_slice("  —  ", 0) != text.get_slice("  —  ", 0).to_upper():
				ids_as_spelled = false
		_check(dropdown.get_item_count() > 0 and ids_as_spelled,
			"the dropdown shows the library's own id and the name it gives it")
	#The value on the slider is a step, and the label over it says what the step is
	#drawn at: the only place the player can see what they are choosing.
	_check(_size_label(screen) == "Font Size: " + str(saveObject.text_size_for(chosen_size)) + "pt",
		"the label over the slider says the size the step is asking for")
	screen.get_node(FONT_SLIDER).value = 4.0
	_check(labels_font == null or _reads_in_theme_face(screen.theme.get_font("font", "Label"), 4.0),
		"choosing a size re-reads the screen at it")
	_check(_size_label(screen) == "Font Size: 50pt",
		"and the label over the slider follows it")
	screen.get_node(FONT_SLIDER).value = chosen_size

	#The sliders show where the keyboard is. The theme gives a slider no focus cue
	#of its own - no focus stylebox, and its highlighted grabber is the ordinary
	#one - so each draws a ring while it holds the focus.
	var sliders = [screen.NRiskVar, screen.FontVar, screen.BrightnessVar, screen.VolumeVar]
	var quiet_at_rest = true
	for slider in sliders:
		var ring = slider.get_node_or_null("FocusRing")
		if ring == null or ring.visible:
			quiet_at_rest = false
	_check(quiet_at_rest, "every slider carries a focus ring, and shows none at rest")
	screen.FontVar.grab_focus()
	_check(screen.FontVar.get_node("FocusRing").visible,
		"tabbing to a slider shows where the keyboard has landed")
	screen.BrightnessVar.grab_focus()
	_check(screen.BrightnessVar.get_node("FocusRing").visible
			and not screen.FontVar.get_node("FocusRing").visible,
		"and tabbing on moves the cue with it")

	#The cue is drawn on the slider's own rect, not around it. A scroller shows the
	#	rect of the control it has scrolled to and nothing outside it, so a cue that
	#	stood out by even three pixels lost its border at whichever edge the list
	#	was scrolled to - the settings screen's sliders had no left border, the list
	#	having been scrolled to put them at its left edge. Checked in the pixels,
	#	because that is what the player saw: the cue is on all four edges of the
	#	slider, and no part of it is drawn outside the slider.
	var cued = true
	for slider in sliders:
		slider.grab_focus()
		var ring = slider.get_node("FocusRing").get_global_rect()
		var own = slider.get_global_rect()
		if ring.position.x < own.position.x or ring.position.y < own.position.y \
				or ring.position.x + ring.size.x > own.position.x + own.size.x \
				or ring.position.y + ring.size.y > own.position.y + own.size.y:
			cued = false
	_check(cued, "no part of a slider's focus cue is drawn outside the slider")
	screen.FontVar.grab_focus()
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	var shot = get_viewport().get_texture().get_data()
	shot.flip_y()
	shot.lock()
	var box = screen.FontVar.get_global_rect()
	var edges = [
		["left", int(box.position.x) + 1, int(box.position.y + box.size.y / 2.0)],
		["right", int(box.position.x + box.size.x) - 2, int(box.position.y + box.size.y / 2.0)],
		["top", int(box.position.x + box.size.x / 2.0), int(box.position.y) + 1],
		["bottom", int(box.position.x + box.size.x / 2.0), int(box.position.y + box.size.y) - 2],
	]
	for edge in edges:
		var drawn = shot.get_pixel(edge[1], edge[2])
		_check(_is_the_cue(drawn),
			"the cue is drawn on the " + str(edge[0]) + " edge of a focused slider, at "
				+ str(edge[1]) + "," + str(edge[2]) + " (" + drawn.to_html(false) + ")")
	shot.unlock()

	#What a row hands to the setting is the id, not the label the player read: the
	#	value is what a character, a module and a save are written in. Checked here
	#	rather than with the other dropdown checks because this one saves the
	#	instance, which re-reads the display, and the pixel checks above are read
	#	off the layout that would then be waiting to be laid out again.
	screen.game_dropdown.select(1)
	screen.genre_dropdown.select(1)
	screen.saveToInstance()
	_check(str(saveObject.settingsInstance.game_selection) == "BFRPG"
			and str(saveObject.settingsInstance.genre_selection) == "SCIENCE_FICTION",
		"a dropdown hands the setting the library's id, not the label the player read")

	#Enter is the second key, and it is what sets a slider: a press steps the
	#	slider by its own step, and at the top it wraps round to the bottom, so the
	#	whole range is reachable with the two keys the game is for. A slider moves
	#	on the arrow keys by itself, and a two-button interface has none.
	var sliders_at = {}
	for slider in sliders:
		sliders_at[slider] = slider.value
	var ends = [[screen.FontVar, 4.0, 1.0], [screen.BrightnessVar, 5.0, 1.0],
		[screen.NRiskVar, 5.0, 1.0], [screen.VolumeVar, 10.0, 0.0]]
	for entry in ends:
		var slider = entry[0]
		slider.value = entry[1]
		slider.grab_focus()
		_press_enter()
		yield(get_tree(), "idle_frame")
		_check(is_equal_approx(slider.value, entry[2]),
			"Enter at the top of a slider wraps it round to the bottom rather than stopping there")
		_check(slider.get_focus_owner() == slider,
			"and the slider keeps the keyboard when it wraps")
	#Away from the top it steps by the step it is set in, rather than jumping to
	#	the end - and the label over the font size slider says where it has got to.
	screen.FontVar.value = 2.5
	screen.FontVar.grab_focus()
	_press_enter()
	yield(get_tree(), "idle_frame")
	_check(is_equal_approx(screen.FontVar.value, 3.0),
		"Enter on a slider steps it by the step the slider is set in")
	_check(_size_label(screen) == "Font Size: 30pt",
		"and the label over the font size slider follows the key press")
	for slider in sliders:
		slider.value = sliders_at[slider]

	#Saving with a name writes the file.
	name_edit.text = "Test Player"
	screen._on_SaveButton_pressed()

	_check(File.new().file_exists(TEST_SETTINGS),
		"Save writes the player's settings file under user://, which an export can write")
	var written = ConfigFile.new()
	written.load(TEST_SETTINGS)
	_check(written.get_value("player_preferences", "player_name") == "Test Player",
		"with the name that was on the screen")
	_check(written.has_section_key("general_settings", "volume")
			&& written.has_section_key("theme", "theme_selection"),
		"and the rest of the settings with it")
	_check(written.get_value("theme", "theme_selection") == saveObject.settingsInstance.themeFile,
		"naming the theme the screen is showing")
	_check(_text_of(SHIPPED_SETTINGS) == shipped_before,
		"and leaves the settings file the project ships untouched")
	_check(screen.get_node(NOTICE).text == "", "and says nothing, because the save went through")

	#A settings file is filed under the player's name, so an empty one saves nothing
	#- and the screen says so where the player is looking, not only in the log.
	_remove(TEST_SETTINGS)
	name_edit.text = ""
	screen._on_SaveButton_pressed()
	_check(not File.new().file_exists(TEST_SETTINGS),
		"an empty name is refused rather than saved")
	_check(screen.get_node(NOTICE).text != "",
		"and the refusal is shown on the screen, not just printed to the log")

	_remove(TEST_SETTINGS)


#The face the theme in force draws its text in - the Lantern theme's own font.
#What the game resizes is this, not one of the size files it ships.
const THEME_FACE = "res://assets/l_10646.ttf"


#FUNCTION: Whether a font is the theme's own face, at the size a setting asks for
#Params: font - the font a control resolved; setting - the text-size setting
#Returns: true when it is that face at that size
func _reads_in_theme_face(font, setting: float) -> bool:
	return font is DynamicFont and font.font_data != null \
		and font.font_data.resource_path == THEME_FACE \
		and font.size == saveObject.text_size_for(setting)


func _size_label(screen) -> String:
	return str(screen.get_node(FONT_SIZE_LABEL).text)


func _text_of(path: String) -> String:
	var file = File.new()
	if not file.file_exists(path):
		return ""
	file.open(path, File.READ)
	var text = file.get_as_text()
	file.close()
	return text


func _remove(path: String) -> void:
	var directory = Directory.new()
	if directory.file_exists(path):
		directory.remove(path)


#FUNCTION: Press Enter the way a window does
#Params: None
#Returns: Nothing; the caller waits a frame out before reading the value
#Notes: Headless there is no keyboard, so the event goes to the input queue the
#	way a window hands one over, and it is buffered rather than handed to the
#	controls in the same call - hence the frame the caller waits. The release is
#	queued behind it so the key is not left down for the rest of the run.
func _press_enter() -> void:
	var pressed = InputEventAction.new()
	pressed.action = "ui_accept"
	pressed.pressed = true
	Input.parse_input_event(pressed)
	var released = InputEventAction.new()
	released.action = "ui_accept"
	released.pressed = false
	Input.parse_input_event(released)


#FUNCTION: Whether a pixel is the amber the focus cue is drawn in
#Params: colour - the pixel, read off the rendered screen
#Returns: true when it is that amber, allowing for the edge of a rounded corner
#Notes: The colour is Slider_Controls' own, read the way the slider draws with it
#	so that a change there is not a test that has to be changed too. It is all
#	three themes' cue: the Dark and Light themes have no focus stylebox, so this
#	is the one thing that cues on every theme the game ships.
func _is_the_cue(colour: Color) -> bool:
	var cue = screen.FontVar.FOCUS_COLOUR
	return abs(colour.r - cue.r) < 0.25 and abs(colour.g - cue.g) < 0.25 \
		and abs(colour.b - cue.b) < 0.25


func _check(condition: bool, what: String) -> void:
	if condition:
		print("PASS  " + what)
	else:
		failures = failures + 1
		print("FAIL  " + what)
