# Character document schema

Design note for the file a character is kept in. One JSON document per character, written by
`gamePlay/CharacterDocument.gd`, in `user://characters/<id>.json`. The same document is what a
save embeds as its `character` block (`SaveSchema.md`), so a character has one shape wherever it
appears: on its own, or inside a save.

**Status:** implemented, with the character editor (`Screens/CharacterEditor`) as its author —
the one screen that writes this file, and it writes a character of its own rather than the one a
game is playing. What a character carries is played with: since #126 the items in `inventory` are
offered beside what a module places, named and described and used as the things they are, and
worth what they are worth in a fight while worn — and a thing the character wrote for themselves,
which no module ever held, is read as the thing it is wherever it is carried, because a carried
thing is read by the copy it took with it (the Inventory bullet below). The editor authors that
list too, in an **Items** section of its own: one panel per thing, whose fields are the item
schema's, so a starting kit — armour, a weapon, a potion — is made on the screen and needs no
module to come from (`UserInterface/ItemPanel`). Nothing in play writes the document back either —
what a play does to what a character carries is the save's until the write-back below lands.

**Related:** #111 (the two character screens this merges), #120/#125/#126 (item definitions,
placement and inventory), #127 (`SaveSchema.md`), #121 (the system id, renamed to `OPEND6`
in the game).

## What a character is

A character is not a game. The document says who the character is — identity, the system the
sheet is written in, the sheet, and what the character carries — and never where the character
is or what the world holds: that is the save's. So a document can be written, exported, carried
to another table and dropped into a game without carrying a module or a place with it.

## The file is the character; a play borrows it

A character outlives the game it is played in. It exists before a module is chosen, and the same
document can be carried into the next game, and into another module. The module comes with the
game and the character comes with the player: a game reads the character document when it starts
and applies it to the character it plays — the live `/root/PlayerCharacter`
(`Game._apply_character_document`) — and a new game starts from this document rather than from
whatever was played last.

A play may change the character — a sheet a conflict or a use writes back to, an item gained or
dropped, a charge spent — and those changes are the character's rather than the play-through's.
The boundary is the same one `SaveSchema.md` draws: where the character is, what the world looks
like and what has been said belong to the save, which keeps the places, the flags and the moves;
the character document keeps who the character is and what they carry. So a play that ends writes
the character back to its own file — the same write the editor makes
(`CharacterDocument.save_to`), one writer with two callers — and never while the play is running:
a save taken mid-play is a checkpoint, not a hand-back.

The save's `character` block is the character **as that checkpoint had them**, which is what makes
playing an older save a rewind. Handing the character back is therefore guarded rather than
unconditional: the play would note which version of the file it read and write the character only
while the file still holds that one, so finishing an old checkpoint cannot silently replace a
character that later sessions have moved on. That stamp is not in the document yet; it arrives with
the write-back. A character who died in a play is the other case to decide deliberately rather than
by default.

None of the write-back is written yet: #125 and #126 have landed, so a play does change what a
character carries — a thing is taken, dropped, worn, and its charge spent — but every one of those
changes is kept in the save's `character` block and none is handed back to the character's own
file. The editor is still the file's only author. What stands here now is the rule, so the
mechanics that do change a character land in this shape rather than inventing one.

## The document

```json
{
  "character_version": 2,
  "id": "gandalf",
  "name": "Gandalf",
  "profession": "Wizard",
  "quote": "A wizard is never late, nor is he early.",
  "system": "OPEND6",
  "is_output_B": true,
  "output_A_label": "D",
  "output_B_label": "+",
  "output_extras": ["Name", "Profession", "Quote"],
  "output_labels": ["Agility", "..."],
  "output_scores_A": [3, 1],
  "output_scores_B": [1, 2],
  "source_backend_abilities": ["AG", "APP", "..."],
  "player_abilities": [
    { "name": "AG", "score": "60", "modifier": 0, "Game_Name": "AG",
      "Game_Value": "60", "Game_toDisplay": true }
  ],
  "player_capabilities": [
    { "name": "Finger of Doom", "score": "0", "attack": true, "use_range": 2,
      "duration": 3, "impact_amount": 5, "impact_target": "4",
      "uses_max": 6, "uses_current": 4, "recharge": true }
  ],
  "inventory": [
    { "id": "ring_1", "definition_id": "one_ring", "source_module": "Module_Demo_003_Loc",
      "quantity": 1, "charges_current": 2, "equipped": true,
      "snapshot": {
        "name": { "default": "a gold ring" },
        "aspects": { "equip": { "slot": "finger",
          "defense": { "raw": "+3", "backend": 3 } } }
      } },
    { "id": "sword_1", "definition_id": "a_sword_from_home", "quantity": 1, "equipped": true,
      "snapshot": {
        "name": { "default": "a sword from home" },
        "description": { "default": "It was your father's." },
        "aspects": { "weapon": { "damage_modifier": 2 },
          "equip": { "slot": "hand", "defense": { "raw": "+1", "backend": 1 } } }
      } }
  ]
}
```

- **Identity.** `id` is the machine key and the name of the file; `name` is free text for people
  and is never a path. The editor derives `id` from the display name once
  (`CharacterDocument.default_id`) and keeps it afterwards, so editing a character replaces its
  own file rather than making a second one. The id is `[a-z0-9_]`, runs of other characters
  collapse to one `_`, leading and trailing ones are dropped, and a name with nothing usable in
  it becomes `character`.
- **System.** `system` is the notation the sheet is written in, stated once per character the way
  a module states the system its items are written in (`ItemSchemas.md` §6). It is provenance,
  and it drives how the sheet is entered, converted and displayed. Nothing at play reads it as a
  mode, and nothing converts at play: a character brought in from another system keeps its own
  numbers and its own notation.
- **Abilities.** `player_abilities` are `Char_Ability` records (`globalScripts/Char_Ability.gd`):
  what the character **is**, a value they were rolled for or dealt rather than something they
  learned. `score` holds the backend number, `Game_Raw`/`Game_Name`/`Game_Value`/`Game_Extras`
  hold the notation the number came from, `Game_toDisplay` says whether the record is part of the
  sheet the player sees, and `Game_Rolled` holds the number a dealt pool came to for a value that
  was rolled. An ability is not optional: every character and every opponent carries the whole set
  its system states, a document names that set in `source_backend_abilities`, and the abilities it
  names are the ones it must carry (the completeness rule under Validation).
