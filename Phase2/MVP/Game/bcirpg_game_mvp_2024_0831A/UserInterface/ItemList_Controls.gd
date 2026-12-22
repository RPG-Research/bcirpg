#ITEMLIST_CONTROLS:
#	The rows of a list, for a player who has two keys. An ItemList walks its
#	selection on the arrow keys, and a two-button interface has none - the rule
#	every screen is held to is in Documentation/TwoKeyInterface.md: Tab moves the
#	focus off the list instead, and a list that has just taken the focus has
#	nothing selected at all, so Enter does nothing either. This makes Tab walk the
#	rows while the list holds the focus - the same answer FileDialog_Controls.gd
#	gives the file tree - gives the list back at its ends, so the buttons past it
#	can still be reached, and leaves it on its first row when the keyboard arrives,
#	so a list that was walked to the bottom can be walked again.
#	Enter is left alone by this script: the list's own item_activated is the row's
#	verb, and each screen says what that is - it takes a module, chooses a
#	character, or, where a row has two things that can be done with it, chooses
#	the row the buttons then act on. That last case is why a walk and a click have
#	to be told apart here: both move the selection, and walked_by_keyboard says
#	which of them just did. It is also why a doubled click has to be told from
#	Enter: in Godot 3.5 they are the same signal, and activated_by_mouse says
#	which of them it was.
#	The ancestor of this script is the archived _toArchive/ItemList_Controls.gd,
#	which stepped the selection on Enter, back when Enter could not activate a
#	row anyway. Tab is the better key for it: Enter stays "take this one".

extends ItemList

#One event, written to and sent twice: pressed, then released. The engine reads
#	the pair out of the input queue on its next pass, the key having been re-sent
#	rather than the selection moved by hand - see _step().
var input_pressed

#Whether the focus is arriving on a Tab, which is the arrival that leaves the list
#	on its first row - see _on_focus_entered().
var arrived_by_tab = false

#Whether the row now selected was walked to by the keyboard rather than chosen.
#	Tab moves the selection with the walk - in Godot 3.5 an ItemList's cursor and
#	its selection are one thing, so there is no way to move a cursor alone - and
#	Tab is also the only way off the list, so a player who wants the buttons past
#	it has to walk to the last row to get to them. A screen whose buttons act on a
#	row therefore cannot read the selection: it reads this, and treats a keyboard
#	walk as passing over rather than pointing. Clicking a row, or pressing Enter
#	on it, is pointing - see Screens/SinglePlayer.gd, the screen that needs it.
var walked_by_keyboard = false

#Whether the row now being taken was taken with the mouse rather than by Enter.
#	In Godot 3.5 a list's item_activated is what a double click and the Enter key
#	both arrive as, and it says nothing about which of them it was - measured: a
#	single click emits item_selected alone, a doubled one emits item_selected and
#	then item_activated, and Enter emits item_activated alone. A screen whose row
#	has one thing to be done with it does not care. One whose row has two - a
#	save, which can be played or deleted - does: a doubled click is a mouse
#	saying play, while Enter stays the key that chooses the row the buttons act
#	on, which is the only way a two-button player can reach Delete. This is what
#	that screen reads, and it is set from the doubled press itself, which reaches
#	here before the list handles it - see Screens/SinglePlayer.gd.
var activated_by_mouse = false

#A left click that landed on the list, and the row that was selected when it did.
#	Kept only until the engine has read the click - see _report_the_click().
var clicked_at = null
var row_before_the_click = -1

func _ready() -> void:
	input_pressed = InputEventAction.new()
	connect("focus_entered", self, "_on_focus_entered")


