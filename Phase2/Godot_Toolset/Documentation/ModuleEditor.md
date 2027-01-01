# The module editor, and what it would take to read the module document

The editor that draws a module's places — the window titled "Module Editor" — reads module XML
and writes module XML. This note is what would have to change for it to read and write the one
file per module that `ModuleSchemas.md` defines, and why the change is not a new parser.

**Status:** a proposal that is being built in passes. In the tree: the regions API with its suite,
the new editor's window, which reads the current module's places and writes them, and the place
window every place - a region, a location, a space - is typed in, including what a space holds and
the locations or spaces under a region or a location. The app's doors have switched: View > Regions
and the Module Tree's Regions row open the new list, and the row of buttons the old launcher carried
in the middle of the screen is gone — its wizards are menu items, the older XML editor now under
Tools > Module Creation with genre substitution. Not in the tree: the canvas, and the retirement of
the XML editor. §6 says what each pass is. It answers the question
`ItemSchemas.md` §11 q22 leaves open — "what has to be built before both can write one JSON
module?" — and it corrects one claim in §9 (see §8).

Related:

- `ModuleSchemas.md` — the module document: its header, the regions subschema, the spaces, the
  provisions; §5 for the three shapes the corpus holds and §7 for the questions it leaves open
- `ItemSchemas.md` — §9 (section ownership of one file), §11 q22 (the two wizards on one document)
- `item_schema.json`, `module_schema.json` — the field registries, kept in step by hand
- Issue #120 (the toolset's wizards), #125 (place items in spaces), #129 (the module definition's id)

## 1. The editor as it is

`screens/wizards/module_creation/module_creation_wizard.gd`, 737 lines, hosted in the app's
standard panel (`user_interface/persistent_window.gd`) and opened from Tools > Module Creation in
the app's menu row.

It draws two things: a canvas of space cards (`space_object.tscn`, one card per space, dragged
around, carrying the goto lines between them), and a `Tree` of Regions → Locations → Spaces. It
puts up its own `FileDialog` for Load and for Save (`_on_ButtonLoad_pressed`,
`_on_ButtonSave_pressed`), starting it at `Workspace.root()`. It does not know `CurrentModule`
exists: which module the app has open has no bearing on which file this window has in hand.

Of the three wizards the menu launches (Genre Substitution, Item Creation, Module Creation), the
items wizard is the one this editor should be compared with, because both edit a module's own
sections. It works on `CurrentModule`, hard-codes no picker of its own, keeps a status bar, a
modified marker, a JSON view and a close question ("Save and close / Discard / stay"), and writes
only its own section of the document through `ItemDocument`. `test_scripts/wizard_test.gd:93`
asserts the items wizard has "no picker of its own"; nothing asserts anything of the kind here.
(The genre-substitution wizard also opens a picker of its own, but it is a comparison screen —
it reads a module and shows what a genre substitution does to it — rather than an editor of the
sections the document is made of.)

## 2. What it reads and writes today

`module_dict` is the loaded file, kept as Godot data — the comment above it says so: "massive
tree created from the loaded xml file". Its keys are XML tag names, its leaves are
`{"Type": <tag>, "Text": <string>}`, and whether a node is a list is decided by two hardcoded
name lists (`nodes_with_text`, `nodes_with_multiples`, lines 49–50). Reading is an `XMLParser`
walk (265–327). Writing is `_convert_module_dict_to_string` (357–389), a recursive emitter that
turns each key back into a tag and wraps the result in `<root>` … `</root>`.

Two things follow, and both matter for the change:

- **The model is the file.** There is no record of a space that is not shaped like the XML that
  carried it. So a field's name in the dictionary is its tag's name; an option's pairing to its
  goto is an index parsed out of that tag's name (`Option_Labels_003` against `Option_GoTos_003`);
  and a reference to another space is plain text inside such a tag, which is why a rename has to
  find it by value and rewrite the tag it sits in.
- **The UI is bound to that file.** Each field on a card is a `LineEdit` connected straight to
  the editor's handler with a tag name as its key (`space_object.gd:39`,
  `add_field_pair_and_connect(key, …)` → `_on_space_text_entered(changed_text, key, parent_key)`,
  which `match`es on the tag with its index stripped and mostly `pass`es).

Nothing validates before a write, and no test reads or writes a module through this window.
The three suites that mention it — `main_menu_test`, `module_tree_test`, `window_chrome_test` —
only assert that the panel opens and is titled "Module Editor" (`window_chrome_test.gd:314–326`
is the closest of them, and it checks the title, not the contents).

## 3. The two representations, field by field

Module XML uses **elements only — no attributes anywhere**. Every module XML in the repository
was checked for one; there are none, so there is nothing on the XML side with no JSON
counterpart for want of an attribute to carry it. For the places a module has, the mapping is
1:1:

| XML | module document |
| --- | --- |
| `<root>` → `<Region>` → `<Location>` → `<Space>` | `regions[]` → `locations[]` → `spaces[]` |
| `<Name>`, `<Description>` on a region or location | `name`, `description` |
| `<Id>` | `id` |
| `<Start>True</Start>`, `<Start>False</Start>` | `start: true`, or **absent** when false |
| `<Action>` | `actions[0].action` — the list is the document's now, so the XML's single action is its one element |
| repeated `<A_Params>` | `actions[0].action_params: [ … ]` |
| `<Text>` | `text` |
| `<Option_Labels_00n>` plus `<Option_GoTos_00n>`, paired by index | `options: [ { label, goto } ]` |

`Module_Demo_003_Loc.json` is the worked example: it carries every one of those for all 18
spaces, and it drops the `<Start>False</Start>` that the XML writes on `Water_000`, which the
schema defines as the same statement (`ModuleSchemas.md` §2).

**One way only, document → XML.** These have no XML expression at all: `version`, `module`,
`system`, `_notes`, the whole `items` section, and the `provisions` a space will carry once
#125 lands. So a JSON-reading editor cannot keep XML as a faithful output; it can only offer an
export, and an export that silently drops the module's system, its notes and its catalogue.

**The corpus is not all the tree.** `Module_Demo_002.xml` is `<root><Location>` — a flat list of
spaces with no `<Region>`, where `Location` means what a space means now — and
`_userFiles/Module_Demo_001.json` is a map of `Node_Boat0`-style objects with parallel
`Option_Labels` / `Option_GoTos` arrays and a trailing comma after the last entry, which no
strict JSON parser accepts. Neither can round-trip through a regions editor, and
`ItemDocument._normalize` lifts neither (it lifts the other legacy shape: `item_definitions` at
the top of a file). Whether the editor refuses them or imports them is `ModuleSchemas.md` §7 q2,
still open.

## 4. Why this is a rewrite of the model rather than a new parser

Pointing an existing `XMLParser` call at `JSON.parse` and keeping the rest would give an editor
that reads a module document and then writes tag-shaped nonsense — because everything below the
parse is the XML spelling. Concretely, in the order the file runs:

| what the code does | where | what the XML shape is doing there |
| --- | --- | --- |
| recovers a node's type by stripping the index off its tag | 279, `rstrip("0123456789_")` | the document has no indexed tags |
| decides list-ness from two name lists | 49–50, 295–311 | the document says which fields are arrays |
| emits a field as a bare string when it is under `Text`, except under `Space` | 367–368 | one token is both a field name and a tag name, so the writer has to know the parent to read it |
| recovers an option's label/goto pairing by parsing the trailing number off the tag | 440 | options are pairs in the document |
| implements reordering by renaming keys: erase every `Option_Labels*`/`Option_GoTos*`, rewrite with new indices | 722–737 | a reorder is a list move |
| repairs a rename across three dictionaries, then rewrites the live `LineEdit`s' text and re-`connect`s them with new binding data | 547–567 | a reference is raw text inside a tag named by an index |
| compares `Start` against `"True" || "true" || true` | 453, 536, 661 | the document says `bool`, absent for no |
| binds a new space's fields with a region/location name, where the display path binds them with a space id | 233 against 456 | nothing here names a record by an id it holds; it names it by whatever was in hand |

The same three structures are kept in step by hand, all keyed by the file's spelling:
`module_dict` (the file), `space_dict` by space id (`{Data, Object, Gotos}`, 70–74), and
`connection_dict` by id pair (85–87). A rename walks all three because none of them says what a
reference is.

## 5. What would be built

**(a) A regions document API.** The format half is small, because the JSON reader and writer
already exist and already handle this document:

- `ItemDocument.load_path` parses a module document, `_normalize` lifts the old shape, and
  `save_path(path, base, revision, doc, sections)` writes it with per-section ownership and a
  merge against another writer — exactly the section ownership `ItemSchemas.md` §9 describes for
  two wizards on one file. `ItemDocument.SECTIONS` already names `regions`.
- `module_tree.gd` already walks `regions[].locations[].spaces[]` read-only, and
  `ItemDocument._space_provisions` already walks space records.

What is missing is a **validator for regions**, and that is where the rules are lost today:

- `ItemDocument.validate` checks the regions section only as far as `regions: not an array`. The
  rules that refuse a module live in the game, in `gamePlay/ModuleDocument.gd`'s `validate()`,
  and those are the ones the toolset copies: a region and a location are named records and their
  descriptions, when they have one, are text; a space carries the `id`, `action`, `action_params`,
  `text` and `options` the runtime reads; a space id is unique in the document and every goto
  resolves to one; the two actions the engine indexes into before it knows the counts
  (`TestAbilityCheck`, `AbilityCheck_Conditional`) have the parameters and the options they need;
  and at least one space is flagged `start`. A document that breaks any of these is an error, and
  an error is what stops a save.
- `ModuleSchemas.md` §2 states more than the game enforces: a region's name unique in the module,
  a location's name unique within its region, one flagged start, an action the engine dispatches,
  a die parameter that names a die type. Every one of those is a **warning** rather than an error:
  the module is still one a save can carry, and the author is told (§3). Warnings are what an
  author is told; only the list above refuses a save.
- The editor writes down neither list today, and could not: its tree has no notion of a
  location's contents.
- The toolset and the MVP are separate Godot projects (`Phase2/Godot_Toolset/Main` and
  `Phase2/MVP/Game/bcirpg_game_mvp_2024_0831A`), and nothing is shared between them. So these
  rules exist twice — once per project — as a deliberate copy: the toolset's is
  `Main/middleware/module/RegionsDocument.gd::report`, and a rule changed in one belongs in the
  other (§7 q1, decided).