- **Capabilities.** `player_capabilities` are `Char_Capability` records (`globalScripts/
  Char_Capability.gd`), which are `Char_Ability` records with the panel's own fields beside them:
  what the character **can do** — a power, a spell, a skill, a thing they have learned or been
  given. A capability is the optional half of a sheet, so a document need carry none and the key
  may be absent or empty. Beside an ability's fields, a capability holds `attack`, `defend`,
  `modifier`, `use_range`, `duration`, `impact_target`, `impact_amount`, `uses_max`,
  `uses_current`, `recharge` and `reload` — the panel form the editor drew for it, which is how the
  editor knows to draw it again.
- **Two lists, one reading.** A document keeps them apart because they are different things: a
  character cannot be without an ability and may have no capability at all. Readers that look a
  name up without caring which half it is in ask `playerCharacterTemplate.sheet_values()`, which is
  `player_abilities + player_capabilities` — the merged view `Health`, `Defense`, `Vision` and
  everything that names a value by its id is read through. Values keep the type they were stored
  with: an imported score is a string and the callers `int()` it.
- **Derived values.** `Health`, `Defense` and `Vision` are ordinary abilities in the document
  like any other, but they are derived, not authored, and every character has them: `Health`
  beyond all, because a conflict requires it and refuses a character without it
  (`gamePlay/conflict/PcConflictStats.gd`), and a character written in another system used to
  reach a fight without one. `playerCharacterTemplate.ensure_derived()` adds whichever of the
  three the sheet does not carry and derives `Health` from `CO` and `Defense` from the defending
  abilities; every read of a document passes through it, because `CharacterDocument.apply()` is the
  one way a document becomes a character. An ability the sheet already carries is left
  as it is rather than recomputed: that number is the character's, and a `Health` below `CO` is a
  wound, which reading the character back must not heal.
  Nothing keeps the maximum beside that number — `Health` is one ability whose `score` is the
  current value — so the ceiling a heal may raise the character to is re-derived from `CO` whenever
  it is asked for (`playerCharacterTemplate.health_max()`): a level that raises `CO` raises the
  ceiling while a wound stays where it is, and the ceiling is never below the `Health` the character
  carries, so a clamp against it cannot take Health away. Nothing asks for it yet — no use's effect
  resolves at play — and the clamp belongs where that resolver lands (open question 9).
  What a derived value comes to is therefore always asked for and never kept: an ability's `score`
  is the character's own value — the one they were made with — and its `modifier` is what is active
  on it, an item that raises an attribute adding to the modifier while it is worn or active and
  taking it away when it goes, so the two are summed at the moment a number is needed. Nothing at
  play writes a `modifier` yet.
  The wound that ceiling is measured against is not the character's: current health — hit points —
  is the game's, kept in the save as the character's place in the world is (`SaveSchema.md`'s
  `character_state`), so a character document holds the whole value while a play-through holds what
  this run has done to it. `PcConflictStats` is handed that state beside the character and spends
  the hit points there, so a fight writes the save and leaves the sheet whole — a character beaten in
  one play-through arrives at the next one whole, which is what the character file is for (open
  question 10). A character with no hit points left is refused from that state and not from the
  sheet, and `Game._start_character_state()` seeds the state from the `Health` the sheet carries
  when a character is settled onto the singleton — which is what a play-through started from a save
  written before the game kept hit points of its own resumes at.
  The box beside the play states them, over the ceiling the sheet gives: its sheet text is headed
  with a `Health: <left>/<most>` line, written from the state rather than from the sheet
  (`Game._draw_character_sheet`), so a fight's damage is read where the character is.
  On a sheet that is not the engine's own — a system's notation converted into the engine's
  values — the three are the engine's rather than the system's, so they are marked the way the
  conversion marks what it writes (`Game_Name` `"NA"`): the sheet goes on showing its own
  attributes, and reading it back does not take them for the system's. On a percentile sheet,
  which *is* the engine's own, they are rows like any other — the editor derives them as it reads
  its sheet in and shows them as rows — so what is stored there is a rendering of the derivation.
- **Inventory.** `inventory` holds item instances per `ItemSchemas.md` §5 —
  `{ id, definition_id, source_module, quantity, charges_current, equipped, snapshot }` — the
  ones the character carries. They state no `placement`: the character is the container, and
  repeating it in every record would be redundant. World placements (holder `space` or
  `instance`) are the save's, and `GameSave.validate()` refuses a character-held instance in a
  save's `instances` list, pointing at the character document instead.
  A thing the character wrote for themselves is an ordinary instance whose `snapshot` **is** the
  item: the same definition shape a module's items section holds and modgod's item editor authors
  (`ItemSchemas.md` §4), so one schema has two homes and nothing has to be kept in step — a copy
  is not a reference. `definition_id` is the thing's own machine key, the name made safe the way a
  character's `id` is (`CharacterDocument.default_id`), and `source_module` is absent — which is
  what a carried entry alone is allowed: a world placement states a module whatever it came from,
  being a placement made from a module's provision or one dropped in a module's room
  (`ItemInstance.validate`, `Game._placed_record`).
  The definition a carried thing is read by is the copy it kept, laid over the module's. A record
  whose `definition_id` names something the loaded module defines and whose `snapshot` is silent
  reads the module's, and a thing taken off a module carries that module's whole definition as its
  snapshot and is read by it for good. Every reader of a thing takes its definition from there
  (`Game._definition_of`, handed per holder by `Game._definitions_for`), so the same thing is
  named, described, used, and worth what it is worth in a fight, identically in a module that has
  never heard of it — and editing a module's definition afterwards does not retroactively change a
  thing already carried off, which is why the copy is taken when a thing leaves its module rather
  than reconciled afterwards.
  A snapshot is checked as the item definition it is, by the module's own validator
  (`ModuleDocument.validate_item_definition`), so a thing the character authored is held to
  exactly what §4 registers and the game reads; a snapshot in the older words-alone form —
  `{name: "a lantern"}` — is read rather than refused (`ModuleDocument.kept_as_definition`), since
  it is what a save already on disk carries.
  An entry is written as the editor's panel reads it, and a panel is filled from a record rather
  than being a form of its own: what a thing states beyond the fields that panel draws — a
  `scripts` aspect, a pool's `recharge`, an `economy`, a genre the library does not list — is kept
  as the record had it, and a field the panel found nothing in comes out of the record rather than
  being written empty. A record the panel had nothing of its own to write — a thing whose
  definition is still the module's — is written with no `snapshot` key at all.
