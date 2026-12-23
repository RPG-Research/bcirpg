#DISPLAY TEST:
#	Headless test for the theme and text size a screen is shown in. The singleton
#	applies both as each screen enters the tree, so no screen has to remember to;
#	these are the screens that did remember, and the ones that did not - New Game,
#	Load Game and the multiplayer screen drew in the theme their own scene carries,
#	at the size it was saved with.
#	The size the player chose is the size the theme's own font is drawn at: the
#	theme picks the face, the setting says how big to draw it, so the screens are
#	checked for both.
#	Driven by instancing each screen, because that is what the game does when it
#	shows one: the screen enters the tree the way it does there. This suite is
#	itself a Control and the main scene, so it also covers the one screen the
#	singleton never hears about: the one already open when the game starts.
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/display_test.tscn
#	Exits non-zero on failure.

extends Control

const SCREENS = [
	["The main menu", "res://Screens/MenuScreen.tscn"],
	["Single player", "res://Screens/SinglePlayer.tscn"],
	["New game", "res://Screens/PlayerSelection.tscn"],
	["The character picker", "res://Screens/CharacterPicker.tscn"],
	["Save Game", "res://Screens/SaveGame.tscn"],
	["The multiplayer screen", "res://Screens/MenuServerOptions.tscn"],
	["The history viewer", "res://Screens/HistoryViewer.tscn"],
	["The character editor", "res://Screens/CharacterEditor.tscn"],
	["The settings screen", "res://Screens/SettingsMenuControl.tscn"],
	["The game", "res://gamePlay/Game.tscn"],
]

#Every control type the game gives the chosen size to. A type left out keeps the
#theme's own size while everything around it grows, which is the defect the
#dropdowns and the list they open had.
const FONT_TYPES = ["Button", "CheckBox", "ItemList", "Label", "LineEdit",
	"OptionButton", "PopupMenu", "Tabs", "TextEdit", "TooltipLabel", "Tree"]

const LIGHT_THEME = "res://assets/Themes/Light Theme/ui_controlNode_light_theme.tres"

#The face each theme draws its text in: the Lantern theme's own font, and the one
#the Dark and Light themes name. The size setting resizes the face the theme
#carries; it does not put another one in its place.
const LUCIDA_SANS = "res://assets/l_10646.ttf"
const LIBERATION_SERIF = "res://assets/Fonts_source/LiberationSerif-Regular.ttf"

#What the game records in its history as a play-through goes: the history viewer
#shows these, so it needs one to show.
const HistoryResponse = preload("res://UserInterface/Response.tscn")

#The scroller the settings screen keeps its settings in. It is the one thing on
#	that screen that scrolls, which is what the checks below are about.
const SETTINGS_SCROLL = "Background/MarginContainer/Rows/SettingsScroll"

var failures = 0
var saveObject = null
var settings = null


func _ready() -> void:
	yield(get_tree(), "idle_frame")
	yield(_run(), "completed")
	get_tree().quit(failures)