**(b) A regions model.** Regions → locations → spaces as records keyed by id, with `options` a
list, `start` a bool, `action_params` a list. `space_dict` becomes "id → record" and "id → card";
gotos are values the validator resolves rather than text a rename has to chase; `connection_dict`
is rebuilt from the cards rather than kept alongside them.

**(c) Rebinding the UI.** The largest piece, and the one with the design decisions in it:

- `nodes_with_text` and `nodes_with_multiples` go; a field knows its own shape.
- `add_field_pair_and_connect(tag, text, …)` becomes a typed field editor over a record and a
  key, so a change marks the document modified instead of being printed and discarded
  (`_on_space_text_entered` implements only the `Id` branch; `Action`, `Text`,
  `Option_Labels` and `Option_GoTos` are `pass`).
- `Start` uses the check button that is already written and never called
  (`space_object.gd:43`, commented out at 452).
- `action_params` becomes a list of parameters. Today it is listed among the fields a card
  draws (`nodes_with_text` names `A_Params`) and then never drawn: the test at 455–456 asks the
  *array* whether it has a `Text`, rather than asking its entries, so a space with parameters
  shows none, and one with two would have no way to add a third. The document writes them as
  `action_params: ["4", "6"]`, which is what a field editor should show.
  `ModuleSchemas.md` §2 says a die may be written by faces or by notation and that the toolset
  should warn about one that names no die type; that is the validator's, and this field's.
