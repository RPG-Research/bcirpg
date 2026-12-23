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

#The text-size setting: the smallest step it takes, the largest, and the step
#between them. What each step means is the ladder below, not the number itself.
const TEXT_SIZE_MIN = 1.0
const TEXT_SIZE_MAX = 4.0
const TEXT_SIZE_STEP = 0.5

#The size each step of the setting asks for, smallest first: one rung per half
#step, from 16pt to 50pt. The ends are the sizes the setting offered when it ran
#from 1 to 5, and 3.0 - what this project ships - is the 30pt it has always meant.
#The steps are finer at the small end than at the large one, which is where a
#reader who is moving the setting needs them.
const TEXT_SIZES = [16, 18, 20, 24, 30, 38, 50]

#The control types the themes name a font for. A type they name wins over the
#theme's default, so a type left out of this list keeps the theme's own size while
#everything around it follows the setting - which is what the dropdowns and the
#list they open did until OptionButton and PopupMenu were added here.
const FONT_TYPES = ["font", "Button", "CheckBox", "ItemList", "Label", "LineEdit",
	"OptionButton", "PopupMenu", "Tabs", "TextEdit", "TooltipLabel", "Tree"]

#The control types that draw a mark of their own inside their box, and the four
#marks the engine names for each: a CheckBox is ticked, a CheckButton is a radio.
#The marks are icons rather than text, so the size setting reaches them by being
#redrawn (load_box_marks) and not by naming a font for them.
const MARKED_TYPES = ["CheckBox", "CheckButton"]
const MARK_STATES = ["checked", "unchecked", "radio_checked", "radio_unchecked"]

#A dialog's title is the one piece of text a theme names in an item of its own
#(WindowDialog/fonts/title_font), and it is drawn in a band the theme sizes with a
#constant beside it (WindowDialog/constants/title_height). Neither is a font item,
#so neither is covered by FONT_TYPES; both are set with the font instead. This is
#the air the band keeps above and below the title.
const TITLE_BAR_AIR = 12

#The fonts the size setting has asked for, by the theme's own font and the size, so
#that opening screen after screen reuses one font rather than making a new one - and
#a new glyph atlas with it - every time.
var _sized_fonts = {}

#The player the preview tone is played on, made the first time it is needed.
var preview_player: AudioStreamPlayer = null
var _last_preview_ms = -10000

func _ready() -> void:
	load_settings_file()
	apply_volume()
	#Every screen the game shows draws in the player's theme and text size,
	#wherever it comes from: the main scene, a screen swapped in by a menu, or the
	#game scene added back from More Options. Screens used to have to remember to
	#do this themselves, and the ones that forgot - New Game, Load Game, the
	#multiplayer screen - kept the theme their own scene carries, at the size it
	#was saved with.
	get_tree().connect("node_added", self, "_on_node_added")
	_show_open_screens()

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
	#Every screen is shown in settingsInstance.themeFile (see apply_display), so a
	#settings file naming a theme this checkout does not have leaves the template's
	#own theme in place rather than handing screens nothing.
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

#FUNCTION: How big the text-size setting asks for the text to be drawn
#Params: setting - the player's font_size
#Returns: the size in points it stands for
#Notes: A settings file written when the setting ran from 1 to 5, or edited by
#	hand, is clamped to the ends of the range rather than read as a step the
#	ladder no longer has.
func text_size_for(setting) -> int:
	var step = TEXT_SIZE_MIN
	if typeof(setting) == TYPE_REAL or typeof(setting) == TYPE_INT:
		step = clamp(float(setting), TEXT_SIZE_MIN, TEXT_SIZE_MAX)
	elif typeof(setting) == TYPE_STRING and String(setting).is_valid_float():
		step = clamp(String(setting).to_float(), TEXT_SIZE_MIN, TEXT_SIZE_MAX)
	var rung = int(round((step - TEXT_SIZE_MIN) / TEXT_SIZE_STEP))
	return int(TEXT_SIZES[int(clamp(rung, 0, TEXT_SIZES.size() - 1))])