func _run() -> void:
	print("--- display test ---")
	saveObject = get_node("/root/GlobalSaveInstance")
	settings = saveObject.settingsInstance
	#What the player has chosen, so the test can say each screen follows it.
	var chosen_size = float(settings.fontSize)
	var chosen_theme = str(settings.themeFile)

	#This suite is a Control and the main scene, so it is the screen that is already
	#in the tree before the singleton is listening: the autoloads are readied after
	#the main scene is added, so the screen the game opens on is never announced.
	_check(theme != null and theme.resource_path == chosen_theme,
		"the screen already open when the game starts draws in the player's theme")
	_check(_reads_at(theme, saveObject.text_size_for(chosen_size), LUCIDA_SANS),
		"and reads in that theme's font, at the size the player has chosen")

	#The screens themselves are then shown at the size the game ships with, so the
	#run is the same whoever runs it and it is the size the boxes in the scenes were
	#laid out for.
	settings.fontSize = _shipped_size()
	var shipped_size = float(settings.fontSize)
	var wanted = saveObject.text_size_for(settings.fontSize)
	var largest = saveObject.text_size_for(4.0)

	#The history viewer is only opened from a game that has recorded something, so
	#put the response the game would have recorded there in its history.
	var history = get_node("/root/History").historyScreensSingleton.output_history_array
	if history.empty():
		history.append(HistoryResponse.instance())

	for entry in SCREENS:
		var screen = yield(_show(entry[1]), "completed")
		if screen == null:
			_check(false, "%s opens" % entry[0])
			continue
		var controls = _font_carrying_controls(screen)
		_check(controls.size() > 0, "%s has text in it to check" % entry[0])
		_check(screen.theme != null and screen.theme.resource_path == chosen_theme,
			"%s draws in the player's theme" % entry[0])
		_check(_reads_at(screen.theme, wanted, LUCIDA_SANS),
			"%s reads in that theme's font at the chosen size" % entry[0])
		_check(_pins_no_font(controls, wanted, LUCIDA_SANS),
			"and nothing in %s pins a font of its own" % entry[0])
		#No screen carries the version any more. It sat in the corner of three of
		#	them - the main menu, the multiplayer screen and New Game - sized for
		#	the font the setting used to force, and it is said once now, by the
		#	About dialog the main menu puts up (checked below).
		_check(screen.get_node_or_null("Version") == null,
			"and %s keeps no version in its corner" % entry[0])
		screen.queue_free()
		yield(get_tree(), "idle_frame")

	#A control added inside a screen is not a screen: it inherits the theme the
	#screen is drawing in, and the singleton leaves it alone.
	var menu = yield(_show("res://Screens/MenuScreen.tscn"), "completed")
	_check(menu != null, "the main menu opens again for the control added inside it")
	if menu != null:
		var row = Label.new()
		row.text = "a row"
		menu.add_child(row)
		yield(get_tree(), "idle_frame")
		_check(row.theme == null, "a control added inside a screen is left to inherit one")
		_check(_reads(row.get_font("font"), wanted, LUCIDA_SANS),
			"and it reads at that screen's size")
		yield(_check_about(menu, wanted, LUCIDA_SANS), "completed")
		menu.queue_free()
	yield(get_tree(), "idle_frame")

	#The main menu's title has room for its text at the largest size the slider
	#offers. It used to carry a 40pt font of its own in a box the width of that
	#font's text, so it kept that font whatever theme was chosen, and at the larger
	#sizes the text was cut off.
	settings.fontSize = 4.0
	var big_menu = yield(_show("res://Screens/MenuScreen.tscn"), "completed")
	if big_menu == null:
		_check(false, "the main menu opens at the largest text size")
	else:
		var title = big_menu.get_node("Title")
		_check(_reads(title.get_font("font"), largest, LUCIDA_SANS),
			"the title of the main menu reads at the largest size the setting offers")
		_check(title.rect_size.x >= title.get_minimum_size().x
				and title.rect_size.y >= title.get_minimum_size().y,
			"and has room to draw it without cutting the text off")
		#And the entries stand below it rather than over it. The column is centered
		#	in the area the title leaves - 140 down to the bottom of the window -
		#	rather than on the window, and at this size the six entries ask 572 of
		#	the 580 that area has. Centered on the window, the first entry was drawn
		#	from 74, which is over the title's own text.
		var column = big_menu.get_node("VBoxContainer")
		var entries = column.get_children()
		var title_bottom = title.get_global_rect().position.y \
			+ title.get_global_rect().size.y
		_check(entries.size() > 0
				and entries[0].get_global_rect().position.y >= title_bottom,
			"and the entries stand below the title rather than over it")
		var window_bottom = big_menu.get_viewport().get_visible_rect().size.y
		var last = entries[entries.size() - 1].get_global_rect()
		_check(last.position.y + last.size.y <= window_bottom,
			"with the last entry still on the screen at that size")
		#And every screen opened after the size changed reads at the new size.
		var bigger = yield(_show("res://Screens/SinglePlayer.tscn"), "completed")
		_check(bigger != null and _reads_at(bigger.theme, largest, LUCIDA_SANS),
			"a screen opened after the text size changed reads at the new size")
		if bigger != null:
			bigger.queue_free()
		big_menu.queue_free()
	yield(get_tree(), "idle_frame")

	#And Tab brings each setting in the options list into view at that size. The
	#	list scrolls: the settings sheet is two columns of groups and stands taller
	#	than the box the scroller gives it - 576 in 542 in the theme the game ships
	#	with, 816 at the largest text size - so the theme selector at the bottom of
	#	the left column is drawn past the box until the focus reaches it. A mouse
	#	reaches it by dragging the bar; a player with two keys has nothing to drag
	#	with, and the box stayed where it was while Tab went from setting to setting:
	#	the theme selector held the focus with the screen showing something else, so
	#	the player could not see what they were changing. What moves the box is
	#	the scroller's follow_focus, which is how the game's own options list and
	#	the character editor already behave; the settings scroller did not carry it.
	var big_settings = yield(_show("res://Screens/SettingsMenuControl.tscn"), "completed")
	if big_settings == null:
		_check(false, "the settings screen opens at the largest text size")
	else:
		yield(_check_tab_reaches_every_setting(big_settings), "completed")
		big_settings.queue_free()
	yield(get_tree(), "idle_frame")
	settings.fontSize = shipped_size

	#And the theme's own font is what changes when the theme does: the Light theme
	#names Liberation Serif, so its screens read in that.
	settings.themeFile = LIGHT_THEME
	var relit = yield(_show("res://Screens/SinglePlayer.tscn"), "completed")
	_check(relit != null and relit.theme != null and relit.theme.resource_path == LIGHT_THEME,
		"a screen opened after the theme changed draws in the new theme")
	_check(relit != null and _reads_at(relit.theme, wanted, LIBERATION_SERIF),
		"and reads in the font that theme names, still at the chosen size")
	if relit != null:
		relit.queue_free()
	yield(get_tree(), "idle_frame")

	#A dialog is drawn in that theme too, and the Light theme is the one whose
	#	dialogs were drawn worst: its panel carries a bar for a title (a 28 high
	#	top border) but no margin to draw it above the dialog's own rect, where
	#	the engine puts the title, so its titles sat over the game above the frame.
	var relit_menu = yield(_show("res://Screens/MenuScreen.tscn"), "completed")
	if relit_menu == null:
		_check(false, "the main menu opens in the new theme")
	else:
		yield(_check_about(relit_menu, wanted, LIBERATION_SERIF), "completed")
		relit_menu.queue_free()
	yield(get_tree(), "idle_frame")
	settings.themeFile = chosen_theme

	#A theme says what a field is and what a Label is, and this game ships three
	#	of them. The Light and Dark themes are black ink on a white ground and
	#	white ink on a black one, and both carried the ground's own box on their
	#	Labels and on their fields: a field was a fill of the ground's colour with
	#	a border of the ground's colour, so no box on the character editor's form
	#	said where the typing went, and a Label painted a rectangle of the ground
	#	over whatever it was drawn on - over the bands the editor lifts off the
	#	ground to write its title and its status on. Read back from the Light
	#	theme's window before this was changed: the ground's white ran from x 356
	#	to 683 across the title's band and from x 280 to 1015 across the status's,
	#	on a band raised to 235.
	#	Each theme is asked in the editor, which has both a field and a Label over
	#	a raised band on screen: the boxes it gives a field, and the pixels where
	#	the title and the status come out.
	var themes = yield(_shipped_themes(), "completed")
	_check(themes.size() >= 3, "the game ships themes to check (%d)" % themes.size())
	for entry in themes:
		settings.themeFile = entry[1]
		var editor = yield(_show("res://Screens/CharacterEditor.tscn"), "completed")
		if editor == null:
			_check(false, "the character editor opens in " + entry[0])
			continue
		_check_field_and_label(editor, entry[0])
		editor.queue_free()
		yield(get_tree(), "idle_frame")
	settings.themeFile = chosen_theme