- Options become the pair list, with reordering as a list move.
- `provisions` has no widget at all, and will need one (#125, and §7 q5 here).

**(d) Section-editor parity with the items wizard.** Working on `CurrentModule` rather than a
picker of its own, saving only the sections it changed, a status bar and a modified marker, a
close question (`confirm_close`, which the panel already asks any content that has one — this
editor has none, so closing it today discards edits without asking), and a JSON view. These are
the things the items wizard does that this editor does not, and they are the reason its sibling
can be trusted by an author and this one cannot.

## 6. Order, size and what it does not include

Order: the model first (b), because the UI can only be rebound onto something that is not the
file; the regions API (a) alongside it, since the model's records are what it validates and
writes; then the UI (c); then parity (d).

The first pass of that order is in the tree, and it is the API alone:
`Main/middleware/module/RegionsDocument.gd` (the readers of §5a, the errors and warnings above,
the seven mutations, and a file half that delegates to `ItemDocument`) with
`Main/test_scripts/regions_document_test.gd` beside it — 232 checks, run by `tools/check.sh`
beside `item_document_test`. It built no UI and touched nothing that existed.

The second pass is the window, read-only: `Main/screens/regions_editor/regions_editor.gd/.tscn`,
the current module's places down the left and a form beside them, opened by a **Regions** button in
the launcher and checked by `Main/test_scripts/regions_editor_test.gd` (64 checks then) in the gate.
The two are panes of the panel rather than a page in it: the header rows take what they need at the
top, the tree and the form share the height that is left, and each scrolls inside itself, so
dragging the panel taller gives the room to the tree and to the form rather than to a scrollbar
around the pair.
As that pass left it, the window wrote nothing — no Save, no modified marker, no close question — and
the form showed a place rather than editing it; the pass after it added all three. What the rules
have to say is said where the reader is looking rather than saved up for a dialog: the summary counts
them, a space no walk reaches says so on its own row, and
a choice whose goto names no space says so on the choice. Two readers were added to the API for it,
because a screen needs both and neither is a mutation: `read_path`, the same read as `load_path`
without the section's rules in the verdict, since a window that draws the module wants it in front
of the reader with its problems marked and an unsound document stops at the save, which does check
the rules itself; and `start_of`, the space the walk behind `unreachable()` begins at, so the tree's
start mark, the summary and the walk cannot disagree. The API was 18 public methods at that pass,
two under `.gdlintrc`'s limit of 20.

The third pass is the editing, and `regions_editor_test` was 152 checks then, 134 of them the
editing — the
JSON view's own form took it the rest of the way (§6). Rename a region, a location and a space; add
each of the three; remove any of them; write a space's fields, its action, the
parameters that action reads and the flags on it; write its choices; the modified marker on the bar;
the problems list; the close question; and Save through `save_path(["regions"])`, so the window
claims only the section it edits and leaves another writer's `items` alone. The form is a script of
its own — `screens/regions_editor/place_form.gd` — and it knows nothing of the document: it is filled
from a record and a context, and then asked for what was made of it, so the **window** decides which
mutation a changed field is and in what order the mutations of one place run (a space's name first,
since every other field of it is addressed by the id it holds, and a rename is what rewrites the
choices that name it). Nothing is called for a field left as it was, compared per key, so moving the
selection over a form is not an edit and the marker means what it says. The same row builders are
what the canvas card will draw its fields with in the next pass.

Two fields of a space are picked rather than typed, because a typo in either is a module the game
will not load: the action is an `OptionButton` over the actions the toolset's list carries, and a
choice's destination is a menu over every space in the document. Neither rewrites what it does not
carry — an action the list does not know, and a destination naming a space that is not there yet, are
appended to the list as the file writes them, and a destination that names nothing at all says so
beside the id it keeps rather than reading as one that exists. The window is what gave the API its
one fix of this pass: renaming a space rewrote every choice that named it and left a `ChangeLocation`
whose third parameter named it behind — a warning on save rather than an error, so the document would
have been written with a reference to a space that is gone. `_rename_space` now rewrites both, and
`regions_document_test` (243 checks) asserts it.

Driving the window found what the suite could not, because the suite calls the handler and the window
does not. Godot 3.5 refuses to rebuild a `Tree` from inside that tree's own `item_selected`:
`Tree::clear` stops at `blocked > 0` (`tree.cpp:3108`) and `create_item` returns nothing
(`tree.cpp:2964`), so a commit that writes anything — every write draws the rows again, since a row
reads a name, a start mark and a count from the document — redrew nothing and left the row reading
the place it read before the edit, with the document already changed. Written in the app's log, it
was an error per row and then a null row. Reading a `LineEdit`'s text back inside that signal is
what asked for it: a rename is committed when the selection moves. The connected handler
(`_on_row_selected`) now hands the work to the end of the frame with `call_deferred`, where the tree
is its own again, and the suite keeps calling `_on_place_selected` directly so its checks stay in
one frame; three of its 152 checks are that a commit made through the tree's own signal is not
inside it, that it has landed by the next frame, and that the row reads the new name by then.

The passes after it are the place window, the canvas, the switchover, and last the retirement of
the XML editor; each ends green on its own.

**The fourth pass is the place window, and it moved the form out of the list.** A place is typed in
a window of its own, the way an item and a creature are: `screens/regions_editor/place_editor.gd`
in `screens/regions_editor/place_editor.tscn`, one window for all three kinds — a region, a location
and a space — filled from a `place_form.gd` instance. The Regions window was, at that pass, the tree
of the current module's places with Add, Remove and Edit, and a row opened — a doubled click, Enter,
or the Edit button — opens the window on that place; the Module Tree's Regions row is a door to it
too. The window holds a draft, asks on close (keep the
change, drop it, or stay), carries a modified marker and a problems list, and carries no Save: the
file is written by the list's Save and by the app's File > Save, as the items and creatures windows
leave it. Add still appends to the tree that holds the place, and Add opens the window on the place
it made, which is where the author was going to type anyway.

Each kind is typed as far as its own fields go: a region and a location are their name and their
description, the description in a box that wraps like a space's prose — which is three lines of the
type it is drawn with tall, measured from the type rather than fixed at 72 pixels — and a space is
the fields the game reads, its choices and the two lists it holds. `rename_place` writes a named
place's name and description together, so the one call is the whole of a region's or a location's
edit.
Each passage box — a space's text and parameters, a region's or a location's description — is
three lines of the app's type tall and wraps its lines, so a long passage is read by scrolling
down rather than running off the right edge; a wrapping box in Godot 3.5 has no horizontal bar, and
there is nothing to scroll sideways. Getting there turned up a fault in the box itself: Godot 3.5
measures a line's width once and keeps the measurement when a theme swaps the font underneath it,
and a box filled before it joined the tree was measured in the default theme's small font, so at
the app's own type it believed every line fitted — the prose was clipped at the right edge, the box
never wrapped, and neither scroll bar came up. `place_form._fill_passage` puts the text in after the
box is in the tree, and `_remeasure_passage`, run from the form's own theme notification, puts it in
again when the type changes, keeping the caret and refitting the box to three lines of the new type.
(Godot 4 has no such cache; the second fill would not be needed there.)
The window is named by what names the place rather than by where it sits: a region by its name, a
location by its region's name and its own, a space by its region's, its location's and its id,
with the address in the arrays only as a fallback for a record the document gives no name. The
address is resolved again every time the tree moves, so an insertion above the place is not a
different place, and a node that is gone — removed in the list, or a reload that pulled a file
without it — closes the window; a node that is gone while it holds a draft stays, and says so,
because the one thing another window's edit must not do is throw the author's typing away. The
window is keyed by what names it (`place_editor.window_key`), kept up to date on a rename, so the
same place asked for twice — from the list, or from the Module Tree's place row — raises one window
rather than stacking a second. A window of a kind already on screen — a second space, a second
location — opens at the size of the one it steps out from, one title bar lower and to the right, so
the window behind keeps its title and its edges in view; it steps out from the window furthest
right and down, not the one opened last, so the staircase continues from its far end however the
author has raised or dragged them. The step is in `WindowOpener.open_or_raise`, so the item and
creature windows step out alike. Keeping the draft
runs the mutations in the order the third pass
fixed: a space's name first, since a rename is what rewrites the choices and `ChangeLocation`
parameters that name it, then its fields and its choices. What the space holds is not this
window's to write: each placement's window edits its own record in the session's tree.

**A place's window lists what is under it.** A region's window holds the locations it is divided
into, and a location's the spaces in it: a heading with the count and the button that makes another,
then a row each saying what the document calls that place, with the door to its own window and the
button that removes it. The row does not touch the document: it says what was asked for, and the
window — which holds the session — makes or removes the place through `add_location`, `add_space`
or `remove_place`, under a name that is not taken and opened in its own window, the way the list's
Add works. A removal the document refuses — a space something names, or the space the module starts
in — is shown on the bar in the document's own words. The window keeps its own draft first: the
record a new place goes under is the one this window's name belongs to. The list is the last thing
on a region's and a location's form, so it takes the room the form has left and runs down to the
bottom of the window rather than stopping at a handful of rows. A region does not total up what its
locations hold: each location's row says that, and the total is not the region's business.

**A name is a reference, so it is checked where it is typed and swept where it is written.** A
region's name, a location's name, a space's id, an item's tag and a creature's tag are each
something else in the document names: a `ChangeLocation` names a region and a location by name, a
choice's `goto` and a `ChangeLocation`'s third parameter name a space by id, a provision names an
item by tag, and an occupant names a creature by tag. Each is a reference in both directions, so
the row beside the field checks it as it is typed — missing or empty, or a name another record at
the same level already holds — and the document refuses the same two when the window is kept, the
mark being early news rather than a rule of its own (`place_form._name_row`, `item_form._check_id`,
`creature_editor._check_id`). A name is checked at the level it is unique at: a region's among the
regions, a location's among its own region's locations, both matched without case the way the
engine matches them; a file that already holds duplicates still loads and is warned about, so an
imported module can be repaired. The name a record is made under before the author has named it is
nobody's: `Ids.fresh` (`middleware/module/Ids.gd`) counts the kind's numbers anywhere in the
document as JSON — a `space_21345` a dangling goto still writes is counted too, so that number is
not given out again — and hands back one past the highest, `region_1`, `location_1`, `space_1`,
`item_1`, `creature_1`. Keeping a changed name runs the sweep the same call writes: a space's id
rewrites every `goto` and every `ChangeLocation` parameter 3, a region's or a location's name
rewrites the `ChangeLocation` parameters that name it, an item's tag rewrites every provision that
places it — nested `contents` and a person's kit among them — and a creature's tag rewrites every
occupant placed from it. A rename onto a tag the section already holds is the one rename refused:
the record stays under the tag the file defines and the rest of the edit is kept with it. A renamed
record keeps its place in its section's list rather than moving to the end.

**The file has one tree.** The regions side used to keep its own `base`, `doc` and `revision`,
outside the session the other editors share; with two doors into a place and a tree that has to
follow their edits, two documents for one file no longer works. The Regions window now joins
`ItemSession` — the frame's one session per file — and `doc` is `session.doc`; the place windows
join it too, or read the file themselves and become the window that holds it, the way an item
window does when no items window is open. `ItemSession` carries the regions section the same way it
carries creatures and conversations: `save_regions` gates on the regions rules (`RegionsDocument.save_path`) and writes
only `regions` through `ItemDocument.write_path`, and the frame's File > Save and File > Reload reach
this window through the session's `flush` and `open`, which is why `save_module` and `reload_module`
are gone.
The module tree draws that session and follows `changed`, `creatures_changed`,
`conversations_changed`, `flags_changed` and now `regions_changed`, so a change committed in a
window redraws the row wherever the author is looking; its Conversations (n) section lists each
record as "resref (n entries)" and opens the list window from the section row and the record's own
window from a record row; its Flags (n) section lists each declaration as "name (whose it is)",
read-only, since nothing places a flag, and opens the flags list window from the section row;
its region, location and space rows open the same place windows by the same key, and its rows
for what a space holds — a person, their kit, a thing and what it holds — are doors to the same
placement windows the space's own lists open, by the same key, so a placement is typed in one
window whichever door the author came through.

**A flag's state is somebody's, and the flags list says whose** (q11, and `ModuleSchemas.md` §3).
The `flags` section is a list of declarations rather than of records the world places: each
declares one flag's name and whose state it is — `character`, the play-through's own;
`occupant:<tag>`, a person the module places, by the tag the placement carries; `space:<id>`, a
place; or `world`, a fact nobody owns — and an absent `of` says `world`, which is also what a flag
the section does not name means, so every flag written before the section existed reads as it did
and declaring nothing is not a fault. That rules out the rows-in-the-tree answer rather than
merely preferring the window: no record holds a flag, so no row of another record has a subject to
carry, and a declaration is not a door onto anything. `middleware/module/Flags.gd` states the four
kinds and their spellings once, for the reader, the rules and the picker alike;
`middleware/module/FlagsDocument.gd` owns the section as the conversations class owns its own —
`add_flag`, `set_subject` (the name is not moved: it is what a `SetFlag` and every condition ask
by, so a new name is Remove and Add) and `remove_flag`, which is never refused, a removal leaving
the flag the world's own again — and `report` wishes about a person the module places nowhere or a
space it does not have while refusing only a section, a record or an `of` that is not the
schema's. The list window (`screens/flags_editor`) is a section window like the conversations
editor's: a row per declaration, Add and Change whose in one dialog that offers the four subjects
and picks a tag or a space id from the document while still taking one it has not placed yet, and
Remove; Save gates on the section's rules, writes only `flags`, and reports the rest of the
document's problems on the bar. The world's own is written as no `of` at all, which is the one
spelling of what an absence says.

**The tree opens one level deep, and Find stands on a row.** A `TreeItem` in Godot 3.5 starts
expanded, so the panel used to open on the whole document at once; now the module row and its five
sections are open and everything under them is closed, and a redraw — a window committing a change
— puts back the rows the author had opened and the row they had selected, both kept by row path
(the child indices from the root, `""` for the root), so a commit no longer shuts the row being
worked from; a row the redraw makes new is closed. Above the tree a find row (`Master/FindRow` in
`module_tree.tscn`, the house pane pattern: the row fixed, the tree taking the height left and
scrolling inside itself) searches the **document**, not the text the rows draw. Each row stands for
the strings of the record it draws — an item's or a creature's whole definition, a conversation's
whole definition (so a line in one of its entries is the conversation's hit, entries having no rows
of their own), a region's own fields but not its locations, a location's but not its spaces, a
space's but not its occupants or provisions, a person's placement record but not their kit, a
thing's own record but not its contents — because ids live only in tooltips and an entry's lines
are not drawn at all. Matching is a case-insensitive substring of any of those strings, one hit per
row however many matched, and the hits are the rows in tree order, so stepping reads down the map.
Typing reveals the first hit; Enter and Shift+Enter step to the next and the previous and wrap at
the ends (the shift key is read as Enter arrives, since 3.5's `text_entered` cannot tell the two
apart); Escape clears the field and leaves the selection where it was; the count reads `2 of 7`,
`no match`, or nothing while the field is empty. Revealing opens every row above the hit, selects
it and scrolls to it, and leaves the hit row itself closed, so the author lands on the record that
holds the match rather than inside it. Ctrl+F and Edit > Find in Module Tree (`ACTION_FIND`, its
shortcut `FIND_ACTION` in the InputMap like Ctrl+S) raise the panel and put the cursor in the
field. With no module, or one that cannot be read, the tree and the find row both stand aside
behind the status text.

**A space's window lists the people and the things; each row is their window** (q5, q8). Under
the choices, `place_form.gd` draws the people standing in the space (`occupants`) and the things
placed in it (`provisions`) as two lists in the same table a region's locations or a location's
spaces are listed in (`place_table.gd`): the same headings with the count and the buttons that work
on a picked row, the same picked-first-row rule, and the same double-click, Enter or Edit. The
People table says each person's tag and the creature definition they were placed from; the Things
table says each placement's definition and quantity, and a container's contents are rows nested
under it, as deep as the document goes. The rows are doors rather than fields: a picked row opens
that placement's own window (`screens/regions_editor/placement_editor.gd`), where a person's tag,
creature, name and conversation (picked from the document's conversations) and their kit are typed,
and a thing's definition, quantity and contents are, the kit and the contents being the same list
of doors one level down. Add appends an empty record and opens its window on it; Remove takes the
picked record and everything under it away; and an empty list erases its key. The window edits the
very record the session's tree holds, in place, so what it keeps is File > Save's to write; it
finds the record by identity, so a sibling added or removed above it moves its path without moving
the window, and a record the tree no longer holds closes it. What it keeps is checked first by
`RegionsDocument.set_placed` on a copy of the document, so a refusal — a person with no creature, a
quantity that is not a number — is in the document's own words and leaves the record as it was. A
record Add made that nothing was written in is taken out again when its window closes, and
File > Save's merge asks every window first for the same reason. A placement naming a definition
the module does not hold is kept and marked "not in the module" beside its picker, the way a choice
whose goto names no space is marked: the items side's self-containment rule is what reports it, and
the frame's fresh-fault rule refuses a save that would introduce one while tolerating one the file
already carried. Each window keeps the record it was built from, so keys the form does not draw
ride through. `RegionsDocument.set_placed` is the API's twentieth public method — the limit under
`.gdlintrc` — and it validates the shape in the game's own words before writing both lists onto the
space by id.

**A conversation is a record, and a reference to it is not a word** (q3). A creature definition
and an occupant placement carry `conversation` by the resref of a dialogue, and the module holds
the dialogue as a record of its own in the conversations section: `middleware/module/
Conversations.gd` reads that section in one place — the resrefs a document holds, the entries of
one, where its first entry sits, and the name the game plays an entry under — and
`middleware/module/ConversationsDocument.gd` owns and validates it, rewriting a rename through
every reference to the record — a space's choice, a person — while the entries' ids are the
conversation's own (`eNN` as the converter writes them): the name the game addresses an entry space
by is the resref and the id joined (`Conversations.entry_space_name`, `<resref>_<id>`), so a rename
moves those names and touches no id, no `goto` and no choice's `entry`. A space's choice names a
conversation rather than a space, in `conversation` with an optional `entry`; the old space-backed
reading (the converter's `<location-slug>__<resref>_eNN` entry ids, each entry space naming its own
`conversation`) is gone, with no compatibility path, because no shipped module holds one. Both
fields are therefore picked from the conversations the document holds rather than typed, and each
picker carries a small **Open** button that follows the reference to the conversation window
(`screens/conversations_editor/conversation_editor.gd`), where its entries and replies are typed
and followed. An entry's `actions` are stated only where the line does something: a line that does
nothing but say its words is the game's `ShowText`, which is not an action of the line and is not
written out, so most of a converted module's entries have no action row and none is invented for
them (ModuleSchemas.md §3). A name no record answers — a file written by hand, or one whose
choices have not caught up — is kept and marked "not in the module", with Open disabled,
rather than rewritten;
the items side's save gate refuses it, while a load tolerates it so the file can be opened and
fixed, and the regions side reports a placement's dangling name as a warning rather than a
refusal, because the game's validator reads the field as a string and asks it for prose
(`RegionsDocument._conversation_warnings`). Every picker in the space form that names another
record is treated this way, not the conversation alone: a choice's destination carries Open to the
space it leads to or, where it starts a talk, to the conversation it names, and an item or a
creature placement carries Open to that definition's own window — the same scene and key the
module tree's rows use, so a record is one window whichever door asked. Each says the same two
things: what the document holds is offered, and a name it does not is kept, marked "not in the
module", and left with Open disabled.

**A condition is drawn on the row that asks one.** Every row that can ask something — a space's
action, a space's choice, an entry's action, an entry's reply, and an item's use — draws what it asks
(`user_interface/condition_field.gd`), so the camp's four arrivals and the beach hub's three "Talk
to Sebastian" rows are told apart on the screen rather than by opening the file, and a row taken out
and added again can be given its condition back rather than losing it. One control serves all five,
so what a condition may ask for is the same in every window that asks it and the words under a row
cannot drift from the fields behind them. The row is a line: the name at the form's own column width
(`place_form.FIELD_WIDTH`, 180 in the place window, 90 in the conversation window, 120 in the item
wizard) and a button
whose text is the condition in words. The button is the way in — pressing it shows the fields under
the words, pressing it again puts them away — which is what lets a list of choices be read down for
which of them are guarded: a row that asks nothing is one line saying `always`, where a row that set
out its fields would be several lines of mostly empty ones. The fields are `Who is here` (a tag,
blank for anyone), `Carrying` (the id of a thing definition the module holds, blank for nothing),
`Shown before` (asked nothing, only on a first arrival, only on a later arrival)
and `Flags`, a line each of flag, `is` and the button that takes the test out, behind `Add test`.
The words are the whole of the condition read back, in the order the fields are read: `on a first
arrival, while p1D10Sebastian is here, if iGoneToBoat is 1`, and `if iGoneToBoat is 0 and
iTalkedToSebastian is 0` where it asks the flags two things at once. What is written back is written
the converter's way (`Phase2/Tools/nwn_to_module.py::_a_condition`): one test as `flag` with `is` and
several as `flags`, the person as `occupant`, the thing carried as `carries` and the shown-before
test as `visited`, each only where
it is asked, so a converted module's condition goes back into the file in the spelling it came in and
a conversion stays a no-op. A row that asks nothing writes nothing: the value is the empty
dictionary, which erases `requires` rather than writing it empty, the way an empty list erases its own
key. `requires` had been one of the keys the two forms' headers said they do not draw, and both
headers are corrected; what still rides through undrawn is what neither form draws, such as an action
block's keys the toolset's list does not carry.

**Three fields the forms did not draw are drawn where the record that owns them is typed.** A
person's `description` is a passage box in the creature window beside the name — the same box a
space's prose and a region's description are typed in (`PassageBox`) — written as the document spells
it, `{default, overrides[]}` with the file's overrides kept, and erased when the box is left empty
and the record states no overrides: the default is the words for a reader who named no genre, so a
record with none is a record with no description rather than one with an empty one. A person's
`fight` is a `Fight` section, drawn only where the module states one: `Add fight` presses a block
into being, `Remove` takes it out, `Hit points` and `Gives up at` are numbers, and the ability
rows are the ones the record states, in the order it states them, with `Add ability` picking from
the play's own thirteen ids — its fourteen abilities less Appearance, which a conflict never
reads (`middleware/capabilities/GameCapabilities.gd`, which spells them once). An ability the
file does not name is not invented, because a score of 0 and a score the module
never wrote are two different things, and a module that says nothing about a person is one the game's
own opponent stands in for. `as_written` stays undrawn — the source's own numbers, kept for a reader
comparing the two files rather than for an author to set — and a `Gives up at` box left empty writes
no `yields_at` at all, since that and 0 are one thing to the game and the absent key is what a person
who fights to none is written as. Where a space stands is a `Location` row in the space's own window:
what names the place it stands in, and a `Move…` button whose menu is every location the module
holds, read in document order as "Region / Location", with the space's own place ticked and
unpickable. The move is not a field of the record — a space's place is the document's and no key
states it — so the form hands the request to the editor, which performs `RegionsDocument.move_space`
when the window is kept, and `_settle` then recomputes the window's key, title and home address from
the record: the window that was keyed by "Island / Boat_001" is keyed by "Dock / Boat_001" after the
move. What a move has to follow is inside the document: a choice names a space by id wherever it
stands, so every `goto` that named it is unchanged, while a `ChangeLocation` names its destination a
place at a time — region, then location, then space, and the game looks for the space inside the
location it was given — so the landings that meant this space have two of their three names rewritten
with it (q11).

**A save of one section is not refused by another section's problems.** That came out of driving the
window: `RegionsDocument.save_path` checked the regions rules and then handed the document to
`ItemDocument.save_path`, which validated the **whole** document before writing, so on
`Module_Demo_004_Tempestia.json` — whose `items` section was missing eight `container.slots` the
items schema wanted, and which the regions editor does not own and cannot fix — the regions window
could not save at all. `ItemDocument` now has `write_path`, the file half without that other gate, and
`save_path` is `write_path` with this section's own validation in front of it, which is what its
callers — the items wizard and the app's own Save — want. The regions side gates on its own rules, writes
through `write_path`, and carries the rest of the document's problems back to the window, which shows
them beside the save: `Saved Module_Demo_004_Tempestia.json - 1 region, 22 locations, 162 spaces - 8
problems elsewhere in the document`, with the list behind the button that appears when the bar is not
carrying them. (Those eight are gone now: a container the file gives no count is read and written with
a default — `ItemSchemas.md` §5's `container.slots` row — so the rule is shown by a document the items
side still refuses, such as a count that is not a number.) The rule that falls out of the two halves
is the one §8 q7 asks for: **what you own
refuses, what you do not own you report.** The JSON view changed in the same pass: in this window it
is the window's own exclusive dialog rather than a floating panel, so what the author is reading is
the regions section and nothing behind it is half-committed while they read it (the items wizard still
opens its items section as a window of its own — §8 q13).

**The JSON view is the text and nothing else.** Driving it turned up a band under the text —
"Read-only - this is what Save would write" — which said nothing while the text was what a save would
write, was the only place a *failed* view said anything, and was drawn wider than the dialog's frame,
over the edges it was meant to sit inside. The band and the view's own padding are gone; what the
band used to say is said where the rest of the news is, in the title of whatever is showing the view:
the plain title while the text is what a save would write, the reason attached to it when it is not.
What the text keeps is the frame's padding and nothing more — which is less than it kept before,
because the padding had been paying for the band twice: the `Dialogs` margin was the band's height
*plus* the padding, while a dialog draws its band above its rect rather than inside it, so every
dialog in the app sat in a gap as tall as its own title band. The margin is the padding alone again,
and the band is the frame's own top border.
The dialog is resizable as well, and it is drawn the way the app's windows are — the same one-pixel
line around its whole frame, band included. That line is not something a scene carries, and neither is
the panel it is drawn with: the panel is made where a dialog is laid out (`DialogLayout.fit_edge`) and
given the app's one line (`UiScale.window_edge_style`), so the app's dialogs are outlined the way its
windows are rather than by a copy of an edge each. Looking the view over again is what turned up the
reason that matters past this dialog: a band stands against whatever the dialog was opened over, and
the menu bar is made of the same light the band is, so the picker "Open a module" reads as a band
melting into the menu until it has a line. The line cannot be the edge panel's own rect: 3.5's
`AcceptDialog` places every control child itself, from the `Dialogs` margin, and what it hands a child
is the room the *body* holds, which stops above the button row and starts below the band, where the
line has to reach. So the panel keeps the rect the dialog gives it and the line is drawn outside that
rect with the stylebox's expand margins — one pixel out for the frame, the band's own height above it.
Those distances are measured by the panel itself (`user_interface/window_edge.gd`) rather than by the
layout above it: a dialog places the panel when it is resized, and it places it *after* its own
`resized` signal has gone out, so a fit made from the dialog can read the panel where it used to be and
leave the line around the wrong rect until something happens to fit it again — which is exactly how
the suite caught it, as a line drawn around a dialog that had just been dragged wider. Being placed is
the panel's own news, so the panel fits the line then, and again when a theme reaches it; and the fit
writes only the offsets that moved, because a stylebox put on a control is watched for changes and 3.5
tells that control its theme has changed whenever the stylebox changes, so writing the same numbers
again would be heard as a theme change and fit again, for as long as the app is up. The app's own
window wears the same script and the same stylebox for its own edge, with no offsets to carry: its
panel is placed by the scene's anchors, already covering the band. One script, one line, every window
and every dialog. The border a dialog is dragged out *by* is the theme's
`scaleborder_size`, four pixels of an otherwise invisible frame in the engine's own theme; the app's
theme sets eight, following the type, so the corner can be found.

**A fifth pass flattens the list to the regions it holds.** The Regions window was the last list
with a tree under it: its rows were regions, the locations in them and the spaces in those, while
the items window and the creatures window have always been a list of one kind with its counts beside
it. The rows are now regions and nothing under them, for the reason the creature window shows its
overrides as buttons rather than as rows: what a region holds is that region's own window's
business, and its window lists its locations — a location's window its spaces — in the same table
the list is: a heading with the count and Edit, Add and Remove, then a row each saying the
location's name and how many spaces it holds (a space's id and what is in it), picked as in the
list, opened by a doubled click or Enter, and added, opened and removed from those buttons.
Nothing is lost, and the list stops reading as three kinds of row at once. The list says
what each region holds in a second column ("2 locations, 4 spaces"), keeps the counts, the start and
what the rules have to say on the status bar, and wears the header the other two wear: the name of
what is listed, then Show JSON, Edit, Add and Remove together above the rows, with the empty and
unreadable hints under them and the picked row's hint on the bar. The first region is picked when
the list is drawn, as in the creatures window, so Edit and Remove have something to stand on.
Adding a region still makes one and opens its window; removing one takes it and the windows on it;
a region's locations and spaces are added, opened and removed in the window above them.
One table script (`user_interface/place_table.gd`) draws all three: the Regions list derives from
it (`region_list.gd`), and a place window's child list is it, so a later drag-and-drop reorder is
added there once and every list of places moves a row the same way. A space window's people and
things are that table too — a list of things nests a container's contents as rows under it, so the
one table draws what is placed as well as what a place is divided into — and the picked row's
fields are shown under its table, as a place's window is under the list. `regions_editor_test`
drives the places under a region through that child table rather than through list rows — 173
checks with the table's second form.

**The canvas is carried over rather than dropped** (§7 q6, decided). Containment is a strict tree
— a region holds locations, a location holds spaces, one parent each — so a tree of rows can
express the structure. Navigation is not a tree: an option names a space by id from anywhere in
the document, and in the module the repository ships, `Boat_001` is named by eleven different
spaces, two boat spaces name each other, one water space names itself, and some spaces are named
by nothing at all. That is a digraph, and a tree can draw one only by repeating a space under
every parent that names it: eleven rows for one space, one row per edge, and a cycle that reads
as two unrelated rows. So the new editor is a list of regions, a window for each place and a canvas
over one document — the list and the windows edit structure and fields, the canvas draws the edges.
The four
canvas widgets (`space_object`, `sortable_list`, `zoom_and_drag`,
`space_object_scroll_container`) were **copied** into the new editor and rebound to the document,
so the XML editor keeps working untouched until the switchover; `sortable_list` has since been
retired from the new editor with the map's row dragging (below). What is not carried over is the
part of the canvas that is the XML spelling itself: the trailing-index arithmetic that paired a
label with its goto, the renumbering that implemented a reorder, and the three id-repair walks
over `module_dict`, `space_dict` and `connection_dict` — a rename is now one call on the document
and the canvas redraws. What is added is that the spaces no walk from the start reaches are drawn
in a row of their own below the walk rather than quietly omitted — each card wearing its
**NOT REACHED** badge and the status bar counting them, so the row needs no heading of its own —
and a module that flags no start draws every space that way, the bar saying so — and that
every gesture the canvas offers by dragging also exists as a button in the window on the node, so
the editor is still drivable by keyboard.

The port was made the way the old canvas could not have been: **abstract first, then the window**.
`middleware/module/RegionsMap.gd` is the abstraction — `cards(doc)` and `wires(doc)`, pure
readings of one document, with no screen and no mutation. A card carries where the space sits, its
id, region and location, action, prose, start and unreached flags, its choices (index, label,
goto, and whether the goto names a space this document holds) and what it holds counted; a wire is
one choice, with its ends resolved by address or `to` empty for a blank or dangling goto. It walks
reachability itself rather than asking `report`, because the walk the layout starts from is the
same rule and a cycle must end. It is its own file because `RegionsDocument` is at its
twenty-public-method cap, which is also the reason its own suite (`regions_map_test`) can test it
on dictionaries alone.

`screens/regions_canvas/` is the window: `regions_canvas.tscn/.gd` joins the file's session
exactly as the list does and follows `regions_changed`, `changed` and `modified_changed`;
`space_card.tscn/.gd` is `space_object` rebound to a card dictionary and drawing nothing it was not
given; `zoom_and_drag` and `space_object_scroll_container` are the copies above,
the zoom pinned to the pointer by arithmetic on the container's transform rather than by a lerped
pivot, and the scale clamped. A dragged card moves as far as the pointer does on the screen — the
motion is divided by the zoom's scale, since the card is laid out in the canvas's units — so at any
zoom the card stays under the pointer. The layout is a breadth-first walk from the start, a column per
depth, each column stacked in the order the choices are written; a card drawn once is not drawn
again, so a cycle ends. The wires are one `Line2D` per edge, run from the offering card's edge on
the side its target lies — its right when the target's middle is right of the offering card's
middle, its left otherwise, so the one line of a cycle leaves by the other side — at the choice's
height, kept on the card, so a row scrolled partly out of view starts its line at the card's
bottom rather than outside the box, to the nearest of the target card's four corners and four
side middles — a line into a card on the right lands on its left side, a corner when it comes
from above or below the card's middle and the middle of the side otherwise — and recomputed every
frame, so they stay glued while a card is dragged or the canvas is zoomed and
panned; both ends are read from the rectangle the card is drawn in, since 3.5's `get_global_rect()`
reports the size unscaled and a zoomed card would otherwise put a line inside or outside it. A
choice that names the card it is offered on has nowhere to go — the shipped module's `Water_001`
offers one, its "NA" — so it is drawn as a circle out of the card's right edge and back into it
beside its row, below the row when the card has the room and above it when it has not, with the
caret on the far point of the circle, since a line of no length with a caret standing on the
card's edge reads as nothing. A
landing line is drawn in a colour of its own, since it is not a choice the player makes,
and every line carries a caret at its middle turned the way it runs — a polygon child of the
line, since a `Line2D` has no arrowhead of its own — drawn at the size it has at zoom one
however far the canvas is zoomed out, since the canvas's own scale would shrink it to a fifth
of that at the smallest zoom and it is the one mark on the map that is read as a mark, and
grown with the line when the zoom is past one. A card's prose is the space's `text` only as
far as the card's few lines hold: the excerpt ends at a word with an ellipsis, and the whole of it
rides in the card's **one hovertext** — the same words wherever the pointer stops on the card, so
the prose label and the choice rows take neither a hover nor a press of their own and the card
answers for them. The tooltip is drawn at the app's
type size however the canvas is zoomed, since 3.5 draws a tooltip at the scale of the control
under the pointer, so it would shrink with the cards until the prose could not be read; the card
and its choice list — the control a hover over the rows finds — hand the engine one drawn at the
app's scale and counter-scaled by the canvas's
(`user_interface/app_scale_tooltip.gd`), and at zoom one they hand back nothing and the engine's
own tooltip stands. Because 3.5 does not always give a tooltip that scale — one that replaces a
tooltip already up has the old one's deletion forget the control the engine meant to measure, so
it is left at scale one — the tooltip lays its words out against the scale it actually ends with,
and places itself by the pointer at the size it is drawn at, rather than the size measured before
the scale was known (`user_interface/app_scale_tooltip_popup.gd`). A prose the card holds whole is
not repeated in the hovertext: the card's own words — what space this is and how to open it —
are the whole of it then. The excerpt is
fitted by asking the label how many lines it wraps the text to against how many it draws — the
font's own line height leaves the theme's line spacing out, and so counts a line as room that the
card does not have. The row of spaces no walk reaches carries no heading: each card wears its
**NOT REACHED** badge and the status bar counts them, so nothing on the canvas has to be placed
apart from the cards themselves.

The view the map was left at is the author's and not the document's, so it is kept away from the
module, in the settings: `user://toolset.cfg`'s `[map]` section, one entry per module path, holding
each space's place on the canvas, the zoom's scale and the pan. It is written when a gesture ends —
a card let go, the wheel, a pan released — and one write serves a burst of them, deferred to the
end of the frame; it is read when a window opens on the file, before the map is drawn, so the map
opens where it was left, and a second window on the file opens there too. A saved place for a
space the document no longer draws is dropped by the next write rather than kept for a space that
may come back. Three buttons in the map's header put the cards back in an arrangement rather than
the author's: **Auto-arrange** is the way back to the layout the walk makes — it forgets the dragged
places, lays the spaces out again from the start, puts the zoom back at one and the pan at its
corner, and writes what it made, so the settings hold the arrangement and not the drag that was
forgotten. **By place** does the same to the view but groups the cards by where they live instead
of by the walk, and groups it in two dimensions: a location's spaces are one block of closeness,
packed in a grid as square as their count allows — the first at the top left, then across and down
— the location blocks of a region are a grid of their own, as square as their count allows, in the
document's order, and the next region's grid starts below the one above it. The gaps grow with the
group — cards within a block, blocks within a region, regions above one another — so each reads as
a group within the one above it. **By place, then walk** groups them the same way and fills each
location's block in the order the walk from the start reaches its spaces, a space nothing reaches
last, since the walk says nothing about it; the locations themselves keep the document's order
either way, the place grouping the cards and the walk only ordering what is inside one. Nothing is
pooled in a row of its own there — a space nothing reaches sits in its block like any other, with
its NOT REACHED badge saying so — and the address's own indices group the cards, so a rename does
not move them. The arrangement chosen is kept while the window is open: a card added or forgotten
afterwards goes where that arrangement would put it.

The map also turned up a fault in the window's chrome older than it. A hosted scene's controls can
stand outside the panel — the map's cards are clipped by their canvas, and clipping is drawing and
not picking, so a card off the canvas edge is still picked where its rect is — while the window's
resize borders stand a few pixels outside the panel and are its own children, under the content
every window adds last. So a card reaching past the canvas took the press meant for the window's
right border: the border's cursor never came up there, and the drag moved the card. The window now
raises its eight resize borders above the content when it takes a scene in, and the maximize and
close row above the top-right border, where the chrome suite holds it, so the borders are always
what is picked at the frame.

**A maximised window fills the room below the header, and the header is not that room.** The menu
row is the app's header: it is where the window was opened from, it stays readable while a window
fills what is below it, and nothing is drawn over it. A maximised panel starts under the row — the
panel asks its host how far down the header reaches (`main_menu.header_height`, the menu bar's own
measured height, so a larger type moves the window further down) and keeps its chrome's room below
that — where it used to fill the whole rect and cover the menus. Maximising is also asking to be
seen: `toggle_maximize` raises the panel, so the title bar's doubled click, the window button and a
screen's own call all bring the window being filled to the front rather than leaving it behind one
it was opened beside. A panel whose host keeps nothing above its windows — a test's bare control —
is given no header and keeps the whole rect. Dragging a window by its title bar can still carry it
over the row; clamping a dragged window at the header is a separate gesture and is not done.

The card is a thing to grab and a door, and **the map writes nothing**. Its old row dragging —
a row dragged up or down making the space's new order of options, a row dragged onto another card
pointing that choice there — has been taken out: a card is a read-only view of its space, so a
gesture on it can only pick it, drag it about the map, or open the space's window, and every change
to what the space is or offers is made in that window. The fields, the choices and their order,
where a choice leads, the start flag, adding and removing are the place windows', which a
card opens by doubled click or Enter: `PlaceEditor.open_place`, the one door the Regions list and
the module tree use, so every way to a space raises one window. Any press on a card picks it,
a press on a choice row included — the row and the list take no press of their own, so the press
reaches the card itself — and the card is what a drag moves. The canvas opens from **View >
Space Map** (`ACTION_VIEW_MAP` in `main_menu.gd`, through `WindowOpener.open_or_raise` like the other
View items); the XML editor stays where it is, untouched, until it is retired in a later pass.

Size, roughly: the XML-shaped half of the 737 lines — reader, writer, `space_dict` construction,
id repair, option pairing and renumbering — is what goes, and it is on the order of a third of
the file, plus the UI that binds to it. The document API is small because it exists. The canvas
copy is the one piece that makes the new editor larger than the old one before it makes it
smaller, and it is why the switchover waits for the copy to work rather than for the tree alone.

Not included: the XML shape staying writable. Once this editor edits `regions`, XML is either an
export with a stated loss (the header, `_notes`, `items`, `provisions`) or it goes. §5 of
`ModuleSchemas.md` is the argument for its going: a hand-edited module XML in the corpus does not
parse, and the game's XML loader walks past what it does not understand, where the JSON reader
refuses a file rather than half-reading it.

## 7. Verification

Nothing today tests the module editor beyond its title, so the work arrives with its suite rather
than repairing one:

- `regions_document_test` for the API on its own, and it is in the tree with the API: load (both
  reads), validate (each rule of §5a refused by name, and each warning asserted not to refuse),
  every mutation, `set_placed` (both lists written, nested contents copied rather than shared, an
  empty list erasing its key and an absent one left alone, each shape refused in the game's words,
  and a placement naming a definition the module does not hold kept while the regions still load),
  what a save's gate is (a document whose regions are sound is written whatever its
  `items` say, with the items side's objections coming back as problems, and a document whose
  regions are broken is still refused by name), and a merge where another writer changed `items`
  while this one changed `regions`, and a region's and a location's description written with the
  name while a space's is refused, a rename following the choices that name the place — one in the
  same location and one that crosses to another, a move taking the landing that named the space with
  it to the place it stands in now while a landing that named it somewhere else is left as written —
  and a person carrying a conversation the document holds no entry for warned about rather than
  refused, and a second person under one tag refused by name while two people under two tags
  load — 335 checks;
