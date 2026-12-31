#OPTION WRAP TEST:
#	Headless test for an option's words when they are longer than the pane they
#	are drawn in: they wrap.
#	Godot 3.5 draws a Button's text on one line and has no autowrap to ask for -
#	Godot 4 grew Button.autowrap_mode for it - so an option's words are drawn by a
#	Label inside it, which does wrap, and the row is given the room the wrapped
#	words came to (UserInterface/Option.gd). This is that reading, in the game's
#	own options pane.
#	Driven by playing a module written for the test, because what an option says
#	is what the module states, and the room it is drawn in is the pane the game
#	builds from Game.tscn.
#	What it checks:
#	  * an option says what the module wrote, read back through Option.words() -
#	    and the button's own text stays empty, so the words are held in one place
#	    and nothing draws them twice
#	  * an option whose words fit on one line is drawn on one line, in a row no
#	    wider than its words and the box around them: a button the size of its
#	    words, which is the size it was when the button drew them itself
#	  * words longer than the pane are wrapped onto several lines, and the row is
#	    as tall as the wrapped words came to, with the box around them, and no
#	    wider than the room the pane gives a row
#	  * the words sit inside the row's own box rather than over its edge, and are
#	    drawn in the option's own font - the theme gives a Label a smaller one
#	    (20pt against the option's 30pt in the shipped themes), so a row without
#	    that would be drawn a different size from the row beside it
#	  * a disabled option's words take the colour the button is drawn in, which a
#	    Label has not of its own: one colour, and no state to read the button's
#	    from
#	  * nothing in the pane runs off its right edge: the pane shows no bar to
#	    scroll sideways with, which is the bar a two-key player cannot reach
#	  * a room whose options run past the height of the pane shows the vertical
#	    bar, and every row still fits inside what is left of the pane
#	  * pressing a wrapped row still goes where the row says it goes
#	Run from this project:
#	  XDG_DATA_HOME=$(mktemp -d) DRI_PRIME= godot3 --no-window --path . \
#	    res://test_scripts/option_wrap_test.tscn
#	Exits non-zero on failure.

extends Node

const Game_Scene = preload("res://gamePlay/Game.tscn")
const GameSave = preload("res://gamePlay/GameSave.gd")
const ModuleDocument = preload("res://gamePlay/ModuleDocument.gd")
const CharacterDocument = preload("res://gamePlay/CharacterDocument.gd")
const CharacterTemplate = preload("res://globalScripts/playerCharacterTemplate.gd")

const DIR = "user://option_wrap_test"
const MODULE_PATH = DIR + "/Option_Wrap_Test.json"

const LANDING_TEXT = "A stone landing at the top of the stairs, with a lamp burning."
const CROWDED_TEXT = "A low room under the stairs, where everything said is said at length."
# The short option: the words of an option that fits the pane with room to spare.
const SHORT_LINE = "Go down to the hall"
# The long one: a hundred characters, which is the length of the reply a converted
#	conversation holds (Sebastian's own answer at the shore is a hundred and
#	eighteen) - what ran off the pane's right edge at 30pt.
const LONG_LINE = "We should row back to the ship at once, before the tide turns and the lanterns on the shore go out."
# Six more of the same length, so a room's own options run past the height of the
#	pane and the pane's vertical bar is drawn.
const CROWDED_LINES = [
	"There is a path along the cliff, though the wind is up and the rocks below are wet with spray.",
	"The lamp in the window is the only one burning, and nobody has come down to the shore for hours.",
	"Whatever it is you are looking for, it will keep until morning, and the tide will not.",
	"I would not go near the water tonight; the sea has been restless since the moon came up.",
	"Take the lantern with you, and leave the door open behind you so I can hear you coming back.",
	"Soon enough the wind will drop, and then we will know what the night has done to the boat.",
]

var failures = 0


func _ready() -> void:
	yield(get_tree(), "idle_frame")
	yield(_run(), "completed")
	get_tree().quit(failures)


