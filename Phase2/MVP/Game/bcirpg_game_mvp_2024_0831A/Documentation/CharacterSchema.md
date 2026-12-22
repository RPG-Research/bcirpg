# Character document schema

Design note for the file a character is kept in. One JSON document per character, written by
`gamePlay/CharacterDocument.gd`, in `user://characters/<id>.json`. The same document is what a
save embeds as its `character` block (`SaveSchema.md`), so a character has one shape wherever it
appears: on its own, or inside a save.

**Status:** implemented, with the character editor (`Screens/CharacterEditor`) as its only
author — the one screen that writes this file, and it writes a character of its own rather than
the one a game is playing. Instances in `inventory` are carried and validated, but nothing in play
grants, uses or shows one yet — #125 places items in the world and #126 gives the character an
inventory to look at, and the write-back below lands with them. `Char_Capability` serialization
and the save that embeds this document are #127.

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

Until #125 and #126 land, none of the write-back is written: nothing in play changes a sheet or an
inventory, and the editor is still the file's only author. What stands here now is the rule, so the
mechanics that do change a character land in this shape rather than inventing one.

## The document

```json
{
  "character_version": 1,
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
  "source_backend_capabilities": ["AG", "APP", "..."],
  "player_capabilities": [
    { "name": "AG", "score": "60", "modifier": 0, "Game_Name": "AG",
      "Game_Value": "60", "Game_toDisplay": true }
  ],
  "inventory": [
    { "id": "ring_1", "definition_id": "one_ring", "source_module": "Module_Demo_003_Loc",
      "quantity": 1, "charges_current": 2, "equipped": true, "snapshot": { } }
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
- **Sheet.** `player_capabilities` are `Char_Capability` records (`globalScripts/
  Char_Capability.gd`): `score` holds the backend number, `Game_Raw`/`Game_Name`/`Game_Value`/
  `Game_Extras` hold the notation the number came from, and `Game_toDisplay` says whether the
  record is part of the sheet the player sees. A capability the character entered as a form
  rather than as a number also carries the panel's own fields — `attack`, `defend`,
  `use_range`, `duration`, `impact_target`, `impact_amount`, `uses_max`, `uses_current`,
  `recharge`, `reload`, `modifier` — which is how the editor knows to draw a capacity panel for
  it again. Values keep the type they were stored with: an imported score is a string and the
  callers `int()` it.
- **Derived values.** A percentile sheet's `Health`, `Defense` and `Vision` are ordinary
  capabilities in the document like any other, but they are derived, not authored:
  `set_health()` and `set_defense()` recompute them from `CO` and the defending capabilities
  whenever the sheet is read in, so what is stored is a rendering of the derivation.
- **Inventory.** `inventory` holds item instances per `ItemSchemas.md` §5 —
  `{ id, definition_id, source_module, quantity, charges_current, equipped, snapshot }` — the
  ones the character carries. They state no `placement`: the character is the container, and
  repeating it in every record would be redundant. World placements (holder `space` or
  `instance`) are the save's, and `GameSave.validate()` refuses a character-held instance in a
  save's `instances` list, pointing at the character document instead.
- **The template's own fields.** `output_labels`, `output_scores_A`/`B`,
  `output_extras`, `output_A_label`, `is_output_B` and `source_backend_capabilities` are the
  template's presentation state, carried so a converted sheet can be rendered again without
  re-deriving it. They are the one part of the document that is scaffolding rather than the
  character: `SaveSchema.md`'s first version carries the same fields for the same reason.

## Validation

`CharacterDocument.validate()` is strict about what the game reads and tolerant of keys it does
not know, so a later schema can add fields without breaking this build. `character_version`
newer than the build reads is refused. Problems carry JSON paths — `character.inventory[0].name`
when the document is embedded in a save and the caller passes that prefix — and every problem is
shown, not just the first.

`save_to()` writes nothing when the document does not validate, so a broken sheet cannot replace
a good file. `load_path()` returns the parsed document alongside its errors, so a screen can
show what it read and what was wrong with it.

## CSV is the interchange format, not the storage

A character sheet came to this game from somewhere else: the samples in
`_userFiles/characterFiles_2025_1123ABU/` are named by system (`Gandalf_data.csv`,
`Strider the RangerBFRPG_data.csv`, `FalstaffOD6_data.csv`), they are one header row and one
value row, and their columns are another system's abilities and another table's item names.
Import reads such a sheet, turns each unrecognised column into a capability, and converts
through `GSP.char_sheet_converter(..., char_in: true)` — that is what the format is for, so it
stays for import and for handing a sheet back (Export CSV). It was never a good storage format:
it holds only what a foreign table could write, it flattens items into columns, and it has no
place for identity, system, charges or inventory. The character's own file is the document
above; the exported csv is named after the character's id rather than the typed display name,
which is what the old writer's own comment asked for.

## The picker, and the editor

A character is chosen on `Screens/CharacterPicker.tscn/.gd`: it lists the documents in
`user://characters` (`CharacterDocument.list_characters`) by name and system, with a file that
will not read listed disabled and carrying its error. **Choose** hands the document's path to the
new game screen, which is where the game is started. **Edit…** and **New Character…** both open
the editor and both return here, so what was just saved is in the list: Edit… opens it on the
character selected and New Character… on a blank sheet, and what it opens on — a document or a
blank sheet — is the one thing the editor is told (`GameCurrent.edit_character_path`, empty for
the blank sheet, which is why the editor needs no notion of which button was pressed). Nothing is
read into the character by this screen: it says *which* character, and the Game scene applies it
when the game starts (`GameCurrent.pending_character_path`). Choose and Edit are enabled by the
same rule — a row that will not read can do neither — so the list chooses, changes and makes a
character, and the picker is where one is reached with no module in hand.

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
is the picker. Its actions are one stack down the left side, the game's screen convention, with the
system picker and the sheet beside it:

- the **system picker** comes from `GSP.get_game_options()`, starting on the character's own
  system, or the player's setting for a character that does not have one yet. Switching systems
  rebuilds the sheet, because the rows and what they mean differ; values are not carried across.
- the **sheet** is the chosen system's rows for a blank character (the backend list for
  percentile, the system's own abilities otherwise) and the character's own rows for a character
  that already has capabilities, with capacity panels for the capabilities that carry panel
  fields. Converted backend values (`Game_Name` of `NA`) are not rows: the conversion writes them
  again when the sheet is read.
- **Open** takes a `.json` document (applied to the character, picker follows its system) or a
  `.csv` sheet (shown in rows, to be read in on Save). **Save** writes the document, and **Export
  CSV** writes the sheet in its notation — so a document that was opened, or a sheet that was
  saved, is what play begins from when the new game screen starts it. What a character carries is
  not the sheet's: a document's `inventory` comes in with it and goes out with the next save of it,
  because the sheet is the sheet.

## Not here yet

- Anything that grants or uses an item: pickup, drop, equip and the use verbs are #126's, and
  what a use projects onto a capability is `ItemSchemas.md` §5's.
- Currency, if it is not an item (`ItemSchemas.md` §11).
- A character's starting kit: a provision on the character rather than in a module
  (`ItemSchemas.md` §5), which needs the holder to exist first.

## Open questions

| # | question |
| --- | --- |
| 1 | A character is listed and picked on the picker, which is where one is made and where the editor is reached from. Should a character also be editable from that list — the way the saves list is only a list, and editing one is the game's business — rather than only replaceable by importing another document? **Answered: yes, Edit… on the list.** Everything editing needed was already on the screen — the selected document's path (`chosen_path()`) and the trip back (`return_path`) — and the alternative was not editing at all: importing a document makes a second file where the first was the character. What the saves list does not have is the same thing for the same reason in reverse: a save is the game's, and the game is where one is picked up, while a character is the player's and this screen is the only place the player meets one. So **Edit…** stands beside **New Character…**, both hand the editor one thing — which document to open, `GameCurrent.edit_character_path`, empty for a blank sheet — and the editor is one screen with two doors rather than two doors with two behaviours. |
| 2 | Does `system` belong in the document at all, or should the sheet record the notation per capability? One per character matches one per module, and a foreign sheet imports in one system at a time. |
| 3 | The editor's system picker offers `GSP.get_game_options()` — the systems the library lists, which may have no converter (`ItemSchemas.md` §11, question 13). Should the game refuse a system it cannot convert, or accept it as a notation it displays unchanged? |