#FUNCTION: Show a screen the way the game does
#Params: path - the screen's scene
#Returns: the screen, once it is in the tree; null when the scene will not load,
#	which is what a screen naming a resource this checkout does not have does
#Notes: The screen goes under /root, which is where the game keeps the one it is
#	showing: the menu buttons swap them in there with change_scene, and a screen
#	that looks itself up by that path finds it.
func _show(path: String):
	var scene = load(path)
	yield(get_tree(), "idle_frame")
	if scene == null:
		return null
	var screen = scene.instance()
	get_tree().root.add_child(screen)
	yield(get_tree(), "idle_frame")
	return screen


#FUNCTION: Whether a font is a given face, drawn at a given size
#Params: font - the font a control or a theme resolved; size - the size in points;
#	face - the font file it should be
#Returns: true when it is that face at that size
func _reads(font, size: int, face: String) -> bool:
	return font is DynamicFont and font.font_data != null \
		and font.font_data.resource_path == face and font.size == size


#FUNCTION: Whether a theme gives every text type the same face and size
#Params: theme - the theme the screen is drawing in; size - the size in points;
#	face - the font file every type should read in
#Returns: true when each type has it, false with a line saying which type did not
func _reads_at(theme, size: int, face: String) -> bool:
	if theme == null:
		print("      (the screen has no theme at all)")
		return false
	for kind in FONT_TYPES:
		var font = theme.get_font("font", kind)
		if not _reads(font, size, face):
			print("      (" + kind + " reads in " + _face_of(font) + " at " + _size_of(font) + ")")
			return false
	return true