#FUNCTION: Walk the rows on Tab, and let Tab go at either end
#Params: event - an input event, the ones the game is configured to see
#Returns: Nothing; the selection moves or the focus does
#Notes: _input rather than _gui_input: this has to see Tab before the focus
#	handling that would carry it off the list, which is why the press is then
#	taken with accept_event(). The same reading of the event says how the focus
#	arrived, a moment before it does.
#	How the selection moved is read here too, and before the returns below: the
#	click that brings the focus onto a list arrives while the list is not the
#	focus owner yet, and the row it lands on is a row the player pointed at.
func _input(event) -> void:
	arrived_by_tab = (event.is_action_pressed("ui_focus_next")
		or event.is_action_pressed("ui_focus_prev"))
	if event is InputEventMouseButton and event.pressed:
		walked_by_keyboard = false
		#A doubled press is the mouse's own way of taking a row, and the list is
		#	about to say so with item_activated - which cannot be told from Enter's
		#	by the screen that hears it. Read from the press, before that.
		activated_by_mouse = event.button_index == BUTTON_LEFT and event.doubleclick
		#A click on a row is a choice the engine reports by moving the selection -
		#	and says nothing at all when the row it landed on was already the one
		#	selected, which is a click a screen would never hear. See
		#	_report_the_click().
		if event.button_index == BUTTON_LEFT and _is_inside(event.position):
			clicked_at = event.position
			row_before_the_click = _row()
			call_deferred("_report_the_click")
	elif (event.is_action_pressed("ui_focus_next")
			or event.is_action_pressed("ui_focus_prev")
			or event.is_action_pressed("ui_up")
			or event.is_action_pressed("ui_down")):
		#Arrow keys as well as Tab: for whoever does have a keyboard, a row is
		#	chosen with Enter the same way, and the two walks behave alike.
		walked_by_keyboard = true
		activated_by_mouse = false
	elif event.is_action_pressed("ui_accept"):
		#Enter takes a row without a mouse: whatever a doubled click left behind,
		#	the key is what is taking this one.
		activated_by_mouse = false
	if not is_visible_in_tree():
		return
	if get_focus_owner() != self:
		return
	#No rows to walk: Tab is left to move the focus on as it always did.
	if get_item_count() == 0:
		return
	var row = _row()
	if event.is_action_pressed("ui_focus_next"):
		#The last row is the list's edge, and Tab past it reaches the buttons.
		if row < get_item_count() - 1:
			_step("ui_down")
			accept_event()
	elif event.is_action_pressed("ui_focus_prev"):
		#Shift-Tab at the first row leaves the list; a two-key player has no
		#	Shift, so this is only for whoever has a keyboard.
		if row > 0:
			_step("ui_up")
			accept_event()


#FUNCTION: Start the list at its first row when the keyboard arrives
#Params: None
#Returns: Nothing; the first row is chosen, or the list is left as it was
#Notes: A list that still rests on the row it was left on is a list the keyboard
#	cannot walk: at its last row, the next Tab carries the focus off again, so
#	that one row is all that can be reached. Where the list is entered is where
#	the walk starts, every time it is entered - and Enter takes the first row on
#	the way in, which a freshly focused list could not do at all while it had
#	nothing chosen.
#	Only a keyboard arrival: a click on a row takes the focus with it, and the row
#	that was clicked is the row the player asked for.
func _on_focus_entered() -> void:
	if not arrived_by_tab:
		return
	arrived_by_tab = false
	_start_at_the_top()


#FUNCTION: Leave the list resting on its first row
#Params: None
#Returns: Nothing
#Notes: select() is what the engine's own arrow handling starts from - it moves
#	the cursor with the selection, checked in Godot 3.5 - and it scrolls to it by
#	way of ensure_current_is_visible(). It is silent, so the screen is told by
#	hand: an arrow key would have emitted item_selected.
func _start_at_the_top() -> void:
	if get_item_count() == 0 or _row() == 0:
		return
	select(0)
	ensure_current_is_visible()
	emit_signal("item_selected", 0)


#FUNCTION: The row the list is resting on
#Params: None
#Returns: its index, or -1 when it has chosen nothing
func _row() -> int:
	var rows = get_selected_items()
	return -1 if rows.empty() else int(rows[0])