func _run() -> void:
	print("--- option wrap test ---")
	var session = get_node("/root/GameCurrent")
	var autosave = GameSave.autosave_path()
	_remove(autosave)

	var module_path = _write_module()
	var read = ModuleDocument.load_path(module_path)
	_check(read.ok, "the module written for the test reads, and validates")
	if not read.ok:
		print("      (" + PoolStringArray(read.errors).join("; ") + ")")
		return

	var character_path = _write_character("Wrap Probe")
	session.begin_new_game(module_path, character_path)
	var game = yield(_start_game(session), "completed")
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")

	var pane = _pane(game)
	_check(_text_of(game) == LANDING_TEXT, "the room says what the module wrote for it")
	_check(str(_labels(game)) == str([SHORT_LINE, LONG_LINE]),
		"and offers the options the module wrote, saying what it wrote")

	#The words are the Label's, and only there: an option that said them twice
	#	would draw them twice.
	var short_row = _row(game, 0)
	var long_row = _row(game, 1)
	_check(str(short_row.text) == "" and str(_words_label(short_row).text) == SHORT_LINE,
		"the words of an option are its Label's, the button's own text being left empty")

	#The option that fits: one line, a row the size of its words, drawn in the
	#	option's own font - as it was when the button drew the words itself.
	_check(_words_label(short_row).get_line_count() == 1,
		"an option whose words fit the pane is drawn on one line")
	_check(_fits_its_words(short_row),
		"in a row no wider than its words and the box the theme draws around them - the size of its words, not of the pane")
	_check(short_row.rect_size.x < long_row.rect_size.x,
		"a short option being narrower than a long one, as it was when the button drew the words itself")
	_check(_is_row_of_its_words(short_row),
		"and as tall as that one line came to, not as tall as the longest option beside it")
	_check(_words_label(short_row).get_font("font") == short_row.get_font("font"),
		"the words drawn in the option's own font, and not in the one the theme gives a Label")

	#An option the character may not press is drawn in the theme's disabled colour,
	#	and that colour has to be handed to the words: a Label has one colour of
	#	its own and no state to read the button's from. What the words are drawn in
	#	is read back here rather than named, because it is the theme's own choice.
	var shut_row = _row(game, 0)
	shut_row.disabled = true
	shut_row.update()
	yield(get_tree(), "idle_frame")
	_check(_words_label(shut_row).get_color("font_color") == shut_row.get_color("font_color_disabled"),
		"a disabled option's words taking the colour the button is drawn in, which a Label has not of its own")
	shut_row.disabled = false
	shut_row.update()
	yield(get_tree(), "idle_frame")

	#The option that does not fit: wrapped, as tall as the lines came to, and no
	#	wider than the room the pane gives a row.
	_check(_words_label(long_row).get_line_count() > 1,
		"words longer than the pane are wrapped, and drawn on several lines")
	_check(_is_row_of_its_words(long_row),
		"the row being as tall as the wrapped words came to, with the box around them")
	_check(_words_label(long_row).rect_size.y <= long_row.rect_size.y and
		_words_label(long_row).rect_position.y >= _edge(long_row, MARGIN_TOP),
		"and the wrapped words inside the row's own box rather than over its edge")
	_check(_room_for_row(game) > 0.0 and _fits_the_pane(game),
		"a row being as wide as the room the pane gives it, and no wider")

	#Nothing in the pane runs off its right edge: there is no bar to scroll
	#	sideways with, which is the bar the wrapping is here to do away with.
	_check(not pane.get_h_scrollbar().visible,
		"so nothing in the pane runs off its right edge, and the pane offers no bar to scroll sideways with")

	#A room whose options run past the height of the pane: the vertical bar is
	#	drawn, and a row is given the pane less what that bar spends of it.
	_press(game, 1)
	yield(get_tree(), "idle_frame")
	yield(get_tree(), "idle_frame")
	_check(str(_labels(game)) == str(CROWDED_LINES),
		"pressing a wrapped option goes where the row says it goes, and the room offers its own long replies")
	_check(pane.get_v_scrollbar().visible,
		"a room whose options run past the height of the pane shows the pane's vertical bar")
	var every_line_wrapped = true
	for option in game.options_container.get_children():
		if _words_label(option).get_line_count() < 2:
			every_line_wrapped = false
	_check(every_line_wrapped, "and every one of those long replies is wrapped, drawn on several lines")
	_check(_fits_the_pane(game),
		"every row still fitting inside what is left of the pane, the bar taken out of it")
	_check(not pane.get_h_scrollbar().visible,
		"so the pane shows no bar to scroll sideways with, even with the vertical one up")

	session.end_session()
	_remove(autosave)
	_remove(character_path)
	_remove(module_path)
	yield(get_tree(), "idle_frame")


# Start a game the way a screen does: the session holds the pending choices and
#	the Game scene the singleton points at reads them in _ready().
func _start_game(session):
	var game = Game_Scene.instance()
	get_tree().root.add_child(game)
	yield(get_tree(), "idle_frame")
	session.gameCurrent_scene = game
	return game


# Press one of the room's options, as the button's own button_up handler does.
func _press(game, index: int) -> void:
	var option = game.options_container.get_child(index)
	option.emit_signal("option_pressed", option.destinationLabel)


func _text_of(game) -> String:
	return str(game.current_text.get_child(0).text)


func _labels(game) -> Array:
	var labels = []
	for option in game.options_container.get_children():
		labels.append(str(option.words()))
	return labels


