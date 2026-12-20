# Two-key interface

Design note for the one rule every screen is held to, and for the single answer that overflow is
to get. It lives here because neither belongs to any one screen: they are properties of all of
them, and of every container inside them that can hold more than it can show.

**Status:** the rule is binding. Overflow is not solved yet, and nothing checks reachability
today — the audit is to be a test that walks each screen's focus order the way Tab does.

## Two keys

The game is to be playable with **Tab and Enter alone**, because it is for players on a
brain-computer interface that can emulate two buttons. Nothing may need a third key, a pointer,
or a gesture.

What that costs today, from walking the focus order (`find_next_valid_focus()`, which is what Tab
walks):

- **the game screen** — More Options, then the option buttons; nothing else is reachable;
- **the history page** — More Options, then Prev, then Next;
- **the character sheet, the chat, and the space description** — `focus_mode = 0`, so Tab never
  lands on them, and a `TextEdit` scrolls on arrow and Page keys even when it has focus, which a
  two-button interface does not have;
- **the options list is the one that works**: its buttons are focusable, and the scroller's
  `follow_focus` brings the focused one into view. That is the pattern the rest is missing.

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