#FUNCTION: Whether every control in a screen reads in the theme's face and size
#Params: controls - the screen's text-carrying controls; size - the size in points;
#	face - the font file they should read in
#Returns: true when each of them has it, false with a line saying which one did not
func _pins_no_font(controls: Array, size: int, face: String) -> bool:
	for control in controls:
		var font = control.get_font("font")
		if not _reads(font, size, face):
			print("      (" + str(control.get_path()) + " reads in " + _face_of(font)
				+ " at " + _size_of(font) + ")")
			return false
	return true


#FUNCTION: What the main menu's About entry puts up
#Params: menu - the main menu, in the tree; size - the size in points the player
#	chose; face - the font file the theme being shown draws in
#Returns: Nothing; the checks are reported as they are made
#Notes: The About entry is the one the menu answers with a dialog rather than
#	another screen, and a dialog is where a theme names text in an item of its own:
#	its title font and the band it is drawn in belong to no control type, so they
#	were left out of the size setting - the title stayed at the size the theme file
#	was written with, in a bar sized for that smaller font.
#	The band is drawn above the dialog's own rect, not inside it, and what carries
#	it is the theme's bar: the panel's top border, drawn as far up as the panel's
#	own top expand margin reaches (see GlobalSaveInstance.load_fontSize).
func _check_about(menu: Control, size: int, face: String) -> void:
	var about = menu.get_node_or_null("VBoxContainer/But_About")
	_check(about != null, "the main menu says what this game is")
	if about == null:
		return
	about.emit_signal("button_up")
	yield(get_tree(), "idle_frame")
	var dialog = menu.get_node_or_null("AboutDialog")
	_check(dialog != null, "and asking puts a dialog up rather than another screen")
	if dialog == null:
		return
	_check(dialog.theme == null and dialog.get_font("font") != null,
		"the dialog is left to inherit the screen's theme, and has one to inherit")
	_check(dialog.dialog_text.find("Version") >= 0, "and it is where the version is said")
	#Tab is the key a two-key player has, and an open dialog that is not exclusive
	#	does not hold it: the focus walks out of the dialog and onto a button behind
	#	it, where the next Enter presses something nobody can see.
	_check(dialog.is_exclusive(), "and it holds the keyboard while it is up")
	_check(_reads(dialog.get_font("font"), size, face),
		"what the dialog says reads at the size the player chose")
	var title_font = dialog.get_font("title_font")
	_check(_reads(title_font, size, face),
		"and its title reads at that size too, rather than the theme's own")
	var band = float(dialog.get_constant("title_height"))
	var panel = dialog.get_stylebox("panel")
	_check(band >= title_font.get_height(), "the band its title is drawn in fits the title")
	_check(panel.get("border_width_top") >= band,
		"the theme's own bar is drawn at least as tall as that band")
	_check(panel.get("expand_margin_top") >= band,
		"and the frame reaches up to the band, so the title lands on the bar")
	#And the bar is opaque. The band is painted by the panel's border and by nothing
	#	else - a stylebox fills its background no higher than the rect it was handed,
	#	and paints the part that reaches above it as border - so a border the theme
	#	wrote as a wash on its panel (black at a fifth over white, in the Light
	#	theme) was drawn over the screen behind the dialog instead, and the title bar
	#	was left see-through with the screen's own text reading through it. Read back
	#	as drawn: a bright ground is laid under the dialog, and the bar is asked for
	#	the colour the panel says its border is.
	var mark = ColorRect.new()
	mark.color = Color(1, 0, 0)
	mark.rect_size = get_viewport().get_visible_rect().size
	menu.add_child(mark)
	menu.move_child(mark, dialog.get_index())
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	var shot = get_viewport().get_texture().get_data()
	shot.flip_y()
	shot.lock()
	var box = dialog.get_global_rect()
	var drawn = shot.get_pixel(int(box.position.x) + 8, int(box.position.y - band / 2.0))
	shot.unlock()
	_check(_is_colour(drawn, panel.get("border_color")),
		"the bar the title is drawn on is opaque, with nothing behind it showing through"
			+ " (" + drawn.to_html(false) + ")")
	mark.queue_free()
	dialog.hide()


