# Two-key interface

Design note for the one rule every screen is held to, and for the single answer that overflow is
to get. It lives here because neither belongs to any one screen: they are properties of all of
them, and of every container inside them that can hold more than it can show.

**Status:** the rule is binding. Overflow is not solved yet. Reachability is checked where it was
broken and fixed: `test_scripts/two_key_list_test.gd` presses Tab and Enter through a list, the
saves (including which row the buttons act on), the module list, the genre dropdown and the file
picker's tree, `test_scripts/display_test.gd` walks the settings screen's focus order at the
largest text size and checks each setting is drawn inside the scroller by the time it has the
focus, `test_scripts/settings_save_test.gd` presses Enter on the settings screen's sliders and
checks each one steps and wraps, and `test_scripts/session_test.gd` clicks past the quit question
and presses Escape on it and checks it is still up with Tab on its own answers. Nothing checks the
rest of the screens yet — the audit is still to be a test that walks every screen's focus order the
way Tab does.

## Two keys

The game is to be playable with **Tab and Enter alone**, because it is for players on a
brain-computer interface that can emulate two buttons. Nothing may need a third key, a pointer,
or a gesture.

What that costs today, from walking the focus order (`find_next_valid_focus()`, which is what Tab
walks):

- **the game screen** — Game Options, then the option buttons; nothing else is reachable;
- **the history page** — Back, then Prev, then Next;
- **the character sheet, the chat, and the space description** — `focus_mode = 0`, so Tab never
  lands on them, and a `TextEdit` scrolls on arrow and Page keys even when it has focus, which a
  two-button interface does not have;
- **the options list and the settings screen are the ones that work**: every control in them takes
  the focus, and the scroller's `follow_focus` brings the focused one into view. On the settings
  screen that is not a nicety: the sheet is two columns of groups — how the game looks on the left,
  the player's own preferences on the right — and at the size the game ships with (1280×720) it
  stands taller than the box the scroller gives it: 576 in 542 in the theme the game ships with, and
  816 at the largest text size. It scrolls a little and never sideways, but the theme selector sits
  at the bottom of the left column, so without `follow_focus` the focus went there with the screen
  still showing something else: the player could not see what they were changing. That is the
  pattern the rest is missing.
- **a dialog that is up holds the keys it is asked with** — the About dialog and the quit question
  are exclusive (`popup_exclusive`, set in their own scenes). A dialog that is only modal is
  dismissed by a click past it or by Escape, and its question goes with it, and a click that got
  through would play the screen behind it. Tab walks a dialog's own answers and no further; the
  About dialog is checked for it in `display_test.gd`, the quit question in `session_test.gd`
  together with the click and the Escape that would otherwise dismiss it.

## Landing on a list is not using it

Tab reaching a control is only half of the rule. An `ItemList` takes the focus with *nothing*
chosen and moves its selection on the arrow keys, so a two-button player arrives at the saves —
or the characters, or the modules — and can do nothing there: Tab carries the focus off again,
and Enter on nothing is nothing. What a list needs on top of the focus order is a second answer,
and it is the same answer for every control that lists:

- **`UserInterface/ItemList_Controls.gd`** — Tab walks the rows, and at either end hands the list
  back, so the buttons past it (Play, Delete, Choose) stay reachable; entering it on a Tab leaves
  it on its first row, which is what gives Enter something to take. Attached to the save list, the
  character list and the module list.
- **`UserInterface/FileDialog_Controls.gd`** — the same for the file tree in the picker, which the
  dialog opens with the keyboard already on: Tab walks the files, Enter takes one, and the tree is
  put back on its first row every time the dialog opens, however the last visit left it.
- **`UserInterface/OptionBut_Controls.gd`** — the same inside an open dropdown: Enter opens it,
  Tab walks the items, Enter chooses the one it stopped on. Attached to the settings screen's
  three pickers, the new game screen's genre and the character editor's system.
- **`UserInterface/Slider_Controls.gd`** — the same for a slider, which is not a list but has the
  same want: a slider moves on the arrow keys by itself and a two-button interface has none. Enter
  steps it by the step it is set in, and at the top it wraps round to the bottom, so the whole
  range is reachable with the two keys. The slider's own grabber then shows where Enter left it,
  and where a label over the slider names the value it is on — the font size is the one that does —
  the label follows the key. It also draws the focus cue, because the theme gives a slider none —
  on the slider's own rect rather than around it, since a scroller shows the rect of the control it
  has scrolled to and nothing outside it, so a cue that stood out by a few pixels was cut off at
  whichever edge the list was scrolled to. Attached to the four sliders on the settings screen,
  which are the only sliders in the game.

Entering a list starts it at its first row, and that is not tidiness: a list left resting on its
last row is a list the keyboard cannot walk at all, because the next Tab carries the focus straight
off it again and the row it happens to hold is the only one reachable. Where a list is entered is
where the walk starts, every time it is entered. Only an entry from the keyboard does that — a
focus that arrived by clicking a row is left where it is, since that row is the row the player
asked for.

Where a row has more than one thing that can be done with it — a save can be played *or* deleted —
the buttons beside the list cannot read its selection at all, and the saves screen is where that
shows: reaching Play or Delete means Tabbing off the list, and Tab leaves the list only from its
last row, so a button reading the selection acts on that row whatever the player meant. The row is
**chosen** instead — Enter on it, or a click, which is what
`ItemList_Controls.walked_by_keyboard` tells apart from the keyboard's walk — and the chosen row is
drawn filled in the theme's own selected colour, the walk being that same colour drawn thin. So a
player can see what Play or Delete is about to act on before pressing it. A doubled click is the
one thing the mouse is given that the keyboard is not: doubling on a row means "open this", so it
chooses the row *and* presses Play, while Enter goes on only choosing, which is what keeps Delete
reachable for a player who has no mouse. `ItemList_Controls.activated_by_mouse` is what tells the
two apart, since in Godot 3.5 a doubled click and Enter arrive as the same `item_activated`.
`Screens/SinglePlayer.gd` is the only screen with such a row so far; a second verb on a row
anywhere else needs the same treatment rather than a button that reads the selection.

Two costs come with it, both of them the price of Tab being the walking key: a long list takes a
press per row to get past — and, on the saves, a walk *past* the chosen row to reach the buttons at
all, which is why the choice has to be drawn rather than read off the walk — and inside the file
picker's tree Tab never leaves at all (Enter takes a file, Esc closes the dialog) because that
tree's own script does not hand it back.

## Overflow is solved once

When a container holds more text than it can show, it is to be solved **the same way for every
container that scrolls** — the description, the options list, the character sheet, the chat, the
history page's text. Not one answer for a list and another for prose, and not one screen at a
time.

Those two shapes are why. A list can be reached by making its items focusable and letting
`follow_focus` bring them into view; prose cannot, because a `Label` takes no focus and a focused
`TextEdit` needs arrow keys. So the answer is a thing that carries its own focusable controls —
the history pager, which should page text as well as turns, is the first of that shape — and
every container that can overflow wears that same thing.

## Meanwhile

What the tree carries now are ways for a *mouse* to move text, not the mechanism above: the
description's `ScrollContainer` (`scroll_horizontal_enabled = false`) and the scrollbars the
`TextEdit`s and the option list come with. They are placeholders, and they are not a reason to
solve the next screen differently.
