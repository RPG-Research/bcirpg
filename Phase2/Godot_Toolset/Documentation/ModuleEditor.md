# The module editor, and what it would take to read the module document

The editor that draws a module's places — the window titled "Module Editor" — reads module XML
and writes module XML. This note is what would have to change for it to read and write the one
file per module that `ModuleSchemas.md` defines, and why the change is not a new parser.

**Status:** a proposal that is being built in passes. In the tree: the regions API with its suite,
and the new editor's window, which reads the current module's places and writes them. Not in the
tree: the canvas, the switchover of the launcher and the Module Tree, and the retirement of the XML
editor. §6 says what each pass is. It answers the question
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
standard panel (`user_interface/persistent_window.gd`) and opened from the main menu's Module
Creation button, from View > Regions, and by double-clicking the Regions section in the Module
Tree window.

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
| `<Action>` | `action` |
| repeated `<A_Params>` | `action_params: [ … ]` |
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
  a location's name unique within its region, a goto staying in its own location, one flagged
  start, an action the engine dispatches, a die parameter that names a die type. Every one of
  those is a **warning** rather than an error, because the module the repository ships as its
  example breaks two of them and the engine plays it (§3). Warnings are what an author is told;
  only the list above refuses a save.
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
the launcher and checked by `Main/test_scripts/regions_editor_test.gd` (64 checks) in the gate.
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
start mark, the summary and the walk cannot disagree. The API is 18 public methods, two under
`.gdlintrc`'s limit of 20.

The third pass is the editing, and `regions_editor_test` is 150 checks, 134 of them the editing — the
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
`regions_document_test` (232 checks) asserts it.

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
one frame; three of its 150 checks are that a commit made through the tree's own signal is not
inside it, that it has landed by the next frame, and that the row reads the new name by then.

The passes after it are the canvas, the switchover, and last the retirement of the XML editor; each
ends green on its own.

**A save of one section is not refused by another section's problems.** That came out of driving the
window: `RegionsDocument.save_path` checked the regions rules and then handed the document to
`ItemDocument.save_path`, which validated the **whole** document before writing, so on
`Module_Demo_004_Tempestia.json` — whose `items` section is missing eight `container.slots` the items
schema wants, and which the regions editor does not own and cannot fix — the regions window could not
save at all. `ItemDocument` now has `write_path`, the file half without that other gate, and
`save_path` is `write_path` with this section's own validation in front of it, which is what its
callers — the items wizard and the launcher — want. The regions side gates on its own rules, writes
through `write_path`, and carries the rest of the document's problems back to the window, which shows
them beside the save: `Saved Module_Demo_004_Tempestia.json - 1 region, 22 locations, 162 spaces - 8
problems elsewhere in the document`, with the list behind the button that appears when the bar is not
carrying them. The rule that falls out of the two halves is the one §8 q7 asks for: **what you own
refuses, what you do not own you report.** The JSON view changed in the same pass: in this window it
is the window's own exclusive dialog rather than a floating panel, so what the author is reading is
the whole document and nothing behind it is half-committed while they read it (the items wizard still
opens the same view as a window of its own — §8 q13).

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
line, laid over its frame by `DialogLayout.fit_edge`. That line cannot be the edge panel's own rect:
3.5's `AcceptDialog` places every control child itself, from the `Dialogs` margin, and what it hands a
child is the room the *body* holds, which stops above the button row and starts below the band, where
the line has to reach. So the panel keeps the rect the dialog gives it and the line is drawn outside
that rect with the stylebox's expand margins — one pixel out for the frame, the band's own height
above it — and since the dialog re-places the panel at every size, the line follows a window being
dragged out with nothing to refit. The border a dialog is dragged out *by* is the theme's
`scaleborder_size`, four pixels of an otherwise invisible frame in the engine's own theme; the app's
theme sets eight, following the type, so the corner can be found.

**The canvas is carried over rather than dropped** (§7 q6, decided). Containment is a strict tree
— a region holds locations, a location holds spaces, one parent each — so a tree of rows can
express the structure. Navigation is not a tree: an option names a space by id from anywhere in
the document, and in the module the repository ships, `Boat_001` is named by eleven different
spaces, two boat spaces name each other, one water space names itself, and some spaces are named
by nothing at all. That is a digraph, and a tree can draw one only by repeating a space under
every parent that names it: eleven rows for one space, one row per edge, and a cycle that reads
as two unrelated rows. So the new editor is a regions tree, a form and a canvas over one document
— the tree and the form edit structure and fields, the canvas draws and edits the edges. The four
canvas widgets (`space_object`, `sortable_list`, `zoom_and_drag`,
`space_object_scroll_container`) are **copied** into the new editor and rebound to the document,
so the XML editor keeps working untouched until the switchover. What is not carried over is the
part of the canvas that is the XML spelling itself: the trailing-index arithmetic that paired a
label with its goto, the renumbering that implemented a reorder, and the three id-repair walks
over `module_dict`, `space_dict` and `connection_dict` — a rename is now one call on the document
and the canvas redraws. What is added is that the spaces no walk from the start reaches are drawn
in a column of their own rather than quietly omitted, and that every gesture the canvas offers by
dragging also exists as a button in the form, so the editor is still drivable by keyboard.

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
  every mutation, what a save's gate is (a document whose regions are sound is written whatever its
  `items` say, with the items side's objections coming back as problems, and a document whose
  regions are broken is still refused by name), and a merge where another writer changed `items`
  while this one changed `regions`;
