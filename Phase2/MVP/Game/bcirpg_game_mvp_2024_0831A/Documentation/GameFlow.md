# Game flow (#130)

Design note for how a game is started, and how it ends. It lives here because it is spread over
the screens and the `GameCurrent` singleton rather than owned by any one of them, and because
the rules it states are the ones the screens are checked against
(`test_scripts/single_player_test.gd`, `session_test.gd`, `player_selection_test.gd`,
`game_options_test.gd`, `character_picker_test.gd`).

**Status:** implemented. The editor's own redesign — rows as label-and-field pairs, and buttons
for adding a character or a capability — is not part of this.

## The menu

`Screens/MenuScreen.tscn` carries six entries: **Single player**, **Characters**, **Multiplayer**
(the existing screen, whose four options are greyed until it is built), **Settings**, **About**, and
**Quit**. It says where to go and does nothing else: what a game needs is asked by the screen that
starts one. Characters is the one entry that is not about starting a game — it opens the character
picker with no game in hand, which is where characters are kept, made, changed and deleted
(`Documentation/CharacterSchema.md`, "The picker, and the editor") — and it is the tool's addition
rather than Phase 1's: in the module this recreates, a character was made inside the screen a game
was started from.

## Single player

`Screens/SinglePlayer.tscn` is the one door into a game. It shows what can be played:

- the game that is **running**, if there is one — the game screen's own buttons leave it set aside
  in `GameCurrent` rather than freeing it, so it survives a trip to the menu — offered first, as
  `Continue: <module> — <character>` (`GameCurrent.session_name()`);
- the **saves** in `user://saves`, listed name — module — character — date, with a file that
  will not read listed disabled and carrying its error;
- **New Game…**, which goes to the screen that asks what a new game needs.

Continuing puts the set-aside game back on screen; playing a save hands its path to the Game
scene. The session is offered rather than jumped into: a game is only ever resumed *or* replaced,
and the saves list and New Game stay reachable either way. A save row is chosen rather than acted
on — Enter chooses it and the buttons beside the list act on it, while a double click plays it
(`Documentation/TwoKeyInterface.md`).

## What a new game needs

`Screens/PlayerSelection.tscn` states all three conditions rather than leaving them implied:

- **the module** — the document the game plays, chosen from the modules the game can see
  (`ModuleLocations`), with the module the game ships standing in when nothing is chosen;
- **the genre** — asked here because it belongs to the game, not to the player; settings only
  supply the starting selection;
- **the character** — chosen on `Screens/CharacterPicker.tscn`, which lists the documents in
  `user://characters` and is also where one is made and where one is changed (the editor's only
  door). It is the menu's Characters entry opened from the other side: reached from here it is the
  character step, so it offers **Choose** and its **Back** returns here, while from the menu it is
  the characters themselves — one screen with two ways in, saying which it is by the door it came
  in by (`GameCurrent.characters_return_path`). A row says the sheet's system by name
  (`OpenD6 System`), and the picker that offers the choice says the id and the name together; the
  names are the libraries' own (`GENRE_NAMES`, `SYSTEM_NAMES`), and what is stored is always the
  id.

**Start Game** is disabled until there is a module and a character. A character whose file has
gone is not a character: the row says "not chosen yet" and Start stays refused.

`GameCurrent.begin_new_game(module_path, character_path)` hands them over, and the Game scene
reads them in `_ready()`: the module to play, and the character document applied to the
character singleton. Nothing else is pending — a save path from an earlier game would otherwise
be loaded instead.

## The life of a session

A session is a Game scene held by `GameCurrent`, on screen or set aside.

| act | what happens |
| --- | --- |
| the header → **Save Game** | the save screen names and writes a slot and the session **ends**; the player lands on the menu. **Back**, beside Save, writes nothing and goes back into the play |
| the header → **History**, **Settings** | the screen goes up beside the game, which is set aside rather than ended; its **Back** puts the play back on screen |
| the header → **Main Menu** | the play is left set aside and the menu is shown, so Single player offers to continue it |
| **Settings** from the menu | Back goes to the menu, which is where it came from, and a play set aside behind it is left alone |
| **Quit**, or closing the window | with a session, the quit prompt asks *Save and quit / Quit without saving / Cancel*; with none, the app quits |

The game screen's header is one row of five across the full width of the window, above both the
play's panel and the column beside it: Save, History and Chat (the play's own options) first, then
Settings and Menu. It sits in a `ScrollContainer`, because five buttons do not fit the panel below
at the larger text sizes — 1168px of the 686 it has at the largest — and a row wider than that
panel pushes the panel itself past the column beside it, which draws over the end of the row.
Across the window the row has room the panel does not, so it fits at every size the setting offers
(881px of 984 at the largest); the scroller carries a theme whose face is wider than this one's.
Save and Menu are one word each because that is what keeps the row inside the strip at the largest
size. (Godot 3.5 has no container that wraps; `HFlowContainer` in Godot 4 would let the buttons
take a second line instead — the note in `gamePlay/Game.gd` says so.) Every screen the header opens
is opened the same way: `But_SetGameAside` hands the game to `GameCurrent` and takes it out of the
tree, and the screen's Back is `GameCurrent.back_to_game()`, so nothing in the header can end a
play by being pressed. Settings is the one screen with two ways in, and its Back reads which one it
came through from the tree rather than from a field to keep in step.

Saving is how a session ends rather than how it goes on, which is why the save screen leaves for
the menu. The slot a session came from is the slot it saves back to
(`GameCurrent.current_save_path`), so a game saved twice does not ask for a name twice, and
playing a save does not consume it (`Documentation/SaveSchema.md`, "A save is a checkpoint").
The one save that is not how a session ends is the game's own `Autosave`, written without being
asked every time the player arrives at a space: it is nobody's slot, and it is what a
play-through in a browser tab has instead of a last word (`Documentation/SaveSchema.md`).

## Multiplayer, later

The shape a multiplayer session wants is *start the game, then add characters* — a host starts
a game and players attach as they arrive. The flow above is built so that arrives cheaply: the
picker is already "add a character to the game", the new game screen is already the lobby, and
the session's state is already in one place.

It is not built now, because the expense is not in the flow: the game scene assumes exactly one
character (`PlayerCharacter.pc` is what the sheet shows, what ability checks roll against and
what a conflict stats), and a save carries one `character` block
(`Documentation/SaveSchema.md`, open questions). Those are the multiplayer work.