- **The template's own fields.** `output_labels`, `output_scores_A`/`B`,
  `output_extras`, `output_A_label`, `is_output_B` and `source_backend_abilities` are the
  template's presentation state, carried so a converted sheet can be rendered again without
  re-deriving it. They are the one part of the document that is scaffolding rather than the
  character: `SaveSchema.md`'s first version carries the same fields for the same reason.
  `source_backend_abilities` is the list the conversion wrote and the one the completeness rule
  below is checked against — the set of names the character was made with, not a value of theirs.
  It says what the sheet has rather than what the engine has: a character of the engine's own
  system carries the whole fourteen, and one converted from another system names only what its
  sheet could be read as (`GSP_Lookups._build_percentile_char` sets the two together, so a sheet
  stating four of its system's attributes names four of the fourteen rather than fourteen it does
  not carry). A document that names a set is held to it, which is what makes the naming
  load-bearing rather than a note.
- **Names.** `source_backend_abilities` is this document's own word and not the source's: the
  converter and the module schema call the same fourteen values "capabilities", and a module's
  `fight` block still names them in its `caps` key (`ModuleSchemas.md` §3, the creatures
  subschema; `Tools/nwn_to_module.py`). Renaming a module field is a change on the toolset's side
  of the boundary rather than this one's, so it was not made here: the module goes on saying `caps`
  while a character document says abilities, which is what those values are.

## Validation

`CharacterDocument.validate()` is strict about what the game reads and tolerant of keys it does
not know, so a later schema can add fields without breaking this build. `character_version`
newer than the build reads is refused. Problems carry JSON paths — `character.inventory[0].name`
when the document is embedded in a save and the caller passes that prefix — and every problem is
shown, not just the first.

The one thing it requires of the sheet is the sentence the split rests on: **every character and
every opponent has all the abilities, and capabilities are optional.** So `player_abilities` must
be an array and must carry a row for each name in the document's own `source_backend_abilities`,
while `player_capabilities` may be absent or empty — a key that is not there is a sheet that
carries no capability, not a malformed document. `Health`, `Defense` and `Vision` are **not**
required: a document that does not state them is valid, and `apply()` → `ensure_derived()` supplies
them on the way in (the Derived values bullet above), which is what lets a document written before
they existed still be read. A record is checked by name and, where it states one, by a numeric
`uses_max`/`uses_current`; a key a record does not have is not asked of it, so an ability given a
`uses_max` is held to the number it must be while a capability without one is not asked for one.

`save_to()` writes nothing when the document does not validate, so a broken sheet cannot replace
a good file. `load_path()` returns the parsed document alongside its errors, so a screen can
show what it read and what was wrong with it.

### Versions, and reading an older document