#FUNCTION: The themes the game offers, by the name the player picks them by
#Params: None
#Returns: an array of [name, path], the way the settings screen's own dropdown
#	lists them
#Notes: Asked of the settings screen rather than written into the test, so a
#	theme added to assets/Themes is checked with the rest.
func _shipped_themes():
	var themes = []
	var screen = yield(_show("res://Screens/SettingsMenuControl.tscn"), "completed")
	if screen == null:
		_check(false, "the settings screen opens to say which themes there are")
		return themes
	for path in screen.get_theme_paths_recursive(screen.theme_directory_path):
		themes.append([screen.get_theme_name(path), path])
	screen.queue_free()
	yield(get_tree(), "idle_frame")
	return themes


#FUNCTION: What a theme says a field is, and what it says a Label is
#Params: editor - the character editor, in the tree, drawn in the theme to read;
#	name - what the player calls that theme
#Returns: Nothing; the checks are reported as they are made
#Notes: A Label is asked for the box it draws with and a field for its three:
#	what a field looks like before the keyboard is in it, what it looks like when
#	it is, and whether the text is put in the same place in both - the player
#	tabs from one field to the next, and a box that pads itself differently in
#	the two states moves the text as the focus arrives.
#	The title and the status are read back as drawn, because what a Label draws
#	with is only half of it: the band they sit on is a panel the editor lifts off
#	the ground, and a Label carrying the ground's box painted over it. The pixel
#	just inside the Label's own rect is asked to be the colour of the band just
#	outside it.
func _check_field_and_label(editor: Control, name: String) -> void:
	var theme = editor.theme
	if theme == null:
		_check(false, name + " is a theme the screen can draw in")
		return
	var ground = theme.get_stylebox("panel", "Panel")
	var label = theme.get_stylebox("normal", "Label")
	var field = theme.get_stylebox("normal", "LineEdit")
	var in_field = theme.get_stylebox("focus", "LineEdit")
	_check(_paints_nothing(label),
		name + " writes its Labels on what is behind them")
	_check(_draws_a_box(field, ground),
		name + " draws a field as a box the ground is not")
	_check(_puts_text_in_one_place(field, in_field),
		name + " and keeps a field's text where it is when the field takes the keyboard")
	var shot = get_viewport().get_texture().get_data()
	shot.flip_y()
	shot.lock()
	for part in [["title", "Title"], ["status", "Status"]]:
		var written = editor.get_node_or_null(part[1])
		if written == null:
			_check(false, name + " has a " + part[0] + " to read")
			continue
		var box = written.get_global_rect()
		var band = shot.get_pixel(int(box.position.x) - 3, int(box.position.y) + 1)
		var drawn = shot.get_pixel(int(box.position.x) + 2, int(box.position.y) + 1)
		_check(_is_colour(drawn, band),
			name + ": the " + part[0] + " is written on the band and not on a box of its own"
				+ " (" + drawn.to_html(false) + " in the box on " + band.to_html(false) + " beside it)")
	shot.unlock()