- a `conversations_test` for the section's reader and its owner (`middleware/module/
  Conversations.gd`, `ConversationsDocument.gd`): the resrefs in document order and each once,
  a definition's entries and where its first entry sits, the name the game plays an entry space
  under built from the resref and the entry's own id, a conversation created with one entry, one
  way out and no action at all (the section's made record being a valid one), renamed with every
  reference to the record — a space's choice, a person, the
  creature definition behind them — following the name while its entries' ids, the reply gotos
  and the choices' `entry` fields are left as they were, and removed only where nothing still
  names it; an entry list written through `set_entries` and refused where it names an entry a
  reply still leads to, a reply that leads nowhere, an entry whose played name is already a
  space's or another conversation's entry's, and an id minted as the first number its own
  conversation does not use even where another conversation holds it while a space of that name
  makes the number be passed over; a rename refused where the names its entries would take are a
  space's or another conversation's, leaving the record as the file had it; and a document with no
  conversations making no objection while a malformed section is refused by name — the count the
  suite prints;
- a `conversations_editor_test` for the list and the conversation window
  (`screens/conversations_editor`): a row per record from the section, Edit and a double-click as
  doors into the record rather than forms, Add making a playable record and opening it — each new
  conversation's entries minted from `e00` whatever the conversations beside it hold, the id row
  reading that id with the space the game plays it as in its hint (`watchtalk_e00`) — Rename
  moving every reference to the record with the name — a talk choice and a person — while the
  entries' ids, the replies' gotos and the choice's `entry` are left as they were, and Remove
  refused while something still names the record; the conversation window
  filling its form from an entry, keeping what is typed into the tree (`set_entries`) rather than
  the file, adding and removing entries and replies, an entry that does nothing but say its words
  stating no action at all and the last action row taken out leaving it that way, refusing a reply
  that leads nowhere,
  following a rename onto its own key and title, and closing when the record is taken away under
  it; and the list's Save writing the entries its conversation windows held, asking before
  closing with them, and refusing a file whose conversations are broken;
- a `flags_test` for the section's reader and its owner (`middleware/module/Flags.gd`,
  `FlagsDocument.gd`): the declarations in document order, a flag's subject read as `""` for the
  world's own whether the record leaves `of` out, spells `world`, or is not in the section at all —
  and a spelling nothing knows answered as written rather than as the world — the four kinds and
  their spellings stated once, a declaration created with the world's own written as no `of` at
  all, moved between the character, a person the module places, a place and the world, and
  removed (never refused, a removal leaving the flag the world's own again), a refusal by name for
  a name that is empty or already declared and an `of` that names no kind or nobody after its
  colon, no section at all making no objection, a person the module places nowhere or a space it
  does not have warned about rather than refused, and a save that merges against another writer's
  items — 84 checks;
- a `flags_editor_test` for the list window (`screens/flags_editor`): a row per declaration with
  whose it is and the tooltip naming it, Add declaring one — a name another record declares marked
  and refused, the world's own written as no `of` — Change whose moving the subject with the name
  shown and not typed over, the picker offering the four subjects and, for a person or a place,
  the tags the module places and the spaces it has while still taking one typed rather than
  picked, Remove taking a declaration away rather than refusing it, Save writing the section and
  refusing a section two records declare a name in, Show JSON printing the section, the close
  guard asking before it drops the edits, and the no-module and unreadable states — 59 checks;
- a `regions_editor_test` for the window, in the tree with its first pass and rewritten by its fifth:
  the list of regions with its two columns and what each holds, the bar's summary of what the rules
  say and what is marked where they are broken, the places under a region opened from its window's
  own rows, the JSON view — the regions section and nothing else, in the window's own dialog,
  wearing the line the app's windows wear around its whole frame and keeping that line and the text
  with it when it is dragged bigger — the app's File > Reload, the View menu's Regions item, how the tree
  takes the height of the window, and the two states with no module and with a file that could not be
  read. Then the editing, driven the way the window is driven and not by calling the document: a row
  opened by a doubled click, Enter, an activation or the Edit button opening the place's own window;
  the three kinds added and removed, with a region removed from the list and locations and spaces
  from the window above them and the window on each following; a name, a space's id with the
  choices that named it following, its prose, its parameters, its start flag, a choice added,
  pointed at from the menu and taken out, and an action the toolset's list does not carry kept as
  the file writes it; the window's draft kept on close and refused by name where the document
  refuses it; the app's File > Save writing the file and reading it back with the marker down; a
  module whose `items` are missing what the items schema wants still saved with the bar saying how
  many problems it left standing in the rest of the document; and closing with edits held — asked
  first, then written by the question's own button — 173 checks;
- a `place_editor_test` for the place window on its own, opened the way both doors open it: the
  title, status bar and the absence of a Save button for each kind; a draft typed, the close
  question asked and each of its three answers; a rename rekeying the window, retitling it and
  rewriting every choice that named it; another window's edit refilling the form, an insertion above
  the place resolving to the same place, and a place that is gone closing the window (or staying
  and saying so while it holds a draft); a document the rules refuse keeping the window open with
  the rule in the bar; the same place asked for twice keeping the author's typing; the keys both
  doors compute; the lists a region and a location hold — each row opening its place's window under
  the key the list uses, Add making a place under a name that is not taken and opening it where it
  is named, a removal the document refuses shown by name, and a space nothing names removed; and
  the placements — the people and the things read into two lists in the same table the places are
  listed in, each row opening that placement's own window under the key the lists use, Add making a
  record and opening its window, a thing added inside a container, a person added with the creature
  and tag typed, a tag another person already holds marked as it is typed, the lists emptied and
  their keys erased, an undefined definition marked rather than
  erased, a person's conversation picked from the document's conversations, marked when the file
  names one it does not hold, and opened in the conversation's own window, an item placement
  opening the item's window, a person with no creature refused by name, and a region's and a
  location's description typed and kept beside the name; a condition drawn on an action row and on a
  choice row and read back off them — the camp's own three shapes, one test spelled `flag` with `is`
  and two spelled `flags`, the words a row reads while it is collapsed, several actions keeping their
  order across a keep, a row taken out and added again given a condition back, and a condition
  cleared erasing the key; the move — the row saying where the space stands, the menu listing every
  location in document order with the space's own place ticked and unpickable, and a move to another
  location landing on keep, leaving the window keyed, titled and addressed on the space's new place
  with the choice that named it unchanged; every reference picker carrying Open to
  what it names — a choice's destination to its space, an item or a creature placement to that
  definition's window — and a name the document holds nothing for marked with Open disabled — 290
  checks;
- a `placement_editor_test` for the one window a person or a thing is typed in, opened the way
  both doors open it: the keys and titles both doors compute; a person read into the form by tag,
  creature, name, conversation and kit, a thing by item, quantity and contents; a draft typed and
  kept onto the session's record in place, the key following a tag typed over; a quantity the
  document refuses leaving the record as it was; a draft dropped on close putting the record back;
  a record Add made taken out again when it is closed unwritten, or when File > Save's merge asks
  it, and left in the tree while its window corrects a refusal; a sibling added above moving the
  window's path and key without moving the record, and a record removed elsewhere closing the
  window; a stale address closing it; the same record asked for twice keeping the author's typing;
  the kit's Add opening the new thing's window; the conversation and item doors; and no module, or
  a file that cannot be read, said on the bar — 87 checks;
- `item_session_test`'s regions half: a save through `save_regions` claiming only that section, the
  regions rules in the frame's fresh-fault comparison (a fault the run introduced refusing the
  write, a fault the file carried tolerated), and a placement that names no definition in the
  document refusing the flush by name;
- a `regions_map_test` for the abstraction on dictionaries alone, before any window draws from it:
  a card per space in the document's order, each carrying its id, region, location, action, prose,
  start and unreached flags, the people and things counted, and its choices in order with the ones
  that name nothing or a space the document does not hold marked unconnected; a talk choice
  connected when the document holds the conversation and otherwise not, drawn as no wire and
  leading to no card; a wire per choice that names a space
  with both ends resolved by address, a blank or dangling goto leaving `to` empty and a blank goto
  not resolving to a space that happens to have no id; the walk's reachability — what the start
  reaches through choices and `ChangeLocation` landings, what nothing reaches, a cycle (both ways,
  and a space naming itself) ending rather than running on, and a module with no start reaching
  nothing while the cards are still every space; and malformed records answered rather than
  failing — 69 checks;
- a `regions_canvas_test` for the canvas window, driving it the way the author does rather than by
  calling the document: a card per space with its badges, names, action, prose and choice rows in
  the space's order, a talk choice's row reading "Talk: <resref>" with no line and a name the
  document does not hold marked so, prose too long for the card cut at a word with an ellipsis and
  the whole of it in the card's one hovertext, which the card and its choice list — the control a
  hover over the rows finds — answer with at the app's type size whatever the
  canvas's zoom — the tooltip's box the label as drawn, the words still the app's size and the
  tooltip back on the screen when the engine hands it a scale of one — while the prose and the rows
  take no hover and no press of their own; the walk laying the start first, its destinations in the column beside it and
  a cycle drawn once; the spaces nothing reaches in a row below the walk, saying so on their
  cards; a module with no start drawing every space in one row and saying so; the lines —
  one a choice, one a landing in its own colour, two choices to one space two lines, each leaving
  the side of its card the target lies on at the choice's height and never below it — a row taller
  than the card starting its line at the card's bottom — reaching the nearest corner or side
  middle of the target, the cycle's way back leaving by the other side, a choice that names its
  own card drawn as a loop out of the card's edge and back into it beside its row, below the row
  or above it when the card has no room below, both ends on the edge, with a caret at its
  middle in the line's own colour and turned the way it runs, keeping the size it is drawn at
  when the canvas is zoomed out, and the brightening a picked card
  gives the lines at its ends; the card's gestures — a click picks, a press anywhere on the card, a
  choice row's included, picks it and grabs it while the row and list take no press of their own,
  a drag moves it as far as the
  pointer does even when the canvas is zoomed and the place survives a redraw while the others keep
  their layout places, a doubled click opens the space's one window on that space and asking again
  raises it rather than stacking a second; the session the window joins and the meta every window
  finds it by, with zoom and pan touching neither the document nor each other and a line keeping to
  its card and a row's place read from the card as drawn while the canvas is zoomed;
  the redraw an edit in another window causes and a space added elsewhere arriving as a card, with
  the map writing nothing as the cards are picked and dragged; the view the settings
  keep — a card let go writing its place under the module's path while the document is untouched,
  the wheel's scale kept beside it, a window opened on the module again laying the card where it
  was left and at that scale, auto-arrange putting the scale back at one and the pan at its corner
  and the cards where the walk lays them, by place grouping them by region, location and space in
  blocks of closeness with the next region's grid below the one above it, by place, then walk
  filling a location's block in the order the walk reaches it and putting the spaces nothing
  reaches last, the settings holding each arrangement it made and the walk's button laying the walk
  again after it, and a saved place for a space the map no longer draws dropped by the next write;
  and the states with no module, and with a file that cannot be read — 185 checks;
- a conversion check beside them: `Module_Demo_003_Loc.xml` and `Module_Demo_003_Loc.json`
  already agree as data (`ModuleSchemas.md` §5), so reading the document and writing it again is
  asserted to be a no-op, and the two legacy shapes of §3 are asserted to be refused (or
  imported) the way §7 q2 decides. Run by hand on a copy of the repository's own
  `Module_Demo_003_Loc.json`, the no-op holds through the window: Save with nothing changed
  rewrites the file with the same md5, in `JSON.print(doc, "  ")`'s formatting, and a field
  edited and saved is in the file with the rest of it unchanged. Nothing in the repository's
  modules was written by the toolset in the checking. The same run on
  `Module_Demo_004_Tempestia.json` with nothing changed leaves it equal **as data** — parsed, the
  two files are the same document — though not byte for byte: the file spells `"\u2026"` where the
  toolset's writer writes the character, writes an empty `"action_params": []` on one line where
  the writer breaks the empty array over three, and writes a whole number the file spelled with a
  fraction bare — the source's `as_written.challenge_rating` is `48.0` and the writer's is `48`,
  the same number the engine reads and not the same text. So a diff taken after a toolset run on a
  shipped module is the writer's spelling rather than the document's content.

The two windows the items side and the creature side are typed in carry the fields the
field-coverage pass added to them, and their own suites are where those fields are checked:

- an `item_description_test` for the window the wizard opens on one item, which is where the form
  itself is checked — the switches that grey a row rather than take it away, what a cleared or
  switched-off field does to the record, the two kinds of card, the two numbers a fight reads off
  what is worn, the effect and cost a use carries, and the record the form hands back with every
  field it does not draw left as the file had it. What the form had left out is drawn now, and
  checked with it: whether the item stacks at all, whether the kind is a player's to pick up at
  all — the first of the aspects, and the one the three economy rows hang on, greyed without it
  and taken out of the record with it (`ItemSchemas.md` §3-4), the capability the item asks for
  before it can be used with the words of the refusal, whether it is a plot item, what it is worth
  as three plain numbers (`#120`'s unit still open), the weapon's damage number beside its dice,
  the range named `melee`, `thrown` or `ranged` — where a `Ranged?` box could say only `ranged` —
  with the distance live for the two that reach and `(none)` taking the whole of the range out of
  the record, the length of a use's effect, the quantity a use consumes, the same gate group one
  level down on a use, how the attempt is decided with a `check`'s own skill and modifier (and
  `auto`, which is absent, writing no `resolution` key at all), and one card per genre holding
  that genre's three messages. A key of an aspect no row draws rides through a save as it came,
  and a damage number the file wrote as words reads as no number and is written as `null` —
  202 checks;