#FUNCTION: Draw a theme's text at the size the player has chosen
#Params: theme - the theme the screens are being shown in
#Returns: None
#Notes: The theme's own font, drawn bigger or smaller. The theme chooses the face
#	and the setting says how big to draw it, so a theme still looks like itself at
#	every size. The font the theme carries is left as the theme wrote it - what the
#	theme hands over is one shared resource, and its own size is what the next
#	size change is measured from.
func load_fontSize(theme):
	if theme == null:
		return
	var base = _theme_font(theme)
	if base == null:
		return
	var font = _font_at(base, text_size_for(settingsInstance.fontSize))
	theme.default_font = font
	for kind in FONT_TYPES:
		theme.set_font("font", kind, font)

	#A check box is a box with a mark in it, and the mark is a picture rather than
	#	a letter: the engine's own is 16 by 16 at every size, so the box the player
	#	ticks kept the size it was drawn for while the words beside it grew, and
	#	the one on the settings screen - which carries no words of its own - did
	#	not follow the setting at all. Its box is what is left when the mark is
	#	drawn at the height of the text it stands beside.
	load_box_marks(theme, font)

	#A dialog's title kept the size the theme file was written with while the
	#	message and buttons under it followed the setting - a small title on a large
	#	dialog. It is named in an item of its own rather than in the "font" item
	#	above (WindowDialog/fonts/title_font), and the band it is drawn in is a
	#	constant beside that item. The band is as tall as the font it holds and a
	#	little air, the way the side boxes' title bars are sized (gamePlay/Game.gd).
	#	Home is WindowDialog: a ConfirmationDialog or an AcceptDialog reads these
	#	the same way it reads the panel, by the class it is built on.
	#
	#	The bar a theme draws for that title is its panel's own top border - 34
	#	of the lighter blue in the Lantern theme, 28 of white over black in the
	#	Dark and Light ones - and the engine draws the title in a band above the
	#	dialog's rect rather than inside it. What puts the band on the bar is the
	#	panel's top expand margin: the Lantern panel expands by the 34 it draws
	#	its bar in, which is why its titles sit on it, and the Dark and Light
	#	panels expand by nothing, which is why theirs are drawn over the game
	#	above the dialog. So the bar and the frame's shoulder are moved with the
	#	band they hold, keeping the air the theme wrote over it (6 in the Lantern
	#	theme, none in the other two).
	var band = int(font.get_height()) + TITLE_BAR_AIR
	var written_band = theme.get_constant("title_height", "WindowDialog")
	if written_band == null:
		written_band = 0
	var panel = theme.get_stylebox("panel", "WindowDialog")
	#Read and written by name: a stylebox without these (one that draws no bar of
	#	its own) is simply left alone.
	if panel != null and panel.get("border_width_top") != null:
		var bar = float(band) + max(0.0,
			float(panel.get("border_width_top")) - float(written_band))
		panel.set("border_width_top", bar)
		if panel.get("expand_margin_top") != null:
			panel.set("expand_margin_top", bar)
		#The bar is drawn by the border and by nothing else: a stylebox fills its
		#	background no higher than the rect it was handed and paints the expanded
		#	part as border (StyleBoxFlat::draw infills the grown rect less the
		#	borders). So the band above the dialog - and the frame's own edge, which
		#	the infill does not reach either - is the border's colour over whatever
		#	is behind the dialog, and a border the theme wrote as a wash on the
		#	panel (white over black in the Dark theme, black over white in the
		#	Light one) left the title bar see-through, with the screen's own text
		#	reading through it. Flattened to what it looks like on the panel's
		#	background, which is the colour the theme meant by it, so that the bar
		#	and the frame are opaque wherever they are drawn.
		var edge = panel.get("border_color")
		var ground = panel.get("bg_color")
		if edge != null and ground != null and ground.a >= 1.0 and edge.a < 1.0:
			#Godot 4 calls this Color.lerp.
			var flat = ground.linear_interpolate(edge, edge.a)
			flat.a = 1.0
			panel.set("border_color", flat)
	theme.set_font("title_font", "WindowDialog", font)
	theme.set_constant("title_height", "WindowDialog", band)


#FUNCTION: Draw the marks in a check box at the size of the text beside them
#Params: theme - the theme the screens are being shown in; font - the font the
#	setting asks for
#Returns: None
#Notes: The mark is the icon the theme draws it with - the engine's own in all
#	three themes here - drawn at the height of the line it stands in and keeping
#	its shape, the way a dialog's title band is cut to the font it holds. What
#	the theme writes is read off the theme the first time the theme is seen, so
#	that a second size change is measured from the theme rather than from the
#	size the first one set.
func load_box_marks(theme, font) -> void:
	var written = _written_marks(theme)
	var side = int(font.get_height())
	for key in written:
		var parts = key.split("/")
		theme.set_icon(parts[1], parts[0], _mark_at_size(written[key], side))


#The marks as a theme writes them, by theme, so that a mark that has been sized
#	once is not measured again for the next size.
var _written_marks = {}


#FUNCTION: The marks a theme draws a check box with
#Params: theme - the theme
#Returns: a dictionary of "type/state" -> the icon, as the theme writes it
#Notes: Asked of a check box wearing the theme rather than of the theme itself,
#	because a theme that names no mark of its own is drawn with the engine's, and
#	the engine's is what all three themes here fall back to.
func _written_marks(theme) -> Dictionary:
	var key = str(theme.resource_path)
	if _written_marks.has(key):
		return _written_marks[key]
	var wearing = CheckBox.new()
	wearing.theme = theme
	var found = {}
	for kind in MARKED_TYPES:
		for state in MARK_STATES:
			var mark = wearing.get_icon(state, kind)
			if mark != null:
				found[kind + "/" + state] = mark
	wearing.free()
	_written_marks[key] = found
	return found