#FUNCTION: Whether a stylebox draws nothing at all
#Params: box - the stylebox a control type is given
#Returns: true when it paints no fill and no border, so that what is behind it
#	shows through
func _paints_nothing(box) -> bool:
	if box == null or box is StyleBoxEmpty:
		return true
	var fill = box.get("bg_color")
	var border = box.get("border_width_left")
	if fill == null or border == null:
		return false
	return float(fill.a) == 0.0 and int(border) == 0


#FUNCTION: Whether a field is drawn as a box of its own
#Params: field - the stylebox a field is given; ground - the box the theme's
#	panels draw with
#Returns: true when the field draws a border and does not paint itself in the
#	ground's own colour, which is a box of the ground's colour with a border of
#	the ground's colour - a field nothing on the screen can find
func _draws_a_box(field, ground) -> bool:
	if field == null or ground == null or field is StyleBoxEmpty:
		return false
	var border = field.get("border_width_left")
	var fill = field.get("bg_color")
	if border == null or fill == null or int(border) < 1:
		return false
	var under = ground.get("bg_color")
	return under == null or not _is_colour(fill, under)


#FUNCTION: Whether a field puts its text in the same place in both its states
#Params: field - the box an unfocused field is drawn with; in_field - the box a
#	focused one is
#Returns: true when both pad their content the same way
func _puts_text_in_one_place(field, in_field) -> bool:
	if field == null or in_field == null:
		return false
	for side in ["content_margin_left", "content_margin_top"]:
		if field.get(side) != in_field.get(side):
			return false
	return true


#FUNCTION: Whether Tab walking the settings brings each of them into view
#Params: screen - the settings screen, in the tree, at the size being checked
#Returns: Nothing; the checks are reported as they are made
#Notes: Tab is walked the way a two-key player walks it: from no focus at all,
#	with the key the game gives them, until the focus has been round the screen.
#	A control counts as in view when the scroller is drawing all of it - the box
#	the scroller draws its contents in, less the bars it draws inside that box.
func _check_tab_reaches_every_setting(screen: Control) -> void:
	var scroll = screen.get_node_or_null(SETTINGS_SCROLL)
	_check(scroll != null, "the settings screen keeps its settings in a scroller")
	if scroll == null:
		return
	_check(scroll.follow_focus,
		"and the scroller follows the focus, so the setting on it can be seen")
	var settings = _focusable_inside(scroll)
	_check(settings.size() > 0, "and there are settings in it to reach")
	var reached = []
	var hidden = []
	for i in settings.size() + 4:
		yield(_press("ui_focus_next"), "completed")
		var owner = scroll.get_focus_owner()
		if owner == null or not settings.has(owner):
			continue
		if not reached.has(owner):
			reached.append(owner)
		if not _encloses(scroll, owner) and not hidden.has(owner):
			hidden.append(owner)
	_check(reached.size() == settings.size(),
		"Tab reaches all %d of the settings in it" % settings.size())
	_check(hidden.empty(),
		"and each of them is drawn inside the scroller once it has the focus")
	for control in hidden:
		print("      (" + str(control.get_path()) + " held the focus while drawn outside it)")
	#And the sheet is drawn no wider than the box: a sideways scroll carries a
	#	column's edge out of the box even while the setting the player is on stays
	#	inside it, which is how a focused slider's cue lost its left border.
	var across = scroll.get_rect().size.x
	if scroll.get_v_scrollbar().visible:
		across -= scroll.get_v_scrollbar().rect_size.x
	_check(scroll.scroll_horizontal == 0
			and scroll.get_child(0).get_combined_minimum_size().x <= across,
		"and the settings are drawn across the scroller, so nothing scrolls sideways")
	#The theme selector is the one the player reported: at the largest size it sits
	#	at the bottom of the sheet's left column, and it was the one drawn past the edge.
	var picker = screen.get_node_or_null(screen.theme_dropdown_path)
	_check(picker != null and reached.has(picker) and not hidden.has(picker),
		"the theme selector among them, and drawn inside the list like the rest")