- a `module_editor_test` for the window that holds the file's own fields: the module read off the
  file's name, the system picker with an id the toolset's list does not name kept, the notes typed
  one per line, the save that writes the file from the tree, the session the items window joins,
  the four buttons into the section editors, the close guard, and the current module it reads. The
  version row joins them as one more thing the window shows and nothing writes: it reads
  `ItemDocument.VERSION` on an empty label and there is no widget behind it — 57 checks;
- a `creature_editor_test` for the two windows the creature side is edited in, the list and the
  window opened on one person: a row as a door into the record rather than a form, the creature's
  own fields kept into the tree, the window opened alone reading and writing the file itself, and
  one Save writing it with another section's faults reported rather than refused. The per-genre
  override is the item form's own card now, so a card typed with a description and no name is kept
  — the rule the item side states — and written as `description.overrides[]` while the name array
  keeps its own; the converter's `as_written` receipt is drawn as a read-only line naming the
  source's hit points, challenge rating and six abilities, which no field of the form writes and
  no row can be typed in — 174 checks.

The three existing suites that mention this window (`main_menu_test`, `module_tree_test`,
`window_chrome_test`) keep passing: they open the panel and read its title. `module_tree_test` also
checks the fourth pass's second door — a region's, a location's and a space's row opening the same
place window the Regions list opens, by the same key, with a row for what a space holds opening
that placement's window under the key the space's lists use, a place committed in a window
redrawing the tree's row, a module opened on the app's own
screen bringing the tree up, and the module the app remembers at the start putting the tree up when
the screen opens — its title bar below the menu row, not over it, even when the type is drawn at a
larger step — and, since Find, the one-level opening, the find row (a field no row draws, a tag
only a tooltip shows, a line only a conversation's entries hold, a person's tag finding the person
and not the space, four hits stepped and wrapped with the count, Escape leaving the selection,
`no match`) and a redraw keeping the open rows, the selected row and the search it was on, the find
row above the tree in the pane that takes the height left — 165
checks; `main_menu_test` checks the row it now is — File, Edit, View, Tools, Help in that order,
Edit's one item, Alt+E opening it, and Ctrl+F raising the tree and putting the cursor in its find
field — and the way out of a write the rules refuse: quitting and opening another module both ask
whether to leave without the work rather than staying put, and the answer to leave takes the windows
on the file with it unasked — 138 checks. The Regions row
opens the new list; the XML editor is opened by Tools > Module Creation, until the canvas is ported
and it is retired.