`character_version` is **2**. Version 1 kept one list, `player_capabilities`, holding both halves —
every value was a `Char_Capability` — and named the converted set `source_backend_capabilities`.
Version 2 splits the list in two and renames that key, because STRENGTH is not a capability
(`Char_Ability.gd`'s header has the argument), and `source_backend_capabilities` is not what the
fourteen values are either.

`CharacterDocument.normalize()` makes the older shape read as this one, and both `apply()` and
`validate()` call it, so every way in passes through it — the two cannot drift apart. It lifts
`source_backend_capabilities` to `source_backend_abilities` and drops the old key, then, for a
document older than this build, splits `player_capabilities` in two and stamps the version. A
document already at 2 is left alone beyond the rename.

What decides which half a version-1 record belonged to is the panel, not the numbers. A key's
*presence* cannot decide it, and neither can the field list: `to_dict()` writes all eight panel
keys on every record, capability or not, so only what the keys hold says which it was. So a record
is a capability where it recharges, reloads, is used at a range, lasts for a time, comes to an
amount, has uses, or is aimed at something — any one of `recharge`/`reload` true, `use_range`
other than 0, `duration` other than -1, `impact_amount` other than 0, `uses_max`/`uses_current`
other than 0, or a non-empty `impact_target`. The values it shares with an ability — `score`,
`modifier`, `attack`, `defend` — do not decide it, because an ability has them too.

Every document written before this change was version 1, so every save on disk and every character
file on disk is read through this path rather than sitting beside it. Checked against the
documents that exist rather than argued: `tester.json`'s two `Finger of Doom` records both carry
the whole panel and both become capabilities, while its BFRPG rows, its fourteen backend values
and its `Health`/`Defense`/`Vision` carry the panel's defaults and become abilities — and every
save in `user://saves` names all fourteen in `source_backend_capabilities` and carries all
fourteen, so the completeness rule finds nothing to refuse there.

## The document is the only way in

A character comes into this game as the document above and no other way. A sheet another table
wrote is a document too — its abilities are the rows to read in, and an ability this system does
not name is no value of the system's and comes in as it was written — so Open reads a file the
same way whoever wrote it, and `GSP.char_sheet_converter(..., char_in: true)` maps it to backend
values from there.

CSV was read here until **2026-12-29** and is an **export only** now. It was never an input
format that could be trusted: a csv sheet has no column for the system its values are written
in and no place for identity, charges or inventory, so the same bytes mean different things
depending on what the picker happens to be set to — a percentile `60` read as OpenD6 becomes
sixty dice, and an OpenD6 `2D+1` read as percentile is a score of 21. The samples in
`_toArchive/characterFiles_2025_1123ABU/` are the specimens that showed this: one header row
and one value row per system, and one of them (`Sir Test von Testerly_incorrectFormatTest.csv`)
kept in the tree precisely because its shape is wrong. Nothing reads them now, and they were
moved out of `_userFiles/` on **2026-12-30** so that the app's own file area holds only what
the app still uses; they are kept as the record of what the format could not say.

What remains is the way out. **Export CSV** writes the sheet in the notation it is in, for
handing to another table, named after the character's id rather than the typed display name —
which is what the old writer's own comment asked for. Nothing in the game reads one back.

## The picker, and the editor

A character is chosen on `Screens/CharacterPicker.tscn/.gd`: it lists the documents in
`user://characters` (`CharacterDocument.list_characters`) by name and system, with a file that
will not read written dim and carrying its error — dim rather than disabled, as on the saves list,
because a disabled row cannot be selected at all and that is the one row a player has to be able to
point at (it is the file worth deleting, and nothing else can be done with it). It is reached two
ways — the main menu's **Characters** entry, and the character step of a new game — and says which
it is on: either the title is **Characters** and the screen keeps, changes and deletes, or it is
**Choose a Character**
and **Choose** is offered too, handing the document's path to the new game screen
(`GameCurrent.pending_character_path`). The door is the path the screen that opened it leaves in
`GameCurrent.characters_return_path`, empty from the menu: it is both what **Back** returns to and
the difference between the two ways in, so the two cannot drift apart. **Edit…** and **New…** both
open the editor and both return here, so what was just saved is in the list: Edit… opens it on the
character selected and New… on a blank sheet, and what it opens on — a document or a blank sheet —
is the one thing the editor is told (`GameCurrent.edit_character_path`, empty for the blank sheet,
which is why the editor needs no notion of which button was pressed). **Delete** removes the file
(`CharacterDocument.delete`), naming the character in the question first, and asking a file that
will not read too: it is listed, and with nothing else to do with it that is the reason to.
Choose and Edit are enabled by the same rule — a row that will not read can do neither, while
Delete acts on the file, which is real whatever its contents are — so the list keeps, makes,
changes and deletes a character, and one is made with no module in hand.

`Screens/CharacterEditor.tscn/.gd` is the game's one character screen (the pair it replaces —
`Character_Add` and `ImportCharacter` — was #111). It edits a character of its **own** — a blank
one, or a document read in, which is either the picker's **Edit…** or **Open** by hand — and never
the live character (`/root/PlayerCharacter`), which is the character a game is playing: a screen
that is not the game does not edit it, and a play that is set aside is still a play. What it writes
is the document, so a character can be built, converted and carried with no module in hand at all.
It does not start a game: the new game
screen chooses the module, the genre and the character, and carries the **Start Game** button, so a
character prepared here is played from there. The picker is its only door — the main menu carries
no Characters entry — so **Back** returns to whatever opened it (`GameCurrent.return_path`), which
is the picker. Its actions are one stack down the left side, the game's screen convention — **Roll
Character** first, then **Open**, **Save**, **Export CSV** and **Back** — with the system picker
and the sheet beside it:

- the **system picker** comes from `GSP.get_game_options()`, starting on the character's own
  system, or the player's setting for a character that does not have one yet. Switching systems
  rebuilds the sheet, because the rows and what they mean differ; values are not carried across.
  A row says the id and the English name together — `BCIRPG_PERCENTILE  —  BCI Native System` —
  because the id is the notation the sheet is written in and the name is what a player calls it;
  the names are a `SYSTEM_NAMES` map in `_userFiles/GSP_test.json`, beside the `GAMES` list the
  picker is built from, and the same two functions (`get_game_name`, `get_game_label`) spell them
  wherever a screen names a system. What the picker answers with is the id, which rides along as
  the item's metadata rather than being read back out of the text, so a document still stores
  `"system": "BCIRPG_PERCENTILE"` (`get_game_shown` is the name alone, which is what a list row
  has room for). A system the library gives no name is shown as its id, the notation a character
  was written in — the same rule as `_select_system`'s. The genre library is the twin of this:
  `GENRE_NAMES` in `_userFiles/GAL_test.json`, offered the same way on the new game screen and in
  the settings screen's default.
- the **sheet** is the chosen system's rows for a blank character (the backend list for
  percentile, the system's own abilities otherwise) and the character's own ability rows for a
  character that already carries them, with a capability panel for each capability that keeps
  panel fields. Converted backend values (`Game_Name` of `NA`) are not rows: the conversion writes
  them again when the sheet is read.
- a **row** of the sheet is the id it is read back by, what the ability means and the format its
  value takes, and the value itself — `ST (Strength)  —  0-99  0`. The id rides along as the label's
  `row_key` metadata rather than being read back out of the words shown, and the value's box is
  named `Row_Value`, so a sheet is read by what each row *is* and the words beside it are free to
  change. Where the words come from is the library, a per-system `SYSTEM_SHEETS` block in
  `_userFiles/GSP_test.json` beside `GAMES` and `SYSTEM_NAMES` (`get_ability_name`,
  `get_ability_format`, `get_ability_label`, `get_ability_roll`, `get_attribute_pool`): the id a
  document keeps, the word a player reads (`GSAL_Root.gd`'s fourteen for the BCI system, the
  standard six for the others), and the format a value is written in (`0-99`, `1-20`, `#D+#`), with
  a system that fixes a pool of dice saying so in a `generation` block among them. A row the
  library does not name has no word and no format — a foreign column another table's sheet carries
  (`COMEDY`, `LUCK`) and a value the sheet derives rather than enters (a percentile `Health`, read
  off `CO`) are not written in this system's notation. The third thing a row says, in that last
  place, is **the value it already carries** when it carries one: the format (`#D+#`) is what a
  value that has still to be entered is written in, so a row whose value is a dice expression states
  the dice instead, and the row reads as the character — `AGILITY (Agility)  —  2D+0` beside the
  `10` those two dice came to (`get_ability_label`'s third parameter, `_row_notation`). A sheet
  written by hand, and every row whose value is a plain number (BFRPG's `1-20`, the percentile
  sheet's `0-99`), keeps the format, which is still what the player types in.
- the **box beside the play** states the same values without the row's other half — one short line
  each, `Manual Dexterity: 50`, the word the library gives a value where it names one and the
  sheet's own spelling where it does not (`playerCharacterTemplate.display_label`), under the
  character's name and the hit points the play-through has left (`Health: 34/40`, open question
  10). A line is not a row: nothing on the play screen is read back into a document, so neither
  the id a document stores nor the format its value is written in has anything to do there, and a
  value no system names is stated rather than measured against a format.
- **Roll Character** is the one button that generates values, and it makes a whole character: the
  system's dice are rolled or dealt across the sheet, a profession is drawn from the system's own
  list, and a name is assembled from its own parts. This is the screen a player with BCI equipment
  uses, where typing is the worst part of the sheet, so a character is made in one press rather
  than a field at a time; the keyboard comes back to the button afterwards, so a roll that did not
  please is one more press. **A new character form opens with that roll already made** — this
  screen is where a character is made, so the sheet it opens is a character rather than blanks to
  be filled — and only a form with no document behind it is rolled: a character the picker's
  **Edit…** hands over is opened as it is. Changing the system picker is not a new form: it rebuilds
  the sheet for that system's rows, and says which, rather than rolling a character the player has
  not asked for in that system. What it makes is what `SYSTEM_SHEETS` says the system has:
  - the **rule** belongs to the system, not to the ability — a BFRPG sheet rolls three d6 for any
    of its six, a percentile sheet its two d10s for any of its fourteen — and it is written the
    way the roller takes dice, one die per entry (`D6,D6,D6`, `D10,D10`). It runs through a
    `DieManager` of the screen's own (not the game's `DiceRoller`, which belongs to a play that has
    begun): a percentile rule is read the way the game reads one, two d10s as tens and ones,
    **0–99**, and any other rule is the sum of the dice it names. A row the library does not name
    has no rule, and a system that states no rule per row rolls nothing row by row.
  - the **pool** is the other way a system generates its values, and it is the whole character's
    rather than any row's: OpenD6 hands out **eighteen dice** for six attributes with no attribute
    below **1D** or above **5D**, so the dice are dealt across the sheet once (`generation.
    attribute_pool`, read by `get_attribute_pool`) instead of being rolled per row. The dealing is
    one function for any system that fixes a pool (`globalScripts/Character_Roller.gd`): every row
    starts at the pool's floor and what is left over is dealt a die at a time to a row with room,
    which is a table's "roll again if that one is at its cap" with the rerolling taken out, and
    cannot spin on a pool that is nearly full. Dealing chooses the dice, and a second pass **rolls
    them**: what the row's box shows is the number its dice came to (`roll_totals`, the sum of the
    faces), so a dealt row is a value the player can read rather than a pool to interpret — and the
    dice are not lost by being summed. They stay on the character as the row's pool, which is what
    the system's conversion reads whenever the sheet is read and what the exported csv writes in the
    system's own notation (`2D+1`), so the same `PHYSIQUE 3D+0` converts to the same `STR` before
    and after this changed. Nothing at play reads a die: the fourteen play values are integers the
    conversion made once. A pool that does not fit the sheet — more dice than
    its rows can hold, or fewer than their floors — is refused and said, not clamped: clamping
    would spend only some of the dice the system hands out, and leave the character holding dice it
    was given but never dealt. A system that rolls each row itself states no pool, and one the
    library lists with nothing known about it rolls nothing at all, which the screen says rather
    than leaving blank rows.
  - the **professions** are the system's list. What a character of a system *is* belongs to the
    system, so the value is a draw from its own list rather than a word the player invents.
  - a **name** is assembled rather than listed: four lists of syllables (`given_start`,
    `given_end`, `family_start`, `family_end`) make a given name and a family name, so the names a
    system can make are its own and are not exhausted by any list of them.
  - **QUOTE** is not generated: nothing in the library is a source of one, and a quote is the
    player's own words about the character.
  The sheet is then **built again from what was rolled** rather than patched row by row — what was
  rolled is read back into the character the way **Save** reads it, and the rows are rebuilt the
  way **Open** builds them. That is what makes a derived value follow the value it comes from (a
  sheet's `Health`, read off its `CO`), and it is why a roll leaves a sheet the shape an opened
  document has (a character gains the `Health`, `Defense` and `Vision` it does not carry — rows on
  the engine's own sheet, engine-side values on any other).
  A roll only ever fills a value in: a system with no list to draw on leaves what was there alone.
  What it overwrites is everything it can: a character opened from a document is re-rolled whole,
  name and profession included.
- **Open** takes a `.json` document — applied to the character, with the picker following the
  system it is written in — and nothing else; a file that is not one is refused by name rather
  than read as something it is not. **Save** writes the document, and **Export CSV** writes the
  sheet in its notation for another table, which nothing here reads back. A document that was
  opened is what play begins from when the new game screen starts it. What a character carries is
  not the sheet's, and is authored beside it rather than in it: the **Items** section under the
  sheet — a heading, one panel per thing, and an **Add New Item** row built the way **Add New
  Capability** is — is read with the sheet as one character, so a document's `inventory` comes in
  with it and goes out with the next save of it. The sheet is the sheet, and what the character
  carries is the panel beside it. A character opened from a document arrives with every panel shut
  (below), so what opens is the sheet and a row per capability and per thing — not a hundred fields.
- **One thing's panel** (`UserInterface/ItemPanel`) is the character's half of the item schema: it
  is filled from a carried record and read back as one, so what it holds is what is written. The
  definition is drawn on the left of the form — a name and a description, each with a row per genre
  the library lists, and the four aspects the game reads (`equip` with its slot and defence,
  `weapon` with its damage modifier, `container` slots, `charges` max) — and what the character
  carries of the thing on the right (what is left in it, and how many). The uses are rows of their
  own, one per thing a thing may be asked to do. **An aspect is one panel, and its switch is the
  heading** (`UserInterface/GatedGroup`, the shape the toolset's own item form gives every aspect):
  an aspect's presence is a fact of its own — a weapon with no attack modifier is still a weapon —
  and the rows behind the switch are live exactly while it is on. Off, they are drawn faint and put
  out of reach — not editable, and not a stop on the way through the screen — rather than taken out
  of the form, so the shape does not move under an author reading down it; a hide-the-rows paradigm
  is that component's `WHEN_CLOSED`, one word, because one place decides what off means for every
  switch on every form. A number typed beside a switch that is off would otherwise be dropped
  without a word. The equip aspect's switch is **Equippable?**, the word the toolset's own item form
  uses, and the three rows it heads are the slot, the defence and **Worn now?**: `equip` is what
  says the kind has a place on the body, so a thing with none is a thing nothing can put on, and the
  document is written unworn whatever that box says. **A defence's box is the one number this form
  derives rather than types**: it holds the notation a defence is written in — `+2`, the words a
  module's own items carry — and the number the game reads comes out of it at ten percentile points
  a point of the twenty-sided roll (`ItemPanel.POINTS_PER_ROLL_POINT`, `ItemSchemas.md` §6), so an
  author writing a shield up writes the shield and not the play's arithmetic. What that comes to is
  said in the box's own row (`DefensePoints`) and follows the notation as it is typed, rather than
  being saved and missed: `+2` reads `= 20` beside it. A number with no sign
  in it is left as the play's own number, which is what every other box on this form holds, and words
  this form cannot derive from — a defence another system writes as dice — are kept as the author
  wrote them with no number stated, the place §6 leaves a level no converter reads (#122), the row
  beside them saying `no number` rather than going blank; a level
  the box has not changed is kept exactly as it was, so opening a thing and saving it restates
  nothing and takes no number away — and the row says that number, the record's own, so a record
  whose words and number disagree shows what the thing will actually be read by. The play asks the
  same question of the same two
  records (`ItemProjection`), so a form cannot state a thing the game will not do. What the panel
  does not draw it does not touch: a `scripts` aspect, a pool's `recharge` and `reload`, an
  `economy`, an unknown key and a genre the library does not list are kept exactly as the record had
  them (the toolset's own merge rule, `ItemSchemas.md` q26). A thing is read by its `definition_id`
  where it has one — a thing picked up in play keeps the id its module gave it however the author
  renames it — and only a thing made here, with no id yet, is read by its name made safe
  (`CharacterDocument.default_id`, and `item` where there is no name at all). Two things of one kind
  are two instances, so the screen moves a repeated instance id on a number (`a_sword_2`) as it
  reads the panels, and the panel's own **Remove Item** button is what takes a thing out of the
  document: what is read at Save is what the panels show, and a thing with no panel is not written.
- **Every panel opens and closes, and a shut one is one press of Tab.** A capability panel and a
  thing's panel are the same shape at the head — the button that opens the form, the words saying
  what it holds, and the panel's own controls (**Remove Capability**, **Remove Item**, and for a
  thing the row saying which id it is read by) — and every field is under that head. Shut, a panel
  is that row and nothing else: the fields are still there and still hold what they held, they are
  simply not on the screen and not in the chain Tab walks (`CharacterEditor._focusables_in`, which
  is why the chain is remade whenever a panel is opened or shut). A character with nine capabilities
  and nine things is eighteen presses of Tab rather than a hundred and fifty, and a form nobody
  wants to fill in is a form nobody has to walk. The player is put on the head button when a panel
  is opened, and a second button under the last field closes it again — a long form is closed
  without walking back up it — leaving the player on the row they closed. What a shut panel holds
  it still holds at Save, so a form the author never opened is written exactly as it came in, and a
  panel the author has just asked for (**Add New Capability**, **Add New Item**) comes up open,
  because a panel asked for is a panel to fill in. The words a shut panel is shown by are the name
  the author gave it — following the name as it is typed — or, where it has none here, the words
  the panel's own scene draws on that row (`Added Capability`; a thing carried in from a module has
  no name of its own on this screen, since the name is the module's).
- the screen is shown in the **player's theme**, at the player's text size, the way every screen is:
  `GlobalSaveInstance.apply_display` puts the chosen theme on each `Control` as it enters the tree,
  and the scene carries the game's Dark theme as its own, so a run that shows this screen with no
  singleton to ask — the scene preview in the editor, anything that instances it — draws in the
  game's theme rather than in Godot's default one. This screen was the one screen that carried no
  theme of its own.
- the screen's **chrome** is set off from the sheet by two bars — `TitleBand` across the top and
  `StatusBand` across the bottom, each a `Panel` over the background, `mouse_filter = 2` (nothing to
  click, nothing to swallow), spanning the window's full width, with the title and the status line
  centered in their own bar. Both are drawn in **one** surface, so "a bar" has one answer rather
  than one per bar: the theme's own panel (`Panel/styles/panel`), its colour raised a little toward
  the colour that theme writes text in (`CharacterEditor._bar_style`). That is read from the theme
  rather than written here, because a colour written here is a bar only in the themes it suits — the
  bars were a white wash, which is no bar at all over the Light theme's white ground.
  The bars and the action column are **fitted to the theme** as the screen is shown and again
  whenever the theme changes (`_fit_the_chrome`, from `_ready` and from
  `NOTIFICATION_THEME_CHANGED` — a text size is a font put into the theme, not a setting a screen is
  told about, which is how the player changing it arrives). Each bar is **one line** of the theme's
  font plus the air the bars were drawn with at the size the game ships, and the column is as wide
  as its longest word ("Roll Character" needs 230px of the 240 it has at the shipped size, and half
  again as much at the largest size the player can choose), with the header row, the sheet and the
  status line all beginning where it ends. A message that wraps is clipped by the one-line bar,
  which is what the validation errors do (see the open questions).

## Not here yet

- Handing the character back after a play (the write-back above), which is what carries a thing
  picked up in one game into the next.
- One thing shared between the two editors — an item copied out of a module into a character and
  kept in step afterwards. Nothing reconciles, by construction: the thing a character owns is the
  copy it holds, so editing the module's definition afterwards changes the module and not what the
  character carries, and neither editor has to know the other exists.
- Currency, if it is not an item (`ItemSchemas.md` §11).
- A character's things that they own and do not carry: what a character holds is what they have,
  so a catalogue of things left behind is a section of its own and not this one.

## Open questions

| # | question |
| --- | --- |
| 1 | A character is listed and picked on the picker, which is where one is made and where the editor is reached from. Should a character also be editable from that list — the way the saves list is only a list, and editing one is the game's business — rather than only replaceable by importing another document? **Answered: yes, Edit… on the list.** Everything editing needed was already on the screen — the selected document's path (`chosen_path()`) and the trip back (`return_path`) — and the alternative was not editing at all: importing a document makes a second file where the first was the character. What the saves list does not have is the same thing for the same reason in reverse: a save is the game's, and the game is where one is picked up, while a character is the player's and this screen is the only place the player meets one. So **Edit…** stands beside **New…**, both hand the editor one thing — which document to open, `GameCurrent.edit_character_path`, empty for a blank sheet — and the editor is one screen with two doors rather than two doors with two behaviours. |
| 2 | Does `system` belong in the document at all, or should the sheet record the notation per capability? One per character matches one per module, and a foreign sheet imports in one system at a time. |
| 3 | The editor's system picker offers `GSP.get_game_options()` — the systems the library lists, which may have no converter (`ItemSchemas.md` §11, question 13). Should the game refuse a system it cannot convert, or accept it as a notation it displays unchanged? |
| 4 | What are a system's ability numbers when they are generated? BFRPG's three d6 is that table's own rule and is taken as it stands. For the BCI system the numbers are taken to be **0–99**, which is a choice rather than a finding: the engine's percentile roll is two d10s and is read as 0–99, while `GSAL_Root.gd`'s sheet range is 0–100 (and the crit bands `make_player_check` reads, `≤5` and `≥95`, are lopsided in the way a 1–100 reading would not be) — and nothing in the repo states a generation rule anywhere, so no reading is better founded than another yet. It lives in the data, so it can be revised as information surfaces. **Answered for OpenD6 (2026-12-22):** its eighteen attribute dice, 1D to 5D each, are stated in the library's `generation` block (`Character_Roller.gd` deals them) — the rulebooks' own fixed allocation, which is a pool rather than a dice expression, so what a rolled OpenD6 character's numbers *are* is settled. What that leaves is the **pips**: the rulebooks let a die be converted into three +1 bonuses, and the sheet's `#D+#` format has room for them, while the pool as written deals whole dice only — so a rolled OpenD6 attribute has no bonus, and whether one should is open. **Also settled (2026-12-22): the dealt dice are rolled, and the total is what the box shows** — `roll the total, keep the dice count`. The row reads `11` for `3d6`, because a row's value is the character's value and at play that value is an integer, no matter how it was arrived at; the dice stay on the character as the row's pool, which is the generation record and what the conversion reads, so `PHYSIQUE 3D+0` converts to the same `STR` whether or not the number beside it is on screen. A value the player *types* in the notation is a pool and carries no rolled number, and the exported csv keeps Phase 1's pool form. What is still open is whether the sheet should *show* the pool beside the number — **answered (2026-12-22): yes, in the label.** A row that carries a value in the system's notation says that value where the format was (`AGILITY (Agility)  —  2D+0`, box `10`), so the row reads as the character rather than as a form with a number typed into it; a row whose value is a plain number, and a sheet written by hand, keep the format a value is typed in (`#D+#`, `1-20`, `0-99`). |
| 5 | Are the lists a rolled character is made from the right ones, and are they the tool's or the system's? The professions are the repo's own examples (`characterFiles_2025_1123ABU`: Bilbo the Burglar, Gandalf the Wizard, Falstaff the Fool, Justy the Healer), and the name parts are a first draft written to show the mechanism — the BCI and BFRPG lists are the same twelve syllables today, which nothing requires. |
| 6 | The status bar holds one line, and this screen writes messages longer than that: a document that will not validate is refused with every reason it has, and only the first line is readable. **Answered (2026-12-22): one line is what a bar holds, and one line is enough.** The bar is one line of the theme's font and grows with the player's text size, so what it holds is never cut off — but a message that *wraps* still is, and this screen writes wrapped messages. What to do with a message longer than a line — shorten it to what fits, or put the long ones where a player can read them (a log, a panel, the file picker's own error) — is a problem for later. **Measured (2026-12-22):** at the shipped text size the bar reads about **45 characters**, and the line first written for a pool roll, `Rolled a name, a profession, 18 dice across 6 abilities.` (54), was cut off after "across 6" — so that line was shortened to what the bar holds (`…18 dice spent.`, 43), which is the shortening half of this question being used rather than answered. |
| 7 | A character could only be made from the screen a game is started from, which is not the flow a player who wants to make one has in mind — they are not starting a game, and it is not obvious that starting one is how a character is made. **Answered (2026-12-23): the main menu carries a Characters entry, and the picker is what it opens.** The picker was already the character screen — a list, a way to make one, a way to change one — so it grew rather than being joined by a second one: it reads its door from `GameCurrent.characters_return_path` (the new game screen leaves its own path there, the menu leaves nothing) and says which way in it is by its title, by offering Choose, and by what Enter on a row means (choose the character, or open it in the editor). **Delete** came with the entry: a roster you cannot prune is half a workshop, and it is the saves list's own shape (`SinglePlayer.gd`'s question and `GameSave.delete`), which is also where the rule for a file that will not read comes from — listed, and deletable because that is the only thing left to do with it. The button was shortened to **New…** in the same change: five buttons do not fit the window at the largest text size, and the game header's Save and Menu were shortened for exactly that (`Documentation/GameFlow.md`). |
| 8 | Should a character of any system have the values a fight reads, or is a fight the engine's own and so the native sheet's business? A player's own character was written in BFRPG, and the conflict refused it: `ERROR: Conflict: The character 'Thedir Thorn' is missing capabilities this conflict needs: Health.` The derivation of `Health` and `Defense` — and the creation of the three derived values at all — was reached only in the editor's percentile branch, and a converted character carries only what the conversion writes (the fourteen backend values). **Answered (2026-12-23): yes, and they are the engine's on a sheet that is not the engine's own.** The engine already answers this the other way in the same place: the conversion writes all fourteen backend values for every system, so a BFRPG character *does* carry `CO`, `ST`, `AG`; `Health` was the one value of the set that nothing derived for it. The three are added by `ensure_derived()` for any character read in — `CharacterDocument.apply()` is the one way a document becomes a character, so the save's character block gets it too — and derive `Health` from the converted `CO`: a BFRPG Constitution of 16 converts to `CO` 80, and that character fights with 80 Health. Marking them `Game_Name "NA"` rather than as rows is what keeps the two sheets apart: a `HEALTH` row on a BFRPG sheet would be read back as one of *its* abilities, and converted again. **Open:** (a) whether such a sheet should *show* the Health a fight uses — a player cannot see what their character is fighting with unless their sheet is percentile — and (b) whether the converted `CO` is the number another system should fight with, or whether `Health` is a value each system states for itself: nothing in the document carries a system's own `Health` rule today, and this game has no rule but `CO`. |
| 9 | What is `Health`'s maximum, and what may raise a character's Health once the sheet is read in? A healing potion cannot take the player's Health above the value they started the game with, and no number in the document holds that value: `Health` is one capability, and while the wound was written into it the current value and the whole value were the same number, with the whole one existing only as the derivation `CO` + `CO`'s modifier (`set_health`). **Answered (2026-12-23): the maximum is not kept, it is asked for.** `playerCharacterTemplate.health_max()` re-derives it from `CO` whenever a calculation needs it, which is what a heal asks at the moment it heals: 10 `CO` and 10 Health, down to 7, then a level raises `CO` to 12 and a potion of 10 is drunk — `min(12, 17)` is 12. Re-deriving the *value* instead of the ceiling would have healed the wound for nothing, which is why the question is the ceiling and not the number. So there is no `Health_Max` capability: one number where the derivation is one, and a ceiling that moves with `CO` moves. The same call answers the other half — the ceiling is never below the `Health` the character carries — so a sheet that states its own Health and no `CO` has no headroom rather than a ceiling of 0 for a clamp to fall to. **Still open:** nothing heals yet — no use's effect resolves at play, and a capability's `score` is not written by play at all since the wound moved to the save (row 10) — so the clamp is written where that resolver lands; and a heal on a sheet that is not the engine's own raises a number that sheet does not show (row 8, open (a)). |
| 10 | Where does a character's current health — hit points — live? A heal raises the current value up to the maximum, and the maximum is the sheet's own (`health_max`), but the two are not the same kind of thing: "the HP is only a concept within the game. it is not part of the character. like the position of the character within the game" (the player, 2026-12-23). So the current value belongs to the play-through — the save's state, beside the place the character stands in — and the character document carries the whole value, which is what the editor writes and what a save's character block holds. **Answered (2026-12-23): the play-through's, kept in the save.** `GameSave` carries a `character_state` block `{hp: number}` beside `flags` and `place` (`SaveSchema.md`), `Game._start_character_state()` seeds it when a character is settled onto the singleton, and `PcConflictStats` is handed that state beside the character: `take_damage()` spends the hit points there, `get_hp()` reads them there, and a character with none left is refused there — so a fight no longer writes the character document and a save's character block stays whole. A character beaten in one play-through therefore arrives at the next one whole, which is what the character file is for; `ensure_derived()` still refuses to recompute a `Health` below `CO`, because a save written before the move carried its wound in the sheet and reading it back must not heal it, and the state is seeded from that same value so such a save resumes where it left off. **Answered (2026-12-23): the box beside the play states them.** The sheet text is headed with `Health: <left>/<most>` (`Game._draw_character_sheet`, `playerCharacterTemplate._sheet_head`), written when a game opens and again as each turn of a fight lands, so the number a player watches is the play-through's while the ceiling is the sheet's own — and on the engine's own sheet, whose Health is a row, that row is not stated a second time beside it. Nothing else at play moves the number, so nothing else writes the box. **Answered (2026-12-23): a room's own words may spend them, and a fight is not the only thing that wounds.** The module has an action for a wound a place deals rather than a fight — `DamagePlayer`, the reading of Sebastian's `p1d10seb_hit`, which the source wrote as `EffectDamage(1, DAMAGE_TYPE_BLUDGEONING)` on the speaker — and it spends from the same play-through state a conflict does: `Game._spend_hit_points()` is the one place that writes `character_state["hp"]`, clamped at 0, and it draws the sheet box in the same breath, so the number a player watches is right whichever of the two took it. The character document is not touched by it, for the reason above: the wound belongs to the play-through (`ScriptsAndState.md` §8). What that means for where hit points come from is that the state is not a conflict's private property — the module's own words wound the player where it says so, and a fight and a room differ only in how the number is decided, the dice in the one case and the module's own number in the other. **Answered (2026-12-23): 0 of them is death, and death is nothing but that number.** `Game.character_is_dead()` reads the state the way the fight's own refusal does — `character_state.hp` present and at 0 or less — and the room the character fell in says it in the game's own words (*"You are dead."*, `Game.DEAD_LINE`) after the room's own, with every option the room offers still listed, drawn disabled, and carrying the reason. Nothing else is written for a death: no flag, no "you are dead" space, and no field of its own, so a save already states it and a revival is the same statement the other way round — the number back above 0 — which is what a game with more than one player needs, another character being who raises it (`ScriptsAndState.md` §8). **0 here is dead and not unconscious**, and **nothing regenerates**: no rule brings hit points back at play, so a revival today is a hand-edited save or a test setting the number; what the game does promise is the other half — a character at 1 hit point or more plays on as though nothing had happened, which is all "functioning again" means here. A character whose own sheet states no hit points has none to have spent, so they are never read as dead — a hand-written character, or a test's probe, whose box reads `Health: 0/0`, and a fight with them is refused exactly as before. The two ways of spending hit points now agree on where they stop, which they did not: `PcConflictStats.take_damage()` clamps at 0 the way `Game._spend_hit_points()` does, so the last blow of a fight leaves 0 rather than the -1 the sheet box used to read. **Still open:** nothing heals yet, so the ceiling `health_max()` answers still has no caller at play (row 9), and a fight and a room's `DamagePlayer` are the only two things that write the state. |
