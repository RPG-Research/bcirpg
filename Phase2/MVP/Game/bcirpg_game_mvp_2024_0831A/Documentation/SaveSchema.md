# Save schema (#127)

Design note for the file a play-through is kept in. One JSON document per named save, written by
`gamePlay/GameSave.gd`, in `user://saves/<name>.json`. The single-player screen lists the
directory and plays one; the Save Game screen writes a slot and leaves the game.

**Status:** implemented for position, the character document and the world's item instances.
Instances are carried and validated but the game creates none yet — #125 places items and #126
shows an inventory. Output history, conflict state and provision-drawing bookkeeping are not in
this save.

## A save is a checkpoint

Saving is how a session ends rather than how it goes on (`Documentation/GameFlow.md`): Save Game
writes the slot and returns to the main menu. Playing a save does **not** consume it — the slot
becomes the session's, so the next save replaces that file instead of piling up a second one, and
a crash costs only the time since the last save. A game that has not been saved yet is offered a
name made of its module and the date.

The game also keeps one save of its own, written without being asked: `Autosave`, one file with
one fixed name in the same directory (`GameSave.AUTOSAVE_NAME`), rewritten every time the player
arrives at a space. It is a save like any other — the load screen lists it and plays it — and it
is **not** the session's slot: a play-through that was never named still has none, and the next
Save Game goes where the player puts it. It is there because a build can have no last word. A
browser tab closing is reported to the game by nothing at all (no `beforeunload` or `pagehide` in
the export), and a save written then would not reach IndexedDB either, so a play-through in a
browser is only ever as good as the last space it reached. The desktop's quit prompt is unchanged
and still asks.

## What a save is

The module document is **initial state**; the save is the **authority** once play has begun. A
save is not a module and never contains a copy of one. It names the module it belongs to, and
on load the game resolves that module, checks it is still the same module, and restores the
state into it.

## The document

```json
{
  "save_version": 1,
  "name": "Gandalf at the tavern",
  "saved_at": { "year": 2026, "month": 12, "day": 13, "hour": 16, "minute": 5, ... },
  "module": {
    "id": "Module_Demo_003_Loc",
    "path": "res://modules/Module_Demo_003_Loc.json",
    "version": "module-schema-draft-1"
  },
  "genre": "FANTASY",
  "player": { "name": "Conrad", "risk_threshold": 4.0 },
  "place": {
    "region": "Realm of Tempestia",
    "location": "Island of Sorrows",
    "space": "Boat_000"
  },
  "character": { "id": "gandalf", "name": "Gandalf", "profession": "Wizard",
                 "system": "OPEND6", "player_capabilities": [ ... ],
                 "inventory": [ ... ] },
  "instances": [ ... ]
}
```

- **module.id** is the module document's own top-level `module` key (#129); a document without
  one falls back to its file name. **module.path** locates the file on this machine and is a
  hint, not the identity: if the document found at that path does not declare the same id, the
  save is refused rather than loaded into the wrong module.
  The game's own modules live in `res://modules` — packed into the export, read-only, and the
  same on every platform, including a web build. The player's own live in `user://modules`,
  which a build may write: the toolset's exports on the desktop, the browser's IndexedDB in a
  web build. When the module has moved since the save was written, the loader looks for the
  same file name in those two places and then for the id the save names, so a save survives the
  game updating its own modules and a player moving theirs.
- **genre** is the genre the game is played in — the vocabulary `**/word**` generics in module
  prose are replaced with. It belongs to the game, not to the player: it is chosen when a new
  game starts (the new game screen, defaulting to the player's setting) and a save carries it, so
  a loaded game reads as it did and every participant in a multiplayer session reads the same
  words. Player settings only supply the default for a new game.
- **player** is who was at the keyboard: their name from the settings, and the *risk threshold*
  they set there. The risk threshold is the player's own statement of how much risk they will
  take and **changes no rule** — no check, conflict or module value reads it. It is recorded
  because a play-through is evidence, and a value the player chose is part of what the evidence
  has to carry. Settings supply it, and the save records what was in force while the game was
  played, the way `genre` does. The block is optional: saves written before it existed load
  without it.
- **place** names region and location by display name and the space by its id — the names the
  module's `ChangeLocation` action uses. The game matches case-insensitively.
- **character** *is* the character document (`CharacterSchema.md`), embedded verbatim: the
  character's identity, the game system its sheet is written in, the sheet itself (the
  template's own fields plus every `Char_Capability`, including `uses_current`/`uses_max`, so
  charges survive) and the item instances the character carries. Values keep the type they were
  stored with; imported scores are strings and the game `int()`s them. It is embedded rather
  than referenced so a save is one file that can be reloaded on its own, and it is the same
  document `user://characters/<id>.json` holds.
- **instances** are the **world's** placements, following `ItemSchemas.md` §5:
  `{ id, definition_id, source_module, quantity, charges_current, equipped,
  container_contents, snapshot, placement }`. `placement` is one of
  `{ holder: "space", region, location, space }` or `{ holder: "instance", instance: <id> }`.
  Instance ids are unique within a save, which is what a container placement refers to. What a
  character carries is not here: the character is its own container, so those instances live in
  the character document's `inventory`, and `holder: "character"` is refused wherever it
  appears.

## Validation

`GameSave.validate()` is strict about what the game reads and tolerant of unknown keys, so a
later schema can add fields without breaking this build. `save_version` newer than the build
supports is refused. Problems carry JSON paths and every problem is shown, not just the first.
A save that fails to parse, validate, resolve its module or its place stops play at the message:
the game offers no options, so nothing is half-loaded.

## Save and load in the game

- `Game.get_save_state(name)` captures the module reference, the current place, the character
  singleton and the instance list. It refuses when no module or place is loaded.
- `Game.load_game_save(path)` validates, resolves and rebuilds the module graph, restores the
  character onto the singleton, and renders the saved space **without running its action** —
  loading a save on a die-roll or conflict test must not reroll or restart it.
- The place is tracked through every move: `change_node()` for ordinary spaces, `_relocate_to()`
  for `ChangeLocation`. After a relocation, the destination location's spaces become
  `nodeArray`, which is why a "resume" option in the destination now resolves there.
- `Game.show_space()` writes the autosave, once the game is up: `autosave_armed` is set at the end
  of `_ready()`, because the space a game opens on is rendered while the character is still being
  settled onto the singleton, and a save written then would record one with no id and no system.
  `GameCurrent.autosave_session()` writes it and never touches `current_save_path`.

## Not here yet

- Provision drawing: which of a space's `provisions` have materialised, and into which
  instances. #125's job; it joins `instances` in this document.
- Inventory UI and item consumption (#126); the character document carries the inventory, and
  nothing shows or uses one yet.
- Output/chat history and conflict state, if they are to persist. History is real for the
  play-through — the game records every response it shows in the `History` singleton, and the
  history viewer pages through those same responses — but nothing writes it into a save, and a
  new game or a loaded save starts with an empty history.
- Where the play-through has **been**: `place` says where it is, and there is no set of places
  reached. Nothing keeps one — `Locale.visited` is declared and un-used — so a map has nothing to
  read yet, and where such a set would live is `ScriptsAndState.md` §4 q8.

## Open questions

| # | question |
| --- | --- |
| 1 | A multiplayer session has several characters and one save; this document carries one `character` block. When that arrives it becomes `characters`, with a `save_version` bump and the reader keeping the old shape as a single participant (the way `ItemDocument._normalize` lifts the old items file). |