#FUNCTION: A mark drawn at a given height
#Params: mark - the mark as the theme writes it; side - how many pixels tall to
#	draw it
#Returns: the mark at that height, still as wide as it was in proportion
#Notes: The engine's marks are 16 by 16 ImageTextures - a box for a tick, a
#	circle for a radio - so they are scaled the way a picture is scaled rather
#	than redrawn, which keeps whatever the theme drew. Anything that is not one
#	picture (a theme's atlas, or a mark a theme draws as something other than a
#	texture) is left as it is.
#	Godot 4 takes the size as a Vector2 and the interpolation as one of its own
#	names, and the picture a texture holds is its get_image.
func _mark_at_size(mark, side: int):
	if not (mark is ImageTexture) or side < 1:
		return mark
	var drawn = mark.get_data()
	if drawn == null or drawn.get_width() < 1 or drawn.get_height() < 1:
		return mark
	var across = int(round(float(side) * float(drawn.get_width()) / float(drawn.get_height())))
	var scaled = drawn.duplicate()
	scaled.resize(max(1, across), max(1, side), Image.INTERPOLATE_BILINEAR)
	var sized = ImageTexture.new()
	sized.create_from_image(scaled)
	return sized


#FUNCTION: The font a theme draws its text in
#Params: theme - the theme
#Returns: the theme's own font, or null when it names none
#Notes: A theme may set one default font (the Lantern theme's Lucida Sans) or name
#	a font per control type and leave the default unset (the Dark and Light themes
#	name Liberation Serif at three sizes). Either way it is one face; the per-type
#	sizes are the one thing that does not survive, because the player's size is the
#	size everything is drawn at.
func _theme_font(theme):
	if theme.default_font is DynamicFont:
		return theme.default_font
	for kind in FONT_TYPES:
		var font = theme.get_font("font", kind)
		if font is DynamicFont:
			return font
	return null


#FUNCTION: One of a theme's fonts, at a given size
#Params: base - the theme's own font; size - the size to draw it at
#Returns: a copy of it, at that size
#Notes: The copies are kept by face and size and handed out again, so opening
#	screens one after another reuses a font instead of making another one - and
#	another glyph atlas with it - each time.
func _font_at(base, size: int):
	var face = base.font_data.get_instance_id() if base.font_data != null else 0
	var key = str(face) + "x" + str(size)
	if _sized_fonts.has(key):
		return _sized_fonts[key]
	var font = base.duplicate()
	font.size = size
	_sized_fonts[key] = font
	return font


#FUNCTION: Draw a screen in the player's theme and at the player's text size
#Params: screen - the Control the game is about to show
#Returns: None
#Notes: The one place a screen's theme and text size are decided. Each screen used
#	to load the theme and apply the size itself, in its own _ready(), and the ones
#	that left it out - New Game, Load Game, the multiplayer screen - drew in
#	whatever theme their own scene carries, at the size it was saved with.
func apply_display(screen) -> void:
	if screen == null:
		return
	var chosen = load(settingsInstance.themeFile)
	if chosen == null:
		#Nothing to apply, and the screen keeps the theme its own scene carries.
		print("Theme not found: " + str(settingsInstance.themeFile))
		return
	screen.theme = chosen
	load_fontSize(chosen)


#FUNCTION: Give a screen the player's theme and text size as it is shown
#Params: node - the node that just entered the tree
#Returns: None
#Notes: A screen is a Control that stands at the top of a Control hierarchy: the
#	menu buttons swap screens in with change_scene, which puts them under /root,
#	and the game scene is added back there by hand from More Options and Resume
#	Game. A Control added inside a screen - a history row, an option button - has a
#	Control for a parent and inherits the theme that screen is already drawing in,
#	so it is left alone.
func _on_node_added(node: Node) -> void:
	if node is Control and not (node.get_parent() is Control):
		apply_display(node)


#FUNCTION: Show the screens that are already open in the player's theme and size
#Params: None
#Returns: None
#Notes: The autoloads are readied after the main scene has been added to the tree,
#	so by the time _on_node_added above is listening, the first screen is already
#	there and never announces itself - which is how the main menu came to draw in
#	the theme its own scene carries while every screen opened after it was themed.
#	Every Control under /root is a screen or one of the autoload singletons, and
#	they all read in the player's theme.
func _show_open_screens() -> void:
	for child in get_tree().root.get_children():
		if child is Control:
			apply_display(child)