#FUNCTION: The text size the game ships with
#Params: None
#Returns: the font_size in the settings file this project ships
#Notes: Read from the file rather than written into the test, so a build that ships
#	another size has its screens checked at that size.
func _shipped_size() -> float:
	var shipped = ConfigFile.new()
	if shipped.load(saveObject.default_settings_file) != OK:
		return 3.0
	return float(shipped.get_value("visual_controls", "font_size", 3.0))


#The controls in a screen that carry text.
func _font_carrying_controls(node: Node) -> Array:
	var found = []
	if node is Label or node is Button or node is LineEdit or node is TextEdit or node is ItemList or node is Tabs:
		found.append(node)
	for child in node.get_children():
		found.append_array(_font_carrying_controls(child))
	return found


#FUNCTION: Hand the game a key press the way a window does
#Params: action - the input action to press and release
#Returns: Nothing; the frame in between is waited out, so the press is heard
#Notes: Headless there is no keyboard to press, so the event goes to the input
#	queue the way a window hands one over. It does arrive: a parsed Tab is what
#	moves the focus from one control to the next, which is the whole of what the
#	settings walk rests on.
func _press(action: String) -> void:
	var pressed = InputEventAction.new()
	pressed.action = action
	pressed.pressed = true
	Input.parse_input_event(pressed)
	yield(get_tree(), "idle_frame")
	var released = InputEventAction.new()
	released.action = action
	released.pressed = false
	Input.parse_input_event(released)
	yield(get_tree(), "idle_frame")


#The controls inside a node that the keyboard can land on.
func _focusable_inside(node: Node) -> Array:
	var found = []
	for child in node.get_children():
		if child is Control and child.focus_mode != Control.FOCUS_NONE \
				and child.is_visible_in_tree():
			found.append(child)
		found.append_array(_focusable_inside(child))
	return found


#FUNCTION: Whether a scroller is drawing all of a control
#Params: scroll - the scroller; control - the control it should be drawing
#Returns: true when the control is inside the box the scroller draws into
func _encloses(scroll: Control, control: Control) -> bool:
	var box = scroll.get_global_rect()
	var across = scroll.get_h_scrollbar()
	var down = scroll.get_v_scrollbar()
	if across != null and across.is_visible_in_tree():
		box.size.y -= across.rect_size.y
	if down != null and down.is_visible_in_tree():
		box.size.x -= down.rect_size.x
	return box.encloses(control.get_global_rect())


func _face_of(font) -> String:
	if font == null:
		return "nothing"
	if not (font is DynamicFont) or font.font_data == null:
		return "a font with no file"
	return font.font_data.resource_path


func _size_of(font) -> String:
	return "another size" if not (font is DynamicFont) else str(font.size) + "pt"


#FUNCTION: Whether a pixel was drawn in a given colour
#Params: drawn - the colour read back from the screen; wanted - the colour it
#	should have been drawn in
#Returns: true when they are the same colour, to the eye of a flat fill
func _is_colour(drawn: Color, wanted: Color) -> bool:
	return abs(drawn.r - wanted.r) < 0.02 and abs(drawn.g - wanted.g) < 0.02 \
		and abs(drawn.b - wanted.b) < 0.02


func _check(condition: bool, what: String) -> void:
	if condition:
		print("PASS  " + what)
	else:
		failures = failures + 1
		print("FAIL  " + what)