#FUNCTION: Move the selection one row, the way an arrow key would
#Params: action - "ui_up" or "ui_down"
#Returns: Nothing; the row the engine would have moved to is now selected
#Notes: The key is re-sent instead of the selection being moved with select().
#	select() is silent - in Godot 3.5 it does not emit item_selected, so a screen
#	whose buttons follow the selection is left disagreeing with the list - and it
#	is the engine's own handling that keeps the row on screen and the cursor where
#	the next arrow should start from.
func _step(action: String) -> void:
	var pressed = InputEventAction.new()
	pressed.action = action
	pressed.pressed = true
	Input.parse_input_event(pressed)
	var released = InputEventAction.new()
	released.action = action
	released.pressed = false
	Input.parse_input_event(released)


#FUNCTION: Tell the screen about a click the engine said nothing about
#Params: None
#Returns: Nothing; item_selected is emitted for the row the click landed on
#Notes: The engine reports a click by selecting the row, and a row that was
#	already selected is not a change: no signal, so a screen that treats a click
#	as a choice - SinglePlayer, whose rows can be played or deleted - would never
#	hear a click on the row the keyboard happens to be resting on. This is only
#	reached when the engine has been silent, and only when the click landed on a
#	row rather than on the empty space below them: the row itself is the engine's
#	own answer, read after the click was handled.
func _report_the_click() -> void:
	var at = clicked_at
	var was = row_before_the_click
	clicked_at = null
	row_before_the_click = -1
	if at == null or not is_visible_in_tree():
		return
	var row = _row()
	if row < 0:
		return
	#The click moved the selection: the engine has already reported it, and a
	#	screen that acts on this would act twice.
	if row != was:
		return
	if not _is_on_a_row(at):
		return
	emit_signal("item_selected", row)


#FUNCTION: Whether a point is inside the list
#Params: at - a position, in the same space as this control's global rect
#Returns: true when it is over the list
#Notes: The point is brought into the list's own coordinates rather than the rect
#	being moved out, so a list inside a scrolled or offset container is still read
#	correctly.
func _is_inside(at: Vector2) -> bool:
	var local = get_global_transform().affine_inverse().xform(at)
	return Rect2(Vector2.ZERO, get_size()).has_point(local)


#FUNCTION: Whether a point landed on a row rather than below them
#Params: at - a position, in the same space as this control's global rect
#Returns: true when a row is under it
#Notes: Godot 3.5 has no way to ask a list which row is at a point - that arrived
#	in Godot 4 as get_item_at_position() - so the rows are worked out here. What is
#	checked is only *whether* there is a row, never which one: the row under the
#	pointer is the engine's own answer in _report_the_click(). So the arithmetic
#	has to be right to within a row, and it is measurement rather than a guess -
#	a row is its font's height plus the list's two separations, which lands within
#	a pixel of the drawn rows in the three themes the game ships (63px rows in
#	Lantern, from a 51px font, against 28px in Light and Dark).
func _is_on_a_row(at: Vector2) -> bool:
	if get_item_count() == 0:
		return false
	var local = get_global_transform().affine_inverse().xform(at)
	var offset = local.y
	var scroller = get_v_scroll()
	if scroller != null:
		offset += scroller.value
	return offset >= 0.0 and offset < _row_height() * get_item_count()


#FUNCTION: How tall one row is drawn
#Params: None
#Returns: its height in pixels
#Notes: Read through the control rather than from a theme resource, because in
#	Godot 3.5 a control's own theme is the one set on it and is null for every
#	control that inherits the one at the top of the screen.
func _row_height() -> float:
	var height = 0.0
	var font = get_font("font")
	if font != null:
		height += font.get_height()
	height += get_constant("vseparation")
	height += get_constant("line_separation")
	return max(1.0, height)