- a `regions_editor_test` for the window, in the tree with its first pass and grown with its third:
  the place tree's counts and its two marks, the form a region, a location and a space each fill, the
  summary of what the rules say and what is marked where they are broken, the JSON view — the
  document and nothing else, in the window's own dialog, wearing the line the app's windows wear
  around its whole frame and keeping that line and the text with it when it is dragged bigger —
  Reload, the launcher button, how the tree and the form share the height of the window, and the two
  states with no module and with a file that could not be read. Then the editing, driven the way the
  window is driven and not by calling the document: a name typed and the selection moved away from
  it renaming the place it was about, a space's id renamed with the choices that named it following,
  its prose, its parameters and its start flag written at the moment the selection moves, a space
  flagged as the start taking the flag off the one that had it, a choice added, pointed at from the
  menu and taken out, each of the three kinds added under a name that is not taken, a place removed
  where nothing names it and refused **by name** where something does, an action the toolset's list
  does not carry kept as the file writes it with the whole form still writing nothing back, Save
  writing the file and reading it back with the marker down, a document the rules refuse left
  unwritten with the rule in the bar and in the list, a module whose `items` are missing what the
  items schema wants still saved with the bar saying how many problems it left standing in the rest
  of the document and the list holding the items side's own words, and closing with edits held -
  asked first, then written by the question's own button;
- a `regions_canvas_test` for the copied canvas: a card per space on the document, a line per
  edge, a cycle drawn once and terminating, an unreachable space drawn rather than omitted, and a
  reorder landing on `set_options` instead of on a renamed tag;
- a conversion check beside them: `Module_Demo_003_Loc.xml` and `Module_Demo_003_Loc.json`
  already agree as data (`ModuleSchemas.md` §5), so reading the document and writing it again is
  asserted to be a no-op, and the two legacy shapes of §3 are asserted to be refused (or
  imported) the way §7 q2 decides. Run by hand on a copy of the repository's own
  `Module_Demo_003_Loc.json`, the no-op holds through the window: Save with nothing changed
  rewrites the file with the same md5, in `JSON.print(doc, "  ")`'s formatting, and a field
  edited and saved is in the file with the rest of it unchanged. Nothing in the repository's
  modules was written by the toolset in the checking.

The three existing suites that mention this window (`main_menu_test`, `module_tree_test`,
`window_chrome_test`) keep passing: they open the panel and read its title.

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
| 4 | Is this editor the regions section editor of the current module (like the items wizard), or does it keep working on a file of its own? `module_tree.gd` already describes it as the former — "the module editor that is really a regions editor" — and opens it for the Regions section. | #120 |
| 5 | Where does a space's `provisions` get edited — this canvas, a card on the space, or an item-side screen? `ModuleSchemas.md` §7 q8 asks it, and the holder rule assumes this editor. | #125 |
| 6 | **Decided: the canvas survives.** Containment is a tree and navigation is a digraph: in the module the repository ships, one space is named by eleven others, two name each other, one names itself, and some are named by nothing. A tree can draw that only by repeating a row under every parent that names it, and a cycle in it reads as two unrelated rows. So the canvas is copied into the new editor and rebound to the document, where a drag lands on `rename_place` or `set_options` rather than on the file-shaped dict — and it is what makes the new editor a superset of the old one before the old one is retired. | #120 |
| 7 | **Decided: what you own refuses, what you do not own you report.** A save names the section it claims, checks that section's rules, and writes through `ItemDocument.write_path`; what the other sections are missing comes back to the screen as problems rather than as a refusal (§6). It is why module 004's regions are editable at all. `changed_sections` still needs no declared owner: what a save claims is the section the screen edited, and the same section may be edited by two screens at different times. | #120 |
| 8 | Does the regions window read what a space holds — the people standing in it and the things placed in it? Its first pass shows a space's own fields and the choices that lead to it, and leaves placements to the sections that own them (the module tree reads them). A gap in the same place: what leads to a space is read from the options naming it, so a `ChangeLocation` that lands in it is not counted, though the walk follows it. | #125 |
| 9 | **Settled by the editing pass: a description is read, not written.** A region's and a location's `description` is shown as a value, because the API has no setter for one — `rename_place` writes a name, `set_space` writes a space's four fields — and a box that appears to write and does not is worse than a value. The schema allows the field on both and the corpus uses it, so a setter is a small addition when the form needs one. | #120 |
| 10 | Option reordering has no gesture in the window: the rows are edited in place, in document order, and the list move the schema wants is a sortable list that arrives with the canvas copy. The API needs nothing new for it — `set_options` takes the whole list. | #120 |
| 11 | `move_space` moves a space between locations in the API and no gesture reaches it; a space is added where the author wants it and removed where it is, so nothing yet needs the move. | #120 |
| 12 | **Decided: `ItemDocument.save_path` is `validate` + `write_path`.** Found by driving the window: a save of the regions section was refused by eight pre-existing `items` errors in `Module_Demo_004_Tempestia.json`, so the module the conversion produced could not have its regions edited. `write_path` is the file half and `save_path` is that with the items side's own gate in front of it, so no caller changed and no rule moved. The regions window gates on its own rules, writes through `write_path`, and shows the rest of the document's problems; the bar says how many there are, and the button opens them. §6 has the whole of it. | #120 |
| 13 | The same read-only JSON view is opened two ways: the regions window shows it in its own exclusive `AcceptDialog`, the items wizard in a floating `WindowOpener` panel. One of them should win — a peek at the whole document reads as a modal rather than as a panel that covers half of what it is a view of — but the items wizard's checks assert the window deliberately (it lands in the app's scene, a second press refreshes it, it goes with the wizard), so unifying them is a pass of its own. | #120 |