## 8. One correction, and the open questions

`ItemSchemas.md` §9 says "the module wizard reads XML and writes nothing at all". It writes XML:
`_on_ButtonSave_pressed` puts up a save dialog and `_on_FileDialog_file_selected` emits the
document with `_convert_module_dict_to_string`, with no validation and no test. That matters for
its §11 q22, because "what has to be built before both can write one JSON module" includes
retiring a writer that exists rather than inventing one that does not. The sentence should say
so.

| # | question | issue |
| --- | --- | --- |
| 1 | **Decided: a deliberate copy.** The game's `ModuleDocument.validate` is the copy the game plays, and `Main/middleware/module/RegionsDocument.gd::report` is the toolset's; the two projects share nothing, so they are kept in step by hand and a rule changed in one belongs in the other. | #120 |
| 2 | Does XML stay as an export from the document, with its losses stated, or does the toolset stop writing it? §5 of `ModuleSchemas.md` argues for the second. | #120 |
| 3 | The two legacy shapes: refuse, or import by wrapping their elements as spaces in a named location? `ModuleSchemas.md` §7 q2 asks the same. | #120 |
| 4 | Is this editor the regions section editor of the current module (like the items wizard), or does it keep working on a file of its own? The Module Tree's Regions row and View > Regions now open the new list, which is that section editor; the XML editor keeps its own file, opened by Tools > Module Creation. | #120 |
| 5 | **Decided: in the space's own window, one window per placement.** The fourth pass put the people and the things a space holds under the choices in the place window's form, with Add and Remove, a person's kit and a container's contents nested to whatever depth the document goes, and the definition pickers over the items and creatures sections; the fifth pass drew both lists in the same table the places are listed in; the sixth pass made each row a door to that placement's own window (`placement_editor.gd`), so a person's fields and kit and a thing's fields and contents are typed where the record is, the kit and the contents being the same list of doors one level down, and the module tree's holdings rows open the same windows. `RegionsDocument.set_placed` writes both lists. No item-side screen is involved: a placement names a definition, it does not edit one, and the items side's self-containment rule is what reports a name the module does not hold. Reordering placements is still not a gesture — Add appends, Remove takes out, and document order is otherwise kept. | #125 |
| 6 | **Decided: the canvas survives.** Containment is a tree and navigation is a digraph: in the module the repository ships, one space is named by eleven others, two name each other, one names itself, and some are named by nothing. A tree can draw that only by repeating a row under every parent that names it, and a cycle in it reads as two unrelated rows. So the canvas is copied into the new editor and rebound to the document, where a drag lands on `rename_place` or `set_options` rather than on the file-shaped dict — and it is what makes the new editor a superset of the old one before the old one is retired. | #120 |
| 7 | **Decided: what you own refuses, what you do not own you report.** A save names the section it claims, checks that section's rules, and writes through `ItemDocument.write_path`; what the other sections are missing comes back to the screen as problems rather than as a refusal (§6). It is why module 004's regions are editable at all. `changed_sections` still needs no declared owner: what a save claims is the section the screen edited, and the same section may be edited by two screens at different times. | #120 |
| 8 | **Decided: the regions side reads what a space holds, and edits it.** The list's space rows count the people and the things; the space's own window lists both and opens each record's own window to edit it (§6), resolving each placement against the module's definitions and marking one the module does not hold rather than erasing it. One gap stays: what leads to a space is read from the options naming it, so a `ChangeLocation` that lands in it is not counted, though the walk follows it. | #125 |
| 9 | **Decided: a region's and a location's description is written.** The place window types it in a wrapping box beside the name, and `rename_place` writes both: a name and a description are the two fields a region or a location owns. A description passed for a space is refused by name — a space's prose is its `text`, which `set_space` writes — and so is one that is not a string. The schema allows the field on both named kinds and the corpus uses it; the editing pass had left it read-only because there was no setter, and the setter is the signature's optional fourth argument rather than a twenty-first public method. | #120 |
| 10 | **Decided, then reversed: the map was the gesture.** View > Space Map draws the spaces and the choices between them, and it first took the two edge gestures — a choice row dragged up or down as the space's new order, a row dragged onto another card pointing that choice there, both through `set_options`. That was taken out: a card is a **read-only view** of its space, an uneditable thing to pick, grab and open, carrying one hovertext, so a gesture on it can only pick it, drag it about the map or open the space's window, and the choices' order, where a choice leads and every field are changed in the place window, where every change to a space is made (§6). `set_options` stays that window's writer. | #120 |
| 11 | **Decided: the space window's `Move…` is the gesture.** `move_space` moved a space between locations in the API with nothing reaching it, which left an author who had put a space in the wrong place with Remove and Add — and Add makes a new id, so every `goto` that named the space would have to be pointed again. The space's own window now says where it stands and offers every location in a menu, and the move is taken when the window is kept: the request is a field of the form and not of the record, because where a space stands is the document's and no key states it, so the editor performs the move and re-addresses the window on the space's new place (§6). What the move has to follow is inside the document, and it is not the choices: a `goto` names a space by id wherever it stands, so the choices are unchanged, while a `ChangeLocation` names its destination a place at a time and the game finds the space inside the location it was given — two of its three names wrong once the space stands elsewhere, and no warning to say so, since the region, the location and the space id all still resolve. `move_space` therefore re-points the landings that named the space where it stood; a landing that named it somewhere else was a journey the module could not make already and is left as the file wrote it. | #120, #125 |
| 12 | **Decided: `ItemDocument.save_path` is `validate` + `write_path`.** Found by driving the window: a save of the regions section was refused by eight pre-existing `items` errors in `Module_Demo_004_Tempestia.json`, so the module the conversion produced could not have its regions edited. `write_path` is the file half and `save_path` is that with the items side's own gate in front of it, so no caller changed and no rule moved. The regions window gates on its own rules, writes through `write_path`, and shows the rest of the document's problems; the bar says how many there are, and the button opens them. The creatures window follows the same rule one noun over: `ItemSession.save_creatures` gates on `ItemDocument.creature_errors` (the section's records and the people placed from them) and writes the `creatures` section through `write_path`, reporting the rest, so the same pre-existing items errors cannot make the people unwritable; the window on a single creature uses that same save when it is the one holding the file (the module tree opens it alone). §6 has the whole of it. | #120 |
| 13 | **Decided: a section window's JSON view shows that section, not the whole file.** A save claims sections, and this window's work is its own section (q7, q12), so the view answers the same question — what will this window's work write — and printing the whole document from three windows made one file look like three different ones. The items wizard prints `items`, the creatures window `creatures`, and the regions window `regions`, and each titles its view for its section ("Items - current JSON", and so on). The two presentations stay as they were: the regions window shows it in its own exclusive `AcceptDialog`, the items and creatures windows in a floating `WindowOpener` panel (the items wizard's checks assert the panel deliberately: it lands in the app's scene, a second press refreshes it, it goes with the wizard). A view of the whole file has no window of its own; the module window holds the file's fields and is the place one would go, if a pass adds it. | #120 |
| 14 | **Decided: a level's pane writes its own fields and its child list, and nothing that belongs to a child.** A node's pane edits its own attributes and may add or remove its children; a child's attributes are written on the child's pane one level down — in the same window, or in a window of that node's own that joins the same session (`ItemSchemas.md` §11 q25) — because a save claims a section rather than a node (q7) and a second window on the same section is a writer `ItemDocument.write_path` refuses. A child earns a pane when it can hold children of its own — a region, a location, a space, a provision, an occupant, and the things a container holds — while an item's `uses`, a space's `options` and a genre override never nest and stay rows of the form they appear in. The three editors read this way: the items window's list is the items section's child list and nothing else (add, remove, select, a row opening the item's own window, which is where the record is typed), the creatures window (`screens/creatures_editor`) is `creatures`'s list the same way (a row opening the window on that person, `screens/creature_editor`, where that record is typed), and this window's list of regions and the place windows are the same pair — a region's and a location's
window holds their own name and `description`, both written by `rename_place` (q9). So a space's
`provisions` and `occupants` are its child list in its own
window, with Add and Remove, in the same table the places are listed in; a row is the door to that
record's own window, where a person's fields and kit and a provision's own `quantity` and `contents`
are typed, the kit and the contents being the same list of doors one level down, and
`RegionsDocument.set_placed` writes what those windows keep (q5, q8),
where the fourth pass found a gap.
Read one window out, the same rule says what a window opened on a node may be: its root is that node, loaded from the tree, and closing it merges its result back into the tree the session holds — a window on a node and never a second writer of the section, which is what keeps this rule true whichever window the author is standing in (`ItemSchemas.md` §11 q25). The creature and item windows are the ones that can stand alone: the module tree opens either with no list raised, so it reads the file itself, holds the session and saves its own section through the same save its list window makes (the creatures section save, q12, or the items window's save), which is the same write when both are open. | #125 |
| 15 | **Decided: every referenceable name is checked as it is typed and swept when it is renamed.** A region's name, a location's name, a space's id, an item's tag and a creature's tag are references the document writes elsewhere, so each row says as it is typed what the document would refuse — missing or empty, or a name another record at that level holds, matched without case — and the document refuses the same when the window is kept. A region's or a location's duplicate name is refused on write while a file that already holds one still loads and is warned about, so an imported module can be repaired. The name a new record is made under is `Ids.fresh`'s `<kind>_<n>`, the sequential scheme rather than a random number, one past the highest the document uses anywhere — a number only a dangling reference still writes counts, so it is not handed out again. A rename sweeps what names the record: every `goto` and `ChangeLocation` parameter 3 for a space, the `ChangeLocation` parameters for a region or a location, every provision (nested `contents` and a person's kit among them) for an item, and every occupant for a creature; a rename onto a tag the section already holds is refused, and the record keeps its place in its section's list. | #125 |
| 16 | **Decided: a condition is drawn where it is asked, and the fields the forms had left out are drawn with it.** A condition was read, validated and preserved across an edit but never shown, so the camp's four arrivals and the hub's three "Talk to Sebastian" rows read alike on the screen and the natural way to change an action — take the row out and add it again — was the one way to lose the condition; a person's `description` and `fight` and a space's place had no widget at all. One control draws a condition on all four rows that can ask one, collapsed to the words and expanded to the fields, writing the spelling the converter writes (`flag` with `is`, `flags`, `occupant`, `visited`) so a converted module round-trips; the creature window draws the other two, and the space window's `Location` row the third (§6). What stays undrawn is deliberate or another pass's: a creature's `as_written` is the source's own numbers, kept to be compared rather than set; a conversation entry's `id` is drawn read-only, since a reply's `goto` and a choice's `entry` name it and no pass sweeps those when it changes — the conversation's own rename no longer touches the ids, so that sweep is the row's whole reason; and what the item wizard's coverage of `item_schema.json` is missing has not been audited. | #125 |
| 17 | **Decided: the flags list is a section window, and a declaration is not a door.** `ModuleSchemas.md` §7 q11 asked whether `flags` is edited in a window like the conversations editor's or by rows in the module window. The section is a list of declarations rather than of records the world places — nothing in the document holds a flag — so no other record's row has a subject to carry and a declaration has no record window behind it; the section row is the one door, onto `screens/flags_editor`, which lists the declarations, asks Add and Change whose in one dialog (the four subjects, the people and spaces the module has offered while a typed tag is still taken), and Remove, never refused, a removal leaving the flag the world's own again. Save gates on the section's rules, writes only `flags` through `ItemDocument.write_path`, prints the section in its JSON view, and reports the rest of the document's problems on the bar. The name is not renamed: it is what a `SetFlag` and every condition ask by, so a new name is Remove and Add, both of them visible. The module tree draws the section read-only and follows `flags_changed`, and View > Flags and the module window's Flags button open the same window (§6). | #120 |
| 18 | **Decided: a person's tag is checked as it is typed, because a tag names one person.** `ModuleSchemas.md` §7 q10 decided on 2026-12-31 that an occupant's tag names one person across the module, so `RegionsDocument` refuses two occupants sharing one, and the place form's person `Tag` row is a checked name like a region's or a space's: the mark reads `tag: 'X' is already used by another person` while it is typed, the names being every occupant tag the module places with the space it stands in, and the record's own tag is not another's, so an unchanged person keeps it. The mark is early news rather than the rule: what refuses is the regions window's save, by the document's own error, and a file that already holds a repeat still loads so it can be repaired (§6). | #125 |