func _row(game, index: int) -> Control:
	return game.options_container.get_child(index)


# The Label an option's words are drawn on, which is where the game's own reading
#	of an option's words is as well (UserInterface/Option.gd).
func _words_label(option) -> Label:
	return option.get_node("Words")


# The pane the options are drawn in.
func _pane(game) -> ScrollContainer:
	return game.get_node("Screen/Columns/Background/Rows/InputArea/ScrollContainer")


# What sits between the pane's edge and a row: the margin container the pane holds
#	the options off its edge with, and the pane's own vertical bar, which the room
#	keeps back whether or not it is up (Option._room_for_row).
func _room_for_row(game) -> float:
	var pane = _pane(game)
	var bar = pane.get_v_scrollbar()
	var bar_width = 0.0
	if bar != null:
		bar_width = bar.get_combined_minimum_size().x
	return pane.rect_size.x - _margin_edges(game) - bar_width


func _margin_edges(game) -> float:
	var margin = _pane(game).get_node("OptionsMargin") as MarginContainer
	return margin.get_constant("margin_left") + margin.get_constant("margin_right")


#Whether every row in the pane is inside it: the widest row is no wider than the
#	room the pane has to give, and the pane's own contents are no wider than the
#	pane - which is what the horizontal bar would be for.
func _fits_the_pane(game) -> bool:
	var pane = _pane(game)
	if pane.get_node("OptionsMargin").rect_size.x > pane.rect_size.x:
		return false
	for option in game.options_container.get_children():
		if option.rect_size.x > _room_for_row(game):
			return false
	return true


#Whether a row is the size of its own words: as wide as they are on one line,
#	with the box the theme draws around them and the hair of room beside a line
#	that fits (Option.ONE_LINE_SLACK), and exactly as tall as the Label says the
#	words are at that width.
func _fits_its_words(option) -> bool:
	return option.rect_size.x <= _one_line_width(option) + _edges(option) + 4.0


func _is_row_of_its_words(option) -> bool:
	var tall = _words_label(option).get_minimum_size().y \
			+ _edge(option, MARGIN_TOP) + _edge(option, MARGIN_BOTTOM)
	return is_equal_approx(option.rect_size.y, tall)


#The words as the font measures them on one line, which is the ruler the row was
#	sized with.
func _one_line_width(option) -> float:
	var say = _words_label(option)
	return say.get_font("font").get_string_size(say.text).x


func _edge(option, side: int) -> float:
	return option.get_stylebox("normal").get_margin(side)


func _edges(option) -> float:
	return _edge(option, MARGIN_LEFT) + _edge(option, MARGIN_RIGHT)


# A module written for the test: a landing whose two options are one short line
#	and one long one, and a room below it whose six options are all long - enough
#	of them to run past the height of the pane the game draws them in.
func _write_module() -> String:
	Directory.new().make_dir_recursive(DIR)
	var crowded = []
	for line in CROWDED_LINES:
		crowded.append({"label": line, "goto": "landing"})
	var doc = {
		"version": "1.0",
		"module": "OptionWrapTest",
		"system": "OPEND6",
		"regions": [{
			"name": "Testland",
			"description": "A region written for the option wrap test.",
			"locations": [{
				"name": "The Hall",
				"spaces": [
					{"id": "landing", "action": "ShowText", "action_params": [], "start": true,
						"text": LANDING_TEXT,
						"options": [
							{"label": SHORT_LINE, "goto": "hall"},
							{"label": LONG_LINE, "goto": "hall"}]},
					{"id": "hall", "action": "ShowText", "action_params": [],
						"text": CROWDED_TEXT,
						"options": crowded},
				],
			}],
		}],
		"items": {"item_definitions": []},
	}
	var file = File.new()
	file.open(MODULE_PATH, File.WRITE)
	file.store_string(JSON.print(doc, "  "))
	file.close()
	return MODULE_PATH


func _write_character(name_text: String) -> String:
	var template = CharacterTemplate.new()
	template.id = CharacterDocument.default_id(name_text)
	template.name = name_text
	template.system = "OPEND6"
	#Every character carries all of the abilities, and a document names the backend
	#	set it was converted into (CharacterDocument.validate), so this one has them.
	template.populate_default_character()
	var path = CharacterDocument.file_path(CharacterDocument.DEFAULT_DIR, template.id)
	var written = CharacterDocument.save_to(path, CharacterDocument.document(template))
	if not written.ok:
		print("      (the character would not write: " + str(written.errors) + ")")
		return ""
	return path


func _remove(path: String) -> void:
	if File.new().file_exists(path):
		Directory.new().remove(path)


func _check(condition: bool, what: String) -> void:
	if condition:
		print("PASS  " + what)
	else:
		failures = failures + 1
		print("FAIL  " + what)
